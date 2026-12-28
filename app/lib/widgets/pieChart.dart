import 'dart:ui' show PointerDeviceKind;

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:budget/widgets/fadeIn.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/functions.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class CategoryTotal {
  CategoryTotal(
    this.categoryPk,
    this.total,
  );

  String categoryPk;
  double total;
}

class CategoryTotalDetailed {
  CategoryTotalDetailed(this.categoryPk, this.total, this.categoryDetails);

  String categoryPk;
  double total;
  TransactionCategory categoryDetails;
}

Future<List<CategoryTotalDetailed>> getCategoryDetails(
    List<CategoryTotal> data) async {
  List<CategoryTotalDetailed> output = [];
  for (CategoryTotal element in data) {
    output.add(
      CategoryTotalDetailed(
        element.categoryPk,
        element.total,
        await database.getCategoryInstance(element.categoryPk),
      ),
    );
  }
  return output;
}

Color categoryChartColor(BuildContext context, TransactionCategory category) {
  final scheme = Theme.of(context).colorScheme;
  final configured =
      categoryIdentityColor(category.categoryPk, category.colour);
  return readableForeground(configured, scheme.surface, 3);
}

class EmptyPieChart extends StatelessWidget {
  const EmptyPieChart({super.key});

  @override
  Widget build(BuildContext context) {
    return const Placeholder();
  }
}

/// The home dashboard already supplies its own card. Detail pages share
/// this surface so that the chart cutout and the surrounding panel match.
class CategoryPieCard extends StatelessWidget {
  const CategoryPieCard({super.key, required this.chart});

  final Widget Function(Color surface) chart;

  @override
  Widget build(BuildContext context) {
    final surface = getColor(context, 'lightDarkAccentHeavyLight');
    return Card(
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      color: surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      margin: const EdgeInsets.symmetric(horizontal: 13),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
        child: SizedBox(
          width: double.infinity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: chart(surface),
          ),
        ),
      ),
    );
  }
}

class PieChartWrapper extends StatelessWidget {
  const PieChartWrapper({
    Key? key,
    required this.data,
    required this.totalSpent,
    required this.setSelectedCategory,
    this.period,
    required this.pieChartDisplayStateKey,
    this.middleColor,
    this.disableLarge = false,
  }) : super(key: key);
  final List<CategoryWithTotal> data;
  final double totalSpent;
  final Function(String categoryPk, TransactionCategory? category)
      setSelectedCategory;
  final GlobalKey<PieChartDisplayState>? pieChartDisplayStateKey;
  final DateTimeRange? period;
  final Color? middleColor;
  final bool disableLarge;

  @override
  Widget build(BuildContext context) {
    final List<CategoryWithTotal> dataFiltered = [];
    int numberZeroTransactions = 0;
    // Remove all the categories with a total of 0
    // This fixes the touch index offset for PieChartDisplay!
    for (CategoryWithTotal categoryWithTotal in data) {
      if (categoryWithTotal.total == 0) {
        numberZeroTransactions++;
      } else {
        dataFiltered.add(categoryWithTotal);
      }
    }
    return Container(
      width: enableDoubleColumn(context) == false || disableLarge ? 200 : 300,
      height: enableDoubleColumn(context) == false || disableLarge ? 200 : 300,
      child: Stack(
        alignment: AlignmentDirectional.center,
        children: [
          ScaledAnimatedSwitcher(
            keyToWatch:
                (data.length <= 0 || numberZeroTransactions == data.length)
                    .toString(),
            child: data.length <= 0 || numberZeroTransactions == data.length
                ? Container(
                    key: ValueKey(1),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(context)
                          .colorScheme
                          .secondaryContainer
                          .withOpacity(0.3),
                    ),
                  )
                : PieChartDisplay(
                    data: dataFiltered,
                    totalSpent: totalSpent,
                    setSelectedCategory: setSelectedCategory,
                    period: period,
                    key: pieChartDisplayStateKey,
                    disableLarge: disableLarge,
                  ),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: enableDoubleColumn(context) == false || disableLarge
                    ? 105
                    : 130,
                height: enableDoubleColumn(context) == false || disableLarge
                    ? 105
                    : 130,
                decoration: BoxDecoration(
                  color: middleColor?.withOpacity(0.2) ??
                      getColor(context, "white").withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: enableDoubleColumn(context) == false || disableLarge
                    ? 80
                    : 110,
                height: enableDoubleColumn(context) == false || disableLarge
                    ? 80
                    : 110,
                decoration: BoxDecoration(
                    color:
                        middleColor ?? Theme.of(context).colorScheme.background,
                    shape: BoxShape.circle),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

GlobalKey<PieChartDisplayState> pieChartDisplayStatePastBudgetKey = GlobalKey();

class PieChartDisplay extends StatefulWidget {
  PieChartDisplay({
    Key? key,
    required this.data,
    required this.totalSpent,
    required this.setSelectedCategory,
    this.period,
    this.disableLarge = false,
  }) : super(key: key);
  final List<CategoryWithTotal> data;
  final double totalSpent;
  final Function(String categoryPk, TransactionCategory? category)
      setSelectedCategory;
  final bool disableLarge;
  final DateTimeRange? period;
  @override
  State<StatefulWidget> createState() => PieChartDisplayState();
}

class PieChartDisplayState extends State<PieChartDisplay> {
  int touchedIndex = -1;
  int? _hoveredIndex;

  int _indexOf(String? categoryPk) => categoryPk == null
      ? -1
      : widget.data.indexWhere((item) => item.category.categoryPk == categoryPk);

  @override
  void didUpdateWidget(covariant PieChartDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Totals and ordering change when a subcategory is expanded or filtered.
    if (touchedIndex >= 0 && touchedIndex < oldWidget.data.length) {
      touchedIndex = _indexOf(oldWidget.data[touchedIndex].category.categoryPk);
    } else {
      touchedIndex = -1;
    }
    final hover = _hoveredIndex;
    if (hover != null &&
        (hover >= oldWidget.data.length ||
            _indexOf(oldWidget.data[hover].category.categoryPk) != hover)) {
      _hoveredIndex = null;
    }
  }

  void setTouchedIndex(int index) {
    setState(() {
      _hoveredIndex = null;
      touchedIndex = index >= 0 && index < widget.data.length ? index : -1;
    });
  }

  void setTouchedCategoryPk(String? categoryPk) {
    setTouchedIndex(_indexOf(categoryPk));
  }

  @override
  Widget build(BuildContext context) {
    final compact = !enableDoubleColumn(context) || widget.disableLarge;
    final active = _hoveredIndex ?? touchedIndex;
    final slice =
        active >= 0 && active < widget.data.length ? widget.data[active] : null;
    final chart = PieChart(
      PieChartData(
        startDegreeOffset: -90,
        pieTouchData: PieTouchData(touchCallback: (event, response) {
          final index = response?.touchedSection?.touchedSectionIndex;
          final valid =
              index != null && index >= 0 && index < widget.data.length;
          if (event is FlPointerHoverEvent || event is FlPointerExitEvent) {
            final hovered =
                event is FlPointerHoverEvent &&
                    event.event.kind != PointerDeviceKind.touch &&
                    valid
                ? index
                : null;
            if (hovered != _hoveredIndex) {
              setState(() => _hoveredIndex = hovered);
            }
            return;
          }
          if (!valid ||
              (event is! FlTapUpEvent && event is! FlLongPressMoveUpdate)) {
            return;
          }
          final selected =
              event is FlTapUpEvent && touchedIndex == index ? -1 : index;
          setTouchedIndex(selected);
          final category = selected < 0 ? null : widget.data[selected].category;
          widget.setSelectedCategory(category?.categoryPk ?? '-1', category);
        }),
        borderData: FlBorderData(show: false),
        sectionsSpace: 2,
        centerSpaceRadius: compact ? 40 : 55,
        sections: showingSections(),
      ),
      swapAnimationDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      swapAnimationCurve: Curves.easeOutCubic,
    );
    if (slice == null) {
      return Stack(clipBehavior: Clip.none, children: [chart]);
    }
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final percent =
        widget.totalSpent == 0 ? 0.0 : (slice.total / widget.totalSpent).abs();
    final amount = convertToMoney(
      context.watch<AllWallets>(),
      slice.total,
      forceDefaultNumberFormatter: true,
      displayLocale: locale,
    );
    final date = DateFormat.yMd(locale);
    final period = widget.period;
    final detail = period == null
        ? 'all-time'.tr()
        : '${date.format(period.start)} – ${date.format(period.end)}';
    return Stack(
      clipBehavior: Clip.none,
      children: [
        chart,
        PositionedDirectional(
          start: 0,
          end: 0,
          top: -15,
          child: IgnorePointer(
            child: Align(
              alignment: Alignment.topCenter,
              child: Material(
                color: theme.colorScheme.surface,
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                      color: categoryChartColor(context, slice.category)),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    '${slice.category.name}\n$amount · ${NumberFormat.percentPattern(locale).format(percent)}\n$detail',
                    key: const ValueKey('pie-slice-details'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<PieChartSectionData> showingSections() {
    double totalPercentAccumulated = 0;
    return List.generate(widget.data.length, (i) {
      final bool isTouched = i == touchedIndex;
      final compact = !enableDoubleColumn(context) || widget.disableLarge;
      final radius = (compact ? 57.0 : 86.0) + (isTouched ? 3 : 0);
      final widgetScale = isTouched ? 1.15 : 1.0;
      final category = widget.data[i].category;
      final color = categoryChartColor(context, category);
      double percent = widget.totalSpent == 0
          ? 0
          : (widget.data[i].total / widget.totalSpent * 100).abs();
      totalPercentAccumulated = totalPercentAccumulated + percent;
      return PieChartSectionData(
        color: color,
        value: widget.totalSpent == 0
            ? 5
            : (widget.data[i].total / widget.totalSpent).abs(),
        title: "",
        radius: radius,
        badgeWidget: _Badge(
          totalPercentAccumulated: totalPercentAccumulated,
          showLabels: true,
          scale: widgetScale,
          color: color,
          iconName: widget.data[i].category.iconName ?? "",
          categoryColor: color,
          emojiIconName: widget.data[i].category.emojiIconName,
          percent: percent,
          isTouched: isTouched,
        ),
        titlePositionPercentageOffset: 1.4,
        badgePositionPercentageOffset: .7,
      );
    });
  }
}

class _Badge extends StatelessWidget {
  final double scale;
  final Color color;
  final String iconName;
  final String? emojiIconName;
  final double percent;
  final bool isTouched;
  final bool showLabels;
  final Color categoryColor;
  final double totalPercentAccumulated;

  const _Badge({
    Key? key,
    required this.scale,
    required this.color,
    required this.iconName,
    required this.emojiIconName,
    required this.percent,
    required this.isTouched,
    required this.showLabels,
    required this.categoryColor,
    required this.totalPercentAccumulated,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    bool showIcon = percent.abs() < 5;
    return AnimatedScale(
      curve: showIcon ? Curves.easeInOutCubicEmphasized : ElasticOutCurve(0.6),
      duration:
          showIcon ? Duration(milliseconds: 700) : Duration(milliseconds: 1300),
      scale: showIcon && isTouched == false
          ? 0
          : (showLabels || isTouched ? (showIcon ? 1 : scale) : 0),
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: 500),
        child: Container(
          key: ValueKey(iconName),
          height: 45,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: color,
              width: 2.5,
            ),
          ),
          child: Stack(
            alignment: AlignmentDirectional.center,
            children: [
              AnimatedOpacity(
                duration: Duration(milliseconds: 200),
                opacity: this.scale == 1 ? 0 : 1,
                child: Center(
                  child: Transform.translate(
                    offset: Offset(
                      0,
                      // Prevent overlapping labels when displayed on top
                      // Divider percent by 2, because the label is in the middle
                      // This means any label location that is past 50% will change orientation
                      totalPercentAccumulated - percent / 2 < 50 ? -34 : 34,
                    ),
                    child: IntrinsicWidth(
                      child: Container(
                        height: 20,
                        padding: EdgeInsetsDirectional.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadiusDirectional.circular(5),
                          border: Border.all(
                            color: color,
                            width: 1.5,
                          ),
                          color: Theme.of(context).colorScheme.background,
                        ),
                        child: Center(
                          child: MediaQuery(
                            child: TextFont(
                              text: convertToPercent(percent),
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              textAlign: TextAlign.center,
                            ),
                            data: MediaQuery.of(context)
                                .copyWith(textScaleFactor: 1.0),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.background,
                ),
                child: Center(
                  // child: SimpleShadow(
                  //   child: Image(
                  //     image: assetImage,
                  //     width: 23,
                  //   ),
                  //   opacity: 0.8,
                  //   color: categoryColor,
                  //   offset: Offset(0, 0),
                  //   sigma: 1,
                  // ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.light
                          ? dynamicPastel(context, categoryColor,
                              amountLight: 0.55, amountDark: 0.35)
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    padding: EdgeInsetsDirectional.all(8),
                    child: CacheCategoryIcon(
                      iconName: iconName,
                      emojiIconName: emojiIconName,
                      emojiSize: 34 * 0.7,
                      size: 34,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
