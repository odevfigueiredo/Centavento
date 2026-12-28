import 'dart:math' as math;

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:budget/widgets/transactionLedgerPresentation.dart'
    show ledgerMoney;
import 'package:budget/widgets/openPopup.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:provider/provider.dart';

class HomeTransactions extends StatefulWidget {
  const HomeTransactions({super.key, required this.selectedSlidingSelector});

  final int selectedSlidingSelector;

  static const maxEntries = 7;

  @override
  State<HomeTransactions> createState() => _HomeTransactionsState();
}

class _HomeTransactionsState extends State<HomeTransactions> {
  Stream<List<TransactionWithCategory>>? _rows;
  (int, int, bool, DateTime)? _lastQuery;

  Stream<List<TransactionWithCategory>> _watch(int limit) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final mode = widget.selectedSlidingSelector;
    final future = appStateSettings['futureTransactionDaysHomePage'] as int;
    final byIncome =
        appStateSettings['homePageTransactionsListIncomeAndExpenseOnly'] ==
            true;
    final query = (limit, mode, byIncome, today.add(Duration(days: future)));
    if (_lastQuery != query || _rows == null) {
      _lastQuery = query;
      _rows = database.getTransactionCategoryWithDay(
        today.justDay(monthOffset: -1),
        today.justDay(dayOffset: future),
        limit: limit,
        prioritizeBefore: today.justDay(dayOffset: 1),
        budgetTransactionFilters: null,
        memberTransactionFilters: null,
        searchFilters: SearchFilters(
          expenseIncome: [
            if (byIncome && mode == 2) ExpenseIncome.expense,
            if (byIncome && mode == 3) ExpenseIncome.income,
          ],
          positiveCashFlow: !byIncome && mode != 1 ? mode == 3 : null,
        ),
      );
    }
    return _rows!;
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final portuguese = locale.languageCode == 'pt';
    final scaler = MediaQuery.textScalerOf(context);
    final text = Theme.of(context).textTheme;
    final major = math.max(
        text.bodyMedium?.fontSize ?? 14, text.labelLarge?.fontSize ?? 14);
    final minor = text.bodySmall?.fontSize ?? 12;
    final rowHeight =
        math.max(50.0, 8 + 1.48 * (scaler.scale(major) + scaler.scale(minor)));
    return LayoutBuilder(builder: (context, box) {
      final count =
          math.min(HomeTransactions.maxEntries, box.maxHeight ~/ rowHeight);
      if (count <= 0) return const SizedBox.shrink();
      return StreamBuilder<List<TransactionWithCategory>>(
        stream: _watch(count),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
                child: Text(portuguese
                    ? 'Não foi possível carregar os lançamentos.'
                    : 'Unable to load transactions.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: LinearProgressIndicator());
          }
          final rows = snapshot.data!;
          if (rows.isEmpty) {
            return Center(
                child: Text(portuguese
                    ? 'Nenhum lançamento no período.'
                    : 'No transactions in this period.'));
          }
          return ListView.builder(
            key: const ValueKey('recent-preview-list'),
            primary: false,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemExtent: rowHeight,
            itemCount: math.min(count, rows.length),
            itemBuilder: (context, index) =>
                _RecentEntry(row: rows[index], locale: locale),
          );
        },
      );
    });
  }
}

class _RecentEntry extends StatelessWidget {
  const _RecentEntry({required this.row, required this.locale});

  final TransactionWithCategory row;
  final Locale locale;

  @override
  Widget build(BuildContext context) {
    final transaction = row.transaction;
    final wallets = context.watch<AllWallets>();
    final account = wallets.indexedByPk[transaction.walletFk];
    final title = transaction.name.trim().isEmpty
        ? (row.subCategory ?? row.category).name
        : transaction.name;
    final amount = account == null
        ? convertToMoney(wallets, transaction.amount,
            currencyKey: '',
            displayLocale: locale.toString(),
            forceDefaultNumberFormatter: true)
        : ledgerMoney(wallets, transaction.amount, account,
            displayLocale: locale.toString());
    final day =
        DateFormat.Md(locale.toString()).format(transaction.dateCreated);
    final theme = Theme.of(context);
    final status = transaction.paid == true
        ? null
        : (transaction.skipPaid ? 'skipped' : 'not-paid').tr();
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => pushRoute(
            context,
            AddTransactionPage(
              transaction: transaction,
              routesToPopAfterDelete: RoutesToPopAfterDelete.One,
            )),
        child: LayoutBuilder(builder: (context, box) {
          return Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
            child: Row(
              children: [
                CategoryIcon(
                    category: row.subCategory ?? row.category,
                    size: 19,
                    sizePadding: 12,
                    enableTooltip: false,
                    canEditByLongPress: false),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      Text(
                          transaction.name.trim().isEmpty
                              ? row.subCategory == null
                                  ? day
                                  : '$day · ${row.category.name}'
                              : '$day · ${row.subCategory?.name ?? row.category.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .40),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(amount,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: getColor(
                                  context,
                                  transaction.amount < 0
                                      ? 'expenseAmount'
                                      : 'incomeAmount'),
                            )),
                      ),
                      if (status != null)
                        Text(status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            )),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}
