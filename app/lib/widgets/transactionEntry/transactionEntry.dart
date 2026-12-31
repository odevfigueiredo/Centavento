import 'dart:convert';
import 'dart:ui' show FontFeature;
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart' show AddTransactionPage;
import 'package:budget/lume/motion_preferences.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/listenableSelector.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/upcomingTransactionsFunctions.dart';
import 'package:budget/widgets/animatedExpanded.dart';
import 'package:budget/widgets/breathingAnimation.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:budget/widgets/fadeIn.dart';
import 'package:budget/widgets/openContainerNavigation.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/transactionEntry/transactionEntryTypeButton.dart';
import 'package:budget/widgets/transactionEntry/transactionLabel.dart';
import 'package:budget/widgets/transactionLedgerPresentation.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:budget/colors.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:budget/widgets/transactionEntry/swipeToSelectTransactions.dart';
import 'package:budget/widgets/transactionEntry/transactionEntryAmount.dart';
import 'package:budget/widgets/transactionEntry/transactionEntryNote.dart';
import 'package:budget/widgets/transactionEntry/transactionEntryTag.dart';

ValueNotifier<Map<String, List<String>>> globalSelectedID =
    ValueNotifier<Map<String, List<String>>>({});

void setTransactionSelection(String listId, Iterable<String> ids) {
  // Take a snapshot so selecting all never aliases the visible-row registry.
  globalSelectedID.value = {...globalSelectedID.value, listId: ids.toList()};
}

void toggleTransactionSelection(String listId, String id, bool selected) {
  final current = globalSelectedID.value[listId] ?? const <String>[];
  if (current.contains(id) == selected) return;
  setTransactionSelection(listId,
      selected ? [...current, id] : current.where((value) => value != id));
}

ValueNotifier<Map<String, bool>> globalCollapsedFutureID =
    ValueNotifier<Map<String, bool>>({});

int maxSelectableTransactionsListedOnPage = 1000;
Map<String, List<String>> globalTransactionsListedOnPageID = {};

class RecentlyAddedTransactionInfo {
  const RecentlyAddedTransactionInfo(
    this.transactionPk,
    this.shouldAnimate, {
    this.loopCount = 2,
    this.isRunningAnimation = false,
  });

  final String? transactionPk;
  final bool shouldAnimate;
  final int loopCount;
  final bool isRunningAnimation;

  void triggerAnimation() {
    if (!shouldAnimate) return;
    final running = RecentlyAddedTransactionInfo(transactionPk, false,
        loopCount: loopCount, isRunningAnimation: true);
    recentlyAddedTransactionInfo.value = running;
    Future.delayed(const Duration(milliseconds: 100), () {
      if (identical(recentlyAddedTransactionInfo.value, running)) {
        recentlyAddedTransactionInfo.value = RecentlyAddedTransactionInfo(
            transactionPk, false,
            loopCount: loopCount);
      }
    });
  }
}

ValueNotifier<RecentlyAddedTransactionInfo> recentlyAddedTransactionInfo =
    ValueNotifier<RecentlyAddedTransactionInfo>(
        RecentlyAddedTransactionInfo(null, false));

class TransactionEntryHitBox extends RenderProxyBox {
  String? transactionKey;
  TransactionEntryHitBox(this.transactionKey);
}

class TransactionEntryBox extends SingleChildRenderObjectWidget {
  final String transactionKey;

  TransactionEntryBox(
      {required Widget child, required this.transactionKey, Key? key})
      : super(child: child, key: key);

  @override
  TransactionEntryHitBox createRenderObject(BuildContext context) {
    return TransactionEntryHitBox(transactionKey);
  }

  @override
  void updateRenderObject(
      BuildContext context, TransactionEntryHitBox renderObject) {
    renderObject..transactionKey = transactionKey;
  }
}

class TransactionEntry extends StatelessWidget {
  TransactionEntry({
    Key? key,
    required this.openPage,
    required this.transaction,
    this.listID, //needs to be unique based on the page to avoid conflicting globalSelectedIDs
    this.category,
    this.subCategory,
    this.budget,
    this.objective,
    this.objectiveLoan,
    this.onSelected,
    this.containerColor,
    this.useHorizontalPaddingConstrained = true,
    this.categoryTintColor,
    this.transactionBefore,
    this.transactionAfter,
    this.allowSelect,
    this.highlightActionButton = false,
    this.showObjectivePercentage = true,
    this.customPadding,
    this.allowOpenIntoObjectiveLoanPage = true,
    this.showExcludedBudgetTag,
    this.enableFutureTransactionsDivider = false,
    this.aboveWidget,
    this.ledgerPresentation = false,
  }) : super(key: key);

  final Widget openPage;
  final Transaction transaction;
  final String? listID;
  final TransactionCategory? category;
  final TransactionCategory? subCategory;
  final Budget? budget;
  final Objective? objective;
  final Objective? objectiveLoan;
  final Function(Transaction transaction, bool selected)? onSelected;
  final Color? containerColor;
  final bool useHorizontalPaddingConstrained;
  final Color? categoryTintColor;
  final Transaction? transactionBefore;
  final Transaction? transactionAfter;
  final bool? allowSelect;
  final bool highlightActionButton;
  final bool showObjectivePercentage;
  final EdgeInsetsDirectional? customPadding;
  final bool allowOpenIntoObjectiveLoanPage;
  final bool Function(Transaction transaction)? showExcludedBudgetTag;
  final bool enableFutureTransactionsDivider;
  final Widget? aboveWidget;
  final bool ledgerPresentation;

  final double fabSize = 50;

  void selectTransaction(
      Transaction transaction, bool selected, bool isSwiping) {
    if (allowSelect == false) return;
    toggleTransactionSelection(
        listID ?? "0", transaction.transactionPk, !selected);
    if (isSwiping) selectingTransactionsActive = selected ? -1 : 1;

    if (onSelected != null) onSelected!(transaction, selected);
  }

  @override
  Widget build(BuildContext context) {
    // Work in progress: Group transfers together into one transaction entry
    // if (widget.disableGrouping == false &&
    //     widget.transactionAfter?.pairedTransactionFk ==
    //         widget.transaction.transactionPk) {
    //   return Row(
    //     children: [
    //       Expanded(
    //         child: Tappable(
    //           onTap: () {
    //             setState(() {
    //               expanded = !expanded;
    //             });
    //           },
    //           child: Column(
    //             children: [
    //               Row(
    //                 children: [
    //                   Icon(
    //                     appStateSettings["outlinedIcons"]
    //                         ? Icons.compare_arrows_outlined
    //                         : Icons.compare_arrows_rounded,
    //                     color: Theme.of(context).colorScheme.secondary,
    //                   ),
    //                   Padding(
    //                     padding: const EdgeInsetsDirectional.only(start: 10),
    //                     child: TextFont(
    //                       text: "Transfer",
    //                       fontSize: 16,
    //                     ),
    //                   ),
    //                   Icon(appStateSettings["outlinedIcons"]
    //                       ? Icons.arrow_drop_down_outlined
    //                       : Icons.arrow_drop_down_rounded),
    //                 ],
    //               ),
    //               AnimatedExpanded(
    //                 axis: Axis.vertical,
    //                 expand: expanded,
    //                 child: Column(
    //                   children: [
    //                     TransactionEntry(
    //                       openPage: widget.openPage,
    //                       transaction: widget.transaction,
    //                       listID: widget.listID,
    //                       category: widget.category,
    //                       subCategory: widget.subCategory,
    //                       budget: widget.budget,
    //                       objective: widget.objective,
    //                       onSelected: widget.onSelected,
    //                       containerColor: widget.containerColor,
    //                       useHorizontalPaddingConstrained:
    //                           widget.useHorizontalPaddingConstrained,
    //                       categoryTintColor: widget.categoryTintColor,
    //                       transactionBefore: widget.transactionBefore,
    //                       transactionAfter: widget.transactionAfter,
    //                       allowSelect: widget.allowSelect,
    //                       highlightActionButton: widget.highlightActionButton,
    //                       showObjectivePercentage:
    //                           widget.showObjectivePercentage,
    //                       customPadding: widget.customPadding,
    //                       allowOpenIntoObjectiveLoanPage:
    //                           widget.allowOpenIntoObjectiveLoanPage,
    //                       disableGrouping: true,
    //                     ),
    //                     if (widget.transactionAfter != null)
    //                       TransactionEntry(
    //                         openPage: widget.openPage,
    //                         transaction: widget.transactionAfter!,
    //                         listID: widget.listID,
    //                         category: widget.category,
    //                         subCategory: widget.subCategory,
    //                         budget: widget.budget,
    //                         objective: widget.objective,
    //                         onSelected: widget.onSelected,
    //                         containerColor: widget.containerColor,
    //                         useHorizontalPaddingConstrained:
    //                             widget.useHorizontalPaddingConstrained,
    //                         categoryTintColor: widget.categoryTintColor,
    //                         transactionBefore: widget.transactionBefore,
    //                         transactionAfter: widget.transactionAfter,
    //                         allowSelect: widget.allowSelect,
    //                         highlightActionButton: widget.highlightActionButton,
    //                         showObjectivePercentage:
    //                             widget.showObjectivePercentage,
    //                         customPadding: widget.customPadding,
    //                         allowOpenIntoObjectiveLoanPage:
    //                             widget.allowOpenIntoObjectiveLoanPage,
    //                         disableGrouping: true,
    //                       ),
    //                   ],
    //                 ),
    //               ),
    //             ],
    //           ),
    //         ),
    //       ),
    //     ],
    //   );
    // } else if (widget.disableGrouping == false &&
    //     widget.transaction.pairedTransactionFk != null &&
    //     (widget.transactionBefore?.transactionPk ==
    //             widget.transaction.pairedTransactionFk ||
    //         widget.transactionAfter?.transactionPk ==
    //             widget.transaction.pairedTransactionFk)) {
    //   return SizedBox.shrink();
    // }

    bool enableSelectionCheckmark = getPlatform() == PlatformOS.isIOS ||
        (kIsWeb && getIsFullScreen(context));
    if (globalSelectedID.value[listID ?? "0"] == null) {
      globalSelectedID.value[listID ?? "0"] = [];
    }

    // getColor(context, "unPaidUpcoming");
    Color iconColor = dynamicPastel(
        context, Theme.of(context).colorScheme.primary,
        amount: 0.3);

    String? walletCurrency = Provider.of<AllWallets>(context)
        .indexedByPk[appStateSettings["selectedWalletPk"]]
        ?.currency;
    String? transactionCurrency = Provider.of<AllWallets>(context)
        .indexedByPk[transaction.walletFk]
        ?.currency;
    // is the currency a customCurrency or does it actually exist in our table
    // and a custom exchange rate has not been set
    bool showOtherCurrency =
        transaction.walletFk != appStateSettings["selectedWalletPk"] &&
            ((walletCurrency) != transactionCurrency);
    bool unsetCustomCurrency = (currenciesJSON[transactionCurrency] == null ||
            currenciesJSON[walletCurrency] == null) &&
        (appStateSettings["customCurrencyAmounts"][walletCurrency] == null ||
            appStateSettings["customCurrencyAmounts"][transactionCurrency] ==
                null);

    Widget transactionContents(
        {required VoidCallback openContainer,
        required bool selected,
        required bool? areTransactionsBeingSelected,
        required TransactionCategory? resolvedSubcategory}) {
      final identity = resolvedSubcategory ?? category;
      final scheme = Theme.of(context).colorScheme;
      final identityColor = transactionCategoryColor(context, identity,
          background: containerColor);
      Widget transactionSelectionCheck = enableSelectionCheckmark
          ? TransactionSelectionCheck(
              areTransactionsBeingSelected: areTransactionsBeingSelected,
              selected: selected,
              transaction: transaction,
              listID: listID,
              selectTransaction: selectTransaction,
            )
          : SizedBox.shrink();
      Widget categoryIcon = CategoryIcon(
        cacheImage: true,
        category: identity,
        categoryPk: identity?.categoryPk ?? transaction.categoryFk,
        tintEnabled: false,
        size: 23,
        sizePadding: 19,
        margin: EdgeInsetsDirectional.zero,
        borderRadius: 13,
        onTap: openContainer,
      );
      Widget actionButton(EdgeInsetsDirectional padding) {
        Widget actionButton = TransactionEntryActionButton(
          padding: padding,
          transaction: transaction,
          iconColor: iconColor,
          containerColor: containerColor,
          allowOpenIntoObjectiveLoanPage: allowOpenIntoObjectiveLoanPage,
        );
        if (highlightActionButton && CentaventoMotion.effectsEnabled(context)) {
          actionButton = BreathingWidget(
            duration: Duration(milliseconds: 600),
            endScale: 1.2,
            child: actionButton,
          );
        }
        actionButton = AnimatedSwitcher(
          duration: Duration(milliseconds: 800),
          child: isTransactionActionDealtWith(transaction)
              ? Container(child: actionButton)
              : actionButton,
        );
        return Stack(
            clipBehavior: Clip.none,
            alignment: AlignmentDirectional.bottomStart,
            children: [
              actionButton,
              PositionedDirectional(
                bottom: -2,
                start: -2,
                child: IgnorePointer(
                  child: Builder(builder: (context) {
                    int? numberRepeats =
                        transaction.createdAnotherFutureTransaction == true
                            ? null
                            : countTransactionOccurrences(
                                type: transaction.type,
                                reoccurrence: transaction.reoccurrence,
                                periodLength: transaction.periodLength,
                                dateCreated: transaction.dateCreated,
                                endDate: transaction.endDate,
                              );
                    if (numberRepeats == null) return SizedBox.shrink();
                    return Container(
                      transform: Matrix4.translationValues(
                          (padding.start - padding.end) / 2, 0, 0),
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(100),
                          color: Theme.of(context).colorScheme.secondary),
                      padding: EdgeInsetsDirectional.symmetric(
                          vertical: 2, horizontal: 4),
                      child: TextFont(
                        textColor: Theme.of(context).colorScheme.onSecondary,
                        text: " ×" + numberRepeats.toString() + " ",
                        fontSize: 10,
                      ),
                    );
                  }),
                ),
              ),
            ]);
      }

      double fontSize = getIsFullScreen(context) == false ? 15.5 : 16.5;
      Widget transactionLabel = TransactionLabel(
        fontSize: fontSize,
        transaction: transaction,
        category: identity,
        categoryColor: identityColor,
      );
      Widget transactionName = TransactionTitleNameLabel(
        transaction: transaction,
        fontSize: fontSize,
      );
      Widget transactionCategoryName = TransactionCategoryNameLabel(
        fontSize: fontSize - 2,
        transaction: transaction,
        category: identity,
        textColor: identityColor,
      );
      final hasTitle = transaction.name.trim().isNotEmpty;
      Widget tags = TransactionEntryTag(
        transaction: transaction,
        showObjectivePercentage: showObjectivePercentage,
        showParentCategory: resolvedSubcategory != null,
        parentCategory: category,
        budget: budget,
        objective: objective,
        objectiveLoan: objectiveLoan,
        showExcludedBudgetTag: showExcludedBudgetTag,
      );
      Widget noteIcon = TransactionEntryNote(
        transaction: transaction,
        onEdit: openContainer,
        category: identity?.name,
        iconColor: iconColor,
      );
      bool showNote = transaction.note.toString().trim() != "";
      Widget note = Row(
        children: [
          TransactionEntryNote(
            transaction: transaction,
            onEdit: openContainer,
            category: identity?.name,
            iconColor: iconColor,
            padding: EdgeInsetsDirectional.only(end: 5),
          ),
          Expanded(
            child: TextFont(
              text: transaction.note.replaceAll("\n", ", "),
              fontSize: fontSize - 4,
              maxLines: 2,
              textColor: getColor(context, "textLight").withOpacity(0.7),
            ),
          ),
        ],
      );

      Widget amount = TransactionEntryAmount(
        transaction: transaction,
        showOtherCurrency: showOtherCurrency,
        unsetCustomCurrency: unsetCustomCurrency,
      );
      Widget transactionActionLabelButton = TransactionEntryTypeButton(
        transaction: transaction,
      );
      Widget ledgerRow() {
        final wallets = Provider.of<AllWallets>(context);
        final wallet = wallets.indexedByPk[transaction.walletFk];
        final locale = Localizations.localeOf(context).toString();
        final amountText = wallet == null
            ? convertToMoney(
                wallets,
                transaction.amount,
                currencyKey: '',
                forceDefaultNumberFormatter: true,
                displayLocale: locale,
              )
            : ledgerMoney(wallets, transaction.amount, wallet,
                displayLocale: locale);
        final amountColor = transaction.paid && transaction.categoryFk != '0'
            ? getTransactionAmountColor(context, transaction)
            : scheme.onSurface;
        final status = transaction.paid
            ? null
            : transaction.skipPaid
                ? 'skipped'.tr()
                : 'not-paid'.tr();
        final showDetailed = appStateSettings['nonCompactTransactions'] == true;
        return LayoutBuilder(
          builder: (context, constraints) {
            final largeType = MediaQuery.textScalerOf(context).scale(16) > 23;
            final stacked = constraints.maxWidth < 280 ||
                (largeType && constraints.maxWidth < 480);
            final values = Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    amountText,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: amountColor,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.25,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (status != null)
                  Text(
                    status,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
              ],
            );
            final actions = [
              if (showNote && !showDetailed) noteIcon,
              if (transaction.type != null ||
                  transaction.objectiveLoanFk != null)
                actionButton(
                    const EdgeInsetsDirectional.only(start: 2, top: 4)),
            ];
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                transactionSelectionCheck,
                categoryIcon,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!stacked)
                        transactionLabel
                      else
                        TransactionLabel(
                          transaction: transaction,
                          category: identity,
                          categoryColor: identityColor,
                          fontSize: fontSize,
                          wrap: true,
                        ),
                      if (hasTitle) ...[
                        const SizedBox(height: 2),
                        if (!stacked)
                          transactionCategoryName
                        else
                          TransactionCategoryNameLabel(
                            transaction: transaction,
                            category: identity,
                            textColor: identityColor,
                            fontSize: fontSize - 2,
                            wrap: true,
                          ),
                      ],
                      tags,
                      if (showDetailed && showNote) note,
                      if (stacked)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              ...actions,
                              if (actions.isNotEmpty) const SizedBox(width: 6),
                              Flexible(child: values),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (!stacked) ...[
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints:
                        BoxConstraints(maxWidth: constraints.maxWidth * .43),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        values,
                        if (actions.isNotEmpty)
                          Row(
                              mainAxisSize: MainAxisSize.min,
                              children: actions),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        );
      }

      Widget narrowRow(bool detailed) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            transactionSelectionCheck,
            categoryIcon,
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  transactionLabel,
                  if (hasTitle) transactionCategoryName,
                  tags,
                  if (detailed && showNote) note,
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      actionButton(
                        const EdgeInsetsDirectional.only(top: 3, bottom: 3),
                      ),
                      if (!detailed) noteIcon,
                      if (getIsFullScreen(context))
                        transactionActionLabelButton,
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: amount,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      }

      final detailed = appStateSettings['nonCompactTransactions'] == true;
      final finalTransactionContainer = ledgerPresentation
          ? ledgerRow()
          : LayoutBuilder(builder: (context, constraints) {
              final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
              if (constraints.maxWidth < (largeText ? 330 : 235)) {
                return narrowRow(detailed);
              }
              return detailed
                  ? Padding(
                      padding: enableSelectionCheckmark
                          ? const EdgeInsetsDirectional.only(end: 5)
                          : EdgeInsetsDirectional.zero,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          transactionSelectionCheck,
                          categoryIcon,
                          Expanded(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: 45),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                        start: 5),
                                    child: Row(
                                      children: [
                                        actionButton(
                                          const EdgeInsetsDirectional.only(
                                            start: 3,
                                            top: 5,
                                            bottom: 5,
                                            end: 0,
                                          ),
                                        ),
                                        SizedBox(width: 5),
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsetsDirectional
                                                .only(
                                                start: 3, bottom: 2, top: 2),
                                            child: Container(
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children:
                                                    transaction.name.trim() !=
                                                            ""
                                                        ? [
                                                            transactionName,
                                                            transactionCategoryName,
                                                          ]
                                                        : [transactionLabel],
                                              ),
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 7,
                                        ),
                                        if (getIsFullScreen(context))
                                          transactionActionLabelButton,
                                        amount,
                                      ],
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                        start: 5 + 3),
                                    child: Column(
                                      children: [
                                        if (showNote)
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsetsDirectional
                                                          .only(
                                                          bottom: 4, top: 3),
                                                  child: note,
                                                ),
                                              ),
                                            ],
                                          ),
                                        tags,
                                      ],
                                    ),
                                  )
                                ],
                              ),
                            ),
                          )
                        ],
                      ),
                    )
                  : Padding(
                      padding: enableSelectionCheckmark
                          ? const EdgeInsetsDirectional.only(end: 7)
                          : EdgeInsetsDirectional.zero,
                      child: Row(
                        children: [
                          transactionSelectionCheck,
                          categoryIcon,
                          SizedBox(width: 5),
                          actionButton(
                            const EdgeInsetsDirectional.only(
                              start: 3,
                              top: 5.5,
                              bottom: 5.5,
                              end: 0,
                            ),
                          ),
                          SizedBox(width: 5),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                      start: 3),
                                  child: transactionLabel,
                                ),
                                if (hasTitle)
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                        start: 3, top: 2),
                                    child: transactionCategoryName,
                                  ),
                                tags,
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 7,
                          ),
                          if (getIsFullScreen(context))
                            transactionActionLabelButton,
                          noteIcon,
                          amount,
                        ],
                      ),
                    );
            });

      if (aboveWidget != null)
        return Column(
          children: [
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: getPlatform() == PlatformOS.isIOS ? 10 : 0,
              ),
              child: aboveWidget ?? SizedBox.shrink(),
            ),
            finalTransactionContainer,
          ],
        );
      else
        return finalTransactionContainer;
    }

    Widget categoryContents(
        Widget Function(TransactionCategory?) buildContents) {
      final subcategoryId = transaction.subCategoryFk;
      if (subcategoryId == null || subcategoryId == transaction.categoryFk) {
        return buildContents(null);
      }
      if (subCategory?.categoryPk == subcategoryId) {
        return buildContents(subCategory);
      }
      return StreamBuilder<TransactionCategory?>(
        key: ValueKey(subcategoryId),
        stream: (database.select(database.categories)
              ..where((row) => row.categoryPk.equals(subcategoryId)))
            .watchSingleOrNull(),
        builder: (context, snapshot) => buildContents(snapshot.data),
      );
    }

    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
          horizontal: getHorizontalPaddingConstrained(context,
              enabled: useHorizontalPaddingConstrained)),
      child: TransactionEntryBox(
        transactionKey: transaction.transactionPk,
        child: CollapseFutureTransactions(
          alwaysExpanded: enableFutureTransactionsDivider == false,
          dateToCompare: transaction.dateCreated,
          listID: listID,
          child: ValueListenableBuilder(
            valueListenable: enableSelectionCheckmark
                ? globalSelectedID.select((controller) =>
                    (controller.value[listID ?? "0"] ?? []).length)
                : globalSelectedID.select(
                    (controller) =>
                        (transactionBefore != null &&
                                controller.value[listID ?? "0"]!
                                    .contains(transactionBefore?.transactionPk))
                            .toString() +
                        (controller.value[listID ?? "0"]!
                                .contains(transaction.transactionPk))
                            .toString() +
                        (transactionAfter != null &&
                                controller.value[listID ?? "0"]!
                                    .contains(transactionAfter?.transactionPk))
                            .toString(),
                  ),
            builder: (context, _, __) {
              bool? areTransactionsBeingSelected =
                  globalSelectedID.value[listID ?? "0"]?.isNotEmpty;
              bool selected = globalSelectedID.value[listID ?? "0"]!
                  .contains(transaction.transactionPk);
              bool isTransactionBeforeSelected = transactionBefore != null &&
                  globalSelectedID.value[listID ?? "0"]!
                      .contains(transactionBefore?.transactionPk);
              bool isTransactionAfterSelected = transactionAfter != null &&
                  globalSelectedID.value[listID ?? "0"]!
                      .contains(transactionAfter?.transactionPk);
              const borderRadius = 16.0;
              return ValueListenableBuilder(
                valueListenable: recentlyAddedTransactionInfo,
                builder: (context, _, __) {
                  Color selectedColor = appStateSettings["materialYou"]
                      ? categoryTintColor == null
                          ? Theme.of(context)
                              .colorScheme
                              .secondaryContainer
                              .withOpacity(0.8)
                          : categoryTintColor!.withOpacity(0.2)
                      : getColor(context, "black").withOpacity(0.1);
                  bool checkVisibilityForAnimation =
                      recentlyAddedTransactionInfo.value.transactionPk ==
                              transaction.transactionPk &&
                          recentlyAddedTransactionInfo.value.shouldAnimate ==
                              true;
                  bool triggerAnimation =
                      CentaventoMotion.effectsEnabled(context) &&
                          recentlyAddedTransactionInfo.value.transactionPk ==
                              transaction.transactionPk &&
                          recentlyAddedTransactionInfo.value.isRunningAnimation;
                  int loopCount = recentlyAddedTransactionInfo.value.loopCount;
                  Widget transactionEntryWidget = Padding(
                    padding: customPadding ??
                        (ledgerPresentation
                            ? const EdgeInsetsDirectional.symmetric(
                                horizontal: 16)
                            : enableSelectionCheckmark
                                ? const EdgeInsetsDirectional.only(
                                    start: 5, end: 5)
                                : const EdgeInsetsDirectional.only(
                                    start: 13, end: 13)),
                    child: OpenContainerNavigation(
                      borderRadius: 0,
                      customBorderRadius: BorderRadiusDirectional.vertical(
                        top: Radius.circular(
                          isTransactionBeforeSelected ? 0 : borderRadius,
                        ),
                        bottom: Radius.circular(
                          isTransactionAfterSelected ? 0 : borderRadius,
                        ),
                      ),
                      closedColor: containerColor == null
                          ? Theme.of(context).colorScheme.background
                          : containerColor,
                      button: (openContainer) {
                        return FlashingContainer(
                          loopCount: loopCount,
                          isAnimating: triggerAnimation,
                          flashDuration: Duration(milliseconds: 500),
                          backgroundColor: selectedColor.withOpacity(
                            appStateSettings["materialYou"]
                                ? categoryTintColor == null
                                    ? 0.4
                                    : 0.1
                                : Theme.of(context).brightness ==
                                        Brightness.light
                                    ? 0.1
                                    : 0.2,
                          ),
                          child: Tappable(
                            color: Colors.transparent,
                            borderRadius:
                                enableSelectionCheckmark ? 0 : borderRadius,
                            onLongPress: () {
                              selectTransaction(transaction, selected, true);
                            },
                            onTap: () async {
                              if (areTransactionsBeingSelected != true &&
                                  openPage is AddTransactionPage) {
                                await showTransactionDetails(context,transaction,
                                  onEdit:openContainer,skipEmpty:true,
                                  category:(subCategory??category)?.name);
                                return;
                              }
                              openContainer();
                            },
                            child: AnimatedContainer(
                              clipBehavior: Clip.none,
                              duration: const Duration(seconds: 1),
                              curve: Curves.easeInOutCubicEmphasized,
                              padding: ledgerPresentation
                                  ? const EdgeInsetsDirectional.fromSTEB(
                                      2, 10, 2, 10)
                                  : EdgeInsetsDirectional.only(
                                      start: enableSelectionCheckmark
                                          ? 0
                                          : selected
                                              ? 12 - 2
                                              : 10 - 2,
                                      end: !enableSelectionCheckmark && selected
                                          ? 12
                                          : 10,
                                      top: !enableSelectionCheckmark &&
                                              selected &&
                                              isTransactionBeforeSelected ==
                                                  false
                                          ? 6
                                          : 4,
                                      bottom: !enableSelectionCheckmark &&
                                              selected &&
                                              isTransactionAfterSelected ==
                                                  false
                                          ? 6
                                          : 4,
                                    ),
                              margin: ledgerPresentation
                                  ? EdgeInsetsDirectional.zero
                                  : EdgeInsetsDirectional.only(
                                      top: selected &&
                                              isTransactionBeforeSelected
                                          ? 0
                                          : 3,
                                      bottom:
                                          selected && isTransactionAfterSelected
                                              ? 0
                                              : 3,
                                    ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? selectedColor
                                    : containerColor ??
                                        (ledgerPresentation
                                            ? Colors.transparent
                                            : Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerLow),
                                border: ledgerPresentation && !selected
                                    ? Border(
                                        bottom: BorderSide(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .outlineVariant,
                                      ))
                                    : Border.all(
                                        color: selected
                                            ? Theme.of(context)
                                                .colorScheme
                                                .primary
                                                .withOpacity(.55)
                                            : Theme.of(context)
                                                .colorScheme
                                                .outlineVariant,
                                      ),
                                borderRadius: ledgerPresentation && !selected
                                    ? null
                                    : BorderRadiusDirectional.vertical(
                                        top: Radius.circular(
                                          isTransactionBeforeSelected
                                              ? 0
                                              : borderRadius,
                                        ),
                                        bottom: Radius.circular(
                                          isTransactionAfterSelected
                                              ? 0
                                              : borderRadius,
                                        ),
                                      ),
                              ),
                              child: categoryContents((resolvedSubcategory) =>
                                  transactionContents(
                                    openContainer: openContainer,
                                    selected: selected,
                                    areTransactionsBeingSelected:
                                        areTransactionsBeingSelected,
                                    resolvedSubcategory: resolvedSubcategory,
                                  )),
                            ),
                          ),
                        );
                      },
                      // Open the corresponding loan breakdown page if transaction tapped
                      openPage: openPage,
                    ),
                  );
                  // Only render the visibility detector when we know this transaction entry
                  // needs to be animated. VisibilityDetector is expensive!
                  // As soon as it's rendered and the animation is triggered
                  // VisibilityDetector is removed
                  if (checkVisibilityForAnimation) {
                    return VisibilityDetector(
                      key: ValueKey(transaction.transactionPk),
                      child: transactionEntryWidget,
                      onVisibilityChanged: (VisibilityInfo visibilityInfo) {
                        final double visiblePercentage =
                            visibilityInfo.visibleFraction * 100;
                        if (visiblePercentage >= 90 &&
                            recentlyAddedTransactionInfo.value.transactionPk ==
                                transaction.transactionPk) {
                          recentlyAddedTransactionInfo.value.triggerAnimation();
                        }
                      },
                    );
                  }
                  return transactionEntryWidget;
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class CollapseFutureTransactions extends StatelessWidget {
  const CollapseFutureTransactions({
    super.key,
    required this.dateToCompare,
    required this.child,
    required this.listID,
    required this.alwaysExpanded,
  });
  final Widget child;
  final DateTime dateToCompare;
  final String? listID;
  final bool alwaysExpanded;
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: globalCollapsedFutureID
          .select((controller) => controller.value[listID ?? "0"]),
      builder: (context, _, __) {
        bool isTransactionsCollapsed =
            (globalCollapsedFutureID.value[listID ?? "0"] ?? false) &&
                dateToCompare.justDay().isAfter(DateTime.now().justDay());
        return AnimatedExpanded(
          duration: const Duration(milliseconds: 425),
          sizeCurve: Curves.fastOutSlowIn,
          axis: Axis.vertical,
          expand: alwaysExpanded || isTransactionsCollapsed == false,
          child: child,
        );
      },
    );
  }
}

void toggleFutureTransactionsSection(String? listID) {
  final key = listID ?? '0';
  globalCollapsedFutureID.value = {
    ...globalCollapsedFutureID.value,
    key: !(globalCollapsedFutureID.value[key] ?? false),
  };
  sharedPreferences.setString(
      "globalCollapsedFutureID", jsonEncode(globalCollapsedFutureID.value));
}

void flashTransaction(String transactionPk, {int flashCount = 5}) {
  recentlyAddedTransactionInfo.value =
      RecentlyAddedTransactionInfo(transactionPk, true, loopCount: flashCount);
}

class FlashingContainer extends StatefulWidget {
  final Widget child;
  final Duration flashDuration;
  final bool isAnimating;
  final Color backgroundColor;
  final int loopCount; // Add this property

  FlashingContainer({
    required this.child,
    this.flashDuration = const Duration(milliseconds: 500),
    this.isAnimating = true,
    this.backgroundColor = Colors.red,
    this.loopCount = 2, // Default loop count is 1
  });

  @override
  _FlashingContainerState createState() => _FlashingContainerState();
}

class _FlashingContainerState extends State<FlashingContainer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Color?> _colorTween;
  int _currentLoopCount = 0; // Track the current loop count

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.flashDuration,
    );

    _colorTween = ColorTween(
      begin: Colors.transparent,
      end: widget.backgroundColor,
    ).animate(_controller);

    if (widget.isAnimating) {
      _startAnimation();
    }
  }

  void _startAnimation() {
    if (_currentLoopCount < widget.loopCount || widget.loopCount == 0) {
      _controller.forward().then((_) {
        if (_controller.status == AnimationStatus.completed) {
          _currentLoopCount++;
          if (widget.loopCount == 0 || _currentLoopCount <= widget.loopCount) {
            _controller.reverse().then((_) {
              _startAnimation();
            });
          }
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant FlashingContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isAnimating) {
      _currentLoopCount = 0;
      _startAnimation();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _colorTween,
      builder: (context, child) {
        return Container(
          color: _colorTween.value ?? Colors.transparent,
          child: widget.child,
        );
      },
    );
  }
}

class TransactionSelectionCheck extends StatelessWidget {
  final bool selected;
  final bool? areTransactionsBeingSelected;
  final String? listID;
  final dynamic transaction;
  final Function(Transaction transaction, bool selected, bool isSwiping)
      selectTransaction;

  const TransactionSelectionCheck({
    required this.selected,
    required this.areTransactionsBeingSelected,
    this.listID,
    required this.transaction,
    required this.selectTransaction,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: Duration(milliseconds: 550),
      curve: Curves.easeInOutCubicEmphasized,
      child: selected || areTransactionsBeingSelected == true
          ? ScaleIn(
              key: ValueKey(areTransactionsBeingSelected),
              curve: Curves.easeInOutCubicEmphasized,
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: getIsFullScreen(context) ? 5 : 0,
                ),
                child: GestureDetector(
                  onVerticalDragStart: (_) {
                    selectTransaction(transaction, selected, true);
                  },
                  child: Tappable(
                    borderRadius: 100,
                    onTap: () {
                      selectTransaction(transaction, selected, false);
                    },
                    color: Colors.transparent,
                    child: Padding(
                      padding: EdgeInsetsDirectional.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      child: ScaledAnimatedSwitcher(
                        duration: Duration(milliseconds: 275),
                        keyToWatch: selected.toString(),
                        child: Transform.scale(
                          scale: selected ? 1 : 0.95,
                          child: Container(
                            decoration: BoxDecoration(
                              color: selected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? Colors.transparent
                                    : Theme.of(context)
                                        .colorScheme
                                        .primary
                                        .withOpacity(0.8),
                                width: 2,
                              ),
                            ),
                            padding: EdgeInsetsDirectional.all(2),
                            child: Icon(
                              Icons.check,
                              size: 14,
                              color: selected
                                  ? Theme.of(context).colorScheme.onPrimary
                                  : Colors.transparent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : Container(width: 7 + 8),
    );
  }
}
