import 'dart:io';
import 'dart:typed_data';

import 'package:budget/lume/attachment_store.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

const int attachmentDraftSizeLimit = 32 * 1024 * 1024;

class AttachmentSelection {
  const AttachmentSelection(this.files, {this.skipped = 0});

  final List<AttachmentFile> files;
  final int skipped;
}

Future<AttachmentSelection> pickTransactionFiles(int capacity) async {
  final selection = await FilePicker.platform.pickFiles(
    allowCompression: false,
    allowMultiple: true,
    withData: kIsWeb,
    lockParentWindow: true,
  );
  if (selection == null) return const AttachmentSelection([]);
  final files = <AttachmentFile>[];
  var skipped = 0;
  for (final entry in selection.files) {
    final limit =
        capacity < attachmentFileSizeLimit ? capacity : attachmentFileSizeLimit;
    if (entry.size > limit) {
      skipped++;
      continue;
    }
    try {
      final Uint8List? bytes;
      if (kIsWeb) {
        bytes = entry.bytes;
      } else {
        final path = entry.path;
        bytes =
            path == null ? null : await _readUpTo(File(path).openRead(), limit);
      }
      if (bytes == null || bytes.length > limit) {
        skipped++;
        continue;
      }
      files.add(AttachmentFile.fromBytes(entry.name, bytes));
      capacity -= bytes.length;
    } on FileSystemException {
      skipped++;
    }
  }
  return AttachmentSelection(files, skipped: skipped);
}

Future<AttachmentSelection> takeTransactionPhoto(int capacity) async {
  final photo = await ImagePicker().pickImage(source: ImageSource.camera);
  if (photo == null) return const AttachmentSelection([]);
  final limit =
      capacity < attachmentFileSizeLimit ? capacity : attachmentFileSizeLimit;
  if (await photo.length() > limit) {
    return const AttachmentSelection([], skipped: 1);
  }
  final bytes = await _readUpTo(photo.openRead(), limit);
  return bytes == null
      ? const AttachmentSelection([], skipped: 1)
      : AttachmentSelection([AttachmentFile.fromBytes(photo.name, bytes)]);
}

Future<Uint8List?> _readUpTo(Stream<List<int>> stream, int limit) async {
  final contents = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (contents.length + chunk.length > limit) return null;
    contents.add(chunk);
  }
  return contents.takeBytes();
}

Future<bool> saveTransactionFile({
  required String fileName,
  required Uint8List content,
  required String dialogTitle,
}) async {
  final mobile = Platform.isAndroid || Platform.isIOS;
  final destination = await FilePicker.platform.saveFile(
    fileName: safeAttachmentName(fileName),
    bytes: mobile ? content : null,
    dialogTitle: dialogTitle,
    lockParentWindow: true,
  );
  if (destination == null) return false;
  if (!mobile) await File(destination).writeAsBytes(content, flush: true);
  return true;
}
