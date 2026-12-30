part of 'smart_sync_page.dart';

class _PreferencesPage extends StatefulWidget {
  const _PreferencesPage(this.c);
  final SmartSyncController c;
  @override
  State<_PreferencesPage> createState() => _PreferencesPageState();
}

class _PreferencesPageState extends State<_PreferencesPage> {
  SmartSyncController get c => widget.c;

  Future<void> _clear() async {
    if (await _ask(
            context,
            'Limpar histórico local?',
            'Os dados de revisão do Smart Sync serão removidos. Os lançamentos já registrados permanecerão no extrato. Você perderá a opção de desfazer pelo histórico.',
            'Limpar histórico') &&
        mounted) {
      await c.clearHistory();
    }
  }

  Future<void> _test() async {
    await c.refresh();
    if (!mounted || c.error != null) return;
    final result = c.simulate();
    await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          actionsAlignment: MainAxisAlignment.center,
          actionsOverflowAlignment: OverflowBarAlignment.center,
              title: const Text('Diagnóstico local'),
              scrollable: true,
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              content: SizedBox(
                  width: 460,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.status.granted
                            ? 'Acesso permitido'
                            : 'Acesso não autorizado'),
                        Text(c.status.connected
                            ? 'Serviço conectado'
                            : 'Serviço desconectado'),
                        const SizedBox(height: 16),
                        _ItemTile(c, result),
                        const Text(
                            'Exemplo fictício, sem efeito no extrato. Para testar a entrega, confira uma notificação real de um app autorizado.'),
                      ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Fechar', textAlign: TextAlign.center))
              ],
            ));
  }

  Future<void> _configure() async {
    await _open<void>(context, _SetupPage(c));
    if (mounted) await c.refresh();
  }

  Future<void> _edit(_Section section) async {
    if (section == _Section.apps) {
      await c.loadApps();
      if (!mounted || c.error != null) return;
    }
    await _open<void>(context, _SectionPage(c, section));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final options = c.options;
        Widget section(_Section section, IconData icon, String description,
                {bool available = true}) =>
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon),
              title: Text(section.label),
              subtitle: Text(description),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: c.busy || !available ? null : () => _edit(section),
            );
        return Scaffold(
          appBar: AppBar(title: const Text('Preferências')),
          body: _Body(
              child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
                  children: [
                if (c.error != null) _Notice(c.error!, error: true),
                _Panel(
                    highlight: true,
                    child: Column(children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Smart Sync'),
                        subtitle: Text(options.enabled
                            ? 'Pausar interrompe a captura de novos avisos.'
                            : 'Configure a captura neste aparelho.'),
                        value: options.enabled,
                        onChanged: c.busy
                            ? null
                            : (enabled) async {
                                if (enabled) {
                                  await _configure();
                                } else {
                                  await c
                                      .save(options.copyWith(enabled: false));
                                }
                              },
                      ),
                      const Divider(),
                      ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Acesso às notificações'),
                          subtitle: Text(c.status.granted
                              ? 'Permitido · toque para revogar no Android'
                              : 'Sem permissão'),
                          trailing: const Icon(Icons.open_in_new_rounded),
                          onTap: c.busy
                              ? null
                              : c.status.granted
                                  ? c.openSettings
                                  : _configure),
                    ])),
                const _Heading('Origem e classificação'),
                section(
                    _Section.apps,
                    Icons.apps_rounded,
                    _count(options.packages.length, 'selecionado',
                        'selecionados')),
                section(
                    _Section.bindings,
                    Icons.account_balance_wallet_outlined,
                    options.packages.isEmpty
                        ? 'Selecione os aplicativos primeiro'
                        : _count(
                            options.bindings.length, 'vínculo', 'vínculos'),
                    available: options.packages.isNotEmpty),
                section(
                    _Section.mode, Icons.bolt_outlined, c.effectiveMode.label),
                section(
                    _Section.rules,
                    Icons.rule_rounded,
                    options.categorize
                        ? _count(options.rules.length, 'regra personalizada',
                            'regras personalizadas')
                        : 'Sugestões desativadas'),
                section(_Section.limits, Icons.tune_rounded,
                    'Confiança mínima para automação de ${options.autoThreshold}/100'),
                const Divider(height: 28),
                const _Heading('Avisos do Centavento'),
                if (!c.status.canNotify)
                  OutlinedButton.icon(
                      icon: const Icon(Icons.notifications_outlined),
                      label: const Text('Permitir avisos do Centavento', textAlign: TextAlign.center),
                      onPressed: c.busy ? null : c.requestNotifications),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Movimentação detectada'),
                    value: options.notifyDetected,
                    onChanged: c.busy || !c.status.canNotify
                        ? null
                        : (v) => c.save(options.copyWith(notifyDetected: v))),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Lançamento automático'),
                    value: options.notifyPosted,
                    onChanged: c.busy || !c.status.canNotify
                        ? null
                        : (v) => c.save(options.copyWith(notifyPosted: v))),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ocultar valores nos avisos'),
                    subtitle: const Text(
                        'Reduza a exposição de dados na tela de bloqueio.'),
                    value: options.hideAmounts,
                    onChanged: c.busy
                        ? null
                        : (v) => c.save(options.copyWith(hideAmounts: v))),
                const Divider(height: 28),
                const _Heading('Privacidade e diagnóstico'),
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule),
                    title: const Text('Período do histórico'),
                    subtitle:
                        Text('${options.retentionDays} dias neste aparelho'),
                    onTap: c.busy ? null : () => _edit(_Section.limits)),
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.delete_outline),
                    title: const Text('Limpar histórico local'),
                    onTap: c.busy ? null : _clear),
                OutlinedButton.icon(
                    onPressed: c.busy ? null : _test,
                    icon: const Icon(Icons.science_outlined),
                    label: const Text('Testar serviço', textAlign: TextAlign.center)),
                const _Notice(
                    'Notificações ocultas, encerramento forçado e economia de bateria podem impedir a captura. Verifique o acesso e a atividade em segundo plano nos ajustes do Android.'),
              ])),
        );
      });
}

enum _Section {
  apps('Aplicativos financeiros'),
  bindings('Contas e cartões'),
  mode('Modo de registro'),
  rules('Categorização'),
  limits('Limites e retenção');

  const _Section(this.label);
  final String label;
}

class _SectionPage extends StatefulWidget {
  const _SectionPage(this.c, this.section);
  final SmartSyncController c;
  final _Section section;
  @override
  State<_SectionPage> createState() => _SectionPageState();
}

class _SectionPageState extends State<_SectionPage> {
  SmartSyncController get c => widget.c;
  late SmartOptions draft = c.options.copyWith(mode: c.effectiveMode);
  String? problem;
  final form = GlobalKey<FormState>();

  void _update(SmartOptions value) => setState(() {
        draft = value;
        problem = null;
      });

  Future<void> _save() async {
    if (c.busy || !(form.currentState?.validate() ?? true)) return;
    if (draft.packages.isEmpty && draft.enabled) {
      if (!await _ask(
              context,
              'Pausar o Smart Sync?',
              'Sem aplicativos autorizados, a captura será desativada.',
              'Pausar') ||
          !mounted) return;
      draft = draft.copyWith(enabled: false);
    }
    if (widget.section == _Section.mode &&
        draft.mode == SmartMode.custom &&
        (draft.allowed.isEmpty || draft.autoPackages.isEmpty)) {
      setState(
          () => problem = 'Selecione ao menos um aplicativo e uma operação.');
      return;
    }
    if (widget.section == _Section.mode &&
        draft.mode != SmartMode.assisted &&
        (!await _ask(
                context,
                'Permitir registros automáticos?',
                'As movimentações elegíveis poderão entrar no extrato sem confirmação prévia. Confira o histórico para desfazer um lançamento automático.',
                'Permitir') ||
            !mounted)) return;
    try {
      draft.validate();
    } on FormatException catch (e) {
      setState(() => problem = e.message);
      return;
    }
    await c.save(draft);
    if (mounted && c.error == null) Navigator.pop(context);
  }

  Widget _number(String label, int initial, int min, int max,
          ValueChanged<int> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: TextFormField(
          initialValue: initial.toString(),
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4)
          ],
          decoration: InputDecoration(
              labelText: label,
              helperText: 'De $min a $max',
              border: const OutlineInputBorder()),
          validator: (s) {
            final n = int.tryParse(s ?? '');
            return n == null || n < min || n > max
                ? 'Use um valor de $min a $max.'
                : null;
          },
          onChanged: (s) => onChanged(int.tryParse(s) ?? -1),
        ),
      );

  Widget _limits() => Form(
      key: form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _Heading('Confiança de 0 a 100',
            description:
                'Mantenha os limites em ordem crescente. Abaixo do primeiro, as informações são insuficientes.'),
        _number('Revisão detalhada', draft.reviewThreshold, 0, 98,
            (n) => _update(draft.copyWith(reviewThreshold: n))),
        _number('Confirmação rápida', draft.quickThreshold, 1, 99,
            (n) => _update(draft.copyWith(quickThreshold: n))),
        _number('Registro automático', draft.autoThreshold, 75, 100,
            (n) => _update(draft.copyWith(autoThreshold: n))),
        const _Heading('Duplicidades e histórico'),
        _number('Comparar avisos em minutos', draft.windowMinutes, 1, 1440,
            (n) => _update(draft.copyWith(windowMinutes: n))),
        _number('Guardar histórico em dias', draft.retentionDays, 1, 90,
            (n) => _update(draft.copyWith(retentionDays: n))),
        const _Notice(
            'A expiração do histórico preserva os lançamentos do extrato.'),
      ]));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: c,
      builder: (context, _) => Scaffold(
            appBar: AppBar(title: Text(widget.section.label)),
            body: _Body(
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
                    children: [
                  switch (widget.section) {
                    _Section.apps => _Sources(c, draft, _update),
                    _Section.bindings => _Bindings(c, draft, _update),
                    _Section.mode => _Modes(c, draft, _update),
                    _Section.rules => _Rules(c, draft, _update),
                    _Section.limits => _limits(),
                  },
                ])),
            bottomNavigationBar: SafeArea(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (problem != null || c.error != null)
                            _Notice(problem ?? c.error!, error: true),
                          FilledButton(
                              onPressed: c.busy ? null : _save,
                              child: const Text('Salvar alterações', textAlign: TextAlign.center)),
                        ]))),
          ));
}

class _Rules extends StatelessWidget {
  const _Rules(this.c, this.draft, this.changed);
  final SmartSyncController c;
  final SmartOptions draft;
  final ValueChanged<SmartOptions> changed;

  Future<void> _edit(BuildContext context, [SmartRule? original]) async {
    final result = await showDialog<SmartRule>(
        context: context, builder: (_) => _RuleEditor(c, original));
    if (result == null || !context.mounted) return;
    final rules = [...draft.rules]..remove(original);
    final existing = rules
        .where((rule) =>
            rule.packageName == result.packageName &&
            rule.operation == result.operation &&
            rule.term.trim().toLowerCase() == result.term.trim().toLowerCase())
        .firstOrNull;
    if (existing != null) {
      if (!await _ask(
              context,
              'Substituir regra?',
              'Você já tem uma regra para este termo, aplicativo e operação.',
              'Substituir') ||
          !context.mounted) return;
      rules.remove(existing);
    }
    if (rules.length >= draft.rules.length &&
        !playAccess.plan.canAddRule(rules.length)) {
      await showPlans(context, 'Limite de regras do Smart Sync atingido.');
      return;
    }
    changed(draft.copyWith(rules: [result, ...rules]));
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sugerir categorias'),
            subtitle: const Text(
                'Use o estabelecimento ou a descrição para localizar uma categoria cadastrada.'),
            value: draft.categorize,
            onChanged: (value) => changed(draft.copyWith(categorize: value))),
        const _Heading('Regras personalizadas'),
        if (playAccess.plan.rules != null)
          _Notice(draft.rules.length > playAccess.plan.rules!
              ? 'As primeiras ' +
                  playAccess.plan.rules.toString() +
                  ' regras estão ativas. As outras ficam salvas.'
              : draft.rules.length.toString() +
                  ' de ' +
                  playAccess.plan.rules.toString() +
                  ' regras utilizadas.'),
        if (c.categories.isEmpty)
          const _Notice(
              'Cadastre uma categoria no Centavento para criar sua primeira regra.'),
        for (final rule in draft.rules)
          _Panel(
              onTap: () => _edit(context, rule),
              child: Row(children: [
                _SmartIcon(c, rule.categoryId),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(rule.term,
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(c.categoryLabel(rule.categoryId) ??
                          'Categoria indisponível'),
                      Text(
                          '${rule.packageName == null ? 'Todos os aplicativos' : _bankName(c, rule.packageName!)} · ${rule.operation?.label ?? 'Todas as operações'}',
                          style: Theme.of(context).textTheme.bodySmall),
                    ])),
                IconButton(
                    tooltip: 'Remover regra',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => changed(
                        draft.copyWith(rules: [...draft.rules]..remove(rule)))),
              ])),
        OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Criar regra', textAlign: TextAlign.center),
            onPressed: c.categories.isEmpty
                ? null
                : () {
                    if (!playAccess.plan.canAddRule(draft.rules.length)) {
                      showPlans(
                          context, 'Limite de regras do Smart Sync atingido.');
                    } else {
                      _edit(context);
                    }
                  }),
      ]);
}

class _RuleEditor extends StatefulWidget {
  const _RuleEditor(this.c, this.original);
  final SmartSyncController c;
  final SmartRule? original;
  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  late String? package = widget.original?.packageName;
  late String? category = widget.original?.categoryId;
  late SmartOperation? operation = widget.original?.operation;
  late String term = widget.original?.term ?? '';

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return AlertDialog(
      actionsAlignment: MainAxisAlignment.center,
      actionsOverflowAlignment: OverflowBarAlignment.center,
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(widget.original == null ? 'Nova regra' : 'Editar regra'),
      content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
                initialValue: term,
                maxLength: 100,
                decoration: const InputDecoration(
                    labelText: 'Nome ou descrição', hintText: 'Ex. Farmácia'),
                onChanged: (s) => setState(() => term = s.trim())),
            _CategoryChoice(c, c.categories, category,
                (value) => setState(() => category = value)),
            _Choice(
                'Aplicativo',
                {
                  for (final pkg in {
                    ...c.options.packages,
                    if (package != null) package!
                  })
                    pkg: _bankName(c, pkg)
                },
                package,
                (value) => setState(() => package = value),
                empty: 'Todos os aplicativos'),
            _Choice('Operação', _operations, operation,
                (value) => setState(() => operation = value),
                empty: 'Todas as operações'),
          ])),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar', textAlign: TextAlign.center)),
        FilledButton(
            onPressed: term.isEmpty || !c.categories.containsKey(category)
                ? null
                : () => Navigator.pop(
                    context,
                    SmartRule(
                        term: term,
                        categoryId: category!,
                        packageName: package,
                        operation: operation)),
            child: const Text('Aplicar', textAlign: TextAlign.center)),
      ],
    );
  }
}
