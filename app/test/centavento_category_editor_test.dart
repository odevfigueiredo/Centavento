import 'dart:convert';
import 'dart:io';

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/pages/addCategoryPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/selectCategoryImage.dart'
    show SelectCategoryImage;
import 'package:budget/widgets/selectColor.dart' show SelectColor;
import 'package:budget/widgets/categoryIcon.dart';
import 'package:budget/widgets/transactionEntry/transactionLabel.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as planning;

final _save = find.byKey(const ValueKey('save-category'));
final _name = find.byKey(const ValueKey('category-name-field'));
final _openEditor = find.byKey(const ValueKey('open-category-editor'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    planning.portugueseFixture = jsonDecode(
      await File('assets/translations/generated/pt.json').readAsString(),
    ) as Map<String, dynamic>;
    await loadCurrencyJSON();
    for (final (family, file) in const [
      ('DMSans', 'assets/fonts/DMSans-Regular.ttf'),
      ('Inter', 'assets/fonts/Inter-Regular.ttf'),
      ('InstrumentSerif', 'assets/fonts/InstrumentSerif-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      final loader = FontLoader(family)..addFont(rootBundle.load(file));
      await loader.load();
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings['appAnimations'] = AppAnimations.disabled.index;
    database = FinanceDatabase(NativeDatabase.memory());
  });

  _categoryTest('usa cores distintas e legíveis na identidade do lançamento',
      (tester) async {
    final date = DateTime(2026, 12, 6);
    final categories = [
      TransactionCategory(
        categoryPk: 'subcategory-1',
        name: 'Moradia',
        dateCreated: date,
        order: 0,
        income: false,
      ),
      TransactionCategory(
        categoryPk: 'subcategory-2',
        name: 'Compras',
        dateCreated: date,
        order: 1,
        income: false,
      ),
      TransactionCategory(
        categoryPk: 'subcategory-3',
        name: 'Alimentação',
        colour: '0xfffa762f',
        emojiIconName: '🍊',
        dateCreated: date,
        order: 2,
        income: false,
      ),
    ];
    final fallback = categoryIdentityColor('subcategory-1', null);
    expect(categoryIdentityColor('subcategory-1', 'invalid'), fallback);

    for (final brightness in Brightness.values) {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.deepPurple,
            brightness: brightness,
            surface:
                brightness == Brightness.dark ? Colors.black : Colors.white,
          ),
        ),
        home: Scaffold(
          body: Builder(builder: (context) {
            return Column(children: [
              for (final category in categories)
                Row(children: [
                  CategoryIcon(
                      category: category, size: 22, tintEnabled: false),
                  TransactionCategoryNameLabel(
                    category: category,
                    transaction: Transaction(
                      transactionPk: category.categoryPk,
                      name: 'Despesa',
                      note: '',
                      amount: -1,
                      categoryFk: category.categoryPk,
                      walletFk: '0',
                      dateCreated: date,
                      income: false,
                      paid: true,
                      skipPaid: false,
                    ),
                    fontSize: 14,
                    textColor: transactionCategoryColor(context, category),
                  ),
                ]),
            ]);
          }),
        ),
      ));
      await tester.pumpAndSettle();

      final colors = <Color>{};
      final surface =
          brightness == Brightness.dark ? Colors.black : Colors.white;
      for (final category in categories) {
        final label = tester.widget<TransactionCategoryNameLabel>(
          find.byWidgetPredicate((widget) =>
              widget is TransactionCategoryNameLabel &&
              widget.category == category),
        );
        final foreground = label.textColor!;
        colors.add(foreground);
        final luminances = [
          foreground.computeLuminance(),
          surface.computeLuminance(),
        ]..sort();
        expect((luminances.last + .05) / (luminances.first + .05),
            greaterThanOrEqualTo(4.5));
      }
      expect(colors, hasLength(3));
      expect(find.text('🍊'), findsOneWidget);
    }
  });

  _categoryTest('creates a category at 320 px with text at 200%',
      (tester) async {
    planning.resize(tester, const Size(320, 800));
    final boundary = await _launch(tester, textScale: 2);
    expect(tester.widget<TextField>(_name).decoration?.labelText, 'Nome');
    await planning.capture(tester, boundary, 'compacto-categoria');

    await tester.tap(_save);
    await tester.pumpAndSettle();
    expect(find.text('Informe um nome.'), findsOneWidget);
    expect(await _readCategories(tester), isEmpty);

    await tester.enterText(_name, '   ');
    await tester.tap(_save);
    await tester.pumpAndSettle();
    expect(find.text('Informe um nome.'), findsOneWidget);
    expect(await _readCategories(tester), isEmpty);

    await tester.enterText(_name, '  Categoria de teste  ');
    await tester.pumpAndSettle();
    expect(find.text('Informe um nome.'), findsNothing);
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Receita'));

    await _tapVisible(tester, find.text('Escolher ícone'));
    await planning.waitVisible(tester, find.byType(SelectCategoryImage));
    expect(find.text('Ícones').hitTestable(), findsOneWidget);
    expect(find.text('Alimentação'), findsOneWidget);
    await planning.capture(tester, boundary, 'compacto-icones');
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Finanças'));
    expect(find.text('Poupança'), findsOneWidget);
    expect(find.text('Combustível'), findsNothing);
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Coloridos'));
    final iconSearch = find.descendant(
      of: find.byType(SelectCategoryImage),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(iconSearch, 'combustivel');
    await tester.pumpAndSettle();
    expect(find.text('Saúde'), findsNothing);
    await tester.ensureVisible(find.text('Combustível'));
    final iconContext = tester.element(find.text('Combustível'));
    await tester.runAsync(() => precacheImage(
          const AssetImage('assets/branding/glyphs-color/fuel.png'),
          iconContext,
        ));
    await tester.pumpAndSettle();
    await planning.capture(tester, boundary, 'compacto-icones-coloridos');
    await _tapVisible(tester, find.text('Combustível'));
    expect(find.byType(SelectCategoryImage), findsNothing);

    await tester.tap(_save);
    await planning.waitVisible(tester, _openEditor);
    final category = (await _readCategories(tester)).single;
    expect(category.name, 'Categoria de teste');
    expect(category.income, isTrue);
    expect(
        category.iconName, centaventoCategoryIconName('fuel', colored: true));
    expect(category.mainCategoryPk, isNull);
    expect(tester.takeException(), isNull);
  });

  _categoryTest('edits a stored category in the desktop layout',
      (tester) async {
    planning.resize(tester, const Size(1360, 860));
    final created = DateTime(2025, 9, 18);
    final original = await tester.runAsync(() async {
      await database.into(database.categories).insert(
            CategoriesCompanion.insert(
              categoryPk: const Value('leisure'),
              name: 'Passeios',
              order: 0,
              dateCreated: Value(created),
              iconName: Value(centaventoCategoryIconName('leisure')),
              income: const Value(false),
            ),
          );
      return database.getCategoryInstance('leisure');
    });
    final boundary = await _launch(tester, category: original);

    expect(tester.widget<TextField>(_name).controller!.text, 'Passeios');
    expect(tester.getTopLeft(find.text('Identificação')).dx,
        lessThan(tester.getTopLeft(find.text('Ícone e cor')).dx));
    expect(tester.getTopLeft(find.text('Identificação')).dy,
        moreOrLessEquals(tester.getTopLeft(find.text('Ícone e cor')).dy));

    await _tapVisible(tester, find.byTooltip('Mais cores'));
    await planning.waitVisible(tester, find.byType(SelectColor));
    Navigator.of(tester.element(find.byType(SelectColor))).pop();
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byTooltip('Jade'));
    await tester.enterText(_name, 'Passeios e cultura');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await planning.capture(tester, boundary, 'windows-editor-categoria');

    await tester.tap(_save);
    await planning.waitVisible(tester, _openEditor);
    final category = (await _readCategories(tester)).single;
    expect(category.categoryPk, 'leisure');
    expect(category.name, 'Passeios e cultura');
    expect(category.dateCreated, created);
    expect(category.iconName, centaventoCategoryIconName('leisure'));
    expect(category.colour, toHexString(const Color(0xFF73BBAB)));
    expect(tester.takeException(), isNull);
  });

  _categoryTest('chooses a parent before writing the subcategory',
      (tester) async {
    planning.resize(tester, const Size(430, 880));
    await tester.runAsync(() async {
      await database.into(database.categories).insert(
            CategoriesCompanion.insert(
              categoryPk: const Value('revenue'),
              name: 'Receitas recorrentes',
              order: 0,
              income: const Value(true),
            ),
          );
    });

    await _launch(tester);
    await tester.enterText(_name, 'Juros');
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Subcategoria'));
    await tester.tap(_save);
    await planning.waitVisible(tester, find.text('Receitas recorrentes'));
    expect((await _readCategories(tester)).single.categoryPk, 'revenue');

    final parent = find.text('Receitas recorrentes');
    final search = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Buscar categoria',
    );
    await tester.enterText(search, 'inexistente');
    await planning.waitVisible(
        tester, find.text('Nenhuma categoria principal encontrada.'));
    expect(parent, findsNothing);
    await tester.enterText(search, 'recorrentes');
    await _tapVisible(tester, parent);
    expect(search, findsNothing);
    await planning.waitVisible(tester, parent);
    expect(find.text('Receitas recorrentes'), findsOneWidget);
    expect((await _readCategories(tester)).single.categoryPk, 'revenue');

    await _tapVisible(tester, find.text('Escolher ícone'));
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Emoji'));
    await tester.enterText(
        find.byKey(const ValueKey('category-device-emoji')), '👩🏽‍💻');
    await _tapVisible(tester, find.text('Usar emoji'));
    await tester.tap(_save);
    await planning.waitVisible(tester, _openEditor);
    final child = (await _readCategories(tester))
        .singleWhere((category) => category.name == 'Juros');
    expect(child.mainCategoryPk, 'revenue');
    expect(child.income, isTrue);
    expect(child.emojiIconName, '👩🏽‍💻');
    expect(child.iconName, isNull);
    expect(tester.takeException(), isNull);
  });
}

void _categoryTest(
  String description,
  Future<void> Function(WidgetTester) exercise,
) {
  testWidgets(description, (tester) async {
    try {
      await exercise(tester);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => database.close().timeout(const Duration(seconds: 3)),
      );
    }
  });
}

Future<GlobalKey> _launch(WidgetTester tester,
    {double textScale = 1, TransactionCategory? category}) async {
  final boundary = GlobalKey();
  await tester.pumpWidget(planning.Harness(
    boundary: boundary,
    page: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: FilledButton(
            key: const ValueKey('open-category-editor'),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (context) => AddCategoryPage(
                  category: category,
                  routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                ),
              ),
            ),
            child: const Text('Abrir editor de categoria'),
          ),
        ),
      ),
    ),
    wallets: const [],
    textScale: textScale,
  ));
  await planning.waitVisible(tester, _openEditor);
  await tester.tap(_openEditor);
  await tester.pumpAndSettle();
  await planning.waitVisible(tester, _name);
  expect(tester.takeException(), isNull);
  return boundary;
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await planning.waitVisible(tester, finder);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<List<TransactionCategory>> _readCategories(WidgetTester tester) async =>
    (await tester.runAsync(() => database.select(database.categories).get()))!;
