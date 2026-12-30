import 'package:budget/lume/play_access.dart';
import 'package:budget/lume/plan_style.dart';
import 'package:budget/widgets/colorPicker.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:budget/widgets/navigationSidebar.dart'
    show getWidthNavigationSidebar;
import 'package:budget/lume/brand.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:budget/colors.dart';
import 'package:budget/functions.dart' show pushRoute;
import 'motion_settings_page.dart';
import 'package:budget/lume/portable_preferences.dart'
    show captureAppearanceTheme, isValidSavedThemeName;
import 'package:budget/pages/editHomePage.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/categoryIcon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _presets = <String, Map<String, Object>>{
  'Centavento': {
    'theme': 'dark',
    'lumeAmoled': true,
    'lumeCardTone': 'graphite',
    'accentColor': centaventoAccentHex,
    'increaseTextContrast': false,
    'lumeCompact': false,
    'lumeRadius': 16.0,
    'lumeHeadingStyle': 'editorial',
    'lumeIconPack': 'signature',
    'lumeIconShape': 'rounded',
    'lumeIconBorder': 'fine',
    'lumeIconFill': 'tinted',
    'lumeSurfaceLines': true,
  },
  'Aurora': {
    'theme': 'dark',
    'lumeAmoled': true,
    'lumeCardTone': 'graphite',
    'accentColor': '0xff5ee5b0',
    'increaseTextContrast': false,
    'lumeCompact': false,
  },
  'Safira': {
    'theme': 'dark',
    'lumeAmoled': true,
    'lumeCardTone': 'pure',
    'accentColor': '0xff92bbff',
    'increaseTextContrast': true,
    'lumeCompact': true,
  },
  'Luz do dia': {
    'theme': 'light',
    'lumeAmoled': false,
    'lumeCardTone': 'graphite',
    'accentColor': '0xff70539b',
    'increaseTextContrast': true,
    'lumeCompact': false,
  },
};

enum _ColorRole {
  accent('accentColor', 'Destaque', centaventoGreen),
  income('lumeIncomeColor', 'Receitas', Color(0xFF5EE5B0)),
  expense('lumeExpenseColor', 'Despesas', Color(0xFFFF8D9E));

  const _ColorRole(this.key, this.label, this.fallback);

  final String key;
  final String label;
  final Color fallback;
}

class AppearancePage extends StatefulWidget {
  const AppearancePage({super.key});

  @override
  State<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends State<AppearancePage> {
  final _hexController = TextEditingController();
  _ColorRole _role = _ColorRole.accent;
  String? _colorError;

  @override
  void initState() {
    super.initState();
    playAccess.addListener(_refreshPlan);
    _showCurrentColor();
  }

  void _refreshPlan() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    playAccess.removeListener(_refreshPlan);
    _hexController.dispose();
    super.dispose();
  }

  Color get _chosenColor => HexColor(
        appStateSettings[_role.key] as String?,
        defaultColor: _role.fallback,
      );

  void _showCurrentColor() {
    final stored = appStateSettings[_role.key];
    _hexController.text = stored == null ? '' : colorToHex(_chosenColor);
    _colorError = null;
  }

  Future<void> _change(
    String setting,
    Object? value, {
    Map<String, Object?> additionalSettings = const {},
    bool refreshColorField = false,
  }) async {
    if (!playAccess.plan.fullStyle &&
        (const {
              'accentColor',
              'accentSystemColor',
              'lumeIncomeColor',
              'lumeExpenseColor',
              'lumeAmoled',
              'lumeCardTone',
              'font',
              'lumeRadius',
              'lumeCompact',
              'lumeSurfaceLines',
              'lumeHeadingStyle',
              'lumeNamedColors',
              savedThemesPreference
            }.contains(setting) ||
            additionalSettings.containsKey('accentColor'))) {
      return showStylePlans(context);
    }
    await updateSettings(setting, value,
        updateGlobalState: true, additionalSettings: additionalSettings);
    if (mounted) {
      setState(() {
        if (refreshColorField) _showCurrentColor();
      });
    }
  }

  void _applyPreset(Map<String, Object> preset) {
    if (!playAccess.plan.fullStyle) {
      showStylePlans(context);
      return;
    }
    _change(
      'accentSystemColor',
      false,
      additionalSettings: {
        ...preset,
        'forceFullDarkBackground': preset['lumeAmoled'],
      },
      refreshColorField: true,
    );
  }

  Map<String, Map<String, Object?>> get _savedThemes {
    final stored = appStateSettings[savedThemesPreference];
    final previous = appStateSettings[legacyAppearancePreference];
    return {
      if (previous is Map && previous.isNotEmpty)
        'Estilo salvo': captureAppearanceTheme(previous),
      if (stored is Map)
        for (final item in stored.entries)
          if (item.key is String && item.value is Map)
            item.key as String: captureAppearanceTheme(item.value as Map),
    };
  }

  Future<void> _writeThemes(Map<String, Map<String, Object?>> styles) =>
      _change(savedThemesPreference, styles,
          additionalSettings: const {legacyAppearancePreference: null});

  Future<void> _nameTheme({String? rename}) async {
    bool hasName(Map themes, String name) => themes.keys.any((key) =>
        key != rename && (key as String).toLowerCase() == name.toLowerCase());

    final form = GlobalKey<FormState>();
    var typed = rename ?? '';
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowAlignment: OverflowBarAlignment.center,
        title: Text(rename == null ? 'Salvar tema' : 'Renomear tema'),
        scrollable: true,
        content: SizedBox(
          width: 360,
          child: Form(
            key: form,
            child: TextFormField(
              initialValue: typed,
              autofocus: true,
              maxLength: maxSavedThemeNameLength,
              decoration: const InputDecoration(labelText: 'Nome do tema'),
              onChanged: (value) => typed = value,
              validator: (_) {
                final name = typed.trim();
                if (name.isEmpty) return 'Informe um nome.';
                if (!isValidSavedThemeName(name))
                  return 'Informe um nome válido.';
                if (hasName(_savedThemes, name)) {
                  return 'Já existe um tema com esse nome.';
                }
                return null;
              },
              onFieldSubmitted: (_) {
                if (form.currentState!.validate()) {
                  Navigator.pop(context, typed.trim());
                }
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar', textAlign: TextAlign.center),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate())
                Navigator.pop(context, typed.trim());
            },
            child: const Text('Salvar', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
    if (!mounted || name == null || name == rename) return;
    final current = _savedThemes;
    if (hasName(current, name)) return;
    final values = rename == null
        ? captureAppearanceTheme(appStateSettings)
        : current.remove(rename);
    if (values == null || values.isEmpty || current.length >= maxSavedThemes)
      return;
    current[name] = values;
    await _writeThemes(current);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Tema “$name” salvo.')));
  }

  Future<void> _removeTheme(String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowAlignment: OverflowBarAlignment.center,
        title: const Text('Excluir tema salvo?'),
        content: Text('“$name” será removido de Meus temas.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar', textAlign: TextAlign.center),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final themes = _savedThemes..remove(name);
    await _writeThemes(themes);
  }

  Future<void> _restoreAppearance(Map<String, Object?> values) async {
    if (values.isEmpty || !mounted) return;
    if (!playAccess.plan.fullStyle) return showStylePlans(context);
    await _change(
      'theme',
      values['theme'] ?? appStateSettings['theme'],
      additionalSettings: captureAppearanceTheme(values),
      refreshColorField: true,
    );
  }

  Future<void> _restoreDefaultAppearance() async {
    final defaults = await getDefaultPreferences();
    if (mounted) await _restoreAppearance(defaults);
  }

  Future<void> _applyColor(Color? color) => !playAccess.plan.fullStyle
      ? showStylePlans(context)
      : _change(
          _role.key,
          toHexString(color),
          additionalSettings: _role == _ColorRole.accent
              ? {'accentSystemColor': false}
              : const {},
          refreshColorField: true,
        );

  Map<String, String> get _namedColors {
    final stored = appStateSettings['lumeNamedColors'];
    if (stored is! Map) return {};
    return Map.fromEntries(stored.entries
        .where((entry) => entry.key is String && entry.value is String)
        .map((entry) => MapEntry(entry.key as String, entry.value as String)));
  }

  Future<void> _selectColor({String? edit}) async {
    var color = edit == null ? _chosenColor : HexColor(_namedColors[edit]);
    final result = await showDialog<({Color color, String name})>(
      context: context,
      builder: (context) {
        var name = edit ?? '';
        return StatefulBuilder(
          builder: (context, refresh) => AlertDialog(
            actionsAlignment: MainAxisAlignment.center,
            actionsOverflowAlignment: OverflowBarAlignment.center,
            title: const Text('Roda de cores'),
            scrollable: true,
            content: SizedBox(
              width: 280,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LayoutBuilder(
                      builder: (context, box) => RingColorPicker(
                            pickerColor: color,
                            colorPickerHeight:
                                box.maxWidth.clamp(0.0, 230.0).toDouble(),
                            onColorChanged: (value) =>
                                refresh(() => color = value),
                          )),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_role == _ColorRole.accent) ...[
                        CentaventoLogo(size: 36, color: color),
                        const SizedBox(width: 12),
                      ],
                      Text(colorToHex(color)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: edit,
                    maxLength: 36,
                    onChanged: (value) => name = value.trim(),
                    decoration:
                        const InputDecoration(labelText: 'Nome para salvar'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar', textAlign: TextAlign.center)),
              FilledButton(
                  onPressed: () =>
                      Navigator.pop(context, (color: color, name: name)),
                  child: const Text('Aplicar', textAlign: TextAlign.center)),
            ],
          ),
        );
      },
    );
    if (result == null || !mounted) return;
    if (!playAccess.plan.fullStyle) return showStylePlans(context);
    final palette = _namedColors;
    if (result.name.isNotEmpty) {
      if (edit != null && edit != result.name) palette.remove(edit);
      palette[result.name] = colorToHex(result.color);
      await _change('lumeNamedColors', palette);
    }
    if (mounted) await _applyColor(result.color);
  }

  void _submitColor() {
    final hex = _hexController.text.trim().replaceFirst(
          RegExp(r'^(#|0x)', caseSensitive: false),
          '',
        );
    final isRgb = RegExp(r'^[0-9a-f]{6}$', caseSensitive: false).hasMatch(hex);
    final isLegacyArgb =
        RegExp(r'^ff[0-9a-f]{6}$', caseSensitive: false).hasMatch(hex);
    if (!isRgb && !isLegacyArgb) {
      setState(() => _colorError = 'Informe seis dígitos hexadecimais.');
      return;
    }
    _applyColor(HexColor(hex));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900 &&
            MediaQuery.textScalerOf(context).scale(1) <= 1.15;
        final spacing = wide ? 24.0 : 16.0;
        final custom = playAccess.plan.fullStyle;
        final display = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _AppearancePreview(),
            SizedBox(height: spacing),
            _buildPresets(context),
            if (wide && custom) ...[
              SizedBox(height: spacing),
              _buildColors(context),
            ],
          ],
        );
        final controls = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildDisplaySettings(),
            SizedBox(height: spacing),
            if (!wide && custom) ...[
              _buildColors(context),
              SizedBox(height: spacing),
            ],
            _buildIconSettings(),
            SizedBox(height: spacing),
            _buildLayoutSettings(context),
          ],
        );

        return SingleChildScrollView(
          padding: EdgeInsets.all(wide ? 32 : 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Personalizar aparência',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  SizedBox(height: spacing),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: display),
                        SizedBox(width: spacing),
                        Expanded(flex: 6, child: controls),
                      ],
                    )
                  else ...[
                    display,
                    SizedBox(height: spacing),
                    controls,
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPresets(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!playAccess.plan.fullStyle) {
      return _AppearanceGroup(
        title: 'Tema padrão',
        children: [
          Row(children: [
            const CircleAvatar(radius: 11, backgroundColor: centaventoGreen),
            const SizedBox(width: 10),
            Expanded(
                child: Text('Centavento · Esmeralda',
                    style: Theme.of(context).textTheme.titleMedium)),
          ]),
          const SizedBox(height: 12),
          const Text(
              'Personalize o destaque, o ícone do app e as cores de receitas e despesas com Plus.'),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => showStylePlans(context),
            icon: const Icon(Icons.lock_outline),
            label: const Text('Cores ilimitadas com Plus', textAlign: TextAlign.center),
          ),
        ],
      );
    }
    final themes = _savedThemes;
    return _AppearanceGroup(
      title: 'Temas prontos',
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in _presets.entries)
              ChoiceChip(
                avatar: CircleAvatar(
                    backgroundColor:
                        HexColor(preset.value['accentColor'] as String)),
                label: Text(preset.key, textAlign: TextAlign.center),
                selected: appStateSettings['accentSystemColor'] == false &&
                    preset.value.entries.every(
                        (entry) => appStateSettings[entry.key] == entry.value),
                onSelected: (selected) {
                  if (selected) _applyPreset(preset.value);
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Escolha um tema e ajuste cada detalhe na prévia.',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        Text('Meus temas', style: Theme.of(context).textTheme.titleMedium),
        for (final entry in themes.entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              radius: 11,
              backgroundColor: HexColor(entry.value['accentColor'] as String?,
                  defaultColor: scheme.primary),
            ),
            title: Text(entry.key),
            selected: entry.value.isNotEmpty &&
                entry.value.entries.every((setting) =>
                    appStateSettings[setting.key] == setting.value),
            onTap: () => _restoreAppearance(entry.value),
            trailing: PopupMenuButton<String>(
              tooltip: 'Opções de ${entry.key}',
              onSelected: (action) {
                switch (action) {
                  case 'rename':
                    _nameTheme(rename: entry.key);
                  case 'delete':
                    _removeTheme(entry.key);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Renomear')),
                PopupMenuItem(value: 'delete', child: Text('Excluir')),
              ],
            ),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: themes.length >= maxSavedThemes ? null : _nameTheme,
              icon: const Icon(Icons.bookmark_add_outlined),
              label: const Text('Salvar como tema', textAlign: TextAlign.center),
            ),
            TextButton(
              onPressed: _restoreDefaultAppearance,
              child: const Text('Restaurar padrão visual', textAlign: TextAlign.center),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDisplaySettings() {
    final theme = appStateSettings['theme'];
    final tone = appStateSettings['lumeCardTone'];
    final amoled = appStateSettings['lumeAmoled'] == true;
    return _AppearanceGroup(
      title: 'Tela e contraste',
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey(('mode', theme)),
          value: theme == 'light' || theme == 'system' ? theme : 'dark',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Modo de aparência'),
          items: const [
            DropdownMenuItem(value: 'dark', child: Text('Escuro')),
            DropdownMenuItem(value: 'light', child: Text('Claro')),
            DropdownMenuItem(value: 'system', child: Text('Seguir o sistema')),
          ],
          onChanged: (value) => _change('theme', value),
        ),
        const SizedBox(height: 8),
        if (playAccess.plan.fullStyle) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('AMOLED · preto absoluto'),
            subtitle: const Text('Fundo #000000 no modo escuro.'),
            value: amoled,
            onChanged: (value) => _change('lumeAmoled', value,
                additionalSettings: {'forceFullDarkBackground': value}),
          ),
          DropdownButtonFormField<String>(
            key: ValueKey(('tone', tone)),
            value: tone == 'pure' || tone == 'tinted' ? tone : 'graphite',
            isExpanded: true,
            decoration:
                const InputDecoration(labelText: 'Superfícies no AMOLED'),
            items: const [
              DropdownMenuItem(value: 'pure', child: Text('Preto puro')),
              DropdownMenuItem(value: 'graphite', child: Text('Grafite')),
              DropdownMenuItem(
                  value: 'tinted', child: Text('Com cor de destaque')),
            ],
            onChanged:
                amoled ? (value) => _change('lumeCardTone', value) : null,
          ),
          const SizedBox(height: 8),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Aumentar contraste'),
          subtitle: const Text('Reforça textos secundários e valores.'),
          value: appStateSettings['increaseTextContrast'] == true,
          onChanged: (value) => _change('increaseTextContrast', value),
        ),
      ],
    );
  }

  Widget _buildColors(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _AppearanceGroup(
      title: 'Cores',
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final role in _ColorRole.values)
              ChoiceChip(
                label: Text(role.label, textAlign: TextAlign.center),
                selected: _role == role,
                onSelected: (selected) {
                  if (selected) {
                    setState(() {
                      _role = role;
                      _showCurrentColor();
                    });
                  }
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final (color, name, _) in brandPalette)
              IconButton(
                tooltip: name,
                isSelected: _chosenColor.value == color.value,
                onPressed: () => _applyColor(color),
                icon: CircleAvatar(
                  radius: 14,
                  backgroundColor: color,
                  child: _chosenColor.value == color.value
                      ? const Icon(Icons.check, color: Colors.black, size: 18)
                      : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _hexController,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(10)],
          onChanged: (_) {
            if (_colorError != null) setState(() => _colorError = null);
          },
          onSubmitted: (_) => _submitColor(),
          decoration: InputDecoration(
            labelText: 'Cor personalizada',
            hintText: '#RRGGBB',
            errorText: _colorError,
            suffixIcon: IconButton(
              tooltip: 'Aplicar cor',
              onPressed: _submitColor,
              icon: const Icon(Icons.check_rounded),
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _selectColor(),
          icon: const Icon(Icons.color_lens_outlined),
          label: const Text('Abrir roda de cores', textAlign: TextAlign.center),
        ),
        if (_namedColors.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Cores salvas'),
          for (final saved in _namedColors.entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                  backgroundColor: HexColor(saved.value), radius: 13),
              title: Text(saved.key),
              subtitle: Text(saved.value),
              onTap: () => _applyColor(HexColor(saved.value)),
              trailing: PopupMenuButton<String>(
                tooltip: 'Opções da cor',
                onSelected: (action) async {
                  if (action == 'rename') {
                    await _selectColor(edit: saved.key);
                  } else {
                    await _change(
                        'lumeNamedColors', _namedColors..remove(saved.key));
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'rename', child: Text('Renomear ou editar')),
                  PopupMenuItem(
                      value: 'remove', child: Text('Remover da paleta')),
                ],
              ),
            ),
        ],
        Text(
          _role != _ColorRole.accent
              ? 'A tonalidade se ajusta ao fundo para melhorar a leitura.'
              : !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                  ? 'O destaque muda a marca e os controles. Ao sair do app, o ícone da tela inicial assume a cor mais próxima da paleta.'
                  : 'A marca e os controles acompanham o destaque. O tom se ajusta ao contraste do fundo.',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
        Align(
          alignment: Alignment.center,
          child: TextButton(
            onPressed: () =>
                _applyColor(_role == _ColorRole.accent ? _role.fallback : null),
            child: const Text('Restaurar cor padrão', textAlign: TextAlign.center),
          ),
        ),
      ],
    );
  }

  Widget _choice(String key, String label, Map<String, String> options) {
    final stored = appStateSettings[key];
    final value =
        options.containsKey(stored) ? stored as String : options.keys.first;
    return DropdownButtonFormField<String>(
      // Presets and restores can change the value outside the field.
      key: ValueKey((key, value)),
      value:
          options.containsKey(stored) ? stored as String : options.keys.first,
      decoration: InputDecoration(labelText: label),
      isExpanded: true,
      items: [
        for (final option in options.entries)
          DropdownMenuItem(
            value: option.key,
            child: Text(option.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) {
        if (value != null) _change(key, value);
      },
    );
  }

  Widget _buildIconSettings() {
    final scheme = Theme.of(context).colorScheme;
    return _AppearanceGroup(
      title: 'Ícones e contornos',
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            CentaventoIconBadge(
              color: scheme.primary,
              child: CentaventoGlyph(
                name: 'overview',
                fallback: Icons.dashboard_outlined,
                color: scheme.primary,
                size: 23,
              ),
            ),
            for (final icon in ['cutlery.png', 'tram.png', 'gift.png'])
              CentaventoIconBadge(
                color: scheme.primary,
                child: CacheCategoryIcon(
                    iconName: icon, size: 23, tint: scheme.primary),
              ),
          ],
        ),
        const SizedBox(height: 14),
        _choice('lumeIconShape', 'Formato dos selos', const {
          'rounded': 'Arredondado',
          'circle': 'Circular',
          'square': 'Quadrado',
        }),
        const SizedBox(height: 12),
        _choice('lumeIconBorder', 'Borda dos ícones', const {
          'fine': 'Discreta',
          'accent': 'Na cor do ícone',
          'none': 'Sem borda',
        }),
        const SizedBox(height: 12),
        _choice('lumeIconFill', 'Fundo dos selos', const {
          'tinted': 'Tonalizado',
          'neutral': 'Neutro',
          'bare': 'Sem fundo',
        }),
      ],
    );
  }

  Widget _buildLayoutSettings(BuildContext context) {
    const fonts = {
      'Inter': 'Inter',
      'DMSans': 'DM Sans',
      'RobotoCondensed': 'Roboto Condensed',
      'Inconsolata': 'Inconsolata',
    };
    final font = appStateSettings['font'];
    final radius = ((appStateSettings['lumeRadius'] as num?) ?? 16)
        .clamp(0, 30)
        .toDouble();
    final textScale = ((appStateSettings['lumeTextScale'] as num?) ?? 1)
        .clamp(.9, 1.3)
        .toDouble();
    return _AppearanceGroup(
      title: 'Texto e layout',
      children: [
        if (!playAccess.plan.fullStyle)
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.auto_awesome_outlined),
              title: const Text('Estilos do Plus'),
              subtitle:
                  const Text('Fontes, títulos, cantos, contornos e densidade.'),
              trailing: const Icon(Icons.lock_outline),
              onTap: () => showStylePlans(context))
        else ...[
          DropdownButtonFormField<String>(
            key: ValueKey(('font', font)),
            value: fonts.containsKey(font) ? font : 'Inter',
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Fonte do aplicativo'),
            items: [
              for (final font in fonts.entries)
                DropdownMenuItem(value: font.key, child: Text(font.value)),
            ],
            onChanged: (value) => _change('font', value),
          ),
          const SizedBox(height: 12),
          _choice(
            'lumeHeadingStyle',
            'Estilo dos títulos',
            const {
              'editorial': 'Editorial com serifa',
              'uniform': 'Fonte do aplicativo'
            },
          ),
          const SizedBox(height: 16),
        ],
        Text('Tamanho do texto · ${(textScale * 100).round()}%'),
        Slider(
          min: .9,
          max: 1.3,
          divisions: 8,
          label: '${(textScale * 100).round()}%',
          value: textScale,
          onChanged: (value) => _change('lumeTextScale', value),
        ),
        if (playAccess.plan.fullStyle) ...[
          Text('Arredondamento · ${radius.round()} px'),
          Slider(
            min: 0,
            max: 30,
            divisions: 15,
            label: '${radius.round()} px',
            value: radius,
            onChanged: (value) => _change('lumeRadius', value),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Contorno dos painéis'),
            value: appStateSettings['lumeSurfaceLines'] != false,
            onChanged: (value) => _change('lumeSurfaceLines', value),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Densidade compacta'),
            value: appStateSettings['lumeCompact'] == true,
            onChanged: (value) => _change('lumeCompact', value),
          ),
        ],
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.motion_photos_on_outlined),
          title: const Text('Movimento e efeitos'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => pushRoute(context, const CentaventoMotionSettingsPage()),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => EditHomePage()),
          ),
          child: const Text('Organizar painel inicial', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

class _AppearanceGroup extends StatelessWidget {
  const _AppearanceGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _AppearancePreview extends StatelessWidget {
  const _AppearancePreview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final compact = appStateSettings['lumeCompact'] == true;
    final samples = [
      ('Receita', r'+ R$ 280,00', Icons.call_received_rounded, 'incomeAmount'),
      ('Despesa', r'– R$ 34,90', Icons.call_made_rounded, 'expenseAmount'),
    ];
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          side: appStateSettings['lumeSurfaceLines'] == false
              ? BorderSide.none
              : BorderSide(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(
            (appStateSettings['lumeRadius'] as num?)?.toDouble() ?? 16,
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 16 : 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (getWidthNavigationSidebar(context) == 0)
                  const CentaventoLogo(size: 30)
                else
                  Icon(Icons.visibility_outlined,
                      size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Prévia com valores fictícios',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Saldo', style: TextStyle(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 2),
            Text(
              r'R$ 2.480,00',
              style: financialAmountStyle(context,
                  fontSize: 28, color: scheme.primary),
            ),
            Divider(height: compact ? 20 : 28),
            for (final (title, value, icon, color) in samples)
              Padding(
                padding: EdgeInsets.symmetric(vertical: compact ? 3 : 6),
                child: Row(
                  children: [
                    Icon(icon, color: getColor(context, color), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(title),
                          Text(
                            value,
                            style: TextStyle(
                              color: getColor(context, color),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
