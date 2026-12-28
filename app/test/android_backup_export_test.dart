import 'dart:io';

import 'package:budget/lume/android_backup_export.dart';
import 'package:budget/lume/data_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _SizedBackup implements File {
  _SizedBackup(this.size);

  final int size;

  @override
  final String path = '/app/lume/backups/centavento-teste.sqlite';

  @override
  Future<int> length() async => size;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const channel = MethodChannel('centavento/backup_export');
  const name = 'centavento-teste.sqlite';

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('exports the path and bounded size through the native channel',
      () async {
    final source = _SizedBackup(maxBackupBytes);
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'saveBackup');
      expect(call.arguments, {
        'sourcePath': source.path,
        'fileName': name,
        'size': maxBackupBytes,
      });
      return true;
    });

    expect(await saveAndroidBackup(source, name), isTrue);
  });

  test('returns false when the destination picker is cancelled', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    expect(await saveAndroidBackup(_SizedBackup(120 * 1024), name), isFalse);
  });

  test('rejects invalid sizes before opening the native picker', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      fail('An invalid backup must not open the destination picker.');
    });
    for (final size in [99, maxBackupBytes + 1]) {
      await expectLater(
        saveAndroidBackup(_SizedBackup(size), name),
        throwsFormatException,
      );
    }
  });

  test('reports destination write failures', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'write');
    });
    await expectLater(
      saveAndroidBackup(_SizedBackup(120 * 1024), name),
      throwsA(isA<StateError>().having(
        (error) => error.message,
        'message',
        contains('Confira o destino e o espaço disponível'),
      )),
    );
  });
}
