import 'package:budget/lume/play_access.dart';
import 'package:budget/lume/category_types.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../finance_data.dart' show FinanceDataService;
import '../nas_sync.dart' show NasHttpStore;
import 'ledger.dart' show SmartLedger;
import 'controller.dart';

part 'smart_setup_page.dart';
part 'smart_review_page.dart';
part 'smart_category_picker.dart';
part 'smart_preferences_page.dart';

String _date(DateTime at) =>
    DateFormat('dd/MM/yyyy · HH:mm').format(at.toLocal());
String _money(int? cents, String? currency) {
  if (cents == null) return 'Valor a conferir';
  if (currency == null) return 'Moeda a conferir';
  return NumberFormat.simpleCurrency(
          locale: 'pt_BR', name: currency.toUpperCase(), decimalDigits: 2)
      .format(cents / 100);
}

String _bankName(SmartSyncController c, String package, [String? fallback]) =>
    package == 'diagnostico.local'
        ? 'Diagnóstico local'
        : smartBankFor(package)?.name ?? c.apps[package] ?? fallback ?? package;

String _count(int value, String singular, String plural) =>
    '$value ${value == 1 ? singular : plural}';

String _stateLabel(SmartState state) => switch (state) {
      SmartState.pending => 'Para revisar',
      SmartState.automatic => 'Registro automático',
      SmartState.confirmed => 'Confirmada',
      SmartState.linked => 'Vinculada',
      SmartState.duplicate => 'Duplicada',
      SmartState.ignored => 'Ignorada',
      SmartState.undone => 'Desfeita',
    };

String _level(SmartOptions options, SmartItem item) {
  final score = item.decision.confidence;
  if (score < options.reviewThreshold) return 'Dados insuficientes';
  if (score < options.quickThreshold ||
      !item.decision.confirmable ||
      item.event.complex) return 'Revisão detalhada';
  return score < options.autoThreshold
      ? 'Confirmação rápida'
      : 'Alta confiança';
}

bool _batchEligible(SmartOptions options, SmartItem item) =>
    item.state == SmartState.pending &&
    !item.conflict &&
    item.event.status == SmartStatus.confirmed &&
    item.decision.confirmable &&
    !item.event.complex &&
    item.decision.confidence >= options.quickThreshold;

Future<bool> _ask(BuildContext context, String title, String message,
        String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowAlignment: OverflowBarAlignment.center,
        scrollable: true,
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancelar', textAlign: TextAlign.center)),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(action, textAlign: TextAlign.center)),
        ],
      ),
    ) ??
    false;

Future<T?> _open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.highlight = false, this.onTap});
  final Widget child;
  final bool highlight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: highlight
          ? Color.alphaBlend(colors.primary.withOpacity(.075), colors.surface)
          : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
            color: highlight
                ? colors.primary.withOpacity(.42)
                : colors.outlineVariant),
      ),
      child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(16), child: child)),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.description});
  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          if (description != null) ...[
            const SizedBox(height: 5),
            Text(description!)
          ],
        ]),
      );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text,
      {this.error = false, this.icon = Icons.info_outline});
  final String text;
  final bool error;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = error ? colors.error : colors.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Expanded(
            child: Text(text,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: error ? color : null))),
      ]),
    );
  }
}

// A bounded reading column keeps dialogs, setup, and long histories usable in landscape.
class _Body extends StatelessWidget {
  const _Body({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 740),
                child: child)),
      );
}

class _Choice<T extends Object> extends StatelessWidget {
  const _Choice(this.label, this.values, this.value, this.onChanged,
      {this.empty});
  final String label;
  final Map<T, String> values;
  final T? value;
  final ValueChanged<T?> onChanged;
  final String? empty;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: DropdownButtonFormField<T>(
          key: ValueKey((label, value)),
          isExpanded: true,
          value: values.containsKey(value) ? value : null,
          decoration: InputDecoration(
              labelText: label, border: const OutlineInputBorder()),
          hint: Text(empty ?? 'Selecione', overflow: TextOverflow.ellipsis),
          items: [
            if (empty != null)
              DropdownMenuItem<T>(value: null, child: Text(empty!)),
            for (final entry in values.entries)
              DropdownMenuItem<T>(
                  value: entry.key,
                  child: Text(entry.value,
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: onChanged,
        ),
      );
}

class SmartSyncPage extends StatefulWidget {
  const SmartSyncPage({super.key, required this.controller});
  final SmartSyncController controller;
  @override
  State<SmartSyncPage> createState() => _SmartSyncPageState();
}

class _SmartSyncPageState extends State<SmartSyncPage> {
  SmartSyncController get c => widget.controller;
  bool loaded = false, history = false, selecting = false;
  final selected = <String>{};
  final _search = TextEditingController();
  String _query = '';
  String _filter = 'Todas';
  bool _showSearch = false;
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(SmartItem item) {
    final e = item.event;
    if (_filter == 'Entradas' && !e.income ||
        _filter == 'Saídas' && e.income ||
        _filter == 'Conferir' &&
            !item.conflict &&
            item.decision.confirmable &&
            !e.complex &&
            item.decision.confidence >= c.options.quickThreshold ||
        _filter == 'Duplicadas' &&
            item.state != SmartState.duplicate &&
            !item.conflict) return false;
    if (_query.isEmpty) return true;
    final text = [
      e.merchant ?? '',
      e.bank,
      _bankName(c, e.packageName, e.bank),
      e.operation.label,
      c.wallets[item.decision.walletId] ?? '',
      c.categoryLabel(item.decision.categoryId) ?? '',
      _money(e.cents, e.currency),
      _date(e.at)
    ].join(' ').toLowerCase();
    return _query.split(RegExp(r'\s+')).every(text.contains);
  }

  @override
  void initState() {
    super.initState();
    c.refresh().whenComplete(() {
      if (mounted) setState(() => loaded = true);
    });
  }

  Future<void> _setup() async {
    await _open<void>(context, _SetupPage(c));
    if (mounted) await c.refresh();
  }

  Future<void> _confirmBatch(List<SmartItem> items) async {
    if (items.isEmpty || c.busy) return;
    final description = items
        .map((e) =>
            '${e.event.merchant ?? e.event.operation.label} · ${_money(e.event.cents, e.event.currency)}\n${c.wallets[e.decision.walletId] ?? 'Conta a conferir'} · ${_date(e.event.at)}')
        .join('\n\n');
    final accepted = await _ask(
        context,
        'Confirmar ${items.length} lançamentos?',
        description,
        'Confirmar seleção');
    if (!mounted || !accepted || c.busy) return;
    await c.confirmMany(items.map((e) => e.id).toList());
    if (mounted && c.error == null)
      setState(() {
        selecting = false;
        selected.clear();
      });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final pending =
              c.items.where((e) => e.state == SmartState.pending).toList();
          final all = history
              ? c.items.where((e) => e.state != SmartState.pending).toList()
              : pending;
          final items = _showSearch ? all.where(_matches).toList() : all;
          final eligible =
              items.where((e) => _batchEligible(c.options, e)).toList();
          final batch = eligible.where((e) => selected.contains(e.id)).toList();
          final firstVisit = !c.options.enabled &&
              c.options.packages.isEmpty &&
              c.items.isEmpty;
          return Scaffold(
            appBar: AppBar(
              title: const FittedBox(
                  fit: BoxFit.scaleDown, child: Text('Centavento Smart Sync')),
              actions: [
                if (!firstVisit)
                  IconButton(
                      tooltip: 'Pesquisar movimentações',
                      icon: Icon(_showSearch ? Icons.search_off : Icons.search),
                      onPressed: selecting
                          ? null
                          : () => setState(() {
                                _showSearch = !_showSearch;
                                if (!_showSearch) {
                                  _filter = 'Todas';
                                  _query = '';
                                  _search.clear();
                                }
                              })),
                IconButton(
                    tooltip: 'Preferências do Smart Sync',
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: c.busy || !loaded
                        ? null
                        : () => _open<void>(context, _PreferencesPage(c))),
              ],
              bottom: c.busy
                  ? const PreferredSize(
                      preferredSize: Size.fromHeight(2),
                      child: LinearProgressIndicator(minHeight: 2))
                  : null,
            ),
            bottomNavigationBar: selecting
                ? SafeArea(
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: FilledButton(
                            onPressed: batch.isEmpty || c.busy
                                ? null
                                : () => _confirmBatch(batch),
                            child: Text('Confirmar seleção (${batch.length})',
                                textAlign: TextAlign.center))))
                : null,
            body: !loaded
                ? const Center(child: CircularProgressIndicator())
                : _Body(
                    child: RefreshIndicator(
                      onRefresh: c.refresh,
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
                        itemCount: items.length + 1,
                        itemBuilder: (context, i) {
                          if (i == 0) {
                            return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (c.error != null)
                                    _Notice(c.error!, error: true),
                                  if (!selecting) ...[
                                    if (firstVisit)
                                      _Welcome(onStart: _setup)
                                    else
                                      _Overview(c, onSetup: _setup),
                                    CategoryTypesLink(c.database,
                                        onReturn: c.refresh),
                                  ],
                                  if (!firstVisit) ...[
                                    Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          if (!selecting) ...[
                                            ChoiceChip(
                                                label: Text(
                                                    'Caixa de entrada (${pending.length})',
                                                    textAlign:
                                                        TextAlign.center),
                                                selected: !history,
                                                onSelected: (_) => setState(
                                                    () => history = false)),
                                            ChoiceChip(
                                                label: const Text('Histórico',
                                                    textAlign:
                                                        TextAlign.center),
                                                selected: history,
                                                onSelected: (_) => setState(
                                                    () => history = true)),
                                          ],
                                          if (selecting ||
                                              (!history && eligible.isNotEmpty))
                                            TextButton(
                                                onPressed: !selecting &&
                                                        !playAccess.plan.batch
                                                    ? () => showPlans(context,
                                                        'A confirmação em lote está disponível no Plus.')
                                                    : () => setState(() {
                                                          selecting =
                                                              !selecting;
                                                          selected.clear();
                                                        }),
                                                child: Text(
                                                    selecting
                                                        ? 'Cancelar seleção'
                                                        : 'Selecionar',
                                                    textAlign:
                                                        TextAlign.center)),
                                        ]),
                                    if (_showSearch && !selecting) ...[
                                      TextField(
                                          controller: _search,
                                          onChanged: (value) => setState(() =>
                                              _query =
                                                  value.trim().toLowerCase()),
                                          decoration: const InputDecoration(
                                              prefixIcon: Icon(Icons.search),
                                              hintText:
                                                  'Banco, loja, categoria ou valor')),
                                      Wrap(
                                          alignment: WrapAlignment.center,
                                          spacing: 6,
                                          children: [
                                            for (final f in const [
                                              'Todas',
                                              'Entradas',
                                              'Saídas',
                                              'Conferir',
                                              'Duplicadas'
                                            ])
                                              ChoiceChip(
                                                  selected: _filter == f,
                                                  label: Text(f,
                                                      textAlign:
                                                          TextAlign.center),
                                                  onSelected: (_) => setState(
                                                      () => _filter = f))
                                          ]),
                                      Text(items.length.toString() +
                                          ' de ' +
                                          all.length.toString() +
                                          ' movimentações'),
                                    ],
                                    if (selecting && eligible.isNotEmpty)
                                      TextButton(
                                          onPressed: () => setState(() {
                                                if (batch.length ==
                                                    eligible.length) {
                                                  selected.clear();
                                                } else {
                                                  selected.addAll(eligible
                                                      .map((x) => x.id));
                                                }
                                              }),
                                          child: Text(
                                              batch.length == eligible.length
                                                  ? 'Limpar seleção'
                                                  : 'Selecionar elegíveis (' +
                                                      eligible.length
                                                          .toString() +
                                                      ')',
                                              textAlign: TextAlign.center)),
                                    if (selecting)
                                      const _Notice(
                                          'Você pode selecionar operações confirmadas que tenham conta, categoria e confiança suficientes.'),
                                    const SizedBox(height: 10),
                                    if (items.isEmpty)
                                      _Panel(
                                          child: Text(_showSearch &&
                                                  all.isNotEmpty
                                              ? 'Nenhum resultado. Confira os filtros.'
                                              : history
                                                  ? 'Aqui aparecerão os registros, vínculos e descartes do período.'
                                                  : 'Tudo em dia. As novas movimentações para revisar aparecerão aqui.')),
                                  ],
                                ]);
                          }
                          final item = items[i - 1];
                          final canSelect =
                              selecting && _batchEligible(c.options, item);
                          return _ItemTile(
                            c,
                            item,
                            checked:
                                selecting ? selected.contains(item.id) : null,
                            onTap: c.busy
                                ? null
                                : selecting
                                    ? canSelect
                                        ? () => setState(() {
                                              if (!selected.add(item.id))
                                                selected.remove(item.id);
                                            })
                                        : null
                                    : () => _open<void>(
                                        context, _ReviewPage(c, item.id)),
                          );
                        },
                      ),
                    ),
                  ),
          );
        },
      );
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onStart});
  final VoidCallback onStart;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Panel(
        highlight: true,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Align(
              alignment: Alignment.centerLeft,
              child: Icon(Icons.notifications_active_outlined,
                  color: theme.colorScheme.primary, size: 36)),
          const SizedBox(height: 20),
          Text('Do aviso ao lançamento',
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          const Text(
              'Confira compras, Pix e recebimentos em uma caixa de entrada. Você escolhe os aplicativos e aprova cada lançamento no modo assistido.'),
          const SizedBox(height: 12),
          const _Notice(
              'O processamento acontece neste aparelho, sem pedir senha bancária.',
              icon: Icons.lock_outline_rounded),
          FilledButton(
              onPressed: onStart,
              child: const Text('Configurar Smart Sync',
                  textAlign: TextAlign.center)),
        ]));
  }
}

class _Overview extends StatelessWidget {
  const _Overview(this.c, {required this.onSetup});
  final SmartSyncController c;
  final VoidCallback onSetup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = c.status;
    final active = c.options.enabled &&
        status.enabled &&
        status.granted &&
        status.connected;
    final headline = !c.options.enabled
        ? 'Captura desativada'
        : !status.granted
            ? 'Acesso necessário'
            : active
                ? 'Captura ativa'
                : 'Aguardando o Android';
    final last = status.lastReceivedAt ??
        c.items.firstOrNull?.receivedAt ??
        c.items.firstOrNull?.event.at;
    final colors = theme.colorScheme;
    final signal = active
        ? (theme.brightness == Brightness.dark
            ? const Color(0xff81dfbc)
            : const Color(0xff00654f))
        : colors.primary;
    int count(SmartState state) =>
        c.items.where((item) => item.state == state).length;
    final stats = [
      ('Pendentes', count(SmartState.pending), Icons.inbox_rounded),
      ('Automáticas', count(SmartState.automatic), Icons.bolt_rounded),
      ('Detectadas', c.items.length, Icons.notifications_none_rounded),
    ];
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(signal.withOpacity(.18), colors.surface),
              colors.surface
            ]),
        border: Border.all(color: signal.withOpacity(.27)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
              backgroundColor: signal.withOpacity(.14),
              child: Icon(
                  active ? Icons.sensors_rounded : Icons.sensors_off_rounded,
                  color: signal)),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(headline,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                Text(c.effectiveMode.label,
                    style: theme.textTheme.bodySmall?.copyWith(color: signal)),
              ])),
          IconButton(
              tooltip: 'Atualizar serviço',
              onPressed: c.busy ? null : c.refresh,
              icon: const Icon(Icons.refresh_rounded)),
        ]),
        if (status.untrusted.isNotEmpty)
          const _Notice(
              'Um aplicativo foi removido ou sua assinatura mudou. Confira a origem antes de remover e vincular novamente.',
              error: true),
        const SizedBox(height: 12),
        Text(c.options.packages.isEmpty
            ? 'Nenhum aplicativo selecionado'
            : c.options.packages.map((s) => _bankName(c, s)).join(' • ')),
        Text(
            last == null
                ? 'Nenhuma notificação processada'
                : 'Último aviso · ${_date(last)}',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant)),
        if (!active)
          FilledButton.tonal(
              onPressed: c.busy
                  ? null
                  : !c.options.enabled || c.options.packages.isEmpty
                      ? onSetup
                      : !status.granted
                          ? c.openSettings
                          : c.refresh,
              child: Text(
                  !c.options.enabled || c.options.packages.isEmpty
                      ? 'Configurar Smart Sync'
                      : !status.granted
                          ? 'Gerenciar acesso'
                          : 'Verificar agora',
                  textAlign: TextAlign.center)),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, box) {
          final narrow =
              box.maxWidth < 270 * MediaQuery.textScalerOf(context).scale(1);
          return Flex(
              direction: narrow ? Axis.vertical : Axis.horizontal,
              children: [
                for (final (label, value, icon) in stats)
                  SizedBox(
                      width: narrow ? box.maxWidth : box.maxWidth / 3,
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Flex(
                              direction:
                                  narrow ? Axis.horizontal : Axis.vertical,
                              children: [
                                Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(icon, size: 18, color: signal),
                                  const SizedBox(width: 5),
                                  Text('$value',
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold))
                                ]),
                                if (narrow) const SizedBox(width: 14),
                                Text(label,
                                    style: theme.textTheme.bodySmall,
                                    textAlign: TextAlign.center),
                              ])))
              ]);
        }),
        Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 10),
                title: Text('Detalhes da captura',
                    style: theme.textTheme.labelLarge),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(status.granted ? 'Acesso permitido' : 'Sem permissão'),
                  Text('Na fila · ${status.pending}'),
                  Text('Duplicadas · ${status.duplicates}'),
                  Text(
                      'Descartadas · ${status.discarded + count(SmartState.ignored)}'),
                  if (c.items.any((e) => e.state != SmartState.pending))
                    Text(
                        'Mais recente · ${_stateLabel(c.items.firstWhere((e) => e.state != SmartState.pending).state)}'),
                ])),
      ]),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile(this.c, this.item, {this.onTap, this.checked});
  final SmartSyncController c;
  final SmartItem item;
  final VoidCallback? onTap;
  final bool? checked;

  @override
  Widget build(BuildContext context) {
    final event = item.event, decision = item.decision;
    final theme = Theme.of(context);
    final pending = item.state == SmartState.pending;
    return _Panel(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (checked != null)
              Checkbox(
                  value: checked,
                  onChanged: onTap == null ? null : (_) => onTap!()),
            Expanded(
                child: Text(event.merchant ?? event.operation.label,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold))),
            if (onTap != null && checked == null)
              const Icon(Icons.chevron_right),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Icon(
                event.income
                    ? Icons.south_west_rounded
                    : Icons.north_east_rounded,
                size: 18,
                color: theme.colorScheme.primary),
            const SizedBox(width: 6),
            Expanded(
                child: Text(_money(event.cents, event.currency),
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 6),
          Text(
              '${_bankName(c, event.packageName, event.bank)} · ${_date(event.at)}',
              style: theme.textTheme.bodySmall),
          Text('${event.operation.label} · ${event.status.label}'),
          Row(children: [
            if (c.categoryDetails.containsKey(decision.categoryId))
              _SmartIcon(c, decision.categoryId!),
            Expanded(
                child: Text(
                    '${c.wallets[decision.walletId] ?? 'Sem conta'} · ${c.categoryLabel(decision.categoryId) ?? 'Sem categoria'}')),
          ]),
          const SizedBox(height: 8),
          Text(
              '${pending ? _level(c.options, item) : _stateLabel(item.state)} · ${decision.confidence}/100',
              style: theme.textTheme.labelLarge
                  ?.copyWith(color: theme.colorScheme.primary)),
          if (pending) Text(decision.reason, style: theme.textTheme.bodySmall),
        ]));
  }
}
