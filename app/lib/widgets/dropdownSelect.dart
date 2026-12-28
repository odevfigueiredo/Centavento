import 'package:budget/functions.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class DropdownSelect extends StatefulWidget {
  final String initial;
  final List<String> items;
  final Function(String) onChanged;
  final Color? backgroundColor;
  final bool compact;
  final bool
      checkInitialValue; //Check if the initial value not in list, default to using the first index
  final List<String> boldedValues;
  final List<String> faintValues;
  final Function(String)? getLabel;

  const DropdownSelect({
    Key? key,
    required this.initial,
    required this.items,
    required this.onChanged,
    this.backgroundColor,
    this.compact = false,
    this.checkInitialValue = false,
    this.boldedValues = const [],
    this.faintValues = const [],
    this.getLabel,
  }) : super(key: key);

  @override
  State<DropdownSelect> createState() => DropdownSelectState();
}

class DropdownSelectState extends State<DropdownSelect> {
  String? currentValue;

  final _dropdownButtonKey = GlobalKey();

  void openDropdown() {
    GestureDetector? detector;
    void searchForGestureDetector(BuildContext? element) {
      element?.visitChildElements((element) {
        if (element.widget is GestureDetector) {
          detector = element.widget as GestureDetector?;
        } else {
          searchForGestureDetector(element);
        }
      });
    }

    searchForGestureDetector(_dropdownButtonKey.currentContext);
    detector?.onTap?.call();
  }

  @override
  void initState() {
    super.initState();
    currentValue = _initialValue;
  }

  String? get _initialValue {
    if (widget.items.contains(widget.initial)) return widget.initial;
    if (widget.checkInitialValue && widget.items.isNotEmpty) {
      return widget.items.first;
    }
    return null;
  }

  @override
  void didUpdateWidget(covariant DropdownSelect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initial != widget.initial ||
        !widget.items.contains(currentValue)) {
      currentValue = _initialValue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = centaventoInputRadius(context);
    final stroke = scheme.outlineVariant;
    final options = widget.items.toSet();
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(
          12, widget.compact ? 4 : 7, 8, widget.compact ? 4 : 7),
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? scheme.surfaceContainerLow,
        border: Border.all(color: stroke),
        borderRadius: radius,
      ),
      child: DropdownButton<String>(
        key: _dropdownButtonKey,
        underline: const SizedBox.shrink(),
        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface),
        dropdownColor: scheme.surfaceContainerHigh,
        isDense: true,
        isExpanded: widget.compact,
        value: options.contains(currentValue) ? currentValue : null,
        elevation: 4,
        iconSize: 20,
        borderRadius: radius,
        iconEnabledColor: scheme.onSurfaceVariant,
        icon: const Icon(Icons.keyboard_arrow_down_rounded),
        onChanged: options.isEmpty
            ? null
            : (value) {
                if (value == null) return;
                setState(() => currentValue = value);
                widget.onChanged(value);
              },
        items: [
          for (final value in options)
            DropdownMenuItem(
              value: value,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                widget.getLabel?.call(value) ?? value,
                maxLines: widget.compact ? 1 : null,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: widget.boldedValues.contains(value)
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: widget.faintValues.contains(value)
                      ? scheme.onSurfaceVariant
                      : scheme.onSurface,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class DropdownItemMenu {
  final String id;
  final String label;
  final IconData icon;
  final VoidCallback action;
  final VoidCallback? actionOnLongPress;
  final double? iconScale;
  final bool selected;

  DropdownItemMenu({
    required this.id,
    required this.label,
    required this.icon,
    required this.action,
    this.actionOnLongPress,
    this.iconScale,
    this.selected = false,
  });
}

class CustomPopupMenuButton extends StatelessWidget {
  final List<DropdownItemMenu> items;
  final bool showButtons;
  final bool keepOutFirst;
  final bool forceKeepOutFirst;
  final double buttonPadding;

  CustomPopupMenuButton({
    required this.items,
    this.showButtons = false,
    this.keepOutFirst = true,
    this.forceKeepOutFirst = false,
    this.buttonPadding = 15,
  });

  Widget menuIconButtonBuilder(
      BuildContext context, DropdownItemMenu menuItem) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onLongPress: menuItem.actionOnLongPress == null
          ? null
          : () {
              HapticFeedback.heavyImpact();
              menuItem.actionOnLongPress!();
            },
      child: IconButton(
        tooltip: menuItem.label,
        isSelected: menuItem.selected,
        padding: EdgeInsetsDirectional.all(buttonPadding),
        onPressed: menuItem.action,
        style: IconButton.styleFrom(
          foregroundColor:
              menuItem.selected ? scheme.primary : scheme.onSurfaceVariant,
          backgroundColor:
              menuItem.selected ? scheme.primary.withOpacity(.12) : null,
        ),
        icon: Icon(menuItem.icon, size: 21 * (menuItem.iconScale ?? 1)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool keepOutFirstConsideringHeader = (keepOutFirst &&
            getCenteredTitleSmall(context: context, backButtonEnabled: true) ==
                false) ||
        this.items.length == 1;
    List<DropdownItemMenu> itemsFiltered = [...items];
    if ((keepOutFirstConsideringHeader || forceKeepOutFirst) &&
        items.length > 0) {
      itemsFiltered.removeAt(0);
      if (items.length == 2) itemsFiltered.removeAt(0);
    }

    if (showButtons) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items) menuIconButtonBuilder(context, item),
        ],
      );
    }

    final showPrimary = (keepOutFirstConsideringHeader || forceKeepOutFirst) &&
        items.isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showPrimary) menuIconButtonBuilder(context, items.first),
        if (showPrimary && items.length == 2)
          menuIconButtonBuilder(context, items[1]),
        if (itemsFiltered.isNotEmpty)
          PopupMenuButton<String>(
            padding: EdgeInsetsDirectional.all(buttonPadding),
            position: PopupMenuPosition.under,
            color: scheme.surfaceContainerLow,
            surfaceTintColor: Colors.transparent,
            elevation: 6,
            shape: RoundedRectangleBorder(
              borderRadius: centaventoInputRadius(context),
              side: BorderSide(color: scheme.outlineVariant),
            ),
            onSelected: (value) {
              for (DropdownItemMenu item in items) {
                if (item.id == value) {
                  item.action();
                  break;
                }
              }
            },
            icon: Icon(
              Icons.more_horiz_rounded,
              color: scheme.onSurfaceVariant,
            ),
            itemBuilder: (BuildContext context) {
              return itemsFiltered.map((menuItem) {
                return PopupMenuItem<String>(
                  padding: EdgeInsets.zero,
                  height: 48,
                  value: menuItem.id,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onLongPress: menuItem.actionOnLongPress == null
                        ? null
                        : () {
                            maybePopRoute(context);
                            HapticFeedback.heavyImpact();
                            menuItem.actionOnLongPress!();
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      constraints:
                          BoxConstraints(minHeight: kMinInteractiveDimension),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Icon(
                            menuItem.icon,
                            size: 20 * (menuItem.iconScale ?? 1),
                            color: menuItem.selected
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Flexible(child: Text(menuItem.label)),
                          if (menuItem.selected) ...[
                            const SizedBox(width: 8),
                            Icon(Icons.check_rounded,
                                size: 17, color: scheme.primary),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }).toList();
            },
          ),
      ],
    );
  }
}
