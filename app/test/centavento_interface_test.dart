import 'dart:convert';
import 'dart:io';

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/lume/dashboard_chart.dart';
import 'package:budget/lume/custom_dashboard_chart.dart';
import 'package:budget/lume/dashboard_card_row.dart';
import 'package:budget/lume/home_layout.dart';
import 'package:budget/lume/finance_data.dart';
import 'package:budget/lume/studio.dart' show DataPage;
import 'package:budget/main.dart' show pageNavigationFrameworkKey;
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/editHomePage.dart';
import 'package:budget/pages/homePage/homePage.dart';
import 'package:budget/pages/homePage/homePageBudgets.dart';
import 'package:budget/pages/homePage/homePagePieChart.dart';
import 'package:budget/pages/homePage/homePageObjectives.dart';
import 'package:budget/pages/homePage/homeTransactions.dart';
import 'package:budget/pages/settingsPage.dart'
    show SettingsPageFramework, NumberFormattingSetting;
import 'package:budget/pages/transactionsListPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/keyboardIntents.dart';
import 'package:budget/struct/navBarIconsData.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/bottomNavBar.dart';
import 'package:budget/widgets/budgetContainer.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:budget/widgets/transactionEntry/transactionEntry.dart';
import 'package:budget/widgets/transactionEntry/transactionLabel.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/destinationDirectory.dart';
import 'package:budget/widgets/lineGraph.dart';
import 'package:budget/widgets/globalSnackbar.dart' show GlobalSnackbar;
import 'package:budget/widgets/openPopup.dart' show RoutesToPopAfterDelete;
import 'package:budget/widgets/pieChart.dart' show PieChartWrapper;
import 'package:budget/widgets/mobileNavigationSettings.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:budget/widgets/transactionLedgerPresentation.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as planning;
import 'lume_ui_test.dart' show capture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    planning.portugueseFixture = jsonDecode(await rootBundle.loadString(
        'assets/translations/generated/pt.json')) as Map<String, dynamic>;
    for (final family in const {
      'DMSans': [
        'assets/fonts/DMSans-Regular.ttf',
        'assets/fonts/DMSans-Bold.ttf',
      ],
      'InstrumentSerif': ['assets/fonts/InstrumentSerif-Regular.ttf'],
      'MaterialIcons': ['fonts/MaterialIcons-Regular.otf'],
    }.entries) {
      final font = FontLoader(family.key);
      for (final path in family.value) {
        font.addFont(rootBundle.load(path));
      }
      await font.load();
    }
    await loadCurrencyJSON();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings.addAll({
      'hasOnboarded': true,
      'username': 'Pessoa Demo',
      'appAnimations': AppAnimations.disabled.index,
      'selectedWalletPk': '0',
      'customNumberFormat': true,
      'numberFormatDelimiter': '.',
      'numberFormatDecimal': ',',
      'showObjectivesFullScreen': false,
      'showOverdueUpcomingFullScreen': false,
      'showCreditDebtFullScreen': false,
      'showObjectiveLoansFullScreen': false,
      'showHeatMapFullScreen': false,
    });
    entireAppLoaded = false;
    database = FinanceDatabase(NativeDatabase.memory());
  });

  _testInterface('prévia de moeda e separadores a 320 px com texto ampliado',
      (tester) async {
    final boundary = GlobalKey();
    _size(tester, const Size(320, 760));
    final wallets = (await tester.runAsync(_seed))!;
    await tester.pumpWidget(_App(
      wallets: wallets,
      boundary: boundary,
      textScale: 1.8,
      home: const Scaffold(body: SafeArea(child: NumberFormattingSetting())),
    ));
    final formats = find.text('Formato dos valores');
    await _waitFor(tester, formats);
    await tester.tap(formats);
    await _waitFor(tester, find.text('Personalizado'));
    await _transition(tester);
    final decimal = find.text('Separador decimal');
    await tester.ensureVisible(decimal);
    await _transition(tester);
    expect(tester.takeException(), isNull);
    await capture(tester, boundary, 'compacto-formatos-180');
    await tester.tap(decimal);
    await _waitFor(tester, find.byType(TextFormField));
    await _transition(tester);
    await tester.enterText(find.byType(TextFormField), '.');
    await tester.tap(find.text('Aplicar'));
    await _transition(tester);
    expect(appStateSettings['numberFormatDecimal'], '.');
    expect(appStateSettings['numberFormatDelimiter'], ',');
    expect(tester.takeException(), isNull);
  });

  _testInterface('compact navigation saves its tabs and follows their order',
      (tester) async {
    final boundary = GlobalKey();
    _size(tester, const Size(390, 840));
    final wallets = (await tester.runAsync(_seed))!;
    appStateSettings['appAnimations'] = AppAnimations.all.index;
    await tester.pumpWidget(_App(wallets: wallets, boundary: boundary));
    await _waitFor(tester, find.text('Saldo registrado'));
    await _waitUntil(tester, () => entireAppLoaded);

    await tester.longPress(find.bySemanticsLabel('Início'));
    await _waitFor(tester, find.byType(MobileNavigationSettingsPage));
    await _transition(tester);
    await tester.tap(find.byTooltip('Subir Extrato'));
    await tester.tap(find.byTooltip('Remover Orçamentos'));
    final addInvestment = find.widgetWithText(ActionChip, 'Investimentos');
    await tester.ensureVisible(addInvestment);
    await tester.tap(addInvestment);
    await _transition(tester);
    expect(find.widgetWithText(ListTile, 'Investimentos'), findsOneWidget);
    await capture(tester, boundary, 'compacto-barra-personalizavel');
    await tester.tap(find.text('Salvar barra'));
    await _waitFor(tester, find.bySemanticsLabel('Investimentos'));
    expect(mobileTabKeys(), ['transactions', 'home', 'more', 'investments']);
    expect((await getUserSettings())['lumeMobileTabs'], mobileTabKeys());

    await _transition(tester);
    await tester.dragFrom(const Offset(80, 165), const Offset(180, 0));
    await tester.pump();
    expect(pageNavigationFrameworkKey.currentState?.currentPage, 1);
    final animation = find
        .descendant(
          of: find.byType(FadeIndexedStack),
          matching: find.byType(SlideTransition),
        )
        .first;
    expect(tester.widget<SlideTransition>(animation).position.value.dx,
        lessThan(0));
    await _waitFor(tester, find.byType(LedgerSpendingSummary));
    await tester.tap(find.bySemanticsLabel('Investimentos'));
    await _transition(tester);
    expect(pageNavigationFrameworkKey.currentState?.currentPage, 18);
    expect(tester.takeException(), isNull);
  }, platform: TargetPlatform.android);

  _testInterface(
      'Android and Windows layouts save different charts and monthly flow',
      (tester) async {
    _size(tester, const Size(410, 860));
    final boundary = GlobalKey();
    final wallets = (await tester.runAsync(_seed))!;
    await tester.pumpWidget(_App(wallets: wallets, boundary: boundary));
    await _waitFor(tester, find.text('Fluxo do mês'));
    await _waitUntil(tester, () => entireAppLoaded);
    Navigator.of(navigatorKey.currentContext!)
        .push<void>(MaterialPageRoute(builder: (_) => const EditHomePage()));
    await _transition(tester);
    final catalog = find.text('Biblioteca de gráficos');
    await tester.ensureVisible(catalog);
    await tester.tap(catalog);
    await _transition(tester);
    await tester.tap(find.text(DashboardChartType.donut.group));
    await _transition(tester);
    final donut = find.ancestor(
        of: find.text(DashboardChartType.donut.title),
        matching: find.byType(ListTile));
    await tester.ensureVisible(donut);
    await tester.tap(find.descendant(of: donut, matching: find.byType(Switch)));
    await _transition(tester);
    expect(
        HomeLayoutProfile.android
            .isVisible(DashboardChartType.donut.preference),
        true);
    expect(
        HomeLayoutProfile.windows
            .isVisible(DashboardChartType.donut.preference),
        false);
    await capture(tester, boundary, 'compacto-biblioteca-graficos');
    await tester.binding.handlePopRoute();
    await _transition(tester);

    final monthly = find.text('Fluxo do mês');
    await _waitFor(tester, monthly);
    final flowRow =
        find.ancestor(of: monthly, matching: find.byType(HomePageEditRowEntry));
    await tester.ensureVisible(flowRow);
    await tester
        .tap(find.descendant(of: flowRow, matching: find.byType(Switch)));
    await _transition(tester);
    expect(HomeLayoutProfile.android.isVisible('showMonthlyFlow'), false);
    expect(HomeLayoutProfile.windows.isVisible('showMonthlyFlow'), true);

    await tester.binding.handlePopRoute();
    await _transition(tester);
    expect(find.text('Saldo registrado'), findsOneWidget);
    expect(find.text('Fluxo do mês'), findsNothing);
    expect(find.byType(CustomDashboardChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, platform: TargetPlatform.android);

  _testInterface('Por vir pago oferece reabertura e nova cópia com vencimento',
      (tester) async {
    final wallets = (await tester.runAsync(_seed))!;
    final entry = (await tester.runAsync(() async {
      final row = await database.getTransactionFromPk('expected');
      final paid = row.copyWith(paid: true);
      await database.update(database.transactions).replace(paid);
      return paid;
    }))!;
    _size(tester, const Size(360, 780));
    final boundary = GlobalKey();
    await tester.pumpWidget(_App(
        wallets: wallets,
        boundary: boundary,
        home: Stack(children: [
          AddTransactionPage(
              routesToPopAfterDelete: RoutesToPopAfterDelete.One,
              transaction: entry),
          GlobalSnackbar(key: snackbarKey),
        ])));
    await _waitFor(tester, find.text('Duplicar como pendente'));
    final button = find.text('Duplicar como pendente');
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await _transition(tester);
    await tester.ensureVisible(button);
    await _transition(tester);
    await capture(tester, boundary, 'por-vir-pago');
    await tester.tap(button);
    await _transition(tester);
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _transition(tester);
    expect(find.text('Desfazer pagamento'), findsOneWidget);
    await tester.tap(button);
    await _transition(tester);
    await tester.tap(find.descendant(
        of: find.byType(DatePickerDialog), matching: find.text('Duplicar')));
    await _transition(tester);
    await _waitUntil(
        tester, () => snackbarKey.currentState?.currentMessage != null);
    final copies = (await tester.runAsync(() =>
        (database.select(database.transactions)
              ..where((row) => row.name.equals(entry.name)))
            .get()))!;
    expect(copies, hasLength(2));
    expect(copies.singleWhere((item) => item.paid), entry);
    final copy = copies.singleWhere((item) => !item.paid);
    expect(copy.dateCreated, copy.originalDateDue);
    expect(copy.transactionPk, isNot(entry.transactionPk));
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  }, platform: TargetPlatform.android);

  _testInterface('pizza usa o cartão do painel em telas estreitas e largas',
      (tester) async {
    final wallets = (await tester.runAsync(_seed))!;
    final boundary = GlobalKey();
    appStateSettings['pieChartAllWallets'] = true;
    for (final width in [390.0, 1000.0]) {
      _size(tester, Size(width, 680));
      await tester.pumpWidget(_App(
          wallets: wallets,
          boundary: boundary,
          home: const Scaffold(
              body: SingleChildScrollView(child: HomePagePieChart()))));
      await _transition(tester);
      await _waitFor(tester, find.byType(PieChartWrapper));
      final cards = find.descendant(
          of: find.byType(HomePagePieChart), matching: find.byType(Card));
      expect(
          tester.widget<Card>(cards.first).margin, DashboardCardRow.cardMargin);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)));
      await _transition(tester);
      await planning.capture(tester, boundary, 'pizza-${width.toInt()}');
    }
  }, platform: TargetPlatform.android);

  for (final pinned in [false, true]) {
    _testInterface(
        'Dashboard budgets fit their column with pinned budgets = $pinned',
        (tester) async {
      _size(tester, const Size(1266, 780));
      final wallets = (await tester.runAsync(() async {
        final wallets = await _seed();
        if (pinned) {
          final now = DateTime.now();
          for (final (order, name) in ['Moradia e contas', 'Compras'].indexed) {
            await database
                .into(database.budgets)
                .insert(BudgetsCompanion.insert(
                  name: name,
                  amount: 2200,
                  startDate: DateTime(now.year, now.month),
                  endDate: DateTime(now.year, now.month + 1, 0),
                  pinned: const Value(true),
                  periodLength: 1,
                  order: order,
                ));
          }
        }
        return wallets;
      }))!;
      await tester.pumpWidget(_App(
        wallets: wallets,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: 646,
                child: DashboardCardRow(
                  first: const HomePageBudgets(),
                  second: const Card(
                    key: ValueKey('budget-peer'),
                    margin: DashboardCardRow.cardMargin,
                    child: SizedBox(height: 285),
                  ),
                  minimumPreviewHeight: 246,
                  maximumPreviewHeight: 576,
                ),
              ),
            ),
          ),
        ),
      ));
      final budgetPanel = find.byType(HomePageBudgets);
      final row = find.byType(DashboardCardRow);
      await _waitFor(
        tester,
        find.text(
            pinned ? 'Moradia e contas' : 'Nenhum orçamento fixado no painel.'),
      );
      expect(tester.getSize(budgetPanel).height, tester.getSize(row).height);
      expect(tester.getSize(budgetPanel).width, 320);
      final budgetSurface = tester.getRect(
        find.descendant(of: budgetPanel, matching: find.byType(Material)).first,
      );
      final peerSurface = tester.getRect(find
          .descendant(
            of: find.byKey(const ValueKey('budget-peer')),
            matching: find.byType(Material),
          )
          .first);
      expect(budgetSurface.top, peerSurface.top);
      expect(budgetSurface.height, peerSurface.height);
      if (pinned) {
        final visibleCard = find.byType(BudgetContainer).hitTestable();
        expect(visibleCard, findsOneWidget);
        expect(
          tester.getRect(visibleCard).right,
          lessThanOrEqualTo(tester.getRect(budgetPanel).right),
        );
        await tester.tap(find.byTooltip('Próximo orçamento'));
        await _transition(tester);
        await _waitFor(tester, find.text('Compras').hitTestable());
      } else {
        final nav = Navigator.of(navigatorKey.currentContext!);
        nav.push<void>(MaterialPageRoute(builder: (_) => const EditHomePage()));
        await _transition(tester);
        final catalog = find.ancestor(
          of: find.text('Biblioteca de gráficos'),
          matching: find.byType(ListTile),
        );
        expect(tester.getSize(catalog).width, greaterThan(400));
      }
      expect(tester.takeException(), isNull);
    });
  }
  _testInterface(
      'Pinned goal fills its paired surface and remains usable on a narrow screen',
      (tester) async {
    _size(tester, const Size(1266, 860));
    final wallets = (await tester.runAsync(() async {
      final wallets = await _seed();
      for (final (order, name) in [
        'Reserva de emergência',
        'Reforma da cozinha',
      ].indexed) {
        await database.into(database.objectives).insert(
              ObjectivesCompanion.insert(
                name: name,
                amount: 300000,
                order: order,
                endDate: Value(DateTime(DateTime.now().year + 1, 12, 31)),
                pinned: const Value(true),
                income: const Value(true),
              ),
            );
      }
      return wallets;
    }))!;
    const goals = HomePageObjectives(objectiveType: ObjectiveType.goal);
    await tester.pumpWidget(_App(
      wallets: wallets,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Center(
            child: SizedBox(
              width: 986,
              child: DashboardCardRow(
                first: goals,
                second: const Card(
                  key: ValueKey('goals-peer'),
                  margin: DashboardCardRow.cardMargin,
                  child: SizedBox(height: 340),
                ),
                minimumPreviewHeight: 246,
                maximumPreviewHeight: 576,
              ),
            ),
          ),
        ),
      ),
    ));
    await _waitFor(tester, find.text('Reserva de emergência').hitTestable());
    final goalSurface = tester.getRect(
      find
          .descendant(of: find.byWidget(goals), matching: find.byType(Material))
          .first,
    );
    final peerSurface = tester.getRect(find
        .descendant(
          of: find.byKey(const ValueKey('goals-peer')),
          matching: find.byType(Material),
        )
        .first);
    expect(goalSurface.width, peerSurface.width);
    expect(goalSurface.top, peerSurface.top);
    expect(goalSurface.bottom, peerSurface.bottom);
    expect(goalSurface.width, greaterThan(400));
    await tester.tap(find.byTooltip('Próxima meta'));
    await _transition(tester);
    await _waitFor(tester, find.text('Reforma da cozinha').hitTestable());
    expect(tester.takeException(), isNull);

    _size(tester, const Size(320, 800));
    await tester.pumpWidget(_App(
      wallets: wallets,
      textScale: 2,
      home: const Scaffold(body: SingleChildScrollView(child: goals)),
    ));
    await _waitFor(tester, find.text('Reserva de emergência').hitTestable());
    expect(find.byTooltip('Próxima meta').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('selection never modifies the source list or a different page', () {
    final original = globalSelectedID.value;
    addTearDown(() => globalSelectedID.value = original);
    final visible = ['a', 'b'];
    setTransactionSelection('ledger', visible);
    setTransactionSelection('scheduled', ['a']);
    toggleTransactionSelection('ledger', 'a', false);
    toggleTransactionSelection('ledger', 'b', true);
    expect(visible, ['a', 'b']);
    expect(globalSelectedID.value['ledger'], ['b']);
    expect(globalSelectedID.value['scheduled'], ['a']);
  });

  _testInterface('ledger promotes the subcategory and falls back to the parent',
      (tester) async {
    _size(tester, const Size(500, 800));
    final (wallets, parent, child, transaction) =
        (await tester.runAsync(() async {
      final wallets = await _seed();
      final parent = await database.getCategory('grocery').$2;
      final child = parent.copyWith(
        categoryPk: 'produce',
        name: 'Hortifruti',
        colour: const Value('0xffa53ad6'),
        mainCategoryPk: const Value('grocery'),
        emojiIconName: const Value('🍇'),
      );
      final transaction = (await (database.select(database.transactions)
            ..where((row) => row.transactionPk.equals('groceries')))
          .getSingle());
      return (wallets, parent, child, transaction);
    }))!;
    globalSelectedID.value = {
      ...globalSelectedID.value,
      'category-identity': [],
    };
    Future<void> render(bool hasSubcategory, {double scale = 1}) async {
      await tester.pumpWidget(_App(
        textScale: scale,
        wallets: wallets,
        home: Scaffold(
          body: TransactionEntry(
            openPage: const SizedBox(),
            transaction: transaction.copyWith(
                subCategoryFk: hasSubcategory
                    ? const Value('produce')
                    : const Value(null)),
            category: parent,
            subCategory: hasSubcategory ? child : null,
            ledgerPresentation: true,
            listID: 'category-identity',
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    await render(true);
    final keyIcon = find.byType(CategoryIcon);
    expect(tester.widget<CategoryIcon>(keyIcon).category, child);
    expect(find.text('Compras da semana'), findsOneWidget);
    expect(find.text('Hortifruti'), findsOneWidget);
    expect(find.text('Mercado'), findsOneWidget);
    final subtitle = tester.widget<TransactionCategoryNameLabel>(
      find.byWidgetPredicate((widget) =>
          widget is TransactionCategoryNameLabel && widget.category == child),
    );
    expect(subtitle.textColor, isNotNull);

    _size(tester, const Size(320, 800));
    await render(true, scale: 2);
    final title = find.text('Compras da semana');
    final category = find.text('Hortifruti');
    final amount = find.descendant(
      of: find.byType(TransactionEntry),
      matching: find.textContaining('150'),
    );
    expect(tester.widget<Text>(title).maxLines, 2);
    expect(tester.getTopLeft(amount.first).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(category).dy));
    expect(tester.takeException(), isNull);

    await render(false);
    expect(tester.widget<CategoryIcon>(keyIcon).category, parent);
    expect(find.text('Mercado'), findsOneWidget);
    expect(find.text('Hortifruti'), findsNothing);
  });

  _testInterface('Windows recent preview fits its peer and opens the ledger',
      (tester) async {
    _size(tester, const Size(1380, 900));
    final boundary = GlobalKey();
    final wallets = (await tester.runAsync(() async {
      final wallets = await _seed();
      final now = DateTime.now();
      for (var i = 0; i < 12; i++) {
        await database.into(database.transactions).insert(
              TransactionsCompanion.insert(
                transactionPk: Value('future-preview-$i'),
                name: 'Agendamento sintético $i',
                note: '',
                amount: -20,
                categoryFk: 'grocery',
                dateCreated: Value(DateTime(now.year, now.month, now.day + 2)),
                paid: const Value(false),
                type: const Value(TransactionSpecialType.upcoming),
              ),
            );
      }
      return wallets;
    }))!;
    await tester.pumpWidget(_App(wallets: wallets, boundary: boundary));
    await _waitFor(tester, find.byType(HomeTransactions));
    await _waitUntil(tester, () => entireAppLoaded);
    final preview = find.byKey(const ValueKey('recent-preview-list'));
    await _waitFor(tester, preview);
    final row =
        find.ancestor(of: preview, matching: find.byType(DashboardCardRow));
    expect(row, findsOneWidget);
    await _waitFor(tester, find.byType(LineChartWrapper));
    final button = find.ancestor(
      of: find.text('Ver tudo'),
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    );
    await tester.ensureVisible(button);
    await _transition(tester);
    expect(button.hitTestable(), findsOneWidget);
    expect(
        tester.getBottomLeft(button).dy,
        inInclusiveRange(
            tester.getBottomLeft(row).dy - 75, tester.getBottomLeft(row).dy));
    final list = tester.widget<ListView>(preview);
    expect(list.childrenDelegate.estimatedChildCount,
        lessThanOrEqualTo(HomeTransactions.maxEntries));
    expect(find.textContaining('Agendamento sintético'), findsNothing);
    await capture(tester, boundary, 'windows-painel-cartoes-adaptativos');
    await tester.ensureVisible(button);
    await _transition(tester);
    expect(button.hitTestable(), findsOneWidget);
    await tester.tap(button);
    await _transition(tester);
    await _waitFor(tester, find.byType(TransactionsListPage));
    expect(tester.takeException(), isNull);
  });

  _testInterface(
      'financial shell works at 320 px with large text and on desktop',
      (tester) async {
    _size(tester, const Size(320, 820));
    const statusBar = 74.0;
    tester.view.padding = const FakeViewPadding(top: statusBar);
    addTearDown(tester.view.resetPadding);
    appStateSettings['customNavBarShortcut2'] = 'goals';
    final wallets = (await tester.runAsync(_seed))!;

    final boundary = GlobalKey();
    await tester
        .pumpWidget(_App(wallets: wallets, textScale: 2, boundary: boundary));
    await _waitFor(tester, find.text('Saldo registrado'));
    await _waitUntil(tester, () => entireAppLoaded);
    await _waitFor(tester, _amount('850,00'));

    final compactTitle = find.text('Pessoa Demo');
    expect(compactTitle.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(compactTitle).dy, greaterThan(statusBar));
    expect(tester.getSize(compactTitle).height, lessThan(100));
    expect(find.text('Panorama'), findsNothing);
    expect(find.text('Parcelas'), findsNothing);
    expect(find.text('Diário'), findsNothing);
    expect(find.text('Importar'), findsNothing);
    expect(find.text('Aparência'), findsNothing);
    expect(find.text('Extrato').hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel('Extrato'), findsOneWidget);
    await capture(tester, boundary, 'compacto-320-painel-200');
    tester.view.resetPadding();
    await tester
        .pumpWidget(_App(wallets: wallets, textScale: 1.6, boundary: boundary));
    await _transition(tester);

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(NavigationSidebar), findsNothing);
    expect(find.byType(BottomNavBar), findsOneWidget);
    expect(find.text('Saldo registrado'), findsOneWidget);
    expect(find.text('Fluxo do mês'), findsOneWidget);
    expect(_amount('1.140,00'), findsOneWidget);
    expect(_amount('850,00'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final period = find.byTooltip('Selecionar período');
    await tester.ensureVisible(period);
    await tester.tap(period);
    await _transition(tester);
    await tester.tap(find.text('Mês anterior'));
    await _waitFor(tester, find.textContaining(RegExp(r'^\+.*60,00')));
    expect(_amount('850,00'), findsNothing);
    expect(_amount('1.140,00'), findsOneWidget);
    await tester.tap(period);
    await _transition(tester);
    await tester.tap(find.text('Mês atual'));
    await _waitFor(tester, _amount('850,00'));

    await tester.tap(find.bySemanticsLabel('Extrato'));
    await _waitFor(tester, find.byType(LedgerSpendingSummary));

    expect(find.byType(TransactionsListPage), findsOneWidget);
    final ledger = tester
        .widget<LedgerSpendingSummary>(find.byType(LedgerSpendingSummary));
    final flows = {
      for (final flow in ledger.flows) flow.currency.toUpperCase(): flow
    };
    expect(flows.keys, unorderedEquals(['BRL', 'USD']));
    expect(flows['BRL']!.net, 850);
    expect(flows['USD']!.net, 400);
    await capture(tester, boundary, 'compacto-320-extrato');
    expect(tester.takeException(), isNull);

    await tester.tap(find.bySemanticsLabel('Novo lançamento'));
    await _waitFor(tester, find.byType(SelectTitle));
    await _transition(tester);
    await tester.binding.handlePopRoute();
    await _transition(tester);
    await _waitFor(tester, find.byType(AddTransactionPage));
    expect(find.byType(SelectTitle), findsNothing);
    expect(find.text('Valor').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    final back = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Voltar',
    );
    expect(back, findsOneWidget);
    await tester.binding.handlePopRoute();
    await _waitFor(tester, find.bySemanticsLabel('Mais'));

    await tester.tap(find.bySemanticsLabel('Mais'));
    await _waitFor(tester, find.byType(DestinationDirectory));
    await capture(tester, boundary, 'compacto-320-explorar');
    final destinationSearch = find.descendant(
      of: find.byType(DestinationDirectory),
      matching: find.byType(TextField),
    );
    await tester.enterText(destinationSearch, 'aparencia');
    await _transition(tester);
    expect(find.text('Aparência'), findsOneWidget);
    expect(find.text('Diário financeiro'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.bySemanticsLabel('Início'));
    await _waitFor(tester, find.text('Saldo registrado'));
    expect(
        find.descendant(
            of: find.byType(HomePage), matching: find.byType(CentaventoLogo)),
        findsOneWidget);
    tester.view.physicalSize = const Size(1360, 850);
    await tester.pumpWidget(_App(wallets: wallets, boundary: boundary));
    await _waitFor(tester, _amount('850,00'));
    await _transition(tester);

    expect(tester.getSize(find.byType(NavigationSidebar)).width, 248);
    expect(find.byType(BottomNavBar), findsOneWidget);
    expect(find.text('Saldo registrado'), findsOneWidget);
    final homeScroll = find
        .descendant(
            of: find.byType(HomePage), matching: find.byType(Scrollable))
        .first;
    tester.state<ScrollableState>(homeScroll).position.jumpTo(0);
    await _transition(tester);
    final heading = find.text('Pessoa Demo');
    expect(heading.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(heading).dy, inInclusiveRange(0, 110));
    await _waitFor(tester, find.byType(LineChartWrapper));
    await _transition(tester);
    final logo = find.byType(CentaventoLogo);
    expect(find.descendant(of: find.byType(NavigationSidebar), matching: logo),
        findsOneWidget);
    expect(find.descendant(of: find.byType(HomePage), matching: logo),
        findsNothing);
    await capture(tester, boundary, 'windows-painel');
    final sidebar = find.byType(NavigationSidebar);
    expect(find.descendant(of: sidebar, matching: find.text('Finanças')),
        findsOneWidget);
    expect(find.bySemanticsLabel('Pagamentos agendados'), findsOneWidget);
    await capture(tester, boundary, 'windows-menu-expandido');

    await tester.tap(find.byTooltip('Menu de criação'));
    await _waitFor(tester, find.text('Nova categoria'));
    expect(find.text('Novo orçamento'), findsOneWidget);
    await capture(tester, boundary, 'windows-menu-criacao');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _transition(tester);
    expect(find.text('Nova categoria'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Configurações'));
    await _waitFor(tester, find.byType(SettingsPageFramework));
    await capture(tester, boundary, 'windows-menu-configuracoes');
    await tester.tap(find.bySemanticsLabel('Início'));
    await _waitFor(tester, find.byType(HomePage));

    tester.view.physicalSize = const Size(690, 720);
    await tester
        .pumpWidget(_App(wallets: wallets, textScale: 1.6, boundary: boundary));
    await _transition(tester);
    expect(tester.getSize(sidebar).width, 66);
    expect(find.descendant(of: sidebar, matching: logo), findsOneWidget);
    expect(find.descendant(of: find.byType(HomePage), matching: logo),
        findsNothing);
    expect(find.bySemanticsLabel('Buscar no aplicativo'), findsOneWidget);
    expect(find.descendant(of: sidebar, matching: find.text('Finanças')),
        findsNothing);
    expect(tester.takeException(), isNull);
    await capture(tester, boundary, 'windows-menu-compacto');
    tester.view.physicalSize = const Size(1360, 850);
    await tester.pumpWidget(_App(wallets: wallets, boundary: boundary));
    await _transition(tester);
    for (final chart in DashboardChartKind.values) {
      appStateSettings[chart.preference + 'FullScreen'] = true;
    }
    await tester.pumpWidget(_App(wallets: wallets, boundary: boundary));
    await _transition(tester);
    expect(find.byType(DashboardChart), findsWidgets);
    final chartHeading = find.text(DashboardChartKind.weeklyFlow.title);
    await tester.ensureVisible(chartHeading);
    await _transition(tester);
    await _waitFor(tester, find.text('+ Entradas'));
    expect(find.text('Gráfico indisponível.'), findsNothing);
    await capture(tester, boundary, 'desktop-graficos-personalizados');
    for (final chart in DashboardChartKind.values) {
      appStateSettings[chart.preference + 'FullScreen'] = false;
    }
    await tester.pumpWidget(_App(wallets: wallets, boundary: boundary));
    await _transition(tester);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await _waitFor(tester, find.byType(Dialog));
    await capture(tester, boundary, 'windows-explorar');

    final dialogSearch = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(dialogSearch, 'aparencia');
    await _transition(tester);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Aparência'),
      ),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _transition(tester);
    expect(find.byType(Dialog), findsNothing);

    await tester.tap(find.bySemanticsLabel('Lançamentos'));
    await _waitFor(tester, find.byType(LedgerSpendingSummary));

    final entry = find.text('Compras da semana');
    await _waitFor(tester, entry);
    await capture(tester, boundary, 'windows-extrato');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await _waitFor(tester, find.byType(AddTransactionPage));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Valor').hitTestable(), findsOneWidget);
    expect(find.text('Mercado'), findsWidgets);
    expect(
      find.textContaining(RegExp(r'(?:^|[^0-9])150(?:,00)?(?:$|[^0-9])')),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
    final save = find.ancestor(
      of: find.text('Salvar alterações'),
      matching: find.byType(Button),
    );
    expect(save.hitTestable(), findsOneWidget);
    expect(tester.getSize(save).height, lessThan(100));
    await capture(tester, boundary, 'windows-lancamento');
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('backup destinations fit mobile and create a real local copy',
      (tester) async {
    final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('centavento-data-widget-')))!;
    late FinanceDataService data;
    try {
      await tester.runAsync(() async {
        await _seed();
        await sharedPreferences.setString(
            'userSettings', jsonEncode(appStateSettings));
        await FinanceDataService.initialize(database, sharedPreferences, root);
        data = FinanceDataService.instance!;
      });
      final boundary = GlobalKey();
      final screen = MaterialApp(
        theme: getDarkTheme(),
        home: Scaffold(
          body: RepaintBoundary(key: boundary, child: const DataPage()),
        ),
      );
      _size(tester, const Size(320, 820));
      await tester.pumpWidget(screen);
      await tester.pumpAndSettle();
      expect(find.text('Sincronização pela rede local'), findsOneWidget);
      expect(find.text('Backup automático'), findsOneWidget);
      expect(find.text('Salvar em outra pasta'), findsOneWidget);
      expect(find.text('Importar backup'), findsOneWidget);
      final local = find.text('Criar backup').first;
      await tester.ensureVisible(local);
      await tester.runAsync(() async {
        await tester.tap(local);
        while (data.busy) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(await data.listBackups(BackupDestination.local), hasLength(1));
        final last = data.lastBackup(BackupDestination.local);
        expect(
            await data.saveLocalAs((file, name) async {
              expect(await file.exists(), isTrue);
              return false;
            }),
            isFalse);
        expect(data.lastBackup(BackupDestination.local), last);
        expect(await data.listBackups(BackupDestination.local), hasLength(1));
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      _size(tester, const Size(1120, 1080));
      await tester.pumpWidget(screen);
      await tester.pumpAndSettle();
      final scrollable =
          tester.state<ScrollableState>(find.byType(Scrollable).first);
      scrollable.position.jumpTo(0);
      await tester.pumpAndSettle();
      await capture(tester, boundary, 'windows-backups');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      FinanceDataService.instance?.dispose();
      await tester.runAsync(() async {
        try {
          await database.close().timeout(const Duration(seconds: 5));
        } finally {
          await root.delete(recursive: true);
        }
      });
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
}

Future<List<TransactionWallet>> _seed() async {
  final now = DateTime.now();
  final current = DateTime(now.year, now.month, now.day, 10);
  final previous = DateTime(now.year, now.month, 0, 10);
  for (final (index, code, name, currency) in [
    (0, '0', 'Conta demo', 'BRL'),
    (1, 'foreign', 'Conta internacional', 'USD'),
  ]) {
    await database.into(database.wallets).insert(WalletsCompanion.insert(
          walletPk: Value(code),
          name: name,
          order: index,
          currency: Value(currency),
          homePageWidgetDisplay:
              const Value([HomePageWidgetDisplay.WalletSwitcher]),
        ));
  }
  for (final (index, code, name, icon) in [
    (0, 'income', 'Salário', 'centavento-income.png'),
    (1, 'grocery', 'Mercado', 'centavento-groceries.png'),
    (2, '0', 'Ajuste', 'centavento-wallet.png'),
  ]) {
    await database.into(database.categories).insert(CategoriesCompanion.insert(
          categoryPk: Value(code),
          name: name,
          order: index,
          iconName: Value(icon),
          income: Value(code == 'income'),
        ));
  }

  Future<void> record(
    String id,
    String name,
    double amount,
    String category, {
    String wallet = '0',
    DateTime? date,
    bool paid = true,
    String? pair,
  }) =>
      database.into(database.transactions).insert(TransactionsCompanion.insert(
            transactionPk: Value(id),
            name: name,
            amount: amount,
            note: '',
            categoryFk: category,
            walletFk: Value(wallet),
            dateCreated: Value(date ?? current),
            originalDateDue: Value(date ?? current),
            income: Value(amount >= 0),
            paid: Value(paid),
            type: Value(paid ? null : TransactionSpecialType.upcoming),
            pairedTransactionFk: Value(pair),
          ));

  await record('salary', 'Pagamento mensal', 1000, 'income');
  await record('groceries', 'Compras da semana', -150, 'grocery');
  await record('previous', 'Receita anterior', 60, 'income', date: previous);
  await record('balance', 'Ajuste inicial', 300, '0');
  await record('expected', 'Receita pendente', 900, 'income', paid: false);
  await record('usd-income', 'Serviço remoto', 500, 'income',
      wallet: 'foreign');
  await record('usd-expense', 'Compras internacionais', -100, 'grocery',
      wallet: 'foreign');
  await record('transfer-origin', 'Transferência enviada', -70, 'grocery');
  await record('transfer-destination', 'Transferência recebida', 14, 'income',
      wallet: 'foreign', pair: 'transfer-origin');
  await (database.update(database.transactions)
        ..where((table) => table.transactionPk.equals('transfer-origin')))
      .write(const TransactionsCompanion(
          pairedTransactionFk: Value('transfer-destination')));
  return database.getAllWallets();
}

class _App extends StatelessWidget {
  const _App({
    required this.wallets,
    this.textScale = 1,
    this.boundary,
    this.home,
  });

  final List<TransactionWallet> wallets;
  final double textScale;
  final GlobalKey? boundary;
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: boundary,
      child: EasyLocalization(
        supportedLocales: const [Locale('pt')],
        startLocale: const Locale('pt'),
        saveLocale: false,
        path: 'assets/translations/generated',
        assetLoader: const planning.FixtureLoader(),
        child: Builder(
          builder: (context) => MultiProvider(
            providers: [
              Provider<AllWallets>.value(
                value: AllWallets(
                  list: wallets,
                  indexedByPk: {
                    for (final wallet in wallets) wallet.walletPk: wallet,
                  },
                ),
              ),
              ChangeNotifierProvider<SelectedWalletPk>(
                create: (_) => SelectedWalletPk(selectedWalletPk: '0'),
              ),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: getDarkTheme(),
              navigatorKey: navigatorKey,
              shortcuts: shortcuts,
              actions: keyboardIntents,
              locale: context.locale,
              localizationsDelegates: context.localizationDelegates,
              supportedLocales: context.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                ),
                child: child!,
              ),
              home: home ??
                  Builder(builder: (context) {
                    final width = getWidthNavigationSidebar(context);
                    return Row(
                      children: [
                        if (width > 0) NavigationSidebar(key: sidebarStateKey),
                        Expanded(
                          child: PageNavigationFramework(
                            key: pageNavigationFrameworkKey,
                            widthSideNavigationBar: width,
                          ),
                        ),
                      ],
                    );
                  }),
            ),
          ),
        ),
      ),
    );
  }
}

Finder _amount(String value) => find.textContaining(
      RegExp('(?:^|[^0-9])' + RegExp.escape(value) + r'(?:$|[^0-9])'),
    );

void _testInterface(String description, WidgetTesterCallback check,
    {TargetPlatform platform = TargetPlatform.windows}) {
  testWidgets(description, (tester) async {
    final semantics = tester.ensureSemantics();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channels = [
      MethodChannel('plugins.flutter.io/quick_actions'),
      MethodChannel('dexterous.com/flutter/local_notifications'),
    ];
    if (platform == TargetPlatform.android) {
      for (final channel in channels) {
        messenger.setMockMethodCallHandler(channel, (_) async => null);
      }
      addTearDown(() {
        for (final channel in channels) {
          messenger.setMockMethodCallHandler(channel, null);
        }
      });
    }
    final report = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) {
        debugPrint(details.toString());
      }
      report?.call(details);
    };
    try {
      await check(tester);
    } finally {
      FlutterError.onError = report;
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      var closed = false;
      final closing = database.close().then((_) => closed = true);
      for (var tick = 0; !closed && tick < 40; tick++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(closed, isTrue, reason: 'SQLite streams must close after unmount');
      await closing;
    }
  }, variant: TargetPlatformVariant({platform}));
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _transition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 420));
}

Future<void> _waitUntil(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 80; i++) {
    if (ready()) return;
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(ready(), isTrue, reason: 'Navigation startup should finish');
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 80; i++) {
    final exception = tester.takeException();
    if (exception != null) fail(exception.toString());
    if (finder.evaluate().isNotEmpty) return;
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 120));
  }
  expect(finder, findsWidgets);
}
