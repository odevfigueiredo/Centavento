import 'smart_models.dart';

final _space = RegExp(r'\s+');
final _invisible = RegExp(
    r'[\u0000-\u0008\u000b\u000c\u000e-\u001f\u00ad\u0300-\u036f\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff]');

String _clean(String value) =>
    value.replaceAll(_invisible, '').replaceAll(_space, ' ').trim();

String normalizedText(String value) => _clean(value)
    .toLowerCase()
    .replaceAll(RegExp('[áàãâä]'), 'a')
    .replaceAll(RegExp('[éêèë]'), 'e')
    .replaceAll(RegExp('[íîìï]'), 'i')
    .replaceAll(RegExp('[óôõòö]'), 'o')
    .replaceAll(RegExp('[úùûü]'), 'u')
    .replaceAll('ç', 'c');

final _sensitive = RegExp(
  r'\b(?:otp|token|itoken|pin|cvv|cvc|2fa|senha|senhas|codigo|codigos|'
  r'cod\.? de|autenticacao|autenticador|verificacao|validacao|login|'
  r'verification code|security code|passcode|one time password|cod\.?(?=\s*[:\d])|confirmar identidade|reconhece (?:essa|esta)|nao compartilhe|acesso|'
  r'chave de seguranca|mensagem pessoal|mensagem de|conversa|sms)\b|https?://|www\.',
);
final _ad = RegExp(
  r'\b(?:promocao|oferta|aproveite|aproveitar|ganhe|receba|desconto|'
  r'emprestimo|pre aprovado|pre-aprovado|limite disponivel|limite aprovado|'
  r'contrate|solicite|simule|invista|compre|pague|vencimento|vencera|vence|'
  r'esta vencendo|vai vencer|vencid[ao]|lembrete|disponivel para pagamento|'
  r'pix para voce pagar|vai ficar|a receber|aguarda seu pagamento|oportunidade|gasto minimo|pedido de pix|solicitacao de pix|pedido de pagamento|aguardando pagamento|'
  r'cobranca recebida|fatura fechada|fatura aberta|fatura disponivel|'
  r'voce pode|tenha ate|sorteio|resgate agora|confirme sua compra)\b',
);

final _amountPattern = RegExp(
  r'(?:\b(us\$|r\$|brl|usd|eur|gbp|cad|ars|aud|chf|mxn)|([€£]))\s*([+-]?\s*\d(?:[\d.,]*\d)?)\b'
  r'|\b(\d(?:[\d.,]*\d)?)\s*(reais|real|dolares|euros)\b',
);
final _ptNumber = RegExp(r'^(?:\d{1,9}|\d{1,3}(?:\.\d{3}){1,2})(?:,\d{2})?$');
final _enNumber = RegExp(r'^(?:\d{1,9}|\d{1,3}(?:,\d{3}){1,2})(?:\.\d{2})?$');

/// Não usa double, arredondamentos ou aproximação de uma moeda para outra.
(int?, String) _amount(RegExpMatch match) {
  final symbol = match[1] ?? match[2] ?? match[5]!;
  final currency = switch (symbol) {
    r'r$' || 'real' || 'reais' => 'BRL',
    r'us$' || 'dolares' => 'USD',
    '€' || 'euros' => 'EUR',
    '£' => 'GBP',
    _ => symbol.toUpperCase(),
  };
  String raw = (match[3] ?? match[4]!).replaceAll(RegExp(r'\s|[+-]'), '');
  if (currency != 'BRL' && _enNumber.hasMatch(raw)) {
    raw = raw.replaceAll(',', '').replaceFirst('.', ',');
  } else if (!_ptNumber.hasMatch(raw)) {
    return (null, currency);
  }
  final parts = raw.replaceAll('.', '').split(',');
  final cents = int.parse(parts.first) * 100 +
      (parts.length == 2 ? int.parse(parts[1]) : 0);
  return (cents > 0 && cents <= 10000000000 ? cents : null, currency);
}

final _declined = RegExp(
  r'\b(?:recusad[oa]|negad[oa]|rejeitad[oa]|bloquead[oa]|'
  r'nao (?:foi )?(?:aprovad[oa]|autorizad[oa]|efetuad[oa]|concluid[oa]|realizad[oa]|processad[oa])|'
  r'nao foi possivel|falhou|falha|sem sucesso|saldo insuficiente)\b',
);
final _cancelled = RegExp(r'\b(?:cancelad[ao]|cancelamento|desfeit[ao])\b');
final _pending = RegExp(
  r'\b(?:pendente|pre[- ]?autorizacao|autorizacao|em analise|em processamento|processando|'
  r'em andamento|agendad[oa]|agendamento|para confirmar|a confirmar|aguardando|'
  r'solicitad[oa]|tentativa|sera|previst[ao]|a liberar|em ate|vai receber)\b',
);
final _effective = RegExp(
  r'\b(?:aprovad[ao]|efetuad[ao]|efetivad[ao]|concluid[ao]|confirmad[ao]|'
  r'realizad[ao]|com sucesso|enviad[ao]|enviou|transferiu|recebid[ao]|recebeu|'
  r'pago|paga|pagou|creditad[ao]|debitad[ao]|depositad[ao]|cobrad[ao]|'
  r'compensad[ao]|estornad[ao]|reembolsad[ao]|devolvid[ao]|resgatad[ao]|'
  r'caiu na (?:sua )?conta|foi descontad[ao]|sacou|rendeu|cobrad[ao]s)\b',
);

SmartStatus _status(String value) {
  if (_cancelled.hasMatch(value)) {
    if (_pending.hasMatch(value) ||
        _declined.hasMatch(value) ||
        RegExp(r'\b(?:nao|nunca|pedido|solicitacao|possibilidade|se|caso|pode)\b|\?')
            .hasMatch(value)) {
      return SmartStatus.unknown;
    }
    // Um pedido de cancelamento por si só não comprova a baixa.
    if (value.contains('cancelamento') && !_effective.hasMatch(value))
      return SmartStatus.pending;
    return SmartStatus.cancelled;
  }
  if (_declined.hasMatch(value)) return SmartStatus.declined;
  if (_pending.hasMatch(value)) return SmartStatus.pending;
  if (_effective.hasMatch(value)) return SmartStatus.confirmed;
  return SmartStatus.unknown;
}

final _parcel = RegExp(r'\b(\d{1,3})\s*(?:x|vezes|parcelas)\b');
final _own = RegExp(
    r'\b(?:entre (?:as )?(?:suas |minhas )?contas|de sua titularidade|mesmo cpf|mesma titularidade|conta propria|para (?:voce|si) mesm[oa]|(?:da|de|para a|para) sua outra conta|do mesmo titular)\b');
final _credit = RegExp(r'\bcredito\b');
final _debit = RegExp(r'\bdebito\b');
final _card =
    RegExp(r'\b(?:cartao|compra|comprou|pagamento no (?:credito|debito))\b');
final _pix = RegExp(r'\bpix\b');
final _incoming = RegExp(
    r'\b(?:recebid[ao]|recebeu|creditad[oa]|entrada|depositad[ao]|caiu na (?:sua )?conta)\b');
final _outgoing = RegExp(
    r'\b(?:enviad[ao]|enviou|pagou|pagamento|pago|transferiu|debitad[oa]|saida)\b');

SmartOperation? _operation(String s, bool foreign) {
  bool has(String pattern) => RegExp(pattern).hasMatch(s);
  if (has(r'\b(?:estorno|estornad[ao]|devolucao|devolvid[oa])\b'))
    return SmartOperation.reversal;
  if (has(r'\b(?:reembolso|reembolsad[oa])\b')) return SmartOperation.refund;
  if (_own.hasMatch(s)) return SmartOperation.transfer;
  if (has(r'\bfatura\b')) return SmartOperation.invoice;
  if (has(r'\bboleto\b')) {
    // Receber um boleto ou emitir uma cobrança não significa que foi paga.
    if (!has(r'\b(?:pagamento|pagou|pago|paga|quitado|liquidado|compensado)\b'))
      return null;
    return SmartOperation.bill;
  }
  if (has(r'\b(?:tarifa|taxa cobrada|taxa debitada)\b'))
    return SmartOperation.fee;
  if (has(r'\bjuros\b') && !s.contains('sem juros'))
    return SmartOperation.interest;
  if (has(r'\bcashback\b')) return SmartOperation.cashback;
  if (has(r'\b(?:rendimentos?|rendeu)\b')) return SmartOperation.yieldIncome;
  if (has(r'\b(?:salario|proventos|folha salarial)\b'))
    return SmartOperation.salary;
  if (has(r'\b(?:saque|sacou)\b')) return SmartOperation.withdrawal;
  if (_pix.hasMatch(s)) {
    final incoming = _incoming.hasMatch(s);
    final outgoing = _outgoing.hasMatch(s);
    if (incoming && !outgoing) return SmartOperation.pixReceived;
    if (outgoing && !incoming) return SmartOperation.pixSent;
    return SmartOperation.unknown;
  }
  if (has(r'\b(?:transferencia|transferiu|ted|doc)\b'))
    return SmartOperation.transfer;
  if (has(r'\b(?:deposito|depositad[ao])\b')) return SmartOperation.deposit;
  if (_card.hasMatch(s) || _debit.hasMatch(s)) {
    if (foreign || has(r'\binternacional\b'))
      return SmartOperation.international;
    if (_parcel.hasMatch(s) || has(r'\bparcelad[ao]\b'))
      return SmartOperation.installment;
    if (_credit.hasMatch(s) && _debit.hasMatch(s))
      return SmartOperation.unknown;
    if (_credit.hasMatch(s)) return SmartOperation.credit;
    if (_debit.hasMatch(s)) return SmartOperation.debit;
    if (has(r'\b(?:compra|comprou)\b')) return SmartOperation.purchase;
  }
  if (_incoming.hasMatch(s) || has(r'\brecebimento\b'))
    return SmartOperation.receipt;
  if (has(r'\b(?:pagamento|pagou|transacao|movimentacao)\b'))
    return SmartOperation.unknown;
  return null;
}

final _date = RegExp(
    r'\b(\d{1,2})/(\d{1,2})(?:/(\d{4}|\d{2})\b|(?=\s+(?:as\s+)?\d{1,2}[:h]\d{2}\b))');
final _time = RegExp(r'\b(\d{1,2})[:h](\d{2})(?::(\d{2}))?\b');

(DateTime, bool) _when(String value, DateTime postedAt) {
  final date = _date.firstMatch(value), time = _time.firstMatch(value);
  if (date == null && time == null) return (postedAt, false);
  final d = date == null ? postedAt.day : int.parse(date[1]!);
  final m = date == null ? postedAt.month : int.parse(date[2]!);
  var y = int.tryParse(date?[3] ?? '') ?? postedAt.year;
  if (y < 100) y += 2000;
  final h = time == null ? postedAt.hour : int.parse(time[1]!);
  final minute = time == null ? postedAt.minute : int.parse(time[2]!);
  final second = int.tryParse(time?[3] ?? '') ?? 0;
  if (date != null && date[3] == null && m == 12 && postedAt.month == 1) y--;
  DateTime at = postedAt.isUtc
      ? DateTime.utc(y, m, d, h, minute, second)
      : DateTime(y, m, d, h, minute, second);
  if (at.year != y ||
      at.month != m ||
      at.day != d ||
      at.hour != h ||
      at.minute != minute ||
      at.second != second) return (postedAt, true);
  if (date == null && at.difference(postedAt).inHours >= 12) {
    at = at.subtract(const Duration(days: 1));
  }
  return (
    at,
    at.isAfter(postedAt.add(const Duration(minutes: 5))) ||
        _date.allMatches(value).length > 1 ||
        _time.allMatches(value).length > 1
  );
}

final _lastFour = RegExp(
  r'(?:\bfinal(?:\s+do cartao)?|\bterminado em|\bcartao\s+(?:\*{2,}|[•x]{2,})|[•*]{4})\s*[:#-]?\s*(\d{4})\b',
);
final _reference = RegExp(
  r'\b(?:id(?:entificador)? (?:da )?(?:transacao|operacao|compra|do pix)|end[- ]?to[- ]?end(?:id)?|e2e(?:id)?)\s*[:#=-]?\s*([a-z0-9][a-z0-9-]{5,63})\b',
);
final _labeledParty = RegExp(
    r'\b(?:estabelecimento|favorecido|beneficiario|destinatario|remetente|recebedor|pagador|loja)\s*[:=-]\s*');
final _labeledDescription = RegExp(r'\bdescricao\s*[:=-]\s*');
final _delimiters = RegExp(
  r'(?:[,;:|\n]|\. | [–—-] |(?:^| )\d{1,2}[/:\-h]\d|'
  r' (?:r\$|us\$|brl|usd|eur|[€£]|no valor|via|com (?:o |seu )?cartao|de r\$|de brl|'
  r'(?:no|na|pelo|pela|do|da|em) (?:seu |sua )?(?:cartao|conta|credito|debito|dia|pix)|'
  r'final|cartao|as \d|em \d|por r\$|foi|id\b|e2e|endtoend|descricao|estabelecimento|'
  r'cpf|cnpj|chave|agencia|dados|saldo|limite|documento|aprovada|aprovado|realizada|'
  r'confirmada|confirmado|concluido|efetuado|recebido|enviado|valor\b|pagamento\b))',
);
final _irrelevantField = RegExp(
  r'^(?:r\$|us\$|brl\b|usd\b|eur\b|saldo\b|valor\b|pix\b|conta\b|cartao\b|'
  r'credito\b|debito\b|dinheiro\b|compra\b|pagamento\b|sua\b|seu\b|uma?\b|'
  r'data\b|parcelas?\b|ate\b|analise\b|processamento\b|nossa\b|outro\b|'
  r'beneficiario\b|boleto\b|salario\b|fatura\b|transferencia\b|cartoes\b|'
  r'juros\b|tarifa\b|servico\b|aguardando\b|final\b|chave\b|cpf\b|cnpj\b|'
  r'operacao\b|transacao\b|confirmacao\b|autorizacao\b|n[aou] |de |com |por |as )',
);
final _privateField =
    RegExp(r'[@:/=<>]|\d{4,}|\d[\s.-]*\d[\s.-]*\d[\s.-]*\d|[a-z0-9]{32,}');
final _validField = RegExp(r"^(?:[a-z]|99\b|99pop\b)[a-z\d .,()&+*'/-]*$");

String? _field(String original, String folded, int start) {
  final value = folded.substring(start);
  final end = _delimiters.firstMatch(value)?.start ?? value.length;
  if (end == 0 || end > 80 || start + end > original.length) return null;
  final tail = original
      .substring(start, start + end)
      .trim()
      .replaceFirst(RegExp(r'[.\- ]+$'), '');
  final key = normalizedText(tail);
  if (key.length < 2 ||
      _irrelevantField.hasMatch(key) ||
      _privateField.hasMatch(key) ||
      !_validField.hasMatch(key)) return null;
  return tail;
}

String? _party(String text, String folded, SmartOperation operation) {
  final label = _labeledParty.firstMatch(folded);
  if (label != null) return _field(text, folded, label.end);
  final pattern = switch (operation) {
    SmartOperation.pixReceived ||
    SmartOperation.deposit ||
    SmartOperation.receipt ||
    SmartOperation.salary ||
    SmartOperation.refund ||
    SmartOperation.reversal =>
      RegExp(r'\b(?:de|do|da)\s+'),
    SmartOperation.pixSent ||
    SmartOperation.transfer ||
    SmartOperation.bill =>
      RegExp(r'\b(?:para|a favor de)\s+'),
    _ => RegExp(r'\b(?:em|no|na|para)\s+'),
  };
  for (final prefix in pattern.allMatches(folded)) {
    final name = _field(text, folded, prefix.end);
    if (name != null) return name;
  }
  final suffix = RegExp(r'(?:\d{2} |aprovad[ao] )[–—-] ').firstMatch(folded);
  if (suffix != null) return _field(text, folded, suffix.end);
  return null;
}

bool _partyConflict(String folded) {
  // Não confundir status ou identificador no nome de uma contraparte
  // explicitamente rotulada com evidência da instituição.
  final party = _labeledParty.firstMatch(folded);
  if (party == null) return false;
  final label = folded.substring(party.end).split(RegExp(r'[.;|]')).first;
  return _cancelled.hasMatch(label) ||
      _effective.hasMatch(label) ||
      _reference.hasMatch(label) ||
      _labeledParty.hasMatch(label);
}

SmartEvent? parseFinancialText(
    String packageName, String bank, String text, DateTime postedAt) {
  final original = _clean(text);
  final full = normalizedText(original);
  if (original.length != full.length ||
      _sensitive.hasMatch(full) ||
      _ad.hasMatch(full)) return null;
  // Uma descrição pode ter sido escrita pela contraparte. Só o trecho
  // anterior pode fornecer status, valor, cartão ou ID da operação.
  final description = _labeledDescription.firstMatch(full);
  final s = description == null ? full : full.substring(0, description.start);
  final evidence = original.substring(0, s.length);
  final amounts = _amountPattern.allMatches(s).map(_amount).toList();
  final currencies = amounts.map((a) => a.$2).toSet();
  final operation = _operation(s, currencies.any((c) => c != 'BRL'));
  if (operation == null) return null;
  final status = _status(s);
  if (amounts.isEmpty && status == SmartStatus.unknown) return null;
  final (at, invalidDate) = _when(s, postedAt);
  final cards = _lastFour.allMatches(s).map((m) => m[1]!).toSet();
  final references = _reference
      .allMatches(s)
      .where((m) => RegExp(r'\d').hasMatch(m[1]!))
      .map((m) {
    return original.substring(m.end - m[1]!.length, m.end);
  }).toSet();
  final installments =
      _parcel.allMatches(s).map((m) => int.parse(m[1]!)).toSet();
  final count = installments.length == 1 ? installments.single : null;

  final contradictoryDirection = (_incoming.hasMatch(s) &&
          const {
            SmartOperation.debit,
            SmartOperation.withdrawal,
            SmartOperation.fee,
            SmartOperation.bill
          }.contains(operation)) ||
      (_outgoing.hasMatch(s) &&
          const {
            SmartOperation.deposit,
            SmartOperation.salary,
            SmartOperation.cashback,
            SmartOperation.yieldIncome
          }.contains(operation)) ||
      (_card.hasMatch(s) &&
          const {
            SmartOperation.cashback,
            SmartOperation.yieldIncome,
            SmartOperation.salary,
            SmartOperation.fee
          }.contains(operation));
  final ambiguous = invalidDate ||
      contradictoryDirection ||
      (_effective.hasMatch(s) &&
          _cancelled.hasMatch(s) &&
          !s.contains('cancelamento')) ||
      (_partyConflict(s)) ||
      cards.length > 1 ||
      references.length > 1 ||
      installments.length > 1 ||
      amounts.length > 1 ||
      (count != null && (count < 2 || count > 120)) ||
      (_credit.hasMatch(s) && _debit.hasMatch(s)) ||
      (_incoming.hasMatch(s) && _outgoing.hasMatch(s)) ||
      (_card.hasMatch(s) && _pix.hasMatch(s)) ||
      RegExp(r'\b(?:se|caso|simulacao|supondo|nao|parece|analise)\b|\?')
          .hasMatch(s);
  final perInstallment = RegExp(
          r'\b(?:x|parcelas?)\s+(?:de|no valor de)\b|\d+x\s*(?:de\s+)?(?:r\$|brl)')
      .hasMatch(s);
  return SmartEvent(
    packageName: packageName,
    bank: bank,
    operation: operation,
    status: status,
    at: at,
    currency: currencies.length == 1 ? currencies.single : null,
    cents: amounts.length == 1 && !perInstallment ? amounts.single.$1 : null,
    merchant: _party(evidence, s, operation),
    cardLast4: cards.length == 1 ? cards.single : null,
    operationId: references.length == 1 ? references.single : null,
    installments: count,
    description:
        description == null ? null : _field(original, full, description.end),
    method: _pix.hasMatch(s)
        ? 'Pix'
        : _credit.hasMatch(s)
            ? 'Crédito'
            : _debit.hasMatch(s)
                ? 'Débito'
                : operation == SmartOperation.bill
                    ? 'Boleto'
                    : null,
    ambiguous: ambiguous,
    quotedAmounts: [
      if (amounts.length > 1 || perInstallment)
        for (final amount in amounts.take(5))
          if (amount.$1 != null) SmartMoney(amount.$2, amount.$1!),
    ],
  );
}
