import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/pages/budgetsListPage.dart';
import 'package:budget/pages/objectivesListPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/planningOverview.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

late Map<String, dynamic> portugueseFixture;

class FixtureLoader extends AssetLoader {
  const FixtureLoader();

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) =>
      Future.value(Map.of(portugueseFixture));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    portugueseFixture = jsonDecode(
            await File('assets/translations/generated/pt.json').readAsString())
        as Map<String, dynamic>;
    await loadCurrencyJSON();
    for (final (family, file) in const [
      ('DMSans', 'assets/fonts/DMSans-Regular.ttf'),
      ('Inter', 'assets/fonts/Inter-Regular.ttf'),
      ('InstrumentSerif', 'assets/fonts/InstrumentSerif-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      final loader = FontLoader(family)..addFont(rootBundle.load(file));
      await loader.load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings.addAll({
      'appAnimations': AppAnimations.disabled.index,
      'customNumberFormat': true,
      'numberFormatDelimiter': '.',
      'numberFormatDecimal': ',',
      'shortNumberFormat': 'none',
      'showTotalSpentForBudget': true,
    });
    database = FinanceDatabase(NativeDatabase.memory());
  });

  for (final (name, size, scale) in [
    ('mobile', const Size(320, 800), 2.0),
    ('desktop', const Size(1360, 860), 1.0),
  ]) {
    testWidgets('real budget filters and values on $name', (tester) async {
      resize(tester, size);
      tester.view.padding = const FakeViewPadding(top: 30);
      addTearDown(tester.view.resetPadding);
      final wallets = (await tester.runAsync(seed))!;
      final boundary = GlobalKey();
      try {
        await tester.pumpWidget(Harness(
          page: const BudgetsListPage(enableBackButton: false),
          wallets: wallets,
          textScale: scale,
          boundary: boundary,
        ));
        await tester.pumpAndSettle();
        final all = find.text('Todos');
        await waitVisible(tester, all);
        expect(tester.getTopLeft(find.text('Orçamentos')).dy, greaterThan(30));
        expect(find.text('2 de 4 em andamento'), findsOneWidget);
        final other = find.text('Outros períodos');
        await tester.ensureVisible(other);
        await tester.pumpAndSettle();
        await tester.tap(other);
        await tester.pump();
        await waitVisible(tester, find.text('Curso anterior'));
        expect(find.text('Mercado mensal'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Em andamento'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Em andamento'));
        await tester.pump();
        await waitVisible(tester, find.text('Mercado mensal'));
        expect(find.text('Curso anterior'), findsNothing);

        final card = find.ancestor(
          of: find.text('Mercado mensal'),
          matching: find.byType(PlanningItem),
        );
        final spent =
            find.descendant(of: card, matching: find.textContaining('120'));
        await waitVisible(tester, spent);
        expect(find.descendant(of: card, matching: find.textContaining('30%')),
            findsOneWidget);
        final pending = find.descendant(
          of: card,
          matching: find.textContaining(RegExp(r'Pendente.*45')),
        );
        await waitVisible(tester, pending);
        expect(find.text('Orçamento arquivado'), findsNothing);
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (name == 'desktop') {
          await capture(tester, boundary, 'windows-orcamentos');
        }
      } finally {
        await _disposeHarness(tester);
      }
    });

    testWidgets('real goal values and deadline on $name', (tester) async {
      resize(tester, size);
      final wallets = (await tester.runAsync(seed))!;
      final boundary = GlobalKey();
      try {
        await tester.pumpWidget(Harness(
          page: const ObjectivesListPage(backButton: false),
          wallets: wallets,
          textScale: scale,
          boundary: boundary,
        ));
        await tester.pumpAndSettle();
        final nameFinder = find.text('Reserva de longo prazo');
        await waitVisible(tester, nameFinder);
        expect(
            tester.renderObject<RenderParagraph>(nameFinder).didExceedMaxLines,
            isFalse);
        final card =
            find.ancestor(of: nameFinder, matching: find.byType(PlanningItem));
        final itemProgress = find.descendant(
          of: card,
          matching: find.textContaining(RegExp(r'Objetivo.*800.*25%')),
        );
        await waitVisible(tester, itemProgress);
        expect(
            find.descendant(
              of: card,
              matching: find.textContaining('Economia · Até'),
            ),
            findsOneWidget);
        expect(find.text('Meta arquivada'), findsNothing);
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (name == 'desktop') await capture(tester, boundary, 'windows-metas');
        if (name == 'mobile') await capture(tester, boundary, 'compacto-metas');
      } finally {
        await _disposeHarness(tester);
      }
    });
  }
}

Future<void> _disposeHarness(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  var closed = false;
  final closing = database.close().then((_) => closed = true);
  for (var tick = 0; !closed && tick < 20; tick++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(closed, isTrue, reason: 'SQLite streams must close after unmount');
  await closing;
}

void resize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<List<TransactionWallet>> seed() async {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final prev = DateTime(now.year, now.month, now.day - 7);
  final future = DateTime(now.year, now.month, now.day + 8);
  await database.into(database.wallets).insert(WalletsCompanion.insert(
        walletPk: const Value('0'),
        name: 'Conta demo',
        order: 0,
        currency: const Value('BRL'),
      ));
  for (final (i, id, label) in [
    (0, 'shop', 'Mercado'),
    (1, 'saving', 'Economia')
  ]) {
    await database.into(database.categories).insert(CategoriesCompanion.insert(
          categoryPk: Value(id),
          name: label,
          order: i,
          income: Value(i == 1),
        ));
  }
  for (final (i, label, amount, start, end, recurrence, archived) in [
    (
      0,
      'Mercado mensal',
      400.0,
      today,
      future,
      BudgetReoccurence.monthly,
      false
    ),
    (1, 'Curso anterior', 900.0, prev, prev, BudgetReoccurence.custom, false),
    (
      2,
      'Próxima viagem',
      750.0,
      future,
      future,
      BudgetReoccurence.custom,
      false
    ),
    (
      3,
      'Compras livres',
      530.0,
      today,
      future,
      BudgetReoccurence.custom,
      false
    ),
    (
      4,
      'Orçamento arquivado',
      80.0,
      today,
      future,
      BudgetReoccurence.custom,
      true
    ),
  ]) {
    await database.into(database.budgets).insert(BudgetsCompanion.insert(
          budgetPk: Value('budget-$i'),
          name: label,
          amount: amount,
          startDate: start,
          endDate: end,
          periodLength: 1,
          order: i,
          reoccurrence: Value(recurrence),
          archived: Value(archived),
          categoryFks: const Value(['shop']),
        ));
  }
  for (final (id, label, date, archived) in [
    ('goal-1', 'Reserva de longo prazo', future, false),
    ('goal-2', 'Reforma da cozinha', prev, false),
    ('goal-3', 'Meta arquivada', future, true),
  ]) {
    await database.into(database.objectives).insert(ObjectivesCompanion.insert(
          objectivePk: Value(id),
          name: label,
          amount: 800,
          order: 0,
          endDate: Value(date),
          archived: Value(archived),
          income: const Value(true),
          iconName: const Value('centavento-investments.png'),
        ));
  }
  for (final (label, amount, category, paid, objective) in [
    ('Alimentos', -120.0, 'shop', true, null),
    ('Produtos de limpeza', -45.0, 'shop', false, null),
    ('Economia mensal', 200.0, 'saving', true, 'goal-1'),
  ]) {
    final created = DateTime(now.year, now.month, now.day, 9);
    await database
        .into(database.transactions)
        .insert(TransactionsCompanion.insert(
          name: label,
          amount: amount,
          note: '',
          categoryFk: category,
          dateCreated: Value(created),
          originalDateDue: Value(created),
          income: Value(amount >= 0),
          paid: Value(paid),
          objectiveFk: Value(objective),
          type: Value(paid ? null : TransactionSpecialType.upcoming),
        ));
  }
  return database.getAllWallets();
}

class Harness extends StatelessWidget {
  const Harness({
    required this.page,
    required this.wallets,
    required this.textScale,
    required this.boundary,
  });

  final Widget page;
  final List<TransactionWallet> wallets;
  final double textScale;
  final GlobalKey boundary;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        key: boundary,
        child: EasyLocalization(
          supportedLocales: const [Locale('pt')],
          startLocale: const Locale('pt'),
          saveLocale: false,
          path: 'assets/translations/generated',
          assetLoader: const FixtureLoader(),
          child: Builder(
            builder: (context) => Provider<AllWallets>.value(
              value: AllWallets(
                list: wallets,
                indexedByPk: {
                  for (final wallet in wallets) wallet.walletPk: wallet
                },
              ),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: getDarkTheme(),
                locale: context.locale,
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(textScale),
                  ),
                  child: child!,
                ),
                home: page,
              ),
            ),
          ),
        ),
      );
}

Future<void> waitVisible(WidgetTester tester, Finder finder) async {
  for (var tries = 0; tries < 30; tries++) {
    final exception = tester.takeException();
    if (exception != null) fail(exception.toString());
    if (finder.evaluate().isNotEmpty) return;
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 35)));
    await tester.pump(const Duration(milliseconds: 120));
  }
  print('Displayed: ' +
      tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .whereType<String>()
          .join(' / '));
  expect(finder, findsWidgets);
}

Future<void> capture(
    WidgetTester tester, GlobalKey boundary, String name) async {
  final directory = Platform.environment['LUME_SCREENSHOT_DIR'];
  if (directory == null) return;
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    final render =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage(pixelRatio: 1);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = await File('$directory/$name.png').create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}
