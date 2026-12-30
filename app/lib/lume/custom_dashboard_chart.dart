import 'package:budget/lume/play_access.dart';
import 'package:budget/lume/play_charts.dart';
import 'package:budget/pages/premiumPage.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart'
    show convertToMoney, getBudgetDate, pushRoute;
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/transactionsSearchPage.dart';
import 'package:budget/struct/databaseGlobal.dart' show database;
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/navigationSidebar.dart' show enableDoubleColumn;
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'custom_dashboard_painter.dart';
export 'custom_dashboard_painter.dart' show DashboardChartType;
export 'play_charts.dart' show DashboardChartAccess;

part 'custom_dashboard_data.dart';

extension DashboardChartCatalog on DashboardChartType {
  bool get available => playAccess.plan.permits(minimumPlan);

  Future<void> unlock(BuildContext context) => showPlans(
      context,
      'O gráfico $title está disponível a partir do plano ' +
          minimumPlan.title +
          '.');

  (String, String, IconData, String) get _info => switch (this) {
        DashboardChartType.line => (
            'Linha',
            'Saldo e movimento',
            Icons.show_chart,
            'Saldo registrado no fechamento de cada período.'
          ),
        DashboardChartType.ohlc => (
            'Barras OHLC',
            'Saldo e movimento',
            Icons.candlestick_chart_outlined,
            'Abertura, mínima, máxima e fechamento do saldo registrado.'
          ),
        DashboardChartType.candle => (
            'Velas japonesas',
            'Saldo e movimento',
            Icons.candlestick_chart,
            'Mostra o intervalo do saldo e a variação entre abertura e fechamento.'
          ),
        DashboardChartType.area => (
            'Área',
            'Saldo e movimento',
            Icons.area_chart,
            'Evolução do saldo registrado com preenchimento.'
          ),
        DashboardChartType.renko => (
            'Renko',
            'Saldo e movimento',
            Icons.view_module_outlined,
            'Cria um bloco quando o fechamento varia o tamanho definido.'
          ),
        DashboardChartType.pointFigure => (
            'Ponto e figura',
            'Saldo e movimento',
            Icons.grid_on,
            'Agrupa altas em X e baixas em O, com reversão configurável.'
          ),
        DashboardChartType.heikinAshi => (
            'Heikin-Ashi',
            'Saldo e movimento',
            Icons.candlestick_chart_outlined,
            'Suaviza os movimentos do saldo a partir das aberturas e fechamentos.'
          ),
        DashboardChartType.volume => (
            'Volume',
            'Saldo e movimento',
            Icons.bar_chart,
            'Soma o dinheiro movimentado ou conta os lançamentos pagos por período.'
          ),
        DashboardChartType.waterfall => (
            'Cascata',
            'Saldo e movimento',
            Icons.waterfall_chart,
            'Receitas menos despesas pagas formam o resultado.'
          ),
        DashboardChartType.balance => (
            'Evolução do saldo e caixa',
            'Saldo e movimento',
            Icons.timeline,
            'Acompanha o saldo de fechamento ao longo dos períodos.'
          ),
        DashboardChartType.stacked => (
            'Colunas empilhadas',
            'Saldo e movimento',
            Icons.stacked_bar_chart,
            'Compara duas séries em valores ou percentuais.'
          ),
        DashboardChartType.heatmap => (
            'Mapa de calor',
            'Saldo e movimento',
            Icons.calendar_month,
            'O tom de cada célula representa o valor registrado naquele dia.'
          ),
        DashboardChartType.sparkline => (
            'Minigráfico',
            'Saldo e movimento',
            Icons.multiline_chart,
            'Mostra a tendência recente em um card compacto.'
          ),
        DashboardChartType.donut => (
            'Rosca',
            'Categorias',
            Icons.donut_large,
            'Mostra a participação de cada categoria no total.'
          ),
        DashboardChartType.sunburst => (
            'Explosão solar',
            'Categorias',
            Icons.track_changes,
            'Categorias no anel interno e subcategorias no anel externo.'
          ),
        DashboardChartType.pareto => (
            'Pareto',
            'Categorias',
            Icons.stacked_line_chart,
            'Ordena as categorias por valor e mostra o percentual acumulado.'
          ),
        DashboardChartType.treemap => (
            'Mapa de árvore',
            'Categorias',
            Icons.dashboard_outlined,
            'O tamanho de cada área corresponde ao total da categoria.'
          ),
        DashboardChartType.radar => (
            'Radar',
            'Categorias',
            Icons.radar,
            'Compara os valores das categorias em eixos radiais.'
          ),
        DashboardChartType.boxplot => (
            'Caixa e bigodes',
            'Distribuição',
            Icons.align_vertical_center,
            'Mostra mediana, quartis e dispersão dos valores pagos.'
          ),
        DashboardChartType.histogram => (
            'Histograma',
            'Distribuição',
            Icons.equalizer,
            'Conta quantos lançamentos aparecem em cada faixa de valor.'
          ),
        DashboardChartType.scatter => (
            'Dispersão',
            'Distribuição',
            Icons.scatter_plot,
            'Cada ponto cruza entradas e saídas pagas do mesmo dia.'
          ),
        DashboardChartType.funnel => (
            'Funil',
            'Distribuição',
            Icons.filter_alt_outlined,
            'Conta lançamentos pagos, despesas, recorrências e assinaturas.'
          ),
        DashboardChartType.budgetComparison => (
            'Orçado e realizado',
            'Orçamentos e metas',
            Icons.compare_arrows,
            'Compara o valor planejado com o registrado no ciclo vigente.'
          ),
        DashboardChartType.bullet => (
            'Bala',
            'Orçamentos e metas',
            Icons.linear_scale,
            'Compara o realizado com o limite do orçamento ou com a meta.'
          ),
        DashboardChartType.gauge => (
            'Velocímetro',
            'Orçamentos e metas',
            Icons.speed,
            'Exibe o percentual atingido do orçamento ou da meta.'
          ),
        DashboardChartType.fill => (
            'Preenchimento',
            'Orçamentos e metas',
            Icons.water_drop_outlined,
            'Preenche a figura na proporção do valor atingido.'
          ),
      };

  String get title => _info.$1;
  String get group => _info.$2;
  IconData get icon => _info.$3;
  String get _description => _info.$4;
  String get homeKey => 'chart:' + name;
  String get preference => 'showChart:' + name;

  bool get _usesPlan => group == 'Orçamentos e metas';
  bool get _usesCategories => group == 'Categorias';
  bool get _usesSamples =>
      this == DashboardChartType.boxplot ||
      this == DashboardChartType.histogram;
  bool get _usesMetric =>
      _usesCategories ||
      _usesSamples ||
      this == DashboardChartType.heatmap ||
      this == DashboardChartType.sparkline ||
      this == DashboardChartType.volume;
  bool get _usesGrouping => const {
        DashboardChartType.line,
        DashboardChartType.ohlc,
        DashboardChartType.candle,
        DashboardChartType.area,
        DashboardChartType.renko,
        DashboardChartType.pointFigure,
        DashboardChartType.heikinAshi,
        DashboardChartType.volume,
        DashboardChartType.balance,
        DashboardChartType.stacked,
        DashboardChartType.sparkline,
      }.contains(this);
  bool get _usesStep =>
      this == DashboardChartType.renko ||
      this == DashboardChartType.pointFigure;
}

enum _Grouping {
  automatic('Automático'),
  daily('Dias'),
  weekly('Semanas'),
  monthly('Meses');

  const _Grouping(this.label);
  final String label;
}

enum _Metric {
  expenses('Despesas'),
  income('Receitas'),
  movement('Receitas e despesas'),
  balance('Saldo de fechamento'),
  count('Quantidade de lançamentos');

  const _Metric(this.label);
  final String label;
}

class _ChartOptions {
  const _ChartOptions({
    this.title = '',
    this.wallet,
    this.days = 30,
    this.grouping = _Grouping.automatic,
    this.metric = _Metric.expenses,
    this.limit = 5,
    this.bins = 8,
    this.reversal = 3,
    this.step = 50,
    this.percent = false,
    this.recurring = false,
    this.goal = false,
    this.plan,
  });

  factory _ChartOptions.read(DashboardChartType type, {required bool wide}) {
    final all = appStateSettings[_chartOptionsPreference(wide)];
    final stored = all is Map ? all[type.name] : null;
    final values = stored is Map ? stored : const {};
    int number(String key, int fallback, int min, int max) {
      final value = values[key];
      return value is int && value >= min && value <= max ? value : fallback;
    }

    final rawTitle = values['title'];
    final rawDays = values['days'];
    final rawStep = values['step'];
    final metrics = metricChoicesFor(type);
    return _ChartOptions(
      title: rawTitle is String ? rawTitle.trim() : '',
      wallet: values['wallet'] is String ? values['wallet'] as String : null,
      days: const [7, 30, 90, 180, 365].contains(rawDays) ? rawDays as int : 30,
      grouping: _Grouping.values.firstWhere(
          (item) => item.name == values['grouping'],
          orElse: () => _Grouping.automatic),
      metric: metrics.firstWhere((item) => item.name == values['metric'],
          orElse: () => metrics.first),
      limit: number('limit', 5, 3, type == DashboardChartType.donut ? 5 : 8),
      bins: number('bins', 8, 4, 16),
      reversal: number('reversal', 3, 1, 5),
      step: rawStep is num && rawStep.isFinite && rawStep > 0
          ? rawStep.toDouble()
          : 50,
      percent: values['percent'] == true,
      recurring: values['recurring'] == true,
      goal:
          type != DashboardChartType.budgetComparison && values['goal'] == true,
      plan: values['plan'] is String ? values['plan'] as String : null,
    );
  }

  final String title;
  final String? wallet;
  final int days;
  final _Grouping grouping;
  final _Metric metric;
  final int limit;
  final int bins;
  final int reversal;
  final double step;
  final bool percent;
  final bool recurring;
  final bool goal;
  final String? plan;

  static List<_Metric> metricChoicesFor(DashboardChartType type) =>
      switch (type) {
        DashboardChartType.volume => const [_Metric.movement, _Metric.count],
        DashboardChartType.sparkline => const [
            _Metric.balance,
            _Metric.expenses,
            _Metric.income,
            _Metric.movement,
            _Metric.count
          ],
        DashboardChartType.heatmap => const [
            _Metric.expenses,
            _Metric.income,
            _Metric.movement,
            _Metric.count
          ],
        DashboardChartType.boxplot || DashboardChartType.histogram => const [
            _Metric.expenses,
            _Metric.income,
            _Metric.movement
          ],
        _ => const [_Metric.expenses, _Metric.income],
      };

  Map<String, Object?> toJson() => {
        'title': title,
        'wallet': wallet,
        'days': days,
        'grouping': grouping.name,
        'metric': metric.name,
        'limit': limit,
        'bins': bins,
        'reversal': reversal,
        'step': step,
        'percent': percent,
        'recurring': recurring,
        'goal': goal,
        'plan': plan,
      };
}

String _chartOptionsPreference(bool wide) =>
    wide ? 'lumeChartOptionsWide' : 'lumeChartOptionsCompact';

Future<void> openDashboardChartSettings(
    BuildContext context, DashboardChartType type,
    {bool? wideLayout}) async {
  if (!type.available) return type.unlock(context);
  final wide = wideLayout ?? enableDoubleColumn(context);
  final saved = await showDialog<_ChartOptions>(
    context: context,
    builder: (_) => _ChartSettingsDialog(
        type: type, initial: _ChartOptions.read(type, wide: wide)),
  );
  if (saved == null) return;
  final preference = _chartOptionsPreference(wide);
  final current = appStateSettings[preference];
  await updateSettings(
    preference,
    {
      if (current is Map<String, dynamic>) ...current,
      type.name: saved.toJson()
    },
    updateGlobalState: false,
    pagesNeedingRefresh: [0],
  );
}

class _ChartSettingsDialog extends StatefulWidget {
  const _ChartSettingsDialog({required this.type, required this.initial});
  final DashboardChartType type;
  final _ChartOptions initial;

  @override
  State<_ChartSettingsDialog> createState() => _ChartSettingsDialogState();
}

class _ChartSettingsDialogState extends State<_ChartSettingsDialog> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.initial.title);
  late final _step =
      TextEditingController(text: widget.initial.step.toString());
  late String? _wallet = widget.initial.wallet;
  late int _days = widget.initial.days;
  late _Grouping _grouping = widget.initial.grouping;
  late _Metric _metric = widget.initial.metric;
  late int _limit = widget.initial.limit;
  late int _bins = widget.initial.bins;
  late int _reversal = widget.initial.reversal;
  late bool _percent = widget.initial.percent;
  late bool _recurring = widget.initial.recurring;
  late bool _goal = widget.initial.goal;
  late String? _plan = widget.initial.plan;
  late final _budgets = database.watchAllBudgets(hideArchived: true);
  late final _goals = database.watchAllObjectives(
      hideArchived: true, objectiveType: ObjectiveType.goal);

  @override
  void dispose() {
    _title.dispose();
    _step.dispose();
    super.dispose();
  }

  double? get _stepValue =>
      double.tryParse(_step.text.trim().replaceAll(',', '.'));

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
        context,
        _ChartOptions(
          title: _title.text.trim(),
          wallet: _wallet,
          days: _days,
          grouping: _grouping,
          metric: _metric,
          limit: _limit,
          bins: _bins,
          reversal: _reversal,
          step: widget.type._usesStep ? _stepValue! : widget.initial.step,
          percent: _percent,
          recurring: _recurring,
          goal: _goal,
          plan: _plan,
        ));
  }

  Widget _select<T>(String label, T value, Map<T, String> items,
          ValueChanged<T> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(top: 14),
        child: DropdownButtonFormField<T>(
          key: ValueKey((label, value)),
          value: value,
          isExpanded: true,
          decoration: InputDecoration(
              labelText: label, border: const OutlineInputBorder()),
          items: [
            for (final item in items.entries)
              DropdownMenuItem(
                  value: item.key,
                  child: Text(item.value, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    final wallets = context.watch<AllWallets>();
    final selected = context.watch<SelectedWalletPk>().selectedWalletPk;
    final wallet = wallets.indexedByPk[_wallet ?? selected];
    Widget plans(List<_Plan> items) {
      final choices = {
        '': type == DashboardChartType.budgetComparison
            ? 'Orçamentos da conta'
            : 'Seleção automática',
        for (final item in items) item.id: item.name,
      };
      return _select(
          'Referência',
          choices.containsKey(_plan) ? _plan! : '',
          choices,
          (value) => setState(() => _plan = value.isEmpty ? null : value));
    }

    return AlertDialog(
      actionsAlignment: MainAxisAlignment.center,
      actionsOverflowAlignment: OverflowBarAlignment.center,
      title: Text(type.title),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(type._description),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                      labelText: 'Título personalizado',
                      border: OutlineInputBorder()),
                  maxLength: 60,
                ),
                _select(
                    'Conta',
                    wallets.indexedByPk.containsKey(_wallet) ? _wallet! : '',
                    {
                      '': 'Conta selecionada',
                      for (final account in wallets.list)
                        account.walletPk: account.name,
                    },
                    (value) => setState(() {
                          _wallet = value.isEmpty ? null : value;
                          _plan = null;
                        })),
                if (!type._usesPlan)
                  _select(
                      'Período',
                      _days,
                      const {
                        7: 'Últimos 7 dias',
                        30: 'Últimos 30 dias',
                        90: 'Últimos 90 dias',
                        180: 'Últimos 180 dias',
                        365: 'Últimos 365 dias'
                      },
                      (value) => setState(() => _days = value)),
                if (type._usesGrouping)
                  _select(
                      'Agrupar por',
                      _grouping,
                      {
                        for (final group in _Grouping.values) group: group.label
                      },
                      (value) => setState(() => _grouping = value)),
                if (type._usesMetric)
                  _select(
                      'Medida',
                      _metric,
                      {
                        for (final metric
                            in _ChartOptions.metricChoicesFor(type))
                          metric: metric.label
                      },
                      (value) => setState(() => _metric = value)),
                if (type._usesCategories)
                  _select(
                      'Limite de categorias',
                      _limit,
                      {
                        for (var i = 3;
                            i <= (type == DashboardChartType.donut ? 5 : 8);
                            i++)
                          i: i.toString()
                      },
                      (value) => setState(() => _limit = value)),
                if (type == DashboardChartType.histogram)
                  _select(
                      'Faixas de valor',
                      _bins,
                      {for (var i = 4; i <= 16; i++) i: i.toString()},
                      (value) => setState(() => _bins = value)),
                if (type._usesStep) ...[
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _step,
                    decoration: const InputDecoration(
                        labelText: 'Variação por bloco',
                        border: OutlineInputBorder()),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (_) => _stepValue != null &&
                            _stepValue!.isFinite &&
                            _stepValue! > 0
                        ? null
                        : 'Informe um valor maior que zero.',
                  ),
                ],
                if (type == DashboardChartType.pointFigure)
                  _select(
                      'Blocos para reversão',
                      _reversal,
                      {for (var i = 1; i <= 5; i++) i: i.toString()},
                      (value) => setState(() => _reversal = value)),
                if (type == DashboardChartType.stacked) ...[
                  _select(
                      'Séries',
                      _recurring,
                      const {
                        false: 'Receitas e despesas',
                        true: 'Despesas recorrentes e avulsas'
                      },
                      (value) => setState(() => _recurring = value)),
                  SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Exibir em porcentagem'),
                      value: _percent,
                      onChanged: (value) => setState(() => _percent = value)),
                ],
                if (type._usesPlan) ...[
                  if (type != DashboardChartType.budgetComparison)
                    _select(
                        'Origem',
                        _goal,
                        const {false: 'Orçamento', true: 'Meta de economia'},
                        (value) => setState(() {
                              _goal = value;
                              _plan = null;
                            })),
                  if (wallet != null)
                    if (_goal)
                      StreamBuilder(
                          stream: _goals,
                          builder: (context, snapshot) => plans(
                              _goalPlans(snapshot.data ?? [], wallets, wallet)))
                    else
                      StreamBuilder(
                          stream: _budgets,
                          builder: (context, snapshot) => plans(_budgetPlans(
                              snapshot.data ?? [], wallets, wallet))),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar', textAlign: TextAlign.center)),
        FilledButton(onPressed: _save, child: const Text('Salvar', textAlign: TextAlign.center)),
      ],
    );
  }
}

class CustomDashboardChart extends StatefulWidget {
  const CustomDashboardChart({super.key, required this.type, this.wideLayout});
  final DashboardChartType type;
  final bool? wideLayout;

  @override
  State<CustomDashboardChart> createState() => _CustomDashboardChartState();
}

class _CustomDashboardChartState extends State<CustomDashboardChart> {
  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    if (!type.available) return const SizedBox.shrink();
    final wallets = context.watch<AllWallets>();
    final selected = context.watch<SelectedWalletPk>().selectedWalletPk;
    final wide = widget.wideLayout ?? enableDoubleColumn(context);
    final options = _ChartOptions.read(type, wide: wide);
    final wallet = wallets.indexedByPk[options.wallet ?? selected] ??
        wallets.indexedByPk[selected];
    if (wallet == null) return const SizedBox.shrink();
    return _ChartCard(
      key: ValueKey((
        type,
        wallet.walletPk,
        wallet.currency,
        DateUtils.dateOnly(DateTime.now()),
        options.toJson().toString()
      )),
      type: type,
      wallet: wallet,
      wallets: wallets,
      options: options,
      onEdit: () async {
        await openDashboardChartSettings(context, type, wideLayout: wide);
        if (mounted) setState(() {});
      },
    );
  }
}

class _ChartCard extends StatefulWidget {
  const _ChartCard(
      {super.key,
      required this.type,
      required this.wallet,
      required this.wallets,
      required this.options,
      required this.onEdit});
  final DashboardChartType type;
  final TransactionWallet wallet;
  final AllWallets wallets;
  final _ChartOptions options;
  final VoidCallback onEdit;

  @override
  State<_ChartCard> createState() => _ChartCardState();
}

class _ChartCardState extends State<_ChartCard> {
  late Stream<_ChartResult> _values;
  String? _locale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context).toString();
    if (locale != _locale) {
      _locale = locale;
      _values = _watchChart();
    }
  }

  @override
  void didUpdateWidget(covariant _ChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.type._usesPlan &&
        !identical(oldWidget.wallets, widget.wallets)) {
      _values = _watchChart();
    }
  }

  Stream<_ChartResult> _watchChart() {
    final type = widget.type;
    final options = widget.options;
    final wallet = widget.wallet;
    if (type._usesPlan)
      return _watchPlanChart(type, options, wallet, widget.wallets);
    return _watchLedgerChart(type, options, wallet, _locale ?? 'pt_BR');
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    final options = widget.options;
    final title = options.title.isEmpty ? type.title : options.title;
    final wallet = widget.wallet;
    final theme = Theme.of(context);
    final locale = _locale ?? 'pt_BR';
    String money(double amount) => convertToMoney(widget.wallets, amount,
        currencyKey: wallet.currency?.toLowerCase(),
        decimals: wallet.decimals,
        forceAllDecimals: true,
        forceDefaultNumberFormatter: true,
        displayLocale: locale);
    final subtitle = [
      wallet.name,
      if (wallet.currency != null) wallet.currency!.toUpperCase(),
      if (!type._usesPlan) options.days.toString() + ' dias'
    ].join(' · ');

    return Card(
      margin: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(type.icon, color: theme.colorScheme.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(title, style: theme.textTheme.titleMedium)),
                IconButton(
                  tooltip: 'Configurar ' + title,
                  icon: const Icon(Icons.tune),
                  onPressed: widget.onEdit,
                ),
              ],
            ),
            Text(subtitle, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            StreamBuilder<_ChartResult>(
              stream: _values,
              builder: (context, snapshot) {
                if (snapshot.hasError)
                  return const Text('Não foi possível carregar o gráfico.');
                final result = snapshot.data;
                if (result == null) return const LinearProgressIndicator();
                final data = result.data;
                if (data == null) {
                  return ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 84),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        result.empty,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  );
                }
                final countFormat = NumberFormat.decimalPattern(locale);
                String format(double value) =>
                    result.counts ? countFormat.format(value) : money(value);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DashboardChartPlot(
                        type: type,
                        data: data,
                        height: type == DashboardChartType.sparkline ? 72 : 176,
                        formatValue: format,
                        semanticsLabel: title + '. ' + type._description),
                    if (type == DashboardChartType.donut ||
                        type == DashboardChartType.sunburst)
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          for (final (index, slice) in data.slices.indexed)
                            InkWell(
                              onTap: result.categoryFilters[slice] == null
                                  ? null
                                  : () => _openChartTransactions(
                                      context, result.categoryFilters[slice]!),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 6),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.circle,
                                        size: 9,
                                        color: dashboardSliceColor(
                                            theme.colorScheme, slice, index)),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(slice.label,
                                          style: theme.textTheme.bodySmall),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    if (result.summary != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(result.summary!,
                            style: theme.textTheme.bodySmall),
                      ),
                    if (result.details.isNotEmpty)
                      Align(
                        alignment: Alignment.center,
                        child: TextButton.icon(
                          icon: const Icon(Icons.table_rows_outlined, size: 16),
                          label: const Text('Ver valores', textAlign: TextAlign.center),
                          onPressed: () => _showChartValues(
                              context, title, result.details, format),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

void _openChartTransactions(BuildContext context, SearchFilters filters) {
  pushRoute(context, TransactionsSearchPage(initialFilters: filters));
}

Future<void> _showChartValues(BuildContext context, String title,
    List<_Detail> values, String Function(double) format) async {
  final filters = await showDialog<SearchFilters>(
    context: context,
    builder: (context) => AlertDialog(
      actionsAlignment: MainAxisAlignment.center,
      actionsOverflowAlignment: OverflowBarAlignment.center,
      title: Text(title),
      content: SizedBox(
        width: 480,
        height: 320,
        child: ListView.separated(
          itemCount: values.length,
          separatorBuilder: (_, __) => const Divider(),
          itemBuilder: (context, index) {
            final detail = values[index];
            final row = Row(
              children: [
                if (detail.color != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Icon(Icons.circle, size: 9, color: detail.color),
                  ),
                Expanded(child: Text(detail.label)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                      [
                        format(detail.value),
                        if (detail.comparison case final value?) format(value),
                      ].join(' / '),
                      textAlign: TextAlign.end),
                ),
                if (detail.filters != null)
                  const Icon(Icons.chevron_right, size: 18),
              ],
            );
            if (detail.filters == null) return row;
            return InkWell(
              onTap: () => Navigator.pop(context, detail.filters),
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8), child: row),
            );
          },
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar', textAlign: TextAlign.center)),
      ],
    ),
  );
  if (filters != null && context.mounted) {
    _openChartTransactions(context, filters);
  }
}
