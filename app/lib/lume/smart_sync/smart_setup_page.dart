part of 'smart_sync_page.dart';

class _SetupPage extends StatefulWidget {
  const _SetupPage(this.controller);
  final SmartSyncController controller;
  @override
  State<_SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<_SetupPage> {
  SmartSyncController get c => widget.controller;
  late SmartOptions draft = c.options.copyWith(mode: c.effectiveMode);
  int step = 0;
  SmartItem? sample;
  final scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void _go(int next) {
    if (scroll.hasClients) scroll.jumpTo(0);
    if (next < 4) sample = null;
    setState(() => step = next);
  }

  Future<void> _next() async {
    if (c.busy) return;
    if (step == 0) {
      if (!c.status.granted) {
        await c.openSettings();
        return;
      }
      await c.loadApps();
      if (!mounted || c.error != null) return;
    }
    if (step == 4) {
      if (sample == null) {
        setState(() => sample = c.simulate(draft));
        return;
      }
      await c.refresh();
      if (!mounted || c.error != null) return;
      if (!c.status.granted) {
        _go(0);
        return;
      }
      await c.save(draft.copyWith(enabled: true));
      if (mounted && c.error == null) Navigator.pop(context);
      return;
    }
    _go(step + 1);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final theme = Theme.of(context);
          final title = [
            'Acesso e privacidade',
            'Seus aplicativos',
            'Contas e cartões',
            'Como registrar',
            'Teste antes de ativar'
          ][step];
          final next = switch (step) {
            0 when !c.status.granted => 'Abrir ajustes do Android',
            4 when sample == null => 'Executar teste local',
            4 => 'Ativar Smart Sync',
            _ => 'Continuar',
          };
          final proceed = !c.busy &&
              (step != 1 || draft.packages.isNotEmpty) &&
              (step != 3 ||
                  draft.mode != SmartMode.custom ||
                  (draft.allowed.isNotEmpty && draft.autoPackages.isNotEmpty));
          return Scaffold(
            appBar: AppBar(
                title: const Text('Smart Sync'),
                leading: BackButton(onPressed: () {
                  if (step == 0) {
                    Navigator.pop(context);
                  } else {
                    _go(step - 1);
                  }
                })),
            body: _Body(
                child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
              children: [
                Text('Passo ${step + 1} de 5',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(color: theme.colorScheme.primary)),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                    value: (step + 1) / 5,
                    borderRadius: BorderRadius.circular(4)),
                const SizedBox(height: 22),
                Text(title,
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 14),
                if (c.error != null) _Notice(c.error!, error: true),
                if (step == 0) ...[
                  const Text(
                      'O Android concede acesso amplo às notificações, inclusive quando o Centavento está fechado. O Smart Sync lê o conteúdo apenas dos apps que você selecionar, para identificar movimentações.'),
                  const SizedBox(height: 14),
                  const _Panel(
                      highlight: true,
                      child: Column(children: [
                        _Notice(
                            'Os avisos financeiros ficam na fila local até a análise. Códigos de segurança e mensagens sem movimentação são descartados.',
                            icon: Icons.shield_outlined),
                        _Notice(
                            'Lançamentos entram no seu extrato e seguem as suas opções de backup e sincronização. O texto do aviso fica fora do Servidor.',
                            icon: Icons.devices_outlined),
                        _Notice(
                            'Você pode pausar a captura, apagar o histórico e revogar o acesso nos ajustes do Android.',
                            icon: Icons.lock_outline),
                      ])),
                  Text(c.status.granted
                      ? 'Acesso permitido pelo Android.'
                      : 'Nos ajustes, escolha Centavento e permita o acesso. Depois, volte para continuar.'),
                  Align(
                      alignment: Alignment.center,
                      child: TextButton(
                          onPressed: c.busy ? null : c.refresh,
                          child: const Text('Verificar permissão', textAlign: TextAlign.center))),
                ],
                if (step == 1)
                  _Sources(c, draft, (next) => setState(() => draft = next)),
                if (step == 2)
                  _Bindings(c, draft, (next) => setState(() => draft = next)),
                if (step == 3)
                  _Modes(c, draft, (next) => setState(() => draft = next)),
                if (step == 4) ...[
                  const Text(
                      'Use um exemplo fictício para conferir a leitura de valor e tipo. O teste não cria lançamentos e não comprova a entrega de avisos pelo Android.'),
                  const SizedBox(height: 16),
                  if (sample != null) ...[
                    const _Heading('Resultado da simulação'),
                    _ItemTile(c, sample!),
                    _Notice(
                        '${_count(draft.packages.length, 'app selecionado', 'apps selecionados')} · Modo ${draft.mode.label}',
                        icon: Icons.check_circle_outline),
                    if (draft.mode != SmartMode.assisted)
                      const _Notice(
                          'Ao ativar, as operações elegíveis poderão entrar no extrato sem confirmação prévia.'),
                  ],
                ],
              ],
            )),
            bottomNavigationBar: SafeArea(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                    child: FilledButton(
                        onPressed: proceed ? _next : null, child: Text(next, textAlign: TextAlign.center)))),
          );
        },
      );
}

class _Sources extends StatefulWidget {
  const _Sources(this.c, this.draft, this.changed);
  final SmartSyncController c;
  final SmartOptions draft;
  final ValueChanged<SmartOptions> changed;
  @override
  State<_Sources> createState() => _SourcesState();
}

class _SourcesState extends State<_Sources> {
  String search = '';
  bool showOther = false;
  int limit = 16;

  Future<void> _select(String package, bool selected, bool known) async {
    if (selected &&
        !known &&
        !await _ask(
            context,
            'Autorizar este aplicativo?',
            'Confira o identificador $package. Este aplicativo não está no catálogo. Use somente apps financeiros confiáveis. Os avisos serão interpretados por regras gerais.',
            'Autorizar')) return;
    if (!mounted) return;
    final draft = widget.draft;
    final packages = {...draft.packages};
    if (selected) {
      packages.add(package);
    } else {
      packages.remove(package);
    }
    widget.changed(draft.copyWith(
      packages: packages,
      autoPackages: draft.autoPackages.intersection(packages),
      bindings: draft.bindings
          .where((e) => packages.contains(e.packageName))
          .toList(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c, draft = widget.draft;
    final banks = {for (final bank in smartBanks) bank.packageName: bank};
    final apps = {...draft.packages, ...c.apps.keys}.where((pkg) {
      if (!showOther &&
          !banks.containsKey(pkg) &&
          !draft.packages.contains(pkg)) return false;
      return '${_bankName(c, pkg)} ${c.apps[pkg] ?? ''} $pkg'
          .toLowerCase()
          .contains(search);
    }).toList()
      ..sort((a, b) => _bankName(c, a).compareTo(_bankName(c, b)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text(
          'Autorize somente os apps financeiros que você usa. Confira o identificador de cada aplicativo.'),
      const SizedBox(height: 12),
      TextField(
          decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Buscar aplicativo',
              border: OutlineInputBorder()),
          onChanged: (value) => setState(() {
                search = value.trim().toLowerCase();
                limit = 16;
              })),
      SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Mostrar outros apps instalados'),
          value: showOther,
          onChanged: (value) => setState(() => showOther = value)),
      if (apps.isEmpty)
        const _Notice(
            'Nenhum aplicativo encontrado. Confira a busca ou mostre os outros apps instalados.'),
      for (final package in apps.take(limit))
        CheckboxListTile(
          key: ValueKey(package),
          contentPadding: EdgeInsets.zero,
          title: Text(_bankName(c, package)),
          subtitle: Text(
              '$package\n${c.status.untrusted.contains(package) ? 'Confira a assinatura do aplicativo' : !c.apps.containsKey(package) ? 'Indisponível neste aparelho' : banks[package]?.support.label ?? 'Sem validação · somente revisão'}'),
          value: draft.packages.contains(package),
          onChanged: c.apps.containsKey(package) ||
                  draft.packages.contains(package)
              ? (selected) =>
                  _select(package, selected == true, banks.containsKey(package))
              : null,
        ),
      if (apps.length > limit)
        TextButton(
            onPressed: () => setState(() => limit += 16),
            child: const Text('Ver mais aplicativos', textAlign: TextAlign.center)),
      TextButton.icon(
          onPressed: c.busy ? null : c.loadApps,
          icon: const Icon(Icons.refresh),
          label: const Text('Atualizar lista', textAlign: TextAlign.center)),
    ]);
  }
}

Map<SmartOperation, String> get _operations => {
      for (final op in SmartOperation.values)
        if (op != SmartOperation.unknown) op: op.label,
    };

class _Bindings extends StatelessWidget {
  const _Bindings(this.c, this.draft, this.changed);
  final SmartSyncController c;
  final SmartOptions draft;
  final ValueChanged<SmartOptions> changed;

  Future<void> _edit(BuildContext context, String package,
      [SmartBinding? original]) async {
    final result = await showDialog<SmartBinding>(
      context: context,
      builder: (_) => _BindingEditor(c, package, original),
    );
    if (result == null || !context.mounted) return;
    final bindings = [...draft.bindings]..remove(original);
    final previous = bindings
        .where((e) =>
            e.packageName == package &&
            e.operation == result.operation &&
            e.cardLast4 == result.cardLast4)
        .firstOrNull;
    if (previous != null) {
      if (!await _ask(
              context,
              'Substituir vínculo?',
              'Esta combinação já está associada a ${c.wallets[previous.walletId] ?? 'outra conta'}.',
              'Substituir') ||
          !context.mounted) return;
      bindings.remove(previous);
    }
    changed(draft.copyWith(bindings: [...bindings, result]));
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _Notice(
            'Vincule uma conta já cadastrada. Use o tipo da operação e os quatro últimos dígitos para diferenciar cartões. Sem vínculo seguro, você escolhe a conta na revisão.'),
        if (c.wallets.isEmpty)
          const _Notice(
              'Cadastre uma conta no Centavento para poder vinculá-la.',
              error: true),
        for (final package in draft.packages)
          _Panel(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                Text(_bankName(c, package),
                    style: Theme.of(context).textTheme.titleMedium),
                for (final binding
                    in draft.bindings.where((b) => b.packageName == package))
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => _edit(context, package, binding),
                      title: Text(
                          c.wallets[binding.walletId] ?? 'Conta indisponível'),
                      subtitle: Text([
                        binding.operation?.label ?? 'Todas as operações',
                        if (binding.cardLast4 != null)
                          'Final ${binding.cardLast4}'
                      ].join(' · ')),
                      trailing: IconButton(
                          tooltip: 'Remover vínculo',
                          icon: const Icon(Icons.link_off),
                          onPressed: () {
                            changed(draft.copyWith(
                                bindings: [...draft.bindings]
                                  ..remove(binding)));
                          })),
                OutlinedButton.icon(
                    onPressed: c.wallets.isEmpty
                        ? null
                        : () => _edit(context, package),
                    icon: const Icon(Icons.add_link),
                    label: const Text('Vincular conta ou cartão', textAlign: TextAlign.center)),
              ])),
      ]);
}

class _BindingEditor extends StatefulWidget {
  const _BindingEditor(this.c, this.package, this.original);
  final SmartSyncController c;
  final String package;
  final SmartBinding? original;
  @override
  State<_BindingEditor> createState() => _BindingEditorState();
}

class _BindingEditorState extends State<_BindingEditor> {
  late String? wallet = widget.original?.walletId;
  late SmartOperation? operation = widget.original?.operation;
  late String digits = widget.original?.cardLast4 ?? '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    actionsAlignment: MainAxisAlignment.center,
    actionsOverflowAlignment: OverflowBarAlignment.center,
        title: Text(_bankName(widget.c, widget.package)),
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _Choice(
                  'Conta ou cartão',
                  {
                    for (final e in widget.c.wallets.entries)
                      e.key:
                          '${e.value} · ${widget.c.currencies[e.key]?.toUpperCase() ?? ''}'
                  },
                  wallet,
                  (value) => setState(() => wallet = value)),
              _Choice('Tipo de operação', _operations, operation,
                  (value) => setState(() => operation = value),
                  empty: 'Todas as operações'),
              TextFormField(
                  initialValue: digits,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                      labelText: 'Final do cartão', hintText: 'Opcional'),
                  onChanged: (value) => setState(() => digits = value)),
            ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar', textAlign: TextAlign.center)),
          FilledButton(
              onPressed: !widget.c.wallets.containsKey(wallet) ||
                      (digits.isNotEmpty && digits.length != 4)
                  ? null
                  : () => Navigator.pop(
                      context,
                      SmartBinding(
                          packageName: widget.package,
                          walletId: wallet!,
                          operation: operation,
                          cardLast4: digits.isEmpty ? null : digits)),
              child: const Text('Vincular', textAlign: TextAlign.center)),
        ],
      );
}

class _Modes extends StatelessWidget {
  const _Modes(this.c, this.draft, this.changed);
  final SmartSyncController c;
  final SmartOptions draft;
  final ValueChanged<SmartOptions> changed;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final mode in SmartMode.values)
          RadioListTile<SmartMode>(
            contentPadding: EdgeInsets.zero,
            title: Text(mode.label +
                (mode != SmartMode.assisted && !playAccess.plan.automatic
                    ? ' · Plus'
                    : '')),
            subtitle: Text(switch (mode) {
              SmartMode.assisted => 'Você revisa e confirma cada lançamento.',
              SmartMode.intelligent =>
                'Registra automaticamente as operações elegíveis de alta confiança.',
              SmartMode.custom =>
                'Permite registro automático só nos apps e tipos que você escolher.',
            }),
            value: mode,
            groupValue: draft.mode,
            onChanged: (value) {
              if (value != SmartMode.assisted && !playAccess.plan.automatic) {
                showPlans(context,
                    'O registro automático do Smart Sync está disponível no Plus.');
                return;
              }
              changed(draft.copyWith(mode: value));
            },
          ),
        if (draft.mode != SmartMode.assisted)
          const _Notice(
              'Operações complexas, ambíguas ou com risco de duplicidade sempre passam por revisão.'),
        if (draft.mode == SmartMode.custom) ...[
          const _Heading('Aplicativos autorizados para automação'),
          for (final pkg in draft.packages)
            CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: draft.autoPackages.contains(pkg),
                title: Text(_bankName(c, pkg)),
                onChanged: (value) {
                  final selected = {...draft.autoPackages};
                  if (value == true) {
                    selected.add(pkg);
                  } else {
                    selected.remove(pkg);
                  }
                  changed(draft.copyWith(autoPackages: selected));
                }),
          const _Heading('Operações autorizadas para automação'),
          for (final op in SmartOperation.values
              .where((op) => op != SmartOperation.unknown))
            CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: draft.allowed.contains(op) && _canAutomate(op),
                title: Text(op.label),
                subtitle: _canAutomate(op)
                    ? null
                    : const Text('Sempre exige revisão'),
                onChanged: !_canAutomate(op)
                    ? null
                    : (value) {
                        final selected = {...draft.allowed};
                        if (value == true) {
                          selected.add(op);
                        } else {
                          selected.remove(op);
                        }
                        changed(draft.copyWith(allowed: selected));
                      }),
        ],
      ]);
}

bool _canAutomate(SmartOperation operation) =>
    !_reconcileOnly.contains(operation) &&
    !_untyped.contains(operation) &&
    operation != SmartOperation.credit &&
    operation != SmartOperation.installment;
