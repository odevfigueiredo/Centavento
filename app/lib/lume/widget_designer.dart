import 'package:flutter/material.dart';
import 'widget_style.dart';
import 'widget_data.dart';

class WidgetDesigner extends StatelessWidget {
  const WidgetDesigner(
      {super.key,
      required this.kind,
      required this.style,
      required this.onChanged});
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
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700)));
    Widget choice(String label, bool selected, void Function() update,
            {String? font}) =>
        ChoiceChip(
            selected: selected,
            label: Text(label, style: TextStyle(fontFamily: font)),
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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      title(t('Paleta', 'Palette') +
          '  ·  ' +
          t(style.palette.pt, style.palette.en)),
      Wrap(spacing: 6, runSpacing: 4, children: [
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
                      style.palette == p ? Icons.check_rounded : Icons.circle,
                      size: style.palette == p ? 24 : 12,
                      color: p.accent)),
              style.palette == p,
              () => style.palette = p)
      ]),
      title(t('Proporção', 'Aspect ratio')),
      Wrap(spacing: 7, children: [
        for (final shape in PanelShape.values)
          choice(t(shape.pt, shape.en), style.shape == shape,
              () => style.shape = shape)
      ]),
      Text(
          t('A proporção ajusta o conteúdo. Para mudar o tamanho na grade, adicione outra opção na galeria ou redimensione na tela inicial, se disponível.',
              'The aspect ratio adjusts the content. Choose a different size in the gallery or resize on the home screen when available.'),
          style: theme.textTheme.bodySmall),
      ...[
        title(quick
            ? t('Ícone do atalho 1×1', '1×1 shortcut icon')
            : t('Ícone', 'Icon')),
        Wrap(spacing: 6, runSpacing: 5, children: [
          for (final icon in PanelSymbol.values)
            circle(
                t(icon.pt, icon.en),
                DecoratedBox(
                    decoration: BoxDecoration(
                        color: Color(style.palette.start),
                        borderRadius: BorderRadius.circular(13)),
                    child: Icon(icon.icon, color: style.palette.accent)),
                icon == style.symbol,
                () => style.symbol = icon)
        ]),
      ],
      title(t('Fonte', 'Typeface')),
      Wrap(spacing: 7, children: [
        for (final f in PanelFont.values)
          choice(t(f.pt, f.en), style.font == f, () => style.font = f,
              font: f.family)
      ]),
      title(t('Tamanho', 'Size') + '  ·  ${style.size}%'),
      Slider(
          value: style.size.toDouble(),
          min: 80,
          max: 130,
          divisions: 10,
          label: '${style.size}%',
          onChanged: (v) {
            style.size = v.round();
            onChanged();
          }),
      if (!quick)
        SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(t('Centralizar conteúdo', 'Center content')),
            value: style.centered,
            onChanged: (v) {
              style.centered = v;
              onChanged();
            }),
      SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(t('Mostrar detalhes', 'Show details')),
          value: style.detail,
          onChanged: (v) {
            style.detail = v;
            onChanged();
          }),
      SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(t('Ondas e brilhos', 'Waves and sparkles')),
          value: style.art,
          onChanged: (v) {
            style.art = v;
            onChanged();
          }),
    ]);
  }
}
