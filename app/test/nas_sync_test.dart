import 'dart:convert';
import 'dart:typed_data';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/attachment_store.dart';
import 'package:budget/lume/investment_book.dart';
import 'package:budget/lume/investments_page.dart' show InvestmentStore;
import 'package:budget/lume/nas_sync.dart';
import 'package:budget/lume/portable_preferences.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryNas implements NasStore {
  NasManifest state = const NasManifest(0, {});
  final blobs = <String, Uint8List>{};
  Future<void> Function()? beforeFetch;
  Future<void> Function()? beforePut;
  Future<void> Function()? duringBlobRead;
  bool loseResponse = false;

  @override
  Future<NasManifest> fetchState() async {
    final hook = beforeFetch;
    beforeFetch = null;
    await hook?.call();
    return state;
  }

  @override
  Future<int> putState(int baseRevision, NasRows rows) async {
    final hook = beforePut;
    beforePut = null;
    await hook?.call();
    if (baseRevision != state.revision) throw const NasRevisionChanged();
    state = NasManifest(
        baseRevision + 1, parseNasRows(jsonDecode(jsonEncode(rows))));
    if (loseResponse) {
      loseResponse = false;
      throw const NasSyncError('Conexão interrompida.');
    }
    return state.revision;
  }

  @override
  Future<Uint8List> fetchBlob(String digest) async {
    final hook = duringBlobRead;
    duringBlobRead = null;
    await hook?.call();
    return blobs[digest]!;
  }

  @override
  Future<void> putBlob(String digest, Uint8List bytes) async {
    blobs[digest] = bytes;
  }
}

void main() {
  late FinanceDatabase desktop;
  late FinanceDatabase phone;
  late _MemoryNas nas;
  NasSynchronizer desktopSync() =>
      NasSynchronizer(desktop, nas, replicaKey: 'nas-replica');
  NasSynchronizer phoneSync() =>
      NasSynchronizer(phone, nas, replicaKey: 'nas-replica');

  setUp(() {
    desktop = FinanceDatabase(NativeDatabase.memory());
    phone = FinanceDatabase(NativeDatabase.memory());
    nas = _MemoryNas();
  });

  tearDown(() async {
    await desktop.close();
    await phone.close();
  });

  test('unites first histories and propagates independent edits and deletions',
      () async {
    await _category(desktop, 'work', 'Trabalho');
    await desktopSync().synchronize();
    await _category(phone, 'home', 'Casa');
    await phoneSync().synchronize();
    expect(await _categories(phone), {'work': 'Trabalho', 'home': 'Casa'});

    await desktopSync().synchronize();
    await _category(desktop, 'work', 'Serviços');
    await phone.customStatement(
      'DELETE FROM categories WHERE category_pk = ?',
      ['home'],
    );
    await phoneSync().synchronize();

    final result = await desktopSync().synchronize();
    expect(result.uploaded, 1);
    expect(result.downloaded, 1);
    expect(await _categories(desktop), {'work': 'Serviços'});
    await phoneSync().synchronize();
    expect(await _categories(phone), {'work': 'Serviços'});
    expect((await phoneSync().synchronize()).uploaded, 0);
  });

  test('CAS retry preserves an overlapping sync and new independent writes',
      () async {
    await _category(desktop, 'desktop', 'Computador');
    await _category(phone, 'phone', 'Celular');
    nas.beforePut = () async {
      await phoneSync().synchronize();
    };
    final result = await desktopSync().synchronize();
    expect(result.revision, 2);
    expect(await _categories(desktop), {
      'desktop': 'Computador',
      'phone': 'Celular',
    });
    await phoneSync().synchronize();
    expect(await _categories(phone), await _categories(desktop));
  });

  test('combines independent edits to the same category on both clients',
      () async {
    await _category(desktop, 'same-category', 'Original');
    await desktopSync().synchronize();
    await phoneSync().synchronize();
    await desktop.customStatement(
      'UPDATE categories SET name = ?, date_time_modified = ? WHERE category_pk = ?',
      ['Atualizada no desktop', 1800000000, 'same-category'],
    );
    await phone.customStatement(
      'UPDATE categories SET colour = ?, date_time_modified = ? WHERE category_pk = ?',
      ['0xff5522a0', 1800000001, 'same-category'],
    );
    await phoneSync().synchronize();
    await desktopSync().synchronize();
    await phoneSync().synchronize();
    for (final device in [desktop, phone]) {
      final row = (await device.select(device.categories).get()).single;
      expect(row.name, 'Atualizada no desktop');
      expect(row.colour, '0xff5522a0');
    }
  });

  test('checks the compared versions again before resolving a conflict',
      () async {
    await _category(desktop, 'shared', 'Compartilhada');
    await desktopSync().synchronize();
    await phoneSync().synchronize();
    await _category(desktop, 'shared', 'Computador');
    await _category(phone, 'shared', 'Celular');
    await _category(phone, 'only-phone', 'Viagem');
    await phoneSync().synchronize();

    final conflict = await _conflict(desktopSync().synchronize());
    expect(conflict.conflicts.single.id, 'shared');
    expect(await _categories(desktop), {'shared': 'Computador'});
    await _category(phone, 'shared', 'Telefone');
    await phoneSync().synchronize();
    final changed = await _conflict(desktopSync().synchronize(
      conflictChoice: NasConflictChoice.keepLocal,
      reviewedConflicts: conflict.conflicts,
    ));
    expect(changed.conflicts.single.remote?['name'], 'Telefone');

    await desktopSync().synchronize(
      conflictChoice: NasConflictChoice.useServer,
      reviewedConflicts: changed.conflicts,
    );
    expect(await _categories(desktop), {
      'shared': 'Telefone',
      'only-phone': 'Viagem',
    });
  });

  test(
      'accepts conflicts after a competing revision and uploads independent changes',
      () async {
    await _category(desktop, 'shared', 'Original');
    await _category(desktop, 'changed-later', 'Original secundário');
    await _category(desktop, 'removed', 'Registro original');
    await desktopSync().synchronize();
    await phoneSync().synchronize();
    await _category(desktop, 'shared', 'Computador');
    await _category(desktop, 'changed-later', 'Mudança local');
    await _category(desktop, 'removed', 'Mantido localmente');
    await _category(desktop, 'only-desktop', 'Trabalho');
    await _category(phone, 'shared', 'Celular');
    await _category(phone, 'only-phone', 'Viagem');
    await phoneSync().synchronize();

    final pending = await _conflict(desktopSync().synchronize());
    expect(pending.conflicts.single.id, 'shared');
    expect((await _categories(desktop))['shared'], 'Computador');
    nas.beforePut = () async {
      await _category(phone, 'changed-later', 'Mudança no servidor');
      await phone.customStatement(
          'DELETE FROM categories WHERE category_pk = ?', ['removed']);
      await phoneSync().synchronize();
    };

    final synced = await desktopSync().synchronize(acceptServerConflicts: true);
    expect(synced.automaticallyResolved, 3);
    expect(synced.uploaded, 1);
    await phoneSync().synchronize();
    const expected = {
      'shared': 'Celular',
      'changed-later': 'Mudança no servidor',
      'only-desktop': 'Trabalho',
      'only-phone': 'Viagem',
    };
    expect(await _categories(desktop), expected);
    expect(await _categories(phone), expected);
  });

  test('confirms the revision before resolving download-only conflicts',
      () async {
    await _category(desktop, 'shared', 'Original');
    await desktopSync().synchronize();
    await phoneSync().synchronize();
    await _category(desktop, 'shared', 'Computador');
    await _category(phone, 'shared', 'Celular');
    await phoneSync().synchronize();
    final firstRevision = nas.state.revision;

    nas.beforeFetch = () async {
      nas.beforeFetch = () async {
        await _category(phone, 'shared', 'Celular mais recente');
        await phoneSync().synchronize();
      };
    };

    final synced = await desktopSync().synchronize(acceptServerConflicts: true);
    expect(synced.revision, firstRevision + 1);
    expect(synced.uploaded, 0);
    expect(synced.automaticallyResolved, 1);
    expect(await _categories(desktop), {'shared': 'Celular mais recente'});
    expect(nas.state.revision, synced.revision);
  });

  test('validates attachment bytes and rechecks changes during the transfer',
      () async {
    await _category(desktop, 'receipts', 'Recibos');
    await desktop.into(desktop.wallets).insert(WalletsCompanion.insert(
          walletPk: const Value('0'),
          name: 'Carteira',
          order: 0,
        ));
    await desktop.into(desktop.transactions).insert(
          TransactionsCompanion.insert(
            transactionPk: const Value('purchase'),
            name: 'Mercado',
            amount: -15,
            note: '',
            categoryFk: 'receipts',
          ),
        );
    final receipt = AttachmentFile.fromBytes(
      'recibo.pdf',
      Uint8List.fromList([1, 2, 3, 4]),
    );
    await AttachmentStore(desktop).apply(
      'purchase',
      added: [receipt],
      removed: const [],
    );
    await desktopSync().synchronize();
    final record = nas.state.rows['centavento_attachments']!.values.single;
    expect(record.containsKey('content'), isFalse);

    nas.blobs[receipt.info.sha256] = Uint8List.fromList([4, 3, 2, 1]);
    await expectLater(phoneSync().synchronize(), throwsA(isA<NasSyncError>()));
    expect(await _categories(phone), isEmpty);
    expect(await AttachmentStore(phone).list('purchase'), isEmpty);

    nas.blobs[receipt.info.sha256] = receipt.content;
    nas.duringBlobRead = () => _category(phone, 'during-fetch', 'Lazer');
    await phoneSync().synchronize();
    expect(await _categories(phone),
        {'receipts': 'Recibos', 'during-fetch': 'Lazer'});
    final attachment = (await AttachmentStore(phone).list('purchase')).single;
    expect(await AttachmentStore(phone).read('purchase', attachment),
        receipt.content);

    await desktop.customStatement(
        'DELETE FROM transactions WHERE transaction_pk = ?', ['purchase']);
    await desktopSync().synchronize();
    await phoneSync().synchronize();
    expect(await AttachmentStore(phone).list('purchase'), isEmpty);
    expect(nas.state.rows['centavento_attachments'], isNull);
  });

  test('recovers after a write response is lost and rejects server rollback',
      () async {
    await _category(desktop, 'wallet', 'Despesas');
    nas.loseResponse = true;
    await expectLater(
        desktopSync().synchronize(), throwsA(isA<NasSyncError>()));
    expect(nas.state.revision, 1);

    final result = await desktopSync().synchronize();
    expect(result.revision, 1);
    expect(result.uploaded, 0);

    nas.state = const NasManifest(0, {});
    await expectLater(
        desktopSync().synchronize(), throwsA(isA<NasSyncError>()));
    expect(await _categories(desktop), {'wallet': 'Despesas'});
  });

  test('portable preferences keep credentials and device-only keys local',
      () async {
    for (final db in [desktop, phone]) {
      await db.customStatement('''
        CREATE TABLE IF NOT EXISTS centavento_portable_preferences (
          pref_key TEXT PRIMARY KEY NOT NULL, value_json TEXT NOT NULL
        )
      ''');
    }
    await desktop.customStatement('''
      INSERT INTO centavento_portable_preferences (pref_key, value_json)
      VALUES ('theme', '"onyx"'), ('nasToken', '"secret"')
    ''');
    await desktop.into(desktop.appSettings).insert(AppSettingsCompanion.insert(
          settingsJSON: '{"private":"secret"}',
        ));
    await NasSynchronizer(desktop, nas,
        replicaKey: 'nas-replica',
        portablePreferenceKeys: {'theme'}).synchronize();
    expect(nas.state.rows.containsKey('app_settings'), isFalse);
    expect(nas.state.rows['centavento_portable_preferences']!.keys, ['theme']);

    await NasSynchronizer(phone, nas,
        replicaKey: 'nas-replica',
        portablePreferenceKeys: {'theme'}).synchronize();
    final fields = await phone
        .customSelect(
          'SELECT * FROM centavento_portable_preferences',
        )
        .get();
    expect(fields.single.read<String>('value_json'), '"onyx"');
    expect(await phone.select(phone.appSettings).get(), isEmpty);
  });

  test('investment positions merge independently in both directions', () async {
    for (final db in [desktop, phone]) {
      await db.customStatement('''
        CREATE TABLE centavento_portable_preferences (
          pref_key TEXT PRIMARY KEY NOT NULL, value_json TEXT NOT NULL
        )
      ''');
    }
    const local = InvestmentPosition(
      id: '00000000-0000-4000-8000-000000000001',
      name: 'Renda fixa local',
      kind: InvestmentKind.fixedIncome,
      currency: 'BRL',
      decimals: 2,
      investedMinor: 100000,
      valueMinor: 115000,
      institution: '',
    );
    const remote = InvestmentPosition(
      id: '00000000-0000-4000-8000-000000000002',
      name: 'Aplicação no telefone',
      kind: InvestmentKind.savings,
      currency: 'USD',
      decimals: 2,
      investedMinor: 55000,
      valueMinor: 55000,
      institution: '',
    );
    NasSynchronizer sync(FinanceDatabase db) => NasSynchronizer(db, nas,
        replicaKey: 'nas-replica', portablePreferenceKeys: {'theme'});
    final desktopBook = InvestmentStore(desktop);
    final phoneBook = InvestmentStore(phone);
    await desktopBook.save(local);
    await phoneBook.save(remote);
    await sync(desktop).synchronize();
    await sync(phone).synchronize();
    final result = await sync(desktop).synchronize();
    expect(result.downloaded, 1);
    for (final book in [desktopBook, phoneBook]) {
      expect((await book.watch().first).map((p) => p.id),
          unorderedEquals([local.id, remote.id]));
    }
    await desktopBook.delete(local);
    await sync(desktop).synchronize();
    await sync(phone).synchronize();
    expect((await phoneBook.watch().first).map((p) => p.id), [remote.id]);
  });

  test('Windows and Android layout and chart edits sync independently',
      () async {
    const windows = {
      'lumeHomeWindows': {'showMonthlyFlow': false},
      'lumeChartOptionsWide': {
        'line': {'title': 'Saldo no computador', 'days': 90},
      },
    };
    const android = {
      'lumeHomeAndroid': {'showTransactionsList': false},
      'lumeChartOptionsCompact': {
        'line': {'title': 'Saldo no celular', 'days': 30},
      },
    };
    for (final db in [desktop, phone]) {
      await db.customStatement('''
        CREATE TABLE centavento_portable_preferences (
          pref_key TEXT PRIMARY KEY NOT NULL, value_json TEXT NOT NULL
        )
      ''');
    }
    NasSynchronizer sync(FinanceDatabase db) => NasSynchronizer(db, nas,
        replicaKey: 'nas-replica',
        portablePreferenceKeys: portablePreferenceKeys);
    await PortablePreferences(desktop).writeChanges(windows);
    await PortablePreferences(phone).writeChanges(android);
    await sync(desktop).synchronize();
    await sync(phone).synchronize(acceptServerConflicts: true);
    await sync(desktop).synchronize();

    for (final db in [desktop, phone]) {
      final preferences = await db
          .customSelect(
              'SELECT pref_key, value_json FROM centavento_portable_preferences')
          .get();
      expect({
        for (final row in preferences)
          row.read<String>('pref_key'):
              jsonDecode(row.read<String>('value_json')),
      }, {
        ...windows,
        ...android
      });
    }
  });
}

Future<NasSyncConflict> _conflict(Future<NasSyncResult> sync) async {
  try {
    await sync;
  } on NasSyncConflict catch (error) {
    return error;
  }
  throw StateError('Expected a sync conflict');
}

Future<void> _category(FinanceDatabase db, String id, String name) async {
  await db
      .into(db.categories)
      .insertOnConflictUpdate(CategoriesCompanion.insert(
        categoryPk: Value(id),
        name: name,
        order: 0,
      ));
}

Future<Map<String, String>> _categories(FinanceDatabase db) async => {
      for (final category in await db.select(db.categories).get())
        category.categoryPk: category.name,
    };
