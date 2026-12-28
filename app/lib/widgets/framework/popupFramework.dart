import 'package:budget/functions.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:flutter/material.dart';

class PopupFramework extends StatelessWidget {
  PopupFramework({
    Key? key,
    required this.child,
    this.title,
    this.subtitle,
    this.customSubtitleWidget,
    this.hasPadding = true,
    this.underTitleSpace = true,
    this.aboveTitleSpace = true,
    this.bottomSafeAreaExtraPadding = true,
    this.showCloseButton = false,
    this.icon,
    this.outsideExtraWidget,
  }) : super(key: key);
  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? customSubtitleWidget;
  final bool hasPadding;
  final bool underTitleSpace;
  final bool aboveTitleSpace;
  final bool bottomSafeAreaExtraPadding;
  final bool showCloseButton;
  final Widget? icon;
  final Widget? outsideExtraWidget;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasTitle =
        title != null || subtitle != null || customSubtitleWidget != null;
    final close = getIsFullScreen(context) || showCloseButton;
    return ColoredBox(
      color: getPopupBackgroundColor(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasTitle || close || icon != null || outsideExtraWidget != null)
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                18,
                aboveTitleSpace ? 14 : 4,
                12,
                0,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (icon != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: icon,
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (title != null)
                          Semantics(
                            header: true,
                            child: Text(title!,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.4,
                                )),
                          ),
                        if (customSubtitleWidget != null)
                          customSubtitleWidget!
                        else if (subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              subtitle!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (outsideExtraWidget != null) outsideExtraWidget!,
                  if (close)
                    IconButton(
                      tooltip:
                          MaterialLocalizations.of(context).closeButtonTooltip,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => popRoute(context),
                    ),
                ],
              ),
            ),
          if (hasTitle && underTitleSpace)
            Divider(
                height: 24,
                indent: 18,
                endIndent: 18,
                color: theme.colorScheme.outlineVariant)
          else if (underTitleSpace)
            const SizedBox(height: 14),
          Padding(
            padding: hasPadding
                ? const EdgeInsetsDirectional.symmetric(horizontal: 18)
                : EdgeInsetsDirectional.zero,
            child: child,
          ),
          SizedBox(
            height: bottomSafeAreaExtraPadding
                ? MediaQuery.paddingOf(context)
                        .bottom
                        .clamp(16.0, 42.0)
                        .toDouble() +
                    8
                : 8,
          ),
        ],
      ),
    );
  }
}

class OutsideExtraWidgetIconButton extends StatelessWidget {
  const OutsideExtraWidgetIconButton({
    required this.iconData,
    this.customIconWidget,
    required this.onPressed,
    super.key,
  });
  final IconData? iconData;
  final Widget? customIconWidget;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      iconSize: 25,
      padding: EdgeInsetsDirectional.all(
          getPlatform() == PlatformOS.isIOS ? 15 : 20),
      icon: customIconWidget ?? Icon(iconData),
      onPressed: onPressed,
    );
  }
}
