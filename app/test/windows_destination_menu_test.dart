import 'dart:convert';

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/lume/installments.dart';
import 'package:budget/pages/transactionsSearchPage.dart';
import 'package:budget/widgets/navigationFramework.dart' show navigatorKey;
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/destinationDirectory.dart';
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as fixtures;
import 'lume_ui_test.dart' show capture;

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    fixtures.portugueseFixture = jsonDecode(await rootBundle.loadString(
        'assets/translations/generated/pt.json')) as Map<String, dynamic>;
    for (final entry in const {
      'DMSans': 'assets/fonts/DMSans-Regular.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      final loader = FontLoader(entry.key)
        ..addFont(rootBundle.load(entry.value));
      await loader.load();
    }
  });

  testWidgets('Windows catalog handles aliases, keyboard and compact text',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    database = FinanceDatabase(NativeDatabase.memory());

    tester.view.physicalSize = const Size(1120, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boundary = GlobalKey();
    final scale = ValueNotifier(1.0);
    addTearDown(scale.dispose);
    await tester.pumpWidget(EasyLocalization(
      path: 'assets/translations/generated',
      supportedLocales: const [Locale('pt')],
      startLocale: const Locale('pt'),
      saveLocale: false,
      assetLoader: const fixtures.FixtureLoader(),
      child: Builder(builder: (context) {
        return RepaintBoundary(
          key: boundary,
          child: Provider<AllWallets>.value(
            value: AllWallets(list: [], indexedByPk: {}),
            child: MaterialApp(
              navigatorKey: navigatorKey,
              locale: context.locale,
              localizationsDelegates: context.localizationDelegates,
              supportedLocales: context.supportedLocales,
              theme: getDarkTheme().copyWith(platform: TargetPlatform.windows),
              builder: (context, child) => ValueListenableBuilder<double>(
                valueListenable: scale,
                child: child,
                builder: (context, value, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(value)),
                  child: child!,
                ),
              ),
              home: Scaffold(
                body: Builder(builder: (context) {
                  return Center(
                    child: FilledButton(
                      onPressed: () => openDestinationDirectory(context),
                      child: const Text('Abrir catálogo'),
                    ),
                  );
                }),
              ),
            ),
          ),
        );
      }),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir catálogo'));
    await tester.pumpAndSettle();

    final dialog = find.byType(Dialog);
    final search =
        find.descendant(of: dialog, matching: find.byType(TextField));
    Finder tile(String title) => find.descendant(
        of: dialog, matching: find.widgetWithText(ListTile, title));
    expect(find.text('Ir para'), findsOneWidget);
    expect(find.text('Finanças'), findsOneWidget);
    expect(tester.widget<ListTile>(tile('Início')).selected, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(tile('Lançamentos')).selected, isTrue);
    await capture(tester, boundary, 'windows-busca-inicial');

    await tester.enterText(search, 'extrato');
    await tester.pumpAndSettle();
    expect(tile('Lançamentos'), findsOneWidget);
    await tester.enterText(search, 'sincronizacao');
    await tester.pumpAndSettle();
    expect(tile('Backup e sincronização'), findsOneWidget);
    await tester.enterText(search, 'smart sync');
    await tester.pumpAndSettle();
    expect(find.text('Centavento Smart Sync'), findsNothing);
    await tester.enterText(search, 'feedback');
    await tester.pumpAndSettle();
    expect(find.text('Nenhum destino encontrado'), findsOneWidget);
    await tester.enterText(search, 'sem-resultados');
    await tester.pumpAndSettle();
    expect(find.text('Nenhum destino encontrado'), findsOneWidget);
    await tester.tap(find.byTooltip('Limpar busca'));
    await tester.pumpAndSettle();
    expect(tile('Início'), findsOneWidget);

    tester.view.physicalSize = const Size(590, 430);
    scale.value = 1.8;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.enterText(search, 'parcelas');
    await tester.pumpAndSettle();
    expect(tile('Parcelamentos'), findsOneWidget);
    await capture(tester, boundary, 'windows-busca-compacta');

    await tester.tap(search);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(find.byType(InstallmentsPage), findsOneWidget);

    navigatorKey.currentState!.pop();
    tester.view.physicalSize = const Size(1120, 720);
    scale.value = 1;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir catálogo'));
    await tester.pumpAndSettle();
    await tester.enterText(search, 'calendario');
    await tester.pumpAndSettle();
    await tester.tap(tile('Calendário'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver lançamentos'));
    await tester.pumpAndSettle();
    final selected = tester.widget<TransactionsSearchPage>(
      find.byType(TransactionsSearchPage),
    );
    final range = selected.initialFilters?.dateTimeRange;
    expect(range?.start, isNotNull);
    expect(range?.end, range?.start);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    var closed = false;
    final closing = database.close().then((_) => closed = true);
    for (var tick = 0; !closed && tick < 40; tick++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(closed, isTrue,
        reason: 'The SQLite fixture must close after unmount');
    await closing;
  });
}
