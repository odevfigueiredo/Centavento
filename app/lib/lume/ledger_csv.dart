import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:csv/csv.dart';

const ledgerCsvHeaders = [
  'account',
  'amount',
  'currency',
  'title',
  'note',
  'date',
  'income',
  'type',
  'category name',
  'subcategory name',
  'color',
  'icon',
  'emoji',
  'budget',
  'objective',
];

/// Decimal input is converted without a floating-point rounding step.
/// The importer accepts at most 2 decimals
/// for BRL, and up to 8 for other currencies rather than silently rounding.
int parseMinorUnits(String input, {int decimals = 2, bool localized = false}) {
  var value =
      input.trim().replaceAll('\u00a0', '').replaceAll('R\$', '').trim();
  if (localized) {
    if (value.contains(',')) {
      if (!RegExp(r'^[-+]?\d{1,3}(?:\.\d{3})*,\d{1,2}$').hasMatch(value) &&
          !RegExp(r'^[-+]?\d+,\d{1,2}$').hasMatch(value)) {
        throw FormatException('Valor monetário ambíguo: $input');
      }
      value = value.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'^[-+]?\d{1,3}(?:\.\d{3})+$').hasMatch(value)) {
      value = value.replaceAll('.', '');
    }
  }
  final match = RegExp(r'^([+-]?)(\d+)(?:\.(\d+))?$').firstMatch(value);
  if (match == null) throw FormatException('Valor inválido: $input');
  var fraction = match.group(3) ?? '';
  while (fraction.length > decimals && fraction.endsWith('0')) {
    fraction = fraction.substring(0, fraction.length - 1);
  }
  if (fraction.length > decimals) {
    throw FormatException('Precisão não suportada: $input');
  }
  final magnitude =
      int.tryParse('${match.group(2)!}${fraction.padRight(decimals, '0')}');
  if (magnitude == null || magnitude > 99999999999999) {
    throw const FormatException('Valor acima do limite de importação.');
  }
  return match.group(1) == '-' ? -magnitude : magnitude;
}

int _pow10(int n) {
  var v = 1;
  for (var i = 0; i < n; i++) {
    v *= 10;
  }
  return v;
}

/// Accept only negligible IEEE-754 export noise around an exact BRL cent.
(int, bool) _parseLedgerBrl(String text) {
  try {
    return (parseMinorUnits(text), false);
  } on FormatException {
    final m = RegExp(r'^([+-]?)(\d+)\.(\d{3,20})$').firstMatch(text.trim());
    if (m == null) rethrow;
    final scale = BigInt.from(10).pow(m[3]!.length);
    final numerator = BigInt.parse('${m[2]}${m[3]}') * BigInt.from(100);
    final cents = (numerator + scale ~/ BigInt.two) ~/ scale;
    final noise = (numerator - cents * scale).abs();
    if (noise * BigInt.from(1000000) > scale ||
        cents > BigInt.from(99999999999999)) rethrow;
    return ((m[1] == '-' ? -cents : cents).toInt(), true);
  }
}

DateTime parseLedgerDate(String input) {
  final m = RegExp(
          r'^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,6}))?)?$')
      .firstMatch(input.trim());
  if (m == null) throw FormatException('Data inválida: $input');
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  final h = int.parse(m[4] ?? '0');
  final mi = int.parse(m[5] ?? '0');
  final s = int.parse(m[6] ?? '0');
  final micros = int.parse((m[7] ?? '').padRight(6, '0'));
  final date = DateTime(y, mo, d, h, mi, s, micros ~/ 1000, micros % 1000);
  if (date.year != y ||
      date.month != mo ||
      date.day != d ||
      h > 23 ||
      mi > 59 ||
      s > 59) {
    throw FormatException('Data inexistente: $input');
  }
  return date;
}

/// Normalize supported RGB and ARGB metadata for the app's SQLite colors.
String? normalizeCsvColor(String? raw) {
  final value = raw?.trim().toLowerCase();
  if (value == null || value.isEmpty) return null;
  final color = value.replaceFirst(RegExp(r'^(?:0x|#)'), '');
  if (!RegExp(r'^(?:[0-9a-f]{6}|[0-9a-f]{8})$').hasMatch(color)) return null;
  return color.length == 6 ? '0xff$color' : '0x$color';
}

bool? _parsePaid(String? value) {
  switch (value?.trim().toLowerCase()) {
    case null:
    case '':
      return null;
    case 'true':
    case '1':
    case 'paid':
    case 'pago':
    case 'paga':
      return true;
    case 'false':
    case '0':
    case 'unpaid':
    case 'pending':
    case 'upcoming':
    case 'não pago':
    case 'não paga':
    case 'pendente':
    case 'por vir':
    case 'atrasado':
      return false;
    default:
      throw const FormatException('Situação do lançamento desconhecida.');
  }
}

const _paidColumns = ['paid', 'status', 'pago', 'situação'];
const _dueColumns = [
  'due date',
  'due_date',
  'vencimento',
  'data de vencimento'
];

T? _readOptional<T>(
  Map<String, String> source,
  List<String> columns,
  T? Function(String value) parse,
) {
  T? result;
  for (final column in columns) {
    final value = source[column]?.trim() ?? '';
    if (value.isEmpty) continue;
    final candidate = parse(value);
    if (candidate == null) continue;
    if (result != null && result != candidate) {
      throw const FormatException(
          'Colunas equivalentes têm valores diferentes.');
    }
    result = candidate;
  }
  return result;
}

String? _transactionType(String value) {
  final type = value.trim();
  if (type.isEmpty || type == 'null') return null;
  final name = type.startsWith('TransactionSpecialType.')
      ? type.substring('TransactionSpecialType.'.length)
      : type;
  switch (name) {
    case 'upcoming':
    case 'subscription':
    case 'repetitive':
    case 'credit':
    case 'debt':
      return 'TransactionSpecialType.$name';
    default:
      throw FormatException('Tipo desconhecido: $type');
  }
}

class LedgerCsvRow {
  LedgerCsvRow(
      {required this.source,
      required this.sourceLine,
      required this.id,
      required this.minorUnits,
      required this.decimals,
      required this.date,
      required this.income,
      this.explicitPaid,
      this.dueDate,
      this.sourceTransactionId});
  final Map<String, String> source;
  final int sourceLine, minorUnits, decimals;
  final String id;
  final String? sourceTransactionId;
  final DateTime date;
  final DateTime? dueDate;
  final bool income;
  final bool? explicitPaid;
  bool get paid => explicitPaid ?? true;
  DateTime get ledgerDate =>
      paid || sourceTransactionId != null ? date : dueDate ?? date;
  String? get categoryColor => normalizeCsvColor(source['color']);
  String? get subcategoryColor =>
      normalizeCsvColor(source['subcategory color']);
  double get amount => minorUnits / _pow10(decimals);
  String get account => source['account']!.trim();
  String get currency => source['currency']!.trim().toUpperCase();
  String get category => source['category name']!.trim();
  String get subcategory => source['subcategory name']!.trim();
  String get type => _transactionType(source['type']!) ?? 'null';
  String get walletKey => '$account\u0000$currency';
}

class LedgerImportPlan {
  LedgerImportPlan(this.rows, this.errors, this.warnings, this.digest);
  final List<LedgerCsvRow> rows;
  final List<String> errors, warnings;
  final String digest;
  bool get canImport => rows.isNotEmpty && errors.isEmpty;
  int get pendingCount => rows.where((row) => !row.paid).length;
  int get missingStatusCount =>
      rows.where((row) => row.explicitPaid == null).length;
  DateTime? get lastDate => rows.isEmpty
      ? null
      : rows
          .map((row) => row.ledgerDate)
          .reduce((left, right) => left.isAfter(right) ? left : right);
  Set<String> get accounts => rows.map((r) => r.walletKey).toSet();
  Set<String> get categories => rows.map((r) => r.category).toSet();
  Map<String, int> get countsByType {
    final counts = <String, int>{};
    for (final row in rows) {
      counts.update(row.type, (n) => n + 1, ifAbsent: () => 1);
    }
    return counts;
  }

  Map<String, Map<String, int>> get totals {
    final out = <String, Map<String, int>>{};
    for (final row in rows) {
      final key = '${row.currency}:${row.decimals}';
      final sums = out.putIfAbsent(key, () => {'income': 0, 'expense': 0});
      final field = row.income ? 'income' : 'expense';
      sums[field] = sums[field]! + row.minorUnits.abs();
    }
    return out;
  }
}

class LedgerCsvParser {
  LedgerImportPlan parse(String input) {
    final digest = sha256.convert(utf8.encode(input)).toString();
    final rows = <LedgerCsvRow>[], errors = <String>[], warnings = <String>[];
    if (utf8.encode(input).length > 20 * 1024 * 1024) {
      return LedgerImportPlan(
          [], ['O CSV excede 20 MB. Divida a exportação.'], [], digest);
    }
    late List<List<dynamic>> data;
    try {
      final clean = input.replaceFirst(RegExp(r'^\uFEFF'), '');
      final firstBreak = clean.indexOf('\n');
      final eol =
          firstBreak > 0 && clean[firstBreak - 1] == '\r' ? '\r\n' : '\n';
      data = const CsvToListConverter(
        shouldParseNumbers: false,
        allowInvalid: false,
      ).convert(clean, eol: eol);
    } catch (_) {
      return LedgerImportPlan(
          [], ['CSV malformado. Confira aspas e separadores.'], [], digest);
    }
    data.removeWhere((r) => r.every((v) => v.toString().trim().isEmpty));
    if (data.length < 2)
      return LedgerImportPlan([], ['CSV sem lançamentos.'], [], digest);
    final headers =
        data.first.map((v) => v.toString().trim().toLowerCase()).toList();
    final missing =
        ledgerCsvHeaders.where((h) => !headers.contains(h)).toList();
    if (missing.isNotEmpty || headers.toSet().length != headers.length) {
      return LedgerImportPlan(
          [],
          ['Cabeçalho CSV inválido. Colunas ausentes: ${missing.join(', ')}.'],
          [],
          digest);
    }
    if (data.length > 100001)
      return LedgerImportPlan(
          [], ['Limite: 100 mil lançamentos por arquivo.'], [], digest);
    final occurrences = <String, int>{};
    var linked = false,
        recurring = false,
        longNotes = false,
        duplicates = false;
    var decimalNoiseRows = 0;
    var invalidColorRows = 0;
    for (var i = 1; i < data.length; i++) {
      try {
        if (data[i].length != headers.length)
          throw const FormatException(
              'Número de colunas diferente do cabeçalho.');
        final source = <String, String>{
          for (var j = 0; j < headers.length; j++)
            headers[j]: data[i][j].toString(),
        };
        for (final h in ['account', 'currency', 'category name']) {
          if (source[h]!.trim().isEmpty)
            throw FormatException('Campo obrigatório vazio: $h');
        }
        if (!RegExp(r'^[A-Za-z0-9]{2,12}$')
            .hasMatch(source['currency']!.trim())) {
          throw const FormatException('Código de moeda inválido.');
        }
        for (final h in [
          'account',
          'title',
          'category name',
          'subcategory name'
        ]) {
          if (source[h]!.length > 250)
            throw FormatException('$h excede 250 caracteres.');
        }
        if (source['note']!.length > 10000)
          throw const FormatException('Nota excede 10 mil caracteres.');
        longNotes |= source['note']!.length > 500;
        if (!['true', 'false']
            .contains(source['income']!.trim().toLowerCase())) {
          throw const FormatException('income deve ser true ou false.');
        }
        final income = source['income']!.trim().toLowerCase() == 'true';
        final currency = source['currency']!.trim().toUpperCase();
        final amountString = source['amount']!.trim();
        // Preserve the exported precision for non-BRL currencies.
        final fraction = amountString.contains('.')
            ? amountString.split('.').last.length
            : 0;
        final decimals = currency == 'BRL' ? 2 : (fraction > 2 ? fraction : 2);
        if (decimals > 8)
          throw const FormatException('Moeda com mais de 8 casas decimais.');
        final parsedAmount = currency == 'BRL'
            ? _parseLedgerBrl(amountString)
            : (parseMinorUnits(amountString, decimals: decimals), false);
        final amount = parsedAmount.$1;
        if (parsedAmount.$2) decimalNoiseRows++;
        if ((income && amount < 0) || (!income && amount > 0)) {
          throw const FormatException(
              'Sinal do valor contradiz o campo income.');
        }
        final type = _transactionType(source['type']!);
        recurring |= type == 'TransactionSpecialType.subscription' ||
            type == 'TransactionSpecialType.repetitive';
        linked |=
            source['budget']!.isNotEmpty || source['objective']!.isNotEmpty;
        final explicitPaid = _readOptional(source, _paidColumns, _parsePaid);
        final dueDate = _readOptional(source, _dueColumns, parseLedgerDate);
        if (['color', 'subcategory color'].any((column) {
          final value = source[column]?.trim();
          return value != null &&
              value.isNotEmpty &&
              normalizeCsvColor(value) == null;
        })) {
          invalidColorRows++;
        }
        // Optional fields do not change IDs used by previous imports.
        final canonical = jsonEncode(ledgerCsvHeaders
            .map((h) => source[h]!.replaceAll('\r\n', '\n'))
            .toList());
        final rowHash = sha256.convert(utf8.encode(canonical)).toString();
        final occurrence = (occurrences[rowHash] ?? 0) + 1;
        occurrences[rowHash] = occurrence;
        duplicates |= occurrence > 1;
        rows.add(LedgerCsvRow(
            source: source,
            sourceLine: i + 1,
            id: 'lume-csv-$rowHash-$occurrence',
            minorUnits: amount,
            decimals: decimals,
            date: parseLedgerDate(source['date']!),
            income: income,
            explicitPaid: explicitPaid,
            dueDate: dueDate));
      } catch (e) {
        errors.add(
            'Linha ${i + 1}: ${e.toString().replaceFirst('FormatException: ', '')}');
      }
    }
    if (rows.any((row) => row.explicitPaid == null)) {
      warnings.add(
          'Linhas sem situação informada entram como histórico pago. O tipo Por vir descreve o lançamento e pode estar presente em pagamentos já efetuados.');
    }
    if (invalidColorRows > 0) {
      warnings.add(
          '$invalidColorRows linhas têm cores inválidas. Seus lançamentos serão preservados.');
    }
    warnings.add(
        'O banco registra horários com precisão de segundos. Frações de segundo permanecem no recibo CSV.');
    warnings.add(
        'Saldo inicial, transferências pareadas, anexos, orçamentos, metas e preferências completas não estão neste formato. Use um backup SQLite compatível para restaurar os dados completos.');
    warnings.add(
        'A proteção contra duplicatas reconhece CSVs importados pelo Centavento. Ela não identifica automaticamente cópias criadas manualmente ou restauradas por backup SQLite.');
    if (decimalNoiseRows > 0)
      warnings.add(
          '$decimalNoiseRows valores contêm resíduos numéricos do exportador, menores que R\$ 0,00000001. Eles serão normalizados para centavos; o valor bruto permanece no recibo CSV.');
    if (recurring)
      warnings.add(
          'Os tipos de assinatura/recorrência serão preservados como histórico. Este CSV não contém a periodicidade; nenhuma nova cobrança será gerada.');
    if (linked)
      warnings.add(
          'Nomes de orçamentos/metas serão mantidos no recibo original. As regras e os vínculos não podem ser reconstruídos apenas pelo nome.');
    if (longNotes)
      warnings.add(
          'Notas com mais de 500 caracteres serão preservadas integralmente (limite do Centavento: 10 mil).');
    if (duplicates)
      warnings.add(
          'Há linhas idênticas no arquivo. Cada ocorrência será preservada. Sem IDs originais, deduplicação entre exportações parciais é aproximada.');
    return LedgerImportPlan(rows, errors, warnings, digest);
  }
}
