import 'package:budget/database/tables.dart';
import 'package:drift/drift.dart';

/// Same signed, settled cash flow for the dashboard and the Android widgets.
/// The end is exclusive so midnight belongs to exactly one local period.
Stream<({double income, double expense})> watchAccountFlow(
    FinanceDatabase db, String walletPk, DateTime start, DateTime end) {
  final table = db.transactions;
  final income = table.amount.sum(filter: table.income.equals(true));
  final expense = table.amount.sum(filter: table.income.equals(false));
  final query = db.selectOnly(table)
    ..addColumns([income, expense])
    ..where(table.walletFk.equals(walletPk) &
        table.dateCreated.isBiggerOrEqualValue(start) &
        table.dateCreated.isSmallerThanValue(end) &
        table.paid.equals(true) &
        table.skipPaid.equals(false) &
        table.categoryFk.equals('0').not() &
        table.pairedTransactionFk.isNull() &
        table.objectiveLoanFk.isNull() &
        (table.type.isNull() |
            table.type.isNotInValues(
                [TransactionSpecialType.credit, TransactionSpecialType.debt])));
  return query
      .map((row) => (
            income: row.read(income) ?? 0.0,
            expense: row.read(expense) ?? 0.0,
          ))
      .watchSingle();
}
