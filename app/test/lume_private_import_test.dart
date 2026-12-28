import 'dart:io';
import 'package:budget/database/tables.dart';
import 'package:budget/lume/ledger_csv.dart';
import 'package:budget/lume/import_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Optional integration check. A private export is supplied at runtime and is
/// never part of the source repository, application assets or CI artifacts.
void main() {
  final path = Platform.environment['LUME_PRIVATE_CSV'];
  final overlap = Platform.environment['LUME_PRIVATE_CSV_SUBSET'];
  test(
      'Private export survives full database import, repeat import and SQLite backup',
      () async {
    final csv = File(path!).readAsStringSync();
    final plan = LedgerCsvParser().parse(csv);
    expect(plan.canImport, isTrue,
        reason: 'A exportação contém ${plan.errors.length} erro(s).');
    final directory =
        await Directory.systemTemp.createTemp('lume-private-check-');
    final db = FinanceDatabase(NativeDatabase.memory());
    FinanceDatabase? restored;
    var originalClosed = false;
    try {
      final service = LumeImportService(db);
      final first =
          await service.import(plan, csv, receiptDirectory: directory);
      final repeated =
          await service.import(plan, csv, receiptDirectory: directory);
      expect(first.inserted, plan.rows.length);
      expect(repeated.inserted, 0);
      final receipt = File('${directory.path}/${plan.digest}.csv');
      expect(await receipt.readAsString() == csv, isTrue,
          reason: 'O recibo deve preservar o CSV.');
      final stored = {
        for (final t in await db.select(db.transactions).get())
          t.transactionPk: t
      };
      expect(stored.length, plan.rows.length);
      for (final row in plan.rows) {
        final t = stored[row.id]!;
        final scale = List.filled(row.decimals, 10).fold(1, (a, b) => a * b);
        expect((t.amount * scale).round() == row.minorUnits, isTrue);
        expect(t.note == row.source['note'], isTrue);
        expect(t.name == row.source['title'], isTrue);
        expect(
            t.dateCreated.millisecondsSinceEpoch ==
                row.date.millisecondsSinceEpoch ~/ 1000 * 1000,
            isTrue);
        expect(t.income, row.income);
        expect(t.paid, isTrue);
        expect(t.originalDateDue, isNull);
        expect(t.reoccurrence, isNull);
        expect(t.createdAnotherFutureTransaction, isTrue);
        expect(
            t.type?.toString() ?? 'null', row.type.isEmpty ? 'null' : row.type);
      }
      final snapshot = File('${directory.path}/snapshot.sqlite');
      await db.customStatement('VACUUM INTO ?', [snapshot.path]);
      await db.close();
      originalClosed = true;
      restored = FinanceDatabase(NativeDatabase(snapshot));
      final restoredRows = await restored.select(restored.transactions).get();
      expect(restoredRows.length, plan.rows.length);
      expect(restoredRows.every((t) => t.note == stored[t.transactionPk]?.note),
          isTrue);
      expect(
          await restored
              .customSelect('PRAGMA integrity_check')
              .getSingle()
              .then((r) => r.read<String>('integrity_check')),
          'ok');
    } finally {
      if (restored != null) await restored.close();
      if (!originalClosed) await db.close();
      await directory.delete(recursive: true);
    }
  },
      skip: path == null
          ? 'Set LUME_PRIVATE_CSV to validate a private export.'
          : false);

  test('private period export does not duplicate a previously imported history',
      () async {
    final generalCsv = await File(path!).readAsString();
    final periodCsv = await File(overlap!).readAsString();
    final parser = LedgerCsvParser();
    final general = parser.parse(generalCsv);
    final period = parser.parse(periodCsv);
    expect(general.canImport && period.canImport, isTrue);
    final receipt =
        await Directory.systemTemp.createTemp('lume-private-overlap-');
    addTearDown(() => receipt.delete(recursive: true));
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final service = LumeImportService(db);
    await service.import(general, generalCsv, receiptDirectory: receipt);
    final second = await service.import(period, periodCsv,
        receiptDirectory: receipt, skipExactExisting: true);
    expect(second.inserted, 0);
    expect(second.skipped, period.rows.length);
    expect(
      (await db.select(db.transactions).get()).length,
      general.rows.length,
    );
  },
      skip: path == null || overlap == null
          ? 'Set LUME_PRIVATE_CSV and LUME_PRIVATE_CSV_SUBSET for the overlap check.'
          : false);
}
