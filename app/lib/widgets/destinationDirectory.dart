import 'package:budget/pages/centaventoGuide.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/lume/runtime.dart';
import 'package:budget/lume/first_run.dart' show replayTour;
import 'package:budget/lume/android_widgets.dart' show WidgetSettingsPage;
import 'package:budget/lume/widget_channel.dart' show hasAndroidPanels;
import 'package:budget/lume/installments.dart';
import 'package:budget/lume/investments_page.dart';
import 'package:budget/widgets/mobileNavigationSettings.dart';
import 'package:budget/lume/smart_sync/lifecycle.dart';
import 'package:budget/lume/smart_sync/smart_sync_page.dart';
import 'package:budget/lume/studio.dart';
import 'package:budget/main.dart';
import 'package:budget/pages/aboutPage.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/pages/billSplitter.dart';
import 'package:budget/pages/budgetsListPage.dart';
import 'package:budget/pages/creditDebtTransactionsPage.dart';
import 'package:budget/pages/editAssociatedTitlesPage.dart';
import 'package:budget/pages/editBudgetPage.dart';
import 'package:budget/pages/editCategoriesPage.dart';
import 'package:budget/pages/editHomePage.dart';
import 'package:budget/pages/editObjectivesPage.dart';
import 'package:budget/pages/editWalletsPage.dart';
import 'package:budget/pages/homePage/homePage.dart';
import 'package:budget/pages/notificationsPage.dart';
import 'package:budget/pages/objectivesListPage.dart';
import 'package:budget/pages/settingsPage.dart';
import 'package:budget/pages/subscriptionsPage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/transactionsListPage.dart';
import 'package:budget/pages/transactionsSearchPage.dart';
import 'package:budget/pages/upcomingOverdueTransactionsPage.dart';
import 'package:budget/pages/walletDetailsPage.dart';
import 'package:budget/struct/languageMap.dart' show globalAppName;
import 'package:budget/struct/navBarIconsData.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/accountAndBackup.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/notificationsSettings.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:budget/widgets/util/showDatePicker.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

String navigationCopy(BuildContext context, String pt, String en) =>
    Localizations.localeOf(context).languageCode == 'pt' ? pt : en;

enum _Section { finances, activity, payments, planning, data, settings, help }

class _Destination {
  const _Destination(this.section, this.icon, this.label, this.open,
      {this.description, this.glyph, this.pageKey, this.aliases = ''});

  final _Section section;
  final IconData icon;
  final String label;
  final VoidCallback open;
  final String? description;
  final String? glyph;
  final String? pageKey;
  final String aliases;
}

List<_Destination> _destinations(BuildContext context,
    {required bool useIndexedPages, bool windows = false}) {
  String copy(String pt, String en) => navigationCopy(context, pt, en);

  _Destination page(_Section section, String key, Widget Function() build,
      {String? label,
      String? glyph,
      String? description,
      String aliases = ''}) {
    final data = navBarIconsData[key]!;
    return _Destination(section, data.iconData, label ?? data.label.tr(), () {
      final state = pageNavigationFrameworkKey.currentState;
      if (useIndexedPages && state != null) {
        navigatorKey.currentState?.popUntil((route) => route.isFirst);
        state.changePage(data.navigationIndexedStackIndex);
      } else {
        pushRoute(context, build());
      }
    }, glyph: glyph, pageKey: key, aliases: aliases, description: description);
  }

  final pinned = mobileTabKeys();

  final destinations = [
    page(_Section.finances, 'home', () => const HomePage(),
        glyph: 'overview', aliases: 'panorama home dashboard'),
    page(_Section.finances, 'transactions', () => const TransactionsListPage(),
        label: windows
            ? copy('Lançamentos', 'Transactions')
            : mobileNavigationLabel(context, 'transactions'),
        glyph: 'ledger',
        aliases: 'transações transacao extrato transactions ledger'),
    if (windows)
      page(_Section.finances, 'accountDetails', () => EditWalletsPage(),
          glyph: 'wallet', aliases: 'carteiras saldo wallets'),
    _Destination(
      windows ? _Section.data : _Section.activity,
      Icons.add_rounded,
      windows
          ? copy('Criar conta, categoria ou meta',
              'Create an account, category, or goal')
          : copy('Novo item', 'New item'),
      () => openNavigationCreationMenu(context),
      glyph: 'new-entry',
      description: copy('Contas, categorias, orçamentos e outros',
          'Accounts, categories, budgets and more'),
      aliases: 'novo adicionar itens criar outros itens',
    ),
    _Destination(
      windows ? _Section.planning : _Section.activity,
      Icons.calendar_today_outlined,
      'calendar'.tr(),
      () => _openCalendarLedger(context),
      description:
          copy('Ver os lançamentos de um dia', 'View entries for a day'),
      aliases: 'data dia extrato date day ledger',
    ),
    if (appStateSettings['showBillSplitterShortcut'] == true)
      _Destination(
          windows ? _Section.data : _Section.activity,
          Icons.call_split_rounded,
          'bill-splitter'.tr(),
          () => pushRoute(context, BillSplitter())),
    if (notificationsGlobalEnabled)
      page(windows ? _Section.settings : _Section.activity, 'notifications',
          () => NotificationsPage()),
    page(windows ? _Section.finances : _Section.planning, 'allSpending',
        () => WalletDetailsPage(wallet: null),
        label: copy('Resumo de gastos', 'Spending summary'),
        glyph: 'ledger',
        aliases: 'todos os gastos relatórios spending reports'),
    page(_Section.planning, 'budgets',
        () => BudgetsListPage(enableBackButton: true),
        glyph: 'budgets'),
    page(_Section.planning, 'goals', () => ObjectivesListPage(backButton: true),
        glyph: 'savings'),
    page(windows ? _Section.planning : _Section.payments, 'scheduled',
        () => UpcomingOverdueTransactions(overdueTransactions: null),
        label:
            windows ? copy('Pagamentos agendados', 'Scheduled payments') : null,
        glyph: 'receipt-check',
        aliases:
            'agendado por vir atrasados vencimentos boletos upcoming overdue'),
    _Destination(
        windows ? _Section.planning : _Section.payments,
        Icons.receipt_long_outlined,
        copy('Parcelamentos', 'Installments'),
        () => pushRoute(context, const InstallmentsPage()),
        glyph: 'note',
        aliases: 'parcela parcelas parcelar installment'),
    page(_Section.planning, 'investments', () => const InvestmentsPage(),
        label: copy('Investimentos', 'Investments'),
        glyph: 'investments',
        aliases: 'juros compostos simulação carteira investimentos'),
    page(windows ? _Section.planning : _Section.payments, 'subscriptions',
        () => SubscriptionsPage(),
        glyph: 'subscriptions'),
    page(windows ? _Section.planning : _Section.payments, 'loans',
        () => CreditDebtTransactions(isCredit: null),
        glyph: 'loan'),
    if (!windows)
      page(_Section.data, 'accountDetails', () => EditWalletsPage(),
          glyph: 'wallet'),
    if (useIndexedPages || pinned.contains('budgets'))
      page(_Section.planning, 'budgetDetails', () => EditBudgetPage(),
          label: windows
              ? copy('Gerenciar orçamentos', 'Manage budgets')
              : 'edit-budgets'.tr(),
          aliases: 'editar orçamento'),
    if (useIndexedPages)
      page(_Section.planning, 'goalsDetails',
          () => EditObjectivesPage(objectiveType: ObjectiveType.goal),
          label: windows
              ? copy('Gerenciar metas', 'Manage goals')
              : navBarIconsData['goalsDetails']!.labelLong.tr(),
          aliases: 'editar objetivos'),
    page(windows ? _Section.finances : _Section.data, 'categoriesDetails',
        () => EditCategoriesPage(),
        aliases: 'classificação subcategorias'),
    page(_Section.data, 'titlesDetails', () => EditAssociatedTitlesPage(),
        label: copy('Regras por título', 'Associated titles'),
        aliases: 'nomes renomear equivalentes'),
    _Destination(_Section.data, Icons.file_upload_outlined,
        copy('Importar dados', 'Import data'), () => openLumeStudio(context, 1),
        glyph: 'import', aliases: 'csv histórico sqlite migração importação'),
    _Destination(
      _Section.data,
      Icons.storage_outlined,
      copy('Backup e sincronização', 'Backup and sync'),
      () => openLumeStudio(context, 3),
      glyph: 'backup',
      aliases: 'backups dados restauração servidor google drive cópia',
    ),
    if (hasAndroidPanels)
      _Destination(
        _Section.settings,
        Icons.widgets_outlined,
        copy('Widgets do Android', 'Android widgets'),
        () => pushRoute(context, const WidgetSettingsPage()),
        aliases: 'tela inicial atalhos personalizar widgets',
      ),
    _Destination(
      _Section.settings,
      Icons.dashboard_customize_outlined,
      copy('Editar início', 'Customize home'),
      () => pushRoute(context, const EditHomePage()),
      aliases: 'painel cartões gráficos dashboard',
    ),
    _Destination(
      _Section.settings,
      Icons.palette_outlined,
      copy('Aparência', 'Appearance'),
      () => openLumeStudio(context, 2),
      glyph: 'appearance',
      description:
          copy('Temas, ícones e superfícies', 'Themes, icons and surfaces'),
      aliases: 'tema cores modo escuro amoled',
    ),
    _Destination(
      _Section.settings,
      Icons.view_week_outlined,
      copy('Barra de navegação', 'Navigation bar'),
      () => openMobileNavigationSettings(context),
      glyph: 'destinations',
      description: copy('Abas e gestos para telas compactas',
          'Tabs and gestures for compact screens'),
      aliases: 'abas ordem deslizar hotbar',
    ),
    if (supportsSmartSync &&
        Theme.of(context).platform == TargetPlatform.android)
      _Destination(
        _Section.data,
        Icons.notifications_active_outlined,
        'Centavento Smart Sync',
        () => pushRoute(context, SmartSyncPage(controller: smartSync)),
        glyph: 'receipt-check',
        description: copy('Revisar notificações dos bancos autorizados',
            'Review notifications from authorized banks'),
        aliases: 'sync automático bancos notificações revisar',
      ),
    if (isPlayEdition)
      _Destination(
        _Section.help,
        Icons.workspace_premium_outlined,
        'Planos do Centavento',
        () => pushRoute(context, const PremiumPage()),
        description: isPlanPreview
            ? 'Testar Grátis e Plus sem cobrança'
            : 'Comparar planos e restaurar compras',
        aliases: 'pro plus grátis compra restaurar planos',
      ),
    page(_Section.settings, 'settings',
        () => SettingsPageFramework(key: settingsPageFrameworkStateKey),
        description: copy('Idioma, notificações e preferências',
            'Language, notifications and preferences'),
        aliases: 'preferências ajustes'),
    if (appStateSettings['showFAQAndHelpLink'] == true)
      _Destination(_Section.help, Icons.play_circle_outline_rounded,
          copy('Rever tour', 'Replay tour'), () => replayTour(context),
          aliases: 'tutorial introdução primeiros passos ajuda'),
    page(_Section.help, 'about', () => AboutPage(),
        label: windows
            ? copy('Sobre o Centavento', 'About Centavento')
            : 'about-app'.tr(namedArgs: {'app': globalAppName}),
        aliases: 'versão licenças código fonte GPL créditos'),
    if (appStateSettings['showFAQAndHelpLink'] == true)
      _Destination(
          _Section.help,
          Icons.help_outline_rounded,
          copy('Manual do aplicativo', 'App guide'),
          () => pushRoute(context, const CentaventoGuide()),
          aliases: 'ajuda documentação guia faq'),
  ];
  if (windows || useIndexedPages) return destinations;
  return destinations
      .where((item) => !pinned.contains(item.pageKey))
      .toList(growable: false);
}

Future<void> _openCalendarLedger(BuildContext context) async {
  final day = await showCustomDatePicker(
    context,
    DateTime.now(),
    helpText: navigationCopy(context, 'Escolha uma data', 'Choose a day'),
    confirmText: navigationCopy(context, 'Ver lançamentos', 'View entries'),
  );
  if (day == null || !context.mounted) return;
  await pushRoute(
    context,
    TransactionsSearchPage(
      initialFilters:
          SearchFilters(dateTimeRange: DateTimeRange(start: day, end: day)),
    ),
  );
}

bool _directoryOpen = false;

Future<void> openDestinationDirectory(BuildContext context) async {
  if (_directoryOpen || lockAppWaitForRestart == true) return;
  final routeContext = navigatorKey.currentContext ?? context;
  final windows =
      !kIsWeb && Theme.of(routeContext).platform == TargetPlatform.windows;
  final items =
      _destinations(routeContext, useIndexedPages: true, windows: windows);
  _Destination? destination;
  _directoryOpen = true;
  try {
    destination = await showDialog<_Destination>(
      context: routeContext,
      useRootNavigator: false,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxWidth: windows ? 610 : 570, maxHeight: 640),
          child: windows
              ? _WindowsDirectory(
                  items: items,
                  onSelected: (item) => Navigator.of(context).pop(item),
                )
              : _Directory(
                  items: items,
                  autofocus: true,
                  onSelected: (item) => Navigator.of(context).pop(item),
                ),
        ),
      ),
    );
  } finally {
    _directoryOpen = false;
  }
  if (routeContext.mounted) destination?.open();
}

class DestinationDirectory extends StatelessWidget {
  const DestinationDirectory({super.key, required this.scrollController});
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    return _Directory(
      items: _destinations(context, useIndexedPages: false),
      scrollController: scrollController,
      onSelected: (item) => item.open(),
      end: lumeCloudEnabled
          ? GoogleAccountLoginButton(key: settingsGoogleAccountLoginButtonKey)
          : null,
    );
  }
}

String menuSearchText(String value) {
  const accents = {
    '[áàâäã]': 'a',
    '[éèêë]': 'e',
    '[íìîï]': 'i',
    '[óòôöõ]': 'o',
    '[úùûü]': 'u',
    'ç': 'c',
    'ñ': 'n'
  };
  return accents.entries.fold(value.toLowerCase(),
      (text, pair) => text.replaceAll(RegExp(pair.key), pair.value));
}

List<_Destination> _rankDestinations(
  List<_Destination> ordered,
  String input,
  String Function(_Section) labelFor,
) {
  final query = menuSearchText(input.trim());
  if (query.isEmpty) return ordered;
  final terms = query.split(RegExp(r'\s+'));
  final scored = <({int rank, int order, _Destination item})>[];
  for (final (index, item) in ordered.indexed) {
    final title = menuSearchText(item.label);
    final aliases = menuSearchText(item.aliases);
    final other = menuSearchText([
      labelFor(item.section),
      item.description,
      aliases
    ].whereType<String>().join(' '));
    if (terms.every('$title $other'.contains)) {
      final rank = title == query
          ? 0
          : title.startsWith(query)
              ? 1
              : terms.every(title.contains)
                  ? 2
                  : aliases.split(' ').contains(query)
                      ? 3
                      : 4;
      scored.add((rank: rank, order: index, item: item));
    }
  }
  scored.sort((a, b) {
    final priority = a.rank.compareTo(b.rank);
    return priority == 0 ? a.order.compareTo(b.order) : priority;
  });
  return [for (final result in scored) result.item];
}

class _WindowsDirectory extends StatefulWidget {
  const _WindowsDirectory({required this.items, required this.onSelected});

  final List<_Destination> items;
  final ValueChanged<_Destination> onSelected;

  @override
  State<_WindowsDirectory> createState() => _WindowsDirectoryState();
}

class _WindowsDirectoryState extends State<_WindowsDirectory> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final _searchFocus = FocusNode(onKeyEvent: _onSearchKey);
  final _rowKeys = <_Destination, GlobalKey>{};
  int _selected = 0;

  @override
  void dispose() {
    _searchFocus.dispose();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  String _labelFor(_Section section) => switch (section) {
        _Section.finances => navigationCopy(context, 'Finanças', 'Finance'),
        _Section.payments ||
        _Section.planning =>
          navigationCopy(context, 'Planejamento', 'Planning'),
        _Section.activity ||
        _Section.data =>
          navigationCopy(context, 'Ferramentas', 'Tools'),
        _Section.help ||
        _Section.settings =>
          navigationCopy(context, 'Preferências', 'Preferences'),
      };

  List<_Destination> get _results => _rankDestinations([
        for (final section in _Section.values)
          ...widget.items.where((item) => item.section == section),
      ], _input.text, _labelFor);

  KeyEventResult _onSearchKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      final results = _results;
      if (event is KeyDownEvent && _selected < results.length) {
        widget.onSelected(results[_selected]);
      }
      return KeyEventResult.handled;
    }
    final offset = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    if (offset == 0) return KeyEventResult.ignored;
    final results = _results;
    if (results.isEmpty) return KeyEventResult.ignored;
    var next = _selected + offset;
    if (next < 0) next = results.length - 1;
    if (next >= results.length) next = 0;
    setState(() => _selected = next);
    final target = _rowKeys[results[next]]?.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(target,
          alignmentPolicy: offset > 0
              ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
              : ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    }
    return KeyEventResult.handled;
  }

  void _searchChanged(String _) {
    setState(() => _selected = 0);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final results = _results;
    final searching = _input.text.trim().isNotEmpty;
    final enabled = results.isNotEmpty;
    final grouped = <String, List<_Destination>>{};
    for (final result in results) {
      final group = searching
          ? navigationCopy(context, 'Resultados', 'Results')
          : _labelFor(result.section);
      grouped.putIfAbsent(group, () => []).add(result);
    }
    final searchLabel =
        navigationCopy(context, 'Buscar no aplicativo', 'Search the app');
    return LayoutBuilder(builder: (context, constraints) {
      final showShortcuts = constraints.maxHeight >= 380 &&
          constraints.maxWidth >= 360 &&
          MediaQuery.textScalerOf(context).scale(14) <= 21;
      return FocusTraversalGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 8, 5),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        navigationCopy(context, 'Ir para', 'Go to'),
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'close'.tr(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
              child: TextField(
                controller: _input,
                focusNode: _searchFocus,
                autofocus: true,
                textInputAction: TextInputAction.search,
                autocorrect: false,
                decoration: centaventoSearchDecoration(
                  searchLabel,
                  onClear: searching
                      ? () {
                          _input.clear();
                          _searchChanged('');
                          _searchFocus.requestFocus();
                        }
                      : null,
                  clearLabel:
                      navigationCopy(context, 'Limpar busca', 'Clear search'),
                ),
                onChanged: _searchChanged,
                onSubmitted: (_) {
                  if (enabled) widget.onSelected(results[_selected]);
                },
              ),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Expanded(
              child: Scrollbar(
                controller: _scroll,
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 14),
                  child: enabled
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final group in grouped.entries) ...[
                              Padding(
                                padding: const EdgeInsetsDirectional.fromSTEB(
                                    8, 9, 8, 3),
                                child: Semantics(
                                  header: true,
                                  child: Text(group.key,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                              color: colors.onSurfaceVariant)),
                                ),
                              ),
                              for (final item in group.value)
                                _DestinationRow(
                                  key:
                                      _rowKeys.putIfAbsent(item, GlobalKey.new),
                                  item: item,
                                  selected: results[_selected] == item,
                                  onTap: () => widget.onSelected(item),
                                ),
                            ],
                          ],
                        )
                      : Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: 24, horizontal: 8),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(navigationCopy(
                                context,
                                'Nenhum destino encontrado',
                                'No matching destinations')),
                          ),
                        ),
                ),
              ),
            ),
            if (showShortcuts) ...[
              Divider(height: 1, color: colors.outlineVariant),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 9, 20, 10),
                child: Text(
                  navigationCopy(
                      context,
                      'Setas para navegar · Enter para abrir · Esc para fechar',
                      'Arrow keys to navigate · Enter to open · Esc to close'),
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ),
            ],
          ],
        ),
      );
    });
  }
}

class _DestinationRow extends StatelessWidget {
  const _DestinationRow({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _Destination item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final description = item.description;
    final iconColor =
        selected ? colors.primary : _menuTint(colors, item.section);
    final radius = centaventoInputRadius(context);
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: radius),
        contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
        minLeadingWidth: 36,
        selected: selected,
        selectedTileColor: colors.primary.withOpacity(.10),
        focusColor: colors.primary.withOpacity(.16),
        leading: CentaventoIconBadge(
          size: 36,
          color: iconColor,
          selected: selected,
          child: item.glyph == null
              ? Icon(item.icon, size: 20, color: iconColor)
              : CentaventoGlyph(
                  name: item.glyph!,
                  fallback: item.icon,
                  size: 21,
                  color: iconColor,
                ),
        ),
        title: Text(item.label,
            style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
        subtitle: description != null &&
                appStateSettings['showExtraInfoText'] != false
            ? Text(description,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant))
            : null,
        trailing: Icon(
          Icons.chevron_right_rounded,
          size: 20,
          color: selected ? colors.primary : colors.onSurfaceVariant,
        ),
        onTap: onTap,
      ),
    );
  }
}

class _Directory extends StatefulWidget {
  const _Directory(
      {required this.items,
      required this.onSelected,
      this.autofocus = false,
      this.scrollController,
      this.end});

  final List<_Destination> items;
  final ValueChanged<_Destination> onSelected;
  final bool autofocus;
  final ScrollController? scrollController;
  final Widget? end;

  @override
  State<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends State<_Directory> {
  final _input = TextEditingController();
  final _dialogScroll = ScrollController();
  ScrollController get _scroll => widget.scrollController ?? _dialogScroll;
  String _query = '';

  @override
  void dispose() {
    _dialogScroll.dispose();
    _input.dispose();
    super.dispose();
  }

  String sectionTitle(BuildContext context, _Section section) =>
      switch (section) {
        _Section.finances => navigationCopy(context, 'Finanças', 'Finance'),
        _Section.activity => navigationCopy(context, 'Dia a dia', 'Everyday'),
        _Section.payments => navigationCopy(context, 'Pagamentos', 'Payments'),
        _Section.planning =>
          navigationCopy(context, 'Planejamento', 'Planning'),
        _Section.data => navigationCopy(
            context, 'Organização e dados', 'Organization and data'),
        _Section.settings =>
          navigationCopy(context, 'Personalização', 'Personalization'),
        _Section.help =>
          navigationCopy(context, 'Ajuda e conta', 'Help and account'),
      };

  void _search(String value) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _query = value);
  }

  void _select(_Destination item) {
    FocusScope.of(context).unfocus();
    widget.onSelected(item);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDialog = widget.autofocus;
    final searching = _query.trim().isNotEmpty;
    final entries = _rankDestinations(
        widget.items, _query, (section) => sectionTitle(context, section));
    final query = menuSearchText(_query.trim());
    if (searching &&
        entries.isNotEmpty &&
        menuSearchText(entries.first.label) == query) {
      entries.removeWhere((item) => menuSearchText(item.label) != query);
    }

    // Only promote tools that are not already pinned to the bottom bar.
    final shortcuts = <_Destination>[];
    _Destination? settings;
    if (!searching && !isDialog) {
      for (final key in [
        'accountDetails',
        'categoriesDetails',
        'scheduled',
        'goals'
      ]) {
        shortcuts.addAll(entries.where((item) => item.pageKey == key));
      }
      settings =
          entries.where((item) => item.pageKey == 'settings').firstOrNull;
    }
    final groups = <String, List<_Destination>>{};
    if (searching) {
      if (entries.isNotEmpty) {
        groups[navigationCopy(context, 'Resultados', 'Results')] = entries;
      }
    } else {
      for (final section in _Section.values) {
        final items = entries
            .where((item) =>
                item.section == section &&
                !shortcuts.contains(item) &&
                item != settings)
            .toList();
        if (items.isNotEmpty) groups[sectionTitle(context, section)] = items;
      }
    }

    return SafeArea(
      left: false,
      right: false,
      bottom: !isDialog,
      child: FocusTraversalGroup(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 12, 8),
              child: Row(
                children: [
                  const CentaventoLogo(size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isDialog
                          ? navigationCopy(context, 'Explorar', 'Explore')
                          : 'more'.tr(),
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (settings != null)
                    IconButton(
                      tooltip: settings.label,
                      onPressed: () => _select(settings!),
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  if (isDialog)
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'close'.tr(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
              child: TextField(
                controller: _input,
                autofocus: isDialog,
                autocorrect: false,
                textInputAction: TextInputAction.search,
                decoration: centaventoSearchDecoration(
                  MediaQuery.sizeOf(context).width <
                          130 + MediaQuery.textScalerOf(context).scale(160)
                      ? navigationCopy(context, 'Buscar', 'Search')
                      : navigationCopy(
                          context, 'Buscar no menu', 'Search menu'),
                  onClear: _query.isNotEmpty
                      ? () {
                          _input.clear();
                          _search('');
                        }
                      : null,
                  clearLabel:
                      navigationCopy(context, 'Limpar busca', 'Clear search'),
                ),
                onChanged: _search,
                onSubmitted: (_) {
                  if (_query.trim().isNotEmpty && entries.isNotEmpty) {
                    _select(entries.first);
                  }
                },
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  controller: _scroll,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
                  child: Align(
                    alignment: AlignmentDirectional.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1060),
                      child: entries.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 32),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(navigationCopy(
                                    context,
                                    'Nenhuma ferramenta encontrada',
                                    'No matching tools')),
                              ),
                            )
                          : Wrap(
                              spacing: 16,
                              runSpacing: 20,
                              children: [
                                if (shortcuts.isNotEmpty)
                                  _QuickTools(
                                      items: shortcuts, onSelected: _select),
                                for (final group in groups.entries)
                                  SizedBox(
                                    width: !searching &&
                                            constraints.maxWidth >= 680 &&
                                            MediaQuery.textScalerOf(context)
                                                    .scale(14) <=
                                                20
                                        ? (constraints.maxWidth.clamp(0, 1092) -
                                                48) /
                                            2
                                        : double.infinity,
                                    child: _DestinationGroup(
                                      label: group.key,
                                      items: group.value,
                                      onSelected: _select,
                                    ),
                                  ),
                                if (widget.end != null && _query.trim().isEmpty)
                                  widget.end!,
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _menuTint(ColorScheme colors, _Section section) {
  final dark = colors.brightness == Brightness.dark;
  return switch (section) {
    _Section.payments =>
      dark ? const Color(0xffffbf81) : const Color(0xff9b4d11),
    _Section.data => dark ? const Color(0xffaebfff) : const Color(0xff3955a3),
    _Section.planning =>
      dark ? const Color(0xffd0afff) : const Color(0xff74469b),
    _ => colors.primary,
  };
}

class _QuickTools extends StatelessWidget {
  const _QuickTools({required this.items, required this.onSelected});

  final List<_Destination> items;
  final ValueChanged<_Destination> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Color tint(_Destination item) => item.pageKey == 'accountDetails'
        ? theme.colorScheme.primary
        : _menuTint(theme.colorScheme, item.section);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final minWidth = MediaQuery.textScalerOf(context).scale(12) * 6;
      final count = width >= items.length * minWidth
          ? items.length
          : width >= minWidth * 2
              ? 2
              : 1;
      return Wrap(
        runSpacing: 6,
        children: [
          for (final item in items)
            SizedBox(
              width: width / count,
              child: Semantics(
                button: true,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: centaventoInputRadius(context),
                    onTap: () => onSelected(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(children: [
                        CentaventoIconBadge(
                          color: tint(item),
                          size: 48,
                          child: item.glyph == null
                              ? Icon(item.icon, color: tint(item), size: 24)
                              : CentaventoGlyph(
                                  name: item.glyph!,
                                  fallback: item.icon,
                                  color: tint(item),
                                  size: 24),
                        ),
                        const SizedBox(height: 7),
                        Text(item.label,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w600, letterSpacing: 0)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}

class _DestinationGroup extends StatelessWidget {
  const _DestinationGroup(
      {required this.label, required this.items, required this.onSelected});

  final String label;
  final List<_Destination> items;
  final ValueChanged<_Destination> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(0, 2, 0, 7),
          child: Semantics(
              header: true,
              child: Text(label,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ))),
        ),
        Material(
          color: scheme.surfaceContainerLow,
          shape: theme.cardTheme.shape,
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Column(
              children: [
                for (final (index, item) in items.indexed) ...[
                  if (index > 0)
                    Divider(
                        indent: 62,
                        endIndent: 12,
                        height: 1,
                        color: scheme.outlineVariant.withOpacity(.55)),
                  _DestinationRow(
                    item: item,
                    selected: false,
                    onTap: () => onSelected(item),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
