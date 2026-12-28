import 'package:budget/lume/brand.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:flutter/material.dart';

// Only item editors use this palette. The Free app theme stays emerald.
final freePalette = List<(Color, String, String)>.unmodifiable(
    [brandPalette.first]);

bool canPickColor(Color? color) =>
    playAccess.plan.fullStyle ||
    color == null ||
    freePalette.any((entry) => entry.$1.value == color.value);

Future<void> showStylePlans(BuildContext context) => showPlans(context,
    'O Plus libera cores, ícones, emojis, tipografia e estilos de painel.');

// Recheck when saving a draft after a change in entitlement. Existing values
// may be kept when renaming or editing an imported item, even above the quota.
bool allowStyleChanges(
  BuildContext context, {
  Color? color,
  String? image,
  String? emoji,
  Color? previousColor,
  String? previousImage,
  String? previousEmoji,
}) {
  if (playAccess.plan.fullStyle) return true;
  if ((color?.value != previousColor?.value && !canPickColor(color)) ||
      (emoji != previousEmoji && emoji?.isNotEmpty == true) ||
      (image != previousImage && isColoredCategoryIcon(image))) {
    showStylePlans(context);
    return false;
  }
  return true;
}
