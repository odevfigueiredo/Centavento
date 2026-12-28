import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart' hide DateUtils;
import 'package:budget/pages/addObjectivePage.dart';
import 'package:budget/pages/editObjectivesPage.dart';
import 'package:budget/pages/objectivePage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/budgetContainer.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:budget/widgets/editRowEntry.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/widgets/planningOverview.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/openContainerNavigation.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart'
    hide SliverReorderableList, ReorderableDelayedDragStartListener;
import 'package:provider/provider.dart';
import 'addButton.dart';

// This defines what a difference only loan can be
bool getIsDifferenceOnlyLoan(Objective objective) {
  return objective.amount == -1 &&
      objective.type == ObjectiveType.loan &&
      appStateSettings["longTermLoansDifferenceFeature"] == true;
}

// negative to collect / you are owed
// positive to pay back / you owe
double getDifferenceOfLoan(
    Objective objective, double totalAmount, double objectiveAmount) {
  return objective.income
      ? totalAmount - objectiveAmount
      : objectiveAmount - totalAmount;
}

class ObjectivesListPage extends StatefulWidget {
  const ObjectivesListPage({required this.backButton, Key? key})
      : super(key: key);
  final bool backButton;

  @override
  State<ObjectivesListPage> createState() => ObjectivesListPageState();
}

class ObjectivesListPageState extends State<ObjectivesListPage> {
  final pageState = GlobalKey<PageFrameworkState>();

  void scrollToTop() => pageState.currentState?.scrollToTop();

  @override
  Widget build(BuildContext context) {
    return PageFramework(
      key: pageState,
      dragDownToDismiss: true,
      title: 'goals'.tr(),
      expandedHeight: 60,
      enableHeader: widget.backButton,
      backButton: widget.backButton,
      horizontalPaddingConstrained: !enableDoubleColumn(context),
      slivers: const [
        ObjectiveList(
          showExamplesIfEmpty: true,
          objectiveType: ObjectiveType.goal,
          showAddButton: false,
          showPlanningOverview: true,
        ),
        SliverToBoxAdapter(child: SizedBox(height: 50)),
      ],
    );
  }
}

class ObjectiveList extends StatelessWidget {
  const ObjectiveList({
    required this.showExamplesIfEmpty,
    required this.objectiveType,
    this.showAddButton = true,
    this.showPlanningOverview = false,
    this.searchFor,
    this.isIncome,
    super.key,
  });

  final bool showExamplesIfEmpty;
  final ObjectiveType objectiveType;
  final bool showAddButton;
  final bool showPlanningOverview;
  final String? searchFor;
  final bool? isIncome;

  AddObjectivePage _newObjective() => AddObjectivePage(
        routesToPopAfterDelete: RoutesToPopAfterDelete.PreventDelete,
        objectiveType: objectiveType,
        selectedIncome: isIncome,
      );

  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    final ios = getPlatform() == PlatformOS.isIOS;
    final grid = enableDoubleColumn(context) &&
        MediaQuery.textScalerOf(context).scale(16) <= 19;
    final gutter =
        showPlanningOverview ? (grid ? 24.0 : 16.0) : (ios ? 0.0 : 13.0);

    return StreamBuilder<List<Objective>>(
      stream: database.watchAllObjectives(
        objectiveType: objectiveType,
        searchFor: searchFor,
        isIncome: isIncome,
        hideArchived: true,
        showDifferenceLoans: false,
      ),
      builder: (context, snapshot) {
        final count = snapshot.data?.length ?? 0;
        final showExamples =
            showExamplesIfEmpty && snapshot.hasData && count == 0;
        final objectives = showExamples
            ? _exampleObjectives()
            : (snapshot.data ?? const <Objective>[]);
        final prependAdd = showAddButton && showExamples;
        final childCount = objectives.length + (showAddButton ? 1 : 0);
        final cards = SliverChildBuilderDelegate((context, index) {
          if (showAddButton &&
              (prependAdd ? index == 0 : index == objectives.length)) {
            return Padding(
              padding: EdgeInsetsDirectional.only(bottom: grid ? 0 : 16),
              child: AddButton(
                onTap: () {},
                openPage: _newObjective(),
                height: grid ? null : 150,
              ),
            );
          }

          final cardIndex = index - (prependAdd ? 1 : 0);
          final objective = objectives[cardIndex];
          return Padding(
            padding: EdgeInsetsDirectional.only(bottom: grid || ios ? 0 : 13),
            child: showPlanningOverview
                ? _GoalPlanRow(
                    key: ValueKey(objective.objectivePk),
                    objective: objective,
                    portuguese: portuguese,
                    showDailyPace: !grid,
                    exampleTotal:
                        showExamples ? (cardIndex == 0 ? 450.0 : 1200.0) : null,
                  )
                : ObjectiveContainer(
                    objective: objective,
                    index: index,
                    demoObjective: showExamples,
                    isGridView: grid,
                  ),
          );
        }, childCount: childCount);

        return SliverMainAxisGroup(
          slivers: [
            if (showPlanningOverview)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: gutter),
                  child: PlanningOverview(
                    glyph: 'budgets',
                    icon: Icons.flag_outlined,
                    title: portuguese ? 'Metas financeiras' : 'Financial goals',
                    description: portuguese
                        ? 'Acompanhe o valor registrado e o prazo de cada meta de economia ou gastos.'
                        : 'Track recorded amounts and deadlines for saving and spending goals.',
                    status: snapshot.hasError
                        ? (portuguese
                            ? 'Falha ao carregar metas'
                            : 'Could not load goals')
                        : (snapshot.hasData
                            ? _goalCount(count, portuguese)
                            : null),
                    createLabel: 'add-goal'.tr(),
                    manageLabel: 'manage'.tr(),
                    onCreate: () => pushRoute(context, _newObjective()),
                    onManage: () => pushRoute(
                      context,
                      EditObjectivesPage(objectiveType: objectiveType),
                    ),
                  ),
                ),
              ),
            if (showExamples)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 8),
                  child: Text(
                    'example-goals'.tr(),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.symmetric(
                  vertical: showPlanningOverview ? 12 : (ios ? 3 : 7),
                  horizontal: gutter),
              sliver: grid
                  ? SliverGrid(
                      gridDelegate: showPlanningOverview
                          ? const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisExtent: 214,
                              mainAxisSpacing: 13,
                              crossAxisSpacing: 13,
                            )
                          : SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 500,
                              mainAxisExtent: 160,
                              mainAxisSpacing: ios ? 0 : 13,
                              crossAxisSpacing: ios ? 0 : 13,
                            ),
                      delegate: cards,
                    )
                  : SliverList(delegate: cards),
            ),
          ],
        );
      },
    );
  }

  String _goalCount(int count, bool portuguese) {
    if (count == 0)
      return portuguese ? 'Sem metas visíveis' : 'No visible goals';
    final noun = portuguese
        ? (count == 1 ? 'meta' : 'metas')
        : (count == 1 ? 'goal' : 'goals');
    return '$count $noun';
  }

  List<Objective> _exampleObjectives() => [
        Objective(
          objectivePk: '-3',
          name: 'example-goals-1'.tr(),
          amount: 1500,
          order: 0,
          dateCreated: DateTime.now().subtract(const Duration(days: 40)),
          income: false,
          pinned: false,
          iconName: 'centavento-travel.png',
          colour: toHexString(Colors.greenAccent),
          walletFk: '0',
          archived: false,
          type: ObjectiveType.goal,
        ),
        Objective(
          objectivePk: '-2',
          name: 'example-goals-2'.tr(),
          amount: 2000,
          order: 0,
          dateCreated: DateTime.now().subtract(const Duration(days: 10)),
          income: false,
          pinned: false,
          iconName: 'centavento-transport.png',
          colour: toHexString(Colors.orangeAccent),
          walletFk: '0',
          archived: false,
          type: ObjectiveType.goal,
        ),
      ];
}

class _GoalPlanRow extends StatelessWidget {
  const _GoalPlanRow({
    required this.objective,
    required this.portuguese,
    required this.showDailyPace,
    this.exampleTotal,
    super.key,
  });

  final Objective objective;
  final bool portuguese;
  final bool showDailyPace;
  final double? exampleTotal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final wallets = context.watch<AllWallets>();
    final demo = exampleTotal != null;
    final end = objective.endDate;
    final now = DateTime.now();

    final l10n = MaterialLocalizations.of(context);
    String date(DateTime value) => value.year == now.year
        ? l10n.formatShortMonthDay(value)
        : l10n.formatCompactDate(value);

    Widget item(double target, double amount, double fraction) {
      final reached = target > 0 && amount >= target;
      final overdue = !reached &&
          end != null &&
          DateUtils.dateOnly(end).isBefore(DateUtils.dateOnly(now));
      final color = overdue
          ? getColor(context, 'expenseAmount')
          : reached && objective.income
              ? getColor(context, 'incomeAmount')
              : colors.primary;
      final status = reached
          ? (portuguese ? 'Valor atingido' : 'Target reached')
          : overdue
              ? (portuguese ? 'Prazo vencido' : 'Overdue')
              : end != null
                  ? (portuguese ? 'Até ${date(end)}' : 'Due ${date(end)}')
                  : (portuguese ? 'Sem prazo' : 'No deadline');
      final kind = objective.income
          ? (portuguese ? 'Economia' : 'Saving')
          : (portuguese ? 'Gastos' : 'Spending');
      final showTotal = appStateSettings['showTotalSpentForObjective'] != false;
      final metricLabel = showTotal
          ? (objective.income
              ? (portuguese ? 'Valor acumulado' : 'Amount saved')
              : (portuguese ? 'Valor registrado' : 'Amount recorded'))
          : (amount > target
              ? (portuguese ? 'Acima da meta' : 'Above target')
              : (portuguese ? 'Restante' : 'Remaining'));
      final percent = fraction.isFinite
          ? NumberFormat.percentPattern(
                  Localizations.localeOf(context).toString())
              .format(fraction)
          : '—';
      final targetLabel = portuguese ? 'Objetivo' : 'Target';
      final muted =
          theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);

      void edit() => pushRoute(
            context,
            AddObjectivePage(
              objective: objective,
              routesToPopAfterDelete: RoutesToPopAfterDelete.One,
            ),
          );

      return PlanningItem(
        title: objective.name,
        subtitle: '$kind · $status',
        leading: CategoryIcon(
          category: TransactionCategory(
            categoryPk: '-1',
            name: objective.name,
            dateCreated: objective.dateCreated,
            dateTimeModified: null,
            order: 0,
            income: objective.income,
            iconName: objective.iconName,
            colour: objective.colour,
            emojiIconName: objective.emojiIconName,
          ),
          size: 21,
          sizePadding: 15,
          canEditByLongPress: false,
          margin: EdgeInsetsDirectional.zero,
        ),
        onTap: demo
            ? null
            : () => pushRoute(
                  context,
                  ObjectivePage(objectivePk: objective.objectivePk),
                ),
        onLongPress: demo ? null : edit,
        trailing: demo
            ? null
            : IconButton(
                tooltip: portuguese ? 'Editar meta' : 'Edit goal',
                onPressed: edit,
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(metricLabel, style: muted),
            Text(
              convertToMoney(
                  wallets, showTotal ? amount : (target - amount).abs()),
              style: theme.textTheme.titleLarge?.copyWith(color: color),
            ),
            const SizedBox(height: 8),
            Text(
              '$targetLabel ${convertToMoney(wallets, target)} · $percent',
              style: muted,
            ),
            const SizedBox(height: 6),
            PlanningProgress(
              value: fraction,
              label: portuguese ? 'Progresso da meta' : 'Goal progress',
              color: color,
            ),
            if (showDailyPace && !reached && !overdue && end != null) ...[
              const SizedBox(height: 7),
              Text(
                getObjectiveStatus(
                  context,
                  objective,
                  amount,
                  fraction,
                  target,
                  addSpendingSavingIndication: true,
                ),
                style: muted,
              ),
            ],
          ],
        ),
      );
    }

    if (exampleTotal case final amount?) {
      final sampleTarget = objective.amount;
      return item(sampleTarget, amount, amount / sampleTarget);
    }
    return WatchTotalAndAmountOfObjective(objective: objective, builder: item);
  }
}

class ObjectiveListDifferenceLoan extends StatelessWidget {
  const ObjectiveListDifferenceLoan({
    this.searchFor,
    super.key,
  });
  final String? searchFor;
  @override
  Widget build(BuildContext context) {
    if (appStateSettings["longTermLoansDifferenceFeature"] == false)
      return SliverToBoxAdapter(
        child: SizedBox.shrink(),
      );
    return StreamBuilder<List<Objective>>(
      stream: database.watchAllObjectives(
        objectiveType: ObjectiveType.loan,
        searchFor: searchFor,
        isIncome: null,
        hideArchived: true,
        showDifferenceLoans: true,
      ),
      builder: (context, snapshot) {
        List<Objective> objectivesList = snapshot.data ?? [];
        if (objectivesList.length <= 0)
          return SliverToBoxAdapter(
            child: SizedBox.shrink(),
          );
        return SliverPadding(
          padding: EdgeInsetsDirectional.symmetric(
            vertical: getPlatform() == PlatformOS.isIOS ? 3 : 7,
            horizontal: getPlatform() == PlatformOS.isIOS ? 0 : 13,
          ),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (BuildContext context, int index) {
                Objective objective = objectivesList[index];
                return Padding(
                  padding: EdgeInsetsDirectional.only(
                    bottom: getPlatform() == PlatformOS.isIOS
                        ? 0
                        : index == objectivesList.length - 1
                            ? 0
                            : 10,
                  ),
                  child: ObjectiveContainerDifferenceLoan(
                    index: index,
                    objective: objective,
                  ),
                );
              },
              childCount: objectivesList.length,
            ),
          ),
        );
      },
    );
  }
}

class ObjectiveContainer extends StatelessWidget {
  const ObjectiveContainer({
    required this.objective,
    required this.index,
    this.forcedTotalAmount,
    this.forcedNumberTransactions,
    this.forceAndroidBubbleDesign = false, //forced on the homepage
    this.demoObjective = false,
    this.dashboardSurface = false,
    this.isGridView,
    super.key,
  });
  final Objective objective;
  final int index;
  final double? forcedTotalAmount;
  final int? forcedNumberTransactions;
  final bool forceAndroidBubbleDesign;
  final bool demoObjective;
  final bool dashboardSurface;
  final bool? isGridView;

  @override
  Widget build(BuildContext context) {
    final flat = getPlatform() == PlatformOS.isIOS && !forceAndroidBubbleDesign;
    final borderRadius = flat || dashboardSurface ? 0.0 : 20.0;
    final containerColor = dashboardSurface
        ? Colors.transparent
        : flat
            ? Theme.of(context).scaffoldBackgroundColor
            : getColor(context, 'lightDarkAccentHeavyLight');
    EdgeInsetsDirectional containerPadding = EdgeInsetsDirectional.only(
      start:
          getPlatform() == PlatformOS.isIOS && forceAndroidBubbleDesign == false
              ? 23
              : 30,
      end:
          getPlatform() == PlatformOS.isIOS && forceAndroidBubbleDesign == false
              ? 23
              : 20,
    );
    Widget child = WatchTotalAndAmountOfObjective(
      objective: objective,
      builder: (objectiveAmount, totalAmount, percentageTowardsGoal) {
        if (forcedTotalAmount != null) {
          totalAmount = forcedTotalAmount ?? totalAmount;
          percentageTowardsGoal = (forcedTotalAmount ?? 0) / objectiveAmount;
        }

        return Container(
          decoration: BoxDecoration(
            boxShadow: flat || dashboardSurface
                ? const []
                : boxShadowCheck(boxShadowGeneral(context)),
          ),
          child: OpenContainerNavigation(
            openPage: ObjectivePage(objectivePk: objective.objectivePk),
            borderRadius: borderRadius,
            closedColor: containerColor,
            button: (openContainer()) {
              return Tappable(
                onLongPress: () {
                  pushRoute(
                    context,
                    AddObjectivePage(
                      routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                      objective: objective,
                    ),
                  );
                },
                color: containerColor,
                onTap: () {
                  openContainer();
                },
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    top: 18,
                    bottom: 23,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Padding(
                        padding: containerPadding,
                        child: Column(children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    TextFont(
                                      text: objective.name,
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Padding(
                                            padding: const EdgeInsetsDirectional
                                                .only(end: 3),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsetsDirectional
                                                      .only(bottom: 3),
                                              child:
                                                  Builder(builder: (context) {
                                                String content =
                                                    getWordedDateShortMore(
                                                  objective.dateCreated,
                                                  includeYear: objective
                                                          .dateCreated.year !=
                                                      DateTime.now().year,
                                                );
                                                if (objective.endDate != null) {
                                                  content = getObjectiveStatus(
                                                    context,
                                                    objective,
                                                    totalAmount,
                                                    percentageTowardsGoal,
                                                    objectiveAmount,
                                                  );
                                                }
                                                return TextFont(
                                                  text: content,
                                                  fontSize: 15,
                                                  textColor:
                                                      getColor(context, "black")
                                                          .withOpacity(0.65),
                                                  maxLines: 1,
                                                );
                                              }),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 5),
                              CategoryIcon(
                                categoryPk: "-1",
                                category: TransactionCategory(
                                  categoryPk: "-1",
                                  name: "",
                                  dateCreated: DateTime.now(),
                                  dateTimeModified: null,
                                  order: 0,
                                  income: false,
                                  iconName: objective.iconName,
                                  colour: objective.colour,
                                  emojiIconName: objective.emojiIconName,
                                ),
                                size: 30,
                                sizePadding: 20,
                                borderRadius: 100,
                                canEditByLongPress: false,
                                margin: EdgeInsetsDirectional.zero,
                              ),
                            ],
                          ),
                          SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Flexible(
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    if (constraints.maxWidth <= 73) {
                                      return SizedBox.shrink();
                                    }
                                    return StreamBuilder<int?>(
                                      stream: database
                                          .getTotalCountOfTransactionsInObjective(
                                              objective.objectivePk)
                                          .$1,
                                      builder: (context, snapshot) {
                                        int numberTransactions =
                                            forcedNumberTransactions ??
                                                snapshot.data ??
                                                0;
                                        return Padding(
                                          padding:
                                              const EdgeInsetsDirectional.only(
                                                  bottom: 2),
                                          child: TextFont(
                                            textAlign: TextAlign.start,
                                            text: (objective.type ==
                                                    ObjectiveType.loan
                                                ? (objective.income
                                                    ? "lent".tr()
                                                    : "borrowed".tr())
                                                : (numberTransactions
                                                        .toString() +
                                                    " " +
                                                    (numberTransactions == 1
                                                        ? "transaction"
                                                            .tr()
                                                            .toLowerCase()
                                                        : "transactions"
                                                            .tr()
                                                            .toLowerCase()))),
                                            fontSize: 15,
                                            textColor:
                                                getColor(context, "black")
                                                    .withOpacity(0.65),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                              ),
                              Flexible(
                                flex: 2,
                                child: Builder(builder: (context) {
                                  String amountSpentLabel =
                                      getObjectiveAmountSpentLabel(
                                    context: context,
                                    showTotalSpent: appStateSettings[
                                        "showTotalSpentForObjective"],
                                    objectiveAmount: objectiveAmount,
                                    totalAmount: totalAmount,
                                    objective: objective,
                                  );
                                  return Wrap(
                                    crossAxisAlignment: WrapCrossAlignment.end,
                                    children: [
                                      TextFont(
                                        fontWeight: FontWeight.bold,
                                        text: amountSpentLabel,
                                        fontSize: 24,
                                        textColor: objective.type ==
                                                ObjectiveType.loan
                                            ? totalAmount >= objectiveAmount
                                                ? getColor(context, "black")
                                                : objective.income
                                                    ? getColor(context,
                                                        "unPaidUpcoming")
                                                    : getColor(context,
                                                        "unPaidOverdue")
                                            : totalAmount >= objectiveAmount
                                                ? getColor(
                                                    context, "incomeAmount")
                                                : getColor(context, "black"),
                                      ),
                                      Padding(
                                        padding:
                                            const EdgeInsetsDirectional.only(
                                                bottom: 2),
                                        child: TextFont(
                                          text: objectiveRemainingAmountText(
                                            objectiveAmount: objectiveAmount,
                                            totalAmount: totalAmount,
                                            context: context,
                                          ),
                                          fontSize: 15,
                                          textColor: getColor(context, "black")
                                              .withOpacity(0.3),
                                        ),
                                      ),
                                    ],
                                  );
                                }),
                              ),
                            ],
                          ),
                          SizedBox(height: 8),
                        ]),
                      ),
                      Padding(
                        padding: objective.endDate == null
                            ? containerPadding
                            : const EdgeInsetsDirectional.symmetric(
                                horizontal: 15),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (objective.endDate != null)
                              Padding(
                                padding:
                                    const EdgeInsetsDirectional.only(end: 7),
                                child: TextFont(
                                  textAlign: TextAlign.center,
                                  text: getWordedDateShort(
                                    objective.dateCreated,
                                    includeYear: objective.dateCreated.year !=
                                        DateTime.now().year,
                                  ),
                                  fontSize: 12,
                                  textColor: getColor(context, "black")
                                      .withOpacity(0.3),
                                ),
                              ),
                            Expanded(
                              child: BudgetProgress(
                                color: HexColor(
                                  objective.colour,
                                  defaultColor:
                                      Theme.of(context).colorScheme.primary,
                                ),
                                ghostPercent: 0,
                                percent: percentageTowardsGoal * 100,
                                todayPercent: -1,
                                showToday: false,
                                yourPercent: 0,
                                padding: EdgeInsetsDirectional.zero,
                                enableShake: false,
                                backgroundColor: (getPlatform() ==
                                                PlatformOS.isIOS &&
                                            forceAndroidBubbleDesign ==
                                                false) ||
                                        appStateSettings["materialYou"] == false
                                    ? null
                                    : Theme.of(context)
                                        .colorScheme
                                        .secondaryContainer,
                              ),
                            ),
                            if (objective.endDate != null)
                              Padding(
                                padding:
                                    const EdgeInsetsDirectional.only(start: 7),
                                child: TextFont(
                                  textAlign: TextAlign.center,
                                  text: getWordedDateShort(
                                    objective.endDate!,
                                    includeYear: objective.endDate?.year !=
                                        DateTime.now().year,
                                  ),
                                  fontSize: 12,
                                  textColor: getColor(context, "black")
                                      .withOpacity(0.3),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
    if (demoObjective) {
      return IgnorePointer(
        child: Opacity(
          opacity: 0.25,
          child: ClipRRect(
            borderRadius: BorderRadiusDirectional.circular(borderRadius),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                Colors.grey,
                BlendMode.saturation,
              ),
              child: child,
            ),
          ),
        ),
      );
    } else {
      return AddTopAndBottomBorderIfIOS(
        enabled: getPlatform() == PlatformOS.isIOS,
        child: child,
      );
    }
  }
}

class ObjectiveContainerDifferenceLoan extends StatelessWidget {
  const ObjectiveContainerDifferenceLoan({
    required this.objective,
    required this.index,
    this.forceAndroidBubbleDesign = false, //forced on the homepage
    this.rowEntry = false,
    super.key,
  });
  final Objective objective;
  final int index;
  final bool forceAndroidBubbleDesign;
  final bool rowEntry;

  @override
  Widget build(BuildContext context) {
    double borderRadius = rowEntry ||
            (getPlatform() == PlatformOS.isIOS &&
                forceAndroidBubbleDesign == false)
        ? 0
        : 20;
    Color containerColor =
        getPlatform() == PlatformOS.isIOS && forceAndroidBubbleDesign == false
            ? Theme.of(context).scaffoldBackgroundColor
            : getColor(context, "lightDarkAccentHeavyLight");
    Widget child = WatchTotalAndAmountOfObjective(
      objective: objective,
      builder: (objectiveAmount, totalAmount, percentageTowardsGoal) {
        String amountSpentLabel = getObjectiveAmountSpentLabel(
          objective: objective,
          context: context,
          showTotalSpent: appStateSettings["showTotalSpentForObjective"],
          objectiveAmount: objectiveAmount,
          totalAmount: totalAmount,
        );
        return Container(
          decoration: BoxDecoration(
            boxShadow: rowEntry ||
                    (getPlatform() == PlatformOS.isIOS &&
                        forceAndroidBubbleDesign == false)
                ? []
                : boxShadowCheck(boxShadowGeneral(context)),
          ),
          child: OpenContainerNavigation(
            openPage: ObjectivePage(objectivePk: objective.objectivePk),
            borderRadius: borderRadius,
            closedColor: containerColor,
            button: (openContainer()) {
              return Tappable(
                onLongPress: () {
                  pushRoute(
                    context,
                    AddObjectivePage(
                      routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                      objective: objective,
                    ),
                  );
                },
                color: containerColor,
                onTap: () {
                  openContainer();
                },
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    top: rowEntry ? 7 : 10,
                    bottom: rowEntry ? 7 : 10,
                    start: 15,
                    end: 20,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          children: [
                            CategoryIcon(
                              categoryPk: "-1",
                              category: TransactionCategory(
                                categoryPk: "-1",
                                name: "",
                                dateCreated: DateTime.now(),
                                dateTimeModified: null,
                                order: 0,
                                income: false,
                                iconName: objective.iconName,
                                colour: objective.colour,
                                emojiIconName: objective.emojiIconName,
                              ),
                              size: 30,
                              sizePadding: 20,
                              borderRadius: 100,
                              canEditByLongPress: false,
                              margin: EdgeInsetsDirectional.zero,
                            ),
                            SizedBox(width: 10),
                            Flexible(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TextFont(
                                    text: objective.name,
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  SizedBox(height: 1),
                                  StreamBuilder<int?>(
                                    stream: database
                                        .getTotalCountOfTransactionsInObjective(
                                            objective.objectivePk)
                                        .$1,
                                    builder: (context, snapshot) {
                                      int numberTransactions =
                                          snapshot.data ?? 0;
                                      return TextFont(
                                        textAlign: TextAlign.start,
                                        text: numberTransactions.toString() +
                                            " " +
                                            (numberTransactions == 1
                                                ? "transaction"
                                                    .tr()
                                                    .toLowerCase()
                                                : "transactions"
                                                    .tr()
                                                    .toLowerCase()),
                                        fontSize: 14,
                                        textColor: getColor(context, "black")
                                            .withOpacity(0.65),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          TextFont(
                            fontWeight: FontWeight.bold,
                            text: amountSpentLabel,
                            fontSize: 20,
                            textColor: percentageTowardsGoal == 1
                                ? getColor(context, "black")
                                : getDifferenceOfLoan(
                                          objective,
                                          totalAmount,
                                          objectiveAmount,
                                        ) <
                                        0
                                    ? getColor(
                                        context,
                                        "unPaidUpcoming",
                                      )
                                    : getColor(
                                        context,
                                        "unPaidOverdue",
                                      ),
                          ),
                          SizedBox(height: 1),
                          Padding(
                            padding:
                                const EdgeInsetsDirectional.only(bottom: 2),
                            child: TextFont(
                              textAlign: TextAlign.end,
                              text: percentageTowardsGoal == 1
                                  ? "settled".tr().capitalizeFirst
                                  : (getDifferenceOfLoan(objective, totalAmount,
                                                  objectiveAmount) >
                                              0
                                          ? "to-pay".tr()
                                          : "to-collect".tr())
                                      .capitalizeFirst,
                              fontSize: 14,
                              textColor:
                                  getColor(context, "black").withOpacity(0.65),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
    return child;
  }
}

String getObjectiveStatus(BuildContext context, Objective objective,
    double totalAmount, double percentageTowardsGoal, double objectiveAmount,
    {bool addSpendingSavingIndication = false}) {
  String content;
  if (objective.endDate == null) return "";
  int remainingDays =
      objective.endDate!.difference(DateUtils.dateOnly(DateTime.now())).inDays +
          1;
  double amount = ((totalAmount - objectiveAmount) / remainingDays) * -1;
  if (percentageTowardsGoal >= 1) {
    content = objective.type == ObjectiveType.loan
        ? "loan-accomplished".tr()
        : "goal-reached".tr();
  } else if (remainingDays <= 0) {
    content = objective.type == ObjectiveType.loan
        ? "loan-overdue".tr()
        : "goal-overdue".tr();
  } else {
    content = (addSpendingSavingIndication
            ? (objective.income
                ? (objective.type == ObjectiveType.loan
                        ? "collect".tr()
                        : "save".tr()) +
                    " "
                : (objective.type == ObjectiveType.loan
                        ? "pay".tr()
                        : "spend".tr()) +
                    " ")
            : "") +
        convertToMoney(Provider.of<AllWallets>(context), amount.abs()) +
        "/" +
        "day".tr() +
        " " +
        "for".tr() +
        " " +
        remainingDays.toString() +
        " " +
        (remainingDays == 1 ? "day".tr() : "days".tr());
  }
  return content;
}

String getObjectiveAmountSpentLabel({
  required BuildContext context,
  required Objective objective,
  required bool showTotalSpent,
  required double objectiveAmount,
  required double totalAmount,
}) {
  double amountSpent =
      showTotalSpent ? totalAmount : (objectiveAmount - totalAmount);
  if (getIsDifferenceOnlyLoan(objective)) {
    amountSpent =
        getDifferenceOfLoan(objective, totalAmount, objectiveAmount).abs();
  } else if (showTotalSpent == false && totalAmount > objectiveAmount) {
    amountSpent = amountSpent.abs();
  }
  String amountSpentLabel = convertToMoney(
    Provider.of<AllWallets>(context),
    amountSpent,
  );
  return amountSpentLabel;
}

class WatchTotalAndAmountOfObjective extends StatelessWidget {
  const WatchTotalAndAmountOfObjective(
      {required this.objective, required this.builder, super.key});
  final Objective objective;
  final Widget Function(double objectiveAmount, double totalAmount,
      double percentageTowardsGoal) builder;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<double?>(
      stream: database.watchTotalTowardsObjective(
          Provider.of<AllWallets>(context), objective),
      builder: (context, snapshot) {
        if (objective.type == ObjectiveType.loan) {
          return StreamBuilder<double?>(
            stream: database.watchTotalAmountObjectiveLoan(
                Provider.of<AllWallets>(context, listen: true), objective),
            builder: (context, snapshotAmount) {
              double objectiveAmount = (snapshotAmount.data ?? 0);
              if (getIsDifferenceOnlyLoan(objective) == false) {
                double objectiveAmountConverted = objective.amount *
                    amountRatioToPrimaryCurrency(
                      Provider.of<AllWallets>(context),
                      Provider.of<AllWallets>(context)
                          .indexedByPk[objective.walletFk]
                          ?.currency,
                    );
                objectiveAmount = objectiveAmount +
                    (objectiveAmountConverted * (objective.income ? -1 : 1));
              }
              double totalAmount =
                  ((snapshot.data ?? 0) - (snapshotAmount.data ?? 0)) * -1;
              double percentageTowardsGoal =
                  objectiveAmount == 0 ? 0 : totalAmount / objectiveAmount;
              percentageTowardsGoal = absoluteZero(percentageTowardsGoal);
              if (getIsDifferenceOnlyLoan(objective)) {
                int numberDecimals = Provider.of<AllWallets>(context)
                        .indexedByPk[appStateSettings["selectedWalletPk"]]
                        ?.decimals ??
                    2;
                if ((double.tryParse(getDifferenceOfLoan(
                                objective, totalAmount, objectiveAmount)
                            .abs()
                            .toStringAsFixed(numberDecimals)) ==
                        0) &&
                    snapshot.hasData &&
                    snapshotAmount.hasData)
                  percentageTowardsGoal = 1;
                else
                  percentageTowardsGoal = 0;
              }
              return builder(
                  objectiveAmount * (objective.income ? -1 : 1),
                  totalAmount * (objective.income ? -1 : 1),
                  percentageTowardsGoal);
            },
          );
        } else {
          double objectiveAmount = objectiveAmountToPrimaryCurrency(
              Provider.of<AllWallets>(context, listen: true), objective);
          double totalAmount = snapshot.data ?? 0;
          if (objective.income == false) totalAmount = totalAmount * -1;
          double percentageTowardsGoal =
              objectiveAmount == 0 ? 0 : totalAmount / objectiveAmount;
          percentageTowardsGoal = absoluteZero(percentageTowardsGoal);
          return builder(objectiveAmount, totalAmount, percentageTowardsGoal);
        }
      },
    );
  }
}
