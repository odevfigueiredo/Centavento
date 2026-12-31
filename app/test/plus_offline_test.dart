import 'dart:convert';
import 'package:budget/lume/play_access.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const storage = MethodChannel('centavento/session');
  const billing = MethodChannel('offline/market');
  String? saved;
  int checks = 0, status = 200, owned = 0;
  bool paid = true, sandbox = false;
  DateTime Function() clock = DateTime.now;
  int now() => clock().millisecondsSinceEpoch ~/ 1000;
  Map<String, dynamic> snapshot() => jsonDecode(saved!);
  PlayAccess app() {
    final store = PlayAccess(
        edition: true,
        billing: true,
        endpoint: 'https://shop.invalid/verify',
        channel: billing,
        clock: clock,
        client: MockClient((req) async {
          if (req.url.path == '/session')
            return http.Response(
                jsonEncode({
                  'account': 'alice',
                  'email': 'alice@example.com',
                  'session': 'login'
                }),
                200);
          if (req.url.path == '/logout') return http.Response('{}', 200);
          checks++;
          return http.Response(
              jsonEncode({
                'account': 'alice',
                'billing': true,
                'plus': paid,
                'subscription': true,
                'licenseTest': sandbox,
                'until': now() + 1000000
              }),
              status);
        }));
    return store;
  }

  Future<void> login() async {
    final s = app();
    await s.redeem('sample', 'challenge');
    await s.refresh();
    expect(s.plan, Plan.plus);
    s.dispose();
  }

  Future<void> settle(PlayAccess s) async {
    while (s.busy) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  setUp(() {
    clock = DateTime.now;
    saved = null;
    paid = true;
    sandbox = false;
    checks = owned = 0;
    status = 200;
    messenger.setMockMethodCallHandler(storage, (call) async {
      if (call.method == 'read') return saved;
      saved = call.method == 'write' ? call.arguments as String : null;
      return true;
    });
    messenger.setMockMethodCallHandler(billing, (call) async {
      if (call.method == 'owned') {
        owned++;
        return [
          {'id': subSku, 'token': 'mock-receipt'}
        ];
      }
      return <String, String>{};
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(storage, null);
    messenger.setMockMethodCallHandler(billing, null);
  });
  test('only the preview can persist and use a simulated plan', () async {
    final local = PlayAccess(edition: true, endpoint: '');
    addTearDown(local.dispose);
    local.simulate(Plan.plus);
    await Future<void>.delayed(Duration.zero);
    if (!isPlanPreview) expect(saved, isNull);
    saved ??= jsonEncode({'preview': 'plus'});
    final reopened = PlayAccess(edition: true, endpoint: '');
    addTearDown(reopened.dispose);
    await reopened.start();
    expect(reopened.plan, isPlanPreview ? Plan.plus : Plan.free);
    final live = app();
    addTearDown(live.dispose);
    await live.start();
    expect(live.plan, Plan.free);
    expect(live.connected, false);
    expect(checks, 0);
  });
  test('reopen, resume and widget launches reuse the encrypted Plus lease',
      () async {
    await login();
    final before = snapshot()['grant'];
    expect(before['until'] - before['checked'], 7 * 86400);
    expect(saved, isNot(contains('mock-receipt')));
    status = 503;
    final s = app();
    addTearDown(s.dispose);
    await s.start();
    for (var i = 0; i < 3; i++) {
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
    }
    expect(s.busy, false);
    expect(s.plan, Plan.plus);
    expect(s.widgetPlusUntil, before['until']);
    expect(s.canBuy('mensal'), false);
    expect(checks, 1);
    expect(owned, 1);
    await s.refresh();
    expect(s.widgetPlusUntil, before['until']);
    expect(s.plan, Plan.plus);
    status = 200;
    paid = false;
    await s.refresh();
    expect(s.plan, Plan.free);
    expect(snapshot().containsKey('grant'), false);
  });
  testWidgets('renova o recibo sem exibir Grátis nem piscar o tema',
      (tester) async {
    clock = tester.binding.clock.now;
    sandbox = true;
    await login();
    final s = app();
    await s.start();
    final deadline = s.widgetPlusUntil;
    final plans = <Plan>[];
    final progress = <bool>[];
    s.addListener(() {
      plans.add(s.plan);
      progress.add(s.showProgress);
    });
    await tester.pump(const Duration(seconds: 241));
    await tester.pump();
    expect(checks, 2);
    expect(s.widgetPlusUntil, greaterThan(deadline));
    await tester.pump(const Duration(seconds: 61));
    expect(plans, isNotEmpty);
    expect(plans, everyElement(Plan.plus));
    expect(progress, everyElement(isFalse));
    expect(s.plan, Plan.plus);
    s.dispose();
  });
  testWidgets('falha na renovação respeita o prazo original', (tester) async {
    clock = tester.binding.clock.now;
    sandbox = true;
    await login();
    final s = app();
    await s.start();
    final deadline = s.widgetPlusUntil;
    status = 503;
    await tester.pump(const Duration(seconds: 241));
    await tester.pump();
    expect(s.plan, Plan.plus);
    expect(s.widgetPlusUntil, deadline);
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    expect(s.plan, Plan.free);
    expect(s.widgetPlusUntil, 0);
    s.dispose();
  });
  test('test receipt is bounded by five minutes and cleared on logout',
      () async {
    sandbox = true;
    await login();
    final lease = snapshot()['grant'];
    expect(lease['until'] - lease['checked'], 300);
    final s = app();
    addTearDown(s.dispose);
    await s.start();
    expect(s.plan, Plan.plus);
    expect(s.busy, false);
    await s.disconnect();
    expect(saved, isNull);
    expect(s.widgetPlusUntil, 0);
  });
  test('expired, wrong account, clock rollback or old session must revalidate',
      () async {
    await login();
    final original = saved!;
    status = 503;
    for (final patch in [
      {'account': 'bob'},
      {'checked': now() + 600},
      {'until': now() - 1},
      {'testMode': !licenseTest},
      {}
    ]) {
      final data = jsonDecode(original);
      if (patch.isEmpty) {
        data.remove('grant');
      } else {
        data['grant'].addAll(patch);
      }
      saved = jsonEncode(data);
      final s = app();
      await s.start();
      expect(s.plan, Plan.free);
      expect(s.resolvingPlan, true);
      await settle(s);
      expect(s.widgetPlusUntil, 0);
      expect(s.resolvingPlan, false);
      s.dispose();
    }
  });
  test('six days offline stay valid, but a revoked session clears it',
      () async {
    await login();
    final data = snapshot();
    data['grant']['checked'] = now() - 6 * 86400;
    data['grant']['until'] = now() + 3000;
    saved = jsonEncode(data);
    status = 503;
    final s = app();
    addTearDown(s.dispose);
    await s.start();
    expect(s.plan, Plan.plus);
    expect(s.resolvingPlan, false);
    await settle(s);
    expect(checks, 1);
    expect(s.plan, Plan.plus);
    status = 401;
    await s.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(s.plan, Plan.free);
    expect(saved, isNull);
  });
  test('seven days without validation requires a new server grant', () async {
    await login();
    final data = snapshot();
    data['grant']['checked'] = now() - 7 * 86400;
    data['grant']['until'] = now() + 20000;
    saved = jsonEncode(data);
    final s = app();
    addTearDown(s.dispose);
    await s.start();
    expect(s.plan, Plan.free);
    await settle(s);
    expect(checks, 2);
    expect(s.plan, Plan.plus);
  });
}
