import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class DashboardCardRow extends MultiChildRenderObjectWidget {
  static const cardMargin = EdgeInsetsDirectional.fromSTEB(8, 4, 8, 12);

  DashboardCardRow({
    super.key,
    required Widget first,
    required Widget second,
    this.previewIndex,
    required this.minimumPreviewHeight,
    required this.maximumPreviewHeight,
  }) : super(children: [first, second]);

  final int? previewIndex;
  final double minimumPreviewHeight;
  final double maximumPreviewHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCardRow(
      previewIndex,
      minimumPreviewHeight,
      maximumPreviewHeight,
      Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, _RenderCardRow renderObject) {
    renderObject.configure(previewIndex, minimumPreviewHeight,
        maximumPreviewHeight, Directionality.of(context));
  }
}

class _CardOffset extends ContainerBoxParentData<RenderBox> {}

class _RenderCardRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _CardOffset>,
        RenderBoxContainerDefaultsMixin<RenderBox, _CardOffset> {
  _RenderCardRow(this._preview, this._minimum, this._maximum, this._direction);

  int? _preview;
  double _minimum;
  double _maximum;
  TextDirection _direction;

  void configure(
      int? preview, double minimum, double maximum, TextDirection direction) {
    if (_preview == preview &&
        _minimum == minimum &&
        _maximum == maximum &&
        _direction == direction) return;
    _preview = preview;
    _minimum = minimum;
    _maximum = maximum;
    _direction = direction;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CardOffset) child.parentData = _CardOffset();
  }

  @override
  void performLayout() {
    final first = firstChild!;
    final second = lastChild!;
    const gap = 6.0;
    final width = (constraints.maxWidth - gap).clamp(0.0, double.infinity) / 2;
    final column = BoxConstraints.tightFor(width: width);
    if (_preview != null) {
      final preview = _preview == 0 ? first : second;
      final peer = _preview == 0 ? second : first;
      peer.layout(column, parentUsesSize: true);
      final previewHeight = peer.size.height.clamp(_minimum, _maximum);
      preview.layout(column.tighten(height: previewHeight),
          parentUsesSize: true);
      if (peer.size.height < previewHeight) {
        // Card content can grow when its ledger query returns.
        peer.layout(column.copyWith(minHeight: previewHeight),
            parentUsesSize: true);
      }
    } else {
      first.layout(column, parentUsesSize: true);
      second.layout(column, parentUsesSize: true);
      if (first.size.height < second.size.height) {
        first.layout(column.copyWith(minHeight: second.size.height),
            parentUsesSize: true);
      } else if (second.size.height < first.size.height) {
        second.layout(column.copyWith(minHeight: first.size.height),
            parentUsesSize: true);
      }
    }
    final rtl = _direction == TextDirection.rtl;
    (first.parentData! as _CardOffset).offset =
        Offset(rtl ? width + gap : 0, 0);
    (second.parentData! as _CardOffset).offset =
        Offset(rtl ? 0 : width + gap, 0);
    size = constraints.constrain(Size(
        constraints.maxWidth,
        first.size.height > second.size.height
            ? first.size.height
            : second.size.height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
