import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:budget/database/tables.dart'
    show FinanceDatabase, schemaVersionGlobal;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

const maxBackupBytes = 512 * 1024 * 1024;
const _sqliteHeader = 'SQLite format 3\x00';

Future<Directory> dataRoot() async {
  final support = await getApplicationSupportDirectory();
  return Directory(p.join(support.path, 'lume')).create(recursive: true);
}

File pendingMarker(Directory root) => File(p.join(root.path, 'restore-ready'));

Future<File> createDataSnapshot(
    FinanceDatabase database, Directory directory, String name) async {
  final target = File(p.join(directory.path, name));
  final partial =
      File(p.join(directory.path, '.snapshot-' + const Uuid().v4()));
  try {
    await database.customStatement('VACUUM INTO ?', [partial.path]);
    final path = partial.path;
    final version = schemaVersionGlobal;
    await Isolate.run(() => _prepareSnapshot(path, version));
    return await partial.rename(target.path);
  } finally {
    if (await partial.exists()) await partial.delete();
  }
}

void _prepareSnapshot(String path, int version) {
  _validateSnapshot(path, version);
  final snapshot = sqlite3.open(path);
  try {
    snapshot.execute('PRAGMA trusted_schema = OFF');
    final internalTables =
        snapshot.select("SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name GLOB 'centavento_nas_*'");
    if (internalTables.isEmpty) return;
    snapshot.execute('PRAGMA secure_delete = ON');
    for (final table in internalTables) {
      final name = table['name'] as String;
      snapshot.execute('DROP TABLE "' + name.replaceAll('"', '""') + '"');
    }
    snapshot.execute('VACUUM');
  } finally {
    snapshot.dispose();
  }
}

void _validateSnapshot(String path, int supportedVersion) {
  final source = File(path);
  final size = source.lengthSync();
  if (size < 100 || size > maxBackupBytes) {
    throw const FormatException('O arquivo de backup tem um tamanho inválido.');
  }
  final handle = source.openSync();
  try {
    if (latin1.decode(handle.readSync(16)) != _sqliteHeader) {
      throw const FormatException(
          'O arquivo selecionado precisa ser um backup SQLite.');
    }
  } finally {
    handle.closeSync();
  }
  Database? snapshot;
  try {
    snapshot = sqlite3.open(path, mode: OpenMode.readOnly);
    snapshot.execute('PRAGMA trusted_schema = OFF');
    final version =
        snapshot.select('PRAGMA user_version').single.values.single as int;
    if (version > supportedVersion) {
      throw const FormatException(
          'Atualize o Centavento para abrir este backup.');
    }
    // These columns are shared by the old schemas and the current ledger.
    // A primary-key-only table can still pass SQLite's integrity check but
    // cannot be opened as a Centavento backup after it replaces the ledger.
    const tables = {
      'transactions': (
        'transaction_pk',
        {'name', 'amount', 'note', 'wallet_fk', 'category_fk', 'date_created'},
      ),
      'categories': ('category_pk', {'name'}),
      'wallets': ('wallet_pk', {'name'}),
    };
    for (final table in tables.entries) {
      final columns = snapshot.select('PRAGMA table_info(${table.key})');
      final (key, requiredColumns) = table.value;
      if (!columns
              .any((column) => column['name'] == key && column['pk'] == 1) ||
          !{for (final column in columns) column['name']}
              .containsAll(requiredColumns)) {
        throw const FormatException(
            'A estrutura do arquivo é incompatível com o Centavento.');
      }
    }
    final results = snapshot.select('PRAGMA quick_check(1)');
    if (results.length != 1 || results.single.values.single != 'ok') {
      throw const FormatException('O backup está corrompido.');
    }
  } on SqliteException {
    throw const FormatException('O backup está corrompido.');
  } finally {
    snapshot?.dispose();
  }
}

/// Write alongside the destination first so a failed copy preserves any
/// existing file. Never let a picker replace files in the live data folder.
Future<void> exportDataSnapshot(
    File source, Directory root, File target) async {
  final dir = await target.parent.resolveSymbolicLinks();
  final data = await root.resolveSymbolicLinks();
  if (p.equals(dir, data) || p.isWithin(data, dir)) {
    throw const FormatException(
        'Escolha uma pasta fora da área de dados do Centavento.');
  }
  final temp = File(p.join(dir, '.centavento-' + const Uuid().v4()));
  final output = p.join(dir, p.basename(target.path));
  try {
    await source.copy(temp.path);
    if (await temp.length() != await source.length()) {
      throw const FormatException('Não foi possível salvar a cópia completa.');
    }
    await temp.rename(output);
  } finally {
    if (await temp.exists()) await temp.delete();
  }
}

Future<void> stageDataRestore(File source, Directory root,
    {Future<void> Function()? beforeArm}) async {
  if (await pendingMarker(root).exists()) {
    throw StateError(
        'Já existe uma restauração aguardando a reabertura do aplicativo.');
  }
  final staging = await root.createTemp('restauracao-');
  try {
    final path =
        (await source.copy(p.join(staging.path, 'incoming.sqlite'))).path;
    final version = schemaVersionGlobal;
    await Isolate.run(() => _prepareSnapshot(path, version));
    await beforeArm?.call();
    final marker = File(p.join(staging.path, 'marker'));
    await marker.writeAsString(p.basename(staging.path), flush: true);
    await marker.rename(pendingMarker(root).path);
  } catch (_) {
    await staging.delete(recursive: true);
    rethrow;
  }
}

/// Call before opening any Drift connection. The marker remains in place until
/// settings are marked for import, so a process interruption can be retried.
Future<Directory?> installStagedRestore(Directory root) async {
  final marker = pendingMarker(root);
  if (!await marker.exists()) return null;
  final name = await marker.readAsString();
  if (!RegExp(r'^restauracao-[A-Za-z0-9_-]+$').hasMatch(name)) {
    throw const FormatException(
        'A restauração pendente tem um identificador inválido.');
  }
  final staging = Directory(p.join(root.path, name));
  final incoming = File(p.join(staging.path, 'incoming.sqlite'));
  final active = File(p.join(root.path, 'db.sqlite'));
  if (await incoming.exists()) {
    final previous = await Directory(p.join(staging.path, 'anterior')).create();
    for (final suffix in ['-wal', '-shm', '-journal', '']) {
      final original = File(active.path + suffix);
      final retained = File(p.join(previous.path, 'db.sqlite' + suffix));
      if (await original.exists() && !await retained.exists()) {
        await original.rename(retained.path);
      }
    }
    await incoming.rename(active.path);
  }
  if (!await active.exists()) {
    throw StateError(
        'Não foi possível localizar o banco da restauração pendente.');
  }
  return staging;
}

Future<void> finishStagedRestore(Directory root) =>
    pendingMarker(root).delete();

Future<void> retainUnreadableLedger(Directory root) async {
  final active = File(p.join(root.path, 'db.sqlite'));
  final recovery = await root.createTemp('banco-anterior-');
  final moved = <(File, String)>[];
  try {
    for (final suffix in ['-wal', '-shm', '-journal', '']) {
      final source = File(active.path + suffix);
      if (!await source.exists()) continue;
      final saved =
          await source.rename(p.join(recovery.path, 'db.sqlite$suffix'));
      moved.add((saved, source.path));
    }
    if (moved.isEmpty) await recovery.delete();
  } catch (_) {
    for (final (saved, original) in moved.reversed) {
      await saved.rename(original);
    }
    if (await recovery.exists()) await recovery.delete();
    rethrow;
  }
}
