import 'dart:convert';

import 'package:budget/lume/smart_sync/engine.dart';
import 'package:flutter_test/flutter_test.dart';

// Frases sintéticas para exercitar o português. Não são mensagens capturadas
// nem alegações sobre a redação usada por um banco ou uma versão do app.
const _package = 'com.nu.production';
final _delivery = DateTime(2026, 12, 11, 12, 40);
const _debit = r'Compra aprovada no débito de R$ 89,90 em Supermercado Modelo';
const _categories = {
  'food': 'Alimentação',
  'car': 'Transporte',
  'fun': 'Jogos',
  'sub': 'Assinaturas',
  'market': 'Mercado',
  'health': 'Saúde',
  'shopping': 'Compras',
  'salary': 'Salário',
  'movies': 'Entretenimento',
};

SmartEvent? _parse(String text,
        {String package = _package, bool authorized = true}) =>
    SmartEngine.parse(
        packageName: package,
        text: text,
        postedAt: _delivery,
        authorized: authorized);

SmartDecision _classify(
  SmartEvent event, {
  List<SmartBinding>? bindings,
  List<SmartRule> rules = const [],
  Map<String, String> categories = _categories,
  Map<String, String> wallets = const {'one': 'brl', 'two': 'BRL'},
  bool duplicate = false,
  SmartMode mode = SmartMode.intelligent,
  Set<SmartOperation> allowed = const {},
  int threshold = 95,
}) =>
    SmartEngine.classify(event,
        bindings: bindings ??
            [SmartBinding(packageName: event.packageName, walletId: 'one')],
        rules: rules,
        categories: categories,
        walletCurrencies: wallets,
        duplicate: duplicate,
        mode: mode,
        allowed: allowed,
        autoThreshold: threshold);

void main() {
  group('Identidade e minimização', () {
    test('catálogo usa pacotes distintos e não declara suporte validado', () {
      expect(smartBanks.map((b) => b.packageName).toSet().length,
          smartBanks.length);
      expect(smartBanks.length, greaterThanOrEqualTo(21));
      for (final b in smartBanks) {
        final event = _parse(b.name + '\n' + _debit, package: b.packageName)!;
        expect(event.bank, b.name);
        expect(event.cents, 8990);
        expect(event.operation, SmartOperation.debit);
        expect(b.support, isNot(SmartSupport.validated));
        if (b.support == SmartSupport.unverified)
          expect(_classify(event).auto, isFalse);
      }
    });
    test(
        'origem não autorizada, pacote inválido, próprio app e excesso são descartados',
        () {
      expect(_parse(_debit, authorized: false), isNull);
      expect(_parse(_debit, package: 'br.com.jonatha.lume'), isNull);
      expect(_parse(_debit, package: ' com.nu.production'), isNull);
      expect(_parse(_debit * 100), isNull);
    });
    test(
        'nome do banco no texto não transforma um pacote genérico em confiável',
        () {
      final event =
          _parse('Nubank\n' + _debit, package: 'org.example.synthetic')!;
      expect(event.bank, 'org.example.synthetic');
      expect(_classify(event, threshold: 75).auto, isFalse);
    });
    test('descarte de credenciais, ofertas e alertas sem movimentação', () {
      for (final text in [
        r'Código de segurança para a compra de R$ 10,00. Não compartilhe.',
        r'Sua senha para a compra aprovada de R$ 99,00',
        r'Token para Pix enviado de R$ 10,00',
        r'Faça login para ver o Pix recebido de R$ 10,00',
        r'Mensagem de teste sobre Pix recebido de R$ 90,00',
        r'Tenha até R$ 1.000,00 de empréstimo aprovado',
        r'Ganhe R$ 9,00 de cashback em sua primeira compra',
        r'Sua fatura de R$ 100,00 vence hoje',
        r'Lembrete de boleto de R$ 55,90',
        r'Fatura fechada no valor de R$ 40,00',
        r'Confira seu saldo de R$ 89,90',
        r'Compre com Pix e receba R$ 20,00',
        r'Pedido de Pix de R$ 74,30',
        r'Pix recebido de R$ 10,00 https://example.invalid',
        'Sem conteúdo financeiro',
        'PIX',
      ]) {
        expect(_parse(text), isNull, reason: text);
      }
    });
    test(
        'dados estruturados não guardam corpo, números longos ou ID de cliente',
        () {
      final event =
          _parse(_debit + ' CPF 000.000.000-00. ID do cliente 01234567890')!;
      final map = event.toJson();
      expect(event.operationId, isNull);
      expect(event.merchant, 'Supermercado Modelo');
      expect(jsonEncode(map), isNot(contains('01234567890')));
      expect(jsonEncode(map), isNot(contains('000.000.000-00')));
      expect(jsonEncode(map), isNot(contains(_debit)));
      expect(SmartEvent.fromJson(jsonDecode(jsonEncode(map))).toJson(), map);
    });
  });

  group('Leitura de fatos financeiros', () {
    test('centavos brasileiros sem ponto flutuante', () {
      const cases = {
        r'R$ 10,00': 1000,
        r'R$ 1.250,90': 125090,
        'BRL 89,90': 8990,
        '89,90 reais': 8990,
        '1 real': 100,
        r'R$ 0,01': 1,
        r'R$ 9.999.999,99': 999999999,
      };
      for (final item in cases.entries) {
        final event = _parse('Pix enviado de ' + item.key + ' para Exemplo')!;
        expect(event.cents, item.value, reason: item.key);
        expect(event.currency, 'BRL');
        expect(event.merchant, 'Exemplo');
      }
    });
    test('tipos com sinais e tratamento de revisão esperados', () {
      const operations = <SmartOperation, String>{
        SmartOperation.credit:
            r'Compra aprovada no crédito de R$ 20,00 em iFood',
        SmartOperation.debit: _debit,
        SmartOperation.installment:
            r'Compra aprovada de R$ 120,00 em 3x no crédito',
        SmartOperation.pixSent: r'Pix enviado de R$ 20,00 para Loja Modelo',
        SmartOperation.pixReceived:
            r'Você recebeu um Pix de R$ 20,00 de Pessoa Exemplo',
        SmartOperation.transfer: r'Transferência realizada de R$ 20,00',
        SmartOperation.bill: r'Boleto de R$ 20,00 pago',
        SmartOperation.invoice: r'Pagamento de fatura confirmado, R$ 100,00',
        SmartOperation.deposit: r'Depósito confirmado de R$ 20,00',
        SmartOperation.withdrawal: r'Saque efetuado de R$ 20,00',
        SmartOperation.receipt: r'Recebimento confirmado, R$ 20,00',
        SmartOperation.salary: r'Salário creditado de R$ 120,00',
        SmartOperation.cashback: r'Cashback creditado de R$ 20,00',
        SmartOperation.yieldIncome: r'Rendimento creditado de R$ 20,00',
        SmartOperation.fee: r'Tarifa debitada de R$ 20,00',
        SmartOperation.interest: r'Juros de R$ 20,00 cobrados',
        SmartOperation.refund: r'Reembolso de R$ 20,00 recebido',
        SmartOperation.reversal: r'Estorno de compra confirmado de R$ 20,00',
        SmartOperation.international:
            r'Compra aprovada US$ 20.00 em Loja Exemplo',
        SmartOperation.purchase: r'Compra aprovada de R$ 20,00',
        SmartOperation.unknown: r'Transação confirmada de R$ 20,00',
      };
      for (final item in operations.entries) {
        final event = _parse(item.value)!;
        expect(event.operation, item.key, reason: item.value);
        expect(event.cents, isNotNull, reason: item.value);
        if (event.complex) {
          expect(_classify(event).confirmable, isFalse);
          expect(_classify(event).auto, isFalse);
        }
      }
      expect(_parse(operations[SmartOperation.pixReceived]!)!.income, isTrue);
      expect(_parse(operations[SmartOperation.pixSent]!)!.income, isFalse);
    });
    test(
        'reconhece o total, a parcela, um identificador explícito e o final do cartão',
        () {
      final event = _parse(
          r'Compra aprovada no crédito em Loja Modelo, R$ 112,01 em 3x. Cartão final 1234. ID da transação: DEMO1234.')!;
      expect(event.operation, SmartOperation.installment);
      expect(event.method, 'Crédito');
      expect(event.merchant, 'Loja Modelo');
      expect(event.cardLast4, '1234');
      expect(event.cents, 11201);
      expect(event.installments, 3);
      expect(event.operationId, 'DEMO1234');
      expect(_parse(r'Compra aprovada em 5x de R$ 100,00')!.cents, isNull);
    });
    test('não adivinha moeda ou total em informação parcial ou conflitante',
        () {
      final incomplete = _parse('Compra no débito aprovada em iFood')!;
      expect(incomplete.currency, isNull);
      expect(incomplete.cents, isNull);
      expect(_classify(incomplete).confidence, lessThan(50));
      for (final text in [
        r'Compra aprovada no débito de R$ 10,00. Saldo R$ 250,00',
        r'Compra aprovada no débito de R$ 100,999',
        r'Compra aprovada no débito de R$ 0,00',
        r'Compra aprovada no débito de R$ 130.123.123,00',
        r'Compra aprovada no débito de US$ 1,00 e BRL 5,00',
      ]) {
        final event = _parse(text)!;
        expect(event.cents, isNull, reason: text);
        expect(_classify(event).auto, isFalse);
      }
    });
    test('preserva moeda estrangeira e deixa conversão para conciliação', () {
      final event =
          _parse(r'Compra aprovada no crédito em Loja Exemplo US$ 1,234.56')!;
      expect(event.currency, 'USD');
      expect(event.cents, 123456);
      expect(event.complex, isTrue);
      expect(_parse(r'Compra internacional aprovada € 49,95')!.currency, 'EUR');
    });
    test(
        'usa data explícita válida, preserva hora de entrega na ausência e sinaliza conflito',
        () {
      expect(_parse(_debit)!.at, _delivery);
      expect(_parse(_debit + ' em 10/12/2026 às 11:09')!.at,
          DateTime(2026, 12, 10, 11, 9));
      expect(_parse(_debit + ' em 35/12/2026 às 11:09')!.ambiguous, isTrue);
      expect(_classify(_parse(_debit + ' em 12/12/2027')!).auto, isFalse);
    });
    test(
        'recusa, cancelamento e autorização pendente prevalecem sobre aprovação',
        () {
      const cases = {
        'recusada': SmartStatus.declined,
        'não foi autorizada': SmartStatus.declined,
        'cancelada': SmartStatus.cancelled,
        'com autorização pendente': SmartStatus.pending,
        'em processamento': SmartStatus.pending,
      };
      for (final item in cases.entries) {
        final event = _parse(_debit + ' ' + item.key)!;
        expect(event.status, item.value);
        expect(_classify(event).confirmable, isFalse);
        expect(_classify(event).auto, isFalse);
      }
    });
    test('citação de duas moedas não perde os dois valores nem faz conversão',
        () {
      final event =
          _parse(r'Compra aprovada em Loja Modelo por US$ 11.90 ou R$ 61,00')!;
      expect(event.currency, isNull);
      expect(event.cents, isNull);
      expect(event.quotedAmounts.map((a) => a.currency), ['USD', 'BRL']);
      expect(event.quotedAmounts.map((a) => a.cents), [1190, 6100]);
      expect(
          SmartEvent.fromJson(jsonDecode(jsonEncode(event.toJson())))
              .quotedAmounts
              .last
              .cents,
          6100);
      expect(_classify(event).auto, isFalse);
    });
    test(
        'anúncios e ações ainda não confirmadas não são prova de pagamento ou cancelamento',
        () {
      expect(_parse(r'Boleto recebido de R$ 70,00'), isNull);
      expect(
          _parse(r'Compra parcelada em 4x sem juros, valor R$ 120,00')!
              .operation,
          SmartOperation.installment);
      for (final suffix in [
        ' não foi cancelada',
        ' com solicitação de cancelamento',
        ' cancelada?',
        ' com cancelamento em processamento'
      ]) {
        final event = _parse(_debit + suffix)!;
        expect(event.status, isNot(SmartStatus.cancelled), reason: suffix);
        expect(_classify(event).auto, isFalse);
      }
      expect(
          _classify(_parse(_debit + ' com cashback recebido')!).auto, isFalse);
    });
    test('descrição pessoal nunca fornece autorização, valor, cartão ou ID',
        () {
      final first = _parse(
          r'Pix recebido de R$ 20,00 de Exemplo. Descrição: Cancelada. ID da operação: EVIL1234')!;
      expect(first.status, SmartStatus.confirmed);
      expect(first.operationId, isNull);
      expect(first.cents, 2000);
      final second = _parse(
          r'Compra no débito R$ 10,00 em Uber. Descrição: Aprovada, final 1111')!;
      expect(second.status, SmartStatus.unknown);
      expect(second.cardLast4, isNull);
      expect(_classify(second).auto, isFalse);
      expect(_parse(r'Descrição: Compra aprovada no débito R$ 15,00 em Uber'),
          isNull);
    });
    test('Pix entre contas próprias nunca entra como receita ou despesa comum',
        () {
      for (final direction in ['recebido', 'enviado']) {
        final event =
            _parse('Pix ' + direction + r' de R$ 1,00 entre suas contas')!;
        expect(event.operation, SmartOperation.transfer);
        expect(event.complex, isTrue);
      }
    });
  });

  group('Associação e confiança', () {
    test(
        'modo assistido é padrão, modo personalizado exige autorização por tipo',
        () {
      final event = _parse(_debit)!;
      final assisted = SmartEngine.classify(event,
          bindings: const [
            SmartBinding(packageName: _package, walletId: 'one'),
          ],
          rules: const [],
          categories: _categories,
          walletCurrencies: const {'one': 'BRL'});
      expect(assisted.auto, isFalse);
      expect(assisted.confirmable, isTrue);
      expect(assisted.confidence, inInclusiveRange(95, 100));
      expect(_classify(event).auto, isTrue);
      expect(_classify(event, mode: SmartMode.custom).auto, isFalse);
      expect(
          _classify(event,
              mode: SmartMode.custom, allowed: {SmartOperation.debit}).auto,
          isTrue);
      expect(
          _classify(event,
              mode: SmartMode.custom, allowed: {SmartOperation.credit}).auto,
          isFalse);
      expect(_classify(event, duplicate: true, threshold: 75).auto, isFalse);
      expect(_classify(event, threshold: 100).auto, isFalse);
      expect(() => _classify(event, threshold: 74), throwsRangeError);
      expect(() => _classify(event, threshold: 101), throwsRangeError);
      expect(SmartDecision.fromJson(assisted.toJson()).toJson(),
          assisted.toJson());
    });
    test(
        'moeda incompatível, conta removida, falta de categoria e duplicata exigem revisão',
        () {
      final event = _parse(_debit)!;
      for (final result in [
        _classify(event, wallets: {}),
        _classify(event, wallets: {'one': 'USD'}),
        _classify(event, categories: {}),
        _classify(event, duplicate: true),
        _classify(event, bindings: const [
          SmartBinding(packageName: _package, walletId: 'one'),
          SmartBinding(packageName: _package, walletId: 'two'),
        ]),
      ]) {
        expect(result.auto, isFalse);
        expect(result.confirmable, isFalse);
        expect(result.confidence, lessThan(75));
      }
    });
    test('regra de cartão é exata e não usa a conta padrão para cartão incerto',
        () {
      const bindings = [
        SmartBinding(packageName: _package, walletId: 'one'),
        SmartBinding(packageName: _package, walletId: 'one', cardLast4: '1234'),
        SmartBinding(packageName: _package, walletId: 'two', cardLast4: '5678'),
      ];
      final known = _parse(_debit + ' cartão final 5678')!;
      expect(_classify(known, bindings: bindings).walletId, 'two');
      expect(
          _classify(_parse(_debit + ' cartão final 4321')!, bindings: bindings)
              .walletId,
          isNull);
      expect(_classify(_parse(_debit)!, bindings: bindings).walletId, isNull);
      final pix = _parse(r'Pix enviado de R$ 15,00 para iFood')!;
      expect(_classify(pix, bindings: bindings).walletId, 'one');
      expect(SmartBinding.fromJson(bindings.last.toJson()).toJson(),
          bindings.last.toJson());
    });
    test('Pix sem prova de titularidade exige revisão individual', () {
      final event = _parse(r'Pix enviado de R$ 15,00 para iFood')!;
      final decision =
          _classify(event, mode: SmartMode.intelligent, threshold: 75);
      expect(decision.auto, isFalse);
      expect(decision.confirmable, isFalse);
      expect(decision.reason, contains('titularidade'));
    });
    test('operação específica ganha prioridade sobre conta padrão', () {
      const bindings = [
        SmartBinding(packageName: _package, walletId: 'one'),
        SmartBinding(
            packageName: _package,
            walletId: 'two',
            operation: SmartOperation.debit),
        SmartBinding(
            packageName: 'br.com.intermedium',
            walletId: 'one',
            operation: SmartOperation.debit),
      ];
      expect(_classify(_parse(_debit)!, bindings: bindings).walletId, 'two');
    });
    test(
        'sugestões usam as categorias existentes, acentos e limites de palavras',
        () {
      const hints = {
        'iFood': 'food',
        'Uber *Trip': 'car',
        '99': 'car',
        'Steam': 'fun',
        'Netflix': 'sub',
        'Supermercado Modelo': 'market',
        'Farmácia Central': 'health',
        'Posto Exemplo': 'car',
        'Restaurante Modelo': 'food',
        'Shopee': 'shopping',
        'Amazon': 'shopping',
      };
      final event = _parse(_debit)!;
      for (final hint in hints.entries) {
        final input =
            _parse(r'Compra aprovada no débito de R$ 1,00 em ' + hint.key)!;
        expect(_classify(input).categoryId, hint.value, reason: hint.key);
      }
      expect(_classify(event.copyWith(merchant: 'Uberaba')).categoryId, isNull);
      expect(
          _classify(event, categories: {'a': 'Mercado', 'b': 'mercado'})
              .categoryId,
          isNull);
    });
    test(
        'regra corrigida, escopo de banco e operação, descrição e conflito de classificação',
        () {
      const rule = SmartRule(
          term: 'Steam',
          categoryId: 'movies',
          packageName: _package,
          operation: SmartOperation.debit);
      const global = SmartRule(term: 'Steam', categoryId: 'fun');
      final event = _parse(_debit)!.copyWith(merchant: 'STEAM');
      expect(_classify(event).categoryId, 'fun');
      final result = _classify(event, rules: [global, rule], threshold: 100);
      expect(result.auto, isTrue);
      expect(result.categoryId, 'movies');
      expect(result.confidence, 100);
      expect(
          _classify(event.copyWith(operation: SmartOperation.pixSent),
              rules: [global, rule]).categoryId,
          'fun');
      expect(
          _classify(event, rules: [
            rule,
            const SmartRule(
                term: 'steam',
                categoryId: 'fun',
                packageName: _package,
                operation: SmartOperation.debit)
          ]).categoryId,
          isNull);
      final described = _parse(
          r'Compra aprovada no débito de R$ 15,90 em Loja Modelo. Descrição: Steam')!;
      expect(described.description, 'Steam');
      expect(_classify(described, rules: [rule]).categoryId, 'movies');
      expect(SmartRule.fromJson(rule.toJson()).toJson(), rule.toJson());
    });
  });
}
