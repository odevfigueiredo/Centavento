import 'dart:convert';
import 'dart:io';
import 'package:budget/lume/ledger_csv.dart';

/// Analyze a private CSV without copying its individual transactions to source.
void main(List<String> args) {
  if (args.length != 1) {
    stderr
        .writeln('Uso: dart run tool/validate_ledger_export.dart caminho.csv');
    exitCode = 64;
    return;
  }
  final plan = LedgerCsvParser().parse(File(args.single).readAsStringSync());
  stdout.writeln(const JsonEncoder.withIndent('  ').convert({
    'valid': plan.canImport,
    'rows': plan.rows.length,
    'accounts': plan.accounts.length,
    'categories': plan.categories.length,
    'subcategories': plan.rows
        .where((r) => r.subcategory.isNotEmpty)
        .map((r) => '${r.category}/${r.subcategory}')
        .toSet()
        .length,
    'countsByType': plan.countsByType,
    'totalsMinorUnits': plan.totals,
    'longNotes': plan.rows.where((r) => r.source['note']!.length > 500).length,
    'errors': plan.errors,
    'warnings': plan.warnings,
    'sha256': plan.digest,
  }));
  if (!plan.canImport) exitCode = 1;
}
