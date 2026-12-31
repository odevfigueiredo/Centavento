part of 'installments.dart';

// Match the same unambiguous monthly sequences as seriesFor, without
// issuing a separate database query for every candidate.
List<InstallmentSeries> _groupPurchases(List<Transaction> rows) {
  final native = <String, List<Transaction>>{};
  final originals = <String, Transaction>{};
  for (final row in rows) {
    if (_ordinal(row.transactionPk) != null) {
      (native[_series(row.transactionPk)] ??= []).add(row);
    }
  }
  final legacy =
      <(String, String, String?, int, String, int), List<Transaction>>{};
  for (final row in rows) {
    if (_ordinal(row.transactionPk) != null) continue;
    if (canSplitExpense(row) &&
        native.containsKey(_convertedKey(row.transactionPk))) {
      originals[_convertedKey(row.transactionPk)] = row;
      continue;
    }
    final part = _legacyLabel(row);
    if (part == null) continue;
    final key = (
      row.walletFk,
      row.categoryFk,
      row.subCategoryFk,
      part.count,
      _normalizedTitle(part.title),
      _monthOrdinal(_dueDate(row)) - part.index
    );
    (legacy[key] ??= []).add(row);
  }
  final groups = <InstallmentSeries>[];
  for (final entry in native.entries) {
    final sorted = _ordered(entry.value);
    final original = originals[entry.key];
    if (original != null) sorted.insert(0, original);
    groups.add(InstallmentSeries._(
        sorted.first.transactionPk, sorted, _seriesCount(sorted), false));
  }
  for (final entry in legacy.entries) {
    final parts = entry.value;
    if (parts.length < 2 ||
        parts.map(_partOrdinal).toSet().length != parts.length) continue;
    parts.sort((a, b) => _partOrdinal(a).compareTo(_partOrdinal(b)));
    groups.add(InstallmentSeries._(
        parts.first.transactionPk, parts, entry.key.$4, true));
  }
  return groups;
}

class _PurchaseList extends StatelessWidget {
  const _PurchaseList(
      {required this.plans,
      required this.wallets,
      required this.paid,
      required this.onChange,
      required this.onEdit});
  final List<InstallmentSeries> plans;
  final Map<String, TransactionWallet> wallets;
  final bool paid;
  final ValueChanged<bool> onChange;
  final void Function(InstallmentSeries, bool) onEdit;

  String _sum(Iterable<Transaction> entries) {
    final totals = <(String, int), int>{};
    for (final row in entries) {
      final wallet = wallets[row.walletFk];
      final currency = wallet?.currency?.toUpperCase();
      final unit = currency == null || currency.isEmpty
          ? (wallet?.name ?? 'Sem conta')
          : currency;
      final decimals = wallet?.decimals ?? 2;
      final key = (unit, decimals);
      totals[key] =
          (totals[key] ?? 0) + (row.amount.abs() * _factor(decimals)).round();
    }
    return totals.entries.map((entry) {
      final (unit, decimals) = entry.key;
      return NumberFormat.currency(
              locale: 'pt_BR',
              symbol: unit == 'BRL' ? 'R\$' : unit,
              decimalDigits: decimals)
          .format(entry.value / _factor(decimals));
    }).join('  ·  ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = paid
        ? (theme.brightness == Brightness.dark
            ? const Color(0xff83dfc0)
            : const Color(0xff00694e))
        : colors.primary;
    final visible = <(InstallmentSeries, List<Transaction>)>[];
    final all = <Transaction>[];
    int sortByDate(Transaction a, Transaction b) => paid
        ? b.dateCreated.compareTo(a.dateCreated)
        : _dueDate(a).compareTo(_dueDate(b));
    for (final plan in plans) {
      final selected = plan.rows.where((row) => row.paid == paid).toList()
        ..sort(sortByDate);
      if (selected.isEmpty) continue;
      all.addAll(selected);
      visible.add((plan, selected));
    }
    visible.sort((a, b) => sortByDate(a.$2.first, b.$2.first));
    final today = DateUtils.dateOnly(DateTime.now());
    final lateParts =
        all.where((row) => !row.paid && _dueDate(row).isBefore(today));
    final fmt = DateFormat('dd/MM/yyyy');
    String status(Transaction row) {
      final date = _dueDate(row);
      if (row.paid) return 'Paga em ${fmt.format(row.dateCreated)}';
      if (date.isBefore(today)) return 'Vencida em ${fmt.format(date)}';
      if (DateUtils.isSameDay(today, date)) return 'Vence hoje';
      return 'Vence em ${fmt.format(date)}';
    }

    return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
                itemCount: visible.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0)
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<bool>(segments: const [
                            ButtonSegment(
                                value: false,
                                label: Text('A pagar',
                                    textAlign: TextAlign.center)),
                            ButtonSegment(
                                value: true,
                                label: Text('Já pagas',
                                    textAlign: TextAlign.center)),
                          ], selected: {
                            paid
                          }, onSelectionChanged: (s) => onChange(s.single)),
                          const SizedBox(height: 16),
                          if (all.isEmpty)
                            Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 54, 16, 8),
                                child: Column(children: [
                                  Icon(
                                      paid
                                          ? Icons.receipt_long_rounded
                                          : Icons.event_available_rounded,
                                      size: 48,
                                      color: accent),
                                  const SizedBox(height: 16),
                                  Text(
                                      paid
                                          ? 'Nenhuma parcela paga'
                                          : plans.isEmpty
                                              ? 'Sua primeira compra'
                                              : 'Tudo em dia',
                                      style: theme.textTheme.titleLarge,
                                      textAlign: TextAlign.center),
                                  const SizedBox(height: 8),
                                  Text(
                                      paid
                                          ? 'As parcelas que você marcar como pagas aparecerão aqui.'
                                          : plans.isEmpty
                                              ? 'Crie um parcelamento para acompanhar valores e vencimentos.'
                                              : 'Você não tem parcelas em aberto.',
                                      textAlign: TextAlign.center)
                                ]))
                          else
                            Container(
                                decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(24),
                                    gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color.alphaBlend(
                                              accent.withOpacity(.21),
                                              colors.surface),
                                          Color.alphaBlend(
                                              accent.withOpacity(.045),
                                              colors.surface)
                                        ])),
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(children: [
                                        Icon(
                                            paid
                                                ? Icons.verified_outlined
                                                : Icons.calendar_month_rounded,
                                            color: accent,
                                            size: 22),
                                        const SizedBox(width: 8),
                                        Expanded(
                                            child: Text(
                                                paid
                                                    ? 'Total pago'
                                                    : 'Total a pagar',
                                                style: theme
                                                    .textTheme.titleMedium))
                                      ]),
                                      const SizedBox(height: 8),
                                      Text(_sum(all),
                                          style: theme.textTheme.headlineMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.w800)),
                                      const SizedBox(height: 4),
                                      Text(
                                          '${all.length} ${all.length == 1 ? 'parcela' : 'parcelas'} em ${visible.length} ${visible.length == 1 ? 'compra' : 'compras'}'),
                                      if (lateParts.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        Text('Em atraso · ${_sum(lateParts)}',
                                            style: TextStyle(
                                                color: colors.error,
                                                fontWeight: FontWeight.w600)),
                                      ]
                                    ])),
                          const SizedBox(height: 16)
                        ]);
                  final (plan, selected) = visible[i - 1];
                  final first = selected.first;
                  final count = plan.count;
                  final done = plan.rows.where((row) => row.paid).length;
                  final left = plan.rows.length - done;
                  final missing = count - plan.rows.length;
                  final title = first.name.replaceFirst(_installmentLabel, '');
                  final equal = plan.rows.every((row) =>
                      row.amount == first.amount &&
                      row.walletFk == first.walletFk);
                  final due = !paid && _dueDate(first).isBefore(today);
                  return Card(
                      key: ValueKey((plan.selectedId, paid)),
                      margin: const EdgeInsets.only(bottom: 14),
                      clipBehavior: Clip.antiAlias,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                              color: colors.outlineVariant.withOpacity(.55))),
                      child: ExpansionTile(
                          shape: const Border(),
                          collapsedShape: const Border(),
                          tilePadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                          title: Text(title,
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 4),
                                Text('${count}x${equal ? ' de ${_sum([
                                        first
                                      ])}' : ''} · ${missing > 0 ? 'Registrado' : 'Total'} ${_sum(plan.rows)}'),
                                const SizedBox(height: 14),
                                LinearProgressIndicator(
                                    value: done / count,
                                    color: accent,
                                    minHeight: 7,
                                    borderRadius: BorderRadius.circular(8),
                                    backgroundColor: accent.withOpacity(.15),
                                    semanticsLabel: 'Parcelas pagas'),
                                const SizedBox(height: 7),
                                Text(
                                    '$done de $count pagas · ${left == 0 ? (missing > 0 ? 'Sem pendências' : 'Quitada') : left == 1 ? 'Falta 1' : 'Faltam $left'}',
                                    style: theme.textTheme.labelLarge),
                                if (missing > 0)
                                  Text('Sem registro · $missing',
                                      style: theme.textTheme.bodySmall),
                                const Divider(height: 22),
                                Text(
                                    '${paid ? 'Pago' : 'Em aberto'} · ${_sum(selected)}',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                            color: accent,
                                            fontWeight: FontWeight.bold)),
                                const SizedBox(height: 4),
                                Text(
                                    'Parcela ${_partOrdinal(first)}/$count · ${_sum([
                                      first
                                    ])}'),
                                Text(status(first),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                        color: due
                                            ? colors.error
                                            : colors.onSurfaceVariant)),
                              ]),
                          children: [
                            for (final row in selected)
                              ListTile(
                                leading: Icon(
                                    paid
                                        ? Icons.check_circle_outline
                                        : Icons.schedule_rounded,
                                    color:
                                        !paid && _dueDate(row).isBefore(today)
                                            ? colors.error
                                            : accent),
                                title: Text(
                                    'Parcela ${_partOrdinal(row)}/$count · ${_sum([
                                      row
                                    ])}'),
                                subtitle: Text(
                                    '${status(row)}\n${wallets[row.walletFk]?.name ?? 'Sem conta'}'),
                                onTap: () => onEdit(
                                    InstallmentSeries._(row.transactionPk,
                                        plan.rows, count, plan.legacy),
                                    true),
                              ),
                            Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(10, 4, 10, 14),
                                child: Wrap(
                                    alignment: WrapAlignment.center,
                                    spacing: 6,
                                    children: [
                                      FilledButton.tonalIcon(
                                          onPressed: () => onEdit(plan, true),
                                          icon: const Icon(Icons.edit_outlined),
                                          label: const Text(
                                              'Editar toda a série',
                                              textAlign: TextAlign.center)),
                                      if (left > 0 && done > 0)
                                        TextButton(
                                            onPressed: () =>
                                                onEdit(plan, false),
                                            child: const Text('Só as pendentes',
                                                textAlign: TextAlign.center)),
                                    ]))
                          ]));
                })));
  }
}
