import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/fadeIn.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/functions.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:flutter/material.dart';
import 'package:budget/widgets/util/multiDirectionalInfiniteScroll.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/database/tables.dart';

class MonthSelector extends StatefulWidget {
  const MonthSelector({
    Key? key,
    required this.setSelectedDateStart,
    this.width,
  }) : super(key: key);
  final Function(DateTime, int) setSelectedDateStart;
  final double? width;
  @override
  State<MonthSelector> createState() => MonthSelectorState();
}

class MonthSelectorState extends State<MonthSelector> {
  DateTime selectedDateStart = DateTime.now();
  int pageOffset = 0;
  bool showScrollBottom = false;
  bool showScrollTop = false;

  GlobalKey<MultiDirectionalInfiniteScrollState>
      MultiDirectionalInfiniteScrollKey = GlobalKey();

  scrollTo(double position) {
    MultiDirectionalInfiniteScrollKey.currentState!
        .scrollTo(Duration(milliseconds: 700), position: position);
  }

  setSelectedDateStart(DateTime dateTime, int offset) {
    setState(() {
      selectedDateStart = dateTime;
      pageOffset = offset;
    });
  }

  double measureWidth() {
    return widget.width ??
        (MediaQuery.sizeOf(context).width - getWidthNavigationSidebar(context));
  }

  _onScroll(double position) {
    final upperBound = 200;
    final lowerBound = -200 - measureWidth() / 2 - 100;
    if (position > upperBound) {
      if (showScrollBottom == false)
        setState(() {
          showScrollBottom = true;
        });
    } else if (position < lowerBound) {
      if (showScrollTop == false)
        setState(() {
          showScrollTop = true;
        });
    }
    if (position > lowerBound && position < upperBound) {
      if (showScrollTop == true)
        setState(() {
          showScrollTop = false;
        });
      if (showScrollBottom == true)
        setState(() {
          showScrollBottom = false;
        });
    }
  }

  DateTime getDateFromIndex(int index) {
    return DateTime.now().firstDayOfMonth().justDay(monthOffset: index);
  }

  @override
  Widget build(BuildContext context) {
    double monthWidth = 100;
    return StreamBuilder<EarliestLatestDateTime?>(
      stream: database.watchEarliestLatestTransactionDateTime(
          searchFilters: SearchFilters(dateTimeRange: null), paid: null),
      builder: (context, snapshot) {
        EarliestLatestDateTime earliestLatestDateTime = snapshot.data ??
            EarliestLatestDateTime(
                earliest: DateTime.now(), latest: DateTime.now());
        return NotificationListener(
          onNotification: (SizeChangedLayoutNotification notification) {
            double middle = -measureWidth() / 2 + monthWidth / 2;
            scrollTo(middle + (pageOffset - 1) * monthWidth + monthWidth);
            return true;
          },
          child: SizeChangedLayoutNotifier(
            child: Stack(
              children: [
                MultiDirectionalInfiniteScroll(
                  key: MultiDirectionalInfiniteScrollKey,
                  onScroll: (position) {
                    _onScroll(position);
                  },
                  height: 50,
                  overBoundsDetection: 50,
                  initialItems: 10,
                  startingScrollPosition: -measureWidth() / 2 + monthWidth / 2,
                  shouldAddBottom: (bottom) {
                    if (getDateFromIndex(bottom)
                        .isAfter(earliestLatestDateTime.latest)) {
                      return false;
                    }
                    return true;
                  },
                  shouldAddTop: (top) {
                    if (getDateFromIndex(top + 1)
                        .isBefore(earliestLatestDateTime.earliest)) {
                      return false;
                    }
                    return true;
                  },
                  duration: Duration(milliseconds: 1500),
                  itemBuilder: (index, isFirst, isLast) {
                    final scheme = Theme.of(context).colorScheme;
                    final month = getDateFromIndex(index);
                    final isSelected = selectedDateStart.month == month.month &&
                        selectedDateStart.year == month.year;
                    final isCurrentMonth =
                        month == DateTime.now().firstDayOfMonth();
                    final spacePadding = measureWidth() / 2 - monthWidth / 2;
                    return Container(
                      color: scheme.surface,
                      padding: EdgeInsetsDirectional.only(
                        start: isFirst &&
                                month.isBefore(earliestLatestDateTime.earliest)
                            ? spacePadding
                            : 0,
                        end: isLast &&
                                getDateFromIndex(index + 1)
                                    .isAfter(earliestLatestDateTime.latest)
                            ? spacePadding
                            : 0,
                      ),
                      child: SizedBox(
                        width: monthWidth,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 3,
                            vertical: 4,
                          ),
                          child: Semantics(
                            selected: isSelected,
                            child: Tappable(
                              onTap: () =>
                                  widget.setSelectedDateStart(month, index),
                              borderRadius: 13,
                              color: Colors.transparent,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                padding: const EdgeInsetsDirectional.symmetric(
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? scheme.primaryContainer
                                      : scheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: isSelected
                                        ? scheme.primary.withOpacity(.45)
                                        : scheme.outlineVariant,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    TextFont(
                                      text: getMonth(month),
                                      fontSize: 13,
                                      maxLines: 1,
                                      textAlign: TextAlign.center,
                                      autoSizeText: true,
                                      minFontSize: 9,
                                      fontWeight: isSelected || isCurrentMonth
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      textColor: isSelected
                                          ? scheme.onPrimaryContainer
                                          : scheme.onSurfaceVariant,
                                    ),
                                    if (DateTime.now().year != month.year)
                                      TextFont(
                                        text: month.year.toString(),
                                        fontSize: 10,
                                        textColor: isSelected
                                            ? scheme.onPrimaryContainer
                                            : scheme.onSurfaceVariant,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AnimatedScaleOpacity(
                    animateIn: showScrollBottom,
                    duration: const Duration(milliseconds: 400),
                    durationOpacity: const Duration(milliseconds: 200),
                    alignment: AlignmentDirectional.centerStart,
                    curve: Curves.fastOutSlowIn,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                          top: 8, bottom: 8, start: 2),
                      child: Tappable(
                        borderRadius: 10,
                        color: Theme.of(context).colorScheme.primary,
                        onTap: () {
                          MultiDirectionalInfiniteScrollKey.currentState!
                              .scrollTo(Duration(milliseconds: 700));
                          widget.setSelectedDateStart(
                              DateTime.now().firstDayOfMonth(), 0);
                        },
                        child: Container(
                          width: 44,
                          height: 34,
                          child: Transform.scale(
                            scale: 1.5,
                            child: Icon(
                              appStateSettings["outlinedIcons"]
                                  ? Icons.arrow_left_outlined
                                  : Icons.arrow_left_rounded,
                              color: Theme.of(context).colorScheme.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: AnimatedScaleOpacity(
                    animateIn: showScrollTop,
                    duration: const Duration(milliseconds: 400),
                    durationOpacity: const Duration(milliseconds: 200),
                    alignment: AlignmentDirectional.centerEnd,
                    curve: Curves.fastOutSlowIn,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                          top: 8, bottom: 8, end: 2),
                      child: Tappable(
                        borderRadius: 10,
                        color: Theme.of(context).colorScheme.primary,
                        onTap: () {
                          MultiDirectionalInfiniteScrollKey.currentState!
                              .scrollTo(Duration(milliseconds: 700));
                          widget.setSelectedDateStart(
                              DateTime.now().firstDayOfMonth(), 0);
                        },
                        child: Container(
                          width: 44,
                          height: 34,
                          child: Transform.scale(
                            scale: 1.5,
                            child: Icon(
                                appStateSettings["outlinedIcons"]
                                    ? Icons.arrow_right_outlined
                                    : Icons.arrow_right_rounded,
                                color: Theme.of(context).colorScheme.onPrimary),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
