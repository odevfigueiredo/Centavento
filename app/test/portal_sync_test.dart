import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/nas_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _Portal implements NasStore {
  _Portal(this.manifest);
  NasManifest manifest;

  @override
  Future<NasManifest> fetchState() async => manifest;

  @override
  Future<int> putState(int baseRevision, NasRows rows) async {
    if (baseRevision != manifest.revision) throw const NasRevisionChanged();
    manifest = NasManifest(
        baseRevision + 1, parseNasRows(jsonDecode(jsonEncode(rows))));
    return manifest.revision;
  }

  @override
  Future<Uint8List> fetchBlob(String digest) =>
      throw UnsupportedError('no files');

  @override
  Future<void> putBlob(String digest, Uint8List bytes) =>
      throw UnsupportedError('no files');
}

void main() {
  test('portal records round-trip through two native Drift replicas', () async {
    final raw =
        jsonDecode(await File('../server/web_fixture.json').readAsString());
    final nas =
        _Portal(NasManifest(raw['revision'], parseNasRows(raw['rows'])));
    final a = FinanceDatabase(NativeDatabase.memory());
    final b = FinanceDatabase(NativeDatabase.memory());
    addTearDown(a.close);
    addTearDown(b.close);
    final desktop = NasSynchronizer(a, nas, replicaKey: 'test');
    final phone = NasSynchronizer(b, nas, replicaKey: 'test');
    await desktop.synchronize();
    await phone.synchronize();
    for (final db in [a, b]) {
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
      expect((await db.select(db.transactions).get()).length, 12);
      expect((await db.select(db.wallets).get()).length, 2);
      expect((await db.select(db.budgets).get()).single.amount, 750);
      expect((await db.select(db.objectives).get()).single.name, 'Férias');
      final transfers = await db
          .customSelect(
              'SELECT amount FROM transactions WHERE paired_transaction_fk IS NOT NULL')
          .get();
      expect(transfers.length, 2);
      expect(
          transfers.first.read<double>('amount') +
              transfers.last.read<double>('amount'),
          0);
    }
    await a.customStatement(
        "UPDATE transactions SET note = 'revisado' WHERE name = 'Internet'");
    await desktop.synchronize();
    await phone.synchronize();
    expect(
        (await b
                .customSelect(
                    "SELECT note FROM transactions WHERE name = 'Internet'")
                .getSingle())
            .read<String>('note'),
        'revisado');
    expect((await phone.synchronize()).uploaded, 0);
  });
}
