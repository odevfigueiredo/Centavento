import 'dart:io';
import 'dart:typed_data';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/attachment_store.dart';
import 'package:budget/lume/data_storage.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

const _transactionId = 'launch-1';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('centavento-backup-test-');
  });

  tearDown(() async {
    await root.delete(recursive: true);
  });

  test(
      'exporta para o destino escolhido e restaura sem sobrescrever a base ativa',
      () async {
    final data = await Directory(p.join(root.path, 'dados')).create();
    final folder =
        await Directory(p.join(root.path, 'pasta escolhida')).create();
    final active = File(p.join(data.path, 'db.sqlite'));
    final snapshot = File(p.join(data.path, 'copia.sqlite'));
    final external = File(p.join(folder.path, 'minha cópia.sqlite'));
    await _writeFixture(active, 'Atual');
    await _writeFixture(snapshot, 'Externo');
    await external.writeAsString('anterior');
    await expectLater(
        exportDataSnapshot(snapshot, data, active), throwsFormatException);
    await exportDataSnapshot(snapshot, data, external);
    expect(_transactionName(active), 'Atual');
    expect(_transactionName(external), 'Externo');
    expect(await folder.list().length, 1);
    await stageDataRestore(external, data);
    expect(_transactionName(active), 'Atual');
    await installStagedRestore(data);
    expect(_transactionName(active), 'Externo');
    expect(_transactionName(external), 'Externo');
  });

  test('backup guarda o anexo e remove o estado NAS da cópia', () async {
    final database = FinanceDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await _seed(database, 'Internet');
    final file = AttachmentFile.fromBytes(
      'Recibo.txt',
      Uint8List.fromList([0, 1, 13, 127, 254, 255]),
    );
    final attachments = AttachmentStore(database);
    await database.transaction(() => attachments.apply(
          _transactionId,
          added: [file],
          removed: [],
        ));
    await database.customStatement('''
      CREATE TABLE centavento_nas_state (
        replica_key TEXT PRIMARY KEY,
        revision INTEGER NOT NULL,
        rows_json TEXT NOT NULL
      )
      ''');
    await database.customStatement(
      'INSERT INTO centavento_nas_state VALUES (?, ?, ?)',
      ['local-nas', 19, '{"transactions":{}}'],
    );

    final snapshot = await createDataSnapshot(database, root, 'copia.sqlite');
    expect(_transactionName(snapshot), 'Internet');
    _read(snapshot, (copy) {
      expect(copy.select('PRAGMA quick_check').single.values.single, 'ok');
      final attachment =
          copy.select('SELECT * FROM centavento_attachments').single;
      expect(attachment['transaction_id'], _transactionId);
      expect(attachment['file_name'], 'Recibo.txt');
      expect(attachment['sha256'], file.info.sha256);
      expect(attachment['content'], orderedEquals(file.content));
      expect(
        copy.select(
            "SELECT name FROM sqlite_master WHERE name = 'centavento_nas_state'"),
        isEmpty,
      );
    });
    expect(
      (await database
              .customSelect('SELECT revision FROM centavento_nas_state')
              .getSingle())
          .read<int>('revision'),
      19,
    );
    expect(await attachments.read(_transactionId, file.info),
        orderedEquals(file.content));
  });

  test('arquivo inválido e backup futuro deixam o banco ativo intacto',
      () async {
    final active = File(p.join(root.path, 'db.sqlite'));
    await _writeFixture(active, 'Lançamento atual');
    final before = await active.readAsBytes();

    final invalid = File(p.join(root.path, 'invalido.sqlite'));
    await invalid.writeAsBytes(Uint8List(256));
    await expectLater(stageDataRestore(invalid, root), throwsFormatException);

    final incompatible = File(p.join(root.path, 'outro.sqlite'));
    final otherDb = sqlite3.open(incompatible.path);
    try {
      otherDb.execute('CREATE TABLE transactions (id TEXT PRIMARY KEY)');
    } finally {
      otherDb.dispose();
    }
    await expectLater(
        stageDataRestore(incompatible, root), throwsFormatException);

    final incomplete = File(p.join(root.path, 'incompleto.sqlite'));
    final incompleteDb = sqlite3.open(incomplete.path);
    try {
      incompleteDb.execute('''
        CREATE TABLE transactions (transaction_pk TEXT PRIMARY KEY);
        CREATE TABLE categories (category_pk TEXT PRIMARY KEY, name TEXT);
        CREATE TABLE wallets (wallet_pk TEXT PRIMARY KEY, name TEXT);
        PRAGMA user_version = $schemaVersionGlobal;
      ''');
      expect(
          incompleteDb.select('PRAGMA quick_check').single.values.single, 'ok');
    } finally {
      incompleteDb.dispose();
    }
    await expectLater(
        stageDataRestore(incomplete, root), throwsFormatException);

    final newer = File(p.join(root.path, 'futuro.sqlite'));
    await active.copy(newer.path);
    final newerDb = sqlite3.open(newer.path);
    try {
      final unsupportedVersion = schemaVersionGlobal + 1;
      newerDb.execute('PRAGMA user_version = $unsupportedVersion');
    } finally {
      newerDb.dispose();
    }
    await expectLater(stageDataRestore(newer, root), throwsFormatException);

    expect(await pendingMarker(root).exists(), isFalse);
    expect(
        await root.list().where((entry) => entry is Directory).isEmpty, isTrue);
    expect(await installStagedRestore(root), isNull);
    expect(await active.readAsBytes(), orderedEquals(before));
    expect(_transactionName(active), 'Lançamento atual');
  });

  test('a restauração mantém o banco anterior e pode retomar até concluir',
      () async {
    final active = File(p.join(root.path, 'db.sqlite'));
    final backup = File(p.join(root.path, 'escolhido.sqlite'));
    await _writeFixture(active, 'Antes de restaurar');
    await _writeFixture(backup, 'No backup');
    final activeBefore = await active.readAsBytes();
    final backupBefore = await backup.readAsBytes();

    await stageDataRestore(backup, root);
    expect(await pendingMarker(root).exists(), isTrue);
    expect(await active.readAsBytes(), orderedEquals(activeBefore));
    await expectLater(stageDataRestore(backup, root), throwsStateError);

    final installed = (await installStagedRestore(root))!;
    final retained = File(p.join(installed.path, 'anterior', 'db.sqlite'));
    expect(await retained.readAsBytes(), orderedEquals(activeBefore));
    expect(await backup.readAsBytes(), orderedEquals(backupBefore));
    expect(_transactionName(active), 'No backup');
    expect(await pendingMarker(root).exists(), isTrue);

    final activeAfterInstall = await active.readAsBytes();
    expect((await installStagedRestore(root))?.path, installed.path);
    expect(await active.readAsBytes(), orderedEquals(activeAfterInstall));
    expect(await retained.readAsBytes(), orderedEquals(activeBefore));

    await finishStagedRestore(root);
    expect(await pendingMarker(root).exists(), isFalse);
    expect(await installStagedRestore(root), isNull);
    expect(_transactionName(active), 'No backup');
    expect(_transactionName(retained), 'Antes de restaurar');
  });

  test('a recuperação guarda o SQLite danificado e seus arquivos auxiliares',
      () async {
    final active = File(p.join(root.path, 'db.sqlite'));
    final journal = File(active.path + '-wal');
    await active.writeAsString('SQLite de demonstração danificado');
    await journal.writeAsString('WAL de demonstração');

    await retainUnreadableLedger(root);

    expect(await active.exists(), isFalse);
    expect(await journal.exists(), isFalse);
    final retained =
        await root.list().where((item) => item is Directory).single;
    expect(await File(p.join(retained.path, 'db.sqlite')).readAsString(),
        'SQLite de demonstração danificado');
    expect(await File(p.join(retained.path, 'db.sqlite-wal')).readAsString(),
        'WAL de demonstração');
  });
}

Future<void> _seed(FinanceDatabase db, String transactionName) async {
  await db.into(db.wallets).insert(WalletsCompanion.insert(
        walletPk: const Value('0'),
        name: 'Conta teste',
        order: 0,
      ));
  await db.into(db.categories).insert(CategoriesCompanion.insert(
        categoryPk: const Value('servicos'),
        name: 'Serviços',
        order: 0,
      ));
  await db.into(db.transactions).insert(TransactionsCompanion.insert(
        transactionPk: const Value(_transactionId),
        name: transactionName,
        amount: -5900.0,
        note: '',
        categoryFk: 'servicos',
      ));
}

Future<void> _writeFixture(File file, String transactionName) async {
  final db = FinanceDatabase(NativeDatabase(file));
  try {
    await _seed(db, transactionName);
  } finally {
    await db.close();
  }
}

T _read<T>(File file, T Function(Database) callback) {
  final database = sqlite3.open(file.path, mode: OpenMode.readOnly);
  try {
    return callback(database);
  } finally {
    database.dispose();
  }
}

String _transactionName(File file) => _read(
      file,
      (database) => database
          .select('SELECT name FROM transactions')
          .single['name'] as String,
    );
