import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const panelChannel = MethodChannel('centavento/widgets');
final panelsChanged = ValueNotifier<int>(0);
bool get hasAndroidPanels =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

// Privacy changes cannot wait for the next dashboard rebuild.
Future<void> clearWidgetData({bool reset = false}) async {
  if (!hasAndroidPanels) return;
  try {
    await panelChannel.invokeMethod<void>(reset ? 'reset' : 'lock');
  } on MissingPluginException {
    // Tests and runners without the Android host.
  }
}
