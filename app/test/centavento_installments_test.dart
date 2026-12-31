import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/installments.dart';
import 'package:budget/lume/attachment_store.dart';
import 'package:budget/widgets/transactionEntry/transactionEntryNote.dart';
import 'package:budget/lume/category_types.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as fixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    fixture.portugueseFixture = jsonDecode(
      await rootBundle.loadString('assets/translations/generated/pt.json'),
    ) as Map<String, dynamic>;
    await loadCurrencyJSON();
    for (final (family, path) in const [
      ('DMSans', 'assets/fonts/DMSans-Regular.ttf'),
      ('DMSans', 'assets/fonts/DMSans-Bold.ttf'),
      ('Inter', 'assets/fonts/Inter-Regular.ttf'),
      ('InstrumentSerif', 'assets/fonts/InstrumentSerif-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
  });

  test('parcels split cents, clamp short months and preserve paid history',
      () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final wallet = await db.into(db.wallets).insertReturning(
          WalletsCompanion.insert(
              walletPk: const Value('0'), name: 'Conta', order: 0),
        );
    final category = await db.into(db.categories).insertReturning(
          CategoriesCompanion.insert(
              categoryPk: const Value('shop'),
              name: 'Compra',
              income: const Value(false),
              order: 0),
        );
    final plans = InstallmentPlans(db);
    final id = await plans.create(
      title: 'Compra teste',
      totalMinor: installmentMinorUnits('10,01', 2),
      count: 3,
      first: DateTime(2028, 1, 31),
      wallet: wallet,
      category: category,
    );
    final query = db.select(db.transactions)
      ..orderBy([(row) => OrderingTerm.asc(row.dateCreated)]);
    final rows = await query.get();
    expect(rows.map((row) => row.dateCreated.day), [31, 29, 31]);
    expect(rows.map((row) => (row.amount * 100).round()), [-334, -334, -333]);
    expect(
        rows.every((row) =>
            !row.paid &&
            row.type == TransactionSpecialType.upcoming &&
            row.dateCreated == row.originalDateDue),
        isTrue);
    await (db.update(db.transactions)
          ..where((row) => row.transactionPk.equals(rows.first.transactionPk)))
        .write(const TransactionsCompanion(paid: Value(true)));
    expect(await plans.renamePending(id, 'Nova compra'), 2);
    expect((await query.get()).map((row) => row.name),
        ['1/3 Compra teste', '2/3 Nova compra', '3/3 Nova compra']);
  });

  test('edits remaining amounts, account and category with a separate schedule',
      () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final original = await db.into(db.wallets).insertReturning(
          WalletsCompanion.insert(
            walletPk: const Value('conta-1'),
            name: 'Conta real',
            order: 0,
            currency: const Value('brl'),
          ),
        );
    final chosen = await db.into(db.wallets).insertReturning(
          WalletsCompanion.insert(
            walletPk: const Value('conta-2'),
            name: 'Conta em dólar',
            order: 1,
            currency: const Value('usd'),
          ),
        );
    final spending = await db.into(db.categories).insertReturning(
          CategoriesCompanion.insert(
            categoryPk: const Value('shop'),
            name: 'Compras',
            order: 0,
          ),
        );
    final category = await db.into(db.categories).insertReturning(
          CategoriesCompanion.insert(
            categoryPk: const Value('equip'),
            name: 'Equipamentos',
            order: 1,
            mainCategoryPk: Value(spending.categoryPk),
          ),
        );
    final plans = InstallmentPlans(db);
    final key = await plans.create(
      title: 'Compra teste',
      totalMinor: 1001,
      count: 3,
      first: DateTime(2028, 1, 31),
      wallet: original,
      category: spending,
    );
    final ordered = db.select(db.transactions)
      ..orderBy([(row) => OrderingTerm.asc(row.transactionPk)]);
    final start = await ordered.get();
    update(Transaction item) => db.update(db.transactions)
      ..where((row) => row.transactionPk.equals(item.transactionPk));
    await update(start.first).write(
        const TransactionsCompanion(paid: Value(true), note: Value('Já paga')));
    await update(start[1]).write(TransactionsCompanion(
      name: const Value('Nome avulso'),
      note: const Value('Vencimento ajustado neste mês'),
      dateCreated: Value(DateTime(2028, 4, 19)),
    ));
    final before = await ordered.get();
    final pending = {start[1].transactionPk, start[2].transactionPk};

    await expectLater(
        plans.updatePending(key, wallet: chosen), throwsFormatException);
    expect(await ordered.get(), before);

    expect(
        await plans.updatePending(key,
            title: 'Compra revisada',
            wallet: chosen,
            category: category,
            totalMinor: 1201,
            expectedPendingIds: pending),
        2);
    final updated = await ordered.get();
    expect(updated.first, before.first);
    expect(updated[1].name, '2/3 Compra revisada');
    expect(updated[2].name, '3/3 Compra revisada');
    expect(updated[1].dateCreated, DateTime(2028, 4, 19));
    expect(updated[1].originalDateDue, DateTime(2028, 2, 29));
    expect(updated[2].dateCreated, DateTime(2028, 3, 31));
    expect(updated[1].note, before[1].note);
    expect(updated[1].walletFk, chosen.walletPk);
    expect(updated[2].walletFk, chosen.walletPk);
    expect(updated[1].categoryFk, spending.categoryPk);
    expect(updated[1].subCategoryFk, category.categoryPk);
    expect(
        updated.skip(1).map((row) => (row.amount * 100).round()), [-601, -600]);

    expect(
        await plans.updatePending(key,
            firstPending: DateTime(2028, 8, 31), expectedPendingIds: pending),
        2);
    final rescheduled = await ordered.get();
    expect(rescheduled.first, before.first);
    expect(rescheduled[1].dateCreated, DateTime(2028, 8, 31));
    expect(rescheduled[2].dateCreated, DateTime(2028, 9, 30));
    expect(rescheduled[2].originalDateDue, DateTime(2028, 9, 30));
    expect(rescheduled[1].note, before[1].note);
    expect(await plans.updatePending(key), 0);

    await update(rescheduled[1])
        .write(const TransactionsCompanion(paid: Value(true)));
    await expectLater(
      plans.updatePending(key, totalMinor: 300, expectedPendingIds: pending),
      throwsFormatException,
    );
    expect((await ordered.get())[2].amount, rescheduled[2].amount);
  });
  test(
      'any imported part edits all matches without changing ids or payment status',
      () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final wallet = await db.into(db.wallets).insertReturning(
          WalletsCompanion.insert(
            walletPk: const Value('conta'),
            name: 'Conta',
            order: 0,
            currency: const Value('brl'),
          ),
        );
    final category = await db.into(db.categories).insertReturning(
          CategoriesCompanion.insert(
            categoryPk: const Value('equipamentos'),
            name: 'Equipamentos',
            order: 0,
          ),
        );
    Future<Transaction> insert({
      required String id,
      required int ordinal,
      required DateTime due,
      bool paid = false,
    }) =>
        db.into(db.transactions).insertReturning(
              TransactionsCompanion.insert(
                transactionPk: Value(id),
                name: '${ordinal.toString().padLeft(2, '0')}/3 Equipamento',
                note: paid ? 'Comprovado' : 'Lembrete',
                amount: -3.34,
                categoryFk: category.categoryPk,
                walletFk: Value(wallet.walletPk),
                dateCreated:
                    Value(paid ? due.add(const Duration(days: 3)) : due),
                originalDateDue: Value(due),
                type: const Value(TransactionSpecialType.upcoming),
                paid: Value(paid),
              ),
            );
    final first = await insert(
        id: 'lume-csv-um', ordinal: 1, due: DateTime(2027, 12, 29), paid: true);
    final second = await insert(
        id: 'lume-csv-dois', ordinal: 2, due: DateTime(2028, 1, 29));
    final third = await insert(
        id: 'lume-csv-tres', ordinal: 3, due: DateTime(2028, 2, 29));
    final unrelated =
        await insert(id: 'avulso', ordinal: 2, due: DateTime(2028, 2, 29));
    final plans = InstallmentPlans(db);
    final series = (await plans.seriesFor(third))!;
    expect(series.rows, [first, second, third]);
    expect(
        await plans.edit(series,
            includePaid: true,
            title: 'Equipamento renovado',
            totalMinor: 1000,
            firstDue: DateTime(2027, 12, 31)),
        3);
    final rows = [
      for (final id in [
        first.transactionPk,
        second.transactionPk,
        third.transactionPk
      ])
        await db.getTransactionFromPk(id),
    ];
    expect(rows.map((row) => row.name), [
      '1/3 Equipamento renovado',
      '2/3 Equipamento renovado',
      '3/3 Equipamento renovado',
    ]);
    expect(
        rows.map((row) => (row.amount.abs() * 100).round()), [334, 333, 333]);
    expect(rows.first.paid, isTrue);
    expect(rows.first.dateCreated, first.dateCreated);
    expect(rows.first.note, 'Comprovado');
    expect(rows.map((row) => row.originalDateDue), [
      DateTime(2027, 12, 31),
      DateTime(2028, 1, 31),
      DateTime(2028, 2, 29),
    ]);
    expect(await db.getTransactionFromPk(unrelated.transactionPk), unrelated);
    expect((await plans.seriesFor(rows.first))?.rows, rows);
    await expectLater(
        plans.edit(series, includePaid: true, title: 'Revisão antiga'),
        throwsFormatException);
  });

  test('conversão preserva cópia, chave, anexo e soma sem duplicar a despesa',
      () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final wallet = await db.into(db.wallets).insertReturning(
        WalletsCompanion.insert(
            walletPk: const Value('0'),
            name: 'Banco',
            order: 0,
            currency: const Value('BRL')));
    final category = await db.into(db.categories).insertReturning(
        CategoriesCompanion.insert(
            categoryPk: const Value('loja'), name: 'Compras', order: 0));
    final first = DateTime(2024, 1, 31);
    final original = await db.into(db.transactions).insertReturning(
        TransactionsCompanion.insert(
            transactionPk: const Value('cópia-ajuste_01'),
            name: 'Cadeira',
            note: 'Compra antiga',
            amount: -10.01,
            categoryFk: 'loja',
            dateCreated: Value(first),
            paid: const Value(true)));
    final file = AttachmentFile.fromBytes(
        'comprovante.txt', Uint8List.fromList([1, 2, 3]));
    final store = AttachmentStore(db);
    await store.apply(original.transactionPk, added: [file], removed: []);
    final plans = InstallmentPlans(db);
    Future<String> convert() => plans.create(
        title: original.name,
        totalMinor: 1001,
        count: 3,
        first: first,
        wallet: wallet,
        category: category,
        draft: original,
        original: original,
        firstPaid: true);
    final key = await convert();
    expect(firstInstallmentId(key), original.transactionPk);
    final rows = await (db.select(db.transactions)
          ..orderBy([(t) => OrderingTerm.asc(t.dateCreated)]))
        .get();
    expect(rows.map((r) => (r.amount * 100).round()), [-334, -334, -333]);
    expect(rows.map((r) => r.paid), [true, false, false]);
    expect(rows.map((r) => r.dateCreated.day), [31, 29, 31]);
    expect(rows.first.note, original.note);
    expect(await store.read(rows.first.transactionPk, file.info), [1, 2, 3]);
    expect((await plans.seriesFor(rows.first))?.rows, rows);
    expect((await plans.seriesFor(rows.last))?.rows, rows);
    await expectLater(convert(), throwsFormatException);
    expect(await plans.renamePending(key, 'Escritório'), 2);
    expect((await plans.watch().first).length, 3);
    expect((await db.getTransactionFromPk(rows.first.transactionPk)).name,
        '1/3 Cadeira');
  });

  testWidgets(
      'descrição longa com anexo abre painel e permite converter a despesa antiga',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings.addAll({
      'appAnimations': AppAnimations.disabled.index,
      'notificationsUpcomingTransactions': false,
      'hasOnboarded': true
    });
    final db = database = FinanceDatabase(NativeDatabase.memory());
    final boundary = GlobalKey();
    fixture.resize(tester, const Size(390, 844));
    final (wallet, original) = (await tester.runAsync(() async {
      final w = await db.into(db.wallets).insertReturning(
          WalletsCompanion.insert(
              walletPk: const Value('0'),
              name: 'Conta principal',
              order: 0,
              currency: const Value('BRL')));
      await db.into(db.categories).insert(CategoriesCompanion.insert(
          categoryPk: const Value('loja'),
          name: 'Casa',
          iconName: const Value('centavento-home.png'),
          order: 0));
      final row = await db.into(db.transactions).insertReturning(
          TransactionsCompanion.insert(
              name: 'Mesa de jantar',
              note: List.generate(
                      55,
                      (i) =>
                          'Item ${i + 1} · Conferir os detalhes da entrega e da montagem no recibo.')
                  .join('\n'),
              amount: -1289.99,
              categoryFk: 'loja',
              dateCreated: Value(DateTime(2024, 2, 10)),
              paid: const Value(true)));
      final image = await rootBundle.load('assets/branding/centavento.png');
      await AttachmentStore(db).apply(row.transactionPk, added: [
        AttachmentFile.fromBytes(
            'Recibo da compra.png', image.buffer.asUint8List())
      ], removed: []);
      return (w, row);
    }))!;
    try {
      await tester.pumpWidget(fixture.Harness(
          boundary: boundary,
          wallets: [wallet],
          textScale: 1,
          page: Scaffold(
              body: Builder(
                  builder: (context) => Center(
                      child: TextButton(
                          onPressed: () => showTransactionDetails(
                              context, original,
                              category: 'Casa',
                              onEdit: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => AddTransactionPage(
                                          routesToPopAfterDelete:
                                              RoutesToPopAfterDelete.One,
                                          transaction: original)))),
                          child: const Text('Abrir detalhes')))))));
      await fixture.waitVisible(tester, find.text('Abrir detalhes'));
      await tester.tap(find.text('Abrir detalhes'));
      await fixture.waitVisible(tester, find.text('Recibo da compra.png'));
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsOneWidget);
      expect(find.byTooltip('Ações do anexo'), findsNothing);
      await fixture.capture(tester, boundary, 'detalhes-lancamento');
      await tester.tap(find.text('Recibo da compra.png'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      Navigator.of(tester.element(find.byType(InteractiveViewer))).pop();
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(const ValueKey('transaction-detail-scroll')),
          const Offset(0, -430));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar lançamento'));
      await tester.pumpAndSettle();
      await fixture.waitVisible(tester, find.text('Parcelado'));
      await fixture.capture(tester, boundary, 'editar-lancamento');
      await tester.ensureVisible(find.text('Parcelado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Parcelado'));
      await tester.pumpAndSettle();
      final count = find.widgetWithText(TextField, 'Número de parcelas');
      await tester.ensureVisible(count);
      await tester.enterText(count, '3');
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(tester.element(find.text('Parcelado')),
          alignment: .1);
      await tester.pumpAndSettle();
      await fixture.capture(tester, boundary, 'converter-compra');
      await tester.tap(find.text('Converter em parcelas').first);
      await tester.pumpAndSettle();
      await fixture.waitVisible(tester, find.text('Converter em parcelas?'));
      await tester
          .tap(find.widgetWithText(FilledButton, 'Converter em parcelas'));
      await tester.pumpAndSettle();
      await fixture.waitVisible(tester, find.text('Abrir detalhes'));
      final saved = await db.select(db.transactions).get();
      expect(saved.length, 3);
      expect(saved.where((r) => r.paid).single.transactionPk,
          original.transactionPk);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      var done = false;
      db.close().then((_) => done = true);
      for (int i = 0; i < 15 && !done; i++) {
        await tester.pump(const Duration(milliseconds: 150));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 12)));
      }
      expect(done, isTrue);
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  test('does not guess a series with duplicated monthly positions', () async {
    final db = FinanceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          walletPk: const Value('0'),
          name: 'Conta',
          order: 0,
        ));
    await db.into(db.categories).insert(CategoriesCompanion.insert(
          categoryPk: const Value('shop'),
          name: 'Compra',
          order: 0,
        ));
    final entries = [
      for (final (id, index, date) in [
        ('a', 1, DateTime(2028, 6, 10)),
        ('b', 2, DateTime(2028, 7, 10)),
        ('c', 2, DateTime(2028, 7, 11)),
      ])
        await db.into(db.transactions).insertReturning(
              TransactionsCompanion.insert(
                transactionPk: Value(id),
                name: '$index/4 Compra',
                note: '',
                amount: -4,
                categoryFk: 'shop',
                type: const Value(TransactionSpecialType.upcoming),
                dateCreated: Value(date),
                originalDateDue: Value(date),
              ),
            ),
    ];
    expect(await InstallmentPlans(db).seriesFor(entries.first), isNull);
  });
  for (final types in [false, true]) {
    testWidgets(
        types
            ? 'classifica pais e filhos separadamente'
            : 'separa parcelas pagas e futuras com centavos exatos',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      sharedPreferences = await SharedPreferences.getInstance();
      appStateSettings = await getDefaultPreferences();
      final db = database = FinanceDatabase(NativeDatabase.memory());
      final boundary = GlobalKey();
      fixture.resize(tester, const Size(390, 844));
      final wallet = (await tester.runAsync(() async {
        final w = await db.into(db.wallets).insertReturning(
            WalletsCompanion.insert(
                walletPk: const Value('0'),
                name: 'Conta principal',
                currency: const Value('BRL'),
                order: 0));
        final category = await db.into(db.categories).insertReturning(
            CategoriesCompanion.insert(
                categoryPk: const Value('shop'),
                name: 'Casa',
                iconName: const Value('centavento-home.png'),
                order: 0));
        for (final name in ['Energia', 'Aluguel', 'Internet']) {
          await db.into(db.categories).insert(CategoriesCompanion.insert(
              categoryPk: Value(name),
              name: name,
              mainCategoryPk: const Value('shop'),
              order: 1));
        }
        await db.into(db.categories).insert(CategoriesCompanion.insert(
            categoryPk: const Value('tr'),
            name: 'Transporte',
            iconName: const Value('centavento-transport.png'),
            order: 2));
        final plans = InstallmentPlans(db);
        final id = await plans.create(
            title: 'Sofá da sala',
            totalMinor: 120001,
            count: 3,
            first: DateTime(2028, 1, 10),
            wallet: w,
            category: category);
        await (db.update(db.transactions)
              ..where((r) => r.transactionPk.equals(firstInstallmentId(id))))
            .write(const TransactionsCompanion(paid: Value(true)));
        await plans.create(
            title: 'Notebook',
            totalMinor: 358800,
            count: 12,
            first: DateTime(2028, 3, 8),
            wallet: w,
            category: category);
        return w;
      }))!;
      try {
        await tester.pumpWidget(fixture.Harness(
            boundary: boundary,
            wallets: [wallet],
            textScale: 1,
            page: types ? CategoryTypesPage(db) : const InstallmentsPage()));
        if (types) {
          await fixture.waitVisible(tester, find.text('Aluguel'));
          await tester.tap(find.byKey(const ValueKey('income-Aluguel')));
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)));
          await tester.pumpAndSettle();
          final rows = await db.select(db.categories).get();
          expect(rows.singleWhere((c) => c.categoryPk == 'Aluguel').income,
              isTrue);
          expect(
              rows.singleWhere((c) => c.categoryPk == 'shop').income, isFalse);
          await fixture.capture(tester, boundary, 'tipos-categorias');
          await tester.enterText(find.byType(TextField), 'aluguel');
          await tester.pumpAndSettle();
          expect(find.text('Energia'), findsNothing);
          expect(find.text('Casa'), findsOneWidget);
        } else {
          await fixture.waitVisible(tester, find.text('Sofá da sala'));
          await tester.pumpAndSettle();
          expect(find.textContaining('4.388,00'), findsOneWidget);
          expect(find.textContaining('1.200,01'), findsOneWidget);
          expect(find.textContaining('Faltam 2'), findsOneWidget);
          await fixture.capture(tester, boundary, 'parcelas-abertas');
          await tester.tap(find.text('Sofá da sala'));
          await tester.pumpAndSettle();
          expect(find.textContaining('Parcela 3/3'), findsOneWidget);
          await tester.tap(find.text('Já pagas'));
          await tester.pumpAndSettle();
          expect(find.text('Notebook'), findsNothing);
          expect(find.textContaining('400,01'), findsWidgets);
          await fixture.capture(tester, boundary, 'parcelas-pagas');
        }
        fixture.resize(tester, const Size(320, 640));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        var closed = false;
        final closing = db.close().then((_) => closed = true);
        for (var tick = 0; !closed && tick < 20; tick++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (!closed) {
            await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 15)));
          }
        }
        expect(closed, isTrue);
        await closing;
      }
    });
  }

  testWidgets('Por vir creates a series and any member opens bulk editing',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings.addAll({
      'hasOnboarded': true,
      'canShowTransactionActionButtonTip': false,
      'notificationsUpcomingTransactions': false,
      'appAnimations': AppAnimations.disabled.index,
    });

    final db = database = FinanceDatabase(NativeDatabase.memory());
    fixture.resize(tester, const Size(390, 845));
    final boundary = GlobalKey();
    final (wallet, category) = (await tester.runAsync(() async {
      final wallet = await db.into(db.wallets).insertReturning(
            WalletsCompanion.insert(
                walletPk: const Value('0'), name: 'Conta', order: 0),
          );
      final category = await db.into(db.categories).insertReturning(
            CategoriesCompanion.insert(
                categoryPk: const Value('equip'),
                name: 'Equipamento',
                order: 0),
          );
      return (wallet, category);
    }))!;
    final query = db.select(db.transactions)
      ..orderBy([(row) => OrderingTerm.asc(row.dateCreated)]);

    try {
      await tester.pumpWidget(fixture.Harness(
        boundary: boundary,
        wallets: [wallet],
        textScale: 1.3,
        page: Scaffold(
          body: Builder(
              builder: (context) => Column(children: [
                    FilledButton(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                            builder: (_) => AddTransactionPage(
                                  routesToPopAfterDelete:
                                      RoutesToPopAfterDelete.One,
                                  selectedDate: DateTime(2028, 1, 31),
                                  selectedTitle: 'Móvel de demonstração',
                                  selectedNotes: 'Anotação de exemplo',
                                  selectedCategory: category,
                                  selectedWallet: wallet,
                                  selectedAmount: -20.01,
                                  startInitialAddTransactionSequence: false,
                                )),
                      ),
                      child: const Text('Novo lançamento teste'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        final parts = await query.get();
                        if (!context.mounted || parts.isEmpty) return;
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                              builder: (_) => AddTransactionPage(
                                    routesToPopAfterDelete:
                                        RoutesToPopAfterDelete.One,
                                    transaction: parts[1],
                                  )),
                        );
                      },
                      child: const Text('Abrir a segunda parcela'),
                    ),
                  ])),
        ),
      ));
      final create = find.text('Novo lançamento teste');
      await fixture.waitVisible(tester, create);
      await tester.tap(create);
      await tester.pumpAndSettle();
      final upcoming = find.text('Por vir').hitTestable();
      await tester.scrollUntilVisible(
        find.text('Por vir'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(upcoming.first);
      await tester.pumpAndSettle();
      final toggle = find.text('Parcelado');
      await Scrollable.ensureVisible(tester.element(toggle), alignment: .45);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      final count = find.widgetWithText(TextField, 'Número de parcelas');
      await tester.ensureVisible(count);
      await tester.enterText(count, '3');
      await tester.pumpAndSettle();
      await fixture.capture(tester, boundary, 'parcelamentos-por-vir');
      await tester.tap(find.text('Criar parcelas').hitTestable());
      await fixture.waitVisible(tester, create);

      final parts = (await tester.runAsync(query.get))!;
      expect(parts.map((row) => row.dateCreated.day), [31, 29, 31]);
      expect(parts.map((row) => (row.amount.abs() * 100).round()),
          [667, 667, 667]);
      expect(parts.map((row) => row.categoryFk).toSet(), {category.categoryPk});
      expect(parts.map((row) => row.note).toSet(), {'Anotação de exemplo'});
      expect(parts.where((row) => row.paid), isEmpty);
      final edit = find.text('Abrir a segunda parcela');
      await tester.tap(edit);
      final all = find.text('Editar toda a série');
      await fixture.waitVisible(tester, all);
      await Scrollable.ensureVisible(tester.element(all), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(all);
      await fixture.waitVisible(
        tester,
        find.text('3 de 3 parcelas disponíveis. 0 já pagas.'),
      );
      final title = find.widgetWithText(TextField, 'Título').last;
      await tester.enterText(title, 'Móvel revisado');
      await fixture.capture(tester, boundary, 'parcelamentos-editar-serie');
      await tester.tap(find.text('Salvar parcelas').hitTestable());
      await fixture.waitVisible(tester, edit);
      expect((await tester.runAsync(query.get))!.map((row) => row.name), [
        '1/3 Móvel revisado',
        '2/3 Móvel revisado',
        '3/3 Móvel revisado',
      ]);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      var done = false;
      db.close().then((_) => done = true);
      for (int i = 0; i < 15 && !done; i++) {
        await tester.pump(const Duration(milliseconds: 150));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 12)));
      }
      expect(done, isTrue);
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));
}
