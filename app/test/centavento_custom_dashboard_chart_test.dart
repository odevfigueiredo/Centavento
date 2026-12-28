import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:budget/database/tables.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/lume/custom_dashboard_chart.dart';
import 'package:budget/lume/custom_dashboard_painter.dart'
    show DashboardChartPlot;
import 'package:budget/pages/homePage/homePagePieChart.dart';
import 'package:budget/pages/transactionsSearchPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/periodCyclePicker.dart';
import 'package:budget/widgets/categoryEntry.dart';
import 'package:budget/widgets/pieChart.dart' show PieChartDisplay, PieChartDisplayState;
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart' show PointerHoverEvent;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    if (playAccess.canSimulate) playAccess.simulate(Plan.plus);
  });

  testWidgets(
      'all dashboard charts load the ledger and guard the account scope',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings['customCurrencyAmounts'] = {'brl': 5.0, 'usd': 1.0};
    appStateSettings['lumeChartOptionsCompact'] = {
      'gauge': {'goal': true, 'plan': 'goal'},
    };
    database = FinanceDatabase(NativeDatabase.memory());

    final wallets = (await tester.runAsync(_seedLedger))!;
    try {
      for (final type in DashboardChartType.values) {
        await _pumpChart(tester, wallets, type);
        final data = tester
            .widget<DashboardChartPlot>(find.byType(DashboardChartPlot))
            .data;
        switch (type) {
          case DashboardChartType.line:
          case DashboardChartType.ohlc:
          case DashboardChartType.candle:
            expect(data.periods.last.close, 1000 - 25 - 35 - 50 + 500,
                reason: type.name);
            expect(data.periods.first.open, 1000, reason: type.name);
          case DashboardChartType.donut:
          case DashboardChartType.sunburst:
          case DashboardChartType.radar:
            expect(data.slices.map((item) => item.value), [50.0, 35.0, 25.0],
                reason: type.name);
            final groceries =
                data.slices.singleWhere((slice) => slice.label == 'Mercado');
            expect(groceries.color?.value, 0xff66c3a3);
            if (type == DashboardChartType.sunburst) {
              expect(groceries.children.single.label, 'Feira');
            }
          case DashboardChartType.budgetComparison:
            expect(data.comparison, [400.0, 500.0]);
            expect(data.values, [110.0, 210.0]);
          case DashboardChartType.gauge:
            expect(data.target, 2000.0);
            expect(data.values, [500.0]);
          case DashboardChartType.funnel:
            expect(data.values, [4.0, 3.0, 2.0, 1.0]);
          case DashboardChartType.histogram:
            expect(data.samples, [25.0, 35.0, 50.0]);
          case DashboardChartType.scatter:
            expect(data.points, hasLength(4));
          default:
            break;
        }
        expect(tester.takeException(), isNull, reason: type.name);
      }
      await _pumpChart(tester, wallets, DashboardChartType.gauge,
          wideLayout: true);
      final wideGauge =
          tester.widget<DashboardChartPlot>(find.byType(DashboardChartPlot));
      expect(wideGauge.data.target, 400.0);
    } finally {
      await _closeLedger(tester);
    }
  });

  testWidgets('chart settings save and redraw at 320 px and 200% text',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    database = FinanceDatabase(NativeDatabase.memory());
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final wallets = (await tester.runAsync(_seedLedger))!;
    try {
      await _pumpChart(tester, wallets, DashboardChartType.histogram,
          textScale: 2);
      await tester.tap(find.byTooltip('Configurar Histograma'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byType(TextFormField).first, 'Distribuição mensal');
      await tester.tap(find.text('Salvar'));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 300));
      await _waitForPlot(tester);
      await tester.pumpAndSettle();
      expect(find.text('Distribuição mensal'), findsOneWidget);
      expect(appStateSettings['lumeChartOptionsCompact']['histogram']['title'],
          'Distribuição mensal');
      await tester.tap(find.text('Ver valores'));
      await tester.pumpAndSettle();
      expect(find.text('Mediana'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await _closeLedger(tester);
    }
  });

  testWidgets('pie slice inspects and only the category row opens the ledger',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings.addAll({
      'showAllSubcategories': true,
      'pieChartAllWallets': false,
      'pieChartIncomeAndExpenseOnly': true,
      'selectedPeriodCycleTypePieChart': CycleType.pastDays.index,
      'customPeriodPastDaysPieChart': 30,
    });
    database = FinanceDatabase(NativeDatabase.memory());
    final wallets = (await tester.runAsync(() async {
      await _seedLedger();
      await (database.update(database.wallets)
            ..where((tbl) => tbl.walletPk.equals('0')))
          .write(const WalletsCompanion(
              homePageWidgetDisplay: Value([HomePageWidgetDisplay.PieChart])));
      await database
          .into(database.categories)
          .insert(CategoriesCompanion.insert(
            categoryPk: const Value('fair-travel'),
            mainCategoryPk: const Value('travel'),
            name: 'Feira',
            order: 1,
          ));
      final today = DateTime.now();
      for (final (id, parent, child, wallet, offset, amount, paid) in [
        ('sibling', 'travel', 'fair-travel', '0', -2, -18.0, true),
        ('other-wallet', 'food', 'fair', 'other', -2, -23.0, true),
        ('old-date', 'food', 'fair', '0', -50, -29.0, true),
        ('incoming', 'food', 'fair', '0', -3, 50.0, true),
        ('pending', 'food', 'fair', '0', -3, -50.0, false),
      ]) {
        await database
            .into(database.transactions)
            .insert(TransactionsCompanion.insert(
              transactionPk: Value(id),
              name: id,
              note: '',
              amount: amount,
              categoryFk: parent,
              subCategoryFk: Value(child),
              walletFk: Value(wallet),
              paid: Value(paid),
              income: Value(amount > 0),
              dateCreated:
                  Value(DateTime(today.year, today.month, today.day + offset)),
            ));
      }
      return database.getAllWallets();
    }))!;
    try {
      await _pumpView(tester, wallets,
          const PieChartHomeAndCategorySummary(isIncome: false));
      await _waitFor(tester, find.byType(PieChartDisplay));
      final data =
          tester.widget<PieChartDisplay>(find.byType(PieChartDisplay)).data;
      expect(data.where((item) => item.category.name == 'Feira'), hasLength(2));
      final index =
          data.indexWhere((item) => item.category.categoryPk == 'fair');
      final chart = tester.widget<PieChart>(find.byType(PieChart));
      final pieState = tester.state<PieChartDisplayState>(find.byType(PieChartDisplay));
      final details = find.byKey(const ValueKey('pie-slice-details'));
      final hoverResponse = PieTouchResponse(
          PieTouchedSection(chart.data.sections[index], index, 0, 0));
      chart.data.pieTouchData.touchCallback!(
        const FlPointerHoverEvent(PointerHoverEvent(kind: PointerDeviceKind.mouse)),
        hoverResponse,
      );
      await tester.pumpAndSettle();
      expect(details, findsOneWidget);
      pieState.setTouchedIndex(-1);
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      chart.data.pieTouchData.touchCallback!(
        const FlPointerHoverEvent(PointerHoverEvent(kind: PointerDeviceKind.touch)),
        hoverResponse,
      );
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      pieState.setTouchedCategoryPk('fair');
      await tester.pumpAndSettle();
      expect(details, findsOneWidget);
      pieState.setTouchedCategoryPk(null);
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      chart.data.pieTouchData.touchCallback!(
        FlTapUpEvent(TapUpDetails(kind: PointerDeviceKind.touch)),
        PieTouchResponse(
            PieTouchedSection(chart.data.sections[index], index, 0, 0)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TransactionsSearchPage), findsNothing);
      expect(find.byKey(const ValueKey('pie-slice-details')), findsOneWidget);
      final categoryRow = find.byWidgetPredicate((widget) =>
          widget is CategoryEntry &&
          widget.category.categoryPk == 'fair' &&
          widget.isSubcategory);
      expect(categoryRow, findsOneWidget);
      await tester.ensureVisible(categoryRow);
      await tester.pumpAndSettle();
      await tester.tap(categoryRow.hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 330));
      final filters = tester
          .widget<TransactionsSearchPage>(find.byType(TransactionsSearchPage))
          .initialFilters!;
      expect(filters.categoryPks, ['food']);
      expect(filters.subcategoryPks, ['fair']);
      expect(filters.walletPks, ['0']);
      expect(filters.expenseIncome, [ExpenseIncome.expense]);
      expect(filters.settledOnly, isTrue);
      expect(filters.dateTimeRange, isNotNull);
      final rows = await tester.runAsync(() => database
          .getTransactionCategoryWithDay(null, null,
              budgetTransactionFilters: null,
              memberTransactionFilters: null,
              searchFilters: filters)
          .first);
      expect(rows!.map((row) => row.transaction.transactionPk), ['c']);

      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpChart(tester, wallets, DashboardChartType.sunburst);
      final plotFinder = find.byType(DashboardChartPlot);
      final plot = tester.widget<DashboardChartPlot>(plotFinder);
      final groups = plot.data.slices;
      final before = groups.takeWhile((slice) => slice.label != 'Mercado');
      final parent = groups.singleWhere((slice) => slice.label == 'Mercado');
      final child =
          parent.children.singleWhere((slice) => slice.label == 'Feira');
      final total = groups.fold(0.0, (sum, slice) => sum + slice.value);
      final midpoint = before.fold(0.0, (sum, slice) => sum + slice.value) +
          parent.children
              .takeWhile((slice) => slice != child)
              .fold(0.0, (sum, slice) => sum + slice.value) +
          child.value / 2;
      final angle = midpoint / total * 2 * math.pi - math.pi / 2;
      final size = tester.getSize(plotFinder);
      final radius = math.min(size.width - 12, size.height - 8) * .46 * .88;
      await tester.tapAt(tester.getCenter(plotFinder) +
          Offset(math.cos(angle), math.sin(angle)) * radius);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 330));
      expect(find.byType(TransactionsSearchPage), findsNothing);
      expect(find.textContaining('Mercado › Feira'), findsOneWidget);
      await tester.tap(find.text('Ver valores'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('↳ Feira').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 330));
      final solarFilters = tester
          .widget<TransactionsSearchPage>(find.byType(TransactionsSearchPage))
          .initialFilters!;
      expect(solarFilters.categoryPks, ['food']);
      expect(solarFilters.subcategoryPks, ['fair']);
      expect(solarFilters.walletPks, ['0']);
      expect(tester.takeException(), isNull);
    } finally {
      await _closeLedger(tester);
    }
  });
}

Future<void> _closeLedger(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  var closed = false;
  final closing = database.close().then((_) => closed = true);
  for (var i = 0; i < 30 && !closed; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
  }
  expect(closed, isTrue);
  await closing;
}

Future<void> _pumpChart(WidgetTester tester, List<TransactionWallet> wallets,
    DashboardChartType type,
    {double textScale = 1, bool wideLayout = false}) async {
  await _pumpView(
      tester,
      wallets,
      CustomDashboardChart(
          key: ValueKey(type), type: type, wideLayout: wideLayout),
      textScale: textScale);
  await _waitForPlot(tester);
}

Future<void> _pumpView(
    WidgetTester tester, List<TransactionWallet> wallets, Widget chart,
    {double textScale = 1}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider.value(
            value: AllWallets(list: wallets, indexedByPk: {
          for (final wallet in wallets) wallet.walletPk: wallet
        })),
        ChangeNotifierProvider(
            create: (_) => SelectedWalletPk(selectedWalletPk: '0')),
      ],
      child: MaterialApp(
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(child: chart),
        ),
      ),
    ),
  );
}

Future<void> _waitForPlot(WidgetTester tester) =>
    _waitFor(tester, find.byType(DashboardChartPlot));

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 25 && finder.evaluate().isEmpty; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 15));
  }
}

Future<List<TransactionWallet>> _seedLedger() async {
  for (final (id, name, currency, order) in [
    ('0', 'Carteira BRL', 'BRL', 0),
    ('other', 'Outra conta', 'BRL', 1),
    ('usd', 'Carteira USD', 'USD', 2),
  ]) {
    await database.into(database.wallets).insert(WalletsCompanion.insert(
          walletPk: Value(id),
          name: name,
          currency: Value(currency),
          order: order,
        ));
  }
  for (final (id, name, color, parent) in [
    ('0', 'Saldo inicial', '#BBBBBB', null),
    ('food', 'Mercado', '#66C3A3', null),
    ('fair', 'Feira', '#4989DE', 'food'),
    ('energy', 'Energia', '#E3BA50', null),
    ('travel', 'Viagens', '#DD5B5B', null),
    ('income', 'Renda', '#4477DD', null),
  ]) {
    await database.into(database.categories).insert(CategoriesCompanion.insert(
          categoryPk: Value(id),
          name: name,
          colour: Value(color),
          mainCategoryPk: Value(parent),
          order: 0,
        ));
  }
  final now = DateTime.now();
  DateTime day(int offset) => DateTime(now.year, now.month, now.day + offset);
  await database.into(database.budgets).insert(BudgetsCompanion.insert(
        budgetPk: const Value('limit'),
        name: 'Limite do mês',
        amount: 400,
        startDate: day(-14),
        endDate: day(14),
        order: 0,
        periodLength: 29,
        walletFks: const Value(['0']),
        reoccurrence: const Value(BudgetReoccurence.custom),
      ));
  await database.into(database.budgets).insert(BudgetsCompanion.insert(
        budgetPk: const Value('limit-multi'),
        name: 'Orçamento multimoeda',
        amount: 500,
        startDate: day(-14),
        endDate: day(14),
        order: 1,
        periodLength: 29,
        walletFks: const Value(['0', 'usd']),
        reoccurrence: const Value(BudgetReoccurence.custom),
      ));
  await database.into(database.objectives).insert(ObjectivesCompanion.insert(
        objectivePk: const Value('goal'),
        name: 'Reserva',
        order: 0,
        amount: 2000,
        type: const Value(ObjectiveType.goal),
        income: const Value(true),
      ));
  for (final (
        id,
        category,
        subcategory,
        amount,
        offset,
        wallet,
        paid,
        type,
        objective
      ) in [
    ('start', '0', null, 1000.0, -100, '0', true, null, null),
    ('a', 'travel', null, -25.0, -3, '0', true, null, null),
    (
      'b',
      'energy',
      null,
      -35.0,
      -2,
      '0',
      true,
      TransactionSpecialType.repetitive,
      null
    ),
    (
      'c',
      'food',
      'fair',
      -50.0,
      -1,
      '0',
      true,
      TransactionSpecialType.subscription,
      null
    ),
    ('d', 'income', null, 500.0, 0, '0', true, null, 'goal'),
    (
      'unpaid',
      'food',
      null,
      -10000.0,
      0,
      '0',
      false,
      TransactionSpecialType.upcoming,
      null
    ),
    ('other', 'food', null, -5000.0, 0, 'other', true, null, null),
    ('usd', 'food', null, -20.0, 0, 'usd', true, null, null),
  ]) {
    await database
        .into(database.transactions)
        .insert(TransactionsCompanion.insert(
          transactionPk: Value(id),
          name: id,
          categoryFk: category,
          subCategoryFk: Value(subcategory),
          amount: amount,
          note: '',
          income: Value(amount > 0),
          paid: Value(paid),
          walletFk: Value(wallet),
          dateCreated: Value(day(offset)),
          type: Value(type),
          objectiveFk: Value(objective),
        ));
  }
  return database.getAllWallets();
}
