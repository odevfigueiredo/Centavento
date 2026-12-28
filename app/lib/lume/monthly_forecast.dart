import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart' show convertToMoney;
import 'package:budget/struct/databaseGlobal.dart' show database;
import 'package:drift/drift.dart' as drift;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

class MonthlyForecastChart extends StatelessWidget {
  const MonthlyForecastChart({super.key});
  @override
  Widget build(BuildContext context) {
    final wallets = context.watch<AllWallets>();
    final selected = context.watch<SelectedWalletPk>().selectedWalletPk;
    final wallet = wallets.indexedByPk[selected];
    if (wallet == null) return const SizedBox.shrink();
    return _WalletForecast(key: ValueKey(wallet.walletPk), wallet: wallet);
  }
}

class _WalletForecast extends StatefulWidget {
  const _WalletForecast({super.key, required this.wallet});
  final TransactionWallet wallet;

  @override
  State<_WalletForecast> createState() => _WalletForecastState();
}

class _WalletForecastState extends State<_WalletForecast> {
  late final _today = DateUtils.dateOnly(DateTime.now());
  late final _months = List.generate(
    6,
    (index) => DateTime(_today.year, _today.month + index),
  );
  late final _transactions = _watch();

  Stream<List<Transaction>> _watch() => (database.select(database.transactions)
        ..where((row) =>
            row.walletFk.equals(widget.wallet.walletPk) &
            row.paid.equals(false) &
            row.skipPaid.equals(false) &
            row.type.isIn([
              TransactionSpecialType.upcoming.index,
              TransactionSpecialType.subscription.index,
              TransactionSpecialType.repetitive.index,
            ]) &
            row.dateCreated.isBiggerOrEqualValue(_today) &
            row.dateCreated
                .isSmallerThanValue(DateTime(_today.year, _today.month + 6))))
      .watch();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final incomeColor = getColor(context, 'incomeAmount');
    final expenseColor = getColor(context, 'expenseAmount');
    final locale = Localizations.localeOf(context).toString();
    final shortDate = DateFormat.MMM(locale);
    final titleDate = DateFormat.yMMMM(locale);
    final wallet = widget.wallet;
    final wallets = context.watch<AllWallets>();
    String money(double amount) => convertToMoney(wallets, amount,
        currencyKey: wallet.currency,
        decimals: wallet.decimals,
        forceAllDecimals: true,
        forceDefaultNumberFormatter: true,
        displayLocale: locale);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Projeção de 6 meses', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text([wallet.name, wallet.currency].whereType<String>().join(' · '),
                style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            StreamBuilder<List<Transaction>>(
              stream: _transactions,
              builder: (context, snapshot) {
                if (snapshot.hasError)
                  return const Text('Projeção indisponível.');
                if (!snapshot.hasData) return const LinearProgressIndicator();
                final inflow = List<double>.filled(6, 0);
                final outflow = List<double>.filled(6, 0);
                for (final item in snapshot.data!) {
                  final index = (item.dateCreated.year - _today.year) * 12 +
                      item.dateCreated.month -
                      _today.month;
                  if (index < 0 || index >= 6 || !item.amount.isFinite)
                    continue;
                  (item.income ? inflow : outflow)[index] += item.amount.abs();
                }
                if (inflow.every((amount) => amount == 0) &&
                    outflow.every((amount) => amount == 0)) {
                  return const Text(
                      'Nenhum lançamento previsto para esta conta.');
                }
                final maximum = inflow.reduce((a, b) => a > b ? a : b);
                final minimum = outflow.reduce((a, b) => a > b ? a : b);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(spacing: 12, runSpacing: 4, children: [
                      Text('+ Entradas', style: TextStyle(color: incomeColor)),
                      Text('- Saídas', style: TextStyle(color: expenseColor)),
                    ]),
                    const SizedBox(height: 10),
                    SizedBox(
                        height: 165,
                        child: LayoutBuilder(
                          builder: (context, box) => BarChart(
                            BarChartData(
                              alignment: BarChartAlignment.spaceAround,
                              minY: minimum == 0 ? 0 : -minimum * 1.07,
                              maxY: maximum == 0 ? 0 : maximum * 1.07,
                              baselineY: 0,
                              borderData: FlBorderData(show: false),
                              gridData: const FlGridData(show: false),
                              extraLinesData: ExtraLinesData(horizontalLines: [
                                HorizontalLine(
                                    y: 0,
                                    color: theme.colorScheme.outline,
                                    strokeWidth: 1),
                              ]),
                              titlesData: FlTitlesData(
                                topTitles: const AxisTitles(),
                                rightTitles: const AxisTitles(),
                                leftTitles: const AxisTitles(),
                                bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                  showTitles: true,
                                  interval: 1,
                                  reservedSize: 22,
                                  getTitlesWidget: (value, _) {
                                    final index = value.toInt();
                                    if (index < 0 ||
                                        index >= 6 ||
                                        (box.maxWidth < 250 && index.isOdd)) {
                                      return const SizedBox.shrink();
                                    }
                                    return Text(
                                        shortDate.format(_months[index]),
                                        textScaler: const TextScaler.linear(1),
                                        style: theme.textTheme.labelSmall);
                                  },
                                )),
                              ),
                              barTouchData: BarTouchData(
                                touchTooltipData: BarTouchTooltipData(
                                  fitInsideHorizontally: true,
                                  fitInsideVertically: true,
                                  getTooltipColor: (_) =>
                                      theme.colorScheme.surfaceContainerHighest,
                                  getTooltipItem: (group, _, rod, index) =>
                                      BarTooltipItem(
                                    '${titleDate.format(_months[group.x])}\n'
                                    '${index == 0 ? 'Entradas' : 'Saídas'}  ${money(rod.toY)}',
                                    theme.textTheme.labelMedium!.copyWith(
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                              barGroups: [
                                for (var i = 0; i < 6; i++)
                                  BarChartGroupData(
                                      x: i,
                                      barsSpace: 4,
                                      barRods: [
                                        BarChartRodData(
                                            toY: inflow[i],
                                            color: incomeColor,
                                            width: box.maxWidth < 280 ? 8 : 13),
                                        BarChartRodData(
                                            toY: -outflow[i],
                                            color: expenseColor,
                                            width: box.maxWidth < 280 ? 8 : 13),
                                      ]),
                              ],
                            ),
                            swapAnimationDuration:
                                MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 200),
                          ),
                        )),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Valores por mês'),
                      children: [
                        for (var i = 0; i < 6; i++)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(titleDate.format(_months[i])),
                            subtitle: Text('Entradas ' +
                                money(inflow[i]) +
                                '\nSaídas ' +
                                money(-outflow[i])),
                          ),
                      ],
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
