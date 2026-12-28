import 'package:budget/lume/brand.dart';
import 'dart:convert';
import 'dart:io';

import 'package:budget/lume/appearance_page.dart';
import 'package:budget/lume/plan_style.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/selectCategoryImage.dart'
    show SelectCategoryImage, deviceEmojiChannel;
import 'package:budget/widgets/selectColor.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as planning;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    planning.portugueseFixture = jsonDecode(
        await File('assets/translations/generated/pt.json').readAsString());
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(deviceEmojiChannel, null);
  });

  Future<void> launch(WidgetTester tester, Widget content) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(planning.Harness(
      boundary: GlobalKey(),
      wallets: const [],
      textScale: 1,
      page: Scaffold(body: SingleChildScrollView(child: content)),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'restored icons use neutral lines while Free and original styles when paid',
      (tester) async {
    await launch(
        tester,
        const Column(children: [
          CacheCategoryIcon(
              iconName: 'centavento-color-fuel.png',
              size: 28,
              tint: Colors.pink),
          CacheCategoryIcon(iconName: '', size: 28, emojiIconName: '🧑🏾‍🔧'),
        ]));
    final icon =
        tester.widget<CentaventoGlyph>(find.byType(CentaventoGlyph).first);
    expect(icon.name, 'fuel');
    expect(icon.colored, !isPlayEdition);
    expect(
        find.byType(EmojiIcon), isPlayEdition ? findsNothing : findsOneWidget);
    if (isPlayEdition) expect(icon.color, isNot(Colors.pink));
  });

  testWidgets(
      'locked packs cannot access the device, unlocked tab opens the Android grid',
      (tester) async {
    var picks = 0;
    messenger.setMockMethodCallHandler(deviceEmojiChannel, (call) async {
      expect(call.method, 'pick');
      expect(call.arguments['locale'], 'pt');
      expect(call.arguments['dark'], isTrue);
      return ++picks == 1 ? '👩🏽‍💻' : '🇧🇷';
    });
    await launch(
        tester,
        SelectCategoryImage(
            setSelectedImage: (_) {},
            setSelectedTitle: (_) {},
            setSelectedEmoji: (_) {}));
    final input = find.byKey(const ValueKey('category-device-emoji'));
    for (final label in ['Coloridos', 'Emoji']) {
      await tester.tap(find.widgetWithText(ChoiceChip, label));
      await tester.pumpAndSettle();
      if (isPlayEdition) {
        expect(find.bySemanticsLabel('Planos do Centavento'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(input, findsNothing);
        expect(picks, 0);
      }
    }
    if (!isPlayEdition) {
      expect(picks, 1);
      expect(tester.widget<TextField>(input).controller!.text, '👩🏽‍💻');
      await tester.tap(find.text('Abrir painel de emojis'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, '🇧🇷');
      await tester.tap(input);
      await tester.pumpAndSettle();
      final value = tester.widget<TextField>(input).controller!.value;
      expect(value.selection.textInside(value.text), '🇧🇷');
    }
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
      'missing native picker focuses the device keyboard and allows replacement',
      (tester) async {
    messenger.setMockMethodCallHandler(deviceEmojiChannel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
    await launch(
        tester,
        SelectCategoryImage(
            selectedEmoji: '🙌🏽',
            setSelectedImage: (_) {},
            setSelectedTitle: (_) {},
            setSelectedEmoji: (_) {}));
    final input = find.byKey(const ValueKey('category-device-emoji'));
    if (isPlayEdition) {
      expect(input, findsNothing);
      expect(find.text('Abrir painel de emojis'), findsNothing);
      expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Linhas'))
              .selected,
          isTrue);
      return;
    }
    await tester.tap(find.text('Abrir painel de emojis'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    final value = tester.widget<TextField>(input).controller!.value;
    expect(value.selection.textInside(value.text), '🙌🏽');
    await tester.enterText(input, 'A');
    await tester.tap(find.text('Usar emoji'));
    await tester.pumpAndSettle();
    expect(find.text('Escolha um emoji.'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('color controls respect the plan in both palette layouts',
      (tester) async {
    for (final horizontal in [false, true]) {
      await launch(
          tester,
          SizedBox(
              height: horizontal ? 65 : null,
              child: SelectColor(
                  horizontalList: horizontal, setSelectedColor: (_) {})));
      if (isPlayEdition) {
        expect(find.byType(ColorIcon), findsOneWidget);
        expect(find.byType(ColorIconCustom), findsNothing);
        expect(find.byTooltip('Esmeralda'), findsOneWidget);
        expect(find.byTooltip('Azul'), findsNothing);
        expect(canPickColor(Colors.pink), isFalse);
        await tester.tap(find.byTooltip('Mais cores com Plus'));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Planos do Centavento'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
      } else {
        expect(canPickColor(Colors.pink), isTrue);
        if (!horizontal) expect(find.byType(ColorIconCustom), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'saved and custom colors require paid access in appearance settings',
      (tester) async {
    appStateSettings['lumeNamedColors'] = {'Ardósia': '#556677'};
    appStateSettings['accentColor'] = '0xff92bbff';
    expect(getSettingConstants(appStateSettings)['accentColor'],
        isPlayEdition ? centaventoGreen : const Color(0xff92bbff));
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: AppearancePage())));
    await tester.pumpAndSettle();
    for (final label in [
      'Ardósia',
      'Safira',
      'Salvar como tema',
      'Destaque',
      'Abrir roda de cores',
      'Cor personalizada'
    ]) {
      expect(find.text(label), isPlayEdition ? findsNothing : findsOneWidget);
    }
    if (isPlayEdition) {
      expect(find.text('Cores ilimitadas com Plus'), findsOneWidget);
      expect(find.byTooltip('Azul'), findsNothing);
      expect(find.text('Centavento · Esmeralda'), findsOneWidget);
      expect(appStateSettings['accentColor'], '0xff92bbff');
      expect(appStateSettings['lumeNamedColors'], {'Ardósia': '#556677'});
    }
  });
}
