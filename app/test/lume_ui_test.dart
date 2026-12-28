import 'dart:io';
import 'dart:ui' as ui;
import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/lume/data_storage.dart' show createDataSnapshot;
import 'package:budget/lume/portable_preferences.dart';
import 'package:budget/lume/studio.dart';
import 'package:budget/lume/brand.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  final directory = Platform.environment['LUME_SCREENSHOT_DIR'];
  if (directory == null) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$directory/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    await font.load();
    final display = FontLoader('DMSans')
      ..addFont(rootBundle.load('assets/fonts/DMSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/DMSans-Bold.ttf'));
    await display.load();
    final serif = FontLoader('InstrumentSerif')
      ..addFont(rootBundle.load('assets/fonts/InstrumentSerif-Regular.ttf'));
    await serif.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    database = FinanceDatabase(NativeDatabase.memory());
  });
  tearDown(() async {
    portablePreferenceWriter = null;
    await database.close();
  });
  testWidgets('Crescente follows the active accent and preserves saved colors',
      (tester) async {
    expect(appStateSettings['accentColor'], centaventoAccentHex);
    expect(getDarkTheme().colorScheme.primary, centaventoGreen);
    for (final (color, _, tag) in brandPalette) {
      expect(launcherVariant(color).$3, tag);
    }
    Future<void> showBrand() async {
      await tester.pumpWidget(MaterialApp(
        theme: getDarkTheme(),
        themeAnimationDuration: Duration.zero,
        home: const Scaffold(body: Center(child: CentaventoLogo())),
      ));
      await tester.pump();
      final mark = tester.widget<CustomPaint>(find.descendant(
          of: find.byType(CentaventoLogo), matching: find.byType(CustomPaint)));
      expect((mark.painter! as CentaventoMark).color,
          getDarkTheme().colorScheme.primary);
    }

    await showBrand();
    await updateSettings('accentColor', '0xff92bbff', updateGlobalState: true);
    await showBrand();
    expect(getDarkTheme().colorScheme.primary, const Color(0xff92bbff));
    expect((await getUserSettings())['accentColor'], '0xff92bbff');
    expect(getLightTheme().colorScheme.primary, isNot(centaventoGreen));
  });
  testWidgets('Welcome fits a phone and uses the new brand', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: getDarkTheme(),
            home: const LumeWelcome())));
    await tester.pumpAndSettle();
    expect(find.text('Começar'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await capture(tester, key, 'Lume_Android_BoasVindas');
  });

  testWidgets('Studio keeps the destinations of existing shortcuts',
      (tester) async {
    for (final (route, tab) in [(0, 0), (1, 0), (2, 1), (3, 2)]) {
      await tester.pumpWidget(MaterialApp(
        theme: getDarkTheme(),
        home: LumeStudio(key: ValueKey(route), initialTab: route),
      ));
      await tester.pumpAndSettle();

      final bar = find.byType(TabBar);
      final tabs = tester.widget<TabBar>(bar).tabs.cast<Tab>();
      expect(
          tabs.map((tab) => tab.text), ['Importar', 'Aparência', 'Seus dados']);
      expect(DefaultTabController.of(tester.element(bar)).index, tab);
    }
  });

  testWidgets(
      'Color wheel stores a named color at 320 px and lets it be renamed',
      (tester) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: getDarkTheme(),
        home: const LumeStudio(initialTab: 2),
      ),
    ));
    await tester.pumpAndSettle();
    final open = find.text('Abrir roda de cores');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    await capture(tester, key, 'compacto-roda-de-cores');
    final name = find.byWidgetPredicate((widget) =>
        widget is TextField &&
        widget.decoration?.labelText == 'Nome para salvar');
    await tester.ensureVisible(name);
    await tester.enterText(name, 'Tom de teste');
    await tester.tap(find.text('Aplicar').hitTestable());
    await tester.pumpAndSettle();
    expect((appStateSettings['lumeNamedColors'] as Map).keys,
        contains('Tom de teste'));
    await tester.ensureVisible(find.byTooltip('Opções da cor'));
    await tester.tap(find.byTooltip('Opções da cor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Renomear ou editar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(name);
    await tester.enterText(name, 'Tom renomeado');
    await tester.tap(find.text('Aplicar').hitTestable());
    await tester.pumpAndSettle();
    expect(
        (appStateSettings['lumeNamedColors'] as Map).keys, ['Tom renomeado']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Appearance fits a desktop window and exposes customization',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: getDarkTheme(),
            home: const LumeStudio(initialTab: 2))));
    await tester.pumpAndSettle();
    expect(find.text('Personalizar aparência'), findsOneWidget);
    expect(find.text('AMOLED · preto absoluto'), findsOneWidget);
    expect(find.text('Safira'), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (Platform.environment['LUME_SCREENSHOT_DIR'] != null) {
      final context = tester.element(find.text('Ícones e contornos'));
      await tester.runAsync(() async {
        for (final glyph in ['overview', 'food', 'transport', 'gift']) {
          await precacheImage(
            AssetImage('assets/branding/glyphs/$glyph.png'),
            context,
          );
        }
      });
      await tester.pumpAndSettle();
    }
    await capture(tester, key, 'Lume_PC_Aparencia');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Safira'));
    await tester.pumpAndSettle();
    expect(appStateSettings['lumeCardTone'], 'pure');
    expect(appStateSettings['lumeCompact'], true);
    expect(appStateSettings['increaseTextContrast'], true);
    expect(getDarkTheme().scaffoldBackgroundColor, Colors.black);
    expect(getDarkTheme().colorScheme.surfaceContainerHighest, Colors.black);
  });
  testWidgets('Appearance remains usable at 320 pixels with large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: getDarkTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.6),
        ),
        child: child!,
      ),
      home: const LumeStudio(initialTab: 2),
    ));
    await tester.pumpAndSettle();
    final field = find.byWidgetPredicate((widget) =>
        widget is TextField &&
        widget.decoration?.labelText == 'Cor personalizada');
    await tester.ensureVisible(field);
    await tester.enterText(field, '#000000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(appStateSettings['accentColor'], '0xff000000');
    final dark = getDarkTheme().colorScheme;
    final contrast = (dark.primary.computeLuminance() + .05) /
        (dark.surface.computeLuminance() + .05);
    expect(contrast, greaterThanOrEqualTo(4.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Named themes preserve icon borders through rename and restore at 320 px',
      (tester) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final themeDatabase = FinanceDatabase(NativeDatabase.memory());
    await tester
        .runAsync(() => PortablePreferences(themeDatabase).initialize());
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: getDarkTheme(),
        home: const LumeStudio(initialTab: 2),
      ),
    ));
    await tester.pumpAndSettle();

    Future<void> waitFor(bool Function() done) async {
      for (var retry = 0; !done() && retry < 20; retry++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)));
        await tester.pumpAndSettle();
      }
      expect(done(), isTrue);
    }

    Future<void> tapVisible(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> chooseBorder(
        String current, String label, String expected) async {
      final field = find.byKey(ValueKey(('lumeIconBorder', current)));
      await tapVisible(field);
      await tapVisible(find.text(label).last);
      await waitFor(() => appStateSettings['lumeIconBorder'] == expected);
    }

    Map getThemes() => appStateSettings[savedThemesPreference] as Map;

    final nameField = find.byWidgetPredicate((widget) =>
        widget is TextField && widget.decoration?.labelText == 'Nome do tema');
    final save = find.text('Salvar como tema');
    Future<void> nameTheme(String name) async {
      await tester.enterText(nameField, name);
      await tapVisible(find.text('Salvar').hitTestable());
      await waitFor(() => getThemes().containsKey(name));
    }

    await chooseBorder('fine', 'Sem borda', 'none');
    expect((await getUserSettings())['lumeIconBorder'], 'none');
    expect(
      centaventoIconBorder(getDarkTheme().colorScheme, Colors.blue),
      BorderSide.none,
    );

    await tapVisible(save);
    await nameTheme('Foco noturno');
    await chooseBorder('none', 'Na cor do ícone', 'accent');
    await tapVisible(save);
    await tester.enterText(nameField, 'foco noturno');
    await tapVisible(find.text('Salvar').hitTestable());
    expect(find.text('Já existe um tema com esse nome.'), findsOneWidget);
    await nameTheme('Contorno dourado');

    await tapVisible(find.byTooltip('Opções de Contorno dourado'));
    await tapVisible(find.text('Renomear'));
    await nameTheme('Bordas douradas');
    expect(
        getThemes().keys, unorderedEquals(['Foco noturno', 'Bordas douradas']));
    await tapVisible(find.text('Foco noturno'));
    await waitFor(() => appStateSettings['lumeIconBorder'] == 'none');
    await tester.ensureVisible(find.text('Meus temas'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await capture(tester, key, 'mobile-temas-nomeados');
    await tapVisible(find.text('Bordas douradas'));
    await waitFor(() => appStateSettings['lumeIconBorder'] == 'accent');
    await tapVisible(find.byTooltip('Opções de Bordas douradas'));
    await tapVisible(find.text('Excluir'));
    await tapVisible(find.text('Excluir').hitTestable());
    await waitFor(() => getThemes().length == 1);

    final loaded = await getUserSettings();
    expect(loaded['lumeIconBorder'], 'accent');
    expect(loaded[savedThemesPreference]['Foco noturno']['lumeIconBorder'],
        'none');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    final closing = themeDatabase.close();
    await tester.pumpAndSettle();
    await closing;
  });

  test('Saved themes migrate a legacy style and survive a SQLite backup',
      () async {
    final legacy = {'theme': 'dark', 'lumeIconBorder': 'none'};
    appStateSettings[legacyAppearancePreference] = legacy;
    appStateSettings[savedThemesPreference] = {
      'Estilo salvo': {'theme': 'light'},
    };
    final portable = PortablePreferences(database);
    await portable.initialize();
    final expected = {
      'Estilo salvo': {'theme': 'light'},
      'Estilo salvo (2)': legacy,
    };
    expect(appStateSettings[savedThemesPreference], expected);
    expect((await getUserSettings())[legacyAppearancePreference], isNull);
    expect(
        portable.writeChanges({
          savedThemesPreference: {
            'Tema': {'lumeRadius': 500},
          }
        }),
        isNull);
    expect(
        portable.writeChanges({
          savedThemesPreference: {
            'Tema': {'theme': 'light'},
            'tema': {'theme': 'dark'},
          }
        }),
        isNull);
    expect(
        portable.writeChanges({
          savedThemesPreference: {
            'Tema': {'lumeModelEndpoint': 'http://localhost'},
          }
        }),
        isNull);

    final local = await Directory.systemTemp.createTemp('centavento-temas-');
    addTearDown(() => local.delete(recursive: true));
    final file = await createDataSnapshot(database, local, 'temas.sqlite');
    final restored = FinanceDatabase(NativeDatabase(file));
    addTearDown(restored.close);
    appStateSettings = await getDefaultPreferences();
    await PortablePreferences(restored).apply();
    expect(appStateSettings[savedThemesPreference], expected);
    expect((await getUserSettings())[savedThemesPreference], expected);
  });

  test('Category packs resolve new assets and preserve stored assignments',
      () async {
    for (final name in centaventoCategoryGlyphs.keys) {
      for (final folder in ['glyphs', 'glyphs-color']) {
        final asset =
            await rootBundle.load('assets/branding/$folder/$name.png');
        expect(asset.lengthInBytes, greaterThan(100));
      }
    }
    expect(centaventoGlyphForCategory('cutlery.png'), 'food');
    expect(centaventoGlyphForCategory('cutlery.png', signature: false), 'food');
    expect(
      centaventoGlyphForCategory(
        centaventoCategoryIconName('health'),
        signature: false,
      ),
      'health',
    );
    expect(centaventoGlyphForCategory('centavento-unknown.png'), isNull);
    expect(
        centaventoGlyphForCategory('desktop-computer.png'), 'desktop-computer');
    expect(centaventoGlyphForCategory('fruit.png'), 'fruit');
    expect(
        centaventoGlyphForCategory(null, categoryName: 'Periféricos'), 'mouse');
    final colored = centaventoCategoryIconName('sim-card', colored: true);
    expect(isColoredCategoryIcon(colored), isTrue);
    expect(centaventoGlyphForCategory(colored), 'sim-card');
  });
}
