import 'bank_catalog.dart';
import 'notification_parser.dart';
import 'smart_models.dart';

export 'bank_catalog.dart';
export 'smart_models.dart';

/// Centavento Smart Engine. Resultados determinísticos sem relógio, acesso
/// a arquivos, rede, banco de dados ou dependências de interface.
abstract final class SmartEngine {
  static String normalize(String text) => normalizedText(text);

  static SmartEvent? parse({
    required String packageName,
    required String text,
    required DateTime postedAt,
    required bool authorized,
  }) {
    if (!authorized ||
        packageName == 'br.com.jonatha.lume' ||
        packageName == 'br.com.figueiredomotion.centavento' ||
        packageName.length > 255 ||
        !RegExp(r'^[A-Za-z]\w*(?:\.[A-Za-z]\w*)+$').hasMatch(packageName) ||
        text.trim().isEmpty ||
        text.length > 4096) {
      return null;
    }
    final bank = smartBankFor(packageName);
    final interpreter = bank?.interpreter ?? const PortugueseInterpreter([]);
    return interpreter.parse(
        packageName, bank?.name ?? packageName, text, postedAt);
  }

  /// [categories] contém apenas categorias compatíveis com o sentido da
  /// operação. O chamador também valida as chaves ao gravar a transação.
  static SmartDecision classify(
    SmartEvent event, {
    required List<SmartBinding> bindings,
    required List<SmartRule> rules,
    required Map<String, String> categories,
    required Map<String, String> walletCurrencies,
    bool duplicate = false,
    SmartMode mode = SmartMode.assisted,
    Set<SmartOperation> allowed = const {},
    int autoThreshold = 95,
  }) {
    if (autoThreshold < 75 || autoThreshold > 100) {
      throw RangeError.range(autoThreshold, 75, 100, 'autoThreshold');
    }
    final wallet = _wallet(event, bindings);
    final walletId = walletCurrencies.containsKey(wallet) ? wallet : null;
    final currency = event.currency?.toUpperCase();
    final currencyMatches = currency != null &&
        walletId != null &&
        walletCurrencies[walletId]?.toUpperCase() == currency;
    final (categoryId, customRule) = _category(event, rules, categories);
    final bank = smartBankFor(event.packageName);
    final known = bank != null && bank.support != SmartSupport.unverified;
    final amount = (event.cents ?? 0) > 0 && (event.cents ?? 0) <= 10000000000;
    final identified = event.merchant?.trim().isNotEmpty == true;
    final effective = event.status == SmartStatus.confirmed;
    final typed = event.operation != SmartOperation.unknown;
    // A notification usually cannot establish whether the other account
    // belongs to the user. Require an individual decision for every Pix.
    final pix = event.operation == SmartOperation.pixSent ||
        event.operation == SmartOperation.pixReceived;
    final confirmable = effective &&
        !pix &&
        !event.complex &&
        !duplicate &&
        amount &&
        currencyMatches &&
        categoryId != null;
    int score = (known ? 10 : 0) +
        (amount && currency != null ? 20 : 0) +
        (typed ? 15 : 0) +
        (effective ? 20 : 0) +
        (currencyMatches ? 15 : 0) +
        (identified ? 10 : 0) +
        (categoryId == null
            ? 0
            : customRule
                ? 10
                : 7);
    // A pontuação nunca substitui as condições obrigatórias.
    if (!effective || !amount || !typed || event.ambiguous) {
      score = score.clamp(0, 49);
    } else if (!confirmable || !known) {
      score = score.clamp(0, 74);
    }
    final auto = confirmable &&
        known &&
        identified &&
        score >= autoThreshold &&
        (mode == SmartMode.intelligent ||
            (mode == SmartMode.custom && allowed.contains(event.operation)));

    final reasons = <String>[
      if (duplicate)
        'Possível duplicidade. Confira o extrato antes de registrar.',
      if (!effective)
        'Situação da operação: ' + event.status.label.toLowerCase() + '.',
      if (event.ambiguous)
        'Há dados conflitantes na mensagem.'
      else if (!amount || currency == null)
        'Confira o valor e a moeda.',
      if (event.complex && !event.ambiguous)
        'Esta operação exige conciliação manual.'
      else if (pix)
        'Confira a titularidade antes de registrar. Se for entre suas contas, vincule à transferência.',
      if (walletId == null)
        'Selecione a conta ou o cartão.'
      else if (!currencyMatches && currency != null)
        'Moeda diferente da conta.',
      if (categoryId == null) 'Escolha uma categoria.',
      if (!known) 'Origem sem validação. Revise os dados.',
      if (!identified) 'Favorecido ou estabelecimento não identificado.',
    ];
    return SmartDecision(
      walletId: walletId,
      categoryId: categoryId,
      confidence: score,
      auto: auto,
      confirmable: confirmable,
      reason: reasons.isNotEmpty
          ? reasons.join(' ')
          : customRule
              ? 'Conta identificada. Categoria definida por sua regra.'
              : 'Conta identificada. Categoria sugerida pelo estabelecimento.',
    );
  }

  static String? _wallet(SmartEvent event, List<SmartBinding> bindings) {
    final candidates = bindings
        .where((b) =>
            b.packageName == event.packageName &&
            (b.operation == null || b.operation == event.operation))
        .toList();
    final cards = candidates.where((b) => b.cardLast4 != null);
    if (cards.isNotEmpty &&
        (event.cardLast4 != null ||
            const {
              SmartOperation.credit,
              SmartOperation.debit,
              SmartOperation.installment,
              SmartOperation.purchase,
              SmartOperation.international,
            }.contains(event.operation))) {
      if (event.cardLast4 == null) return null;
      candidates.removeWhere((b) => b.cardLast4 != event.cardLast4);
    } else {
      candidates.removeWhere((b) => b.cardLast4 != null);
    }
    if (candidates.any((b) => b.operation == event.operation)) {
      candidates.removeWhere((b) => b.operation == null);
    }
    final ids = {for (final binding in candidates) binding.walletId};
    return ids.length == 1 ? ids.single : null;
  }

  static (String?, bool) _category(
      SmartEvent event, List<SmartRule> rules, Map<String, String> categories) {
    final fields = [
      if (event.merchant != null) _terms(event.merchant!),
      if (event.description != null) _terms(event.description!),
    ];
    // Regras específicas vencem regras globais. Em empate sem uma categoria
    // inequívoca o usuário escolhe, independentemente da ordem da lista.
    int top = -1;
    final chosen = <String>{};
    for (final rule in rules) {
      if (rule.packageName != null && rule.packageName != event.packageName ||
          rule.operation != null && rule.operation != event.operation) continue;
      final term = _terms(rule.term);
      if (term.isEmpty || !fields.any((s) => ' $s '.contains(' $term ')))
        continue;
      final score = (rule.packageName == null ? 0 : 1000) +
          (rule.operation == null ? 0 : 1000) +
          term.length;
      if (score > top) {
        top = score;
        chosen.clear();
      }
      if (score == top) chosen.add(rule.categoryId);
    }
    if (chosen.isNotEmpty) {
      final id = chosen.length == 1 ? chosen.single : null;
      return (id != '0' && categories.containsKey(id) ? id : null, true);
    }
    final hints = <String>{};
    for (final entry in _suggestions.entries) {
      if (fields.any(entry.key.hasMatch)) hints.add(entry.value);
    }
    switch (event.operation) {
      case SmartOperation.salary:
        hints.add('salario');
      case SmartOperation.cashback:
        hints.add('cashback');
      case SmartOperation.yieldIncome:
        hints.add('rendimentos');
      case SmartOperation.fee:
        hints.add('tarifas');
      default:
        break;
    }
    if (hints.length != 1) return (null, false);
    final exact = categories.entries
        .where((e) => e.key != '0' && _terms(e.value) == hints.single);
    if (exact.isNotEmpty)
      return (exact.length == 1 ? exact.single.key : null, false);
    const aliases = {
      'mercado': {'supermercado', 'supermercados', 'compras do mes'},
      'saude': {'farmacia', 'farmacias', 'saude e uso pessoal'},
      'jogos': {'games'},
      'compras': {'compras totais'},
    };
    final matches = categories.entries.where((e) =>
        e.key != '0' &&
        (aliases[hints.single]?.contains(_terms(e.value)) ?? false));
    return (matches.length == 1 ? matches.single.key : null, false);
  }

  static String _terms(String value) =>
      normalize(value).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  static final _suggestions = <RegExp, String>{
    RegExp(r'\b(ifood|restaurantes?|lanchonete|pizzaria)\b'): 'alimentacao',
    RegExp(r'\b(uber|99|99pop|posto|postos|combustivel)\b'): 'transporte',
    RegExp(r'\bsteam\b'): 'jogos',
    RegExp(r'\bnetflix\b'): 'assinaturas',
    RegExp(r'\b(supermercados?|hipermercados?|mercado)\b'): 'mercado',
    RegExp(r'\b(farmacias?|drogarias?)\b'): 'saude',
    RegExp(r'\b(shopee|amazon)\b'): 'compras',
  };
}
