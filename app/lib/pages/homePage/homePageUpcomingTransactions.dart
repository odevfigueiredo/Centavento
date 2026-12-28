import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/lume/dashboard_card_row.dart';
import 'package:budget/lume/home_layout.dart';
import 'package:budget/lume/scheduled_period.dart';
import 'package:budget/pages/upcomingOverdueTransactionsPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:timer_builder/timer_builder.dart';

class HomeScheduledPaymentCard extends StatelessWidget {
  const HomeScheduledPaymentCard({
    required this.profile,
    required this.overdue,
    super.key,
  });

  final HomeLayoutProfile profile;
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final period = profile.scheduledCardPeriod(overdue: overdue);
    final wallets = context.watch<AllWallets>();
    final theme = Theme.of(context);
    final icon =
        overdue ? Icons.event_busy_outlined : Icons.event_note_outlined;
    final color =
        getColor(context, overdue ? 'unPaidOverdue' : 'unPaidUpcoming');
    final title = (overdue ? 'overdue' : 'upcoming').tr();
    return TimerBuilder.periodic(
      const Duration(minutes: 1),
      builder: (context) {
        final range = period.window(DateTime.now(), overdue: overdue);
        return Card(
          margin: DashboardCardRow.cardMargin,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => pushRoute(
              context,
              UpcomingOverdueTransactions(
                overdueTransactions: overdue,
                initialPeriod: period,
              ),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 8, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: color, size: 19),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(title, style: theme.textTheme.titleMedium),
                      ),
                      IconButton(
                        tooltip: 'settings'.tr(),
                        onPressed: () => configureScheduledCard(
                          context,
                          profile,
                          overdue: overdue,
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 19),
                      ),
                    ],
                  ),
                  Text(
                    scheduledWindowLabel(context, period, range,
                        overdue: overdue),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  StreamBuilder<TotalWithCount?>(
                    key: ValueKey((overdue, period, range.today, wallets)),
                    stream: database.watchTotalWithCountOfUpcomingOverdue(
                      allWallets: wallets,
                      isOverdueTransactions: overdue,
                      window: range,
                    ),
                    builder: (context, snapshot) {
                      final amount = snapshot.data?.total;
                      final count = snapshot.data?.count;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            amount == null
                                ? '—'
                                : convertToMoney(
                                    wallets,
                                    amount,
                                    finalNumber: amount,
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (count != null)
                            Text(
                              '$count ' +
                                  (count == 1 ? 'transaction' : 'transactions')
                                      .tr()
                                      .toLowerCase(),
                              style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

Future<void> configureScheduledCard(
  BuildContext context,
  HomeLayoutProfile profile, {
  required bool overdue,
}) async {
  final current = profile.scheduledCardPeriod(overdue: overdue);
  final selected = await showModalBottomSheet<ScheduledPeriod>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              (overdue ? 'overdue' : 'upcoming').tr(),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            for (final period in ScheduledPeriod.values)
              RadioListTile<ScheduledPeriod>(
                value: period,
                groupValue: current,
                onChanged: (value) => Navigator.of(context).pop(value),
                title: Text(period.name.tr()),
                subtitle: Text(
                  scheduledWindowLabel(
                    context,
                    period,
                    period.window(DateTime.now(), overdue: overdue),
                    overdue: overdue,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (selected != null && selected != current) {
    await profile.setScheduledCardPeriod(selected, overdue: overdue);
  }
}
