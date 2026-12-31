import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/nas_sync.dart';
import 'package:budget/lume/smart_sync/controller.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const bank = 'com.nu.production';
const purchase = r'Compra aprovada no débito de R$ 89,90 em Uber';
const smart = SmartOptions(
    enabled: true,
    packages: {bank},
    bindings: [SmartBinding(packageName: bank, walletId: 'w')]);
const auto = SmartOptions(
    enabled: true,
    packages: {bank},
    mode: SmartMode.intelligent,
    bindings: [SmartBinding(packageName: bank, walletId: 'w')]);

class _Android {
  final queue = <Map<String, dynamic>>[];
  String? vault;
  bool granted = true, connected = true, failWrite = false, loseAck = false;
  int own = 0;
  bool failConfigure = false;
  Map config = smart.native;
  final now = DateTime.now().subtract(const Duration(minutes: 5));
  void add(String id, String text,
      {String pkg = bank, String? key, int offset = 0}) {
    queue.add({
      'package': pkg,
      'id': id,
      'key': key ?? id,
      'postedAt': now.add(Duration(seconds: offset)).millisecondsSinceEpoch,
      'title': '',
      'text': text
    });
  }

  Future<dynamic> handle(MethodCall call) async {
    final args = call.arguments as Map?;
    switch (call.method) {
      case 'status':
        return {
          ...config,
          'connected': connected,
          'granted': granted,
          'pending': queue.length,
          'canNotify': true
        };
      case 'readVault':
        return vault;
      case 'writeVault':
        if (failWrite) {
          failWrite = false;
          return false;
        }
        vault = args!['json'];
        return true;
      case 'configure':
        if (failConfigure) throw PlatformException(code: 'store_unavailable');
        config = args!;
        return config;
      case 'drain':
        return granted ? queue.take(50).toList() : [];
      case 'ack':
        if (loseAck) {
          loseAck = false;
          return false;
        }
        queue.removeWhere((item) => args!['ids'].contains(item['id']));
        return true;
      case 'notifyPosted':
        own++;
        return true;
      case 'clear':
        queue.clear();
        return true;
      default:
        throw MissingPluginException();
    }
  }
}

class _OfflineStore implements NasStore {
  NasManifest state = const NasManifest(0, {});
  @override
  Future<NasManifest> fetchState() async => state;
  @override
  Future<int> putState(int revision, NasRows rows) async {
    if (revision != state.revision) throw const NasRevisionChanged();
    state =
        NasManifest(revision + 1, parseNasRows(jsonDecode(jsonEncode(rows))));
    return state.revision;
  }

  @override
  Future<Uint8List> fetchBlob(String digest) => throw StateError('no blobs');
  @override
  Future<void> putBlob(String digest, Uint8List bytes) =>
      throw StateError('no blobs');
}

Future<void> seed(FinanceDatabase db) async {
  await db.into(db.wallets).insert(WalletsCompanion.insert(
      walletPk: const Value('w'),
      name: 'Conta teste',
      currency: const Value('BRL'),
      order: 0));
  for (final name in ['Transporte', 'Mercado', 'Ajustes']) {
    await db.into(db.categories).insert(CategoriesCompanion.insert(
        categoryPk: Value(name), name: name, order: 0));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late FinanceDatabase db;
  late _Android native;
  late SmartSyncController c;
  Future<List<Transaction>> rows() => db.select(db.transactions).get();
  setUp(() async {
    db = FinanceDatabase(NativeDatabase.memory());
    await seed(db);
    native = _Android();
    messenger.setMockMethodCallHandler(smartSyncChannel, native.handle);
    c = SmartSyncController(db);
    await c.save(smart);
    expect(c.error, isNull);
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(smartSyncChannel, null);
    await db.close();
  });

  test('diagnóstico não movimenta saldo e limites inválidos não são salvos',
      () async {
    expect(c.simulate().event.cents, 1250);
    expect(c.items, isEmpty);
    expect((await rows()), isEmpty);
    for (final value in [
      smart.copyWith(autoThreshold: 101),
      smart.copyWith(quickThreshold: 95),
      smart.copyWith(reviewThreshold: 76),
      smart.copyWith(retentionDays: 0),
      smart.copyWith(windowMinutes: 0)
    ]) {
      await c.save(value);
      expect(c.error, isNotNull);
    }
    expect(c.options.mode, SmartMode.assisted);
  });

  test('subcategoria tem tipo próprio e não altera o histórico', () async {
    await db.into(db.categories).insert(CategoriesCompanion.insert(
        categoryPk: const Value('ride'),
        name: 'Viagem',
        mainCategoryPk: const Value('Transporte'),
        order: 1));
    await (db.update(db.categories)
          ..where((row) => row.categoryPk.equals('Transporte')))
        .write(const CategoriesCompanion(income: Value(true)));
    native.add('expense', purchase);
    await c.refresh();
    expect(c.categories['ride'], 'Viagem');
    expect(c.incomeCategories, contains('Transporte'));
    expect(c.incomeCategories, isNot(contains('ride')));
    await c.confirm('expense', categoryId: 'ride');
    expect(c.error, isNull);
    final recorded = (await rows()).single;
    expect(recorded.categoryFk, 'Transporte');
    expect(recorded.subCategoryFk, 'ride');
    expect(recorded.income, isFalse);
    expect(recorded.amount, -89.90);
    await (db.update(db.categories)
          ..where((row) => row.categoryPk.equals('ride')))
        .write(const CategoriesCompanion(income: Value(true)));
    native.add('other', r'Compra aprovada no débito de R$ 12,00 em Uber');
    await c.refresh();
    await c.confirm('other', categoryId: 'ride');
    expect(c.error, isNotNull);
    expect((await rows()).single, recorded);
  });

  test('fila offline, processo fechado, permissão revogada e reconexão',
      () async {
    native.add('one', purchase);
    native.add('two', purchase, pkg: 'com.intruso');
    native.add('three', purchase, pkg: 'br.com.jonatha.lume');
    native.add(
        'otp', r'Código de segurança 123456 para compra no débito R$ 89,90');
    native.granted = false;
    native.connected = false;
    c = SmartSyncController(db);
    await c.resume();
    expect(native.queue, hasLength(4));
    expect(c.items, isEmpty);
    native.granted = native.connected = true;
    await c.resume();
    expect(c.error, isNull);
    expect(c.items.single.event.cents, 8990);
    expect(c.items.single.decision.categoryId, 'Transporte');
    expect(c.status.discarded, 3);
    expect(native.vault, isNot(contains(purchase)));
    expect(native.vault, isNot(contains('123456')));
    expect(await rows(), isEmpty);
    await c.confirm('one', categoryId: 'Ajustes', remember: true);
    expect(c.error, isNull);
    expect((await rows()).single.amount, -89.90);
    c = SmartSyncController(db);
    await c.refresh();
    expect(c.items.single.state, SmartState.confirmed);
    expect(c.options.rules.single.categoryId, 'Ajustes');
    native.add('later', r'Compra aprovada no débito de R$ 10,00 em Uber');
    await c.refresh();
    expect(c.items.first.decision.categoryId, 'Ajustes');
  });

  test('falhas depois do commit e antes do ack não duplicam o débito',
      () async {
    await c.save(auto);
    native.add('event', purchase);
    native.failWrite = true;
    await c.refresh();
    expect(c.error, isNotNull);
    expect(await rows(), hasLength(1));
    expect(native.queue, hasLength(1));
    c = SmartSyncController(db);
    native.loseAck = true;
    await c.resume();
    expect(c.error, isNotNull);
    c = SmartSyncController(db);
    await Future.wait([c.refresh(), c.refresh()]);
    expect(c.error, isNull);
    expect(native.queue, isEmpty);
    expect(await rows(), hasLength(1));
    expect(c.status.duplicates, greaterThanOrEqualTo(1));
  });

  test('duas compras legítimas de mesmo valor exigem revisão, sem descarte',
      () async {
    await c.save(auto);
    native.add('x', purchase);
    native.add('y', r'Compra aprovada no débito de R$ 89,90 em Mercado Central',
        offset: 40);
    await c.refresh();
    expect(c.error, isNull);
    expect(await rows(), hasLength(1));
    expect(c.items.first.conflict, isTrue);
    await c.confirm('y', categoryId: 'Mercado');
    expect(c.error, isNull);
    expect(await rows(), hasLength(2));
  });

  test(
      'aviso que atualiza uma autorização exige conferência e não gera duas despesas',
      () async {
    await c.save(auto);
    native.add('p', purchase.replaceFirst('aprovada', 'pendente'), key: 'one');
    native.add('q', purchase, key: 'one', offset: 3);
    await c.refresh();
    expect(await rows(), isEmpty);
    expect(c.items.last.state, SmartState.ignored);
    await c.confirm('q');
    expect(c.error, isNull);
    expect(await rows(), hasLength(1));
  });

  test('permite conciliar lançamento manual, sem criar outro', () async {
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
        transactionPk: const Value('manual'),
        name: 'Uber Centro',
        amount: -89.90,
        note: 'Preservar',
        dateCreated: Value(native.now),
        categoryFk: 'Transporte',
        paid: const Value(true),
        walletFk: const Value('w')));
    await c.save(auto);
    native.add('entry', purchase);
    await c.refresh();
    expect(c.items.single.decision.auto, isFalse);
    expect((await c.matches('entry')).single.id, 'manual');
    await c.link('entry', 'manual');
    await c.undo('entry');
    expect(c.error, isNotNull);
    expect((await rows()).single.note, 'Preservar');
    await c.clearHistory();
    expect(c.items, isEmpty);
    expect(await rows(), hasLength(1));
    expect(native.vault, isNot(contains('manual')));
  });

  test(
      'não baixa fatura, transferência, autorização, compra cancelada ou recusada',
      () async {
    await c.save(auto);
    final texts = [
      r'Pagamento de fatura realizado R$ 10,00',
      r'Pix enviado entre minhas contas R$ 20,00',
      r'Compra no débito recusada R$ 40,00 em Uber',
      r'Compra no débito cancelada R$ 50,00 em Uber',
      r'Compra no débito pendente R$ 60,00 em Uber',
      r'Estorno confirmado R$ 30,00 em Uber'
    ];
    for (var i = 0; i < texts.length; i++) {
      native.add('item$i', texts[i]);
    }
    await c.refresh();
    expect(c.items, hasLength(texts.length));
    for (final i in c.items) {
      await c.confirm(i.id, categoryId: 'Transporte');
      expect(c.error, isNotNull);
    }
    expect(await rows(), isEmpty);
  });

  test('parcelamento exige vencimento e divide os centavos de uma única série',
      () async {
    native.add('plan',
        r'Compra aprovada no crédito em 3x de valor total R$ 10,01 em Uber');
    await c.refresh();
    final e = c.items.single.event;
    expect(e.operation, SmartOperation.installment);
    await c.confirm('plan', categoryId: 'Transporte');
    expect(c.error, isNotNull);
    final due = DateTime(native.now.year + 1, 1, 31);
    await c.confirm('plan',
        categoryId: 'Transporte',
        firstDue: due,
        event: e.copyWith(cents: 1001));
    expect(c.error, isNull);
    final data = await rows();
    expect(data, hasLength(3));
    expect(data.fold<int>(0, (v, t) => v + (t.amount * 100).round()), -1001);
    expect(
        data.every(
            (row) => !row.paid && row.type == TransactionSpecialType.upcoming),
        isTrue);
    await c.confirm('plan', firstDue: due);
    expect(await rows(), hasLength(3));
  });

  test('crédito alerta para compra manual cadastrada no vencimento', () async {
    final due = DateTime(native.now.year, native.now.month + 1, 10);
    native.add('first', r'Compra aprovada no crédito de R$ 5,00 em Uber');
    await c.refresh();
    expect(c.items.single.event.operation, SmartOperation.credit);
    await c.confirm('first', firstDue: due, categoryId: 'Transporte');
    expect(c.error, isNull);
    native.add('second',
        r'Compra aprovada no crédito de R$ 5,00 em Aplicativo de Viagem');
    await c.refresh();
    expect(c.items.first.conflict, isFalse);
    await c.confirm('second', firstDue: due, categoryId: 'Transporte');
    expect(c.error, contains('lançamento semelhante'));
    expect(c.items.first.conflict, isTrue);
    expect(await rows(), hasLength(1));
  });

  test('lote falha por inteiro antes de duplicar uma compra', () async {
    native.add('a', purchase);
    native.add('b', purchase, offset: 5);
    await c.refresh();
    await c.confirmMany(['a', 'b']);
    expect(c.error, isNotNull);
    expect(await rows(), isEmpty);
    await c.ignore('b', duplicate: true);
    await c.confirmMany(['a']);
    expect(c.error, isNull);
    expect(await rows(), hasLength(1));
  });

  test('modo personalizado respeita origem e tipo e só notifica uma vez',
      () async {
    final custom = auto.copyWith(
        mode: SmartMode.custom,
        notifyPosted: true,
        autoPackages: {bank},
        allowed: {SmartOperation.pixReceived});
    await c.save(custom);
    native.add('out', purchase);
    await c.refresh();
    expect(await rows(), isEmpty);
    await c.save(custom.copyWith(allowed: {SmartOperation.debit}));
    native.add('in', purchase.replaceFirst('89,90', '29,75'));
    await c.refresh();
    expect(await rows(), hasLength(1));
    expect(native.own, 1);
    await c.resume(restored: true);
    expect(c.options.enabled, isFalse);
    expect(c.options.mode, SmartMode.assisted);
    expect(await rows(), hasLength(1));
  });

  test(
      'cancelamento com referência inequívoca desfaz só a compra automática intacta',
      () async {
    await c.save(auto);
    const text = '$purchase. ID da transação: DEMO12345';
    native.add('a', text);
    await c.refresh();
    expect(await rows(), hasLength(1));
    native.add('b', text.replaceFirst('aprovada', 'cancelada'), offset: 10);
    await c.refresh();
    expect(c.error, isNull);
    expect(await rows(), isEmpty);
    expect(c.items.last.state, SmartState.undone);
    native.add('c', text, offset: 20);
    await c.refresh();
    expect(await rows(), isEmpty);
  });

  test(
      'registros sincronizam como transações, edições e conflitos continuam protegidos',
      () async {
    final other = FinanceDatabase(NativeDatabase.memory());
    addTearDown(other.close);
    final server = _OfflineStore();
    final a = NasSynchronizer(db, server, replicaKey: 'test');
    final b = NasSynchronizer(other, server, replicaKey: 'test');
    await c.save(auto);
    native.add('id', '$purchase. ID da transação: DEMO456789');
    await c.refresh();
    expect(c.error, isNull);
    final posted = (await rows()).single;
    await a.synchronize();
    await b.synchronize();
    final wire = jsonEncode(server.state.rows);
    expect(wire, isNot(contains(bank)));
    expect(wire, isNot(contains('DEMO456789')));
    expect(wire, isNot(contains('Compra aprovada')));
    expect((await other.select(other.transactions).get()).single.transactionPk,
        posted.transactionPk);
    await (other.update(other.transactions))
        .write(const TransactionsCompanion(note: Value('Mudou no computador')));
    await b.synchronize();
    await a.synchronize();
    await c.undo('id');
    expect(c.error, isNotNull);
    expect((await rows()).single.note, 'Mudou no computador');
    await (other.update(other.transactions))
        .write(const TransactionsCompanion(note: Value('No computador')));
    await db
        .update(db.transactions)
        .write(const TransactionsCompanion(note: Value('No celular')));
    await a.synchronize();
    await expectLater(b.synchronize(), throwsA(isA<NasSyncConflict>()));
  });

  test('desfazer automático propaga exclusão e impede replay', () async {
    final other = FinanceDatabase(NativeDatabase.memory());
    addTearDown(other.close);
    final server = _OfflineStore();
    final a = NasSynchronizer(db, server, replicaKey: 'test');
    final b = NasSynchronizer(other, server, replicaKey: 'test');
    await c.save(auto);
    native.add('entry', purchase);
    await c.refresh();
    await a.synchronize();
    await b.synchronize();
    await c.undo('entry');
    expect(c.error, isNull);
    await a.synchronize();
    await b.synchronize();
    expect(await other.select(other.transactions).get(), isEmpty);
    await c.clearHistory();
    native.add('entry', purchase);
    await c.refresh();
    expect(await rows(), isEmpty);
  });

  test('a notificação cancelada invalida a confirmação pendente', () async {
    const text = '$purchase. ID da compra: QA12345678';
    native.add('antes', text);
    native.add('depois', text.replaceFirst('aprovada', 'cancelada'), offset: 1);
    await c.refresh();
    expect(c.items.last.state, SmartState.ignored);
    await c.confirm('antes');
    expect(c.error, isNotNull);
    expect(await rows(), isEmpty);
  });

  test('sem referência entre dispositivos, só registra após revisão', () async {
    c = SmartSyncController(db, serverConfigured: () => true);
    await c.save(auto);
    native.add('a', purchase);
    await c.refresh();
    expect(c.items.single.decision.auto, isFalse);
    expect(c.items.single.decision.reason, contains('sincronizados'));
    expect(await rows(), isEmpty);
    await c.confirm('a');
    expect(c.error, isNull);
    expect(await rows(), hasLength(1));
  });

  test('ativação preserva banco existente e simula as escolhas sem gravar',
      () async {
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
        transactionPk: const Value('antiga'),
        name: 'Antes da ativação',
        amount: -2.15,
        note: 'Preservar',
        dateCreated: Value(native.now),
        categoryFk: 'Transporte',
        paid: const Value(true),
        walletFk: const Value('w')));
    final previous = (await rows()).single;
    final version = (await db.customSelect('PRAGMA user_version').getSingle())
        .data
        .values
        .first;
    final preview = c.simulate(smart);
    expect(preview.decision.walletId, 'w');
    expect(preview.decision.categoryId, 'Mercado');
    expect(preview.decision.auto, isFalse);
    native.add('a', purchase);
    await c.resume();
    expect(c.error, isNull);
    expect((await rows()).single, previous);
    expect(
        (await db.customSelect('PRAGMA user_version').getSingle())
            .data
            .values
            .first,
        version);
  });

  test('restauração interrompida impede gravação até invalidar os vínculos',
      () async {
    await c.save(auto);
    native.failConfigure = true;
    native.add('antigo', purchase);
    await c.resume(restored: true);
    expect(c.error, isNotNull);
    c.pending();
    await c.refresh();
    expect(c.error, isNotNull);
    expect(await rows(), isEmpty);
    native.failConfigure = false;
    await c.resume();
    expect(c.error, isNull);
    expect(c.options.enabled, isFalse);
    expect(c.options.bindings, isEmpty);
    expect(await rows(), isEmpty);
  });
}
