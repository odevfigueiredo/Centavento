import 'dart:typed_data';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/attachment_store.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/widgets/selectedTransactionsAppBar.dart'
    show insertTransactionCopy;
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/upcomingTransactionsFunctions.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:budget/widgets/notificationsSettings.dart'
    show upcomingReminderIds;
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show PendingNotificationRequest;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cancel only reminders for upcoming entries, even with gaps in IDs', () {
    final pending = [
      PendingNotificationRequest(2, null, null, 'addTransaction'),
      PendingNotificationRequest(101, null, null, 'upcomingTransaction'),
      PendingNotificationRequest(287, null, null, 'upcomingTransaction'),
      PendingNotificationRequest(
          300, null, null, 'openTransaction?transactionPk=x'),
    ];
    expect(upcomingReminderIds(pending), [101, 287]);
  });

  test('monthly and yearly recurrences keep the due day where possible', () {
    final january = DateTime(2026, 1, 31, 16, 30);
    final february = nextRecurringDate(
      january,
      BudgetReoccurence.monthly,
      1,
    );
    expect(february, DateTime(2026, 2, 28, 16, 30));
    expect(
      nextRecurringDate(february!, BudgetReoccurence.monthly, 1,
          dayOfMonth: january.day),
      DateTime(2026, 3, 31, 16, 30),
    );
    expect(
      nextRecurringDate(DateTime.utc(2024, 2, 29), BudgetReoccurence.yearly, 1),
      DateTime.utc(2025, 2, 28),
    );
    expect(nextRecurringDate(january, BudgetReoccurence.monthly, 0), isNull);
    expect(nextRecurringDate(january, BudgetReoccurence.custom, 1), isNull);
    expect(
      countTransactionOccurrences(
        type: TransactionSpecialType.subscription,
        reoccurrence: BudgetReoccurence.monthly,
        periodLength: 1,
        dateCreated: january,
        endDate: DateTime(2026, 3, 31),
      ),
      3,
    );
  });

  test('reopening a paid entry preserves its identity, receipt and due date',
      () async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    final db = FinanceDatabase(NativeDatabase.memory());
    database = db;
    addTearDown(db.close);
    final due = DateTime(2026, 2, 28, 16, 30);
    await db.into(db.wallets).insert(WalletsCompanion.insert(
        walletPk: const Value('0'), name: 'Conta de teste', order: 0));
    await db.into(db.categories).insert(CategoriesCompanion.insert(
        categoryPk: const Value('cat'), name: 'Serviços', order: 0));
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
        transactionPk: const Value('recurring-test'),
        name: 'Pagamento de demonstração',
        note: '',
        amount: -21.21,
        categoryFk: 'cat',
        type: const Value(TransactionSpecialType.subscription),
        dateCreated: Value(due.add(const Duration(days: 3))),
        originalDateDue: Value(due),
        createdAnotherFutureTransaction: const Value(true),
        paid: const Value(true)));
    final store = AttachmentStore(db);
    final receipt = AttachmentFile.fromBytes(
        'comprovante.txt', Uint8List.fromList([1, 2, 3]));
    await store.apply('recurring-test', added: [receipt], removed: []);
    await reopenPaidTransaction(
        await db.getTransactionFromPk('recurring-test'));
    final reopened = await db.getTransactionFromPk('recurring-test');
    expect(reopened.paid, isFalse);
    expect(reopened.skipPaid, isFalse);
    expect(reopened.dateCreated, due);
    expect(reopened.createdAnotherFutureTransaction, isTrue);
    expect(await db.select(db.deleteLogs).get(), isEmpty);
    expect(await store.read('recurring-test', receipt.info), [1, 2, 3]);
  });

  test('manual reopening survives automatic payment for an overdue entry',
      () async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings['automaticallyPayUpcoming'] = true;
    final db = FinanceDatabase(NativeDatabase.memory());
    database = db;
    addTearDown(db.close);
    final due = DateTime(2024, 3, 9);
    await db.into(db.wallets).insert(WalletsCompanion.insert(
        walletPk: const Value('0'), name: 'Conta de teste', order: 0));
    await db.into(db.categories).insert(CategoriesCompanion.insert(
        categoryPk: const Value('cat'), name: 'Serviços', order: 0));
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
        transactionPk: const Value('reopen'),
        name: 'Conta paga automaticamente',
        note: '',
        amount: -90,
        categoryFk: 'cat',
        type: const Value(TransactionSpecialType.upcoming),
        dateCreated: Value(due),
        paid: const Value(true)));
    await reopenPaidTransaction(await db.getTransactionFromPk('reopen'));
    await markUpcomingAsPaid();
    expect((await db.getTransactionFromPk('reopen')).paid, isFalse);
    expect(await db.getAllOverdueUpcomingTransactions().$2, hasLength(1));
    expect(await db.select(db.deleteLogs).get(), isEmpty);
  });

  test('duplicate an upcoming payment independently and reopen a dated copy',
      () async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings['sharedBudgets'] = true;
    appStateSettings['automaticallyPayUpcoming'] = true;
    final db = FinanceDatabase(NativeDatabase.memory());
    database = db;
    addTearDown(db.close);
    final oldDue = DateTime(2024, 3, 9);
    final paidAt = DateTime(2024, 3, 15);
    final due = DateTime(2030, 5, 17, 10);
    await db.into(db.wallets).insert(WalletsCompanion.insert(
        walletPk: const Value('0'), name: 'Conta', order: 0));
    await db.into(db.categories).insert(CategoriesCompanion.insert(
        categoryPk: const Value('cat'), name: 'Serviços', order: 0));
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
        transactionPk: const Value('original'),
        name: 'Energia',
        note: 'Unidade 1',
        amount: -90,
        categoryFk: 'cat',
        type: const Value(TransactionSpecialType.upcoming),
        dateCreated: Value(paidAt),
        originalDateDue: Value(oldDue),
        paid: const Value(true)));
    final original = await db.getTransactionFromPk('original');
    final store = AttachmentStore(db);
    final receipt =
        AttachmentFile.fromBytes('recibo.txt', Uint8List.fromList([1, 2, 3]));
    await store.apply('original', added: [receipt], removed: []);
    final pending = await insertTransactionCopy(original, pendingDue: due);
    final regular = await insertTransactionCopy(original);
    expect(regular.paid, isTrue);
    expect(pending.transactionPk, isNot(regular.transactionPk));
    expect(pending.paid, isFalse);
    expect(pending.skipPaid, isFalse);
    expect(pending.dateCreated, due);
    expect(pending.originalDateDue, due);
    expect(pending.note, original.note);
    expect(pending.amount, original.amount);
    await reopenPaidTransaction(regular);
    await markUpcomingAsPaid();
    final reopened = await db.getTransactionFromPk(regular.transactionPk);
    expect(reopened.dateCreated, paidAt);
    expect(reopened.paid, isFalse);
    expect(await db.getTransactionFromPk('original'), original);
    expect(await store.read('original', receipt.info), [1, 2, 3]);
    expect(await db.getAllOverdueUpcomingTransactions().$2, hasLength(2));
    expect(await db.select(db.transactions).get(), hasLength(3));
    expect(await db.select(db.deleteLogs).get(), isEmpty);
  });
}
