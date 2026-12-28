import 'package:drift/drift.dart' show TableUpdate;
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:budget/database/tables.dart' show FinanceDatabase;
import 'package:budget/lume/data_storage.dart';
import 'package:budget/lume/drive_backup.dart';
import 'package:budget/lume/nas_sync.dart';
import 'package:budget/lume/portable_preferences.dart';
import 'package:budget/lume/widget_channel.dart';
import 'package:budget/struct/settings.dart'
    show backupSettings, portablePreferenceWriter;
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

enum BackupDestination {
  local('No dispositivo'),
  nas('Servidor'),
  drive('Google Drive');

  const BackupDestination(this.label);
  final String label;
}

typedef DataBackup = ({
  String id,
  String name,
  int size,
  DateTime createdAt,
});

const _prefix = 'centavento.data.';
const _nasKey = _prefix + 'nas';
const _autoSyncKey = _prefix + 'automaticSync';
const _acceptServerConflictsKey = _prefix + 'acceptServerConflictsFor';
const _lastResolvedConflictsKey = _prefix + 'lastResolvedConflicts';
const _lastSyncKey = _prefix + 'lastSync';
const _lastRevisionKey = _prefix + 'lastRevision';
const _lastReceivedKey = _prefix + 'lastReceived';
const _lastSentKey = _prefix + 'lastSent';
const _destinationKey = _prefix + 'automaticBackup';
const _installationKey = _prefix + 'installation';
const _automaticCopies = 7;
const _backupInterval = Duration(hours: 24);
const _syncInterval = Duration(seconds: 30);
const _backupRetry = Duration(minutes: 15);

Future<void> _clearSyncStatus(SharedPreferences preferences) async {
  for (final key in const [
    _lastSyncKey,
    _lastRevisionKey,
    _lastReceivedKey,
    _lastSentKey,
    _lastResolvedConflictsKey,
  ]) {
    await preferences.remove(key);
  }
}

class FinanceDataService extends ChangeNotifier with WidgetsBindingObserver {
  FinanceDataService._(this._database, this._preferences, this.root,
      this._createSyncStore, DriveBackups? backups)
      : drive = backups ?? DriveBackups(_preferences),
        _portable = PortablePreferences(_database);

  static FinanceDataService? instance;
  static Future<({Directory root, RandomAccessFile lease})>? _startup;

  static Future<void> initialize(
    FinanceDatabase database,
    SharedPreferences preferences,
    Directory root, {
    DriveBackups? driveBackups,
    NasStore Function(NasConnection) createSyncStore = NasHttpStore.new,
  }) async {
    final service = FinanceDataService._(
        database, preferences, root, createSyncStore, driveBackups);
    await service._portable.initialize();
    instance = service;
    WidgetsBinding.instance.addObserver(service);
    service._changes = database.tableUpdates().listen(service._onLocalChange);
    service._resume();
  }

  static Future<Directory> prepareStartup(SharedPreferences preferences) async {
    return (await (_startup ??= _openDataDirectory(preferences))).root;
  }

  static Future<({Directory root, RandomAccessFile lease})> _openDataDirectory(
      SharedPreferences preferences) async {
    final root = await dataRoot();
    final lease = await File(p.join(root.path, 'session.lock'))
        .open(mode: FileMode.append);
    try {
      await lease.lock(FileLock.exclusive);
    } on FileSystemException {
      await lease.close();
      throw StateError('Feche a outra janela do Centavento e tente novamente.');
    }
    try {
      if (await installStagedRestore(root) != null) {
        await clearWidgetData(reset: true);
        if (Platform.isAndroid &&
            !await preferences.setBool(
                'centavento.smart.resetAfterRestore', true)) {
          throw StateError(
              'Não foi possível preparar a restauração no Android.');
        }
        await preferences.setBool(_autoSyncKey, false);
        await preferences.remove(_acceptServerConflictsKey);
        await _clearSyncStatus(preferences);
        await preferences.remove(_destinationKey);
        final saved = jsonDecode(preferences.getString('userSettings') ?? '{}')
            as Map<String, dynamic>;
        saved['databaseJustImported'] = true;
        await preferences.setString('userSettings', jsonEncode(saved));
        await finishStagedRestore(root);
      }
      return (root: root, lease: lease);
    } catch (_) {
      await lease.close();
      rethrow;
    }
  }

  final FinanceDatabase _database;
  final SharedPreferences _preferences;
  final Directory root;
  final DriveBackups drive;
  final NasStore Function(NasConnection) _createSyncStore;
  final PortablePreferences _portable;
  Directory get _local => Directory(p.join(root.path, 'backups'));

  Timer? _timer;
  Timer? _localSyncTimer;
  StreamSubscription<Set<TableUpdate>>? _changes;
  bool _active = false;
  bool busy = false;
  bool restorePending = false;
  bool _restartAfterErase = false;
  String? error;
  NasSyncConflict? conflict;
  DateTime? _lastSyncAttempt;
  DateTime? _lastBackupAttempt;

  NasConnection? get connection {
    final stored = _preferences.getString(_nasKey);
    if (stored == null) return null;
    try {
      final config = jsonDecode(stored) as Map<String, dynamic>;
      return NasConnection(Uri.parse(config['endpoint'] as String),
          token: config['token'] as String,
          fingerprint: config['fingerprint'] as String);
    } catch (_) {
      return null;
    }
  }

  bool get automaticSync => _preferences.getBool(_autoSyncKey) ?? false;

  bool get acceptServerConflicts {
    final replica = connection?.replicaKey;
    return replica != null &&
        _preferences.getString(_acceptServerConflictsKey) == replica;
  }

  BackupDestination? get automaticBackup {
    final selected = _preferences.getString(_destinationKey);
    for (final destination in BackupDestination.values) {
      if (destination.name == selected) return destination;
    }
    return null;
  }

  bool available(BackupDestination destination) => switch (destination) {
        BackupDestination.local => true,
        BackupDestination.nas => connection != null,
        BackupDestination.drive => drive.ready,
      };

  DateTime? get lastSync => _date(_lastSyncKey);
  int? get lastRevision => _preferences.getInt(_lastRevisionKey);
  int get lastReceived => _preferences.getInt(_lastReceivedKey) ?? 0;
  int get lastSent => _preferences.getInt(_lastSentKey) ?? 0;
  int get lastResolvedConflicts =>
      _preferences.getInt(_lastResolvedConflictsKey) ?? 0;

  DateTime? lastBackup(BackupDestination destination) =>
      _date(_prefix + 'lastBackup.' + destination.name);

  DateTime? _date(String key) {
    return DateTime.tryParse(_preferences.getString(key) ?? '')?.toLocal();
  }

  Future<void> connectNas(NasConnection setting) async {
    await _run(() async {
      final store = _createSyncStore(setting);
      try {
        await store.fetchState();
      } finally {
        if (store is NasHttpStore) store.close();
      }
      if (connection?.replicaKey != setting.replicaKey) {
        await _preferences.remove(_acceptServerConflictsKey);
        await _preferences.setBool(_autoSyncKey, true);
        await _clearSyncStatus(_preferences);
        conflict = null;
      }
      await _preferences.setString(
          _nasKey,
          jsonEncode({
            'endpoint': setting.endpoint.toString(),
            'token': setting.token,
            'fingerprint': setting.fingerprint,
          }));
    });
    _lastSyncAttempt = null;
    unawaited(_tick());
  }

  Future<void> disconnectNas() => _run(() async {
        await _preferences.setBool(_autoSyncKey, false);
        await _preferences.remove(_acceptServerConflictsKey);
        await _clearSyncStatus(_preferences);
        if (automaticBackup == BackupDestination.nas) {
          await _preferences.remove(_destinationKey);
        }
        await _preferences.remove(_nasKey);
        conflict = null;
      });

  Future<void> connectDrive({String? desktopClientJson}) =>
      _run(() => drive.connect(desktopClientJson: desktopClientJson));

  Future<void> disconnectDrive() => _run(() async {
        await drive.disconnect();
        if (automaticBackup == BackupDestination.drive) {
          await _preferences.remove(_destinationKey);
        }
      });

  Future<void> setAutomaticSync(bool enabled) async {
    if (enabled && connection == null) return;
    await _preferences.setBool(_autoSyncKey, enabled);
    _lastSyncAttempt = null;
    notifyListeners();
    unawaited(_tick());
  }

  Future<void> setAcceptServerConflicts(bool enabled) async {
    await _run(() async {
      final replica = connection?.replicaKey;
      if (replica == null) throw StateError('Conecte seu servidor primeiro.');
      if (!enabled) {
        if (!await _preferences.remove(_acceptServerConflictsKey)) {
          throw StateError(
              'Não foi possível salvar a preferência de sincronização.');
        }
      } else {
        try {
          if (!await _preferences.setString(
              _acceptServerConflictsKey, replica)) {
            throw StateError(
                'Não foi possível salvar a preferência de sincronização.');
          }
        } catch (_) {
          await _preferences.remove(_acceptServerConflictsKey);
          rethrow;
        }
      }
    });
    if (enabled && conflict != null) {
      _lastSyncAttempt = null;
      unawaited(_tick());
    }
  }

  Future<void> setAutomaticBackup(BackupDestination? destination) async {
    if (destination == null) {
      await _preferences.remove(_destinationKey);
    } else {
      if (!available(destination)) return;
      await _preferences.setString(_destinationKey, destination.name);
    }
    _lastBackupAttempt = null;
    notifyListeners();
    unawaited(_tick());
  }

  Future<NasSyncResult> sync({NasConflictChoice? choice}) => _run(() async {
        final config = connection;
        if (config == null) throw StateError('Conecte seu servidor primeiro.');
        final client = _createSyncStore(config);
        _lastSyncAttempt = DateTime.now();
        try {
          final result = await NasSynchronizer(
            _database,
            client,
            replicaKey: config.replicaKey,
            portablePreferenceKeys: portablePreferenceKeys,
          ).synchronize(
            conflictChoice: choice,
            reviewedConflicts:
                choice == null ? null : conflict?.conflicts ?? const [],
            acceptServerConflicts: acceptServerConflicts,
          );
          conflict = null;
          await _portable.apply();
          await _preferences.setInt(_lastRevisionKey, result.revision);
          await _preferences.setInt(_lastReceivedKey, result.downloaded);
          await _preferences.setInt(_lastSentKey, result.uploaded);
          await _preferences.setInt(
              _lastResolvedConflictsKey, result.automaticallyResolved);
          await _preferences.setString(
              _lastSyncKey, DateTime.now().toUtc().toIso8601String());
          return result;
        } on NasSyncConflict catch (next) {
          conflict = next;
          rethrow;
        } finally {
          if (client is NasHttpStore) client.close();
        }
      });

  Future<DataBackup> makeBackup(BackupDestination destination,
          {bool automatic = false}) =>
      _run(() async {
        _lastBackupAttempt = DateTime.now();
        final id = const Uuid().v4();
        final date = DateTime.now().toUtc();
        final stamp =
            date.toIso8601String().replaceAll(':', '-').split('.').first;
        final prefix = automatic
            ? 'centavento-auto-' + await _installationId() + '-'
            : 'centavento-';
        final name = prefix + stamp + '-' + id.substring(0, 8) + '.sqlite';
        final folder = destination == BackupDestination.local
            ? await _local.create(recursive: true)
            : await root.createTemp('backup-envio-');
        try {
          await backupSettings();
          final file = await createDataSnapshot(_database, folder, name);
          final size = await file.length();
          switch (destination) {
            case BackupDestination.local:
              if (automatic) await _pruneLocal(prefix);
            case BackupDestination.nas:
              await _withNas((api) async {
                await api.uploadBackup(id, file, name: name);
                if (automatic) await _pruneNas(api, prefix);
              });
            case BackupDestination.drive:
              await drive.upload(name, file);
              if (automatic) await drive.prune(prefix, _automaticCopies);
          }
          await _preferences.setString(
              _prefix + 'lastBackup.' + destination.name,
              date.toIso8601String());
          return (id: id, name: name, size: size, createdAt: date);
        } finally {
          if (destination != BackupDestination.local) {
            await folder.delete(recursive: true);
          }
        }
      });

  /// Android's document picker only accepts snapshots from the backup folder.
  /// Keep the temporary file out of the history after export or cancellation.
  Future<bool> saveLocalAs(Future<bool> Function(File, String) save) =>
      _run(() async {
        final folder = await _local.create(recursive: true);
        final date = DateTime.now().toUtc();
        final stamp =
            date.toIso8601String().replaceAll(':', '-').split('.').first;
        final name =
            'centavento-$stamp-${const Uuid().v4().substring(0, 8)}.sqlite';
        await backupSettings();
        final file = await createDataSnapshot(_database, folder, name);
        try {
          if (!await save(file, name)) return false;
          await _preferences.setString(
              _prefix + 'lastBackup.local', date.toIso8601String());
          return true;
        } finally {
          if (await file.exists()) await file.delete();
        }
      });

  Future<String> _installationId() async {
    final existing = _preferences.getString(_installationKey);
    if (existing != null) return existing;
    final id = const Uuid().v4().split('-').first;
    await _preferences.setString(_installationKey, id);
    return id;
  }

  Future<void> _pruneLocal(String prefix) async {
    try {
      final automatic = (await _listLocal())
          .where((backup) => backup.name.startsWith(prefix))
          .skip(_automaticCopies);
      for (final backup in automatic) {
        await localFile(backup.name).delete();
      }
    } on FileSystemException {
      // The completed backup is usable even when pruning fails.
    }
  }

  Future<void> _pruneNas(NasHttpStore api, String prefix) async {
    try {
      final automatic = (await api.listBackups())
          .where((backup) => backup.name.startsWith(prefix))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      for (final backup in automatic.skip(_automaticCopies)) {
        await api.deleteBackup(backup.id);
      }
    } on NasSyncError {
      // Try again after the next successful upload.
    }
  }

  Future<void> deleteBackup(BackupDestination destination, DataBackup backup) =>
      _run(() async {
        switch (destination) {
          case BackupDestination.local:
            await localFile(backup.name).delete();
          case BackupDestination.nas:
            await _withNas((api) => api.deleteBackup(backup.id));
          case BackupDestination.drive:
            await drive.delete(backup.id);
        }
      });
  File localFile(String name) {
    if (!RegExp(r'^centavento-[A-Za-z0-9._-]+\.sqlite$').hasMatch(name)) {
      throw const FormatException('Nome de backup inválido.');
    }
    return File(p.join(_local.path, name));
  }

  Future<List<DataBackup>> _listLocal() async {
    if (!await _local.exists()) return [];
    final items = <DataBackup>[];
    await for (final entry in _local.list(followLinks: false)) {
      final name = p.basename(entry.path);
      if (entry is File &&
          RegExp(r'^centavento-[A-Za-z0-9._-]+\.sqlite$').hasMatch(name)) {
        final stat = await entry.stat();
        items.add(
            (id: name, name: name, size: stat.size, createdAt: stat.modified));
      }
    }
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  Future<List<DataBackup>> listBackups(BackupDestination destination) => _run(
        () => switch (destination) {
          BackupDestination.local => _listLocal(),
          BackupDestination.nas =>
            _withNas((api) async => (await api.listBackups())
                .map((item) => (
                      id: item.id,
                      name: item.name,
                      size: item.size,
                      createdAt: item.createdAt,
                    ))
                .toList()),
          BackupDestination.drive => drive.list(),
        },
      );

  Future<void> restore(BackupDestination destination, DataBackup backup) =>
      _run(() async {
        if (destination == BackupDestination.local) {
          await _stage(localFile(backup.name));
          return;
        }
        final temp = await root.createTemp('backup-download-');
        final file = File(p.join(temp.path, 'copia.sqlite'));
        try {
          if (destination == BackupDestination.nas) {
            await _withNas((api) => api.downloadBackup(backup.id, file));
          } else {
            await drive.download(backup.id, backup.size, file);
          }
          await _stage(file);
        } finally {
          await temp.delete(recursive: true);
        }
      });

  Future<void> restoreFile(File file) => _run(() => _stage(file));

  Future<void> eraseLocalData({
    Future<void> Function()? stopDeviceAutomation,
  }) =>
      _run(() async {
        await stopDeviceAutomation?.call();
        await clearWidgetData(reset: true);
        // Turn off the connection before touching the database. The exclusive
        // operation also rejects the erase while a sync is already in flight.
        if (!await _preferences.setBool(_autoSyncKey, false) ||
            !await _preferences.remove(_nasKey)) {
          throw StateError('Não foi possível desconectar este dispositivo.');
        }
        _timer?.cancel();
        _timer = null;
        _localSyncTimer?.cancel();
        _active = false;
        conflict = null;
        await _clearSyncStatus(_preferences);
        await _database.transaction(() async {
          await _database.customStatement('PRAGMA defer_foreign_keys = ON');
          const privateTables = [
            'centavento_attachments',
            'centavento_nas_state',
            'centavento_portable_preferences',
          ];
          final existing = await _database
              .customSelect(
                "SELECT name FROM sqlite_schema WHERE type = 'table'",
              )
              .get();
          final names = existing.map((row) => row.read<String>('name')).toSet();
          for (final table in privateTables) {
            if (names.contains(table)) {
              await _database.customStatement('DELETE FROM $table');
            }
          }
          await _database.deleteEverything();
        });
        if (!await _preferences.clear()) {
          throw StateError('Não foi possível apagar as preferências locais.');
        }
        _restartAfterErase = true;
      });

  Future<void> _stage(File file) async {
    final size = await file.length();
    if (size < 100 || size > maxBackupBytes) {
      throw const FormatException(
          'O arquivo de backup tem um tamanho inválido.');
    }
    await stageDataRestore(file, root, beforeArm: () async {
      await backupSettings();
      final folder = await _local.create(recursive: true);
      final stamp =
          DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
      final name = 'centavento-anterior-' +
          stamp +
          '-' +
          const Uuid().v4().substring(0, 8) +
          '.sqlite';
      await createDataSnapshot(_database, folder, name);
    });
    restorePending = true;
    await clearWidgetData(reset: true);
    await _preferences.setBool(_autoSyncKey, false);
  }

  Future<T> _withNas<T>(Future<T> Function(NasHttpStore) action) async {
    final config = connection;
    if (config == null) throw StateError('Conecte seu servidor primeiro.');
    final api = NasHttpStore(config);
    try {
      return await action(api);
    } finally {
      api.close();
    }
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    if (busy) throw StateError('Já existe uma operação de dados em andamento.');
    if (_restartAfterErase) {
      throw StateError('Feche e reabra o Centavento para concluir a limpeza.');
    }
    if (restorePending) {
      throw StateError(
          'Feche e reabra o Centavento para aplicar a restauração.');
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      return await action();
    } on NasSyncConflict {
      rethrow;
    } catch (exception) {
      error = dataErrorMessage(exception);
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void _resume() {
    if (_restartAfterErase) return;
    _active = true;
    _lastSyncAttempt = null;
    _timer ??=
        Timer.periodic(const Duration(seconds: 15), (_) => unawaited(_tick()));
    unawaited(_tick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resume();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _active = false;
      _timer?.cancel();
      _timer = null;
      _localSyncTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _active = false;
    _timer?.cancel();
    _localSyncTimer?.cancel();
    if (_changes case final changes?) unawaited(changes.cancel());
    WidgetsBinding.instance.removeObserver(this);
    if (identical(instance, this)) {
      instance = null;
      portablePreferenceWriter = null;
    }
    super.dispose();
  }

  void _onLocalChange(Set<TableUpdate> updates) {
    if (!_active ||
        busy ||
        !automaticSync ||
        (conflict != null && !acceptServerConflicts) ||
        !updates.any((update) => update.table != 'app_settings')) {
      return;
    }
    _localSyncTimer?.cancel();
    _localSyncTimer = Timer(const Duration(seconds: 3), () {
      if (_active &&
          !busy &&
          automaticSync &&
          (conflict == null || acceptServerConflicts)) {
        _lastSyncAttempt = null;
        unawaited(_tick());
      }
    });
  }

  Future<void> _tick() async {
    if (!_active || busy || restorePending) return;
    final now = DateTime.now();
    final target = automaticBackup;
    if (target != null &&
        available(target) &&
        _elapsed(now, lastBackup(target), _backupInterval) &&
        _elapsed(now, _lastBackupAttempt, _backupRetry)) {
      try {
        await makeBackup(target, automatic: true);
      } catch (_) {
        // The status is visible in the data settings and the next retry is timed.
      }
      return;
    }
    if (automaticSync &&
        connection != null &&
        (conflict == null || acceptServerConflicts) &&
        _elapsed(now, _lastSyncAttempt, _syncInterval)) {
      try {
        await sync();
      } catch (_) {
        // The status is visible in the data settings.
      }
    }
  }

  bool _elapsed(DateTime now, DateTime? previous, Duration interval) =>
      previous == null || now.difference(previous) >= interval;
}

String dataErrorMessage(Object error) => switch (error) {
      NasSyncError(:final message) => message,
      FormatException(:final message) => message,
      StateError(:final message) => message.toString(),
      TimeoutException() =>
        'O serviço demorou para responder. Tente novamente.',
      FileSystemException() =>
        'Não foi possível abrir ou gravar o arquivo. Confira o espaço e as permissões.',
      _ =>
        'Não foi possível concluir a operação. Confira a configuração e tente novamente.',
    };
