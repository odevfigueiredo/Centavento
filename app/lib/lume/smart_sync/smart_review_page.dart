part of 'smart_sync_page.dart';

const _reconcileOnly = {
  SmartOperation.transfer,
  SmartOperation.invoice,
  SmartOperation.refund,
  SmartOperation.reversal,
  SmartOperation.international,
};

const _untyped = {
  SmartOperation.interest,
  SmartOperation.purchase,
  SmartOperation.unknown
};

int? _parseCents(String? input) {
  var text = (input ?? '').trim();
  if (RegExp(r'^\d{1,3}(\.\d{3})+,\d{1,2}$').hasMatch(text)) {
    text = text.replaceAll('.', '');
  }
  final match = RegExp(r'^(\d{1,9})(?:[,.](\d{1,2}))?$').firstMatch(text);
  if (match == null) return null;
  final value =
      int.parse(match[1]!) * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
  return value > 0 && value <= 10000000000 ? value : null;
}

class _ReviewPage extends StatefulWidget {
  const _ReviewPage(this.c, this.id);
  final SmartSyncController c;
  final String id;
  @override
  State<_ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<_ReviewPage> {
  SmartSyncController get c => widget.c;
  final form = GlobalKey<FormState>();
  SmartItem? get latest => c.items.where((e) => e.id == widget.id).firstOrNull;
  late final original = latest;
  late final source = original!.event;
  late String? wallet = original!.decision.walletId,
      category = original!.decision.categoryId;
  late SmartOperation operation = source.operation;
  late String merchant = source.merchant ?? source.description ?? '';
  late DateTime at = source.at.toLocal();
  late int? cents = source.cents;
  late String? currency = source.currency?.toUpperCase();
  DateTime? due;
  bool remember = false, saving = false;
  String? problem;

  bool get deferred =>
      operation == SmartOperation.credit ||
      operation == SmartOperation.installment;
  bool get incompleteType => _untyped.contains(source.operation);
  bool get canCreate =>
      source.status == SmartStatus.confirmed &&
      !_reconcileOnly.contains(source.operation) &&
      (source.operation != SmartOperation.installment ||
          (source.installments ?? 0) >= 2);
  bool get current => c.items.any((item) =>
      item.id == widget.id &&
      item.digest == original?.digest &&
      item.state == original?.state);

  Map<String, String> get compatibleCategories => {
        for (final e in c.categories.entries)
          if (e.key != '0' &&
              c.incomeCategories.contains(e.key) ==
                  source.copyWith(operation: operation).income)
            e.key: e.value
      };
  Map<String, String> get compatibleWallets => {
        for (final e in c.wallets.entries)
          if ((source.currency == null ||
                  c.currencies[e.key]?.toUpperCase() ==
                      source.currency?.toUpperCase()) &&
              c.currencies[e.key]?.isNotEmpty == true)
            e.key: '${e.value} · ${c.currencies[e.key]!.toUpperCase()}'
      };

  Future<void> _process(Future<void> Function() action) async {
    if (c.busy || saving || !current) return;
    setState(() {
      saving = true;
      problem = null;
    });
    try {
      await action();
      if (mounted && c.error == null) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _link() async {
    if (c.busy || saving || !current) return;
    setState(() => saving = true);
    final matches = await c.matches(widget.id);
    if (!mounted) return;
    setState(() => saving = false);
    if (c.error != null) return;
    final selected = await _open<SmartMatch>(context, _LinkPage(c, matches));
    if (!mounted || selected == null) return;
    if (await _ask(
            context,
            'Vincular ao lançamento?',
            '${selected.title} · ${_money(selected.cents, selected.currency)}\n${_date(selected.at)}\n\nO vínculo não altera o saldo nem cria outro lançamento.',
            'Vincular') &&
        mounted) {
      await _process(() => c.link(widget.id, selected.id));
    }
  }

  Future<void> _pickDate({bool payment = false}) async {
    final first = payment ? DateUtils.dateOnly(at) : DateTime(1970);
    final initial = payment ? due ?? at : at;
    final last = DateTime(2200);
    if (initial.isBefore(first) || initial.isAfter(last)) return;
    final chosen = await showDatePicker(
        context: context,
        firstDate: first,
        lastDate: last,
        initialDate: initial);
    if (!mounted || chosen == null) return;
    if (payment) {
      setState(() => due = chosen);
    } else {
      final time = await showTimePicker(
          context: context, initialTime: TimeOfDay.fromDateTime(at));
      if (!mounted || time == null) return;
      setState(() {
        at = DateTime(
            chosen.year, chosen.month, chosen.day, time.hour, time.minute);
        if (due != null && due!.isBefore(DateUtils.dateOnly(at))) due = null;
      });
    }
  }

  Future<void> _sendToPortal() async {
    final service = FinanceDataService.instance;
    final config = service?.connection;
    if (config == null ||
        saving ||
        c.busy ||
        !current ||
        !canCreate ||
        deferred ||
        _untyped.contains(operation) ||
        source.ambiguous ||
        latest!.conflict ||
        service!.restorePending ||
        service.busy) {
      setState(() => problem = 'Confira esta sugestão no próprio aparelho.');
      return;
    }
    if (!(form.currentState?.validate() ?? false) ||
        !compatibleWallets.containsKey(wallet) ||
        !compatibleCategories.containsKey(category) ||
        (cents ?? 0) <= 0 ||
        merchant.trim().isEmpty) {
      setState(
          () => problem = 'Confira o nome, o valor, a categoria e a conta.');
      return;
    }
    final item = <String, Object?>{
      'source': SmartLedger.transactionId(latest!),
      'wallet': wallet,
      'category': category,
      'currency': currency?.toUpperCase(),
      'name': merchant.trim(),
      'units': cents,
      'date': at.millisecondsSinceEpoch ~/ 1000,
      'income': source.copyWith(operation: operation).income ? 1 : 0,
    };
    if (!await _ask(
            context,
            'Revisar no portal?',
            'Enviar nome, valor, data, direção, conta, categoria e identificador para ${config.endpoint}? A sugestão ficará disponível a quem acessa o servidor. Após aprovar na web, sincronize e vincule o aviso no Android.',
            'Enviar sugestão') ||
        !mounted ||
        !current) return;
    setState(() => saving = true);
    final api = NasHttpStore(config);
    try {
      await api.sendWebSuggestion(item);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Sugestão enviada para Mais no portal.')));
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted)
        setState(() => problem =
            'Envio sem confirmação. Confira o portal, sincronize e tente novamente.');
    } finally {
      api.close();
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _confirm() async {
    if (!canCreate ||
        !current ||
        c.busy ||
        saving ||
        !(form.currentState?.validate() ?? false)) return;
    String? error;
    if (_untyped.contains(operation)) {
      error = 'Escolha o tipo correto da operação.';
    } else if (currency == null || !compatibleWallets.containsKey(wallet)) {
      error = 'Selecione uma conta da mesma moeda.';
    } else if (!compatibleCategories.containsKey(category)) {
      error = 'Escolha uma categoria para a operação.';
    } else if (deferred && due == null) {
      error = 'Informe o primeiro vencimento.';
    }
    if (error != null) {
      setState(() => problem = error);
      return;
    }
    if (latest!.conflict || source.ambiguous) {
      if (!await _ask(
              context,
              'Registrar como nova operação?',
              'Há indícios de duplicidade ou dados conflitantes. Confira primeiro se o lançamento já existe. Criar outro pode alterar seu saldo duas vezes.',
              'Criar mesmo assim') ||
          !mounted) return;
    }
    final event = source.copyWith(
        operation: operation,
        at: at,
        cents: cents,
        currency: currency,
        merchant: merchant.trim());
    await _process(() => c.confirm(widget.id,
        event: event,
        walletId: wallet,
        categoryId: category,
        remember: remember,
        firstDue: deferred ? due : null));
  }

  Widget _editor() {
    final total = source.operation == SmartOperation.installment;
    final amount = cents;
    final options = {
      for (final e in _operations.entries)
        if (!_untyped.contains(e.key) &&
            !_reconcileOnly.contains(e.key) &&
            e.key != SmartOperation.installment)
          e.key: e.value
    };
    return Form(
        key: form,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _Heading('Conferir lançamento'),
          if (source.operation == SmartOperation.pixReceived ||
              source.operation == SmartOperation.pixSent)
            const _Notice(
                'Se o Pix foi entre suas contas, vincule a transferência já cadastrada para preservar o saldo.'),
          if (incompleteType)
            _Choice('Operação', options, operation, (value) {
              if (value == null) return;
              setState(() {
                operation = value;
                category = null;
              });
            }),
          TextFormField(
            initialValue: merchant,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                labelText: 'Estabelecimento ou favorecido',
                border: OutlineInputBorder()),
            onChanged: (s) => merchant = s,
            validator: (s) => s == null || s.trim().isEmpty
                ? 'Informe um nome para o lançamento.'
                : null,
          ),
          TextFormField(
            initialValue: amount == null
                ? ''
                : '${amount ~/ 100},${(amount % 100).toString().padLeft(2, '0')}',
            decoration: InputDecoration(
                labelText: total ? 'Total da compra' : 'Valor',
                suffixText: currency,
                border: const OutlineInputBorder()),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              LengthLimitingTextInputFormatter(16),
              FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))
            ],
            onChanged: (s) => cents = _parseCents(s),
            validator: (s) => _parseCents(s) == null
                ? 'Confira o valor e os centavos.'
                : null,
          ),
          _Choice(
              'Conta ou cartão',
              compatibleWallets,
              wallet,
              (value) => setState(() {
                    wallet = value;
                    currency = source.currency?.toUpperCase() ??
                        c.currencies[value]?.toUpperCase();
                  })),
          if (compatibleWallets.isEmpty)
            const _Notice(
                'Cadastre uma conta da mesma moeda no Centavento para continuar.'),
          _CategoryChoice(c, compatibleCategories, category,
              (value) => setState(() => category = value)),
          if (compatibleCategories.isEmpty)
            const _Notice('Cadastre uma categoria compatível no Centavento.'),
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today_outlined),
              title: const Text('Data e hora'),
              subtitle: Text(_date(at)),
              onTap: _pickDate),
          if (deferred) ...[
            _Notice(total
                ? 'Você vai criar ${source.installments} parcelas mensais em Por vir. Confira o total e o primeiro vencimento na fatura.'
                : 'A compra será agendada em Por vir. Confira o vencimento na fatura do cartão.'),
            OutlinedButton.icon(
                icon: const Icon(Icons.event_available_outlined),
                onPressed: () => _pickDate(payment: true),
                label: Text(due == null
                    ? 'Escolher vencimento'
                    : 'Vencimento · ${DateFormat('dd/MM/yyyy').format(due!)}', textAlign: TextAlign.center)),
          ],
          CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Lembrar esta categoria'),
              subtitle: const Text(
                  'Criar uma regra para este nome, aplicativo e tipo de operação.'),
              value: remember,
              onChanged: (value) {
                if (value == true &&
                    !playAccess.plan.canAddRule(c.options.rules.length)) {
                  showPlans(context,
                      'Limite de regras atingido. Você pode confirmar sem criar uma regra.');
                  return;
                }
                setState(() => remember = value == true);
              }),
          if (problem != null || c.error != null)
            _Notice(problem ?? c.error!, error: true),
          if (!deferred &&
              !source.ambiguous &&
              !(latest?.conflict ?? true) &&
              canCreate &&
              FinanceDataService.instance?.connection != null)
            OutlinedButton.icon(
              icon: const Icon(Icons.desktop_windows_outlined),
              onPressed: c.busy || saving ? null : _sendToPortal,
              label: const Text('Enviar para revisão na web', textAlign: TextAlign.center),
            ),
          FilledButton(
              onPressed: c.busy || saving ? null : _confirm,
              child: Text(
                  deferred ? 'Confirmar em Por vir' : 'Confirmar lançamento', textAlign: TextAlign.center)),
        ]));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final item = latest;
        final pending = item?.state == SmartState.pending;
        final disabled = c.busy || saving;
        return Scaffold(
          appBar: AppBar(
              title:
                  Text(pending ? 'Revisar movimentação' : 'Detalhes do aviso')),
          body: _Body(
              child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 38),
                  children: [
                if (item == null || !current)
                  const _Notice(
                      'O aviso mudou ou saiu do histórico. Volte à lista e abra a versão atual.')
                else ...[
                  _ItemTile(c, item),
                  Text('Origem · ${source.packageName}',
                      style: Theme.of(context).textTheme.bodySmall),
                  if (source.cardLast4 != null)
                    Text('Cartão com final ${source.cardLast4}'),
                  if (source.installments != null)
                    Text('${source.installments} parcelas'),
                  if (source.quotedAmounts.isNotEmpty)
                    _Notice(
                        'Valores informados · ${source.quotedAmounts.map((m) => _money(m.cents, m.currency)).join(' · ')}'),
                  if (source.description != null &&
                      source.description != source.merchant)
                    Text(source.description!),
                  if (!pending) _Notice(item.decision.reason),
                  if (c.error != null && (!pending || !canCreate))
                    _Notice(c.error!, error: true),
                  if (pending) ...[
                    if (item.conflict)
                      const _Notice(
                          'Possível duplicidade. Compare com o extrato antes de criar outro lançamento.',
                          error: true),
                    if (!canCreate)
                      _Notice(source.status != SmartStatus.confirmed
                          ? 'A operação não tem confirmação de pagamento. O saldo permanece inalterado.'
                          : 'Confira a operação no extrato e vincule o lançamento correspondente. Assim você evita uma nova receita ou despesa.'),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                        onPressed: disabled ? null : _link,
                        icon: const Icon(Icons.link_rounded),
                        label: const Text('Vincular ao extrato', textAlign: TextAlign.center)),
                    if (canCreate) _editor(),
                    const Divider(height: 32),
                    Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        children: [
                          TextButton(
                              onPressed: disabled
                                  ? null
                                  : () => _process(() => c.ignore(widget.id)),
                              child: const Text('Ignorar', textAlign: TextAlign.center)),
                          TextButton(
                              onPressed: disabled
                                  ? null
                                  : () => _process(() =>
                                      c.ignore(widget.id, duplicate: true)),
                              child: const Text('Marcar como duplicada', textAlign: TextAlign.center)),
                        ]),
                  ],
                  if (item.canUndo)
                    OutlinedButton.icon(
                        icon: const Icon(Icons.undo),
                        label: const Text('Desfazer lançamento', textAlign: TextAlign.center),
                        onPressed: disabled
                            ? null
                            : () async {
                                if (await _ask(
                                        context,
                                        'Desfazer lançamento automático?',
                                        'O lançamento original será removido do extrato se ainda estiver intacto. A exclusão segue a sincronização configurada.',
                                        'Desfazer') &&
                                    mounted) {
                                  await _process(() => c.undo(widget.id));
                                }
                              }),
                ],
              ])),
        );
      });
}

class _LinkPage extends StatefulWidget {
  const _LinkPage(this.c, this.matches);
  final SmartSyncController c;
  final List<SmartMatch> matches;
  @override
  State<_LinkPage> createState() => _LinkPageState();
}

class _LinkPageState extends State<_LinkPage> {
  String search = '';
  @override
  Widget build(BuildContext context) {
    final matches = widget.matches
        .where((e) => SmartEngine.normalize(
                '${e.title} ${widget.c.wallets[e.walletId] ?? ''}')
            .contains(search))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Vincular ao extrato')),
      body: _Body(
          child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
        itemCount: matches.length + 1,
        itemBuilder: (context, index) {
          if (index == 0)
            return Column(children: [
              const _Notice(
                  'Confira conta, data e valor dos lançamentos sugeridos antes de vincular.'),
              TextField(
                  decoration: const InputDecoration(
                      labelText: 'Buscar nas sugestões',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder()),
                  onChanged: (s) =>
                      setState(() => search = SmartEngine.normalize(s.trim()))),
              if (matches.isEmpty)
                const _Notice('Nenhum lançamento compatível encontrado.'),
            ]);
          final match = matches[index - 1];
          return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(match.title),
              subtitle: Text(
                  '${_money(match.cents, match.currency)} · ${widget.c.wallets[match.walletId] ?? 'Conta indisponível'}\n${_date(match.at)}'),
              trailing: const Icon(Icons.link_outlined),
              onTap: () => Navigator.pop(context, match));
        },
      )),
    );
  }
}
