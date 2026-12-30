part of 'installments.dart';

class PurchaseMonth {
  const PurchaseMonth(this.due, this.installment, this.pending);
  final DateTime due;
  final int installment;
  final int pending;
  int get combined => pending + installment;
}

// A read-only comparison. Use the same rounding and end-of-month rules as
// InstallmentPlans.create, even when a shorter preview is shown.
Future<List<PurchaseMonth>> purchaseImpact({
  required InstallmentPlans plans,
  required TransactionWallet wallet,
  required DateTime first,
  required int totalMinor,
  required int count,
  required Plan plan,
}) async {
  if (count < minInstallmentCount ||
      count > maxInstallmentCount ||
      totalMinor < count) {
    throw const FormatException('Confira o total e o número de parcelas.');
  }
  final length = count > plan.monthsToCompare ? plan.monthsToCompare : count;
  final sums = List<int>.filled(length, 0);
  final start = DateTime(first.year, first.month);
  final end = DateTime(first.year, first.month + length);
  final table = plans.db.transactions;
  final query = plans.db.selectOnly(table)
    ..addColumns([table.dateCreated, table.amount])
    ..where(table.walletFk.equals(wallet.walletPk) &
        table.income.equals(false) &
        table.paid.equals(false) &
        table.skipPaid.equals(false) &
        table.type.isIn([
          TransactionSpecialType.upcoming.index,
          TransactionSpecialType.subscription.index,
          TransactionSpecialType.repetitive.index,
        ]) &
        table.dateCreated.isBiggerOrEqualValue(start) &
        table.dateCreated.isSmallerThanValue(end));
  final scale = _factor(wallet.decimals);
  for (final row in await query.get()) {
    final date = row.read(table.dateCreated);
    final value = row.read(table.amount);
    if (date == null || value == null || !value.isFinite) continue;
    final month = _monthOrdinal(date) - _monthOrdinal(start);
    if (month >= 0 && month < length) {
      sums[month] += (value.abs() * scale).round();
    }
  }
  return List.generate(
      length,
      (i) => PurchaseMonth(installmentDate(first, i),
          _splitMinor(totalMinor, count, i), sums[i]));
}

class PurchaseImpactPage extends StatefulWidget {
  const PurchaseImpactPage(
      {super.key,
      required this.loadMonths,
      required this.wallet,
      required this.totalMinor,
      required this.count,
      required this.first,
      this.access});
  final Future<List<PurchaseMonth>> Function(Plan) loadMonths;
  final TransactionWallet wallet;
  final int totalMinor, count;
  final DateTime first;
  final PlayAccess? access;
  @override
  State<PurchaseImpactPage> createState() => _PurchaseImpactPageState();
}

class _PurchaseImpactPageState extends State<PurchaseImpactPage> {
  PlayAccess get _access => widget.access ?? playAccess;
  late Plan _tier;
  late Future<List<PurchaseMonth>> _result;

  @override
  void initState() {
    super.initState();
    _load();
    _access.addListener(_checkPlan);
  }

  void _load() {
    _tier = _access.plan;
    _result = widget.loadMonths(_tier);
  }

  void _checkPlan() {
    if (mounted && _access.plan != _tier) setState(_load);
  }

  @override
  void dispose() {
    _access.removeListener(_checkPlan);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final wallet = widget.wallet;
    final code = wallet.currency?.toUpperCase() ?? '';
    final formatter = NumberFormat.currency(
        locale: 'pt_BR',
        symbol: code == 'BRL' ? r'R$' : code,
        decimalDigits: wallet.decimals);
    String money(int n) => formatter.format(n / _factor(wallet.decimals));
    String date(DateTime d) => DateFormat('dd/MM/yyyy').format(d);
    return Scaffold(
      appBar: AppBar(title: const Text('Impacto da compra')),
      body: SafeArea(
          child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: FutureBuilder<List<PurchaseMonth>>(
            key: ValueKey(_tier),
            future: _result,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                    child: OutlinedButton(
                        onPressed: () => setState(_load),
                        child: const Text('Tentar calcular novamente', textAlign: TextAlign.center)));
              }
              if (!snapshot.hasData)
                return const Center(child: CircularProgressIndicator());
              final months = snapshot.requireData;
              final peak =
                  months.reduce((a, b) => a.combined >= b.combined ? a : b);
              final limited = months.length < widget.count;
              final end = installmentDate(widget.first, widget.count - 1);
              return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
                  children: [
                    Text(wallet.name, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(money(widget.totalMinor) +
                        ' em ' +
                        widget.count.toString() +
                        ' parcelas'),
                    Text(date(widget.first) + ' até ' + date(end)),
                    const SizedBox(height: 12),
                    Card(
                        color: colors.primaryContainer,
                        margin: EdgeInsets.zero,
                        child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      'Maior total nos ' +
                                          months.length.toString() +
                                          ' meses exibidos',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                              color:
                                                  colors.onPrimaryContainer)),
                                  const SizedBox(height: 6),
                                  Text(money(peak.combined),
                                      style: theme.textTheme.headlineMedium
                                          ?.copyWith(
                                              color: colors.onPrimaryContainer,
                                              fontWeight: FontWeight.bold)),
                                  Text(
                                      DateFormat.yMMMM('pt_BR')
                                          .format(peak.due),
                                      style: TextStyle(
                                          color: colors.onPrimaryContainer)),
                                ]))),
                    const SizedBox(height: 12),
                    Text(
                        'Somamos cada parcela às despesas por pagar já registradas nessa conta no mesmo mês. '
                        'A simulação não altera o extrato.',
                        style: theme.textTheme.bodyMedium),
                    if (limited) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.lock_outline_rounded, size: 18),
                        onPressed: () => showPlans(context,
                            'O Plus mostra até 120 meses. Você pode cadastrar todas as parcelas no plano atual.'),
                        label: const Text('Simular até 120 meses com Plus', textAlign: TextAlign.center),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(spacing: 14, runSpacing: 4, children: [
                      _key(colors.outline, 'Pendentes'),
                      _key(colors.primary, 'Nova parcela'),
                    ]),
                    for (final (i, m) in months.indexed)
                      Padding(
                          padding: const EdgeInsets.only(top: 18),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    spacing: 6,
                                    children: [
                                      Text((i + 1).toString() +
                                          'ª · ' +
                                          date(m.due)),
                                      Text(money(m.combined),
                                          style: theme.textTheme.titleSmall),
                                    ]),
                                const SizedBox(height: 6),
                                ExcludeSemantics(
                                    child: ClipRRect(
                                        borderRadius: BorderRadius.circular(7),
                                        child: SizedBox(
                                            height: 10,
                                            child: LayoutBuilder(
                                                builder: (_, box) =>
                                                    Row(children: [
                                                      Container(
                                                          color: colors.outline,
                                                          width: box.maxWidth *
                                                              m.pending /
                                                              peak.combined),
                                                      Container(
                                                          color: colors.primary,
                                                          width: box.maxWidth *
                                                              m.installment /
                                                              peak.combined),
                                                    ]))))),
                                const SizedBox(height: 4),
                                Text(
                                    money(m.pending) +
                                        ' + ' +
                                        money(m.installment),
                                    semanticsLabel: 'Pendentes ' +
                                        money(m.pending) +
                                        '. Parcela ' +
                                        money(m.installment),
                                    style: theme.textTheme.bodySmall),
                              ])),
                    const SizedBox(height: 20),
                    FilledButton.tonal(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Voltar à compra', textAlign: TextAlign.center)),
                  ]);
            },
          ),
        ),
      )),
    );
  }

  Widget _key(Color color, String name) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.circle, size: 12, color: color),
        const SizedBox(width: 6),
        Text(name)
      ]);
}
