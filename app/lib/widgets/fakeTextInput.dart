import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:flutter/material.dart';

class FakeTextInput extends StatelessWidget {
  const FakeTextInput({
    Key? key,
    required this.onTap,
    required this.icon,
    this.label = "",
    this.EdgeInsetsDirectionalVertical = 13,
    this.backgroundColor,
    this.content,
  }) : super(key: key);

  final VoidCallback onTap;
  final String label;
  final IconData icon;
  final double EdgeInsetsDirectionalVertical;
  final Color? backgroundColor;
  final String? content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = centaventoInputRadius(context);
    final selected = content?.trim().isNotEmpty == true;
    return Semantics(
      button: true,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: radius,
        ),
        child: Tappable(
          onTap: onTap,
          color: backgroundColor ?? scheme.surfaceContainerLow,
          customBorderRadius: radius,
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
                14,
                EdgeInsetsDirectionalVertical,
                14,
                EdgeInsetsDirectionalVertical),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    selected ? content! : label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color:
                          selected ? scheme.onSurface : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Icon(icon, color: scheme.primary, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
