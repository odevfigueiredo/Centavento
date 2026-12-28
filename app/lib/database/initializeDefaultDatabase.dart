import 'package:budget/lume/play_access.dart';
import 'package:budget/lume/play_categories.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/settings.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultCategories.dart';

//Initialize default values in database
Future<bool> initializeDefaultDatabase({String? currency}) async {
  //Initialize default categories, but not after a backup load
  if (isDatabaseImportedOnThisSession != true &&
      (await database.getAllCategories()).length <= 0) {
    await createDefaultCategories();
  }

  if ((await database.getAllWallets()).length <= 0) {
    await database.createOrUpdateWallet(
      defaultWallet(currency: currency),
      customDateTimeModified: DateTime(0),
    );
  }
  return true;
}

Future<bool> createDefaultCategories() async {
  print("Creating default categories");
  final categories = isPlayEdition
      ? starterCategories(portuguese: appStateSettings['locale'] != 'en')
      : defaultCategories();
  if (isPlayEdition) {
    // Insert the whole initial hierarchy atomically. Interruption cannot
    // leave a partially seeded list that looks like an existing database.
    await database.transaction(() async {
      for (final item in categories) {
        if (await database.getCategoryInstanceOrNull(item.categoryPk) == null) {
          await database.createOrUpdateCategory(item,
              customDateTimeModified: DateTime(0));
        }
      }
    });
    return true;
  }
  for (TransactionCategory category in categories) {
    try {
      await database.getCategory(category.categoryPk).$2;
    } catch (e) {
      print(
          e.toString() + " default category does not already exist, creating");
      await database.createOrUpdateCategory(category,
          customDateTimeModified: DateTime(0));
    }
  }
  return true;
}

TransactionWallet defaultWallet({String? currency}) {
  return TransactionWallet(
    walletPk: "0",
    name: "default-account-name".tr(),
    dateCreated: DateTime.now(),
    order: 0,
    currency:
        currency ?? (isPlayEdition ? 'brl' : getDevicesDefaultCurrencyCode()),
    dateTimeModified: null,
    decimals: 2,
    homePageWidgetDisplay: defaultWalletHomePageWidgetDisplay,
  );
}
