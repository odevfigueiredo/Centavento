import 'dart:convert';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart' show pushRoute;
import 'package:budget/lume/play_access.dart';
import 'package:budget/pages/premiumPage.dart' show showPlans;
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

part 'purchase_impact.dart';
part 'installment_overview.dart';

const _prefix = 'centavento-parcela-';
const minInstallmentCount = 2;
const maxInstallmentCount = 120;

String firstInstallmentId(String key) => _originalId(key) ?? '$key-001';

DateTime installmentDate(DateTime first, int index) {
  final month = DateTime(first.year, first.month + index);
  final lastDay = DateTime(month.year, month.month + 1, 0).day;
  return DateTime(month.year, month.month, first.day.clamp(1, lastDay).toInt(),
      first.hour, first.minute);
}

int _factor(int decimals) =>
    List<int>.filled(decimals, 10).fold(1, (result, n) => result * n);

int installmentMinorUnits(String amount, int decimals) {
  var value = amount.trim();
  if (value.contains(','))
    value = value.replaceAll('.', '').replaceFirst(',', '.');
  if (!RegExp(r'^\d+(?:\.\d+)?$').hasMatch(value)) {
    throw const FormatException(
        'Informe o valor total com vírgula e centavos.');
  }
  final parts = value.split('.');
  final fraction = parts.length == 2 ? parts[1] : '';
  if (fraction.length > decimals) {
    throw const FormatException('Use a quantidade de casas decimais da conta.');
  }
  final whole = int.tryParse(parts.first);
  if (whole == null || whole > 100000000) {
    throw const FormatException('Informe um valor menor.');
  }
  final minor =
      fraction.isEmpty ? 0 : int.parse(fraction.padRight(decimals, '0'));
  return whole * _factor(decimals) + minor;
}

class InstallmentPlans {
  const InstallmentPlans(this.db);
  final FinanceDatabase db;

  Stream<List<Transaction>> watch() {
    return (db.select(db.transactions)
          ..where((txn) =>
              txn.transactionPk.like(_prefix + '%') |
              (txn.name.like('%/% %') & txn.income.equals(false)))
          ..orderBy([(txn) => drift.OrderingTerm.asc(txn.dateCreated)]))
        .watch()
        .asyncMap((rows) async {
      final ids = rows.map((row) => row.transactionPk).toSet();
      final missing = <String>{};
      for (final id in ids) {
        if (_ordinal(id) == null) continue;
        final first = _originalId(_series(id));
        if (first != null && !ids.contains(first)) missing.add(first);
      }
      if (missing.isEmpty) return rows;
      return [
        ...rows,
        ...await (db.select(db.transactions)
              ..where((r) => r.transactionPk.isIn(missing)))
            .get()
      ];
    });
  }

  Future<String> create({
    required String title,
    required int totalMinor,
    required int count,
    required DateTime first,
    required TransactionWallet wallet,
    required TransactionCategory category,
    Transaction? draft,
    String? seriesUuid,
    Transaction? original,
    bool firstPaid = false,
  }) async {
    if (seriesUuid != null && !_seriesKey.hasMatch(_prefix + seriesUuid)) {
      throw const FormatException('Identificador de série inválido.');
    }
    if (title.trim().isEmpty ||
        title.trim().length > 100 ||
        count < minInstallmentCount ||
        count > maxInstallmentCount ||
        totalMinor < count ||
        category.income ||
        category.categoryPk == '0') {
      throw const FormatException(
          'Informe título, categoria de despesa, valor e 2 a 120 parcelas.');
    }
    final key = original == null
        ? _prefix + (seriesUuid ?? const Uuid().v4())
        : _convertedKey(original.transactionPk);
    await db.transaction(() async {
      if (original != null) {
        final current = await (db.select(db.transactions)
              ..where((r) => r.transactionPk.equals(original.transactionPk)))
            .getSingleOrNull();
        if (current != original ||
            !canSplitExpense(original) ||
            seriesUuid != null ||
            draft == null ||
            draft.transactionPk != original.transactionPk ||
            await seriesFor(original) != null) {
          throw const FormatException(
              'Este lançamento mudou ou já pertence a uma série. Reabra para conferir.');
        }
        // Keep the original key and attachment ownership. Only the
        // remaining installments need new records.
        await (db.update(db.transactions)
              ..where((r) => r.transactionPk.equals(original.transactionPk)))
            .write(TransactionsCompanion(
          name: drift.Value(_partName(title, 1, count)),
          amount: drift.Value(
              -_splitMinor(totalMinor, count, 0) / _factor(wallet.decimals)),
          income: const drift.Value(false),
          paid: drift.Value(firstPaid),
          type: const drift.Value(TransactionSpecialType.upcoming),
          dateCreated: drift.Value(first),
          originalDateDue: drift.Value(first),
          dateTimeModified: drift.Value(DateTime.now()),
          categoryFk:
              drift.Value(category.mainCategoryPk ?? category.categoryPk),
          subCategoryFk: drift.Value(
              category.mainCategoryPk == null ? null : category.categoryPk),
          walletFk: drift.Value(wallet.walletPk),
          note: drift.Value(draft.note),
          objectiveFk: drift.Value(draft.objectiveFk),
          sharedReferenceBudgetPk: drift.Value(draft.sharedReferenceBudgetPk),
          budgetFksExclude: drift.Value(draft.budgetFksExclude),
          endDate: const drift.Value(null),
          reoccurrence: const drift.Value(null),
          periodLength: const drift.Value(null),
        ));
      }
      for (var i = original == null ? 0 : 1; i < count; i++) {
        await _insertPart(
          id: '$key-${(i + 1).toString().padLeft(3, '0')}',
          name: _partName(title, i + 1, count),
          date: installmentDate(first, i),
          amount: -_splitMinor(totalMinor, count, i) / _factor(wallet.decimals),
          walletPk: wallet.walletPk,
          categoryPk: category.mainCategoryPk ?? category.categoryPk,
          subcategoryPk:
              category.mainCategoryPk == null ? null : category.categoryPk,
          draft: draft,
          paid: i == 0 && firstPaid,
        );
      }
    });
    return key;
  }

  Future<int> renamePending(String key, String title) =>
      updatePending(key, title: title);

  Future<List<Transaction>> _nativeRows(String key) async {
    final first = _originalId(key);
    final members = await (db.select(db.transactions)
          ..where((txn) => txn.transactionPk.like('$key-%')))
        .get();
    final sorted =
        _ordered(members.where((row) => _series(row.transactionPk) == key));
    if (first != null && sorted.isNotEmpty) {
      final row = await (db.select(db.transactions)
            ..where((r) => r.transactionPk.equals(first)))
          .getSingleOrNull();
      if (row != null && canSplitExpense(row)) sorted.insert(0, row);
    }
    return sorted;
  }

  Future<InstallmentSeries?> seriesFor(Transaction entry) async {
    final native = _ordinal(entry.transactionPk) != null;
    if (native || canSplitExpense(entry)) {
      final rows = await _nativeRows(native
          ? _series(entry.transactionPk)
          : _convertedKey(entry.transactionPk));
      if (rows.any((row) => row.transactionPk == entry.transactionPk)) {
        return InstallmentSeries._(
            entry.transactionPk, rows, _seriesCount(rows), false);
      }
      if (native) return null;
    }

    final label = _legacyLabel(entry);
    if (label == null) return null;
    final rows = await (db.select(db.transactions)
          ..where((row) =>
              row.walletFk.equals(entry.walletFk) &
              row.categoryFk.equals(entry.categoryFk) &
              (entry.subCategoryFk == null
                  ? row.subCategoryFk.isNull()
                  : row.subCategoryFk.equals(entry.subCategoryFk!)) &
              row.name.like('%/% %') &
              row.income.equals(false)))
        .get();
    final anchor = _monthOrdinal(_dueDate(entry)) - label.index;
    final byIndex = <int, Transaction>{};
    for (final row in rows) {
      final part = _legacyLabel(row);
      if (part == null ||
          part.count != label.count ||
          _normalizedTitle(part.title) != _normalizedTitle(label.title) ||
          _monthOrdinal(_dueDate(row)) - part.index != anchor) {
        continue;
      }
      if (byIndex.containsKey(part.index)) return null;
      byIndex[part.index] = row;
    }
    if (byIndex.length < 2 ||
        byIndex[label.index]?.transactionPk != entry.transactionPk) {
      return null;
    }
    final indices = byIndex.keys.toList()..sort();
    return InstallmentSeries._(entry.transactionPk,
        [for (final index in indices) byIndex[index]!], label.count, true);
  }

  Future<InstallmentSeries> _checkSeries(InstallmentSeries series) async {
    final original = await (db.select(db.transactions)
          ..where((row) => row.transactionPk.equals(series.selectedId)))
        .getSingleOrNull();
    final current = original == null ? null : await seriesFor(original);
    if (current == null ||
        current.rows.length != series.rows.length ||
        current.count != series.count ||
        current.legacy != series.legacy) {
      throw const FormatException('A série mudou. Reabra para revisar.');
    }
    for (var i = 0; i < current.rows.length; i++) {
      if (current.rows[i] != series.rows[i]) {
        throw const FormatException('A série mudou. Reabra para revisar.');
      }
    }
    return current;
  }

  Future<int> updatePending(
    String key, {
    String? title,
    int? totalMinor,
    DateTime? firstPending,
    TransactionWallet? wallet,
    TransactionCategory? category,
    Set<String>? expectedPendingIds,
  }) =>
      db.transaction(() async {
        if (!_seriesKey.hasMatch(key) && _originalId(key) == null) {
          throw const FormatException('Série inválida.');
        }
        final entries = await _nativeRows(key);
        final pending = entries.where((row) => !row.paid).toList();
        if (expectedPendingIds != null &&
            (pending.length != expectedPendingIds.length ||
                pending.any((row) =>
                    !expectedPendingIds.contains(row.transactionPk)))) {
          throw const FormatException(
              'As parcelas pendentes mudaram. Reabra a série para revisar.');
        }
        return _updateParts(pending, _seriesCount(entries),
            title: title,
            totalMinor: totalMinor,
            firstDue: firstPending,
            wallet: wallet,
            category: category);
      });

  Future<int> edit(
    InstallmentSeries series, {
    required bool includePaid,
    String? title,
    int? totalMinor,
    DateTime? firstDue,
    TransactionWallet? wallet,
    TransactionCategory? category,
    String? note,
  }) =>
      db.transaction(() async {
        final current = await _checkSeries(series);
        return _updateParts(
            includePaid
                ? current.rows
                : current.rows.where((row) => !row.paid).toList(),
            current.count,
            title: title,
            totalMinor: totalMinor,
            firstDue: firstDue,
            wallet: wallet,
            category: category,
            note: note);
      });

  Future<int> _updateParts(
    List<Transaction> targets,
    int count, {
    String? title,
    int? totalMinor,
    DateTime? firstDue,
    TransactionWallet? wallet,
    TransactionCategory? category,
    String? note,
  }) async {
    if (title != null && (title.trim().isEmpty || title.trim().length > 100)) {
      throw const FormatException('Informe um nome válido para a série.');
    }
    if (targets.isEmpty) return 0;

    TransactionWallet? destination;
    if (wallet != null || totalMinor != null) {
      final accounts = {
        for (final item in await db.select(db.wallets).get())
          item.walletPk: item
      };
      if (wallet == null &&
          targets.any((item) => item.walletFk != targets.first.walletFk)) {
        throw const FormatException(
            'Escolha uma conta comum para distribuir o total.');
      }
      final target = accounts[wallet?.walletPk ?? targets.first.walletFk];
      if (target == null ||
          (wallet != null &&
              (target.currency != wallet.currency ||
                  target.decimals != wallet.decimals))) {
        throw const FormatException('A conta mudou. Reabra a série.');
      }
      destination = target;
      if (totalMinor == null &&
          targets.any((item) {
            final source = accounts[item.walletFk];
            return source == null ||
                source.currency?.toUpperCase() !=
                    target.currency?.toUpperCase() ||
                source.decimals > target.decimals;
          })) {
        throw const FormatException(
            'Informe o total das parcelas na moeda e precisão da conta escolhida.');
      }
      if (totalMinor != null && totalMinor < targets.length) {
        throw const FormatException(
            'Informe pelo menos uma unidade mínima de moeda por parcela.');
      }
    }

    TransactionCategory? selectedCategory;
    if (category != null) {
      selectedCategory = await (db.select(db.categories)
            ..where((row) => row.categoryPk.equals(category.categoryPk)))
          .getSingleOrNull();
      if (selectedCategory == null ||
          selectedCategory.income ||
          selectedCategory.categoryPk == '0') {
        throw const FormatException('Escolha uma categoria de despesa.');
      }
    }

    final firstOrdinal = _partOrdinal(targets.first);
    final modified = DateTime.now();
    var changed = 0;
    for (var i = 0; i < targets.length; i++) {
      final item = targets[i];
      final ordinal = _partOrdinal(item);
      final scheduled = firstDue == null
          ? null
          : installmentDate(firstDue, ordinal - firstOrdinal);
      final targetAmount = totalMinor == null
          ? null
          : -_splitMinor(totalMinor, targets.length, i) /
              _factor(destination!.decimals);
      final targetTitle =
          title == null ? null : _partName(title, ordinal, count);
      final targetCategory =
          selectedCategory?.mainCategoryPk ?? selectedCategory?.categoryPk;
      final targetSubcategory = selectedCategory?.mainCategoryPk == null
          ? null
          : selectedCategory!.categoryPk;
      if ((targetTitle == null || targetTitle == item.name) &&
          (scheduled == null ||
              ((item.paid || scheduled == item.dateCreated) &&
                  scheduled == item.originalDateDue)) &&
          (targetAmount == null || targetAmount == item.amount) &&
          (note == null || note == item.note) &&
          (wallet == null || wallet.walletPk == item.walletFk) &&
          (selectedCategory == null ||
              (targetCategory == item.categoryFk &&
                  targetSubcategory == item.subCategoryFk))) {
        continue;
      }
      changed += await (db.update(db.transactions)
            ..where((txn) => txn.transactionPk.equals(item.transactionPk)))
          .write(TransactionsCompanion(
        name: targetTitle == null
            ? const drift.Value.absent()
            : drift.Value(targetTitle),
        note: note == null ? const drift.Value.absent() : drift.Value(note),
        amount: targetAmount == null
            ? const drift.Value.absent()
            : drift.Value(targetAmount),
        walletFk: wallet == null
            ? const drift.Value.absent()
            : drift.Value(wallet.walletPk),
        categoryFk: targetCategory == null
            ? const drift.Value.absent()
            : drift.Value(targetCategory),
        subCategoryFk: selectedCategory == null
            ? const drift.Value.absent()
            : drift.Value(targetSubcategory),
        dateCreated: scheduled == null || item.paid
            ? const drift.Value.absent()
            : drift.Value(scheduled),
        originalDateDue: scheduled == null
            ? const drift.Value.absent()
            : drift.Value(scheduled),
        dateTimeModified: drift.Value(modified),
      ));
    }
    return changed;
  }

  Future<void> _insertPart({
    required String id,
    required String name,
    required DateTime date,
    required double amount,
    required String walletPk,
    required String categoryPk,
    String? subcategoryPk,
    Transaction? draft,
    bool paid = false,
  }) async {
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
          transactionPk: drift.Value(id),
          name: name,
          note: draft?.note ?? '',
          amount: amount,
          categoryFk: categoryPk,
          subCategoryFk: drift.Value(subcategoryPk),
          walletFk: drift.Value(walletPk),
          dateCreated: drift.Value(date),
          originalDateDue: drift.Value(date),
          dateTimeModified: drift.Value(DateTime.now()),
          type: const drift.Value(TransactionSpecialType.upcoming),
          income: const drift.Value(false),
          paid: drift.Value(paid),
          objectiveFk: drift.Value(draft?.objectiveFk),
          sharedReferenceBudgetPk: drift.Value(draft?.sharedReferenceBudgetPk),
          transactionOwnerEmail: drift.Value(draft?.transactionOwnerEmail),
          budgetFksExclude: drift.Value(draft?.budgetFksExclude),
        ));
  }
}

class InstallmentSeries {
  const InstallmentSeries._(
      this.selectedId, this.rows, this.count, this.legacy);

  final String selectedId;
  final List<Transaction> rows;
  final int count;
  final bool legacy;
}

final _seriesKey =
    RegExp(r'^centavento-parcela-[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$');
final _installmentLabel = RegExp(r'^(\d{1,3})/(\d{1,3})\s+');

bool canSplitExpense(Transaction row) =>
    !row.income &&
    !row.skipPaid &&
    row.categoryFk != '0' &&
    row.sharedKey == null &&
    row.pairedTransactionFk == null &&
    row.objectiveLoanFk == null &&
    (row.type == null || row.type == TransactionSpecialType.upcoming) &&
    !row.transactionPk.startsWith(_prefix);

// Hex avoids SQL LIKE wildcards and remains reversible for imported IDs.
const _basePrefix = '${_prefix}base-';
String _convertedKey(String id) =>
    _basePrefix +
    utf8.encode(id).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
String? _originalId(String key) {
  if (!key.startsWith(_basePrefix)) return null;
  final hex = key.substring(_basePrefix.length);
  if (hex.isEmpty || hex.length.isOdd || !RegExp(r'^[0-9a-f]+$').hasMatch(hex))
    return null;
  try {
    return utf8.decode([
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16)
    ]);
  } on FormatException {
    return null;
  }
}

typedef _PartLabel = ({int index, int count, String title});

DateTime _dueDate(Transaction row) =>
    row.paid ? row.originalDateDue ?? row.dateCreated : row.dateCreated;

int _monthOrdinal(DateTime date) => date.year * 12 + date.month;

String _normalizedTitle(String title) =>
    title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

_PartLabel? _legacyLabel(Transaction row) {
  if (_ordinal(row.transactionPk) != null ||
      row.income ||
      row.amount >= 0 ||
      !row.amount.isFinite ||
      row.categoryFk == '0' ||
      row.pairedTransactionFk != null ||
      row.objectiveLoanFk != null ||
      row.sharedKey != null ||
      (row.type != TransactionSpecialType.upcoming &&
          !(row.paid && row.type == null))) {
    return null;
  }
  final match = _installmentLabel.firstMatch(row.name.trim());
  if (match == null) return null;
  final index = int.parse(match.group(1)!);
  final count = int.parse(match.group(2)!);
  if (index < 1 ||
      index > count ||
      count < minInstallmentCount ||
      count > maxInstallmentCount) return null;
  final title = row.name.trim().substring(match.end).trim();
  return title.isEmpty ? null : (index: index, count: count, title: title);
}

int _partOrdinal(Transaction row) =>
    _ordinal(row.transactionPk) ?? _legacyLabel(row)?.index ?? 1;

int _splitMinor(int total, int count, int index) =>
    total ~/ count + (index < total % count ? 1 : 0);

String _partName(String title, int index, int count) =>
    '$index/$count ' + title.trim();

String _series(String id) => id.substring(0, id.lastIndexOf('-'));

int? _ordinal(String id) {
  final split = id.lastIndexOf('-');
  if (split < 0) return null;
  final key = id.substring(0, split);
  if (!_seriesKey.hasMatch(key) && _originalId(key) == null) return null;
  final digits = id.substring(split + 1);
  if (!RegExp(r'^\d{3}$').hasMatch(digits)) return null;
  final ordinal = int.parse(digits);
  return ordinal >= 1 && ordinal <= 120 ? ordinal : null;
}

List<Transaction> _ordered(Iterable<Transaction> rows) => rows
    .where((row) => _ordinal(row.transactionPk) != null)
    .toList()
  ..sort((left, right) =>
      _ordinal(left.transactionPk)!.compareTo(_ordinal(right.transactionPk)!));

int _seriesCount(Iterable<Transaction> rows) {
  var count = 0;
  for (final row in rows) {
    final ordinal = _ordinal(row.transactionPk);
    if (ordinal == null) continue;
    final originalCount =
        int.tryParse(_installmentLabel.firstMatch(row.name)?.group(2) ?? '');
    if (originalCount != null &&
        originalCount >= ordinal &&
        originalCount <= 120) {
      if (originalCount > count) count = originalCount;
    } else if (ordinal > count) {
      count = ordinal;
    }
  }
  return count;
}

class InstallmentsPage extends StatefulWidget {
  const InstallmentsPage({super.key});

  @override
  State<InstallmentsPage> createState() => _InstallmentsPageState();
}

class _InstallmentsPageState extends State<InstallmentsPage> {
  late final _plans = InstallmentPlans(database);
  late final _stream = _plans.watch().map(_groupPurchases);
  late final _wallets = database.watchAllWalletsIndexed();
  bool _paid = false;

  Future<void> _editPlan({
    InstallmentSeries? series,
    bool includePaid = true,
  }) async {
    final changed = await showInstallmentDialog(context, _plans,
        series: series, includePaid: includePaid);
    if (changed == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(changed == 0
          ? 'As parcelas já estão atualizadas.'
          : series == null
              ? '$changed parcelas criadas.'
              : '$changed parcelas atualizadas.'),
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Parcelamentos')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _editPlan(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Novo parcelamento'),
        ),
        body: SafeArea(
          child: StreamBuilder<AllWallets>(
            stream: _wallets,
            builder: (context, wallets) =>
                StreamBuilder<List<InstallmentSeries>>(
              stream: _stream,
              builder: (context, snapshot) {
                if (snapshot.hasError || wallets.hasError) {
                  return const Center(
                      child: Text('Não foi possível abrir os parcelamentos.'));
                }
                if (!snapshot.hasData || !wallets.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return _PurchaseList(
                  plans: snapshot.data!,
                  wallets: wallets.data!.indexedByPk,
                  paid: _paid,
                  onChange: (paid) => setState(() => _paid = paid),
                  onEdit: (series, all) =>
                      _editPlan(series: series, includePaid: all),
                );
              },
            ),
          ),
        ),
      );
}

Future<int?> showInstallmentDialog(
  BuildContext context,
  InstallmentPlans plans, {
  InstallmentSeries? series,
  bool includePaid = true,
}) async {
  final wallets = await plans.db.getAllWallets();
  final categories =
      (await plans.db.getAllCategories(includeSubCategories: true))
          .where((category) => !category.income && category.categoryPk != '0')
          .toList();
  if (!context.mounted) return null;
  if (wallets.isEmpty || categories.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Crie uma conta e uma categoria de despesa primeiro.'),
    ));
    return null;
  }
  return showDialog<int>(
    context: context,
    builder: (_) => _InstallmentDialog(plans, wallets, categories,
        series: series, includePaid: includePaid),
  );
}

class _InstallmentDialog extends StatefulWidget {
  const _InstallmentDialog(this.plans, this.wallets, this.categories,
      {required this.series, required this.includePaid});

  final InstallmentPlans plans;
  final List<TransactionWallet> wallets;
  final List<TransactionCategory> categories;
  final InstallmentSeries? series;
  final bool includePaid;

  @override
  State<_InstallmentDialog> createState() => _InstallmentDialogState();
}

class _InstallmentDialogState extends State<_InstallmentDialog> {
  final _title = TextEditingController();
  final _total = TextEditingController();
  final _count = TextEditingController(text: '2');
  final _note = TextEditingController();
  late final List<Transaction> _targets = [
    for (final row in widget.series?.rows ?? <Transaction>[])
      if (widget.includePaid || !row.paid) row
  ];
  late TransactionWallet _wallet;
  late TransactionCategory _category;
  late DateTime _date;
  late DateTime _initialDate;
  String? _initialCurrency;
  String _initialTitle = '';
  String _initialTotal = '';
  late final bool _mixedWallets;
  late final bool _mixedCategories;
  bool _walletEdited = false;
  bool _categoryEdited = false;
  String? _error;
  bool _busy = false;
  bool _applyNote = false;

  bool get _editing => widget.series != null;

  @override
  void initState() {
    super.initState();
    final first = _targets.isEmpty ? null : _targets.first;
    _wallet = widget.wallets.firstWhere(
      (wallet) =>
          wallet.walletPk ==
          (first?.walletFk ?? appStateSettings['selectedWalletPk']),
      orElse: () => widget.wallets.first,
    );
    _initialCurrency = _wallet.currency?.toUpperCase();
    _category = widget.categories.firstWhere(
      (category) =>
          category.categoryPk == (first?.subCategoryFk ?? first?.categoryFk),
      orElse: () => widget.categories.first,
    );
    _date = _initialDate =
        first == null ? DateUtils.dateOnly(DateTime.now()) : _dueDate(first);
    _mixedWallets = _targets.any((row) => row.walletFk != _wallet.walletPk);
    _mixedCategories = _targets.any(
        (row) => (row.subCategoryFk ?? row.categoryFk) != _category.categoryPk);
    if (first == null) return;
    _title.text =
        _initialTitle = first.name.replaceFirst(_installmentLabel, '');
    if (!_mixedWallets) {
      final scale = _factor(_wallet.decimals);
      final amount = _targets.fold<int>(
          0, (sum, row) => sum + (row.amount.abs() * scale).round());
      _total.text = _initialTotal = (amount / scale)
          .toStringAsFixed(_wallet.decimals)
          .replaceFirst('.', ',');
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _total.dispose();
    _count.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _simulate() async {
    FocusScope.of(context).unfocus();
    final count = int.tryParse(_count.text.trim()) ?? 0;
    try {
      final units = installmentMinorUnits(_total.text, _wallet.decimals);
      if (count < minInstallmentCount ||
          count > maxInstallmentCount ||
          units < count) {
        throw const FormatException(
            'Informe o valor total e de 2 a 120 parcelas de pelo menos uma unidade mínima.');
      }
      setState(() => _error = null);
      await Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => PurchaseImpactPage(
              loadMonths: (tier) => purchaseImpact(
                  plans: widget.plans,
                  wallet: _wallet,
                  totalMinor: units,
                  count: count,
                  first: _date,
                  plan: tier),
              wallet: _wallet,
              totalMinor: units,
              count: count,
              first: _date)));
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final title = _title.text.trim();
      final total = _total.text.trim();
      final totalChanged = total.isNotEmpty &&
          (total != _initialTotal ||
              _wallet.currency?.toUpperCase() != _initialCurrency);
      final int changed;
      if (_editing) {
        changed = await widget.plans.edit(
          widget.series!,
          includePaid: widget.includePaid,
          title: title == _initialTitle ? null : title,
          totalMinor: totalChanged
              ? installmentMinorUnits(total, _wallet.decimals)
              : null,
          wallet: _walletEdited ? _wallet : null,
          category: _categoryEdited ? _category : null,
          firstDue: DateUtils.isSameDay(_date, _initialDate) ? null : _date,
          note: _applyNote ? _note.text : null,
        );
      } else {
        changed = int.tryParse(_count.text.trim()) ?? 0;
        await widget.plans.create(
          title: title,
          totalMinor: installmentMinorUnits(total, _wallet.decimals),
          count: changed,
          first: _date,
          wallet: _wallet,
          category: _category,
        );
      }
      if (mounted) Navigator.pop(context, changed);
    } on FormatException catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Não foi possível salvar a série.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowAlignment: OverflowBarAlignment.center,
        title: Text(_editing
            ? widget.includePaid
                ? 'Editar toda a série'
                : 'Editar parcelas pendentes'
            : 'Nova compra parcelada'),
        scrollable: true,
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_editing) ...[
                Text(widget.includePaid
                    ? '${_targets.length} de ${widget.series!.count} parcelas disponíveis. '
                        '${_targets.where((row) => row.paid).length} já pagas.'
                    : '${_targets.length} parcelas pendentes.'),
                const SizedBox(height: 14),
              ],
              TextField(
                  enabled: !_busy,
                  controller: _title,
                  maxLength: 100,
                  decoration: const InputDecoration(labelText: 'Título')),
              const SizedBox(height: 10),
              TextField(
                  enabled: !_busy,
                  controller: _total,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: _editing && !widget.includePaid
                        ? 'Total das pendentes'
                        : 'Valor total',
                    suffixText: _wallet.currency?.toUpperCase(),
                  )),
              if (!_editing) ...[
                const SizedBox(height: 10),
                TextField(
                    controller: _count,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Número de parcelas')),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<TransactionWallet>(
                value: _mixedWallets && !_walletEdited ? null : _wallet,
                hint: const Text('Manter contas individuais'),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Conta'),
                items: [
                  for (final item in widget.wallets)
                    DropdownMenuItem(
                        value: item,
                        child: Text(item.name, overflow: TextOverflow.ellipsis))
                ],
                onChanged: _busy
                    ? null
                    : (item) {
                        if (item == null) return;
                        setState(() {
                          if (_editing &&
                              item.currency?.toUpperCase() !=
                                  _wallet.currency?.toUpperCase()) {
                            _total.clear();
                          }
                          _walletEdited = true;
                          _wallet = item;
                        });
                      },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<TransactionCategory>(
                value: _mixedCategories && !_categoryEdited ? null : _category,
                hint: const Text('Manter categorias individuais'),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Categoria'),
                items: [
                  for (final item in widget.categories)
                    DropdownMenuItem(
                        value: item,
                        child: Text(item.name, overflow: TextOverflow.ellipsis))
                ],
                onChanged: _busy
                    ? null
                    : (item) {
                        if (item == null) return;
                        setState(() {
                          _categoryEdited = true;
                          _category = item;
                        });
                      },
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today_outlined),
                title: Text(_editing && !widget.includePaid
                    ? 'Primeiro vencimento pendente'
                    : 'Primeiro vencimento'),
                subtitle: Text(DateFormat('dd/MM/yyyy').format(_date)),
                onTap: _busy
                    ? null
                    : () async {
                        final date = await showDatePicker(
                            context: context,
                            firstDate:
                                DateTime(_date.year < 2000 ? _date.year : 2000),
                            lastDate: DateTime(
                                _date.year > 2100 ? _date.year : 2100, 12, 31),
                            initialDate: _date);
                        if (date != null && mounted) {
                          setState(() => _date = date.copyWith(
                              hour: _date.hour, minute: _date.minute));
                        }
                      },
              ),
              if (!_editing)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _simulate,
                  icon: const Icon(Icons.insights_rounded),
                  label: const Text('Simular antes de salvar',
                      textAlign: TextAlign.center),
                ),
              if (_editing) ...[
                const SizedBox(height: 8),
                Text(widget.includePaid
                    ? 'As alterações se aplicam às parcelas pagas e pendentes. '
                        'A situação e a data de pagamento permanecem registradas.'
                    : 'As parcelas pagas permanecem como estão.'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Substituir observações'),
                  subtitle: const Text(
                      'Aplica a mesma observação às parcelas editadas.'),
                  value: _applyNote,
                  onChanged: _busy
                      ? null
                      : (value) {
                          setState(() => _applyNote = value);
                        },
                ),
                if (_applyNote)
                  TextField(
                    controller: _note,
                    enabled: !_busy,
                    maxLength: NOTE_LIMIT,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        labelText: 'Observação para as parcelas'),
                  ),
              ],
              if (_error != null)
                Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Cancelar', textAlign: TextAlign.center)),
          FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_editing ? 'Salvar parcelas' : 'Criar parcelas',
                  textAlign: TextAlign.center)),
        ],
      );
}

class UpcomingForecastCard extends StatefulWidget {
  const UpcomingForecastCard({super.key});

  @override
  State<UpcomingForecastCard> createState() => _UpcomingForecastCardState();
}

enum _Period { thisMonth, nextMonth, all }

class _UpcomingForecastCardState extends State<UpcomingForecastCard> {
  late final _stream = _watchScheduled();
  _Period _period = _Period.nextMonth;

  Stream<List<Transaction>> _watchScheduled() {
    final table = database.transactions;
    return (database.select(table)
          ..where((row) =>
              row.paid.equals(false) &
              row.skipPaid.equals(false) &
              row.type.isIn([
                TransactionSpecialType.upcoming.index,
                TransactionSpecialType.subscription.index,
                TransactionSpecialType.repetitive.index
              ]))
          ..orderBy([(row) => drift.OrderingTerm.asc(row.dateCreated)]))
        .watch();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final next = DateTime(now.year, now.month + 1);
    final after = DateTime(now.year, now.month + 2);
    final labels = {
      _Period.thisMonth: 'Este mês',
      _Period.nextMonth: 'Próximo mês',
      _Period.all: 'Todo o futuro'
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Próximos pagamentos', style: theme.textTheme.titleLarge),
            const SizedBox(height: 10),
            Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 5,
                children: [
                  for (final period in _Period.values)
                    ChoiceChip(
                        label:
                            Text(labels[period]!, textAlign: TextAlign.center),
                        selected: period == _period,
                        onSelected: (_) => setState(() => _period = period)),
                ]),
            StreamBuilder<List<Transaction>>(
              stream: _stream,
              builder: (context, snapshot) {
                final rows = (snapshot.data ?? <Transaction>[]).where((item) {
                  final date = item.dateCreated;
                  return !item.income &&
                      !date.isBefore(today) &&
                      switch (_period) {
                        _Period.thisMonth => date.isBefore(next),
                        _Period.nextMonth =>
                          !date.isBefore(next) && date.isBefore(after),
                        _Period.all => true,
                      };
                }).toList();
                if (rows.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(snapshot.hasError
                        ? 'Pagamentos indisponíveis.'
                        : 'Nenhum pagamento previsto.'),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in rows.take(4))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event_outlined),
                        title: Text(item.name),
                        subtitle: Text(
                            DateFormat('dd/MM/yyyy').format(item.dateCreated)),
                      ),
                    if (rows.length > 4)
                      Text('Mais ' +
                          (rows.length - 4).toString() +
                          ' pagamentos neste período.'),
                  ],
                );
              },
            ),
            TextButton.icon(
              onPressed: () => pushRoute(context, const InstallmentsPage()),
              icon: const Icon(Icons.receipt_long_outlined),
              label:
                  const Text('Gerenciar parcelas', textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}
