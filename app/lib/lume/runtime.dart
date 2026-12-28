import 'package:flutter/foundation.dart';

/// The ledger is local. Backups and store verification use separate services.
const bool lumeCloudEnabled = false;

bool get lumeIsDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);

bool get lumeMobileNotifications =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);
