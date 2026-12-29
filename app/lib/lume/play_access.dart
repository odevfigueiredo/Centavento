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
      http.Client? client})
      : _http = client ?? http.Client(),
        _plan = edition ? Plan.free : Plan.plus;
  final bool edition, billing;
  final String endpoint;
  final MethodChannel channel;
  final http.Client _http;
  static const _storage = MethodChannel('centavento/session');
  Plan _plan;
  Plan get plan => _plan;
  String? _session, _account, email, message;
  bool busy = false,
      pending = false,
      verified = false,
      subscribed = false,
      _waiting = false,
      _rerun = false,
      driveGranted = false;
  Map<String, String> prices = {};
  Timer? _refresh, _expiry;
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
    notifyListeners();
  }

  bool canBuy(String id) =>
      billing &&
      connected &&
      !demo &&
      verified &&
      !busy &&
      !_waiting &&
      !pending &&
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
    if (!configured) return;
    WidgetsBinding.instance.addObserver(this);
    if (billing)
      channel.setMethodCallHandler((call) async {
        if (call.method == 'changed') {
          _waiting = false;
          await refresh();
        }
      });
    try {
      final data = await _storage.invokeMethod<String>('read');
      if (data != null) {
        final value = jsonDecode(data);
        if (value['server'] == endpoint) {
          _session = value['session'];
          _account = value['account'];
          email = value['email'];
          driveGranted = value['drive'] == true;
        }
      }
    } catch (_) {/* Desktop sessions only last until closing the process. */}
    unawaited(refresh());
  }

  Future<void> _forget() async {
    try {
      await _storage.invokeMethod('clear');
    } catch (_) {}
  }

  void _reset() {
    _generation++;
    _session = _account = email = null;
    prices = {};
    _plan = Plan.free;
    _refresh?.cancel();
    _expiry?.cancel();
    pending = verified = driveGranted = subscribed = _waiting = false;
    unawaited(_forget());
    notifyListeners();
  }

  Future<void> disconnect({bool delete = false}) async {
    if (busy) return;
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
                        child: const Text('Cancelar')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, input.text.trim()),
                        child: const Text('Conectar'))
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
    _generation++;
    _session = user['session'];
    email = user['email'];
    _account = user['account'];
    driveGranted = user['drive'] == true;
    _plan = Plan.free;
    verified = false;
    subscribed = false;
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
    if (state == AppLifecycleState.resumed && !busy && connected) {
      _waiting = false;
      unawaited(refresh());
    }
  }

  Future<T?> _native<T>(String name, [Object? args]) =>
      channel.invokeMethod<T>(name, args).timeout(const Duration(seconds: 35));

  Future<void> _sync() async {
    verified = false;
    prices = {};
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
    final response = await _post('/verify', rows);
    if (response['account'] != _account ||
        (response['demo'] == true) != demo ||
        (demo && response['billing'] != false)) {
      throw StateError('Conta inválida');
    }
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final remaining = (response['until'] as int) - now;
    final granted = response['plus'] == true && remaining > 0;
    _plan = granted ? Plan.plus : Plan.free;
    subscribed = !demo && granted && response['subscription'] == true;
    // A free response from a login-only server must never enable checkout.
    final acceptsOrders = !billing || response['billing'] == true;
    verified = acceptsOrders && playAvailable && (rows.isEmpty || granted);
    _expiry?.cancel();
    if (granted) {
      _expiry = Timer(Duration(seconds: min(remaining, 86400)), () {
        _plan = Plan.free;
        verified = false;
        notifyListeners();
        unawaited(refresh());
      });
    }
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
    message = pending
        ? 'Pagamento pendente. Aguarde a confirmação da loja.'
        : !playAvailable && !granted
            ? 'Google Play indisponível. Abra a loja e tente restaurar as compras.'
            : !verified && !granted
                ? 'A loja não confirmou a compra para esta conta. Confira a conta Google.'
                : granted
                    ? 'Plus confirmado.'
                    : 'Conta conectada ao plano Grátis.';
    if (billing && !acceptsOrders) {
      prices = {};
      if (!granted)
        message =
            'Compras temporariamente indisponíveis. Tente novamente mais tarde.';
    } else if (billing && playAvailable && !granted && verified && !pending) {
      final catalog = (await _native<Map>('catalog'))!.cast<String, String>();
      prices = {
        for (final id in products)
          if (catalog[id]?.trim().isNotEmpty == true) id: catalog[id]!
      };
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
      message =
          'Não foi possível atualizar o plano. Confira a conta e a conexão.';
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
        if (status == 7) _rerun = true;
      }
    } catch (_) {
      verified = _waiting = false;
      message = 'Loja indisponível. Tente novamente.';
    } finally {
      _finish();
    }
  }

  void _finish() {
    busy = false;
    _refresh?.cancel();
    if (connected)
      _refresh =
          Timer(Duration(minutes: pending || !verified ? 5 : 360), refresh);
    notifyListeners();
    if (_rerun) {
      _rerun = false;
      unawaited(refresh());
    }
  }

  @override
  void dispose() {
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
