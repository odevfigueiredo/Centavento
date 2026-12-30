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
      PanelKind.Flow => PanelSymbol.flow.icon,
      PanelKind.Quick => Icons.add_rounded,
      PanelKind.Review => Icons.inbox_outlined,
      PanelKind.Late => Icons.schedule_rounded,
      PanelKind.Today => Icons.receipt_long_outlined,
    };

class WidgetStyle {
  WidgetStyle();
  PanelPalette palette = PanelPalette.jade;
  PanelShape shape = PanelShape.auto;
  PanelFont font = PanelFont.sans;
  PanelSymbol symbol = PanelSymbol.auto;
  int size = 100;
  bool detail = true, art = true, centered = false;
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
    centered = saved['centered'] == true;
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
    };

class PanelSample extends StatelessWidget {
  const PanelSample(
      {super.key,
      required this.kind,
      required this.style,
      this.name,
      this.grid});
  final PanelKind kind;
  final WidgetStyle style;
  final String? name, grid;

  @override
  Widget build(BuildContext context) {
    final p = style.palette;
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
    final align = style.centered ? Alignment.center : Alignment.centerLeft;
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
          return RepaintBoundary(
              child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  width: w,
                  constraints: BoxConstraints(minHeight: h),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                          colors: [Color(p.start), Color(p.end)]),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: p.accent.withOpacity(.24))),
                  child: CustomPaint(
                      painter: style.art ? _Contours(p.accent) : null,
                      child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: short ? 10 : 18,
                              vertical: tiny
                                  ? 7
                                  : short
                                      ? 12
                                      : 16),
                          child: quick
                              ? Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                      if (single)
                                        Icon(style.icon(kind),
                                            color: p.accent, size: 29)
                                      else
                                        for (final (symbol, label) in [
                                          (
                                            Icons.north_east_rounded,
                                            t('Despesa', 'Expense')
                                          ),
                                          (
                                            Icons.south_west_rounded,
                                            t('Receita', 'Income')
                                          ),
                                          if (cols >= 4)
                                            (
                                              Icons.swap_horiz_rounded,
                                              t('Transferir', 'Transfer')
                                            )
                                        ])
                                          Flexible(
                                              child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                Icon(symbol,
                                                    color: p.accent, size: 22),
                                                if (style.detail && cols >= 4)
                                                  FittedBox(
                                                      child: Text(label,
                                                          style: TextStyle(
                                                              color: p.ink,
                                                              fontFamily: style
                                                                  .font.family,
                                                              fontSize: 14 *
                                                                  style.size /
                                                                  100)))
                                              ])),
                                    ])
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: style.centered
                                      ? CrossAxisAlignment.center
                                      : CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                      Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                                width: tiny ? 20 : 32,
                                                height: tiny ? 20 : 32,
                                                decoration: BoxDecoration(
                                                    color: p.accent
                                                        .withOpacity(.16),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            11)),
                                                child: Icon(style.icon(kind),
                                                    color: p.accent,
                                                    size: tiny ? 15 : 21)),
                                            const SizedBox(width: 9),
                                            Flexible(
                                                child: Text(title,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    maxLines: 1,
                                                    style: TextStyle(
                                                        color: p.ink,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 14)))
                                          ]),
                                      SizedBox(
                                          height: tiny
                                              ? 3
                                              : short
                                                  ? 6
                                                  : 12),
                                      FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: align,
                                          child: Text(amount,
                                              maxLines: 1,
                                              style: TextStyle(
                                                  fontFamily: style.font.family,
                                                  color: p.ink,
                                                  fontWeight: FontWeight.w700,
                                                  height: 1.12,
                                                  fontSize: (tiny
                                                          ? 19
                                                          : short
                                                              ? 25
                                                              : 31) *
                                                      style.size /
                                                      100))),
                                      if (progress > 0 && !tiny) ...[
                                        const SizedBox(height: 10),
                                        ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            child: LinearProgressIndicator(
                                                value: progress,
                                                color: p.accent,
                                                backgroundColor:
                                                    p.ink.withOpacity(.14),
                                                minHeight: 6))
                                      ],
                                      if (style.detail && !tiny) ...[
                                        SizedBox(height: short ? 5 : 9),
                                        Text(note,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                color: p.accent,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500))
                                      ],
                                      if (expanded)
                                        for (final row in rows)
                                          Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 11),
                                              child: Row(children: [
                                                Expanded(
                                                    child: Text(row.$1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        maxLines: 1,
                                                        style: TextStyle(
                                                            color: p.ink,
                                                            fontSize: 13))),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                    child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        alignment: Alignment
                                                            .centerRight,
                                                        child: Text(row.$2,
                                                            style: TextStyle(
                                                                color: p.accent,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                                fontSize: 14))))
                                              ])),
                                    ])))));
        }));
  }
}

class _Contours extends CustomPainter {
  const _Contours(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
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
  bool shouldRepaint(_Contours old) => color != old.color;
}
