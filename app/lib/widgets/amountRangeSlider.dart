import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/selectAmount.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

RangeValues orderAndBoundRangeValues(
    double start, double end, double min, double max) {
  double orderedStart = start < end ? start : end;
  double orderedEnd = start < end ? end : start;

  orderedStart = orderedStart.clamp(min, max);
  orderedEnd = orderedEnd.clamp(min, max);

  return RangeValues(orderedStart, orderedEnd);
}

class AmountRangeSlider extends StatefulWidget {
  const AmountRangeSlider({
    required this.rangeLimit,
    required this.onChange,
    required this.initialRange,
    super.key,
  });
  final RangeValues rangeLimit;
  final RangeValues? initialRange;
  final Function(RangeValues) onChange;
  @override
  State<AmountRangeSlider> createState() => _AmountSlideRangerState();
}

class _AmountSlideRangerState extends State<AmountRangeSlider> {
  late RangeValues _currentRangeValues;

  @override
  void initState() {
    super.initState();
    _currentRangeValues = _selection;
  }

  RangeValues get _selection {
    final limit = widget.rangeLimit;
    final range = widget.initialRange ?? limit;
    return orderAndBoundRangeValues(
        range.start, range.end, limit.start, limit.end);
  }

  @override
  void didUpdateWidget(AmountRangeSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rangeLimit != widget.rangeLimit ||
        oldWidget.initialRange != widget.initialRange) {
      _currentRangeValues = _selection;
    }
  }

  updateRange(RangeValues range) {
    if (!mounted) return;
    setState(() => _currentRangeValues = range);
    widget.onChange(range);
  }

  void resetRange() {
    updateRange(orderAndBoundRangeValues(
      widget.rangeLimit.start,
      widget.rangeLimit.end,
      widget.rangeLimit.start,
      widget.rangeLimit.end,
    ));
  }

  void setLowerRangePopup() async {
    double lowerRange = _currentRangeValues.start;
    dynamic result = await openBottomSheet(
      context,
      PopupFramework(
        title: "set-lower-range".tr(),
        child: Column(
          children: [
            SelectAmount(
              amountPassed: lowerRange.toString(),
              setSelectedAmount: (amount, _) {
                lowerRange = amount;
              },
              hideNextButton: true,
            ),
            Row(
              children: [
                Expanded(
                  child: Button(
                    expandedLayout: true,
                    label: "reset".tr(),
                    onTap: () async {
                      resetRange();
                      popRoute(context, false);
                    },
                    color: Theme.of(context).colorScheme.tertiaryContainer,
                    textColor:
                        Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                ),
                SizedBox(width: 13),
                Expanded(
                  child: Button(
                    expandedLayout: true,
                    label: "set-range".tr(),
                    onTap: () async {
                      popRoute(context, true);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (mounted && result == true)
      updateRange(orderAndBoundRangeValues(
        lowerRange,
        _currentRangeValues.end,
        widget.rangeLimit.start,
        widget.rangeLimit.end,
      ));
  }

  void setUpperRangePopup() async {
    double upperRange = _currentRangeValues.end;
    dynamic result = await openBottomSheet(
      context,
      PopupFramework(
        title: "set-upper-range".tr(),
        child: Column(
          children: [
            SelectAmount(
              amountPassed: upperRange.toString(),
              setSelectedAmount: (amount, _) {
                upperRange = amount;
              },
              hideNextButton: true,
            ),
            Row(
              children: [
                Expanded(
                  child: Button(
                    expandedLayout: true,
                    label: "reset".tr(),
                    onTap: () async {
                      resetRange();
                      popRoute(context, false);
                    },
                    color: Theme.of(context).colorScheme.tertiaryContainer,
                    textColor:
                        Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                ),
                SizedBox(width: 13),
                Expanded(
                  child: Button(
                    expandedLayout: true,
                    label: "set-range".tr(),
                    onTap: () async {
                      popRoute(context, true);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (mounted && result == true)
      updateRange(orderAndBoundRangeValues(
        _currentRangeValues.start,
        upperRange,
        widget.rangeLimit.start,
        widget.rangeLimit.end,
      ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final wallets = Provider.of<AllWallets>(context);
    Widget endpoint(String label, double value, VoidCallback edit) {
      return Tappable(
        onLongPress: resetRange,
        onTap: edit,
        color: colors.surfaceContainerHigh,
        borderRadius: 12,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: colors.onSurfaceVariant)),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                    convertToMoney(wallets, value,
                        allDecimals: true,
                        forceDefaultNumberFormatter: true,
                        displayLocale:
                            Localizations.localeOf(context).toString()),
                    style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.onSurface, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      );
    }

    final lower = endpoint(
        "set-lower-range".tr(), _currentRangeValues.start, setLowerRangePopup);
    final upper = endpoint(
        "set-upper-range".tr(), _currentRangeValues.end, setUpperRangePopup);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RangeSlider(
              values: _currentRangeValues,
              max: widget.rangeLimit.end,
              min: widget.rangeLimit.start,
              onChanged: updateRange),
          LayoutBuilder(builder: (context, constraints) {
            if (constraints.maxWidth <
                MediaQuery.textScalerOf(context).scale(260)) {
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [lower, const SizedBox(height: 8), upper]);
            }
            return Row(children: [
              Expanded(child: lower),
              const SizedBox(width: 10),
              Expanded(child: upper),
            ]);
          }),
        ],
      ),
    );
  }
}
