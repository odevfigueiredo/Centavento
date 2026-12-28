import 'dart:io';

import 'package:flutter/services.dart';

import 'data_storage.dart';

const _channel = MethodChannel('centavento/backup_export');

Future<bool> saveAndroidBackup(File source, String name) async {
  final size = await source.length();
  if (size < 100 || size > maxBackupBytes) {
    throw const FormatException('O arquivo de backup tem um tamanho inválido.');
  }
  try {
    return await _channel.invokeMethod<bool>('saveBackup', {
          'sourcePath': source.path,
          'fileName': name,
          'size': size,
        }) ??
        false;
  } on PlatformException catch (error) {
    throw StateError(switch (error.code) {
      'busy' => 'Já há um backup sendo exportado.',
      'unavailable' => 'O seletor de arquivos do Android está indisponível.',
      _ =>
        'Não foi possível salvar a cópia. Confira o destino e o espaço disponível.',
    });
  }
}
