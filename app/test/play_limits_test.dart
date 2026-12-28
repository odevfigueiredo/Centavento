import 'package:budget/database/initializeDefaultDatabase.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/lume/play_categories.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/lume/smart_sync/controller.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    database = FinanceDatabase(NativeDatabase.memory());
    await database.into(database.wallets).insert(WalletsCompanion.insert(
        walletPk: const Value('0'), name: 'Conta', order: 0));
  });

  tearDown(() async => database.close());

  test('Play starter names and parents never use a custom slot', () async {
    final defaults = starterCategories(portuguese: true);
    expect(defaults.where((c) => c.mainCategoryPk == null), hasLength(5));
    expect(defaults.where((c) => c.mainCategoryPk != null), hasLength(4));
    expect(defaults.map((c) => c.categoryPk).toSet(), hasLength(9));
    for (final item in defaults) {
      if (item.mainCategoryPk != null) {
        expect(
            defaults.any((c) =>
                c.categoryPk == item.mainCategoryPk &&
                c.mainCategoryPk == null),
            isTrue);
      }
      expect(canRenameCategory(Plan.free, item.categoryPk), isFalse);
      expect(canRenameCategory(Plan.plus, item.categoryPk), isTrue);
      expect(isIncludedCategory(item.categoryPk), isTrue);
    }
    expect(canRenameCategory(Plan.free, 'custom'), isTrue);
    expect(canRenameCategory(Plan.free, '7'), isFalse);
    expect(canRenameCategory(Plan.free, null), isTrue);
  });

  if (isPlayEdition) {
    test('Play seeds the same nine items and does not reset an edited name',
        () async {
      appStateSettings = {'locale': 'pt', 'sharedBudgets': false};
      await initializeDefaultDatabase();
      final rows = await database.getAllCategories(includeSubCategories: true);
      expect(rows, hasLength(9));
      final market = rows.singleWhere((c) => c.name == 'Mercado');
      expect(market.mainCategoryPk, '2');
      expect(rows.where((c) => c.income).single.name, 'Renda');
      await database.createOrUpdateCategory(market.copyWith(name: 'Feira'));
      await initializeDefaultDatabase();
      final kept = await database.getAllCategories(includeSubCategories: true);
      expect(kept, hasLength(9));
      expect(kept.singleWhere((c) => c.categoryPk == market.categoryPk).name,
          'Feira');
      expect((await database.select(database.transactions).get()), isEmpty);
    });
  }

  test('restoring Smart Sync settings cannot enable automatic activity on Free',
      () async {
    final smart = SmartSyncController(database);
    smart.options = const SmartOptions(mode: SmartMode.intelligent);
    expect(smart.effectiveMode,
        isPlayEdition ? SmartMode.assisted : SmartMode.intelligent);
    if (isPlayEdition) {
      await smart.confirmMany(['test']);
      expect(smart.error, contains('Plus'));
      expect((await database.select(database.transactions).get()), isEmpty);
    }
    smart.dispose();
  });

  testWidgets(
      'quota screens preserve existing records and separate category counts',
      (tester) async {
    await tester.runAsync(() async {
      await database.into(database.categories).insert(
          CategoriesCompanion.insert(
              categoryPk: const Value('1'),
              name: 'Padrão renomeado',
              order: 0));
      for (var i = 0; i < 1; i++) {
        await database.into(database.categories).insert(
            CategoriesCompanion.insert(
                categoryPk: Value('own$i'),
                name: 'Personalizada $i',
                order: i));
      }
      for (var i = 0; i < 2; i++) {
        await database.into(database.categories).insert(
            CategoriesCompanion.insert(
                categoryPk: Value('sub$i'),
                name: 'Sub $i',
                mainCategoryPk: const Value('own0'),
                order: i));
      }
      for (var i = 0; i < 2; i++) {
        await database.into(database.objectives).insert(
            ObjectivesCompanion.insert(name: 'Meta $i', amount: 100, order: i));
      }
      await database.into(database.budgets).insert(BudgetsCompanion.insert(
          name: 'Mês',
          amount: 200,
          startDate: DateTime(2026, 12),
          endDate: DateTime(2026, 12, 31),
          order: 0,
          periodLength: 31));
    });
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      context = c;
      return const Scaffold(body: Text('Rascunho'));
    })));
    Future<void> check(Future<bool> Function() guard, String name) async {
      late Future<bool> allowed;
      await tester.runAsync(() async {
        allowed = guard();
        await database.customSelect('SELECT 1').get();
      });
      await tester.pumpAndSettle();
      if (isPlayEdition) {
        expect(
            find.textContaining(name == 'categorias personalizadas'
                ? 'Crie categorias próprias com Plus'
                : 'limite de $name'),
            findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(await tester.runAsync(() => allowed), !isPlayEdition);
      expect(find.text('Rascunho'), findsOneWidget);
    }

    await check(
        () => checkCategoryLimit(context, false), 'categorias personalizadas');
    await check(() => checkCategoryLimit(context, true), 'subcategorias');
    await check(() => checkBudgetLimit(context), 'orçamentos');
    await check(() => checkGoalLimit(context), 'metas');
    await tester.runAsync(() async {
      expect(
          (await database.getAllCategories(includeSubCategories: true)).length,
          4);
      expect((await database.getAllBudgets()).length, 1);
      await (database.delete(database.categories)
            ..where((c) => c.categoryPk.equals('own0')))
          .go();
      await (database.delete(database.categories)
            ..where((c) => c.mainCategoryPk.equals('own0')))
          .go();
      expect(await checkCategoryLimit(context, true), isTrue);
      expect(
          (await database.getAllObjectives(objectiveType: ObjectiveType.goal))
              .length,
          2);
    });
    await check(
        () => checkCategoryLimit(context, false), 'categorias personalizadas');
  });
}
