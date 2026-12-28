import 'dart:typed_data';

import 'package:budget/database/tables.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:uuid/uuid.dart';

const int attachmentFileSizeLimit = 16 * 1024 * 1024;

class AttachmentFile {
  factory AttachmentFile.fromBytes(String fileName, Uint8List bytes) {
    if (bytes.length > attachmentFileSizeLimit) {
      throw ArgumentError('Attachment exceeds the 16 MiB limit');
    }
    final content = Uint8List.fromList(bytes).asUnmodifiableView();
    return AttachmentFile._(
      StoredAttachment(
        id: const Uuid().v4(),
        fileName: safeAttachmentName(fileName),
        sha256: sha256.convert(content).toString(),
        size: content.length,
      ),
      content,
    );
  }

  AttachmentFile._(this.info, this.content);

  final StoredAttachment info;
  final Uint8List content;
}

class StoredAttachment {
  const StoredAttachment({
    required this.id,
    required this.fileName,
    required this.sha256,
    required this.size,
  });

  final String id;
  final String fileName;
  final String sha256;
  final int size;
}

String safeAttachmentName(String fileName) {
  var name = fileName.replaceAll('\\', '/').split('/').last;
  name = name
      .replaceAll(RegExp(r'[\x00-\x1f\x7f<>:"/\\|?*]'), '_')
      .replaceAll(RegExp(r'[\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]'), '')
      .trim()
      .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  if (name.isEmpty) return 'anexo';
  if (RegExp(r'^(CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³]) *(\.|$)',
          caseSensitive: false)
      .hasMatch(name)) {
    name = '_$name';
  }
  // A 60-scalar name fits the 255-byte component limit even in UTF-8.
  if (name.runes.length <= 60) return name;
  final extension = RegExp(r'\.[A-Za-z0-9]{1,12}$').stringMatch(name) ?? '';
  return String.fromCharCodes(name.runes.take(60 - extension.length)) +
      extension;
}

class AttachmentStore {
  const AttachmentStore(this.database);

  final FinanceDatabase database;

  Future<List<StoredAttachment>> list(String transactionId) async {
    final rows = await database.customSelect('''
      SELECT attachment_id, file_name, sha256, length(content) AS size
      FROM centavento_attachments
      WHERE transaction_id = ?
      ORDER BY created_at, attachment_id
      ''', variables: [Variable.withString(transactionId)]).get();
    return rows
        .map((row) => StoredAttachment(
              id: row.read<String>('attachment_id'),
              fileName: row.read<String>('file_name'),
              sha256: row.read<String>('sha256'),
              size: row.read<int>('size'),
            ))
        .toList(growable: false);
  }

  Future<Uint8List> read(String transactionId, StoredAttachment info) async {
    final row = await database.customSelect('''
      SELECT content FROM centavento_attachments
      WHERE transaction_id = ? AND attachment_id = ?
      ''', variables: [
      Variable.withString(transactionId),
      Variable.withString(info.id),
    ]).getSingleOrNull();
    if (row == null) throw StateError('Attachment no longer exists');
    final content = row.read<Uint8List>('content');
    if (content.length != info.size ||
        content.length > attachmentFileSizeLimit ||
        sha256.convert(content).toString() != info.sha256) {
      throw StateError('Attachment integrity check failed');
    }
    return content;
  }

  /// Call within the same database transaction as the parent write.
  Future<void> apply(
    String transactionId, {
    required Iterable<AttachmentFile> added,
    required Iterable<String> removed,
  }) async {
    for (final id in removed) {
      await database.customStatement(
        'DELETE FROM centavento_attachments WHERE transaction_id = ? AND attachment_id = ?',
        [transactionId, id],
      );
    }
    for (final file in added) {
      await database.customStatement('''
        INSERT INTO centavento_attachments
          (attachment_id, transaction_id, file_name, sha256, content, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
        ''', [
        file.info.id,
        transactionId,
        file.info.fileName,
        file.info.sha256,
        file.content,
        DateTime.now().millisecondsSinceEpoch,
      ]);
    }
  }
}
