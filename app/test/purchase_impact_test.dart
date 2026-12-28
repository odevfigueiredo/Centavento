import 'package:budget/database/tables.dart';
import 'package:budget/lume/installments.dart';
import 'package:budget/lume/play_access.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FinanceDatabase db;
  late TransactionWallet account;
  late InstallmentPlans plans;
  final first = DateTime(2028, 1, 31);
  setUp(() async {
    await initializeDateFormatting('pt_BR');
    db = FinanceDatabase(NativeDatabase.memory());
    plans = InstallmentPlans(db);
    account = await db.into(db.wallets).insertReturning(WalletsCompanion.insert(
        walletPk: const Value('0'),
        name: 'Banco',
        order: 0,
        currency: const Value('BRL')));
    await db.into(db.wallets).insert(WalletsCompanion.insert(
        walletPk: const Value('1'), name: 'Outra', order: 1));
    await db.into(db.categories).insert(CategoriesCompanion.insert(
        categoryPk: const Value('shop'), name: 'Loja', order: 0));
  });
  tearDown(() => db.close());

  Future<List<PurchaseMonth>> compare(Plan tier, int count) => purchaseImpact(
      plans: plans,
      wallet: account,
      first: first,
      totalMinor: 10001,
      count: count,
      plan: tier);

  test(
      'compares only unpaid scheduled expenses for this account without writing',
      () async {
    for (final (amount, paid, skipped, income, key) in [
      (-22.57, false, false, false, '0'),
      (-80.0, true, false, false, '0'),
      (-10.0, false, true, false, '0'),
      (48.0, false, false, true, '0'),
      (-17.0, false, false, false, '1')
    ]) {
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
          name: 'Conta',
          note: '',
          amount: amount,
          categoryFk: 'shop',
          walletFk: Value(key),
          dateCreated: Value(DateTime(2028, 2, 27)),
          type: const Value(TransactionSpecialType.upcoming),
          paid: Value(paid),
          skipPaid: Value(skipped),
          income: Value(income)));
    }
    final rows = await compare(Plan.free, 3);
    expect(rows.map((m) => m.pending), [0, 2257, 0]);
    expect(rows.map((m) => m.installment), [3334, 3334, 3333]);
    expect(rows[1].combined, 5591);
    expect(rows.map((m) => m.due.day), [31, 29, 31]);
    expect(await db.select(db.transactions).get(), hasLength(5));
  });

  test('plan changes preview span, never the installment amount', () async {
    for (final (tier, n) in [
      (Plan.free, 3),
      (Plan.plus, 120)
    ]) {
      final rows = await compare(tier, 120);
      expect(rows, hasLength(n));
      expect(rows.first.installment, 84);
      if (tier == Plan.plus)
        expect(rows.fold<int>(0, (v, m) => v + m.installment), 10001);
      expect(await compare(tier, 2), hasLength(2));
    }
    await expectLater(compare(Plan.plus, 121), throwsFormatException);
    expect(await db.select(db.transactions).get(), isEmpty);
  });

  testWidgets('compact preview wraps the legend and keeps the purchase unsaved',
      (tester) async {
    tester.view.physicalSize = const Size(320, 660);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final rows = await tester.runAsync(() => compare(Plan.free, 12));
    final access = PlayAccess(edition: true, endpoint: '');
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
            child: PurchaseImpactPage(
                loadMonths: (tier) async => rows!,
                wallet: account,
                first: first,
                totalMinor: 10001,
                count: 12,
                access: access))));
    await tester.pumpAndSettle();
    expect(find.text('Impacto da compra'), findsOneWidget);
    expect(find.textContaining('3 meses exibidos'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Voltar à compra'), 160);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    access.dispose();
    final entries =
        await tester.runAsync(() => db.select(db.transactions).get());
    expect(entries, isEmpty);
  });
}
