import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:budget/database/tables.dart';
import 'package:crypto/crypto.dart';
import 'package:csv/csv.dart';
import 'package:sqlite3/sqlite3.dart';

import 'ledger_csv.dart';
import 'data_storage.dart';

/// Reads scheduled entries from a compatible native backup without applying
/// its settings, migration scripts or SQLite contents to the active database.
Future<LedgerImportPlan> readPendingBackup(File file) {
  final path = file.path;
  final version = schemaVersionGlobal;
  final upcoming = TransactionSpecialType.upcoming.index;
  return Isolate.run(() => _readPendingBackup(path, version, upcoming));
}

LedgerImportPlan _readPendingBackup(String path, int version, int upcoming) {
  final file = File(path);
  final size = file.lengthSync();
  if (size < 100 || size > maxBackupBytes) {
    throw const FormatException('O arquivo de backup tem um tamanho inválido.');
  }
  final handle = file.openSync();
  try {
    if (latin1.decode(handle.readSync(16)) != 'SQLite format 3\x00') {
      throw const FormatException(
          'Selecione um backup SQLite (.sql ou .sqlite).');
    }
  } finally {
    handle.closeSync();
  }

  final backup = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    backup.execute('PRAGMA trusted_schema = OFF');
    final sourceVersion =
        backup.select('PRAGMA user_version').single.values.single as int;
    if (sourceVersion > version) {
      throw const FormatException(
          'Atualize o Centavento para ler este backup.');
    }
    final sourceTables = backup.select("""
      SELECT name FROM sqlite_schema
      WHERE type = 'table'
        AND name IN ('transactions', 'categories', 'wallets')
    """);
    if (sourceTables.length != 3) {
      throw const FormatException('A estrutura do arquivo não é compatível.');
    }
    final check = backup.select('PRAGMA quick_check(1)');
    if (check.length != 1 || check.single.values.single != 'ok') {
      throw const FormatException('O arquivo de backup está corrompido.');
    }

    final pending = backup.select("""
      SELECT t.transaction_pk AS source_id, t.name AS title, t.amount,
             t.note, t.date_created, t.original_date_due, t.income,
             w.name AS account, w.currency,
             c.name AS category, c.colour AS color, c.icon_name AS icon,
             c.emoji_icon_name AS emoji, s.name AS subcategory,
             s.colour AS subcategory_color, s.icon_name AS subcategory_icon,
             s.emoji_icon_name AS subcategory_emoji
      FROM transactions t
      LEFT JOIN wallets w ON w.wallet_pk = t.wallet_fk
      LEFT JOIN categories c ON c.category_pk = t.category_fk
      LEFT JOIN categories s ON s.category_pk = t.sub_category_fk
      WHERE t.paid = 0 AND t.type = ? AND t.skip_paid = 0
      ORDER BY t.date_created, t.transaction_pk
      LIMIT 100001
    """, [upcoming]);
    if (pending.length > 100000) {
      throw const FormatException('Limite de 100 mil pendências por backup.');
    }

    const warnings = [
      'Esta operação importa apenas lançamentos em aberto do tipo Por vir. Use a restauração completa para recuperar anexos, preferências e outros dados do backup.',
    ];
    if (pending.isEmpty) return LedgerImportPlan([], [], warnings, '');

    // Validate the backup values with the same import parser used by CSV.
    String date(Object? seconds) => seconds == null
        ? ''
        : DateTime.fromMillisecondsSinceEpoch((seconds as int) * 1000)
            .toString();
    final values = [
      [
        ...ledgerCsvHeaders,
        'paid',
        'due date',
        'subcategory color',
        'subcategory icon',
        'subcategory emoji',
      ],
      for (final row in pending)
        [
          row['account'] ?? '',
          row['amount'],
          row['currency'] ?? '',
          row['title'],
          row['note'],
          date(row['date_created']),
          row['income'] == 1,
          'TransactionSpecialType.upcoming',
          row['category'] ?? '',
          row['subcategory'] ?? '',
          row['color'] ?? '',
          row['icon'] ?? '',
          row['emoji'] ?? '',
          '',
          '',
          false,
          date(row['original_date_due']),
          row['subcategory_color'] ?? '',
          row['subcategory_icon'] ?? '',
          row['subcategory_emoji'] ?? '',
        ],
    ];
    final parsed = LedgerCsvParser().parse(
      const ListToCsvConverter().convert(values),
    );
    final rows = <LedgerCsvRow>[];
    for (final record in parsed.rows) {
      final source = pending[record.sourceLine - 2]['source_id'] as String;
      final hash = sha256.convert(utf8.encode('pending-sqlite:$source'));
      rows.add(LedgerCsvRow(
        source: record.source,
        sourceLine: record.sourceLine,
        id: 'lume-backup-$hash',
        sourceTransactionId: source,
        minorUnits: record.minorUnits,
        decimals: record.decimals,
        date: record.date,
        income: record.income,
        explicitPaid: false,
        dueDate: record.dueDate,
      ));
    }
    return LedgerImportPlan(rows, parsed.errors, warnings, parsed.digest);
  } on SqliteException {
    throw const FormatException('A estrutura do backup não é compatível.');
  } finally {
    backup.dispose();
  }
}
