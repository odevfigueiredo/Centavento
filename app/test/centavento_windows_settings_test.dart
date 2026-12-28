import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/pages/settingsPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/languageMap.dart' show loadLanguageNamesJSON;
import 'package:budget/struct/settings.dart';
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
    for (final (family, path) in const [
      ('DMSans', 'assets/fonts/DMSans-Regular.ttf'),
      ('Inter', 'assets/fonts/Inter-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      final loader = FontLoader(family)..addFont(rootBundle.load(path));
      await loader.load();
    }
  });

  for (final (name, size, scale) in [
    ('normal', const Size(1180, 800), 1.0),
    ('compact', const Size(540, 740), 1.6),
  ]) {
    testWidgets('Windows settings groups and opens data in a $name window',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      sharedPreferences = await SharedPreferences.getInstance();
      appStateSettings = await getDefaultPreferences();
      appStateSettings.addAll({
        'hasOnboarded': true,
        'appAnimations': AppAnimations.disabled.index,
      });
      database = FinanceDatabase(NativeDatabase.memory());
      final boundary = GlobalKey();
      planning.resize(tester, size);
      try {
        await tester.pumpWidget(planning.Harness(
          boundary: boundary,
          wallets: const [],
          textScale: scale,
          page: const SettingsPageFramework(enableBackButton: false),
        ));
        final preferences = find.text('Preferências');
        await planning.waitVisible(tester, preferences);
        final interface = find.text('Interface');
        final import = find.text('Importar dados');
        final backup = find.text('Backup e sincronização');
        expect(find.text('Configurações'), findsOneWidget);
        expect(find.text('Aparência'), findsOneWidget);
        expect(find.text('Português do Brasil'), findsOneWidget);
        expect(find.text('Seus dados'), findsNothing);
        expect(backup, findsOneWidget);
        await planning.capture(tester, boundary, 'windows-configuracoes-$name');

        final interfacePosition = tester.getTopLeft(interface);
        final preferencesPosition = tester.getTopLeft(preferences);
        if (name == 'normal') {
          expect(preferencesPosition.dx, greaterThan(interfacePosition.dx));
        } else {
          expect(preferencesPosition.dx, closeTo(interfacePosition.dx, 1));
          expect(preferencesPosition.dy, greaterThan(interfacePosition.dy));
        }

        await tester.ensureVisible(import);
        await tester.pumpAndSettle();
        await tester.tap(import);
        await planning.waitVisible(tester, find.text('Importar histórico'));
        Navigator.of(tester.element(find.text('Importar histórico'))).pop();
        await tester.pumpAndSettle();

        await tester.ensureVisible(backup);
        await tester.pumpAndSettle();
        await tester.tap(backup);
        await planning.waitVisible(
          tester,
          find.text('Backups e sincronização'),
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.runAsync(database.close);
      }
    }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
  }
}
