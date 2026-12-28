import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/struct/initializeNotifications.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/selectAmount.dart';
import 'package:budget/widgets/selectedTransactionsAppBar.dart';
import 'package:budget/widgets/transactionEntry/transactionLabel.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:provider/provider.dart';

Future createNewSubscriptionTransaction(
    BuildContext context, Transaction transaction,
    {String? closelyRelatedPairedTransactionFk}) async {
  if (transaction.createdAnotherFutureTransaction != true) {
    if (transaction.type == TransactionSpecialType.subscription ||
        transaction.type == TransactionSpecialType.repetitive) {
      final due = transaction.originalDateDue ?? transaction.dateCreated;
      var anchorDay = due.day;
      final parent = transaction.transactionPk.split('::predict::').first;
      if (parent != transaction.transactionPk) {
        final root = await (database.select(database.transactions)
              ..where((row) => row.transactionPk.equals(parent)))
            .getSingleOrNull();
        if (root != null) {
          anchorDay = (root.originalDateDue ?? root.dateCreated).day;
        }
      }
      final newDate = nextRecurringDate(
        due,
        transaction.reoccurrence,
        transaction.periodLength,
        dayOfMonth: anchorDay,
      );
      if (newDate == null) return;
      final endDate = transaction.endDate;
      if (endDate != null && _dayAfter(endDate).compareTo(newDate) <= 0) {
        String transactionName = await getTransactionLabel(transaction);
        openSnackbar(
          SnackbarMessage(
            title: "end-date-reached".tr(),
            description: "for".tr().capitalizeFirst + " " + transactionName,
            icon: appStateSettings["outlinedIcons"]
                ? Icons.event_available_outlined
                : Icons.event_available_rounded,
          ),
        );
        return;
      }

      //Goal reached
      if (transaction.objectiveFk != null && transaction.endDate == null) {
        Objective objective =
            await database.getObjectiveInstance(transaction.objectiveFk!);
        double? totalSpentOfObjective = await database.getTotalTowardsObjective(
            Provider.of<AllWallets>(context, listen: false),
            transaction.objectiveFk!,
            objective.type);

        bool willBeOverObjective = (totalSpentOfObjective ?? 0) >=
            (objective.amount * (objective.income ? 1 : -1));

        if (objective.income == false)
          willBeOverObjective = !willBeOverObjective;

        if ((totalSpentOfObjective ?? 0) ==
            (objective.amount * (objective.income ? 1 : -1)))
          willBeOverObjective = true;

        if (willBeOverObjective) {
          openSnackbar(
            SnackbarMessage(
              title: "goal-reached".tr(),
              description: "for".tr().capitalizeFirst + " " + objective.name,
              icon: appStateSettings["outlinedIcons"]
                  ? Icons.event_available_outlined
                  : Icons.event_available_rounded,
            ),
          );
          return;
        }
      }

      Transaction newTransaction = transaction.copyWith(
        paid: false,
        transactionPk: updatePredictableKey(transaction.transactionPk),
        dateCreated: newDate,
        originalDateDue: const Value(null),
        skipPaid: false,
        createdAnotherFutureTransaction: const Value(false),
        pairedTransactionFk: closelyRelatedPairedTransactionFk != null
            ? Value(updatePredictableKey(closelyRelatedPairedTransactionFk))
            : Value(null),
      );
      await database.createOrUpdateTransaction(insert: false, newTransaction);
      String transactionName = await getTransactionLabel(transaction);
      openSnackbar(
        SnackbarMessage(
          title: (transaction.income ? "deposited".tr() : "paid".tr()) +
              ": " +
              transactionName,
          description: "created-new-for".tr() +
              " " +
              getWordedDateShort(newDate, lowerCaseTodayTomorrow: true),
          icon: appStateSettings["outlinedIcons"]
              ? Icons.event_repeat_outlined
              : Icons.event_repeat_rounded,
          onTap: () {
            pushRoute(
              context,
              AddTransactionPage(
                transaction: newTransaction,
                routesToPopAfterDelete: RoutesToPopAfterDelete.One,
              ),
            );
          },
        ),
      );
    }
  }
}

DateTime _dayAfter(DateTime date) => date.isUtc
    ? DateTime.utc(date.year, date.month, date.day + 1)
    : DateTime(date.year, date.month, date.day + 1);

DateTime? nextRecurringDate(
  DateTime date,
  BudgetReoccurence? recurrence,
  int? periodLength, {
  int? dayOfMonth,
}) {
  if (periodLength == null || periodLength <= 0) return null;
  final monthOffset = switch (recurrence) {
    BudgetReoccurence.monthly => periodLength,
    BudgetReoccurence.yearly => periodLength * 12,
    _ => 0,
  };
  final dayOffset = switch (recurrence) {
    BudgetReoccurence.daily => periodLength,
    BudgetReoccurence.weekly => periodLength * 7,
    _ => 0,
  };
  if (monthOffset == 0 && dayOffset == 0) return null;
  final build = date.isUtc ? DateTime.utc : DateTime.new;
  final anchor = dayOfMonth ?? date.day;
  final month = date.month + monthOffset;
  final day = monthOffset == 0
      ? date.day + dayOffset
      : anchor.clamp(1, build(date.year, month + 1, 0).day).toInt();
  final next = build(date.year, month, day, date.hour, date.minute, date.second,
      date.millisecond, date.microsecond);
  return next.isAfter(date) ? next : null;
}

int? countTransactionOccurrences({
  required TransactionSpecialType? type,
  required BudgetReoccurence? reoccurrence,
  required int? periodLength,
  required DateTime dateCreated,
  required DateTime? endDate,
}) {
  if (type != TransactionSpecialType.subscription &&
      type != TransactionSpecialType.repetitive) {
    return null;
  }
  if (endDate == null || reoccurrence == null || periodLength == null) {
    return null;
  }
  DateTime? current = dateCreated;
  final exclusiveEnd = _dayAfter(endDate);
  var count = 0;
  while (current != null && current.isBefore(exclusiveEnd) && count <= 999) {
    count++;
    current = nextRecurringDate(current, reoccurrence, periodLength,
        dayOfMonth: dateCreated.day);
  }
  return current == null || count > 999 ? null : count;
}

// We create a predictable key when a new repeat transaction is made
// So that when we sync, if the sync client syncs later but it was already automatically marked as paid
// It won't create a new entry (with a random key), it will just replace the entry that we predictably created
// with this key algorithm
// t.l.d.r: it prevents transactions from being duplicated with syncing and auto payments
String updatePredictableKey(String originalKey) {
  if (originalKey.contains("::predict::")) {
    try {
      List<String> parts = originalKey.split("::predict::");
      int currentNumber = int.parse(parts[1]);
      int newNumber = currentNumber + 1;

      return "${parts[0]}::predict::$newNumber";
    } catch (e) {
      print("Error creating predictable key! " + e.toString());
      return uuid.v4();
    }
  } else {
    return "$originalKey::predict::1";
  }
}

Future<bool?> openPayPopup(
  BuildContext context,
  Transaction transaction, {
  Future<bool> Function()? runBefore,
}) async {
  String transactionName = await getTransactionLabel(transaction);
  int? numberRepeats = transaction.createdAnotherFutureTransaction == true
      ? null
      : countTransactionOccurrences(
          type: transaction.type,
          reoccurrence: transaction.reoccurrence,
          periodLength: transaction.periodLength,
          dateCreated: transaction.dateCreated,
          endDate: transaction.endDate,
        );
  String repeatsLeftLabel = numberRepeats == null
      ? ""
      : "\n× " +
          numberRepeats.toString() +
          " " +
          "remain".tr() +
          " " +
          "until".tr() +
          " " +
          getWordedDateShort(transaction.endDate ?? DateTime.now(),
              includeYear: transaction.endDate?.year != DateTime.now().year);
  return await openPopup<bool>(
    context,
    icon: appStateSettings["outlinedIcons"]
        ? Icons.check_circle_outlined
        : Icons.check_circle_rounded,
    title: (transaction.income ? "deposit".tr() : "pay".tr()) + "?",
    subtitle: transactionName,
    description: (transaction.income
            ? "deposit-description".tr()
            : "pay-description".tr()) +
        repeatsLeftLabel,
    onCancelLabel: "cancel".tr(),
    onCancel: () {
      popRoute(context, false);
    },
    onExtraLabel: "skip".tr(),
    onExtra: () async {
      if (runBefore != null && !await runBefore()) return;
      await markAsSkipped(transaction: transaction);
      if (context.mounted) popRoute(context, true);
    },
    onSubmitLabel: transaction.income ? "deposit".tr() : "pay".tr(),
    onSubmit: () async {
      if (runBefore != null && !await runBefore()) return;
      await markAsPaid(transaction: transaction);
      if (context.mounted) popRoute(context, true);
    },
  );
}

Future markAsPaid({
  required Transaction transaction,
  // Avoid infinite recursion
  bool updatingCloselyRelated = false,
}) async {
  String? closelyRelatedPairedTransactionFk;
  if (updatingCloselyRelated == false && transaction.categoryFk == "0") {
    Transaction? closelyRelatedTransferCorrectionTransaction = await database
        .getCloselyRelatedBalanceCorrectionTransaction(transaction);
    if (closelyRelatedTransferCorrectionTransaction != null) {
      await markAsPaid(
        transaction: closelyRelatedTransferCorrectionTransaction,
        updatingCloselyRelated: true,
      );
      closelyRelatedPairedTransactionFk =
          closelyRelatedTransferCorrectionTransaction.transactionPk;
    }
  }
  Transaction transactionNew = transaction.copyWith(
    paid: true,
    dateCreated:
        appStateSettings["markAsPaidOnOriginalDay"] ? null : DateTime.now(),
    createdAnotherFutureTransaction: Value(true),
    originalDateDue:
        Value(transaction.originalDateDue ?? transaction.dateCreated),
  );
  await database.createOrUpdateTransaction(transactionNew);
  await createNewSubscriptionTransaction(
    navigatorKey.currentContext!,
    transaction,
    closelyRelatedPairedTransactionFk: closelyRelatedPairedTransactionFk,
  );
  await setUpcomingNotifications(navigatorKey.currentContext!);
}

Future markAsSkipped({
  required Transaction transaction,
  // Avoid infinite recursion
  bool updatingCloselyRelated = false,
}) async {
  String? closelyRelatedPairedTransactionFk;
  if (updatingCloselyRelated == false && transaction.categoryFk == "0") {
    Transaction? closelyRelatedTransferCorrectionTransaction = await database
        .getCloselyRelatedBalanceCorrectionTransaction(transaction);
    if (closelyRelatedTransferCorrectionTransaction != null) {
      await markAsSkipped(
        transaction: closelyRelatedTransferCorrectionTransaction,
        updatingCloselyRelated: true,
      );
      closelyRelatedPairedTransactionFk =
          closelyRelatedTransferCorrectionTransaction.transactionPk;
    }
  }
  Transaction transactionNew = transaction.copyWith(
    skipPaid: true,
    dateCreated: DateTime.now(),
    originalDateDue:
        Value(transaction.originalDateDue ?? transaction.dateCreated),
    createdAnotherFutureTransaction: Value(true),
  );
  await database.createOrUpdateTransaction(transactionNew);
  await createNewSubscriptionTransaction(
    navigatorKey.currentContext!,
    transaction,
    closelyRelatedPairedTransactionFk: closelyRelatedPairedTransactionFk,
  );
  await setUpcomingNotifications(navigatorKey.currentContext!);
}

Future<bool?> openPayDebtCreditPopup(
  BuildContext context,
  Transaction transaction, {
  Future<bool> Function()? runBefore,
}) async {
  String transactionName = await getTransactionLabel(transaction);
  return await openPopup<bool>(
    context,
    icon: appStateSettings["outlinedIcons"]
        ? Icons.check_circle_outlined
        : Icons.check_circle_rounded,
    title: (transaction.type == TransactionSpecialType.credit
            ? "collect".tr()
            : transaction.type == TransactionSpecialType.debt
                ? "settled".tr()
                : "") +
        "?",
    subtitle: transactionName,
    description: transaction.type == TransactionSpecialType.credit
        ? "collect-description".tr()
        : transaction.type == TransactionSpecialType.debt
            ? "settle-description".tr()
            : "",
    onCancelLabel: "cancel".tr(),
    onCancel: () {
      popRoute(context, false);
    },
    onSubmitLabel: transaction.type == TransactionSpecialType.credit
        ? "collect-all".tr()
        : transaction.type == TransactionSpecialType.debt
            ? "settle-all".tr()
            : "",
    onSubmit: () async {
      if (runBefore != null && !await runBefore()) return;
      Transaction transactionNew = transaction.copyWith(
        //we don't want it to count towards the total - net is zero now
        paid: false,
      );
      await database.createOrUpdateTransaction(transactionNew);
      if (context.mounted) popRoute(context, true);

      // Make a separate transaction for one time loan collections... something like below?
      // Transaction transactionNew = transaction.copyWith(
      //   //we don't want it to count towards the total - net is zero now
      //   dateCreated: DateTime.now(),
      //   income: !transaction.income,
      //   pairedTransactionFk: Value(transaction.transactionPk),
      // );
      // popRoute(context, true);
      // await database.createOrUpdateTransaction(transactionNew, insert: true);
    },
    onExtraLabel2: transaction.type == TransactionSpecialType.credit
        ? "partially-collect".tr()
        : transaction.type == TransactionSpecialType.debt
            ? "partially-settle".tr()
            : "",
    onExtra2: () async {
      double selectedAmount = transaction.amount.abs();
      String selectedWalletFk = transaction.walletFk;

      dynamic result = await openBottomSheet(
        context,
        fullSnap: true,
        PopupFramework(
          title: transaction.type == TransactionSpecialType.credit
              ? "amount-collected".tr()
              : transaction.type == TransactionSpecialType.debt
                  ? "amount-settled".tr()
                  : "",
          hasPadding: false,
          underTitleSpace: false,
          child: SelectAmount(
            amountPassed: selectedAmount.toString(),
            padding: EdgeInsetsDirectional.symmetric(horizontal: 18),
            onlyShowCurrencyIcon: true,
            selectedWalletPk: selectedWalletFk,
            walletPkForCurrency: selectedWalletFk,
            setSelectedWalletPk: (walletFk) {
              selectedWalletFk = walletFk;
            },
            allowZero: true,
            allDecimals: true,
            convertToMoney: true,
            setSelectedAmount: (amount, __) {
              selectedAmount = amount;
            },
            next: () {
              popRoute(context, true);
            },
            nextLabel: "set-amount".tr(),
            currencyKey: null,
            enableWalletPicker: true,
          ),
        ),
      );
      if (selectedAmount == 0 || result != true) return;

      popRoute(context, true);

      TransactionCategory category =
          await database.getCategory(transaction.categoryFk).$2;
      String transactionLabel = getTransactionLabelSync(transaction, category);
      int numberOfObjectives = (await database.getTotalCountOfObjectives(
              objectiveType: ObjectiveType.loan))[0] ??
          0;
      // Invert the amount, because the objective is of opposite polarity of the current transaction
      // Borrowed is considered positive
      // Lent is considered negative
      int? rowId = await database.createOrUpdateObjective(
        Objective(
          amount: 0,
          income: !transaction.income,
          objectivePk: "-1",
          name: transactionLabel,
          order: numberOfObjectives,
          dateCreated: transaction.dateCreated,
          pinned: false,
          walletFk: transaction.walletFk,
          iconName: category.iconName,
          emojiIconName: category.emojiIconName,
          colour: category.colour,
          type: ObjectiveType.loan,
          archived: false,
        ),
        insert: true,
      );
      final Objective objectiveJustAdded =
          await database.getObjectiveFromRowId(rowId);
      // Set up the initial amount
      await database.createOrUpdateTransaction(
        transaction.copyWith(
          type: Value(null),
          objectiveLoanFk: Value(objectiveJustAdded.objectivePk),
          amount: transaction.amount,
          name: "initial-record".tr(),
        ),
      );
      // Add the first payment/record
      // Inverse polarity!
      await database.createOrUpdateTransaction(
        transaction.copyWith(
          type: Value(null),
          objectiveLoanFk: Value(objectiveJustAdded.objectivePk),
          income: !transaction.income,
          amount: selectedAmount * (!transaction.income ? 1 : -1),
          dateCreated: DateTime.now(),
          walletFk: selectedWalletFk,
        ),
        insert: true,
      );
    },
  );
}

Future<bool?> openRemoveSkipPopup(
  BuildContext context,
  Transaction transaction, {
  Future<bool> Function()? runBefore,
}) async {
  String transactionName = await getTransactionLabel(transaction);
  return await openPopup<bool>(
    context,
    icon: appStateSettings["outlinedIcons"]
        ? Icons.unpublished_outlined
        : Icons.unpublished_rounded,
    title: "remove-skip".tr() + "?",
    subtitle: transactionName,
    description: "remove-skip-description".tr(),
    onCancelLabel: "cancel".tr(),
    onCancel: () {
      popRoute(context, false);
    },
    onSubmitLabel: "remove".tr(),
    onSubmit: () async {
      if (runBefore != null && !await runBefore()) return;

      final transactionNew = transaction.copyWith(
        skipPaid: false,
        dateCreated: transaction.originalDateDue ?? transaction.dateCreated,
      );
      await database.createOrUpdateTransaction(transactionNew);
      if (context.mounted) popRoute(context, true);
      await setUpcomingNotifications(navigatorKey.currentContext!);
    },
  );
}

/// Restore the due date without deleting the ledger row or any receipts.
Future<void> reopenPaidTransaction(Transaction transaction) async {
  final due = transaction.originalDateDue ?? transaction.dateCreated;
  final updated = await (database.update(database.transactions)
        ..where((row) => row.transactionPk.equals(transaction.transactionPk)))
      .write(TransactionsCompanion(
    paid: const Value(false),
    skipPaid: const Value(false),
    dateCreated: Value(due),
    originalDateDue: Value(due),
    dateTimeModified: Value(DateTime.now()),
    // The automatic payment pass must respect an explicit manual reopening.
    createdAnotherFutureTransaction:
        transaction.type == TransactionSpecialType.upcoming
            ? const Value(true)
            : const Value.absent(),
  ));
  if (updated != 1) throw StateError('Could not restore pending entry');
}

Future<bool?> openUnpayPopup(
  BuildContext context,
  Transaction transaction, {
  Future<bool> Function()? runBefore,
}) async {
  String transactionName = await getTransactionLabel(transaction);
  final upcoming = transaction.type == TransactionSpecialType.upcoming;
  final due = transaction.originalDateDue ?? transaction.dateCreated;
  final action = Localizations.localeOf(context).languageCode == 'pt'
      ? 'Marcar como não pago'
      : 'remove-payment'.tr();
  return await openPopup<bool>(context,
      icon: appStateSettings["outlinedIcons"]
          ? Icons.unpublished_outlined
          : Icons.unpublished_rounded,
      title: (upcoming ? action : "remove-payment".tr()) + "?",
      subtitle: transactionName,
      description: [
        "remove-payment-description".tr(),
        if (upcoming) MaterialLocalizations.of(context).formatFullDate(due),
      ].join('\n'),
      onCancelLabel: "cancel".tr(),
      onCancel: () {
        popRoute(context, false);
      },
      onSubmitLabel: upcoming ? "remove-payment".tr() : "remove".tr(),
      onSubmit: () async {
        if (runBefore != null && !await runBefore()) return;
        await reopenPaidTransaction(transaction);
        if (context.mounted) popRoute(context, true);
        final navigationContext = navigatorKey.currentContext;
        if (navigationContext != null) {
          await setUpcomingNotifications(navigationContext);
        }
      });
}

Future<bool?> openUnpayDebtCreditPopup(
  BuildContext context,
  Transaction transaction, {
  Future<bool> Function()? runBefore,
}) async {
  String transactionName = await getTransactionLabel(transaction);
  return await openPopup<bool>(
    context,
    icon: appStateSettings["outlinedIcons"]
        ? Icons.unpublished_outlined
        : Icons.unpublished_rounded,
    title: "remove-payment".tr() + "?",
    subtitle: transactionName,
    description: "remove-payment-description".tr(),
    onCancelLabel: "cancel".tr(),
    onCancel: () {
      popRoute(context, false);
    },
    onSubmitLabel: "remove".tr(),
    onSubmit: () async {
      if (runBefore != null && !await runBefore()) return;
      Transaction transactionNew = transaction.copyWith(
        //we want it to count towards the total now - net is not zero
        paid: true,
      );
      await database.createOrUpdateTransaction(transactionNew,
          updateSharedEntry: false);
      if (context.mounted) popRoute(context, true);
    },
  );
}

Future<bool> markSubscriptionsAsPaid(BuildContext context,
    {int? iteration}) async {
  if (appStateSettings["automaticallyPaySubscriptions"] ||
      appStateSettings["automaticallyPayRepetitive"]) {
    // Loop through, because a new one that was created automatically may be past due
    if (iteration != null && iteration > 50) {
      return true;
    }
    List<Transaction> subscriptions = [
      if (appStateSettings["automaticallyPaySubscriptions"])
        ...(await database.getAllSubscriptions().$2),
      if (appStateSettings["automaticallyPayRepetitive"])
        ...(await database.getAllOverdueRepetitiveTransactions().$2)
    ];

    // Handle creation of paired transfer entries
    Map<String, String> relatedMatchingPairs =
        findMatchingPairsPks(subscriptions);

    bool hasUpdatedASubscription = false;
    for (Transaction transaction in subscriptions) {
      // Only mark it as paid if it was not marked as unpaid at any point (createdAnotherFutureTransaction == false)
      // Add one minute so that if a notification is tapped right away, it will automatically be marked as paid since it will be overdue
      if (transaction.createdAnotherFutureTransaction != true &&
          transaction.dateCreated
              .isBefore(DateTime.now().add(Duration(minutes: 1)))) {
        hasUpdatedASubscription = true;
        Transaction transactionNew = transaction.copyWith(
          paid: true,
          dateCreated: transaction.dateCreated,
          createdAnotherFutureTransaction: Value(true),
        );
        await database.createOrUpdateTransaction(transactionNew);
        if (transaction.categoryFk == "0" &&
            transaction.pairedTransactionFk != null &&
            relatedMatchingPairs[transaction.pairedTransactionFk] != null) {
          // print("PAIR:" +
          //     relatedMatchingPairs[transaction.transactionPk].toString());
          await createNewSubscriptionTransaction(context, transaction,
              closelyRelatedPairedTransactionFk:
                  relatedMatchingPairs[transaction.transactionPk]);
        } else {
          await createNewSubscriptionTransaction(context, transaction);
        }
      }
    }
    if (hasUpdatedASubscription) {
      await markSubscriptionsAsPaid(context, iteration: (iteration ?? 0) + 1);
    }
    print("Automatically paid subscriptions with iteration: " +
        iteration.toString());
  }
  return true;
}

Future<bool> markUpcomingAsPaid() async {
  if (appStateSettings["automaticallyPayUpcoming"]) {
    List<Transaction> upcoming =
        await database.getAllOverdueUpcomingTransactions().$2;
    for (Transaction transaction in upcoming) {
      // Only mark it as paid if it was not marked as unpaid at any point (createdAnotherFutureTransaction == false)
      // Add one minute so that if a notification is tapped right away, it will automatically be marked as paid since it will be overdue
      if (transaction.createdAnotherFutureTransaction != true &&
          transaction.dateCreated
              .isBefore(DateTime.now().add(Duration(minutes: 1)))) {
        Transaction transactionNew = transaction.copyWith(
          paid: true,
          dateCreated: transaction.dateCreated,
        );
        await database.createOrUpdateTransaction(transactionNew);
      }
    }
    print("Automatically paid upcoming transactions");
  }
  return true;
}
