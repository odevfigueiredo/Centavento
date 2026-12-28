import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/walletDetailsPage.dart';
import 'package:budget/widgets/animatedExpanded.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openContainerNavigation.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class LedgerCurrencyFlow {
  LedgerCurrencyFlow(this.currency, this.decimals);

  final String currency;
  final int decimals;
  double income = 0;
  double expense = 0;

  void record(double amount, {required bool isIncome}) {
    if (!isIncome) {
      expense += amount;
    } else {
      income += amount;
    }
  }

  double get net => income + expense;
}

String ledgerMoney(AllWallets wallets, double amount, TransactionWallet wallet,
    {String? displayLocale}) {
  return convertToMoney(
    wallets,
    amount,
    currencyKey: wallet.currency,
    decimals: wallet.decimals,
    displayLocale: displayLocale,
    forceAllDecimals: true,
    forceDefaultNumberFormatter: true,
  );
}

class LedgerDayHeading extends StatelessWidget {
  const LedgerDayHeading({
    required this.date,
    required this.count,
    this.total,
    this.daysUntil,
    this.pinned = false,
    this.constrainWidth = true,
    super.key,
  });

  final DateTime date;
  final int count;
  final String? total;
  final int? daysUntil;
  final bool pinned;
  final bool constrainWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shortDate = MaterialLocalizations.of(context).formatCompactDate(date);
    final relativeDay = checkYesterdayTodayTomorrow(date);
    final dayLabel = relativeDay is String
        ? relativeDay
        : DateFormat.EEEE(Localizations.localeOf(context).toString())
            .format(date);
    final days = daysUntil;
    final durationUnit = (days == 1 ? 'day' : 'days').tr().toLowerCase();
    final dateDetails =
        days == null ? shortDate : '$shortDate · $days $durationUnit';
    final horizontal =
        constrainWidth ? getHorizontalPaddingConstrained(context) + 16 : 2.0;
    final countLabel =
        '$count ${(count == 1 ? 'transaction' : 'transactions').tr().toLowerCase()}';

    final showOnlyDate = pinned &&
        MediaQuery.sizeOf(context).width < 420 &&
        MediaQuery.textScalerOf(context).scale(1) >= 1.65;
    final dateStyle = Theme.of(context).textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final heading = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        horizontal,
        pinned ? 8 : (constrainWidth ? 20 : 14),
        horizontal,
        0,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.only(bottom: pinned ? 8 : 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: pinned ? 3 : 1,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        showOnlyDate ? dateDetails : dayLabel.capitalizeFirst,
                        semanticsLabel: showOnlyDate
                            ? '${dayLabel.capitalizeFirst}, $dateDetails'
                            : null,
                        style: dateStyle,
                      ),
                    ),
                    if (!showOnlyDate)
                      Text(
                        dateDetails,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(width: pinned ? 8 : 12),
              Flexible(
                flex: pinned ? 2 : 1,
                fit: pinned ? FlexFit.tight : FlexFit.loose,
                child: Text(
                  total ?? countLabel,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return pinned
        ? ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: heading,
          )
        : heading;
  }
}

class LedgerSpendingSummary extends StatelessWidget {
  const LedgerSpendingSummary({
    required this.show,
    required this.flows,
    required this.dateTimeRange,
    this.onLongPress,
    super.key,
  });

  final bool show;
  final Iterable<LedgerCurrencyFlow> flows;
  final DateTimeRange? dateTimeRange;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sorted = flows.toList()
      ..sort((a, b) => a.currency.compareTo(b.currency));
    if (sorted.isEmpty) return const SizedBox.shrink();

    return AnimatedExpanded(
      axis: Axis.vertical,
      expand: show,
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: getHorizontalPaddingConstrained(context) + 16,
          vertical: 4,
        ),
        child: OpenContainerNavigation(
          borderRadius: 0,
          openPage: WalletDetailsPage(
            wallet: null,
            initialSearchFilters: SearchFilters(dateTimeRange: dateTimeRange),
          ),
          button: (openContainer) => Tappable(
            borderRadius: 0,
            color: Colors.transparent,
            onTap: openContainer,
            onLongPress: onLongPress,
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              padding: const EdgeInsetsDirectional.fromSTEB(2, 5, 2, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final flow in sorted) ...[
                    if (flow != sorted.first) const Divider(height: 15),
                    _LedgerFlow(currencyFlow: flow),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LedgerFlow extends StatelessWidget {
  const _LedgerFlow({required this.currencyFlow});

  final LedgerCurrencyFlow currencyFlow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final wallets = context.watch<AllWallets>();

    Widget metric(String label, double amount, Color color,
        {bool primary = false}) {
      final value = convertToMoney(
        wallets,
        amount,
        currencyKey: currencyFlow.currency,
        decimals: currencyFlow.decimals,
        displayLocale: Localizations.localeOf(context).toString(),
        forceAllDecimals: true,
        forceDefaultNumberFormatter: true,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              )),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: primary
                  ? financialAmountStyle(context, fontSize: 16, color: color)
                  : theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
            ),
          ),
        ],
      );
    }

    final result = metric('net-total'.tr(), currencyFlow.net, scheme.onSurface,
        primary: true);
    final income = metric(
        'income'.tr(), currencyFlow.income, getColor(context, 'incomeAmount'));
    final expense = metric('expense'.tr(), currencyFlow.expense,
        getColor(context, 'expenseAmount'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                currencyFlow.currency.toUpperCase(),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            Icon(Icons.north_east_rounded,
                color: scheme.onSurfaceVariant, size: 15),
          ],
        ),
        const SizedBox(height: 4),
        LayoutBuilder(builder: (context, constraints) {
          final sideBySide = constraints.maxWidth >=
              340 * MediaQuery.textScalerOf(context).scale(1);
          if (sideBySide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: result),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: income),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: expense),
              ],
            );
          }
          final stacked = constraints.maxWidth <
              116 * MediaQuery.textScalerOf(context).scale(1);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              result,
              const SizedBox(height: 6),
              if (stacked) ...[
                income,
                const SizedBox(height: 6),
                expense,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: income),
                    const SizedBox(width: 14),
                    Expanded(child: expense),
                  ],
                ),
            ],
          );
        }),
      ],
    );
  }
}
