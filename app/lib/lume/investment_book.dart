import 'dart:math' as math;

const investmentPositionPreferencePrefix = 'lumeInvestment:';
const maxSimulationMonths = 600;
const _maxMinorUnits = 99999999999999;
final _currencyCode = RegExp(r'^[A-Z]{3}$');
final _positionId = RegExp(r'^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$');

enum InvestmentKind {
  fixedIncome('Renda fixa'),
  equities('Ações e fundos'),
  retirement('Previdência'),
  savings('Poupança'),
  digitalAssets('Ativos digitais'),
  other('Outros');

  const InvestmentKind(this.label);
  final String label;
}

class InvestmentPosition {
  const InvestmentPosition({
    required this.id,
    required this.name,
    required this.kind,
    required this.currency,
    required this.decimals,
    required this.investedMinor,
    required this.valueMinor,
    required this.institution,
  });

  final String id;
  final String name;
  final InvestmentKind kind;
  final String currency;
  final int decimals;
  final int investedMinor;
  final int valueMinor;
  final String institution;

  double get invested => investedMinor / math.pow(10, decimals);
  double get value => valueMinor / math.pow(10, decimals);

  static InvestmentPosition? fromJson(Object? input) {
    if (input is! Map) return null;
    final id = input['id'];
    final name = input['name'];
    final rawKind = input['kind'];
    final currency = input['currency'];
    final decimals = input['decimals'];
    final investedMinor = input['investedMinor'];
    final valueMinor = input['valueMinor'];
    final institution = input['institution'];
    if (id is! String ||
        id.length != 36 ||
        !_positionId.hasMatch(id) ||
        name is! String ||
        name.trim().isEmpty ||
        name.length > 80 ||
        currency is! String ||
        currency.length != 3 ||
        !_currencyCode.hasMatch(currency) ||
        decimals is! int ||
        decimals < 0 ||
        decimals > 4 ||
        investedMinor is! int ||
        investedMinor < 0 ||
        investedMinor > _maxMinorUnits ||
        valueMinor is! int ||
        valueMinor < 0 ||
        valueMinor > _maxMinorUnits ||
        institution is! String ||
        institution.length > 80) {
      return null;
    }
    final kind =
        InvestmentKind.values.where((kind) => kind.name == rawKind).firstOrNull;
    if (kind == null) return null;
    return InvestmentPosition(
      id: id,
      name: name,
      kind: kind,
      currency: currency,
      decimals: decimals,
      investedMinor: investedMinor,
      valueMinor: valueMinor,
      institution: institution,
    );
  }

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'currency': currency,
        'decimals': decimals,
        'investedMinor': investedMinor,
        'valueMinor': valueMinor,
        'institution': institution,
      };
}

bool isInvestmentPositionPreferenceKey(String key) =>
    key.length == investmentPositionPreferencePrefix.length + 36 &&
    key.startsWith(investmentPositionPreferencePrefix) &&
    _positionId
        .hasMatch(key.substring(investmentPositionPreferencePrefix.length));

bool isInvestmentPositionPreferenceValue(String key, Object? value) {
  final position = InvestmentPosition.fromJson(value);
  return position != null &&
      key == investmentPositionPreferencePrefix + position.id;
}

String? _normalizeNumber(String input) {
  final text = input.trim();
  if (!RegExp(r'^-?(?:\d+|\d{1,3}(?:\.\d{3})+),\d+$').hasMatch(text) &&
      !RegExp(r'^-?\d+(?:\.\d+)?$').hasMatch(text)) return null;
  return text.contains(',')
      ? text.replaceAll('.', '').replaceAll(',', '.')
      : text;
}

double? parseInvestmentNumber(String input) {
  final normalized = _normalizeNumber(input);
  final value = normalized == null ? null : double.tryParse(normalized);
  return value?.isFinite == true ? value : null;
}

int? investmentMinorUnits(String input, int decimals) {
  if (decimals < 0 || decimals > 4) return null;
  final normalized = _normalizeNumber(input);
  if (normalized == null || normalized.startsWith('-')) return null;
  final parts = normalized.split('.');
  final fraction = parts.length == 2 ? parts.last : '';
  if (fraction.length > decimals) return null;
  final units =
      int.tryParse('${parts.first}${fraction.padRight(decimals, '0')}');
  return units == null || units > _maxMinorUnits ? null : units;
}

enum InvestmentInterval {
  month('Mensal', 1),
  year('Anual', 12);

  const InvestmentInterval(this.label, this.months);
  final String label;
  final int months;
}

typedef InvestmentProjection = ({
  int month,
  double contributed,
  double balance
});

List<InvestmentProjection> simulateCompoundInterest({
  required double principal,
  required double regularContribution,
  required double ratePercent,
  required InvestmentInterval rateInterval,
  required InvestmentInterval contributionInterval,
  required int months,
}) {
  if (!principal.isFinite ||
      principal < 0 ||
      !regularContribution.isFinite ||
      regularContribution < 0 ||
      !ratePercent.isFinite ||
      ratePercent <= -100 ||
      months <= 0 ||
      months > maxSimulationMonths) {
    throw const FormatException('Confira os valores e o prazo da simulação.');
  }
  // Annual effective return is converted to an equivalent monthly factor.
  final factor =
      math.pow(1 + ratePercent / 100, 1 / rateInterval.months).toDouble();
  var balance = principal;
  var contributed = principal;
  final result = <InvestmentProjection>[
    (month: 0, contributed: contributed, balance: balance),
  ];
  for (var month = 1; month <= months; month++) {
    balance *= factor;
    // Deposits at the end of a period earn interest from the following month.
    if (month % contributionInterval.months == 0) {
      contributed += regularContribution;
      balance += regularContribution;
    }
    if (!balance.isFinite || balance > 1e14 || contributed > 1e14) {
      throw const FormatException(
          'A projeção excede o limite de valores exibidos. Reduza a taxa, o aporte ou o prazo.');
    }
    result.add((month: month, contributed: contributed, balance: balance));
  }
  return result;
}
