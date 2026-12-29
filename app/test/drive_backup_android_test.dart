import 'dart:convert';
import 'dart:io';

import 'package:budget/database/tables.dart' show FinanceDatabase;
import 'package:budget/lume/drive_backup.dart';
import 'package:budget/lume/finance_data.dart';
import 'package:budget/struct/databaseGlobal.dart' as globals;
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart' show appStateSettings;
import 'package:drift/native.dart';
import 'package:budget/lume/play_access.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const email = 'teste@example.com', token = 'test-token';
  late DriveBackups drive;
  late SharedPreferences preferences;
  late PlayAccess access;
  bool wrong = false;
  int driveStatus = 200;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    wrong = false;
    driveStatus = 200;
    access = PlayAccess(
        edition: true,
        endpoint: 'https://example.invalid/verify',
        client: MockClient((r) async {
          if (r.url.path == '/session')
            return http.Response(
                jsonEncode({
                  'account': '123',
                  'email': email,
                  'session': 'session',
                  'drive': true
                }),
                200);
          if (r.url.path == '/drive')
            return http.Response(
                jsonEncode({
                  'email': wrong ? 'outra@example.com' : email,
                  'access': token
                }),
                driveStatus);
          return http.Response('{}', 200);
        }));
    drive = DriveBackups(preferences, access: access);
    await access.redeem('code', 'verifier', drive: true);
  });
  tearDown(() => access.dispose());
  Future<void> connect() => http.runWithClient(
      () => drive.connect(),
      () => MockClient((r) async {
            expect(r.url.queryParameters['spaces'], 'appDataFolder');
            return http.Response('{"files":[]}', 200,
                headers: {'content-type': 'application/json'});
          }));
  Future<FinanceDataService> openForTest() async {
    final root = await Directory.systemTemp.createTemp('centavento-drive-');
    globals.sharedPreferences = preferences;
    appStateSettings = await getDefaultPreferences();
    final db = globals.database = FinanceDatabase(NativeDatabase.memory());
    addTearDown(() async {
      FinanceDataService.instance?.dispose();
      await db.close();
      await root.delete(recursive: true);
    });
    await FinanceDataService.initialize(db, preferences, root,
        driveBackups: drive);
    return FinanceDataService.instance!;
  }

  for (final cause in ['disconnect', 'expired']) {
    test('Android saves revoked Drive access after $cause', () async {
      const storage = MethodChannel('centavento/session');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Map? saved;
      messenger.setMockMethodCallHandler(storage, (call) async {
        if (call.method == 'write')
          saved = jsonDecode(call.arguments as String);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(storage, null));
      if (cause == 'disconnect') {
        await access.revokeDrive();
      } else {
        driveStatus = 503;
        await expectLater(access.driveToken(email), throwsStateError);
        expect(access.driveGranted, isTrue);
        driveStatus = 403;
        await expectLater(access.driveToken(email), throwsStateError);
      }
      expect(access.driveGranted, isFalse);
      expect(access.connected, isTrue);
      expect(saved?['drive'], isFalse);
      expect(saved?['account'], '123');
      expect(saved?['server'], access.endpoint);
      expect(saved?['session'], 'session');
    });
  }

  test('Drive reconnect binds the consent to the active account', () async {
    final attempts = <Map>[];
    final client = PlayAccess(
        edition: true,
        endpoint: 'https://unit.invalid/verify',
        client: MockClient((r) async {
          expect(r.url.path, '/session');
          attempts.add(jsonDecode(r.body) as Map);
          if (attempts.length == 2) return http.Response('{}', 403);
          return http.Response(
              jsonEncode({
                'account': 'primary',
                'email': email,
                'session': 'initial',
                'drive': false,
              }),
              200);
        }));
    addTearDown(client.dispose);
    await client.redeem('first', 'verifier');
    expect(attempts.first.containsKey('expectedAccount'), isFalse);
    await expectLater(
        client.redeem('second', 'verifier', drive: true), throwsStateError);
    expect(attempts.last['expectedAccount'], 'primary');
    expect(attempts.last['requireDrive'], isTrue);
    expect(client.connected, isTrue);
    expect(client.email, email);
    expect(client.driveGranted, isFalse);
  });

  test('connection is saved only after a successful Drive API check', () async {
    await http.runWithClient(
        () =>
            expectLater(drive.connect(), throwsA(isA<http.ClientException>())),
        () => MockClient((_) async => throw http.ClientException('offline')));
    expect(drive.account, isNull);
    await connect();
    expect(drive.account, email);
    expect(drive.ready, isTrue);
    expect(preferences.getKeys(), {'centavento.drive.account'});
    await drive.disconnect();
    expect(drive.ready, isFalse);
    expect(access.driveGranted, isFalse);
  });
  test('wrong account never receives a file', () async {
    await connect();
    wrong = true;
    await http.runWithClient(() => expectLater(drive.list(), throwsStateError),
        () => MockClient((_) async => fail('Drive request')));
  });
  test('mismatched remote size or checksum cannot count as a backup', () async {
    await connect();
    final data = await openForTest();
    await preferences.setString('userSettings', '{}');
    await http.runWithClient(
        () => expectLater(
            data.makeBackup(BackupDestination.drive), throwsFormatException),
        () => MockClient((request) async => request.method == 'POST'
            ? http.Response('', 200,
                headers: {'location': 'https://www.googleapis.com/upload/test'})
            : http.Response(
                '{"id":"id","size":"18","md5Checksum":"wrong"}', 200,
                headers: {'content-type': 'application/json'})));
    expect(data.lastBackup(BackupDestination.drive), isNull);
  });
  test('uploads a SQLite backup to the private folder', () async {
    await connect();
    final data = await openForTest();
    await preferences.setString('userSettings', '{}');
    const dest = BackupDestination.drive;
    expect(data.lastBackup(dest), isNull);
    final requests = <String>[];
    late String name;
    late int size;
    final backup = await http.runWithClient(
      () => data.makeBackup(dest),
      () => MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer $token');
        requests.add(request.method);
        if (request.method == 'POST') {
          expect(request.url.queryParameters['uploadType'], 'resumable');
          final metadata = jsonDecode(request.body);
          expect(metadata['parents'], ['appDataFolder']);
          name = metadata['name'] as String;
          expect(name, startsWith('centavento-'));
          expect(name, endsWith('.sqlite'));
          return http.Response('', 200,
              headers: {'location': 'https://www.googleapis.com/upload/test'});
        }
        size = request.bodyBytes.length;
        expect(latin1.decode(request.bodyBytes.take(16).toList()),
            'SQLite format 3\x00');
        return http.Response(
            jsonEncode({
              'id': 'test',
              'size': size.toString(),
              'md5Checksum': md5.convert(request.bodyBytes).toString()
            }),
            200,
            headers: {'content-type': 'application/json'});
      }),
    );
    expect(requests, ['POST', 'PUT']);
    expect(backup.name, name);
    expect(backup.size, size);
    expect(data.lastBackup(dest), backup.createdAt.toLocal());
  });

  test('a failed upload never records a successful backup', () async {
    final data = await openForTest();
    await preferences.setString('userSettings', '{}');
    await connect();
    const dest = BackupDestination.drive;
    await http.runWithClient(
      () => expectLater(
          data.makeBackup(dest), throwsA(isA<http.ClientException>())),
      () => MockClient((_) async => throw http.ClientException('offline')),
    );
    expect(data.lastBackup(dest), isNull);
    expect(data.busy, isFalse);
    expect(await data.root.list().length, 0);
  });
}
