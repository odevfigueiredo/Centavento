import 'package:budget/lume/first_run.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/lume/tour_installation.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
  });

  testWidgets(
      'completion belongs to one installation and survives an app reset',
      (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var marker = false;
    messenger.setMockMethodCallHandler(tourChannel, (call) async {
      if (call.method == 'finish') marker = true;
      return marker;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(tourChannel, null));
    expect(await hasCompletedTour(false), isFalse);
    await finishTour();
    await sharedPreferences.clear();
    expect(await hasCompletedTour(false), isTrue);
    marker = false; // Reinstallation removes noBackupFilesDir.
    expect(await hasCompletedTour(false), isFalse);
    expect(await hasCompletedTour(true), isTrue);
    expect(marker, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final config in [
    (const Size(320, 568), 1.65, Brightness.dark),
    (const Size(390, 844), 1.0, Brightness.light),
    (const Size(740, 360), 1.25, Brightness.dark),
    (const Size(960, 1280), 1.0, Brightness.light),
  ]) {
    testWidgets('complete, back and skip tour on ${config.$1}', (tester) async {
      tester.view.physicalSize = config.$1;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final choices = <String>[];
      var restores = 0;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: config.$3),
        home: MediaQuery(
          data: MediaQueryData(
              size: config.$1, textScaler: TextScaler.linear(config.$2)),
          child: FirstRunTour(
              onFinish: choices.add, busy: false, onRestore: () => restores++),
        ),
      ));
      Future<void> tapLabel(String name) async {
        final button = find.text(name);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await tapLabel('Restaurar um backup');
      expect(restores, 1);
      await tapLabel('Começar');
      await tapLabel('Receita');
      expect(find.text('Salário'), findsOneWidget);
      await tapLabel('Próximo');
      await tapLabel('Marcar como pago');
      expect(find.text('Pago'), findsOneWidget);
      await tapLabel('Marcar como não pago');
      expect(find.textContaining('Amanhã'), findsOneWidget);
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(find.text('Salário'), findsOneWidget);
      await tapLabel('Pular tour');
      expect(choices, hasLength(1));
      if (isPlayEdition) expect(choices.single, 'brl');
      for (int i = 0; i < 3; i++) {
        await tapLabel('Próximo');
      }
      expect(find.text('Google Drive'), findsOneWidget);
      await tapLabel('Abrir Centavento');
      expect(choices, hasLength(2));
    });
  }
}
