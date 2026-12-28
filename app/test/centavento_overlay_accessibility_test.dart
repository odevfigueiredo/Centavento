import 'package:budget/database/tables.dart' show AllWallets;
import 'package:budget/functions.dart'
    show convertToMoney, getAmountFromString, getDecimalSeparator;
import 'package:budget/pages/transactionFilters.dart'
    show parseSearchQueryForAmountText;
import 'package:budget/widgets/amountRangeSlider.dart';
import 'package:budget/widgets/radioItems.dart';
import 'package:budget/widgets/selectChips.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:provider/provider.dart';
import 'package:budget/lume/dashboard_pinned_cards.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:expandable_page_view/expandable_page_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    appStateSettings = await getDefaultPreferences();
    appStateSettings['appAnimations'] = AppAnimations.disabled.index;
  });

  test('busca mantém a precisão digitada e rejeita texto e valores inválidos',
      () {
    appStateSettings['locale'] = 'pt';
    expect(getDecimalSeparator(), ',');
    expect(parseSearchQueryForAmountText('208,45'), (208.45, 208.46));
    expect(parseSearchQueryForAmountText('-1.520,00'), (1520.0, 1520.01));
    expect(parseSearchQueryForAmountText('1.520'), (1520.0, 1521.0));
    expect(parseSearchQueryForAmountText('208.45'), (208.45, 208.46));
    for (final text in ['10/12', 'Loja 12', 'NaN', '1,2,3', 'Infinity']) {
      expect(parseSearchQueryForAmountText(text), isNull);
    }
  });

  test('valores colados preservam sinal, casas decimais e agrupamento', () {
    appStateSettings['locale'] = 'pt';
    expect(getAmountFromString('−R\$ 1.520,45'), -1520.45);
    expect(getAmountFromString('1,520.45'), 1520.45);
    expect(getAmountFromString('20,33'), 20.33);
    expect(getAmountFromString('0.125'), .125);
    expect(getAmountFromString('1.2.34'), isNull);
    appStateSettings.addAll({
      'customNumberFormat': true,
      'numberFormatDecimal': '.',
      'numberFormatDelimiter': ',',
    });
    expect(getDecimalSeparator(), '.');
    expect(getAmountFromString('1,520'), 1520);
    expect(getAmountFromString('1.520'), 1.52);
    appStateSettings['numberFormatDelimiter'] = "'";
    expect(getAmountFromString("1'520.75"), 1520.75);
  });

  testWidgets('seletores com fonte ampliada preservam a lista de origem',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 760);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const initial = ['Casa'];
    List<String>? selected;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: Scaffold(
          body: SingleChildScrollView(
              child: Column(children: [
        SelectChips<String>(
          items: const [],
          getLabel: (item) => item,
          getSelected: (_) => false,
          onSelected: (_) {},
          extraWidgetBefore: const Text('Criar'),
        ),
        CheckItems<String>(
          items: const ['Casa', 'Transporte'],
          initial: initial,
          triggerInitialOnChanged: false,
          onChanged: (values) => selected = values,
        ),
        RadioItems<String>(
          items: const ['Reserva para emergências'],
          initial: 'Reserva para emergências',
          getEndInfo: (_) => 'Conta de investimentos',
          onChanged: (_) {},
        ),
        SettingsContainerDropdown(
          title: 'Sincronização automática',
          initial: 'Após qualquer alteração',
          items: const ['Após qualquer alteração', 'Após qualquer alteração'],
          onChanged: (_) {},
        ),
        SettingsContainerDropdown(
          title: 'Conta',
          initial: '',
          items: const [],
          onChanged: (_) {},
        ),
      ]))),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Transporte'));
    await tester.pumpAndSettle();
    expect(selected, ['Casa', 'Transporte']);
    expect(initial, ['Casa']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a faixa acompanha o período e a limpeza do filtro',
      (tester) async {
    final wallets = AllWallets(list: [], indexedByPk: {});
    Future<void> display(RangeValues limit, RangeValues? selected) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Provider.value(
          value: wallets,
          child: SizedBox(
              width: 245,
              child: AmountRangeSlider(
                initialRange: selected,
                rangeLimit: limit,
                onChange: (_) {},
              )),
        )),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    const full = RangeValues(-3000, 3000);
    const range = RangeValues(-1520, 600);
    const smaller = RangeValues(-500, 700);
    RangeValues current() =>
        tester.widget<RangeSlider>(find.byType(RangeSlider)).values;
    await display(full, range);
    expect(current(), range);
    await display(smaller, range);
    expect(current(), const RangeValues(-500, 600));
    await display(smaller, null);
    expect(current(), smaller);
  });

  test('valor em português segue o idioma do app e respeita a região explícita',
      () {
    final wallets = AllWallets(list: [], indexedByPk: {});
    appStateSettings['locale'] = 'pt';
    String amount([String? locale]) => convertToMoney(wallets, 1520.53,
        displayLocale: locale,
        customSymbol: r'R$',
        forceHideCurrencyName: true);
    expect(amount(), contains('1.520,53'));
    expect(amount('en_US'), contains('1,520.53'));
  });

  testWidgets('editor no diálogo permanece acessível acima do teclado',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 660);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    Future<void> testPopup(bool custom) async {
      final save = find.widgetWithText(FilledButton, 'Salvar');
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                final content = Builder(
                  builder: (dialogContext) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const TextField(
                          decoration: InputDecoration(labelText: 'Nome')),
                      const SizedBox(height: 170),
                      FilledButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Salvar'),
                      ),
                    ],
                  ),
                );
                if (custom) {
                  openPopupCustom(context,
                      title: 'Editar aviso', child: content);
                } else {
                  openPopup(context,
                      title: 'Editar aviso', descriptionWidget: content);
                }
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 360);
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(300));
      await tester.tap(save);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('Editar aviso'), findsNothing);
      expect(tester.takeException(), isNull);
    }

    await testPopup(false);
    await testPopup(true);
  });

  testWidgets('diálogo com apenas a ação adicional mantém o botão',
      (tester) async {
    var opened = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => openPopup(
              context,
              title: 'Ajuda',
              onExtraLabel: 'Entender',
              onExtra: () {
                opened = true;
                Navigator.of(context).pop();
              },
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entender'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  });

  testWidgets('carrossel fixado respeita animações desativadas',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DashboardPinnedCards(
          title: 'Orçamentos fixados',
          icon: Icons.dashboard_outlined,
          emptyMessage: 'Sem orçamentos',
          selectLabel: 'Selecionar',
          previousLabel: 'Anterior',
          nextLabel: 'Próximo',
          onManage: () {},
          cards: const [Text('Primeiro'), Text('Segundo')],
        ),
      ),
    ));
    final pager = tester.widget<ExpandablePageView>(
      find.byType(ExpandablePageView),
    );
    expect(pager.animationDuration, Duration.zero);
    await tester.tap(find.byTooltip('Próximo'));
    await tester.pump();
    expect(pager.controller?.page, 1);
  });
}
