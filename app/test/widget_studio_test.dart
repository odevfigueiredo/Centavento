import 'package:budget/lume/android_widgets.dart';
import 'package:budget/lume/widget_channel.dart';
import 'package:budget/lume/widget_grid.dart';
import 'package:budget/database/tables.dart' show AllWallets;
import 'package:budget/struct/settings.dart';
import 'package:provider/provider.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:budget/lume/widget_data.dart';
import 'package:budget/lume/widget_style.dart';
import 'package:budget/lume/widget_designer.dart';
import 'package:budget/lume/play_access.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Each kind has three pin sizes and only standard Balance is free', () {
    for (final kind in PanelKind.values) {
      final sizes = widgetGrids[kind]!;
      expect(sizes.toSet().length, 3);
      for (final grid in sizes) {
        expect(canPinGrid(kind, grid, plus: false),
            kind == PanelKind.Balance && grid == '4x2');
        expect(canPinGrid(kind, grid, plus: true), isTrue);
      }
      expect(canPinGrid(kind, '9x9', plus: true), isFalse);
    }
  });
  test('Only balance is free, simulated Plus follows the plan', () {
    expect(PanelKind.values.where((p) => !p.requiresPlus), [PanelKind.Balance]);
    expect(PanelKind.values.length, 11);
    final access = PlayAccess(edition: true, endpoint: '');
    expect(access.widgetPlusUntil, 0);
    access.simulate(Plan.plus);
    expect(access.widgetPlusUntil, isPlanPreview ? greaterThan(0) : equals(0));
    access.simulate(Plan.free);
    expect(access.widgetPlusUntil, 0);
    access.dispose();
  });
  test('Per-widget options round trip and unknown fields use safe defaults',
      () {
    final style = WidgetStyle()
      ..shape = PanelShape.square
      ..font = PanelFont.serif
      ..size = 120
      ..palette = PanelPalette.night
      ..symbol = PanelSymbol.plane
      ..detail = false
      ..centered = true
      ..art = false;
    expect(WidgetStyle.from(style.toMap()).toMap(), style.toMap());
    expect(WidgetStyle.from(null).toMap(), WidgetStyle().toMap());
    final bad =
        WidgetStyle.from({'size': 500, 'symbol': 'unknown', 'palette': false});
    expect(bad.size, 130);
    expect(bad.symbol, PanelSymbol.auto);
    expect(bad.palette, PanelPalette.jade);
    for (final p in PanelPalette.values) {
      for (final back in [p.start, p.end]) {
        for (final foreground in [p.accent, p.ink]) {
          final a = Color(back).computeLuminance() + 0.05,
              b = foreground.computeLuminance() + 0.05;
          expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5),
              reason: p.name);
        }
      }
    }
  });
  testWidgets(
      'Gallery gates premium shortcuts and keeps free visibility controls',
      (tester) async {
    if (!isPlanPreview) return;
    final prefs = appStateSettings;
    appStateSettings = {
      'requireAuth': false,
      'selectedWalletPk': '0',
      'appAnimations': 0
    };
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(panelChannel, (call) async {
      if (call.method == 'list')
        return [
          {
            'id': 9,
            'kind': 'Balance',
            'ref': '',
            'quick': 'expense',
            'show': false,
            'configured': false
          }
        ];
      if (call.method == 'pin')
        expect(call.arguments, {'kind': 'Upcoming', 'grid': '4x3'});
      calls.add(call.method);
      return false;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(panelChannel, null);
      appStateSettings = prefs;
      playAccess.simulate(Plan.free);
    });
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    playAccess.simulate(Plan.free);
    await tester.pumpWidget(Provider<AllWallets>.value(
        value: AllWallets(list: [], indexedByPk: {}),
        child: const MaterialApp(
            locale: Locale('pt', 'BR'),
            supportedLocales: [Locale('pt', 'BR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: WidgetSettingsPage())));
    await tester.pumpAndSettle();
    expect(find.text('Widgets do Plus'), findsOneWidget);
    expect(find.byKey(const ValueKey('Balance-2x1')), findsNothing);
    expect(find.byIcon(Icons.add_circle_outline_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Exibir dados na tela inicial'), findsOneWidget);
    expect(find.byType(WidgetDesigner), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    playAccess.simulate(Plan.plus);
    await tester.pumpAndSettle();
    expect(find.byType(WidgetDesigner), findsOneWidget);
    await tester.tap(find.byTooltip('Noite'));
    await tester.pumpAndSettle();
    expect(tester.widget<PanelSample>(find.byType(PanelSample)).style.palette,
        PanelPalette.night);
    playAccess.simulate(Plan.free);
    await tester.pumpAndSettle();
    expect(find.byType(WidgetDesigner), findsNothing);
    expect(tester.widget<PanelSample>(find.byType(PanelSample)).style.palette,
        PanelPalette.jade);
    expect(calls, isEmpty);
    Navigator.of(tester.element(find.text('Salvar widget'))).pop();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('Upcoming-4x3')), 240,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
        tester.element(find.byKey(const ValueKey('Upcoming-4x3'))),
        alignment: .55);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('Upcoming-4x3')));
    await tester.pumpAndSettle();
    expect(find.text('12 mar · Energia'), findsOneWidget);
    expect(calls, isEmpty);
    playAccess.simulate(Plan.plus);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('Upcoming-4x3')));
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
        tester.element(find.byKey(const ValueKey('Upcoming-4x3'))),
        alignment: .55);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('Upcoming-4x3')));
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey(PanelKind.Upcoming));
    final add = find.descendant(
        of: card, matching: find.byIcon(Icons.add_circle_outline_rounded));
    await Scrollable.ensureVisible(tester.element(add), alignment: .6);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(calls, ['pin']);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Only goals and budgets show a progress bar in the 33 previews',
      (tester) async {
    for (final kind in PanelKind.values)
      for (final grid in widgetGrids[kind]!) {
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: SingleChildScrollView(
                    child: SizedBox(
                        width: 320,
                        child: PanelSample(
                            kind: kind, style: WidgetStyle(), grid: grid))))));
        await tester.pumpAndSettle();
        final bar = find.byType(LinearProgressIndicator);
        if (kind == PanelKind.Goal || kind == PanelKind.Budget) {
          expect(tester.widget<LinearProgressIndicator>(bar).value,
              kind == PanelKind.Goal ? .64 : .65);
        } else {
          expect(bar, findsNothing);
        }
        expect(tester.takeException(), isNull);
      }
  });
  testWidgets('Every preview fits narrow screens, long names and large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final k in PanelKind.values) {
      final style = WidgetStyle()
        ..size = 130
        ..shape = PanelShape.values[k.index % 4];
      await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.65)),
              child: Scaffold(
                  body: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(children: [
                        PanelSample(
                            kind: k,
                            style: style,
                            name: 'Uma conta com um nome comprido para testar'),
                        WidgetDesigner(kind: k, style: style, onChanged: () {})
                      ]))))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  test('custom widget layout, colors and positions survive recreation', () {
    final style = WidgetStyle()
      ..follow = true
      ..background = PanelBackground.hills
      ..border = false
      ..showIcon = false
      ..titleSize = 115
      ..size = 120
      ..detailSize = 85
      ..textColor = 0xffd8ffee
      ..valueAlign = PanelPosition.end
      ..vertical = PanelPosition.start
      ..valueFirst = true;
    final restored = WidgetStyle.from(style.toMap());
    expect(restored.toMap(), style.toMap());
    final colors = restored
        .colors({'base': 0xff060606, 'accent': 0xffffc100, 'ink': 0xff000000});
    expect(colors.accent.value, 0xffffc100);
    expect(colors.base.value, 0xff060606);
    expect(colors.ink.value, 0xffd8ffee);
    final legacy = WidgetStyle.from({'centered': true, 'art': false});
    expect(legacy.horizontal, PanelPosition.center);
    expect(legacy.surface, PanelBackground.gradient);
  });

  testWidgets(
      'widget editor with large text, transparent card and custom color',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final style = WidgetStyle();
    await tester.pumpWidget(MaterialApp(
        builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!),
        home: Scaffold(
            body: SingleChildScrollView(
                child: StatefulBuilder(
                    builder: (ctx, update) => Column(children: [
                          PanelSample(kind: PanelKind.Balance, style: style),
                          WidgetDesigner(
                              kind: PanelKind.Balance,
                              style: style,
                              onChanged: () => update(() {}))
                        ]))))));
    Future<void> touch(String label) async {
      final finder = find.text(label);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await touch('Background and border');
    await touch('No background');
    await touch('Show border');
    expect(style.border, false);
    expect(style.surface, PanelBackground.none);
    await touch('Colors');
    await touch('Text and amounts');
    await touch('Apply');
    expect(style.textColor, isNotNull);
    await touch('Icons');
    expect(find.byTooltip('Default icon'), findsOneWidget);
    expect(find.byTooltip('Wallet'), findsNothing);
    await touch('Show icons');
    expect(style.showIcon, false);
    await touch('Text and font');
    await touch('Show amount');
    expect(style.showValue, false);
    expect(find.text(r'$2,480.00'), findsNothing);
    await touch('Text position');
    Future<void> position(String label) async {
      final button = find.byTooltip(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await position('Vertical placement · Bottom');
    expect(style.vertical, PanelPosition.end);
    await position('Title · Right');
    expect(style.titleAlign, PanelPosition.end);
    await position('Title · Default');
    expect(style.titleAlign, isNull);
  });
}
