import 'dart:convert';

import 'package:budget/database/tables.dart' show FinanceDatabase;
import 'package:budget/struct/databaseGlobal.dart' show database;
import 'package:drift/drift.dart'
    show QueryRow, TableUpdate, TableUpdateQuery, Variable;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import 'investment_book.dart';

class InvestmentStore {
  InvestmentStore(this._db);

  final FinanceDatabase _db;
  static const _table = 'centavento_portable_preferences';

  Stream<List<InvestmentPosition>> watch() {
    return Stream<void>.multi((controller) {
      final changes = _db
          .tableUpdates(const TableUpdateQuery.onTableName(_table))
          .listen((_) => controller.add(null),
              onError: controller.addError, onDone: controller.close);
      controller.onCancel = changes.cancel;
      controller.add(null);
    }).asyncMap((_) => _load());
  }

  Future<List<InvestmentPosition>> _load() async {
    final rows = await _db.customSelect(
      'SELECT pref_key, value_json FROM $_table WHERE pref_key GLOB ?',
      variables: [Variable.withString('$investmentPositionPreferencePrefix*')],
    ).get();
    return rows.map(_decodeRow).toList()
      ..sort((left, right) =>
          left.name.toLowerCase().compareTo(right.name.toLowerCase()));
  }

  static InvestmentPosition _decodeRow(QueryRow row) {
    final position =
        InvestmentPosition.fromJson(jsonDecode(row.read<String>('value_json')));
    if (position == null ||
        row.read<String>('pref_key') !=
            investmentPositionPreferencePrefix + position.id) {
      throw const FormatException('Não foi possível ler uma aplicação salva.');
    }
    return position;
  }

  Future<void> save(InvestmentPosition position,
          {InvestmentPosition? previous}) =>
      _change(position: position, previous: previous);

  Future<void> delete(InvestmentPosition position) =>
      _change(previous: position);

  Future<void> _change({
    InvestmentPosition? position,
    InvestmentPosition? previous,
  }) async {
    final key = investmentPositionPreferencePrefix + (previous ?? position!).id;
    final data = position?.toJson();
    if (data != null && !isInvestmentPositionPreferenceValue(key, data)) {
      throw const FormatException('Confira os dados da aplicação.');
    }
    return _db.transaction(() async {
      final current = await _db.customSelect(
        'SELECT pref_key, value_json FROM $_table WHERE pref_key = ?',
        variables: [Variable.withString(key)],
      ).getSingleOrNull();
      if (jsonEncode(current == null ? null : _decodeRow(current).toJson()) !=
          jsonEncode(previous?.toJson())) {
        throw StateError(
            'A aplicação foi alterada. Abra a versão atual para continuar.');
      }
      if (data == null) {
        await _db
            .customStatement('DELETE FROM $_table WHERE pref_key = ?', [key]);
      } else {
        await _db.customStatement(
          'INSERT INTO $_table (pref_key, value_json) VALUES (?, ?) '
          'ON CONFLICT(pref_key) DO UPDATE SET value_json = excluded.value_json',
          [key, jsonEncode(data)],
        );
      }
      _db.notifyUpdates({const TableUpdate(_table)});
    });
  }
}

NumberFormat _money(String currency) =>
    NumberFormat.simpleCurrency(locale: 'pt_BR', name: currency);

String _amountText(double amount, int decimals) {
  final format = NumberFormat.decimalPatternDigits(
    locale: 'pt_BR',
    decimalDigits: decimals,
  )..turnOffGrouping();
  return format.format(amount);
}

String? _validateCurrency(String? value) =>
    value != null && RegExp(r'^[A-Za-z]{3}$').hasMatch(value.trim())
        ? null
        : 'Informe um código de três letras.';

String _friendlyError(Object error) {
  if (error is FormatException) return error.message;
  if (error is StateError) return error.message;
  return 'Não foi possível concluir a operação. Tente novamente.';
}

class InvestmentsPage extends StatefulWidget {
  const InvestmentsPage({super.key, this.backButton = true});

  final bool backButton;

  @override
  State<InvestmentsPage> createState() => _InvestmentsPageState();
}

class _InvestmentsPageState extends State<InvestmentsPage> {
  late final _store = InvestmentStore(database);
  late final _positions = _store.watch();
  final _scroll = ScrollController();
  var _calculator = false;
  InvestmentPosition? _scenario;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _openCalculator([InvestmentPosition? position]) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      if (position != null) _scenario = position;
      _calculator = true;
    });
  }

  Future<void> _edit([InvestmentPosition? position]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _PositionEditor(store: _store, position: position),
    );
    if (mounted && saved == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aplicação salva.')),
      );
    }
  }

  Future<void> _remove(InvestmentPosition position) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowAlignment: OverflowBarAlignment.center,
        title: const Text('Remover aplicação?'),
        content: Text('“${position.name}” será removida da sua carteira.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar', textAlign: TextAlign.center)),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remover', textAlign: TextAlign.center)),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await _store.delete(position);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aplicação removida.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_friendlyError(error))),
        );
      }
    }
  }

  Widget _portfolio() => StreamBuilder<List<InvestmentPosition>>(
        stream: _positions,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const SliverToBoxAdapter(
              child: Text('Não foi possível carregar a carteira.'),
            );
          }
          if (!snapshot.hasData) {
            return const SliverToBoxAdapter(child: LinearProgressIndicator());
          }
          final positions = snapshot.data!;
          final currencies = <String, ({double invested, double value})>{};
          for (final position in positions) {
            final total =
                currencies[position.currency] ?? (invested: 0.0, value: 0.0);
            currencies[position.currency] = (
              invested: total.invested + position.invested,
              value: total.value + position.value,
            );
          }
          final theme = Theme.of(context);
          final accent = theme.colorScheme.primary;
          return SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        Text('Carteira', style: theme.textTheme.headlineSmall),
                        FilledButton.tonalIcon(
                          onPressed: _edit,
                          icon: const Icon(Icons.add),
                          label: const Text('Nova aplicação', textAlign: TextAlign.center),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                        'Registre suas posições e atualize o valor quando quiser.'),
                    const SizedBox(height: 16),
                    if (positions.isEmpty)
                      const Card(
                        child: ListTile(
                          leading: Icon(Icons.account_balance_wallet_outlined),
                          title: Text('Sua carteira está vazia'),
                          subtitle: Text(
                              'Adicione uma aplicação para acompanhar o valor investido e o valor atual.'),
                        ),
                      ),
                    for (final entry in currencies.entries)
                      Card(
                        color: Color.alphaBlend(
                            accent.withOpacity(.07), theme.colorScheme.surface),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(color: accent.withOpacity(.28)),
                        ),
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Valor atual · ${entry.key}',
                                  style: theme.textTheme.labelLarge),
                              const SizedBox(height: 5),
                              Text(_money(entry.key).format(entry.value.value),
                                  style: theme.textTheme.headlineMedium),
                              const SizedBox(height: 14),
                              _AmountRow(
                                  label: 'Total aplicado',
                                  value: _money(entry.key)
                                      .format(entry.value.invested)),
                              _AmountRow(
                                  label: 'Variação',
                                  value: _money(entry.key).format(
                                      entry.value.value -
                                          entry.value.invested)),
                            ],
                          ),
                        ),
                      ),
                    if (positions.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Aplicações registradas',
                          style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
              SliverList.builder(
                itemCount: positions.length,
                itemBuilder: (context, index) {
                  final position = positions[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      onTap: () => _edit(position),
                      title: Text(position.name),
                      subtitle: Text([
                        position.kind.label,
                        if (position.institution.isNotEmpty)
                          position.institution,
                        _money(position.currency).format(position.value),
                      ].join(' · ')),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Opções de ${position.name}',
                        onSelected: (action) {
                          switch (action) {
                            case 'edit':
                              _edit(position);
                            case 'simulate':
                              _openCalculator(position);
                            case 'delete':
                              _remove(position);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: 'edit', child: Text('Editar aplicação')),
                          PopupMenuItem(
                              value: 'simulate',
                              child: Text('Simular rendimento')),
                          PopupMenuItem(
                              value: 'delete',
                              child: Text('Remover aplicação')),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Investimentos'),
          automaticallyImplyLeading: widget.backButton,
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: CustomScrollView(
                controller: _scroll,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    sliver: SliverToBoxAdapter(
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('Carteira', textAlign: TextAlign.center),
                            avatar: const Icon(
                                Icons.account_balance_wallet_outlined,
                                size: 18),
                            selected: !_calculator,
                            onSelected: (selected) {
                              if (selected) {
                                if (_scroll.hasClients) _scroll.jumpTo(0);
                                setState(() => _calculator = false);
                              }
                            },
                          ),
                          ChoiceChip(
                            label: const Text('Simulador', textAlign: TextAlign.center),
                            avatar:
                                const Icon(Icons.calculate_outlined, size: 18),
                            selected: _calculator,
                            onSelected: (selected) {
                              if (selected) _openCalculator();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Keep the wallet subscribed while the simulator is open.
                  SliverOffstage(
                    offstage: _calculator,
                    sliver: SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                      sliver: ExcludeFocus(
                        excluding: _calculator,
                        child: _portfolio(),
                      ),
                    ),
                  ),
                  SliverOffstage(
                    offstage: !_calculator,
                    sliver: SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                      sliver: SliverToBoxAdapter(
                        child: ExcludeFocus(
                          excluding: !_calculator,
                          child: _CompoundCalculator(
                              key: ObjectKey(_scenario), position: _scenario),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _PositionEditor extends StatefulWidget {
  const _PositionEditor({required this.store, this.position});

  final InvestmentStore store;
  final InvestmentPosition? position;

  @override
  State<_PositionEditor> createState() => _PositionEditorState();
}

class _PositionEditorState extends State<_PositionEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.position?.name);
  late final _institution =
      TextEditingController(text: widget.position?.institution);
  late final _currency =
      TextEditingController(text: widget.position?.currency ?? 'BRL');
  late final _invested = TextEditingController(
      text: widget.position == null
          ? null
          : _amountText(widget.position!.invested, widget.position!.decimals));
  late final _value = TextEditingController(
      text: widget.position == null
          ? null
          : _amountText(widget.position!.value, widget.position!.decimals));
  late var _kind = widget.position?.kind ?? InvestmentKind.fixedIncome;
  var _saving = false;
  String? _error;

  String get _code => _currency.text.trim().toUpperCase();
  int get _decimals => _money(_code).decimalDigits?.clamp(0, 4) ?? 2;

  @override
  void dispose() {
    for (final field in [_name, _institution, _currency, _invested, _value]) {
      field.dispose();
    }
    super.dispose();
  }

  String? _validateAmount(String? value) {
    if (_validateCurrency(_currency.text) != null) return null;
    return investmentMinorUnits(value ?? '', _decimals) == null
        ? 'Informe um valor válido em $_code.'
        : null;
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final position = InvestmentPosition(
      id: widget.position?.id ?? const Uuid().v4(),
      name: _name.text.trim(),
      kind: _kind,
      currency: _code,
      decimals: _decimals,
      investedMinor: investmentMinorUnits(_invested.text, _decimals)!,
      valueMinor: investmentMinorUnits(_value.text, _decimals)!,
      institution: _institution.text.trim(),
    );
    try {
      await widget.store.save(position, previous: widget.position);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    actionsAlignment: MainAxisAlignment.center,
    actionsOverflowAlignment: OverflowBarAlignment.center,
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        title: Text(
            widget.position == null ? 'Nova aplicação' : 'Editar aplicação'),
        content: SizedBox(
          width: 420,
          child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Nome'),
                    textCapitalization: TextCapitalization.sentences,
                    maxLength: 80,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Informe um nome.'
                        : null,
                  ),
                  DropdownButtonFormField<InvestmentKind>(
                    value: _kind,
                    decoration: const InputDecoration(labelText: 'Tipo'),
                    isExpanded: true,
                    items: [
                      for (final kind in InvestmentKind.values)
                        DropdownMenuItem(value: kind, child: Text(kind.label)),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _kind = value!),
                  ),
                  TextFormField(
                    controller: _institution,
                    maxLength: 80,
                    decoration: const InputDecoration(
                        labelText: 'Instituição (opcional)'),
                    textCapitalization: TextCapitalization.words,
                  ),
                  TextFormField(
                    controller: _currency,
                    maxLength: 3,
                    decoration: const InputDecoration(
                        labelText: 'Moeda', hintText: 'BRL'),
                    textCapitalization: TextCapitalization.characters,
                    validator: _validateCurrency,
                  ),
                  _DecimalField(
                    controller: _invested,
                    label: 'Valor investido',
                    validator: _validateAmount,
                  ),
                  _DecimalField(
                    controller: _value,
                    label: 'Valor atual',
                    validator: _validateAmount,
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ),
                ],
              )),
        ),
        actions: [
          TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              child: const Text('Cancelar', textAlign: TextAlign.center)),
          FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Salvando…' : 'Salvar', textAlign: TextAlign.center)),
        ],
      );
}

class _DecimalField extends StatelessWidget {
  const _DecimalField({
    required this.controller,
    required this.label,
    required this.validator,
    this.signed = false,
  });
  final TextEditingController controller;
  final String label;
  final String? Function(String?) validator;
  final bool signed;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType:
            TextInputType.numberWithOptions(decimal: true, signed: signed),
        decoration: InputDecoration(labelText: label),
        validator: validator,
      );
}

class _CompoundCalculator extends StatefulWidget {
  const _CompoundCalculator({super.key, this.position});
  final InvestmentPosition? position;

  @override
  State<_CompoundCalculator> createState() => _CompoundCalculatorState();
}

class _CompoundCalculatorState extends State<_CompoundCalculator> {
  final _form = GlobalKey<FormState>();
  final _result = GlobalKey();
  late final _principal = TextEditingController(
      text: widget.position == null
          ? '0'
          : _amountText(widget.position!.value, widget.position!.decimals));
  late final _currency =
      TextEditingController(text: widget.position?.currency ?? 'BRL');
  final _contribution = TextEditingController(text: '0');
  final _rate = TextEditingController();
  final _duration = TextEditingController(text: '12');
  var _rateInterval = InvestmentInterval.year;
  var _contributionInterval = InvestmentInterval.month;
  var _durationInterval = InvestmentInterval.month;
  var _viewInterval = InvestmentInterval.month;
  List<InvestmentProjection>? _projection;
  String? _projectionCurrency;
  String? _error;

  @override
  void dispose() {
    for (final field in [
      _principal,
      _currency,
      _contribution,
      _rate,
      _duration
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  String? _validateAmount(String? value) {
    final result = parseInvestmentNumber(value ?? '');
    return result == null || result < 0
        ? 'Informe um valor a partir de zero.'
        : null;
  }

  String? _validateRate(String? value) {
    final result = parseInvestmentNumber(value ?? '');
    return result == null || result <= -100
        ? 'Informe uma taxa acima de −100%.'
        : null;
  }

  String? _validateDuration(String? value) {
    final result = int.tryParse(value?.trim() ?? '');
    final max = maxSimulationMonths ~/ _durationInterval.months;
    return result == null || result < 1 || result > max
        ? 'Informe um prazo inteiro de 1 a $max.'
        : null;
  }

  void _calculate() {
    if (!_form.currentState!.validate()) return;
    try {
      final months =
          int.parse(_duration.text.trim()) * _durationInterval.months;
      final result = simulateCompoundInterest(
        principal: parseInvestmentNumber(_principal.text)!,
        regularContribution: parseInvestmentNumber(_contribution.text)!,
        ratePercent: parseInvestmentNumber(_rate.text)!,
        rateInterval: _rateInterval,
        contributionInterval: _contributionInterval,
        months: months,
      );
      setState(() {
        _projection = result;
        _projectionCurrency = _currency.text.trim().toUpperCase();
        _viewInterval =
            months <= 24 ? InvestmentInterval.month : InvestmentInterval.year;
        _error = null;
      });
      FocusScope.of(context).unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final resultContext = _result.currentContext;
        if (mounted && resultContext != null) {
          Scrollable.ensureVisible(resultContext, alignment: .06);
        }
      });
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  Widget _intervalField(String label, InvestmentInterval value,
          ValueChanged<InvestmentInterval> changed,
          {bool duration = false}) =>
      DropdownButtonFormField<InvestmentInterval>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final interval in InvestmentInterval.values)
            DropdownMenuItem(
                value: interval,
                child: Text(duration
                    ? (interval == InvestmentInterval.month ? 'Meses' : 'Anos')
                    : interval.label)),
        ],
        onChanged: (value) => setState(() {
          changed(value!);
          _projection = null;
          _error = null;
        }),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Juros compostos', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        if (widget.position != null)
          Text('Simulação para ${widget.position!.name}'),
        const Text(
            'Use uma taxa efetiva. Os aportes entram no fim do período escolhido.'),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _form,
              onChanged: () {
                if (_projection != null || _error != null) {
                  setState(() {
                    _projection = null;
                    _error = null;
                  });
                }
              },
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _pair(
                      _DecimalField(
                          controller: _principal,
                          label: 'Valor inicial',
                          validator: _validateAmount),
                      TextFormField(
                        controller: _currency,
                        maxLength: 3,
                        decoration: const InputDecoration(
                            labelText: 'Moeda', counterText: ''),
                        textCapitalization: TextCapitalization.characters,
                        validator: _validateCurrency,
                      ),
                    ),
                    _pair(
                      _DecimalField(
                          controller: _contribution,
                          label: 'Valor do aporte',
                          validator: _validateAmount),
                      _intervalField(
                          'Frequência do aporte',
                          _contributionInterval,
                          (value) => _contributionInterval = value),
                    ),
                    _pair(
                      _DecimalField(
                          controller: _rate,
                          label: 'Taxa efetiva (%)',
                          signed: true,
                          validator: _validateRate),
                      _intervalField('Período da taxa', _rateInterval,
                          (value) => _rateInterval = value),
                    ),
                    _pair(
                      TextFormField(
                        controller: _duration,
                        decoration: const InputDecoration(labelText: 'Prazo'),
                        keyboardType: TextInputType.number,
                        validator: _validateDuration,
                      ),
                      _intervalField('Unidade do prazo', _durationInterval,
                          (value) => _durationInterval = value,
                          duration: true),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _calculate,
                      icon: const Icon(Icons.calculate_outlined),
                      label: const Text('Calcular projeção', textAlign: TextAlign.center),
                    ),
                    if (_error != null)
                      Text(_error!,
                          style: TextStyle(color: theme.colorScheme.error)),
                  ]),
            ),
          ),
        ),
        if (_projection != null) ...[
          const SizedBox(height: 16),
          _ProjectionCard(
            key: _result,
            rows: _projection!,
            currency: _projectionCurrency!,
            interval: _viewInterval,
            onIntervalChanged: (value) => setState(() => _viewInterval = value),
          ),
        ],
      ],
    );
  }

  Widget _pair(Widget left, Widget right) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: LayoutBuilder(builder: (context, constraints) {
          if (constraints.maxWidth < 280 ||
              MediaQuery.textScalerOf(context).scale(16) > 20) {
            return Column(children: [left, const SizedBox(height: 8), right]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: left),
            const SizedBox(width: 12),
            Expanded(child: right),
          ]);
        }),
      );
}

class _ProjectionCard extends StatelessWidget {
  const _ProjectionCard({
    super.key,
    required this.rows,
    required this.currency,
    required this.interval,
    required this.onIntervalChanged,
  });

  final List<InvestmentProjection> rows;
  final String currency;
  final InvestmentInterval interval;
  final ValueChanged<InvestmentInterval> onIntervalChanged;

  String _period(InvestmentProjection row) {
    if (row.month == 0) return 'Início';
    if (interval == InvestmentInterval.year && row.month % 12 == 0) {
      return 'Ano ${row.month ~/ 12}';
    }
    return 'Mês ${row.month}';
  }

  @override
  Widget build(BuildContext context) {
    final format = _money(currency);
    final theme = Theme.of(context);
    final finalRow = rows.last;
    final shown = rows
        .where((row) =>
            row.month % interval.months == 0 || row.month == finalRow.month)
        .toList();
    final lineColor = theme.colorScheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Saldo projetado', style: theme.textTheme.titleMedium),
          Text(format.format(finalRow.balance),
              style: theme.textTheme.headlineSmall),
          const SizedBox(height: 12),
          _AmountRow(
              label: 'Valor aplicado',
              value: format.format(finalRow.contributed)),
          _AmountRow(
              label: 'Rendimento',
              value: format.format(finalRow.balance - finalRow.contributed)),
          const SizedBox(height: 12),
          const Text(
              'Valores brutos estimados, antes de impostos, taxas e inflação.'),
          const SizedBox(height: 12),
          Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
            for (final item in InvestmentInterval.values)
              ChoiceChip(
                label: Text('Visão ${item.label.toLowerCase()}', textAlign: TextAlign.center),
                selected: interval == item,
                onSelected: (_) => onIntervalChanged(item),
              ),
          ]),
          const SizedBox(height: 14),
          Semantics(
            label: 'Evolução do saldo estimado durante a simulação',
            child: SizedBox(
              height: 145,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: finalRow.month.toDouble(),
                  minY: 0,
                  maxY: rows.every((row) => row.balance == 0) ? 1 : null,
                  titlesData: const FlTitlesData(show: false),
                  borderData: FlBorderData(show: false),
                  gridData: const FlGridData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipColor: (_) =>
                          theme.colorScheme.surfaceContainerHighest,
                      getTooltipItems: (spots) => [
                        for (final spot in spots)
                          LineTooltipItem(
                            '${_period(rows[spot.x.round()])}\n'
                            '${format.format(spot.y)}',
                            TextStyle(color: theme.colorScheme.onSurface),
                          ),
                      ],
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: shown
                          .map((row) =>
                              FlSpot(row.month.toDouble(), row.balance))
                          .toList(),
                      color: lineColor,
                      barWidth: 2.5,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                          show: true, color: lineColor.withOpacity(.13)),
                    ),
                  ],
                ),
                duration: Duration.zero,
              ),
            ),
          ),
          const SizedBox(height: 8),
          _AmountRow(label: 'Fim da projeção', value: _period(finalRow)),
          TextButton.icon(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                actionsAlignment: MainAxisAlignment.center,
                actionsOverflowAlignment: OverflowBarAlignment.center,
                title: Text('Evolução ${interval.label.toLowerCase()}'),
                content: SizedBox(
                  height: 340,
                  width: 420,
                  child: ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (context, index) {
                      final row = shown[index];
                      return ListTile(
                        title: _AmountRow(
                            label: _period(row),
                            value: format.format(row.balance)),
                        subtitle:
                            Text('Aplicado ${format.format(row.contributed)}'),
                      );
                    },
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Fechar', textAlign: TextAlign.center))
                ],
              ),
            ),
            icon: const Icon(Icons.table_rows_outlined),
            label: const Text('Detalhar projeção', textAlign: TextAlign.center),
          ),
        ]),
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Expanded(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}
