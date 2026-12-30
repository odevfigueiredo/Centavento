import 'package:budget/lume/play_access.dart' show appearanceValue;
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:flutter/material.dart';

class PlanningOverview extends StatelessWidget {
  const PlanningOverview({
    required this.glyph,
    required this.icon,
    required this.title,
    required this.description,
    this.status,
    this.titleFirst = false,
    required this.createLabel,
    required this.manageLabel,
    required this.onCreate,
    required this.onManage,
    super.key,
  });

  final String glyph;
  final IconData icon;
  final String title;
  final String description;
  final String? status;
  final bool titleFirst;
  final String createLabel;
  final String manageLabel;
  final VoidCallback onCreate;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final actions = Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        FilledButton.icon(
          onPressed: onCreate,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(createLabel, textAlign: TextAlign.center),
        ),
        TextButton.icon(
          onPressed: onManage,
          icon: const Icon(Icons.tune_rounded, size: 18),
          label: Text(manageLabel, textAlign: TextAlign.center),
        ),
      ],
    );
    final heading = Semantics(
      header: true,
      child: Text(title, style: theme.textTheme.headlineMedium),
    );
    final badge = CentaventoIconBadge(
      size: 38,
      color: colors.primary,
      child: CentaventoGlyph(
        name: glyph,
        fallback: icon,
        size: 23,
        color: colors.primary,
      ),
    );
    final statusWidget = status == null
        ? null
        : Text(status!,
            style: theme.textTheme.labelLarge?.copyWith(color: colors.primary));
    final introduction = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            badge,
            if (titleFirst) heading else if (statusWidget != null) statusWidget,
          ],
        ),
        if (!titleFirst) ...[
          const SizedBox(height: 12),
          heading,
        ],
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Text(
            description,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ),
        if (titleFirst && statusWidget != null) ...[
          const SizedBox(height: 9),
          statusWidget,
        ],
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 760 &&
                MediaQuery.textScalerOf(context).scale(16) <= 20;
            return wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: introduction),
                      const SizedBox(width: 20),
                      actions,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      introduction,
                      const SizedBox(height: 12),
                      actions,
                    ],
                  );
          },
        ),
      ),
    );
  }
}

class PlanningItem extends StatelessWidget {
  const PlanningItem({
    required this.title,
    required this.leading,
    required this.subtitle,
    required this.body,
    this.trailing,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  final String title;
  final Widget leading;
  final String subtitle;
  final Widget body;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 19;
    final corner =
        (appearanceValue(appStateSettings,'lumeRadius') as num? ?? 18).clamp(0, 36).toDouble();
    final radius = BorderRadius.circular(corner);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(15, 13, 12, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  leading,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: largeText ? null : 2,
                          overflow: largeText
                              ? TextOverflow.clip
                              : TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
              const SizedBox(height: 14),
              body,
            ],
          ),
        ),
      ),
    );
  }
}

class PlanningProgress extends StatelessWidget {
  const PlanningProgress({
    required this.value,
    required this.label,
    required this.color,
    super.key,
  });

  final double value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LinearProgressIndicator(
      value: value.isFinite ? value.clamp(0, 1).toDouble() : 0,
      minHeight: 5,
      color: color,
      backgroundColor: scheme.outlineVariant,
      borderRadius: BorderRadius.circular(2),
      semanticsLabel: label,
    );
  }
}
