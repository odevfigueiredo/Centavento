import 'package:flutter/material.dart';

const centaventoGreen = Color(0xFF18D78B);
const centaventoAccentHex = '0xff18d78b';

// Android resolves the launcher icon from compiled resources. Keep these
// names stable across upgrades, even if a color leaves the picker.
const brandPalette = [
  (centaventoGreen, 'Esmeralda', 'Emerald'),
  (Color(0xFF5EE5B0), 'Menta', 'Mint'),
  (Color(0xFF61D9F4), 'Ciano', 'Cyan'),
  (Color(0xFF92BBFF), 'Azul', 'Blue'),
  (Color(0xFFB9A2FF), 'Lavanda', 'Lavender'),
  (Color(0xFF944BFF), 'Violeta', 'Violet'),
  (Color(0xFFFF8D9E), 'Coral', 'Coral'),
  (Color(0xFFFFB870), 'Âmbar', 'Amber'),
  (Color(0xFFE3C58A), 'Champanhe', 'Gold'),
  (Color(0xFFB7C8D9), 'Cinza', 'Silver'),
];

(Color, String, String) launcherVariant(Color color) {
  final target = HSLColor.fromColor(color);
  if (target.saturation < .12) return brandPalette.last;
  double distance(Color swatch) {
    final hsl = HSLColor.fromColor(swatch);
    final angle = (hsl.hue - target.hue).abs();
    final hue = (angle > 180 ? 360 - angle : angle) / 45;
    final lightness = hsl.lightness - target.lightness;
    final saturation = hsl.saturation - target.saturation;
    return hue * hue + lightness * lightness + .12 * saturation * saturation;
  }

  return brandPalette
      .reduce((a, b) => distance(a.$1) <= distance(b.$1) ? a : b);
}
