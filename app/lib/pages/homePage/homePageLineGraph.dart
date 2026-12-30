import 'package:budget/lume/play_access.dart' show appearanceValue;
import 'package:budget/lume/dashboard_card_row.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/budgetPage.dart';
import 'package:budget/pages/exchangeRatesPage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/globalLoadingProgress.dart';
import 'package:budget/widgets/util/keepAliveClientMixin.dart';
import 'package:budget/widgets/lineGraph.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

enum LineGraphDisplay {
  Default30Days,
  CustomStartDate,
  Budget,
  AllTime,
}

class HomePageLineGraph extends StatelessWidget {
  const HomePageLineGraph({super.key, required this.selectedSlidingSelector});
  final int selectedSlidingSelector;
  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final wallets = context.watch<AllWallets>();
    final selectedPk = context.watch<SelectedWalletPk>().selectedWalletPk;
    final current = wallets.indexedByPk[selectedPk] ??
        (wallets.list.isEmpty ? null : wallets.list.first);
    final needsRates = !canAggregateHomeWallets(wallets);
    final scopedWallet = needsRates ? current : null;
    final radius = (appearanceValue(appStateSettings,'lumeRadius') as num? ?? 22).toDouble();
    final isTypeOnly =
        appStateSettings['homePageTransactionsListIncomeAndExpenseOnly'] ==
            true;
    final searchFilters = SearchFilters(
      walletPks: scopedWallet == null ? [] : [scopedWallet.walletPk],
      expenseIncome: isTypeOnly
          ? [
              if (selectedSlidingSelector == 2) ExpenseIncome.expense,
              if (selectedSlidingSelector == 3) ExpenseIncome.income,
            ]
          : [],
      positiveCashFlow: isTypeOnly || selectedSlidingSelector == 1
          ? null
          : selectedSlidingSelector == 3,
    );
    final display = appStateSettings['lineGraphDisplayType'];
    final showBudget = display == LineGraphDisplay.Budget.index;
    final label = showBudget
        ? portuguese
            ? 'Histórico do orçamento'
            : 'Budget history'
        : portuguese
            ? 'Evolução dos lançamentos'
            : 'Transaction history';
    final subtitle = showBudget
        ? null
        : scopedWallet == null
            ? (current?.currency?.toUpperCase())
            : [scopedWallet.name, scopedWallet.currency?.toUpperCase()]
                .whereType<String>()
                .join(' · ');

    Widget chart;
    if (showBudget) {
      chart = needsRates
          ? Align(
              alignment: Alignment.center,
              child: TextButton.icon(
                icon: const Icon(Icons.currency_exchange_rounded, size: 18),
                label: Text(
                    portuguese ? 'Configurar câmbio' : 'Set exchange rates', textAlign: TextAlign.center),
                onPressed: () => pushRoute(context, const ExchangeRates()),
              ),
            )
          : StreamBuilder<Budget>(
              stream: database.getBudget(
                  appStateSettings['lineGraphReferenceBudgetPk'].toString()),
              builder: (context, snapshot) {
                if (snapshot.data case final Budget budget) {
                  return BudgetLineGraph(
                    key: ValueKey(budget.budgetPk),
                    budget: budget,
                    dateForRange: DateTime.now(),
                    budgetRange: getBudgetDate(budget, DateTime.now()),
                    isPastBudget: false,
                    selectedCategory: null,
                    showPastSpending: false,
                  );
                }
                return const SizedBox.shrink();
              },
            );
    } else {
      chart = PastSpendingGraph(
        key: ValueKey(scopedWallet?.walletPk),
        isIncome: null,
        searchFilters: searchFilters,
        walletPks: scopedWallet == null ? null : [scopedWallet.walletPk],
        allTimeUpToFirstTransaction: display == LineGraphDisplay.AllTime.index,
        customStartDate: display == LineGraphDisplay.CustomStartDate.index
            ? DateTime.tryParse(
                appStateSettings['lineGraphStartDate'] as String? ?? '')
            : null,
      );
    }
    return KeepAliveClientMixin(
      child: Padding(
        padding: DashboardCardRow.cardMargin,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(radius),
            border: appearanceValue(appStateSettings,'lumeSurfaceLines') == false
                ? null
                : Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    if (needsRates)
                      Text(
                        showBudget
                            ? portuguese
                                ? 'Informe as taxas para consolidar as moedas do orçamento.'
                                : 'Enter exchange rates to combine budget currencies.'
                            : portuguese
                                ? 'O gráfico exibe somente esta conta porque há moedas sem cotação.'
                                : 'The chart shows only this account because exchange rates are missing.',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              chart,
            ],
          ),
        ),
      ),
    );
  }
}

bool canAggregateHomeWallets(AllWallets wallets) {
  final currencies = {for (final wallet in wallets.list) wallet.currency};
  if (currencies.length <= 1) return true;
  final manual = appStateSettings['customCurrencyAmounts'] as Map?;
  final cached = appStateSettings['cachedCurrencyExchange'] as Map?;
  return currencies.every((currency) {
    if (currency == null || currency.isEmpty) return false;
    final rate = manual?[currency] ?? cached?[currency];
    if (rate == null) return currency.toLowerCase() == 'usd';
    return rate is num && rate.isFinite && rate > 0;
  });
}

class PastSpendingGraph extends StatelessWidget {
  const PastSpendingGraph({
    super.key,
    required this.isIncome,
    this.monthsToLoad = 1,
    this.customStartDate,
    this.customEndDate,
    this.walletPks,
    this.extraLeftPaddingIfSmall = 0,
    this.followCustomPeriodCycle = false,
    this.cycleSettingsExtension = "",
    this.searchFilters,
    this.forcedDateTimeRange,
    this.hideIfOnlyOneEntry = false,
    this.builder,
    this.allTimeUpToFirstTransaction = false,
  });
  final bool? isIncome;
  final int monthsToLoad;
  final DateTime? customStartDate;
  final DateTime? customEndDate;
  final List<String>? walletPks;
  final double extraLeftPaddingIfSmall;
  final bool followCustomPeriodCycle;
  final String cycleSettingsExtension;
  final SearchFilters? searchFilters;
  final DateTimeRange? forcedDateTimeRange;
  final bool hideIfOnlyOneEntry;
  final Widget Function(Widget)? builder;
  final bool allTimeUpToFirstTransaction;

  Widget buildLineChart(BuildContext context,
      {DateTime? earliestTransactionDate, DateTime? latestTransactionDate}) {
    DateTime? customStartDateCheckedNull =
        earliestTransactionDate ?? customStartDate;
    if (customStartDate?.isAfter(DateTime.now()) ?? false) {
      customStartDateCheckedNull = DateTime.now();
    }
    DateTime customStartDateChecked = customStartDateCheckedNull ??
        DateTime.now().justDay(monthOffset: -monthsToLoad);

    DateTime customEndDateChecked =
        customEndDate ?? latestTransactionDate ?? DateTime.now();

    // Days limit no longer needed, it was incorporated into calculatePoints()
    // by using 'resolution'
    // int daysLimit = 365 * 250;
    // Duration difference =
    //     customStartDateChecked.difference(customEndDateChecked);
    // if (difference.inDays.abs() > daysLimit) {
    //   print("daysLimitReached!");
    //   customStartDateChecked =
    //       customEndDateChecked.subtract(Duration(days: daysLimit));
    // }

    return StreamBuilder<double?>(
      stream: database.getTotalBeforeStartDateInTimeRangeFromCategories(
        customStartDateChecked,
        [],
        true,
        true,
        isIncome,
        null,
        null,
        walletPks: walletPks,
        allWallets: Provider.of<AllWallets>(context),
        followCustomPeriodCycle: followCustomPeriodCycle,
        cycleSettingsExtension: cycleSettingsExtension,
        searchFilters: searchFilters,
        forcedDateTimeRange: forcedDateTimeRange,
      ),
      builder: (context, snapshotTotalSpentBefore) {
        if (snapshotTotalSpentBefore.hasData) {
          double totalSpentBefore = appStateSettings["ignorePastAmountSpent"]
              ? 0
              : snapshotTotalSpentBefore.data!;
          return StreamBuilder<List<Transaction>>(
            stream: database.getTransactionsInTimeRangeFromCategories(
              customStartDateChecked,
              customEndDateChecked,
              null,
              null,
              true,
              isIncome,
              null,
              null,
              walletPks: walletPks,
              followCustomPeriodCycle: followCustomPeriodCycle,
              cycleSettingsExtension: cycleSettingsExtension,
              searchFilters: searchFilters,
              forcedDateTimeRange: forcedDateTimeRange,
            ),
            builder: (context, snapshot) {
              if (snapshot.hasData) {
                return FutureBuilder<List<Pair>>(
                  future: compute(
                    calculatePoints,
                    CalculatePointsParams(
                      transactions: snapshot.data ?? [],
                      customStartDate: customStartDateChecked,
                      customEndDate: customEndDateChecked,
                      totalSpentBefore: totalSpentBefore,
                      isIncome: isIncome,
                      allWallets:
                          Provider.of<AllWallets>(context, listen: false),
                      showCumulativeSpending:
                          appStateSettings["showCumulativeSpending"],
                      appStateSettingsPassed: appStateSettings,
                    ),
                  ),
                  builder: (context, snapshotPoints) {
                    Widget lineChartWidget;
                    if (snapshotPoints.hasData == false) {
                      lineChartWidget = IndeterminateProgressBar();
                    } else {
                      List<Pair> points = snapshotPoints.data ?? [];
                      if (points.length <= 1 && hideIfOnlyOneEntry == true) {
                        return SizedBox.shrink();
                      }
                      lineChartWidget = LineChartWrapper(
                        points: [points],
                        isCurved: true,
                        extraLeftPaddingIfSmall: extraLeftPaddingIfSmall,
                        amountBefore: totalSpentBefore,
                        endDate: customEndDateChecked,
                      );
                    }
                    if (builder != null) {
                      return builder!(lineChartWidget);
                    } else {
                      return lineChartWidget;
                    }
                  },
                );
              }
              return SizedBox.shrink();
            },
          );
        }
        return SizedBox.shrink();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (allTimeUpToFirstTransaction) {
      return StreamBuilder<EarliestLatestDateTime?>(
        stream: database.watchEarliestLatestTransactionDateTime(
            searchFilters: searchFilters),
        builder: (context, snapshot) {
          if (snapshot.hasData == false) return SizedBox.shrink();
          return buildLineChart(
            context,
            earliestTransactionDate: snapshot.data?.earliest,
            latestTransactionDate: snapshot.data?.latest,
          );
        },
      );
    }
    return buildLineChart(context);
  }
}

class CalculatePointsParams {
  final List<Transaction> transactions;
  final DateTime customStartDate;
  final DateTime customEndDate;
  final double totalSpentBefore;
  final bool? isIncome;
  final bool? removeBalanceCorrection;
  final AllWallets allWallets;
  final bool showCumulativeSpending;
  final Map<String, dynamic> appStateSettingsPassed;
  final bool invertPolarity;
  final bool cycleThroughAllDays;
  final bool isPaidOnly;

  CalculatePointsParams({
    required this.transactions,
    required this.customStartDate,
    required this.customEndDate,
    required this.totalSpentBefore,
    required this.isIncome,
    this.removeBalanceCorrection = null,
    required this.allWallets,
    required this.showCumulativeSpending,
    required this.appStateSettingsPassed,
    this.invertPolarity = false,
    this.cycleThroughAllDays = false,
    this.isPaidOnly = false,
  });
}

List<Pair> calculatePoints(CalculatePointsParams p) {
  double cumulativeTotal = p.totalSpentBefore;
  List<Pair> points = [];
  Map<DateTime, double> dailyTotals = {};
  double transactionsBeforeStartDateTotal = 0;
  int invertPolarity = p.invertPolarity ? -1 : 1;

  for (Transaction transaction in p.transactions) {
    // Remove balance correction transactions if not showing all transactions
    if (p.isIncome != null && transaction.categoryFk == "0") continue;

    if (p.removeBalanceCorrection == true && transaction.categoryFk == "0")
      continue;

    if (p.isPaidOnly && transaction.paid == false) continue;

    DateTime day = transaction.dateCreated.justDay();
    double amount = transaction.amount *
        amountRatioToPrimaryCurrencyGivenPk(
          p.allWallets,
          transaction.walletFk,
          appStateSettingsPassed: p.appStateSettingsPassed,
        ) *
        invertPolarity;

    if (p.customStartDate.millisecondsSinceEpoch >
        transaction.dateCreated.millisecondsSinceEpoch) {
      transactionsBeforeStartDateTotal += (transaction.amount *
              (amountRatioToPrimaryCurrencyGivenPk(
                p.allWallets,
                transaction.walletFk,
                appStateSettingsPassed: p.appStateSettingsPassed,
              ))) *
          invertPolarity;
    }

    dailyTotals[day] = (dailyTotals[day] ?? 0) + amount;
  }

  cumulativeTotal += transactionsBeforeStartDateTotal;

  if (p.cycleThroughAllDays) {
    int index = -1;
    for (DateTime indexDay = p.customStartDate;
        indexDay.compareTo(p.customEndDate) <= 0;
        indexDay = indexDay.justDay(dayOffset: 1)) {
      index++;
      if (indexDay == p.customStartDate) {
        indexDay = p.customStartDate.justDay();
      }

      double totalForDay = dailyTotals[indexDay] ?? 0;
      cumulativeTotal += totalForDay;
      points.add(
        Pair(
          index.toDouble(),
          p.showCumulativeSpending ? cumulativeTotal : totalForDay,
          dateTime: indexDay,
        ),
      );
    }
  } else {
    // Higher number is more resolution!
    // Means for every resolutionThreshold point, it will skip one
    double resolutionThreshold = 500;
    double resolution =
        (dailyTotals.length / resolutionThreshold).round().toDouble();
    if (resolution <= 1) resolution = 1;

    DateTime customStartDateStatic = p.customStartDate.justDay();

    DateTime customEndDateStatic = p.customEndDate.justDay();

    final List<DateTime> filteredDates = dailyTotals.keys
        .where((date) =>
            !date.isBefore(customStartDateStatic) &&
            !date.isAfter(customEndDateStatic))
        .toList();

    if (!filteredDates.contains(customStartDateStatic))
      filteredDates.add(customStartDateStatic);

    if (!filteredDates.contains(customEndDateStatic))
      filteredDates.insert(0, customEndDateStatic);

    // We assume the transactions are passed in in order!

    for (int i = filteredDates.length - 1; i >= 0; i--) {
      DateTime indexDay = filteredDates[i];
      int index = indexDay.difference(customStartDateStatic).inDays;
      double totalForDay = dailyTotals[indexDay] ?? 0;
      cumulativeTotal += totalForDay;
      if (indexDay != customStartDateStatic &&
          indexDay != customEndDateStatic &&
          index % resolution >= 1) continue;
      points.add(
        Pair(
          index.toDouble(),
          p.showCumulativeSpending ? cumulativeTotal : totalForDay,
          dateTime: indexDay,
        ),
      );
    }
  }

  return points;
}
