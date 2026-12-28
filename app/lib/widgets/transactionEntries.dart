import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/walletDetailsPage.dart';
import 'package:budget/widgets/animatedExpanded.dart';
import 'package:budget/widgets/countNumber.dart';
import 'package:budget/widgets/dateDivider.dart';
import 'package:budget/widgets/transactionLedgerPresentation.dart';
import 'package:budget/widgets/openContainerNavigation.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/transactionEntry/transactionEntry.dart';
import 'package:budget/widgets/viewAllTransactionsButton.dart';
import 'package:flutter/material.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/noResults.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/widgets/ghostTransactions.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_sticky_header/flutter_sticky_header.dart';
import 'package:implicitly_animated_reorderable_list/implicitly_animated_reorderable_list.dart';
import 'package:implicitly_animated_reorderable_list/transitions.dart';
import 'package:provider/provider.dart';
import 'package:sliver_tools/sliver_tools.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/randomConstants.dart';
import 'package:sticky_and_expandable_list/sticky_and_expandable_list.dart';
import 'package:budget/widgets/openBottomSheet.dart';

enum TransactionEntriesRenderType {
  slivers,
  sliversNotSticky,
  implicitlyAnimatedSlivers,
  nonSlivers,
  implicitlyAnimatedNonSlivers,
}

class TransactionEntries extends StatefulWidget {
  const TransactionEntries(
    this.startDay,
    this.endDay, {
    this.renderType = TransactionEntriesRenderType.implicitlyAnimatedSlivers,
    this.search = "",
    this.categoryFks,
    this.categoryFksExclude,
    this.walletFks = const [],
    this.onSelected,
    this.listID,
    this.budgetTransactionFilters,
    this.memberTransactionFilters,
    this.member,
    this.onlyShowTransactionsBelongingToBudgetPk,
    this.budget,
    this.dateDividerColor,
    this.transactionBackgroundColor,
    this.categoryTintColor,
    this.useHorizontalPaddingConstrained = true,
    this.showNoResults = true,
    this.noSearchResultsVariation = false,
    this.noResultsMessage,
    this.searchFilters,
    this.limit = 2500,
    this.limitPerDay = 250,
    this.pastDaysLimitToShow,
    this.includeDateDivider = true,
    this.allowSelect = true,
    this.showObjectivePercentage = true,
    this.noResultsPadding,
    this.noResultsExtraWidget,
    this.totalCashFlowExtraWidget,
    this.showTotalCashFlow = false,
    this.ledgerPresentation = false,
    this.pinLedgerDays = false,
    this.enableSpendingSummary = false,
    this.showSpendingSummary = false,
    this.onLongPressSpendingSummary,
    this.allowOpenIntoObjectiveLoanPage = true,
    this.showNumberOfDaysUntilForFutureDates = false,
    this.showExcludedBudgetTag,
    this.enableFutureTransactionsCollapse = true,
    this.initialLoadLimit,
    super.key,
  });
  final TransactionEntriesRenderType renderType;
  final DateTime? startDay;
  final DateTime? endDay;
  final String search;
  final List<String>? categoryFks;
  final List<String>? categoryFksExclude;
  final List<String> walletFks;
  final Function(Transaction, bool)? onSelected;
  final String? listID;
  final List<BudgetTransactionFilters>? budgetTransactionFilters;
  final List<String>? memberTransactionFilters;
  final String? member;
  final String? onlyShowTransactionsBelongingToBudgetPk;
  final Budget? budget;
  final Color? dateDividerColor;
  final Color? transactionBackgroundColor;
  final Color? categoryTintColor;
  final bool useHorizontalPaddingConstrained;
  final int limit;
  final bool showNoResults;
  final bool noSearchResultsVariation;
  final String? noResultsMessage;
  final SearchFilters? searchFilters;
  final int? pastDaysLimitToShow;
  final bool includeDateDivider;
  final bool allowSelect;
  final bool showObjectivePercentage;
  final EdgeInsetsDirectional? noResultsPadding;
  final Widget? noResultsExtraWidget;
  final Widget? totalCashFlowExtraWidget;
  final int limitPerDay;
  final bool showTotalCashFlow;
  final bool ledgerPresentation;
  final bool pinLedgerDays;
  final bool enableSpendingSummary;
  final bool showSpendingSummary;
  final VoidCallback? onLongPressSpendingSummary;
  final bool allowOpenIntoObjectiveLoanPage;
  final bool showNumberOfDaysUntilForFutureDates;
  final bool Function(Transaction transaction)? showExcludedBudgetTag;
  final bool enableFutureTransactionsCollapse;
  // Note this limit restricts the net total calculation for the list!
  final int? initialLoadLimit;

  @override
  State<TransactionEntries> createState() => _TransactionEntriesState();
}

class _TransactionEntriesState extends State<TransactionEntries> {
  late bool loadAll =
      appStateSettings["restrictAmountOfInitiallyLoadedTransactions"] == true
          ? widget.initialLoadLimit == null
              ? true
              : false
          : true;

  Widget createTransactionEntry(
    List<TransactionWithCategory> transactionListForDay,
    TransactionWithCategory item,
    int index,
    bool enableFutureTransactionsDivider,
  ) {
    return TransactionEntry(
      transactionBefore:
          nullIfIndexOutOfRange(transactionListForDay, index - 1)?.transaction,
      transactionAfter:
          nullIfIndexOutOfRange(transactionListForDay, index + 1)?.transaction,
      categoryTintColor: widget.categoryTintColor,
      useHorizontalPaddingConstrained: widget.useHorizontalPaddingConstrained,
      containerColor: widget.transactionBackgroundColor,
      key: ValueKey(item.transaction.transactionPk),
      ledgerPresentation: widget.ledgerPresentation,
      category: item.category,
      subCategory: item.subCategory,
      budget: item.budget,
      objective: item.objective,
      objectiveLoan: item.objectiveLoan,
      openPage: AddTransactionPage(
        transaction: item.transaction,
        routesToPopAfterDelete: RoutesToPopAfterDelete.One,
      ),
      transaction: item.transaction,
      onSelected: (Transaction transaction, bool selected) {
        widget.onSelected?.call(transaction, selected);
      },
      listID: widget.listID,
      allowSelect: widget.allowSelect,
      showObjectivePercentage: widget.showObjectivePercentage,
      allowOpenIntoObjectiveLoanPage: widget.allowOpenIntoObjectiveLoanPage,
      showExcludedBudgetTag: widget.showExcludedBudgetTag,
      enableFutureTransactionsDivider: enableFutureTransactionsDivider,
    );
  }

  Widget transactionEntryListBuilder(double? initialNetValue) {
    return StreamBuilder<List<TransactionWithCategory>>(
      stream: database.getTransactionCategoryWithDay(
        widget.startDay,
        widget.endDay,
        search: widget.search,
        categoryFks: widget.categoryFks,
        categoryFksExclude: widget.categoryFksExclude,
        walletFks: widget.walletFks,
        budgetTransactionFilters: widget.budgetTransactionFilters,
        memberTransactionFilters: widget.memberTransactionFilters,
        member: widget.member,
        onlyShowTransactionsBelongingToBudgetPk:
            widget.onlyShowTransactionsBelongingToBudgetPk,
        searchFilters: widget.searchFilters,
        limit: widget.limit,
        budget: widget.budget,
      ),
      builder: (context, snapshot) {
        if (snapshot.data != null && snapshot.hasData) {
          List<TransactionWithCategory> data = snapshot.data ?? [];
          int totalNumberTransactionsAll = data.length;
          if (loadAll == false)
            data = data.take(widget.initialLoadLimit ?? 30).toList();
          globalTransactionsListedOnPageID[widget.listID ?? ""] = data
              .map((t) => t.transaction.transactionPk)
              .take(maxSelectableTransactionsListedOnPage)
              .toList();
          List<Section> sectionsOut = [];
          List<Widget> widgetsOut = [];
          Widget totalCashFlowWidget = SizedBox.shrink();
          Widget viewAllTransactionsWidget = SizedBox.shrink();
          double netSpent = initialNetValue ?? 0;
          double totalSpent = 0;
          double totalIncome = 0;
          double totalExpense = 0;
          final wallets = Provider.of<AllWallets>(context);
          final flows = <String, LedgerCurrencyFlow>{};
          final dayFlows = <String, LedgerCurrencyFlow>{};
          final mainCurrency = wallets
              .indexedByPk[appStateSettings['selectedWalletPk']]?.currency;
          final canShowRunningTotal = mainCurrency != null &&
              wallets.list.every((wallet) => wallet.currency == mainCurrency);
          int totalNumberTransactions = data.length;
          Set<String> futureTransactionPks = (data
              .where((transactionWithCategory) => transactionWithCategory
                  .transaction.dateCreated
                  .justDay()
                  .isAfter(DateTime.now().justDay()))
              .map((transactionWithCategory) =>
                  transactionWithCategory.transaction.transactionPk)
              .toSet());

          bool enableFutureTransactionsDivider =
              widget.enableFutureTransactionsCollapse &&
                  futureTransactionPks.length >= 3;
          bool notYetAddedPastTransactionsDivider = true;

          if (totalNumberTransactions <= 0 &&
              (widget.showNoResults || widget.noResultsExtraWidget != null)) {
            Widget noResults = Column(
              children: [
                if (widget.showNoResults)
                  NoResults(
                    message: widget.noResultsMessage ??
                        "no-transactions-within-time-range".tr() +
                            "." +
                            (widget.budget != null
                                ? ("\n" +
                                    "(" +
                                    getWordedDateShortMore(
                                        widget.startDay ?? DateTime.now()) +
                                    " – " +
                                    getWordedDateShortMore(
                                        widget.endDay ?? DateTime.now()) +
                                    ")")
                                : ""),
                    tintColor:
                        Theme.of(context).colorScheme.primary.withOpacity(0.6),
                    noSearchResultsVariation: widget.noSearchResultsVariation,
                    padding: widget.noResultsPadding,
                  ),
                if (widget.noResultsExtraWidget != null)
                  widget.noResultsExtraWidget!,
              ],
            );
            if (widget.renderType == TransactionEntriesRenderType.slivers ||
                widget.renderType ==
                    TransactionEntriesRenderType.implicitlyAnimatedSlivers ||
                widget.renderType ==
                    TransactionEntriesRenderType.sliversNotSticky) {
              return SliverToBoxAdapter(child: noResults);
              // return SliverFillRemaining(
              //   hasScrollBody: false,
              //   child: Column(
              //     mainAxisAlignment: MainAxisAlignment.center,
              //     children: [
              //       noResults,
              //     ],
              //   ),
              // );
            } else if (widget.renderType ==
                    TransactionEntriesRenderType.nonSlivers ||
                widget.renderType ==
                    TransactionEntriesRenderType.implicitlyAnimatedNonSlivers) {
              return noResults;
            }
          }
          int currentTotalIndex = 0;

          List<TransactionWithCategory> transactionListForDay = [];
          double totalSpentForDay = 0;
          double totalSpentForDayWithBalanceCorrection = 0;
          DateTime? currentDate;
          int totalPastUniqueDays = 0;

          for (final transactionWithCategory in data) {
            if (widget.pastDaysLimitToShow != null &&
                totalPastUniqueDays > widget.pastDaysLimitToShow!) break;

            DateTime currentTransactionDate =
                transactionWithCategory.transaction.dateCreated.justDay();
            if (currentDate == null) {
              currentDate = currentTransactionDate;
              if (currentDate.millisecondsSinceEpoch <
                  DateTime.now().millisecondsSinceEpoch) totalPastUniqueDays++;
            }
            if (currentDate == currentTransactionDate) {
              transactionListForDay.add(transactionWithCategory);
              final transaction = transactionWithCategory.transaction;
              if (widget.ledgerPresentation &&
                  transaction.paid &&
                  transaction.categoryFk != '0' &&
                  transaction.pairedTransactionFk == null &&
                  transaction.objectiveLoanFk == null &&
                  transaction.type != TransactionSpecialType.credit &&
                  transaction.type != TransactionSpecialType.debt) {
                final wallet = wallets.indexedByPk[transaction.walletFk];
                if (wallet != null) {
                  final currency = wallet.currency?.toLowerCase() ?? '';
                  final group = currency.isEmpty ? wallet.walletPk : currency;
                  flows
                      .putIfAbsent(group,
                          () => LedgerCurrencyFlow(currency, wallet.decimals))
                      .record(transaction.amount, isIncome: transaction.income);
                  dayFlows
                      .putIfAbsent(group,
                          () => LedgerCurrencyFlow(currency, wallet.decimals))
                      .record(transaction.amount, isIncome: transaction.income);
                }
              }
              if (transactionWithCategory.transaction.paid) {
                // Include balance correction when calculating the net
                totalSpentForDayWithBalanceCorrection +=
                    transactionWithCategory.transaction.amount *
                        (amountRatioToPrimaryCurrencyGivenPk(
                            Provider.of<AllWallets>(context),
                            transactionWithCategory.transaction.walletFk));
              }
              if (transactionWithCategory.transaction.paid &&
                  transactionWithCategory.transaction.categoryFk != "0") {
                double amountForDay =
                    transactionWithCategory.transaction.amount *
                        (amountRatioToPrimaryCurrencyGivenPk(
                            Provider.of<AllWallets>(context),
                            transactionWithCategory.transaction.walletFk));
                totalSpentForDay += amountForDay;
                if (amountForDay < 0) {
                  totalExpense += amountForDay;
                }
                if (amountForDay > 0) {
                  totalIncome += amountForDay;
                }
              }
            }

            DateTime? nextTransactionDate = totalNumberTransactions ==
                    currentTotalIndex + 1
                ? null
                : data[currentTotalIndex + 1].transaction.dateCreated.justDay();

            if (nextTransactionDate == null ||
                nextTransactionDate != currentTransactionDate) {
              if (transactionListForDay.length > 0) {
                int daysDifference = DateTime.now()
                    .justDay()
                    .difference(currentTransactionDate)
                    .inDays;

                Widget? pastTransactionsDivider =
                    enableFutureTransactionsDivider &&
                            notYetAddedPastTransactionsDivider &&
                            currentTransactionDate
                                    .justDay()
                                    .isAfter(DateTime.now().justDay()) ==
                                false
                        ? PastTransactionsDivider(
                            listID: widget.listID,
                            useHorizontalPaddingConstrained:
                                widget.useHorizontalPaddingConstrained,
                          )
                        : null;

                if (pastTransactionsDivider != null)
                  notYetAddedPastTransactionsDivider = false;

                String? ledgerDayTotal;
                if (widget.ledgerPresentation) {
                  if (appStateSettings['netSpendingDayTotal'] == true &&
                      canShowRunningTotal) {
                    ledgerDayTotal = convertToMoney(
                      wallets,
                      netSpent,
                      forceDefaultNumberFormatter: true,
                    );
                  } else if (transactionListForDay.length > 1 &&
                      dayFlows.length == 1) {
                    final flow = dayFlows.values.single;
                    ledgerDayTotal = convertToMoney(
                      wallets,
                      flow.net,
                      currencyKey: flow.currency,
                      decimals: flow.decimals,
                      displayLocale: Localizations.localeOf(context).toString(),
                      forceDefaultNumberFormatter: true,
                    );
                  }
                }
                Widget dateDividerWidget = widget.includeDateDivider == false
                    ? SizedBox.shrink()
                    : CollapseFutureTransactions(
                        alwaysExpanded:
                            enableFutureTransactionsDivider == false,
                        dateToCompare: currentTransactionDate,
                        listID: widget.listID,
                        child: widget.ledgerPresentation
                            ? LedgerDayHeading(
                                date: currentTransactionDate,
                                count: transactionListForDay.length,
                                total: ledgerDayTotal,
                                pinned: widget.pinLedgerDays,
                                daysUntil:
                                    widget.showNumberOfDaysUntilForFutureDates &&
                                            daysDifference < 0
                                        ? -daysDifference
                                        : null,
                                constrainWidth:
                                    widget.useHorizontalPaddingConstrained,
                              )
                            : DateDivider(
                                useHorizontalPaddingConstrained:
                                    widget.useHorizontalPaddingConstrained,
                                color: widget.dateDividerColor,
                                date: currentTransactionDate,
                                afterDate: daysDifference >= 0 ||
                                        widget.showNumberOfDaysUntilForFutureDates ==
                                            false
                                    ? ""
                                    : " • " +
                                        (daysDifference * -1).toString() +
                                        " " +
                                        (daysDifference * -1 == 1
                                            ? "day".tr()
                                            : "days".tr()),
                                info: appStateSettings["netSpendingDayTotal"] ==
                                        true
                                    ? convertToMoney(
                                        Provider.of<AllWallets>(context),
                                        netSpent,
                                      )
                                    : transactionListForDay.length > 1
                                        ? convertToMoney(
                                            Provider.of<AllWallets>(context),
                                            totalSpentForDay)
                                        : ""),
                      );

                if (widget.renderType == TransactionEntriesRenderType.slivers) {
                  if (pastTransactionsDivider != null) {
                    sectionsOut.add(
                      Section()
                        ..expanded = true
                        ..header = SizedBox()
                        ..items = [pastTransactionsDivider],
                    );
                  }
                  sectionsOut.add(
                    Section()
                      ..expanded = true
                      ..header = Transform.translate(
                        offset: Offset(0, -1),
                        child: dateDividerWidget,
                      )
                      ..items = [
                        for (int index = 0;
                            index < transactionListForDay.length;
                            index++)
                          createTransactionEntry(
                              transactionListForDay,
                              transactionListForDay[index],
                              index,
                              enableFutureTransactionsDivider),
                      ],
                  );
                } else if (widget.renderType ==
                        TransactionEntriesRenderType.sliversNotSticky &&
                    !widget.pinLedgerDays) {
                  if (pastTransactionsDivider != null) {
                    widgetsOut.add(pastTransactionsDivider);
                  }
                  widgetsOut.add(dateDividerWidget);
                  for (int index = 0;
                      index < transactionListForDay.length;
                      index++) {
                    widgetsOut.add(
                      createTransactionEntry(
                        transactionListForDay,
                        transactionListForDay[index],
                        index,
                        enableFutureTransactionsDivider,
                      ),
                    );
                  }
                } else if (widget.pinLedgerDays ||
                    widget.renderType ==
                        TransactionEntriesRenderType
                            .implicitlyAnimatedSlivers) {
                  final dayTransactions = transactionListForDay;
                  Widget buildEntry(TransactionWithCategory item, int index) =>
                      createTransactionEntry(
                        dayTransactions,
                        item,
                        index,
                        enableFutureTransactionsDivider,
                      );
                  if (pastTransactionsDivider != null) {
                    widgetsOut.add(
                        SliverToBoxAdapter(child: pastTransactionsDivider));
                  }
                  final animate = widget.renderType ==
                      TransactionEntriesRenderType.implicitlyAnimatedSlivers;
                  widgetsOut.add(
                    SliverStickyHeader(
                      key: ValueKey(currentTransactionDate),
                      header: widget.ledgerPresentation
                          ? dateDividerWidget
                          : Transform.translate(
                              offset: const Offset(0, -1),
                              child: dateDividerWidget,
                            ),
                      sticky:
                          widget.pinLedgerDays || !widget.ledgerPresentation,
                      sliver: animate
                          ? SliverImplicitlyAnimatedList<
                              TransactionWithCategory>(
                              spawnIsolate: false,
                              items: dayTransactions,
                              areItemsTheSame: (a, b) =>
                                  a.transaction.transactionPk ==
                                  b.transaction.transactionPk,
                              insertDuration: const Duration(milliseconds: 500),
                              removeDuration: const Duration(milliseconds: 500),
                              updateDuration: const Duration(milliseconds: 500),
                              itemBuilder: (context, animation, item, index) =>
                                  SizeFadeTransition(
                                sizeFraction: 0.7,
                                curve: Curves.easeInOut,
                                animation: animation,
                                child: buildEntry(item, index),
                              ),
                            )
                          : SliverList.builder(
                              itemCount: dayTransactions.length,
                              itemBuilder: (context, index) =>
                                  buildEntry(dayTransactions[index], index),
                            ),
                    ),
                  );
                } else if (widget.renderType ==
                        TransactionEntriesRenderType.nonSlivers ||
                    widget.renderType ==
                        TransactionEntriesRenderType
                            .implicitlyAnimatedNonSlivers) {
                  if (pastTransactionsDivider != null)
                    widgetsOut.add(pastTransactionsDivider);
                  widgetsOut.add(dateDividerWidget);
                  for (int i = 0; i < transactionListForDay.length; i++) {
                    TransactionWithCategory item = transactionListForDay[i];
                    widgetsOut.add(createTransactionEntry(transactionListForDay,
                        item, i, enableFutureTransactionsDivider));
                  }
                }

                currentDate = null;
                transactionListForDay = [];
                dayFlows.clear();
                totalSpent += totalSpentForDayWithBalanceCorrection;
                netSpent = netSpent - totalSpentForDayWithBalanceCorrection;
                totalSpentForDay = 0;
                totalSpentForDayWithBalanceCorrection = 0;
              }
            }
            currentTotalIndex++;
          }

          if (widget.showTotalCashFlow && widget.ledgerPresentation) {
            final label =
                (totalNumberTransactions == 1 ? 'transaction' : 'transactions')
                    .tr()
                    .toLowerCase();
            totalCashFlowWidget = Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 16, vertical: 14),
              child: Text(
                '$totalNumberTransactions $label',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            );
            if (widget.renderType != TransactionEntriesRenderType.slivers) {
              widgetsOut.add(totalCashFlowWidget);
            }
          } else if (widget.showTotalCashFlow) {
            totalCashFlowWidget = Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: 10,
                        end: 10,
                        top: 13,
                        bottom: 8,
                      ),
                      child: TextFont(
                        text: "total-cash-flow".tr() +
                            ": " +
                            convertToMoney(
                                Provider.of<AllWallets>(context), totalSpent) +
                            "\n" +
                            totalNumberTransactions.toString() +
                            " " +
                            (totalNumberTransactions == 1
                                ? "transaction".tr().toLowerCase()
                                : "transactions".tr().toLowerCase()),
                        fontSize: 13,
                        textAlign: TextAlign.center,
                        textColor: getColor(context, "textLight"),
                      ),
                    ),
                    if (widget.totalCashFlowExtraWidget != null)
                      widget.totalCashFlowExtraWidget!,
                  ],
                ),
              ],
            );
            if (widget.renderType != TransactionEntriesRenderType.slivers) {
              widgetsOut.add(totalCashFlowWidget);
            }
          }

          if (totalNumberTransactionsAll > totalNumberTransactions)
            viewAllTransactionsWidget = Padding(
              padding: EdgeInsetsDirectional.only(top: 7),
              child: Center(
                child: ViewAllTransactionsButton(
                  onPress: () {
                    setState(() {
                      loadAll = true;
                    });
                  },
                ),
              ),
            );
          if (widget.renderType != TransactionEntriesRenderType.slivers) {
            widgetsOut.add(viewAllTransactionsWidget);
          }

          Widget futureTransactionsDivider = enableFutureTransactionsDivider
              ? Padding(
                  padding: widget.enableSpendingSummary
                      ? const EdgeInsetsDirectional.only(top: 5)
                      : EdgeInsetsDirectional.zero,
                  child: FutureTransactionsDivider(
                    listID: widget.listID,
                    futureTransactionPks: futureTransactionPks,
                    useHorizontalPaddingConstrained:
                        widget.useHorizontalPaddingConstrained,
                  ),
                )
              : SizedBox.shrink();

          widgetsOut.insert(0, futureTransactionsDivider);

          if (widget.enableSpendingSummary) {
            final range = widget.startDay != null && widget.endDay != null
                ? DateTimeRange(start: widget.startDay!, end: widget.endDay!)
                : null;
            widgetsOut.insert(
              0,
              widget.ledgerPresentation
                  ? LedgerSpendingSummary(
                      show: widget.showSpendingSummary,
                      flows: flows.values,
                      dateTimeRange: range,
                      onLongPress: widget.onLongPressSpendingSummary,
                    )
                  : TransactionsEntriesSpendingSummary(
                      show: widget.showSpendingSummary,
                      netSpending: totalIncome + totalExpense,
                      income: totalIncome,
                      expense: totalExpense,
                      onLongPress: widget.onLongPressSpendingSummary,
                      dateTimeRange: range,
                    ),
            );
          }

          if (widget.renderType == TransactionEntriesRenderType.slivers) {
            return MultiSliver(
              children: [
                SliverToBoxAdapter(child: futureTransactionsDivider),
                SliverExpandableList(
                  builder: SliverExpandableChildDelegate<Widget, Section>(
                    sectionList: sectionsOut,
                    headerBuilder:
                        (BuildContext context, int sectionIndex, int index) {
                      return sectionsOut[sectionIndex].header;
                    },
                    itemBuilder: (context, sectionIndex, itemIndex, index) {
                      Widget item = sectionsOut[sectionIndex].items[itemIndex];
                      return item;
                    },
                  ),
                ),
                SliverToBoxAdapter(
                  child: totalCashFlowWidget,
                ),
                SliverToBoxAdapter(
                  child: viewAllTransactionsWidget,
                ),
              ],
            );
          } else if (widget.renderType ==
                  TransactionEntriesRenderType.sliversNotSticky &&
              !widget.pinLedgerDays) {
            return SliverList(
              delegate: SliverChildBuilderDelegate(
                (BuildContext context, int index) {
                  return widgetsOut[index];
                },
                childCount: widgetsOut.length,
                addAutomaticKeepAlives: false,
              ),
            );
          } else if (widget.pinLedgerDays ||
              widget.renderType ==
                  TransactionEntriesRenderType.implicitlyAnimatedSlivers) {
            return MultiSliver(children: widgetsOut);
          } else if (widget.renderType ==
              TransactionEntriesRenderType.implicitlyAnimatedNonSlivers) {
            return ImplicitlyAnimatedList<Widget>(
              spawnIsolate: false,
              items: widgetsOut,
              areItemsTheSame: (a, b) => a.key.toString() == b.key.toString(),
              insertDuration: Duration(milliseconds: 500),
              removeDuration: Duration(milliseconds: 500),
              updateDuration: Duration(milliseconds: 500),
              itemBuilder: (BuildContext context, Animation<double> animation,
                  Widget item, int index) {
                return SizeFadeTransition(
                  sizeFraction: 0.7,
                  curve: Curves.easeInOut,
                  animation: animation,
                  child: item,
                );
              },
              physics: ClampingScrollPhysics(),
              shrinkWrap: true,
            );
          } else if (widget.renderType ==
              TransactionEntriesRenderType.nonSlivers) {
            return ListView(
              scrollDirection: Axis.vertical,
              children: widgetsOut,
              shrinkWrap: true,
              physics: ClampingScrollPhysics(),
              padding: EdgeInsetsDirectional.zero,
            );
          }
        } else {
          Widget ghostTransactions = Column(
            children: [
              for (int i = 0; i < 5 + random.nextInt(5); i++)
                GhostTransactions(
                  i: random.nextInt(100),
                  useHorizontalPaddingConstrained:
                      widget.useHorizontalPaddingConstrained,
                ),
            ],
          );
          if (widget.renderType == TransactionEntriesRenderType.slivers ||
              widget.renderType ==
                  TransactionEntriesRenderType.implicitlyAnimatedSlivers ||
              widget.renderType ==
                  TransactionEntriesRenderType.sliversNotSticky) {
            return SliverToBoxAdapter(child: ghostTransactions);
          } else if (widget.renderType ==
                  TransactionEntriesRenderType.nonSlivers ||
              widget.renderType ==
                  TransactionEntriesRenderType.implicitlyAnimatedNonSlivers) {
            return ghostTransactions;
          }
        }
        return SizedBox.shrink();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (appStateSettings["netSpendingDayTotal"] == false)
      return transactionEntryListBuilder(null);
    return StreamBuilder<double?>(
      // Use a reference point and subtract the totals of the transactions from this reference point to
      // get the net at that point in time
      //
      // Ideally we refactor all the queries so they only rely on the search filters!

      stream: database.watchTotalNetBeforeStartDateTransactionCategoryWithDay(
        end: widget.endDay == null &&
                widget.searchFilters?.dateTimeRange?.end == null
            ? null
            : (widget.endDay ??
                    widget.searchFilters?.dateTimeRange?.end ??
                    DateTime.now())
                //Add one because want the total from the start of the next day because we get everything BEFORE this date,
                // Only add one if not a budget! because a different query is used if it is a budget
                .justDay(dayOffset: widget.budget == null ? 1 : 0),
        start: widget.startDay,
        allWallets: Provider.of<AllWallets>(context),
        search: widget.search,
        categoryFks: widget.categoryFks,
        categoryFksExclude: widget.categoryFksExclude,
        walletFks: widget.walletFks,
        budgetTransactionFilters: widget.budgetTransactionFilters,
        memberTransactionFilters: widget.memberTransactionFilters,
        member: widget.member,
        onlyShowTransactionsBelongingToBudgetPk:
            widget.onlyShowTransactionsBelongingToBudgetPk,
        searchFilters: widget.searchFilters,
        limit: widget.limit,
        budget: widget.budget,
      ),
      builder: (context, snapshotNetTotal) {
        if (snapshotNetTotal.hasData == false) if (widget.renderType ==
                TransactionEntriesRenderType.slivers ||
            widget.renderType ==
                TransactionEntriesRenderType.implicitlyAnimatedSlivers ||
            widget.renderType == TransactionEntriesRenderType.sliversNotSticky)
          return SliverToBoxAdapter(
            child: SizedBox.shrink(),
          );
        else
          return SizedBox.shrink();
        return transactionEntryListBuilder(snapshotNetTotal.data);
      },
    );
  }
}

class PastTransactionsDivider extends StatelessWidget {
  const PastTransactionsDivider(
      {required this.listID,
      required this.useHorizontalPaddingConstrained,
      super.key});
  final String? listID;
  final bool useHorizontalPaddingConstrained;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
          16 +
              (useHorizontalPaddingConstrained
                  ? getHorizontalPaddingConstrained(context)
                  : 0),
          12,
          16,
          8),
      child: Semantics(
        header: true,
        child:
            Text('past-transactions'.tr(), style: theme.textTheme.titleSmall),
      ),
    );
  }
}

class FutureTransactionsDivider extends StatelessWidget {
  const FutureTransactionsDivider(
      {required this.listID,
      required this.futureTransactionPks,
      required this.useHorizontalPaddingConstrained,
      super.key});
  final String? listID;
  final Set<String> futureTransactionPks;
  final bool useHorizontalPaddingConstrained;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final key = listID ?? '0';
    final horizontal = useHorizontalPaddingConstrained
        ? getHorizontalPaddingConstrained(context)
        : 0.0;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontal + 12, vertical: 6),
      child: ValueListenableBuilder(
        valueListenable: globalCollapsedFutureID,
        builder: (context, state, _) {
          final collapsed = state[key] == true;
          return Material(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => toggleFutureTransactionsSection(listID),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(children: [
                    Icon(Icons.calendar_month_outlined,
                        size: 19, color: scheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('future-transactions'.tr(),
                                style: theme.textTheme.titleSmall),
                            if (collapsed)
                              ValueListenableBuilder(
                                valueListenable: globalSelectedID,
                                builder: (context, selection, _) {
                                  final count = (selection[key] ?? [])
                                      .where(futureTransactionPks.contains)
                                      .length;
                                  return Text(
                                      addAmountToString(
                                          '',
                                          count > 0
                                              ? count
                                              : futureTransactionPks.length,
                                          extraText: (count > 0
                                                  ? 'selected'
                                                  : 'hidden')
                                              .tr(),
                                          addCommaWithExtraText: false),
                                      style: theme.textTheme.bodySmall);
                                },
                              ),
                          ]),
                    ),
                    Icon(
                        collapsed
                            ? Icons.expand_more_rounded
                            : Icons.expand_less_rounded,
                        color: scheme.primary),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class Section implements ExpandableListSection<Widget> {
  late bool expanded;
  late List<Widget> items;
  late Widget header;

  @override
  List<Widget> getItems() {
    return items;
  }

  @override
  bool isSectionExpanded() {
    return expanded;
  }

  @override
  void setSectionExpanded(bool expanded) {
    this.expanded = expanded;
  }
}

class TransactionsEntriesSpendingSummary extends StatelessWidget {
  const TransactionsEntriesSpendingSummary({
    required this.show,
    required this.netSpending,
    required this.income,
    required this.expense,
    required this.dateTimeRange,
    this.onLongPress,
    super.key,
  });

  final bool show;
  final double netSpending;
  final double income;
  final double expense;
  final DateTimeRange? dateTimeRange;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final wallets = Provider.of<AllWallets>(context);
    const radius = 22.0;

    Widget metric({
      required String label,
      required IconData icon,
      required Color color,
      required double amount,
      double fontSize = 18,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: TextFont(
                  text: label,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  maxLines: 2,
                  textColor: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          CountNumber(
            count: amount,
            duration: const Duration(milliseconds: 450),
            initialCount: 0,
            textBuilder: (number) => TextFont(
              text: convertToMoney(wallets, number, finalNumber: amount.abs()),
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              letterSpacing: -.25,
              textColor: color,
              maxLines: 1,
              autoSizeText: true,
              minFontSize: 10,
            ),
          ),
        ],
      );
    }

    final netMetric = metric(
      label: 'net-total'.tr(),
      icon: Icons.account_balance_wallet_outlined,
      color: scheme.onSurface,
      amount: netSpending,
      fontSize: 28,
    );
    final incomeMetric = metric(
      label: 'income'.tr(),
      icon: Icons.south_west_rounded,
      color: getColor(context, 'incomeAmount'),
      amount: income.abs(),
    );
    final expenseMetric = metric(
      label: 'expense'.tr(),
      icon: Icons.north_east_rounded,
      color: getColor(context, 'expenseAmount'),
      amount: expense.abs(),
    );

    return AnimatedExpanded(
      axis: Axis.vertical,
      expand: show,
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: getHorizontalPaddingConstrained(context) + 16,
          vertical: 10,
        ),
        child: OpenContainerNavigation(
          borderRadius: radius,
          openPage: WalletDetailsPage(
            wallet: null,
            initialSearchFilters: SearchFilters(dateTimeRange: dateTimeRange),
          ),
          button: (openContainer) => Tappable(
            borderRadius: radius,
            color: scheme.surfaceContainerLow,
            onTap: openContainer,
            onLongPress: onLongPress,
            child: Container(
              padding: const EdgeInsetsDirectional.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 580) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 4, child: netMetric),
                        const SizedBox(width: 16),
                        Expanded(flex: 3, child: incomeMetric),
                        const SizedBox(width: 16),
                        Expanded(flex: 3, child: expenseMetric),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(child: netMetric),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsetsDirectional.symmetric(vertical: 10),
                        child: Divider(height: 1),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: incomeMetric),
                          const SizedBox(width: 16),
                          Expanded(child: expenseMetric),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
