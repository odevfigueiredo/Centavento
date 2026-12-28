import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/lume/dashboard_pinned_cards.dart';
import 'package:budget/pages/addBudgetPage.dart';
import 'package:budget/pages/editBudgetPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/util/keepAliveClientMixin.dart';
import 'package:budget/widgets/budgetContainer.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/selectItems.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:budget/pages/addButton.dart';

class HomePageBudgets extends StatefulWidget {
  const HomePageBudgets({super.key});

  @override
  State<HomePageBudgets> createState() => _HomePageBudgetsState();
}

class _HomePageBudgetsState extends State<HomePageBudgets> {
  late final _pinnedBudgets = database.getAllPinnedBudgets().$1;
  void _editPinnedBudgets() {
    openBottomSheet(
      context,
      const EditHomePagePinnedBudgetsPopup(
        showBudgetsTotalLabelSetting: false,
      ),
      useCustomController: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    return KeepAliveClientMixin(
      child: StreamBuilder<List<Budget>>(
        stream: _pinnedBudgets,
        builder: (context, snapshot) => DashboardPinnedCards(
          title: portuguese ? 'Orçamentos do painel' : 'Dashboard budgets',
          icon: Icons.donut_small_outlined,
          emptyMessage: portuguese
              ? 'Nenhum orçamento fixado no painel.'
              : 'No budgets pinned to this dashboard.',
          selectLabel: portuguese ? 'Selecionar orçamentos' : 'Select budgets',
          previousLabel: portuguese ? 'Orçamento anterior' : 'Previous budget',
          nextLabel: portuguese ? 'Próximo orçamento' : 'Next budget',
          onManage: _editPinnedBudgets,
          loading: !snapshot.hasData && !snapshot.hasError,
          error: !snapshot.hasError
              ? null
              : portuguese
                  ? 'Não foi possível carregar os orçamentos.'
                  : 'Could not load budgets.',
          cards: [
            for (final budget in snapshot.data ?? const <Budget>[])
              BudgetContainer(
                key: ValueKey(budget.budgetPk),
                budget: budget,
                intermediatePadding: false,
                dashboardSurface: true,
              ),
          ],
        ),
      ),
    );
  }
}

class EditHomePagePinnedBudgetsPopup extends StatelessWidget {
  const EditHomePagePinnedBudgetsPopup(
      {super.key, required this.showBudgetsTotalLabelSetting});
  final bool showBudgetsTotalLabelSetting;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Budget>>(
        stream: database.watchAllBudgets(),
        builder: (context, snapshot) {
          List<Budget> allBudgets = snapshot.data ?? [];
          return PopupFramework(
            title: "select-budgets".tr(),
            outsideExtraWidget: OutsideExtraWidgetIconButton(
              iconData: appStateSettings["outlinedIcons"]
                  ? Icons.edit_outlined
                  : Icons.edit_rounded,
              onPressed: () async {
                pushRoute(context, EditBudgetPage());
              },
            ),
            child: Column(
              children: [
                if (showBudgetsTotalLabelSetting)
                  ClipRRect(
                    borderRadius: BorderRadiusDirectional.circular(15),
                    child: TotalSpentToggle(),
                  ),
                if (allBudgets.length <= 0)
                  NoResultsCreate(
                    message: "no-budgets-found".tr(),
                    buttonLabel: "create-budget".tr(),
                    route: AddBudgetPage(
                      routesToPopAfterDelete: RoutesToPopAfterDelete.None,
                    ),
                  ),
                SelectItems(
                  syncWithInitial: true,
                  checkboxCustomIconSelected: Icons.push_pin_rounded,
                  checkboxCustomIconUnselected: Icons.push_pin_outlined,
                  items: [
                    for (Budget budget in allBudgets) budget.budgetPk.toString()
                  ],
                  getColor: (budgetPk, selected) {
                    for (Budget budget in allBudgets)
                      if (budget.budgetPk.toString() == budgetPk.toString()) {
                        return HexColor(budget.colour,
                                defaultColor:
                                    Theme.of(context).colorScheme.primary)
                            .withOpacity(selected == true ? 0.7 : 0.5);
                      }
                    return null;
                  },
                  displayFilter: (budgetPk) {
                    for (Budget budget in allBudgets)
                      if (budget.budgetPk.toString() == budgetPk.toString()) {
                        return budget.name;
                      }
                    return "";
                  },
                  initialItems: [
                    for (Budget budget in allBudgets)
                      if (budget.pinned) budget.budgetPk.toString()
                  ],
                  onChangedSingleItem: (value) async {
                    Budget budget = allBudgets[allBudgets
                        .indexWhere((item) => item.budgetPk == value)];
                    Budget budgetToUpdate =
                        await database.getBudgetInstance(budget.budgetPk);
                    await database.createOrUpdateBudget(
                      budgetToUpdate.copyWith(pinned: !budgetToUpdate.pinned),
                      updateSharedEntry: false,
                    );
                  },
                  onLongPress: (String budgetPk) async {
                    Budget budget = await database.getBudgetInstance(budgetPk);
                    pushRoute(
                      context,
                      AddBudgetPage(
                        routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                        budget: budget,
                      ),
                    );
                  },
                ),
                if (allBudgets.length > 0)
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
                    openPage: AddBudgetPage(
                      routesToPopAfterDelete: RoutesToPopAfterDelete.None,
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
        });
  }
}
