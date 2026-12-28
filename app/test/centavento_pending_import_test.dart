import 'dart:io';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/ledger_csv.dart';
import 'package:budget/lume/import_service.dart';
import 'package:budget/lume/pending_backup_import.dart';
import 'package:csv/csv.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('legacy paid CSV and explicit pending reimport share a stable ID',
      () async {
    final temporary = await Directory.systemTemp.createTemp('csv-pending-');
    addTearDown(() => temporary.delete(recursive: true));
    final database = FinanceDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final parser = LedgerCsvParser();
    final service = LumeImportService(database);
    final historicalFile = _csv();
    final historical = parser.parse(historicalFile);
    expect(historical.canImport, isTrue);
    expect(historical.pendingCount, 0);
    expect(historical.missingStatusCount, 1);
    final inserted = await service.import(historical, historicalFile,
        receiptDirectory: temporary);
    expect(inserted.inserted, 1);

    final pendingFile =
        _csv(optional: {'situação': 'Por vir', 'vencimento': '2027-01-08'});
    final pending = parser.parse(pendingFile);
    expect(pending.canImport, isTrue);
    expect(pending.pendingCount, 1);
    expect(pending.lastDate, DateTime(2027, 1, 8));
    expect(pending.rows.single.id, historical.rows.single.id);

    final skipped =
        await service.import(pending, pendingFile, receiptDirectory: temporary);
    expect(skipped.skipped, 1);
    expect((await database.select(database.transactions).getSingle()).paid,
        isTrue);

    final repaired = await service.import(pending, pendingFile,
        receiptDirectory: temporary, repairLegacyPending: true);
    expect(repaired.repairedPending, 1);
    expect(repaired.inserted, 0);
    final record = await database.select(database.transactions).getSingle();
    expect(record.paid, isFalse);
    expect(record.originalDateDue, DateTime(2027, 1, 8));
    expect(record.dateCreated, DateTime(2027, 1, 8));
    final repeated = await service.import(pending, pendingFile,
        receiptDirectory: temporary, repairLegacyPending: true);
    expect(repeated.repairedPending, 0);
    expect(repeated.skipped, 1);
  });

  test('CSV aliases reject conflicting status and accept plain upcoming', () {
    final parser = LedgerCsvParser();
    final plain = parser.parse(
      _csv(type: 'upcoming', optional: {
        'status': 'pending',
        'due_date': '2027-02-08',
      }),
    );
    expect(plain.canImport, isTrue);
    expect(plain.pendingCount, 1);
    expect(plain.rows.single.type, 'TransactionSpecialType.upcoming');
    expect(plain.lastDate, DateTime(2027, 2, 8));
    final conflict = parser.parse(
      _csv(optional: {'paid': 'true', 'status': 'pending'}),
    );
    expect(conflict.canImport, isFalse);
    expect(conflict.errors.single, contains('valores diferentes'));
  });

  test('restores real pending dates from SQLite without replacing the ledger',
      () async {
    final temporary = await Directory.systemTemp.createTemp('backup-pending-');
    addTearDown(() => temporary.delete(recursive: true));
    final backupFile = File('${temporary.path}/origem.sql');
    final source = FinanceDatabase(NativeDatabase(backupFile));
    try {
      await _seedNative(source);
    } finally {
      await source.close();
    }
    final bytes = await backupFile.readAsBytes();

    final database = FinanceDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final csv = _csv();
    final parse = LedgerCsvParser();
    final service = LumeImportService(database);
    await service.import(parse.parse(csv), csv, receiptDirectory: temporary);
    final preview = await readPendingBackup(backupFile);
    expect(preview.canImport, isTrue);
    expect(preview.pendingCount, 2);
    expect(preview.lastDate, DateTime(2027, 12, 12));
    final inserted = await service.importPendingBackup(preview);
    expect(inserted.inserted, 2);

    final txns = await (database.select(database.transactions)
          ..orderBy([(t) => OrderingTerm.asc(t.dateCreated)]))
        .get();
    expect(txns, hasLength(3));
    expect(txns.map((t) => t.paid), [false, true, false]);
    expect(txns.first.dateCreated, DateTime(2026, 1, 12));
    expect(txns.last.dateCreated, DateTime(2027, 12, 12));
    expect(txns.last.originalDateDue, DateTime(2027, 12, 9));
    expect(txns.last.note, 'Teste do backup');

    final category = await (database.select(database.categories)
          ..where((t) => t.categoryPk.equals(txns.last.subCategoryFk!)))
        .getSingle();
    expect(category.colour, '0xff2468ac');
    expect(category.iconName, 'internet.png');

    await (database.update(database.transactions)
          ..where((t) => t.transactionPk.equals(txns.last.transactionPk)))
        .write(const TransactionsCompanion(paid: Value(true)));
    final repeated = await service.importPendingBackup(preview);
    expect(repeated.skipped, 2);
    expect(repeated.inserted, 0);
    final persisted = await (database.select(database.transactions)
          ..where((t) => t.transactionPk.equals(txns.last.transactionPk)))
        .getSingle();
    expect(persisted.paid, isTrue);
    expect(await backupFile.readAsBytes(), bytes);
  });
}

String _csv({
  String type = 'TransactionSpecialType.upcoming',
  Map<String, String> optional = const {},
}) {
  return const ListToCsvConverter().convert([
    [...ledgerCsvHeaders, ...optional.keys],
    [
      'Conta teste',
      '-25.00',
      'BRL',
      'Cobrança de demonstração',
      'Nota',
      '2026-12-04',
      false,
      type,
      'Casa',
      '',
      '',
      '',
      '',
      '',
      '',
      ...optional.values,
    ]
  ]);
}

Future<void> _seedNative(FinanceDatabase source) async {
  await source.into(source.wallets).insert(WalletsCompanion.insert(
        walletPk: const Value('wallet'),
        name: 'Conta origem',
        currency: const Value('brl'),
        order: 0,
      ));
  await source.into(source.categories).insert(CategoriesCompanion.insert(
        categoryPk: const Value('home'),
        name: 'Casa origem',
        order: 0,
      ));
  await source.into(source.categories).insert(CategoriesCompanion.insert(
        categoryPk: const Value('internet'),
        name: 'Internet',
        mainCategoryPk: const Value('home'),
        colour: const Value('0xff2468ac'),
        iconName: const Value('internet.png'),
        order: 1,
      ));
  for (final (id, scheduled, due, paid, skipped, type) in [
    (
      'pending-first',
      DateTime(2026, 1, 12),
      DateTime(2026, 1, 12),
      false,
      false,
      TransactionSpecialType.upcoming
    ),
    (
      'pending-last',
      DateTime(2027, 12, 12),
      DateTime(2027, 12, 9),
      false,
      false,
      TransactionSpecialType.upcoming
    ),
    (
      'paid',
      DateTime(2027, 12, 13),
      DateTime(2027, 12, 13),
      true,
      false,
      TransactionSpecialType.upcoming
    ),
    (
      'skipped',
      DateTime(2027, 12, 14),
      DateTime(2027, 12, 14),
      false,
      true,
      TransactionSpecialType.upcoming
    ),
    (
      'subscription',
      DateTime(2027, 12, 15),
      DateTime(2027, 12, 15),
      false,
      false,
      TransactionSpecialType.subscription
    ),
  ]) {
    await source.into(source.transactions).insert(TransactionsCompanion.insert(
          transactionPk: Value(id),
          name: 'Pendência fictícia',
          amount: -55,
          note: 'Teste do backup',
          dateCreated: Value(scheduled),
          originalDateDue: Value(due),
          walletFk: const Value('wallet'),
          categoryFk: 'home',
          subCategoryFk: const Value('internet'),
          type: Value(type),
          paid: Value(paid),
          skipPaid: Value(skipped),
        ));
  }
}
