import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:budget/colors.dart' show getColor, readableForeground;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

enum DashboardChartType {
  line,
  ohlc,
  candle,
  area,
  renko,
  pointFigure,
  heikinAshi,
  volume,
  waterfall,
  budgetComparison,
  balance,
  donut,
  bullet,
  stacked,
  heatmap,
  sunburst,
  boxplot,
  pareto,
  histogram,
  treemap,
  sparkline,
  radar,
  funnel,
  scatter,
  gauge,
  fill,
}

class DashboardOhlc {
  const DashboardOhlc(this.open, this.high, this.low, this.close);

  final double open, high, low, close;
}

class DashboardSlice {
  const DashboardSlice(this.label, this.value,
      {this.color, this.children = const []});

  final String label;
  final double value;
  final Color? color;
  final List<DashboardSlice> children;
}

Color dashboardSliceColor(ColorScheme theme, DashboardSlice slice, int index) {
  final color = slice.color;
  if (color != null && color.alpha != 0) {
    return readableForeground(color, theme.surface, 3);
  }
  if (index == 0) return theme.primary;
  const hues = [172.0, 276.0, 22.0, 214.0, 334.0, 115.0, 48.0, 247.0];
  return HSLColor.fromAHSL(
    1,
    hues[(index - 1) % hues.length],
    .54,
    theme.brightness == Brightness.dark ? .62 : .39,
  ).toColor();
}

class DashboardDatum {
  const DashboardDatum(this.x, this.y, {this.label, this.date});

  final double x, y;
  final String? label;
  final DateTime? date;
}

/// Inputs use a single currency or comparable unit per plot.
class DashboardPlotData {
  const DashboardPlotData({
    this.values = const [],
    this.comparison = const [],
    this.samples = const [],
    this.labels = const [],
    this.periodLabels = const [],
    this.seriesLabels = const [],
    this.period,
    this.calendarStart,
    this.planPeriods = const [],
    this.periods = const [],
    this.slices = const [],
    this.points = const [],
    this.matrix = const [],
    this.target,
    this.step = 100,
    this.bins = 8,
    this.reversal = 3,
    this.percentage = false,
    this.totalLabel,
  });

  final List<double> values, comparison, samples;
  final List<String> labels, periodLabels, seriesLabels;
  final DateTimeRange? period;
  final DateTime? calendarStart;
  final List<DateTimeRange?> planPeriods;
  final List<DashboardOhlc> periods;
  final List<DashboardSlice> slices;
  final List<DashboardDatum> points;
  final List<List<double>> matrix;
  final double? target;
  final double step;
  final int bins, reversal;
  final bool percentage;
  final String? totalLabel;
}

class DashboardChartPlot extends StatefulWidget {
  const DashboardChartPlot({
    super.key,
    required this.type,
    required this.data,
    this.height = 180,
    this.semanticsLabel,
    this.formatValue,
  });

  final DashboardChartType type;
  final DashboardPlotData data;
  final double height;
  final String? semanticsLabel;
  final String Function(double)? formatValue;

  @override
  State<DashboardChartPlot> createState() => _DashboardChartPlotState();
}

class _DashboardChartPlotState extends State<DashboardChartPlot> {
  final _overlay = OverlayPortalController();
  final _plotKey = GlobalKey();
  _DashboardPainter? _painter;
  ({_PlotMark mark, String description, Offset anchor})? _selection;

  ScrollPosition? _scrollPosition;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (identical(position, _scrollPosition)) return;
    _scrollPosition?.removeListener(_dismiss);
    _scrollPosition = position;
    position?.addListener(_dismiss);
  }

  @override
  void dispose() {
    _scrollPosition?.removeListener(_dismiss);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DashboardChartPlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.type != widget.type || oldWidget.data != widget.data) {
      _selection = null;
    }
  }

  void _inspect(Offset local, {bool toggle = false}) {
    final mark = _painter?.markAt(local);
    if (mark == null || (mark == _selection?.mark && toggle)) {
      _dismiss();
      return;
    }
    if (mark == _selection?.mark) return;
    final plot = _plotKey.currentContext!.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    setState(() {
      _selection = (
        mark: mark,
        description: mark.describe(),
        anchor: plot.localToGlobal(mark.anchor ?? local, ancestor: overlay),
      );
    });
    _overlay.show();
  }

  void _dismiss() {
    if (_selection == null) return;
    setState(() => _selection = null);
    _overlay.hide();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final number = NumberFormat.decimalPattern(locale);
    final painter = _DashboardPainter(
      widget.type,
      widget.data,
      theme.colorScheme,
      getColor(context, 'incomeAmount'),
      getColor(context, 'expenseAmount'),
      NumberFormat.compact(locale: locale),
      DateFormat.yMd(locale),
      widget.formatValue ?? number.format,
      Directionality.of(context),
      theme.textTheme.bodySmall?.fontFamily,
    )..reuseMarks(_painter);
    _painter = painter;

    return OverlayPortal(
      controller: _overlay,
      overlayChildBuilder: (context) {
        final selection = _selection;
        if (selection == null) return const SizedBox.shrink();
        return IgnorePointer(
          child: CustomSingleChildLayout(
            delegate: _ChartTooltipLayout(selection.anchor),
            child: Semantics(
              liveRegion: true,
              child: Material(
                color: theme.colorScheme.surfaceContainerHigh,
                elevation: 6,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  child: Text(
                    selection.description,
                    style: theme.textTheme.bodySmall,
                    maxLines: 9,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: Semantics(
        image: true,
        label: widget.semanticsLabel,
        child: TapRegion(
          onTapOutside: (_) => _dismiss(),
          child: MouseRegion(
            onHover: (event) => _inspect(event.localPosition),
            onExit: (_) => _dismiss(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: (event) => _inspect(
                event.localPosition,
                toggle: event.kind != PointerDeviceKind.mouse,
              ),
              child: SizedBox(
                key: _plotKey,
                width: double.infinity,
                height: widget.height,
                child: RepaintBoundary(child: CustomPaint(painter: painter)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChartTooltipLayout extends SingleChildLayoutDelegate {
  const _ChartTooltipLayout(this.anchor);

  final Offset anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(Size(
        (constraints.maxWidth - 16).clamp(0.0, 275.0),
        math.max(0, constraints.maxHeight - 16),
      ));

  @override
  Offset getPositionForChild(Size size, Size childSize) => positionDependentBox(
        size: size,
        childSize: childSize,
        target: anchor,
        verticalOffset: 14,
        preferBelow: false,
      );

  @override
  bool shouldRelayout(_ChartTooltipLayout oldDelegate) =>
      anchor != oldDelegate.anchor;
}

class _PlotMark {
  const _PlotMark(this.describe, this.distance, [this.anchor]);

  final String Function() describe;
  final double? Function(Offset) distance;
  final Offset? anchor;
}

Rect _chartInterior(Size size) =>
    Rect.fromLTWH(6, 4, size.width - 12, size.height - 8);

List<DashboardSlice> _usableSlices(List<DashboardSlice> slices) =>
    slices.where((slice) => slice.value.isFinite && slice.value > 0).toList();

class _DonutLayout {
  _DonutLayout(this.rect, this.hierarchical)
      : maxRadius = math.min(rect.width, rect.height) * .46;

  final Rect rect;
  final bool hierarchical;
  final double maxRadius;

  double get innerRadius => maxRadius * (hierarchical ? .56 : .81);
  double get innerWidth => maxRadius * (hierarchical ? .32 : .34);
  double get outerRadius => maxRadius * .88;
  double get outerWidth => maxRadius * .27;
}

class _Axis {
  _Axis(this.plot, this.min, double max)
      : max = min == max ? max + math.max(1, max.abs() * .1) : max;

  final Rect plot;
  final double min, max;

  double y(double value) =>
      plot.bottom - (value - min) / (max - min) * plot.height;
}

class _DashboardPainter extends CustomPainter {
  _DashboardPainter(
    this.type,
    this.data,
    this.theme,
    this.positive,
    this.negative,
    this.number,
    this.date,
    this.format,
    this.direction,
    this.fontFamily,
  );

  final DashboardChartType type;
  final DashboardPlotData data;
  final ColorScheme theme;
  final Color positive, negative;
  final NumberFormat number;
  final DateFormat date;
  final String Function(double) format;
  List<_PlotMark> _marks = [];

  void reuseMarks(_DashboardPainter? old) {
    if (old != null && !shouldRepaint(old)) _marks = old._marks;
  }

  _PlotMark? markAt(Offset position) {
    var nearest = double.infinity;
    _PlotMark? result;
    for (final mark in _marks.reversed) {
      final distance = mark.distance(position);
      if (distance == null || distance >= nearest) continue;
      nearest = distance;
      result = mark;
      if (distance == 0) break;
    }
    return result;
  }

  void _region(Rect bounds, String Function() describe, {Offset? anchor}) =>
      _marks.add(_PlotMark(
        describe,
        (position) => position.dx >= bounds.left &&
                position.dx <= bounds.right &&
                position.dy >= bounds.top &&
                position.dy <= bounds.bottom
            ? 20
            : null,
        anchor ?? bounds.center,
      ));

  void _point(Offset point, String Function() describe, {double radius = 14}) =>
      _marks.add(_PlotMark(describe, (position) {
        final distance = (position - point).distance;
        return distance <= radius ? distance : null;
      }, point));

  String? _labelAt(int index) =>
      index < data.labels.length ? data.labels[index] : null;

  String? _periodAt(int index) =>
      index < data.periodLabels.length ? data.periodLabels[index] : null;

  String? _rangeText(DateTimeRange? period) {
    if (period == null) return null;
    final start = date.format(period.start);
    final end = date.format(period.end);
    return start == end ? start : '$start – $end';
  }

  String? get _periodText => _rangeText(data.period);

  String _seriesLabel(int index, String fallback) =>
      index < data.seriesLabels.length ? data.seriesLabels[index] : fallback;

  String _details(String? label, String? period, List<(String, double)> values,
          {List<String> extra = const []}) =>
      [
        if (label != null && label.isNotEmpty) label,
        if (period != null && period != label) period,
        for (final (label, value) in values) '$label  ${format(value)}',
        ...extra,
      ].join('\n');

  String _percent(double value) =>
      '${NumberFormat.percentPattern(number.locale).format(value)}';
  final TextDirection direction;
  final String? fontFamily;

  Color get accent => theme.primary;
  Color get muted => theme.onSurfaceVariant;
  Color get grid => theme.outlineVariant;

  @override
  bool shouldRepaint(covariant _DashboardPainter old) =>
      type != old.type ||
      data != old.data ||
      theme != old.theme ||
      positive != old.positive ||
      negative != old.negative ||
      number.locale != old.number.locale ||
      direction != old.direction ||
      fontFamily != old.fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    _marks.clear();
    if (size.width < 48 || size.height < 35) return;
    final axisWidth = (size.width * .19).clamp(35.0, 62.0);
    final chart =
        Rect.fromLTRB(axisWidth, 10, size.width - 10, size.height - 23);
    final full = _chartInterior(size);
    final values = data.values.where((value) => value.isFinite).toList();
    final samples = data.samples.where((value) => value.isFinite).toList();
    final closes = data.periods.isEmpty
        ? values
        : data.periods.map((period) => period.close).toList();
    final slices = _usableSlices(data.slices);
    final drawn = switch (type) {
      DashboardChartType.line ||
      DashboardChartType.balance =>
        _line(canvas, chart, closes),
      DashboardChartType.area => _line(canvas, chart, closes, fill: true),
      DashboardChartType.sparkline => _line(canvas, full, closes, axes: false),
      DashboardChartType.ohlc =>
        _candles(canvas, chart, data.periods, ticks: true),
      DashboardChartType.candle => _candles(canvas, chart, data.periods),
      DashboardChartType.heikinAshi =>
        _candles(canvas, chart, dashboardHeikinAshi(data.periods)),
      DashboardChartType.renko => _renko(canvas, chart, closes),
      DashboardChartType.pointFigure => _pointFigure(canvas, chart, closes),
      DashboardChartType.volume => _columns(canvas, chart, values, []),
      DashboardChartType.waterfall => _waterfall(canvas, chart, values),
      DashboardChartType.budgetComparison =>
        _columns(canvas, chart, values, data.comparison),
      DashboardChartType.stacked =>
        _columns(canvas, chart, values, data.comparison, stacked: true),
      DashboardChartType.donut => _donut(canvas, full, slices),
      DashboardChartType.sunburst =>
        _donut(canvas, full, slices, hierarchical: true),
      DashboardChartType.bullet => _bullet(canvas, full, values),
      DashboardChartType.gauge => _gauge(canvas, full, values),
      DashboardChartType.fill => _filledCircle(canvas, full, values),
      DashboardChartType.heatmap => _heatmap(canvas, full, data.matrix),
      DashboardChartType.boxplot => _box(canvas, full, samples),
      DashboardChartType.pareto => _pareto(canvas, chart, slices),
      DashboardChartType.histogram => _histogram(canvas, chart, samples),
      DashboardChartType.treemap => _treemap(canvas, full, slices),
      DashboardChartType.radar => _radar(canvas, full, values),
      DashboardChartType.funnel => _funnel(canvas, full, values),
      DashboardChartType.scatter => _scatter(canvas, chart, data.points),
    };
    if (!drawn) {
      _label(canvas, 'Sem dados suficientes', full.center,
          maxWidth: full.width, centered: true);
    }
  }

  Paint _ink(Color color, {double width = 1}) => Paint()
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round;

  Paint _stroke(Color color, {double width = 1}) =>
      _ink(color, width: width)..style = PaintingStyle.stroke;

  void _label(Canvas canvas, String text, Offset position,
      {double maxWidth = 80,
      bool centered = false,
      bool rightAligned = false,
      Color? color,
      double fontSize = 10,
      bool bold = false}) {
    if (maxWidth <= 0 || text.isEmpty) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color ?? muted,
          fontSize: fontSize,
          fontFamily: fontFamily,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textDirection: direction,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    final dx = centered
        ? -painter.width / 2
        : rightAligned
            ? -painter.width
            : 0.0;
    painter.paint(canvas, position.translate(dx, -painter.height / 2));
    painter.dispose();
  }

  Color _sliceColor(DashboardSlice slice, int index) =>
      dashboardSliceColor(theme, slice, index);

  void _axis(Canvas canvas, _Axis axis,
      {String Function(double)? format, bool showZero = false}) {
    for (var index = 0; index < 4; index++) {
      final value = axis.min + (axis.max - axis.min) * index / 3;
      final y = axis.y(value);
      canvas.drawLine(
        Offset(axis.plot.left, y),
        Offset(axis.plot.right, y),
        _ink(grid),
      );
      _label(canvas, (format ?? number.format)(value),
          Offset(axis.plot.left - 5, y),
          maxWidth: axis.plot.left - 5, rightAligned: true);
    }
    if (showZero && axis.min < 0 && axis.max > 0) {
      final zero = axis.y(0);
      canvas.drawLine(Offset(axis.plot.left, zero),
          Offset(axis.plot.right, zero), _ink(muted.withOpacity(.6)));
    }
  }

  void _xLabels(Canvas canvas, Rect rect, List<String> labels, int count,
      {bool centeredBins = true}) {
    final countToShow = math.min(count, labels.length);
    if (countToShow == 0) return;
    final maxLabels = (rect.width / 56).floor().clamp(2, 9);
    final shown = math.min(maxLabels, countToShow);
    final width = (rect.width / maxLabels).clamp(24.0, 94.0);
    for (var i = 0; i < shown; i++) {
      final index =
          shown == 1 ? 0 : (i * (countToShow - 1) / (shown - 1)).round();
      final fraction = centeredBins
          ? (index + .5) / count
          : count == 1
              ? .5
              : index / (count - 1);
      final x = rect.left + rect.width * fraction;
      final fittedX = rect.width < width
          ? rect.center.dx
          : x.clamp(rect.left + width / 2 - 7, rect.right - width / 2 + 7);
      _label(canvas, labels[index], Offset(fittedX, rect.bottom + 11),
          maxWidth: width, centered: true);
    }
  }

  bool _line(Canvas canvas, Rect rect, List<double> values,
      {bool fill = false, bool axes = true}) {
    if (values.isEmpty) return false;
    final range = _range(values);
    final axis = _Axis(rect, range.min, range.max);
    if (axes) {
      _axis(canvas, axis, showZero: true);
      _xLabels(canvas, rect, data.labels, values.length, centeredBins: false);
    }
    final path = Path();
    for (final (index, value) in values.indexed) {
      final x = values.length == 1
          ? rect.center.dx
          : rect.left + index / (values.length - 1) * rect.width;
      final y = axis.y(value);
      final slot = rect.width / math.max(1, values.length - 1);
      _region(
        Rect.fromLTRB(math.max(rect.left, x - slot / 2), rect.top,
            math.min(rect.right, x + slot / 2), rect.bottom),
        () => _details(_periodAt(index) ?? _labelAt(index), null, [
          (_seriesLabel(0, 'Saldo'), value),
          if (index > 0) ('Variação', value - values[index - 1]),
        ]),
        anchor: Offset(x, y),
      );
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      if (values.length == 1) canvas.drawCircle(Offset(x, y), 3, _ink(accent));
    }
    if (fill && values.length > 1) {
      final baseline = axis.y(0.0.clamp(axis.min, axis.max));
      final under = Path.from(path)
        ..lineTo(rect.right, baseline)
        ..lineTo(rect.left, baseline)
        ..close();
      canvas.drawPath(
        under,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [accent.withOpacity(.43), accent.withOpacity(.06)],
          ).createShader(rect),
      );
    }
    canvas.drawPath(path, _stroke(accent, width: 2.2));
    return true;
  }

  bool _candles(Canvas canvas, Rect rect, List<DashboardOhlc> input,
      {bool ticks = false, List<String>? labels, List<int>? sourceIndices}) {
    if (input.isEmpty) return false;
    final series =
        input.length > 120 ? input.sublist(input.length - 120) : input;
    final range = _range([
      for (final p in series) ...[p.low, p.high]
    ]);
    final axis = _Axis(rect, range.min, range.max);
    _axis(canvas, axis, showZero: true);
    final visibleLabels = labels ?? data.labels;
    _xLabels(
        canvas,
        rect,
        visibleLabels.length >= input.length
            ? visibleLabels.sublist(input.length - series.length)
            : visibleLabels,
        series.length);
    final slot = rect.width / series.length;
    final body = (slot * .63).clamp(1.3, 14.0);
    for (final (index, period) in series.indexed) {
      final originalIndex = input.length - series.length + index;
      final sourceIndex = sourceIndices?[originalIndex] ?? originalIndex;
      final x = rect.left + (index + .5) * slot;
      final label = sourceIndices == null
          ? _periodAt(sourceIndex) ?? _labelAt(sourceIndex)
          : labels?[originalIndex];
      _region(
        Rect.fromLTWH(x - slot / 2, rect.top, slot, rect.height),
        () => _details(
          label,
          sourceIndices == null ? null : _periodAt(sourceIndex),
          [
            ('Abertura', period.open),
            ('Máxima', period.high),
            ('Mínima', period.low),
            ('Fechamento', period.close),
          ],
        ),
        anchor: Offset(x, axis.y(period.high)),
      );
      final open = axis.y(period.open);
      final close = axis.y(period.close);
      final color = period.close > period.open
          ? positive
          : period.close < period.open
              ? negative
              : muted;
      final paint = _ink(color, width: 1.2);
      canvas.drawLine(
          Offset(x, axis.y(period.high)), Offset(x, axis.y(period.low)), paint);
      if (ticks) {
        canvas.drawLine(Offset(x - body / 2, open), Offset(x, open), paint);
        canvas.drawLine(Offset(x, close), Offset(x + body / 2, close), paint);
      } else {
        canvas.drawRect(
          Rect.fromLTWH(x - body / 2, math.min(open, close), body,
              math.max(1.4, (open - close).abs())),
          paint,
        );
      }
    }
    return true;
  }

  bool _renko(Canvas canvas, Rect rect, List<double> prices) {
    final bricks = _renkoByPeriod(prices, data.step);
    return _candles(canvas, rect, [for (final brick in bricks) brick.$2],
        labels: [for (var i = 1; i <= bricks.length; i++) 'Bloco $i'],
        sourceIndices: [for (final brick in bricks) brick.$1]);
  }

  bool _pointFigure(Canvas canvas, Rect rect, List<double> prices) {
    final columns = _pointFigureByPeriod(prices, data.step, data.reversal);
    if (columns.isEmpty) return false;
    final start = math.max(0, columns.length - 30);
    final shown = columns.sublist(start);
    final range = _range([
      for (final (column, _) in shown) ...[
        column.first * data.step,
        column.last * data.step
      ],
    ], pad: .09);
    final axis = _Axis(rect, range.min, range.max);
    _axis(canvas, axis);
    final slot = rect.width / shown.length;
    final size = (slot * .37).clamp(2.0, 8.0);
    for (final (index, (column, periods)) in shown.indexed) {
      final x = rect.left + (index + .5) * slot;
      final low = math.min(column.first, column.last);
      final high = math.max(column.first, column.last);
      final color = column.rising ? positive : negative;
      if (high - low > 150) {
        canvas.drawLine(Offset(x, axis.y(low * data.step)),
            Offset(x, axis.y(high * data.step)), _ink(color));
      }
      final stride = math.max(1, ((high - low) / 150).ceil());
      for (var level = low; level <= high; level += stride) {
        final value = level * data.step;
        final y = axis.y(value);
        final label = column.rising ? 'Alta (X)' : 'Baixa (O)';
        final sourceIndex = periods
            .firstWhere((run) => level >= run.min && level <= run.max)
            .index;
        _point(
            Offset(x, y),
            () => _details(
                  '$label · coluna ${start + index + 1}',
                  _periodAt(sourceIndex) ?? _periodText,
                  [('Nível', value)],
                ),
            radius: math.max(7, size * 1.4));
        final paint = _stroke(color, width: 1.3);
        if (column.rising) {
          canvas.drawLine(
              Offset(x - size, y - size), Offset(x + size, y + size), paint);
          canvas.drawLine(
              Offset(x - size, y + size), Offset(x + size, y - size), paint);
        } else {
          canvas.drawCircle(Offset(x, y), size * .84, paint);
        }
      }
    }
    _xLabels(
        canvas,
        rect,
        [for (var i = start + 1; i <= columns.length; i++) '#$i'],
        shown.length);
    return true;
  }

  bool _columns(
      Canvas canvas, Rect rect, List<double> values, List<double> other,
      {bool stacked = false, List<String>? labels}) {
    if (values.isEmpty) return false;
    final normalized = stacked && data.percentage;
    double otherAt(int i) =>
        i < other.length && other[i].isFinite ? other[i] : 0;
    final paired = <(double, double)>[];
    for (final (index, first) in values.indexed) {
      final second = otherAt(index);
      final total = first + second;
      paired.add(normalized
          ? (
              total == 0 ? 0 : first / total * 100,
              total == 0 ? 0 : second / total * 100
            )
          : (first, second));
    }
    final range = normalized
        ? (min: 0.0, max: 100.0)
        : _range([
            0,
            for (final (a, b) in paired) ...[a, b, if (stacked) a + b]
          ], pad: .05, pinZero: true);
    final axis = _Axis(rect, range.min, range.max);
    _axis(canvas, axis,
        format: normalized ? (v) => v.round().toString() + '%' : null,
        showZero: true);
    _xLabels(canvas, rect, labels ?? data.labels, values.length);
    final slot = rect.width / values.length;
    final bar = (slot * (other.isEmpty || stacked ? .68 : .34)).clamp(.8, 35.0);
    for (final (index, (a, b)) in paired.indexed) {
      final x = rect.left + (index + .5) * slot;
      String describe() => _details(
            _labelAt(index),
            _periodAt(index) ??
                (index < data.planPeriods.length
                    ? _rangeText(data.planPeriods[index])
                    : _periodText),
            [
              (_seriesLabel(0, 'Valor'), values[index]),
              if (other.isNotEmpty)
                (_seriesLabel(1, 'Referência'), otherAt(index)),
            ],
            extra: [
              if (normalized)
                '${_seriesLabel(0, 'Valor')}  ${_percent(a / 100)}'
                    ' · ${_seriesLabel(1, 'Referência')}  ${_percent(b / 100)}',
            ],
          );
      _region(
        Rect.fromLTWH(x - slot / 2, rect.top, slot, rect.height),
        describe,
        anchor: Offset(x, axis.y(stacked ? a + b : math.max(a, b))),
      );
      if (stacked) {
        _bar(canvas, axis, x, bar, 0, a, accent);
        _bar(canvas, axis, x, bar, a, a + b, theme.tertiary);
      } else if (other.isEmpty) {
        _bar(canvas, axis, x, bar, 0, a, accent);
      } else {
        _bar(canvas, axis, x - bar / 2 - 1, bar, 0, a, accent);
        _bar(canvas, axis, x + bar / 2 + 1, bar, 0, b, theme.tertiary);
      }
    }
    return true;
  }

  void _bar(Canvas canvas, _Axis axis, double x, double width, double from,
      double to, Color color) {
    if (from == to) return;
    final a = axis.y(from);
    final b = axis.y(to);
    final rect =
        Rect.fromLTWH(x - width / 2, math.min(a, b), width, (a - b).abs());
    canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(math.min(3, width / 3))),
        _ink(color));
  }

  bool _waterfall(Canvas canvas, Rect rect, List<double> changes) {
    if (changes.isEmpty) return false;
    final jumps = <(double, double)>[];
    var sum = 0.0;
    for (final value in changes) {
      jumps.add((sum, sum + value));
      sum += value;
    }
    final range = _range([
      0,
      for (final (a, b) in jumps) ...[a, b]
    ], pinZero: true);
    final axis = _Axis(rect, range.min, range.max);
    _axis(canvas, axis, showZero: true);
    final slot = rect.width / (changes.length + 1);
    final width = (slot * .64).clamp(3.0, 55.0);
    for (final (index, (from, to)) in jumps.indexed) {
      final x = rect.left + (index + .5) * slot;
      _bar(canvas, axis, x, width, from, to, to >= from ? positive : negative);
      final y = axis.y(to);
      _region(
        Rect.fromLTWH(x - slot / 2, rect.top, slot, rect.height),
        () => _details(_labelAt(index), _periodText, [
          ('Movimento', changes[index]),
          ('Acumulado', to),
        ]),
        anchor: Offset(x, y),
      );
      canvas.drawLine(Offset(x + width / 2, y), Offset(x + slot - width / 2, y),
          _ink(muted.withOpacity(.55)));
    }
    _bar(canvas, axis, rect.right - slot / 2, width, 0, sum, accent);
    _region(
      Rect.fromLTWH(rect.right - slot, rect.top, slot, rect.height),
      () => _details('Resultado líquido', _periodText, [('Valor', sum)]),
      anchor: Offset(rect.right - slot / 2, axis.y(sum)),
    );
    final labels = [
      for (var i = 0; i < changes.length; i++)
        if (i < data.labels.length) data.labels[i] else '',
      'Líquido'
    ];
    _xLabels(canvas, rect, labels, changes.length + 1);
    return true;
  }

  bool _pareto(Canvas canvas, Rect rect, List<DashboardSlice> input) {
    if (input.isEmpty) return false;
    final sorted = input.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = sorted.fold(0.0, (acc, slice) => acc + slice.value);
    final shown = sorted.take(12).toList();
    final axis = _Axis(rect, 0, 100);
    _axis(canvas, axis, format: (v) => v.round().toString() + '%');
    _xLabels(
        canvas, rect, shown.map((slice) => slice.label).toList(), shown.length);
    final path = Path()..moveTo(rect.left, rect.bottom);
    final slot = rect.width / shown.length;
    var sum = 0.0;
    for (final (index, slice) in shown.indexed) {
      final x = rect.left + (index + .5) * slot;
      final percentage = slice.value / total * 100;
      _bar(canvas, axis, x, slot * .61, 0, percentage,
          _sliceColor(slice, index).withOpacity(.72));
      sum += percentage;
      final cumulative = sum;
      _region(
        Rect.fromLTWH(x - slot / 2, rect.top, slot, rect.height),
        () => _details(slice.label, _periodText, [
          ('Valor', slice.value)
        ], extra: [
          'Participação  ${_percent(percentage / 100)}',
          'Acumulado  ${_percent(cumulative / 100)}',
        ]),
        anchor: Offset(x, axis.y(cumulative)),
      );
      path.lineTo(x, axis.y(sum));
      canvas.drawCircle(Offset(x, axis.y(sum)), 2.3, _ink(theme.onSurface));
    }
    canvas.drawPath(path, _stroke(theme.onSurface, width: 1.8));
    return true;
  }

  bool _histogram(Canvas canvas, Rect rect, List<double> samples) {
    if (samples.isEmpty) return false;
    final extent = _range(samples, pad: 0);
    final identical = extent.min == extent.max;
    final bins = identical ? 1 : data.bins.clamp(2, 24);
    final size = identical ? 0.0 : (extent.max - extent.min) / bins;
    final counts = List<double>.filled(bins, 0);
    for (final value in samples) {
      final index = identical
          ? 0
          : ((value - extent.min) / size).floor().clamp(0, bins - 1);
      counts[index]++;
    }
    final maxCount = counts.reduce(math.max);
    final tick = (maxCount / 3).ceil();
    final axis = _Axis(rect, 0, (tick * 3).toDouble());
    _axis(canvas, axis, format: (count) => count.round().toString());
    _xLabels(
        canvas,
        rect,
        List.generate(
            bins, (index) => number.format(extent.min + (index + .5) * size)),
        bins);
    final width = rect.width / bins;
    for (final (index, count) in counts.indexed) {
      final center = rect.left + width * (index + .5);
      final from = extent.min + size * index;
      final to = index == bins - 1 ? extent.max : from + size;
      _region(
        Rect.fromLTWH(center - width / 2, rect.top, width, rect.height),
        () => _details(
          identical ? format(from) : '${format(from)} – ${format(to)}',
          _periodText,
          [],
          extra: [
            'Lançamentos  ${NumberFormat.decimalPattern(number.locale).format(count)}'
          ],
        ),
        anchor: Offset(center, axis.y(count)),
      );
      if (count > 0) {
        canvas.drawRect(
          Rect.fromLTRB(center - width / 2, axis.y(count), center + width / 2,
              rect.bottom),
          _ink(accent.withOpacity(.72)),
        );
        canvas.drawLine(
          Offset(center - width / 2, axis.y(count)),
          Offset(center - width / 2, rect.bottom),
          _ink(theme.surface),
        );
      }
    }
    return true;
  }

  bool _box(Canvas canvas, Rect full, List<double> samples) {
    if (samples.length < 2) return false;
    final stats = dashboardBoxPlot(samples);
    String describe() => _details(null, _periodText, [
          ('Limite inferior', stats.low),
          ('Primeiro quartil', stats.q1),
          ('Mediana', stats.median),
          ('Terceiro quartil', stats.q3),
          ('Limite superior', stats.high),
        ]);
    final range = _range(samples);
    if (range.min == range.max) {
      _point(full.center, describe);
      canvas.drawCircle(full.center, 4, _ink(accent));
      _label(canvas, number.format(stats.median), full.center.translate(0, 20),
          centered: true, maxWidth: full.width);
      return true;
    }
    final rect = full.deflate(12);
    double x(double value) =>
        rect.left + (value - range.min) / (range.max - range.min) * rect.width;
    final middle = rect.center.dy - 5;
    final height = (rect.height * .34).clamp(14.0, 44.0);
    final box = Rect.fromLTRB(x(stats.q1), middle - height / 2,
        math.max(x(stats.q3), x(stats.q1) + 1), middle + height / 2);
    _region(
      Rect.fromLTRB(x(stats.low), box.top, x(stats.high), box.bottom)
          .inflate(5),
      describe,
      anchor: box.topCenter,
    );
    canvas.drawRect(box, _ink(accent.withOpacity(.28)));
    canvas.drawRect(box, _stroke(accent, width: 1.5));
    for (final (end, quartile) in [
      (stats.low, stats.q1),
      (stats.high, stats.q3)
    ]) {
      final endX = x(end);
      canvas.drawLine(Offset(endX, middle), Offset(x(quartile), middle),
          _ink(muted, width: 1.5));
      canvas.drawLine(Offset(endX, middle - height * .28),
          Offset(endX, middle + height * .28), _ink(muted, width: 1.5));
    }
    final median = x(stats.median);
    canvas.drawLine(Offset(median, box.top), Offset(median, box.bottom),
        _ink(accent, width: 2.3));
    for (final outlier in stats.outliers) {
      final point = Offset(x(outlier), middle);
      _point(
          point,
          () => _details(
              'Valor atípico', _periodText, [('Lançamento', outlier)]));
      canvas.drawCircle(point, 2, _ink(negative));
    }
    _label(canvas, 'Mediana ' + number.format(stats.median),
        Offset(rect.center.dx, rect.bottom - 10),
        centered: true, maxWidth: rect.width);
    return true;
  }

  bool _donut(Canvas canvas, Rect rect, List<DashboardSlice> slices,
      {bool hierarchical = false}) {
    if (slices.isEmpty) return false;
    final total = slices.fold(0.0, (acc, slice) => acc + slice.value);
    final layout = _DonutLayout(rect, hierarchical);
    final maxRadius = layout.maxRadius;
    var angle = -math.pi / 2;
    final innerRadius = layout.innerRadius;
    final innerWidth = layout.innerWidth;
    final outerRadius = layout.outerRadius;
    final outerWidth = layout.outerWidth;
    for (final (index, slice) in slices.indexed) {
      final sweep = slice.value / total * math.pi * 2;
      final color = _sliceColor(slice, index);
      String describe() => _details(
          slice.label, _periodText, [('Valor', slice.value)],
          extra: ['Participação no total  ${_percent(slice.value / total)}']);
      _arc(canvas, rect.center, innerRadius, innerWidth, angle, sweep, color,
          describe);
      if (hierarchical) {
        final available = _usableSlices(slice.children);
        if (available.isEmpty) {
          _arc(canvas, rect.center, outerRadius, outerWidth, angle, sweep,
              color.withOpacity(.36), describe);
        } else {
          final childTotal =
              available.fold(0.0, (acc, child) => acc + child.value);
          var start = angle;
          for (final (i, child) in available.indexed) {
            final childArc = sweep * child.value / childTotal;
            final tone = child.color == null
                ? Color.lerp(color, theme.surface, (i % 4) * .105)!
                : _sliceColor(child, i);
            _arc(
                canvas,
                rect.center,
                outerRadius,
                outerWidth,
                start,
                childArc,
                tone,
                () => _details(
                      '${slice.label} › ${child.label}',
                      _periodText,
                      [('Valor', child.value)],
                      extra: [
                        'Participação na categoria  ${_percent(child.value / childTotal)}'
                      ],
                    ));
            start += childArc;
          }
        }
      }
      angle += sweep;
    }
    _label(canvas, data.totalLabel ?? number.format(total), rect.center,
        centered: true,
        maxWidth: maxRadius * (hierarchical ? .76 : 1.12),
        fontSize: (maxRadius * .18).clamp(10.0, 19.0),
        bold: true,
        color: theme.onSurface);
    return true;
  }

  void _arc(Canvas canvas, Offset center, double radius, double width,
      double start, double sweep, Color color, String Function() describe) {
    if (sweep <= 0) return;
    final gap = math.min(sweep * .18, .034);
    final midpoint = start + sweep / 2;
    _marks.add(_PlotMark(describe, (position) {
      final delta = position - center;
      if ((delta.distance - radius).abs() > width / 2) return null;
      final angle = (math.atan2(delta.dy, delta.dx) - start) % (2 * math.pi);
      return angle >= gap / 2 && angle <= sweep - gap / 2 ? 0 : null;
    }, center + Offset(math.cos(midpoint), math.sin(midpoint)) * radius));
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      start + gap / 2,
      sweep - gap,
      false,
      _stroke(color, width: width)..strokeCap = StrokeCap.butt,
    );
  }

  bool _heatmap(Canvas canvas, Rect rect, List<List<double>> matrix) {
    if (matrix.isEmpty || matrix.every((row) => row.isEmpty)) return false;
    final columns = matrix.fold(0, (value, row) => math.max(value, row.length));
    final maximum = matrix
        .expand((row) => row)
        .where((x) => x.isFinite && x > 0)
        .fold(0.0, math.max);
    final chart = Rect.fromLTRB(
        rect.left + 22, rect.top + 3, rect.right, rect.bottom - 11);
    final dx = chart.width / columns;
    final dy = chart.height / matrix.length;
    const weekdays = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
    for (final (rowIndex, row) in matrix.indexed) {
      final y = chart.top + rowIndex * dy;
      if (matrix.length == 7) {
        _label(canvas, weekdays[rowIndex], Offset(rect.left, y + dy / 2),
            maxWidth: 22);
      }
      for (final (column, value) in row.indexed) {
        final ratio = maximum > 0 && value.isFinite
            ? (value / maximum).clamp(0.0, 1.0)
            : 0.0;
        final block = Rect.fromLTWH(chart.left + column * dx + 1, y + 1,
            math.max(1, dx - 2), math.max(1, dy - 2));
        final shade = ratio == 0
            ? theme.surfaceContainerHighest
            : Color.lerp(theme.surfaceContainerHighest, accent,
                .21 + .79 * math.sqrt(ratio))!;
        canvas.drawRRect(
            RRect.fromRectAndRadius(block, const Radius.circular(3)),
            _ink(shade));
        final start = data.calendarStart;
        final day = start == null
            ? null
            : DateTime(
                start.year, start.month, start.day + column * 7 + rowIndex);
        final period = data.period;
        if (day != null &&
            period != null &&
            (day.isBefore(period.start) || day.isAfter(period.end))) {
          continue;
        }
        if (value.isFinite) {
          _region(
              block,
              () => _details(
                    day == null ? _labelAt(column) : date.format(day),
                    null,
                    [(_seriesLabel(0, 'Movimento'), value)],
                  ));
        }
      }
    }
    _xLabels(canvas, chart, data.labels, columns);
    return true;
  }

  bool _treemap(Canvas canvas, Rect rect, List<DashboardSlice> input) {
    if (input.isEmpty) return false;
    final sorted = input.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = sorted.fold(0.0, (a, b) => a + b.value);
    final areas = [
      for (final slice in sorted) rect.width * rect.height * slice.value / total
    ];
    final blocks = _treemapRects(rect, areas);
    for (final (index, block) in blocks.indexed) {
      if (block.width < 1 || block.height < 1) continue;
      final tile =
          block.deflate(math.min(1, math.min(block.width, block.height) / 4));
      final slice = sorted[index];
      final color = _sliceColor(slice, index);
      _region(
          tile,
          () => _details(slice.label, _periodText, [('Valor', slice.value)],
              extra: ['Participação  ${_percent(slice.value / total)}']));
      canvas.drawRRect(
          RRect.fromRectAndRadius(tile, const Radius.circular(4)), _ink(color));
      if (tile.width > 44 && tile.height > 22) {
        final readable =
            color.computeLuminance() > .43 ? Colors.black : Colors.white;
        _label(canvas, sorted[index].label, tile.center,
            color: readable,
            centered: true,
            maxWidth: tile.width - 7,
            bold: true);
      }
    }
    return true;
  }

  bool _radar(Canvas canvas, Rect rect, List<double> values) {
    if (values.length < 3) return false;
    final count = math.min(values.length, 8);
    final maximum = [...values.take(count), ...data.comparison.take(count)]
        .where((v) => v.isFinite)
        .fold(0.0, math.max);
    if (maximum == 0) return false;
    final radius = math.min(rect.width * .36, rect.height * .37);
    Offset point(int index, double fraction) {
      final angle = math.pi * 2 * index / count - math.pi / 2;
      return rect.center +
          Offset(math.cos(angle), math.sin(angle)) * radius * fraction;
    }

    for (var i = 1; i <= 4; i++) {
      final ring = Path()
        ..addPolygon([
          for (var index = 0; index < count; index++) point(index, i / 4),
        ], true);
      canvas.drawPath(ring, _stroke(grid));
    }
    for (var i = 0; i < count; i++) {
      canvas.drawLine(rect.center, point(i, 1), _ink(grid));
      if (i < data.labels.length) {
        _label(canvas, data.labels[i], point(i, 1.28),
            centered: true, maxWidth: math.min(100, rect.width * .34));
      }
    }
    void overlay(List<double> values, Color color) {
      if (values.length < count) return;
      final path = Path()
        ..addPolygon([
          for (var i = 0; i < count; i++)
            point(i,
                values[i].isFinite ? (values[i] / maximum).clamp(0.0, 1.0) : 0),
        ], true);
      canvas.drawPath(path, _ink(color.withOpacity(.19)));
      canvas.drawPath(path, _stroke(color, width: 1.8));
    }

    overlay(data.comparison, theme.tertiary);
    overlay(values, accent);
    for (var i = 0; i < count; i++) {
      final value = values[i];
      String describe() => _details(_labelAt(i), _periodText, [
            (_seriesLabel(0, 'Valor'), value),
            if (i < data.comparison.length)
              (_seriesLabel(1, 'Referência'), data.comparison[i]),
          ]);
      _point(point(i, (value / maximum).clamp(0.0, 1.0)), describe);
      if (i < data.comparison.length && data.comparison[i].isFinite) {
        _point(
            point(i, (data.comparison[i] / maximum).clamp(0.0, 1.0)), describe);
      }
      _point(point(i, 1.28), describe);
    }
    return true;
  }

  bool _funnel(Canvas canvas, Rect rect, List<double> input) {
    final count = math.min(8, input.length);
    final values =
        input.take(count).map((value) => math.max(0.0, value)).toList();
    final maximum = values.fold(0.0, math.max);
    if (maximum == 0) return false;
    final stripe = rect.height / count;
    for (final (index, value) in values.indexed) {
      final top = value / maximum * rect.width * .9;
      final end = (index + 1 < count ? values[index + 1] : value) /
          maximum *
          rect.width *
          .9;
      final y = rect.top + index * stripe;
      final path = Path()
        ..addPolygon([
          Offset(rect.center.dx - top / 2, y + 2),
          Offset(rect.center.dx + top / 2, y + 2),
          Offset(rect.center.dx + end / 2, y + stripe - 2),
          Offset(rect.center.dx - end / 2, y + stripe - 2),
        ], true);
      final color = Color.lerp(accent, theme.surface, index * .40 / count)!;
      canvas.drawPath(path, _ink(color));
      final label = _labelAt(index);
      final center = Offset(rect.center.dx, y + stripe / 2);
      _marks.add(_PlotMark(
        () => _details(
            label, _periodText, [(_seriesLabel(0, 'Lançamentos'), value)],
            extra: ['Participação  ${_percent(value / maximum)}']),
        (position) => path.contains(position) ? 0 : null,
        center,
      ));
      final readable =
          color.computeLuminance() > .43 ? Colors.black : Colors.white;
      _label(canvas, label ?? number.format(value), center,
          centered: true,
          maxWidth: math.min(top, end) - 5,
          color: readable,
          bold: true);
    }
    return true;
  }

  bool _scatter(Canvas canvas, Rect rect, List<DashboardDatum> input) {
    final points = input.where((p) => p.x.isFinite && p.y.isFinite).toList();
    if (points.isEmpty) return false;
    final xExtent = _range(points.map((point) => point.x));
    final yExtent = _range(points.map((point) => point.y));
    final axis = _Axis(rect, yExtent.min, yExtent.max);
    final span = xExtent.max - xExtent.min;
    _axis(canvas, axis);
    if (span == 0) {
      _label(canvas, number.format(xExtent.min),
          rect.bottomCenter.translate(0, 10),
          maxWidth: rect.width, centered: true);
    } else {
      for (var i = 0; i < 4; i++) {
        final x = rect.left + rect.width * i / 3;
        canvas.drawLine(
            Offset(x, rect.top), Offset(x, rect.bottom), _ink(grid));
        _label(canvas, number.format(xExtent.min + span * i / 3),
            Offset(x, rect.bottom + 10),
            maxWidth: rect.width / 4, centered: true);
      }
    }
    for (final point in points) {
      final x = span == 0
          ? rect.center.dx
          : rect.left + (point.x - xExtent.min) / span * rect.width;
      final center = Offset(x, axis.y(point.y));
      _point(
          center,
          () => _details(
                point.date == null ? point.label : date.format(point.date!),
                null,
                [
                  (_labelAt(0) ?? 'Horizontal', point.x),
                  (_labelAt(1) ?? 'Vertical', point.y)
                ],
              ));
      canvas.drawCircle(center, 3.0, _ink(accent.withOpacity(.76)));
    }
    return true;
  }

  double? _progress(List<double> values) {
    final target = data.target;
    if (values.isEmpty || target == null || target <= 0 || !target.isFinite)
      return null;
    final ratio = values.first / target;
    return ratio.isFinite ? ratio : null;
  }

  String _progressDetails(List<double> values, double ratio) => _details(
        _labelAt(0),
        data.planPeriods.isEmpty
            ? _periodText
            : _rangeText(data.planPeriods.first),
        [
          (_seriesLabel(0, 'Realizado'), values.first),
          (_seriesLabel(1, 'Meta'), data.target!),
        ],
        extra: ['Progresso  ${_percent(ratio)}'],
      );

  bool _bullet(Canvas canvas, Rect rect, List<double> values) {
    final ratio = _progress(values);
    if (ratio == null) return false;
    final span = math.max(1.10, ratio);
    final y = rect.center.dy;
    final width = rect.width - 20;
    final left = rect.left + 10;
    final bar = Rect.fromLTWH(left, y - 11, width, 22);
    _region(bar.inflate(8), () => _progressDetails(values, ratio));
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(4)),
        _ink(theme.surfaceContainerHighest));
    canvas.drawRect(Rect.fromLTWH(left, y - 11, width * .75 / span, 22),
        _ink(theme.outlineVariant));
    canvas.drawRect(
        Rect.fromLTWH(left, y - 5, width * ratio.clamp(0.0, span) / span, 10),
        _ink(accent));
    final marker = left + width / span;
    canvas.drawLine(Offset(marker, y - 14), Offset(marker, y + 14),
        _ink(theme.onSurface, width: 2));
    _label(canvas, 'Meta', Offset(marker, y + 24),
        centered: true, maxWidth: 45);
    _label(canvas, _progressLabel(ratio), Offset(rect.center.dx, y - 27),
        centered: true,
        maxWidth: rect.width,
        fontSize: 18,
        bold: true,
        color: theme.onSurface);
    return true;
  }

  bool _gauge(Canvas canvas, Rect rect, List<double> values) {
    final ratio = _progress(values);
    if (ratio == null) return false;
    final radius = math.min(rect.width * .39, rect.height * .66);
    final center = Offset(rect.center.dx, rect.center.dy + radius * .32);
    final ring = Rect.fromCircle(center: center, radius: radius);
    final thickness = (radius * .20).clamp(6.0, 18.0);
    _region(
      Rect.fromLTRB(ring.left, ring.top, ring.right, center.dy + 42)
          .inflate(thickness / 2),
      () => _progressDetails(values, ratio),
      anchor: center,
    );
    final portion = ratio.clamp(0.0, 1.0);
    canvas.drawArc(ring, math.pi, math.pi, false,
        _stroke(theme.surfaceContainerHighest, width: thickness));
    if (portion > 0) {
      canvas.drawArc(ring, math.pi, math.pi * portion, false,
          _stroke(accent, width: thickness));
    }
    final angle = math.pi + math.pi * portion;
    canvas.drawLine(
        center,
        center + Offset(math.cos(angle), math.sin(angle)) * radius * .80,
        _ink(theme.onSurface, width: 2));
    canvas.drawCircle(center, 3.5, _ink(theme.onSurface));
    _label(canvas, _progressLabel(ratio), center.translate(0, 27),
        centered: true,
        maxWidth: rect.width,
        fontSize: 18,
        bold: true,
        color: theme.onSurface);
    return true;
  }

  bool _filledCircle(Canvas canvas, Rect rect, List<double> values) {
    final ratio = _progress(values);
    if (ratio == null) return false;
    final radius = math.min(rect.width, rect.height) * .43;
    final circle = Rect.fromCircle(center: rect.center, radius: radius);
    _point(rect.center, () => _progressDetails(values, ratio), radius: radius);
    canvas.drawCircle(rect.center, radius, _ink(theme.surfaceContainerHighest));
    canvas.save();
    canvas.clipPath(Path()..addOval(circle));
    final fraction = ratio.clamp(0.0, 1.0);
    canvas.drawRect(
      Rect.fromLTRB(circle.left, circle.bottom - fraction * circle.height,
          circle.right, circle.bottom),
      _ink(accent.withOpacity(.83)),
    );
    canvas.restore();
    canvas.drawCircle(rect.center, radius, _stroke(grid));
    final textColor = fraction > .54
        ? (accent.computeLuminance() > .44 ? Colors.black : Colors.white)
        : theme.onSurface;
    _label(canvas, _progressLabel(ratio), rect.center,
        centered: true,
        maxWidth: radius * 1.65,
        fontSize: 17,
        bold: true,
        color: textColor);
    return true;
  }

  String _progressLabel(double ratio) => (ratio * 100).toStringAsFixed(0) + '%';
}

({double min, double max}) _range(Iterable<double> values,
    {double pad = .06, bool pinZero = false}) {
  var minimum = double.infinity;
  var maximum = double.negativeInfinity;
  for (final value in values.where((value) => value.isFinite)) {
    minimum = math.min(minimum, value);
    maximum = math.max(maximum, value);
  }
  if (!minimum.isFinite || !maximum.isFinite) return (min: 0, max: 1);
  final padding = (maximum - minimum) * pad;
  return (
    min: pinZero && minimum == 0 ? 0 : minimum - padding,
    max: pinZero && maximum == 0 ? 0 : maximum + padding,
  );
}

List<DashboardOhlc> dashboardHeikinAshi(List<DashboardOhlc> periods) {
  final averaged = <DashboardOhlc>[];
  for (final period in periods) {
    final close = (period.open + period.high + period.low + period.close) / 4;
    final previous = averaged.lastOrNull;
    final open = previous == null
        ? (period.open + period.close) / 2
        : (previous.open + previous.close) / 2;
    averaged.add(DashboardOhlc(
      open,
      math.max(period.high, math.max(open, close)),
      math.min(period.low, math.min(open, close)),
      close,
    ));
  }
  return averaged;
}

/// Builds fixed-size bricks from closing values with a two-box reversal.
List<DashboardOhlc> dashboardRenko(List<double> prices, double step) =>
    _renkoByPeriod(prices, step).map((brick) => brick.$2).toList();

List<(int, DashboardOhlc)> _renkoByPeriod(List<double> prices, double step) {
  if (!step.isFinite || step <= 0) return const [];
  final finite = prices.indexed.where((price) => price.$2.isFinite);
  if (finite.isEmpty) return const [];

  const visibleBricks = 120;
  var closing = finite.first.$2;
  var direction = 0;
  final result = <(int, DashboardOhlc)>[];
  for (final (index, price) in finite.skip(1)) {
    final distance = (price - closing) / step;
    if (!distance.isFinite || distance.abs() > 1e12) continue;
    final boxes = (distance.abs() + 1e-9).floor();
    final nextDirection = distance < 0 ? -1 : 1;
    final reversal = direction != 0 && direction != nextDirection;
    if (boxes < (reversal ? 2 : 1)) continue;

    final count = boxes - (reversal ? 1 : 0);
    if (reversal) closing += nextDirection * step;
    final skipped = math.max(0, count - visibleBricks);
    closing += nextDirection * skipped * step;
    for (var i = skipped; i < count; i++) {
      final open = closing;
      closing += nextDirection * step;
      result.add((
        index,
        DashboardOhlc(
          open,
          math.max(open, closing),
          math.min(open, closing),
          closing,
        )
      ));
    }
    direction = nextDirection;
    if (result.length > visibleBricks) {
      result.removeRange(0, result.length - visibleBricks);
    }
  }
  return result;
}

typedef DashboardPointColumn = ({bool rising, int first, int last});

typedef _PointFigureRun = ({int min, int max, int index});

/// Each column extends in one direction until the close reverses by [reversal] boxes.
List<DashboardPointColumn> dashboardPointFigure(
  List<double> prices,
  double step,
  int reversal,
) =>
    _pointFigureByPeriod(prices, step, reversal)
        .map((entry) => entry.$1)
        .toList();

List<(DashboardPointColumn, List<_PointFigureRun>)> _pointFigureByPeriod(
  List<double> prices,
  double step,
  int reversal,
) {
  if (!step.isFinite || step <= 0 || reversal < 1) return const [];
  final levels = prices.indexed
      .map((price) => (price.$1, price.$2 / step))
      .where((entry) => entry.$2.isFinite && entry.$2.abs() <= 1e12);
  if (levels.isEmpty) return const [];

  final result = <(DashboardPointColumn, List<_PointFigureRun>)>[];
  final (anchorIndex, anchorLevel) = levels.first;
  final anchor = anchorLevel.floor();
  var runs = <_PointFigureRun>[];
  DashboardPointColumn? current;
  void record(int first, int last, int index) => runs.add(
      (min: math.min(first, last), max: math.max(first, last), index: index));

  for (final (index, level) in levels.skip(1)) {
    final high = (level + 1e-9).floor();
    final low = (level - 1e-9).ceil();
    final column = current;
    if (column == null) {
      if (high > anchor) {
        current = (rising: true, first: anchor, last: high);
      } else if (low < anchor) {
        current = (rising: false, first: anchor, last: low);
      }
      if (current != null) {
        record(anchor, anchor, anchorIndex);
        record(anchor + (current.rising ? 1 : -1), current.last, index);
      }
    } else if (column.rising && high > column.last) {
      current = (rising: true, first: column.first, last: high);
      record(column.last + 1, high, index);
    } else if (!column.rising && low < column.last) {
      current = (rising: false, first: column.first, last: low);
      record(column.last - 1, low, index);
    } else if (column.rising && low <= column.last - reversal) {
      result.add((column, runs));
      runs = [];
      current = (rising: false, first: column.last - 1, last: low);
      record(current.first, current.last, index);
    } else if (!column.rising && high >= column.last + reversal) {
      result.add((column, runs));
      runs = [];
      current = (rising: true, first: column.last + 1, last: high);
      record(current.first, current.last, index);
    }
  }
  if (current != null) result.add((current, runs));
  return result;
}

typedef DashboardBoxStats = ({
  double low,
  double q1,
  double median,
  double q3,
  double high,
  List<double> outliers,
});

/// Tukey whiskers extend to the furthest samples within 1.5 × IQR.
DashboardBoxStats dashboardBoxPlot(List<double> samples) {
  final sorted = samples.where((value) => value.isFinite).toList()..sort();
  if (sorted.isEmpty) {
    return (low: 0, q1: 0, median: 0, q3: 0, high: 0, outliers: const []);
  }
  double percentile(double part) {
    final index = (sorted.length - 1) * part;
    final start = index.floor();
    return sorted[start] +
        (sorted[index.ceil()] - sorted[start]) * (index - start);
  }

  final q1 = percentile(.25);
  final q3 = percentile(.75);
  final margin = (q3 - q1) * 1.5;
  final low = sorted.indexWhere((value) => value >= q1 - margin);
  final high = sorted.lastIndexWhere((value) => value <= q3 + margin);
  return (
    low: sorted[low],
    q1: q1,
    median: percentile(.5),
    q3: q3,
    high: sorted[high],
    outliers: [...sorted.take(low), ...sorted.skip(high + 1)],
  );
}

List<Rect> _treemapRects(Rect bounds, List<double> areas) {
  final result = <Rect>[];
  var remaining = bounds;
  var index = 0;
  while (index < areas.length && remaining.width > 0 && remaining.height > 0) {
    final vertical = remaining.width >= remaining.height;
    final side = vertical ? remaining.height : remaining.width;
    var rowArea = areas[index];
    final first = areas[index];
    var count = 1;

    double aspectRatio(double sum, double smallest) {
      final sideSquared = side * side;
      return math.max(sideSquared * first / (sum * sum),
          sum * sum / (sideSquared * smallest));
    }

    while (index + count < areas.length) {
      final next = areas[index + count];
      if (aspectRatio(rowArea + next, next) >
          aspectRatio(rowArea, areas[index + count - 1])) {
        break;
      }
      rowArea += next;
      count++;
    }

    final thickness = rowArea / side;
    var offset = 0.0;
    for (final area in areas.getRange(index, index + count)) {
      final length = area / thickness;
      result.add(vertical
          ? Rect.fromLTWH(
              remaining.left, remaining.top + offset, thickness, length)
          : Rect.fromLTWH(
              remaining.left + offset, remaining.top, length, thickness));
      offset += length;
    }
    remaining = vertical
        ? Rect.fromLTRB(remaining.left + thickness, remaining.top,
            remaining.right, remaining.bottom)
        : Rect.fromLTRB(remaining.left, remaining.top + thickness,
            remaining.right, remaining.bottom);
    index += count;
  }
  return result;
}
