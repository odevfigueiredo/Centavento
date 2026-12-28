/// Estruturas independentes de Flutter e do banco de dados. Os nomes dos
/// enums fazem parte do formato local e não dependem da ordem dos elementos.
enum SmartOperation {
  credit('Compra no crédito'),
  debit('Compra no débito'),
  installment('Compra parcelada'),
  pixSent('Pix enviado'),
  pixReceived('Pix recebido'),
  transfer('Transferência'),
  bill('Pagamento de boleto'),
  invoice('Pagamento de fatura'),
  deposit('Depósito'),
  withdrawal('Saque'),
  receipt('Recebimento'),
  salary('Salário'),
  cashback('Cashback'),
  yieldIncome('Rendimento'),
  fee('Tarifa'),
  interest('Juros'),
  refund('Reembolso'),
  reversal('Estorno'),
  international('Compra internacional'),
  purchase('Compra'),
  unknown('Operação a identificar');

  const SmartOperation(this.label);
  final String label;
}

enum SmartStatus {
  confirmed('Confirmada'),
  pending('Pendente'),
  declined('Recusada'),
  cancelled('Cancelada'),
  unknown('Situação a confirmar');

  const SmartStatus(this.label);
  final String label;
}

enum SmartMode {
  assisted('Assistido'),
  intelligent('Inteligente'),
  custom('Personalizado');

  const SmartMode(this.label);
  final String label;
}

/// Valores citados, preservados para revisão sem inferir o total, a taxa
/// de câmbio ou qual das moedas representa o valor a ser lançado.
class SmartMoney {
  const SmartMoney(this.currency, this.cents);
  final String currency;
  final int cents;

  Map<String, dynamic> toJson() => {'currency': currency, 'cents': cents};
  factory SmartMoney.fromJson(Map<String, dynamic> json) =>
      SmartMoney(json['currency'] as String, json['cents'] as int);
}

/// Ausência de valor, moeda ou descrição não significa zero nem BRL.
/// Não há campo para a notificação bruta, CPF, chave Pix ou cartão integral.
class SmartEvent {
  const SmartEvent({
    required this.packageName,
    required this.bank,
    required this.operation,
    required this.status,
    required this.at,
    this.cents,
    this.currency,
    this.merchant,
    this.cardLast4,
    this.operationId,
    this.installments,
    this.method,
    this.description,
    this.ambiguous = false,
    this.quotedAmounts = const [],
  });

  final String packageName;
  final String bank;
  final SmartOperation operation;
  final SmartStatus status;
  final DateTime at;
  final int? cents;
  final String? currency;
  final String? merchant;
  final String? cardLast4;
  final String? operationId;
  final int? installments;
  final String? method;
  final String? description;
  final bool ambiguous;
  final List<SmartMoney> quotedAmounts;

  bool get income => const {
        SmartOperation.pixReceived,
        SmartOperation.deposit,
        SmartOperation.receipt,
        SmartOperation.salary,
        SmartOperation.cashback,
        SmartOperation.yieldIncome,
        SmartOperation.refund,
        SmartOperation.reversal,
      }.contains(operation);

  // "credit" no modelo financeiro atual representa empréstimo, não fatura.
  // Nenhum destes casos pode se tornar uma despesa/receita simples por score.
  bool get complex =>
      ambiguous ||
      installments != null ||
      (currency != null && currency!.toUpperCase() != 'BRL') ||
      const {
        SmartOperation.credit,
        SmartOperation.installment,
        SmartOperation.transfer,
        SmartOperation.invoice,
        SmartOperation.interest,
        SmartOperation.refund,
        SmartOperation.reversal,
        SmartOperation.international,
        SmartOperation.purchase,
        SmartOperation.unknown,
      }.contains(operation);

  SmartEvent copyWith({
    int? cents,
    String? currency,
    String? merchant,
    DateTime? at,
    SmartOperation? operation,
  }) =>
      SmartEvent(
        packageName: packageName,
        bank: bank,
        operation: operation ?? this.operation,
        status: status,
        at: at ?? this.at,
        cents: cents ?? this.cents,
        currency: currency ?? this.currency,
        merchant: merchant ?? this.merchant,
        cardLast4: cardLast4,
        operationId: operationId,
        installments: installments,
        method: method,
        description: description,
        ambiguous: ambiguous,
        quotedAmounts: quotedAmounts,
      );

  Map<String, dynamic> toJson() => {
        'packageName': packageName,
        'bank': bank,
        'operation': operation.name,
        'status': status.name,
        'at': at.toIso8601String(),
        if (cents != null) 'cents': cents,
        if (currency != null) 'currency': currency,
        if (merchant != null) 'merchant': merchant,
        if (cardLast4 != null) 'cardLast4': cardLast4,
        if (operationId != null) 'operationId': operationId,
        if (installments != null) 'installments': installments,
        if (method != null) 'method': method,
        if (description != null) 'description': description,
        if (ambiguous) 'ambiguous': true,
        if (quotedAmounts.isNotEmpty)
          'quotedAmounts': [
            for (final amount in quotedAmounts) amount.toJson()
          ],
      };

  factory SmartEvent.fromJson(Map<String, dynamic> json) => SmartEvent(
        packageName: json['packageName'] as String,
        bank: json['bank'] as String,
        operation: SmartOperation.values.byName(json['operation'] as String),
        status: SmartStatus.values.byName(json['status'] as String),
        at: DateTime.parse(json['at'] as String),
        cents: json['cents'] as int?,
        currency: json['currency'] as String?,
        merchant: json['merchant'] as String?,
        cardLast4: json['cardLast4'] as String?,
        operationId: json['operationId'] as String?,
        installments: json['installments'] as int?,
        method: json['method'] as String?,
        description: json['description'] as String?,
        ambiguous: json['ambiguous'] == true,
        quotedAmounts: [
          for (final m in json['quotedAmounts'] ?? []) SmartMoney.fromJson(m)
        ],
      );
}

class SmartBinding {
  const SmartBinding({
    required this.packageName,
    required this.walletId,
    this.operation,
    this.cardLast4,
  });
  final String packageName;
  final String walletId;
  final SmartOperation? operation;
  final String? cardLast4;

  Map<String, dynamic> toJson() => {
        'packageName': packageName,
        'walletId': walletId,
        if (operation != null) 'operation': operation!.name,
        if (cardLast4 != null) 'cardLast4': cardLast4,
      };
  factory SmartBinding.fromJson(Map<String, dynamic> json) => SmartBinding(
        packageName: json['packageName'] as String,
        walletId: json['walletId'] as String,
        operation: json['operation'] == null
            ? null
            : SmartOperation.values.byName(json['operation'] as String),
        cardLast4: json['cardLast4'] as String?,
      );
}

class SmartRule {
  const SmartRule({
    required this.term,
    required this.categoryId,
    this.packageName,
    this.operation,
  });
  final String term;
  final String categoryId;
  final String? packageName;
  final SmartOperation? operation;

  Map<String, dynamic> toJson() => {
        'term': term,
        'categoryId': categoryId,
        if (packageName != null) 'packageName': packageName,
        if (operation != null) 'operation': operation!.name,
      };
  factory SmartRule.fromJson(Map<String, dynamic> json) => SmartRule(
        term: json['term'] as String,
        categoryId: json['categoryId'] as String,
        packageName: json['packageName'] as String?,
        operation: json['operation'] == null
            ? null
            : SmartOperation.values.byName(json['operation'] as String),
      );
}

class SmartDecision {
  const SmartDecision({
    required this.walletId,
    required this.categoryId,
    required this.confidence,
    required this.auto,
    required this.confirmable,
    required this.reason,
  });
  final String? walletId;
  final String? categoryId;
  final int confidence;
  final bool auto;
  final bool confirmable;
  final String reason;

  Map<String, dynamic> toJson() => {
        'walletId': walletId,
        'categoryId': categoryId,
        'confidence': confidence,
        'auto': auto,
        'confirmable': confirmable,
        'reason': reason,
      };
  factory SmartDecision.fromJson(Map<String, dynamic> json) => SmartDecision(
        walletId: json['walletId'] as String?,
        categoryId: json['categoryId'] as String?,
        confidence: json['confidence'] as int,
        auto: json['auto'] == true,
        confirmable: json['confirmable'] == true,
        reason: json['reason'] as String,
      );
}
