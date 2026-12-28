import 'dart:convert';

import 'package:budget/widgets/util/appLinks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('atalhos de lançamento decodificam texto e dados JSON uma vez', () {
    final single = Uri(
      scheme: 'lume',
      host: 'app',
      path: 'addTransactionRoute',
      queryParameters: {'title': 'Bônus 50%', 'note': 'Referência %20'},
    );
    expect(readTransactionAppLink(single), [
      {'title': 'Bônus 50%', 'note': 'Referência %20'},
    ]);

    final multiple = single.replace(
      path: 'addTransaction',
      queryParameters: {
        'JSON': jsonEncode({
          'transactions': [
            {'name': 'Mercado 10%', 'amount': -12.4},
            {'title': 'Pagamento', 'amount': 12.4},
          ],
        }),
      },
    );
    expect(readTransactionAppLink(multiple), [
      {'name': 'Mercado 10%', 'amount': '-12.4'},
      {'title': 'Pagamento', 'amount': '12.4'},
    ]);
  });

  test('atalhos descartam origens impróprias e dados inválidos', () {
    final valid = Uri(scheme: 'lume', host: 'app', path: 'addTransaction');
    expect(
        readTransactionAppLink(valid.replace(host: 'example.invalid')), isNull);
    expect(readTransactionAppLink(valid.replace(path: 'addTransaction/extra')),
        isNull);
    final nonsensical = valid.replace(queryParameters: {'amount': 'NaN'});
    expect(() => readTransactionAppLink(nonsensical), throwsFormatException);
    final invalidBulk = valid.replace(queryParameters: {
      'JSON': jsonEncode({
        'transactions': [42],
      }),
    });
    expect(() => readTransactionAppLink(invalidBulk), throwsFormatException);
  });
}
