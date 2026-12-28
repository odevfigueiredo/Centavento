import 'package:budget/lume/play_access.dart';
import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/lume/dashboard_chart.dart';
import 'package:budget/lume/home_layout.dart';
import 'package:budget/lume/custom_dashboard_chart.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/homePage/homePageAllSpendingSummary.dart';
import 'package:budget/pages/homePage/homePageBudgets.dart';
import 'package:budget/pages/homePage/homePageCreditDebts.dart';
import 'package:budget/pages/homePage/homePageHeatmap.dart';
import 'package:budget/pages/homePage/homePageLineGraph.dart';
import 'package:budget/pages/homePage/homePageNetWorth.dart';
import 'package:budget/pages/homePage/homePageObjectives.dart';
import 'package:budget/lume/scheduled_period.dart';
import 'package:budget/pages/homePage/homePageUpcomingTransactions.dart';
import 'package:budget/pages/homePage/homePageWalletSwitcher.dart';
import 'package:budget/pages/settingsPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/modified/reorderable_list.dart';
import 'package:budget/struct/navBarIconsData.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/animatedExpanded.dart';
import 'package:budget/widgets/editRowEntry.dart';
import 'package:budget/widgets/destinationDirectory.dart' show navigationCopy;
import 'package:budget/widgets/listItem.dart';
import 'package:budget/widgets/moreIcons.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/outlinedButtonStacked.dart';
import 'package:budget/widgets/radioItems.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/util/showDatePicker.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart' hide SliverReorderableList;
import 'package:flutter/material.dart' hide SliverReorderableList;
import 'package:flutter/services.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/functions.dart';
import 'package:material_symbols_icons/material_symbols_icons.dart';

// We need to refresh the home page when this route is popped

class EditHomePageItem {
  final IconData icon;
  final String name;
  bool isEnabled;
  final Function(bool value) onSwitched;
  final Function()? onTap;
  List<Widget>? extraWidgetsBelow;

  EditHomePageItem({
    required this.icon,
    required this.name,
    required this.isEnabled,
    required this.onSwitched,
    this.onTap,
    this.extraWidgetsBelow,
  });
}

class EditHomePage extends StatefulWidget {
  const EditHomePage({super.key});

  @override
  State<EditHomePage> createState() => _EditHomePageState();
}

class _EditHomePageState extends State<EditHomePage> {
  @override
  void initState() {
    super.initState();
    playAccess.addListener(_onPlanChanged);
  }

  void _onPlanChanged() {
    if (mounted) setState(_loadLayout);
  }

  @override
  void dispose() {
    playAccess.removeListener(_onPlanChanged);
    super.dispose();
  }

  bool dragDownToDismissEnabled = true;
  int currentReorder = -1;

  Map<String, EditHomePageItem> editHomePageItems = {};
  List<String> keyOrder = [];
  HomeLayoutProfile? _layout;
  Object? _observedProfile;

  HomeLayoutProfile get _profile => _layout ?? activeHomeLayout(context);
  bool get _wide => _profile.isWide;
  bool get _separateLayouts =>
      appStateSettings[perPlatformHomeLayoutsKey] != false;

  bool _isOn(String key) => _profile.isVisible(key);

  void _saveVisibility(String key, bool value) {
    _profile.setVisibility(key, value);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_layout == null) {
      _layout = activeHomeLayout(context);
      _loadLayout();
    }
  }

  void _loadLayout() {
    _observedProfile = appStateSettings[_profile.overrideKey];
    editHomePageItems = {
      for (final chart in DashboardChartType.values)
        chart.homeKey: EditHomePageItem(
          icon: chart.icon,
          name: chart.title,
          isEnabled: chart.available && _isOn(chart.preference),
          onSwitched: (value) {
            if (chart.available) _saveVisibility(chart.preference, value);
          },
          onTap: () =>
              openDashboardChartSettings(context, chart, wideLayout: _wide),
        ),
      "wallets": EditHomePageItem(
        icon: appStateSettings["outlinedIcons"]
            ? Icons.account_balance_wallet_outlined
            : Icons.account_balance_wallet_rounded,
        name: "accounts".tr(),
        isEnabled: _isOn("showWalletSwitcher"),
        onSwitched: (value) {
          _saveVisibility("showWalletSwitcher", value);
        },
        onTap: () {
          openBottomSheet(
            context,
            EditHomePagePinnedWalletsPopup(
              homePageWidgetDisplay: HomePageWidgetDisplay.WalletSwitcher,
              showCyclePicker: true,
            ),
            useCustomController: true,
          );
        },
      ),
      "monthlyFlow": EditHomePageItem(
        icon: Icons.compare_arrows_rounded,
        name: Localizations.localeOf(context).languageCode == 'pt'
            ? 'Fluxo do mês'
            : 'Monthly cash flow',
        isEnabled: _isOn("showMonthlyFlow"),
        onSwitched: (value) => _saveVisibility("showMonthlyFlow", value),
      ),
      "walletsList": EditHomePageItem(
        icon: appStateSettings["outlinedIcons"]
            ? Icons.format_list_bulleted_outlined
            : Icons.format_list_bulleted_rounded,
        name: "accounts-list".tr(),
        isEnabled: _isOn("showWalletList"),
        onSwitched: (value) {
          _saveVisibility("showWalletList", value);
        },
        onTap: () {
          openBottomSheet(
            context,
            EditHomePagePinnedWalletsPopup(
              homePageWidgetDisplay: HomePageWidgetDisplay.WalletList,
              showCyclePicker: true,
            ),
            useCustomController: true,
          );
        },
      ),
      "budgets": EditHomePageItem(
        icon: appStateSettings["outlinedIcons"]
            ? Icons.donut_small_outlined
            : MoreIcons.chart_pie,
        name: "budgets".tr(),
        isEnabled: _isOn("showPinnedBudgets"),
        onSwitched: (value) {
          _saveVisibility("showPinnedBudgets", value);
        },
        onTap: () {
          openBottomSheet(
            context,
            EditHomePagePinnedBudgetsPopup(
              showBudgetsTotalLabelSetting: true,
            ),
            useCustomController: true,
          );
        },
      ),
      "objectives": EditHomePageItem(
        icon: appStateSettings["outlinedIcons"]
            ? Icons.savings_outlined
            : Icons.savings_rounded,
        name: "goals".tr(),
        isEnabled: _isOn("showObjectives"),
        onSwitched: (value) {
          _saveVisibility("showObjectives", value);
        },
        onTap: () async {
          openBottomSheet(
            context,
            EditHomePagePinnedGoalsPopup(
                showGoalsTotalLabelSetting: true,
                objectiveType: ObjectiveType.goal),
            useCustomController: true,
          );
        },
      ),
      "overdueUpcoming": _scheduledCardItem(overdue: false),
      "overduePayments": _scheduledCardItem(overdue: true),
      "paymentForecast": EditHomePageItem(
        icon: Icons.event_note_outlined,
        name: "Próximos pagamentos",
        isEnabled: _isOn("showPaymentForecast"),
        onSwitched: (value) => _saveVisibility("showPaymentForecast", value),
      ),
      "monthlyForecast": EditHomePageItem(
        icon: Icons.bar_chart_rounded,
        name: "Projeção de 6 meses",
        isEnabled: _isOn("showMonthlyForecast"),
        onSwitched: (value) => _saveVisibility("showMonthlyForecast", value),
      ),
      for (final chart in DashboardChartKind.values)
        chart.name: EditHomePageItem(
          icon: chart.icon,
          name: chart.title,
          isEnabled: _isOn(chart.preference),
          onSwitched: (value) => _saveVisibility(chart.preference, value),
        ),
      "creditDebts": EditHomePageItem(
        icon: getTransactionTypeIcon(TransactionSpecialType.credit),
        // name: "lent-and-borrowed".tr(),
        name: "loans".tr(),
        isEnabled: _isOn("showCreditDebt"),
        onSwitched: (value) {
          _saveVisibility("showCreditDebt", value);
        },
        onTap: () async {
          openCreditDebtsSettings(context);
        },
      ),
      "objectiveLoans": EditHomePageItem(
        icon: appStateSettings["outlinedIcons"]
            ? Icons.av_timer_outlined
            : Icons.av_timer_rounded,
        name: "long-term-loans".tr(),
        isEnabled: _isOn("showObjectiveLoans"),
        onSwitched: (value) {
          _saveVisibility("showObjectiveLoans", value);
        },
        onTap: () async {
          openBottomSheet(
            context,
            EditHomePagePinnedGoalsPopup(
              showGoalsTotalLabelSetting: true,
              objectiveType: ObjectiveType.loan,
            ),
            useCustomController: true,
          );
        },
      ),
      "allSpendingSummary": EditHomePageItem(
        icon: appStateSettings["outlinedIcons"]
            ? Icons.swap_vert_outlined
            : Icons.swap_vert_rounded,
        name: "income-and-expenses".tr(),
        isEnabled: _isOn("showAllSpendingSummary"),
        onSwitched: (value) {
          _saveVisibility("showAllSpendingSummary", value);
        },
        onTap: () async {
          await openAllSpendingSettings(context);
        },
      ),
      "netWorth": EditHomePageItem(
        icon: appStateSettings["outlinedIcons"]
            ? Icons.area_chart_outlined
            : Icons.area_chart_rounded,
        name: "net-worth".tr(),
        isEnabled: _isOn("showNetWorth"),
        onSwitched: (value) {
          _saveVisibility("showNetWorth", value);
        },
        extraWidgetsBelow: [],
        onTap: () async {
          await openNetWorthSettings(context);
        },
      ),
      "spendingGraph": EditHomePageItem(
        icon: appStateSettings["outlinedIcons"]
            ? Icons.insights_outlined
            : Icons.insights_rounded,
        name: "spending-graph".tr(),
        isEnabled: _isOn("showSpendingGraph"),
        onSwitched: (value) {
          _saveVisibility("showSpendingGraph", value);
        },
        extraWidgetsBelow: [],
        onTap: () async {
          String defaultLabel = "default-line-graph".tr();
          String allTimeLabel = "all-time".tr();
          String customLabel = "custom-line-graph".tr();
          List<Budget> allBudgets = await database.getAllBudgets();
          openBottomSheet(
            context,
            PopupFramework(
              title: "select-graph".tr(),
              child: RadioItems(
                items: [
                  defaultLabel,
                  allTimeLabel,
                  customLabel,
                  ...[
                    for (Budget budget in allBudgets) budget.budgetPk.toString()
                  ],
                ],
                colorFilter: (budgetPk) {
                  for (Budget budget in allBudgets)
                    if (budget.budgetPk.toString() == budgetPk.toString()) {
                      return dynamicPastel(
                        context,
                        lightenPastel(
                          HexColor(
                            budget.colour,
                            defaultColor: Theme.of(context).colorScheme.primary,
                          ),
                          amount: 0.2,
                        ),
                        amount: 0.1,
                      );
                    }
                  return null;
                },
                displayFilter: (budgetPk) {
                  for (Budget budget in allBudgets)
                    if (budget.budgetPk.toString() == budgetPk.toString()) {
                      return budget.name;
                    }
                  if (budgetPk == customLabel)
                    return ('${customLabel} (${getWordedDateShortMore(DateTime.parse(appStateSettings["lineGraphStartDate"]), includeYear: true)})');
                  return budgetPk;
                },
                initial: appStateSettings["lineGraphDisplayType"] ==
                        LineGraphDisplay.Default30Days.index
                    ? defaultLabel
                    : appStateSettings["lineGraphDisplayType"] ==
                            LineGraphDisplay.AllTime.index
                        ? allTimeLabel
                        : appStateSettings["lineGraphDisplayType"] ==
                                LineGraphDisplay.CustomStartDate.index
                            ? customLabel
                            : appStateSettings["lineGraphReferenceBudgetPk"]
                                .toString(),
                onChanged: (value) async {
                  if (value == defaultLabel) {
                    updateSettings(
                      "lineGraphDisplayType",
                      LineGraphDisplay.Default30Days.index,
                      pagesNeedingRefresh: [],
                      updateGlobalState: false,
                    );
                  } else if (value == allTimeLabel) {
                    updateSettings(
                      "lineGraphDisplayType",
                      LineGraphDisplay.AllTime.index,
                      pagesNeedingRefresh: [],
                      updateGlobalState: false,
                    );
                  } else if (value == customLabel) {
                    DateTime? picked = await showCustomDatePicker(
                      context,
                      DateTime.parse(appStateSettings["lineGraphStartDate"]),
                    );
                    if (picked == null || picked.isAfter(DateTime.now())) {
                      if (DateTime.parse(appStateSettings["lineGraphStartDate"])
                          .isAfter(DateTime.now())) {
                        picked = DateTime.now();
                      } else {
                        picked = DateTime.parse(
                            appStateSettings["lineGraphStartDate"]);
                      }
                    }
                    updateSettings(
                      "lineGraphStartDate",
                      picked.toString(),
                      pagesNeedingRefresh: [],
                      updateGlobalState: false,
                    );
                    updateSettings(
                      "lineGraphDisplayType",
                      LineGraphDisplay.CustomStartDate.index,
                      pagesNeedingRefresh: [],
                      updateGlobalState: false,
                    );
                  } else {
                    updateSettings(
                      "lineGraphReferenceBudgetPk",
                      value,
                      pagesNeedingRefresh: [],
                      updateGlobalState: false,
                    );
                    updateSettings(
                      "lineGraphDisplayType",
                      LineGraphDisplay.Budget.index,
                      pagesNeedingRefresh: [],
                      updateGlobalState: false,
                    );
                  }
                  popRoute(context);
                },
              ),
            ),
          );
        },
      ),
      "pieChart": EditHomePageItem(
        icon: appStateSettings["outlinedIcons"]
            ? Icons.pie_chart_outline
            : Icons.pie_chart_rounded,
        name: "pie-chart".tr(),
        isEnabled: _isOn("showPieChart"),
        onSwitched: (value) {
          _saveVisibility("showPieChart", value);
        },
        extraWidgetsBelow: [],
        onTap: () {
          openPieChartHomePageBottomSheetSettings(context);
        },
      ),
      "heatMap": EditHomePageItem(
        icon: appStateSettings["outlinedIcons"]
            ? Icons.grid_on_outlined
            : Icons.grid_on_rounded,
        name: "heat-map".tr(),
        isEnabled: _isOn("showHeatMap"),
        onSwitched: (value) {
          _saveVisibility("showHeatMap", value);
        },
        extraWidgetsBelow: [],
        onTap: () {
          openHeatMapHomePageBottomSheetSettings(context);
        },
      ),
      "transactionsList": EditHomePageItem(
        icon: navBarIconsData["transactions"]!.iconData,
        name: "transactions-list".tr(),
        isEnabled: _isOn("showTransactionsList"),
        onSwitched: (value) {
          _saveVisibility("showTransactionsList", value);
        },
        extraWidgetsBelow: [],
        onTap: () {
          openTransactionsListHomePageBottomSheetSettings(context);
        },
      ),
    };
    keyOrder = _profile.order;
  }

  EditHomePageItem _scheduledCardItem({required bool overdue}) {
    final key = overdue ? overdueCardVisibilityKey : upcomingCardVisibilityKey;
    return EditHomePageItem(
      icon: overdue ? Icons.event_busy_outlined : Icons.event_note_outlined,
      name: (overdue ? 'overdue' : 'upcoming').tr(),
      isEnabled: _isOn(key),
      onSwitched: (visible) => _saveVisibility(key, visible),
      onTap: () => configureScheduledCard(context, _profile, overdue: overdue),
    );
  }

  void _selectLayout(HomeLayoutProfile profile) {
    if (_profile == profile) return;
    setState(() {
      _layout = profile;
      _loadLayout();
    });
  }

  Future<void> _setSeparateLayouts(bool value) async {
    await updateSettings(perPlatformHomeLayoutsKey, value,
        pagesNeedingRefresh: const [0], updateGlobalState: false);
    if (!mounted) return;
    setState(() {
      _layout = activeHomeLayout(context);
      _loadLayout();
    });
  }

  toggleSwitch(String key) {
    editHomePageItems[key]
        ?.onSwitched(!(editHomePageItems[key]?.isEnabled ?? false));
    setState(() {
      editHomePageItems[key]?.isEnabled =
          !(editHomePageItems[key]?.isEnabled ?? false);
    });
  }

  Future<void> _openChartCatalog() async {
    await pushRoute(context, _HomeChartCatalog(profile: _profile));
    if (mounted) setState(_loadLayout);
  }

  @override
  Widget build(BuildContext context) {
    if (!_separateLayouts && _profile.overrideKey != null) {
      _layout = activeHomeLayout(context);
      _loadLayout();
    } else if (_profile.overrideKey != null &&
        !identical(_observedProfile, appStateSettings[_profile.overrideKey])) {
      _loadLayout();
    }
    final visibleKeys = keyOrder
        .where((key) =>
            !key.startsWith('chart:') ||
            editHomePageItems[key]?.isEnabled == true)
        .toList();
    final enabledCharts =
        visibleKeys.where((key) => key.startsWith('chart:')).length;
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    return WillPopScope(
      onWillPop: () async {
        // We need to refresh the home page when this route is popped
        homePageStateKey.currentState?.refreshState();
        return true;
      },
      child: PageFramework(
        horizontalPaddingConstrained: true,
        dragDownToDismiss: true,
        dragDownToDismissEnabled: dragDownToDismissEnabled,
        title: "edit-home".tr(),
        expandedHeight: 56,
        appBarBackgroundColor: Theme.of(context).scaffoldBackgroundColor,
        forceBackgroundColors: true,
        slivers: [
          if (appStateSettings["showExtraInfoText"] != false)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 10, 18, 12),
                child: Text(
                  "tap-each-section-to-customize".tr(),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 10, 18, 10),
              child: Column(
                children: [
                  DropdownButtonFormField<HomeLayoutProfile>(
                    key: ValueKey(_profile),
                    value: _profile,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText:
                          portuguese ? 'Layout do início' : 'Home layout',
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      for (final profile in HomeLayoutProfile.values)
                        if (_separateLayouts || profile.overrideKey == null)
                          DropdownMenuItem(
                            value: profile,
                            child: Text(switch (profile) {
                              HomeLayoutProfile.compact => portuguese
                                  ? 'Padrão compacto'
                                  : 'Compact default',
                              HomeLayoutProfile.wide =>
                                portuguese ? 'Padrão amplo' : 'Wide default',
                              _ => profile.label,
                            }),
                          ),
                    ],
                    onChanged: currentReorder != -1
                        ? null
                        : (profile) {
                            if (profile != null) _selectLayout(profile);
                          },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(portuguese
                        ? 'Separar Windows e Android'
                        : 'Separate Windows and Android'),
                    value: _separateLayouts,
                    onChanged: _setSeparateLayouts,
                  ),
                ],
              ),
            ),
          ),
          if (_wide)
            SliverToBoxAdapter(
              child: PanelSectionSeparator(
                orderKey: "ORDER:CENTER",
              ),
            ),
          SliverToBoxAdapter(
            child: HomePageEditRowEntryUsername(
              key: ValueKey(_profile),
              iconData: appStateSettings["outlinedIcons"]
                  ? Icons.edit_outlined
                  : Icons.edit_rounded,
              initialValue: _isOn("showUsernameWelcomeBanner"),
              name: appStateSettings["username"] == null ||
                      appStateSettings["username"] == ""
                  ? "homepage-banner".tr()
                  : "username-banner".tr(),
              onChanged: (value) {
                _saveVisibility("showUsernameWelcomeBanner", value);
              },
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 8),
              child: Card.outlined(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.query_stats_rounded),
                  title: Text(
                      portuguese ? 'Biblioteca de gráficos' : 'Chart library'),
                  subtitle: Text(portuguese
                      ? "$enabledCharts ${enabledCharts == 1 ? 'gráfico ativo' : 'gráficos ativos'} · ${DashboardChartType.values.length} opções"
                      : "$enabledCharts active ${enabledCharts == 1 ? 'chart' : 'charts'} · ${DashboardChartType.values.length} options"),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: editHomePageItems.isEmpty ? null : _openChartCatalog,
                ),
              ),
            ),
          ),
          SliverReorderableList(
            onReorderStart: (index) {
              HapticFeedback.heavyImpact();
              setState(() {
                dragDownToDismissEnabled = false;
                currentReorder = index;
              });
            },
            onReorderEnd: (_) {
              setState(() {
                dragDownToDismissEnabled = true;
                currentReorder = -1;
              });
            },
            itemBuilder: (context, index) {
              if (visibleKeys.length <= index)
                return Container(
                  key: ValueKey(index),
                );
              String key = visibleKeys[index];

              if (["ORDER:LEFT", "ORDER:RIGHT"].contains(key)) {
                return PanelSectionSeparator(
                  orderKey: key,
                  key: ValueKey(key),
                );
              }

              if (editHomePageItems[key] == null)
                return Container(
                  key: ValueKey(index),
                );

              return HomePageEditRowEntry(
                key: ValueKey(key),
                text: editHomePageItems[key]!.name,
                iconData: editHomePageItems[key]!.icon,
                toggleSwitch: () => toggleSwitch(key),
                switchValue: editHomePageItems[key]?.isEnabled ?? false,
                canReorder: true,
                currentReorder: currentReorder != -1 && currentReorder != index,
                onTap: editHomePageItems[key]?.onTap,
                extraWidgetsBelow: editHomePageItems[key]?.extraWidgetsBelow,
                index: index,
              );
            },
            itemCount: visibleKeys.length,
            onReorder: (oldIndex, newIndex) async {
              setState(() {
                final key = visibleKeys[oldIndex];
                final anchor = newIndex < visibleKeys.length
                    ? visibleKeys[newIndex]
                    : null;
                if (key == anchor) return;
                keyOrder.remove(key);
                keyOrder.insert(
                  anchor == null ? keyOrder.length : keyOrder.indexOf(anchor),
                  key,
                );
              });
              await _profile.setOrder(keyOrder.toList());
              return true;
            },
          ),
        ],
      ),
    );
  }
}

class _HomeChartCatalog extends StatefulWidget {
  const _HomeChartCatalog({required this.profile});

  final HomeLayoutProfile profile;

  @override
  State<_HomeChartCatalog> createState() => _HomeChartCatalogState();
}

class _HomeChartCatalogState extends State<_HomeChartCatalog> {
  @override
  void initState() {
    super.initState();
    playAccess.addListener(_onPlanChanged);
  }

  void _onPlanChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    playAccess.removeListener(_onPlanChanged);
    super.dispose();
  }

  final _saving = <DashboardChartType>{};

  bool _isEnabled(DashboardChartType type) =>
      type.available && widget.profile.isVisible(type.preference);

  Future<void> _toggle(DashboardChartType chart, bool visible) async {
    if (!chart.available) return chart.unlock(context);
    setState(() => _saving.add(chart));
    try {
      await widget.profile.setVisibility(chart.preference, visible);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(navigationCopy(
              context,
              'Não foi possível salvar o gráfico.',
              'Could not save the chart.')),
        ));
      }
    } finally {
      if (mounted) setState(() => _saving.remove(chart));
    }
  }

  @override
  Widget build(BuildContext context) {
    String copy(String pt, String en) => navigationCopy(context, pt, en);
    final profileName = switch (widget.profile) {
      HomeLayoutProfile.compact => copy('Padrão compacto', 'Compact default'),
      HomeLayoutProfile.wide => copy('Padrão amplo', 'Wide default'),
      _ => widget.profile.label,
    };
    final groups = <String, List<DashboardChartType>>{};
    for (final type in DashboardChartType.values) {
      groups.putIfAbsent(type.group, () => []).add(type);
    }
    return Scaffold(
      appBar:
          AppBar(title: Text(copy('Biblioteca de gráficos', 'Chart library'))),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                  child: Text(copy(
                    '$profileName · Escolha os gráficos e ajuste cada um pela engrenagem.',
                    '$profileName · Add charts and use the gear to configure each one.',
                  )),
                ),
                for (final group in groups.entries)
                  Card.outlined(
                    child: ExpansionTile(
                      key: PageStorageKey(group.key),
                      title: Text(group.key),
                      subtitle: Text(copy(
                          '${group.value.where(_isEnabled).length} de ${group.value.length} ativos',
                          '${group.value.where(_isEnabled).length} of ${group.value.length} enabled')),
                      children: [
                        for (final chart in group.value)
                          if (!chart.available)
                            ListTile(
                              leading: Icon(chart.icon),
                              title: Text(chart.title),
                              subtitle: Text(chart.minimumPlan.title),
                              trailing: const Icon(Icons.lock_outline),
                              onTap: () => chart.unlock(context),
                            )
                          else
                            ListTile(
                              leading: Icon(chart.icon),
                              title: Text(chart.title),
                              onTap: () => openDashboardChartSettings(
                                  context, chart,
                                  wideLayout: widget.profile.isWide),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: copy('Configurar ${chart.title}',
                                        'Configure ${chart.title}'),
                                    icon: const Icon(Icons.settings_outlined),
                                    onPressed: () => openDashboardChartSettings(
                                        context, chart,
                                        wideLayout: widget.profile.isWide),
                                  ),
                                  Semantics(
                                    label: chart.title,
                                    child: Switch(
                                      value: _isEnabled(chart),
                                      onChanged: _saving.contains(chart)
                                          ? null
                                          : (value) => _toggle(chart, value),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomePageEditRowEntry extends StatelessWidget {
  const HomePageEditRowEntry({
    super.key,
    required this.currentReorder,
    required this.canReorder,
    required this.switchValue,
    required this.toggleSwitch,
    required this.iconData,
    required this.text,
    required this.extraWidgetsBelow,
    required this.index,
    required this.onTap,
  });
  final bool currentReorder;
  final bool canReorder;
  final bool switchValue;
  final VoidCallback toggleSwitch;
  final IconData iconData;
  final String text;
  final List<Widget>? extraWidgetsBelow;
  final int index;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return EditRowEntry(
      stackActions: MediaQuery.sizeOf(context).width <= 420 &&
          MediaQuery.textScalerOf(context).scale(16) >= 24,
      canReorder: canReorder,
      key: ValueKey(key),
      currentReorder: currentReorder,
      padding:
          EdgeInsetsDirectional.only(start: 18, end: 0, top: 16, bottom: 16),
      extraWidget: Row(
        children: [
          getPlatform() == PlatformOS.isIOS
              ? CupertinoSwitch(
                  activeColor: Theme.of(context).colorScheme.primary,
                  value: switchValue,
                  onChanged: (value) => toggleSwitch(),
                )
              : Switch(
                  activeColor: Theme.of(context).colorScheme.primary,
                  value: switchValue,
                  onChanged: (value) => toggleSwitch(),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
        ],
      ),
      content: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            iconData,
            color: Theme.of(context).colorScheme.primary,
          ),
          SizedBox(width: 13),
          Expanded(
            child: TextFont(
              text: text,
              fontWeight: FontWeight.bold,
              fontSize: 17,
              maxLines: 5,
            ),
          ),
        ],
      ),
      hasMoreOptionsIcon: onTap != null,
      extraWidgetsBelow: extraWidgetsBelow,
      canDelete: false,
      index: index,
      onTap: onTap ?? () => toggleSwitch(),
      openPage: Container(),
    );
  }
}

class PanelSectionSeparator extends StatelessWidget {
  const PanelSectionSeparator({required this.orderKey, super.key});
  final String orderKey;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
          start: 15, end: 15, top: 20, bottom: 10),
      child: Row(
        children: [
          if (orderKey == "ORDER:LEFT")
            TextFont(
              text: "left-panel".tr(),
              fontSize: 16,
              textAlign: TextAlign.start,
            ),
          Expanded(
              child: HorizontalBreak(
            padding: const EdgeInsetsDirectional.all(15),
          )),
          if (orderKey == "ORDER:CENTER")
            TextFont(
              text: Localizations.localeOf(context).languageCode == 'pt'
                  ? 'Topo do painel'
                  : "top-center".tr(),
              fontSize: 16,
              textAlign: TextAlign.end,
            ),
          if (orderKey == "ORDER:CENTER")
            Expanded(
                child: HorizontalBreak(
              padding: const EdgeInsetsDirectional.all(15),
            )),
          if (orderKey == "ORDER:RIGHT")
            TextFont(
              text: "right-panel".tr(),
              fontSize: 16,
              textAlign: TextAlign.end,
            ),
        ],
      ),
    );
  }
}

Future openTransactionsListHomePageBottomSheetSettings(
    BuildContext context) async {
  await openBottomSheet(
    context,
    TransactionsListHomePageBottomSheetSettings(),
  );
}

class TransactionsListHomePageBottomSheetSettings extends StatefulWidget {
  const TransactionsListHomePageBottomSheetSettings({super.key});

  @override
  State<TransactionsListHomePageBottomSheetSettings> createState() =>
      _TransactionsListHomePageBottomSheetSettingsState();
}

class _TransactionsListHomePageBottomSheetSettingsState
    extends State<TransactionsListHomePageBottomSheetSettings> {
  int futureTransactionDaysHomePage =
      appStateSettings["futureTransactionDaysHomePage"];
  @override
  Widget build(BuildContext context) {
    return PopupFramework(
      title: "transaction-list".tr(),
      subtitle: "transaction-list-home-description".tr() +
          " " +
          "and-any-transactions".tr() +
          " " +
          futureTransactionDaysHomePage.toString() +
          " " +
          (futureTransactionDaysHomePage == 1
              ? "day-ahead".tr()
              : "days-ahead".tr()),
      child: Column(
        children: [
          SettingsContainerDropdown(
            enableBorderRadius: true,
            items: ["0", "1", "4", "7", "14"],
            onChanged: (value) {
              updateSettings("futureTransactionDaysHomePage", int.parse(value),
                  pagesNeedingRefresh: [], updateGlobalState: false);
              setState(() {
                futureTransactionDaysHomePage = int.parse(value);
              });
            },
            initial:
                appStateSettings["futureTransactionDaysHomePage"].toString(),
            title: "future-transaction-days".tr(),
            description: "future-transaction-days-description".tr(),
            icon: appStateSettings["outlinedIcons"]
                ? Symbols.event_upcoming_sharp
                : Symbols.event_upcoming_rounded,
          ),
          HorizontalBreakAbove(
            padding: EdgeInsetsDirectional.symmetric(vertical: 15),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 5),
                  child: TextFont(
                    text:
                        "applies-when-switching-tabs-in-the-homepage-transactions-list"
                            .tr(),
                    maxLines: 10,
                    fontSize: getPlatform() == PlatformOS.isIOS ? 14 : 16,
                    textAlign: getPlatform() == PlatformOS.isIOS
                        ? TextAlign.center
                        : TextAlign.start,
                  ),
                ),
                SizedBox(height: 15),
                IncomeAndExpenseOnlyPicker(
                  initialValue: appStateSettings[
                          "homePageTransactionsListIncomeAndExpenseOnly"] ==
                      true,
                  onChanged: (value) {
                    updateSettings(
                        "homePageTransactionsListIncomeAndExpenseOnly", value,
                        updateGlobalState: false);
                  },
                ),
              ],
            ),
          ),
          SizedBox(height: 10),
        ],
      ),
    );
  }
}

Future openPieChartHomePageBottomSheetSettings(BuildContext context) async {
  await openBottomSheet(
    context,
    PopupFramework(
      title: "pie-chart".tr(),
      subtitle: "applies-to-homepage".tr(),
      child: Column(
        children: [
          WalletPickerPeriodCycle(
            allWalletsSettingKey: "pieChartAllWallets",
            cycleSettingsExtension: "PieChart",
            homePageWidgetDisplay: HomePageWidgetDisplay.PieChart,
          ),
          HorizontalBreakAbove(
            padding: EdgeInsetsDirectional.symmetric(vertical: 15),
            child: IncomeAndExpenseOnlyPicker(
              initialValue:
                  appStateSettings["pieChartIncomeAndExpenseOnly"] == true,
              onChanged: (value) {
                updateSettings("pieChartIncomeAndExpenseOnly", value,
                    updateGlobalState: false);
              },
            ),
          ),
          SizedBox(height: 10),
        ],
      ),
      // Column(
      //   children: [
      //     RadioItems(
      //       items: <String>[
      //         "outgoing",
      //         "incoming",
      //       ],
      //       displayFilter: (type) {
      //         return type.toString().tr();
      //       },
      //       initial: appStateSettings["pieChartTotal"],
      //       onChanged: (type) async {
      //         updateSettings("pieChartTotal", type, updateGlobalState: false);
      //         popRoute(context, );
      //       },
      //     ),
      //     Padding(
      //       padding: const EdgeInsetsDirectional.only(top: 5),
      //       child: HorizontalBreakAbove(
      //         enabled: true,
      //         child: PeriodCyclePicker(
      //           cycleSettingsExtension: "PieChart",
      //         ),
      //       ),
      //     ),
      //   ],
      // ),
    ),
  );
}

Future openHeatMapHomePageBottomSheetSettings(BuildContext context) async {
  await openBottomSheet(
    context,
    HomePageHeatMapSettings(),
  );
}

class IncomeAndExpenseOnlyPicker extends StatefulWidget {
  const IncomeAndExpenseOnlyPicker(
      {required this.initialValue, required this.onChanged, super.key});
  final bool initialValue;
  final Function(bool) onChanged;
  @override
  State<IncomeAndExpenseOnlyPicker> createState() =>
      _IncomeAndExpenseOnlyPickerState();
}

class _IncomeAndExpenseOnlyPickerState
    extends State<IncomeAndExpenseOnlyPicker> {
  late bool pieChartIncomeAndExpenseOnly = widget.initialValue;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: AnimatedOpacity(
                duration: Duration(milliseconds: 500),
                opacity: pieChartIncomeAndExpenseOnly ? 1 : 0.5,
                child: OutlinedButtonStacked(
                  filled: pieChartIncomeAndExpenseOnly,
                  alignStart: true,
                  alignBeside: true,
                  afterWidget: Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListItem(
                        "only-expense-income-description-1".tr(),
                      ),
                      ListItem(
                        "only-expense-income-description-2".tr(),
                      ),
                    ],
                  ),
                  text: "only-expense-income".tr(),
                  padding: EdgeInsetsDirectional.only(
                      start: 20, end: 15, top: 15, bottom: 15),
                  iconData: null,
                  onTap: () {
                    widget.onChanged(!pieChartIncomeAndExpenseOnly);
                    setState(() {
                      pieChartIncomeAndExpenseOnly =
                          !pieChartIncomeAndExpenseOnly;
                    });
                  },
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: AnimatedOpacity(
                duration: Duration(milliseconds: 500),
                opacity: !pieChartIncomeAndExpenseOnly ? 1 : 0.5,
                child: OutlinedButtonStacked(
                  filled: !pieChartIncomeAndExpenseOnly,
                  alignStart: true,
                  alignBeside: true,
                  afterWidget: Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListItem(
                        "all-outgoing-incoming-description-1".tr(),
                      ),
                      ListItem(
                        "all-outgoing-incoming-description-2".tr(),
                      ),
                    ],
                  ),
                  text: "all-outgoing-incoming".tr(),
                  padding: EdgeInsetsDirectional.only(
                      start: 20, end: 15, top: 15, bottom: 15),
                  iconData: null,
                  onTap: () {
                    widget.onChanged(!pieChartIncomeAndExpenseOnly);
                    setState(() {
                      pieChartIncomeAndExpenseOnly =
                          !pieChartIncomeAndExpenseOnly;
                    });
                  },
                ),
              ),
            )
          ],
        )
      ],
    );
  }
}

class HomePageEditRowEntryUsername extends StatefulWidget {
  const HomePageEditRowEntryUsername(
      {required this.initialValue,
      required this.onChanged,
      required this.iconData,
      required this.name,
      super.key});

  final bool initialValue;
  final Function(bool value) onChanged;
  final IconData iconData;
  final String name;

  @override
  State<HomePageEditRowEntryUsername> createState() =>
      _HomePageEditRowEntryUsernameState();
}

class _HomePageEditRowEntryUsernameState
    extends State<HomePageEditRowEntryUsername> {
  late bool value = widget.initialValue;
  @override
  Widget build(BuildContext context) {
    return HomePageEditRowEntry(
      canReorder: false,
      text: widget.name,
      iconData: widget.iconData,
      toggleSwitch: () {
        bool newValue = !this.value;
        widget.onChanged(newValue);
        setState(() {
          this.value = newValue;
        });
      },
      switchValue: this.value,
      currentReorder: false,
      onTap: () => openBottomSheet(
        context,
        PopupFramework(
          title: "homepage-banner".tr(),
          child: HomePageBannerSettings(),
        ),
        useCustomController: true,
      ),
      extraWidgetsBelow: null,
      index: 0,
    );
  }
}

class HomePageBannerSettings extends StatefulWidget {
  const HomePageBannerSettings({super.key});
  @override
  State<HomePageBannerSettings> createState() => _HomePageBannerSettingsState();
}

class _HomePageBannerSettingsState extends State<HomePageBannerSettings> {
  late String username = appStateSettings["username"] ?? "";

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SettingsContainer(
          afterWidget:
              MoreChevron(color: Theme.of(context).colorScheme.secondary),
          enableBorderRadius: true,
          icon: appStateSettings["outlinedIcons"]
              ? Icons.edit_outlined
              : Icons.edit_rounded,
          title: "username".tr(),
          onTap: () async {
            dynamic result =
                await enterNameBottomSheet(context, updatePageWhenSet: false);
            if (result is String)
              setState(() {
                username = result;
              });
            // Update the size of the bottom sheet
            Future.delayed(Duration(milliseconds: 250), () {
              bottomSheetControllerGlobalCustomAssigned?.snapToExtent(0);
            });
          },
        ),
        AnimatedExpanded(
          expand: username != "",
          child: SettingsContainerSwitch(
            enableBorderRadius: true,
            title: "greeting-message".tr(),
            icon: appStateSettings["outlinedIcons"]
                ? Icons.waving_hand_outlined
                : Icons.waving_hand_rounded,
            onSwitched: (value) {
              updateSettings("enableGreetingMessage", value,
                  updateGlobalState: false);
            },
            initialValue: appStateSettings["enableGreetingMessage"],
          ),
        ),
      ],
    );
  }
}

void switchHomeScreenSection(
    BuildContext context, String sectionSetting, bool value) {
  activeHomeLayout(context).setVisibility(sectionSetting, value);
}

bool isHomeScreenSectionEnabled(BuildContext context, String sectionSetting) =>
    activeHomeLayout(context).isVisible(sectionSetting);

String getHomePageOrderSettingsKey(BuildContext context) {
  if (enableDoubleColumn(context)) {
    return "homePageOrderFullScreen";
  } else {
    return "homePageOrder";
  }
}

fixHomePageOrder(Map<String, dynamic> defaultPreferences, settingsKey) {
  List<String> defaultPrefPageOrder = List<String>.from(
      defaultPreferences[settingsKey].map((element) => element.toString()));
  List<String> currentPageOrder = List<String>.from(
      appStateSettings[settingsKey].map((element) => element.toString()));
  int index = 0;
  for (String key in [...currentPageOrder]) {
    if (!defaultPrefPageOrder.contains(key)) {
      currentPageOrder.removeWhere((item) => item == key);
      // print("Fixed homepage ordering: " + currentPageOrder.toString());
    }
    index++;
  }
  index = 0;
  String? keyBefore;
  for (String key in defaultPrefPageOrder) {
    if (!currentPageOrder.contains(key)) {
      int indexOfItem =
          keyBefore == null ? -1 : currentPageOrder.indexOf(keyBefore);
      // print("Fixed homepage ordering finding " + keyBefore.toString());
      if (indexOfItem != -1) {
        // print("Fixed homepage ordering inserted at" +
        //     (indexOfItem + 1).toString());
        currentPageOrder.insert(indexOfItem + 1, key);
      } else {
        currentPageOrder.insert(index, key);
      }
      // print("Fixed homepage ordering: " + currentPageOrder.toString());
    }
    keyBefore = key;
    index++;
  }
  appStateSettings[settingsKey] = currentPageOrder;
}
