part of 'android_widgets.dart';

String _copy(BuildContext context, String pt, String en) =>
    Localizations.localeOf(context).languageCode == 'en' ? en : pt;
String _label(BuildContext context, PanelKind k) => _copy(context, k.pt, k.en);
const _icons = {
  PanelKind.Quick: Icons.add_rounded,
  PanelKind.Balance: Icons.account_balance_wallet_outlined,
  PanelKind.Budget: Icons.pie_chart_outline,
  PanelKind.Due: Icons.today_outlined,
  PanelKind.Flow: Icons.bar_chart_rounded,
  PanelKind.Review: Icons.inbox_outlined,
  PanelKind.Next: Icons.date_range_outlined,
  PanelKind.Late: Icons.error_outline,
  PanelKind.Today: Icons.receipt_long_outlined,
};
const _sizes = {
  PanelKind.Quick: '1×1 – 4×1',
  PanelKind.Balance: '2×1 – 4×2',
  PanelKind.Budget: '2×2 – 4×2',
  PanelKind.Due: '3×2 – 4×3',
  PanelKind.Flow: '3×2 – 5×2',
  PanelKind.Review: '2×1 – 4×1',
  PanelKind.Next: '2×2 – 4×3',
  PanelKind.Late: '2×1 – 4×3',
  PanelKind.Today: '2×1 – 4×2',
};

class WidgetSettingsPage extends StatefulWidget {
  const WidgetSettingsPage({super.key});
  @override
  State<WidgetSettingsPage> createState() => _WidgetSettingsPageState();
}

class _WidgetSettingsPageState extends State<WidgetSettingsPage>
    with WidgetsBindingObserver {
  List<_Panel> installed = [];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    panelsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    panelsChanged.removeListener(_load);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final items = await _installed();
      if (mounted) setState(() => installed = items);
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  Future<void> _pin(PanelKind kind) async {
    var accepted = false;
    try {
      accepted =
          await panelChannel.invokeMethod<bool>('pin', {'kind': kind.name}) ??
              false;
    } on PlatformException {
      accepted = false;
    } on MissingPluginException {
      accepted = false;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(accepted
            ? _copy(
                context,
                'Confirme no Android e toque no widget para configurar.',
                'Confirm in Android and tap the widget to set it up.')
            : _copy(
                context,
                'Na tela inicial, pressione uma área vazia e abra Widgets → Centavento.',
                'Long press an empty area on the home screen and open Widgets → Centavento.'))));
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wallets = context.watch<AllWallets>();
    return Scaffold(
      appBar: AppBar(
          title: Text(_copy(context, 'Widgets do Android', 'Android widgets'))),
      body: SafeArea(
          child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Text(_copy(
                        context,
                        'Os widgets acompanham a cor de destaque do app. Toque em um deles na tela inicial para escolher quais dados mostrar.',
                        'Widgets follow the app accent. Tap one on the home screen to choose what to show.')),
                    if (_locked)
                      Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(_copy(
                              context,
                              'O bloqueio do app mantém os dados ocultos.',
                              'App lock keeps your data hidden.'))),
                    if (installed.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Text(
                          _copy(context, 'Na tela inicial',
                              'On your home screen'),
                          style: theme.textTheme.titleMedium),
                      for (final p in installed)
                        ListTile(
                            leading: Icon(_icons[p.kind],
                                color: theme.colorScheme.primary),
                            title: Text(_label(context, p.kind)),
                            subtitle: Text([
                              '#${p.id}',
                              if (p.kind.account &&
                                  wallets.indexedByPk[p.ref] != null)
                                wallets.indexedByPk[p.ref]!.name,
                              if (!p.configured && p.kind != PanelKind.Quick)
                                _copy(context, 'Configurar', 'Set up')
                              else if (p.kind != PanelKind.Quick)
                                p.show && !_locked
                                    ? _copy(context, 'Visível', 'Visible')
                                    : _copy(context, 'Oculto', 'Hidden')
                            ].join(' · ')),
                            trailing: const Icon(Icons.tune),
                            onTap: () async {
                              await pushRoute(
                                  context, _ConfigurePanel(panel: p));
                              if (mounted) await _load();
                            }),
                    ],
                    const SizedBox(height: 24),
                    Text(_copy(context, 'Adicionar widget', 'Add a widget'),
                        style: theme.textTheme.titleMedium),
                    for (final kind in PanelKind.values)
                      ListTile(
                          leading: Icon(_icons[kind],
                              color: theme.colorScheme.primary),
                          title: Text(_label(context, kind)),
                          subtitle: Text(_sizes[kind]!),
                          trailing: const Icon(Icons.add_circle_outline),
                          onTap: () => _pin(kind)),
                  ]))),
    );
  }
}

class _ConfigurePanel extends StatefulWidget {
  const _ConfigurePanel({required this.panel});
  final _Panel panel;
  @override
  State<_ConfigurePanel> createState() => _ConfigurePanelState();
}

class _ConfigurePanelState extends State<_ConfigurePanel> {
  late final kind = widget.panel.kind;
  late String quick = widget.panel.quick;
  late String ref = widget.panel.ref;
  late bool show = widget.panel.show && !_locked;
  late final choices = database.watchAllBudgets(hideArchived: true);
  bool saving = false;
  Future<void> _save(String selection) async {
    setState(() => saving = true);
    try {
      final ok = await panelChannel.invokeMethod<bool>('configure', {
        'id': widget.panel.id,
        'ref': selection,
        'quick':
            quick == 'transfer' && !_canTransfer(context.read<AllWallets>())
                ? 'expense'
                : quick,
        'show': !_locked && show,
      });
      if (!mounted) return;
      if (ok == true) {
        panelsChanged.value++;
        Navigator.of(context).pop();
        return;
      }
    } on PlatformException {/* Failed or removed while editing. */}
    if (!mounted) return;
    setState(() => saving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_copy(
            context,
            'Confira se o widget ainda está na tela inicial.',
            'Check that the widget is still on your home screen.'))));
  }

  @override
  Widget build(BuildContext context) {
    final wallets = context.watch<AllWallets>();
    final isBudget = kind == PanelKind.Budget;
    final shortcut = kind == PanelKind.Quick;
    final transfer = _canTransfer(wallets);
    final theme = Theme.of(context);
    final title = _label(context, kind);
    String t(String pt, String en) => _copy(context, pt, en);
    return Scaffold(
      appBar: AppBar(title: Text(t('Configurar widget', 'Set up widget'))),
      body: SafeArea(
          child: StreamBuilder<List<Budget>>(
              stream: isBudget ? choices : null,
              builder: (context, snapshot) {
                if (isBudget && !snapshot.hasData && !snapshot.hasError)
                  return const Center(child: CircularProgressIndicator());
                final items = <String, String>{
                  if (isBudget)
                    for (final b in snapshot.data ?? const <Budget>[])
                      if (!b.income) b.budgetPk: b.name,
                  if (kind.account)
                    for (final w in wallets.list) w.walletPk: w.name,
                };
                final needsRef = kind.account || isBudget;
                final fallback = kind.account
                    ? appStateSettings['selectedWalletPk'] as String?
                    : null;
                final selected = items.containsKey(ref)
                    ? ref
                    : ref.isNotEmpty
                        ? null
                        : items.containsKey(fallback)
                            ? fallback
                            : items.keys.firstOrNull;
                final enabled = !saving && (!needsRef || selected != null);
                return ListView(padding: const EdgeInsets.all(20), children: [
                  Card(
                      child: ListTile(
                          leading: Icon(_icons[kind],
                              color: theme.colorScheme.primary),
                          title: Text(title),
                          subtitle: Text(_sizes[kind]!))),
                  const SizedBox(height: 16),
                  if (needsRef && items.isNotEmpty)
                    DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                            labelText: isBudget
                                ? t('Orçamento', 'Budget')
                                : t('Conta', 'Account')),
                        value: selected,
                        isExpanded: true,
                        items: [
                          for (final e in items.entries)
                            DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value,
                                    overflow: TextOverflow.ellipsis))
                        ],
                        onChanged: (value) =>
                            setState(() => ref = value ?? '')),
                  if (isBudget && items.isEmpty)
                    OutlinedButton(
                        onPressed: () => pushRoute(context,
                            const BudgetsListPage(enableBackButton: true)),
                        child: Text(t('Criar orçamento de despesa',
                            'Create expense budget'))),
                  if (shortcut) ...[
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                        isExpanded: true,
                        decoration: InputDecoration(
                            labelText: t('Ação em 1×1', '1×1 shortcut')),
                        value: quick == 'transfer' && !transfer
                            ? 'expense'
                            : quick,
                        items: [
                          DropdownMenuItem(
                              value: 'expense',
                              child: Text(t('Despesa', 'Expense'))),
                          DropdownMenuItem(
                              value: 'income',
                              child: Text(t('Receita', 'Income'))),
                          if (transfer)
                            DropdownMenuItem(
                                value: 'transfer',
                                child: Text(t('Transferir', 'Transfer'))),
                        ],
                        onChanged: (v) =>
                            setState(() => quick = v ?? 'expense')),
                  ] else ...[
                    if (kind == PanelKind.Next)
                      Text(t(
                          'Do primeiro ao último dia do próximo mês. Apenas lançamentos pendentes.',
                          'Pending entries from the first to the last day of next month.')),
                    if (kind == PanelKind.Due)
                      Text(t(
                          'Despesas atrasadas e dos próximos sete dias, incluindo hoje.',
                          'Overdue expenses and the next seven days, including today.')),
                    const SizedBox(height: 12),
                    SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: show && !_locked,
                        title: Text(t('Exibir dados na tela inicial',
                            'Show data on home screen')),
                        subtitle: Text(_locked
                            ? t('O bloqueio do app mantém os dados ocultos.',
                                'App lock keeps data hidden.')
                            : t('Quem vir a tela poderá ler o resumo.',
                                'Anyone who sees the screen can read this summary.')),
                        onChanged:
                            _locked ? null : (v) => setState(() => show = v)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                      onPressed: enabled ? () => _save(selected ?? '') : null,
                      child: Text(t('Salvar', 'Save'))),
                ]);
              })),
    );
  }
}
