import 'dart:io';
import 'package:budget/database/tables.dart';
import 'package:budget/lume/ledger_csv.dart';
import 'package:budget/lume/import_service.dart';
import 'package:budget/widgets/exportCSV.dart' show loadTransactionsCsv;
import 'package:csv/csv.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

String fixture(List<Map<String, String>> changes,
    {List<String> extra = const []}) {
  final base = <String, String>{
    'account': 'Conta teste',
    'amount': '-25.50',
    'currency': 'BRL',
    'title': 'Almoço',
    'note': 'Nota com vírgula, aspas "aqui"\ne outra linha',
    'date': '2026-11-14 09:20:49.123',
    'income': 'false',
    'type': 'null',
    'category name': 'Alimentação',
    'subcategory name': 'Refeições',
    'color': '0xff5ee5b0',
    'icon': 'fruit.png',
    'emoji': '',
    'budget': '',
    'objective': '',
  };
  final columns = [...ledgerCsvHeaders, ...extra];
  return const ListToCsvConverter().convert([
    columns,
    for (final patch in changes)
      columns.map((h) => <String, String>{...base, ...patch}[h] ?? '').toList(),
  ]);
}

void main() {
  group('Exact monetary values', () {
    test('BRL and signed export values retain cents', () {
      expect(parseMinorUnits('-51.5'), -5150);
      expect(parseMinorUnits('1.234,56', localized: true), 123456);
      expect(parseMinorUnits('R\$ 2.500', localized: true), 250000);
      expect(parseMinorUnits('0.10'), 10);
      expect(() => parseMinorUnits('3.14159'), throwsFormatException);
      expect(() => parseMinorUnits('NaN'), throwsFormatException);
      expect(
          () => parseMinorUnits('9223372036854775807'), throwsFormatException);
      expect(() => parseMinorUnits('1,2,3', localized: true),
          throwsFormatException);
    });
    test('Invalid calendar dates are rejected instead of normalized', () {
      expect(() => parseLedgerDate('2026-02-30 12:00:00.000'),
          throwsFormatException);
      expect(parseLedgerDate('2024-02-29 12:00:00.000').day, 29);
    });
  });
  group('Ledger CSV migration', () {
    test('Binary export noise is normalized but real sub-cent values fail', () {
      final plan = LedgerCsvParser().parse(fixture([
        {'amount': '-114.50999999999999'}
      ]));
      expect(plan.canImport, isTrue);
      expect(plan.rows.single.minorUnits, -11451);
      expect(plan.rows.single.source['amount'], '-114.50999999999999');
      expect(
          LedgerCsvParser()
              .parse(fixture([
                {'amount': '-3.14159'}
              ]))
              .canImport,
          isFalse);
    });
    test('UTF-8 BOM, CRLF, multiline note, all metadata and stable ID', () {
      final csv = '\uFEFF${fixture([{}])}';
      final first = LedgerCsvParser().parse(csv);
      final second = LedgerCsvParser().parse(csv);
      expect(first.canImport, isTrue);
      expect(first.rows.single.source['note'], contains('\ne outra linha'));
      expect(first.rows.single.minorUnits, -2550);
      expect(first.rows.single.date.millisecond, 123);
      expect(first.rows.single.id, second.rows.single.id);
      expect(first.rows.single.subcategory, 'Refeições');
    });
    test('Quoted CRLF notes retain their original line endings', () {
      final windows = LedgerCsvParser().parse(fixture([
        {'note': 'Primeira linha\r\nSegunda linha'},
      ]));
      final unix = LedgerCsvParser().parse(fixture([
        {'note': 'Primeira linha\nSegunda linha'},
      ]));
      expect(windows.canImport, isTrue);
      expect(windows.rows.single.source['note'],
          'Primeira linha\r\nSegunda linha');
      expect(windows.rows.single.id, unix.rows.single.id);
    });
    test('Missing closing quote blocks the whole import', () {
      final plan = LedgerCsvParser().parse('${fixture([{}])}"sem fechamento');
      expect(plan.canImport, isFalse);
      expect(plan.errors, ['CSV malformado. Confira aspas e separadores.']);
    });
    test('One malformed row blocks the whole import', () {
      final plan = LedgerCsvParser().parse(fixture([
        {},
        {'amount': '125.00'}
      ]));
      expect(plan.canImport, isFalse);
      expect(plan.errors, hasLength(1));
    });
    test('Duplicates within the same source keep distinct identities', () {
      final plan = LedgerCsvParser().parse(fixture([{}, {}]));
      expect(plan.rows, hasLength(2));
      expect(plan.rows[0].id, isNot(plan.rows[1].id));
    });
    test(
        'Exact matches consume one existing entry and preserve extra occurrences',
        () async {
      final db = FinanceDatabase(NativeDatabase.memory());
      final dir =
          await Directory.systemTemp.createTemp('centavento-exact-import-');
      try {
        final source = fixture([{}]);
        final originalPlan = LedgerCsvParser().parse(source);
        final service = LumeImportService(db);
        await service.import(originalPlan, source, receiptDirectory: dir);
        final row = (await db.select(db.transactions).get()).single;
        await (db.update(db.transactions)
              ..where((txn) => txn.transactionPk.equals(row.transactionPk)))
            .write(const TransactionsCompanion(
                transactionPk: Value('previous-source')));
        final repeated = fixture([{}, {}]);
        final result = await service.import(
            LedgerCsvParser().parse(repeated), repeated,
            receiptDirectory: dir, skipExactExisting: true);
        expect(result.inserted, 1);
        expect(result.exactMatches, 1);
        expect(await db.select(db.transactions).get(), hasLength(2));
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    });

    test('Missing required metadata does not silently drop columns', () {
      final plan = LedgerCsvParser().parse('date,amount\n2026-11-14,-25');
      expect(plan.canImport, isFalse);
    });
    test('Import preserves paid historical types and is idempotent', () async {
      final db = FinanceDatabase(NativeDatabase.memory());
      final dir = await Directory.systemTemp.createTemp('lume-migration-');
      try {
        final longNote = List.filled(1231, 'x').join();
        final csv = fixture([
          {'type': 'TransactionSpecialType.subscription', 'note': longNote},
          {
            'amount': '2500.0',
            'income': 'true',
            'category name': 'Salário',
            'subcategory name': ''
          },
          {
            'amount': '-9.40',
            'category name': 'Transporte',
            'subcategory name': ''
          },
        ]);
        final plan = LedgerCsvParser().parse(csv);
        expect(plan.canImport, isTrue, reason: plan.errors.join('\n'));
        final service = LumeImportService(db);
        final first = await service.import(plan, csv, receiptDirectory: dir);
        final second = await service.import(plan, csv, receiptDirectory: dir);
        expect(first.inserted, 3);
        expect(second.inserted, 0);
        expect(second.skipped, 3);
        final transactions = await db.select(db.transactions).get();
        expect(transactions, hasLength(3));
        final subscription = transactions
            .firstWhere((t) => t.type == TransactionSpecialType.subscription);
        expect(subscription.paid, isTrue);
        expect(subscription.reoccurrence, isNull);
        expect(subscription.createdAnotherFutureTransaction, isTrue);
        expect(subscription.note.length, 1231);
        expect((await db.select(db.categories).get()).length, 4);
        expect((await db.select(db.wallets).get()).single.currency, 'brl');
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    });
    test('Pending rows appear in their due month with real category colors',
        () async {
      final db = FinanceDatabase(NativeDatabase.memory());
      final dir = await Directory.systemTemp.createTemp('lume-pending-csv-');
      try {
        final csv = fixture([
          {
            'title': 'Compra de demonstração',
            'date': '2026-11-14 11:00:00',
            'paid': 'false',
            'due date': '2027-01-28',
            'color': '',
          },
          {
            'title': 'Compra paga',
            'date': '2026-12-01 11:00:00',
            'paid': 'true',
            'color': '#123456',
            'subcategory color': '#ABCDEF',
          },
        ], extra: [
          'paid',
          'due date',
          'subcategory color'
        ]);
        final plan = LedgerCsvParser().parse(csv);
        expect(plan.canImport, isTrue, reason: plan.errors.join('\n'));
        expect(plan.pendingCount, 1);
        expect(plan.lastDate, DateTime(2027, 1, 28));

        final service = LumeImportService(db);
        expect(
            (await service.import(plan, csv, receiptDirectory: dir)).inserted,
            2);
        final scheduled = await db.getAllUpcomingTransactions(
          startDate: DateTime(2027, 1, 1),
          endDate: DateTime(2027, 2, 1),
        );
        final pending = scheduled.single;
        expect(pending.paid, isFalse);
        expect(pending.type, TransactionSpecialType.upcoming);
        expect(pending.dateCreated, DateTime(2027, 1, 28));
        expect(pending.originalDateDue, DateTime(2027, 1, 28));
        expect(pending.createdAnotherFutureTransaction, isTrue);
        expect(pending.upcomingTransactionNotification, isFalse);

        final cats = await db.select(db.categories).get();
        final main = cats.singleWhere((cat) => cat.mainCategoryPk == null);
        final sub = cats.singleWhere((cat) => cat.mainCategoryPk != null);
        expect(main.colour, '0xff123456');
        expect(sub.colour, '0xffabcdef');

        final parser = LedgerCsvParser();
        final paidOnly = parser.parse((await loadTransactionsCsv(db))!);
        expect(paidOnly.rows, hasLength(1));
        expect(paidOnly.pendingCount, 0);
        final allRows = parser
            .parse((await loadTransactionsCsv(db, includePending: true))!);
        expect(allRows.canImport, isTrue);
        expect(allRows.rows, hasLength(2));
        expect(allRows.pendingCount, 1);
        final exported = allRows.rows.singleWhere((row) => !row.paid);
        expect(exported.dueDate, DateTime(2027, 1, 28));
        expect(exported.categoryColor, '0xff123456');
        expect(exported.subcategoryColor, '0xffabcdef');

        // Emulate an earlier import missing a color, and a deliberate edit to
        // the other color. Both transaction IDs and paid state are left intact.
        await (db.update(db.categories)
              ..where((table) => table.categoryPk.equals(main.categoryPk)))
            .write(const CategoriesCompanion(colour: Value(null)));
        await (db.update(db.categories)
              ..where((table) => table.categoryPk.equals(sub.categoryPk)))
            .write(const CategoriesCompanion(colour: Value('0xff001155')));
        final repeated = await service.import(plan, csv, receiptDirectory: dir);
        expect(repeated.inserted, 0);
        expect(repeated.skipped, 2);
        final repaired = {
          for (final cat in await db.select(db.categories).get())
            cat.categoryPk: cat.colour
        };
        expect(repaired[main.categoryPk], '0xff123456');
        expect(repaired[sub.categoryPk], '0xff001155');
        expect(
          (await db.getAllUpcomingTransactions(
            startDate: DateTime(2027, 1, 1),
            endDate: DateTime(2027, 2, 1),
          ))
              .single
              .transactionPk,
          pending.transactionPk,
        );
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    });
    test('Optional status and date fields retain previous CSV row identity',
        () {
      final source = fixture([
        {'color': 'a8a8a8', 'type': 'TransactionSpecialType.upcoming'},
      ]);
      final annotated = fixture([
        {
          'color': 'a8a8a8',
          'type': 'TransactionSpecialType.upcoming',
          'paid': 'false',
          'due date': '2027-01-28',
        },
      ], extra: [
        'paid',
        'due date'
      ]);
      final parser = LedgerCsvParser();
      final old = parser.parse(source).rows.single;
      final pending = parser.parse(annotated).rows.single;
      expect(old.paid, isTrue);
      expect(pending.paid, isFalse);
      expect(old.id, pending.id);
      expect(old.categoryColor, '0xffa8a8a8');
      expect(
        parser
            .parse(fixture([
              {'paid': 'maybe'}
            ], extra: [
              'paid'
            ]))
            .canImport,
        isFalse,
      );
    });
    test('New wallets use the largest precision in a mixed-scale export',
        () async {
      final db = FinanceDatabase(NativeDatabase.memory());
      final dir = await Directory.systemTemp.createTemp('lume-wallet-scale-');
      try {
        final csv = fixture([
          {'currency': 'BTC', 'amount': '-1.00'},
          {'currency': 'BTC', 'amount': '-0.00000001'},
        ]);
        final plan = LedgerCsvParser().parse(csv);
        await LumeImportService(db).import(plan, csv, receiptDirectory: dir);
        final wallet = await db.select(db.wallets).getSingle();
        expect(wallet.currency, 'btc');
        expect(wallet.decimals, 8);
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    });
    test('Failed database operation rolls the entire batch back', () async {
      final db = FinanceDatabase(NativeDatabase.memory());
      final dir = await Directory.systemTemp.createTemp('lume-rollback-');
      try {
        // Abort a real insert using SQLite, after the importer creates parents.
        await db.customStatement(
            'CREATE TRIGGER reject_import BEFORE INSERT ON transactions BEGIN SELECT RAISE(ABORT, \'test rollback\'); END;');
        final csv = fixture([{}]);
        await expectLater(
            LumeImportService(db).import(LedgerCsvParser().parse(csv), csv,
                receiptDirectory: dir),
            throwsA(anything));
        expect(await db.select(db.wallets).get(), isEmpty);
        expect(await db.select(db.categories).get(), isEmpty);
        expect(await db.select(db.transactions).get(), isEmpty);
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    });
  });
}
