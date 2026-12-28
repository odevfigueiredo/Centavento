import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:flutter/material.dart';

Color transactionCategoryColor(
    BuildContext context, TransactionCategory? category,
    {Color? background}) {
  final scheme = Theme.of(context).colorScheme;
  if (category == null) return scheme.onSurfaceVariant;
  return readableForeground(
    categoryIdentityColor(category.categoryPk, category.colour),
    background ?? scheme.surface,
    appStateSettings['increaseTextContrast'] == true ? 7 : 4.5,
  );
}

class TransactionLabel extends StatelessWidget {
  const TransactionLabel({
    required this.transaction,
    this.category,
    this.categoryColor,
    this.wrap = false,
    required this.fontSize,
    super.key,
  });
  final Transaction transaction;
  final TransactionCategory? category;
  final Color? categoryColor;
  final bool wrap;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return transaction.name.trim().isNotEmpty
        ? TransactionTitleNameLabel(
            transaction: transaction, fontSize: fontSize, wrap: wrap)
        : TransactionCategoryNameLabel(
            transaction: transaction,
            category: category,
            fontSize: fontSize,
            textColor: categoryColor,
            wrap: wrap);
  }
}

class TransactionTitleNameLabel extends StatelessWidget {
  const TransactionTitleNameLabel({
    required this.transaction,
    required this.fontSize,
    this.wrap = false,
    super.key,
  });
  final Transaction transaction;
  final double fontSize;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final fades = appStateSettings['fadeTransactionNameOverflows'] != false;
    return TextFont(
      text: transaction.name,
      fontSize: fontSize,
      fontWeight: FontWeight.w600,
      maxLines: wrap ? 2 : (fades ? 1 : null),
      overflow:
          wrap ? TextOverflow.ellipsis : (fades ? TextOverflow.fade : null),
      softWrap: wrap || !fades,
    );
  }
}

class TransactionCategoryNameLabel extends StatelessWidget {
  const TransactionCategoryNameLabel({
    required this.transaction,
    this.category,
    this.textColor,
    this.wrap = false,
    required this.fontSize,
    super.key,
  });
  final Transaction transaction;
  final TransactionCategory? category;
  final Color? textColor;
  final double fontSize;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final fades = appStateSettings['fadeTransactionNameOverflows'] != false;
    Widget label(TransactionCategory item) => TextFont(
          text: item.name,
          fontSize: fontSize,
          textColor: textColor,
          maxLines: wrap ? 2 : (fades ? 1 : null),
          overflow:
              wrap ? TextOverflow.ellipsis : (fades ? TextOverflow.fade : null),
          softWrap: wrap || !fades,
        );
    final item = category;
    if (item != null) return label(item);
    return StreamBuilder<TransactionCategory?>(
      stream: (database.select(database.categories)
            ..where((row) => row.categoryPk.equals(transaction.categoryFk)))
          .watchSingleOrNull(),
      builder: (context, snapshot) => snapshot.data == null
          ? const SizedBox.shrink()
          : label(snapshot.data!),
    );
  }
}

Future<String> getTransactionLabel(Transaction transaction,
    {TransactionCategory? category}) async {
  if (transaction.name.trim() == "") {
    if (category == null) {
      TransactionCategory categorySearch =
          await database.getCategory(transaction.categoryFk).$2;
      return categorySearch.name.capitalizeFirst;
    } else {
      return category.name.capitalizeFirst;
    }
  } else {
    return transaction.name.capitalizeFirst;
  }
}

String getTransactionLabelSync(
    Transaction transaction, TransactionCategory? category) {
  if (transaction.name.trim() == "") {
    return category?.name.capitalizeFirst ?? transaction.name.capitalizeFirst;
  } else {
    return transaction.name.capitalizeFirst;
  }
}
