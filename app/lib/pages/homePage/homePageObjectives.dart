import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/lume/dashboard_pinned_cards.dart';
import 'package:budget/pages/addObjectivePage.dart';
import 'package:budget/pages/editBudgetPage.dart';
import 'package:budget/pages/editObjectivesPage.dart';
import 'package:budget/pages/objectivesListPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/util/keepAliveClientMixin.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/selectItems.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:budget/pages/addButton.dart';

class HomePageObjectives extends StatefulWidget {
  const HomePageObjectives({super.key, required this.objectiveType});
  final ObjectiveType objectiveType;

  @override
  State<HomePageObjectives> createState() => _HomePageObjectivesState();
}

class _HomePageObjectivesState extends State<HomePageObjectives> {
  late Stream<List<Objective>> _pinned;

  @override
  void initState() {
    super.initState();
    _watchPinned();
  }

  @override
  void didUpdateWidget(covariant HomePageObjectives oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.objectiveType != widget.objectiveType) _watchPinned();
  }

  void _watchPinned() {
    _pinned =
        database.getAllPinnedObjectives(objectiveType: widget.objectiveType).$1;
  }

  void _manage() {
    openBottomSheet(
      context,
      EditHomePagePinnedGoalsPopup(
        showGoalsTotalLabelSetting: false,
        objectiveType: widget.objectiveType,
      ),
      useCustomController: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    final goal = widget.objectiveType == ObjectiveType.goal;
    final panel = StreamBuilder<List<Objective>>(
      stream: _pinned,
      builder: (context, snapshot) => DashboardPinnedCards(
        title: goal
            ? (portuguese ? 'Metas do painel' : 'Dashboard goals')
            : (portuguese ? 'Empréstimos do painel' : 'Dashboard loans'),
        icon: goal ? Icons.flag_outlined : Icons.handshake_outlined,
        emptyMessage: goal
            ? (portuguese
                ? 'Nenhuma meta fixada no painel.'
                : 'No goals pinned to this dashboard.')
            : (portuguese
                ? 'Nenhum empréstimo fixado no painel.'
                : 'No loans pinned to this dashboard.'),
        selectLabel: goal ? 'select-goals'.tr() : 'select-loans'.tr(),
        previousLabel: goal
            ? (portuguese ? 'Meta anterior' : 'Previous goal')
            : (portuguese ? 'Empréstimo anterior' : 'Previous loan'),
        nextLabel: goal
            ? (portuguese ? 'Próxima meta' : 'Next goal')
            : (portuguese ? 'Próximo empréstimo' : 'Next loan'),
        onManage: _manage,
        loading: !snapshot.hasData && !snapshot.hasError,
        error: !snapshot.hasError
            ? null
            : portuguese
                ? 'Não foi possível carregar o painel.'
                : 'Could not load this panel.',
        cards: [
          for (final objective in snapshot.data ?? const <Objective>[])
            if (!getIsDifferenceOnlyLoan(objective))
              ObjectiveContainer(
                key: ValueKey(objective.objectivePk),
                objective: objective,
                index: 0,
                forceAndroidBubbleDesign: true,
                dashboardSurface: true,
              ),
        ],
      ),
    );
    if (goal || appStateSettings['longTermLoansDifferenceFeature'] != true) {
      return KeepAliveClientMixin(child: panel);
    }
    return KeepAliveClientMixin(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          panel,
          StreamBuilder<List<Objective>>(
            stream: database
                .getAllPinnedObjectives(
                  objectiveType: widget.objectiveType,
                  showDifferenceLoans: true,
                )
                .$1,
            builder: (context, snapshot) {
              final loans = snapshot.data ?? const <Objective>[];
              if (loans.isEmpty) return const SizedBox.shrink();
              return Card(
                margin: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 12),
                clipBehavior: Clip.antiAlias,
                child: Tappable(
                  onLongPress: _manage,
                  color: Colors.transparent,
                  child: Column(
                    children: [
                      const SizedBox(height: 8),
                      for (final loan in loans)
                        ObjectiveContainerDifferenceLoan(
                          objective: loan,
                          index: 0,
                          forceAndroidBubbleDesign: true,
                          rowEntry: true,
                        ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class EditHomePagePinnedGoalsPopup extends StatelessWidget {
  const EditHomePagePinnedGoalsPopup({
    super.key,
    required this.showGoalsTotalLabelSetting,
    required this.objectiveType,
  });
  final bool showGoalsTotalLabelSetting;
  final ObjectiveType objectiveType;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Objective>>(
      stream: database.watchAllObjectives(
        objectiveType: objectiveType,
      ),
      builder: (context, snapshot) {
        List<Objective> allObjectives = snapshot.data ?? [];
        return PopupFramework(
          title: objectiveType == ObjectiveType.goal
              ? "select-goals".tr()
              : "select-loans".tr(),
          outsideExtraWidget: OutsideExtraWidgetIconButton(
            iconData: appStateSettings["outlinedIcons"]
                ? Icons.edit_outlined
                : Icons.edit_rounded,
            onPressed: () async {
              pushRoute(
                context,
                EditObjectivesPage(
                  objectiveType: objectiveType,
                ),
              );
            },
          ),
          child: Column(
            children: [
              if (showGoalsTotalLabelSetting)
                ClipRRect(
                  borderRadius: BorderRadiusDirectional.circular(15),
                  child: TotalSpentToggle(isForGoalTotal: true),
                ),
              if (allObjectives.length <= 0)
                NoResultsCreate(
                  message: objectiveType == ObjectiveType.goal
                      ? "no-goals-found".tr()
                      : "no-long-term-loans-found".tr(),
                  buttonLabel: objectiveType == ObjectiveType.goal
                      ? "create-goal".tr()
                      : "create-loan".tr(),
                  route: AddObjectivePage(
                    routesToPopAfterDelete: RoutesToPopAfterDelete.None,
                    objectiveType: objectiveType,
                  ),
                ),
              SelectItems(
                syncWithInitial: true,
                checkboxCustomIconSelected: Icons.push_pin_rounded,
                checkboxCustomIconUnselected: Icons.push_pin_outlined,
                items: [
                  for (Objective objective in allObjectives)
                    objective.objectivePk.toString()
                ],
                getColor: (objectivePk, selected) {
                  for (Objective objective in allObjectives)
                    if (objective.objectivePk.toString() ==
                        objectivePk.toString()) {
                      return HexColor(objective.colour,
                              defaultColor:
                                  Theme.of(context).colorScheme.primary)
                          .withOpacity(selected == true ? 0.7 : 0.5);
                    }
                  return null;
                },
                displayFilter: (objectivePk) {
                  for (Objective objective in allObjectives)
                    if (objective.objectivePk.toString() ==
                        objectivePk.toString()) {
                      return objective.name;
                    }
                  return "";
                },
                initialItems: [
                  for (Objective objective in allObjectives)
                    if (objective.pinned) objective.objectivePk.toString()
                ],
                onChangedSingleItem: (value) async {
                  Objective objective = allObjectives[allObjectives
                      .indexWhere((item) => item.objectivePk == value)];
                  Objective objectiveToUpdate = await database
                      .getObjectiveInstance(objective.objectivePk);
                  await database.createOrUpdateObjective(
                    objectiveToUpdate.copyWith(
                        pinned: !objectiveToUpdate.pinned),
                  );
                },
                onLongPress: (String objectivePk) async {
                  Objective objective =
                      await database.getObjectiveInstance(objectivePk);
                  pushRoute(
                    context,
                    AddObjectivePage(
                      routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                      objective: objective,
                    ),
                  );
                },
              ),
              if (allObjectives.length > 0)
                AddButton(
                  onTap: () {},
                  height: 50,
                  width: null,
                  margin: const EdgeInsetsDirectional.only(
                    start: 13,
                    end: 13,
                    bottom: 13,
                    top: 13,
                  ),
                  openPage: AddObjectivePage(
                    routesToPopAfterDelete: RoutesToPopAfterDelete.None,
                    objectiveType: objectiveType,
                  ),
                  afterOpenPage: () {
                    Future.delayed(Duration(milliseconds: 100), () {
                      bottomSheetControllerGlobalCustomAssigned
                          ?.snapToExtent(0);
                    });
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
