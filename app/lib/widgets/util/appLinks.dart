import 'dart:async';
import 'dart:convert';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/destinationDirectory.dart' show navigationCopy;
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/transactionEntry/transactionEntry.dart';
import 'package:budget/widgets/transactionEntry/transactionLabel.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException;
import 'package:budget/struct/commonDateFormats.dart';
import 'package:budget/widgets/tableEntry.dart';
import 'package:provider/provider.dart';

bool _reviewingAppLink = false;

class InitializeAppLinks extends StatelessWidget {
  const InitializeAppLinks({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return AppLinksWeb(child: child);
    } else {
      return AppLinksNative(child: child);
    }
  }
}

class AppLinksWeb extends StatefulWidget {
  const AppLinksWeb({required this.child, super.key});
  final Widget child;

  @override
  State<AppLinksWeb> createState() => _AppLinksWebState();
}

class _AppLinksWebState extends State<AppLinksWeb> {
  @override
  void initState() {
    super.initState();
    // This delay is required by the web app
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted)
        unawaited(executeAppLink(navigatorKey.currentContext, Uri.base));
    });
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

class AppLinksNative extends StatefulWidget {
  const AppLinksNative({required this.child, super.key});
  final Widget child;

  @override
  State<AppLinksNative> createState() => _AppLinksNativeState();
}

class _AppLinksNativeState extends State<AppLinksNative> {
  AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSubscription;

  @override
  void initState() {
    super.initState();
    initAppLinks();
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

  Future<void> initAppLinks() async {
    Uri? initial;
    try {
      initial = await _appLinks.getInitialLink();
    } on MissingPluginException {
      return;
    } on PlatformException {
      // Some desktop environments don't support an initial launch URI.
    }
    if (!mounted) return;
    if (initial != null) {
      final uri = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted)
          unawaited(executeAppLink(navigatorKey.currentContext, uri));
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }

    _linkSubscription = _appLinks.uriLinkStream.listen(
      (uri) {
        if (mounted)
          unawaited(executeAppLink(navigatorKey.currentContext, uri));
      },
      onError: (Object _) {
        // App links are optional. Errors from the platform do not block launch.
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

// Retained for internal callers. External app links always open a draft.
Future<Transaction?> processAddTransactionFromParams(
    BuildContext context, Map<String, String?> params) async {
  MainAndSubcategory mainAndSubCategory =
      await getMainAndSubcategoryFromParams(params);
  TransactionWallet? wallet = await getWalletFromParams(params);
  String walletPk = wallet?.walletPk ?? appStateSettings["selectedWalletPk"];
  DateTime? dateCreated = await getDateTimeFromParams(params, context);
  double amount = getAmountFromParams(params);
  String title = params["title"] ?? params["name"] ?? "";
  String note = params["note"] ?? params["notes"] ?? "";

  if (mainAndSubCategory.main == null) {
    Future.delayed(Duration(milliseconds: 100), () {
      bottomSheetControllerGlobal.snapToExtent(0);
    });
    mainAndSubCategory = await selectCategorySequence(
      context,
      selectedCategory: null,
      setSelectedCategory: (_) {},
      selectedSubCategory: null,
      setSelectedSubCategory: (_) {},
      selectedIncomeInitial: null,
      allowReorder: false,
      extraWidgetBefore: Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 18),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Expanded(
              child: TableEntry(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 18),
                firstEntry: [
                  convertToMoney(
                      Provider.of<AllWallets>(context, listen: false), amount,
                      currencyKey:
                          Provider.of<AllWallets>(context, listen: false)
                              .indexedByPk[walletPk]
                              ?.currency),
                  if (dateCreated != null) getWordedDate(dateCreated),
                  if (title != "") title,
                  if (note != "") note,
                  if (wallet != null) wallet.name,
                ],
                headers: [
                  "amount".tr(),
                  if (dateCreated != null) "date".tr(),
                  if (title != "") "title".tr(),
                  if (note != "") "note".tr(),
                  if (wallet != null) "account".tr(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  if (mainAndSubCategory.main?.categoryPk == null) {
    openSnackbar(SnackbarMessage(
      title: "category-not-selected".tr(),
      description: "all-transactions-require-a-category".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.warning_amber_outlined
          : Icons.warning_amber_rounded,
    ));
    return null;
  }

  final int? rowId = await database.createOrUpdateTransaction(
    Transaction(
      transactionPk: "-1",
      name: title,
      amount: amount,
      note: note,
      categoryFk: mainAndSubCategory.main?.categoryPk ?? "",
      subCategoryFk: mainAndSubCategory.sub?.categoryPk,
      walletFk: walletPk,
      dateCreated: dateCreated ?? DateTime.now(),
      income: amount > 0,
      paid: true,
      skipPaid: false,
      methodAdded: MethodAdded.appLink,
    ),
    insert: true,
  );
  if (title != "" && mainAndSubCategory.main != null) {
    await addAssociatedTitles(title, mainAndSubCategory.main!);
  }

  if (rowId != null) {
    final Transaction transactionJustAdded =
        await database.getTransactionFromRowId(rowId);
    flashTransaction(transactionJustAdded.transactionPk);
    openSnackbar(SnackbarMessage(
      title: "added-transaction".tr(),
      description: await getTransactionLabel(transactionJustAdded),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.post_add_outlined
          : Icons.post_add_rounded,
    ));
    return transactionJustAdded;
  }
  return null;
}

Future<void> _openTransactionDraft(
    BuildContext context, Map<String, String> params) async {
  final categories = await getMainAndSubcategoryFromParams(params);
  final wallet = await getWalletFromParams(params);
  if (!context.mounted) return;
  final date = getDateTimeFromParams(params, context);
  final amount =
      params.containsKey('amount') ? getAmountFromParams(params) : null;
  await pushRoute(
    context,
    AddTransactionPage(
      routesToPopAfterDelete: RoutesToPopAfterDelete.None,
      selectedAmount: amount,
      useCategorySelectedIncome: amount == null,
      selectedCategory: categories.main,
      selectedSubCategory: categories.sub,
      selectedWallet: wallet,
      selectedDate: date,
      selectedTitle: params['title'] ?? params['name'],
      selectedNotes: params['note'] ?? params['notes'],
      startInitialAddTransactionSequence: false,
    ),
  );
}

Future<void> executeAppLink(BuildContext? context, Uri uri,
    {Function(dynamic)? onDebug}) async {
  if (context == null ||
      !context.mounted ||
      appStateSettings['hasOnboarded'] != true ||
      lockAppWaitForRestart ||
      _reviewingAppLink ||
      isDatabaseCorrupted) {
    return;
  }

  _reviewingAppLink = true;
  try {
    final entries = readTransactionAppLink(uri, fromWeb: kIsWeb);
    if (entries == null) return;
    if (entries.length == 1) {
      await _openTransactionDraft(context, entries.single);
    } else {
      await pushRoute(context, _AppLinkReviewPage(entries: entries));
    }
    onDebug?.call(entries.length);
  } on FormatException {
    if (context.mounted) _showAppLinkError(context);
  } finally {
    _reviewingAppLink = false;
  }
}

void _showAppLinkError(BuildContext context) {
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(navigationCopy(
        context,
        'Confira os dados do atalho e tente novamente.',
        'Check the shortcut details and try again.',
      )),
    ),
  );
}

class _AppLinkReviewPage extends StatelessWidget {
  const _AppLinkReviewPage({required this.entries});

  final List<Map<String, String>> entries;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
            navigationCopy(context, 'Revisar lançamentos', 'Review entries')),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final entry = entries[index];
                final title = (entry['title'] ?? entry['name'] ?? '').trim();
                return ListTile(
                  title: Text(title.isNotEmpty
                      ? title
                      : navigationCopy(
                          context, 'Lançamento sem título', 'Untitled entry')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    try {
                      await _openTransactionDraft(context, entry);
                    } on FormatException {
                      if (context.mounted) _showAppLinkError(context);
                    }
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Null indicates a link for another feature or origin.
List<Map<String, String>>? readTransactionAppLink(Uri uri,
    {bool fromWeb = false}) {
  final native = uri.scheme == 'lume' && uri.host == 'app' && !uri.hasPort;
  final web = fromWeb &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.origin == Uri.base.origin;
  if ((!native && !web) ||
      uri.userInfo.isNotEmpty ||
      uri.pathSegments.length != 1 ||
      !const {'addTransaction', 'addTransactionRoute'}
          .contains(uri.pathSegments.single)) {
    return null;
  }

  final query = uri.queryParameters;
  final json = query['JSON'];
  if (json == null) return [_validateAppLinkEntry(query)];

  final parsed = jsonDecode(json);
  final entries =
      parsed is Map<String, dynamic> ? parsed['transactions'] : null;
  if (entries is! List || entries.isEmpty) {
    throw const FormatException('Missing transaction entries');
  }
  return [
    for (final entry in entries)
      if (entry is Map<String, dynamic>)
        _validateAppLinkEntry({
          for (final field in entry.entries)
            if (field.value is String || field.value is num)
              field.key: field.value.toString(),
        })
      else
        throw const FormatException('Invalid transaction entry'),
  ];
}

Map<String, String> _validateAppLinkEntry(Map<String, String> entry) {
  final amount = entry['amount'];
  if (amount != null && double.tryParse(amount)?.isFinite != true) {
    throw const FormatException('Invalid amount');
  }
  return entry;
}

double getAmountFromParams(Map<String, String?> params) {
  final amount = double.tryParse(params['amount'] ?? '');
  return amount != null && amount.isFinite ? amount : 0;
}

DateTime? getDateTimeFromParams(
    Map<String, String?> params, BuildContext context) {
  DateTime? dateCreated;
  String? dateToParse = params["date"] ?? params["dateCreated"];
  if (dateToParse != null) {
    try {
      dateCreated = DateTime.parse(dateToParse);
      dateCreated = DateTime(
        dateCreated.year,
        dateCreated.month,
        dateCreated.day,
        dateCreated.hour,
        dateCreated.minute,
        dateCreated.second,
      );
    } catch (e) {
      final locale = context.locale.toString();
      for (final pattern in getCommonDateFormats()) {
        try {
          final parsed = DateFormat(pattern, locale).parse(dateToParse.trim());
          if (parsed.year >= 1500) return parsed;
        } on FormatException {
          // External links can contain dates from several supported locales.
          continue;
        }
      }
    }
  }

  return dateCreated;
}

Future<MainAndSubcategory> getMainAndSubcategoryFromParams(
    Map<String, String?> params) async {
  MainAndSubcategory mainAndSubcategory = MainAndSubcategory();

  // Handle case where a category AND subcategory is passed in
  // Check for a main category, then find a subcategory in that main category
  // else use default subcategory takes precedence behavior
  if ((params.containsKey("category") || params.containsKey("categoryPk")) &&
      (params.containsKey("subcategory") ||
          params.containsKey("subcategoryPk"))) {
    if (params.containsKey("categoryPk")) {
      mainAndSubcategory.main = await database
          .getCategoryInstanceOrNull(params["categoryPk"].toString());
    }
    if (mainAndSubcategory.main == null && params.containsKey("category")) {
      mainAndSubcategory.main = await database.getRelatingCategory(
        params["category"] ?? "",
        onlySubCategories: false,
      );
    }
    if (mainAndSubcategory.main != null) {
      if (params.containsKey("subcategoryPk")) {
        mainAndSubcategory.sub = await database
            .getCategoryInstanceOrNull(params["subcategoryPk"].toString());
        // Try again if the subcategories main category is not the same
        if (mainAndSubcategory.sub?.mainCategoryPk !=
            mainAndSubcategory.main?.categoryPk) {
          mainAndSubcategory.sub = null;
        }
      }
      if (mainAndSubcategory.sub == null && params.containsKey("subcategory")) {
        mainAndSubcategory.sub = await database.getRelatingCategory(
          params["subcategory"] ?? "",
          onlySubCategories: true,
          mainCategoryPkMustBe: mainAndSubcategory.main?.categoryPk,
        );
      }
      // Return only if we found a subcategory (since this only runs with subcategory param)
      if (mainAndSubcategory.sub != null) {
        return mainAndSubcategory;
      }
    }
  }

  // Subcategory takes precedence
  if (params.containsKey("subcategoryPk")) {
    mainAndSubcategory.sub = await database
        .getCategoryInstanceOrNull(params["subcategoryPk"].toString());
  }
  if (mainAndSubcategory.sub == null && params.containsKey("subcategory")) {
    mainAndSubcategory.sub = await database.getRelatingCategory(
      params["subcategory"] ?? "",
      onlySubCategories: true,
    );
  }
  if (mainAndSubcategory.sub?.mainCategoryPk != null) {
    mainAndSubcategory.main = await database
        .getCategoryInstanceOrNull(mainAndSubcategory.sub!.mainCategoryPk!);
    if (mainAndSubcategory.main != null) return mainAndSubcategory;
  }
  mainAndSubcategory.sub = null;

  if (params.containsKey("categoryPk")) {
    mainAndSubcategory.main = await database
        .getCategoryInstanceOrNull(params["categoryPk"].toString());
  }
  if (mainAndSubcategory.main == null && params.containsKey("category")) {
    mainAndSubcategory.main = await database.getRelatingCategory(
      params["category"] ?? "",
      onlySubCategories: false,
    );
  }
  if (mainAndSubcategory.main == null && params["title"] != null) {
    TransactionAssociatedTitleWithCategory? foundTitle = (await database
            .getSimilarAssociatedTitles(title: params["title"] ?? "", limit: 1))
        .firstOrNull;
    mainAndSubcategory.main = foundTitle?.category;
  }
  return mainAndSubcategory;
}

Future<TransactionWallet?> getWalletFromParams(
    Map<String, String?> params) async {
  TransactionWallet? result;
  if (params.containsKey("walletPk")) {
    result =
        await database.getWalletInstanceOrNull(params["walletPk"].toString());
  }
  if (result == null && params.containsKey("account")) {
    return await database.getRelatingWallet(params["account"] ?? "");
  }
  if (result == null && params.containsKey("wallet")) {
    return await database.getRelatingWallet(params["wallet"] ?? "");
  }
  return result;
}
