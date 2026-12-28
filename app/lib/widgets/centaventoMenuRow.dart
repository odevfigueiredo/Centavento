import 'package:budget/lume/play_access.dart' show appearanceValue;
import 'package:budget/struct/settings.dart';
import 'package:flutter/material.dart';

/// Shared menu surface for preferences, selectors and editor actions.
class CentaventoMenuRow extends StatelessWidget {
  const CentaventoMenuRow({
    super.key,
    required this.label,
    this.details,
    this.icon,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.selected,
    this.accent,
    this.fill,
    this.frame = false,
    this.iconSize = 19,
    this.compact = false,
    this.vertical = 10,
    this.horizontal = 14,
    this.stackTrailing = false,
    this.descriptionColor,
    this.labelFont,
    this.detailWidget,
  });

  final String label;
  final String? details;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool? selected;
  final bool frame, compact, stackTrailing;
  final Color? accent, fill, descriptionColor;
  final double iconSize, vertical, horizontal;
  final String? labelFont;
  final Widget? detailWidget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tone = accent ?? scheme.primary;
    final active = selected == true;
    final radius = ((appearanceValue(appStateSettings,'lumeRadius') as num?)?.toDouble() ?? 16)
        .clamp(0.0, 16.0)
        .toDouble();
    final labels = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(label,
            textAlign: compact ? TextAlign.center : TextAlign.start,
            style: theme.textTheme.titleSmall?.copyWith(
              fontFamily: labelFont,
              color: scheme.onSurface,
              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            )),
        if (detailWidget != null) detailWidget!,
        if (details?.trim().isNotEmpty == true)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(details!,
                style: theme.textTheme.bodySmall?.copyWith(
                    height: 1.35,
                    color: descriptionColor ?? scheme.onSurfaceVariant)),
          ),
      ],
    );
    final badge = icon == null
        ? null
        : Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tone.withOpacity(active ? .18 : .09),
              borderRadius: BorderRadius.circular(radius * .7),
            ),
            child: Icon(icon,
                size: iconSize.clamp(15.0, 24.0).toDouble(), color: tone),
          );
    return Semantics(
      button: onTap == null ? null : true,
      selected: selected,
      child: Material(
        color: active
            ? tone.withOpacity(.10)
            : fill ?? (frame ? scheme.surfaceContainerLow : Colors.transparent),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: frame || active
              ? BorderSide(
                  color: active ? tone.withOpacity(.42) : scheme.outlineVariant)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          hoverColor: tone.withOpacity(.07),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: horizontal, vertical: vertical),
              child: LayoutBuilder(builder: (context, box) {
                final stack = trailing != null &&
                    (compact ||
                        stackTrailing ||
                        box.maxWidth < 220 ||
                        MediaQuery.textScalerOf(context).scale(14) > 21);
                if (compact) {
                  return Column(mainAxisSize: MainAxisSize.min, children: [
                    if (badge != null) ...[badge, const SizedBox(height: 8)],
                    labels,
                    if (trailing != null) trailing!,
                  ]);
                }
                final line = Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (badge != null) ...[badge, const SizedBox(width: 12)],
                    Expanded(child: labels),
                    if (!stack && trailing != null) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints:
                            BoxConstraints(maxWidth: box.maxWidth * .44),
                        child: trailing!,
                      ),
                    ],
                  ],
                );
                if (!stack) return line;
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      line,
                      const SizedBox(height: 6),
                      Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: trailing),
                    ]);
              }),
            ),
          ),
        ),
      ),
    );
  }
}
