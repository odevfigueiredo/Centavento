import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/lume/finance_data.dart';
import 'package:budget/lume/nas_sync.dart';
import 'package:budget/lume/studio.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as planning;
import 'lume_ui_test.dart' show capture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    planning.portugueseFixture = jsonDecode(
      await rootBundle.loadString('assets/translations/generated/pt.json'),
    ) as Map<String, dynamic>;
    final sans = FontLoader('DMSans')
      ..addFont(rootBundle.load('assets/fonts/DMSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/DMSans-Bold.ttf'));
    final serif = FontLoader('InstrumentSerif')
      ..addFont(rootBundle.load('assets/fonts/InstrumentSerif-Regular.ttf'));
    final material = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await Future.wait([sans.load(), serif.load(), material.load()]);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
  });

  testWidgets('welcome exposes backup recovery with large text',
      (tester) async {
    final boundary = await _show(tester, const LumeWelcome(), scale: 1.6);
    expect(find.text('Centavento'), findsOneWidget);
    final restore = find.text('Restaurar um backup');
    await tester.ensureVisible(restore);
    await tester.pumpAndSettle();
    expect(restore.hitTestable(), findsOneWidget);
    await tester.tap(restore);
    await tester.pumpAndSettle();
    expect(find.text('Backups e sincronização'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final navigator =
        tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.pop();
    _resize(tester, const Size(390, 1080));
    await tester.pumpAndSettle();
    expect(find.byType(CentaventoLogo), findsOneWidget);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(0);
    await tester.pumpAndSettle();
    await capture(tester, boundary, 'mobile-boas-vindas-perfil');
  });

  testWidgets(
      'CSV keeps its preview upon cancellation and distinguishes invalid data',
      (tester) async {
    final csv = await tester.runAsync(() =>
        File('../docs/exemplos/demonstracao-centavento.csv').readAsBytes());
    final chooser = _CsvPicker();
    FilePicker.platform = chooser;
    chooser.setFile('historico-demo.csv', csv!);
    final boundary = await _show(
      tester,
      const Scaffold(body: MigrationPage()),
      scale: 1.6,
    );
    final select = find.text('Selecionar CSV');
    final filename = find.text('historico-demo.csv');
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(filename, findsOneWidget);
    expect(find.text('Totais por moeda'), findsOneWidget);
    final confirm = _filledButton('Conferir e importar');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    chooser.result = null;
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(filename, findsOneWidget);
    _resize(tester, const Size(400, 920));
    await tester.ensureVisible(find.text('Totais por moeda'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await capture(tester, boundary, 'mobile-csv-perfil');
    chooser.setFile(
        'invalido.csv', Uint8List.fromList(utf8.encode('invalido\n')));
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(find.text('Corrija o CSV e selecione o arquivo novamente.'),
        findsOneWidget);
    expect(confirm, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'backup history, restore prompt and NAS comparison fit a small viewport',
      (tester) async {
    final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('centavento-v1-data-')))!;
    database = FinanceDatabase(NativeDatabase.memory());
    try {
      final data = (await tester.runAsync(() async {
        await sharedPreferences.setString(
            'userSettings', jsonEncode(appStateSettings));
        await FinanceDataService.initialize(database, sharedPreferences, root);
        final service = FinanceDataService.instance!;
        await service.makeBackup(BackupDestination.local);
        service.conflict = NasSyncConflict([
          const NasRowConflict(
            'transactions',
            'demonstracao',
            {'name': 'Compras da semana', 'amount': -85.32},
            {'name': 'Compras da semana', 'amount': -91.40},
          ),
        ]);
        return service;
      }))!;
      final boundary = await _show(
        tester,
        const Scaffold(body: DataPage()),
        size: const Size(320, 620),
        scale: 1.6,
      );
      final review = find.text('1 registro para revisar');
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      final scrollable =
          find.descendant(of: dialog, matching: find.byType(Scrollable));
      await tester.scrollUntilVisible(find.text('Neste aparelho'), 65,
          scrollable: scrollable);
      await tester.scrollUntilVisible(find.text('No servidor'), 65,
          scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(find.text('No servidor').hitTestable(), findsOneWidget);
      expect(
          find.text('Usar versão do servidor').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, boundary, 'mobile-conflito-nas-perfil');
      await tester.tap(find.text('Agora não'));
      await tester.pumpAndSettle();

      final history = find.text('Ver cópias');
      await tester.ensureVisible(history);
      await tester.runAsync(() async {
        await tester.tap(history);
        for (var i = 0; data.busy && i < 60; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('Cópias · No dispositivo'), findsOneWidget);
      expect(find.text('Restaurar').hitTestable(), findsOneWidget);
      await capture(tester, boundary, 'mobile-historico-backup-perfil');
      final restore = find.ancestor(
        of: find.text('Restaurar'),
        matching: find.byWidgetPredicate((widget) => widget is TextButton),
      );
      await tester.ensureVisible(restore);
      await tester.tap(restore);
      for (var i = 0;
          i < 10 && find.text('Preparar restauração').evaluate().isEmpty;
          i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(find.text('Preparar restauração'), findsOneWidget);
      expect(find.text('Preparar restauração').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, boundary, 'mobile-confirmacao-backup-perfil');
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(data.restorePending, isFalse);

      _resize(tester, const Size(1200, 900));
      await tester.pumpAndSettle();
      final scroll =
          tester.state<ScrollableState>(find.byType(Scrollable).first);
      scroll.position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      FinanceDataService.instance?.dispose();
      await tester.runAsync(() async {
        await database.close();
        await root.delete(recursive: true);
      });
    }
  });
}

Future<GlobalKey> _show(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(320, 760),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  _resize(tester, size);
  final boundary = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: EasyLocalization(
        supportedLocales: const [Locale('pt')],
        startLocale: const Locale('pt'),
        saveLocale: false,
        path: 'assets/translations/generated',
        assetLoader: const planning.FixtureLoader(),
        child: Builder(
          builder: (context) => MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: getDarkTheme(),
            locale: context.locale,
            localizationsDelegates: context.localizationDelegates,
            supportedLocales: context.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: page,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return boundary;
}

Finder _filledButton(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );

void _resize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
}

class _CsvPicker extends FilePicker {
  FilePickerResult? result;

  void setFile(String name, Uint8List bytes) {
    result = FilePickerResult(
        [PlatformFile(name: name, size: bytes.length, bytes: bytes)]);
  }

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      result;
}
