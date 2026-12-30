import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart' hide DateUtils;
import 'package:budget/pages/addBudgetPage.dart';
import 'package:budget/pages/budgetPage.dart';
import 'package:budget/pages/editBudgetPage.dart';
import 'package:budget/pages/pastBudgetsPage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/budgetContainer.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/planningOverview.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

enum _BudgetScope { all, current, other }

enum _BudgetAction { edit, history }

class BudgetsListPage extends StatefulWidget {
  const BudgetsListPage({required this.enableBackButton, super.key});

  final bool enableBackButton;

  @override
  State<BudgetsListPage> createState() => BudgetsListPageState();
}

class BudgetsListPageState extends State<BudgetsListPage> {
  final pageState = GlobalKey<PageFrameworkState>();
  _BudgetScope _scope = _BudgetScope.all;
  late final _budgets = database.watchAllBudgets(hideArchived: true);

  void refreshState() => setState(() {});

  void scrollToTop() => pageState.currentState?.scrollToTop();

  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    final grid = enableDoubleColumn(context) &&
        MediaQuery.textScalerOf(context).scale(16) <= 19;
    final gutter = grid ? 24.0 : 16.0;
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);

    return PageFramework(
      key: pageState,
      title: 'budgets'.tr(),
      expandedHeight: 60,
      enableHeader: widget.enableBackButton,
      backButton: widget.enableBackButton,
      dragDownToDismiss: widget.enableBackButton,
      horizontalPaddingConstrained: !enableDoubleColumn(context),
      slivers: [
        if (!widget.enableBackButton)
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.paddingOf(context).top + 8),
          ),
        StreamBuilder<List<Budget>>(
          stream: _budgets,
          builder: (context, snapshot) {
            final budgets = snapshot.data ?? const <Budget>[];
            final rows = budgets.map((budget) {
              final upcoming =
                  today.isBefore(DateUtils.dateOnly(budget.startDate));
              final when = upcoming
                  ? budget.startDate.add(const Duration(minutes: 1))
                  : now;
              final range = getBudgetDate(budget, when);
              final current = !upcoming &&
                  !today.isBefore(DateUtils.dateOnly(range.start)) &&
                  !today.isAfter(DateUtils.dateOnly(range.end));
              return (
                budget: budget,
                range: range,
                when: when,
                current: current,
                upcoming: upcoming
              );
            }).toList();
            final currentCount = rows.where((row) => row.current).length;
            final visible = rows
                .where((row) => switch (_scope) {
                      _BudgetScope.all => true,
                      _BudgetScope.current => row.current,
                      _BudgetScope.other => !row.current,
                    })
                .toList();
            final status = snapshot.hasError
                ? (portuguese
                    ? 'Falha ao carregar orçamentos'
                    : 'Could not load budgets')
                : snapshot.hasData
                    ? (portuguese
                        ? '$currentCount de ${rows.length} em andamento'
                        : '$currentCount of ${rows.length} in progress')
                    : (portuguese ? 'Carregando' : 'Loading');
            final scopes = [
              portuguese ? 'Todos' : 'All',
              portuguese ? 'Em andamento' : 'In progress',
              portuguese ? 'Outros períodos' : 'Other periods',
            ];

            final cards = SliverChildBuilderDelegate(
              (context, index) {
                final row = visible[index];
                return Padding(
                  padding: EdgeInsets.only(bottom: grid ? 0 : 12),
                  child: _BudgetPlanRow(
                    key: ValueKey(row.budget.budgetPk),
                    budget: row.budget,
                    range: row.range,
                    when: row.when,
                    now: now,
                    isCurrent: row.current,
                    isUpcoming: row.upcoming,
                    portuguese: portuguese,
                    showDailyPace: !grid,
                  ),
                );
              },
              childCount: visible.length,
            );

            return SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: gutter),
                    child: PlanningOverview(
                      glyph: 'budgets',
                      icon: Icons.donut_large_rounded,
                      title: portuguese ? 'Orçamentos' : 'Budgets',
                      titleFirst: true,
                      description: portuguese
                          ? 'Compare os gastos realizados e previstos com o limite de cada período.'
                          : 'Track posted and pending transactions against each period’s limit.',
                      status: snapshot.hasData && rows.isEmpty ? null : status,
                      createLabel: 'add-budget'.tr(),
                      manageLabel: portuguese ? 'Organizar' : 'Organize',
                      onCreate: () => pushRoute(
                        context,
                        AddBudgetPage(
                          routesToPopAfterDelete:
                              RoutesToPopAfterDelete.PreventDelete,
                        ),
                      ),
                      onManage: () => pushRoute(context, EditBudgetPage()),
                    ),
                  ),
                ),
                if (rows.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: gutter, vertical: 13),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 5,
                        children: [
                          for (final value in _BudgetScope.values)
                            ChoiceChip(
                              label: Text(scopes[value.index], textAlign: TextAlign.center),
                              selected: value == _scope,
                              onSelected: (selected) {
                                if (selected) setState(() => _scope = value);
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                if (snapshot.hasData && visible.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 24),
                      child: Text(
                        rows.isEmpty
                            ? (portuguese
                                ? 'Crie um orçamento para acompanhar um limite.'
                                : 'Create a budget to start tracking a limit.')
                            : (portuguese
                                ? 'Nenhum orçamento neste filtro.'
                                : 'No budgets match this filter.'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ),
                if (visible.isNotEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 50),
                    sliver: grid
                        ? SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisExtent: 253,
                              mainAxisSpacing: 14,
                              crossAxisSpacing: 14,
                            ),
                            delegate: cards,
                          )
                        : SliverList(delegate: cards),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _BudgetPlanRow extends StatelessWidget {
  const _BudgetPlanRow({
    required this.budget,
    required this.range,
    required this.when,
    required this.now,
    required this.isCurrent,
    required this.isUpcoming,
    required this.portuguese,
    required this.showDailyPace,
    super.key,
  });

  final Budget budget;
  final DateTimeRange range;
  final DateTime when;
  final DateTime now;
  final bool isCurrent;
  final bool isUpcoming;
  final bool portuguese;
  final bool showDailyPace;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final wallets = context.watch<AllWallets>();
    final limit = budgetAmountToPrimaryCurrency(wallets, budget);
    final polarity = determineBudgetPolarity(budget);
    final scopedBudget =
        budget.sharedKey != null || budget.addedTransactionsOnly == true
            ? budget.budgetPk
            : null;
    final period = isCurrent
        ? (portuguese ? 'Em andamento' : 'In progress')
        : isUpcoming
            ? (portuguese ? 'Programado' : 'Scheduled')
            : (portuguese ? 'Encerrado' : 'Ended');
    final l10n = MaterialLocalizations.of(context);
    String formatDate(DateTime date) => date.year == now.year
        ? l10n.formatShortMonthDay(date)
        : l10n.formatCompactDate(date);
    final dates = '${formatDate(range.start)} – ${formatDate(range.end)}';

    void edit() => pushRoute(
          context,
          AddBudgetPage(
            budget: budget,
            routesToPopAfterDelete: RoutesToPopAfterDelete.One,
          ),
        );

    return PlanningItem(
      title: budget.name,
      subtitle: '$period · $dates',
      leading: CentaventoIconBadge(
        size: 36,
        color: colors.primary,
        child: CentaventoGlyph(
          name: budget.income ? 'income' : 'budgets',
          fallback: Icons.donut_large_rounded,
          size: 21,
          color: colors.primary,
        ),
      ),
      onTap: () => pushRoute(
          context, BudgetPage(budgetPk: budget.budgetPk, dateForRange: when)),
      onLongPress: edit,
      trailing: PopupMenuButton<_BudgetAction>(
        tooltip: portuguese ? 'Ações do orçamento' : 'Budget actions',
        onSelected: (action) {
          switch (action) {
            case _BudgetAction.edit:
              edit();
            case _BudgetAction.history:
              pushRoute(context, PastBudgetsPage(budgetPk: budget.budgetPk));
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: _BudgetAction.edit,
            child: Text('edit'.tr()),
          ),
          if (budget.reoccurrence != BudgetReoccurence.custom)
            PopupMenuItem(
              value: _BudgetAction.history,
              child:
                  Text(portuguese ? 'Histórico de períodos' : 'Period history'),
            ),
        ],
      ),
      body: StreamBuilder<List<CategoryWithTotal>>(
        stream: database.watchTotalSpentInEachCategoryInTimeRangeFromCategories(
          allWallets: wallets,
          start: range.start,
          end: range.end,
          categoryFks: budget.categoryFks,
          categoryFksExclude: budget.categoryFksExclude,
          budgetTransactionFilters: budget.budgetTransactionFilters,
          memberTransactionFilters: budget.memberTransactionFilters,
          onlyShowTransactionsBelongingToBudgetPk: scopedBudget,
          budget: budget,
        ),
        builder: (context, snapshot) {
          final small = theme.textTheme.bodySmall;
          final muted = small?.copyWith(color: colors.onSurfaceVariant);
          final targetLabel = budget.income
              ? (portuguese ? 'Meta de receita' : 'Income target')
              : (portuguese ? 'Limite' : 'Limit');
          final spent = snapshot.data?.fold(
            0.0,
            (sum, category) => sum + category.total * polarity,
          );

          if (spent == null) {
            return Text(
              snapshot.hasError
                  ? (portuguese ? 'Totais indisponíveis' : 'Totals unavailable')
                  : (portuguese ? 'Carregando valores…' : 'Loading amounts…'),
              style: muted,
            );
          }

          final reached = limit > 0 && spent >= limit;
          final exceeded = limit > 0 && spent > limit;
          final color = budget.income && reached
              ? getColor(context, 'incomeAmount')
              : !budget.income && exceeded
                  ? getColor(context, 'expenseAmount')
                  : colors.primary;
          final showSpent = appStateSettings['showTotalSpentForBudget'] == true;
          final amount = showSpent ? spent : (limit - spent).abs();
          final amountLabel = showSpent
              ? (budget.income
                  ? (portuguese ? 'Receita realizada' : 'Posted income')
                  : (portuguese ? 'Despesa realizada' : 'Posted spending'))
              : exceeded
                  ? (portuguese ? 'Acima de' : 'Above')
                  : (portuguese ? 'Restante' : 'Remaining');
          final fraction = limit > 0 ? spent / limit : 0.0;
          final percent = fraction.isFinite
              ? NumberFormat.percentPattern(
                      Localizations.localeOf(context).toString())
                  .format(fraction)
              : '—';
          final progressLabel = budget.income
              ? (portuguese ? 'Receita da meta' : 'Income progress')
              : (portuguese ? 'Limite utilizado' : 'Limit used');
          final progressStatus = budget.income && reached
              ? (portuguese ? 'Meta alcançada' : 'Target reached')
              : !budget.income && exceeded
                  ? (portuguese ? 'Limite ultrapassado' : 'Limit exceeded')
                  : progressLabel;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(amountLabel, style: muted),
              Text(
                convertToMoney(wallets, amount),
                style: theme.textTheme.titleLarge?.copyWith(color: color),
              ),
              const SizedBox(height: 8),
              Text(
                '$targetLabel ${convertToMoney(wallets, limit)} · '
                '$percent · $progressStatus',
                style: muted,
              ),
              const SizedBox(height: 6),
              PlanningProgress(
                value: fraction,
                label: progressLabel,
                color: color,
              ),
              const SizedBox(height: 7),
              StreamBuilder<double?>(
                stream: database.watchTotalOfBudget(
                  allWallets: wallets,
                  start: range.start,
                  end: range.end,
                  categoryFks: budget.categoryFks,
                  categoryFksExclude: budget.categoryFksExclude,
                  budgetTransactionFilters: budget.budgetTransactionFilters,
                  memberTransactionFilters: budget.memberTransactionFilters,
                  onlyShowTransactionsBelongingToBudgetPk: scopedBudget,
                  budget: budget,
                  searchFilters:
                      SearchFilters(paidStatus: [PaidStatus.notPaid]),
                  paidOnly: false,
                ),
                builder: (context, pending) {
                  if (!pending.hasData || pending.data == 0) {
                    return const SizedBox.shrink();
                  }
                  final label = portuguese ? 'Pendente' : 'Pending';
                  return Text(
                    '$label ${convertToMoney(wallets, pending.data! * polarity)}',
                    style: muted,
                  );
                },
              ),
              if (showDailyPace && isCurrent)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    getAmountPerDayString(
                      context,
                      totalAmount: spent,
                      budgetAmount: limit,
                      budget: budget,
                      remainingDays: DateUtils.dateOnly(range.end)
                              .difference(
                                DateUtils.dateOnly(now),
                              )
                              .inDays +
                          1,
                    ),
                    style: muted,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
