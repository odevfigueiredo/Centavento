import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/finance_data.dart';
import 'package:budget/lume/finance_data_controls.dart';
import 'package:budget/lume/nas_sync.dart';
import 'package:budget/struct/databaseGlobal.dart' show sharedPreferences;
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as planning show capture;

const _address = 'https://localhost:8843';
final _token = 't' * 32;
final _fingerprint = 'a' * 64;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late FinanceDatabase desktop;
  late FinanceDatabase phone;
  late _Server server;

  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    for (final (family, file) in const [
      ('DMSans', 'assets/fonts/DMSans-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      final font = FontLoader(family)..addFont(rootBundle.load(file));
      await font.load();
    }
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('centavento-conflict-policy-');
    SharedPreferences.setMockInitialValues({
      'centavento.data.nas': jsonEncode({
        'endpoint': _address,
        'fingerprint': _fingerprint,
        'token': _token,
      }),
    });
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    desktop = FinanceDatabase(NativeDatabase.memory());
    phone = FinanceDatabase(NativeDatabase.memory());
    server = _Server();
  });

  tearDown(() async {
    FinanceDataService.instance?.dispose();
    await desktop.close();
    await phone.close();
    await root.delete(recursive: true);
  });

  Future<FinanceDataService> service() async {
    await FinanceDataService.initialize(
      desktop,
      sharedPreferences,
      root,
      createSyncStore: (_) => server,
    );
    return FinanceDataService.instance!;
  }

  test('limpeza local isola o servidor e os dados auxiliares', () async {
    final data = await service();
    await _name(desktop, 'Categoria da demonstração');
    await data.sync();
    final before = server.state;
    final gate = Completer<void>();
    server.fetchGate = gate;
    final pull = data.sync();
    expect(data.busy, isTrue);
    await expectLater(data.eraseLocalData(), throwsStateError);
    expect(await _readName(desktop), 'Categoria da demonstração');
    gate.complete();
    await pull;
    server.fetchGate = null;

    var stoppedBeforeErase = false;
    await data.eraseLocalData(stopDeviceAutomation: () async {
      stoppedBeforeErase =
          await _readName(desktop) == 'Categoria da demonstração';
    });
    expect(stoppedBeforeErase, isTrue);
    expect(await desktop.select(desktop.categories).get(), isEmpty);
    expect(
        (await desktop
            .customSelect('SELECT * FROM centavento_nas_state')
            .get()),
        isEmpty);
    expect(
        (await desktop
            .customSelect('SELECT * FROM centavento_portable_preferences')
            .get()),
        isEmpty);
    expect(data.connection, isNull);
    expect(data.automaticSync, isFalse);
    expect(server.state.revision, before.revision);
    expect(server.state.rows, before.rows);
    await expectLater(data.sync(), throwsStateError);
  });

  test('política atua nas duas formas de sincronização e respeita a conexão',
      () async {
    final data = await service();
    final phoneSync =
        NasSynchronizer(phone, server, replicaKey: data.connection!.replicaKey);
    expect(data.acceptServerConflicts, isFalse);
    expect(data.automaticSync, isFalse);
    await _name(desktop, 'Categoria original');
    await data.sync();
    await phoneSync.synchronize();
    await _name(desktop, 'Edição local');
    await _name(phone, 'Edição no Servidor');
    await phoneSync.synchronize();

    await expectLater(data.sync(), throwsA(isA<NasSyncConflict>()));
    expect(data.conflict?.conflicts.single.id, 'compartilhada');
    expect(await _readName(desktop), 'Edição local');

    await data.setAcceptServerConflicts(true);
    expect(data.automaticSync, isFalse);
    expect(await _readName(desktop), 'Edição local');
    final manual = await data.sync();
    expect(manual.automaticallyResolved, 1);
    expect(await _readName(desktop), 'Edição no Servidor');

    await data.setAcceptServerConflicts(false);
    await _name(desktop, 'Outra edição local');
    await _name(phone, 'Outra edição no Servidor');
    await phoneSync.synchronize();
    expect(data.conflict, isNull);
    await data.setAutomaticSync(true);
    await _finish(data);
    expect(data.conflict, isNotNull);
    expect(await _readName(desktop), 'Outra edição local');

    await data.setAcceptServerConflicts(true);
    await _finish(data);
    expect(data.lastResolvedConflicts, 1);
    expect(data.conflict, isNull);
    expect(await _readName(desktop), 'Outra edição no Servidor');

    await data.setAutomaticSync(false);
    data.dispose();
    final reopened = await service();
    expect(reopened.acceptServerConflicts, isTrue);
    expect(reopened.lastRevision, isNotNull);
    expect(reopened.lastReceived, greaterThan(0));
    reopened.didChangeAppLifecycleState(AppLifecycleState.paused);
    await reopened.connectNas(NasConnection(Uri.parse('https://localhost:9943'),
        token: _token, fingerprint: _fingerprint));
    expect(reopened.acceptServerConflicts, isFalse);
    expect(reopened.lastRevision, isNull);
    expect(reopened.lastSync, isNull);
    expect(reopened.lastReceived, 0);
    expect(reopened.lastSent, 0);

    await reopened.setAcceptServerConflicts(true);
    expect(reopened.acceptServerConflicts, isTrue);
    await reopened.sync();
    expect(reopened.lastRevision, isNotNull);
    await reopened.disconnectNas();
    expect(reopened.acceptServerConflicts, isFalse);
    expect(reopened.lastRevision, isNull);
    expect(
        sharedPreferences
            .containsKey('centavento.data.acceptServerConflictsFor'),
        isFalse);
  });

  testWidgets('confirma antes de aceitar conflitos e permite voltar à revisão',
      (tester) async {
    final data = (await tester.runAsync(service))!;
    final mobile = defaultTargetPlatform == TargetPlatform.android;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize =
        mobile ? const Size(360, 780) : const Size(1160, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final boundary = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorSchemeSeed: const Color(0xffd8ae66),
          fontFamily: 'DMSans',
          scaffoldBackgroundColor: Colors.black,
        ),
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: FinanceDataControls(),
          ),
        ),
      ),
    ));
    final toggle = find.widgetWithText(
        SwitchListTile, 'Aceitar versão do Servidor em conflitos');
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Aceitar a versão do Servidor em conflitos?'),
        findsOneWidget);
    expect(find.textContaining('Se ele tiver sido excluído'), findsOneWidget);
    await planning.capture(tester, boundary,
        mobile ? 'mobile-conflitos-servidor' : 'windows-conflitos-servidor');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(data.acceptServerConflicts, isFalse);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final confirm = find.text('Aceitar versão do Servidor');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    expect(server.state.revision, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.windows,
      }));
}

Future<void> _finish(FinanceDataService data) async {
  for (var attempt = 0; data.busy && attempt < 100; attempt++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(data.busy, isFalse);
}

Future<void> _name(FinanceDatabase db, String name) =>
    db.into(db.categories).insertOnConflictUpdate(CategoriesCompanion.insert(
          categoryPk: const Value('compartilhada'),
          name: name,
          order: 0,
        ));

Future<String> _readName(FinanceDatabase db) async =>
    (await db.select(db.categories).getSingle()).name;

class _Server implements NasStore {
  NasManifest state = const NasManifest(0, {});
  Completer<void>? fetchGate;

  @override
  Future<NasManifest> fetchState() async {
    await fetchGate?.future;
    return state;
  }

  @override
  Future<int> putState(int baseRevision, NasRows rows) async {
    if (baseRevision != state.revision) throw const NasRevisionChanged();
    state = NasManifest(baseRevision + 1, rows);
    return state.revision;
  }

  @override
  Future<Uint8List> fetchBlob(String digest) => throw UnimplementedError();

  @override
  Future<void> putBlob(String digest, Uint8List bytes) =>
      throw UnimplementedError();
}
