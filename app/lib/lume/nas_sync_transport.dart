import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

typedef NasRow = Map<String, Object?>;
typedef NasRows = Map<String, Map<String, NasRow>>;

const nasMaxBlobBytes = 16 * 1024 * 1024;
const _maxStateBytes = 64 * 1024 * 1024;
const _maxBackupBytes = 1024 * 1024 * 1024;
const _connectTimeout = Duration(seconds: 10);
const _networkTimeout = Duration(seconds: 25);
const _uploadTimeout = Duration(minutes: 5);

class NasSyncError implements Exception {
  const NasSyncError(this.message);
  final String message;

  @override
  String toString() => message;
}

class NasRevisionChanged extends NasSyncError {
  const NasRevisionChanged()
      : super('O servidor recebeu alterações de outro dispositivo.');
}

class NasManifest {
  const NasManifest(this.revision, this.rows);
  final int revision;
  final NasRows rows;
}

class NasBackupInfo {
  const NasBackupInfo({
    required this.id,
    required this.name,
    required this.size,
    required this.createdAt,
  });

  final String id;
  final String name;
  final int size;
  final DateTime createdAt;
}

/// The certificate fingerprint is obtained from the NAS setup and verified on
/// connection, before any bearer credential is sent.
class NasConnection {
  NasConnection(Uri endpoint,
      {required this.token, required String fingerprint})
      : endpoint = _safeEndpoint(endpoint),
        fingerprint = _safeFingerprint(fingerprint) {
    if (!RegExp(r'^[A-Za-z0-9_.~-]{32,256}$').hasMatch(token)) {
      throw const NasSyncError('Informe um token válido gerado no servidor.');
    }
  }

  final Uri endpoint;
  final String token;
  final String fingerprint;

  String get replicaKey => '$endpoint#$fingerprint';

  static Uri _safeEndpoint(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.port < 1 ||
        uri.port > 65535 ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const NasSyncError(
          'Informe o endereço HTTPS do servidor, sem caminho.');
    }
    return uri.replace(path: '');
  }

  static String _safeFingerprint(String value) {
    final normalized = value.trim().toLowerCase().replaceAll(':', '');
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(normalized)) {
      throw const NasSyncError(
          'Informe a impressão digital SHA-256 do servidor.');
    }
    return normalized;
  }
}

abstract interface class NasStore {
  Future<NasManifest> fetchState();

  /// Writes a complete manifest if the server still has [baseRevision].
  Future<int> putState(int baseRevision, NasRows rows);

  Future<Uint8List> fetchBlob(String digest);
  Future<void> putBlob(String digest, Uint8List bytes);
}

class NasHttpStore implements NasStore {
  NasHttpStore(this.connection)
      : _client =
            HttpClient(context: SecurityContext(withTrustedRoots: false)) {
    _client.connectionTimeout = _connectTimeout;
    _client.findProxy = (_) => 'DIRECT';
    _client.badCertificateCallback = (certificate, host, port) {
      final now = DateTime.now();
      return host == connection.endpoint.host &&
          port == connection.endpoint.port &&
          !certificate.startValidity.isAfter(now) &&
          !certificate.endValidity.isBefore(now) &&
          sha256.convert(certificate.der).toString() == connection.fingerprint;
    };
    _client.autoUncompress = false;
  }

  final NasConnection connection;
  final HttpClient _client;

  void close() => _client.close(force: true);

  @override
  Future<NasManifest> fetchState() async {
    final response = await _request('GET', '/v1/state');
    await _expect(response, const {200});
    final payload = await _json(response);
    final revision = payload['revision'];
    if (revision is! int || revision < 0) {
      throw const NasSyncError('Revisão inválida na resposta do servidor.');
    }
    return NasManifest(revision, parseNasRows(payload['rows']));
  }

  Future<void> sendWebSuggestion(Map<String, Object?> item) async {
    final head = await fetchState();
    final response = await _request(
      'PUT',
      '/v1/web/operation',
      bytes: utf8.encode(jsonEncode({
        'id': 'smart-${item['source']}',
        'baseRevision': head.revision,
        'action': {...item, 'kind': 'suggest'},
      })),
      contentType: 'application/json',
    );
    await _expect(response, const {200}, allowConflict: true);
    await _json(response);
  }

  @override
  Future<int> putState(int baseRevision, NasRows rows) async {
    final body = utf8.encode(jsonEncode({
      'baseRevision': baseRevision,
      'rows': rows,
    }));
    if (body.length > _maxStateBytes) {
      throw const NasSyncError(
          'O histórico excede o tamanho limite do servidor.');
    }
    final response = await _request(
      'PUT',
      '/v1/state',
      bytes: body,
      contentType: 'application/json',
    );
    await _expect(response, const {200, 201}, allowConflict: true);
    final payload = await _json(response);
    final revision = payload['revision'];
    if (revision is! int || revision <= baseRevision) {
      throw const NasSyncError('Revisão inesperada após salvar no servidor.');
    }
    return revision;
  }

  @override
  Future<Uint8List> fetchBlob(String digest) async {
    _checkDigest(digest);
    final response = await _request('GET', '/v1/blobs/$digest');
    await _expect(response, const {200});
    final body = await _read(response, nasMaxBlobBytes);
    verifyNasBlob(digest, body);
    return body;
  }

  @override
  Future<void> putBlob(String digest, Uint8List bytes) async {
    verifyNasBlob(digest, bytes);
    final response = await _request(
      'PUT',
      '/v1/blobs/$digest',
      bytes: bytes,
      contentType: 'application/octet-stream',
    );
    await _expect(response, const {200, 201, 204});
    await _read(response, 1024);
  }

  Future<List<NasBackupInfo>> listBackups() async {
    final response = await _request('GET', '/v1/backups');
    await _expect(response, const {200});
    final payload = await _json(response);
    final backups = payload['backups'];
    if (backups is! List) {
      throw const NasSyncError('Lista de backups inválida no servidor.');
    }
    return backups.map(_backupInfo).toList(growable: false);
  }

  Future<NasBackupInfo> uploadBackup(
    String id,
    File file, {
    required String name,
  }) async {
    _checkBackupId(id);
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9 ._-]{0,119}$').hasMatch(name)) {
      throw const NasSyncError('Nome de backup inválido.');
    }
    final length = await file.length();
    if (length < 1 || length > _maxBackupBytes) {
      throw const NasSyncError(
          'Tamanho de backup incompatível com o servidor.');
    }
    final response = await _request(
      'PUT',
      '/v1/backups/$id',
      file: file,
      length: length,
      backupName: name,
      contentType: 'application/octet-stream',
    );
    await _expect(response, const {200, 201});
    return _backupInfo(await _json(response));
  }

  Future<void> downloadBackup(String id, File destination) async {
    _checkBackupId(id);
    if (await destination.exists()) {
      throw const NasSyncError('O arquivo de destino já existe.');
    }
    final staging = await destination.parent.createTemp('centavento-download-');
    final temporary = File.fromUri(
      staging.uri.resolve('backup.sqlite'),
    );
    try {
      final response = await _request('GET', '/v1/backups/$id');
      await _expect(response, const {200});
      await _checkLength(response, _maxBackupBytes);
      final handle = await temporary.open(mode: FileMode.write);
      var read = 0;
      try {
        await for (final chunk in response.timeout(_networkTimeout)) {
          read += chunk.length;
          if (read > _maxBackupBytes) {
            throw const NasSyncError('Backup do servidor acima do limite.');
          }
          await handle.writeFrom(chunk);
        }
        if (read == 0 ||
            (response.contentLength >= 0 && read != response.contentLength)) {
          throw const NasSyncError('O backup chegou incompleto.');
        }
        await handle.flush();
      } finally {
        await handle.close();
      }
      if (await destination.exists()) {
        throw const NasSyncError('O arquivo de destino já existe.');
      }
      await temporary.rename(destination.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
      await staging.delete();
    }
  }

  Future<void> deleteBackup(String id) async {
    _checkBackupId(id);
    final response = await _request('DELETE', '/v1/backups/$id');
    await _expect(response, const {200, 204});
    await _read(response, 1024);
  }

  Future<HttpClientResponse> _request(
    String method,
    String path, {
    List<int>? bytes,
    File? file,
    int? length,
    String? contentType,
    String? backupName,
  }) async {
    HttpClientRequest? request;
    try {
      request = await _client
          .openUrl(method, connection.endpoint.replace(path: path))
          .timeout(_connectTimeout);
      request.followRedirects = false;
      request.headers
          .set(HttpHeaders.authorizationHeader, 'Bearer ' + connection.token);
      if (contentType != null) {
        request.headers.set(HttpHeaders.contentTypeHeader, contentType);
      }
      if (backupName != null) {
        request.headers.set('X-Backup-Name', backupName);
      }
      if (bytes != null) {
        request.contentLength = bytes.length;
        request.add(bytes);
      } else if (file != null) {
        request.contentLength = length!;
        await request
            .addStream(file.openRead().timeout(_networkTimeout))
            .timeout(_uploadTimeout);
      }
      return await request.close().timeout(_networkTimeout);
    } on HandshakeException {
      throw const NasSyncError(
          'Confira a impressão SHA-256 e a validade do certificado do servidor.');
    } on SocketException {
      throw const NasSyncError(
          'Não foi possível alcançar o servidor pela rede local.');
    } catch (_) {
      request?.abort();
      rethrow;
    }
  }

  static Future<void> _expect(
    HttpClientResponse response,
    Set<int> allowed, {
    bool allowConflict = false,
  }) async {
    if (allowed.contains(response.statusCode)) return;
    if (allowConflict && response.statusCode == 409) {
      final body = await _read(response, 4096);
      Object? payload;
      try {
        payload = jsonDecode(utf8.decode(body));
      } on FormatException {
        // Report an unknown response without exposing its contents.
      }
      if (payload is Map<String, Object?>) {
        if (payload['error'] == 'revision_conflict') {
          throw const NasRevisionChanged();
        }
        if (payload['error'] == 'missing_blob') {
          throw const NasSyncError(
            'Um anexo está ausente ou danificado no servidor. '
            'Confira a cópia original antes de sincronizar novamente.',
          );
        }
      }
      throw const NasSyncError(
          'O servidor recusou a sincronização (HTTP 409).');
    }
    await response.listen(null).cancel();
    if (response.statusCode == 507) {
      throw const NasSyncError(
          'O servidor atingiu o limite de cópias ou de armazenamento.');
    }
    if (response.statusCode == 413) {
      throw const NasSyncError(
          'O envio excede o tamanho aceito pelo servidor.');
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const NasSyncError('O servidor recusou o token.');
    }
    throw NasSyncError(
        'O servidor retornou HTTP ' + response.statusCode.toString() + '.');
  }

  static Future<void> _checkLength(
      HttpClientResponse response, int limit) async {
    if (response.contentLength > limit) {
      await response.listen(null).cancel();
      throw const NasSyncError('Resposta do servidor acima do limite.');
    }
  }

  static Future<Uint8List> _read(HttpClientResponse response, int limit) async {
    await _checkLength(response, limit);
    final body = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(_networkTimeout)) {
      if (body.length + chunk.length > limit) {
        throw const NasSyncError('Resposta do servidor acima do limite.');
      }
      body.add(chunk);
    }
    if (response.contentLength >= 0 && body.length != response.contentLength) {
      throw const NasSyncError('A resposta do servidor chegou incompleta.');
    }
    return body.takeBytes();
  }

  static Future<Map<String, Object?>> _json(HttpClientResponse response) async {
    final body = await _read(response, _maxStateBytes);
    try {
      final json = jsonDecode(utf8.decode(body));
      if (json is Map<String, Object?>) return json;
    } on FormatException {
      // A server error body may include private records.
    }
    throw const NasSyncError('Resposta inválida do servidor.');
  }

  static void _checkBackupId(String id) {
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,79}$').hasMatch(id)) {
      throw const NasSyncError('Identificador de backup inválido.');
    }
  }

  static NasBackupInfo _backupInfo(Object? entry) {
    if (entry is Map<String, Object?>) {
      final id = entry['id'];
      final name = entry['name'];
      final size = entry['size'];
      final createdAt = entry['createdAt'];
      final created = createdAt is String
          ? DateTime.tryParse(createdAt)
          : createdAt is int && createdAt >= 0 && createdAt < 253402300800
              ? DateTime.fromMillisecondsSinceEpoch(createdAt * 1000,
                  isUtc: true)
              : null;
      if (id is String &&
          name is String &&
          size is int &&
          size > 0 &&
          size <= _maxBackupBytes &&
          created != null) {
        _checkBackupId(id);
        return NasBackupInfo(
            id: id, name: name, size: size, createdAt: created);
      }
    }
    throw const NasSyncError('Metadados de backup inválidos no servidor.');
  }
}

NasRows parseNasRows(Object? value) {
  if (value is Map<String, Object?>) {
    final result = <String, Map<String, NasRow>>{};
    for (final table in value.entries) {
      final records = table.value;
      if (records is! Map<String, Object?>) {
        throw const NasSyncError('Tabela inválida na sincronização.');
      }
      result[table.key] = {
        for (final record in records.entries)
          record.key: _parseRow(record.value),
      };
    }
    return result;
  }
  throw const NasSyncError('Estado inválido na sincronização.');
}

NasRow _parseRow(Object? value) {
  if (value is! Map<String, Object?> ||
      value.values.any(
        (field) =>
            field != null &&
            field is! String &&
            !(field is num && field.isFinite),
      )) {
    throw const NasSyncError('Registro inválido na sincronização.');
  }
  return value;
}

void _checkDigest(String digest) {
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
    throw const NasSyncError('Identificador de anexo inválido.');
  }
}

void verifyNasBlob(String digest, Uint8List bytes) {
  _checkDigest(digest);
  if (bytes.length > nasMaxBlobBytes ||
      sha256.convert(bytes).toString() != digest) {
    throw const NasSyncError(
        'O anexo não passou na verificação de integridade.');
  }
}
