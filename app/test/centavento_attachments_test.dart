import 'dart:io';
import 'dart:typed_data';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/attachment_store.dart';
import 'package:budget/struct/uploadAttachment.dart';
import 'package:budget/widgets/transactionAttachments.dart';
import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _transactionId = 'transaction-with-receipts';
const _oldNote = 'Comprovante anterior: https://example.com/arquivo ';

Future<int> _saveTransaction(
  FinanceDatabase db, {
  String id = _transactionId,
  String name = 'Feira',
}) =>
    db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            transactionPk: Value(id),
            name: name,
            amount: -20,
            categoryFk: '0',
            note: _oldNote,
          ),
          mode: InsertMode.insertOrReplace,
        );

AttachmentFile _file(String name) =>
    AttachmentFile.fromBytes(name, Uint8List.fromList([0, 77, 255, 10]));

void main() {
  test('Portable file names and the per-file size limit', () {
    expect(_file(r'../pasta\COM1.pdf').info.fileName, '_COM1.pdf');
    expect(safeAttachmentName(' recibo?.pdf '), 'recibo_.pdf');
    expect(safeAttachmentName('a\u202Etxt.pdf'), 'atxt.pdf');
    expect(safeAttachmentName('..'), 'anexo');
    expect(safeAttachmentName('${'x' * 100}.pdf').length, 60);
    expect(
      () => AttachmentFile.fromBytes(
        'large.pdf',
        Uint8List(attachmentFileSizeLimit + 1),
      ),
      throwsArgumentError,
    );
  });

  test('Attachments survive the standard SQLite backup and Legacy REPLACE',
      () async {
    final directory = await Directory.systemTemp.createTemp('attachment-test');
    addTearDown(() => directory.delete(recursive: true));
    final db = FinanceDatabase(NativeDatabase.memory());
    final store = AttachmentStore(db);
    final file = _file('nota.txt');
    final second = _file('orçamento.pdf');
    final backup = File('${directory.path}/backup.sqlite');
    try {
      await db.transaction(() async {
        await _saveTransaction(db);
        await store.apply(_transactionId, added: [file, second], removed: []);
      });
      await _saveTransaction(db, name: 'Feira da semana');
      await db.customStatement('VACUUM INTO ?', [backup.path]);
    } finally {
      await db.close();
    }
    final restored = FinanceDatabase(NativeDatabase(backup));
    addTearDown(restored.close);
    final restoredStore = AttachmentStore(restored);
    final files = await restoredStore.list(_transactionId);
    expect(files.map((entry) => entry.fileName),
        unorderedEquals(['nota.txt', 'orçamento.pdf']));
    for (final entry in files) {
      expect(await restoredStore.read(_transactionId, entry), file.content);
    }
    final launch = await restored.getTransactionFromPk(_transactionId);
    expect(launch.name, 'Feira da semana');
    expect(launch.note, _oldNote);
    await restored.customStatement(
      'DELETE FROM transactions WHERE transaction_pk = ?',
      [_transactionId],
    );
    expect(await restoredStore.list(_transactionId), isEmpty);
  });

  test('Existing databases acquire attachment storage on first open', () async {
    final directory =
        await Directory.systemTemp.createTemp('attachment-legacy');
    addTearDown(() => directory.delete(recursive: true));
    final savedFile = File('${directory.path}/previous.sqlite');
    final legacy = FinanceDatabase(NativeDatabase(savedFile));
    try {
      await _saveTransaction(legacy);
      await legacy.customStatement('DROP TABLE centavento_attachments');
    } finally {
      await legacy.close();
    }
    final updated = FinanceDatabase(NativeDatabase(savedFile));
    addTearDown(updated.close);
    final store = AttachmentStore(updated);
    final added = _file('comprovante.pdf');
    await store.apply(_transactionId, added: [added], removed: []);
    expect((await store.list(_transactionId)).single.id, added.info.id);
    expect((await updated.getTransactionFromPk(_transactionId)).note, _oldNote);
  });

  test('Unsaved edits, failed saves and corrupt bytes are handled safely',
      () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = AttachmentStore(db);
    final file = _file('documento.pdf');
    final draft = TransactionAttachmentDraft(store, _transactionId);
    addTearDown(draft.dispose);

    await draft.pick((_) async => AttachmentSelection([file]));
    expect(draft.changed, isTrue);
    expect(await store.list(_transactionId), isEmpty);
    expect(draft.startSaving(), isTrue);
    await expectLater(
      db.transaction(() async {
        await _saveTransaction(db);
        await draft.persist(_transactionId);
        throw StateError('simulate a failed save');
      }),
      throwsStateError,
    );
    draft.finishSaving(committed: false);
    expect(draft.changed, isTrue);
    expect(await db.select(db.transactions).get(), isEmpty);
    expect(await store.list(_transactionId), isEmpty);
    await expectLater(
      store.apply('missing-transaction', added: [file], removed: []),
      throwsA(isA<Exception>()),
    );

    expect(draft.startSaving(), isTrue);
    await db.transaction(() async {
      await _saveTransaction(db);
      await draft.persist(_transactionId);
    });
    draft.finishSaving(committed: true);
    expect((await draft.saved).single.id, file.info.id);
    expect(draft.changed, isFalse);
    draft.remove(file.info.id);
    expect((await store.list(_transactionId)).single.id, file.info.id);

    await db.customStatement(
      'UPDATE centavento_attachments SET content = ? WHERE attachment_id = ?',
      [
        Uint8List.fromList([4, 3, 2, 1]),
        file.info.id
      ],
    );
    await expectLater(store.read(_transactionId, file.info), throwsStateError);
    expect(draft.startSaving(), isTrue);
    await db.transaction(() => draft.persist(_transactionId));
    draft.finishSaving(committed: true);
    expect(await draft.saved, isEmpty);
  });
}
