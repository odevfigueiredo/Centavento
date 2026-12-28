// Legacy shared budgets are local records only. The previous remote
// service was disabled. Keep local detach for imported databases.
import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:drift/drift.dart' show Value;

Future<bool> shareBudget(Budget? budget, context) async => false;
Future<bool> removedSharedFromBudget(Budget sharedBudget,
    {bool removeFromServer = true}) async {
  List<Transaction> transactionsFromBudget = await database
      .getAllTransactionsBelongingToSharedBudget(sharedBudget.budgetPk);
  List<Transaction> allTransactionsToUpdate = [];
  for (Transaction transactionFromBudget in transactionsFromBudget) {
    allTransactionsToUpdate.add(transactionFromBudget.copyWith(
      sharedKey: Value(null),
      sharedDateUpdated: Value(null),
      sharedStatus: Value(null),
    ));
  }
  await database.updateBatchTransactionsOnly(allTransactionsToUpdate);
  await database.createOrUpdateBudget(
    sharedBudget.copyWith(
      sharedDateUpdated: Value(null),
      sharedKey: Value(null),
      sharedOwnerMember: Value(null),
      sharedMembers: Value(null),
      budgetTransactionFilters: Value(null),
      memberTransactionFilters: Value(null),
    ),
    updateSharedEntry: false,
  );
  return true;
}

Future<bool> leaveSharedBudget(Budget budget) =>
    removedSharedFromBudget(budget);
Future<bool> addMemberToBudget(
        String key, String member, Budget budget) async =>
    false;
Future<bool> removeMemberFromBudget(
        String key, String member, Budget budget) async =>
    false;
Future<dynamic> getMembersFromBudget(String key, Budget budget) async =>
    budget.sharedMembers ?? <String>[];
Future<bool> getCloudBudgets() async => false;
Future<bool> sendTransactionSet(Transaction transaction, Budget budget) async =>
    false;
Future<bool> sendTransactionAdd(Transaction transaction, Budget budget) async =>
    false;
Future<bool> sendTransactionDelete(
        Transaction transaction, Budget budget) async =>
    false;
Future<bool> syncPendingQueueOnServer() async => false;
Future<bool> updateTransactionOnServerAfterChangingCategoryInformation(
        TransactionCategory category) async =>
    false;
