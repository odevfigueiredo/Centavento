import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';

import '../database/tables.dart';
import 'investment_book.dart';
import 'nas_sync_transport.dart';

export 'nas_sync_transport.dart';

enum NasConflictChoice { keepLocal, useServer }

class NasRowConflict {
  const NasRowConflict(this.table, this.id, this.local, this.remote);

  final String table;
  final String id;
  final NasRow? local;
  final NasRow? remote;
}

class NasSyncConflict extends NasSyncError {
  NasSyncConflict(List<NasRowConflict> conflicts)
      : conflicts = List.unmodifiable(conflicts),
        super('Há alterações diferentes nos mesmos registros.');

  final List<NasRowConflict> conflicts;
}

class NasSyncResult {
  const NasSyncResult({
    required this.revision,
    required this.downloaded,
    required this.uploaded,
    this.automaticallyResolved = 0,
  });

  final int revision;
  final int downloaded;
  final int uploaded;
  final int automaticallyResolved;
}

const _attachments = 'centavento_attachments';
const _preferences = 'centavento_portable_preferences';
const _stateTable = 'centavento_nas_state';
// Parents precede dependents for upserts, and deletes use the reverse order.
const _primaryKeys = <String, String>{
  'wallets': 'wallet_pk',
  'categories': 'category_pk',
  'budgets': 'budget_pk',
  'objectives': 'objective_pk',
  'transactions': 'transaction_pk',
  'category_budget_limits': 'category_limit_pk',
  'associated_titles': 'associated_title_pk',
  'scanner_templates': 'scanner_template_pk',
  'delete_logs': 'delete_log_pk',
  _attachments: 'attachment_id',
  _preferences: 'pref_key',
};

class NasSynchronizer {
  NasSynchronizer(this._db, this._store,
      {required this.replicaKey, Set<String> portablePreferenceKeys = const {}})
      : _portablePreferenceKeys = Set.unmodifiable(portablePreferenceKeys);

  final FinanceDatabase _db;
  final NasStore _store;
  final String replicaKey;
  final Set<String> _portablePreferenceKeys;
  static final _running = Expando<bool>();

  bool _recognizesPreference(String key) =>
      _portablePreferenceKeys.contains(key) ||
      (_portablePreferenceKeys.isNotEmpty &&
          isInvestmentPositionPreferenceKey(key));

  Future<NasSyncResult> synchronize({
    NasConflictChoice? conflictChoice,
    List<NasRowConflict>? reviewedConflicts,
    bool acceptServerConflicts = false,
  }) async {
    if (_running[_db] == true) {
      throw const NasSyncError('Uma sincronização já está em andamento.');
    }
    _running[_db] = true;
    try {
      for (var attempt = 0; attempt < 4; attempt++) {
        try {
          return await _synchronizeOnce(
            conflictChoice,
            reviewedConflicts,
            acceptServerConflicts:
                acceptServerConflicts && conflictChoice == null,
          );
        } on NasRevisionChanged {
          // Retry with the latest remote revision.
        } on _LocalRowsChanged {
          // Preserve changes made while transferring the attachments.
        }
      }
      throw const NasSyncError(
        'Os registros mudaram durante a sincronização. Tente novamente.',
      );
    } finally {
      _running[_db] = false;
    }
  }

  Future<NasSyncResult> _synchronizeOnce(
    NasConflictChoice? choice,
    List<NasRowConflict>? reviewed, {
    required bool acceptServerConflicts,
  }) async {
    final remote = await _store.fetchState();
    final snapshot = await _db.transaction(() async {
      await _db.customStatement('''
        CREATE TABLE IF NOT EXISTS $_stateTable (
          replica_key TEXT PRIMARY KEY NOT NULL,
          revision INTEGER NOT NULL,
          rows_json TEXT NOT NULL
        )
      ''');
      final tables = await _readTables();
      final local = await _readRows(tables);
      final base = await _readBase(tables);
      final knownRemote = _validateRows(remote.rows, tables);
      if (base != null &&
          (remote.revision < base.revision ||
              (remote.revision == base.revision &&
                  !_sameRows(base.rows, knownRemote)))) {
        throw const NasSyncError(
          'O servidor retornou uma versão anterior ou diferente do histórico já sincronizado.',
        );
      }
      final (desired, resolvedConflicts) = _mergeRows(
          base?.rows ?? const {},
          local,
          knownRemote,
          acceptServerConflicts ? NasConflictChoice.useServer : choice,
          acceptServerConflicts ? null : reviewed);
      _validateAttachmentParents(desired);
      return (
        tables: tables,
        local: local,
        remote: knownRemote,
        desired: desired,
        automaticallyResolved: acceptServerConflicts ? resolvedConflicts : 0,
      );
    });

    final localHashes = _attachmentHashes(snapshot.local);
    final remoteHashes = _attachmentHashes(snapshot.remote);
    final toUpload =
        _attachmentHashes(snapshot.desired).difference(remoteHashes);
    final desiredAttachments = snapshot.desired[_attachments];
    final toApply = {
      for (final id
          in _changedIds(snapshot.local[_attachments], desiredAttachments))
        if (desiredAttachments?[id] case final row?) _attachmentHash(row),
    };
    // Stage the required content before application so updating one attachment
    // cannot remove the last local copy needed by another attachment.
    final staging = toApply.isEmpty
        ? null
        : await Directory.systemTemp.createTemp('centavento-nas-');
    try {
      for (final digest in {...toApply, ...toUpload}) {
        final bytes = localHashes.contains(digest)
            ? await _readBlob(digest)
            : await _store.fetchBlob(digest);
        if (bytes == null) throw const _LocalRowsChanged();
        verifyNasBlob(digest, bytes);
        if (toApply.contains(digest)) {
          await _stagedFile(staging!, digest).writeAsBytes(bytes);
        }
        if (toUpload.contains(digest)) await _store.putBlob(digest, bytes);
      }

      final downloaded = _countChanges(snapshot.local, snapshot.desired);
      final uploaded = _countChanges(snapshot.remote, snapshot.desired);
      final revision = await _db.transaction(() async {
        final current = await _readRows(snapshot.tables);
        if (!_sameRows(current, snapshot.local)) {
          throw const _LocalRowsChanged();
        }
        if (uploaded == 0 && snapshot.automaticallyResolved > 0) {
          // Downloads do not perform the normal write CAS. Check the server
          // revision again before replacing local versions of conflicts.
          final latest = await _store.fetchState();
          if (latest.revision > remote.revision)
            throw const NasRevisionChanged();
          if (latest.revision != remote.revision ||
              !_sameRows(latest.rows, remote.rows)) {
            throw const NasSyncError(
              'O servidor retornou uma versão anterior ou diferente do histórico já sincronizado.',
            );
          }
        }
        if (downloaded > 0) {
          final previousViolations = await _foreignKeyViolations();
          await _db.customStatement('PRAGMA defer_foreign_keys = ON');
          await _applyRows(snapshot.tables, current, snapshot.desired, staging);
          final violations = await _foreignKeyViolations();
          if (violations.difference(previousViolations).isNotEmpty) {
            throw const NasSyncError(
              'A combinação criaria vínculos inválidos entre registros. Revise as remoções e tente novamente.',
            );
          }
        }

        // An application-level failure or a competing revision rolls back the
        // local changes. A lost response is safe to retry against the old base.
        final revision = uploaded == 0
            ? remote.revision
            : await _store.putState(
                remote.revision,
                _outboundRows(snapshot.desired, remote.rows),
              );
        await _db.customStatement(
          '''
          INSERT INTO $_stateTable (replica_key, revision, rows_json)
          VALUES (?, ?, ?)
          ON CONFLICT(replica_key) DO UPDATE SET
            revision = excluded.revision, rows_json = excluded.rows_json
          ''',
          [replicaKey, revision, jsonEncode(snapshot.desired)],
        );
        if (downloaded > 0) {
          _db.notifyUpdates({
            for (final table in snapshot.tables.keys)
              if (_changedIds(snapshot.local[table], snapshot.desired[table])
                  .isNotEmpty)
                TableUpdate(table),
          });
        }
        return revision;
      });
      return NasSyncResult(
        revision: revision,
        downloaded: downloaded,
        uploaded: uploaded,
        automaticallyResolved: snapshot.automaticallyResolved,
      );
    } finally {
      if (staging != null) {
        try {
          await staging.delete(recursive: true);
        } on FileSystemException {
          // Cleanup errors must not mask a failed sync nor a completed commit.
        }
      }
    }
  }

  Future<Map<String, List<_NasColumn>>> _readTables() async {
    final tables = <String, List<_NasColumn>>{};
    for (final MapEntry(key: table, value: primaryKey)
        in _primaryKeys.entries) {
      if (table == _preferences && _portablePreferenceKeys.isEmpty) continue;
      final info = await _db
          .customSelect(
            'PRAGMA table_info(' + _identifier(table) + ')',
          )
          .get();
      if (info
              .where((row) => row.read<int>('pk') > 0)
              .map((row) => row.read<String>('name'))
              .join(',') !=
          primaryKey) {
        throw const NasSyncError(
          'A estrutura do banco de dados local não permite a sincronização.',
        );
      }
      tables[table] = [
        for (final row in info)
          if (table != _attachments || row.read<String>('name') != 'content')
            _NasColumn(
              row.read<String>('name'),
              row.read<String>('type').toUpperCase(),
              row.read<int>('notnull') == 0,
            ),
      ];
    }
    return tables;
  }

  Future<NasRows> _readRows(Map<String, List<_NasColumn>> tables) async {
    final state = <String, Map<String, NasRow>>{};
    for (final MapEntry(key: table, value: columns) in tables.entries) {
      final names =
          columns.map((column) => _identifier(column.name)).join(', ');
      final rows = await _db
          .customSelect('SELECT $names FROM ' + _identifier(table))
          .get();
      final records = <String, NasRow>{};
      for (final row in rows) {
        final id = row.read<String>(_primaryKeys[table]!);
        if (table != _preferences || _recognizesPreference(id)) {
          records[id] = row.data;
        }
      }
      if (records.isNotEmpty) state[table] = records;
    }
    return state;
  }

  Future<NasManifest?> _readBase(Map<String, List<_NasColumn>> tables) async {
    final row = await _db.customSelect(
      'SELECT revision, rows_json FROM $_stateTable WHERE replica_key = ?',
      variables: [Variable<String>(replicaKey)],
    ).getSingleOrNull();
    if (row == null) return null;
    return NasManifest(
      row.read<int>('revision'),
      _validateRows(
          parseNasRows(jsonDecode(row.read<String>('rows_json'))), tables),
    );
  }

  NasRows _validateRows(NasRows rows, Map<String, List<_NasColumn>> tables) {
    final result = <String, Map<String, NasRow>>{};
    for (final MapEntry(key: table, value: records) in rows.entries) {
      if (table == _preferences && _portablePreferenceKeys.isEmpty) continue;
      final columns = tables[table];
      if (columns == null) {
        throw const NasSyncError(
          'O servidor enviou dados de uma versão incompatível do aplicativo.',
        );
      }
      final accepted = <String, NasRow>{};
      for (final MapEntry(key: id, value: row) in records.entries) {
        if (table == _preferences && !_recognizesPreference(id)) {
          continue;
        }
        if (id.isEmpty ||
            row[_primaryKeys[table]] != id ||
            row.length != columns.length ||
            columns.any((column) =>
                !row.containsKey(column.name) ||
                !column.accepts(row[column.name]))) {
          throw const NasSyncError(
            'O servidor enviou um registro incompatível com o banco local.',
          );
        }
        if (table == _preferences && isInvestmentPositionPreferenceKey(id)) {
          final String? value = row['value_json'] as String?;
          try {
            if (value == null ||
                !isInvestmentPositionPreferenceValue(id, jsonDecode(value))) {
              throw const FormatException('Investimento incompatível');
            }
          } on FormatException {
            throw const NasSyncError(
                'O servidor enviou uma aplicação financeira inválida.');
          }
        }
        accepted[id] = row;
      }
      if (accepted.isNotEmpty) result[table] = accepted;
    }
    return result;
  }

  NasRows _outboundRows(NasRows desired, NasRows remote) {
    // Preserve records supported only on another version of the app without
    // importing them into this device or uploading their local values.
    final opaque = <String, NasRow>{
      for (final entry in (remote[_preferences] ?? <String, NasRow>{}).entries)
        if (!_recognizesPreference(entry.key)) entry.key: entry.value,
    };
    if (opaque.isEmpty) return desired;
    return {
      ...desired,
      _preferences: {...opaque, ...?desired[_preferences]},
    };
  }

  Future<Uint8List?> _readBlob(String digest) async {
    final row = await _db.customSelect(
      'SELECT content FROM $_attachments WHERE sha256 = ? LIMIT 1',
      variables: [Variable<String>(digest)],
    ).getSingleOrNull();
    return row?.read<Uint8List>('content');
  }

  Future<Set<String>> _foreignKeyViolations() async {
    final violations = await _db.customSelect('PRAGMA foreign_key_check').get();
    return {for (final row in violations) jsonEncode(row.data)};
  }

  Future<void> _applyRows(
    Map<String, List<_NasColumn>> tables,
    NasRows current,
    NasRows desired,
    Directory? staging,
  ) async {
    for (final table in tables.keys) {
      for (final id in _changedIds(current[table], desired[table])) {
        final row = desired[table]?[id];
        if (row == null) continue;
        final values = <String, Object?>{...row};
        if (table == _attachments) {
          final digest = _attachmentHash(row);
          final bytes = await _stagedFile(staging!, digest).readAsBytes();
          verifyNasBlob(digest, bytes);
          values['content'] = bytes;
        }
        await _upsert(table, values);
      }
    }
    for (final table in tables.keys.toList().reversed) {
      for (final id in _changedIds(current[table], desired[table])) {
        if (desired[table]?[id] != null) continue;
        await _db.customStatement(
          'DELETE FROM ' +
              _identifier(table) +
              ' WHERE ' +
              _identifier(_primaryKeys[table]!) +
              ' = ?',
          [id],
        );
      }
    }
  }

  Future<void> _upsert(String table, Map<String, Object?> values) {
    final names = values.keys.map(_identifier);
    final placeholders = List.filled(values.length, '?').join(', ');
    final primaryKey = _identifier(_primaryKeys[table]!);
    final updates = names
        .where((name) => name != primaryKey)
        .map((name) => '$name = excluded.$name')
        .join(', ');
    return _db.customStatement(
      'INSERT INTO ' +
          _identifier(table) +
          ' (' +
          names.join(', ') +
          ') '
              'VALUES ($placeholders) ON CONFLICT ($primaryKey) DO UPDATE SET $updates',
      values.values.toList(),
    );
  }
}

class _NasColumn {
  const _NasColumn(this.name, this.type, this.nullable);

  final String name;
  final String type;
  final bool nullable;

  bool accepts(Object? value) {
    if (value == null) return nullable;
    return switch (type) {
      'TEXT' => value is String,
      'INTEGER' => value is int,
      'REAL' => value is num && value.isFinite,
      _ => false,
    };
  }
}

class _LocalRowsChanged implements Exception {
  const _LocalRowsChanged();
}

String _identifier(String name) => '"' + name.replaceAll('"', '""') + '"';

File _stagedFile(Directory directory, String digest) =>
    File(directory.path + Platform.pathSeparator + digest);

String _attachmentHash(NasRow row) {
  final digest = row['sha256'];
  if (digest is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
    throw const NasSyncError('Identificador de anexo inválido.');
  }
  return digest;
}

Set<String> _attachmentHashes(NasRows rows) => {
      for (final row in rows[_attachments]?.values ?? const <NasRow>[])
        _attachmentHash(row),
    };

void _validateAttachmentParents(NasRows rows) {
  for (final row in rows[_attachments]?.values ?? const <NasRow>[]) {
    if (rows['transactions']?[row['transaction_id']] == null) {
      throw const NasSyncError(
        'Um anexo pertence a um lançamento removido em outro dispositivo. Revise o lançamento antes de sincronizar.',
      );
    }
  }
}

bool _sameRow(NasRow? a, NasRow? b) =>
    identical(a, b) ||
    (a != null &&
        b != null &&
        a.length == b.length &&
        a.entries.every((entry) =>
            b.containsKey(entry.key) && b[entry.key] == entry.value));

bool _sameRows(NasRows a, NasRows b) => _countChanges(a, b) == 0;

Set<String> _changedIds(Map<String, NasRow>? a, Map<String, NasRow>? b) =>
    {...?a?.keys, ...?b?.keys}.where((id) => !_sameRow(a?[id], b?[id])).toSet();

int _countChanges(NasRows a, NasRows b) => {...a.keys, ...b.keys}
    .fold<int>(0, (sum, table) => sum + _changedIds(a[table], b[table]).length);

bool _sameInitialRecord(
    String table, String id, NasRow? local, NasRow? remote) {
  final seeded = (table == 'wallets' && id == '0') ||
      (table == 'categories' && int.tryParse(id) != null);
  if (!seeded || local == null || remote == null) return false;
  // Independent installations can seed the same ID with the same data.
  const ignored = {'date_created', 'date_time_modified'};
  return _sameRow(
    Map.of(local)..removeWhere((key, _) => ignored.contains(key)),
    Map.of(remote)..removeWhere((key, _) => ignored.contains(key)),
  );
}

NasRow? _mergeFields(
    String table, NasRow? base, NasRow? local, NasRow? remote) {
  if (base == null || local == null || remote == null) return null;
  if (table == 'transactions') {
    const financial = {
      'amount',
      'wallet_fk',
      'category_fk',
      'sub_category_fk',
      'income',
      'type',
      'paid',
      'skip_paid',
      'date_created',
      'original_date_due',
      'reoccurrence',
      'period_length',
      'paired_transaction_fk',
      'objective_fk',
    };
    final localChanged =
        financial.where((key) => local[key] != base[key]).toSet();
    final remoteChanged =
        financial.where((key) => remote[key] != base[key]).toSet();
    if (localChanged.isNotEmpty &&
        remoteChanged.isNotEmpty &&
        {...localChanged, ...remoteChanged}
            .any((key) => local[key] != remote[key])) {
      return null;
    }
  }
  final result = <String, Object?>{};
  for (final key in base.keys) {
    final previous = base[key];
    final here = local[key];
    final there = remote[key];
    if (here == there || there == previous) {
      result[key] = here;
    } else if (here == previous) {
      result[key] = there;
    } else if ((key == 'date_time_modified' || key == 'date_updated') &&
        here is int &&
        there is int) {
      result[key] = here > there ? here : there;
    } else {
      return null;
    }
  }
  return result;
}

(NasRows, int) _mergeRows(
  NasRows base,
  NasRows local,
  NasRows remote,
  NasConflictChoice? choice,
  List<NasRowConflict>? reviewed,
) {
  final result = <String, Map<String, NasRow>>{};
  final conflicts = <NasRowConflict>[];
  for (final table in {...base.keys, ...local.keys, ...remote.keys}) {
    final records = <String, NasRow>{};
    for (final id in {
      ...?base[table]?.keys,
      ...?local[table]?.keys,
      ...?remote[table]?.keys,
    }) {
      final previous = base[table]?[id];
      final here = local[table]?[id];
      final there = remote[table]?[id];
      final fields = _mergeFields(table, previous, here, there);
      final NasRow? resolved;
      if (_sameRow(here, there) || _sameRow(here, previous)) {
        resolved = there;
      } else if (_sameRow(there, previous)) {
        resolved = here;
      } else if (previous == null &&
          _sameInitialRecord(table, id, here, there)) {
        resolved = there;
      } else if (fields != null) {
        resolved = fields;
      } else {
        conflicts.add(NasRowConflict(table, id, here, there));
        resolved = choice == NasConflictChoice.keepLocal ? here : there;
      }
      if (resolved != null) records[id] = resolved;
    }
    if (records.isNotEmpty) result[table] = records;
  }
  if (conflicts.isNotEmpty &&
      (choice == null ||
          (reviewed != null &&
              conflicts.any((conflict) => !reviewed.any((prior) =>
                  prior.table == conflict.table &&
                  prior.id == conflict.id &&
                  _sameRow(prior.local, conflict.local) &&
                  _sameRow(prior.remote, conflict.remote)))))) {
    throw NasSyncConflict(conflicts);
  }
  return (result, conflicts.length);
}
