import 'package:budget/lume/play_access.dart' show PlayAccess, playAccess;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:budget/lume/data_storage.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const _driveScope = drive.DriveApi.driveAppdataScope;
const _clientKey = 'centavento.drive.desktopClient';
const _refreshKey = 'centavento.drive.refreshToken';
const _driveAccount = 'centavento.drive.account';
final _tokenEndpoint = Uri.https('oauth2.googleapis.com', '/token');

typedef DriveBackup = ({String id, String name, int size, DateTime createdAt});

class DriveBackups {
  DriveBackups(this._preferences, {PlayAccess? access})
      : _access = access ?? playAccess;
  final PlayAccess _access;
  final SharedPreferences _preferences;

  bool get usesAccount => usesAndroidSignIn || _access.configured;
  final bool usesAndroidSignIn =
      defaultTargetPlatform == TargetPlatform.android;
  bool get ready =>
      account != null &&
      (!usesAccount || (_access.driveGranted && _access.email == account));
  String? get account => _preferences.getString(_driveAccount);

  Future<void> connect({String? desktopClientJson}) async {
    if (usesAccount) {
      final address = _access.email;
      if (address == null || !_access.driveGranted)
        throw StateError('Conecte uma conta e autorize o Google Drive.');
      final bearer = await _access.driveToken(address);
      final client = _DriveHttpClient(bearer);
      try {
        await drive.DriveApi(client)
            .files
            .list(spaces: 'appDataFolder', pageSize: 1, $fields: 'files(id)');
      } finally {
        client.close();
      }
      if (!await _preferences.setString(_driveAccount, address))
        throw StateError('Não foi possível vincular o Drive.');
      return;
    }
    if (!Platform.isWindows && !Platform.isLinux) {
      throw UnsupportedError(
          'Conexão com o Drive indisponível nesta plataforma.');
    }
    final config = _DesktopClient.parse(desktopClientJson);
    final tokens = await _authorize(config);
    final refresh = tokens['refresh_token'];
    if (refresh is! String || refresh.isEmpty) {
      throw StateError(
          'O Google não concedeu autorização para backups automáticos.');
    }
    await _preferences.setString(_clientKey, desktopClientJson!);
    await _preferences.setString(_refreshKey, refresh);
    await _preferences.setString(_driveAccount, 'Conta Google conectada');
  }

  Future<void> disconnect() async {
    if (usesAccount && _access.driveGranted && _access.email == account) {
      await _access.revokeDrive();
    }
    await _preferences.remove(_clientKey);
    await _preferences.remove(_refreshKey);
    await _preferences.remove(_driveAccount);
  }

  Future<T> _withApi<T>(Future<T> Function(drive.DriveApi) action) async {
    if (account == null) throw StateError('Conecte uma conta Google primeiro.');
    String token;
    if (usesAccount) {
      token = await _access.driveToken(account!);
    } else {
      final config = _DesktopClient.parse(_preferences.getString(_clientKey));
      final refreshed = await _exchange({
        'grant_type': 'refresh_token',
        'refresh_token': _preferences.getString(_refreshKey) ?? '',
        'client_id': config.id,
        'client_secret': config.secret,
      });
      token = refreshed['access_token'] as String? ?? '';
    }
    if (token.isEmpty) {
      throw StateError('Reconecte a conta Google para acessar seus backups.');
    }
    final client = _DriveHttpClient(token);
    try {
      return await action(drive.DriveApi(client))
          .timeout(const Duration(minutes: 12));
    } finally {
      client.close();
    }
  }

  Future<void> upload(String name, File file) => _withApi((api) async {
        final size = await file.length();
        if (size < 100 || size > maxBackupBytes)
          throw const FormatException('Tamanho do backup inválido.');
        final uploaded = await api.files.create(
          drive.File()
            ..name = name
            ..parents = ['appDataFolder'],
          uploadMedia: drive.Media(file.openRead(), size,
              contentType: 'application/vnd.sqlite3'),
          uploadOptions: drive.ResumableUploadOptions(),
          $fields: 'id,size,md5Checksum',
        );
        if (uploaded.id == null ||
            uploaded.id!.isEmpty ||
            int.tryParse(uploaded.size ?? '') != size ||
            uploaded.md5Checksum == null ||
            uploaded.md5Checksum!.toLowerCase() !=
                (await md5.bind(file.openRead()).first).toString()) {
          throw const FormatException(
              'O Drive não confirmou a cópia completa. Mantenha o backup anterior e tente de novo.');
        }
      });

  Future<List<DriveBackup>> list() => _withApi((api) async {
        final items = <DriveBackup>[];
        String? token;
        do {
          final page = await api.files.list(
            spaces: 'appDataFolder',
            q: "trashed = false and name contains 'centavento-'",
            orderBy: 'createdTime desc',
            pageToken: token,
            pageSize: 100,
            $fields: 'nextPageToken,files(id,name,size,createdTime)',
          );
          for (final file in page.files ?? <drive.File>[]) {
            final size = int.tryParse(file.size ?? '') ?? 0;
            if (file.id != null &&
                file.name?.startsWith('centavento-') == true &&
                file.name?.endsWith('.sqlite') == true &&
                file.createdTime != null &&
                size > 0 &&
                size <= maxBackupBytes) {
              items.add((
                id: file.id!,
                name: file.name!,
                size: size,
                createdAt: file.createdTime!,
              ));
            }
          }
          token = page.nextPageToken;
        } while (token != null);
        return items;
      });

  Future<void> delete(String id) => _withApi((api) => api.files.delete(id));

  Future<void> prune(String prefix, int keep) async {
    try {
      final copies = (await list())
          .where((backup) => backup.name.startsWith(prefix))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final old = copies.skip(keep);
      if (old.isEmpty) return;
      await _withApi((api) async {
        for (final copy in old) {
          await api.files.delete(copy.id);
        }
      });
    } on Exception {
      // Try again after the next successful upload.
    } on StateError {
      // Authorization may have expired after the successful upload.
    }
  }

  Future<void> download(String id, int size, File file) =>
      _withApi((api) async {
        final media = await api.files.get(id,
            downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
        final handle = await file.open(mode: FileMode.writeOnly);
        try {
          var count = 0;
          await for (final part
              in media.stream.timeout(const Duration(seconds: 45))) {
            count += part.length;
            if (count > size || count > maxBackupBytes) {
              throw const FormatException(
                  'O arquivo do Drive excede o tamanho esperado.');
            }
            await handle.writeFrom(part);
          }
          if (count != size || count == 0) {
            throw const FormatException('O backup do Drive chegou incompleto.');
          }
          await handle.flush();
        } finally {
          await handle.close();
        }
      });

  Future<Map<String, dynamic>> _authorize(_DesktopClient client) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirect = 'http://127.0.0.1:' + server.port.toString() + '/oauth';
    final verifier = _randomValue();
    final state = _randomValue();
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final callback = Completer<String?>();
    final requests = server.listen((request) async {
      if (request.uri.path != '/oauth' ||
          request.uri.queryParameters['state'] != state ||
          request.method != 'GET' ||
          callback.isCompleted) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      final code = request.uri.queryParameters['code'];
      request.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      request.response.headers.set('Referrer-Policy', 'no-referrer');
      request.response.headers.contentType = ContentType.text;
      request.response.write(code == null
          ? 'Conexão cancelada. Você pode voltar ao Centavento.'
          : 'Autorização recebida. Você pode fechar esta página e voltar ao Centavento.');
      await request.response.close();
      if (!callback.isCompleted) callback.complete(code);
    });
    try {
      final launched = await launchUrl(
          Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
            'client_id': client.id,
            'redirect_uri': redirect,
            'response_type': 'code',
            'scope': _driveScope,
            'state': state,
            'code_challenge': challenge,
            'code_challenge_method': 'S256',
            'access_type': 'offline',
            'prompt': 'consent',
          }),
          mode: LaunchMode.externalApplication);
      if (!launched) throw StateError('Não foi possível abrir o navegador.');
      final code = await callback.future.timeout(const Duration(minutes: 4));
      if (code == null) throw StateError('A autorização foi cancelada.');
      return await _exchange({
        'grant_type': 'authorization_code',
        'code': code,
        'client_id': client.id,
        'client_secret': client.secret,
        'redirect_uri': redirect,
        'code_verifier': verifier,
      });
    } finally {
      await requests.cancel();
      await server.close(force: true);
    }
  }
}

class _DriveHttpClient extends http.BaseClient {
  _DriveHttpClient(this.token);
  final String token;
  final _client = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.url.scheme != 'https' ||
        !const {'www.googleapis.com', 'content.googleapis.com'}
            .contains(request.url.host)) {
      throw StateError('O endereço retornado pelo Drive é inválido.');
    }
    request.followRedirects = false;
    request.headers['Authorization'] = 'Bearer ' + token;
    return _client.send(request).timeout(const Duration(seconds: 90));
  }

  @override
  void close() => _client.close();
}

class _DesktopClient {
  const _DesktopClient(this.id, this.secret);
  final String id;
  final String secret;

  static _DesktopClient parse(String? source) {
    const message =
        'Selecione o JSON OAuth de um cliente Google para app de computador.';
    if (source == null || source.length > 16384)
      throw const FormatException(message);
    final dynamic decoded = jsonDecode(source);
    if (decoded is! Map || decoded['installed'] is! Map) {
      throw const FormatException(message);
    }
    final installed = decoded['installed'] as Map;
    final id = installed['client_id'];
    final secret = installed['client_secret'];
    if (id is! String ||
        !id.endsWith('.apps.googleusercontent.com') ||
        secret is! String ||
        secret.isEmpty) {
      throw const FormatException(message);
    }
    return _DesktopClient(id, secret);
  }
}

String _randomValue() {
  final random = Random.secure();
  return base64Url
      .encode(List.generate(32, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}

Future<Map<String, dynamic>> _exchange(Map<String, String> body) async {
  final client = http.Client();
  try {
    final response = await client
        .post(_tokenEndpoint, body: body)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw StateError(
          'O Google recusou a autorização. Confira a conta e a configuração OAuth.');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  } finally {
    client.close();
  }
}
