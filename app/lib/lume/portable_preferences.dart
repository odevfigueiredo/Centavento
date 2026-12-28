import 'dart:convert';

import 'package:budget/database/tables.dart' show FinanceDatabase;
import 'package:budget/main.dart' show appStateKey;
import 'package:budget/struct/navBarIconsData.dart' show mobileTabOptions;
import 'package:budget/struct/databaseGlobal.dart' show sharedPreferences;
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/drift.dart' show TableUpdate, Variable;
import 'package:flutter/widgets.dart' show StringCharacters;

import 'custom_dashboard_painter.dart' show DashboardChartType;
import 'home_layout.dart'
    show isValidHomeLayoutOverride, perPlatformHomeLayoutsKey;

const _flags = {
  'lumeAmoled',
  'lumeCompact',
  'lumeSurfaceLines',
  'forceFullDarkBackground',
  'increaseTextContrast',
  'colorTintCategoryIcon',
  'accentSystemColor',
  'lumeMobileTabLabels',
  'lumeSwipeTabs',
  'lumeDecorativeMotion',
  'lumeOverlayMotion',
  'showMonthlyFlow',
  'showMonthlyFlowFullScreen',
  'showUpcomingPayments',
  'showUpcomingPaymentsFullScreen',
  'showOverduePayments',
  'showOverduePaymentsFullScreen',
  perPlatformHomeLayoutsKey,
};

const _choices = {
  'theme': {'light', 'dark', 'system', 'black'},
  'lumeCardTone': {'graphite', 'pure', 'tinted'},
  'lumeHeadingStyle': {'editorial', 'uniform'},
  'lumePageTransition': {
    'rise',
    'slide',
    'fade',
    'scale',
    'depth',
    'drift',
    'spring',
    'curtain',
    'none'
  },
  'lumePanelTransition': {
    'default',
    'rise',
    'slide',
    'fade',
    'scale',
    'depth',
    'drift',
    'spring',
    'curtain',
    'none'
  },
  'lumeTabTransition': {
    'rise',
    'slide',
    'fade',
    'scale',
    'depth',
    'drift',
    'spring',
    'curtain',
    'none'
  },
  'lumeTouchEffect': {'standard','ripple','sparkle','quiet'},
  'lumeMotionSpeed': {'fast', 'balanced', 'slow'},
  'lumeIconPack': {'signature', 'classic'},
  'lumeIconShape': {'rounded', 'circle', 'square'},
  'lumeIconBorder': {'none', 'fine', 'accent'},
  'lumeIconFill': {'tinted', 'neutral', 'bare'},
  'lumeMobileCreateAction': {'hidden', 'transaction', 'menu'},
  'scheduledUpcomingPeriod': {'monthly', 'yearly', 'total'},
  'scheduledUpcomingPeriodFullScreen': {'monthly', 'yearly', 'total'},
  'scheduledOverduePeriod': {'monthly', 'yearly', 'total'},
  'scheduledOverduePeriodFullScreen': {'monthly', 'yearly', 'total'},
  'font': {'Inter', 'DMSans', 'RobotoCondensed', 'Inconsolata'},
};

const _colors = {'accentColor', 'lumeIncomeColor', 'lumeExpenseColor'};

const _appearanceKeys = {
  'theme',
  'accentColor',
  'accentSystemColor',
  'lumeAmoled',
  'forceFullDarkBackground',
  'lumeCardTone',
  'lumeSurfaceLines',
  'increaseTextContrast',
  'lumeCompact',
  'lumeRadius',
  'lumeTextScale',
  'font',
  'lumeHeadingStyle',
  'lumeIncomeColor',
  'lumeExpenseColor',
  'lumeIconPack',
  'lumeIconShape',
  'lumeIconBorder',
  'lumeIconFill',
  'appAnimations',
  'lumePageTransition',
  'lumeTabTransition',
  'lumePanelTransition',
  'lumeTouchEffect',
  'lumeMotionSpeed',
  'lumeDecorativeMotion',
  'lumeOverlayMotion',
};

final _chartNames = DashboardChartType.values.map((type) => type.name).toSet();
const _chartOptionProfiles = {
  'lumeChartOptionsCompact',
  'lumeChartOptionsWide'
};
final _chartFlags = {
  for (final name in _chartNames) ...{
    'showChart:$name',
    'showChart:${name}FullScreen'
  },
};

final portablePreferenceKeys = <String>{
  ..._flags,
  ..._chartFlags,
  ..._choices.keys,
  ..._colors,
  'lumeRadius',
  'lumeTextScale',
  'lumeNamedColors',
  'lumeMobileTabs',
  ..._chartOptionProfiles,
  'lumeHomeAndroid',
  'lumeHomeWindows',
  savedThemesPreference,
};

bool _isValid(String key, Object? value) {
  if (key == savedThemesPreference) return _validSavedThemes(value);
  if (_flags.contains(key) || _chartFlags.contains(key)) return value is bool;
  if (key == 'lumeHomeAndroid' || key == 'lumeHomeWindows') {
    return isValidHomeLayoutOverride(value);
  }
  if (key == 'lumeMobileTabs') {
    return value is List &&
        value.isNotEmpty &&
        value.length <= 5 &&
        value.toSet().length == value.length &&
        value.every(
            (entry) => entry is String && mobileTabOptions.contains(entry));
  }
  if (_chartOptionProfiles.contains(key)) {
    return value is Map &&
        value.length <= _chartNames.length &&
        value.entries.every((chart) =>
            _chartNames.contains(chart.key) && _validChartOptions(chart.value));
  }
  if (_choices.containsKey(key)) return _choices[key]!.contains(value);
  if (_colors.contains(key)) {
    if (value == null) return key != 'accentColor';
    return value is String &&
        RegExp(r'^(0x|#)[0-9a-fA-F]{6,8}$').hasMatch(value);
  }
  if (key == 'lumeNamedColors') {
    return value is Map &&
        value.entries.every((entry) =>
            entry.key is String &&
            (entry.key as String).length <= 36 &&
            entry.value is String &&
            RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(entry.value as String));
  }
  if (key == 'lumeRadius') return value is num && value >= 0 && value <= 32;
  if (key == 'lumeTextScale')
    return value is num && value >= 0.75 && value <= 1.5;
  return false;
}

bool isValidSavedThemeName(String name) =>
    name.isNotEmpty &&
    name == name.trim() &&
    name.length <= 256 &&
    name.characters.length <= maxSavedThemeNameLength &&
    !RegExp(r'[\u0000-\u001f\u007f]').hasMatch(name);

bool _validAppearanceField(String key, Object? value) {
  if (key == 'appAnimations') {
    return value is int && value >= 0 && value < AppAnimations.values.length;
  }
  return _isValid(key, value);
}

Map<String, Object?> captureAppearanceTheme(Map source) => {
      for (final key in _appearanceKeys)
        if (source.containsKey(key) && _validAppearanceField(key, source[key]))
          key: source[key],
    };

bool _validSavedThemes(Object? value) {
  if (value is! Map || value.length > maxSavedThemes) return false;
  final names = <String>{};
  return value.entries.every((entry) {
    final name = entry.key;
    final fields = entry.value;
    return name is String &&
        isValidSavedThemeName(name) &&
        names.add(name.toLowerCase()) &&
        fields is Map &&
        fields.isNotEmpty &&
        fields.entries.every((field) =>
            _appearanceKeys.contains(field.key) &&
            _validAppearanceField(field.key as String, field.value));
  });
}

bool _validChartOptions(Object? value) {
  if (value is! Map || value.length > 18) return false;
  return value.entries.every((entry) {
    final item = entry.value;
    return entry.key is String &&
        (entry.key as String).length <= 30 &&
        (item == null ||
            item is bool ||
            (item is num && item.isFinite) ||
            (item is String && item.length <= 180));
  });
}

class PortablePreferences {
  PortablePreferences(this._database);

  final FinanceDatabase _database;

  Future<void> initialize() async {
    await _database.customStatement('''
      CREATE TABLE IF NOT EXISTS centavento_portable_preferences (
        pref_key TEXT PRIMARY KEY,
        value_json TEXT NOT NULL
      )
    ''');
    final defaults = await getDefaultPreferences();
    final migrated = await _database.transaction(() async {
      for (final key in portablePreferenceKeys) {
        final value = appStateSettings[key];
        if (_isValid(key, value) &&
            jsonEncode(value) != jsonEncode(defaults[key])) {
          await _database.customStatement(
            'INSERT OR IGNORE INTO centavento_portable_preferences VALUES (?, ?)',
            [key, jsonEncode(value)],
          );
        }
      }
      return _migrateAppearanceSnapshot();
    });
    if (migrated) appStateSettings[legacyAppearancePreference] = null;
    await apply();
    portablePreferenceWriter = writeChanges;
  }

  Future<bool> _migrateAppearanceSnapshot() async {
    final previous = appStateSettings[legacyAppearancePreference];
    if (previous is! Map) return false;
    final snapshot = captureAppearanceTheme(previous);
    if (snapshot.isEmpty) return false;
    final row = await _database.customSelect(
      'SELECT value_json FROM centavento_portable_preferences WHERE pref_key = ?',
      variables: [Variable.withString(savedThemesPreference)],
    ).getSingleOrNull();
    final Object? value;
    try {
      value = row == null
          ? const <String, Object?>{}
          : jsonDecode(row.read<String>('value_json'));
    } on FormatException {
      return false;
    }
    if (!_validSavedThemes(value)) return false;
    final themes = Map<String, Object?>.from(value as Map);
    if (themes.values.any((theme) {
      final fields = theme as Map;
      return fields.length == snapshot.length &&
          snapshot.entries.every((entry) =>
              fields.containsKey(entry.key) &&
              fields[entry.key] == entry.value);
    })) return true;
    if (themes.length >= maxSavedThemes) return false;
    final names = themes.keys.map((key) => key.toLowerCase()).toSet();
    var name = 'Estilo salvo';
    for (var suffix = 2; names.contains(name.toLowerCase()); suffix++) {
      name = 'Estilo salvo ($suffix)';
    }
    themes[name] = snapshot;
    await _database.customStatement(
      'INSERT INTO centavento_portable_preferences VALUES (?, ?) '
      'ON CONFLICT(pref_key) DO UPDATE SET value_json = excluded.value_json',
      [savedThemesPreference, jsonEncode(themes)],
    );
    return true;
  }

  Future<void>? writeChanges(Map<String, Object?> changes) {
    final valid = changes.entries
        .where((entry) => _isValid(entry.key, entry.value))
        .toList();
    if (valid.isEmpty) return null;
    return _database.transaction(() async {
      for (final change in valid) {
        await _database.customStatement(
          'INSERT INTO centavento_portable_preferences VALUES (?, ?) '
          'ON CONFLICT(pref_key) DO UPDATE SET value_json = excluded.value_json',
          [change.key, jsonEncode(change.value)],
        );
      }
      _database.notifyUpdates(
          {const TableUpdate('centavento_portable_preferences')});
    });
  }

  Future<void> apply() async {
    final rows = await _database
        .customSelect(
            'SELECT pref_key, value_json FROM centavento_portable_preferences')
        .get();
    var changed = false;
    for (final row in rows) {
      final key = row.read<String>('pref_key');
      final Object? value;
      try {
        value = jsonDecode(row.read<String>('value_json'));
      } on FormatException {
        continue;
      }
      if (_isValid(key, value) && appStateSettings[key] != value) {
        appStateSettings[key] = value;
        changed = true;
      }
    }
    if (changed) {
      await sharedPreferences.setString(
          'userSettings', jsonEncode(appStateSettings));
      appStateKey.currentState?.refreshAppState();
    }
  }
}
