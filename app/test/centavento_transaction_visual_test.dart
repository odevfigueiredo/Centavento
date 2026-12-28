import 'dart:convert';
import 'dart:io';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/attachment_store.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/transactionAttachments.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as planning;

const _receiptName = 'Comprovante de compras para conferência.pdf';
const _photoName = 'Cupom do mercado.png';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    planning.portugueseFixture = jsonDecode(
      await File('assets/translations/generated/pt.json').readAsString(),
    ) as Map<String, dynamic>;
    await loadCurrencyJSON();
    for (final (font, files) in const [
      (
        'DMSans',
        ['assets/fonts/DMSans-Regular.ttf', 'assets/fonts/DMSans-Bold.ttf']
      ),
      ('Inter', ['assets/fonts/Inter-Regular.ttf']),
      ('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']),
    ]) {
      final loader = FontLoader(font);
      for (final file in files) {
        loader.addFont(rootBundle.load(file));
      }
      await loader.load();
    }
  });

  testWidgets('transaction attachments remain usable at 320 px with large text',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings.addAll({
      'appAnimations': AppAnimations.disabled.index,
      'hasOnboarded': true,
      'selectedWalletPk': '0',
      'customNumberFormat': true,
      'numberFormatDelimiter': '.',
      'numberFormatDecimal': ',',
      'use24HourFormat': '24-hour',
    });
    database = FinanceDatabase(NativeDatabase.memory());

    final boundary = GlobalKey();
    final store = AttachmentStore(database);

    try {
      final (wallets, entry) = (await tester.runAsync(() async {
        await database.into(database.wallets).insert(WalletsCompanion.insert(
              walletPk: const Value('0'),
              name: 'Conta de demonstração',
              order: 0,
              currency: const Value('BRL'),
            ));
        await database
            .into(database.categories)
            .insert(CategoriesCompanion.insert(
              categoryPk: const Value('market'),
              name: 'Mercado',
              order: 0,
              income: const Value(false),
              iconName: const Value('centavento-groceries.png'),
            ));
        final now = DateTime.now();
        final day = DateTime(now.year - 1, 11, 28, 10, 20);
        await database
            .into(database.transactions)
            .insert(TransactionsCompanion.insert(
              transactionPk: const Value('receipt'),
              name: 'Compras da semana',
              note: 'Compra de demonstração',
              amount: -150,
              categoryFk: 'market',
              dateCreated: Value(day),
              originalDateDue: Value(day),
              paid: const Value(true),
            ));
        await store.apply('receipt', added: [
          AttachmentFile.fromBytes(
            _receiptName,
            Uint8List.fromList(
                utf8.encode('%PDF-1.4\n% Documento de demonstração\n')),
          ),
          AttachmentFile.fromBytes(
            _photoName,
            (await rootBundle.load('assets/branding/centavento.png'))
                .buffer
                .asUint8List(),
          ),
        ], removed: const []);
        return (
          await database.getAllWallets(),
          await database.getTransactionFromPk('receipt')
        );
      }))!;

      final open = find.text('Abrir lançamento');
      final launch = Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => AddTransactionPage(
                    transaction: entry,
                    routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                  ),
                ),
              ),
              child: const Text('Abrir lançamento'),
            ),
          ),
        ),
      );
      Future<void> resize(Size size, double textScale) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(planning.Harness(
          page: launch,
          wallets: wallets,
          textScale: textScale,
          boundary: boundary,
        ));
        await tester.pumpAndSettle();
      }

      final editor = find.byType(AddTransactionPage);
      final attachmentPanel = find.byType(TransactionAttachments);
      await resize(const Size(1360, 900), 1);
      await planning.waitVisible(tester, open);
      await tester.runAsync(() => precacheImage(
            const AssetImage('assets/branding/glyphs/groceries.png'),
            tester.element(open),
          ));
      await tester.tap(open);
      await tester.pump();
      await planning.waitVisible(tester, find.text(_receiptName));
      await planning.waitVisible(tester, find.text('Mercado'));
      await tester.pumpAndSettle();
      expect(find.textContaining('150,00'), findsWidgets);
      expect(find.textContaining('28 de novembro'), findsOneWidget);
      await planning.capture(tester, boundary, 'windows-lancamento-anexos');

      await resize(const Size(320, 820), 1.6);
      await tester.ensureVisible(attachmentPanel);
      await tester.pumpAndSettle();
      expect(find.text('28/11/2025'), findsOneWidget);
      await planning.capture(tester, boundary, 'compacto-lancamento-anexos');
      await resize(const Size(320, 820), 2);
      final addAttachment = find.text('Adicionar anexo');
      await tester.ensureVisible(addAttachment);
      await tester.pumpAndSettle();
      expect(addAttachment.hitTestable(), findsOneWidget);

      final menu = find
          .ancestor(
            of: find.text(_receiptName),
            matching:
                find.byWidgetPredicate((w) => w is Row && w.key is ValueKey),
          )
          .first;
      final actions =
          find.descendant(of: menu, matching: find.byTooltip('Ações do anexo'));
      final remove = find.text('Remover');
      Future<void> markRemoval() async {
        await tester.ensureVisible(actions);
        await tester.pumpAndSettle();
        await tester.tap(actions);
        await tester.pumpAndSettle();
        expect(find.text('Salvar cópia'), findsOneWidget);
        await tester.tap(remove);
        await tester.pumpAndSettle();
        expect(find.text(_receiptName), findsNothing);
      }

      await markRemoval();
      expect(await tester.runAsync(() => store.list('receipt')), hasLength(2));
      await tester.tap(find.text('Desfazer'));
      await tester.pumpAndSettle();
      expect(find.text(_receiptName), findsOneWidget);

      final preview = find.text(_photoName);
      await tester.ensureVisible(preview);
      await tester.pumpAndSettle();
      await tester.tap(preview);
      await planning.waitVisible(tester, find.byType(AlertDialog));
      expect(
          find.descendant(
              of: find.byType(AlertDialog), matching: find.byType(Image)),
          findsOneWidget);
      Navigator.of(tester.element(find.byType(AlertDialog))).pop();
      await tester.pumpAndSettle();

      await markRemoval();
      final save = find.text('Salvar alterações');
      expect(save.hitTestable(), findsOneWidget);
      await tester.tap(save);
      await planning.waitVisible(tester, open);
      await tester.pump(const Duration(milliseconds: 420));
      expect(editor, findsNothing);
      expect(
          (await tester.runAsync(() => store.list('receipt')))!.single.fileName,
          _photoName);
      final updated = (await tester.runAsync(
        () => database.getTransactionFromPk('receipt'),
      ))!;
      expect(updated.amount, entry.amount);
      expect(updated.dateCreated, entry.dateCreated);
      expect(updated.note, entry.note);
      expect(updated.paid, entry.paid);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      var closed = false;
      final closing = database.close().then((_) => closed = true);
      for (var tick = 0; tick < 30 && !closed; tick++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(() => Future<void>.delayed(
              const Duration(milliseconds: 20),
            ));
      }
      expect(closed, isTrue, reason: 'Database must close after unmounting');
      await closing;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
}
