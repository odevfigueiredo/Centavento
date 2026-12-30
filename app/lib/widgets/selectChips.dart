import 'package:budget/lume/play_access.dart' show appearanceValue;
import 'package:budget/database/tables.dart';
import 'package:budget/lume/motion_preferences.dart';
import 'package:budget/pages/addButton.dart';
import 'package:budget/struct/settings.dart';
import 'package:flutter/material.dart';

class SelectChips<T> extends StatefulWidget {
  const SelectChips({
    super.key,
    required this.items,
    required this.getSelected,
    required this.onSelected,
    required this.getLabel,
    this.getCustomBorderColor,
    this.getCustomSelectedColor,
    this.extraWidgetBefore,
    this.extraWidgetAfter,
    this.onLongPress,
    this.wrapped = false,
    this.extraHorizontalPadding,
    this.getAvatar,
    this.selectedColor,
    this.scrollablePositionedList = true,
    this.padding,
    // If allowMultipleSelected, we use check marks
    this.allowMultipleSelected = true,
    this.extraWidgetBeforeSticky = false,
    this.backgroundColor,
  });
  final List<T> items;
  final bool Function(T) getSelected;
  final Function(T) onSelected;
  final String Function(T) getLabel;
  final Color? Function(T)? getCustomBorderColor;
  final Color? Function(T)? getCustomSelectedColor;
  final Widget? extraWidgetBefore;
  final Widget? extraWidgetAfter;
  final Function(T)? onLongPress;
  final bool wrapped;
  final double? extraHorizontalPadding;
  final Widget Function(T)? getAvatar;
  final Color? selectedColor;
  final scrollablePositionedList;
  final EdgeInsetsDirectional? padding;
  final bool allowMultipleSelected;
  final bool extraWidgetBeforeSticky;
  final Color? backgroundColor;

  @override
  State<SelectChips<T>> createState() => _SelectChipsState<T>();
}

class _SelectChipsState<T> extends State<SelectChips<T>> {
  final _firstSelection = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (!widget.wrapped && widget.scrollablePositionedList == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final anchor = _firstSelection.currentContext;
        final box = anchor?.findRenderObject();
        if (anchor == null || box == null || !box.attached) return;
        // Reveal a selected account without moving the enclosing form.
        Scrollable.maybeOf(anchor, axis: Axis.horizontal)
            ?.position
            .ensureVisible(
              box,
              alignment: .1,
              duration: CentaventoMotion.resolve(context,
                      fallback: CentaventoTransition.slide, milliseconds: 200)
                  .duration,
              curve: Curves.easeOutCubic,
            );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fixed =
        widget.extraWidgetBeforeSticky && widget.extraWidgetBefore != null;
    final padding = widget.padding ??
        EdgeInsetsDirectional.only(
          start: (widget.extraHorizontalPadding ?? 0) + (fixed ? 4 : 14),
          end: (widget.extraHorizontalPadding ?? 0) + 14,
        );
    final radius = ((appearanceValue(appStateSettings,'lumeRadius') as num?)?.toDouble() ?? 14)
        .clamp(0.0, 12.0)
        .toDouble();
    final children = <Widget>[
      if (!fixed && widget.extraWidgetBefore != null) widget.extraWidgetBefore!,
    ];
    var keyed = false;
    for (final item in widget.items) {
      final selected = widget.getSelected(item);
      final avatar = widget.getAvatar?.call(item);
      final archived = item is Budget && item.archived == true ||
          item is Objective && item.archived == true;
      final useKey = !widget.wrapped && selected && !keyed;
      keyed |= useKey;
      final stroke = widget.getCustomBorderColor?.call(item);
      final label = widget.getLabel(item);
      children.add(Opacity(
        key: useKey ? _firstSelection : null,
        opacity: archived ? (selected ? .8 : .55) : 1,
        child: GestureDetector(
          onLongPress: widget.onLongPress == null
              ? null
              : () => widget.onLongPress!(item),
          child: ChoiceChip(
            selected: selected,
            avatar: avatar,
            label: Text(label, softWrap: widget.wrapped, textAlign: TextAlign.center),
            labelStyle: theme.textTheme.labelLarge?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: scheme.onSurface),
            backgroundColor:
                widget.backgroundColor ?? scheme.surfaceContainerLow,
            selectedColor: widget.getCustomSelectedColor?.call(item) ??
                widget.selectedColor ??
                scheme.primary.withOpacity(.14),
            showCheckmark: widget.allowMultipleSelected && avatar == null,
            checkmarkColor: scheme.primary,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius)),
            side: BorderSide(
                color: stroke ??
                    (selected ? scheme.primary : scheme.outlineVariant)),
            onSelected: (_) => widget.onSelected(item),
          ),
        ),
      ));
    }
    if (widget.extraWidgetAfter != null) children.add(widget.extraWidgetAfter!);
    if (children.isEmpty && !fixed) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        if (fixed)
          Padding(
            padding: EdgeInsetsDirectional.only(
                start: (widget.extraHorizontalPadding ?? 0) + 14),
            child: widget.extraWidgetBefore,
          ),
        Expanded(
            child: widget.wrapped
                ? Padding(
                    padding: padding,
                    child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 7,
                        runSpacing: 3,
                        children: children))
                : SingleChildScrollView(
                    padding: padding,
                    scrollDirection: Axis.horizontal,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      for (final (i, child) in children.indexed) ...[
                        if (i > 0) const SizedBox(width: 7),
                        child,
                      ],
                    ]),
                  )),
      ]),
    );
  }
}

class SelectChipsAddButtonExtraWidget extends StatelessWidget {
  const SelectChipsAddButtonExtraWidget({
    required this.openPage,
    this.onTap,
    this.iconData,
    super.key,
  });
  final Widget? openPage;
  final IconData? iconData;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AddButton(
      icon: iconData,
      onTap: onTap ?? () {},
      width: 40,
      margin: EdgeInsetsDirectional.symmetric(horizontal: 5, vertical: 0),
      openPage: openPage,
      borderRadius: 8,
    );
  }
}
