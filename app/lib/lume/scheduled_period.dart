enum ScheduledPeriod {
  monthly,
  yearly,
  total;

  static ScheduledPeriod fromPreference(
    Object? value, {
    ScheduledPeriod fallback = ScheduledPeriod.monthly,
  }) =>
      values.where((period) => period.name == value).firstOrNull ?? fallback;

  ScheduledWindow window(DateTime now, {bool overdue = false}) {
    final today = DateTime(now.year, now.month, now.day);
    switch (this) {
      case ScheduledPeriod.monthly:
        // Atrasos têm como referência o mês em curso. Para os pagamentos
        // a vencer, o mês inteiro seguinte começa no primeiro dia.
        final start = DateTime(today.year, today.month + (overdue ? 0 : 1));
        return ScheduledWindow(
          today: today,
          start: start,
          end: DateTime(start.year, start.month + 1),
        );
      case ScheduledPeriod.yearly:
        return ScheduledWindow(
          today: today,
          start: DateTime(today.year),
          end: DateTime(today.year + 1),
        );
      case ScheduledPeriod.total:
        return ScheduledWindow(today: today);
    }
  }
}

class ScheduledWindow {
  const ScheduledWindow({
    required this.today,
    this.start,
    this.end,
    this.expensesOnly = false,
  });

  /// Unpaid expenses up to and including the sixth day after today.
  factory ScheduledWindow.billsDue(DateTime today) => ScheduledWindow(
        today: DateTime(today.year, today.month, today.day),
        end: DateTime(today.year, today.month, today.day + 7),
        expensesOnly: true,
      );

  final DateTime today;
  final DateTime? start;
  final DateTime? end;
  final bool expensesOnly;
}

const scheduledMenuPeriodKey = 'scheduledMenuPeriod';
const upcomingCardPeriodKey = 'scheduledUpcomingPeriod';
const overdueCardPeriodKey = 'scheduledOverduePeriod';

const upcomingCardVisibilityKey = 'showUpcomingPayments';
const overdueCardVisibilityKey = 'showOverduePayments';
