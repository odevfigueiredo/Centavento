import 'package:budget/lume/play_access.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/struct/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Catalog extends PlayAccess {
  _Catalog({this.active = false})
      : super(
            edition: true,
            billing: true,
            endpoint: 'https://billing.invalid/verify') {
    prices = {
      'mensal': r'R$ 7,90',
      'anual': r'R$ 59,90',
      lifeSku: r'R$ 129,90'
    };
    verified = true;
    email = 'teste@example.com';
  }
  final bool active;
  @override
  Plan get plan => active ? Plan.plus : Plan.free;
  @override
  bool get connected => true;
  @override
  Future<void> refresh() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> render(WidgetTester tester, PlayAccess store,
      {double width = 390,
      double scale = 1,
      bool reduce = false,
      bool dark = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 850);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final original = appStateSettings;
    appStateSettings = {'appAnimations': 0, 'lumeDecorativeMotion': true};
    addTearDown(() => appStateSettings = original);
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xff18d78b),
            brightness: dark ? Brightness.dark : Brightness.light,
            fontFamily: 'Inter'),
        home: MediaQuery(
            data: MediaQueryData(
                size: Size(width, 850),
                disableAnimations: reduce,
                textScaler: TextScaler.linear(scale)),
            child: PremiumPage(access: store))));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'Planos e restauração têm rótulos centralizados e alvos de toque amplos',
      (tester) async {
    for (final width in [320.0, 390.0, 720.0]) {
      await render(tester, _Catalog(), width: width, dark: width == 390);
      for (final name in [
        'Assinar plano mensal',
        'Assinar plano anual',
        'Comprar acesso vitalício',
        'Restaurar compras',
      ]) {
        final label = find.text(name);
        final button =
            find.ancestor(of: label, matching: find.byType(FilledButton));
        expect(tester.getCenter(label).dx, closeTo(width / 2, .5));
        expect(tester.getCenter(button).dx, closeTo(width / 2, .5));
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        expect(tester.widget<Text>(label).textAlign, TextAlign.center);
      }
      expect(tester.takeException(), isNull);
    }
  });

  for (final (m, y, badge) in [
    (r'R$ 7,90', r'R$ 59,90', 'Economize 36%'),
    ('R\$\u00a07,99', 'R\$\u00a059,99', 'Economize 37%'),
    (r'R$ 7,90', r'R$ 99,90', ''),
    (r'R$ 7,90', r'US$ 12.50', ''),
    ('7,90', '59,90', ''),
  ]) {
    testWidgets('Conserva os valores da loja e compara somente BRL $m / $y',
        (tester) async {
      final store = _Catalog()
        ..prices['mensal'] = m
        ..prices['anual'] = y;
      await render(tester, store);
      expect(find.text(m), findsOneWidget);
      expect(find.text(y), findsOneWidget);
      if (badge.isNotEmpty) {
        expect(find.text(badge), findsOneWidget);
      } else {
        expect(find.textContaining('Economize'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
      'Movimento reduzido, tela estreita e texto ampliado preservam os três períodos',
      (tester) async {
    await render(tester, _Catalog(),
        width: 320, scale: 2, reduce: true, dark: true);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    for (final p in [
      'por mês',
      'por ano',
      'pagamento único',
      'Restaurar compras'
    ]) {
      await tester.scrollUntilVisible(find.text(p), 145);
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets(
      'Assinante ativo pode restaurar sem novas ofertas e sem cobrança duplicada',
      (tester) async {
    await render(tester, _Catalog(active: true), dark: true);
    expect(find.text('Seu plano é Plus'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Restaurar compras'), 160);
    expect(find.textContaining('Assinar plano'), findsNothing);
    expect(find.text('Comprar acesso vitalício'), findsNothing);
  });
}
