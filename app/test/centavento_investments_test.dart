import 'dart:io';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/data_storage.dart';
import 'package:budget/lume/investment_book.dart';
import 'package:budget/lume/investments_page.dart';
import 'package:budget/lume/nas_sync.dart';
import 'package:budget/lume/portable_preferences.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as planning show capture, waitVisible;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    for (final (family, path) in const [
      ('Inter', 'assets/fonts/Inter-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      final font = FontLoader(family)..addFont(rootBundle.load(path));
      await font.load();
    }
  });

  const original = InvestmentPosition(
    id: '2155be7a-d504-46af-bd51-d5b606289b58',
    name: 'Reserva',
    kind: InvestmentKind.fixedIncome,
    currency: 'BRL',
    decimals: 2,
    investedMinor: 100000,
    valueMinor: 112500,
    institution: 'Instituição de teste',
  );
  const edited = InvestmentPosition(
    id: '2155be7a-d504-46af-bd51-d5b606289b58',
    name: 'Reserva atualizada',
    kind: InvestmentKind.savings,
    currency: 'BRL',
    decimals: 2,
    investedMinor: 100000,
    valueMinor: 114700,
    institution: '',
  );
  const secondPosition = InvestmentPosition(
    id: '6a5c7263-0716-485a-894d-0a2f62ac8af1',
    name: 'Exterior',
    kind: InvestmentKind.equities,
    currency: 'USD',
    decimals: 2,
    investedMinor: 11000,
    valueMinor: 12200,
    institution: '',
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
  });

  tearDown(() {
    portablePreferenceWriter = null;
  });

  test('valida valores em reais e chaves únicas da carteira', () {
    expect(investmentMinorUnits('1.250,40', 2), 125040);
    expect(investmentMinorUnits('1250.40', 2), 125040);
    expect(investmentMinorUnits('12,345', 2), isNull);
    expect(investmentMinorUnits('0,01', 2), 1);
    expect(investmentMinorUnits('12345', 0), 12345);
    expect(investmentMinorUnits('-1,00', 2), isNull);
    expect(investmentMinorUnits('5000000000000000000000', 2), isNull);
    expect(parseInvestmentNumber('NaN'), isNull);
    expect(parseInvestmentNumber('1e100'), isNull);
    final key = investmentPositionPreferencePrefix + original.id;
    expect(isInvestmentPositionPreferenceKey(key), isTrue);
    expect(
        isInvestmentPositionPreferenceKey('lumeInvestment:invalid'), isFalse);
    expect(isInvestmentPositionPreferenceValue(key, original.toJson()), isTrue);
    expect(isInvestmentPositionPreferenceValue(key, secondPosition.toJson()),
        isFalse);
  });

  test('compõe taxas efetivas e contabiliza o aporte ao fim do período', () {
    final monthly = simulateCompoundInterest(
      principal: 1000,
      regularContribution: 100,
      ratePercent: 10,
      rateInterval: InvestmentInterval.month,
      contributionInterval: InvestmentInterval.month,
      months: 2,
    );
    expect(monthly.length, 3);
    expect(monthly.first.balance, 1000);
    expect(monthly[1].balance, closeTo(1200, .001));
    expect(monthly.last.balance, closeTo(1420, .001));
    expect(monthly.last.contributed, 1200);

    final annual = simulateCompoundInterest(
      principal: 1000,
      regularContribution: 100,
      ratePercent: 12,
      rateInterval: InvestmentInterval.year,
      contributionInterval: InvestmentInterval.year,
      months: 24,
    );
    expect(annual[11].contributed, 1000);
    expect(annual[12].balance, closeTo(1220, .001));
    expect(annual.last.balance, closeTo(1466.4, .001));
    expect(annual.last.contributed, 1200);

    expect(
        simulateCompoundInterest(
          principal: 1000,
          regularContribution: 0,
          ratePercent: -10,
          rateInterval: InvestmentInterval.year,
          contributionInterval: InvestmentInterval.month,
          months: 12,
        ).last.balance,
        closeTo(900, .001));
    expect(
        () => simulateCompoundInterest(
              principal: 1000,
              regularContribution: 0,
              ratePercent: -100,
              rateInterval: InvestmentInterval.month,
              contributionInterval: InvestmentInterval.month,
              months: 12,
            ),
        throwsFormatException);
    expect(
        () => simulateCompoundInterest(
              principal: 1000,
              regularContribution: 0,
              ratePercent: 999,
              rateInterval: InvestmentInterval.month,
              contributionInterval: InvestmentInterval.month,
              months: 600,
            ),
        throwsFormatException);
  });

  test('edita e remove com controle de versão e inclui a posição no backup',
      () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await PortablePreferences(db).initialize();
    final store = InvestmentStore(db);
    final initial = await store.watch().first;
    expect(initial, isEmpty);
    await store.save(original);
    expect((await store.watch().first).single.name, original.name);
    await store.save(edited, previous: original);
    await expectLater(store.delete(original), throwsStateError);

    final directory =
        await Directory.systemTemp.createTemp('centavento-carteira-');
    addTearDown(() => directory.delete(recursive: true));
    final snapshot = await createDataSnapshot(db, directory, 'carteira.sqlite');
    final replica = FinanceDatabase(NativeDatabase(snapshot));
    addTearDown(replica.close);
    final recovered = (await InvestmentStore(replica).watch().first).single;
    expect(recovered.toJson(), edited.toJson());

    await store.delete(edited);
    expect(await store.watch().first, isEmpty);
    expect(await db.select(db.transactions).get(), isEmpty);
  });

  test('sincroniza criação, edição e exclusão pelos dois dispositivos',
      () async {
    final desktop = FinanceDatabase(NativeDatabase.memory());
    final phone = FinanceDatabase(NativeDatabase.memory());
    addTearDown(desktop.close);
    addTearDown(phone.close);
    await PortablePreferences(desktop).initialize();
    await PortablePreferences(phone).initialize();
    final remote = _TestServer();
    final syncDesktop = NasSynchronizer(desktop, remote,
        replicaKey: 'desktop', portablePreferenceKeys: portablePreferenceKeys);
    final syncPhone = NasSynchronizer(phone, remote,
        replicaKey: 'phone', portablePreferenceKeys: portablePreferenceKeys);

    await InvestmentStore(desktop).save(original);
    await syncDesktop.synchronize();
    await syncPhone.synchronize();
    expect((await InvestmentStore(phone).watch().first).single.toJson(),
        original.toJson());

    await InvestmentStore(phone).save(edited, previous: original);
    await InvestmentStore(desktop).save(secondPosition);
    await syncDesktop.synchronize();
    await syncPhone.synchronize();
    await syncDesktop.synchronize();
    for (final device in [desktop, phone]) {
      final book = await InvestmentStore(device).watch().first;
      expect(book.map((position) => position.toJson()),
          unorderedEquals([edited.toJson(), secondPosition.toJson()]));
    }

    await InvestmentStore(desktop).delete(edited);
    await syncDesktop.synchronize();
    await syncPhone.synchronize();
    expect((await InvestmentStore(phone).watch().first).single.toJson(),
        secondPosition.toJson());
  });

  testWidgets('calcula e alterna as visões no celular e no desktop',
      (tester) async {
    final db = FinanceDatabase(NativeDatabase.memory());
    database = db;
    await tester.runAsync(() async {
      await PortablePreferences(db).initialize();
      await InvestmentStore(db).save(original);
      await InvestmentStore(db).save(secondPosition);
    });
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    final screenshotBoundary = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: screenshotBoundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorSchemeSeed: const Color(0xffdfb86e),
          scaffoldBackgroundColor: Colors.black,
          fontFamily: 'Inter',
        ),
        home: const InvestmentsPage(backButton: false),
      ),
    ));
    await planning.waitVisible(tester, find.text('Valor atual · BRL'));
    expect(find.text('Valor atual · BRL'), findsOneWidget);
    expect(find.text('Valor atual · USD'), findsOneWidget);
    await planning.capture(tester, screenshotBoundary, 'mobile-carteira');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Simulador'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '1000');
    await tester.enterText(fields.at(3), '12');
    final calculate = find.text('Calcular projeção');
    await tester.ensureVisible(calculate);
    await tester.pumpAndSettle();
    await tester.tap(calculate);
    await tester.pumpAndSettle();
    expect(find.text('Saldo projetado'), findsOneWidget);
    expect(find.text('Fim da projeção'), findsOneWidget);

    final annual = find.widgetWithText(ChoiceChip, 'Visão anual');
    await tester.ensureVisible(annual);
    await tester.pumpAndSettle();
    await tester.tap(annual);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(annual).selected, isTrue);
    await planning.capture(tester, screenshotBoundary, 'mobile-investimentos');

    tester.view.physicalSize = const Size(1240, 880);
    await tester.pumpAndSettle();
    final details = find.text('Detalhar projeção');
    await tester.ensureVisible(details);
    await tester.pumpAndSettle();
    await planning.capture(tester, screenshotBoundary, 'desktop-investimentos');
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.text('Evolução anual'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.text('Ano 1')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
    await planning.capture(
        tester, screenshotBoundary, 'desktop-projecao-investimentos');

    await tester.pumpWidget(const SizedBox.shrink());
    final closing = db.close();
    await tester.pumpAndSettle();
    await closing;
  });

  testWidgets('editor de aplicação cabe com texto a 200% e teclado',
      (tester) async {
    final db = FinanceDatabase(NativeDatabase.memory());
    database = db;
    await tester.runAsync(() => PortablePreferences(db).initialize());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    try {
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const InvestmentsPage(backButton: false),
      ));
      final newPosition = find.text('Nova aplicação');
      await planning.waitVisible(tester, newPosition);
      await tester.tap(newPosition);
      await tester.pumpAndSettle();
      final name = find.byType(TextFormField).first;
      await tester.enterText(name, 'Renda fixa de teste');
      tester.view.viewInsets = const FakeViewPadding(bottom: 400);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final save = find.widgetWithText(FilledButton, 'Salvar');
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(200));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      final closing = db.close();
      await tester.pumpAndSettle();
      await closing;
    }
  });

  testWidgets('reabre a carteira atualizada sem perder a simulação',
      (tester) async {
    final db = FinanceDatabase(NativeDatabase.memory());
    database = db;
    final store = InvestmentStore(db);
    await tester.runAsync(() async {
      await PortablePreferences(db).initialize();
      await store.save(original);
      await store.save(secondPosition);
    });
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);

    try {
      await tester.pumpWidget(
        const MaterialApp(home: InvestmentsPage(backButton: false)),
      );
      await planning.waitVisible(tester, find.text('Valor atual · BRL'));
      expect(find.textContaining('1.125,00'), findsWidgets);

      final wallet = find.widgetWithText(ChoiceChip, 'Carteira');
      final simulator = find.widgetWithText(ChoiceChip, 'Simulador');
      await tester.tap(simulator);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '1500');
      await tester.runAsync(() => store.save(edited, previous: original));

      await tester.ensureVisible(wallet);
      await tester.pumpAndSettle();
      await tester.tap(wallet);
      await tester.pump();
      await planning.waitVisible(tester, find.textContaining('1.147,00'));
      expect(find.text('Valor atual · USD'), findsOneWidget);

      tester.view.physicalSize = const Size(1240, 880);
      await tester.pumpAndSettle();
      for (var attempt = 0; attempt < 2; attempt++) {
        await tester.tap(simulator);
        await tester.pumpAndSettle();
        final initialAmount = tester.widget<EditableText>(
          find.byType(EditableText).first,
        );
        expect(initialAmount.controller.text, '1500');

        await tester.tap(wallet);
        await tester.pumpAndSettle();
        expect(find.text('Reserva atualizada'), findsOneWidget);
        expect(find.text('Exterior'), findsOneWidget);
      }
      await tester.runAsync(() => store.save(original, previous: edited));
      await planning.waitVisible(tester, find.textContaining('1.125,00'));
      expect(find.text('Reserva'), findsOneWidget);
      expect(find.text('Reserva atualizada'), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      final closing = db.close();
      await tester.pumpAndSettle();
      await closing;
    }
  });
}

class _TestServer implements NasStore {
  NasManifest _state = const NasManifest(0, {});

  @override
  Future<NasManifest> fetchState() async => _state;

  @override
  Future<int> putState(int baseRevision, NasRows rows) async {
    if (baseRevision != _state.revision) throw const NasRevisionChanged();
    _state = NasManifest(baseRevision + 1, rows);
    return _state.revision;
  }

  @override
  Future<Uint8List> fetchBlob(String digest) => throw UnimplementedError();

  @override
  Future<void> putBlob(String digest, Uint8List bytes) =>
      throw UnimplementedError();
}
