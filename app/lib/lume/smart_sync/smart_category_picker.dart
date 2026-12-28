part of 'smart_sync_page.dart';

class _SmartIcon extends StatelessWidget {
  const _SmartIcon(this.c, this.id);
  final SmartSyncController c;
  final String id;

  @override
  Widget build(BuildContext context) {
    final category = c.categoryDetails[id];
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 10),
      child: category == null
          ? const Icon(Icons.category_outlined)
          : IgnorePointer(
              child: CategoryIcon(
                category: category,
                size: 21,
                sizePadding: 15,
                margin: EdgeInsetsDirectional.zero,
                canEditByLongPress: false,
              ),
            ),
    );
  }
}

class _CategoryChoice extends StatelessWidget {
  const _CategoryChoice(this.c, this.values, this.value, this.onChanged);
  final SmartSyncController c;
  final Map<String, String> values;
  final String? value;
  final ValueChanged<String> onChanged;

  Future<void> _choose(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final selected =
        await _open<String>(context, _CategoryPicker(c, values, value));
    if (context.mounted && selected != null) onChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    final valid = values.containsKey(value);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Semantics(
        button: true,
        child: InkWell(
          key: const ValueKey('smart-category-choice'),
          onTap: values.isEmpty ? null : () => _choose(context),
          child: InputDecorator(
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Categoria',
              suffixIcon: Icon(Icons.expand_more),
            ),
            child: Row(children: [
              if (valid) _SmartIcon(c, value!),
              Expanded(
                  child: Text(valid ? c.categoryLabel(value)! : 'Selecione')),
            ]),
          ),
        ),
      ),
    );
  }
}

class _CategoryPicker extends StatefulWidget {
  const _CategoryPicker(this.c, this.values, this.value);
  final SmartSyncController c;
  final Map<String, String> values;
  final String? value;

  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker> {
  String query = '';

  Widget _list(bool children) {
    final c = widget.c;
    final ids = widget.values.keys.where((id) {
      final parent = c.categoryDetails[id]?.mainCategoryPk;
      return (parent != null) == children &&
          SmartEngine.normalize(c.categoryLabel(id) ?? '').contains(query);
    }).toList();
    if (ids.isEmpty) {
      return Center(
          child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(query.isNotEmpty
            ? 'Nenhum resultado nesta aba.'
            : children
                ? 'Nenhuma subcategoria disponível.'
                : 'Nenhuma categoria disponível.'),
      ));
    }
    return ListView.builder(
      key: PageStorageKey(children),
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: ids.length,
      itemBuilder: (context, i) {
        final id = ids[i];
        final selected = id == widget.value;
        final parent = c.categoryDetails[id]?.mainCategoryPk;
        return ListTile(
          selected: selected,
          selectedTileColor:
              Theme.of(context).colorScheme.primaryContainer.withOpacity(.3),
          leading: _SmartIcon(c, id),
          title: Text(widget.values[id]!),
          subtitle: parent != null ? Text(c.categories[parent] ?? '') : null,
          trailing: selected ? const Icon(Icons.check_circle_outline) : null,
          onTap: () => Navigator.pop(context, id),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final child =
        widget.c.categoryDetails[widget.value]?.mainCategoryPk != null;
    return DefaultTabController(
      length: 2,
      initialIndex: child ? 1 : 0,
      child: Scaffold(
        appBar: AppBar(title: const Text('Categoria')),
        body: _Body(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Buscar pelo nome',
                  border: OutlineInputBorder(),
                ),
                onChanged: (text) =>
                    setState(() => query = SmartEngine.normalize(text.trim())),
              ),
            ),
            TabBar(
              isScrollable: MediaQuery.textScalerOf(context).scale(14) > 17 ||
                  MediaQuery.sizeOf(context).width < 340,
              tabs: const [Tab(text: 'Categorias'), Tab(text: 'Subcategorias')],
            ),
            Expanded(child: TabBarView(children: [_list(false), _list(true)])),
          ]),
        ),
      ),
    );
  }
}
