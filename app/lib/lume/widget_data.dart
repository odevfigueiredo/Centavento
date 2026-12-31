import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart' show convertToMoney, getBudgetDate;
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/settings.dart' show appStateSettings;
import 'package:intl/intl.dart';

import 'account_flow.dart';
import 'scheduled_period.dart';

enum PanelKind {
  Balance('Saldo da conta', 'Account balance'),
  Upcoming('Por vir', 'Upcoming'),
  Goal('Metas', 'Goals'),
  Quick('Novo lançamento', 'Quick entry'),
  Budget('Orçamento', 'Budget'),
  Due('Vencimentos', 'Bills due'),
  Flow('Fluxo do mês', 'Monthly flow'),
  Review('Smart Sync', 'Smart Sync'),
  Next('Por vir · próximo mês', 'Upcoming · next month'),
  Late('Atrasados', 'Overdue'),
  Today('Gastos de hoje', 'Spent today'),
  WeekChart('Gráfico · 7 dias', 'Chart · 7 days'),
  MonthChart('Gráfico · 6 meses', 'Chart · 6 months');

  const PanelKind(this.pt, this.en);
  final String pt, en;
  bool get requiresPlus => this != Balance;
  bool get chart => this == WeekChart || this == MonthChart;
  bool get account =>
      chart ||
      this == Quick ||
      this == Balance ||
      this == Today ||
      this == Flow;
}

DateTime chartBoundary(PanelKind kind, DateTime now, int index) =>
    kind == PanelKind.WeekChart
        ? DateTime(now.year, now.month, now.day - 6 + index)
        : DateTime(now.year, now.month - 5 + index);

typedef PanelData = Map<String, Object>;

String widgetDate(DateTime date) =>
    DateFormat('yyyy-MM-dd', 'en_US').format(date);

/// Reuse the calendar and the same pending, non-skipped rows as the agenda.
Future<List<Transaction>> widgetSchedule(
    FinanceDatabase db, PanelKind kind, DateTime now) async {
  final day = DateTime(now.year, now.month, now.day);
  final (overdue, window) = switch (kind) {
    PanelKind.Upcoming => (false, ScheduledPeriod.total.window(day)),
    PanelKind.Next => (false, ScheduledPeriod.monthly.window(day)),
    PanelKind.Late => (true, ScheduledPeriod.total.window(day)),
    PanelKind.Due => (null, ScheduledWindow.billsDue(day)),
    _ => throw ArgumentError.value(kind),
  };
  return db.watchAllOverdueUpcomingTransactions(overdue, window: window).first;
}

class WidgetData {
  WidgetData(this.db, this.wallets, this.now, this.locale);
  final FinanceDatabase db;
  final AllWallets wallets;
  final DateTime now;
  final String locale;
  bool get en => locale.startsWith('en');
  String tr(String pt, String english) => en ? english : pt;
  DateTime get tomorrow => DateTime(now.year, now.month, now.day + 1);
  DateTime get nextMonth => DateTime(now.year, now.month + 1);
  String get updated => DateFormat.Hm(locale).format(now);
  late final balances = db.watchAllWalletsWithDetails().first;
  late final budgets = db.watchAllBudgets(hideArchived: true).first;

  String money(TransactionWallet wallet, double value) {
    final currency = wallet.currency?.toLowerCase();
    final symbol = getCurrencyString(wallets, currencyKey: currency);
    return convertToMoney(wallets, value,
        currencyKey: currency,
        customSymbol: symbol.isEmpty ? currency?.toUpperCase() : symbol,
        forceHideCurrencyName: true,
        decimals: wallet.decimals,
        forceAllDecimals: true,
        forceDefaultNumberFormatter: true,
        displayLocale: locale);
  }

  Future<PanelData> _chart(PanelKind kind, TransactionWallet wallet) async {
    final daily = kind == PanelKind.WeekChart;
    final count = daily ? 7 : 6;
    final labels = <String>[];
    final incoming = <double>[], outgoing = <double>[];
    DateTime boundary(int index) => chartBoundary(kind, now, index);
    for (var i = 0; i < count; i++) {
      final flow = await watchAccountFlow(
              db, wallet.walletPk, boundary(i), boundary(i + 1))
          .first;
      incoming.add(flow.income.abs());
      outgoing.add(flow.expense.abs());
      labels.add(daily
          ? DateFormat('dd').format(boundary(i))
          : DateFormat.MMM(locale).format(boundary(i)).replaceAll('.', ''));
    }
    PanelData series(List<double> values, bool income) {
      final peak = values.reduce((a, b) => a > b ? a : b);
      final label = income ? tr('Renda', 'Income') : tr('Gastos', 'Expenses');
      final period = daily ? tr('7 dias', '7 days') : tr('6 meses', '6 months');
      return {
        'title': '$label · $period',
        'shortTitle': label,
        'tone': income ? 'in' : 'out',
        'value': money(wallet, values.fold<double>(0, (a, b) => a + b)),
        'bars': [
          for (final v in values) peak > 0 ? (100 * v / peak).round() : 0
        ],
        'labels': labels,
        'note': '${wallet.name} · $updated',
        'description': [
          for (var i = 0; i < count; i++)
            '${labels[i]} · ${money(wallet, values[i])}'
        ].join(', '),
      };
    }

    return {
      ...series(outgoing, false),
      'incoming': series(incoming, true),
      'until': widgetDate(tomorrow)
    };
  }

  Future<PanelData> account(PanelKind kind, String ref) async {
    final wallet = wallets.indexedByPk[ref];
    if (wallet == null) return {'missing': true};
    final name = wallet.name;
    if (kind.chart) return _chart(kind, wallet);
    if (kind == PanelKind.Balance) {
      final balance =
          (await balances).firstWhere((e) => e.wallet.walletPk == ref);
      return {
        'title': name,
        'value': money(wallet, balance.totalSpent ?? 0),
        'note': tr('Ver extrato', 'Statement') + ' · ' + updated
      };
    }
    final today = kind == PanelKind.Today;
    final start = DateTime(now.year, now.month, today ? now.day : 1);
    final end = today ? tomorrow : nextMonth;
    final flow = await watchAccountFlow(db, ref, start, end).first;
    if (today) {
      return {
        'title': tr('Gastos de hoje', 'Spent today'),
        'value': money(wallet, -flow.expense),
        'note': '$name · $updated',
        'until': widgetDate(end)
      };
    }
    final net = flow.income + flow.expense;
    return {
      'title':
          tr('Fluxo', 'Flow') + ' · ' + DateFormat.yMMM(locale).format(start),
      'shortTitle':
          tr('Fluxo', 'Flow') + ' · ' + DateFormat.MMM(locale).format(start),
      'value': (net > 0 ? '+' : '') + money(wallet, net),
      'note': '$name · $updated',
      'until': widgetDate(end),
      'rows': [
        {
          'name': tr('↙ Entradas', '↙ Inflow'),
          'amount': money(wallet, flow.income),
          'tone': 'in'
        },
        {
          'name': tr('↗ Saídas', '↗ Outflow'),
          'amount': money(wallet, flow.expense.abs()),
          'tone': 'out'
        }
      ]
    };
  }

  late final goals = db
      .watchAllObjectives(objectiveType: ObjectiveType.goal, hideArchived: true)
      .first;

  Future<PanelData> goal(String ref) async {
    final goal = (await goals).where((g) => g.objectivePk == ref).firstOrNull;
    final primary = wallets.indexedByPk[appStateSettings['selectedWalletPk']];
    if (goal == null ||
        primary == null ||
        wallets.indexedByPk[goal.walletFk] == null) {
      return {'missing': true};
    }
    final target = objectiveAmountToPrimaryCurrency(wallets, goal);
    final sum = await db.watchTotalTowardsObjective(wallets, goal).first ?? 0;
    final total = goal.income ? sum : -sum;
    if (!target.isFinite || target <= 0 || !total.isFinite) {
      return {'title': goal.name, 'value': tr('Ver meta', 'View goal')};
    }
    final done = total >= target;
    final percent = (100 * total / target).floor().clamp(0, 100);
    return {
      'title': goal.name,
      'value': money(primary, total),
      'progress': percent,
      'note': done
          ? tr('Meta atingida', 'Goal reached')
          : '$percent% · ' +
              tr('Faltam ', 'Remaining ') +
              money(primary, target - total),
      'rows': [
        {'name': tr('Objetivo', 'Target'), 'amount': money(primary, target)},
        if (goal.endDate != null)
          {
            'name': tr('Prazo', 'Deadline'),
            'amount': DateFormat.yMMMd(locale).format(goal.endDate!)
          },
      ]
    };
  }

  Future<PanelData> budget(String ref) async {
    final b = (await budgets)
        .where((b) => b.budgetPk == ref && !b.income)
        .firstOrNull;
    final primary = wallets.indexedByPk[appStateSettings['selectedWalletPk']];
    if (b == null || primary == null) return {'missing': true};
    final range = getBudgetDate(b, now);
    final limit = budgetAmountToPrimaryCurrency(wallets, b);
    if (limit <= 0 ||
        !limit.isFinite ||
        range.start.isAfter(now) ||
        range.end.isBefore(DateTime(now.year, now.month, now.day))) {
      return {
        'title': b.name,
        'value': tr('Ver orçamento', 'View budget'),
        'until': widgetDate(tomorrow)
      };
    }
    final rows = await db
        .watchTotalSpentInEachCategoryInTimeRangeFromCategories(
          allWallets: wallets,
          start: range.start,
          end: range.end,
          categoryFks: b.categoryFks,
          categoryFksExclude: b.categoryFksExclude,
          budgetTransactionFilters: b.budgetTransactionFilters,
          memberTransactionFilters: b.memberTransactionFilters,
          onlyShowTransactionsBelongingToBudgetPk:
              b.sharedKey != null || b.addedTransactionsOnly
                  ? b.budgetPk
                  : null,
          budget: b,
        )
        .first;
    final spent = -rows.fold<double>(0, (sum, e) => sum + e.total);
    final left = limit - spent;
    final percent = (100 * spent / limit).round().clamp(0, 99999);
    return {
      'title': b.name,
      'value': money(primary, left),
      'progress': percent,
      'tone': left < 0 ? 'out' : 'base',
      'note': spent < 0
          ? tr('Disponível com receitas', 'Available including income')
          : left < 0
              ? tr('Acima do limite', 'Over budget') + ' · $percent%'
              : tr('Disponível', 'Available') +
                  ' · $percent% ' +
                  tr('usado', 'used'),
      'until': widgetDate(
          DateTime(range.end.year, range.end.month, range.end.day + 1)),
      'rows': [
        {
          'name': spent < 0
              ? tr('Crédito líquido', 'Net credit')
              : tr('Usado', 'Used'),
          'amount': money(primary, spent.abs())
        },
        {'name': tr('Limite', 'Limit'), 'amount': money(primary, limit)}
      ]
    };
  }

  Future<PanelData> schedule(PanelKind kind, {bool advance = true}) async {
    final rows = await widgetSchedule(db, kind, now);
    final next = kind == PanelKind.Next;
    final day = DateTime(now.year, now.month, now.day);
    final title = next
        ? tr('Por vir', 'Upcoming') +
            ' · ' +
            DateFormat.yMMM(locale).format(nextMonth)
        : en
            ? kind.en
            : kind.pt;
    final currencies = rows
        .map((r) => wallets.indexedByPk[r.walletFk]?.currency?.toUpperCase())
        .toSet();
    final currency = currencies.length == 1 ? currencies.first : null;
    final count = rows.length;
    final label = count == 1
        ? tr('1 pendente', '1 pending')
        : tr('$count pendentes', '$count pending');
    final canTotal = currency != null && currency.isNotEmpty;
    final total = rows.fold<double>(0, (sum, r) => sum + r.amount);
    final value = rows.isEmpty
        ? tr('Tudo em dia', 'All clear')
        : !canTotal
            ? label
            : money(wallets.indexedByPk[rows.first.walletFk]!,
                kind == PanelKind.Due ? -total : total);
    final note = rows.isEmpty
        ? updated
        : canTotal
            ? '$label · ' +
                (kind == PanelKind.Due
                    ? tr('a pagar', 'due')
                    : tr('líquido', 'net'))
            : tr('Por moeda no app', 'By currency in app');
    final items = <PanelData>[];
    for (final row in rows.take(3)) {
      final account = wallets.indexedByPk[row.walletFk];
      if (account == null) continue;
      final date = DateFormat.MMMd(locale).format(row.dateCreated);
      final overdue = row.dateCreated.isBefore(day);
      final name = row.name.trim().isEmpty
          ? tr('Agendado', 'Scheduled')
          : row.name.trim();
      items.add({
        'name': (overdue ? '! ' : '') + '$date · $name',
        'amount': money(account, row.amount),
        'tone': row.income ? 'in' : 'out',
        'key': row.transactionPk
      });
    }
    return {
      'title': title,
      if (next)
        'shortTitle': tr('Por vir', 'Upcoming') +
            ' · ' +
            DateFormat.MMM(locale).format(nextMonth),
      'value': value, 'note': note, 'rows': items,
      'tone': kind == PanelKind.Late && count > 0 ? 'out' : 'base',
      'until': widgetDate(next ? nextMonth : tomorrow),
      // Allow one calendar boundary while Flutter is closed. Never relabel
      // an expired period with the current date.
      if (next && advance)
        'next': await WidgetData(db, wallets, nextMonth, locale)
            .schedule(kind, advance: false)
    };
  }
}
