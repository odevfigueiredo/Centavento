import 'dart:async';

import 'package:budget/lume/runtime.dart';
import 'package:budget/lume/scheduled_period.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/upcomingOverdueTransactionsPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/notificationsGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/upcomingTransactionsFunctions.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/notificationsSettings.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

Future<String?> initializeNotifications() async {
  if (!lumeMobileNotifications) return null;
  // Since iOS cannot send scheduled notifications when the app is open
  // There is no need to listen to incoming notification payloads
  if (getPlatform(ignoreEmulation: true) != PlatformOS.isIOS) {
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('notification_icon_android2');
    final DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings(
            onDidReceiveLocalNotification: (_, __, ___, ____) {});

    final InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsDarwin,
    );
    await flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveBackgroundNotificationResponse: onSelectNotification,
      onDidReceiveNotificationResponse: onSelectNotification,
    );
  }

  final NotificationAppLaunchDetails? notificationAppLaunchDetails =
      await flutterLocalNotificationsPlugin.getNotificationAppLaunchDetails();
  NotificationResponse? payload =
      notificationAppLaunchDetails?.notificationResponse;
  String? response = await payload?.payload;
  return response;
}

onSelectNotification(NotificationResponse notificationResponse) async {
  String? payloadData = notificationResponse.payload;
  notificationPayload = payloadData;
  runNotificationPayLoadsNoContext();
}

void runNotificationPayLoadsNoContext() {
  final context = navigatorKey.currentContext;
  if (context != null) {
    unawaited(runNotificationPayLoads(context, reconcileDue: true));
  }
}

Future<bool> runNotificationPayLoads(
  BuildContext context, {
  bool reconcileDue = false,
}) async {
  if (kIsWeb || !context.mounted) return false;
  final payload = notificationPayload;
  if (payload == null || payload.isEmpty) return false;
  // Consume before awaiting the database so a frame or restart callback
  // cannot navigate to the same destination twice.
  notificationPayload = null;
  if (payload == 'addTransaction') {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (!context.mounted) return false;
    unawaited(pushRoute(
      context,
      AddTransactionPage(
        routesToPopAfterDelete: RoutesToPopAfterDelete.None,
      ),
    ));
    return true;
  }
  if (payload == 'upcomingTransaction') {
    if (reconcileDue) {
      await markSubscriptionsAsPaid(context);
      await markUpcomingAsPaid();
      if (!context.mounted) return false;
      await setUpcomingNotifications(context);
    }
    if (!context.mounted) return false;
    unawaited(pushRoute(
      context,
      const UpcomingOverdueTransactions(
        overdueTransactions: null,
        initialPeriod: ScheduledPeriod.total,
      ),
    ));
    return true;
  }
  final uri = Uri.tryParse(payload);
  if (uri == null || uri.path != 'openTransaction') return false;
  String? key;
  try {
    key = uri.queryParameters['transactionPk'];
  } on FormatException {
    return false;
  } on ArgumentError {
    return false;
  }
  if (key == null || key.isEmpty) return false;
  final transaction = await (database.select(database.transactions)
        ..where((row) => row.transactionPk.equals(key!)))
      .getSingleOrNull();
  if (transaction == null || !context.mounted) return false;
  unawaited(pushRoute(
    context,
    AddTransactionPage(
      transaction: transaction,
      routesToPopAfterDelete: RoutesToPopAfterDelete.One,
    ),
  ));
  return true;
}

Future<void> setDailyNotifications(context) async {
  if (!lumeMobileNotifications) return;
  bool notificationsEnabled = appStateSettings["notifications"] == true;

  if (!notificationsEnabled && isDatabaseImportedOnThisSession) {
    try {
      await cancelDailyNotification();
    } catch (_) {
      debugPrint("Não foi possível cancelar os lembretes antigos.");
    }
  } else if (notificationsEnabled) {
    try {
      TimeOfDay timeOfDay = TimeOfDay(
          hour: appStateSettings["notificationHour"],
          minute: appStateSettings["notificationMinute"]);
      if (ReminderNotificationType
              .values[appStateSettings["notificationsReminderType"]] ==
          ReminderNotificationType.DayFromOpen) {
        timeOfDay = TimeOfDay(
            hour: appStateSettings["appOpenedHour"],
            minute: appStateSettings["appOpenedMinute"]);
      }
      await scheduleDailyNotification(context, timeOfDay);
    } catch (_) {
      debugPrint("O agendamento de notificações está indisponível.");
    }
  }
}

Future<void> setUpcomingNotifications(context) async {
  if (!lumeMobileNotifications) return;
  bool upcomingTransactionsNotificationsEnabled =
      appStateSettings["notificationsUpcomingTransactions"] == true;
  try {
    if (upcomingTransactionsNotificationsEnabled) {
      await scheduleUpcomingTransactionsNotification(context);
    } else if (isDatabaseImportedOnThisSession) {
      await cancelUpcomingTransactionsNotification();
    }
  } catch (_) {
    debugPrint("O agendamento de notificações está indisponível.");
  }
}
