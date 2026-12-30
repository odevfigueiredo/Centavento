import 'dart:math' as math;

import 'package:budget/colors.dart';
import 'package:budget/functions.dart';
import 'package:budget/lume/installments.dart';
import 'package:budget/lume/runtime.dart';
import 'package:budget/lume/studio.dart';
import 'package:budget/main.dart';
import 'package:budget/pages/addBudgetPage.dart';
import 'package:budget/pages/addCategoryPage.dart';
import 'package:budget/pages/addObjectivePage.dart';
import 'package:budget/pages/addWalletPage.dart';
import 'package:budget/pages/editCategoriesPage.dart';
import 'package:budget/pages/exchangeRatesPage.dart';
import 'package:budget/struct/navBarIconsData.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/accountAndBackup.dart';
import 'package:budget/widgets/animatedExpanded.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/openPopup.dart' show RoutesToPopAfterDelete;
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/destinationDirectory.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:timer_builder/timer_builder.dart';

bool isWindowsMenuPlatform(BuildContext context) =>
    !kIsWeb && Theme.of(context).platform == TargetPlatform.windows;

bool isWindowsDesktopMenu(BuildContext context) =>
    isWindowsMenuPlatform(context) && MediaQuery.sizeOf(context).width >= 540;

bool _windowsSidebarCanExpand(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 840;

bool _windowsSidebarExpanded(BuildContext context) =>
    _windowsSidebarCanExpand(context) &&
    appStateSettings['expandedNavigationSidebar'] != false;

double getWidthNavigationSidebar(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  final windows = isWindowsDesktopMenu(context);
  if (appStateSettings['hasOnboarded'] != true || (width < 720 && !windows)) {
    return 0;
  }
  final railWidth = windows
      ? _windowsSidebarExpanded(context)
          ? 248.0
          : 66.0
      : appStateSettings['expandedNavigationSidebar'] == false
          ? 72.0
          : math.min(228.0, width * .30);
  return railWidth + MediaQuery.viewPaddingOf(context).left;
}

double getBottomInsetOfFAB(BuildContext context) =>
    math.max(15.0, MediaQuery.viewPaddingOf(context).bottom);

bool enableDoubleColumn(BuildContext context) =>
    MediaQuery.sizeOf(context).width > 750 + getWidthNavigationSidebar(context);

class NavigationSidebar extends StatefulWidget {
  const NavigationSidebar({super.key});

  @override
  State<NavigationSidebar> createState() => NavigationSidebarState();
}

class NavigationSidebarState extends State<NavigationSidebar> {
  int selectedIndex = 0;

  void refreshState() {
    if (mounted) setState(() {});
  }

  void setSelectedIndex(int index) {
    if (!mounted) return;
    setState(() => selectedIndex = index);
    FocusScope.of(context).unfocus();
    checkIfExchangeRateChangeAfter();
  }

  @override
  Widget build(BuildContext context) {
    final width = getWidthNavigationSidebar(context);
    if (width == 0) return const SizedBox.shrink();
    if (isWindowsDesktopMenu(context)) {
      return _WindowsSidebar(width: width, selectedIndex: selectedIndex);
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final expanded = appStateSettings['expandedNavigationSidebar'] != false;
    final toggleLabel = expanded
        ? navigationCopy(context, 'Recolher menu', 'Collapse menu')
        : navigationCopy(context, 'Expandir menu', 'Expand menu');
    final locked = lockAppWaitForRestart == true;

    Widget item(String key) => NavigationSidebarButtonWithNavBarIconData(
          navBarIconDataKey: key,
          currentPageIndex: selectedIndex,
        );
    Widget group(String label) => expanded
        ? Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 14, 5, 3),
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        : const Divider(height: 19);

    return SizedBox(
      width: width,
      child: Listener(
        onPointerDown: (_) => ContextMenuController.removeAny(),
        child: Material(
          color: scheme.surface,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: BorderDirectional(
                  end: BorderSide(color: scheme.outlineVariant)),
            ),
            child: SafeArea(
              left: false,
              right: false,
              child: FocusTraversalGroup(
                child: ExcludeFocus(
                  excluding: locked,
                  child: IgnorePointer(
                    ignoring: locked,
                    child: Opacity(
                      opacity: locked ? .35 : 1,
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: 10 + MediaQuery.viewPaddingOf(context).left,
                          end: 10,
                        ),
                        child: Column(
                          children: [
                            Padding(
                              padding: EdgeInsetsDirectional.fromSTEB(
                                  expanded ? 9 : 0, 12, 0, 9),
                              child: SizedBox(
                                height: 44,
                                child: Row(
                                  mainAxisAlignment: expanded
                                      ? MainAxisAlignment.start
                                      : MainAxisAlignment.center,
                                  children: [
                                    const CentaventoLogo(size: 32),
                                    if (expanded) ...[
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: Text(
                                          'Centavento',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -.6,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            const Divider(height: 1),
                            Expanded(
                              child: ListView(
                                primary: false,
                                padding:
                                    const EdgeInsets.only(top: 5, bottom: 8),
                                children: [
                                  group(navigationCopy(
                                      context,
                                      'Visão financeira',
                                      'Financial overview')),
                                  item('home'),
                                  item('transactions'),
                                  item('accountDetails'),
                                  group(navigationCopy(
                                      context, 'Planejamento', 'Planning')),
                                  item('budgets'),
                                  item('goals'),
                                  item('scheduled'),
                                  item('investments'),
                                  group(navigationCopy(
                                      context, 'Ferramentas', 'Tools')),
                                  NavigationSidebarButton(
                                    icon: Icons.search_rounded,
                                    glyph: 'destinations',
                                    label: navigationCopy(
                                        context, 'Explorar', 'Explore'),
                                    isSelected: const [
                                      3,
                                      4,
                                      5,
                                      6,
                                      7,
                                      8,
                                      10,
                                      11,
                                      12,
                                      13,
                                      15,
                                      17
                                    ].contains(selectedIndex),
                                    popRoutes: false,
                                    onTap: () =>
                                        openDestinationDirectory(context),
                                    trailing: Text('Ctrl+K',
                                        style: theme.textTheme.labelSmall),
                                  ),
                                  NavigationSidebarButton(
                                    icon: Icons.palette_outlined,
                                    glyph: 'appearance',
                                    label: navigationCopy(
                                        context, 'Aparência', 'Appearance'),
                                    isSelected: false,
                                    popRoutes: false,
                                    onTap: () => openLumeStudio(context, 2),
                                  ),
                                  if (lumeCloudEnabled)
                                    GoogleAccountLoginButton(
                                      navigationSidebarButton: true,
                                      isButtonSelected: selectedIndex == 8,
                                    ),
                                  if (lumeCloudEnabled) const SyncButton(),
                                ],
                              ),
                            ),
                            const Divider(height: 1),
                            const SizedBox(height: 9),
                            _SidebarCreateButton(expanded: expanded),
                            const SizedBox(height: 4),
                            NavigationSidebarButton(
                              icon: expanded
                                  ? Icons.keyboard_double_arrow_left_rounded
                                  : Icons.keyboard_double_arrow_right_rounded,
                              label: toggleLabel,
                              isSelected: false,
                              popRoutes: false,
                              onTap: () => updateSettings(
                                'expandedNavigationSidebar',
                                !expanded,
                                updateGlobalState: true,
                              ),
                            ),
                            const SizedBox(height: 7),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WindowsSidebar extends StatelessWidget {
  const _WindowsSidebar({required this.width, required this.selectedIndex});

  final double width;
  final int selectedIndex;

  @override
  Widget build(BuildContext context) {
    final expanded = _windowsSidebarExpanded(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locked = lockAppWaitForRestart == true;
    final copy = (String pt, String en) => navigationCopy(context, pt, en);

    Widget page(String key, String label, {String? glyph}) {
      final route = navBarIconsData[key]!;
      return NavigationSidebarButton(
        icon: route.iconData,
        glyph: glyph,
        label: label,
        expanded: expanded,
        compact: true,
        isSelected: selectedIndex == route.navigationIndexedStackIndex,
        onTap: () => pageNavigationFrameworkKey.currentState
            ?.changePage(route.navigationIndexedStackIndex),
      );
    }

    Widget open(IconData icon, String label, VoidCallback action,
        {String? glyph}) {
      return NavigationSidebarButton(
        icon: icon,
        glyph: glyph,
        label: label,
        expanded: expanded,
        compact: true,
        isSelected: false,
        popRoutes: false,
        onTap: action,
      );
    }

    Widget group(String label, List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (expanded)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(11, 11, 6, 4),
                child: Text(label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    )),
              )
            else
              const Divider(height: 13, indent: 10, endIndent: 10),
            ...children,
          ],
        );

    final toggle = expanded
        ? copy('Recolher barra', 'Collapse sidebar')
        : copy('Expandir barra', 'Expand sidebar');
    final search = copy('Buscar no aplicativo', 'Search Centavento');
    return SizedBox(
      width: width,
      child: Material(
        color: colors.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: BorderDirectional(
                end: BorderSide(color: colors.outlineVariant)),
          ),
          child: SafeArea(
            left: false,
            right: false,
            child: FocusTraversalGroup(
              child: IgnorePointer(
                ignoring: locked,
                child: ExcludeFocus(
                  excluding: locked,
                  child: Opacity(
                    opacity: locked ? .35 : 1,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: 9 + MediaQuery.viewPaddingOf(context).left,
                        end: 9,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: EdgeInsetsDirectional.fromSTEB(
                                expanded ? 8 : 0, 8, 0, 6),
                            child: SizedBox(
                              height: 44,
                              child: Row(
                                mainAxisAlignment: expanded
                                    ? MainAxisAlignment.start
                                    : MainAxisAlignment.center,
                                children: [
                                  const CentaventoLogo(size: 32),
                                  if (expanded) ...[
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Centavento',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -.6,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: toggle,
                                      onPressed: () => updateSettings(
                                        'expandedNavigationSidebar',
                                        false,
                                        updateGlobalState: true,
                                      ),
                                      icon: const Icon(
                                          Icons
                                              .keyboard_double_arrow_left_rounded,
                                          size: 20),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (!expanded && _windowsSidebarCanExpand(context))
                            IconButton(
                              tooltip: toggle,
                              onPressed: () => updateSettings(
                                'expandedNavigationSidebar',
                                true,
                                updateGlobalState: true,
                              ),
                              icon: const Icon(
                                  Icons.keyboard_double_arrow_right_rounded,
                                  size: 20),
                            ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(9),
                              color: colors.surfaceContainerLow,
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: NavigationSidebarButton(
                              icon: Icons.search_rounded,
                              label: search,
                              expanded: expanded,
                              compact: true,
                              isSelected: false,
                              popRoutes: false,
                              onTap: () => openDestinationDirectory(context),
                              trailing:
                                  MediaQuery.textScalerOf(context).scale(14) <=
                                          17
                                      ? Text('Ctrl+K',
                                          style: theme.textTheme.labelSmall)
                                      : const SizedBox.shrink(),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Expanded(
                            child: ListView(
                              primary: false,
                              padding: const EdgeInsets.only(bottom: 8),
                              children: [
                                group(copy('Finanças', 'Finances'), [
                                  page('home', copy('Início', 'Home'),
                                      glyph: 'overview'),
                                  page('transactions',
                                      copy('Lançamentos', 'Transactions'),
                                      glyph: 'ledger'),
                                  page('accountDetails',
                                      copy('Contas', 'Accounts'),
                                      glyph: 'wallet'),
                                ]),
                                group(copy('Planejamento', 'Planning'), [
                                  page('investments',
                                      copy('Investimentos', 'Investments')),
                                  page('budgets', copy('Orçamentos', 'Budgets'),
                                      glyph: 'budgets'),
                                  page('goals', copy('Metas', 'Goals')),
                                  page(
                                      'scheduled',
                                      copy('Pagamentos agendados',
                                          'Scheduled payments')),
                                  open(
                                      Icons.receipt_long_outlined,
                                      copy('Parcelamentos', 'Installments'),
                                      () => pushRoute(
                                          context, const InstallmentsPage())),
                                ]),
                                group(
                                    copy('Dados e ferramentas',
                                        'Data and tools'),
                                    [
                                      page('categoriesDetails',
                                          copy('Categorias', 'Categories')),
                                      open(
                                          Icons.file_upload_outlined,
                                          copy('Importar dados', 'Import data'),
                                          () => openLumeStudio(context, 1),
                                          glyph: 'import'),
                                      open(
                                          Icons.storage_outlined,
                                          copy('Backup e sincronização',
                                              'Backup and sync'),
                                          () => openLumeStudio(context, 3),
                                          glyph: 'backup'),
                                    ]),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          page('settings', copy('Configurações', 'Settings')),
                          const SizedBox(height: 5),
                          _WindowsCreateMenu(expanded: expanded),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WindowsCreateMenu extends StatefulWidget {
  const _WindowsCreateMenu({required this.expanded});
  final bool expanded;

  @override
  State<_WindowsCreateMenu> createState() => _WindowsCreateMenuState();
}

class _WindowsCreateMenuState extends State<_WindowsCreateMenu> {
  final _trigger = FocusNode();
  final _firstOption = FocusNode();
  final _menu = MenuController();

  @override
  void dispose() {
    _trigger.dispose();
    _firstOption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final expanded = widget.expanded;
    final colors = Theme.of(context).colorScheme;
    final copy = (String pt, String en) => navigationCopy(context, pt, en);
    const returnToEditor = RoutesToPopAfterDelete.None;

    MenuItemButton option(IconData icon, String label, VoidCallback action,
            {FocusNode? focusNode}) =>
        MenuItemButton(
          focusNode: focusNode,
          leadingIcon: Icon(icon, size: 19),
          onPressed: action,
          child: Text(label),
        );

    return MenuAnchor(
      controller: _menu,
      childFocusNode: _trigger,
      onOpen: () => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _menu.isOpen) _firstOption.requestFocus();
      }),
      alignmentOffset: const Offset(0, -4),
      menuChildren: [
        if (!expanded)
          option(Icons.add_rounded, copy('Novo lançamento', 'New transaction'),
              () => openNavigationTransaction(context),
              focusNode: _firstOption),
        option(
            Icons.account_balance_wallet_outlined,
            copy('Nova conta', 'New account'),
            () => pushRoute(
                context, AddWalletPage(routesToPopAfterDelete: returnToEditor)),
            focusNode: expanded ? _firstOption : null),
        option(
            Icons.category_outlined,
            copy('Nova categoria', 'New category'),
            () => pushRoute(context,
                AddCategoryPage(routesToPopAfterDelete: returnToEditor))),
        option(
            Icons.pie_chart_outline_rounded,
            copy('Novo orçamento', 'New budget'),
            () => pushRoute(context,
                AddBudgetPage(routesToPopAfterDelete: returnToEditor))),
        option(
            Icons.savings_outlined,
            copy('Nova meta', 'New goal'),
            () => pushRoute(context,
                AddObjectivePage(routesToPopAfterDelete: returnToEditor))),
        const Divider(height: 9),
        option(
            Icons.more_horiz_rounded,
            copy('Outras ações de criação', 'Other creation actions'),
            () => openNavigationCreationMenu(context)),
      ],
      builder: (context, controller, _) {
        void toggle() =>
            controller.isOpen ? controller.close() : controller.open();
        final shape =
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(9));
        if (!expanded) {
          return IconButton.filled(
            focusNode: _trigger,
            tooltip: copy('Menu de criação', 'Create menu'),
            style: IconButton.styleFrom(shape: shape),
            onPressed: toggle,
            icon: const Icon(Icons.add_rounded),
          );
        }
        return Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 9),
                  shape: shape,
                ),
                icon: const CentaventoGlyph(
                    name: 'new-entry', fallback: Icons.add_rounded, size: 18),
                label: Text(copy('Novo lançamento', 'New transaction'),
                    maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
                onPressed: () => openNavigationTransaction(context),
              ),
            ),
            const SizedBox(width: 3),
            IconButton.filledTonal(
              focusNode: _trigger,
              tooltip: copy('Menu de criação', 'Create menu'),
              style: IconButton.styleFrom(
                shape: shape,
                foregroundColor: colors.primary,
              ),
              onPressed: toggle,
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
            ),
          ],
        );
      },
    );
  }
}

class _SidebarCreateButton extends StatelessWidget {
  const _SidebarCreateButton({required this.expanded});
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = 'add-transaction'.tr();
    void create() => openNavigationTransaction(context);
    void more() => openNavigationCreationMenu(context);
    final radius = BorderRadius.circular(9);

    return Semantics(
      button: true,
      label: label,
      onTap: create,
      onLongPress: more,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Material(
          color: scheme.primary,
          borderRadius: radius,
          child: InkWell(
            excludeFromSemantics: true,
            borderRadius: radius,
            onTap: create,
            onLongPress: more,
            child: SizedBox(
              height: 48,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: expanded ? 10 : 0),
                child: Row(
                  mainAxisAlignment: expanded
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    CentaventoGlyph(
                        name: 'new-entry',
                        fallback: Icons.add_rounded,
                        color: scheme.onPrimary,
                        size: 21),
                    if (expanded) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: ExcludeSemantics(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: scheme.onPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SyncButton extends StatefulWidget {
  const SyncButton({super.key});

  @override
  State<SyncButton> createState() => _SyncButtonState();
}

class _SyncButtonState extends State<SyncButton> {
  GlobalKey<RefreshButtonState> refreshButtonKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    Widget refreshButton = Opacity(
      opacity: 0.6,
      child: RefreshButton(
        key: refreshButtonKey,
        halfAnimation: true,
        customIcon: appStateSettings["outlinedIcons"]
            ? Icons.sync_outlined
            : Icons.sync_rounded,
        flipIcon: true,
        padding: EdgeInsetsDirectional.zero,
        iconOnly: true,
        onTap: () async {
          if (runningCloudFunctions == false) {
            await runAllCloudFunctions(
              context,
              forceSignIn: true,
            );
          }
        },
      ),
    );
    return AnimatedExpanded(
      expand: !(appStateSettings["currentUserEmail"] == "" ||
          appStateSettings["backupSync"] == false),
      child: Padding(
        padding:
            const EdgeInsetsDirectional.symmetric(horizontal: 5, vertical: 1),
        child: Tappable(
          borderRadius: getPlatform() == PlatformOS.isIOS ? 10 : 50,
          onTap: () async {
            if (runningCloudFunctions == false) {
              refreshButtonKey.currentState?.startAnimation();
              await runAllCloudFunctions(
                context,
                forceSignIn: true,
              );
              refreshButtonKey.currentState?.startAnimation();
            }
          },
          // Do not use Animated Switcher because otherwise duplicate key!
          child: appStateSettings["expandedNavigationSidebar"]
              ? Padding(
                  key: ValueKey(appStateSettings["expandedNavigationSidebar"]),
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 20, vertical: 13),
                  child: Row(
                    children: [
                      refreshButton,
                      SizedBox(width: 15),
                      Flexible(
                        child: AnimatedSwitcher(
                          duration: Duration(milliseconds: 500),
                          child: SizedBox(
                            key: ValueKey(appStateSettings["lastSynced"]),
                            child: TimerBuilder.periodic(
                              Duration(seconds: 5),
                              builder: (context) {
                                DateTime? dateTimeLastSynced =
                                    getTimeLastSynced();
                                int diff = DateTime.now()
                                    .difference(
                                        dateTimeLastSynced ?? DateTime.now())
                                    .inDays;
                                return TextFont(
                                  textAlign: TextAlign.start,
                                  textColor: diff > 1
                                      ? Theme.of(context)
                                          .colorScheme
                                          .onErrorContainer
                                          .withOpacity(0.5)
                                      : getColor(context, "textLight"),
                                  fontSize: 13,
                                  maxLines: 3,
                                  text: dateTimeLastSynced == null
                                      ? 'sync'.tr() + ' · ' + 'never'.tr()
                                      : 'synced'.tr() +
                                          ' ' +
                                          getTimeAgo(dateTimeLastSynced),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Padding(
                  key: ValueKey(appStateSettings["expandedNavigationSidebar"]),
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 0, vertical: 13),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [refreshButton],
                  ),
                ),
        ),
      ),
    );
  }
}

DateTime? getTimeLastSynced() {
  DateTime? timeLastSynced = null;
  try {
    if (appStateSettings["lastSynced"] == null) throw ("lastSynced is null!");
    timeLastSynced = DateTime.tryParse(
      appStateSettings["lastSynced"],
    );
  } catch (e) {
    // print("Error parsing time last synced: " +
    //     e.toString());
  }
  return timeLastSynced;
}

class NavigationSidebarButtonWithNavBarIconData extends StatelessWidget {
  const NavigationSidebarButtonWithNavBarIconData({
    required this.navBarIconDataKey,
    required this.currentPageIndex,
    super.key,
  });
  final String navBarIconDataKey;
  final int currentPageIndex;

  @override
  Widget build(BuildContext context) {
    final item = navBarIconsData[navBarIconDataKey]!;
    const glyphs = {
      'home': 'overview',
      'transactions': 'ledger',
      'budgets': 'budgets'
    };
    return NavigationSidebarButton(
      icon: item.iconData,
      glyph: glyphs[navBarIconDataKey],
      label: switch (navBarIconDataKey) {
        'investments' =>
          navigationCopy(context, 'Investimentos', 'Investments'),
        'transactions' => navigationCopy(context, 'Extrato', 'Ledger'),
        _ => item.label.tr(),
      },
      isSelected: item.navigationIndexedStackIndex == currentPageIndex,
      onTap: () => pageNavigationFrameworkKey.currentState?.changePage(
        item.navigationIndexedStackIndex,
        switchNavbar: true,
      ),
      iconScale: item.iconScale,
    );
  }
}

class NavigationSidebarButton extends StatelessWidget {
  const NavigationSidebarButton({
    super.key,
    required this.icon,
    this.glyph,
    this.iconScale = 1,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.trailing = const SizedBox.shrink(),
    this.popRoutes = true,
    this.expanded,
    this.compact = false,
  });

  final IconData icon;
  final String? glyph;
  final double iconScale;
  final String label;
  final bool isSelected;
  final Widget trailing;
  final VoidCallback onTap;
  final bool popRoutes;
  final bool? expanded;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final expanded = this.expanded ??
        (appStateSettings['expandedNavigationSidebar'] != false);
    final iconColor = isSelected ? scheme.primary : scheme.onSurfaceVariant;
    final radius = BorderRadius.circular(8);

    void activate() {
      final navigator = navigatorKey.currentState;
      if (popRoutes && navigator != null && navigator.canPop()) {
        navigator.popUntil((route) => route.isFirst);
      }
      onTap();
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      onTap: activate,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Material(
          color: isSelected
              ? Color.alphaBlend(
                  scheme.primary.withOpacity(.12), scheme.surface)
              : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            excludeFromSemantics: true,
            onTap: activate,
            child: ExcludeSemantics(
              child: Container(
                constraints: BoxConstraints(minHeight: compact ? 41 : 48),
                padding: EdgeInsetsDirectional.fromSTEB(
                    expanded ? 9 : 0, 6, expanded ? 8 : 0, 6),
                decoration: BoxDecoration(
                  border: BorderDirectional(
                    start: BorderSide(
                      width: 2,
                      color: isSelected ? scheme.primary : Colors.transparent,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: expanded
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    if (glyph != null)
                      CentaventoGlyph(
                          name: glyph!,
                          fallback: icon,
                          size: 20,
                          color: iconColor)
                    else
                      Icon(icon, size: 20 * iconScale, color: iconColor),
                    if (expanded) ...[
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          label.capitalizeFirst,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: isSelected
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      trailing,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
