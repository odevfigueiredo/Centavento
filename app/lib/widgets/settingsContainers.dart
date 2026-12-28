import 'package:budget/widgets/centaventoMenuRow.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/dropdownSelect.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openContainerNavigation.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class SettingsContainerSwitch extends StatefulWidget {
  const SettingsContainerSwitch({
    required this.title,
    this.description,
    this.descriptionWithValue,
    this.initialValue = false,
    this.icon,
    required this.onSwitched,
    this.verticalPadding,
    this.syncWithInitialValue = true,
    this.onLongPress,
    this.onTap,
    this.enableBorderRadius = false,
    this.hasMoreOptionsIcon = false,
    this.runOnSwitchedInitially = false,
    this.descriptionColor,
    this.backgroundColor,
    this.isOutlined,
    this.horizontalPadding,
    Key? key,
  }) : super(key: key);

  final String title;
  final String? description;
  final String Function(bool)? descriptionWithValue;
  final bool initialValue;
  final IconData? icon;
  final Function(bool) onSwitched;
  final double? verticalPadding;
  final bool syncWithInitialValue;
  final VoidCallback? onLongPress;
  final VoidCallback? onTap;
  final bool enableBorderRadius;
  final bool hasMoreOptionsIcon;
  final bool runOnSwitchedInitially;
  final Color? descriptionColor;
  final Color? backgroundColor;
  final bool? isOutlined;
  final double? horizontalPadding;

  @override
  State<SettingsContainerSwitch> createState() =>
      _SettingsContainerSwitchState();
}

class _SettingsContainerSwitchState extends State<SettingsContainerSwitch> {
  bool value = true;
  bool waiting = false;

  @override
  void initState() {
    super.initState();
    value = widget.initialValue;
    Future.delayed(Duration.zero, () {
      if (mounted && widget.runOnSwitchedInitially == true) {
        widget.onSwitched(value);
      }
    });
  }

  @override
  void didUpdateWidget(SettingsContainerSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != value && widget.syncWithInitialValue) {
      setState(() {
        value = widget.initialValue;
      });
    }
  }

  Future<void> toggleSwitch() async {
    if (waiting) return;
    final next = !value;
    setState(() => waiting = true);
    try {
      final accepted = await widget.onSwitched(next);
      if (mounted && accepted != false) value = next;
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String? description = widget.description;
    if (widget.descriptionWithValue != null) {
      description = widget.descriptionWithValue!(value);
    }
    return AnimatedOpacity(
      duration: Duration(milliseconds: 300),
      opacity: waiting ? 0.5 : 1,
      child: SettingsContainer(
        isOutlined: widget.isOutlined,
        horizontalPadding: widget.horizontalPadding,
        backgroundColor: widget.backgroundColor,
        hasMoreOptionsIcon: widget.hasMoreOptionsIcon,
        enableBorderRadius: widget.enableBorderRadius,
        onLongPress: widget.onLongPress,
        onTap: widget.onTap ?? toggleSwitch,
        title: widget.title,
        description: description,
        afterWidget: Padding(
          padding: const EdgeInsetsDirectional.only(start: 5),
          child: PlatformSwitch(
            value: value,
            onTap: toggleSwitch,
          ),
        ),
        icon: widget.icon,
        verticalPadding: widget.verticalPadding,
        descriptionColor: widget.descriptionColor,
      ),
    );
  }
}

class PlatformSwitch extends StatelessWidget {
  final bool value;
  final Function onTap;

  PlatformSwitch({required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (getPlatform() == PlatformOS.isIOS) {
      return CupertinoSwitch(
        activeColor: Theme.of(context).colorScheme.primary,
        value: value,
        onChanged: (_) {
          onTap();
        },
      );
    } else {
      return Switch(
        activeColor: Theme.of(context).colorScheme.primary,
        value: value,
        onChanged: (_) {
          onTap();
        },
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );
    }
  }
}

class SettingsContainerOpenPage extends StatelessWidget {
  const SettingsContainerOpenPage({
    Key? key,
    required this.openPage,
    this.onClosed,
    this.onOpen,
    required this.title,
    this.description,
    this.icon,
    this.iconSize,
    this.iconScale,
    this.isOutlined,
    this.isOutlinedColumn,
    this.isWideOutlined,
    this.descriptionColor,
    this.afterWidget,
    this.backgroundColor,
    this.onTap,
  }) : super(key: key);

  final Widget openPage;
  final VoidCallback? onClosed;
  final VoidCallback? onOpen;
  final String title;
  final String? description;
  final IconData? icon;
  final double? iconSize;
  final double? iconScale;
  final bool? isOutlined;
  final bool? isOutlinedColumn;
  final bool? isWideOutlined;
  final Color? descriptionColor;
  final Widget? afterWidget;
  final Color? backgroundColor;
  final Function(VoidCallback openContainer)? onTap;

  @override
  Widget build(BuildContext context) {
    ColorScheme colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: isOutlined == false || isOutlined == null
          ? EdgeInsetsDirectional.zero
          : EdgeInsetsDirectional.only(top: 5, bottom: 5, start: 4, end: 4),
      child: OpenContainerNavigation(
        onClosed: onClosed,
        onOpen: onOpen,
        closedColor:
            backgroundColor ?? Theme.of(context).colorScheme.background,
        borderRadius: isOutlined == true
            ? 10
            : getIsFullScreen(context)
                ? 20
                : 0,
        button: (openContainer) {
          return SettingsContainer(
            title: title,
            description: description,
            icon: icon,
            iconSize: iconSize,
            iconScale: iconScale,
            backgroundColor: backgroundColor,
            onTap: onTap != null
                ? () => onTap!(openContainer)
                : () {
                    openContainer();
                    // Navigator.push(
                    //   context,
                    //   PageRouteBuilder(
                    //     transitionDuration: Duration(milliseconds: 500),
                    //     transitionsBuilder:
                    //         (context, animation, secondaryAnimation, child) {
                    //       return SharedAxisTransition(
                    //         animation: animation,
                    //         secondaryAnimation: secondaryAnimation,
                    //         transitionType: SharedAxisTransitionType.horizontal,
                    //         child: child,
                    //       );
                    //     },
                    //     pageBuilder: (context, animation, secondaryAnimation) {
                    //       return openPage;
                    //     },
                    //   ),
                    // );
                  },
            afterWidget: isOutlined ?? false
                ? SizedBox.shrink()
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (afterWidget != null) afterWidget!,
                      MoreChevron(
                          color: colorScheme.secondary,
                          size: isOutlined == true ? 20 : 30),
                    ],
                  ),
            isOutlined: isOutlined,
            isOutlinedColumn: isOutlinedColumn,
            isWideOutlined: isWideOutlined,
            descriptionColor: descriptionColor,
          );
        },
        openPage: openPage,
      ),
    );
  }
}

class MoreChevron extends StatelessWidget {
  const MoreChevron({
    super.key,
    required this.color,
    this.size,
  });
  final Color color;
  final double? size;
  @override
  Widget build(BuildContext context) {
    return Icon(
      appStateSettings["outlinedIcons"]
          ? Icons.chevron_right_outlined
          : Icons.chevron_right_rounded,
      size: size,
      color: color,
    );
  }
}

class SettingsContainerDropdown extends StatefulWidget {
  const SettingsContainerDropdown({
    Key? key,
    required this.title,
    this.description,
    this.icon,
    required this.initial,
    required this.items,
    required this.onChanged,
    this.getLabel,
    this.verticalPadding,
    this.enableBorderRadius = false,
    this.faintValues = const [],
    this.backgroundColor,
  }) : super(key: key);

  final String title;
  final String? description;
  final IconData? icon;
  final String initial;
  final List<String> items;
  final Function(String) onChanged;
  final Function(String)? getLabel;
  final double? verticalPadding;
  final bool enableBorderRadius;
  final List<String> faintValues;
  final Color? backgroundColor;

  @override
  State<SettingsContainerDropdown> createState() =>
      _SettingsContainerDropdownState();
}

class _SettingsContainerDropdownState extends State<SettingsContainerDropdown> {
  late GlobalKey<DropdownSelectState>? _dropdownKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return SettingsContainer(
      enableBorderRadius: widget.enableBorderRadius,
      verticalPadding: widget.verticalPadding,
      title: widget.title,
      description: widget.description,
      icon: widget.icon,
      backgroundColor: widget.backgroundColor,
      onTap: () {
        _dropdownKey?.currentState?.openDropdown();
      },
      stackTrailing: true,
      afterWidget: Padding(
        padding: EdgeInsetsDirectional.zero,
        child: DropdownSelect(
          key: _dropdownKey,
          compact: true,
          initial:
              widget.items.isNotEmpty && !widget.items.contains(widget.initial)
                  ? widget.items[0]
                  : widget.initial,
          items: widget.items,
          onChanged: widget.onChanged,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
          getLabel: widget.getLabel,
          faintValues: widget.faintValues,
        ),
      ),
    );
  }
}

class SettingsContainerOutlined extends StatelessWidget {
  const SettingsContainerOutlined({
    Key? key,
    required this.title,
    this.description,
    this.icon,
    this.afterWidget,
    this.onTap,
    this.onLongPress,
    this.verticalPadding,
    this.horizontalPadding,
    this.iconSize,
    this.iconScale,
    this.isExpanded = true,
    this.isOutlinedColumn,
    this.isWideOutlined,
  }) : super(key: key);

  final String title;
  final String? description;
  final IconData? icon;
  final Widget? afterWidget;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double? verticalPadding;
  final double? horizontalPadding;
  final double? iconSize;
  final double? iconScale;
  final bool isExpanded;
  final bool? isOutlinedColumn;
  final bool? isWideOutlined;

  @override
  Widget build(BuildContext context) {
    final menu = CentaventoMenuRow(
      label: title,
      details: description,
      onTap: onTap,
      onLongPress: onLongPress,
      icon: icon,
      iconSize: (iconSize ?? 20) * (iconScale ?? 1),
      horizontal: horizontalPadding ?? (isWideOutlined == true ? 14 : 10),
      vertical: verticalPadding ?? 10,
      frame: true,
      compact: isOutlinedColumn == true,
      trailing: afterWidget,
    );
    if (isExpanded) return menu;
    return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320), child: menu);
  }
}

class SettingsContainer extends StatelessWidget {
  const SettingsContainer({
    Key? key,
    required this.title,
    this.description,
    this.icon,
    this.afterWidget,
    this.stackTrailing = false,
    this.onTap,
    this.onLongPress,
    this.verticalPadding,
    this.horizontalPadding,
    this.iconSize,
    this.iconScale,
    this.isOutlined,
    this.isOutlinedColumn,
    this.enableBorderRadius = false,
    this.isWideOutlined,
    this.hasMoreOptionsIcon,
    this.descriptionColor,
    this.descriptionWidget,
    this.backgroundColor,
  }) : super(key: key);

  final String title;
  final String? description;
  final IconData? icon;
  final Widget? afterWidget;
  final bool stackTrailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double? verticalPadding;
  final double? horizontalPadding;
  final double? iconSize;
  final double? iconScale;
  final bool? isOutlined;
  final bool? isOutlinedColumn;
  final bool enableBorderRadius;
  final bool? isWideOutlined;
  final bool? hasMoreOptionsIcon;
  final Color? descriptionColor;
  final Widget? descriptionWidget;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return CentaventoMenuRow(
      label: title,
      details: description,
      detailWidget: descriptionWidget,
      descriptionColor: descriptionColor,
      onTap: onTap,
      onLongPress: onLongPress,
      icon: icon,
      iconSize: (iconSize ?? 20) * (iconScale ?? 1),
      horizontal: horizontalPadding ?? (isWideOutlined == true ? 14 : 12),
      vertical: verticalPadding ?? 10,
      frame: isOutlined == true,
      fill: backgroundColor,
      compact: isOutlinedColumn == true,
      stackTrailing: stackTrailing,
      trailing: hasMoreOptionsIcon == true
          ? Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.more_horiz_rounded, size: 18),
              if (afterWidget != null) afterWidget!,
            ])
          : afterWidget,
    );
  }
}

class SettingsHeader extends StatelessWidget {
  const SettingsHeader({
    Key? key,
    required this.title,
  }) : super(key: key);
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 18, 14, 7),
      child: Semantics(
        header: true,
        child: Text(title,
            style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary, fontWeight: FontWeight.w700)),
      ),
    );
  }
}
