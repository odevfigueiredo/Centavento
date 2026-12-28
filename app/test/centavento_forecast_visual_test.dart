import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/lume/monthly_forecast.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'lume_ui_test.dart' show capture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('pt');
    await (FontLoader('DMSans')
          ..addFont(rootBundle.load('assets/fonts/DMSans-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/DMSans-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  testWidgets(
      'forecast plots pending amounts for a single account at 320 px and 200%',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    database = FinanceDatabase(NativeDatabase.memory());
    final wallets = (await tester.runAsync(() async {
      for (final (id, name, currency, order) in [
        ('0', 'Carteira demo', 'BRL', 0),
        ('usd', 'Carteira USD', 'USD', 1),
      ]) {
        await database.into(database.wallets).insert(WalletsCompanion.insert(
            walletPk: Value(id),
            name: name,
            currency: Value(currency),
            order: order));
      }
      await database.into(database.categories).insert(
          CategoriesCompanion.insert(
              categoryPk: const Value('general'), name: 'Geral', order: 0));
      final now = DateTime.now();
      for (final (id, account, amount, month, income) in [
        ('a', '0', 2800.0, 1, true),
        ('b', '0', -980.0, 1, false),
        ('c', '0', -650.0, 2, false),
        ('d', 'usd', 900000.0, 1, true),
      ]) {
        await database.into(database.transactions).insert(
            TransactionsCompanion.insert(
                transactionPk: Value(id),
                name: 'Exemplo de projeção',
                categoryFk: 'general',
                note: '',
                amount: amount,
                walletFk: Value(account),
                income: Value(income),
                paid: const Value(false),
                type: const Value(TransactionSpecialType.upcoming),
                dateCreated: Value(DateTime(now.year, now.month + month, 12))));
      }
      return database.getAllWallets();
    }))!;
    tester.view.physicalSize = const Size(320, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    try {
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
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: getDarkTheme(),
              locale: const Locale('pt'),
              supportedLocales: const [Locale('pt')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(2),
                    disableAnimations: true),
                child: child!,
              ),
              home: const Scaffold(
                body: SingleChildScrollView(child: MonthlyForecastChart()),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 20 && find.byType(BarChart).evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 25));
      }
      expect(find.text('Carteira demo · BRL'), findsOneWidget);
      final chart = tester.widget<BarChart>(find.byType(BarChart));
      expect(chart.data.barGroups[1].barRods.map((rod) => rod.toY),
          [2800.0, -980.0]);
      expect(chart.data.barGroups[2].barRods.last.toY, -650.0);
      expect(tester.takeException(), isNull);
      await capture(tester, key, 'compacto-projecao-200');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      var closed = false;
      final closing = database.close().then((_) => closed = true);
      for (var i = 0; !closed && i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
      }
      expect(closed, isTrue);
      await closing;
    }
  });
}
