import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const tourChannel = MethodChannel('centavento/tour');

Future<bool> _marker(String method) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    return await tourChannel.invokeMethod<bool>(method) == true;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    // The normal local onboarding flag is a fallback on storage failure.
    return false;
  }
}

Future<void> finishTour() async {
  await _marker('finish');
}

Future<bool> hasCompletedTour(bool onboarded) async {
  // Migrate existing installations without replaying onboarding after an update.
  if (await _marker('completed')) return true;
  if (onboarded) await finishTour();
  return onboarded;
}
