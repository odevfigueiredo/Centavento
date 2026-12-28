import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/pages/editWalletsPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/editRowEntry.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as planning;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
    planning.portugueseFixture = jsonDecode(
      await rootBundle.loadString('assets/translations/generated/pt.json'),
    ) as Map<String, dynamic>;
    await loadCurrencyJSON();
    final fonts = <String, List<String>>{
      'DMSans': [
        'assets/fonts/DMSans-Regular.ttf',
        'assets/fonts/DMSans-Bold.ttf',
      ],
      'Inter': ['assets/fonts/Inter-Regular.ttf'],
      'InstrumentSerif': ['assets/fonts/InstrumentSerif-Regular.ttf'],
      'MaterialIcons': ['fonts/MaterialIcons-Regular.otf'],
    };
    for (final entry in fonts.entries) {
      final loader = FontLoader(entry.key);
      for (final asset in entry.value) {
        loader.addFont(rootBundle.load(asset));
      }
      await loader.load();
    }
    appStateSettings = await getDefaultPreferences();
    appStateSettings['appAnimations'] = AppAnimations.disabled.index;
  });

  testWidgets('Wallet details fit a 320 px viewport with text at 200%',
      (tester) async {
    database = FinanceDatabase(NativeDatabase.memory());

    planning.resize(tester, const Size(320, 820));
    final boundary = GlobalKey();
    try {
      final wallets = (await tester.runAsync(() async {
        await database.into(database.wallets).insert(
              WalletsCompanion.insert(
                walletPk: const Value('0'),
                name: 'Conta demo',
                order: 0,
                currency: const Value('BRL'),
              ),
            );
        await database.into(database.wallets).insert(
              WalletsCompanion.insert(
                walletPk: const Value('travel'),
                name: 'Conta internacional',
                order: 1,
                currency: const Value('USD'),
              ),
            );
        return database.getAllWallets();
      }))!;

      await tester.pumpWidget(
        planning.Harness(
          wallets: wallets,
          textScale: 2,
          boundary: boundary,
          page: ChangeNotifierProvider(
            create: (_) => SelectedWalletPk(selectedWalletPk: '0'),
            child: EditWalletsPage(),
          ),
        ),
      );

      final primaryRow = find.byWidgetPredicate(
        (widget) => widget is EditRowEntry && widget.key == const ValueKey('0'),
      );
      await planning.waitVisible(tester, primaryRow);
      final primaryLabel = find.descendant(
        of: primaryRow,
        matching: find.text('Padrão'),
      );
      final countLabel = find.descendant(
        of: primaryRow,
        matching: find.text('0 transações'),
      );
      expect(primaryLabel.hitTestable(), findsOneWidget);
      expect(countLabel.hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(countLabel).dy,
        greaterThan(tester.getTopLeft(primaryLabel).dy),
      );
      expect(tester.takeException(), isNull);
      await planning.capture(tester, boundary, 'compacto-contas-200');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      var closed = false;
      final closing = database.close().then((_) => closed = true);
      for (var i = 0; !closed && i < 45; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
      }
      expect(closed, isTrue);
      await closing;
    }
  });
}
