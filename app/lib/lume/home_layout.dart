import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/navigationSidebar.dart' show enableDoubleColumn;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'scheduled_period.dart';

enum HomeLayoutProfile {
  android('Android', false, 'lumeHomeAndroid'),
  windows('Windows', true, 'lumeHomeWindows'),
  compact('Compacto', false),
  wide('Amplo', true);

  const HomeLayoutProfile(this.label, this.isWide, [this.overrideKey]);
  final String label;
  final bool isWide;
  final String? overrideKey;

  String get baseOrderKey =>
      isWide ? 'homePageOrderFullScreen' : 'homePageOrder';
  String basePreference(String key) => isWide ? '${key}FullScreen' : key;

  Map<String, dynamic> get _overrides {
    final value = appStateSettings[overrideKey];
    return value is Map<String, dynamic> ? value : const {};
  }

  bool isVisible(String key) {
    final inherited = switch (key) {
      upcomingCardVisibilityKey ||
      overdueCardVisibilityKey =>
        'showOverdueUpcoming',
      _ => key,
    };
    return (_overrides[key] ??
            _overrides[inherited] ??
            appStateSettings[basePreference(key)] ??
            appStateSettings[basePreference(inherited)]) ==
        true;
  }

  ScheduledPeriod scheduledCardPeriod({required bool overdue}) {
    final key = overdue ? overdueCardPeriodKey : upcomingCardPeriodKey;
    return ScheduledPeriod.fromPreference(
      _overrides[key] ?? appStateSettings[basePreference(key)],
      fallback: overdue ? ScheduledPeriod.total : ScheduledPeriod.monthly,
    );
  }

  Future<bool> setScheduledCardPeriod(ScheduledPeriod period,
      {required bool overdue}) {
    final key = overdue ? overdueCardPeriodKey : upcomingCardPeriodKey;
    return _save(key, basePreference(key), period.name);
  }

  List<String> get order {
    final base = _withSeparateOverdueCard(
        List<String>.from(appStateSettings[baseOrderKey]));
    final custom = _overrides['order'];
    if (custom is! List) return base;
    final valid = base.toSet();
    return {
      ..._withSeparateOverdueCard(custom.whereType<String>().toList())
          .where(valid.contains),
      ...base,
    }.toList();
  }

  Future<bool> setVisibility(String key, bool visible) =>
      _save(key, basePreference(key), visible);

  Future<bool> setOrder(List<String> order) =>
      _save('order', baseOrderKey, order);

  Future<bool> _save(String key, String base, Object value) {
    Future<bool> write() => updateSettings(
          overrideKey ?? base,
          overrideKey == null ? value : {..._overrides, key: value},
          pagesNeedingRefresh: const [0],
          updateGlobalState: false,
        );

    if (overrideKey == null) return write();
    final previous = _pendingHomeWrites[this];
    final next = previous == null
        ? write()
        : previous.then((_) => write(), onError: (Object _) => write());
    _pendingHomeWrites[this] = next;
    return next;
  }
}

List<String> _withSeparateOverdueCard(List<String> order) {
  final combined = order.indexOf('overdueUpcoming');
  if (combined < 0 || order.contains('overduePayments')) return order;
  return [...order]..insert(combined + 1, 'overduePayments');
}

final _pendingHomeWrites = <HomeLayoutProfile, Future<bool>>{};

const perPlatformHomeLayoutsKey = 'lumePerPlatformHomeLayouts';

HomeLayoutProfile activeHomeLayout(BuildContext context) {
  if (!kIsWeb && appStateSettings[perPlatformHomeLayoutsKey] != false) {
    switch (Theme.of(context).platform) {
      case TargetPlatform.android:
        return HomeLayoutProfile.android;
      case TargetPlatform.windows:
        return HomeLayoutProfile.windows;
      default:
        break;
    }
  }
  return enableDoubleColumn(context)
      ? HomeLayoutProfile.wide
      : HomeLayoutProfile.compact;
}

bool isValidHomeLayoutOverride(Object? value) =>
    value is Map &&
    value.length <= 65 &&
    value.entries.every((field) {
      final name = field.key;
      final item = field.value;
      if (name == 'order') {
        return item is List &&
            item.length <= 65 &&
            item.toSet().length == item.length &&
            item.every((entry) => entry is String && entry.length <= 64);
      }
      if (name == upcomingCardPeriodKey || name == overdueCardPeriodKey) {
        return ScheduledPeriod.values.any((period) => period.name == item);
      }
      return name is String &&
          name.startsWith('show') &&
          name.length <= 64 &&
          item is bool;
    });
