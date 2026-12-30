import 'package:budget/lume/play_access.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:budget/lume/monthly_forecast.dart';
import 'package:budget/lume/dashboard_chart.dart';
import 'package:budget/lume/dashboard_card_row.dart';
import 'package:budget/lume/home_layout.dart';
import 'package:budget/lume/custom_dashboard_chart.dart';
import 'package:budget/lume/installments.dart';
import 'package:budget/database/generatePreviewData.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/editHomePage.dart';
import 'package:budget/pages/transactionsListPage.dart';
import 'package:budget/main.dart' show pageNavigationFrameworkKey;
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/pages/homePage/homePageAllSpendingSummary.dart';
import 'package:budget/pages/homePage/homePageBudgets.dart';
import 'package:budget/pages/homePage/homePageCreditDebts.dart';
import 'package:budget/pages/homePage/homePageHeatmap.dart';
import 'package:budget/pages/homePage/homePageLineGraph.dart';
import 'package:budget/pages/homePage/homePageNetWorth.dart';
import 'package:budget/pages/homePage/homePageObjectives.dart';
import 'package:budget/pages/homePage/homePagePieChart.dart';
import 'package:budget/lume/scheduled_period.dart';
import 'package:budget/pages/homePage/homePageUpcomingTransactions.dart';
import 'package:budget/pages/homePage/homePageWalletList.dart';
import 'package:budget/pages/homePage/homePageWalletSwitcher.dart';
import 'package:budget/pages/homePage/homeTransactions.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/pullDownToRefreshSync.dart';
import 'package:budget/widgets/scrollbarWrap.dart';
import 'package:budget/widgets/selectedTransactionsAppBar.dart';
import 'package:budget/widgets/transactionEntry/swipeToSelectTransactions.dart';
import 'package:budget/widgets/util/keepAliveClientMixin.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => HomePageState();
}

class HomePageState extends State<HomePage> {
  final _scrollController = ScrollController();
  int selectedSlidingSelector = 1;

  void refreshState() {
    if (mounted) setState(() {});
  }

  void scrollToTop({int duration = 1200}) {
    if (!_scrollController.hasClients) return;
    final ios = getPlatform() == PlatformOS.isIOS;
    _scrollController.animateTo(
      0,
      duration:
          Duration(milliseconds: ios ? (duration * .2).round() : duration),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void initState() {
    super.initState();
    playAccess.addListener(refreshState);
  }

  @override
  void dispose() {
    playAccess.removeListener(refreshState);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _configureActivity() async {
    await openBottomSheet(
        context, TransactionsListHomePageBottomSheetSettings());
    refreshState();
  }

  Widget _activity(bool portuguese) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = (appearanceValue(appStateSettings,'lumeRadius') as num? ?? 22).toDouble();
    final filters =
        appStateSettings['homePageTransactionsListIncomeAndExpenseOnly'] == true
            ? ['all', 'expense', 'income']
            : ['all', 'outgoing', 'incoming'];
    return KeepAliveClientMixin(
      child: Padding(
        padding: DashboardCardRow.cardMargin,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        portuguese ? 'Últimos lançamentos' : 'Recent entries',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: portuguese
                          ? 'Configurar atividade'
                          : 'Activity settings',
                      onPressed: _configureActivity,
                      icon: const Icon(Icons.tune_rounded, size: 20),
                    ),
                  ],
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final (index, filter) in filters.indexed)
                      ChoiceChip(
                        label: Text(filter.tr(), textAlign: TextAlign.center),
                        selected: selectedSlidingSelector == index + 1,
                        showCheckmark: false,
                        onSelected: (_) => setState(
                          () => selectedSlidingSelector = index + 1,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: HomeTransactions(
                      selectedSlidingSelector: selectedSlidingSelector),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.center,
                  child: TextButton.icon(
                    icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                    label: Text(portuguese ? 'Ver tudo' : 'View all', textAlign: TextAlign.center),
                    onPressed: () {
                      final navigation =
                          pageNavigationFrameworkKey.currentState;
                      if (navigation != null) {
                        navigation.changePage(1);
                      } else {
                        pushRoute(context, const TransactionsListPage());
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    final doubleColumn = enableDoubleColumn(context);
    final profile = activeHomeLayout(context);
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final minimumPreview = 246 + 106 * (textScale - 1).clamp(0.0, 2.0);
    final maximumPreview = 576 + 90 * (textScale - 1).clamp(0.0, 2.0);
    final standalonePreview = 348 + 116 * (textScale - 1).clamp(0.0, 2.0);
    Widget? section(String preference, Widget child) =>
        profile.isVisible(preference) ? child : null;

    final sections = <String, Widget?>{
      'wallets': section('showWalletSwitcher', const HomePageWalletSwitcher()),
      'monthlyFlow': section(
          'showMonthlyFlow',
          HomeMonthlyFlow(
              showAccount: !profile.isVisible('showWalletSwitcher'))),
      'walletsList': section('showWalletList', HomePageWalletList()),
      'budgets': section('showPinnedBudgets', HomePageBudgets()),
      'overdueUpcoming': section(upcomingCardVisibilityKey,
          HomeScheduledPaymentCard(profile: profile, overdue: false)),
      'overduePayments': section(overdueCardVisibilityKey,
          HomeScheduledPaymentCard(profile: profile, overdue: true)),
      'paymentForecast':
          section('showPaymentForecast', const UpcomingForecastCard()),
      'monthlyForecast':
          section('showMonthlyForecast', const MonthlyForecastChart()),
      for (final chart in DashboardChartKind.values)
        chart.name: section(chart.preference, DashboardChart(kind: chart)),
      for (final chart in DashboardChartType.values)
        chart.homeKey: !chart.available
            ? null
            : section(chart.preference,
                CustomDashboardChart(type: chart, wideLayout: profile.isWide)),
      'allSpendingSummary':
          section('showAllSpendingSummary', const HomePageAllSpendingSummary()),
      'netWorth': section('showNetWorth', const HomePageNetWorth()),
      'objectives': section('showObjectives',
          HomePageObjectives(objectiveType: ObjectiveType.goal)),
      'creditDebts': section('showCreditDebt', const HomePageCreditDebts()),
      'objectiveLoans': section('showObjectiveLoans',
          HomePageObjectives(objectiveType: ObjectiveType.loan)),
      'spendingGraph': section('showSpendingGraph',
          HomePageLineGraph(selectedSlidingSelector: selectedSlidingSelector)),
      'pieChart': section('showPieChart', HomePagePieChart()),
      'heatMap': section('showHeatMap', HomePageHeatMap()),
      'transactionsList': profile.isVisible('showTransactionsList')
          ? _activity(portuguese)
          : null,
    };

    final fullWidth = <MapEntry<String, Widget>>[];
    final left = <MapEntry<String, Widget>>[];
    final right = <MapEntry<String, Widget>>[];
    var column = fullWidth;
    for (final item in profile.order) {
      if (item == 'ORDER:LEFT') {
        column = doubleColumn ? left : fullWidth;
      } else if (item == 'ORDER:RIGHT') {
        column = doubleColumn ? right : fullWidth;
      } else if (sections[item] case final child?) {
        column.add(MapEntry(item, child));
      }
    }

    bool recent(MapEntry<String, Widget> entry) =>
        entry.key == 'transactionsList';

    Widget standalone(MapEntry<String, Widget> entry) => recent(entry)
        ? SizedBox(
            key: const ValueKey('dashboard-recent-standalone'),
            height: standalonePreview,
            child: entry.value,
          )
        : entry.value;

    Widget pair(
            MapEntry<String, Widget> first, MapEntry<String, Widget> second) =>
        DashboardCardRow(
          key: ValueKey((first.key, second.key)),
          first: first.value,
          second: second.value,
          previewIndex: recent(first)
              ? 0
              : recent(second)
                  ? 1
                  : null,
          minimumPreviewHeight: minimumPreview,
          maximumPreviewHeight: maximumPreview,
        );

    final cards = <Widget>[];
    for (var i = 0; i < fullWidth.length; i++) {
      final first = fullWidth[i];
      if (doubleColumn && i + 1 < fullWidth.length) {
        final second = fullWidth[i + 1];
        const heroCards = {'wallets', 'monthlyFlow'};
        if (heroCards.contains(first.key) && heroCards.contains(second.key)) {
          cards.add(pair(first, second));
          i++;
          continue;
        }
      }
      cards.add(standalone(first));
    }
    for (var i = 0; i < left.length || i < right.length; i++) {
      cards.add(i < left.length && i < right.length
          ? pair(left[i], right[i])
          : standalone(i < left.length ? left[i] : right[i]));
    }

    final edge = doubleColumn ? 22.0 : 4.0;
    return SwipeToSelectTransactions(
      listID: '0',
      child: PullDownToRefreshSync(
        scrollController: _scrollController,
        child: Stack(
          children: [
            Scaffold(
              resizeToAvoidBottomInset: false,
              body: SafeArea(
                left: false,
                right: false,
                bottom: false,
                child: ScrollbarWrap(
                  scrollController: _scrollController,
                  child: ListView(
                    controller: _scrollController,
                    padding: EdgeInsetsDirectional.fromSTEB(edge, 16, edge, 72),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1280),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const PreviewDemoWarning(),
                              _DashboardHeader(
                                portuguese: portuguese,
                                showDesktopAction: doubleColumn &&
                                    !isWindowsDesktopMenu(context),
                              ),
                              ...cards,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SelectedTransactionsAppBar(pageID: '0'),
          ],
        ),
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.portuguese,
    required this.showDesktopAction,
  });

  final bool portuguese;
  final bool showDesktopAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final username = (appStateSettings['username'] as String? ?? '').trim();
    final showIdentity =
        isHomeScreenSectionEnabled(context, 'showUsernameWelcomeBanner') &&
            username.isNotEmpty;
    final displayName = showIdentity ? username : 'home'.tr();
    final today = DateFormat.yMMMMd(Localizations.localeOf(context).toString())
        .format(DateTime.now());
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(13, 12, 13, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final stacked = showDesktopAction
                ? constraints.maxWidth < 460 * scale
                : constraints.maxWidth < 112 + 90 * scale;
            final shortDate =
                !showDesktopAction && constraints.maxWidth < 112 + 185 * scale;
            final identity = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    shortDate
                        ? DateFormat.yMMMd(
                                Localizations.localeOf(context).toString())
                            .format(DateTime.now())
                        : today,
                    style: theme.textTheme.labelLarge
                        ?.copyWith(color: colors.onSurfaceVariant)),
                const SizedBox(height: 4),
                Semantics(
                  header: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(displayName,
                        key: const ValueKey('dashboard-heading'),
                        style: theme.textTheme.displaySmall),
                  ),
                ),
              ],
            );
            final heading = getWidthNavigationSidebar(context) > 0
                ? identity
                : Row(children: [
                    const CentaventoLogo(size: 40),
                    const SizedBox(width: 12),
                    Expanded(child: identity),
                  ]);
            final actions = Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                IconButton(
                  tooltip: 'edit-home'.tr(),
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(48),
                    foregroundColor: colors.primary,
                    backgroundColor: colors.primary.withOpacity(.09),
                    side: BorderSide(color: colors.primary.withOpacity(.22)),
                  ),
                  onPressed: () => pushRoute(context, EditHomePage()),
                  icon: const Icon(Icons.tune_rounded, size: 20),
                ),
                if (showDesktopAction)
                  FilledButton.icon(
                    icon: const CentaventoGlyph(
                      name: 'new-entry',
                      fallback: Icons.add_rounded,
                      size: 18,
                    ),
                    label: Text(portuguese ? 'Novo lançamento' : 'New entry', textAlign: TextAlign.center),
                    onPressed: () => openNavigationTransaction(context),
                  ),
              ],
            );
            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading,
                  const SizedBox(height: 6),
                  actions,
                ],
              );
            }
            return Row(children: [
              Expanded(child: heading),
              const SizedBox(width: 8),
              actions,
            ]);
          }),
        ],
      ),
    );
  }
}
