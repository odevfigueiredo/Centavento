import 'dart:convert';
import 'dart:io';
import 'package:budget/database/tables.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'ledger_csv.dart';

class ImportResult {
  const ImportResult(
    this.inserted,
    this.skipped, {
    this.exactMatches = 0,
    this.repairedPending = 0,
  });
  final int inserted, skipped, exactMatches, repairedPending;
}

class LumeImportService {
  LumeImportService(this.db);
  final FinanceDatabase db;

  /// No source CSV is bundled in the application or build workflows.
  /// The receipt is kept in the user's private application documents.
  Future<ImportResult> import(LedgerImportPlan plan, String originalCsv,
      {Directory? receiptDirectory,
      bool skipExactExisting = false,
      bool repairLegacyPending = false}) async {
    if (!plan.canImport)
      throw StateError('Corrija os erros antes de importar.');
    final dir = receiptDirectory ??
        Directory(p.join(
            (await getApplicationSupportDirectory()).path, 'lume', 'imports'));
    await dir.create(recursive: true);
    final receipt = File(p.join(dir.path, '${plan.digest}.csv'));
    if (!await receipt.exists()) {
      final temporaryDirectory = await dir.createTemp('receipt-');
      try {
        final temporary = File(p.join(temporaryDirectory.path, 'export.csv'));
        await temporary.writeAsString(
          originalCsv,
          encoding: utf8,
          flush: true,
        );
        try {
          await temporary.rename(receipt.path);
        } on FileSystemException {
          if (!await receipt.exists()) rethrow;
        }
      } finally {
        await temporaryDirectory.delete(recursive: true);
      }
    }
    return _writePlan(
      plan,
      skipExactExisting: skipExactExisting,
      repairLegacyPending: repairLegacyPending,
    );
  }

  Future<ImportResult> importPendingBackup(
    LedgerImportPlan plan, {
    bool skipExactExisting = true,
  }) {
    if (!plan.canImport ||
        plan.rows.any((row) => row.sourceTransactionId == null)) {
      throw StateError('Selecione um backup válido com pendências.');
    }
    return _writePlan(
      plan,
      skipExactExisting: skipExactExisting,
      repairLegacyPending: false,
    );
  }

  Future<ImportResult> _writePlan(
    LedgerImportPlan plan, {
    required bool skipExactExisting,
    required bool repairLegacyPending,
  }) {
    return db.transaction(() async {
      final wallets = await db.select(db.wallets).get();
      final categories = await db.select(db.categories).get();
      final transactionPk = db.transactions.transactionPk;
      final existingIds = db.selectOnly(db.transactions)
        ..addColumns([transactionPk]);
      final ids = {
        for (final entry in await existingIds.get()) entry.read(transactionPk)!
      };
      final exact = <_ExactTransaction, int>{};
      final identified = <String, Transaction>{};
      if (skipExactExisting || repairLegacyPending) {
        final sourceIds = {
          for (final row in plan.rows) ...[
            row.id,
            if (row.sourceTransactionId case final id?) id,
          ],
        };
        for (final transaction in await db.select(db.transactions).get()) {
          if (sourceIds.contains(transaction.transactionPk)) {
            if (repairLegacyPending) {
              identified[transaction.transactionPk] = transaction;
            }
          } else if (skipExactExisting) {
            final signature = _existingSignature(transaction);
            exact.update(signature, (count) => count + 1, ifAbsent: () => 1);
          }
        }
      }
      final accountIds = <String, String>{
        for (final w in wallets)
          '${w.name}\u0000${(w.currency ?? 'BRL').toUpperCase()}': w.walletPk
      };
      final accountDecimals = <String, int>{};
      for (final row in plan.rows) {
        accountDecimals.update(row.walletKey,
            (scale) => scale >= row.decimals ? scale : row.decimals,
            ifAbsent: () => row.decimals);
      }
      final categoryIds = <String, String>{
        for (final c in categories)
          '${c.mainCategoryPk ?? ''}\u0000${c.name}': c.categoryPk
      };
      var walletOrder = wallets.isEmpty
          ? 0
          : wallets.map((w) => w.order).reduce((a, b) => a > b ? a : b) + 1;
      var categoryOrder = categories.isEmpty
          ? 0
          : categories.map((c) => c.order).reduce((a, b) => a > b ? a : b) + 1;
      var inserted = 0, skipped = 0, exactMatches = 0, repairedPending = 0;
      final now = DateTime.now();
      for (final wallet in wallets) {
        if (!wallet.walletPk.startsWith('lume-wallet-')) continue;
        final currency = (wallet.currency ?? 'brl').toLowerCase();
        final importedScale =
            accountDecimals['${wallet.name}\u0000${currency.toUpperCase()}'];
        if (importedScale == null) continue;
        final decimals =
            wallet.decimals >= importedScale ? wallet.decimals : importedScale;
        if (wallet.currency == currency && wallet.decimals == decimals)
          continue;
        await (db.update(db.wallets)
              ..where((table) => table.walletPk.equals(wallet.walletPk)))
            .write(WalletsCompanion(
          currency: Value(currency),
          decimals: Value(decimals),
          dateTimeModified: Value(now),
        ));
      }
      final categoryColors = <String, ({DateTime date, String color})>{};
      void rememberColor(String key, String? color, DateTime date) {
        if (color == null) return;
        final previous = categoryColors[key];
        if (previous == null ||
            date.isAfter(previous.date) ||
            (date == previous.date && color.compareTo(previous.color) < 0)) {
          categoryColors[key] = (date: date, color: color);
        }
      }

      for (final row in plan.rows) {
        rememberColor(jsonEncode([row.category]), row.categoryColor, row.date);
        if (row.subcategory.isNotEmpty) {
          rememberColor(jsonEncode([row.category, row.subcategory]),
              row.subcategoryColor, row.date);
        }
      }

      // Repair category metadata even on reimport, without overwriting a color
      // already chosen in Centavento or touching existing transactions.
      final categoriesById = {
        for (final category in categories) category.categoryPk: category
      };
      for (final category in categories) {
        if ((!category.categoryPk.startsWith('lume-category-') &&
                !category.categoryPk.startsWith('lume-subcategory-')) ||
            normalizeCsvColor(category.colour) != null) {
          continue;
        }
        final parent = categoriesById[category.mainCategoryPk];
        final key = jsonEncode([
          if (parent != null) parent.name,
          category.name,
        ]);
        final color = categoryColors[key]?.color;
        if (color == null) continue;
        await (db.update(db.categories)
              ..where((table) => table.categoryPk.equals(category.categoryPk)))
            .write(CategoriesCompanion(
          colour: Value(color),
          dateTimeModified: Value(now),
        ));
      }
      for (final row in plan.rows) {
        if (ids.contains(row.id) || ids.contains(row.sourceTransactionId)) {
          final previous = identified[row.id];
          if (previous != null &&
              row.explicitPaid == false &&
              previous.methodAdded == MethodAdded.csv &&
              previous.paid &&
              previous.originalDateDue == null) {
            final wallet = accountIds[row.walletKey];
            final category = categoryIds['\u0000${row.category}'];
            final subcategory = row.subcategory.isEmpty
                ? null
                : categoryIds['$category\u0000${row.subcategory}'];
            final sameHistoricalRow = wallet != null &&
                category != null &&
                _existingSignature(previous) ==
                    _csvSignature(
                      row,
                      wallet,
                      category,
                      subcategory,
                      date: row.date,
                      paid: true,
                      type: _csvType(row),
                    );
            if (sameHistoricalRow) {
              await (db.update(db.transactions)
                    ..where((table) => table.transactionPk.equals(row.id)))
                  .write(TransactionsCompanion(
                paid: const Value(false),
                type: Value(_csvType(row) ?? TransactionSpecialType.upcoming),
                dateCreated: Value(row.ledgerDate),
                originalDateDue: Value(row.dueDate ?? row.ledgerDate),
                dateTimeModified: Value(now),
              ));
              repairedPending++;
              continue;
            }
          }
          skipped++;
          continue;
        }
        final seed = row.id.split('-')[2].substring(0, 32);
        var walletId = accountIds[row.walletKey];
        if (walletId == null) {
          walletId = 'lume-wallet-$seed';
          await db.into(db.wallets).insert(WalletsCompanion.insert(
              walletPk: Value(walletId),
              name: row.account,
              order: walletOrder++,
              currency: Value(row.currency.toLowerCase()),
              decimals: Value(accountDecimals[row.walletKey]!),
              dateTimeModified: Value(now),
              colour: const Value('0xff5ee5b0')));
          accountIds[row.walletKey] = walletId;
        }
        final mainKey = '\u0000${row.category}';
        var categoryId = categoryIds[mainKey];
        if (categoryId == null) {
          categoryId = 'lume-category-$seed';
          await db.into(db.categories).insert(CategoriesCompanion.insert(
              categoryPk: Value(categoryId),
              name: row.category,
              order: categoryOrder++,
              income: Value(row.income),
              colour: Value(categoryColors[jsonEncode([row.category])]?.color),
              iconName: Value(_nullable(row.source['icon']!)),
              emojiIconName: Value(_nullable(row.source['emoji']!)),
              dateTimeModified: Value(now)));
          categoryIds[mainKey] = categoryId;
        }
        String? subId;
        if (row.subcategory.isNotEmpty) {
          final subKey = '$categoryId\u0000${row.subcategory}';
          subId = categoryIds[subKey];
          if (subId == null) {
            subId = 'lume-subcategory-$seed';
            await db.into(db.categories).insert(CategoriesCompanion.insert(
                categoryPk: Value(subId),
                name: row.subcategory,
                order: categoryOrder++,
                mainCategoryPk: Value(categoryId),
                colour: Value(
                    categoryColors[jsonEncode([row.category, row.subcategory])]
                        ?.color),
                income: Value(row.income),
                iconName:
                    Value(_nullable(row.source['subcategory icon'] ?? '')),
                emojiIconName:
                    Value(_nullable(row.source['subcategory emoji'] ?? '')),
                dateTimeModified: Value(now)));
            categoryIds[subKey] = subId;
          }
        }
        final type = _csvType(row) ??
            (row.paid ? null : TransactionSpecialType.upcoming);
        final due = row.dueDate ?? (row.paid ? null : row.ledgerDate);
        if (skipExactExisting) {
          final signature = _csvSignature(
            row,
            walletId,
            categoryId,
            subId,
            type: type,
            date: row.ledgerDate,
            due: due,
            paid: row.paid,
          );
          final available = exact[signature] ?? 0;
          if (available > 0) {
            exact[signature] = available - 1;
            exactMatches++;
            skipped++;
            continue;
          }
        }
        await db.into(db.transactions).insert(TransactionsCompanion.insert(
            transactionPk: Value(row.id),
            name: row.source['title']!,
            amount: row.amount,
            note: row.source['note']!,
            categoryFk: categoryId,
            subCategoryFk: Value(subId),
            walletFk: Value(walletId),
            dateCreated: Value(row.ledgerDate),
            dateTimeModified: Value(now),
            originalDateDue: Value(due),
            income: Value(row.income),
            paid: Value(row.paid),
            type: Value(type),
            methodAdded:
                Value(row.sourceTransactionId == null ? MethodAdded.csv : null),
            createdAnotherFutureTransaction: const Value(true),
            upcomingTransactionNotification: const Value(false),
            periodLength: const Value(null),
            reoccurrence: const Value(null)));
        ids.add(row.id);
        inserted++;
      }
      return ImportResult(inserted, skipped,
          exactMatches: exactMatches, repairedPending: repairedPending);
    });
  }

  String? _nullable(String value) => value.trim().isEmpty ? null : value;
}

typedef _ExactTransaction = ({
  String title,
  double amount,
  String note,
  String wallet,
  String category,
  String? subcategory,
  int date,
  int? due,
  bool paid,
  bool income,
  TransactionSpecialType? type,
});

int _seconds(DateTime value) => value.millisecondsSinceEpoch ~/ 1000;

_ExactTransaction _existingSignature(Transaction row) => (
      title: row.name,
      amount: row.amount,
      note: row.note.replaceAll('\r\n', '\n'),
      wallet: row.walletFk,
      category: row.categoryFk,
      subcategory: row.subCategoryFk,
      date: _seconds(row.dateCreated),
      due: row.paid ? null : _seconds(row.originalDateDue ?? row.dateCreated),
      paid: row.paid,
      income: row.income,
      type: row.type,
    );

TransactionSpecialType? _csvType(LedgerCsvRow row) {
  for (final type in TransactionSpecialType.values) {
    if (row.type == type.toString()) return type;
  }
  return null;
}

_ExactTransaction _csvSignature(
  LedgerCsvRow row,
  String wallet,
  String category,
  String? subcategory, {
  required DateTime date,
  DateTime? due,
  required bool paid,
  required TransactionSpecialType? type,
}) =>
    (
      title: row.source['title']!,
      amount: row.amount,
      note: row.source['note']!.replaceAll('\r\n', '\n'),
      wallet: wallet,
      category: category,
      subcategory: subcategory,
      date: _seconds(date),
      due: paid ? null : _seconds(due ?? date),
      paid: paid,
      income: row.income,
      type: type,
    );
