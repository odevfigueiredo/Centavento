import 'package:budget/lume/play_access.dart';
import 'dart:async';
import 'dart:convert';

import 'package:budget/database/tables.dart'
    show FinanceDatabase, TransactionCategory;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'engine.dart';
import 'ledger.dart';
import 'models.dart';

export 'engine.dart';
export 'models.dart';

const smartSyncChannel = MethodChannel('centavento/smart_sync');

/// Serializes callbacks, user edits and resume events. Nothing in this vault
/// belongs to the portable settings, backup or server synchronization.
class SmartSyncController extends ChangeNotifier {
  SmartSyncController(FinanceDatabase database,
      {this.channel = smartSyncChannel, this.serverConfigured})
      : _ledger = SmartLedger(database);

  final MethodChannel channel;
  final bool Function()? serverConfigured;
  final SmartLedger _ledger;
  FinanceDatabase get database => _ledger.db;
  SmartOptions options = const SmartOptions();
  SmartMode get effectiveMode =>
      playAccess.plan.automatic ? options.mode : SmartMode.assisted;
  SmartService status = const SmartService();
  List<SmartItem> items = [];
  Map<String, String> wallets = {}, currencies = {}, categories = {}, apps = {};
  Map<String, TransactionCategory> categoryDetails = {};
  Set<String> incomeCategories = {};

  String? categoryLabel(String? id) {
    final name = categories[id];
    final parent = categories[categoryDetails[id]?.mainCategoryPk];
    return parent == null || name == null ? name : '$parent › $name';
  }

  bool busy = false;
  String? error;
  int _discarded = 0, _duplicates = 0;
  bool _read = false, _indexed = false, _scheduled = false;
  bool _restorePending = false;
  Future<void> _tail = Future.value();

  Future<void> _run(Future<void> Function() action, {VoidCallback? onStart}) {
    return _tail = _tail.then((_) async {
      onStart?.call();
      busy = true;
      error = null;
      notifyListeners();
      try {
        if (_restorePending) await _finishRestore();
        await action();
      } on FormatException catch (e) {
        // Never expose native payloads, failing JSON or SQL parameters.
        error = e.source == null &&
                e.message.length < 180 &&
                e.message.startsWith(RegExp('[A-ZÁÉÍÓÚ]'))
            ? e.message
            : 'Não foi possível interpretar os dados locais. Tente novamente.';
      } catch (_) {
        error =
            'Não foi possível concluir a operação. Confira a autorização e o armazenamento do Android.';
      } finally {
        busy = false;
        notifyListeners();
      }
    });
  }

  Future<void> _readVault() async {
    if (_read) return;
    final data = await channel.invokeMethod<String>('readVault');
    if (data != null) {
      final map = jsonDecode(data) as Map<String, dynamic>;
      if (map['version'] != 1) throw StateError('version');
      options = SmartOptions.fromJson(map['options']);
      items = [for (final entry in map['items']) SmartItem.fromJson(entry)];
      _duplicates = map['duplicates'] ?? 0;
      _discarded = map['discarded'] ?? 0;
    }
    _read = true;
    if (_expire()) await _persist();
  }

  bool _expire() {
    final cutoff =
        DateTime.now().subtract(Duration(days: options.retentionDays));
    final before = items.length;
    items.removeWhere((i) => (i.receivedAt ?? i.event.at).isBefore(cutoff));
    if (items.length > 1000) {
      final pending =
          items.where((i) => i.state == SmartState.pending).toList();
      final done = items
          .where((i) => i.state != SmartState.pending)
          .take((1000 - pending.length).clamp(0, 1000));
      items = [...pending, ...done]..sort((a, b) =>
          (b.receivedAt ?? b.event.at).compareTo(a.receivedAt ?? a.event.at));
    }
    return before != items.length;
  }

  Future<void> _persist() async {
    _expire();
    try {
      final value = jsonEncode({
        'version': 1,
        'options': options.toJson(),
        'items': items.map((i) => i.toJson()).toList(),
        'discarded': _discarded,
        'duplicates': _duplicates
      });
      if (await channel.invokeMethod<bool>('writeVault', {'json': value}) !=
          true) throw StateError('vault');
    } catch (_) {
      _read = false;
      rethrow;
    }
  }

  Future<void> _catalog() async {
    final db = _ledger.db;
    final accounts = await db.select(db.wallets).get();
    wallets = {for (final w in accounts) w.walletPk: w.name};
    currencies = {
      for (final w in accounts) w.walletPk: (w.currency ?? '').toUpperCase()
    };
    final cats = await db.select(db.categories).get();
    cats.sort((a, b) => a.order.compareTo(b.order));
    final parents = {
      for (final c in cats)
        if (c.categoryPk != '0' && c.mainCategoryPk == null) c.categoryPk: c
    };
    categoryDetails = {
      for (final c in cats)
        if (parents.containsKey(c.categoryPk) ||
            (c.categoryPk != '0' && parents.containsKey(c.mainCategoryPk)))
          c.categoryPk: c
    };
    categories = categoryDetails.map((id, c) => MapEntry(id, c.name));
    incomeCategories = {
      for (final c in cats)
        if (c.income) c.categoryPk
    };
    // A changed default can invalidate an old suggestion. Re-evaluate
    // pending suggestions only, without posting them or changing history.
    items = [
      for (final item in items)
        if (item.state == SmartState.pending &&
            item.decision.categoryId != null &&
            (!categories.containsKey(item.decision.categoryId) ||
                incomeCategories.contains(item.decision.categoryId) !=
                    item.event.income))
          item.copyWith(
              decision: _classify(item.event, conflict: item.conflict))
        else
          item
    ];
  }

  Future<Map> _status() async {
    final raw = await channel.invokeMapMethod<String, dynamic>('status') ?? {};
    status = SmartService.fromMap(raw,
        discarded: _discarded, duplicates: _duplicates);
    if (raw['unavailable'] == true) throw StateError('unavailable');
    return raw;
  }

  Future<void> loadApps() => _run(() async {
        final list = await channel.invokeListMethod('apps') ?? [];
        apps = {
          for (final app in list)
            if (app['package'] != 'br.com.jonatha.lume' &&
                app['package'] != 'br.com.figueiredomotion.centavento')
              app['package'] as String: app['name'] as String
        };
      });
  Future<void> openSettings() => _run(() async {
        if (await channel.invokeMethod<bool>('openSettings') != true) {
          throw const FormatException(
              'Abra o acesso às notificações nas configurações do Android.');
        }
      });
  Future<void> requestNotifications() => _run(() async {
        await channel.invokeMethod<bool>('requestNotifications');
        await _status();
      });

  Future<void> save(SmartOptions value) => _run(() async {
        await _readVault();
        value.validate();
        final previous = options;
        final plan = playAccess.plan;
        if (value.rules.length > previous.rules.length &&
            plan.rules != null &&
            value.rules.length > plan.rules!) {
          throw const FormatException('Limite de regras do plano atingido.');
        }
        if (!plan.automatic &&
            value.mode != SmartMode.assisted &&
            value.mode != previous.mode) {
          throw const FormatException(
              'Os modos automáticos fazem parte do Plus.');
        }
        final current = await _status();
        if (value.enabled && current['granted'] != true) {
          throw const FormatException(
              'Autorize o acesso às notificações no Android.');
        }
        final next = value.copyWith(
            autoPackages: value.autoPackages.intersection(value.packages),
            bindings: value.bindings
                .where((b) => value.packages.contains(b.packageName))
                .toList());
        final response = await channel.invokeMapMethod<String, dynamic>(
            'configure', next.native);
        if (response == null ||
            response['enabled'] != next.enabled ||
            !setEquals(
                Set<String>.from(response['packages'] ?? []), next.packages)) {
          throw const FormatException(
              'Confira os aplicativos instalados e tente novamente.');
        }
        options = next;
        try {
          await _persist();
        } catch (_) {
          options = previous.copyWith(enabled: false);
          await channel.invokeMethod('configure', options.native);
          rethrow;
        }
        await _catalog();
        await _status();
        await _drain();
      });

  Future<void> clearHistory() => _run(() async {
        await _readVault();
        if (await channel.invokeMethod<bool>('clear') != true)
          throw StateError('clear');
        items = [];
        _duplicates = 0;
        _discarded = 0;
        await _persist();
        await _status();
      });

  Future<void> _finishRestore() async {
    await _readVault();
    // An import can reuse account IDs from another database. Disable first,
    // preserve the history, and disarm all old pending and undo operations.
    final safe = options.copyWith(
        enabled: false,
        bindings: [],
        packages: {},
        autoPackages: {},
        rules: [],
        mode: SmartMode.assisted);
    final result = await channel.invokeMapMethod<String, dynamic>(
        'configure', safe.native);
    if (result?['enabled'] != false ||
        (result?['packages'] as List?)?.isNotEmpty != false) {
      throw StateError('restore');
    }
    items = [
      for (final item in items)
        if (item.state == SmartState.pending || item.canUndo)
          item.copyWith(state: SmartState.ignored)
        else
          item
    ];
    options = safe;
    await _persist();
    _restorePending = false;
  }

  void requireRestoreReset() => _restorePending = true;

  /// Called only from the Android lifecycle after the app lock has opened.
  Future<void> resume({bool restored = false}) {
    if (restored) requireRestoreReset();
    return _run(() async {
      final current = await _status();
      if (!status.enabled && !_read && !restored) return;
      await _readVault();
      if (options.enabled &&
          (!status.enabled ||
              !setEquals(Set<String>.from(current['packages'] ?? []),
                  options.packages))) {
        options = options.copyWith(enabled: false);
        await _persist();
      }
      if (_expire()) await _persist();
      if (status.pending > 0 || hasListeners) await _catalog();
      await _drain();
    });
  }

  void pending() {
    if (_scheduled) return;
    _scheduled = true;
    unawaited(_run(() async {
      await _readVault();
      await _status();
      if (status.pending > 0) await _catalog();
      await _drain();
    }, onStart: () => _scheduled = false));
  }

  Future<void> refresh() => _run(() async {
        await _readVault();
        if (_expire()) await _persist();
        await _catalog();
        await _status();
        await _drain();
      });

  SmartDecision _classify(SmartEvent e,
      {bool conflict = false, SmartOptions? preview}) {
    final config = preview ?? options;
    final plan = playAccess.plan;
    final canAuto = plan.automatic &&
        (config.mode != SmartMode.custom ||
            config.autoPackages.contains(e.packageName));
    return SmartEngine.classify(e,
        bindings: config.bindings,
        rules: config.categorize
            ? config.rules.take(plan.rules ?? config.rules.length).toList()
            : [],
        categories: config.categorize
            ? {
                for (final c in categories.entries)
                  if (incomeCategories.contains(c.key) == e.income)
                    c.key: c.value
              }
            : {},
        walletCurrencies: currencies,
        duplicate: conflict,
        mode: canAuto ? config.mode : SmartMode.assisted,
        allowed: config.allowed,
        autoThreshold: config.autoThreshold);
  }

  SmartItem simulate([SmartOptions? draft]) {
    // This fixture is never put in the event queue or handed to the ledger.
    final config = draft ?? options;
    final source = config.packages.firstOrNull ?? 'diagnostico.local';
    final now = DateTime.now();
    final e = SmartEngine.parse(
        packageName: source,
        text: 'Compra aprovada no débito de R\$ 12,50 em Mercado Modelo',
        postedAt: now,
        authorized: true);
    if (e == null) throw StateError('fixture');
    return SmartItem(
        id: 'diagnostico',
        event: e,
        decision:
            _classify(e, preview: config.copyWith(mode: SmartMode.assisted)));
  }

  Future<void> _drain() async {
    if (!status.enabled ||
        !status.granted ||
        !options.enabled ||
        status.pending == 0) return;
    if (!_indexed) {
      await _ledger.prepare();
      _indexed = true;
    }
    final posted = <SmartItem>[];
    while (status.granted && status.enabled && status.pending > 0) {
      final batch = await channel.invokeListMethod('drain') ?? [];
      if (batch.isEmpty) break;
      final ack = <String>[];
      for (final raw in batch) {
        if (items.length >= 1000 &&
            items.every((i) => i.state == SmartState.pending)) break;
        final item = await _receive(Map<String, dynamic>.from(raw));
        if (item?.state == SmartState.automatic) posted.add(item!);
        ack.add(raw['id'] as String);
      }
      if (ack.isEmpty) {
        error = 'Revise as pendências para liberar espaço na caixa de entrada.';
        return;
      }
      await _persist();
      if (await channel.invokeMethod<bool>('ack', {'ids': ack}) != true)
        throw StateError('ack');
      await _status();
    }
    if (posted.isNotEmpty && options.notifyPosted && status.canNotify) {
      final entry = posted.first;
      final body = posted.length == 1 && !options.hideAmounts
          ? '${NumberFormat.simpleCurrency(locale: "pt_BR", name: entry.event.currency).format(entry.event.cents! / 100)} · ${entry.event.merchant ?? entry.event.operation.label}'
          : posted.length == 1
              ? 'Registro automático. Confira no Centavento.'
              : '${posted.length} registros automáticos. Confira no Centavento.';
      await channel.invokeMethod('notifyPosted', {'body': body});
    }
  }

  Future<SmartItem?> _receive(Map<String, dynamic> raw) async {
    final id = raw['id'] as String,
        key = raw['key'] as String,
        pkg = raw['package'] as String;
    if (!options.packages.contains(pkg) ||
        pkg == 'br.com.jonatha.lume' ||
        pkg == 'br.com.figueiredomotion.centavento') {
      _discarded++;
      return null;
    }
    if (items.any((i) => i.id == id)) {
      _duplicates++;
      return null;
    }
    final text = [raw['title'], raw['text']]
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .toSet()
        .join('\n');
    final time = DateTime.fromMillisecondsSinceEpoch(raw['postedAt']);
    final e = SmartEngine.parse(
        packageName: pkg, text: text, postedAt: time, authorized: true);
    if (e == null) {
      _discarded++;
      return null;
    }
    final digest = smartDigest(SmartEngine.normalize(text));
    var conflict = false;
    SmartItem? previous;
    for (final i in items) {
      final other = i.event;
      if (other.packageName != pkg) continue;
      final sameOperation =
          e.operationId != null && e.operationId == other.operationId;
      final close = e.at.difference(other.at).abs() <=
          Duration(minutes: options.windowMinutes);
      final sameKey = key.isNotEmpty && i.keyHash == key;
      if (sameOperation ||
          (close &&
              sameKey &&
              e.cents == other.cents &&
              other.currency == e.currency &&
              e.merchant == other.merchant &&
              e.operation == other.operation &&
              e.operationId == other.operationId)) {
        if (sameOperation &&
            other.merchant == e.merchant &&
            other.cardLast4 == e.cardLast4 &&
            other.status == e.status &&
            other.cents == e.cents &&
            other.currency == e.currency &&
            other.operation == e.operation) {
          _duplicates++;
          return null;
        }
        if (sameKey && i.digest == digest && e.at == other.at) {
          _duplicates++;
          return null;
        }
        previous = i;
        conflict = true;
        break;
      }
      if (close &&
          (i.digest == digest ||
              (e.cents != null &&
                  other.cents == e.cents &&
                  other.currency == e.currency &&
                  other.operation == e.operation &&
                  e.merchant == other.merchant &&
                  (e.operationId == null || other.operationId == null))))
        conflict = true;
    }
    var item = SmartItem(
        id: id,
        event: e,
        keyHash: key,
        digest: digest,
        receivedAt: time,
        decision: _classify(e));
    // Two offline devices cannot safely identify the same purchase from
    // delivery times. A bank reference is needed for cross-device automation.
    if (e.operationId == null && serverConfigured?.call() == true) {
      final d = item.decision;
      item = item.copyWith(
          decision: SmartDecision(
              walletId: d.walletId,
              categoryId: d.categoryId,
              confidence: d.confidence.clamp(0, 74),
              auto: false,
              confirmable: false,
              reason:
                  'Sem identificador da operação. Confira os lançamentos sincronizados. ${d.reason}'));
    }
    final prior = previous;
    if (prior != null &&
        prior.state == SmartState.pending &&
        !e.ambiguous &&
        ((prior.event.status == SmartStatus.pending &&
                e.status != SmartStatus.pending &&
                (prior.event.operationId != null || prior.keyHash == key)) ||
            (e.operationId != null &&
                prior.event.operationId == e.operationId &&
                (e.status == SmartStatus.declined ||
                    e.status == SmartStatus.cancelled)))) {
      _replace(prior.copyWith(state: SmartState.ignored));
    }
    item = await _ledger.db.transaction(() async {
      final pk = SmartLedger.transactionId(item);
      final existing = await _ledger.find(pk);
      if (e.status == SmartStatus.cancelled &&
          prior != null &&
          prior.canUndo &&
          !e.ambiguous &&
          e.operation == prior.event.operation &&
          e.cardLast4 == prior.event.cardLast4 &&
          e.merchant == prior.event.merchant &&
          item.decision.walletId == prior.decision.walletId &&
          effectiveMode != SmartMode.assisted &&
          (options.mode != SmartMode.custom ||
              (options.allowed.contains(e.operation) &&
                  options.autoPackages.contains(e.packageName))) &&
          e.operationId != null &&
          prior.event.operationId == e.operationId &&
          prior.event.cents == e.cents &&
          prior.event.currency == e.currency) {
        try {
          await _ledger.undo(prior);
          _replace(prior.copyWith(state: SmartState.undone));
          return item.copyWith(
              state: SmartState.ignored, transactionId: prior.transactionId);
        } on FormatException {
          conflict = true; // Modified records must be reconciled by the user.
        }
      }
      if (existing != null &&
          e.status == SmartStatus.confirmed &&
          e.cents == (existing.amount.abs() * 100).round() &&
          existing.income == e.income &&
          currencies[existing.walletFk] == e.currency &&
          (item.decision.walletId == null ||
              item.decision.walletId == existing.walletFk)) {
        _duplicates++;
        return item.copyWith(state: SmartState.duplicate, transactionId: pk);
      }
      if (existing != null || await _ledger.removed(pk)) conflict = true;
      if (e.cents != null &&
          (await _ledger.matches(item, options.windowMinutes)).isNotEmpty)
        conflict = true;
      if (conflict)
        item = item.copyWith(
            conflict: true, decision: _classify(e, conflict: true));
      if (!conflict &&
          item.decision.auto &&
          item.decision.confirmable &&
          e.status == SmartStatus.confirmed &&
          !e.complex &&
          effectiveMode != SmartMode.assisted) {
        try {
          return await _ledger.insert(item, automatic: true);
        } on FormatException {
          return item.copyWith(
              conflict: true, decision: _classify(e, conflict: true));
        }
      }
      return item;
    });
    items.insert(0, item);
    return item;
  }

  SmartItem _item(String id, {bool onlyPending = true}) {
    final item = items.where((v) => v.id == id).firstOrNull;
    if (item == null || (onlyPending && item.state != SmartState.pending)) {
      throw const FormatException(
          'O item já mudou. Atualize a caixa de entrada.');
    }
    return item;
  }

  void _replace(SmartItem item) {
    items[items.indexWhere((i) => i.id == item.id)] = item;
  }

  Future<void> ignore(String id, {bool duplicate = false}) => _run(() async {
        _replace(_item(id).copyWith(
            state: duplicate ? SmartState.duplicate : SmartState.ignored));
        if (duplicate) _duplicates++;
        await _persist();
        await _status();
      });

  Future<List<SmartMatch>> matches(String id) async {
    error = null;
    try {
      return await _ledger.matches(_item(id), options.windowMinutes,
          broad: true);
    } catch (_) {
      error = 'Não foi possível consultar o extrato.';
      notifyListeners();
      return [];
    }
  }

  Future<void> link(String id, String transactionId) => _run(() async {
        final i = _item(id);
        if (!(await _ledger.matches(i, options.windowMinutes, broad: true))
            .any((m) => m.id == transactionId)) {
          throw const FormatException(
              'O lançamento mudou. Confira as correspondências.');
        }
        _replace(
            i.copyWith(state: SmartState.linked, transactionId: transactionId));
        _duplicates++;
        await _persist();
        await _status();
      });

  Future<void> undo(String id) => _run(() async {
        final item = _item(id, onlyPending: false);
        await _ledger.db.transaction(() => _ledger.undo(item));
        _replace(item.copyWith(state: SmartState.undone));
        await _persist();
      });

  Future<void> confirm(String id,
          {SmartEvent? event,
          String? walletId,
          String? categoryId,
          bool remember = false,
          DateTime? firstDue}) =>
      _run(() async {
        final item = _item(id);
        final e = event ?? item.event, old = item.decision;
        if (e.status != item.event.status ||
            e.packageName != item.event.packageName ||
            e.operationId != item.event.operationId ||
            ({
                  SmartOperation.invoice,
                  SmartOperation.transfer,
                  SmartOperation.refund,
                  SmartOperation.reversal,
                  SmartOperation.international,
                  SmartOperation.installment,
                  SmartOperation.credit
                }.contains(item.event.operation) &&
                e.operation != item.event.operation)) {
          throw const FormatException(
              'Vincule esta operação ao registro correspondente.');
        }
        final edited = item.copyWith(
            event: e,
            decision: SmartDecision(
                walletId: walletId ?? old.walletId,
                categoryId: categoryId ?? old.categoryId,
                confidence: old.confidence,
                auto: false,
                confirmable: false,
                reason: old.reason));
        final posted = await _ledger.db.transaction(() async {
          if (!item.conflict &&
              (await _ledger.matches(edited, options.windowMinutes,
                      dueDay: e.operation == SmartOperation.credit
                          ? firstDue
                          : null))
                  .isNotEmpty) {
            _replace(item.copyWith(
                conflict: true,
                decision: _classify(item.event, conflict: true)));
            return null;
          }
          return _ledger.insert(edited, automatic: false, firstDue: firstDue);
        });
        if (posted == null) {
          await _persist();
          throw const FormatException(
              'Há um lançamento semelhante. Confira antes de confirmar novamente.');
        }
        _replace(posted);
        final term = e.merchant?.trim();
        if (remember &&
            term != null &&
            term.isNotEmpty &&
            playAccess.plan.canAddRule(options.rules.length)) {
          final rule = SmartRule(
              term: term,
              categoryId: posted.decision.categoryId!,
              packageName: e.packageName,
              operation: e.operation);
          options = options.copyWith(rules: [
            rule,
            ...options.rules.where((r) =>
                r.packageName != rule.packageName ||
                r.operation != rule.operation ||
                SmartEngine.normalize(r.term) != SmartEngine.normalize(term))
          ]);
        }
        await _persist();
      });

  Future<void> confirmMany(List<String> ids) => _run(() async {
        if (!playAccess.plan.batch) {
          throw const FormatException(
              'Confirme um por vez ou use o Plus para confirmar em lote.');
        }
        final result = await _ledger.db.transaction(() async {
          final saved = <SmartItem>[];
          for (final id in ids.toSet()) {
            final i = _item(id);
            if (i.conflict ||
                i.event.complex ||
                !i.decision.confirmable ||
                i.decision.confidence < options.quickThreshold ||
                (await _ledger.matches(i, options.windowMinutes)).isNotEmpty) {
              throw const FormatException(
                  'Revise os itens ambíguos individualmente. Nenhum item do lote foi salvo.');
            }
            saved.add(await _ledger.insert(i, automatic: false));
          }
          return saved;
        });
        result.forEach(_replace);
        await _persist();
      });
}
