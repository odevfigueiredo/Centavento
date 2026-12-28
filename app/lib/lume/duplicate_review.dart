import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart' show database;
import 'package:drift/drift.dart' show QueryRow;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

typedef _MatchKey = ({
  String title,
  double amount,
  DateTime date,
  String walletKey,
  String categoryKey,
  String? subcategoryKey,
  bool paid,
});

class DuplicateRecord {
  const DuplicateRecord({
    required this.origin,
    required this.note,
    this.dueDate,
  });

  final String origin;
  final String note;
  final DateTime? dueDate;
}

class DuplicateGroup {
  const DuplicateGroup._(
    this._key, {
    required this.walletName,
    required this.currency,
    required this.decimals,
    required this.categoryName,
    required this.subcategoryName,
    required this.records,
  });

  final _MatchKey _key;
  final String? walletName;
  final String? currency;
  final int decimals;
  final String? categoryName;
  final String? subcategoryName;
  final List<DuplicateRecord> records;

  String get title => _key.title;
  double get amount => _key.amount;
  DateTime get date => _key.date;
  bool get paid => _key.paid;
}

Stream<List<DuplicateGroup>> watchDuplicateGroups(FinanceDatabase db) {
  return db
      .customSelect(
        '''
    WITH matches AS (
      SELECT t.*,
        COUNT(*) OVER (
          PARTITION BY name, amount, date_created, wallet_fk, category_fk,
            sub_category_fk, paid
        ) AS match_count
      FROM transactions AS t
    )
    SELECT t.transaction_pk, t.name, t.amount, t.date_created, t.wallet_fk,
      t.category_fk, t.sub_category_fk, t.paid, t.note, t.original_date_due,
      t.method_added, w.name AS wallet_name, w.currency, w.decimals,
      c.name AS category_name, s.name AS subcategory_name
    FROM matches AS t
    LEFT JOIN wallets AS w ON w.wallet_pk = t.wallet_fk
    LEFT JOIN categories AS c ON c.category_pk = t.category_fk
    LEFT JOIN categories AS s ON s.category_pk = t.sub_category_fk
    WHERE t.match_count > 1
    ORDER BY t.date_created DESC, t.name,
      CASE WHEN t.transaction_pk GLOB 'lume-csv-*' THEN 0 ELSE 1 END,
      t.transaction_pk
    ''',
        readsFrom: {db.transactions, db.wallets, db.categories},
      )
      .watch()
      .map(_groups);
}

List<DuplicateGroup> _groups(List<QueryRow> rows) {
  final groups = <_MatchKey, DuplicateGroup>{};
  for (final row in rows) {
    final key = (
      title: row.read<String>('name'),
      amount: row.read<double>('amount'),
      date: row.read<DateTime>('date_created'),
      walletKey: row.read<String>('wallet_fk'),
      categoryKey: row.read<String>('category_fk'),
      subcategoryKey: row.readNullable<String>('sub_category_fk'),
      paid: row.read<bool>('paid'),
    );
    final group = groups.putIfAbsent(
      key,
      () => DuplicateGroup._(
        key,
        walletName: row.readNullable<String>('wallet_name'),
        currency: row.readNullable<String>('currency'),
        decimals: row.readNullable<int>('decimals') ?? 2,
        categoryName: row.readNullable<String>('category_name'),
        subcategoryName: row.readNullable<String>('subcategory_name'),
        records: [],
      ),
    );
    final pk = row.read<String>('transaction_pk');
    group.records.add(DuplicateRecord(
      origin: _describeOrigin(pk, row.readNullable<int>('method_added')),
      note: row.read<String>('note'),
      dueDate: row.readNullable<DateTime>('original_date_due'),
    ));
  }
  return groups.values.toList(growable: false);
}

String _describeOrigin(String pk, int? method) {
  if (pk.startsWith('lume-csv-')) return 'Importado de CSV pelo Centavento';
  if (pk.startsWith('lume-backup-'))
    return 'Importado de backup pelo Centavento';
  if (method == MethodAdded.csv.index) return 'Outra importação CSV';
  if (method == MethodAdded.email.index) return 'Registro por e-mail';
  if (method == MethodAdded.shared.index) return 'Registro compartilhado';
  if (method == MethodAdded.appLink.index) return 'Registro por link';
  return 'Outra origem';
}

class DuplicateReviewPage extends StatefulWidget {
  const DuplicateReviewPage({super.key});

  @override
  State<DuplicateReviewPage> createState() => _DuplicateReviewPageState();
}

class _DuplicateReviewPageState extends State<DuplicateReviewPage> {
  late final _groups = watchDuplicateGroups(database);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Revisão')),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: StreamBuilder<List<DuplicateGroup>>(
                stream: _groups,
                builder: (context, snapshot) {
                  final groups = snapshot.data ?? const <DuplicateGroup>[];
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: groups.length + 1,
                    itemBuilder: (context, index) {
                      if (index != 0) {
                        return _DuplicateCard(group: groups[index - 1]);
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                'Possíveis duplicidades',
                                style:
                                    Theme.of(context).textTheme.headlineSmall,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text('Compara título, valor, data, conta, '
                                'categoria, subcategoria e situação. Abra um grupo '
                                'para conferir a origem e os detalhes de cada lançamento.'),
                            const SizedBox(height: 12),
                            if (snapshot.hasError)
                              const Text(
                                  'Não foi possível consultar o histórico.')
                            else if (!snapshot.hasData)
                              const LinearProgressIndicator()
                            else if (groups.isEmpty)
                              const Text(
                                  'Nenhuma coincidência exata no histórico.')
                            else
                              Text(groups.length == 1
                                  ? '1 grupo para revisar'
                                  : groups.length.toString() +
                                      ' grupos para revisar'),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
      );
}

class _DuplicateCard extends StatelessWidget {
  const _DuplicateCard({required this.group});
  final DuplicateGroup group;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final shortDate = DateFormat('dd/MM/yyyy', locale);
    final moment = DateFormat('dd/MM/yyyy HH:mm:ss', locale);
    final amount = NumberFormat.currency(
      locale: locale,
      symbol: group.currency == null ? '' : group.currency!.toUpperCase() + ' ',
      decimalDigits: group.decimals.clamp(0, 10).toInt(),
    ).format(group.amount);
    final category = [group.categoryName, group.subcategoryName]
        .whereType<String>()
        .join(' / ');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        title: Text(group.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(amount + ' · ' + (group.paid ? 'Pago' : 'Pendente')),
            Text(group.records.length.toString() +
                ' registros · ' +
                shortDate.format(group.date)),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          Text(moment.format(group.date)),
          if (group.walletName != null) Text(group.walletName!),
          if (category.isNotEmpty) Text(category),
          for (final record in group.records) ...[
            const SizedBox(height: 12),
            Text(record.origin, style: Theme.of(context).textTheme.titleSmall),
            if (record.dueDate != null)
              Text('Vencimento · ' + shortDate.format(record.dueDate!)),
            if (record.note.trim().isNotEmpty) Text(record.note),
          ],
        ],
      ),
    );
  }
}
