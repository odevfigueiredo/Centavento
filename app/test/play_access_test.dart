import 'dart:convert';
import 'package:budget/lume/play_access.dart';
import 'package:budget/lume/play_charts.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/lume/motion_preferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('billing/test');
  late PlayAccess store;
  bool plus = false, pending = false, wrong = false;
  bool? acceptsOrders;
  int price = 790, remaining = 3600, launched = 0;
  setUp(() async {
    plus = pending = wrong = false;
    acceptsOrders = true;
    price = 790;
    remaining = 3600;
    launched = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'catalog':
          return {
            'mensal': price.toString(),
            'anual': '59,90',
            lifeSku: '129,90'
          };
        case 'owned':
          return [
            if (pending) {'id': subSku, 'token': 'waiting', 'pending': true}
          ];
        case 'buy':
          expect(call.arguments['account'], 'user');
          launched++;
          return 0;
      }
      throw MissingPluginException();
    });
    store = PlayAccess(
        edition: true,
        channel: channel,
        billing: true,
        endpoint: 'https://unit.invalid/verify',
        client: MockClient((r) async {
          if (r.url.path == '/session')
            return http.Response(
                jsonEncode({
                  'email': 'teste@example.com',
                  'account': 'user',
                  'session': 'example'
                }),
                200);
          if (r.url.path == '/logout') return http.Response('{}', 200);
          expect(r.url.path, '/verify');
          expect(r.headers['authorization'], 'Bearer example');
          expect(jsonDecode(r.body), isEmpty);
          return http.Response(
              jsonEncode({
                'account': wrong ? 'other' : 'user',
                'plus': plus,
                if (acceptsOrders != null) 'billing': acceptsOrders,
                'until':
                    DateTime.now().millisecondsSinceEpoch ~/ 1000 + remaining,
                'subscription': plus
              }),
              200);
        }));
    await store.redeem('code', 'verifier');
  });
  tearDown(() {
    store.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });
  test('one paid tier, all premium tools and three payment periods', () {
    expect(Plan.values.length, 2);
    expect(Plan.free.chartCount, 3);
    expect(Plan.plus.chartCount, 26);
    expect(Plan.free.categories, 0);
    expect(Plan.free.subcategories, 1);
    expect(Plan.plus.automatic && Plan.plus.batch && Plan.plus.canAddRule(1000),
        isTrue);
    expect(Plan.plus.monthsToCompare, 120);
    expect(products, ['mensal', 'anual', lifeSku]);
    final clean = PlayAccess(edition: true, endpoint: '');
    clean.simulate(Plan.plus);
    expect(clean.plan, isPlanPreview ? Plan.plus : Plan.free);
    expect(clean.canBuy(lifeSku), isFalse);
    clean.dispose();
    store.simulate(Plan.plus);
    expect(store.plan, Plan.free);
  });
  test('account grant, revocation and expiry apply to every payment option',
      () async {
    plus = true;
    await store.refresh();
    expect(store.plan, Plan.plus);
    expect(store.subscribed, isTrue);
    for (final p in products) {
      expect(store.canBuy(p), isFalse);
    }
    remaining = -1;
    await store.refresh();
    expect(store.plan, Plan.free);
    remaining = 60;
    plus = false;
    await store.refresh();
    expect(store.canBuy(lifeSku), isTrue);
  });
  test(
      'checkout stops when verification is disabled or an old server has no billing flag',
      () async {
    for (final value in [false, null]) {
      acceptsOrders = true;
      await store.refresh();
      expect(store.canBuy('mensal'), isTrue);
      acceptsOrders = value;
      await store.buy('mensal');
      expect(store.prices, isEmpty);
      expect(store.canBuy('mensal'), isFalse);
      expect(launched, 0);
    }
  });
  test('each paid option launches at most one checkout while waiting',
      () async {
    for (final key in products) {
      await store.refresh();
      await store.buy(key);
      await store.buy(key);
      expect(launched, products.indexOf(key) + 1);
      store.didChangeAppLifecycleState(AppLifecycleState.resumed);
      while (store.busy) {
        await Future<void>.delayed(Duration.zero);
      }
    }
  });
  test('foreign grant cannot unlock or enable checkout', () async {
    plus = wrong = true;
    await store.refresh();
    expect(store.plan, Plan.free);
    expect(store.canBuy('mensal'), isFalse);
  });
  test('pending order and price changes prevent a second checkout', () async {
    await store.refresh();
    pending = true;
    await store.buy('mensal');
    expect(launched, 0);
    pending = false;
    await store.refresh();
    price = 890;
    await store.buy('mensal');
    expect(launched, 0);
    await store.buy('mensal');
    expect(launched, 1);
    expect(store.canBuy(lifeSku), isFalse);
  });
  test('logout removes the old Play catalog', () async {
    await store.refresh();
    expect(store.prices, isNotEmpty);
    await store.disconnect();
    expect(store.connected, isFalse);
    expect(store.prices, isEmpty);
    expect(store.canBuy('mensal'), isFalse);
  });

  test('lost access to the store clears prices and prevents purchases',
      () async {
    await store.refresh();
    expect(store.canBuy('anual'), isTrue);
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'store');
    });
    await store.refresh();
    expect(store.prices, isEmpty);
    expect(store.canBuy('anual'), isFalse);
    expect(store.message, contains('Google Play indisponível'));
    plus = true;
    await store.refresh();
    expect(store.plan, Plan.plus);
    expect(store.canBuy(lifeSku), isFalse);
  });

  testWidgets('narrow paywall has an accessible title and one login hint',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final signedOut = PlayAccess(
        edition: true, billing: true, endpoint: 'https://unit.invalid/verify');
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(
                size: Size(320, 640), textScaler: TextScaler.linear(1.5)),
            child: PremiumPage(access: signedOut))));
    await tester.pumpAndSettle();
    expect(find.text('Planos'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Planos')).semanticsLabel,
        'Planos do Centavento');
    if (licenseTest) {
      await tester.scrollUntilVisible(
          find.textContaining('Teste interno •'), 160);
      expect(find.textContaining('cartão de teste'), findsOneWidget);
    }
    await tester.scrollUntilVisible(find.text('Renovação mensal'), 100);
    expect(find.textContaining('para ver os preços'), findsOneWidget);
    expect(find.textContaining('Entre e consulte'), findsNothing);
    expect(find.textContaining('Assinar plano'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    signedOut.dispose();
  });

  testWidgets('small paywall shows only Plus and preview has no checkout',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final preview = PlayAccess(edition: true, endpoint: '');
    await tester.pumpWidget(MaterialApp(home: PremiumPage(access: preview)));
    expect(find.text('Seu plano é Grátis'), findsOneWidget);
    if (isPlanPreview) {
      await tester.tap(find.byKey(const ValueKey('preview-plus')));
      await tester.pumpAndSettle();
      expect(preview.plan, Plan.plus);
      await tester.tap(find.byKey(const ValueKey('preview-free')));
      await tester.pumpAndSettle();
      for (final amount in [r'R$ 7,90', r'R$ 59,90', r'R$ 129,90']) {
        await tester.scrollUntilVisible(find.textContaining(amount), 125);
      }
      expect(find.textContaining('Comprar acesso'), findsNothing);
    } else {
      expect(find.byKey(const ValueKey('preview-plus')), findsNothing);
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    preview.dispose();
  });
  testWidgets('effects follow accessibility and Free override', (tester) async {
    appStateSettings = {'lumePageTransition': 'curtain', 'appAnimations': 0};
    late CentaventoMotion motion;
    Future<void> render(bool reduce) => tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: Builder(builder: (ctx) {
              motion = CentaventoMotion.resolve(ctx,
                  preference: 'lumePageTransition',
                  fallback: CentaventoTransition.rise,
                  milliseconds: 250);
              return motion.build(
                  const AlwaysStoppedAnimation(.5), const SizedBox());
            }))));
    await render(false);
    expect(
        motion.style,
        isPlayEdition
            ? CentaventoTransition.rise
            : CentaventoTransition.curtain);
    await render(true);
    expect(motion.duration, Duration.zero);
  });
}
