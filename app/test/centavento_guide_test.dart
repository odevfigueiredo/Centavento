import 'package:budget/pages/centaventoGuide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('O manual abre localmente, inclusive pelo atalho do Drive',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final backup in [false, true]) {
      await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: CentaventoGuide(key: ValueKey(backup), backup: backup))));
      await tester.pumpAndSettle();
      expect(
          find.textContaining(
              backup ? 'Salvar via Android' : 'botão de escrita'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
