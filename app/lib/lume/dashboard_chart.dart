import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart' show convertToMoney;
import 'package:budget/struct/databaseGlobal.dart' show database;
import 'package:drift/drift.dart' as drift;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

enum DashboardChartKind {
  weeklyFlow(
      'Fluxo dos últimos 7 dias', 'showWeeklyFlow', Icons.bar_chart_rounded),
  monthlyNet('Resultado dos últimos 6 meses', 'showMonthlyNet',
      Icons.show_chart_rounded),
  categoryRank('Maiores despesas do mês', 'showCategoryRank',
      Icons.stacked_bar_chart_rounded);

  const DashboardChartKind(this.title, this.preference, this.icon);
  final String title;
  final String preference;
  final IconData icon;
}

typedef _ChartRow = ({
  double amount,
  bool income,
  DateTime day,
  String categoryId,
  String category,
  String? color
});

class DashboardChart extends StatelessWidget {
  const DashboardChart({super.key, required this.kind});

  final DashboardChartKind kind;

  @override
  Widget build(BuildContext context) {
    final wallets = context.watch<AllWallets>();
    final selected = context.watch<SelectedWalletPk>().selectedWalletPk;
    final wallet = wallets.indexedByPk[selected];
    if (wallet == null) return const SizedBox.shrink();
    return _WalletChart(
      key: ValueKey((wallet.walletPk, kind)),
      kind: kind,
      wallet: wallet,
    );
  }
}

class _WalletChart extends StatefulWidget {
  const _WalletChart({super.key, required this.kind, required this.wallet});
  final DashboardChartKind kind;
  final TransactionWallet wallet;

  @override
  State<_WalletChart> createState() => _WalletChartState();
}

class _WalletChartState extends State<_WalletChart> {
  late final _today = DateUtils.dateOnly(DateTime.now());
  late final _periodStart = switch (widget.kind) {
    DashboardChartKind.weeklyFlow =>
      DateTime(_today.year, _today.month, _today.day - 6),
    DashboardChartKind.monthlyNet => DateTime(_today.year, _today.month - 5),
    DashboardChartKind.categoryRank => DateTime(_today.year, _today.month),
  };
  late final _rows = _watch();

  Stream<List<_ChartRow>> _watch() {
    final transactions = database.transactions;
    final categories = database.categories;
    final query = database.selectOnly(transactions).join([
      drift.leftOuterJoin(
          categories, categories.categoryPk.equalsExp(transactions.categoryFk),
          useColumns: false),
    ])
      ..addColumns([
        transactions.amount,
        transactions.income,
        transactions.dateCreated,
        transactions.categoryFk,
        categories.name,
        categories.colour,
      ])
      ..where(transactions.walletFk.equals(widget.wallet.walletPk) &
          transactions.paid.equals(true) &
          transactions.skipPaid.equals(false) &
          transactions.categoryFk.equals('0').not() &
          transactions.pairedTransactionFk.isNull() &
          transactions.objectiveLoanFk.isNull() &
          transactions.dateCreated.isBiggerOrEqualValue(_periodStart) &
          transactions.dateCreated.isSmallerThanValue(
              DateTime(_today.year, _today.month, _today.day + 1)));
    return query.watch().map((list) => [
          for (final row in list)
            (
              amount: row.read(transactions.amount)!.abs(),
              income: row.read(transactions.income)!,
              day: row.read(transactions.dateCreated)!,
              categoryId: row.read(transactions.categoryFk)!,
              category: row.read(categories.name) ?? 'Sem categoria',
              color: row.read(categories.colour),
            ),
        ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wallet = widget.wallet;
    final wallets = context.watch<AllWallets>();
    final locale = Localizations.localeOf(context).toString();
    String money(double amount) => convertToMoney(wallets, amount,
        currencyKey: wallet.currency?.toLowerCase(),
        decimals: wallet.decimals,
        forceAllDecimals: true,
        forceDefaultNumberFormatter: true,
        displayLocale: locale);
    return Card(
      margin: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 12),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.kind.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 3),
            Text(
                [wallet.name, wallet.currency?.toUpperCase()]
                    .whereType<String>()
                    .join(' · '),
                style: theme.textTheme.bodyMedium),
            const SizedBox(height: 14),
            StreamBuilder<List<_ChartRow>>(
              stream: _rows,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Text('Gráfico indisponível.');
                }
                if (!snapshot.hasData) return const LinearProgressIndicator();
                final rows = snapshot.data!
                    .where((item) => item.amount.isFinite && item.amount > 0)
                    .toList();
                if (rows.isEmpty) {
                  return const Text('Sem lançamentos pagos neste período.');
                }
                return switch (widget.kind) {
                  DashboardChartKind.weeklyFlow =>
                    _weekly(context, rows, money, locale),
                  DashboardChartKind.monthlyNet =>
                    _monthly(context, rows, money, locale),
                  DashboardChartKind.categoryRank =>
                    _ranking(context, rows, money, locale),
                };
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _weekly(BuildContext context, List<_ChartRow> rows,
      String Function(double) money, String locale) {
    final days = List.generate(
        7,
        (index) => DateTime(
            _periodStart.year, _periodStart.month, _periodStart.day + index));
    final inflow = List<double>.filled(days.length, 0);
    final outflow = List<double>.filled(days.length, 0);
    for (final row in rows) {
      final index = days.indexWhere((day) => DateUtils.isSameDay(day, row.day));
      if (index >= 0) (row.income ? inflow : outflow)[index] += row.amount;
    }
    final scheme = Theme.of(context).colorScheme;
    final date = DateFormat.yMd(locale);
    final incoming = getColor(context, 'incomeAmount');
    final outgoing = getColor(context, 'expenseAmount');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(spacing: 12, children: [
          Text('+ Entradas', style: TextStyle(color: incoming)),
          Text('− Saídas', style: TextStyle(color: outgoing)),
        ]),
        const SizedBox(height: 8),
        SizedBox(
          height: 154,
          child: BarChart(
              BarChartData(
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: _axis(context, days, DateFormat.d(locale)),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => scheme.surfaceContainerHighest,
                    getTooltipItem: (group, _, rod, index) => BarTooltipItem(
                      '${date.format(days[group.x])}\n'
                      '${index == 0 ? 'Entradas' : 'Saídas'}  ${money(rod.toY)}',
                      TextStyle(color: scheme.onSurface),
                    ),
                  ),
                ),
                barGroups: [
                  for (final (index, _) in days.indexed)
                    BarChartGroupData(
                        x: index,
                        groupVertically: false,
                        barsSpace: 3,
                        barRods: [
                          BarChartRodData(
                              toY: inflow[index], color: incoming, width: 6),
                          BarChartRodData(
                              toY: outflow[index], color: outgoing, width: 6),
                        ]),
                ],
              ),
              swapAnimationDuration: Duration.zero),
        ),
        _breakdown([
          for (final (i, day) in days.indexed)
            (
              DateFormat.Md(locale).format(day),
              '+ ${money(inflow[i])} · − ${money(outflow[i])}'
            ),
        ]),
      ],
    );
  }

  Widget _monthly(BuildContext context, List<_ChartRow> rows,
      String Function(double) money, String locale) {
    final months = List.generate(
        6, (i) => DateTime(_periodStart.year, _periodStart.month + i));
    final net = List<double>.filled(months.length, 0);
    for (final row in rows) {
      final i = (row.day.year - _periodStart.year) * 12 +
          row.day.month -
          _periodStart.month;
      if (i >= 0 && i < net.length)
        net[i] += row.income ? row.amount : -row.amount;
    }
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final date = DateFormat.yMMM(locale);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 160,
          child: LineChart(
              LineChartData(
                minX: 0,
                maxX: 5,
                minY: net.fold<double>(0, (a, b) => a < b ? a : b) * 1.12 - .01,
                maxY: net.fold<double>(0, (a, b) => a > b ? a : b) * 1.12 + .01,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: _axis(context, months, DateFormat.MMM(locale)),
                extraLinesData: ExtraLinesData(horizontalLines: [
                  HorizontalLine(
                      y: 0,
                      color: Theme.of(context).colorScheme.outlineVariant),
                ]),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => scheme.surfaceContainerHighest,
                    getTooltipItems: (spots) => [
                      for (final spot in spots)
                        LineTooltipItem(
                          '${date.format(months[spot.x.round()])}\n'
                          'Líquido  ${money(spot.y)}',
                          TextStyle(color: scheme.onSurface),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (final (i, value) in net.indexed)
                        FlSpot(i.toDouble(), value),
                    ],
                    color: accent,
                    barWidth: 2.5,
                    belowBarData: BarAreaData(
                      show: true,
                      applyCutOffY: true,
                      cutOffY: 0,
                      color: accent.withOpacity(.16),
                    ),
                  ),
                ],
              ),
              duration: Duration.zero),
        ),
        _breakdown([
          for (final (i, month) in months.indexed)
            (DateFormat.yMMM(locale).format(month), money(net[i])),
        ]),
      ],
    );
  }

  FlTitlesData _axis(
          BuildContext context, List<DateTime> periods, DateFormat format) =>
      FlTitlesData(
        topTitles: const AxisTitles(),
        leftTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        bottomTitles: AxisTitles(
            sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 24,
          interval: 1,
          getTitlesWidget: (value, _) {
            final index = value.round();
            if (index < 0 || index >= periods.length)
              return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(format.format(periods[index]),
                  textScaler: TextScaler.noScaling,
                  style: Theme.of(context).textTheme.labelSmall),
            );
          },
        )),
      );

  Widget _ranking(BuildContext context, List<_ChartRow> rows,
      String Function(double) money, String locale) {
    final scheme = Theme.of(context).colorScheme;
    final month = DateFormat.yMMM(locale).format(_periodStart);
    final totals = <String, double>{};
    final metadata = <String, ({String title, String? color})>{};
    for (final row in rows.where((row) => !row.income)) {
      totals.update(row.categoryId, (old) => old + row.amount,
          ifAbsent: () => row.amount);
      metadata[row.categoryId] = (title: row.category, color: row.color);
    }
    if (totals.isEmpty) return const Text('Sem despesas pagas neste mês.');
    final ranked = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in ranked.take(5))
          Tooltip(
              message:
                  '$month\n${metadata[entry.key]!.title}  ${money(entry.value)}',
              child: Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        children: [
                          Text(metadata[entry.key]!.title),
                          Text(money(entry.value)),
                        ]),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: entry.value / ranked.first.value,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(5),
                      color: readableForeground(
                        categoryIdentityColor(
                            entry.key, metadata[entry.key]!.color),
                        scheme.surface,
                        3,
                      ),
                      semanticsLabel: metadata[entry.key]!.title,
                      semanticsValue: money(entry.value),
                    ),
                  ],
                ),
              )),
      ],
    );
  }

  Widget _breakdown(List<(String, String)> values) => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Ver valores'),
        children: [
          for (final (period, value) in values)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 7),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('$period · $value'),
              ),
            ),
        ],
      );
}
