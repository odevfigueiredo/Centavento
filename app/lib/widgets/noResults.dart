import 'package:budget/widgets/centaventoLogo.dart';
import 'package:flutter/material.dart';

/// A compact mark and a readable message, even inside narrow picker sheets.
class NoResults extends StatelessWidget {
  const NoResults({
    super.key,
    required this.message,
    this.tintColor,
    this.padding,
    this.noSearchResultsVariation = false,
  });

  final String message;
  final Color? tintColor;
  final EdgeInsetsDirectional? padding;
  final bool noSearchResultsVariation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = tintColor ?? colors.primary;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding:
              padding ?? const EdgeInsetsDirectional.fromSTEB(18, 26, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    color: ink.withOpacity(0.09),
                    border: Border.all(color: ink.withOpacity(0.22)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: noSearchResultsVariation
                        ? Icon(Icons.search_off_rounded, color: ink, size: 36)
                        : CentaventoLogo(size: 36, color: ink),
                  ),
                ),
              ),
              const SizedBox(height: 15),
              Text(message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(height: 1.4, color: colors.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}
