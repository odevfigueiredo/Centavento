import 'dart:async';
import 'package:budget/struct/databaseGlobal.dart'
    show database, sharedPreferences;
import 'package:budget/struct/settings.dart'
    show isDatabaseCorrupted, isDatabaseImportedOnThisSession;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../finance_data.dart';
import 'controller.dart';

bool get supportsSmartSync =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android &&
    !isDatabaseCorrupted;
final smartSync = SmartSyncController(database,
    serverConfigured: () => FinanceDataService.instance?.connection != null);

class SmartSyncLifecycle extends StatefulWidget {
  const SmartSyncLifecycle({required this.child, super.key});
  final Widget child;
  @override
  State<SmartSyncLifecycle> createState() => _SmartSyncLifecycleState();
}

class _SmartSyncLifecycleState extends State<SmartSyncLifecycle>
    with WidgetsBindingObserver {
  static bool _restoreHandled = false;
  static const _resetKey = 'centavento.smart.resetAfterRestore';
  bool _attached = false;

  @override
  void initState() {
    super.initState();
    if (!supportsSmartSync) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _attached = true;
      WidgetsBinding.instance.addObserver(this);
      unawaited(_resume());
      smartSyncChannel.setMethodCallHandler((call) async {
        if (mounted &&
            call.method == 'pending' &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          smartSync.pending();
        }
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_resume());
  }

  Future<void> _resume() async {
    final reset = sharedPreferences.getBool(_resetKey) == true ||
        (isDatabaseImportedOnThisSession && !_restoreHandled);
    if (reset) {
      smartSync.requireRestoreReset();
      try {
        if (!await sharedPreferences.setBool(_resetKey, true)) return;
      } catch (_) {
        return; // Keep the queue blocked until persistence can be retried.
      }
    }
    await smartSync.resume(restored: reset);
    if (reset && smartSync.error == null) {
      try {
        if (await sharedPreferences.remove(_resetKey)) _restoreHandled = true;
      } catch (_) {
        // Retain the marker if Android cannot finish writing preferences.
      }
    }
  }

  @override
  void dispose() {
    if (_attached) {
      WidgetsBinding.instance.removeObserver(this);
      smartSyncChannel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
