import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/attachment_store.dart';
import 'package:budget/lume/installments.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' as drift;
import 'package:uuid/uuid.dart';

import 'engine.dart';
import 'models.dart';

String smartDigest(String value) =>
    sha256.convert(utf8.encode(value)).toString();

/// The financial database contains ordinary transactions only. An opaque,
/// reproducible UUID also closes the crash window between a SQLite commit and
/// acknowledging the encrypted Android queue.
class SmartLedger {
  SmartLedger(this.db);
  final FinanceDatabase db;

  Future<void> prepare() async {
    await db.customStatement('CREATE INDEX IF NOT EXISTS centavento_smart_date '
        'ON transactions(date_created, wallet_fk)');
    await db.customStatement(
        'CREATE INDEX IF NOT EXISTS centavento_smart_deletions ON delete_logs(entry_pk, type)');
  }

  static String _uuid(SmartItem item) {
    final e = item.event;
    final key = e.operationId != null && e.operationId!.isNotEmpty
        ? ['operation', e.packageName, e.operationId]
        : ['event', e.packageName, item.id];
    return const Uuid()
        .v5(Namespace.url.value, 'centavento/smart/v1/${jsonEncode(key)}');
  }

  static String transactionId(SmartItem item) =>
      item.event.operation == SmartOperation.installment
          ? firstInstallmentId('centavento-parcela-${_uuid(item)}')
          : 'centavento-smart-${_uuid(item)}';

  Future<Transaction?> find(String id) =>
      (db.select(db.transactions)..where((row) => row.transactionPk.equals(id)))
          .getSingleOrNull();

  Future<bool> removed(String id) async => (await (db.select(db.deleteLogs)
            ..where((r) =>
                r.type.equals(DeleteLogType.Transaction.index) &
                r.entryPk.equals(id))
            ..limit(1))
          .get())
      .isNotEmpty;

  static String fingerprint(Transaction row) =>
      smartDigest(jsonEncode(row.toJson()));

  static bool _similar(String left, String right) {
    final a = SmartEngine.normalize(left), b = SmartEngine.normalize(right);
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b ||
        (a.length >= 4 && b.length >= 4 && (a.contains(b) || b.contains(a))))
      return true;
    Set<String> words(String text) =>
        text.split(RegExp(r'[^a-z0-9]+')).where((s) => s.length > 2).toSet();
    final x = words(a), y = words(b);
    return x.isNotEmpty && x.intersection(y).length * 2 >= x.union(y).length;
  }

  /// Similar records are suggestions, never silently deleted by amount/time.
  Future<List<SmartMatch>> matches(SmartItem item, int minutes,
      {bool broad = false, DateTime? dueDay}) async {
    final e = item.event;
    final walletId = item.decision.walletId;
    final radius =
        broad ? const Duration(days: 92) : Duration(minutes: minutes);
    final wallets = {
      for (final w in await db.select(db.wallets).get())
        w.walletPk: (w.currency ?? '').toUpperCase()
    };
    final q = db.select(db.transactions)
      ..where((r) {
        final atPurchase = r.dateCreated
            .isBetweenValues(e.at.subtract(radius), e.at.add(radius));
        if (dueDay == null) return atPurchase;
        final start = DateTime(dueDay.year, dueDay.month, dueDay.day);
        final end = DateTime(dueDay.year, dueDay.month, dueDay.day + 1);
        return atPurchase |
            (r.dateCreated.isBiggerOrEqualValue(start) &
                r.dateCreated.isSmallerThanValue(end));
      });
    if (!broad && walletId != null) q.where((r) => r.walletFk.equals(walletId));
    if (e.cents != null &&
        (!broad || e.operation != SmartOperation.installment)) {
      final v = e.cents! / 100;
      q.where((r) =>
          r.amount.isBetweenValues(v - .0049, v + .0049) |
          r.amount.isBetweenValues(-v - .0049, -v + .0049));
    }
    if (broad) {
      q.orderBy([
        (r) => drift.OrderingTerm(
            expression: (r.dateCreated.unixepoch -
                    drift.Constant(e.at.millisecondsSinceEpoch ~/ 1000))
                .abs())
      ]);
      q.limit(150);
    }
    final result = <SmartMatch>[];
    for (final row in await q.get()) {
      final currency = wallets[row.walletFk];
      if (currency == null ||
          (e.currency != null && currency != e.currency!.toUpperCase()))
        continue;
      if (!broad && (row.income != e.income && row.pairedTransactionFk == null))
        continue;
      result.add(SmartMatch(
          id: row.transactionPk,
          title: row.name,
          walletId: row.walletFk,
          currency: currency,
          cents: (row.amount * 100).round(),
          at: row.dateCreated));
    }
    int rank(SmartMatch match) =>
        (match.walletId == walletId ? 0 : 2) +
        (_similar(match.title, e.merchant ?? e.description ?? '') ? 0 : 1);
    result.sort((a, b) {
      final order = rank(a).compareTo(rank(b));
      return order != 0
          ? order
          : a.at.difference(e.at).abs().compareTo(b.at.difference(e.at).abs());
    });
    return result.take(50).toList();
  }

  /// Call inside the same Drift transaction as the last duplicate check.
  Future<SmartItem> insert(SmartItem item,
      {required bool automatic, DateTime? firstDue}) async {
    final event = item.event, decision = item.decision;
    final deferred = {SmartOperation.credit, SmartOperation.installment}
        .contains(event.operation);
    if (event.status != SmartStatus.confirmed ||
        {
          SmartOperation.invoice,
          SmartOperation.transfer,
          SmartOperation.refund,
          SmartOperation.reversal,
          SmartOperation.unknown,
          SmartOperation.purchase,
          SmartOperation.interest,
          SmartOperation.international
        }.contains(event.operation) ||
        (automatic &&
            (event.complex ||
                !decision.auto ||
                !decision.confirmable ||
                item.conflict))) {
      throw const FormatException(
          'Confira a situação da operação ou vincule um lançamento existente.');
    }
    if (event.installments != null &&
        event.installments! > 1 &&
        event.operation != SmartOperation.installment) {
      throw const FormatException(
          'Confira o total e o vencimento das parcelas.');
    }
    if (deferred &&
        (firstDue == null ||
            firstDue.isBefore(
                DateTime(event.at.year, event.at.month, event.at.day)))) {
      throw const FormatException(
          'Informe o vencimento a partir da data da compra.');
    }
    final cents = event.cents;
    if (cents == null ||
        cents < 1 ||
        cents > 10000000000 ||
        event.currency == null ||
        decision.walletId == null ||
        decision.categoryId == null ||
        decision.categoryId == '0') {
      throw const FormatException('Confira valor, moeda, conta e categoria.');
    }
    final wallet = await (db.select(db.wallets)
          ..where((r) => r.walletPk.equals(decision.walletId!)))
        .getSingleOrNull();
    final category = await (db.select(db.categories)
          ..where((r) => r.categoryPk.equals(decision.categoryId!)))
        .getSingleOrNull();
    if (wallet == null ||
        wallet.currency?.toUpperCase() != event.currency!.toUpperCase() ||
        wallet.decimals != 2 ||
        category == null ||
        category.income != event.income ||
        category.mainCategoryPk == '0') {
      throw const FormatException(
          'Escolha uma conta da mesma moeda com duas casas decimais e uma categoria compatível.');
    }
    if (category.mainCategoryPk != null) {
      final parent = await (db.select(db.categories)
            ..where((r) => r.categoryPk.equals(category.mainCategoryPk!)))
          .getSingleOrNull();
      // The selected subcategory determines direction independently.
      if (parent == null || parent.mainCategoryPk != null) {
        throw const FormatException('Confira a categoria principal.');
      }
    }
    final id = transactionId(item);
    if (await find(id) != null || await removed(id)) {
      throw const FormatException(
          'Esta operação já foi processada. Confira o extrato antes de vincular.');
    }
    final title =
        (event.merchant ?? event.description ?? event.operation.label).trim();
    if (title.isEmpty || title.length > 100)
      throw const FormatException('Revise o nome do lançamento.');
    if (event.operation == SmartOperation.installment) {
      await InstallmentPlans(db).create(
          title: title,
          totalMinor: cents,
          count: event.installments ?? 0,
          first: firstDue!,
          wallet: wallet,
          category: category,
          seriesUuid: _uuid(item));
    } else {
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
            transactionPk: drift.Value(id),
            name: title,
            note: '',
            amount: (event.income ? cents : -cents) / 100,
            categoryFk: category.mainCategoryPk ?? category.categoryPk,
            subCategoryFk: drift.Value(
                category.mainCategoryPk == null ? null : category.categoryPk),
            walletFk: drift.Value(wallet.walletPk),
            dateCreated: drift.Value(deferred ? firstDue! : event.at),
            originalDateDue: drift.Value(deferred ? firstDue : null),
            dateTimeModified: drift.Value(DateTime.now()),
            type:
                drift.Value(deferred ? TransactionSpecialType.upcoming : null),
            income: drift.Value(event.income),
            paid: drift.Value(!deferred),
          ));
    }
    final inserted = (await find(id))!;
    return item.copyWith(
        state: automatic ? SmartState.automatic : SmartState.confirmed,
        transactionId: id,
        snapshot: automatic ? fingerprint(inserted) : null);
  }

  /// Only the exact, untouched entry created automatically by this device
  /// can be reversed. Never remove manual, attached, paired or edited records.
  Future<void> undo(SmartItem item) async {
    if (!item.canUndo || item.transactionId != transactionId(item)) {
      throw const FormatException(
          'Somente um registro automático pode ser desfeito.');
    }
    final id = item.transactionId!;
    final row = await find(id);
    if (row == null ||
        fingerprint(row) != item.snapshot ||
        row.pairedTransactionFk != null ||
        (await (db.select(db.transactions)
                  ..where((r) => r.pairedTransactionFk.equals(id))
                  ..limit(1))
                .get())
            .isNotEmpty ||
        (await AttachmentStore(db).list(id)).isNotEmpty) {
      throw const FormatException(
          'O lançamento mudou ou recebeu anexos. Confira o extrato para fazer o ajuste.');
    }
    await db.into(db.deleteLogs).insert(DeleteLogsCompanion.insert(
        type: DeleteLogType.Transaction,
        entryPk: id,
        dateTimeModified: drift.Value(DateTime.now())));
    await (db.delete(db.transactions)..where((r) => r.transactionPk.equals(id)))
        .go();
  }
}
