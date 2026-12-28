import 'package:budget/colors.dart';
import 'package:budget/widgets/pieChart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [220.0, 320.0, 640.0]) {
    testWidgets('Cartão de categorias preserva cor, toque e escala a ${width}px',
        (tester) async {
      const fill = Color(0xff142d27);
      const chartKey = ValueKey('seletor');
      var tapped = false;
      Color? center;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [
          AppColors(colors: {'lightDarkAccentHeavyLight': fill})
        ]),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: CategoryPieCard(chart: (color) {
                center = color;
                return GestureDetector(
                  onTap: () => tapped = true,
                  child: Container(
                    key: chartKey,
                    width: 300,
                    height: 300,
                    color: color,
                  ),
                );
              }),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(center, fill);
      expect(tester.widget<Card>(find.byType(Card)).color, fill);
      final rect = tester.getRect(find.byType(Card));
      expect(rect.width, width);
      expect(rect.height, lessThanOrEqualTo(344));
      await tester.tap(find.byKey(chartKey));
      expect(tapped, isTrue);
    });
  }
}
