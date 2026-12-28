import 'dart:async';
import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/initializeBiometrics.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'lume_ui_test.dart' show capture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('DMSans')
      ..addFont(rootBundle.load('assets/fonts/DMSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/DMSans-Bold.ttf'));
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await fonts.load();
    await icons.load();
  });

  for (final (local, backup) in [(true, false), (false, true), (null, true)]) {
    test('backup preserves the device lock (local $local, backup $backup)',
        () async {
      PackageInfo.setMockInitialValues(
        appName: 'Centavento',
        packageName: 'centavento.test',
        version: '1.0.0',
        buildNumber: '1',
        buildSignature: '',
      );
      SharedPreferences.setMockInitialValues({
        'clientID': 'restore-test',
        'userSettings': jsonEncode({
          'databaseJustImported': true,
          if (local != null) 'locale': local ? 'pt_PT' : 'System',
          if (local != null) 'requireAuth': local,
        }),
      });
      sharedPreferences = await SharedPreferences.getInstance();
      database = FinanceDatabase(NativeDatabase.memory());
      addTearDown(() async {
        isDatabaseImportedOnThisSession = false;
        await database.close();
      });
      await database.createOrUpdateSettings(AppSetting(
        settingsPk: 0,
        settingsJSON: jsonEncode({
          'requireAuth': backup,
          'username': 'Restore',
          'locale': 'en',
          'sharedBudgets': true,
          'emailScanning': true
        }),
        dateUpdated: DateTime(2026, 12, 1),
      ));

      await initializeSettings();

      final saved = jsonDecode(sharedPreferences.getString('userSettings')!);
      expect(isDatabaseImportedOnThisSession, isTrue);
      expect(appStateSettings['username'], 'Restore');
      expect(appStateSettings['requireAuth'], local == true);
      expect(saved['requireAuth'], local == true);
      expect(saved['databaseJustImported'], isFalse);
      expect(saved['sharedBudgets'], isFalse);
      expect(saved['emailScanning'], isFalse);
      expect(
          saved['locale'],
          local == null
              ? 'pt'
              : local
                  ? 'pt_PT'
                  : 'System');
    });
  }

  for (final reduced in [false, true]) {
    testWidgets('authentication gates the branded reveal (reduced $reduced)',
        (tester) async {
      appStateSettings = {'requireAuth': true, 'batterySaver': false};
      isDatabaseImportedOnThisSession = true;
      addTearDown(() => isDatabaseImportedOnThisSession = false);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final boundary = GlobalKey();
      final first = Completer<AuthResult>();
      final second = Completer<AuthResult>();
      final third = Completer<AuthResult>();
      final responses = [first, second, third];
      var attempts = 0;
      var privateBuilds = 0;
      const accent = Color(0xFFB58BFF);
      await tester.pumpWidget(RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('pt', 'BR')],
          locale: const Locale('pt', 'BR'),
          theme: ThemeData(
            fontFamily: 'DMSans',
            colorScheme: const ColorScheme.dark(primary: accent),
            scaffoldBackgroundColor: Colors.black,
          ),
          builder: (context, _) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: InitializeBiometrics(
              authenticate: () => responses[attempts++].future,
              child: Builder(builder: (context) {
                privateBuilds++;
                return const Scaffold(body: Text('Private ledger'));
              }),
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 480));
      expect(find.byType(CentaventoLogo), findsOneWidget);
      expect(privateBuilds, 0);
      expect(attempts, 1);

      first.completeError(StateError('Biometrics unavailable'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Desbloquear'), findsOneWidget);
      expect(find.text('Private ledger'), findsNothing);
      expect(privateBuilds, 0);
      expect(appStateSettings['requireAuth'], isTrue);

      await tester.tap(find.text('Desbloquear'));
      await tester.pump();
      expect(attempts, 2);
      second.complete(AuthResult.unauthenticated);
      await tester.pumpAndSettle();
      expect(find.text('Private ledger'), findsNothing);
      expect(privateBuilds, 0);
      expect(appStateSettings['requireAuth'], isTrue);
      if (!reduced) {
        final logo = find.byType(CentaventoLogo);
        final painter = tester
            .widget<CustomPaint>(
              find.descendant(of: logo, matching: find.byType(CustomPaint)),
            )
            .painter;
        expect(painter, isA<CentaventoMark>());
        expect((painter! as CentaventoMark).color,
            Theme.of(tester.element(logo)).colorScheme.primary);
        await capture(tester, boundary, 'android-desbloqueio-centavento');
      }
      await tester.tap(find.text('Desbloquear'));
      await tester.pump();
      expect(attempts, 3);
      expect(privateBuilds, 0);

      third.complete(AuthResult.authenticated);
      await tester.pump();
      if (!reduced) expect(find.byType(CentaventoLogo), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(CentaventoLogo), findsNothing);
      expect(find.text('Private ledger'), findsOneWidget);
      expect(appStateSettings['requireAuth'], isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
