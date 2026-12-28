import 'dart:ui' show PointerDeviceKind;

import 'package:budget/colors.dart';
import 'package:budget/lume/custom_dashboard_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Renko tracks fixed boxes and ignores one-box reversals', () {
    final bricks = dashboardRenko([100, 110, 120, 110, 100, 90], 10);
    expect(
      bricks.map((brick) => (brick.open, brick.close)),
      [(100, 110), (110, 120), (110, 100), (100, 90)],
    );
    expect(dashboardRenko([100, 110], 0), isEmpty);
  });

  test('Ponto e figura starts a column at the configured reversal', () {
    final columns = dashboardPointFigure([100, 130, 110, 100, 140], 10, 3);
    expect(columns, [
      (rising: true, first: 10, last: 13),
      (rising: false, first: 12, last: 10),
      (rising: true, first: 11, last: 14),
    ]);
  });

  test('Heikin-Ashi carries the previous smoothed open and close', () {
    final periods = dashboardHeikinAshi(const [
      DashboardOhlc(100, 120, 90, 110),
      DashboardOhlc(110, 126, 98, 120),
      DashboardOhlc(120, 150, 118, 145),
    ]);
    expect(periods[0].open, 105);
    expect(periods[0].close, 105);
    expect(periods[1].open, 105);
    expect(periods[1].close, 113.5);
    expect(periods[2].low, 109.25);
  });

  test('Box plot reports quartiles, whiskers, and outliers', () {
    final stats = dashboardBoxPlot([100, 1, 3, 2, 4, double.nan]);
    expect((stats.low, stats.q1, stats.median, stats.q3, stats.high),
        (1, 2, 3, 4, 4));
    expect(stats.outliers, [100]);
  });

  testWidgets('All charts paint real samples and support empty data',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1050, 280));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();
    final theme = ThemeData(
      brightness: Brightness.dark,
      extensions: [
        AppColors(colors: {
          'incomeAmount': const Color(0xFF5EE5B0),
          'expenseAmount': const Color(0xFFFF8D9E),
        }),
      ],
    );
    for (final type in DashboardChartType.values) {
      for (final (width, data) in [
        (320.0, _data),
        (1000.0, _data),
        (320.0, const DashboardPlotData()),
      ]) {
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: width,
                child: DashboardChartPlot(
                  type: type,
                  data: data,
                  semanticsLabel: type.name,
                ),
              ),
            ),
          ),
        ));
        expect(find.bySemanticsLabel(type.name), findsOneWidget);
        expect(tester.takeException(), isNull,
            reason: 'Failure while painting ' + type.name);
      }
    }
    semantics.dispose();
  });

  testWidgets('a dica de um ponto não fica flutuando após deslizar o painel',
      (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [
          AppColors(colors: {
            'incomeAmount': const Color(0xFF5EE5B0),
            'expenseAmount': const Color(0xFFFF8D9E),
          }),
        ]),
        home: Scaffold(
          body: ListView(
            controller: scroll,
            children: const [
              Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 280,
                  child: DashboardChartPlot(
                    type: DashboardChartType.line,
                    data: DashboardPlotData(
                      values: [10, 30, 17],
                      labels: ['04/12', '05/12', '06/12'],
                      periodLabels: ['04/12/2026', '05/12/2026', '06/12/2026'],
                    ),
                    height: 72,
                  ),
                ),
              ),
              SizedBox(height: 1000),
            ],
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(150, 30));
    await tester.pump();
    expect(find.textContaining('05/12/2026'), findsOneWidget);
    scroll.jumpTo(32);
    await tester.pump();
    expect(find.textContaining('05/12/2026'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('inspect dated values by mouse and touch on a narrow plot',
      (tester) async {
    final theme = ThemeData(
      extensions: [
        AppColors(colors: {
          'incomeAmount': const Color(0xFF5EE5B0),
          'expenseAmount': const Color(0xFFFF8D9E),
        }),
      ],
    );
    const data = DashboardPlotData(
      values: [10, 30, 17],
      labels: ['04/12', '05/12', '06/12'],
      periodLabels: ['04/12/2026', '05/12/2026', '06/12/2026'],
      periods: [
        DashboardOhlc(9, 12, 4, 10),
        DashboardOhlc(10, 32, 8, 30),
        DashboardOhlc(30, 34, 7, 7),
      ],
      step: 10,
    );
    Future<void> open(DashboardChartType type) => tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 280,
                child: DashboardChartPlot(
                  type: type,
                  data: data,
                  height: 72,
                  formatValue: (amount) => amount.toStringAsFixed(2),
                ),
              ),
            ),
          ),
        ));

    await open(DashboardChartType.line);
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: const Offset(480, 350));
    await pointer.moveTo(const Offset(150, 30));
    await tester.pump();
    expect(find.textContaining('05/12/2026'), findsOneWidget);
    expect(find.textContaining('Saldo  30.00'), findsOneWidget);
    expect(find.textContaining('Variação  20.00'), findsOneWidget);
    await pointer.moveTo(const Offset(480, 350));
    await tester.pump();
    expect(find.textContaining('05/12/2026'), findsNothing);
    await pointer.removePointer();

    await open(DashboardChartType.ohlc);
    await tester.tapAt(const Offset(150, 30));
    await tester.pump();
    expect(find.textContaining('05/12/2026'), findsOneWidget);
    expect(find.textContaining('Abertura  10.00'), findsOneWidget);
    expect(find.textContaining('Máxima  32.00'), findsOneWidget);
    expect(find.textContaining('Mínima  8.00'), findsOneWidget);
    expect(find.textContaining('Fechamento  30.00'), findsOneWidget);
    await tester.tapAt(const Offset(150, 30));
    await tester.pump();
    expect(find.textContaining('05/12/2026'), findsNothing);

    await open(DashboardChartType.renko);
    await tester.tapAt(const Offset(240, 30));
    await tester.pump();
    expect(find.textContaining('06/12/2026'), findsOneWidget);
    expect(find.textContaining('Fechamento  10.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

const _data = DashboardPlotData(
  values: [85, 63, 20, 10],
  comparison: [100, 80, 40, 25],
  labels: ['Jan', 'Fev', 'Mar', 'Abr'],
  samples: [12, 23, 14, 8, 56, 5, 132, 3, 49],
  points: [
    DashboardDatum(11, 70),
    DashboardDatum(20, 30),
    DashboardDatum(41, 66),
  ],
  periods: [
    DashboardOhlc(10, 30, 8, 25),
    DashboardOhlc(25, 37, 20, 35),
    DashboardOhlc(35, 38, 3, 8),
    DashboardOhlc(8, 41, 6, 40),
  ],
  slices: [
    DashboardSlice('Casa', 10, children: [
      DashboardSlice('Aluguel', 8),
      DashboardSlice('Energia', 2),
    ]),
    DashboardSlice('Lazer', 6),
    DashboardSlice('Transporte', 4),
  ],
  matrix: [
    [3, 0, 0, 18],
    [10, 9, 7, 5],
    [5, 14, 22, 98],
    [5, 100, 0, 0],
    [0, 0, 0, 1],
    [0, 0, 45, 4],
    [16, 18, 19, 39],
  ],
  target: 100,
  step: 5,
  percentage: true,
);
