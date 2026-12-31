import 'package:budget/database/tables.dart';
import 'package:budget/lume/account_flow.dart';
import 'package:budget/lume/scheduled_period.dart';
import 'package:budget/lume/widget_data.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 15, 17);
  late WidgetData data;
  const upcoming = TransactionSpecialType.upcoming;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    await initializeDateFormatting('pt_BR');
    await loadCurrencyJSON();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings['selectedWalletPk'] = '0';
    database = FinanceDatabase(NativeDatabase.memory());
    for (final (id, currency) in [('0', 'brl'), ('1', 'usd')]) {
      await database.into(database.wallets).insert(WalletsCompanion.insert(
          walletPk: Value(id),
          name: 'Banco $id',
          order: int.parse(id),
          currency: Value(currency)));
    }
    await database.into(database.categories).insert(CategoriesCompanion.insert(
        categoryPk: const Value('rent'), name: 'Moradia', order: 0));
    data = WidgetData(
        database, await database.watchAllWalletsIndexed().first, now, 'pt_BR');
  });

  tearDown(() async => database.close());

  Future<void> add(
    DateTime date,
    double amount, {
    bool paid = false,
    bool skipped = false,
    String wallet = '0',
    TransactionSpecialType? type = upcoming,
    String? paired,
    String? goal,
  }) async {
    await database.into(database.transactions).insert(
        TransactionsCompanion.insert(
            name: 'Teste',
            amount: amount,
            note: 'Nunca expor esta nota',
            categoryFk: 'rent',
            dateCreated: Value(date),
            originalDateDue: Value(date),
            paid: Value(paid),
            skipPaid: Value(skipped),
            type: Value(type),
            income: Value(amount > 0),
            pairedTransactionFk: Value(paired),
            objectiveFk: Value(goal),
            walletFk: Value(wallet)));
  }

  test(
      'Por vir geral inclui hoje e os próximos meses sem atrasos ou itens pagos',
      () async {
    await add(DateTime(2026, 12, 14), -55);
    await add(DateTime(2026, 12, 15), -10);
    await add(DateTime(2026, 12, 20), -30, paid: true);
    await add(DateTime(2027, 1, 2), -20, skipped: true);
    await add(DateTime(2027, 2, 2), -70);
    final upcoming = await data.schedule(PanelKind.Upcoming);
    expect(upcoming['value'], contains('80,00'));
    expect(upcoming['rows'], hasLength(2));
    expect(upcoming['until'], '2026-12-16');
  });

  test('Metas considera só pagamentos vinculados e esconde metas arquivadas',
      () async {
    for (final id in ['viagem', 'obra', 'reserva']) {
      await database.into(database.objectives).insert(
          ObjectivesCompanion.insert(
              objectivePk: Value(id),
              type: const Value(ObjectiveType.goal),
              name: id,
              order: 0,
              income: Value(id != 'obra'),
              amount: 500,
              archived: Value(id == 'reserva')));
    }
    await add(now, 320, paid: true, goal: 'viagem', type: null);
    await add(now, 100, goal: 'viagem');
    await add(now, 90, paid: true, type: null);
    await add(now, -700, paid: true, goal: 'obra', type: null);
    final trip = await data.goal('viagem');
    expect(trip['progress'], 64);
    expect(trip['value'], contains('320,00'));
    expect(trip['note'], contains('180,00'));
    expect(trip.toString(), isNot(contains('Nunca expor')));
    final done = await data.goal('obra');
    expect(done['progress'], 100);
    expect(done['note'], 'Meta atingida');
    expect(await data.goal('reserva'), {'missing': true});
    expect(await data.goal('excluida'), {'missing': true});
  });

  test(
      'Por vir crosses December, excludes settled and skipped items and prepares February',
      () async {
    await add(DateTime(2026, 12, 31, 23, 59), -9);
    await add(DateTime(2027), -110);
    await add(DateTime(2027, 1, 4), -400, paid: true);
    await add(DateTime(2027, 1, 5), -800, skipped: true);
    await add(DateTime(2027, 1, 6), -600, type: TransactionSpecialType.debt);
    await add(DateTime(2027, 1, 31, 23, 59), 360,
        type: TransactionSpecialType.repetitive);
    await add(DateTime(2027, 2), -70,
        type: TransactionSpecialType.subscription);
    final current = await data.schedule(PanelKind.Next);
    expect(current['until'], '2027-01-01');
    expect(current['value'], contains('250,00'));
    expect(current['note'], contains('2 pendentes'));
    expect(current['rows'], hasLength(2));
    expect(current.toString(), isNot(contains('Nunca expor')));
    final future = current['next'] as PanelData;
    expect(future['until'], '2027-02-01');
    expect(future['value'], contains('70,00'));
    expect(future['rows'], hasLength(1));
    expect(future.containsKey('next'), isFalse);
  });

  test('Mixed currencies keep separate amounts and at most three rows',
      () async {
    for (var i = 1; i <= 4; i++) {
      await add(DateTime(2027, 1, i), -100, wallet: i == 4 ? '1' : '0');
    }
    final summary = await data.schedule(PanelKind.Next);
    expect(summary['value'], '4 pendentes');
    expect(summary['rows'], hasLength(3));
  });

  test(
      'Vencimentos includes late expenses and today plus six days, Atrasados ends at midnight',
      () async {
    await add(DateTime(2026, 12, 14, 23, 59), -40);
    await add(DateTime(2026, 12, 14), 90);
    await add(DateTime(2026, 12, 15), -50);
    await add(DateTime(2026, 12, 21, 23, 59), -10);
    await add(DateTime(2026, 12, 22), -300);
    final due = await data.schedule(PanelKind.Due);
    expect(due['value'], contains('100,00'));
    expect(due['rows'], hasLength(3));
    expect(due['until'], '2026-12-16');
    final agenda = await database
        .watchTotalWithCountOfUpcomingOverdue(
          allWallets: data.wallets,
          isOverdueTransactions: null,
          window: ScheduledWindow.billsDue(now),
        )
        .first;
    expect(agenda?.total, -100);
    expect(agenda?.count, 3);
    final late = await data.schedule(PanelKind.Late);
    expect(late['value'], contains('50,00'));
    expect(late['rows'], hasLength(2));
  });

  test(
      'Day and month exclude transfers, unpaid amounts, skipped items, other accounts and loans',
      () async {
    await add(DateTime(2026, 12), 1000, paid: true, type: null);
    await add(DateTime(2026, 12, 14), -60, paid: true);
    await add(now, -15.53, paid: true, type: null);
    await add(now, -110, paid: true, wallet: '1');
    await add(now, -120, paid: true, type: TransactionSpecialType.credit);
    await add(now, -130, paid: true, paired: 'pair');
    await add(now, -140);
    await add(now, -150, paid: true, skipped: true);
    await add(DateTime(2027), -160, paid: true);
    final totals = await watchAccountFlow(
            database, '0', DateTime(2026, 12), DateTime(2027))
        .first;
    expect(totals.income, 1000);
    expect(totals.expense, closeTo(-75.53, 0.001));
    expect(
        (await data.account(PanelKind.Today, '0'))['value'], contains('15,53'));
    expect(
        (await data.account(PanelKind.Flow, '0'))['value'], contains('924,47'));
    final week = await data.account(PanelKind.WeekChart, '0');
    expect(week['value'], contains('75,53'));
    expect(week['bars'], [0, 0, 0, 0, 0, 100, 26]);
    expect(week['labels'], ['09', '10', '11', '12', '13', '14', '15']);
    expect((week['incoming'] as Map)['bars'], everyElement(0));
    final months = await data.account(PanelKind.MonthChart, '0');
    expect(months['bars'], [0, 0, 0, 0, 0, 100]);
    expect((months['incoming'] as Map)['value'], contains('1.000,00'));
    expect(months['until'], '2026-12-16');
    expect(
        (await data.account(PanelKind.Balance, 'missing'))['missing'], isTrue);
  });

  test('Budget follows the selected spending limit and hides a removed binding',
      () async {
    await database.into(database.budgets).insert(BudgetsCompanion.insert(
        budgetPk: const Value('b'),
        name: 'Casa',
        budgetTransactionFilters: const Value([
          BudgetTransactionFilters.defaultBudgetTransactionFilters,
        ]),
        amount: 1000,
        startDate: DateTime(2026, 12),
        endDate: DateTime(2026, 12, 31),
        periodLength: 1,
        reoccurrence: const Value(BudgetReoccurence.custom),
        order: 0));
    await add(now, -380, paid: true, type: null);
    await add(now, 500, paid: true, type: null);
    final summary = await data.budget('b');
    expect(summary['progress'], 38);
    expect(summary['value'], contains('620,00'));
    expect((await data.budget('deleted'))['missing'], isTrue);
    await add(now, -700, paid: true, type: null);
    final exceeded = await data.budget('b');
    expect(exceeded['progress'], 108);
    expect(exceeded['tone'], 'out');
    expect(exceeded['note'], contains('Acima do limite'));
  });

  test('A budget that includes income identifies net credit', () async {
    await database.into(database.budgets).insert(BudgetsCompanion.insert(
        budgetPk: const Value('net'),
        name: 'Saldo',
        amount: 200,
        budgetTransactionFilters: const Value([
          BudgetTransactionFilters.includeIncome,
        ]),
        startDate: DateTime(2026, 12),
        endDate: DateTime(2026, 12, 31),
        periodLength: 1,
        reoccurrence: const Value(BudgetReoccurence.custom),
        order: 0));
    await add(now, 350, paid: true, type: null);
    await add(now, -300, paid: true, type: null);
    final net = await data.budget('net');
    expect(net['progress'], 0);
    expect(net['value'], contains('250,00'));
    expect((net['rows'] as List).first['name'], 'Crédito líquido');
  });
}
