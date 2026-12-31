import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const centaventoDeveloper = 'Figueiredo Motion';
const isPlayEdition = bool.fromEnvironment('CENTAVENTO_PLAY') ||
    bool.fromEnvironment('CENTAVENTO_DESKTOP');
const isPlanPreview =
    isPlayEdition && bool.fromEnvironment('CENTAVENTO_PREVIEW');
const billingEnabled = bool.fromEnvironment('CENTAVENTO_BILLING') &&
    !isPlanPreview &&
    bool.fromEnvironment('CENTAVENTO_PLAY');
const licenseTest =
    billingEnabled && bool.fromEnvironment('CENTAVENTO_LICENSE_TEST');
const lifeSku = 'centavento.plus.lifetime';
const subSku = 'centavento.plus';
const products = ['mensal', 'anual', lifeSku];

enum Plan {
  free('Grátis', 0, 1, 1, 2, 3),
  plus('Plus', null, null, null, null, null);

  const Plan(this.title, this.categories, this.subcategories, this.budgets,
      this.goals, this.rules);
  final String title;
  final int? categories, subcategories, budgets, goals, rules;
  bool get fullStyle => this == plus;
  bool get batch => this == plus;
  bool get automatic => this == plus;
  int get monthsToCompare => this == plus ? 120 : 3;
  bool permits(Plan required) => index >= required.index;
  bool canAddRule(int count) => rules == null || count < rules!;
}

final playAccess = PlayAccess();

class PlayAccess extends ChangeNotifier with WidgetsBindingObserver {
  PlayAccess(
      {this.edition = isPlayEdition,
      this.endpoint = const String.fromEnvironment('PLAY_VERIFIER_URL'),
      this.billing = billingEnabled,
      this.channel = const MethodChannel('centavento/play'),
      DateTime Function()? clock,
      http.Client? client})
      : _clock = clock ?? DateTime.now,
        _http = client ?? http.Client(),
        _plan = edition ? Plan.free : Plan.plus;
  final bool edition, billing;
  final String endpoint;
  final MethodChannel channel;
  final http.Client _http;
  static const _storage = MethodChannel('centavento/session');
  Plan _plan;
  Plan get plan => _plan;
  // Only cache the time already granted by /verify. Never extend the
  // entitlement offline or use it as permission to start a new checkout.
  static const _offlineLimit = 7 * 24 * 60 * 60;
  int _grantUntil = 0, _checkedAt = 0;
  bool _testGrant = false;
  final DateTime Function() _clock;
  int get _now => _clock().millisecondsSinceEpoch ~/ 1000;
  int _renewedUntil = 0;
  bool _renewing = false;
  bool get showProgress => busy && !(_renewing && _hasGrant);
  bool get _hasGrant =>
      _grantUntil > _now && _checkedAt > 0 && _checkedAt <= _now;
  bool get resolvingPlan => connected && busy && _checkedAt == 0;
  void _clearGrant() {
    _expiry?.cancel();
    _grantUntil = _checkedAt = _renewedUntil = 0;
    _testGrant = subscribed = false;
    _plan = Plan.free;
  }

  void _watchGrant() {
    _expiry?.cancel();
    if (!_hasGrant) return;
    final deadline = DateTime.fromMillisecondsSinceEpoch(_grantUntil * 1000);
    _expiry = Timer(deadline.difference(_clock()), () {
      if (_hasGrant) return _watchGrant();
      _clearGrant();
      verified = false;
      message = 'Conecte-se para renovar a verificação do Plus.';
      notifyListeners();
      unawaited(_storeSession());
      if (!busy) unawaited(refresh());
    });
  }

  void _restoreGrant(Map value) {
    final grant = value['grant'];
    if (!connected ||
        demo ||
        grant is! Map ||
        grant['account'] != _account ||
        grant['testMode'] != licenseTest ||
        grant['billing'] != billing ||
        grant['checked'] is! int ||
        grant['until'] is! int) return;
    final checked = grant['checked'] as int;
    final until = grant['until'] as int;
    final test = grant['test'] == true;
    if (checked <= 0 ||
        checked > _now ||
        until <= _now ||
        until - checked > (test ? 300 : _offlineLimit)) return;
    _checkedAt = checked;
    _grantUntil = until;
    _testGrant = test;
    subscribed = grant['subscription'] == true;
    _plan = Plan.plus;
    message = test
        ? 'Plus de teste ativo neste aparelho.'
        : 'Plus ativo neste aparelho.';
    _watchGrant();
  }

  // Android must also honor expiry while the Flutter process is stopped.
  int get widgetPlusUntil => plan != Plan.plus
      ? 0
      : (!edition || canSimulate ? 253402300799 : _grantUntil);
  String? _session, _account, email, message;
  bool busy = false,
      pending = false,
      verified = false,
      subscribed = false,
      _waiting = false,
      _rerun = false,
      driveGranted = false;
  Map<String, String> prices = {};
  Timer? _refresh, _expiry, _retry;
  static const _delays = [3, 8, 20, 45, 60];
  int _attempt = 0;
  bool _awaitingReceipt = false, _retryNeeded = false;
  String? _receiptStatus;
  bool get checkingPurchase =>
      pending || _awaitingReceipt || _waiting || _receiptStatus != null;
  bool get canRecheck =>
      billing &&
      connected &&
      !demo &&
      plan == Plan.free &&
      (checkingPurchase || !verified || prices.length < products.length);

  Future<void> recheck() async {
    if (busy || !connected) return;
    _waiting = false;
    _attempt = 0;
    await refresh();
  }

  void _clearChecks() {
    _retry?.cancel();
    _attempt = 0;
    _awaitingReceipt = _retryNeeded = false;
    _receiptStatus = null;
  }

  int _generation = 0;
  bool get canSimulate => isPlanPreview && edition && !configured;
  bool get connected => _session != null;
  bool get demo => _account?.startsWith('demo:') ?? false;
  bool get configured {
    final url = Uri.tryParse(endpoint);
    return edition &&
        url != null &&
        url.scheme == 'https' &&
        url.host.isNotEmpty &&
        url.path == '/verify' &&
        url.userInfo.isEmpty &&
        !url.hasQuery &&
        !url.hasFragment;
  }

  void simulate(Plan tier) {
    if (!canSimulate) return;
    _plan = tier;
    unawaited(_savePreview(tier));
    notifyListeners();
  }

  Future<void> _savePreview(Plan tier) async {
    try {
      await _storage.invokeMethod('write', jsonEncode({'preview': tier.name}));
    } catch (_) {
      // On platforms without Android storage, keep the simulation in memory.
    }
  }

  bool canBuy(String id) =>
      billing &&
      connected &&
      !demo &&
      verified &&
      !busy &&
      !checkingPurchase &&
      plan == Plan.free &&
      products.contains(id) &&
      prices.containsKey(id);

  Future<Map> _post(String path, Object data, {bool anonymous = false}) async {
    if (!configured || (!anonymous && !connected))
      throw StateError('Conecte sua conta Centavento.');
    final generation = _generation;
    final req = http.Request('POST', Uri.parse(endpoint).resolve(path))
      ..followRedirects = false
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(data);
    if (!anonymous) req.headers['Authorization'] = 'Bearer ' + _session!;
    final res = await _http.send(req).timeout(const Duration(seconds: 35));
    final body =
        await res.stream.bytesToString().timeout(const Duration(seconds: 10));
    if (generation != _generation) throw StateError('A conta mudou.');
    if (res.statusCode == 401 && !anonymous) _reset();
    if (res.statusCode == 403 && path == '/drive' && driveGranted) {
      driveGranted = false;
      await _storeSession();
      notifyListeners();
      throw StateError('Renove a autorização do Google Drive.');
    }
    if (res.statusCode != 200)
      throw StateError(
          'Não foi possível confirmar a conta. Tente conectar de novo.');
    return jsonDecode(body) as Map;
  }

  Future<void> start() async {
    if (canSimulate) {
      // Only the separate, unconfigured preview APK reads this preference.
      try {
        final value =
            jsonDecode(await _storage.invokeMethod<String>('read') ?? '{}');
        if (value is Map && value['preview'] == Plan.plus.name) {
          _plan = Plan.plus;
          notifyListeners();
        }
      } catch (_) {
        // No saved preview preference.
      }
      return;
    }
    if (!configured) return;
    WidgetsBinding.instance.addObserver(this);
    if (billing)
      channel.setMethodCallHandler((call) async {
        if (call.method == 'changed') {
          _waiting = false;
          // The Play activity may resume before the new purchase is queryable.
          _awaitingReceipt = call.arguments == 0 || call.arguments == 7;
          _attempt = 0;
          await refresh();
        }
      });
    try {
      final data = await _storage.invokeMethod<String>('read');
      if (data != null) {
        final value = jsonDecode(data);
        if (value is Map &&
            value['server'] == endpoint &&
            value['session'] is String &&
            (value['session'] as String).isNotEmpty &&
            value['account'] is String &&
            (value['account'] as String).isNotEmpty &&
            !(value['account'] as String).startsWith('demo:') &&
            value['email'] is String) {
          _session = value['session'];
          _account = value['account'];
          email = value['email'];
          driveGranted = value['drive'] == true;
          _restoreGrant(value);
        }
      }
    } catch (_) {/* Desktop sessions only last until closing the process. */}
    if (_hasGrant) {
      _scheduleCheck();
      notifyListeners();
    } else {
      unawaited(refresh());
    }
  }

  Future<void> _forget() async {
    try {
      await _storage.invokeMethod('clear');
    } catch (_) {}
  }

  void _reset() {
    _clearChecks();
    _generation++;
    _session = _account = email = null;
    prices = {};
    _clearGrant();
    _refresh?.cancel();
    pending = verified = driveGranted = subscribed = _waiting = false;
    unawaited(_forget());
    notifyListeners();
  }

  Future<void> disconnect({bool delete = false}) async {
    if (busy) return;
    _retry?.cancel();
    busy = true;
    notifyListeners();
    try {
      if (connected) await _post(delete ? '/delete-account' : '/logout', {});
      final wasDemo = demo;
      _reset();
      if (wasDemo) {
        message =
            'Demonstração encerrada. Os lançamentos permanecem neste aparelho.';
        return;
      }
      message = delete
          ? 'Conta removida. Seus dados locais continuam neste aparelho.'
          : 'Conta desconectada.';
    } catch (_) {
      if (!delete) _reset();
      message = delete
          ? 'Não foi possível excluir a conta. Tente novamente.'
          : 'Sessão encerrada neste aparelho. O servidor está indisponível.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signIn(BuildContext context, {bool drive = false}) async {
    if (demo) {
      message = 'Saia da demonstração antes de conectar uma conta Google.';
      notifyListeners();
      return;
    }
    if (busy || !configured) return;
    final random = Random.secure();
    final verifier =
        base64Url.encode(List.generate(32, (_) => random.nextInt(256)));
    final uri = Uri.parse(endpoint).resolve('/login').replace(queryParameters: {
      'challenge': sha256.convert(utf8.encode(verifier)).toString(),
      if (drive) 'drive': '1'
    });
    busy = true;
    message = null;
    notifyListeners();
    final input = TextEditingController();
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication))
        throw StateError('Navegador indisponível.');
      if (!context.mounted) return;
      final code = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
                  actionsAlignment: MainAxisAlignment.center,
                  actionsOverflowAlignment: OverflowBarAlignment.center,
                  title: Text(
                      drive ? 'Autorizar o Drive' : 'Conectar conta Google'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'Conclua no navegador. Cole o código de uso único mostrado pelo Centavento. Nunca digite sua senha aqui.'),
                    const SizedBox(height: 14),
                    TextField(
                        controller: input,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                            labelText: 'Código de conexão'),
                        obscureText: true)
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancelar',
                            textAlign: TextAlign.center)),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, input.text.trim()),
                        child:
                            const Text('Conectar', textAlign: TextAlign.center))
                  ]));
      if (code == null) return;
      await redeem(code, verifier, drive: drive);
    } catch (_) {
      message =
          'Conexão não concluída. Confira a conta, o código e a autorização no navegador.';
    } finally {
      busy = false;
      notifyListeners();
      Future.delayed(const Duration(milliseconds: 500), input.dispose);
      if (connected) await refresh();
    }
  }

  // Demo sessions are issued by the server and are never saved on the device.
  Future<void> startDemo(String code) async {
    if (busy || !configured || connected || !billing) return;
    busy = true;
    message = null;
    notifyListeners();
    try {
      final user = await _post('/demo', {'code': code.trim()}, anonymous: true);
      final account = user['account'], session = user['session'];
      if (user['demo'] != true ||
          user['drive'] != false ||
          account is! String ||
          !account.startsWith('demo:') ||
          session is! String ||
          session.isEmpty) throw StateError('Convite inválido.');
      _generation++;
      _account = account;
      email = 'Demonstração';
      _session = session;
      driveGranted = false;
      await _sync();
      if (plan != Plan.plus) throw StateError('Convite inativo.');
    } catch (_) {
      if (demo) _reset();
      message =
          'Não foi possível iniciar a demonstração. Confira o convite e a conexão.';
    } finally {
      _finish();
    }
  }

  Future<void> redeem(String code, String verifier,
      {bool drive = false}) async {
    final user = await _post(
        '/session',
        {
          'code': code,
          'verifier': verifier,
          if (connected) 'expectedAccount': _account,
          if (drive) 'requireDrive': true,
        },
        anonymous: true);
    if (user['account'] is! String ||
        (user['account'] as String).startsWith('demo:') ||
        user['email'] is! String ||
        user['session'] is! String ||
        (drive && user['drive'] != true) ||
        (connected && _account != user['account']))
      throw StateError('Confirme a mesma conta.');
    if (connected) await _post('/logout', {});
    _clearChecks();
    _generation++;
    _session = user['session'];
    email = user['email'];
    _account = user['account'];
    driveGranted = user['drive'] == true;
    // Drive authorization refreshes the same account's session.
    if (!_hasGrant) _clearGrant();
    verified = false;
    prices = {};
    pending = _waiting = false;
    await _storeSession();
    notifyListeners();
  }

  Future<void> _storeSession() async {
    if (!connected || demo) return;
    try {
      await _storage.invokeMethod(
          'write',
          jsonEncode({
            'server': endpoint,
            'session': _session,
            'account': _account,
            'email': email,
            'drive': driveGranted,
            if (_hasGrant)
              'grant': {
                'account': _account,
                'checked': _checkedAt,
                'until': _grantUntil,
                'billing': billing,
                'testMode': licenseTest,
                'test': _testGrant,
                'subscription': subscribed,
              },
          }));
    } catch (_) {
      // Do not restore stale permissions if writing the new session fails.
      await _forget();
    }
  }

  Future<void> revokeDrive() async {
    await _post('/disconnect-drive', {});
    driveGranted = false;
    await _storeSession();
    notifyListeners();
  }

  Future<String> driveToken(String account) async {
    if (demo || !driveGranted || email != account)
      throw StateError('Reconecte a mesma conta do Drive.');
    final res = await _post('/drive', {});
    if (res['email'] != account ||
        res['access'] is! String ||
        (res['access'] as String).isEmpty) {
      throw StateError('Autorize novamente o Drive.');
    }
    return res['access'];
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !connected) return;
    if (_grantUntil > 0 && !_hasGrant) {
      _clearGrant();
      verified = false;
      unawaited(_storeSession());
      notifyListeners();
    }
    if (!busy && _hasGrant && _renewSoon) {
      unawaited(_renew());
      return;
    }
    if (busy ||
        (!checkingPurchase &&
            (_hasGrant ||
                (verified && _checkedAt > 0 && _now - _checkedAt < 300))))
      return;
    _waiting = false;
    unawaited(refresh());
  }

  Future<T?> _native<T>(String name, [Object? args]) =>
      channel.invokeMethod<T>(name, args).timeout(const Duration(seconds: 35));

  Future<void> _sync() async {
    verified = false;
    _retryNeeded = false;
    final rows = <Map<String, String>>[];
    pending = false;
    var playAvailable = true;
    if (billing && !demo) {
      try {
        final owned = await _native<List>('owned');
        for (final item in owned!) {
          if (item['pending'] == true) {
            pending = true;
            continue;
          }
          rows.add({'id': item['id'], 'token': item['token']});
        }
      } catch (_) {
        playAvailable = false;
      }
    }
    if ((!playAvailable || rows.isEmpty) && _testGrant && _hasGrant) {
      // Sandbox verification requires a device receipt. An empty request
      // during a store outage would discard a still valid test grant.
      throw StateError('Loja indisponível.');
    }
    if (rows.isNotEmpty) _awaitingReceipt = true;
    _retryNeeded = pending || _awaitingReceipt || !playAvailable;
    final response = await _post('/verify', rows);
    if (response['account'] != _account ||
        (response['demo'] == true) != demo ||
        (demo && response['billing'] != false)) {
      throw StateError('Conta inválida');
    }
    final now = _now;
    final remaining = (response['until'] as int) - now;
    final granted = response['plus'] == true && remaining > 0;
    final hadGrant = _grantUntil != 0;
    _checkedAt = now;
    _testGrant = granted && response['licenseTest'] == true;
    _grantUntil =
        granted ? now + min(remaining, _testGrant ? 300 : _offlineLimit) : 0;
    _plan = granted ? Plan.plus : Plan.free;
    subscribed = !demo && granted && response['subscription'] == true;
    final status = response['purchaseStatus'];
    // Only a server response for every receipt can retire stale Play entries.
    final expired = rows.isNotEmpty && status == 'expired';
    if (granted ||
        expired ||
        rows.isNotEmpty ||
        pending ||
        _attempt >= _delays.length) {
      _awaitingReceipt = false;
    }
    _receiptStatus = !granted && !expired && rows.isNotEmpty
        ? (status is String ? status : 'unconfirmed')
        : null;
    // A free response from a login-only server must never enable checkout.
    final acceptsOrders = !billing || response['billing'] == true;
    verified = acceptsOrders &&
        playAvailable &&
        (granted || (!checkingPurchase && (rows.isEmpty || expired)));
    if (granted || !playAvailable || !acceptsOrders) prices = {};
    _retryNeeded = !granted &&
        (pending ||
            _awaitingReceipt ||
            _receiptStatus == 'unconfirmed' ||
            !playAvailable);
    _watchGrant();
    if (!demo && (granted || hadGrant)) await _storeSession();
    if (demo) {
      if (!granted) {
        _reset();
        message = 'Demonstração encerrada.';
        return;
      }
      verified = true;
      message =
          'Plus para demonstração. Use somente dados fictícios. Os lançamentos ficam neste aparelho.';
      return;
    }
    message = switch ((granted, pending, playAvailable, _receiptStatus)) {
      (true, _, _, _) => response['licenseTest'] == true
          ? 'Plus de teste ativo. O acesso é temporário e não há cobrança real.'
          : 'Plus confirmado.',
      (_, true, _, _) =>
        'Pagamento pendente no Google Play. Aguarde sem comprar de novo.',
      (_, _, false, _) =>
        'Google Play indisponível. Abra a loja e tente restaurar as compras.',
      (_, _, _, 'account') =>
        'A compra está vinculada a outra conta do Centavento. Entre com a conta usada na compra.',
      (_, _, _, 'test') =>
        'O Google Play informou uma compra de teste. Restaure na versão interna com a conta de teste.',
      (_, _, _, 'live') =>
        'Compra real encontrada. Restaure na versão comercial com a conta usada na compra.',
      (_, _, _, 'paused') =>
        'Confira a assinatura pausada ou suspensa no Google Play antes de comprar.',
      _ when checkingPurchase =>
        'Aguardando a confirmação da compra. Não compre novamente. Você pode verificar o pedido abaixo.',
      _ when expired =>
        'A assinatura anterior terminou. Não há acesso ativo por esse pedido.',
      _ => 'Conta conectada ao plano Grátis.',
    };
    if (billing && !acceptsOrders) {
      prices = {};
      if (!granted && !checkingPurchase)
        message =
            'Compras temporariamente indisponíveis. Tente novamente mais tarde.';
    } else if (billing && playAvailable && !granted) {
      // Prices are informational. Only canBuy and a fresh check enable checkout.
      try {
        final catalog = (await _native<Map>('catalog'))!.cast<String, String>();
        prices = {
          for (final id in products)
            if (catalog[id]?.trim().isNotEmpty == true) id: catalog[id]!
        };
        if (prices.isEmpty && !checkingPurchase) {
          message = 'O Google Play não retornou preços. Atualize os planos.';
          _retryNeeded = true;
        }
      } catch (_) {
        verified = false;
        _retryNeeded = true;
        if (!checkingPurchase)
          message = 'Não foi possível atualizar os preços do Google Play.';
      }
    }
  }

  Future<void> refresh() async {
    if (!configured || !connected) return;
    if (busy) {
      _rerun = true;
      return;
    }
    busy = true;
    notifyListeners();
    try {
      await _sync();
    } catch (_) {
      verified = false;
      _retryNeeded = connected;
      message = _hasGrant
          ? 'Plus disponível neste aparelho. A verificação será repetida quando houver conexão.'
          : checkingPurchase
              ? 'O pedido ainda não foi confirmado. Verifique a conexão e consulte a compra novamente sem pagar outra vez.'
              : 'Não foi possível atualizar o plano. Confira a conta e a conexão.';
    } finally {
      _finish();
    }
  }

  // A working catalog does not imply the server accepts this build's receipts.
  // Check immediately before checkout, without sending the user's credentials.
  Future<bool> _checkoutReady() async {
    final req = http.Request('GET', Uri.parse(endpoint).resolve('/health'))
      ..followRedirects = false
      ..headers['Cache-Control'] = 'no-cache';
    final res = await _http.send(req).timeout(const Duration(seconds: 10));
    final body =
        await res.stream.bytesToString().timeout(const Duration(seconds: 5));
    if (res.statusCode != 200) return false;
    final status = jsonDecode(body);
    return status is Map &&
        status['status'] == 'ok' &&
        status['package'] == 'br.com.figueiredomotion.centavento' &&
        status['billing'] == true &&
        status['testPurchases'] == licenseTest;
  }

  Future<void> buy(String key) async {
    if (!canBuy(key)) return;
    final price = prices[key];
    final generation = _generation;
    busy = true;
    notifyListeners();
    try {
      await _sync();
      if (checkingPurchase || plan == Plan.plus) return;
      if (!verified || pending || plan != Plan.free || prices[key] != price) {
        message = 'Confira o plano e o preço atualizado antes de comprar.';
        return;
      }
      if (!await _checkoutReady() || generation != _generation || !connected) {
        verified = false;
        prices = {};
        message =
            'Compras indisponíveis. Tente restaurar as compras mais tarde.';
        return;
      }
      _waiting = true;
      final status =
          await _native<int>('buy', {'key': key, 'account': _account});
      if (status != 0) {
        _waiting = false;
        message = status == 1
            ? 'Compra cancelada.'
            : 'Confira a compra no Google Play.';
        if (status == 7) {
          _awaitingReceipt = true;
          _rerun = true;
        }
      }
    } catch (_) {
      verified = _waiting = false;
      message = 'Loja indisponível. Tente novamente.';
    } finally {
      _finish();
    }
  }

  // Always keep the hard expiry timer. A test receipt can last just
  // five minutes. Renew before expiry, at most once per server deadline.
  int get _lead => min(60, (_grantUntil - _checkedAt) ~/ 4);
  bool get _renewSoon =>
      !demo && _renewedUntil != _grantUntil && _grantUntil - _now <= _lead;

  Future<void> _renew() async {
    if (!_hasGrant || busy || demo || _renewedUntil == _grantUntil) return;
    _renewedUntil = _grantUntil;
    _renewing = true;
    try {
      await refresh();
    } finally {
      _renewing = false;
    }
  }

  void _scheduleCheck() {
    _refresh?.cancel();
    if (_hasGrant) {
      if (!demo && _renewedUntil != _grantUntil && _lead > 0) {
        final at =
            DateTime.fromMillisecondsSinceEpoch((_grantUntil - _lead) * 1000);
        _refresh = Timer(at.difference(_clock()), _renew);
      }
      return;
    }
    _refresh =
        Timer(Duration(minutes: pending || !verified ? 5 : 360), refresh);
  }

  void _finish() {
    busy = false;
    _refresh?.cancel();
    _retry?.cancel();
    if (connected && !_hasGrant && _retryNeeded && _attempt < _delays.length) {
      _retry = Timer(Duration(seconds: _delays[_attempt++]), refresh);
    } else if (connected) {
      if (!_retryNeeded) _attempt = 0;
      _scheduleCheck();
    }
    notifyListeners();
    if (_rerun) {
      _rerun = false;
      unawaited(refresh());
    }
  }

  @override
  void dispose() {
    _retry?.cancel();
    _expiry?.cancel();
    _refresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (billing) channel.setMethodCallHandler(null);
    _http.close();
    super.dispose();
  }
}

// Read-only overrides keep the user's paid theme intact after a plan change.
dynamic appearanceValue(Map settings, String key) {
  if (playAccess.plan.fullStyle) return settings[key];
  return const <String, dynamic>{
        'lumeHeadingStyle': 'editorial',
        'font': 'DMSans',
        'lumeRadius': 16.0,
        'lumeCompact': false,
        'lumeSurfaceLines': true
      }[key] ??
      settings[key];
}
