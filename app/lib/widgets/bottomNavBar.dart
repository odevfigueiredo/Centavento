import 'package:budget/colors.dart';
import 'package:budget/lume/motion_preferences.dart';
import 'package:budget/struct/navBarIconsData.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/destinationDirectory.dart';
import 'package:budget/widgets/mobileNavigationSettings.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/openBottomSheet.dart' show getIsFullScreen;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class BottomNavBar extends StatefulWidget {
  const BottomNavBar({
    required this.onChanged,
    required this.currentNavigationStackedIndex,
    super.key,
  });

  final ValueChanged<int> onChanged;
  final int currentNavigationStackedIndex;

  @override
  State<BottomNavBar> createState() => BottomNavBarState();
}

class BottomNavBarState extends State<BottomNavBar> {
  void _select(int index) {
    if (index == widget.currentNavigationStackedIndex) {
      switch (index) {
        case 0:
          homePageStateKey.currentState?.scrollToTop();
        case 1:
          transactionsListPageStateKey.currentState?.scrollToTop();
        case 2:
          budgetsListPageStateKey.currentState?.scrollToTop();
        case 3:
          settingsPageStateKey.currentState?.scrollToTop();
        case 5:
          subscriptionsPageStateKey.currentState?.scrollToTop();
        case 7:
          walletDetailsAllSpendingPageStateKey.currentState?.scrollToTop();
        case 14:
          objectivesListPageStateKey.currentState?.scrollToTop();
        case 16:
          upcomingOverdueTransactionsStateKey.currentState?.scrollToTop();
        case 17:
          creditDebtTransactionsKey.currentState?.scrollToTop();
      }
    } else {
      widget.onChanged(index);
    }
    FocusScope.of(context).unfocus();
  }

  Future<void> _customize() async {
    HapticFeedback.selectionClick();
    await openMobileNavigationSettings(context);
  }

  @override
  Widget build(BuildContext context) {
    if (getIsFullScreen(context)) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final keys = mobileTabKeys();
    final showLabels = appStateSettings['lumeMobileTabLabels'] != false;
    final createMode = appStateSettings['lumeMobileCreateAction'];
    final showCreate = createMode != 'hidden';
    const glyphs = {
      'home': 'overview',
      'transactions': 'ledger',
      'budgets': 'budgets',
      'more': 'destinations',
    };

    final labelScale = MediaQuery.textScalerOf(context).scale(10.5);
    final width = MediaQuery.sizeOf(context).width;
    final destinationWidth = (width - (showCreate ? 64 : 8)) / keys.length;
    final stacked = keys.length >= 4 &&
        (destinationWidth < 49 ||
            (showLabels && destinationWidth < 68 && labelScale >= 13));
    final compact = destinationWidth < 93;
    final rowHeight = showLabels
        ? (44 + labelScale * (compact && !stacked ? 2.5 : 1.55))
            .clamp(60.0, 96.0)
        : 51.0;

    Widget destination(String key) {
      final item = navBarIconsData[key]!;
      final label = mobileNavigationLabel(context, key);
      final index = item.navigationIndexedStackIndex;
      final shortLabel = compact && key == 'transactions'
          ? navigationCopy(context, 'Extrato', 'Ledger')
          : item.labelShort?.tr() ?? label;
      return _MobileDestination(
        label: label,
        shortLabel: shortLabel,
        showLabel: showLabels,
        icon: item.iconData,
        glyph: glyphs[key],
        selected: widget.currentNavigationStackedIndex == index,
        onTap: () => _select(index),
        onLongPress: _customize,
      );
    }

    Widget row(Iterable<String> entries) =>
        Row(children: entries.map(destination).toList());

    final divider = Container(
      width: 1,
      height: 37,
      color: scheme.outlineVariant,
      margin: const EdgeInsetsDirectional.only(end: 5),
    );
    return Material(
      color: getBottomNavbarBackgroundColor(
        colorScheme: scheme,
        brightness: theme.brightness,
        lightDarkAccent: getColor(context, 'lightDarkAccent'),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          maintainBottomViewPadding: true,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(3, 4, 5, 4),
            child: SizedBox(
              height: stacked ? rowHeight * 2 + 1 : rowHeight,
              child: Row(
                children: [
                  Expanded(
                    child: stacked
                        ? Column(
                            children: [
                              Expanded(
                                  child:
                                      row(keys.take((keys.length + 1) ~/ 2))),
                              Divider(height: 1, color: scheme.outlineVariant),
                              Expanded(
                                  child:
                                      row(keys.skip((keys.length + 1) ~/ 2))),
                            ],
                          )
                        : row(keys),
                  ),
                  if (showCreate) ...[
                    divider,
                    SizedBox(
                      width: 48,
                      child:
                          _MobileCreateButton(opensMenu: createMode == 'menu'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileDestination extends StatelessWidget {
  const _MobileDestination({
    required this.label,
    required this.shortLabel,
    required this.showLabel,
    required this.icon,
    this.glyph,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  final String label;
  final String shortLabel;
  final bool showLabel;
  final IconData icon;
  final String? glyph;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            excludeFromSemantics: true,
            onTap: onTap,
            onLongPress: onLongPress,
            child: ExcludeSemantics(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: CentaventoMotion.effectsEnabled(context)
                        ? const Duration(milliseconds: 160)
                        : Duration.zero,
                    width: 48,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: selected
                          ? scheme.primary.withOpacity(.15)
                          : Colors.transparent,
                    ),
                    child: glyph != null
                        ? CentaventoGlyph(
                            name: glyph!,
                            fallback: icon,
                            size: 23,
                            color: color)
                        : Icon(icon, size: 23, color: color),
                  ),
                  if (showLabel) const SizedBox(height: 3),
                  if (showLabel)
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(
                          shortLabel,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: color,
                            fontSize: 10.5,
                            letterSpacing: 0,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileCreateButton extends StatelessWidget {
  const _MobileCreateButton({required this.opensMenu});

  final bool opensMenu;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = opensMenu
        ? navigationCopy(context, 'Criar itens', 'Create items')
        : 'add-transaction'.tr();
    void create() => openNavigationTransaction(context);
    void more() => openNavigationCreationMenu(context);
    final onTap = opensMenu ? more : create;
    final onLongPress = opensMenu ? create : more;
    return Semantics(
      label: label,
      button: true,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Center(
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: Material(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              excludeFromSemantics: true,
              onTap: onTap,
              onLongPress: onLongPress,
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: CentaventoGlyph(
                      name: 'new-entry',
                      fallback: Icons.add_rounded,
                      size: 24,
                      color: scheme.onPrimary),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
