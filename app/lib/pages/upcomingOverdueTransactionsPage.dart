import 'dart:async';

import 'package:budget/colors.dart';
import 'package:budget/lume/scheduled_period.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart' hide DateUtils;
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/subscriptionsPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/initializeNotifications.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/upcomingTransactionsFunctions.dart';
import 'package:budget/widgets/animatedExpanded.dart';
import 'package:budget/widgets/fab.dart';
import 'package:budget/widgets/fadeIn.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/widgets/noResults.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openPopup.dart' show RoutesToPopAfterDelete;
import 'package:budget/widgets/selectedTransactionsAppBar.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/destinationDirectory.dart' show navigationCopy;
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/transactionEntry/transactionEntry.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:budget/widgets/transactionEntry/incomeAmountArrow.dart';

class UpcomingOverdueTransactions extends StatefulWidget {
  const UpcomingOverdueTransactions({
    required this.overdueTransactions,
    this.initialPeriod,
    this.billsDue = false,
    super.key,
  });

  final bool? overdueTransactions;
  final ScheduledPeriod? initialPeriod;
  final bool billsDue;

  @override
  State<UpcomingOverdueTransactions> createState() =>
      UpcomingOverdueTransactionsState();
}

class UpcomingOverdueTransactionsState
    extends State<UpcomingOverdueTransactions> {
  static const _pageId = 'OverdueUpcoming';

  late bool? overdueTransactions = widget.overdueTransactions;
  bool get _isScheduledMenu =>
      widget.overdueTransactions == null && widget.initialPeriod == null;
  late ScheduledPeriod _period = widget.initialPeriod ??
      (_isScheduledMenu
          ? ScheduledPeriod.fromPreference(
              appStateSettings[scheduledMenuPeriodKey])
          : ScheduledPeriod.total);
  DateTime _today = DateUtils.dateOnly(DateTime.now());
  final _searchController = TextEditingController();
  final pageState = GlobalKey<PageFrameworkState>();
  Timer? _dayTimer;

  void scrollToTop() => pageState.currentState?.scrollToTop();

  @override
  void initState() {
    super.initState();
    _dayTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final day = DateUtils.dateOnly(DateTime.now());
      if (day == _today) return;
      _clearSelection();
      setState(() => _today = day);
    });
  }

  @override
  void dispose() {
    _dayTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  bool _clearSelection() {
    if (globalSelectedID.value[_pageId]?.isNotEmpty != true) return false;
    globalSelectedID.value = {...globalSelectedID.value, _pageId: []};
    return true;
  }

  void _selectStatus(bool? status) {
    if (status == overdueTransactions) return;
    _clearSelection();
    setState(() => overdueTransactions = status);
  }

  void _changeSearch() {
    _clearSelection();
    setState(() {});
  }

  void _selectPeriod(ScheduledPeriod period) {
    if (period == _period) return;
    _clearSelection();
    setState(() => _period = period);
    if (_isScheduledMenu) {
      updateSettings(scheduledMenuPeriodKey, period.name,
          updateGlobalState: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final search = _searchController.text.trim();
    final queryKey = ValueKey((_today, _period, overdueTransactions, search));
    final range = widget.billsDue
        ? ScheduledWindow.billsDue(_today)
        : _period.window(_today, overdue: overdueTransactions == true);
    final horizontal = getHorizontalPaddingConstrained(context) + 13;
    final color = switch (overdueTransactions) {
      true => getColor(context, 'unPaidOverdue'),
      false => getColor(context, 'unPaidUpcoming'),
      null => scheme.onSurface,
    };
    return WillPopScope(
      onWillPop: () async => !_clearSelection(),
      child: PageFramework(
        key: pageState,
        resizeToAvoidBottomInset: true,
        floatingActionButton: AnimateFABDelayed(
          enabled: overdueTransactions == null,
          fab: AddFAB(
            tooltip: 'add-upcoming'.tr(),
            openPage: AddTransactionPage(
              selectedType: TransactionSpecialType.upcoming,
              routesToPopAfterDelete: RoutesToPopAfterDelete.None,
            ),
          ),
        ),
        listID: _pageId,
        title: isWindowsDesktopMenu(context)
            ? navigationCopy(
                context, 'Pagamentos agendados', 'Scheduled payments')
            : 'scheduled'.tr(),
        dragDownToDismiss: true,
        actions: [
          IconButton(
            tooltip: 'settings'.tr(),
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => openBottomSheet(
              context,
              PopupFramework(
                title: navigationCopy(
                    context, 'Pagamentos agendados', 'Scheduled payments'),
                hasPadding: false,
                child: const UpcomingOverdueSettings(),
              ),
            ),
          ),
        ],
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                horizontal,
                12,
                horizontal,
                8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        14,
                        12,
                        14,
                        0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!widget.billsDue) ...[
                            ScheduledPeriodPicker(
                              period: _period,
                              onChanged: _selectPeriod,
                            ),
                            const SizedBox(height: 10),
                          ],
                          Text(
                            widget.billsDue
                                ? navigationCopy(
                                    context,
                                    'Despesas atrasadas e dos próximos sete dias, incluindo hoje',
                                    'Overdue expenses and the next seven days, including today')
                                : scheduledWindowLabel(context, _period, range,
                                    overdue: overdueTransactions == true),
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                          ),
                          CenteredAmountAndNumTransactions(
                            key: queryKey,
                            totalWithCountStream:
                                database.watchTotalWithCountOfUpcomingOverdue(
                              allWallets: context.watch<AllWallets>(),
                              isOverdueTransactions: overdueTransactions,
                              searchString: search,
                              window: range,
                            ),
                            textColor: color,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final status in const <bool?>[null, false, true])
                        ChoiceChip(
                          selected: status == overdueTransactions,
                          label: Text(switch (status) {
                            null => 'all'.tr(),
                            false => 'upcoming'.tr(),
                            true => 'overdue'.tr(),
                          }, textAlign: TextAlign.center),
                          onSelected: (_) => _selectStatus(status),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchController,
                    onChanged: (_) => _changeSearch(),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: 'search-transactions-placeholder'.tr(),
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: search.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'clear'.tr(),
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _searchController.clear();
                                _changeSearch();
                              },
                            ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          StreamBuilder<List<Transaction>>(
            key: queryKey,
            stream: database.watchAllOverdueUpcomingTransactions(
              overdueTransactions,
              searchString: search,
              window: range,
            ),
            builder: (context, snapshot) {
              final rows = snapshot.data;
              if (rows == null) {
                return SliverToBoxAdapter(
                  child: snapshot.hasError
                      ? Center(
                          child: NoResults(
                            message: navigationCopy(
                                context,
                                'Pagamentos indisponíveis.',
                                'Scheduled payments unavailable.'),
                          ),
                        )
                      : const SizedBox.shrink(),
                );
              }
              if (rows.isEmpty) {
                return SliverToBoxAdapter(
                  child: Center(
                    child: NoResults(message: 'no-transactions-found'.tr()),
                  ),
                );
              }
              return SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final item = rows[index];
                  return TransactionEntry(
                    key: ValueKey(item.transactionPk),
                    aboveWidget: UpcomingTransactionDateHeader(
                      selectedType: null,
                      transaction: item,
                    ),
                    openPage: AddTransactionPage(
                      transaction: item,
                      routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                    ),
                    transaction: item,
                    listID: _pageId,
                  );
                },
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 75)),
        ],
        selectedTransactionsAppBar: SelectedTransactionsAppBar(pageID: _pageId),
      ),
    );
  }
}

String scheduledWindowLabel(
  BuildContext context,
  ScheduledPeriod period,
  ScheduledWindow window, {
  bool overdue = false,
}) {
  switch (period) {
    case ScheduledPeriod.monthly:
      final name = overdue
          ? navigationCopy(context, 'Este mês', 'This month')
          : navigationCopy(context, 'Próximo mês', 'Next month');
      final month =
          MaterialLocalizations.of(context).formatMonthYear(window.start!);
      return '$name · $month';
    case ScheduledPeriod.yearly:
      return navigationCopy(
              context, 'Janeiro a dezembro', 'January to December') +
          ' · ' +
          window.start!.year.toString();
    case ScheduledPeriod.total:
      return navigationCopy(context, 'Todas as datas', 'All dates');
  }
}

class ScheduledPeriodPicker extends StatelessWidget {
  const ScheduledPeriodPicker({
    required this.period,
    required this.onChanged,
    super.key,
  });

  final ScheduledPeriod period;
  final ValueChanged<ScheduledPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final candidate in ScheduledPeriod.values)
          ChoiceChip(
            selected: period == candidate,
            label: Text(candidate.name.tr(), textAlign: TextAlign.center),
            onSelected: (selected) {
              if (selected) onChanged(candidate);
            },
          ),
      ],
    );
  }
}

class DoubleTotalWithCountStreamBuilder extends StatelessWidget {
  const DoubleTotalWithCountStreamBuilder({
    required this.totalWithCountStream,
    this.totalWithCountStream2,
    required this.builder,
    super.key,
  });

  final Stream<TotalWithCount?> totalWithCountStream;
  final Stream<TotalWithCount?>? totalWithCountStream2;
  final Widget Function(BuildContext, AsyncSnapshot<TotalWithCount?>) builder;

  @override
  Widget build(BuildContext context) {
    if (totalWithCountStream2 != null) {
      return StreamBuilder<TotalWithCount?>(
        stream: totalWithCountStream,
        builder: (context, snapshot1) {
          return StreamBuilder<TotalWithCount?>(
            stream: totalWithCountStream2,
            builder: (context, snapshot2) {
              final total1 = snapshot1.data;
              final total2 = snapshot2.data;
              return builder(
                context,
                AsyncSnapshot<TotalWithCount>.withData(
                  ConnectionState.done,
                  TotalWithCount(
                    total: (total1?.total ?? 0) + (total2?.total ?? 0),
                    count: (total1?.count ?? 0) + (total2?.count ?? 0),
                  ),
                ),
              );
            },
          );
        },
      );
    }
    return StreamBuilder<TotalWithCount?>(
      stream: totalWithCountStream,
      builder: builder,
    );
  }
}

class CenteredAmountAndNumTransactions extends StatelessWidget {
  const CenteredAmountAndNumTransactions({
    required this.totalWithCountStream,
    this.totalWithCountStream2,
    required this.textColor,
    this.getTextColor,
    this.getInitialText,
    this.showIncomeArrow = true,
    super.key,
  });

  final Stream<TotalWithCount?> totalWithCountStream;
  final Stream<TotalWithCount?>? totalWithCountStream2;
  final Color textColor;
  final String? Function(double totalAmount)? getInitialText;
  final Color? Function(double totalAmount)? getTextColor;
  final bool showIncomeArrow;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(height: 10),
        DoubleTotalWithCountStreamBuilder(
          totalWithCountStream: totalWithCountStream,
          totalWithCountStream2: totalWithCountStream2,
          builder: (context, snapshot) {
            double totalSpent = snapshot.data?.total ?? 0;
            int totalCount = snapshot.data?.count ?? 0;
            return Column(
              children: [
                AnimatedSizeSwitcher(
                  child: getInitialText != null &&
                          getInitialText!(totalSpent) != null
                      ? TextFont(
                          key: ValueKey(getInitialText!(totalSpent) ?? ""),
                          text: getInitialText!(totalSpent) ?? "",
                          fontSize: 16,
                          textColor: getColor(context, "textLight"),
                        )
                      : Container(
                          key: ValueKey(2),
                        ),
                ),
                Tappable(
                  color: Colors.transparent,
                  borderRadius: 15,
                  onLongPress: () {
                    copyToClipboard(
                      convertToMoney(
                        Provider.of<AllWallets>(context, listen: false),
                        totalSpent.abs(),
                        finalNumber: totalSpent,
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(10),
                    child: AmountWithColorAndArrow(
                      showIncomeArrow: showIncomeArrow,
                      totalSpent: totalSpent,
                      absoluteValueWhenNoArrow: true,
                      fontSize: 30,
                      iconSize: 30,
                      iconWidth: 20,
                      getTextColor: getTextColor,
                      textColor: textColor,
                    ),
                  ),
                ),
                TextFont(
                  text: totalCount.toString() +
                      " " +
                      (totalCount == 1
                          ? "transaction".tr().toLowerCase()
                          : "transactions".tr().toLowerCase()),
                  fontSize: 16,
                  textColor: getColor(context, "textLight"),
                ),
              ],
            );
          },
        ),
        SizedBox(height: 20),
      ],
    );
  }
}

class AutoPayUpcomingSetting extends StatelessWidget {
  const AutoPayUpcomingSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainerSwitch(
      title: "pay-upcoming".tr(),
      description: "pay-upcoming-description".tr(),
      onSwitched: (value) async {
        // Need to change setting first, otherwise the function would not run!
        await updateSettings("automaticallyPayUpcoming", value,
            updateGlobalState: false);
        await markUpcomingAsPaid();
        await setUpcomingNotifications(context);
      },
      initialValue: appStateSettings["automaticallyPayUpcoming"],
      icon: getTransactionTypeIcon(TransactionSpecialType.upcoming),
    );
  }
}

class AutoPayRepetitiveSetting extends StatelessWidget {
  const AutoPayRepetitiveSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainerSwitch(
      title: "pay-repetitive".tr(),
      description: "pay-repetitive-description".tr(),
      onSwitched: (value) async {
        // Need to change setting first, otherwise the function would not run!
        await updateSettings("automaticallyPayRepetitive", value,
            updateGlobalState: false);
        // Repetitive and subscriptions are handled by the same function
        await markSubscriptionsAsPaid(context);
        await setUpcomingNotifications(context);
      },
      initialValue: appStateSettings["automaticallyPayRepetitive"],
      icon: getTransactionTypeIcon(TransactionSpecialType.repetitive),
    );
  }
}

class MarkAsPaidOnDaySetting extends StatelessWidget {
  const MarkAsPaidOnDaySetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainerDropdown(
      title: "paid-date".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.event_available_outlined
          : Icons.event_available_rounded,
      initial: appStateSettings["markAsPaidOnOriginalDay"].toString(),
      items: ["false", "true"],
      onChanged: (value) async {
        updateSettings(
            "markAsPaidOnOriginalDay", value == "true" ? true : false,
            updateGlobalState: false);
      },
      getLabel: (item) {
        if (item == "false") return "current-date".tr().capitalizeFirst;
        if (item == "true") return "transaction-date".tr().capitalizeFirst;
      },
    );
  }
}

class UpcomingOverdueSettings extends StatelessWidget {
  const UpcomingOverdueSettings({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AutoPayUpcomingSetting(),
        AutoPayRepetitiveSetting(),
        AutoPaySubscriptionsSetting(),
        AutoPaySettingDescription(),
      ],
    );
  }
}

class AutoPaySettingDescription extends StatelessWidget {
  const AutoPaySettingDescription({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
          top: 13, bottom: 3, start: 25, end: 25),
      child: TextFont(
        text: "auto-pay-description".tr(),
        fontSize: 14,
        textColor: getColor(context, "textLight"),
        textAlign: TextAlign.center,
        maxLines: 5,
      ),
    );
  }
}
