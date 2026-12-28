import 'package:budget/lume/play_access.dart';
import 'dart:io' show Directory;

import 'package:budget/lume/finance_data.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/accountsPage.dart';
import 'package:budget/lume/smart_sync/lifecycle.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/iconObjects.dart';
import 'package:budget/struct/keyboardIntents.dart';
import 'package:budget/struct/logging.dart';
import 'package:budget/widgets/fadeIn.dart';
import 'package:budget/struct/languageMap.dart';
import 'package:budget/struct/initializeBiometrics.dart';
import 'package:budget/widgets/util/appLinks.dart';
import 'package:budget/widgets/util/onAppResume.dart';
import 'package:budget/widgets/util/watchForDayChange.dart';
import 'package:budget/widgets/watchAllWallets.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/notificationsGlobal.dart';
import 'package:budget/widgets/navigationSidebar.dart';
import 'package:budget/widgets/globalLoadingProgress.dart';
import 'package:budget/struct/scrollBehaviorOverride.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/struct/initializeNotifications.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/restartApp.dart';
import 'package:budget/lume/brand_binding.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:budget/struct/defaultPreferences.dart' show AppAnimations;
import 'package:budget/colors.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:easy_localization/easy_localization.dart';

// Requires hot restart when changed
bool allowDebugFlags = kDebugMode;
bool allowDangerousDebugFlags = kDebugMode;

void main() async {
  captureLogs(() async {
    WidgetsFlutterBinding.ensureInitialized();
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(
          ['DM Sans', 'Inconsolata', 'Instrument Serif', 'Inter'],
          await rootBundle.loadString('assets/legal/Fontes-OFL.txt'));
      yield LicenseEntryWithLineBreaks(['Roboto Condensed'],
          await rootBundle.loadString('assets/legal/Fontes-Apache.txt'));
      yield LicenseEntryWithLineBreaks(['Android · componentes nativos'],
          await rootBundle.loadString('assets/legal/Android.txt'));
      if (billingEnabled) {
        yield LicenseEntryWithLineBreaks(['Google Play Billing'],
            await rootBundle.loadString('assets/legal/Android-Billing.txt'));
      }
      final terms = await rootBundle.loadString('assets/legal/Centavento.txt');
      yield LicenseEntryWithLineBreaks(['Centavento'], terms);
    });
    await EasyLocalization.ensureInitialized();
    sharedPreferences = await SharedPreferences.getInstance();
    if (isPlayEdition) await playAccess.start();
    Directory? dataDirectory;
    if (!kIsWeb) {
      try {
        dataDirectory =
            await FinanceDataService.prepareStartup(sharedPreferences);
      } catch (error) {
        runApp(MaterialApp(
          title: 'Centavento',
          home: Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child:
                    Text(dataErrorMessage(error), textAlign: TextAlign.center),
              ),
            ),
          ),
        ));
        return;
      }
    }
    database = await constructDb('db');
    notificationPayload = await initializeNotifications();
    entireAppLoaded = false;
    await loadCurrencyJSON();
    await loadLanguageNamesJSON();
    await initializeSettings();
    if (dataDirectory != null && !isDatabaseCorrupted) {
      await FinanceDataService.initialize(
          database, sharedPreferences, dataDirectory);
    }
    tz.initializeTimeZones();
    String? locationName;
    try {
      locationName = await FlutterTimezone.getLocalTimezone();
    } catch (_) {}
    try {
      tz.setLocalLocation(tz.getLocation(locationName ?? "America/Sao_Paulo"));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation("America/Sao_Paulo"));
    }
    iconObjects.sort((a, b) => (a.mostLikelyCategoryName ?? a.icon)
        .compareTo((b.mostLikelyCategoryName ?? b.icon)));
    setHighRefreshRate();
    runApp(
      InitializeLocalizations(
        child: RestartApp(child: InitializeApp(key: appStateKey)),
      ),
    );
  });
}

GlobalKey<_InitializeAppState> appStateKey = GlobalKey();
GlobalKey<PageNavigationFrameworkState> pageNavigationFrameworkKey =
    GlobalKey();

class InitializeApp extends StatefulWidget {
  InitializeApp({Key? key}) : super(key: key);

  @override
  State<InitializeApp> createState() => _InitializeAppState();
}

class _InitializeAppState extends State<InitializeApp> {
  Plan _activePlan = playAccess.plan;

  @override
  void initState() {
    super.initState();
    playAccess.addListener(_planChanged);
  }

  void _planChanged() {
    if (_activePlan == playAccess.plan) return;
    setState(() => _activePlan = playAccess.plan);
  }

  @override
  void dispose() {
    playAccess.removeListener(_planChanged);
    super.dispose();
  }

  void refreshAppState() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Settings are read by App.build. A const child would skip that rebuild
    // on tour completion, theme changes and entitlement changes.
    return App(key: const ValueKey("Main App"));
  }
}

class App extends StatelessWidget {
  const App({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    print("Rebuilt Material App");
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      showPerformanceOverlay: kProfileMode,
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      shortcuts: shortcuts,
      actions: keyboardIntents,
      themeAnimationDuration: Duration.zero,
      key: ValueKey('LumeAppMain'),
      title: 'Centavento',
      theme: getLightTheme(),
      darkTheme: getDarkTheme(),
      scrollBehavior: ScrollBehaviorOverride(),
      themeMode: getSettingConstants(appStateSettings)["theme"],
      home: HandleWillPopScope(
        child: Stack(
          children: [
            Row(
              children: [
                NavigationSidebar(key: sidebarStateKey),
                Expanded(
                    child: Stack(
                  children: [
                    InitialPageRouteNavigator(),
                    GlobalSnackbar(key: snackbarKey),
                  ],
                )),
              ],
            ),
            EnableSignInWithGoogleFlyIn(),
            GlobalLoadingIndeterminate(key: loadingIndeterminateKey),
            GlobalLoadingProgress(key: loadingProgressKey),
          ],
        ),
      ),
      builder: (context, child) {
        if (kReleaseMode) {
          ErrorWidget.builder = (FlutterErrorDetails errorDetails) {
            return Container(color: Colors.transparent);
          };
        }

        Widget mainWidget = OnAppResume(
          updateGlobalAppLifecycleState: true,
          onAppResume: () async {
            await setHighRefreshRate();
          },
          child: InitializeBiometrics(
            child: SmartSyncLifecycle(
              child: InitializeAppLinks(
                child: WatchForDayChange(
                  child: WatchSelectedWalletPk(
                    child: WatchAllWallets(
                      child: child ?? SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        if (kIsWeb) {
          return FadeIn(
              duration: Duration(milliseconds: 1000), child: mainWidget);
        } else {
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(
                disableAnimations: MediaQuery.disableAnimationsOf(context) ||
                    appStateSettings['appAnimations'] ==
                        AppAnimations.disabled.index,
                textScaler: TextScaler.linear(MediaQuery.textScalerOf(context)
                        .scale(1) *
                    ((appStateSettings['lumeTextScale'] as num?)?.toDouble() ??
                        1))),
            child: BrandBinding(
              accent: defaultTargetPlatform == TargetPlatform.android
                  ? getSettingConstants(appStateSettings)['accentColor']
                      as Color
                  : Theme.of(context).colorScheme.primary,
              child: mainWidget,
            ),
          );
        }
      },
      // ),
    );
  }
}
