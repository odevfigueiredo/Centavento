import 'package:budget/lume/play_access.dart';
import 'package:budget/database/tables.dart'
    show FinanceDatabase, TransactionCategory;
import 'package:budget/lume/smart_sync/controller.dart';
import 'package:budget/lume/smart_sync/smart_sync_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'centavento_planning_test.dart' show capture;

class _NoLedger extends Fake implements FinanceDatabase {}

const _package = 'com.nu.production';

SmartItem _item(String name,
    {SmartStatus status = SmartStatus.confirmed,
    SmartOperation operation = SmartOperation.debit,
    bool automatic = false,
    bool conflict = false}) {
  final event = SmartEvent(
      packageName: _package,
      bank: 'Nubank',
      at: DateTime(2026, 2, 14, 15, 30),
      cents: 2500,
      currency: 'BRL',
      status: status,
      operation: operation,
      merchant: name);
  return SmartItem(
    id: name,
    event: event,
    conflict: conflict,
    state: automatic ? SmartState.automatic : SmartState.pending,
    transactionId: automatic ? 'fixture' : null,
    snapshot: automatic ? 'reference' : null,
    decision: SmartEngine.classify(event,
        bindings: const [SmartBinding(packageName: _package, walletId: 'w')],
        rules: const [],
        categories: const {'g': 'Mercado'},
        walletCurrencies: const {'w': 'BRL'},
        duplicate: conflict),
  );
}

class _Controller extends SmartSyncController {
  _Controller({bool setup = false, List<SmartItem> records = const []})
      : super(_NoLedger()) {
    if (setup) {
      status =
          const SmartService(granted: true, connected: true, enabled: true);
      options = const SmartOptions(enabled: true, packages: {_package});
    }
    items = [...records];
    wallets = {'w': 'Conta de teste'};
    currencies = {'w': 'BRL'};
    categories = {'g': 'Mercado', 'g2': 'Restaurantes', 'g3': 'Salário'};
    categories['sub'] = 'Padaria';
    categoryDetails = {
      for (final entry in categories.entries)
        entry.key: TransactionCategory(
            categoryPk: entry.key,
            name: entry.value,
            mainCategoryPk: entry.key == 'sub' ? 'g' : null,
            iconName: entry.key == 'g3'
                ? 'centavento-income.png'
                : 'centavento-groceries.png',
            dateCreated: DateTime(2026),
            order: 0,
            income: entry.key == 'g3')
    };
    incomeCategories = {'g3'};
  }

  int opened = 0, saved = 0;
  SmartEvent? posted;
  String? postedCategory;
  bool remembered = false;
  List<String> batch = [];
  String? linked, undone;

  @override
  Future<void> refresh() async => notifyListeners();
  @override
  Future<void> loadApps() async {
    apps = {_package: 'Nubank', 'local.exemplo': 'Carteira de demonstração'};
    notifyListeners();
  }

  @override
  Future<void> openSettings() async {
    opened++;
    status = const SmartService(granted: true, connected: true);
    notifyListeners();
  }

  @override
  Future<void> save(SmartOptions value) async {
    saved++;
    value.validate();
    options = value;
    status =
        SmartService(granted: true, connected: true, enabled: value.enabled);
    notifyListeners();
  }

  @override
  Future<void> confirm(String id,
      {SmartEvent? event,
      String? walletId,
      String? categoryId,
      bool remember = false,
      DateTime? firstDue}) async {
    posted = event;
    postedCategory = categoryId;
    remembered = remember;
    items = [];
    notifyListeners();
  }

  @override
  Future<void> confirmMany(List<String> ids) async {
    batch = ids;
    notifyListeners();
  }

  @override
  Future<List<SmartMatch>> matches(String id) async => [
        SmartMatch(
            id: 'old',
            title: 'Mercado Existente',
            at: DateTime(2026, 2, 14),
            walletId: 'w',
            currency: 'BRL',
            cents: -2500)
      ];
  @override
  Future<void> link(String id, String transactionId) async {
    linked = transactionId;
    notifyListeners();
  }

  @override
  Future<void> undo(String id) async {
    undone = id;
    notifyListeners();
  }
}

final _preview = GlobalKey();

Future<void> _pump(WidgetTester tester, _Controller c,
    {double width = 380, double scale = 1}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(RepaintBoundary(
      key: _preview,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            fontFamily: 'Inter',
            colorSchemeSeed: const Color(0xffe3c58a)),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        home: SmartSyncPage(controller: c),
      )));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final all = find.text(label);
  if (all.evaluate().isEmpty) {
    await tester.scrollUntilVisible(all, 230,
        scrollable: find.byType(Scrollable).first, maxScrolls: 18);
  }
  final item = all.last;
  if (item.hitTestable().evaluate().isEmpty) await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('revisão separa ícones e salva a subcategoria compatível',
      (tester) async {
    final c = _Controller(setup: true, records: [_item('Mercado Central')]);
    await _pump(tester, c, width: 320, scale: 1.25);
    await _tap(tester, 'Mercado Central');
    final picker = find.byKey(const ValueKey('smart-category-choice'));
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pumpAndSettle();
    await capture(tester, _preview, 'smart-categorias');
    expect(find.text('Salário'), findsNothing);
    expect(find.text('Padaria'), findsNothing);
    await _tap(tester, 'Subcategorias');
    expect(find.text('Padaria'), findsOneWidget);
    expect(find.text('Mercado'), findsOneWidget);
    await capture(tester, _preview, 'smart-subcategorias');
    await _tap(tester, 'Padaria');
    expect(find.text('Mercado › Padaria'), findsOneWidget);
    await _tap(tester, 'Confirmar lançamento');
    expect(c.postedCategory, 'sub');
    expect(tester.takeException(), isNull);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final (name, path) in const [
      ('Inter', 'assets/fonts/Inter-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf')
    ]) {
      await (FontLoader(name)..addFont(rootBundle.load(path))).load();
    }
  });

  testWidgets('consentimento, fontes e teste ficam separados da ativação',
      (tester) async {
    final c = _Controller();
    await _pump(tester, c, width: 320);
    await capture(tester, _preview, 'smart-sync-inicio');
    expect(c.opened, 0);
    await _tap(tester, 'Configurar Smart Sync');
    expect(find.text('Acesso e privacidade'), findsOneWidget);
    await capture(tester, _preview, 'smart-sync-acesso');
    expect(c.opened, 0);
    await _tap(tester, 'Abrir ajustes do Android');
    expect(c.opened, 1);
    await _tap(tester, 'Continuar');
    expect(find.text('Carteira de demonstração'), findsNothing);
    expect(
        tester.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
        isNull);
    await _tap(tester, 'Nubank');
    await _tap(tester, 'Continuar');
    await _tap(tester, 'Vincular conta ou cartão');
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await _tap(tester, 'Conta de teste · BRL');
    await tester.enterText(find.byType(TextFormField).last, '1234');
    await _tap(tester, 'Vincular');
    await capture(tester, _preview, 'smart-sync-vinculos');
    await _tap(tester, 'Continuar');
    expect(find.text('Assistido'), findsOneWidget);
    await capture(tester, _preview, 'smart-sync-modos');
    await _tap(tester, 'Continuar');
    await _tap(tester, 'Executar teste local');
    expect(find.text('Resultado da simulação'), findsOneWidget);
    await capture(tester, _preview, 'smart-sync-diagnostico');
    expect(c.saved, 0);
    expect(c.items, isEmpty);
    await _tap(tester, 'Ativar Smart Sync');
    expect(c.saved, 1);
    expect(c.options.enabled, isTrue);
    expect(c.options.packages, {_package});
    expect(c.options.bindings.single.cardLast4, '1234');
    expect(c.options.mode, SmartMode.assisted);
    expect(find.text('Captura ativa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'colisão detectada na revisão exige nova confirmação antes de gravar',
      (tester) async {
    final c = _Controller(setup: true, records: [_item('Mercado Sintético')]);
    await _pump(tester, c);
    await capture(tester, _preview, 'smart-sync-painel');
    await _tap(tester, 'Mercado Sintético');
    await capture(tester, _preview, 'smart-sync-revisao');
    await tester.enterText(find.byType(TextFormField).last, '1.256,78');
    await _tap(tester, 'Lembrar esta categoria');
    c.items = [c.items.single.copyWith(conflict: true)];
    await c.refresh();
    await tester.pumpAndSettle();
    await _tap(tester, 'Confirmar lançamento');
    expect(c.posted, isNull);
    await _tap(tester, 'Cancelar');
    expect(c.posted, isNull);
    await _tap(tester, 'Confirmar lançamento');
    await _tap(tester, 'Criar mesmo assim');
    expect(c.posted?.cents, 125678);
    expect(c.remembered, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'seleção em lote exclui recusadas, pendentes e operações complexas',
      (tester) async {
    final c = _Controller(setup: true, records: [
      _item('Mercado A'),
      _item('Mercado B'),
      _item('Mercado C', status: SmartStatus.declined),
      _item('Mercado D', status: SmartStatus.pending),
      _item('Mercado E', operation: SmartOperation.invoice),
    ]);
    await _pump(tester, c);
    await _tap(tester, 'Selecionar');
    if (!playAccess.plan.batch) {
      expect(find.bySemanticsLabel('Planos do Centavento'), findsOneWidget);
      expect(c.batch, isEmpty);
      return;
    }
    for (final label in [
      'Mercado A',
      'Mercado B',
      'Mercado C',
      'Mercado D',
      'Mercado E'
    ]) {
      await _tap(tester, label);
    }
    await _tap(tester, 'Confirmar seleção (2)');
    expect(c.batch, isEmpty);
    await _tap(tester, 'Confirmar seleção');
    expect(c.batch, ['Mercado A', 'Mercado B']);
  });

  testWidgets('busca da caixa filtra o estabelecimento sem salvar registros',
      (tester) async {
    final c =
        _Controller(setup: true, records: [_item('Clínica'), _item('Mercado')]);
    await _pump(tester, c);
    await tester.tap(find.byTooltip('Pesquisar movimentações'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'mercado');
    await tester.pumpAndSettle();
    expect(find.text('1 de 2 movimentações'), findsOneWidget);
    expect(find.text('Clínica'), findsNothing);
    expect(c.batch, isEmpty);
    if (playAccess.plan.batch) {
      await _tap(tester, 'Selecionar');
      await _tap(tester, 'Selecionar elegíveis (1)');
      await _tap(tester, 'Confirmar seleção (1)');
      await _tap(tester, 'Confirmar seleção');
      expect(c.batch, ['Mercado']);
    }
  });

  testWidgets('pagamento de fatura só permite conciliar com o extrato',
      (tester) async {
    final c = _Controller(
        setup: true,
        records: [_item('Fatura Exemplo', operation: SmartOperation.invoice)]);
    await _pump(tester, c);
    await _tap(tester, 'Fatura Exemplo');
    expect(find.text('Confirmar lançamento'), findsNothing);
    await _tap(tester, 'Vincular ao extrato');
    await _tap(tester, 'Mercado Existente');
    await _tap(tester, 'Vincular');
    expect(c.linked, 'old');
    expect(c.posted, isNull);
  });

  testWidgets('compra no crédito exige vencimento e evita débito imediato',
      (tester) async {
    final c = _Controller(setup: true, records: [
      _item('Mercado Exemplo', operation: SmartOperation.credit),
    ]);
    await _pump(tester, c);
    await _tap(tester, 'Mercado Exemplo');
    await _tap(tester, 'Confirmar em Por vir');
    expect(c.posted, isNull);
    expect(find.text('Informe o primeiro vencimento.'), findsOneWidget);
    expect(find.text('Confirmar lançamento'), findsNothing);
  });

  testWidgets(
      'valores internacionais são mostrados separadamente para conciliação',
      (tester) async {
    final item =
        _item('Compra internacional', operation: SmartOperation.international);
    final c = _Controller(setup: true, records: [
      item.copyWith(
          event: SmartEvent.fromJson({
        ...item.event.toJson(),
        'quotedAmounts': [
          const SmartMoney('USD', 2512).toJson(),
          const SmartMoney('BRL', 15072).toJson()
        ]
      })),
    ]);
    await _pump(tester, c);
    await _tap(tester, 'Compra internacional');
    expect(find.textContaining('25,12'), findsOneWidget);
    expect(find.textContaining('150,72'), findsOneWidget);
    expect(find.text('Confirmar lançamento'), findsNothing);
  });

  testWidgets('acesso revogado, assinatura trocada e histórico com desfazer',
      (tester) async {
    final c = _Controller(
        setup: true, records: [_item('Mercado Histórico', automatic: true)]);
    c.status = const SmartService(untrusted: {_package}, enabled: true);
    await _pump(tester, c, width: 320, scale: 1.45);
    expect(find.text('Acesso necessário'), findsOneWidget);
    expect(find.textContaining('assinatura mudou'), findsOneWidget);
    await _tap(tester, 'Histórico');
    await _tap(tester, 'Mercado Histórico');
    await _tap(tester, 'Desfazer lançamento');
    expect(c.undone, isNull);
    await _tap(tester, 'Desfazer');
    expect(c.undone, 'Mercado Histórico');
    expect(tester.takeException(), isNull);
  });

  testWidgets('preferências recusam limites invertidos e permitem criar regra',
      (tester) async {
    final c = _Controller(setup: true);
    await _pump(tester, c);
    await tester.tap(find.byTooltip('Preferências do Smart Sync'));
    await tester.pumpAndSettle();
    await capture(tester, _preview, 'smart-sync-preferencias');
    await _tap(tester, 'Limites e retenção');
    await tester.enterText(find.byType(TextFormField).first, '80');
    await _tap(tester, 'Salvar alterações');
    expect(c.saved, 0);
    expect(find.textContaining('Confira os limites'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '40');
    await _tap(tester, 'Salvar alterações');
    expect(c.options.reviewThreshold, 40);
    await _tap(tester, 'Categorização');
    await _tap(tester, 'Criar regra');
    await tester.enterText(find.byType(TextFormField).first, 'Loja de teste');
    final picker = find.byKey(const ValueKey('smart-category-choice'));
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await _tap(tester, 'Mercado');
    await _tap(tester, 'Aplicar');
    await _tap(tester, 'Salvar alterações');
    expect(c.options.rules.single.term, 'Loja de teste');
    expect(c.options.rules.single.categoryId, 'g');
    expect(tester.takeException(), isNull);
  });
}
