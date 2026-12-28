part of 'custom_dashboard_chart.dart';

typedef _Detail = ({
  String label,
  double value,
  double? comparison,
  Color? color,
  SearchFilters? filters,
});

_Detail _detail(String label, double value,
        {double? comparison, Color? color, SearchFilters? filters}) =>
    (
      label: label,
      value: value,
      comparison: comparison,
      color: color,
      filters: filters
    );

class _ChartResult {
  const _ChartResult(this.data,
      {this.details = const [],
      this.categoryFilters = const {},
      this.counts = false,
      this.summary,
      this.empty = 'Sem dados para o período selecionado.'});

  final DashboardPlotData? data;
  final List<_Detail> details;
  final Map<DashboardSlice, SearchFilters> categoryFilters;
  final bool counts;
  final String? summary;
  final String empty;
}

typedef _LedgerRow = ({
  Transaction transaction,
  TransactionCategory? category,
  TransactionCategory? subcategory
});

DateTime _atDay(DateTime date, [int offset = 0]) =>
    DateTime(date.year, date.month, date.day + offset);

DateTime _startOfWeek(DateTime date) => _atDay(date, 1 - date.weekday);

int _dayCount(DateTime first, DateTime last) =>
    DateTime.utc(last.year, last.month, last.day)
        .difference(DateTime.utc(first.year, first.month, first.day))
        .inDays;

bool _isRecurring(Transaction transaction) =>
    transaction.type == TransactionSpecialType.subscription ||
    transaction.type == TransactionSpecialType.repetitive;

bool _isFlow(Transaction transaction) =>
    transaction.categoryFk != '0' &&
    transaction.pairedTransactionFk == null &&
    transaction.objectiveLoanFk == null &&
    transaction.type != TransactionSpecialType.credit &&
    transaction.type != TransactionSpecialType.debt;

bool _matchesMetric(Transaction transaction, _Metric metric) =>
    switch (metric) {
      _Metric.expenses => !transaction.income,
      _Metric.income => transaction.income,
      _ => true,
    };

Stream<_ChartResult> _watchLedgerChart(DashboardChartType type,
    _ChartOptions options, TransactionWallet wallet, String locale) {
  final today = _atDay(DateTime.now());
  final start = _atDay(today, 1 - options.days);
  final end = _atDay(today, 1);
  final transactions = database.transactions;
  final categories = database.categories;
  final subcategories = database.alias(categories, 'dashboard_subcategory');
  final paid = transactions.walletFk.equals(wallet.walletPk) &
      transactions.paid.equals(true) &
      transactions.skipPaid.equals(false);
  final usesBalance = options.metric == _Metric.balance ||
      const {
        DashboardChartType.line,
        DashboardChartType.ohlc,
        DashboardChartType.candle,
        DashboardChartType.area,
        DashboardChartType.renko,
        DashboardChartType.pointFigure,
        DashboardChartType.heikinAshi,
        DashboardChartType.balance,
      }.contains(type);
  final query = database.select(transactions).join([
    drift.leftOuterJoin(
        categories, categories.categoryPk.equalsExp(transactions.categoryFk)),
    drift.leftOuterJoin(subcategories,
        subcategories.categoryPk.equalsExp(transactions.subCategoryFk)),
  ])
    ..where(paid &
        transactions.dateCreated.isBiggerOrEqualValue(start) &
        transactions.dateCreated.isSmallerThanValue(end))
    ..orderBy([
      drift.OrderingTerm.asc(transactions.dateCreated),
      drift.OrderingTerm.asc(transactions.transactionPk)
    ]);
  final rows = query.watch().map((results) => [
        for (final row in results)
          (
            transaction: row.readTable(transactions),
            category: row.readTableOrNull(categories),
            subcategory: row.readTableOrNull(subcategories),
          ),
      ]);
  _ChartResult build(List<_LedgerRow> rows, double? opening) => _ledgerResult(
      type, options, rows, start, today, opening, usesBalance, locale, wallet);
  if (!usesBalance) return rows.map((value) => build(value, null));

  final sum = transactions.amount.sum();
  final previous = database.selectOnly(transactions)
    ..addColumns([sum])
    ..where(paid & transactions.dateCreated.isSmallerThanValue(start));
  final amounts = previous.watchSingle().map((row) => row.read(sum));
  return _latest([rows, amounts]).map(
      (values) => build(values[0] as List<_LedgerRow>, values[1] as double?));
}

class _LedgerBucket {
  _LedgerBucket(this.date);
  final DateTime date;
  final List<_LedgerRow> rows = [];
  double income = 0;
  double expense = 0;
  double recurring = 0;
  int count = 0;

  void add(_LedgerRow row) {
    rows.add(row);
    final tx = row.transaction;
    if (!_isFlow(tx)) return;
    count++;
    if (tx.income) {
      income += tx.amount.abs();
    } else {
      expense += tx.amount.abs();
      if (_isRecurring(tx)) recurring += tx.amount.abs();
    }
  }

  double measure(_Metric metric) => switch (metric) {
        _Metric.income => income,
        _Metric.expenses => expense,
        _Metric.movement => income + expense,
        _Metric.count => count.toDouble(),
        _Metric.balance =>
          throw StateError('O saldo precisa do histórico da conta.'),
      };

  DashboardOhlc balance(double opening) {
    var close = opening;
    var high = opening;
    var low = opening;
    for (final row in rows) {
      close += row.transaction.amount;
      high = math.max(high, close);
      low = math.min(low, close);
    }
    return DashboardOhlc(opening, high, low, close);
  }
}

_ChartResult _ledgerResult(
  DashboardChartType type,
  _ChartOptions options,
  List<_LedgerRow> ledger,
  DateTime start,
  DateTime today,
  double? opening,
  bool usesBalance,
  String locale,
  TransactionWallet wallet,
) {
  final period = DateTimeRange(start: start, end: today);
  final rows = usesBalance
      ? ledger
      : ledger.where((row) => _isFlow(row.transaction)).toList(growable: false);
  if (rows.isEmpty && opening == null) return const _ChartResult(null);
  if (type._usesCategories) {
    return _categoryResult(type, options, rows, wallet, locale, period);
  }
  if (type._usesSamples) {
    final selected =
        rows.where((row) => _matchesMetric(row.transaction, options.metric));
    final samples = [for (final row in selected) row.transaction.amount.abs()];
    if (samples.isEmpty) return const _ChartResult(null);
    if (type == DashboardChartType.boxplot && samples.length < 2) {
      return const _ChartResult(null,
          empty:
              'São necessários ao menos dois lançamentos para mostrar a dispersão.');
    }
    final sorted = [...samples]..sort();
    return _ChartResult(
      DashboardPlotData(samples: samples, bins: options.bins, period: period),
      summary:
          samples.length.toString() + ' lançamentos · ' + options.metric.label,
      details: [
        _detail('Menor valor', sorted.first),
        _detail('Mediana', _quantile(sorted, .5)),
        _detail('Maior valor', sorted.last),
        if (type == DashboardChartType.boxplot) ...[
          _detail('Primeiro quartil', _quantile(sorted, .25)),
          _detail('Terceiro quartil', _quantile(sorted, .75)),
        ],
      ],
    );
  }
  if (type == DashboardChartType.funnel) {
    final expense = rows.where((row) => !row.transaction.income);
    final recurring = expense.where((row) => _isRecurring(row.transaction));
    final values = <double>[
      rows.length.toDouble(),
      expense.length.toDouble(),
      recurring.length.toDouble(),
      recurring
          .where((row) =>
              row.transaction.type == TransactionSpecialType.subscription)
          .length
          .toDouble(),
    ];
    const labels = [
      'Lançamentos pagos',
      'Despesas',
      'Recorrências',
      'Assinaturas'
    ];
    return _ChartResult(
      DashboardPlotData(values: values, labels: labels, period: period),
      counts: true,
      details: [
        for (var i = 0; i < values.length; i++) _detail(labels[i], values[i])
      ],
    );
  }

  if (type == DashboardChartType.waterfall) {
    final bucket = _LedgerBucket(start);
    rows.forEach(bucket.add);
    return _ChartResult(
      DashboardPlotData(
          values: [bucket.income, -bucket.expense],
          labels: const ['Receitas', 'Despesas'],
          period: period),
      details: [
        _detail('Receitas', bucket.income),
        _detail('Despesas', -bucket.expense),
        _detail('Resultado líquido', bucket.income - bucket.expense)
      ],
    );
  }

  final grouping = !type._usesGrouping
      ? _Grouping.daily
      : options.grouping == _Grouping.automatic
          ? options.days > 90
              ? _Grouping.monthly
              : options.days > 30
                  ? _Grouping.weekly
                  : _Grouping.daily
          : options.grouping;
  DateTime groupDate(DateTime date) => switch (grouping) {
        _Grouping.monthly => DateTime(date.year, date.month),
        _Grouping.weekly => _startOfWeek(date),
        _ => _atDay(date),
      };
  final buckets = <DateTime, _LedgerBucket>{};
  for (var date = start; !date.isAfter(today); date = _atDay(date, 1)) {
    final key = groupDate(date);
    buckets.putIfAbsent(key, () => _LedgerBucket(key));
  }
  for (final row in rows) {
    buckets[groupDate(row.transaction.dateCreated)]?.add(row);
  }
  final formatter = grouping == _Grouping.monthly
      ? DateFormat('MMM/yy', locale)
      : DateFormat('dd/MM', locale);
  final labels = [for (final b in buckets.values) formatter.format(b.date)];
  final fullDate = DateFormat.yMd(locale);
  String periodLabel(DateTime bucket) {
    final from = bucket.isBefore(start) ? start : bucket;
    final lastDay = switch (grouping) {
      _Grouping.weekly => _atDay(bucket, 6),
      _Grouping.monthly => DateTime(bucket.year, bucket.month + 1, 0),
      _ => bucket,
    };
    final to = lastDay.isAfter(today) ? today : lastDay;
    final first = fullDate.format(from);
    if (from == to) return first;
    return '$first – ${fullDate.format(to)}';
  }

  final periodLabels = [
    for (final b in buckets.values) periodLabel(b.date),
  ];

  if (type == DashboardChartType.heatmap) {
    final weekStart = _startOfWeek(start);
    final weeks = _dayCount(weekStart, today) ~/ 7 + 1;
    final matrix = List.generate(7, (_) => List.filled(weeks, 0.0));
    for (final b in buckets.values) {
      matrix[b.date.weekday - 1][_dayCount(weekStart, b.date) ~/ 7] =
          b.measure(options.metric);
    }
    return _ChartResult(
      DashboardPlotData(
        matrix: matrix,
        calendarStart: weekStart,
        period: period,
        seriesLabels: [options.metric.label],
        labels: [
          for (var i = 0; i < weeks; i++)
            formatter.format(_atDay(weekStart, i * 7)),
        ],
      ),
      counts: options.metric == _Metric.count,
      summary: options.metric.label,
      details: [
        for (final b in buckets.values)
          if (b.count > 0)
            _detail(formatter.format(b.date), b.measure(options.metric))
      ],
    );
  }

  if (type == DashboardChartType.scatter) {
    final active =
        buckets.values.where((b) => b.count > 0).toList(growable: false);
    return _ChartResult(
      DashboardPlotData(points: [
        for (final b in active)
          DashboardDatum(b.income, b.expense, date: b.date),
      ], labels: const [
        'Receitas',
        'Despesas'
      ]),
      summary: 'Horizontal: receitas · Vertical: despesas',
      details: [
        for (final b in active)
          _detail(formatter.format(b.date), b.income, comparison: b.expense)
      ],
    );
  }

  if (type == DashboardChartType.stacked) {
    final first = [
      for (final b in buckets.values) options.recurring ? b.recurring : b.income
    ];
    final second = [
      for (final b in buckets.values)
        options.recurring ? b.expense - b.recurring : b.expense
    ];
    return _ChartResult(
      DashboardPlotData(
          values: first,
          comparison: second,
          labels: labels,
          periodLabels: periodLabels,
          seriesLabels: options.recurring
              ? const ['Despesas recorrentes', 'Despesas avulsas']
              : const ['Receitas', 'Despesas'],
          percentage: options.percent),
      summary: options.recurring
          ? 'Despesas recorrentes / avulsas'
          : 'Receitas / despesas',
      details: [
        for (var i = 0; i < labels.length; i++)
          _detail(labels[i], first[i], comparison: second[i])
      ],
    );
  }

  if (!usesBalance) {
    final values = [for (final b in buckets.values) b.measure(options.metric)];
    return _ChartResult(
      DashboardPlotData(
        values: values,
        labels: labels,
        periodLabels: periodLabels,
        seriesLabels: [options.metric.label],
      ),
      counts: options.metric == _Metric.count,
      summary: options.metric.label,
      details: [
        for (var i = 0; i < labels.length; i++) _detail(labels[i], values[i])
      ],
    );
  }

  final periods = <DashboardOhlc>[];
  var last = opening ?? 0;
  for (final bucket in buckets.values) {
    final period = bucket.balance(last);
    periods.add(period);
    last = period.close;
  }
  final closes = [for (final p in periods) p.close];
  return _ChartResult(
    DashboardPlotData(
        values: closes,
        labels: labels,
        periodLabels: periodLabels,
        periods: periods,
        step: options.step,
        reversal: options.reversal),
    summary: type == DashboardChartType.renko ||
            type == DashboardChartType.pointFigure
        ? 'Movimentos do saldo de fechamento'
        : 'Saldo registrado · fechamento por período',
    details: [
      for (var i = 0; i < labels.length; i++) _detail(labels[i], closes[i])
    ],
  );
}

double _quantile(List<double> sorted, double fraction) {
  final index = fraction * (sorted.length - 1);
  final below = index.floor();
  return sorted[below] +
      (sorted[index.ceil()] - sorted[below]) * (index - below);
}

class _CategorySum {
  _CategorySum(this.label, this.color, this.filters);
  final String label;
  final Color? color;
  final SearchFilters filters;
  double total = 0;
  final children = <String, _CategorySum>{};

  DashboardSlice slice(Map<DashboardSlice, SearchFilters> selections,
      {bool hierarchy = false}) {
    final slice = DashboardSlice(
      label,
      total,
      color: color,
      children: hierarchy
          ? _categorySlices(children.values, 6, false, selections,
              othersLabel: 'Outras subcategorias')
          : const [],
    );
    selections[slice] = filters;
    return slice;
  }
}

List<DashboardSlice> _categorySlices(Iterable<_CategorySum> items, int limit,
    bool hierarchy, Map<DashboardSlice, SearchFilters> selections,
    {String othersLabel = 'Outras categorias'}) {
  final ordered = items.toList()
    ..sort((a, b) {
      final byTotal = b.total.compareTo(a.total);
      return byTotal == 0 ? a.label.compareTo(b.label) : byTotal;
    });
  if (ordered.length <= limit) {
    return [
      for (final category in ordered)
        category.slice(selections, hierarchy: hierarchy)
    ];
  }
  final remaining = ordered.skip(limit - 1);
  return [
    for (final category in ordered.take(limit - 1))
      category.slice(selections, hierarchy: hierarchy),
    DashboardSlice(othersLabel,
        remaining.fold(0.0, (total, category) => total + category.total)),
  ];
}

_ChartResult _categoryResult(
    DashboardChartType type,
    _ChartOptions options,
    List<_LedgerRow> rows,
    TransactionWallet wallet,
    String locale,
    DateTimeRange dates) {
  final categories = <String, _CategorySum>{};
  for (final row in rows) {
    final tx = row.transaction;
    if (!_matchesMetric(tx, options.metric) || tx.amount == 0) continue;
    final item = categories.putIfAbsent(
        tx.categoryFk,
        () => _CategorySum(
            row.category?.name ?? 'Sem categoria',
            categoryIdentityColor(tx.categoryFk, row.category?.colour),
            SearchFilters(
              walletPks: [wallet.walletPk],
              dateTimeRange: dates,
              expenseIncome: [
                options.metric == _Metric.income
                    ? ExpenseIncome.income
                    : ExpenseIncome.expense,
              ],
              settledOnly: true,
              categoryPks: [tx.categoryFk],
            )));
    final amount = tx.amount.abs();
    item.total += amount;
    if (type == DashboardChartType.sunburst) {
      final subcategoryPk = tx.subCategoryFk;
      final child = item.children.putIfAbsent(
          subcategoryPk ?? '',
          () => _CategorySum(
              row.subcategory?.name ?? 'Sem subcategoria',
              subcategoryPk == null
                  ? item.color
                  : categoryIdentityColor(
                      subcategoryPk, row.subcategory?.colour),
              item.filters.copyWith()
                ..subcategoryPks =
                    subcategoryPk == null ? null : [subcategoryPk]));
      child.total += amount;
    }
  }
  if (categories.isEmpty) return const _ChartResult(null);
  final selections = <DashboardSlice, SearchFilters>{};
  final slices = _categorySlices(categories.values, options.limit,
      type == DashboardChartType.sunburst, selections);
  final total = slices.fold(0.0, (sum, slice) => sum + slice.value);
  return _ChartResult(
    DashboardPlotData(
      slices: slices,
      period: dates,
      values: [for (final slice in slices) slice.value],
      labels: [for (final slice in slices) slice.label],
      totalLabel: NumberFormat.simpleCurrency(
        locale: locale,
        name: wallet.currency?.toUpperCase(),
        decimalDigits: wallet.decimals,
      ).format(total),
    ),
    summary: options.metric.label,
    categoryFilters: selections,
    details: [
      for (final slice in slices) ...[
        _detail(slice.label, slice.value,
            color: slice.color, filters: selections[slice]),
        for (final child in slice.children)
          _detail('↳ ' + child.label, child.value,
              color: child.color, filters: selections[child]),
      ],
    ],
  );
}

class _Plan {
  const _Plan(this.id, this.name, this.target, this.watch, {this.period});
  final String id;
  final String name;
  final double target;
  final Stream<_PlanAmount> Function() watch;
  final DateTimeRange? period;
}

typedef _PlanAmount = ({double? amount, bool converted});

AllWallets _oneWallet(TransactionWallet wallet) =>
    AllWallets(list: [wallet], indexedByPk: {wallet.walletPk: wallet});

double? _currencyRatio(String? source, String? target) {
  final from = source?.toLowerCase();
  final to = target?.toLowerCase();
  if (from == to) return 1;
  if (from == null || to == null) return null;
  double? rate(String code) {
    final custom = appStateSettings['customCurrencyAmounts'];
    final cache = appStateSettings['cachedCurrencyExchange'];
    final amount = (custom is Map ? custom[code] : null) ??
        (cache is Map ? cache[code] : null) ??
        (code == 'usd' ? 1 : null);
    return amount is num && amount.isFinite && amount > 0
        ? amount.toDouble()
        : null;
  }

  final fromRate = rate(from);
  final toRate = rate(to);
  return fromRate == null || toRate == null ? null : toRate / fromRate;
}

Stream<_PlanAmount> _watchWalletTotals(
  Iterable<TransactionWallet> source,
  TransactionWallet denomination,
  Stream<double?> Function(AllWallets) watch,
  bool income,
) {
  final wallets = source.toList(growable: false);
  if (wallets.isEmpty) return Stream.value((amount: 0, converted: false));
  return _latest([for (final wallet in wallets) watch(_oneWallet(wallet))])
      .map((amounts) {
    var total = 0.0;
    var converted = false;
    for (var i = 0; i < wallets.length; i++) {
      final amount = amounts[i] as double? ?? 0;
      if (amount == 0) continue;
      final currency = wallets[i].currency;
      final ratio = _currencyRatio(currency, denomination.currency);
      if (ratio == null || !ratio.isFinite)
        return (amount: null, converted: false);
      total += amount * ratio;
      converted = converted ||
          currency?.toLowerCase() != denomination.currency?.toLowerCase();
    }
    return (amount: total * (income ? 1 : -1), converted: converted);
  });
}

List<_Plan> _budgetPlans(
    List<Budget> budgets, AllWallets wallets, TransactionWallet wallet) {
  final now = DateTime.now();
  final today = _atDay(now);
  return [
    for (final budget in budgets)
      if (budget.walletFk == wallet.walletPk &&
          budget.amount > 0 &&
          !today.isBefore(_atDay(budget.startDate)))
        if (getBudgetDate(budget, now) case final range)
          if (!today.isBefore(_atDay(range.start)) &&
              !today.isAfter(_atDay(range.end)))
            _Plan(budget.budgetPk, budget.name, budget.amount, () {
              final eligible = budget.walletFks;
              return _watchWalletTotals(
                wallets.list.where((item) =>
                    eligible == null ||
                    eligible.isEmpty ||
                    eligible.contains(item.walletPk)),
                wallet,
                (scope) => database.watchTotalOfBudget(
                  allWallets: scope,
                  start: range.start,
                  end: range.end,
                  categoryFks: budget.categoryFks,
                  categoryFksExclude: budget.categoryFksExclude,
                  budgetTransactionFilters: budget.budgetTransactionFilters,
                  memberTransactionFilters: budget.memberTransactionFilters,
                  onlyShowTransactionsBelongingToBudgetPk:
                      budget.addedTransactionsOnly || budget.sharedKey != null
                          ? budget.budgetPk
                          : null,
                  budget: budget,
                  isIncome: budget.income,
                ),
                budget.income,
              );
            }, period: DateTimeRange(start: range.start, end: range.end)),
  ];
}

List<_Plan> _goalPlans(
    List<Objective> goals, AllWallets wallets, TransactionWallet wallet) {
  return [
    for (final goal in goals)
      if (goal.walletFk == wallet.walletPk && goal.amount > 0)
        _Plan(goal.objectivePk, goal.name, goal.amount, () {
          return _watchWalletTotals(
            wallets.list,
            wallet,
            (scope) => database.watchTotalTowardsObjective(scope, goal),
            goal.income,
          );
        }),
  ];
}

Stream<_ChartResult> _watchPlanChart(DashboardChartType type,
    _ChartOptions options, TransactionWallet wallet, AllWallets wallets) {
  final source = options.goal
      ? database
          .watchAllObjectives(
              hideArchived: true, objectiveType: ObjectiveType.goal)
          .map((goals) => _goalPlans(goals, wallets, wallet))
      : database
          .watchAllBudgets(hideArchived: true)
          .map((budgets) => _budgetPlans(budgets, wallets, wallet));
  final comparison = type == DashboardChartType.budgetComparison;
  return _switchPlanStream(source, (plans) {
    final selected = options.plan == null
        ? plans.take(comparison ? 8 : 1).toList(growable: false)
        : plans
            .where((plan) => plan.id == options.plan)
            .toList(growable: false);
    if (selected.isEmpty) {
      return Stream.value(
        _ChartResult(null,
            empty: options.goal
                ? 'Nenhuma meta de economia disponível para esta conta.'
                : 'Nenhum orçamento vigente para esta conta.'),
      );
    }
    return _latest([for (final plan in selected) plan.watch()]).map((amounts) {
      final actual = <double>[];
      final targets = <double>[];
      final labels = <String>[];
      final planPeriods = <DateTimeRange?>[];
      var converted = false;
      for (var i = 0; i < selected.length; i++) {
        final amount = amounts[i] as _PlanAmount;
        if (amount.amount case final value?) {
          actual.add(value);
          targets.add(selected[i].target);
          labels.add(selected[i].name);
          planPeriods.add(selected[i].period);
          converted = converted || amount.converted;
        }
      }
      if (actual.isEmpty) {
        return const _ChartResult(null,
            empty:
                'Sem cotação salva para converter os lançamentos desta referência.');
      }
      return _ChartResult(
        DashboardPlotData(
            values: actual,
            comparison: targets,
            labels: labels,
            seriesLabels: ['Realizado', options.goal ? 'Meta' : 'Planejado'],
            planPeriods: planPeriods,
            target: targets.first),
        summary: [
          if (comparison) 'Realizado / planejado' else labels.first,
          options.goal ? 'Aportes pagos' : 'Ciclo vigente',
          if (converted) 'Conversão por cotações salvas',
          if (actual.length < selected.length)
            'Referências sem cotação omitidas',
        ].join(' · '),
        details: [
          for (var i = 0; i < actual.length; i++)
            _detail(labels[i], actual[i], comparison: targets[i]),
        ],
      );
    });
  });
}

Stream<List<Object?>> _latest(List<Stream<Object?>> sources) {
  late final StreamController<List<Object?>> controller;
  final subscriptions = <StreamSubscription<Object?>>[];
  final values = List<Object?>.filled(sources.length, null);
  final remaining = {for (var i = 0; i < sources.length; i++) i};
  var completed = 0;
  controller = StreamController<List<Object?>>(
    onListen: () {
      for (var i = 0; i < sources.length; i++) {
        subscriptions.add(sources[i].listen(
            (value) {
              values[i] = value;
              remaining.remove(i);
              if (remaining.isEmpty) controller.add(List.of(values));
            },
            onError: controller.addError,
            onDone: () {
              completed++;
              if (completed == sources.length) unawaited(controller.close());
            }));
      }
    },
    onCancel: () =>
        Future.wait(subscriptions.map((subscription) => subscription.cancel())),
  );
  return controller.stream;
}

Stream<_ChartResult> _switchPlanStream(
  Stream<List<_Plan>> source,
  Stream<_ChartResult> Function(List<_Plan>) watch,
) {
  late final StreamController<_ChartResult> controller;
  StreamSubscription<List<_Plan>>? plans;
  StreamSubscription<_ChartResult>? totals;
  controller = StreamController<_ChartResult>(
    onListen: () {
      plans = source.listen((items) {
        unawaited(totals?.cancel());
        totals =
            watch(items).listen(controller.add, onError: controller.addError);
      }, onError: controller.addError);
    },
    onCancel: () async {
      await plans?.cancel();
      await totals?.cancel();
    },
  );
  return controller.stream;
}
