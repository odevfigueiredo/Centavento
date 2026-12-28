import 'package:budget/widgets/centaventoMenuRow.dart';
import 'package:flutter/material.dart';

class RadioItems<T> extends StatefulWidget {
  final T initial;
  final List<T> items;
  final String Function(T item)? getDescription;
  final String Function(T item)? getEndInfo;
  final Function(T item) onChanged;
  final String Function(T item)? displayFilter;
  final Color? Function(T item)? colorFilter;
  final Function(T item)? onLongPress;
  final bool ifNullSelectNone;
  final bool itemsAreFonts;
  final bool Function(T item)? getSelected;

  const RadioItems({
    Key? key,
    required this.initial,
    required this.items,
    this.getDescription,
    this.getEndInfo,
    required this.onChanged,
    this.onLongPress,
    this.displayFilter,
    this.colorFilter,
    this.getSelected,
    this.ifNullSelectNone = false,
    this.itemsAreFonts = false,
  }) : super(key: key);

  @override
  State<RadioItems<T>> createState() => _RadioItemsState<T>();
}

class _RadioItemsState<T> extends State<RadioItems<T>> {
  T? currentValue;

  @override
  void initState() {
    super.initState();
    currentValue = widget.initial;
  }

  @override
  void didUpdateWidget(RadioItems<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initial != oldWidget.initial ||
        !widget.items.contains(currentValue)) {
      currentValue = widget.initial;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final item in widget.items)
        Builder(builder: (context) {
          final selected = !(item == null && widget.ifNullSelectNone) &&
              (currentValue == item ||
                  (widget.getSelected?.call(item) ?? false));
          final accent = widget.colorFilter?.call(item);
          final suffix = widget.getEndInfo?.call(item);
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: CentaventoMenuRow(
              label: widget.displayFilter?.call(item) ?? item.toString(),
              labelFont: widget.itemsAreFonts ? item.toString() : null,
              details: widget.getDescription?.call(item),
              selected: selected,
              accent: accent,
              icon: selected ? Icons.check_rounded : Icons.circle_outlined,
              iconSize: selected ? 20 : 15,
              trailing: suffix?.isNotEmpty == true
                  ? Text(suffix!,
                      textAlign: TextAlign.end,
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium
                          ?.copyWith(color: scheme.onSurfaceVariant))
                  : null,
              onLongPress: widget.onLongPress == null
                  ? null
                  : () => widget.onLongPress!(item),
              onTap: () {
                setState(() => currentValue = item);
                widget.onChanged(item);
              },
            ),
          );
        }),
    ]);
  }
}

class CheckItems<T> extends StatefulWidget {
  final List<T>? initial;
  final List<T> items;
  final Function(List<T> currentValues) onChanged;
  final String Function(T item, int itemIndex)? displayFilter;
  final Color? Function(T item)? colorFilter;
  final Function(T item)? onLongPress;
  final Widget Function(
      List<T> currentValues,
      T item,
      bool selected,
      void Function(T item) addItem,
      void Function(T item) removeItem)? buildSuffix;
  final double? minVerticalPadding;
  final bool allSelected;
  final bool syncWithInitial;
  final bool triggerInitialOnChanged;
  final IconData? selectedIcon;
  final IconData? unSelectedIcon;

  const CheckItems({
    Key? key,
    this.initial,
    required this.items,
    required this.onChanged,
    this.onLongPress,
    this.displayFilter,
    this.colorFilter,
    this.buildSuffix,
    this.minVerticalPadding,
    this.allSelected = false,
    this.syncWithInitial = false,
    this.triggerInitialOnChanged = true,
    this.selectedIcon,
    this.unSelectedIcon,
  }) : super(key: key);

  @override
  State<CheckItems<T>> createState() => _CheckItemsState<T>();
}

class _CheckItemsState<T> extends State<CheckItems<T>> {
  List<T> currentValues = [];

  @override
  void initState() {
    super.initState();
    currentValues = List<T>.of(widget.initial ?? []);
    Future.delayed(Duration.zero, () {
      if (mounted && widget.triggerInitialOnChanged)
        widget.onChanged(currentValues);
    });
  }

  @override
  void didUpdateWidget(CheckItems<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget != widget && widget.syncWithInitial) {
      setState(() {
        currentValues = List<T>.of(widget.initial ?? []);
      });
    }
  }

  void update(T item, bool select) {
    if (currentValues.contains(item) == select) return;
    setState(() {
      currentValues = select
          ? [...currentValues, item]
          : (currentValues.toList()..remove(item));
    });
    widget.onChanged(currentValues.toList());
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (index, item) in widget.items.indexed)
        Builder(builder: (context) {
          final selected = currentValues.contains(item) || widget.allSelected;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: CentaventoMenuRow(
              label: widget.displayFilter?.call(item, index) ?? item.toString(),
              icon: selected
                  ? widget.selectedIcon ?? Icons.check_rounded
                  : widget.unSelectedIcon ?? Icons.add_rounded,
              vertical: widget.minVerticalPadding ?? 9,
              selected: selected,
              accent: widget.colorFilter?.call(item),
              onLongPress: widget.onLongPress == null
                  ? null
                  : () => widget.onLongPress!(item),
              onTap: () => update(item, !currentValues.contains(item)),
              trailing: widget.buildSuffix?.call(
                  currentValues,
                  item,
                  selected,
                  (value) => update(value, true),
                  (value) => update(value, false)),
            ),
          );
        }),
    ]);
  }
}
