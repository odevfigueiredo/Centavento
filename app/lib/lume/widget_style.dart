import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'widget_data.dart';

// Styles are saved by name, never by enum position. The Android renderer
// receives the actual colors, so a preview and its widget share the palette.
enum PanelPalette {
  jade('Jade', 'Jade', 0xff092522, 0xff125648, 0xff89f6c3, 0xfff2fff8),
  night('Noite', 'Night', 0xff121426, 0xff373464, 0xffcbc2ff, 0xfffaf8ff),
  lagoon('Oceano', 'Ocean', 0xff08263d, 0xff115077, 0xff81deff, 0xfff4fcff),
  sunset('Cobre', 'Copper', 0xff371b22, 0xff71362c, 0xffffcf8a, 0xfffff9f2),
  mist('Névoa', 'Mist', 0xfff9fcf6, 0xffcef3e6, 0xff05654a, 0xff0a352d),
  sand('Areia', 'Sand', 0xfffff9ef, 0xffffe3c9, 0xff863b19, 0xff391c10);

  const PanelPalette(
      this.pt, this.en, this.start, this.end, this.highlight, this.text);
  final String pt, en;
  final int start, end, highlight, text;
  Color get accent => Color(highlight);
  Color get ink => Color(text);
}

enum PanelShape {
  auto('Automático', 'Auto', 2.15),
  wide('Panorâmico', 'Wide', 2.8),
  square('Quadrado', 'Square', 1.0),
  portrait('Vertical', 'Portrait', .8);

  const PanelShape(this.pt, this.en, this.aspect);
  final String pt, en;
  final double aspect;
}

enum PanelFont {
  sans('Moderna', 'Modern', 'sans-serif'),
  serif('Clássica', 'Classic', 'serif'),
  mono('Mono', 'Mono', 'monospace'),
  narrow('Condensada', 'Condensed', 'sans-serif-condensed');

  const PanelFont(this.pt, this.en, this.family);
  final String pt, en, family;
}

enum PanelSymbol {
  auto('Ícone original', 'Default icon', Icons.auto_awesome_rounded),
  wallet('Carteira', 'Wallet', Icons.account_balance_wallet_outlined),
  goal('Meta', 'Goal', Icons.flag_outlined),
  budget('Orçamento', 'Budget', Icons.pie_chart_outline_rounded),
  calendar('Agenda', 'Calendar', Icons.calendar_month_outlined),
  flow('Fluxo', 'Flow', Icons.stacked_line_chart_rounded),
  diamond('Diamante', 'Diamond', Icons.diamond_outlined),
  star('Estrela', 'Star', Icons.star_outline_rounded),
  heart('Coração', 'Heart', Icons.favorite_border_rounded),
  home('Casa', 'Home', Icons.home_outlined),
  leaf('Folha', 'Leaf', Icons.eco_outlined),
  plane('Viagem', 'Travel', Icons.flight_takeoff_rounded);

  const PanelSymbol(this.pt, this.en, this.icon);
  final String pt, en;
  final IconData icon;
}

IconData panelIcon(PanelKind k) => switch (k) {
      PanelKind.Balance => PanelSymbol.wallet.icon,
      PanelKind.Upcoming => Icons.event_available_outlined,
      PanelKind.Goal => PanelSymbol.goal.icon,
      PanelKind.Budget => PanelSymbol.budget.icon,
      PanelKind.Due => Icons.event_note_outlined,
      PanelKind.Next => PanelSymbol.calendar.icon,
      PanelKind.WeekChart || PanelKind.MonthChart => Icons.bar_chart_rounded,
      PanelKind.Flow => PanelSymbol.flow.icon,
      PanelKind.Quick => Icons.add_rounded,
      PanelKind.Review => Icons.inbox_outlined,
      PanelKind.Late => Icons.schedule_rounded,
      PanelKind.Today => Icons.receipt_long_outlined,
    };

enum PanelBackground {
  waves('Ondas', 'Waves'),
  hills('Horizonte', 'Horizon'),
  dots('Pontos', 'Dots'),
  gradient('Degradê', 'Gradient'),
  solid('Liso', 'Solid'),
  none('Sem fundo', 'No background');

  const PanelBackground(this.pt, this.en);
  final String pt, en;
}

enum PanelPosition { start, center, end }

typedef PanelColors = ({Color base, Color tint, Color ink, Color accent});

class WidgetStyle {
  WidgetStyle();
  PanelPalette palette = PanelPalette.jade;
  PanelShape shape = PanelShape.auto;
  PanelFont font = PanelFont.sans;
  PanelSymbol symbol = PanelSymbol.auto;
  int size = 100;
  bool detail = true, art = true, border = true, follow = false;
  bool showIcon = true, showTitle = true, showValue = true, showProgress = true;
  bool valueFirst = false;
  int titleSize = 100, detailSize = 100;
  int? backgroundColor, textColor, iconColor;
  PanelBackground background = PanelBackground.waves;
  PanelPosition horizontal = PanelPosition.start,
      vertical = PanelPosition.center;
  PanelPosition? titleAlign, valueAlign, noteAlign;
  bool get centered => horizontal == PanelPosition.center;
  set centered(bool v) =>
      horizontal = v ? PanelPosition.center : PanelPosition.start;
  PanelBackground get surface => !art && background == PanelBackground.waves
      ? PanelBackground.gradient
      : background;
  PanelColors colors([Map<String, Object>? theme]) {
    int resolve(String key, int fallback) =>
        follow && theme?[key] is int ? theme![key] as int : fallback;
    final base = Color(backgroundColor ?? resolve('base', palette.start));
    final accent = Color(iconColor ?? resolve('accent', palette.highlight));
    return (
      base: base,
      tint: backgroundColor == null
          ? Color(resolve('tint', palette.end))
          : Color.alphaBlend(accent.withOpacity(.14), base),
      ink: Color(textColor ?? resolve('ink', palette.text)),
      accent: accent
    );
  }

  WidgetStyle.from(Object? saved) {
    if (saved is! Map) return;
    T option<T extends Enum>(String key, List<T> options) =>
        options.where((e) => e.name == saved[key]).firstOrNull ?? options.first;
    palette = option('palette', PanelPalette.values);
    shape = option('shape', PanelShape.values);
    font = option('font', PanelFont.values);
    symbol = option('symbol', PanelSymbol.values);
    final scale = saved['size'];
    if (scale is int) size = scale.clamp(80, 130);
    detail = saved['detail'] != false;
    art = saved['art'] != false;
    background = option('background', PanelBackground.values);
    border = saved['border'] != false;
    follow = saved['follow'] == true;
    showIcon = saved['showIcon'] != false;
    showTitle = saved['showTitle'] != false;
    showValue = saved['showValue'] != false;
    if (!showTitle && !showIcon && !showValue) showValue = true;
    showProgress = saved['showProgress'] != false;
    valueFirst = saved['valueFirst'] == true;
    int percent(String k) =>
        saved[k] is int ? (saved[k] as int).clamp(80, 130) : 100;
    titleSize = percent('titleSize');
    detailSize = percent('detailSize');
    int? color(String k) =>
        saved[k] is int ? (saved[k] as int) | 0xff000000 : null;
    backgroundColor = color('backgroundColor');
    textColor = color('textColor');
    iconColor = color('iconColor');
    PanelPosition? position(String k) =>
        PanelPosition.values.where((p) => p.name == saved[k]).firstOrNull;
    horizontal = position('horizontal') ??
        (saved['centered'] == true
            ? PanelPosition.center
            : PanelPosition.start);
    vertical = position('vertical') ?? PanelPosition.center;
    titleAlign = position('titleAlign');
    valueAlign = position('valueAlign');
    noteAlign = position('noteAlign');
  }
  IconData icon(PanelKind k) =>
      symbol == PanelSymbol.auto ? panelIcon(k) : symbol.icon;
  Map<String, Object> toMap() => {
        'palette': palette.name,
        'shape': shape.name,
        'font': font.name,
        'symbol': symbol.name,
        'size': size,
        'detail': detail,
        'art': art,
        'centered': centered,
        'horizontal': horizontal.name,
        'vertical': vertical.name,
        if (titleAlign != null) 'titleAlign': titleAlign!.name,
        if (valueAlign != null) 'valueAlign': valueAlign!.name,
        if (noteAlign != null) 'noteAlign': noteAlign!.name,
        'titleSize': titleSize,
        'detailSize': detailSize,
        'showTitle': showTitle,
        'showValue': showValue,
        'showIcon': showIcon,
        'showProgress': showProgress,
        'valueFirst': valueFirst,
        'border': border,
        'follow': follow,
        'background': surface.name,
        if (backgroundColor != null) 'backgroundColor': backgroundColor!,
        if (textColor != null) 'textColor': textColor!,
        if (iconColor != null) 'iconColor': iconColor!,
        'base': palette.start,
        'tint': palette.end,
        'accent': palette.highlight,
        'ink': palette.text
      };
}

PanelPalette defaultPanelPalette(PanelKind kind) => switch (kind) {
      PanelKind.Balance || PanelKind.Quick => PanelPalette.jade,
      PanelKind.Goal || PanelKind.Review => PanelPalette.night,
      PanelKind.Upcoming || PanelKind.Today => PanelPalette.sand,
      PanelKind.Due || PanelKind.Late => PanelPalette.sunset,
      PanelKind.Flow || PanelKind.Budget => PanelPalette.lagoon,
      PanelKind.Next => PanelPalette.mist,
      PanelKind.WeekChart => PanelPalette.night,
      PanelKind.MonthChart => PanelPalette.jade,
    };

class PanelSample extends StatelessWidget {
  const PanelSample(
      {super.key,
      required this.kind,
      required this.style,
      this.name,
      this.appColors,
      this.quickAction = 'expense',
      this.grid});
  final PanelKind kind;
  final WidgetStyle style;
  final String? name, grid;
  final String quickAction;
  final Map<String, Object>? appColors;

  @override
  Widget build(BuildContext context) {
    final p = style.colors(appColors);
    final clear = style.surface == PanelBackground.none;
    final en = Localizations.localeOf(context).languageCode == 'en';
    String t(String pt, String eng) => en ? eng : pt;
    final currency = en ? r'$' : r'R$ ';
    final (amount, note, progress) = switch (kind) {
      PanelKind.Goal => (
          currency + t('3.840,00', '3,840.00'),
          t('64% da meta', '64% reached'),
          .64
        ),
      PanelKind.Budget => (
          currency + t('350,00', '350.00'),
          t('Disponível · 65% usado', 'Available · 65% used'),
          .65
        ),
      PanelKind.Quick => (
          t('Despesa  ·  Receita', 'Expense  ·  Income'),
          ' ',
          0.0
        ),
      PanelKind.Review => (
          t('3 sugestões', '3 suggestions'),
          'Smart Sync',
          0.0
        ),
      PanelKind.WeekChart || PanelKind.MonthChart => (
          currency +
              (kind == PanelKind.WeekChart
                  ? t('382,50', '382.50')
                  : t('9.240,00', '9,240.00')),
          t('Toque no gráfico para ver a renda', 'Tap chart for income'),
          0.0
        ),
      PanelKind.Flow => (
          '+$currency' + t('1.650,00', '1,650.00'),
          t('Fluxo do mês', 'Monthly flow'),
          0.0
        ),
      PanelKind.Today => (
          currency + t('72,50', '72.50'),
          t('Hoje', 'Today'),
          0.0
        ),
      PanelKind.Balance => (
          currency + t('2.480,00', '2,480.00'),
          t('Ver extrato', 'Statement') + '   ·   09:41',
          0.0
        ),
      PanelKind.Due => (
          currency + t('219,00', '219.00'),
          t('2 pendentes · a pagar', '2 pending · due'),
          0.0
        ),
      PanelKind.Next => (
          currency + t('840,00', '840.00'),
          t('2 pendentes · líquido', '2 pending · net'),
          0.0
        ),
      PanelKind.Late => (
          '-' + currency + t('89,90', '89.90'),
          t('1 pendente', '1 pending'),
          0.0
        ),
      PanelKind.Upcoming => (
          '-' + currency + t('486,90', '486.90'),
          t('3 pendentes', '3 pending'),
          0.0
        )
    };
    final title = name ??
        switch (kind) {
          PanelKind.Goal => grid == '2x2'
              ? t('Viagem', 'Trip')
              : t('Viagem de férias', 'Vacation'),
          PanelKind.Budget => t('Alimentação', 'Groceries'),
          PanelKind.Flow => t('Fluxo · março', 'Flow · March'),
          PanelKind.Next => grid == '2x2'
              ? t('Abril', 'April')
              : t('Por vir · abril', 'Upcoming · April'),
          _ => en ? kind.en : kind.pt
        };
    final rows = switch (kind) {
      PanelKind.Goal => [
          (t('Objetivo', 'Target'), currency + t('6.000,00', '6,000.00'))
        ],
      PanelKind.Budget => [
          (t('Usado', 'Used'), currency + t('650,00', '650.00')),
          (t('Limite', 'Limit'), currency + t('1.000,00', '1,000.00'))
        ],
      PanelKind.Flow => [
          (t('Entradas', 'Income'), currency + t('4.100,00', '4,100.00')),
          (t('Saídas', 'Expenses'), currency + t('2.450,00', '2,450.00'))
        ],
      PanelKind.Upcoming => [
          (
            t('12 mar · Energia', 'Mar 12 · Power'),
            '-' + currency + t('148,00', '148.00')
          ),
          (
            t('14 mar · Internet', 'Mar 14 · Internet'),
            '-' + currency + t('99,90', '99.90')
          )
        ],
      PanelKind.Due => [
          (
            t('Hoje · Internet', 'Today · Internet'),
            '-' + currency + t('99,90', '99.90')
          )
        ],
      PanelKind.Late => [
          (
            t('03 mar · Academia', 'Mar 3 · Gym'),
            '-' + currency + t('89,90', '89.90')
          )
        ],
      PanelKind.Next => [
          (
            t('04 abr · Projeto', 'Apr 4 · Project'),
            currency + t('950,00', '950.00')
          )
        ],
      _ => <(String, String)>[]
    };
    Alignment align(PanelPosition? value) =>
        Alignment(((value ?? style.horizontal).index - 1).toDouble(), 0);
    return Align(
        heightFactor: 1,
        child: LayoutBuilder(builder: (context, limits) {
          final cells = grid?.split('x');
          final cols = int.tryParse(cells?.first ?? '') ?? 4;
          final lines = int.tryParse(cells?.last ?? '') ?? 2;
          final width = limits.maxWidth.clamp(0.0, 400.0);
          final hostWidth = grid == null ? width : width * cols / 4;
          final hostHeight =
              grid == null ? width / style.shape.aspect : width * lines / 4;
          final ratio = grid != null && style.shape == PanelShape.auto
              ? cols / lines
              : style.shape.aspect;
          final w = math.min(hostWidth,
              ratio * (grid == null ? 255 : hostHeight.clamp(88.0, 255.0)));
          final h =
              math.min(255.0, math.max(68.0, math.min(hostHeight, w / ratio)));
          final short = h < 126 ||
              w < 210 ||
              MediaQuery.textScalerOf(context).scale(1) > 1.4;
          final tiny = lines == 1 && grid != null;
          final expanded =
              grid != null && lines >= 3 && style.detail && h > 196;
          final quick = kind == PanelKind.Quick;
          final single = quick && cols == 1;
          final ink = p.ink;
          final shadows = clear
              ? const [
                  Shadow(color: Colors.black87, blurRadius: 4),
                  Shadow(color: Colors.white38, blurRadius: 1)
                ]
              : null;
          Widget label(String text, double size, Color color,
                  {bool bold = false}) =>
              FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(text,
                      maxLines: 1,
                      style: TextStyle(
                          fontFamily: style.font.family,
                          color: color,
                          shadows: shadows,
                          height: 1.16,
                          fontSize: size,
                          fontWeight:
                              bold ? FontWeight.w700 : FontWeight.w500)));
          final heading = Align(
              heightFactor: 1,
              alignment: align(style.titleAlign),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (style.showIcon)
                  Container(
                      width: tiny ? 20 : 30,
                      height: tiny ? 20 : 30,
                      decoration: BoxDecoration(
                          color: clear ? null : p.accent.withOpacity(.16),
                          borderRadius: BorderRadius.circular(10)),
                      child: Icon(style.icon(kind),
                          size: tiny ? 16 : 21,
                          color: p.accent,
                          shadows: shadows)),
                if (style.showTitle && style.showIcon) const SizedBox(width: 8),
                if (style.showTitle)
                  Flexible(
                      child: label(title, 14 * style.titleSize / 100, ink,
                          bold: true))
              ]));
          final value = Align(
              heightFactor: 1,
              alignment: align(style.valueAlign),
              child: label(
                  amount,
                  (tiny
                          ? 18
                          : short
                              ? 24
                              : 30) *
                      style.size /
                      100,
                  ink,
                  bold: true));
          final main = [
            if (style.showTitle || style.showIcon) heading,
            if (style.showValue) value
          ];
          final linesOfText = <Widget>[
            ...(style.valueFirst ? main.reversed : main),
            if (kind.chart && style.showValue)
              SizedBox(
                  height: 46,
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final height in kind == PanelKind.WeekChart
                            ? [14, 22, 12, 30, 16, 28, 36]
                            : [18, 26, 16, 32, 28, 36])
                          Expanded(
                              child: Container(
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  height: height.toDouble(),
                                  decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(5),
                                      color: p.accent.withOpacity(.87)))),
                        Icon(Icons.swap_vert_rounded, size: 20, color: p.accent)
                      ])),
            if (progress > 0 && !tiny && style.showProgress && style.showValue)
              ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LinearProgressIndicator(
                      value: progress,
                      color: p.accent,
                      backgroundColor: ink.withOpacity(.14),
                      minHeight: 6)),
            if (style.detail && !tiny)
              Align(
                  heightFactor: 1,
                  alignment: align(style.noteAlign),
                  child: label(note, 12 * style.detailSize / 100, p.accent)),
            if (expanded && style.showValue)
              for (final row in rows)
                Row(children: [
                  Expanded(
                      child: Align(
                          alignment: Alignment.centerLeft,
                          child:
                              label(row.$1, 13 * style.detailSize / 100, ink))),
                  const SizedBox(width: 6),
                  Flexible(
                      child: label(
                          row.$2, 14 * style.detailSize / 100, p.accent,
                          bold: true))
                ])
          ];
          final actions = [
            (Icons.north_east_rounded, t('Despesa', 'Expense')),
            (Icons.south_west_rounded, t('Receita', 'Income')),
            (Icons.swap_horiz_rounded, t('Transferir', 'Transfer'))
          ];
          final index = quickAction == 'income'
              ? 1
              : quickAction == 'transfer'
                  ? 2
                  : 0;
          Widget shortcut(int i) => Expanded(
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (style.showIcon)
                      Icon(
                          single && (style.symbol != PanelSymbol.auto || i == 0)
                              ? style.icon(kind)
                              : actions[i].$1,
                          color: p.accent,
                          shadows: shadows,
                          size: (single ? 28 : 21) * style.size / 100),
                    if (!style.showIcon ||
                        (!single && style.detail && cols >= 4))
                      label(actions[i].$2, 14 * style.size / 100, ink,
                          bold: true)
                  ])));
          final card = AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              width: w,
              height: h,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                  gradient: clear
                      ? null
                      : LinearGradient(
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                          colors: [
                              p.base,
                              style.surface == PanelBackground.solid
                                  ? p.base
                                  : p.tint
                            ]),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                      color: style.border
                          ? p.accent.withOpacity(.32)
                          : Colors.transparent)),
              child: CustomPaint(
                  painter: PanelPattern(p.accent, style.surface),
                  child: Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: quick
                              ? 3
                              : short
                                  ? 10
                                  : 16,
                          vertical: tiny
                              ? 3
                              : short
                                  ? 8
                                  : 12),
                      child: quick
                          ? Row(children: [
                              if (single)
                                shortcut(index)
                              else ...[
                                shortcut(0),
                                shortcut(1),
                                if (cols >= 4) shortcut(2)
                              ]
                            ])
                          : Column(
                              mainAxisAlignment: [
                                MainAxisAlignment.start,
                                MainAxisAlignment.center,
                                MainAxisAlignment.end
                              ][style.vertical.index],
                              children: [
                                  for (int i = 0; i < linesOfText.length; i++)
                                    Flexible(
                                        fit: FlexFit.loose,
                                        flex: linesOfText[i] == value
                                            ? 36
                                            : linesOfText[i] == heading
                                                ? 32
                                                : 20,
                                        child: Padding(
                                            padding: EdgeInsets.only(
                                                top: i == 0
                                                    ? 0
                                                    : tiny
                                                        ? 2
                                                        : short
                                                            ? 4
                                                            : 8),
                                            child: linesOfText[i]))
                                ]))));
          return RepaintBoundary(
              child: clear
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xff395668),
                                Color(0xff49647c),
                                Color(0xff756481)
                              ])),
                      child: card)
                  : card);
        }));
  }
}

class PanelPattern extends CustomPainter {
  const PanelPattern(this.color, this.background);
  final PanelBackground background;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (background == PanelBackground.hills) {
      for (final i in [0.0, 1.0, 2.0]) {
        final y = h * (.55 + i * .14);
        canvas.drawPath(
            Path()
              ..moveTo(0, y + h * .17)
              ..cubicTo(
                  w * .42, y + h * .58, w * .68, y - h * .42, w, y - h * .2)
              ..lineTo(w, h)
              ..lineTo(0, h)
              ..close(),
            Paint()..color = color.withOpacity(.06 + i * .026));
      }
      canvas.drawCircle(Offset(w * .84, h * .24), math.min(h * .11, w * .09),
          Paint()..color = color.withOpacity(.2));
      return;
    }
    if (background == PanelBackground.dots) {
      for (double x = w - 9; x > 0; x -= 13) {
        for (double y = 10; y < h; y += 13) {
          canvas.drawCircle(Offset(x, y), 1.5,
              Paint()..color = color.withOpacity(.04 + .22 * x / w));
        }
      }
      return;
    }
    if (background != PanelBackground.waves) return;
    canvas.translate(size.width * .9, size.height * .24);
    canvas.rotate(-.5);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (int i = 0; i < 11; i++) {
      pen.color = color.withOpacity(.22 - i * .016);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset.zero, width: 50 + i * 17, height: 30 + i * 10),
          pen);
    }
    if (size.width < 205 || size.height < 98) return;
    pen
      ..color = color
      ..style = PaintingStyle.fill;
    for (final (x, y, s) in [(-30.0, -9.0, 5.0), (7.0, 15.0, 3.2)]) {
      canvas.drawPath(
          Path()
            ..moveTo(x, y - s)
            ..quadraticBezierTo(x, y, x + s, y)
            ..quadraticBezierTo(x, y, x, y + s)
            ..quadraticBezierTo(x, y, x - s, y)
            ..quadraticBezierTo(x, y, x, y - s),
          pen);
    }
  }

  @override
  bool shouldRepaint(PanelPattern old) =>
      color != old.color || background != old.background;
}
