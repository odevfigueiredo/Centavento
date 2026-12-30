import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart' show ColorPicker;
import 'widget_style.dart';
import 'widget_data.dart';

class WidgetDesigner extends StatelessWidget {
  const WidgetDesigner(
      {super.key,
      required this.kind,
      required this.style,
      this.appColors,
      required this.onChanged});
  final Map<String, Object>? appColors;
  final PanelKind kind;
  final WidgetStyle style;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final en = Localizations.localeOf(context).languageCode == 'en';
    String t(String pt, String english) => en ? english : pt;
    final theme = Theme.of(context);
    final quick = kind == PanelKind.Quick;
    Widget title(String label) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(label,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700)));
    Widget choice(String label, bool selected, void Function() update,
            {String? font}) =>
        ChoiceChip(
            selected: selected,
            label: Text(label,
                style: TextStyle(fontFamily: font),
                textAlign: TextAlign.center),
            onSelected: (_) {
              update();
              onChanged();
            });
    Widget circle(
            String name, Widget child, bool selected, VoidCallback change) =>
        Semantics(
            label: name,
            button: true,
            selected: selected,
            child: Tooltip(
                message: name,
                excludeFromSemantics: true,
                child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      change();
                      onChanged();
                    },
                    child: Container(
                        width: 50,
                        height: 50,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                                width: 2,
                                color: selected
                                    ? theme.colorScheme.primary
                                    : Colors.transparent)),
                        child: child))));
    final colors = style.colors(appColors);
    final clear = style.surface == PanelBackground.none;
    void change(VoidCallback update) {
      update();
      onChanged();
    }

    Widget toggle(String name, bool value, ValueChanged<bool> update) =>
        SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(name),
            value: value,
            onChanged: (v) => change(() => update(v)));
    Widget group(String name, IconData icon, List<Widget> items) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Material(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
                key: PageStorageKey(name),
                shape: const Border(),
                collapsedShape: const Border(),
                leading: Icon(icon, color: theme.colorScheme.primary),
                title: Text(name,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                children: [
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: items)
                ])));
    Widget chips(List<Widget> children) => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 3,
        children: children);
    Widget scale(String name, int value, ValueChanged<int> update) =>
        Column(children: [
          title('$name  ·  $value%'),
          Slider(
              value: value.toDouble(),
              min: 80,
              max: 130,
              divisions: 10,
              label: '$value%',
              onChanged: (v) => change(() => update(v.round())))
        ]);
    Widget position(
        String name, PanelPosition? value, ValueChanged<PanelPosition?> update,
        {bool vertical = false, bool individual = false}) {
      final options = <PanelPosition?, (String, IconData)>{
        if (individual)
          null: (t('Padrão', 'Default'), Icons.restart_alt_rounded),
        PanelPosition.start: vertical
            ? (t('Topo', 'Top'), Icons.vertical_align_top_rounded)
            : (t('Esquerda', 'Left'), Icons.format_align_left_rounded),
        PanelPosition.center: vertical
            ? (t('Meio', 'Middle'), Icons.vertical_align_center_rounded)
            : (t('Centro', 'Center'), Icons.format_align_center_rounded),
        PanelPosition.end: vertical
            ? (t('Base', 'Bottom'), Icons.vertical_align_bottom_rounded)
            : (t('Direita', 'Right'), Icons.format_align_right_rounded),
      };
      return Column(children: [
        title('$name  ·  ${options[value]!.$1}'),
        Material(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(30),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
              for (final entry in options.entries)
                IconButton(
                  tooltip: '$name · ${entry.value.$1}',
                  isSelected: value == entry.key,
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(48),
                    backgroundColor: value == entry.key
                        ? theme.colorScheme.primary
                        : Colors.transparent,
                    foregroundColor: value == entry.key
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  icon: Icon(entry.value.$2),
                  onPressed: () => change(() => update(entry.key)),
                ),
            ]),
          ),
        ),
      ]);
    }

    Widget colorField(
            String name, Color current, int? custom, ValueChanged<int?> set) =>
        ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: current,
                    border:
                        Border.all(color: theme.colorScheme.outlineVariant))),
            title: Text(name),
            subtitle: Text('#' +
                current.value.toRadixString(16).substring(2).toUpperCase()),
            trailing: custom == null
                ? const Icon(Icons.colorize_rounded)
                : IconButton(
                    tooltip: t('Usar cor da paleta', 'Use palette color'),
                    icon: const Icon(Icons.undo_rounded),
                    onPressed: () => change(() => set(null))),
            onTap: () async {
              var selected = current;
              final result = await showDialog<int>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                          actionsAlignment: MainAxisAlignment.center,
                          actionsOverflowAlignment: OverflowBarAlignment.center,
                          insetPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 18),
                          title: Text(name, textAlign: TextAlign.center),
                          content: SingleChildScrollView(
                              child: ColorPicker(
                                  pickerColor: current,
                                  enableAlpha: false,
                                  portraitOnly: true,
                                  displayThumbColor: true,
                                  colorPickerWidth:
                                      (MediaQuery.sizeOf(ctx).width - 88)
                                          .clamp(160.0, 280.0),
                                  pickerAreaHeightPercent: .7,
                                  pickerAreaBorderRadius:
                                      BorderRadius.circular(15),
                                  labelTypes: const [],
                                  hexInputBar: true,
                                  onColorChanged: (color) => selected = color)),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: Text(t('Cancelar', 'Cancel'),
                                    textAlign: TextAlign.center)),
                            FilledButton(
                                onPressed: () =>
                                    Navigator.pop(ctx, selected.value),
                                child: Text(t('Aplicar', 'Apply'),
                                    textAlign: TextAlign.center))
                          ]));
              if (result != null && context.mounted) change(() => set(result));
            });
    void usePalette(PanelPalette? p) {
      if (p != null) style.palette = p;
      style.follow = p == null;
      style.backgroundColor = style.iconColor = style.textColor = null;
    }

    bool lowContrast(Color a, Color b) {
      final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
      return (x > y ? x / y : y / x) < 4.5;
    }

    void keepVisible() {
      if (quick && !style.showIcon) style.detail = true;
      if (!style.showIcon && !style.showTitle && !style.showValue)
        style.showTitle = true;
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      title(t('Paleta', 'Palette') +
          '  ·  ' +
          (style.follow
              ? t('Do app', 'From app')
              : t(style.palette.pt, style.palette.en))),
      chips([
        for (final p in PanelPalette.values)
          circle(
              t(p.pt, p.en),
              DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                          colors: [Color(p.start), Color(p.end)]),
                      borderRadius: BorderRadius.circular(13)),
                  child: Icon(
                      !style.follow && style.palette == p
                          ? Icons.check_rounded
                          : Icons.circle,
                      size: !style.follow && style.palette == p ? 24 : 12,
                      color: p.accent)),
              !style.follow && style.palette == p,
              () => usePalette(p))
      ]),
      toggle(t('Seguir a cor de destaque do app', 'Follow the app accent'),
          style.follow, (v) => usePalette(v ? null : style.palette)),
      group(
          t('Fundo e borda', 'Background and border'), Icons.layers_outlined, [
        chips([
          for (final option in PanelBackground.values)
            SizedBox(
                width: 106,
                child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => change(() {
                          style.background = option;
                          style.art = true;
                        }),
                    child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Column(children: [
                          Container(
                              height: 52,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                      width: 2,
                                      color: style.surface == option
                                          ? theme.colorScheme.primary
                                          : Colors.transparent),
                                  gradient: option == PanelBackground.none
                                      ? null
                                      : LinearGradient(colors: [
                                          colors.base,
                                          option == PanelBackground.solid
                                              ? colors.base
                                              : colors.tint
                                        ])),
                              child: CustomPaint(
                                  painter: PanelPattern(colors.accent, option),
                                  child: Center(
                                      child: option == PanelBackground.none
                                          ? const Icon(Icons.block_rounded)
                                          : style.surface == option
                                              ? Icon(Icons.check_rounded,
                                                  color: colors.ink)
                                              : null))),
                          const SizedBox(height: 4),
                          Text(t(option.pt, option.en),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelMedium)
                        ]))))
        ]),
        toggle(t('Mostrar borda', 'Show border'), style.border,
            (v) => style.border = v),
        if (clear)
          Text(
              t('O fundo da prévia simula o papel de parede. O widget ficará transparente.',
                  'The preview simulates wallpaper. The widget will be transparent.'),
              style: theme.textTheme.bodySmall),
      ]),
      group(t('Cores', 'Colors'), Icons.palette_outlined, [
        if (!clear)
          colorField(t('Fundo', 'Background'), colors.base,
              style.backgroundColor, (v) => style.backgroundColor = v),
        colorField(t('Texto e valores', 'Text and amounts'), colors.ink,
            style.textColor, (v) => style.textColor = v),
        colorField(t('Destaque e ícones', 'Accent and icons'), colors.accent,
            style.iconColor, (v) => style.iconColor = v),
        if (!clear &&
            [
              colors.base,
              if (style.surface != PanelBackground.solid) colors.tint
            ].any((b) =>
                lowContrast(b, colors.ink) || lowContrast(b, colors.accent)))
          Text(
              t('Pouco contraste. Escolha cores mais distantes para facilitar a leitura.',
                  'Low contrast. Pick colors with more contrast for readability.'),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.error))
      ]),
      group(t('Textos e fonte', 'Text and font'), Icons.text_fields_rounded, [
        chips([
          for (final f in PanelFont.values)
            choice(t(f.pt, f.en), style.font == f, () => style.font = f,
                font: f.family)
        ]),
        if (!quick) ...[
          toggle(t('Mostrar título', 'Show title'), style.showTitle, (v) {
            style.showTitle = v;
            if (!v && !style.showIcon) style.showValue = true;
          }),
          if (style.showTitle)
            scale(t('Título', 'Title'), style.titleSize,
                (v) => style.titleSize = v),
          toggle(t('Mostrar valor', 'Show amount'), style.showValue, (v) {
            style.showValue = v;
            keepVisible();
          }),
        ],
        if (quick || style.showValue)
          scale(quick ? t('Atalhos', 'Shortcuts') : t('Valor', 'Amount'),
              style.size, (v) => style.size = v),
        if (!quick || style.showIcon)
          toggle(
              quick
                  ? t('Mostrar nomes', 'Show labels')
                  : t('Mostrar detalhes', 'Show details'),
              style.detail,
              (v) => style.detail = v),
        if (!quick && style.detail)
          scale(t('Detalhes', 'Details'), style.detailSize,
              (v) => style.detailSize = v),
        if (kind == PanelKind.Goal || kind == PanelKind.Budget)
          toggle(t('Mostrar progresso', 'Show progress'), style.showProgress,
              (v) => style.showProgress = v),
      ]),
      if (!quick)
        group(
            t('Posição dos textos', 'Text position'), Icons.open_with_rounded, [
          position(t('Bloco de texto', 'Text block'), style.horizontal, (v) {
            style.horizontal = v!;
            style.titleAlign = style.valueAlign = style.noteAlign = null;
          }),
          position(t('Altura', 'Vertical placement'), style.vertical,
              (v) => style.vertical = v!,
              vertical: true),
          if (style.showTitle || style.showIcon)
            position(t('Título', 'Title'), style.titleAlign,
                (v) => style.titleAlign = v,
                individual: true),
          if (style.showValue)
            position(t('Valor', 'Amount'), style.valueAlign,
                (v) => style.valueAlign = v,
                individual: true),
          if (style.detail)
            position(t('Detalhes', 'Details'), style.noteAlign,
                (v) => style.noteAlign = v,
                individual: true),
          if (style.showValue && (style.showTitle || style.showIcon))
            toggle(t('Valor acima do título', 'Amount first'), style.valueFirst,
                (v) => style.valueFirst = v)
        ]),
      group(t('Ícones', 'Icons'), Icons.category_outlined, [
        toggle(t('Mostrar ícones', 'Show icons'), style.showIcon, (v) {
          style.showIcon = v;
          keepVisible();
        }),
        if (style.showIcon) ...[
          if (quick) title(t('Ícone do atalho 1×1', '1×1 shortcut icon')),
          chips([
            for (final icon in PanelSymbol.values)
              if (icon.icon != panelIcon(kind))
                circle(
                    t(icon.pt, icon.en),
                    DecoratedBox(
                        decoration: BoxDecoration(
                            color: colors.base,
                            borderRadius: BorderRadius.circular(13)),
                        child: Icon(
                            icon == PanelSymbol.auto
                                ? panelIcon(kind)
                                : icon.icon,
                            color: colors.accent)),
                    icon == style.symbol ||
                        (icon == PanelSymbol.auto &&
                            style.icon(kind) == panelIcon(kind)),
                    () => style.symbol = icon)
          ])
        ]
      ]),
      group(t('Proporção', 'Aspect ratio'), Icons.aspect_ratio_rounded, [
        chips([
          for (final shape in PanelShape.values)
            choice(t(shape.pt, shape.en), style.shape == shape,
                () => style.shape = shape)
        ]),
        Text(
            t('A proporção ajusta o conteúdo dentro do espaço reservado pelo Android.',
                'The aspect ratio adjusts content within the space reserved by Android.'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall)
      ]),
    ]);
  }
}
