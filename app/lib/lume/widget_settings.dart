part of 'android_widgets.dart';

String _copy(BuildContext context, String pt, String en) =>
    Localizations.localeOf(context).languageCode == 'en' ? en : pt;
String _label(BuildContext context, PanelKind k) => _copy(context, k.pt, k.en);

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
    playAccess.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    panelsChanged.removeListener(_load);
    playAccess.removeListener(_load);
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

  Future<void> _pin(PanelKind kind, String grid) async {
    if (!canPinGrid(kind, grid, plus: _hasPlus)) return _plans(context);
    var accepted = false;
    try {
      accepted = await panelChannel
              .invokeMethod<bool>('pin', {'kind': kind.name, 'grid': grid}) ??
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
    String t(String pt, String en) => _copy(context, pt, en);
    final wallets = context.watch<AllWallets>();
    final plus = _hasPlus;
    final colors = theme.colorScheme;
    Widget tile(_Panel p) {
      final kind = p.kind;
      final locked = !p.allowed;
      final style = plus ? p.style : WidgetStyle();
      final palette =
          style.colors(style.follow ? widgetPalette(context) : null);
      final subtitle = [
        if (p.grid.isNotEmpty) gridLabel(p.grid),
        '#${p.id}',
        if (!locked && kind.account && wallets.indexedByPk[p.ref] != null)
          wallets.indexedByPk[p.ref]!.name,
        if (locked)
          t('Pausado', 'Paused')
        else if (!p.configured)
          t('Configurar', 'Set up')
        else if (kind != PanelKind.Quick)
          p.show && !_locked ? t('Visível', 'Visible') : t('Oculto', 'Hidden'),
      ].join(' · ');
      return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          color: colors.surfaceContainerLow,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      gradient: LinearGradient(
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                          colors: [palette.base, palette.tint])),
                  child: Icon(style.icon(kind), color: palette.accent)),
              title: Text(_label(context, kind),
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
              subtitle: Text(subtitle),
              trailing: locked
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(16)),
                      child: Text('Plus',
                          style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.onPrimaryContainer,
                              fontWeight: FontWeight.bold)))
                  : Icon(Icons.tune_rounded, color: colors.primary),
              onTap: () async {
                if (!p.allowed) return _plans(context);
                await pushRoute(context, _ConfigurePanel(panel: p));
                if (mounted) await _load();
              }));
    }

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
                    Text(t('Escolha um widget', 'Choose a widget'),
                        style: theme.textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Text(
                        plus
                            ? t('Compare os tamanhos antes de adicionar. As prévias usam dados fictícios.',
                                'Compare sizes before adding. All previews use sample data.')
                            : t('O Saldo da conta principal é grátis. Confira as prévias do Plus com dados fictícios.',
                                'Balance is free for your main account. Explore Plus previews with sample data.'),
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: colors.onSurfaceVariant)),
                    if (_locked)
                      Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(t(
                              'O bloqueio do app mantém os dados ocultos.',
                              'App lock keeps your data hidden.'))),
                    if (installed.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      if (plus)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                                t('Dê dois toques no widget para editar. Se a tela inicial oferecer a opção Editar, mantenha o widget pressionado. Você também pode usar o botão de ajustes abaixo.',
                                    'Double-tap a widget to edit. If supported, hold it and choose Edit. You can also use the settings button below.'),
                                style: theme.textTheme.bodySmall)),
                      Text(t('Na tela inicial', 'On your home screen'),
                          style: theme.textTheme.titleMedium),
                      const SizedBox(height: 10),
                      for (final p in installed) tile(p),
                    ],
                    const SizedBox(height: 22),
                    _GalleryPanel(
                        key: const ValueKey(PanelKind.Balance),
                        kind: PanelKind.Balance,
                        plus: plus,
                        onPin: _pin),
                    const SizedBox(height: 18),
                    Text(t('Widgets do Plus', 'Plus widgets'),
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    for (final k
                        in PanelKind.values.where((k) => k.requiresPlus))
                      _GalleryPanel(
                          key: ValueKey(k), kind: k, plus: plus, onPin: _pin),
                  ]))),
    );
  }
}

class _GalleryPanel extends StatefulWidget {
  const _GalleryPanel(
      {super.key, required this.kind, required this.plus, required this.onPin});
  final PanelKind kind;
  final bool plus;
  final Future<void> Function(PanelKind, String) onPin;
  @override
  State<_GalleryPanel> createState() => _GalleryPanelState();
}

class _GalleryPanelState extends State<_GalleryPanel> {
  late final sizes = widgetGrids[widget.kind]!;
  late String grid = sizes[1];
  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    final locked = !widget.plus && kind.requiresPlus;
    final free = !widget.plus && !kind.requiresPlus;
    final current = free ? balanceGrid : grid;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    String t(String pt, String en) => _copy(context, pt, en);
    final style = WidgetStyle()..palette = defaultPanelPalette(kind);
    return Card(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
            side: BorderSide(color: c.outlineVariant.withOpacity(.52))),
        elevation: 0,
        color: c.surfaceContainerLow,
        margin: const EdgeInsets.only(bottom: 14),
        child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                      padding:
                          const EdgeInsets.only(left: 5, right: 5, bottom: 12),
                      child: Row(children: [
                        Expanded(
                            child: Text(_label(context, kind),
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold))),
                        const SizedBox(width: 6),
                        if (locked)
                          const Icon(Icons.lock_outline_rounded, size: 17),
                        const SizedBox(width: 4),
                        Text(free ? gridLabel(current) : 'Plus',
                            style: theme.textTheme.labelLarge
                                ?.copyWith(color: c.primary))
                      ])),
                  PanelSample(kind: kind, style: style, grid: current),
                  if (!free) ...[
                    const SizedBox(height: 8),
                    Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        children: [
                          for (final size in sizes)
                            ChoiceChip(
                                key: ValueKey('${kind.name}-$size'),
                                showCheckmark: false,
                                label: Text(gridLabel(size),
                                    textAlign: TextAlign.center),
                                selected: grid == size,
                                onSelected: (_) => setState(() => grid = size)),
                        ]),
                  ],
                  const SizedBox(height: 6),
                  if (locked)
                    TextButton.icon(
                        onPressed: () => _plans(context),
                        icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                        label: Text(t('Conhecer o Plus', 'Explore Plus'),
                            textAlign: TextAlign.center))
                  else
                    FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48)),
                        onPressed: () => widget.onPin(kind, current),
                        icon: const Icon(Icons.add_circle_outline_rounded),
                        label: Text(
                            t('Adicionar', 'Add') +
                                '  ·  ' +
                                gridLabel(current),
                            textAlign: TextAlign.center)),
                ])));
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
  late final style = WidgetStyle.from(widget.panel.style.toMap());
  late final choices =
      database.watchAllBudgets(hideArchived: true).map((rows) => {
            for (final b in rows)
              if (!b.income) b.budgetPk: b.name
          });
  late final goals = database
      .watchAllObjectives(objectiveType: ObjectiveType.goal, hideArchived: true)
      .map((rows) => {for (final g in rows) g.objectivePk: g.name});
  @override
  void initState() {
    super.initState();
    playAccess.addListener(_planChanged);
  }

  void _planChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    playAccess.removeListener(_planChanged);
    super.dispose();
  }

  bool saving = false;
  Future<void> _save(String selection) async {
    if (!widget.panel.allowed) return _plans(context);
    setState(() => saving = true);
    try {
      final ok = await panelChannel.invokeMethod<bool>('configure', {
        'id': widget.panel.id,
        'ref': selection,
        if (_hasPlus) 'style': style.toMap(),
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
    final plus = _hasPlus;
    final isGoal = kind == PanelKind.Goal;
    final isBudget = kind == PanelKind.Budget;
    final shortcut = kind == PanelKind.Quick;
    final transfer = _canTransfer(wallets);
    final theme = Theme.of(context);

    String t(String pt, String en) => _copy(context, pt, en);
    if (!widget.panel.allowed)
      return Scaffold(
          appBar: AppBar(title: Text(_label(context, kind))),
          body: Center(
              child: FilledButton(
                  onPressed: () => _plans(context),
                  child: Text(t('Conhecer o Plus', 'View Plus'),
                      textAlign: TextAlign.center))));
    return Scaffold(
      appBar: AppBar(title: Text(t('Configurar widget', 'Set up widget'))),
      body: SafeArea(
          child: StreamBuilder<Map<String, String>>(
              stream: isBudget
                  ? choices
                  : isGoal
                      ? goals
                      : null,
              builder: (context, snapshot) {
                if ((isBudget || isGoal) &&
                    !snapshot.hasData &&
                    !snapshot.hasError)
                  return const Center(child: CircularProgressIndicator());
                final items = <String, String>{
                  ...?snapshot.data,
                  if (kind.account)
                    for (final w in wallets.list) w.walletPk: w.name,
                };
                final needsRef = kind.account || isBudget || isGoal;
                final fallback = kind.account
                    ? appStateSettings['selectedWalletPk'] as String?
                    : null;
                final selected = !plus
                    ? (items.containsKey(fallback) ? fallback : null)
                    : items.containsKey(ref)
                        ? ref
                        : ref.isNotEmpty
                            ? null
                            : items.containsKey(fallback)
                                ? fallback
                                : items.keys.firstOrNull;
                final enabled = !saving && (!needsRef || selected != null);
                final preview =
                    Column(mainAxisSize: MainAxisSize.min, children: [
                  PanelSample(
                      kind: kind,
                      style: plus ? style : WidgetStyle(),
                      quickAction:
                          quick == 'transfer' && !transfer ? 'expense' : quick,
                      appColors:
                          plus && style.follow ? widgetPalette(context) : null,
                      grid:
                          widget.panel.grid.isEmpty ? null : widget.panel.grid,
                      name: items[selected]),
                  const SizedBox(height: 6),
                  Text(
                      t('Prévia com valores fictícios',
                          'Preview with sample amounts'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall),
                ]);
                final fields = <Widget>[
                  if (!plus)
                    Text(t('O Saldo usa a conta principal e o estilo padrão.',
                        'Balance uses your main account and the default style.')),
                  if (plus && needsRef && items.isNotEmpty)
                    DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                            labelText: isBudget
                                ? t('Orçamento', 'Budget')
                                : isGoal
                                    ? t('Meta', 'Goal')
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
                  if (isGoal && items.isEmpty)
                    OutlinedButton(
                        onPressed: () => pushRoute(context,
                            const ObjectivesListPage(backButton: true)),
                        child: Text(t('Criar uma meta', 'Create a goal'),
                            textAlign: TextAlign.center)),
                  if (isBudget && items.isEmpty)
                    OutlinedButton(
                        onPressed: () => pushRoute(context,
                            const BudgetsListPage(enableBackButton: true)),
                        child: Text(
                            t('Criar orçamento de despesa',
                                'Create expense budget'),
                            textAlign: TextAlign.center)),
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
                    if (kind.chart)
                      Text(t('Toque nas barras para alternar entre gastos e renda. Toque no valor para abrir o extrato do período.',
                          'Tap the bars to switch between expenses and income. Tap the total to see transactions for this period.')),
                    if (kind == PanelKind.Upcoming)
                      Text(t('Lançamentos pendentes a partir de hoje.',
                          'Pending entries from today onward.')),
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
                  if (plus)
                    WidgetDesigner(
                        kind: kind,
                        style: style,
                        appColors: style.follow ? widgetPalette(context) : null,
                        onChanged: () => setState(() {}))
                  else
                    TextButton.icon(
                        onPressed: () => _plans(context),
                        icon: const Icon(Icons.auto_awesome_outlined),
                        label: Text(
                            t('Personalizar com Plus', 'Customize with Plus'),
                            textAlign: TextAlign.center)),
                ];
                final save = FilledButton.icon(
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52)),
                    onPressed: enabled ? () => _save(selected ?? '') : null,
                    icon: const Icon(Icons.check_rounded),
                    label: Text(t('Salvar widget', 'Save widget'),
                        textAlign: TextAlign.center));
                return LayoutBuilder(builder: (context, box) {
                  const inset =
                      EdgeInsets.symmetric(horizontal: 18, vertical: 10);
                  if (box.maxHeight < 550 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.45) {
                    return ListView(padding: inset, children: [
                      preview,
                      const SizedBox(height: 16),
                      ...fields,
                      save
                    ]);
                  }
                  return Column(children: [
                    Padding(padding: inset, child: preview),
                    Expanded(child: ListView(padding: inset, children: fields)),
                    Padding(padding: inset, child: save),
                  ]);
                });
              })),
    );
  }
}
