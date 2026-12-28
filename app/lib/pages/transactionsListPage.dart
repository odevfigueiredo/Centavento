import 'dart:ui' as ui show TextDirection;

import 'package:budget/widgets/util/multiDirectionalInfiniteScroll.dart'
    show cancelParentScroll;
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/upcomingOverdueTransactionsPage.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/scrollbarWrap.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/transactionsSearchPage.dart';
import 'package:budget/widgets/selectedTransactionsAppBar.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/destinationDirectory.dart' show navigationCopy;
import 'package:budget/widgets/mobileNavigationSettings.dart'
    show mobileNavigationLabel;
import 'package:budget/widgets/navigationSidebar.dart'
    show isWindowsDesktopMenu;
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/transactionEntries.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:budget/widgets/util/showDatePicker.dart';

class TransactionsListPage extends StatefulWidget {
  const TransactionsListPage({Key? key}) : super(key: key);

  @override
  State<TransactionsListPage> createState() => TransactionsListPageState();
}

class TransactionsListPageState extends State<TransactionsListPage>
    with TickerProviderStateMixin {
  final pageId = "Transactions";
  final ScrollController _scrollController = ScrollController();
  final PageController _pageController = PageController(initialPage: 1000000);
  List<int> selectedTransactionIDs = [];
  final DateTime _anchorMonth =
      DateTime(DateTime.now().year, DateTime.now().month);
  int _monthOffset = 0;
  SearchFilters searchFilters = SearchFilters();

  void refreshState() {
    setState(() {});
  }

  void scrollToTop({int duration = 1200}) {
    if (!_scrollController.hasClients) return;
    if (_scrollController.offset <= 0) {
      pushRoute(context, TransactionsSearchPage());
    } else {
      _scrollController.animateTo(0,
          duration: Duration(
              milliseconds: (getPlatform() == PlatformOS.isIOS
                      ? duration * 0.2
                      : duration)
                  .round()),
          curve: getPlatform() == PlatformOS.isIOS
              ? Curves.easeInOut
              : Curves.elasticOut);
    }
  }

  @override
  void initState() {
    super.initState();
    searchFilters.loadFilterString(
      appStateSettings["transactionsListPageSetFiltersString"],
      skipDateTimeRange: true,
      skipSearchQuery: true,
    );
  }

  @override
  void dispose() {
    // PageFramework disposes the scroll controller it uses.
    _pageController.dispose();
    super.dispose();
  }

  Future<void> selectFilters(BuildContext context) async {
    await openBottomSheet(
      context,
      PopupFramework(
        title: "filters".tr(),
        hasPadding: false,
        child: TransactionFiltersSelection(
          setSearchFilters: setSearchFilters,
          searchFilters: searchFilters,
          clearSearchFilters: clearSearchFilters,
        ),
      ),
    );
    Future.delayed(Duration(milliseconds: 250), () {
      if (!mounted) return;
      updateSettings(
        "transactionsListPageSetFiltersString",
        searchFilters.getFilterString(),
        updateGlobalState: false,
      );
      setState(() {});
    });
  }

  void setSearchFilters(SearchFilters searchFilters) {
    this.searchFilters = searchFilters;
  }

  void clearSearchFilters() {
    searchFilters.clearSearchFilters();
    updateSettings("transactionsListPageSetFiltersString", null,
        updateGlobalState: false);
    setState(() {});
  }

  DateTime _monthAt(int offset) =>
      DateTime(_anchorMonth.year, _anchorMonth.month + offset);

  void _goToMonth(int offset) {
    if (!_pageController.hasClients || _monthOffset == offset) return;
    final page = _pageController.initialPage + offset;
    if ((_monthOffset - offset).abs() > 1 ||
        MediaQuery.disableAnimationsOf(context) ||
        appStateSettings["appAnimations"] == AppAnimations.disabled.index) {
      _pageController.jumpToPage(page);
    } else {
      _pageController.animateToPage(
        page,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _pickMonth() async {
    final date = await showCustomDatePicker(context, _monthAt(_monthOffset));
    if (date == null || !mounted) return;
    _goToMonth(
        (date.year - _anchorMonth.year) * 12 + date.month - _anchorMonth.month);
  }

  void _openSpendingSummarySettings(BuildContext context) {
    openBottomSheet(
      context,
      PopupFramework(
        hasPadding: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
              child: TextFont(
                text: 'enabled-in-settings-at-any-time'.tr(),
                fontSize: 14,
                maxLines: 5,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 5),
            const ShowTransactionsMonthlySpendingSummarySettingToggle(),
          ],
        ),
      ),
    );
  }

  Widget _buildMonth(BuildContext context, int index) {
    final startDate = _monthAt(index - _pageController.initialPage);
    final animate =
        appStateSettings['appAnimations'] == AppAnimations.all.index;
    final showSummary =
        appStateSettings['showTransactionsMonthlySpendingSummary'] == true;
    return ScrollbarWrap(
      child: CustomScrollView(
        slivers: [
          TransactionEntries(
            startDate,
            DateTime(startDate.year, startDate.month + 1, 0),
            searchFilters: searchFilters,
            renderType: animate
                ? TransactionEntriesRenderType.implicitlyAnimatedSlivers
                : TransactionEntriesRenderType.sliversNotSticky,
            listID: pageId,
            noResultsMessage: '${'no-transactions-for'.tr()} '
                '${getMonth(startDate, includeYear: startDate.year != DateTime.now().year)}.',
            showTotalCashFlow: true,
            ledgerPresentation: true,
            pinLedgerDays: true,
            enableSpendingSummary: true,
            showSpendingSummary: showSummary,
            onLongPressSpendingSummary: () =>
                _openSpendingSummarySettings(context),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actions = <Widget>[
      IconButton(
        tooltip: "filters".tr(),
        onPressed: () {
          selectFilters(context);
        },
        padding: EdgeInsetsDirectional.all(15 - 8),
        icon: SelectedIconForIconButton(
          iconData: appStateSettings["outlinedIcons"]
              ? Icons.tune_outlined
              : Icons.tune_rounded,
          isSelected: searchFilters.isClear() == false,
        ),
      ),
      IconButton(
        padding: EdgeInsetsDirectional.all(15),
        tooltip: "search-transactions".tr(),
        onPressed: () {
          pushRoute(context, TransactionsSearchPage());
        },
        icon: Icon(
          appStateSettings["outlinedIcons"]
              ? Icons.search_outlined
              : Icons.search_rounded,
        ),
      ),
    ];
    return PageFramework(
      enableHeader: false,
      expandedHeight: kToolbarHeight,
      listID: pageId,
      scrollController: _scrollController,
      selectedTransactionsAppBar: SelectedTransactionsAppBar(pageID: pageId),
      scrollbar: false,
      customScrollViewBuilder: (_, scrollPhysics, __) {
        return Column(
          children: [
            Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: getHorizontalPaddingConstrained(context),
              ),
              child: AppBar(
                title: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    isWindowsDesktopMenu(context)
                        ? navigationCopy(context, 'Lançamentos', 'Transactions')
                        : mobileNavigationLabel(context, 'transactions'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                backgroundColor: theme.scaffoldBackgroundColor,
                surfaceTintColor: Colors.transparent,
                scrolledUnderElevation: 0,
                actions: actions,
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: ValueListenableBuilder(
                  valueListenable: cancelParentScroll,
                  builder: (context, cancelScroll, _) => NestedScrollView(
                    controller: _scrollController,
                    physics: cancelScroll
                        ? const NeverScrollableScrollPhysics()
                        : scrollPhysics,
                    headerSliverBuilder: (contextHeader, innerBoxIsScrolled) =>
                        [
                      SliverToBoxAdapter(
                        child: _LedgerPeriodControl(
                          month: _monthAt(_monthOffset),
                          onPrevious: () => _goToMonth(_monthOffset - 1),
                          onNext: () => _goToMonth(_monthOffset + 1),
                          onChoose: _pickMonth,
                          onCurrent:
                              _monthOffset == 0 ? null : () => _goToMonth(0),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: AppliedFilterChips(
                          searchFilters: searchFilters,
                          openFiltersSelection: () => selectFilters(context),
                          clearSearchFilters: clearSearchFilters,
                          padding: const EdgeInsetsDirectional.only(bottom: 4),
                        ),
                      ),
                    ],
                    body: PageView.builder(
                      controller: _pageController,
                      onPageChanged: (index) {
                        setState(() =>
                            _monthOffset = index - _pageController.initialPage);
                      },
                      itemBuilder: _buildMonth,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LedgerPeriodControl extends StatelessWidget {
  const _LedgerPeriodControl({
    required this.month,
    required this.onPrevious,
    required this.onNext,
    required this.onChoose,
    this.onCurrent,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onChoose;
  final VoidCallback? onCurrent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labels = MaterialLocalizations.of(context);
    final compact = MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final fullMonth = labels.formatMonthYear(month).capitalizeFirst;
    final monthLabel = compact
        ? DateFormat.yMMM(Localizations.localeOf(context).toString())
            .format(month)
            .capitalizeFirst
        : fullMonth;
    final rtl = Directionality.of(context) == ui.TextDirection.rtl;

    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: getHorizontalPaddingConstrained(context) + 16,
        vertical: 0,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: labels.previousMonthTooltip,
              onPressed: onPrevious,
              icon: Icon(rtl ? Icons.chevron_right : Icons.chevron_left),
            ),
            Expanded(
              child: Tooltip(
                message: labels.datePickerHelpText,
                child: TextButton(
                  onPressed: onChoose,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding:
                        const EdgeInsetsDirectional.symmetric(horizontal: 4),
                    foregroundColor: scheme.onSurface,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!compact) ...[
                        Icon(Icons.calendar_month_outlined,
                            size: 18, color: scheme.primary),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          monthLabel,
                          semanticsLabel: fullMonth,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onCurrent != null)
              IconButton(
                tooltip: labels.currentDateLabel,
                onPressed: onCurrent,
                icon: const Icon(Icons.today_outlined, size: 19),
              ),
            IconButton(
              tooltip: labels.nextMonthTooltip,
              onPressed: onNext,
              icon: Icon(rtl ? Icons.chevron_left : Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}

class TransactionsSettings extends StatelessWidget {
  const TransactionsSettings({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AutoPayTransactionsSetting(),
        MarkAsPaidOnDaySetting(),
        NetSpendingDayTotalSetting(),
        ShowTransactionsMonthlySpendingSummarySettingToggle(),
        ShowTransactionsBalanceTransferTabSettingToggle(),
      ],
    );
  }
}

class AutoPayTransactionsSetting extends StatelessWidget {
  const AutoPayTransactionsSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainer(
      title: "auto-mark-transactions".tr(),
      description: "auto-mark-transactions-description".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.check_circle_outlined
          : Icons.check_circle_rounded,
      onTap: () {
        openBottomSheet(
          context,
          PopupFramework(
            hasPadding: false,
            child: UpcomingOverdueSettings(),
          ),
        );
      },
    );
  }
}

class ShowTransactionsMonthlySpendingSummarySettingToggle
    extends StatelessWidget {
  const ShowTransactionsMonthlySpendingSummarySettingToggle({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainerSwitch(
      title: "monthly-spending-summary".tr(),
      description: "monthly-spending-summary-description".tr(),
      onSwitched: (value) {
        updateSettings("showTransactionsMonthlySpendingSummary", value,
            updateGlobalState: false, pagesNeedingRefresh: [1]);
      },
      initialValue: appStateSettings["showTransactionsMonthlySpendingSummary"],
      icon: appStateSettings["outlinedIcons"]
          ? Icons.balance_outlined
          : Icons.balance_rounded,
    );
  }
}

class ShowTransactionsBalanceTransferTabSettingToggle extends StatelessWidget {
  const ShowTransactionsBalanceTransferTabSettingToggle({super.key});

  @override
  Widget build(BuildContext context) {
    if (Provider.of<AllWallets>(context).indexedByPk.keys.length <= 1)
      return SizedBox.shrink();
    return SettingsContainerSwitch(
      title: "show-balance-transfer-tab".tr(),
      description: "show-balance-transfer-tab-description".tr(),
      onSwitched: (value) {
        updateSettings("showTransactionsBalanceTransferTab", value,
            updateGlobalState: false);
      },
      initialValue: appStateSettings["showTransactionsBalanceTransferTab"],
      icon: appStateSettings["outlinedIcons"]
          ? Icons.compare_arrows_outlined
          : Icons.compare_arrows_rounded,
    );
  }
}

class NetSpendingDayTotalSetting extends StatelessWidget {
  const NetSpendingDayTotalSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainerDropdown(
      title: "date-banner-total".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.playlist_add_outlined
          : Icons.playlist_add_rounded,
      initial: appStateSettings["netSpendingDayTotal"].toString(),
      items: ["false", "true"],
      onChanged: (value) async {
        updateSettings("netSpendingDayTotal", value == "true" ? true : false,
            updateGlobalState: true, pagesNeedingRefresh: [1]);
      },
      getLabel: (item) {
        if (item == "false") return "day-total".tr().capitalizeFirst;
        if (item == "true") return "net-total".tr().capitalizeFirst;
      },
    );
  }
}
