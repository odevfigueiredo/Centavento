import 'package:budget/lume/play_access.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart';
import 'package:system_theme/system_theme.dart';

//import 'package:budget/colors.dart';
//getColor(context, "lightDarkAccent")

Color getColor(BuildContext context, String colorName) {
  return Theme.of(context).extension<AppColors>()?.colors[colorName] ??
      Colors.red;
}

TextStyle? financialAmountStyle(BuildContext context,
    {required double fontSize, Color? color}) {
  return Theme.of(context).textTheme.titleLarge?.copyWith(
        color: color,
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
        letterSpacing: 0,
        height: 1.08,
      );
}

AppColors getAppColors(
    {required Brightness brightness,
    required ThemeData themeData,
    required Color accentColor}) {
  if (brightness == Brightness.dark &&
      (!playAccess.plan.fullStyle || appStateSettings['lumeAmoled'] == true)) {
    final scheme = themeData.colorScheme;
    final surface = scheme.surface;
    return AppColors(colors: {
      'white': Colors.black,
      'black': scheme.onSurface,
      'textLight': scheme.onSurfaceVariant,
      'lightDarkAccent': surface,
      'lightDarkAccentHeavyLight': surface,
      'canvasContainer': surface,
      'lightDarkAccentHeavy': const Color(0xFF1B2420),
      'shadowColor': Colors.transparent,
      'shadowColorLight': Colors.transparent,
      'unPaidUpcoming': const Color(0xFF80D8ED),
      'unPaidOverdue': const Color(0xFFB3A6FF),
      'incomeAmount':
          _financialColor('lumeIncomeColor', const Color(0xFF5EE5B0), surface),
      'expenseAmount':
          _financialColor('lumeExpenseColor', const Color(0xFFFF8D9E), surface),
      'warningOrange': const Color(0xFFFFC17A),
      'starYellow': const Color(0xFFFFDD7A),
      'dividerColor': scheme.outlineVariant,
      'standardContainerColor': surface,
    });
  }
  Color lightDarkAccentHeavyLight = brightness == Brightness.light
      ? (playAccess.plan.fullStyle &&
                  appStateSettings["accentSystemColor"] == true) &&
              appStateSettings["materialYou"] &&
              appStateSettings["batterySaver"] == false
          ? lightenPastel(
              themeData.colorScheme.primary,
              amount: 0.96,
            )
          : appStateSettings["materialYou"]
              ? (appStateSettings["batterySaver"]
                  ? lightenPastel(accentColor, amount: 0.8)
                  : lightenPastel(accentColor, amount: 0.92))
              : (appStateSettings["batterySaver"]
                  ? Color(0xFFF3F3F3)
                  : Color(0xFFFFFFFF))
      : (playAccess.plan.fullStyle &&
                  appStateSettings["accentSystemColor"] == true) &&
              appStateSettings["materialYou"] &&
              appStateSettings["batterySaver"] == false
          ? darkenPastel(
              themeData.colorScheme.primary,
              amount: 0.85,
            )
          : appStateSettings["materialYou"]
              ? darkenPastel(accentColor, amount: 0.8)
              : Color(0xFF242424);
  return brightness == Brightness.light
      ? AppColors(
          colors: {
            "white": Colors.white,
            "black": Colors.black,
            "textLight": appStateSettings["increaseTextContrast"]
                ? Colors.black.withOpacity(0.7)
                : appStateSettings["materialYou"]
                    ? Colors.black.withOpacity(0.4)
                    : Color(0xFF888888),
            "lightDarkAccent": appStateSettings["materialYou"]
                ? lightenPastel(accentColor, amount: 0.6)
                : Color(0xFFF7F7F7),
            "lightDarkAccentHeavyLight": lightDarkAccentHeavyLight,
            "canvasContainer": const Color(0xFFEBEBEB),
            "lightDarkAccentHeavy": Color(0xFFEBEBEB),
            "shadowColor": const Color(0x655A5A5A),
            "shadowColorLight": const Color(0x2D5A5A5A),
            "unPaidUpcoming": Color(0xFF58A4C2),
            "unPaidOverdue": Color(0xFF6577E0),
            "incomeAmount": _financialColor("lumeIncomeColor",
                const Color(0xFF59A849), themeData.colorScheme.surface),
            "expenseAmount": _financialColor("lumeExpenseColor",
                const Color(0xFFCA5A5A), themeData.colorScheme.surface),
            "warningOrange": Color(0xFFCA995A),
            "starYellow": Color(0xFFFFD723),
            "dividerColor": appStateSettings["materialYou"]
                ? Color(0x0F000000)
                : Color(0xFFF0F0F0),
            "standardContainerColor": getPlatform() == PlatformOS.isIOS
                ? themeData.colorScheme.background
                : appStateSettings["materialYou"]
                    ? lightenPastel(
                        themeData.colorScheme.secondaryContainer,
                        amount: 0.3,
                      )
                    : lightDarkAccentHeavyLight,
          },
        )
      : AppColors(
          colors: {
            "white": Colors.black,
            "black": Colors.white,
            "textLight": appStateSettings["increaseTextContrast"]
                ? Colors.white.withOpacity(0.65)
                : appStateSettings["materialYou"]
                    ? Colors.white.withOpacity(0.25)
                    : Color(0xFF494949),
            "lightDarkAccent": appStateSettings["materialYou"]
                ? darkenPastel(accentColor, amount: 0.83)
                : Color(0xFF161616),
            "lightDarkAccentHeavyLight": lightDarkAccentHeavyLight,
            "canvasContainer": const Color(0xFF242424),
            "lightDarkAccentHeavy": const Color(0xFF444444),
            "shadowColor": const Color(0x69BDBDBD),
            "shadowColorLight": appStateSettings["materialYou"]
                ? Colors.transparent
                : Color(0x28747474),
            "unPaidUpcoming": Color(0xFF7DB6CC),
            "unPaidOverdue": Color(0xFF8395FF),
            "incomeAmount": _financialColor("lumeIncomeColor",
                const Color(0xFF62CA77), themeData.colorScheme.surface),
            "expenseAmount": _financialColor("lumeExpenseColor",
                const Color(0xFFDA7272), themeData.colorScheme.surface),
            "warningOrange": Color(0xFFDA9C72),
            "starYellow": Colors.yellow,
            "dividerColor": appStateSettings["materialYou"]
                ? Color(0x13FFFFFF)
                : Color(0x6F363636),
            "standardContainerColor": getPlatform() == PlatformOS.isIOS
                ? themeData.colorScheme.background
                : appStateSettings["materialYou"]
                    ? darkenPastel(
                        themeData.colorScheme.secondaryContainer,
                        amount: 0.6,
                      )
                    : lightDarkAccentHeavyLight,
          },
        );
}

double _contrastRatio(Color first, Color second) {
  final firstLuminance = first.computeLuminance();
  final secondLuminance = second.computeLuminance();
  if (firstLuminance >= secondLuminance) {
    return (firstLuminance + .05) / (secondLuminance + .05);
  }
  return (secondLuminance + .05) / (firstLuminance + .05);
}

Color _contrastingText(Color background) =>
    _contrastRatio(Colors.white, background) >
            _contrastRatio(Colors.black, background)
        ? Colors.white
        : Colors.black;

Color readableForeground(Color color, Color background, double minimum) {
  final foreground = color.withAlpha(255);
  if (_contrastRatio(foreground, background) >= minimum) return foreground;
  final target = _contrastingText(background);
  if (_contrastRatio(target, background) < minimum) return target;

  var lower = 0.0;
  var upper = 1.0;
  for (var step = 0; step < 12; step++) {
    final middle = (lower + upper) / 2;
    final candidate = Color.lerp(foreground, target, middle)!;
    if (_contrastRatio(candidate, background) < minimum) {
      lower = middle;
    } else {
      upper = middle;
    }
  }
  return Color.lerp(foreground, target, upper)!;
}

Color categoryIdentityColor(String categoryPk, String? storedColor) {
  final hex = storedColor?.trim().replaceFirst(_hexPrefix, '') ?? '';
  if (hex.length == 6 || hex.length == 8) {
    final configured = int.tryParse(hex, radix: 16);
    if (configured != null && configured >= 0) {
      return Color(configured | 0xff000000);
    }
  }

  var hash = 0;
  for (final unit in categoryPk.codeUnits) {
    hash = (hash * 31 + unit) % 997;
  }
  // Spread adjacent identifiers around the hue wheel.
  final hue = (hash * 137.508) % 360;
  return HSLColor.fromAHSL(1, hue, .74, .52).toColor();
}

final _hexPrefix = RegExp(r'^(#|0x)', caseSensitive: false);

Color _financialColor(String setting, Color fallback, Color background) =>
    readableForeground(
      playAccess.plan.fullStyle
          ? HexColor(appStateSettings[setting] as String?,
              defaultColor: fallback)
          : fallback,
      background,
      appStateSettings['increaseTextContrast'] == true ? 7 : 4.5,
    );

// Ensure you specify a shade, otherwise type will be of MaterialColor which can't be compared
// when using in other widgets, such as the Color Picker
extension ColorsDefined on ColorScheme {
  Color get selectableColorRed => Colors.red.shade400;
  Color get selectableColorGreen => Colors.green.shade400;
  Color get selectableColorBlue => Colors.blue.shade400;
  Color get selectableColorPurple => Colors.purple.shade400;
  Color get selectableColorOrange => Colors.orange.shade400;
  Color get selectableColorBlueGrey => Colors.blueGrey.shade400;
  Color get selectableColorYellow => Colors.yellow.shade400;
  Color get selectableColorAqua => Colors.teal.shade400;
  Color get selectableColorInidigo => Colors.indigo.shade500;
  Color get selectableColorGrey => Colors.grey.shade400;
  Color get selectableColorBrown => Colors.brown.shade400;
  Color get selectableColorDeepPurple => Colors.deepPurple.shade400;
  Color get selectableColorDeepOrange => Colors.deepOrange.shade400;
  Color get selectableColorCyan => Colors.cyan.shade400;
}

class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.colors,
  });

  final Map<String, Color?> colors;

  @override
  AppColors copyWith({Map<String, Color?>? colors}) {
    return AppColors(
      colors: colors ?? this.colors,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) {
      return this;
    }

    final Map<String, Color?> lerpColors = {};
    colors.forEach((key, value) {
      lerpColors[key] = Color.lerp(colors[key], other.colors[key], t);
    });

    return AppColors(
      colors: lerpColors,
    );
  }
}

Color darken(Color color, [double amount = .1]) {
  assert(amount >= 0 && amount <= 1);

  final hsl = HSLColor.fromColor(color);
  final hslDark = hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0));

  return hslDark.toColor();
}

Color lighten(Color color, [double amount = .1]) {
  assert(amount >= 0 && amount <= 1);

  final hsl = HSLColor.fromColor(color);
  final hslLight = hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0));

  return hslLight.toColor();
}

Color lightenPastel(Color color, {double amount = 0.1}) {
  return Color.alphaBlend(
    Colors.white.withOpacity(amount),
    color,
  );
}

Color darkenPastel(Color color, {double amount = 0.1}) {
  return Color.alphaBlend(
    Colors.black.withOpacity(amount),
    color,
  );
}

Color blend(Color colorToBlend, Color baseColor, {double amount = 0.1}) {
  return Color.alphaBlend(
    baseColor.withOpacity(amount),
    colorToBlend,
  );
}

Color dynamicPastel(
  BuildContext context,
  Color color, {
  double amount = 0.1,
  bool inverse = false,
  double? amountLight,
  double? amountDark,
}) {
  if (amountLight == null) {
    amountLight = amount;
  }
  if (amountDark == null) {
    amountDark = amount;
  }
  if (amountLight > 1) {
    amountLight = 1;
  }
  if (amountDark > 1) {
    amountDark = 1;
  }
  if (amount > 1) {
    amount = 1;
  }
  if (inverse) {
    if (Theme.of(context).brightness == Brightness.light) {
      return darkenPastel(color, amount: amountDark);
    } else {
      return lightenPastel(color, amount: amountLight);
    }
  } else {
    if (Theme.of(context).brightness == Brightness.light) {
      return lightenPastel(color, amount: amountLight);
    } else {
      return darkenPastel(color, amount: amountDark);
    }
  }
}

class HexColor extends Color {
  static int _getColorFromHex(String? hexColor, Color? defaultColor, context) {
    try {
      if (hexColor == null) {
        if (defaultColor == null) {
          return Colors.grey.value;
        } else {
          return defaultColor.value;
        }
      }
      hexColor = hexColor.replaceAll("#", "");
      hexColor = hexColor.replaceAll("0x", "");
      if (hexColor.length == 6) {
        hexColor = "FF" + hexColor;
      }
      return int.parse(hexColor, radix: 16);
    } catch (e) {
      return Colors.grey.value;
    }
  }

  HexColor(final String? hexColor, {final Color? defaultColor})
      : super(_getColorFromHex(hexColor, defaultColor, context));
}

String? toHexString(Color? color) {
  if (color == null) {
    return null;
  }
  String valueString = color.value.toRadixString(16);
  return "0x" + valueString;
}

List<Color> selectableColors(context) {
  return [
    Theme.of(context).colorScheme.selectableColorGreen,
    Theme.of(context).colorScheme.selectableColorAqua,
    Theme.of(context).colorScheme.selectableColorCyan,
    Theme.of(context).colorScheme.selectableColorBlue,
    Theme.of(context).colorScheme.selectableColorInidigo,
    Theme.of(context).colorScheme.selectableColorDeepPurple,
    Theme.of(context).colorScheme.selectableColorPurple,
    Theme.of(context).colorScheme.selectableColorRed,
    Theme.of(context).colorScheme.selectableColorOrange,
    Theme.of(context).colorScheme.selectableColorYellow,
    Theme.of(context).colorScheme.selectableColorDeepOrange,
    Theme.of(context).colorScheme.selectableColorBrown,
    Theme.of(context).colorScheme.selectableColorGrey,
    Theme.of(context).colorScheme.selectableColorBlueGrey,
  ];
}

List<Color> selectableAccentColors(context) {
  return [
    Theme.of(context).colorScheme.selectableColorGreen,
    Theme.of(context).colorScheme.selectableColorCyan,
    Theme.of(context).colorScheme.selectableColorBlue,
    Theme.of(context).colorScheme.selectableColorInidigo,
    Theme.of(context).colorScheme.selectableColorDeepPurple,
    Theme.of(context).colorScheme.selectableColorPurple,
    Theme.of(context).colorScheme.selectableColorRed,
    Theme.of(context).colorScheme.selectableColorOrange,
    Theme.of(context).colorScheme.selectableColorYellow,
  ];
}

const ColorFilter greyScale = ColorFilter.matrix(<double>[
  0.2126,
  0.7152,
  0.0722,
  0,
  0,
  0.2126,
  0.7152,
  0.0722,
  0,
  0,
  0.2126,
  0.7152,
  0.0722,
  0,
  0,
  0,
  0,
  0,
  1,
  0,
]);

Future<String?> getAccentColorSystemString() async {
  if (supportsSystemColor() &&
      (playAccess.plan.fullStyle &&
          appStateSettings["accentSystemColor"] == true)) {
    SystemTheme.fallbackColor = Colors.blue;
    await SystemTheme.accentColor.load();
    Color accentColor = SystemTheme.accentColor.accent;
    if (accentColor.toString() == "Color(0xff80cbc4)") {
      // A default cyan color returned from an unsupported accent color Samsung device
      return null;
    }
    print("System color loaded");
    return toHexString(accentColor);
  } else {
    return null;
  }
}

Future<bool> systemColorByDefault() async {
  if (getPlatform() == PlatformOS.isAndroid) {
    if (supportsSystemColor()) {
      int? androidVersion = await getAndroidVersion();
      print("Android version: " + androidVersion.toString());
      if (androidVersion != null && androidVersion >= 12) {
        return true;
      }
    }
    return false;
  }
  return supportsSystemColor();
}

bool supportsSystemColor() {
  return defaultTargetPlatform.supportsAccentColor &&
      kIsWeb != true &&
      getPlatform() != PlatformOS.isIOS;
}

bool isGrayScale(Color color, {int threshold = 10}) {
  int red = color.red;
  int green = color.green;
  int blue = color.blue;

  return (red - green).abs() <= threshold &&
      (red - blue).abs() <= threshold &&
      (green - blue).abs() <= threshold;
}

ColorScheme getColorScheme(Brightness brightness) {
  final scheme = _baseScheme(brightness);
  if (brightness == Brightness.dark &&
      (!playAccess.plan.fullStyle || appStateSettings['lumeAmoled'] == true)) {
    return scheme;
  }
  final seed = getSettingConstants(appStateSettings)['accentColor'] as Color;
  final primary = readableForeground(seed, scheme.surfaceContainerHigh,
      appStateSettings['increaseTextContrast'] == true ? 7 : 4.5);
  final container = Color.alphaBlend(primary.withOpacity(.13), scheme.surface);
  return scheme.copyWith(
    primary: primary,
    onPrimary: _contrastingText(primary),
    primaryContainer: container,
    onPrimaryContainer: readableForeground(primary, container, 4.5),
    surfaceTint: primary,
  );
}

ColorScheme _baseScheme(Brightness brightness) {
  if (brightness == Brightness.dark &&
      (!playAccess.plan.fullStyle || appStateSettings['lumeAmoled'] == true)) {
    return _amoledColorScheme(
        getSettingConstants(appStateSettings)['accentColor'] as Color);
  }
  if (isGrayScale(
    getSettingConstants(appStateSettings)["accentColor"],
    threshold: 15,
  )) {
    return getGrayScaleColorScheme(brightness);
  }
  if (brightness == Brightness.light) {
    return ColorScheme.fromSeed(
      seedColor: getSettingConstants(appStateSettings)["accentColor"],
      brightness: Brightness.light,
      background: appStateSettings["materialYou"]
          ? lightenPastel(getSettingConstants(appStateSettings)["accentColor"],
              amount: 0.91)
          : Colors.white,
    );
  } else {
    return ColorScheme.fromSeed(
      seedColor: getSettingConstants(appStateSettings)["accentColor"],
      brightness: Brightness.dark,
      background: appStateSettings["forceFullDarkBackground"] == true
          ? Colors.black
          : appStateSettings["materialYou"]
              ? darkenPastel(
                  getSettingConstants(appStateSettings)["accentColor"],
                  amount: 0.92)
              : const Color(0xFF121212),
    );
  }
}

ColorScheme _amoledColorScheme(Color accent) {
  final tone =
      playAccess.plan.fullStyle ? appStateSettings['lumeCardTone'] : 'graphite';
  final surface = switch (tone) {
    'pure' => Colors.black,
    'tinted' => Color.alphaBlend(accent.withOpacity(.075), Colors.black),
    _ => const Color(0xFF111415),
  };
  final raised = tone == 'pure'
      ? Colors.black
      : Color.alphaBlend(Colors.white.withOpacity(.035), surface);
  final highContrast = appStateSettings['increaseTextContrast'] == true;
  final primary = readableForeground(accent, raised, highContrast ? 7 : 4.5);
  final text = highContrast ? Colors.white : const Color(0xFFF3F6F5);
  final supportingText =
      highContrast ? const Color(0xFFE3DED8) : const Color(0xFFBAC3C0);
  final emphasis = tone == 'pure'
      ? Colors.black
      : Color.alphaBlend(primary.withOpacity(.10), raised);
  return ColorScheme.fromSeed(seedColor: primary, brightness: Brightness.dark)
      .copyWith(
    primary: primary,
    onPrimary: _contrastingText(primary),
    primaryContainer: emphasis,
    onPrimaryContainer: readableForeground(primary, emphasis, 4.5),
    background: Colors.black,
    onBackground: text,
    surface: surface,
    onSurface: text,
    surfaceVariant: raised,
    onSurfaceVariant: supportingText,
    surfaceDim: Colors.black,
    surfaceBright: raised,
    surfaceContainerLowest: Colors.black,
    surfaceContainerLow: surface,
    surfaceContainer: surface,
    surfaceContainerHigh: raised,
    surfaceContainerHighest: raised,
    surfaceTint: Colors.transparent,
    outline: highContrast ? const Color(0xFFB3AAA5) : const Color(0xFF827B7A),
    outlineVariant:
        highContrast ? const Color(0xFF746D6A) : const Color(0xFF303736),
  );
}

ColorScheme getGrayScaleColorScheme(Brightness brightness) {
  if (brightness == Brightness.light) {
    return ColorScheme(
      brightness: Brightness.light,
      primary: Colors.blueGrey[700]!,
      onPrimary: Colors.white,
      primaryContainer: Colors.blueGrey[300]!,
      onPrimaryContainer: Colors.black,
      secondary: Colors.blueGrey[800]!,
      onSecondary: Colors.white,
      secondaryContainer: Colors.blueGrey[100]!,
      onSecondaryContainer: Colors.black,
      tertiary: Colors.blueGrey[500]!,
      onTertiary: Colors.white,
      tertiaryContainer: Colors.teal[100],
      onTertiaryContainer: Colors.blueGrey[900]!,
      error: Colors.red[700]!,
      onError: Colors.white,
      errorContainer: Colors.red[100],
      onErrorContainer: Colors.black,
      surface: Colors.grey[200]!,
      onSurface: Colors.black,
      background:
          appStateSettings["materialYou"] ? Colors.blueGrey[50]! : Colors.white,
      onBackground: Colors.black,
      surfaceVariant: Colors.grey[100]!,
      onSurfaceVariant: Colors.black,
      outline: Colors.grey[500]!,
      outlineVariant: Colors.grey[400],
      shadow: Colors.black,
      scrim: Colors.black.withOpacity(0.5),
      inverseSurface: Colors.grey[800],
      onInverseSurface: Colors.white,
      inversePrimary: Colors.blueGrey[300],
      surfaceTint: Colors.blueGrey[700],
    );
  } else {
    return ColorScheme(
      brightness: Brightness.dark,
      primary: Colors.blueGrey[200]!,
      onPrimary: Colors.black,
      primaryContainer: Colors.grey[700]!,
      onPrimaryContainer: Colors.white,
      secondary: Colors.grey[500]!,
      onSecondary: Colors.black,
      secondaryContainer: Colors.grey[800]!,
      onSecondaryContainer: Colors.white,
      tertiary: Colors.blueGrey[300],
      onTertiary: Colors.black,
      tertiaryContainer: Colors.blueGrey[700],
      onTertiaryContainer: Colors.blueGrey[200]!,
      error: Colors.red[300]!,
      onError: Colors.black,
      errorContainer: Colors.red[900],
      onErrorContainer: Colors.white,
      surface: Colors.grey[900]!,
      onSurface: Colors.white,
      background: appStateSettings["forceFullDarkBackground"] == true
          ? Colors.black
          : appStateSettings["materialYou"]
              ? Color(0xFF0F0F0F)
              : const Color(0xFF121212),
      onBackground: Colors.white,
      surfaceVariant: Colors.grey[800]!,
      onSurfaceVariant: Colors.white,
      outline: Colors.grey[600]!,
      outlineVariant: Colors.grey[500],
      shadow: Colors.black,
      scrim: Colors.black.withOpacity(0.7),
      inverseSurface: Colors.grey[100],
      onInverseSurface: Colors.black,
      inversePrimary: Colors.blueGrey[800],
      surfaceTint: Colors.blueGrey[200],
    );
  }
}

SystemUiOverlayStyle getSystemUiOverlayStyle(
    AppColors? colors, Brightness brightness) {
  if (brightness == Brightness.light) {
    return SystemUiOverlayStyle(
      statusBarBrightness: Brightness.light,
      systemStatusBarContrastEnforced: false,
      statusBarIconBrightness: Brightness.dark,
      statusBarColor: kIsWeb ? Colors.black : Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: getBottomNavbarBackgroundColor(
        colorScheme: getColorScheme(brightness),
        brightness: Brightness.light,
        lightDarkAccent: colors?.colors["lightDarkAccent"] ?? Colors.white,
      ),
    );
  } else {
    return SystemUiOverlayStyle(
      statusBarBrightness: Brightness.dark,
      systemStatusBarContrastEnforced: false,
      statusBarIconBrightness: Brightness.light,
      statusBarColor: kIsWeb ? Colors.black : Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarColor: getBottomNavbarBackgroundColor(
        colorScheme: getColorScheme(brightness),
        brightness: Brightness.dark,
        lightDarkAccent: colors?.colors["lightDarkAccent"] ?? Colors.black,
      ),
    );
  }
}

Color getBottomNavbarBackgroundColor({
  required ColorScheme colorScheme,
  required Brightness brightness,
  required Color lightDarkAccent,
}) {
  if (brightness == Brightness.dark &&
      (!playAccess.plan.fullStyle || appStateSettings['lumeAmoled'] == true)) {
    return Colors.black;
  }
  if (getPlatform() == PlatformOS.isIOS) {
    return brightness == Brightness.light
        ? lightenPastel(colorScheme.secondaryContainer,
            amount: appStateSettings["materialYou"] ? 0.4 : 0.55)
        : darkenPastel(colorScheme.secondaryContainer,
            amount: appStateSettings["materialYou"] ? 0.4 : 0.55);
  } else if (appStateSettings["materialYou"] == true) {
    if (brightness == Brightness.light) {
      return lightenPastel(
        colorScheme.secondaryContainer,
        amount: 0.4,
      );
    } else {
      return darkenPastel(
        colorScheme.secondaryContainer,
        amount: 0.45,
      );
    }
  } else {
    return lightDarkAccent;
  }
}

// For Android widget hex color code conversion
String colorToHex(Color color) {
  Color opaqueColor = color.withAlpha(255);
  String hexString = opaqueColor.value.toRadixString(16).padLeft(6, '0');
  return "#" + hexString.substring(2);
}

class CustomColorTheme extends StatelessWidget {
  const CustomColorTheme(
      {required this.child, required this.accentColor, super.key});
  final Widget child;
  final Color? accentColor;
  @override
  Widget build(BuildContext context) {
    if (accentColor == null) return child;

    final brightness = determineBrightnessTheme(context);
    final amoled = brightness == Brightness.dark &&
        (!playAccess.plan.fullStyle || appStateSettings['lumeAmoled'] == true);
    final colorScheme = amoled
        ? _amoledColorScheme(accentColor!)
        : ColorScheme.fromSeed(
            seedColor: accentColor!,
            brightness: brightness,
            background: brightness == Brightness.dark
                ? (appStateSettings["forceFullDarkBackground"] == true
                    ? Colors.black
                    : appStateSettings["materialYou"]
                        ? darkenPastel(accentColor!, amount: 0.92)
                        : const Color(0xFF121212))
                : appStateSettings["materialYou"]
                    ? lightenPastel(accentColor!, amount: 0.91)
                    : Colors.white,
          );
    return Theme(
      data: generateThemeDataWithExtension(
        accentColor: accentColor!,
        brightness: Theme.of(context).brightness,
        themeData: Theme.of(context).copyWith(
          colorScheme: colorScheme,
        ),
      ),
      child: child,
    );
  }
}

ThemeData generateThemeDataWithExtension(
    {required ThemeData themeData,
    required Brightness brightness,
    required Color accentColor}) {
  AppColors colors = getAppColors(
    accentColor: accentColor,
    brightness: brightness,
    themeData: themeData,
  );

  final radius =
      ((appearanceValue(appStateSettings, 'lumeRadius') as num?) ?? 16)
          .clamp(0, 30)
          .toDouble();
  final shape =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
  final amoled = brightness == Brightness.dark &&
      (!playAccess.plan.fullStyle || appStateSettings['lumeAmoled'] == true);
  final scheme = themeData.colorScheme;
  final compact = appearanceValue(appStateSettings, 'lumeCompact') == true;
  final text = themeData.textTheme;
  final editorial =
      appearanceValue(appStateSettings, 'lumeHeadingStyle') != 'uniform';
  TextStyle? display(TextStyle? base, double spacing) => base?.copyWith(
        fontFamily: editorial ? 'InstrumentSerif' : null,
        fontWeight: editorial ? FontWeight.w400 : FontWeight.w700,
        letterSpacing: spacing,
        height: 1.05,
      );
  final outlinedShape =
      shape.copyWith(side: BorderSide(color: scheme.outlineVariant));
  final cardShape =
      appearanceValue(appStateSettings, 'lumeSurfaceLines') == false
          ? shape
          : outlinedShape;
  final inputRadius = BorderRadius.circular(radius * .78);
  final focus =
      readableForeground(scheme.primary, scheme.surfaceContainerLow, 3);
  final supportingText = readableForeground(
      scheme.onSurfaceVariant,
      scheme.surfaceContainerLow,
      appStateSettings['increaseTextContrast'] == true ? 7 : 4.5);

  final reduce = appStateSettings['batterySaver'] == true ||
      appStateSettings['lumeDecorativeMotion'] == false ||
      (appStateSettings['appAnimations'] ?? 0) != 0 ||
      WidgetsBinding
          .instance.platformDispatcher.accessibilityFeatures.disableAnimations;
  final effect =
      playAccess.plan.fullStyle ? appStateSettings['lumeTouchEffect'] : null;
  return themeData.copyWith(
    splashFactory: reduce || effect == 'quiet'
        ? NoSplash.splashFactory
        : effect == 'sparkle'
            ? InkSparkle.splashFactory
            : effect == 'ripple'
                ? InkRipple.splashFactory
                : themeData.splashFactory,
    primaryColor: scheme.primary,
    colorScheme: scheme.copyWith(
      secondary: scheme.primary,
      onSecondary: scheme.onPrimary,
      secondaryContainer: scheme.primaryContainer,
      onSecondaryContainer: scheme.onPrimaryContainer,
    ),
    scaffoldBackgroundColor: scheme.background,
    canvasColor: scheme.background,
    cardColor: scheme.surface,
    textTheme: text.copyWith(
      displayLarge: display(text.displayLarge, -1.0),
      displayMedium: display(text.displayMedium, -.75),
      displaySmall: display(text.displaySmall, -.55),
      headlineLarge: display(text.headlineLarge, -.5),
      headlineMedium: display(text.headlineMedium, -.35),
      headlineSmall: text.headlineSmall
          ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.6),
      titleLarge: text.titleLarge
          ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -.35),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      textColor: scheme.onSurface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius * .65)),
    ),
    chipTheme: themeData.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      side: BorderSide(color: scheme.outlineVariant),
      selectedColor: scheme.primaryContainer,
      checkmarkColor: scheme.onPrimaryContainer,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: scheme.primary,
      selectionColor: scheme.primary.withOpacity(.25),
      selectionHandleColor: scheme.primary,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) &&
                  !states.contains(WidgetState.disabled)
              ? scheme.primary
              : null),
      thumbColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) &&
                  !states.contains(WidgetState.disabled)
              ? scheme.onPrimary
              : null),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 0,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
    cardTheme: CardTheme(
        elevation: 0,
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: cardShape),
    dialogTheme: amoled
        ? DialogTheme(
            backgroundColor: scheme.surface,
            surfaceTintColor: Colors.transparent,
            shape: outlinedShape)
        : themeData.dialogTheme,
    bottomSheetTheme: amoled
        ? BottomSheetThemeData(
            backgroundColor: scheme.surface,
            modalBackgroundColor: scheme.surface,
            surfaceTintColor: Colors.transparent,
            shape: outlinedShape)
        : themeData.bottomSheetTheme,
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(alignment: Alignment.center)),
    elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(alignment: Alignment.center, shape: shape)),
    iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(alignment: Alignment.center)),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            alignment: Alignment.center,
            shape: shape,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            alignment: Alignment.center,
            shape: shape,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15))),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      elevation: 5,
      surfaceTintColor: Colors.transparent,
      textStyle: text.bodyMedium?.copyWith(color: scheme.onSurface),
      shape: outlinedShape,
    ),
    inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        hoverColor: scheme.primary.withOpacity(.04),
        hintStyle: text.bodyMedium?.copyWith(color: supportingText),
        labelStyle: text.bodyMedium?.copyWith(color: supportingText),
        floatingLabelStyle: text.labelLarge?.copyWith(color: focus),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        border: OutlineInputBorder(borderRadius: inputRadius),
        enabledBorder: OutlineInputBorder(
            borderRadius: inputRadius,
            borderSide: BorderSide(color: scheme.outlineVariant)),
        focusedBorder: OutlineInputBorder(
            borderRadius: inputRadius,
            borderSide: BorderSide(color: focus, width: 2)),
        contentPadding:
            EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 12 : 16)),
    dividerColor: amoled ? scheme.outlineVariant : themeData.dividerColor,
    extensions: <ThemeExtension<dynamic>>[colors],
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.background,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 62,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: getSystemUiOverlayStyle(colors, brightness),
    ),
  );
}

ThemeData getLightTheme() {
  Brightness brightness = Brightness.light;
  ThemeData themeData = ThemeData(
    // pageTransitionsTheme: PageTransitionsTheme(builders: {
    //   // the page route animation is set in pushRoute() - functions.dart
    //   TargetPlatform.android: appStateSettings["iOSNavigation"]
    //       ? CupertinoPageTransitionsBuilder()
    //       : ZoomPageTransitionsBuilder(),
    //   TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    // }),
    fontFamily: appearanceValue(appStateSettings, 'font'),
    fontFamilyFallback: ['Inter'],
    colorScheme: getColorScheme(brightness),
    useMaterial3: true,
    applyElevationOverlayColor: false,
    typography: Typography.material2021(platform: defaultTargetPlatform),
    splashColor: getPlatform() == PlatformOS.isIOS
        ? Colors.transparent
        : appStateSettings["materialYou"]
            ? darkenPastel(
                    lightenPastel(
                        getSettingConstants(appStateSettings)["accentColor"],
                        amount: 0.8),
                    amount: 0.2)
                .withOpacity(0.5)
            : null,
  );
  return generateThemeDataWithExtension(
    themeData: themeData,
    brightness: brightness,
    accentColor: getSettingConstants(appStateSettings)["accentColor"],
  );
}

ThemeData getDarkTheme() {
  Brightness brightness = Brightness.dark;
  ThemeData themeData = ThemeData(
    // pageTransitionsTheme: PageTransitionsTheme(builders: {
    //   // the page route animation is set in pushRoute() - functions.dart
    //   TargetPlatform.android: appStateSettings["iOSNavigation"]
    //       ? CupertinoPageTransitionsBuilder()
    //       : ZoomPageTransitionsBuilder(),
    //   TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    // }),
    fontFamily: appearanceValue(appStateSettings, 'font'),
    fontFamilyFallback: ['Inter'],
    colorScheme: getColorScheme(brightness),
    useMaterial3: true,
    typography: Typography.material2021(platform: defaultTargetPlatform),
    splashColor: getPlatform() == PlatformOS.isIOS
        ? Colors.transparent
        : appStateSettings["materialYou"]
            ? darkenPastel(
                    lightenPastel(
                        getSettingConstants(appStateSettings)["accentColor"],
                        amount: 0.86),
                    amount: 0.1)
                .withOpacity(0.2)
            : null,
  );
  return generateThemeDataWithExtension(
    themeData: themeData,
    brightness: brightness,
    accentColor: getSettingConstants(appStateSettings)["accentColor"],
  );
}
