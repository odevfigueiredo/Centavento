import 'package:budget/functions.dart';
import 'package:budget/main.dart' show pageNavigationFrameworkKey;
import 'package:budget/struct/navBarIconsData.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/destinationDirectory.dart';
import 'package:budget/widgets/openBottomSheet.dart' show getIsFullScreen;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

String mobileNavigationLabel(BuildContext context, String key) => switch (key) {
      'investments' => navigationCopy(context, 'Investimentos', 'Investments'),
      'transactions'
          when Localizations.localeOf(context).languageCode == 'pt' =>
        'Extrato',
      _ => navBarIconsData[key]!.label.tr(),
    };

Future<void> openMobileNavigationSettings(BuildContext context) async {
  await pushRoute(context, const MobileNavigationSettingsPage());
}

class MobileNavigationSettingsPage extends StatefulWidget {
  const MobileNavigationSettingsPage({super.key});

  @override
  State<MobileNavigationSettingsPage> createState() =>
      _MobileNavigationSettingsPageState();
}

class _MobileNavigationSettingsPageState
    extends State<MobileNavigationSettingsPage> {
  static const maxTabs = 5;
  List<String> _tabs = mobileTabKeys();
  bool _labels = appStateSettings['lumeMobileTabLabels'] != false;
  bool _swipe = appStateSettings['lumeSwipeTabs'] != false;
  String _create = switch (appStateSettings['lumeMobileCreateAction']) {
    'menu' => 'menu',
    'hidden' => 'hidden',
    _ => 'transaction',
  };
  bool _saving = false;

  String _copy(String pt, String en) => navigationCopy(context, pt, en);

  void _move(int from, int to) {
    setState(() => _tabs.insert(to, _tabs.removeAt(from)));
  }

  void _reset() {
    setState(() {
      _tabs = [...defaultMobileTabs];
      _labels = true;
      _swipe = true;
      _create = 'transaction';
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await updateSettings(
        'lumeMobileTabs',
        _tabs.toList(),
        updateGlobalState: true,
        additionalSettings: {
          'lumeMobileTabLabels': _labels,
          'lumeSwipeTabs': _swipe,
          'lumeMobileCreateAction': _create,
        },
      );
      if (!mounted) return;
      pageNavigationFrameworkKey.currentState?.refreshMobileNavigation();
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_copy('Falha ao salvar a barra de navegação.',
            'Could not save the navigation bar.')),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const divider = Divider(height: 24);
    return Scaffold(
      appBar: AppBar(
        title: Text(_copy('Barra de navegação', 'Navigation bar')),
        actions: [
          IconButton(
            tooltip: _copy('Restaurar padrão', 'Restore defaults'),
            onPressed: _saving ? null : _reset,
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      if (getIsFullScreen(context))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(_copy(
                            'Estas opções controlam a barra inferior em telas compactas. O menu lateral mantém sua organização.',
                            'These options control the bottom bar on compact screens. The sidebar keeps its own layout.',
                          )),
                        ),
                      Text(_copy('Abas visíveis', 'Visible tabs'),
                          style: theme.textTheme.titleMedium),
                      Text(_copy(
                          '${_tabs.length} de $maxTabs abas. Arraste ou use as setas para ordenar.',
                          '${_tabs.length} of $maxTabs tabs. Drag or use the arrows to reorder.')),
                      const SizedBox(height: 8),
                      ReorderableListView.builder(
                        buildDefaultDragHandles: false,
                        physics: const NeverScrollableScrollPhysics(),
                        shrinkWrap: true,
                        itemCount: _tabs.length,
                        onReorder: (from, to) =>
                            _move(from, from < to ? to - 1 : to),
                        itemBuilder: (context, index) {
                          final key = _tabs[index];
                          final label = mobileNavigationLabel(context, key);
                          return ListTile(
                            key: ValueKey(key),
                            contentPadding: EdgeInsets.zero,
                            leading: ReorderableDragStartListener(
                              index: index,
                              enabled: !_saving,
                              child: const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(Icons.drag_handle_rounded),
                              ),
                            ),
                            title: Text(label),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip:
                                      _copy('Subir $label', 'Move $label up'),
                                  onPressed: index > 0 && !_saving
                                      ? () => _move(index, index - 1)
                                      : null,
                                  icon: const Icon(Icons.arrow_upward_rounded),
                                ),
                                IconButton(
                                  tooltip: _copy(
                                      'Descer $label', 'Move $label down'),
                                  onPressed:
                                      index < _tabs.length - 1 && !_saving
                                          ? () => _move(index, index + 1)
                                          : null,
                                  icon:
                                      const Icon(Icons.arrow_downward_rounded),
                                ),
                                IconButton(
                                  tooltip:
                                      _copy('Remover $label', 'Remove $label'),
                                  onPressed: _tabs.length > 1 && !_saving
                                      ? () => setState(() => _tabs.remove(key))
                                      : null,
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      if (_tabs.length < maxTabs) ...[
                        const SizedBox(height: 12),
                        Text(_copy('Adicionar aba', 'Add tab'),
                            style: theme.textTheme.titleSmall),
                        const SizedBox(height: 4),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final key in mobileTabOptions)
                              if (!_tabs.contains(key))
                                ActionChip(
                                  avatar: Icon(navBarIconsData[key]!.iconData,
                                      size: 17),
                                  label:
                                      Text(mobileNavigationLabel(context, key), textAlign: TextAlign.center),
                                  onPressed: _saving
                                      ? null
                                      : () => setState(() => _tabs.add(key)),
                                ),
                          ],
                        ),
                      ],
                      divider,
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                            _copy('Mostrar nomes das abas', 'Show tab labels')),
                        value: _labels,
                        onChanged: _saving
                            ? null
                            : (value) => setState(() => _labels = value),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                            _copy('Deslizar entre abas', 'Swipe between tabs')),
                        value: _swipe,
                        onChanged: _saving
                            ? null
                            : (value) => setState(() => _swipe = value),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: _create,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: _copy('Botão de criação', 'Create button'),
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          DropdownMenuItem(
                              value: 'transaction',
                              child: Text(
                                  _copy('Novo lançamento', 'New transaction'))),
                          DropdownMenuItem(
                              value: 'menu',
                              child: Text(
                                  _copy('Menu de criação', 'Creation menu'))),
                          DropdownMenuItem(
                              value: 'hidden',
                              child: Text(_copy('Oculto', 'Hidden'))),
                        ],
                        onChanged: _saving
                            ? null
                            : (value) {
                                if (value != null)
                                  setState(() => _create = value);
                              },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_copy('Salvar barra', 'Save navigation'), textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
