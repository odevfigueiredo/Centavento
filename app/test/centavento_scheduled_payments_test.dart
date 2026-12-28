import 'dart:convert';

import 'package:budget/database/tables.dart';
import 'package:budget/lume/home_layout.dart';
import 'package:budget/lume/scheduled_period.dart';
import 'package:budget/pages/homePage/homePageUpcomingTransactions.dart';
import 'package:budget/pages/upcomingOverdueTransactionsPage.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/transactionEntry/transactionEntry.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'centavento_planning_test.dart' as planning;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late bool closeInTearDown;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    await loadCurrencyJSON();
    planning.portugueseFixture = jsonDecode(await rootBundle.loadString(
        'assets/translations/generated/pt.json')) as Map<String, dynamic>;
  });

  setUp(() async {
    closeInTearDown = true;
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    appStateSettings = await getDefaultPreferences();
    appStateSettings.addAll({
      'appAnimations': AppAnimations.disabled.index,
      'selectedWalletPk': '0',
    });
    database = FinanceDatabase(NativeDatabase.memory());
    await database.into(database.wallets).insert(WalletsCompanion.insert(
          walletPk: const Value('0'),
          name: 'Conta demo',
          order: 0,
          currency: const Value('BRL'),
        ));
  });

  tearDown(() async {
    if (closeInTearDown) {
      await database.close().timeout(const Duration(seconds: 5));
    }
  });

  test('scheduled periods agree for totals and rows across calendar boundaries',
      () async {
    final today = DateTime(2026, 12, 15, 17);
    await database.into(database.categories).insert(
          CategoriesCompanion.insert(
            categoryPk: const Value('rent'),
            name: 'Moradia',
            order: 0,
          ),
        );
    const upcoming = TransactionSpecialType.upcoming;
    for (final (date, amount, kind, paid, skipped) in [
      (DateTime(2024, 10), -10.0, upcoming, false, false),
      (DateTime(2026), -20.0, upcoming, false, false),
      (DateTime(2026, 11, 30, 23, 59), -30.0, upcoming, false, false),
      (DateTime(2026, 12), -40.0, upcoming, false, false),
      (DateTime(2026, 12, 15), -50.0, upcoming, false, false),
      (DateTime(2026, 12, 31, 23, 59), -60.0, upcoming, false, false),
      (DateTime(2027), -70.0, upcoming, false, false),
      (
        DateTime(2027, 1, 31, 23, 59),
        -80.0,
        TransactionSpecialType.subscription,
        false,
        false
      ),
      (DateTime(2027, 2), -90.0, upcoming, false, false),
      (DateTime(2035, 4), -100.0, upcoming, false, false),
      (DateTime(2027, 1, 5), -999.0, upcoming, true, false),
      (DateTime(2027, 1, 5), -999.0, upcoming, false, true),
      (DateTime(2027, 1, 5), -999.0, TransactionSpecialType.debt, false, false),
    ]) {
      await _insert(date, amount, 'Pagamento ${date.month}',
          type: kind, paid: paid, skipped: skipped);
    }
    final allWallets = await database.watchAllWalletsIndexed().first;

    Future<void> expectPayments(
        ScheduledPeriod period, bool? overdue, List<double> amounts,
        {String? search}) async {
      final window = period.window(today, overdue: overdue == true);
      final rows = await database
          .watchAllOverdueUpcomingTransactions(
            overdue,
            window: window,
            searchString: search,
          )
          .first;
      final total = await database
          .watchTotalWithCountOfUpcomingOverdue(
            allWallets: allWallets,
            isOverdueTransactions: overdue,
            window: window,
            searchString: search,
          )
          .first;
      expect(rows.map((row) => row.amount), orderedEquals(amounts));
      expect(total?.count, amounts.length);
      expect(total?.total, amounts.fold(0.0, (a, b) => a + b));
    }

    await expectPayments(ScheduledPeriod.monthly, null, [-70, -80]);
    await expectPayments(ScheduledPeriod.monthly, false, [-70, -80]);
    await expectPayments(ScheduledPeriod.monthly, true, [-40]);
    await expectPayments(
        ScheduledPeriod.yearly, null, [-20, -30, -40, -50, -60]);
    await expectPayments(ScheduledPeriod.yearly, false, [-50, -60]);
    await expectPayments(ScheduledPeriod.yearly, true, [-20, -30, -40]);
    await expectPayments(ScheduledPeriod.total, null,
        [-10, -20, -30, -40, -50, -60, -70, -80, -90, -100]);
    await expectPayments(ScheduledPeriod.monthly, null, [],
        search: 'inexistente');
  });

  test(
      'existing layouts split scheduled cards and save preferences independently',
      () async {
    const windows = HomeLayoutProfile.windows;
    const android = HomeLayoutProfile.android;
    appStateSettings['lumeHomeWindows'] = <String, dynamic>{
      'order': ['wallets', 'ORDER:LEFT', 'overdueUpcoming', 'ORDER:RIGHT'],
      'showOverdueUpcoming': true,
    };
    expect(windows.order.take(5).toList(), [
      'wallets',
      'ORDER:LEFT',
      'overdueUpcoming',
      'overduePayments',
      'ORDER:RIGHT',
    ]);
    expect(windows.isVisible(upcomingCardVisibilityKey), isTrue);
    expect(windows.isVisible(overdueCardVisibilityKey), isTrue);
    expect(android.isVisible(overdueCardVisibilityKey), isFalse);
    await windows.setVisibility(upcomingCardVisibilityKey, false);
    expect(windows.isVisible(upcomingCardVisibilityKey), isFalse);
    expect(windows.isVisible(overdueCardVisibilityKey), isTrue);
    await windows.setScheduledCardPeriod(ScheduledPeriod.yearly,
        overdue: false);
    expect(windows.scheduledCardPeriod(overdue: false), ScheduledPeriod.yearly);
    expect(windows.scheduledCardPeriod(overdue: true), ScheduledPeriod.total);
    expect(
        android.scheduledCardPeriod(overdue: false), ScheduledPeriod.monthly);
    expect(
        isValidHomeLayoutOverride((await getUserSettings())['lumeHomeWindows']),
        isTrue);
  });

  testWidgets('Agendado changes the queried rows when changing period',
      (tester) async {
    planning.resize(tester, const Size(400, 920));
    final wallets = (await tester.runAsync(() async {
      await database
          .into(database.categories)
          .insert(CategoriesCompanion.insert(
            categoryPk: const Value('rent'),
            name: 'Moradia',
            order: 0,
          ));
      final now = DateTime.now();
      await _insert(DateTime(now.year, now.month + 1), -15, 'Próximo ciclo');
      await _insert(DateTime(now.year + 2), -95, 'Pagamento distante');
      return database.getAllWallets();
    }))!;
    await tester.pumpWidget(planning.Harness(
      page: const UpcomingOverdueTransactions(overdueTransactions: null),
      wallets: wallets,
      textScale: 1.3,
      boundary: GlobalKey(),
    ));
    await planning.waitVisible(tester, find.text('Próximo ciclo'));
    expect(find.text('Pagamento distante'), findsNothing);
    final totalChip = find.widgetWithText(
      ChoiceChip,
      planning.portugueseFixture['total'] as String,
    );
    await tester.tap(totalChip);
    await planning.waitVisible(tester, find.text('Pagamento distante'));
    expect(find.text('Próximo ciclo'), findsOneWidget);
    await tester.longPress(find.text('Pagamento distante'));
    await tester.pumpAndSettle();
    expect(globalSelectedID.value['OverdueUpcoming'], hasLength(1));
    final monthChip = find.widgetWithText(
      ChoiceChip,
      planning.portugueseFixture['monthly'] as String,
    );
    await tester.ensureVisible(monthChip);
    await tester.tap(monthChip);
    expect(globalSelectedID.value['OverdueUpcoming'], isEmpty);
    await tester.pump();
    await planning.waitVisible(tester, find.text('Próximo ciclo'));
    expect(find.text('Pagamento distante'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    var closed = false;
    final closing = database.close().then((_) => closed = true);
    for (var i = 0; i < 30 && !closed; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(closed, isTrue, reason: 'Drift should release its query streams.');
    await closing;
    closeInTearDown = false;
  });

  testWidgets('cartão aguarda o novo total após mudar o período',
      (tester) async {
    planning.resize(tester, const Size(390, 800));
    final wallets = (await tester.runAsync(() async {
      await database.into(database.categories).insert(
            CategoriesCompanion.insert(
              categoryPk: const Value('rent'),
              name: 'Moradia',
              order: 0,
            ),
          );
      final now = DateTime.now();
      await _insert(DateTime(now.year, now.month + 1), -15, 'Próximo ciclo');
      await _insert(DateTime(now.year + 2), -95, 'Pagamento distante');
      return database.getAllWallets();
    }))!;
    final boundary = GlobalKey();
    Future<void> pumpCard(ScheduledPeriod period) {
      appStateSettings[upcomingCardPeriodKey] = period.name;
      return tester.pumpWidget(planning.Harness(
        page: const Scaffold(
          body: HomeScheduledPaymentCard(
            profile: HomeLayoutProfile.compact,
            overdue: false,
          ),
        ),
        wallets: wallets,
        textScale: 1,
        boundary: boundary,
      ));
    }

    final oldCount = find.text(
      '2 ' +
          (planning.portugueseFixture['transactions'] as String).toLowerCase(),
    );
    final newCount = find.text(
      '1 ' +
          (planning.portugueseFixture['transaction'] as String).toLowerCase(),
    );
    await pumpCard(ScheduledPeriod.total);
    await planning.waitVisible(tester, oldCount);
    await pumpCard(ScheduledPeriod.monthly);
    expect(oldCount, findsNothing);
    await planning.waitVisible(tester, newCount);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    var closed = false;
    final closing = database.close().then((_) => closed = true);
    for (var i = 0; i < 30 && !closed; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(closed, isTrue);
    await closing;
    closeInTearDown = false;
  });
}

Future<int> _insert(DateTime date, double amount, String name,
        {TransactionSpecialType type = TransactionSpecialType.upcoming,
        bool paid = false,
        bool skipped = false}) =>
    database.into(database.transactions).insert(TransactionsCompanion.insert(
          name: name,
          amount: amount,
          note: '',
          categoryFk: 'rent',
          dateCreated: Value(date),
          originalDateDue: Value(date),
          paid: Value(paid),
          skipPaid: Value(skipped),
          type: Value(type),
        ));
