import 'package:budget/colors.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart' show appStateSettings;
import 'package:budget/database/tables.dart';
import 'package:budget/lume/duplicate_review.dart';
import 'package:budget/struct/databaseGlobal.dart' show database;
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lume_ui_test.dart' show capture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    appStateSettings = await getDefaultPreferences();
    final font = FontLoader('DMSans')
      ..addFont(rootBundle.load('assets/fonts/DMSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/DMSans-Bold.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  test('groups exact matches and preserves each origin and note', () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await _seed(db);

    final result = await watchDuplicateGroups(db).first;
    expect(result, hasLength(1));
    final group = result.single;
    expect(group.title, 'Pagamento de demonstração');
    expect(group.paid, isTrue);
    expect(group.walletName, 'Conta de teste');
    expect(group.currency, 'brl');
    expect(group.categoryName, 'Compras');
    expect(group.records.map((record) => record.origin), [
      'Importado de CSV pelo Centavento',
      'Outra origem',
    ]);
    expect(group.records.map((record) => record.note),
        ['Nota do CSV', 'Nota local']);
    expect(await db.select(db.transactions).get(), hasLength(5));
  });

  testWidgets('shows details in a 320 px window at 200% text size',
      (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = FinanceDatabase(NativeDatabase.memory());
    database = db;
    await tester.runAsync(() => _seed(db));

    final screenshot = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: screenshot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: getDarkTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const DuplicateReviewPage(),
        )));
    final ready = find.text('1 grupo para revisar');
    for (var i = 0; i < 60 && ready.evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(ready, findsOneWidget);
    final group = find.text('Pagamento de demonstração');
    await tester.scrollUntilVisible(group, 200);
    expect(group, findsOneWidget);
    await tester.tap(group);
    await tester.pumpAndSettle();
    final imported = find.text('Importado de CSV pelo Centavento');
    await tester.ensureVisible(imported);
    expect(imported, findsOneWidget);
    expect(find.text('Outra origem'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Outra origem'));
    await tester.pumpAndSettle();
    await capture(tester, screenshot, 'compacto-duplicidades-200');

    await tester.pumpWidget(const SizedBox.shrink());
    var closed = false;
    final closing = db.close().then((_) => closed = true);
    for (var i = 0; !closed && i < 40; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(closed, isTrue);
    await closing;
  });
}

Future<void> _seed(FinanceDatabase db) async {
  for (final id in ['teste', 'outra']) {
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          walletPk: Value(id),
          name: 'Conta de teste',
          order: 0,
          currency: const Value('brl'),
        ));
  }
  await db.into(db.categories).insert(CategoriesCompanion.insert(
        categoryPk: const Value('compras'),
        name: 'Compras',
        order: 0,
      ));
  final date = DateTime(2026, 1, 31, 9);
  for (final (id, note, paid, dateCreated, wallet) in [
    ('lume-csv-01', 'Nota do CSV', true, date, 'teste'),
    ('local-01', 'Nota local', true, date, 'teste'),
    ('pending', '', false, date, 'teste'),
    ('other-day', '', true, date.add(const Duration(days: 1)), 'teste'),
    ('other-wallet', '', true, date, 'outra'),
  ]) {
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
          transactionPk: Value(id),
          name: 'Pagamento de demonstração',
          amount: -23.90,
          note: note,
          walletFk: Value(wallet),
          categoryFk: 'compras',
          dateCreated: Value(dateCreated),
          paid: Value(paid),
        ));
  }
}
