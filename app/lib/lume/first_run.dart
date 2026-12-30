import 'package:budget/functions.dart' show getDevicesDefaultCurrencyCode;
import 'package:budget/lume/play_access.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:flutter/material.dart';

/// Examples are presentation only. A tour never writes sample ledger entries.
class FirstRunTour extends StatefulWidget {
  const FirstRunTour({
    required this.onFinish,
    required this.onRestore,
    required this.busy,
    super.key,
  });

  final ValueChanged<String> onFinish;
  final VoidCallback onRestore;
  final bool busy;

  @override
  State<FirstRunTour> createState() => _FirstRunTourState();
}

class _FirstRunTourState extends State<FirstRunTour> {
  static const _steps = [
    (
      'Centavento',
      'Acompanhe o dinheiro que entra, o que sai e o que ainda vai vencer. Comece sem cadastro.'
    ),
    (
      'Registre um lançamento',
      'Toque na caneta no Início. Digite o título, escolha a categoria e informe o valor. Confira o resultado no Extrato.'
    ),
    (
      'Organize vencimentos',
      'No lançamento, escolha Por vir e defina o vencimento. Em Mais, abra Agendado para marcar a conta como paga ou reabri-la.'
    ),
    (
      'Acompanhe seus gastos',
      'Abra Orçamentos, toque em Adicionar orçamento e defina um limite e um período. Acompanhe quanto ainda pode gastar.'
    ),
    (
      'Guarde uma cópia',
      'Em Mais, abra Backup e sincronização. Salve em uma pasta, conecte o Google Drive ou use seu próprio servidor.'
    ),
  ];

  final _scroll = ScrollController();
  int _index = 0;
  bool _income = false;
  bool _paid = false;
  late String _currency =
      isPlayEdition ? 'brl' : getDevicesDefaultCurrencyCode();
  bool get _last => _index == _steps.length - 1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _move(int offset) {
    final next = _index + offset;
    if (widget.busy || next < 0 || next >= _steps.length) return;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _index = next);
  }

  void _finish() {
    if (!widget.busy) widget.onFinish(_currency);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final (title, description) = _steps[_index];
    final heading = Text(title,
        style: text.headlineLarge?.copyWith(
            fontSize: _index == 0 ? 42 : 34, height: 1.12, letterSpacing: -.5));

    return PopScope(
      canPop: _index == 0 && !widget.busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _move(-1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 570),
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 12, 0),
                  child: Row(children: [
                    if (_index > 0)
                      IconButton(
                        tooltip: 'Voltar',
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: widget.busy ? null : () => _move(-1),
                      ),
                    Expanded(
                        child: Semantics(
                      liveRegion: true,
                      label: 'Etapa ' +
                          (_index + 1).toString() +
                          ' de ' +
                          _steps.length.toString(),
                      child: ExcludeSemantics(
                          child: FittedBox(
                              alignment: Alignment.centerLeft,
                              fit: BoxFit.scaleDown,
                              child: Text(
                                  (_index + 1).toString() +
                                      ' de ' +
                                      _steps.length.toString(),
                                  style: text.labelLarge?.copyWith(
                                      color: scheme.onSurfaceVariant)))),
                    )),
                    if (!_last)
                      Flexible(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.center,
                          child: TextButton(
                              onPressed: widget.busy ? null : _finish,
                              child: const Text('Pular tour',
                                  textAlign: TextAlign.center)),
                        ),
                      ),
                  ]),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  child: Row(children: [
                    for (var i = 0; i < _steps.length; i++)
                      Expanded(
                          child: Container(
                        height: 4,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3),
                          color: i <= _index
                              ? scheme.primary
                              : scheme.surfaceContainerHighest,
                        ),
                      )),
                  ]),
                ),
                Expanded(
                    child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragEnd: (details) {
                    final speed = details.primaryVelocity ?? 0;
                    if (speed.abs() > 240) _move(speed < 0 ? 1 : -1);
                  },
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      controller: _scroll,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 22, vertical: 18),
                          child: AnimatedSwitcher(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 165),
                            child: Column(
                              key: ValueKey(_index),
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_index == 0) ...[
                                  const Align(
                                      alignment: Alignment.centerLeft,
                                      child: CentaventoLogo(size: 84)),
                                  const SizedBox(height: 18),
                                ],
                                Semantics(
                                    header: true,
                                    liveRegion: true,
                                    child: _index == 0
                                        ? FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerLeft,
                                            child: heading)
                                        : heading),
                                const SizedBox(height: 12),
                                Text(description,
                                    style: text.bodyLarge?.copyWith(
                                        height: 1.45,
                                        color: scheme.onSurfaceVariant)),
                                const SizedBox(height: 22),
                                _example(context),
                                if (_index == 0) ...[
                                  const SizedBox(height: 14),
                                  OutlinedButton.icon(
                                    onPressed:
                                        widget.busy ? null : widget.onRestore,
                                    icon: const Icon(
                                        Icons.settings_backup_restore_rounded),
                                    label: const Text('Restaurar um backup', textAlign: TextAlign.center),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                )),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: widget.busy
                          ? null
                          : _last
                              ? _finish
                              : () => _move(1),
                      icon: Icon(_last
                          ? Icons.check_rounded
                          : Icons.arrow_forward_rounded),
                      label: Text(widget.busy
                          ? 'Preparando…'
                          : _last
                              ? 'Abrir Centavento'
                              : _index == 0
                                  ? 'Começar'
                                  : 'Próximo', textAlign: TextAlign.center),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _example(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final prefix = switch (_currency) {
      'brl' => r'R$',
      'usd' => r'US$',
      'eur' => '€',
      _ => _currency.toUpperCase()
    };
    final device = getDevicesDefaultCurrencyCode();
    final currencies = {
      'brl': 'Real brasileiro · BRL',
      'usd': 'Dólar · USD',
      'eur': 'Euro · EUR'
    };
    currencies.putIfAbsent(device, () => device.toUpperCase());
    Widget title(String glyph, String name, IconData icon) => Row(children: [
          CentaventoGlyph(
              name: glyph, color: scheme.primary, fallback: icon, size: 24),
          const SizedBox(width: 10),
          Expanded(child: Text(name, style: text.titleMedium)),
        ]);
    final children = switch (_index) {
      0 => <Widget>[
          title('wallet', 'Moeda da primeira conta',
              Icons.account_balance_wallet_outlined),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _currency,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Moeda'),
            items: [
              for (final item in currencies.entries)
                DropdownMenuItem(
                    value: item.key,
                    child: Text(item.value,
                        maxLines: 1, overflow: TextOverflow.ellipsis))
            ],
            onChanged: widget.busy
                ? null
                : (v) {
                    if (v != null) setState(() => _currency = v);
                  },
          ),
        ],
      1 => <Widget>[
          title('new-entry', 'Experimente no exemplo', Icons.edit_outlined),
          const SizedBox(height: 10),
          Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
            for (final income in [false, true])
              ChoiceChip(
                  label: Text(income ? 'Receita' : 'Despesa', textAlign: TextAlign.center),
                  selected: income == _income,
                  onSelected: (_) => setState(() => _income = income)),
          ]),
          const Divider(height: 26),
          Text(_income ? 'Salário' : 'Mercado', style: text.bodyLarge),
          Text(
              (_income ? '+ ' : '− ') +
                  prefix +
                  (_income ? ' 2.500,00' : ' 85,00'),
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        ],
      2 => <Widget>[
          title('utilities', 'Exemplo de vencimento',
              Icons.calendar_month_rounded),
          const SizedBox(height: 12),
          Text('Energia · ' + prefix + ' 120,00', style: text.titleMedium),
          const SizedBox(height: 6),
          Text(_paid ? 'Pago' : 'Por vir · Amanhã',
              style: text.bodyMedium?.copyWith(color: scheme.primary)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
              icon: Icon(_paid ? Icons.undo_rounded : Icons.done_rounded),
              onPressed: () => setState(() => _paid = !_paid),
              label: Text(_paid ? 'Marcar como não pago' : 'Marcar como pago', textAlign: TextAlign.center)),
        ],
      3 => <Widget>[
          title('budgets', 'Exemplo de orçamento', Icons.donut_large),
          const SizedBox(height: 14),
          Text('Alimentação · ' + prefix + ' 500,00', style: text.titleMedium),
          const SizedBox(height: 12),
          const LinearProgressIndicator(
              value: .6,
              minHeight: 8,
              borderRadius: BorderRadius.all(Radius.circular(10)),
              semanticsLabel: '60% do orçamento usado'),
          const SizedBox(height: 10),
          Text('Você gastou ' +
              prefix +
              ' 300,00. Restam ' +
              prefix +
              ' 200,00.'),
        ],
      _ => <Widget>[
          title('backup', 'Google Drive', Icons.cloud_outlined),
          const SizedBox(height: 8),
          const Text(
              'No novo celular, conecte a mesma conta e toque em Ver cópias.'),
          const Divider(height: 30),
          title('receipt-check', 'Smart Sync', Icons.notifications_outlined),
          const SizedBox(height: 8),
          const Text(
              'Em Mais, escolha quais bancos podem gerar sugestões. Revise cada lançamento antes de confirmar.'),
        ],
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
            scheme.primary.withOpacity(.055), scheme.surfaceContainer),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.primary.withOpacity(.32)),
      ),
      child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children)),
    );
  }
}
