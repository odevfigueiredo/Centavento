import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/fab.dart';
import 'package:budget/widgets/fadeIn.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/selectedTransactionsAppBar.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/transactionEntries.dart';
import 'package:budget/widgets/transactionEntry/transactionEntry.dart';
import 'package:budget/widgets/util/debouncer.dart';
import 'package:budget/widgets/util/contextMenu.dart';
import 'package:budget/widgets/util/showDatePicker.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:budget/colors.dart';
import 'package:budget/widgets/framework/popupFramework.dart';

int roundToNearestNextFifthYear(int year) {
  return (((year + 5) / 5).ceil()) * 5;
}

class TransactionsSearchPage extends StatefulWidget {
  const TransactionsSearchPage({this.initialFilters, Key? key})
      : super(key: key);

  final SearchFilters? initialFilters;

  @override
  State<TransactionsSearchPage> createState() => TransactionsSearchPageState();
}

class TransactionsSearchPageState extends State<TransactionsSearchPage> {
  void refreshState() {
    setState(() {});
  }

  final _debouncer = Debouncer(milliseconds: 500);
  late SearchFilters searchFilters;
  final searchInputController = TextEditingController();

  @override
  void initState() {
    searchFilters = widget.initialFilters != null
        ? widget.initialFilters!
        : SearchFilters();
    if (widget.initialFilters == null) {
      searchFilters.loadFilterString(
        appStateSettings["searchTransactionsSetFiltersString"],
        skipDateTimeRange: false,
        skipSearchQuery: true,
      );
    }

    searchInputController.text = searchFilters.searchQuery ?? '';
    super.initState();
  }

  @override
  void dispose() {
    searchInputController.dispose();
    super.dispose();
  }

  void _applyQuery(String query) {
    if (!mounted ||
        searchInputController.text != query ||
        searchFilters.searchQuery == query) return;
    setState(() => searchFilters.searchQuery = query);
  }

  Future<void> selectFilters(BuildContext context) async {
    await openBottomSheet(
      context,
      PopupFramework(
        title: "filters".tr(),
        hasPadding: false,
        child: TransactionFiltersSelection(
          setSearchFilters: setSearchFilters,
          searchFilters: searchFilters,
          clearSearchFilters: clearSearchFilters,
        ),
      ),
    );
    Future.delayed(Duration(milliseconds: 250), () {
      updateSettings(
        "searchTransactionsSetFiltersString",
        searchFilters.getFilterString(),
        updateGlobalState: false,
      );
      if (mounted) setState(() {});
    });
  }

  void setSearchFilters(SearchFilters searchFilters) {
    this.searchFilters = searchFilters;
  }

  void clearSearchFilters() {
    // Don't change the DateTime selected, as its handles separately
    DateTimeRange? dateTimeRange = searchFilters.dateTimeRange;
    // Only clear the search query if there are special filters
    // identified within the search query
    String? savedSearchQuery;
    ParsedDateTimeQuery? parsedDateTimeQuery = searchFilters.searchQuery == null
        ? null
        : parseSearchQueryForDateTimeText(searchFilters.searchQuery ?? "");
    (double, double)? bounds = searchFilters.searchQuery == null
        ? null
        : parseSearchQueryForAmountText(searchFilters.searchQuery ?? "");
    if (parsedDateTimeQuery != null || bounds != null) {
      savedSearchQuery = null;
      setTextInput(searchInputController, "");
    } else {
      savedSearchQuery = searchFilters.searchQuery;
    }
    searchFilters.clearSearchFilters();
    searchFilters.dateTimeRange = dateTimeRange;
    searchFilters.searchQuery = savedSearchQuery;
    updateSettings("searchTransactionsSetFiltersString", null,
        updateGlobalState: false);
    setState(() {});
  }

  Future<void> selectDateRange(BuildContext context) async {
    final DateTimeRangeOrAllTime? picked = await showCustomDateRangePicker(
      context,
      DateTimeRangeOrAllTime(
        allTime: searchFilters.dateTimeRange == null,
        dateTimeRange: searchFilters.dateTimeRange,
      ),
      initialEntryMode: DatePickerEntryMode.input,
      allTimeButton: true,
    );
    if (picked != null) {
      if (searchFilters.dateTimeRange != picked.dateTimeRange)
        Future.delayed(const Duration(milliseconds: 175), () {
          if (!mounted) return;
          setState(() {
            searchFilters.dateTimeRange = picked.dateTimeRange;
          });
          updateSettings(
            "searchTransactionsSetFiltersString",
            searchFilters.getFilterString(),
            updateGlobalState: false,
          );
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        if ((globalSelectedID.value["TransactionsSearch"] ?? []).length > 0) {
          globalSelectedID.value = {
            ...globalSelectedID.value,
            'TransactionsSearch': [],
          };
          return false;
        } else {
          return true;
        }
      },
      child: PageFramework(
        scrollToTopButton: true,
        scrollToBottomButton: true,
        listID: "TransactionsSearch",
        dragDownToDismiss: true,
        title: "search".tr(),
        floatingActionButton: AnimateFABDelayed(
          fab: AddFAB(
            tooltip: "add-transaction".tr(),
            openPage: AddTransactionPage(
              routesToPopAfterDelete: RoutesToPopAfterDelete.None,
            ),
          ),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsetsDirectional.symmetric(
                  horizontal: getHorizontalPaddingConstrained(context)),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: searchInputController,
                        builder: (context, value, _) => TextField(
                          controller: searchInputController,
                          autofocus: true,
                          autocorrect: false,
                          contextMenuBuilder: contextMenuBuilder,
                          onTapOutside: (_) =>
                              handleOnTapOutsideTextInput(context),
                          enableIMEPersonalizedLearning:
                              !appStateSettings['incognitoKeyboard'],
                          textInputAction: TextInputAction.search,
                          decoration: centaventoSearchDecoration(
                            'search-placeholder'.tr(),
                            onClear: value.text.isEmpty
                                ? null
                                : () {
                                    searchInputController.clear();
                                    _applyQuery('');
                                  },
                            clearLabel: 'clear'.tr(),
                          ),
                          onSubmitted: _applyQuery,
                          onChanged: (query) {
                            _debouncer.run(() => _applyQuery(query));
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _SearchAction(
                      icon: Icons.calendar_month_rounded,
                      tooltip: 'date-range'.tr(),
                      selected: searchFilters.dateTimeRange != null,
                      onPressed: () => selectDateRange(context),
                    ),
                    const SizedBox(width: 8),
                    _SearchAction(
                      icon: Icons.tune_rounded,
                      tooltip: 'filters'.tr(),
                      selected: !searchFilters.isClear(
                        ignoreDateTimeRange: true,
                        ignoreSearchQuery: true,
                      ),
                      onPressed: () => selectFilters(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(height: 13),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsetsDirectional.symmetric(
                  horizontal: getHorizontalPaddingConstrained(context)),
              child: AppliedFilterChips(
                searchFilters: searchFilters,
                openFiltersSelection: () {
                  selectFilters(context);
                },
                clearSearchFilters: clearSearchFilters,
                //openSelectDate: () => selectDateRange(context),
              ),
            ),
          ),
          Builder(builder: (context) {
            Widget dateRangeWidget = Tappable(
              borderRadius: 10,
              onTap: () {
                selectDateRange(context);
              },
              color: Colors.transparent,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: 10,
                  end: 10,
                  top: 10,
                  bottom: 8,
                ),
                child: TextFont(
                  text: searchFilters.dateTimeRange == null
                      ? "all-time".tr()
                      : getWordedDateShortMore(
                              searchFilters.dateTimeRange?.start ??
                                  DateTime.now(),
                              includeYear: true) +
                          " – " +
                          getWordedDateShortMore(
                              searchFilters.dateTimeRange?.end ??
                                  DateTime.now(),
                              includeYear: true),
                  fontSize: 13,
                  textAlign: TextAlign.center,
                  textColor: getColor(context, "textLight"),
                ),
              ),
            );
            return TransactionEntries(
              renderType:
                  appStateSettings["appAnimations"] != AppAnimations.all.index
                      ? TransactionEntriesRenderType.sliversNotSticky
                      : TransactionEntriesRenderType.slivers,
              null, null,
              listID: "TransactionsSearch",
              noResultsMessage: "no-transactions-found".tr(),
              noSearchResultsVariation: true,
              searchFilters: searchFilters,
              // limit: 250,
              noResultsExtraWidget: dateRangeWidget,
              totalCashFlowExtraWidget: Transform.translate(
                  offset: Offset(0, -15), child: dateRangeWidget),
              showTotalCashFlow: true,
            );
          }),
          // TransactionEntries(
          //   simpleListRender: true,
          //   null, null,
          //   listID: "TransactionsSearch",
          //   noResultsMessage: "no-transactions-found".tr(),
          //   noSearchResultsVariation: true,
          //   searchFilters: searchFilters,
          //   // limit: 250,
          //   showTotalCashFlow: true,
          //   extraCashFlowInformation: getWordedDateShortMore(
          //           searchFilters.dateTimeRange?.start ?? DateTime.now(),
          //           includeYear: true) +
          //       " - " +
          //       getWordedDateShortMore(
          //           searchFilters.dateTimeRange?.end ?? DateTime.now(),
          //           includeYear: true),
          //   onTapCashFlow: () {
          //     selectDateRange(context);
          //   },
          // ),
          SliverToBoxAdapter(
            child: SizedBox(height: 50),
          ),
        ],
        selectedTransactionsAppBar: SelectedTransactionsAppBar(
          pageID: "TransactionsSearch",
        ),
      ),
    );
  }
}

class _SearchAction extends StatelessWidget {
  const _SearchAction({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton.outlined(
      isSelected: selected,
      tooltip: tooltip,
      icon: Icon(icon, size: 21),
      onPressed: onPressed,
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(
            borderRadius: centaventoInputRadius(context)),
        backgroundColor: selected ? scheme.primaryContainer : null,
        foregroundColor:
            selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        side: BorderSide(
            color: selected ? scheme.primary : scheme.outlineVariant),
        minimumSize: const Size.square(46),
      ),
    );
  }
}

class AppliedFilterChip extends StatelessWidget {
  const AppliedFilterChip({
    required this.label,
    required this.openFiltersSelection,
    this.icon,
    this.customBorderColor,
    super.key,
  });
  final Color? customBorderColor;
  final String label;
  final IconData? icon;
  final Function openFiltersSelection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = customBorderColor ?? scheme.primary;
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
      child: ActionChip(
        avatar:
            icon == null ? null : Icon(icon, size: 17, color: scheme.primary),
        label: Text(label, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
        labelStyle:
            theme.textTheme.labelLarge?.copyWith(color: scheme.onSurface),
        side: BorderSide(color: accent.withOpacity(.45)),
        shape: RoundedRectangleBorder(
            borderRadius: centaventoInputRadius(context)),
        backgroundColor:
            Color.alphaBlend(accent.withOpacity(.09), scheme.surface),
        onPressed: () => openFiltersSelection(),
      ),
    );
  }
}
