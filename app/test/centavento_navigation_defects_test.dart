import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/first_run.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/editHomePage.dart';
import 'package:budget/pages/settingsPage.dart';
import 'package:budget/pages/transactionsListPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/languageMap.dart' show loadLanguageNamesJSON;
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/bottomNavBar.dart';
import 'package:budget/widgets/destinationDirectory.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/lume/studio.dart' show MigrationPage;
import 'package:budget/widgets/importDB.dart';
import 'package:budget/widgets/transactionLedgerPresentation.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as planning;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    planning.portugueseFixture = jsonDecode(
      await rootBundle.loadString('assets/translations/generated/pt.json'),
    ) as Map<String, dynamic>;
    await loadCurrencyJSON();
    await loadLanguageNamesJSON();
    for (final (family, files) in const [
      (
        'DMSans',
        ['assets/fonts/DMSans-Regular.ttf', 'assets/fonts/DMSans-Bold.ttf']
      ),
      (
        'Inter',
        ['assets/fonts/Inter-Regular.ttf', 'assets/fonts/Inter-Bold.ttf']
      ),
      ('InstrumentSerif', ['assets/fonts/InstrumentSerif-Regular.ttf']),
      ('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']),
    ]) {
      final loader = FontLoader(family);
      for (final file in files) {
        loader.addFont(rootBundle.load(file));
      }
      await loader.load();
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings.addAll({
      'hasOnboarded': true,
      'selectedWalletPk': '0',
      'appAnimations': AppAnimations.all.index,
      'askForTransactionTitle': true,
      'askForTransactionNoteWithTitle': false,
    });
  });

  for (final (mode, size, textScale, animations) in [
    ('compact', const Size(320, 850), 2.0, AppAnimations.all),
    ('desktop', const Size(1300, 780), 1.0, AppAnimations.disabled),
  ]) {
    testWidgets('ledger pins the active day below the title on $mode',
        (tester) async {
      database = FinanceDatabase(NativeDatabase.memory());
      appStateSettings['appAnimations'] = animations.index;
      appStateSettings['showTransactionsMonthlySpendingSummary'] = true;
      planning.resize(tester, size);
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.resetPadding);
      final boundary = GlobalKey();
      final now = DateTime.now();
      final first = DateTime(now.year, now.month, 2);
      final second = DateTime(now.year, now.month, 1);

      try {
        final wallets = (await tester.runAsync(() async {
          final wallets = await _seedWallet();
          for (var index = 0; index < 28; index++) {
            final day = index < 14 ? first : second;
            await database.into(database.transactions).insert(
                  TransactionsCompanion.insert(
                    transactionPk: Value('fixture-$index'),
                    name: 'Despesa de exemplo $index',
                    note: '',
                    amount: -15,
                    categoryFk: 'sample',
                    dateCreated: Value(day),
                    paid: const Value(true),
                  ),
                );
          }
          return wallets;
        }))!;

        await tester.pumpWidget(planning.Harness(
          boundary: boundary,
          wallets: wallets,
          textScale: textScale,
          page: const TransactionsListPage(),
        ));

        final title = find.text(size.width >= 540 ? 'Lançamentos' : 'Extrato');
        await planning.waitVisible(tester, title);
        final appBarBottom = tester.getBottomLeft(find.byType(AppBar)).dy;
        expect(tester.getTopLeft(title).dy, greaterThanOrEqualTo(24));
        final summary = find.byType(LedgerSpendingSummary);
        await planning.waitVisible(tester, summary);
        expect(tester.getTopLeft(summary).dy - appBarBottom, lessThan(65));
        final headings = find.byType(LedgerDayHeading);
        await planning.waitVisible(tester, headings);
        final firstHeading = find.byWidgetPredicate(
            (w) => w is LedgerDayHeading && w.pinned && w.date == first);
        final secondHeading = find.byWidgetPredicate(
            (w) => w is LedgerDayHeading && w.pinned && w.date == second);
        await planning.capture(
            tester,
            boundary,
            mode == 'compact'
                ? 'compacto-extrato-resumo'
                : 'desktop-extrato-resumo');
        final dragStart = Offset(size.width / 2, size.height * 0.68);

        await tester.dragFrom(dragStart, const Offset(0, -450));
        await tester.pumpAndSettle();
        expect(firstHeading, findsOneWidget);
        expect(tester.getTopLeft(firstHeading).dy, closeTo(appBarBottom, 1));
        expect(find.textContaining('Despesa de exemplo').hitTestable(),
            findsWidgets);

        for (var step = 0; step < 16; step++) {
          await tester.dragFrom(dragStart, const Offset(0, -180));
          await tester.pumpAndSettle();
          if (secondHeading.evaluate().isNotEmpty &&
              (tester.getTopLeft(secondHeading).dy - appBarBottom).abs() < 1) {
            break;
          }
        }
        expect(secondHeading, findsOneWidget);
        expect(tester.getTopLeft(secondHeading).dy, closeTo(appBarBottom, 1));
        expect(tester.getBottomLeft(title).dy,
            lessThan(tester.getTopLeft(secondHeading).dy));
        expect(tester.takeException(), isNull);
        await planning.capture(
            tester,
            boundary,
            mode == 'compact'
                ? 'compacto-extrato-fixo'
                : 'desktop-extrato-fixo');
      } finally {
        await _closeFixture(tester);
      }
    }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
  }

  testWidgets('editing the dashboard keeps its heading above the instructions',
      (tester) async {
    database = FinanceDatabase(NativeDatabase.memory());
    appStateSettings['showExtraInfoText'] = true;
    planning.resize(tester, const Size(320, 820));
    final boundary = GlobalKey();

    try {
      final wallets = (await tester.runAsync(_seedWallet))!;
      await tester.pumpWidget(planning.Harness(
        boundary: boundary,
        wallets: wallets,
        textScale: 2,
        page: EditHomePage(),
      ));
      final title = find.text('Editar início');
      final instructions = find.text('Toque em cada seção para personalizar');
      await planning.waitVisible(tester, instructions);
      expect(title, findsOneWidget);
      expect(tester.getBottomLeft(title).dy,
          lessThan(tester.getTopLeft(instructions).dy));
      expect(tester.takeException(), isNull);
      await planning.capture(tester, boundary, 'compacto-editar-inicio-200');
    } finally {
      await _closeFixture(tester);
    }
  });
  testWidgets('mobile search favors an exact title over descriptions',
      (tester) async {
    database = FinanceDatabase(NativeDatabase.memory());
    planning.resize(tester, const Size(420, 860));
    final scroll = ScrollController();
    try {
      final wallets = (await tester.runAsync(_seedWallet))!;
      await tester.pumpWidget(planning.Harness(
        boundary: GlobalKey(),
        wallets: wallets,
        textScale: 1,
        page: Scaffold(body: DestinationDirectory(scrollController: scroll)),
      ));
      final search = find.byType(TextField);
      await planning.waitVisible(tester, search);
      await tester.enterText(search, ' CATEGORIAS ');
      await tester.pumpAndSettle();
      expect(find.text('Categorias'), findsOneWidget);
      expect(find.text('Novo item'), findsNothing);
      await tester.enterText(search, 'classificacao');
      await tester.pumpAndSettle();
      expect(find.text('Categorias'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await _closeFixture(tester);
      scroll.dispose();
    }
  });
  for (final (size, scale) in [
    (const Size(390, 844), 1.0),
    (const Size(320, 680), 1.8),
  ]) {
    testWidgets('More menu and settings search on $size', (tester) async {
      database = FinanceDatabase(NativeDatabase.memory());
      planning.resize(tester, size);
      final boundary = GlobalKey();
      try {
        final wallets = (await tester.runAsync(_seedWallet))!;
        await tester.pumpWidget(planning.Harness(
          boundary: boundary,
          wallets: wallets,
          textScale: scale,
          page: Scaffold(
            body: const MoreActionsPage(),
            bottomNavigationBar: BottomNavBar(
              currentNavigationStackedIndex: 3,
              onChanged: (_) {},
            ),
          ),
        ));
        await planning.waitVisible(tester, find.byType(TextField));
        await tester.pumpAndSettle();
        for (final label in ['Contas', 'Categorias', 'Agendado', 'Metas']) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.text('Widgets do Android'), findsOneWidget);
        final menu = tester.element(find.byType(MoreActionsPage));
        final icons = tester.widgetList<Image>(find.byType(Image)).toList();
        await tester.runAsync(() => Future.wait([
              for (final icon in icons) precacheImage(icon.image, menu),
            ]));
        await tester.pumpAndSettle();
        await planning.capture(tester, boundary, 'menu-${size.width.toInt()}');
        await tester.enterText(find.byType(TextField), 'rever tour');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rever tour'));
        await tester.pumpAndSettle();
        expect(find.byType(FirstRunTour), findsOneWidget);
        expect(find.text('Restaurar um backup'), findsNothing);
        await tester.tap(find.text('Pular tour'));
        await tester.pumpAndSettle();
        expect(find.byType(FirstRunTour), findsNothing);
        expect((await tester.runAsync(database.getAllWallets))!.length, 1);
        await tester.tap(find.byTooltip('Limpar busca'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Configurações'));
        await planning.waitVisible(tester, find.byType(SettingsPageFramework));
        await tester.pumpAndSettle();
        await planning.capture(
            tester, boundary, 'ajustes-${size.width.toInt()}');
        await tester.enterText(find.byType(TextField), 'sincronizacao');
        await tester.pumpAndSettle();
        expect(find.text('Backup e sincronização'), findsOneWidget);
        expect(find.text('Apagar dados do dispositivo'), findsNothing);
        await tester.enterText(find.byType(TextField), 'xyzxyz');
        await tester.pumpAndSettle();
        expect(find.text('Nenhuma configuração encontrada'), findsOneWidget);
        await tester.tap(find.byTooltip('Limpar busca'));
        await tester.pumpAndSettle();
        expect(find.text('Aparência'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await _closeFixture(tester);
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  testWidgets('First launch shows the offer only after the backup step',
      (tester) async {
    planning.resize(tester, const Size(390, 844));
    final boundary = GlobalKey();
    final currencies = <String>[];
    await tester.pumpWidget(planning.Harness(
        boundary: boundary,
        wallets: const [],
        textScale: 1,
        page: FirstRunTour(
            onFinish: currencies.add, onRestore: () {}, busy: false)));
    await planning.waitVisible(tester, find.text('Começar'));
    for (final label in [
      'Começar',
      'Próximo',
      'Próximo',
      'Próximo',
      'Continuar'
    ]) {
      expect(find.text('Ver planos'), findsNothing);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    await planning.capture(tester, boundary, 'tour-plus');
    expect(find.text('Continuar grátis').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Continuar grátis'));
    await tester.pumpAndSettle();
    expect(currencies, ['brl']);
  },
      skip: !isPlayEdition,
      variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('settings exposes the unified data controls', (tester) async {
    database = FinanceDatabase(NativeDatabase.memory());
    planning.resize(tester, const Size(420, 860));
    try {
      final wallets = (await tester.runAsync(_seedWallet))!;
      await tester.pumpWidget(planning.Harness(
        boundary: GlobalKey(),
        wallets: wallets,
        textScale: 1,
        page: const SettingsPageFramework(),
      ));
      final data = find.text('Backup e sincronização');
      await planning.waitVisible(tester, data);
      expect(data, findsOneWidget);
      expect(find.byType(MigrationPage), findsNothing);
      expect(find.byType(ImportDB), findsNothing);
      await tester.ensureVisible(data);
      await tester.pumpAndSettle();
      expect(data.hitTestable(), findsOneWidget);
      await tester.tap(data);
      await planning.waitVisible(tester, find.text('Backups e sincronização'));
      expect(tester.takeException(), isNull);
    } finally {
      await _closeFixture(tester);
    }
  });
  testWidgets('Android title shortcut uses a simple modal and debounces typing',
      (tester) async {
    final countingDatabase = _SuggestionDatabase();
    final boundary = GlobalKey();
    database = countingDatabase;
    planning.resize(tester, const Size(320, 820));
    try {
      final wallets = (await tester.runAsync(_seedWallet))!;
      final launch = Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => AddTransactionPage(
                    routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                  ),
                ),
              ),
              child: const Text('Abrir atalho'),
            ),
          ),
        ),
      );
      await tester.pumpWidget(planning.Harness(
        boundary: boundary,
        wallets: wallets,
        textScale: 1.6,
        page: launch,
      ));
      final open = find.text('Abrir atalho');
      await planning.waitVisible(tester, open);
      await tester.tap(open);
      await planning.waitVisible(tester, find.byType(SelectTitle));
      final input = find
          .descendant(
            of: find.byType(SelectTitle),
            matching: find.byType(EditableText),
          )
          .first;
      expect(find.byType(BottomSheet), findsWidgets);
      for (final title in ['Lo', 'Loja', 'Loja exemplo']) {
        await tester.enterText(input, title);
        await tester.pump(const Duration(milliseconds: 15));
      }
      expect(countingDatabase.searchedTitles, isEmpty);
      await tester.pump(const Duration(milliseconds: 225));
      expect(countingDatabase.searchedTitles, ['Loja exemplo']);
      await planning.capture(tester, boundary, 'compacto-atalho-titulo');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SelectTitle), findsNothing);
      expect(find.text('Loja exemplo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await _closeFixture(tester);
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));
}

Future<void> _closeFixture(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
  var done = false;
  final close = database.close().then((_) => done = true);
  for (var pump = 0; pump < 40 && !done; pump++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(done, isTrue, reason: 'The database fixture did not close.');
  await close;
}

Future<List<TransactionWallet>> _seedWallet() async {
  await database.into(database.wallets).insert(
        WalletsCompanion.insert(
          walletPk: const Value('0'),
          name: 'Conta de demonstração',
          order: 0,
          currency: const Value('BRL'),
        ),
      );
  await database.into(database.categories).insert(
        CategoriesCompanion.insert(
          categoryPk: const Value('sample'),
          name: 'Mercado demo',
          iconName: const Value('centavento-groceries.png'),
          order: 0,
          income: const Value(false),
        ),
      );
  return database.getAllWallets();
}

class _SuggestionDatabase extends FinanceDatabase {
  _SuggestionDatabase() : super(NativeDatabase.memory());

  final searchedTitles = <String>[];

  @override
  Future<List<TransactionAssociatedTitleWithCategory>>
      getSimilarAssociatedTitles({
    required String title,
    List<String> excludeTitles = const [],
    int? limit,
    int? offset,
    bool alsoSearchCategories = true,
    bool tryToCompleteSearch = false,
  }) async {
    searchedTitles.add(title);
    return [];
  }
}
