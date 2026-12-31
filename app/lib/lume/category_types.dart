import 'package:budget/database/tables.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'smart_sync/engine.dart' show SmartEngine;

class CategoryTypesLink extends StatelessWidget {
  const CategoryTypesLink(this.db, {super.key, this.onReturn});
  final FinanceDatabase db;
  final Future<void> Function()? onReturn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
        margin: const EdgeInsets.only(bottom: 12),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: theme.colorScheme.outlineVariant)),
        child: ListTile(
            leading: CircleAvatar(
                backgroundColor: theme.colorScheme.primary.withOpacity(.12),
                child: Icon(Icons.account_tree_outlined,
                    color: theme.colorScheme.primary)),
            title: const Text('Categorias e subcategorias'),
            subtitle: const Text('Definir renda ou gasto'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              await Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => CategoryTypesPage(db)));
              if (context.mounted) await onReturn?.call();
            }));
  }
}

class CategoryTypesPage extends StatefulWidget {
  const CategoryTypesPage(this.db, {super.key});
  final FinanceDatabase db;
  @override
  State<CategoryTypesPage> createState() => _CategoryTypesPageState();
}

class _CategoryTypesPageState extends State<CategoryTypesPage> {
  late final _rows = (widget.db.select(widget.db.categories)
        ..where((c) => c.categoryPk.equals('0').not())
        ..orderBy([(c) => OrderingTerm.asc(c.order)]))
      .watch();
  String _query = '';
  final _writing = <String>{};

  Future<void> _save(TransactionCategory item, bool income) async {
    final id = item.categoryPk;
    if (id == '0' || income == item.income || !_writing.add(id)) return;
    setState(() {});
    try {
      // Only the default direction changes. Never rewrite old transactions
      // or overwrite simultaneous edits to the name, parent or appearance.
      final updated = await (widget.db.update(widget.db.categories)
            ..where((row) => row.categoryPk.equals(id)))
          .write(CategoriesCompanion(
              income: Value(income), dateTimeModified: Value(DateTime.now())));
      if (updated != 1) throw StateError('missing');
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Não foi possível salvar o tipo. Tente de novo.')));
    } finally {
      if (mounted) setState(() => _writing.remove(id));
    }
  }

  Widget _entry(TransactionCategory category, {bool child = false}) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final tone = category.income
        ? (dark ? const Color(0xff81dfbc) : const Color(0xff00654f))
        : (dark ? const Color(0xffffb297) : const Color(0xff963918));
    final id = category.categoryPk;
    final title = Row(children: [
      if (child) ...[
        Icon(Icons.subdirectory_arrow_right_rounded,
            size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 4)
      ],
      IgnorePointer(
          child: CategoryIcon(
              category: category,
              size: child ? 17 : 21,
              sizePadding: 12,
              margin: EdgeInsetsDirectional.zero,
              canEditByLongPress: false)),
      const SizedBox(width: 8),
      Expanded(
          child: Text(category.name,
              style: child
                  ? theme.textTheme.bodyMedium
                  : theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold)))
    ]);
    final control = Semantics(
        label: 'Tipo de ${category.name}',
        child: SegmentedButton<bool>(
            style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) =>
                    states.contains(WidgetState.selected)
                        ? tone.withOpacity(.15)
                        : Colors.transparent),
                foregroundColor: WidgetStateProperty.resolveWith((states) =>
                    states.contains(WidgetState.selected)
                        ? tone
                        : theme.colorScheme.onSurfaceVariant),
                padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 9)),
                side: WidgetStatePropertyAll(
                    BorderSide(color: theme.colorScheme.outlineVariant))),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                  value: false,
                  label: Text('Gasto',
                      key: ValueKey('expense-$id'),
                      style: TextStyle(
                          fontWeight: !category.income
                              ? FontWeight.w800
                              : FontWeight.normal))),
              ButtonSegment(
                  value: true,
                  label: Text('Renda',
                      key: ValueKey('income-$id'),
                      style: TextStyle(
                          fontWeight: category.income
                              ? FontWeight.w800
                              : FontWeight.normal))),
            ],
            selected: {category.income},
            onSelectionChanged: _writing.contains(id)
                ? null
                : (s) => _save(category, s.single)));
    return Padding(
        padding: EdgeInsets.fromLTRB(child ? 20 : 12, 10, 12, 10),
        child: LayoutBuilder(builder: (context, box) {
          if (box.maxWidth < 310 * MediaQuery.textScalerOf(context).scale(1)) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [title, const SizedBox(height: 4), control]);
          }
          return Row(children: [
            Expanded(child: title),
            const SizedBox(width: 8),
            control
          ]);
        }));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
        appBar: AppBar(title: const Text('Renda e gasto')),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: StreamBuilder<List<TransactionCategory>>(
                        stream: _rows,
                        builder: (context, snapshot) {
                          if (snapshot.hasError)
                            return const Center(
                                child: Text(
                                    'Não foi possível ler as categorias.'));
                          if (!snapshot.hasData)
                            return const Center(
                                child: CircularProgressIndicator());
                          final rows = snapshot.data!;
                          final children =
                              <String, List<TransactionCategory>>{};
                          for (final row in rows) {
                            if (row.mainCategoryPk != null)
                              (children[row.mainCategoryPk!] ??= []).add(row);
                          }
                          bool matches(TransactionCategory c) =>
                              SmartEngine.normalize(c.name).contains(_query);
                          final groups = rows
                              .where((row) =>
                                  row.mainCategoryPk == null &&
                                  (matches(row) ||
                                      children[row.categoryPk]?.any(matches) ==
                                          true))
                              .toList();
                          return ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              itemCount: groups.length + 1,
                              itemBuilder: (context, i) {
                                if (i == 0)
                                  return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text('Categorias e subcategorias',
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.bold)),
                                        const SizedBox(height: 6),
                                        Text(
                                            'Escolha o tipo de cada item. O Smart Sync usa essa escolha nas sugestões. Os lançamentos anteriores ficam como estão.',
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                    color: theme.colorScheme
                                                        .onSurfaceVariant)),
                                        const SizedBox(height: 14),
                                        TextField(
                                            decoration: InputDecoration(
                                                prefixIcon:
                                                    const Icon(Icons.search),
                                                hintText: 'Buscar por nome',
                                                border: OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            18))),
                                            onChanged: (value) => setState(() =>
                                                _query = SmartEngine.normalize(
                                                    value.trim()))),
                                        const SizedBox(height: 18),
                                        if (groups.isEmpty)
                                          const Text(
                                              'Nenhuma categoria encontrada.',
                                              textAlign: TextAlign.center),
                                      ]);
                                final parent = groups[i - 1];
                                return Card(
                                    key: ValueKey(parent.categoryPk),
                                    margin: const EdgeInsets.only(bottom: 12),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(20),
                                        side: BorderSide(
                                            color: theme
                                                .colorScheme.outlineVariant
                                                .withOpacity(.65))),
                                    child: Column(children: [
                                      _entry(parent),
                                      for (final child
                                          in children[parent.categoryPk] ??
                                              <TransactionCategory>[])
                                        if (matches(parent) ||
                                            matches(child)) ...[
                                          const Divider(
                                              height: 1,
                                              indent: 20,
                                              endIndent: 16),
                                          _entry(child, child: true)
                                        ]
                                    ]));
                              });
                        })))));
  }
}
