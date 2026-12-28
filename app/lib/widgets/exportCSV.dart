import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/lume/ledger_csv.dart' show ledgerCsvHeaders;
import 'package:budget/pages/addBudgetPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/outlinedButtonStacked.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/statusBox.dart';
import 'package:budget/widgets/util/saveFile.dart';
import 'package:budget/widgets/util/showDatePicker.dart';
import 'package:drift/drift.dart' hide Column, Table;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:csv/csv.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:provider/provider.dart';

Future saveCSV(
    {required BuildContext boxContext,
    required String csv,
    required String fileName}) async {
  return await saveFile(
    boxContext: boxContext,
    dataStore: null,
    dataString: csv,
    fileName: fileName,
    successMessage: "csv-saved-success".tr(),
    errorMessage: "error-exporting".tr(),
  );
}

Future<String?> loadTransactionsCsv(
  FinanceDatabase db, {
  DateTimeRange? dateTimeRange,
  List<String>? selectedWalletPks,
  bool includePending = false,
}) async {
  final transactions =
      await db.getAllTransactionsWithCategoryWalletBudgetObjectiveSubCategory(
    (row) =>
        db.onlyShowBasedOnWalletFks(row, selectedWalletPks) &
        (includePending ? const Constant(true) : row.paid.equals(true)) &
        db.onlyShowBasedOnTimeRange(
          row,
          dateTimeRange?.start,
          dateTimeRange?.end,
          null,
        ),
  );
  if (transactions.isEmpty) return null;
  return const ListToCsvConverter().convert([
    [
      ...ledgerCsvHeaders,
      'paid',
      'due date',
      'subcategory color',
      'subcategory icon',
      'subcategory emoji',
    ],
    for (final item in transactions)
      [
        item.wallet?.name ?? '',
        item.transaction.amount.toString(),
        (item.wallet?.currency ?? '').toUpperCase(),
        item.transaction.name,
        item.transaction.note,
        item.transaction.dateCreated.toLocal().toString(),
        item.transaction.income.toString(),
        item.transaction.type.toString(),
        item.category.name,
        item.subCategory?.name ?? '',
        item.category.colour ?? '',
        item.category.iconName ?? '',
        item.category.emojiIconName ?? '',
        item.budget?.name ?? '',
        item.objective?.name ?? '',
        item.transaction.paid.toString(),
        item.transaction.originalDateDue?.toLocal().toString() ?? '',
        item.subCategory?.colour ?? '',
        item.subCategory?.iconName ?? '',
        item.subCategory?.emojiIconName ?? '',
      ],
  ]);
}

String cleanFileNameString(String inputString) {
  final invalidChars = [
    ' ',
    '\\',
    '/',
    '?',
    '%',
    '*',
    ':',
    '|',
    '"',
    '<',
    '>',
    '.'
  ];

  for (var char in invalidChars) {
    inputString = inputString.replaceAll(char, '-');
  }

  // Trim any leading or trailing hyphens
  inputString = inputString.trim().replaceAll(RegExp('^-+|-+\$'), '');

  return inputString;
}

class ExportCSV extends StatelessWidget {
  const ExportCSV({super.key});

  Future<void> exportCSV({
    required BuildContext boxContext,
    required DateTimeRange? dateTimeRange,
    required List<String>? selectedWalletPks,
    bool includePending = false,
  }) async {
    await openLoadingPopupTryCatch(() async {
      final csv = await loadTransactionsCsv(
        database,
        dateTimeRange: dateTimeRange,
        selectedWalletPks: selectedWalletPks,
        includePending: includePending,
      );
      if (csv == null) {
        openSnackbar(SnackbarMessage(
          title: "no-transactions-within-time-range".tr().capitalizeFirstofEach,
          icon: appStateSettings["outlinedIcons"]
              ? Icons.warning_outlined
              : Icons.warning_rounded,
        ));
        return;
      }

      String fileName;
      if (dateTimeRange != null) {
        fileName = "centavento-" +
            (DateTime.now().millisecondsSinceEpoch).toString() +
            "-" +
            dateTimeRange.start.year.toString() +
            "-" +
            dateTimeRange.start.month.toString() +
            "-" +
            dateTimeRange.start.day.toString() +
            "-to-" +
            dateTimeRange.end.year.toString() +
            "-" +
            dateTimeRange.end.month.toString() +
            "-" +
            dateTimeRange.end.day.toString() +
            ".csv";
      } else {
        fileName = "centavento-" +
            cleanFileNameString(DateTime.now().toString()) +
            ".csv";
      }

      await saveCSV(boxContext: boxContext, csv: csv, fileName: fileName);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Builder(builder: (boxContext) {
      return SettingsContainer(
        onTap: () async {
          await openBottomSheet(
            context,
            PopupFramework(
              title: "export-csv".tr(),
              hasPadding: false,
              child: ExportCSVPopup(
                exportCSV: exportCSV,
                boxContext: boxContext,
              ),
            ),
          );
        },
        title: "export-csv".tr(),
        icon: appStateSettings["outlinedIcons"]
            ? Icons.file_present_outlined
            : Icons.file_present_rounded,
      );
    });
  }
}

class ExportCSVPopup extends StatefulWidget {
  const ExportCSVPopup(
      {required this.exportCSV, required this.boxContext, super.key});
  final Future<void> Function({
    required BuildContext boxContext,
    required DateTimeRange? dateTimeRange,
    required List<String>? selectedWalletPks,
    bool includePending,
  }) exportCSV;
  final BuildContext boxContext;

  @override
  State<ExportCSVPopup> createState() => _ExportCSVPopupState();
}

class _ExportCSVPopupState extends State<ExportCSVPopup> {
  List<String>? selectedWallets;
  bool includePending = true;
  @override
  void initState() {
    selectedWallets = sharedPreferences.getStringList("exportCSVWalletList");
    if (selectedWallets?.isEmpty == true) selectedWallets = null;
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    final isPortuguese = Localizations.localeOf(context).languageCode == 'pt';
    return Column(
      children: [
        if (appStateSettings["showExtraInfoText"] != false)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 15),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 18),
              child: StatusBox(
                title: "export-csv-warning".tr(),
                description: isPortuguese
                    ? 'O CSV leva lançamentos e categorias. Para preservar anexos, séries e configurações, crie um backup em Seus dados.'
                    : 'CSV files carry transactions and categories. To keep attachments, series and settings, create a backup under Your data.',
                color: Colors.orange,
                padding: EdgeInsetsDirectional.zero,
                smallIcon: appStateSettings["outlinedIcons"]
                    ? Icons.warning_outlined
                    : Icons.warning_rounded,
              ),
            ),
          ),
        WalletChipSelector(
          expand:
              Provider.of<AllWallets>(context, listen: false).list.length > 1,
          onSelected: (selected) {
            selectedWallets = selected;
            sharedPreferences.setStringList(
                "exportCSVWalletList", selected ?? []);
          },
          initiallySelectedWalletFks: selectedWallets,
        ),
        CheckboxListTile(
          value: includePending,
          title: Text(isPortuguese
              ? 'Incluir lançamentos pendentes'
              : 'Include pending transactions'),
          onChanged: (value) => setState(() => includePending = value ?? false),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 18),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButtonStacked(
                  text: "all-time".tr().capitalizeFirstofEach,
                  iconData: appStateSettings["outlinedIcons"]
                      ? Icons.calendar_month_outlined
                      : Icons.calendar_month_rounded,
                  onTap: () async {
                    popRoute(context);
                    await widget.exportCSV(
                      boxContext: widget.boxContext,
                      dateTimeRange: null,
                      selectedWalletPks: selectedWallets,
                      includePending: includePending,
                    );
                  },
                ),
              ),
              SizedBox(width: 15),
              Expanded(
                child: OutlinedButtonStacked(
                  text: "date-range".tr().capitalizeFirstofEach,
                  iconData: appStateSettings["outlinedIcons"]
                      ? Icons.date_range_outlined
                      : Icons.date_range_rounded,
                  onTap: () async {
                    popRoute(context);
                    DateTimeRangeOrAllTime? dateRange =
                        await showCustomDateRangePicker(
                      context,
                      null,
                      initialEntryMode: DatePickerEntryMode.calendarOnly,
                      allTimeButton: false,
                    );
                    if (dateRange.dateTimeRange == null) {
                      openSnackbar(
                        SnackbarMessage(
                          icon: appStateSettings["outlinedIcons"]
                              ? Icons.event_busy_outlined
                              : Icons.event_busy_rounded,
                          title: "date-not-selected".tr(),
                        ),
                      );
                    } else {
                      await widget.exportCSV(
                        boxContext: widget.boxContext,
                        dateTimeRange: dateRange.dateTimeRange,
                        selectedWalletPks: selectedWallets,
                        includePending: includePending,
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
