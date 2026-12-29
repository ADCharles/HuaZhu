import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Aligns packaged font outlines instead of the font's ascent/descent box.
class EcjtuInkCenter extends StatelessWidget {
  const EcjtuInkCenter({
    super.key,
    required Text text,
    required this.inkCenterEm,
  }) : child = text,
       fontSize = null,
       singleLineHeight = null;

  const EcjtuInkCenter.control({
    super.key,
    required this.child,
    required double this.fontSize,
    required this.inkCenterEm,
    required this.singleLineHeight,
  });

  final Widget child;
  final double? fontSize, singleLineHeight;
  final double inkCenterEm;

  @override
  Widget build(BuildContext context) {
    final text = child is Text ? child as Text : null;
    final style = DefaultTextStyle.of(context).style.merge(text?.style);
    final scaler = text?.textScaler ?? MediaQuery.textScalerOf(context);
    final scaledSize = scaler.scale(fontSize ?? style.fontSize!);
    return _InkAlignment(
      baselineToInkCenter: scaledSize * inkCenterEm,
      maxHeight: singleLineHeight == null
          ? null
          : scaledSize * singleLineHeight! + 9,
      child: child,
    );
  }
}

class _InkAlignment extends SingleChildRenderObjectWidget {
  const _InkAlignment({
    required this.baselineToInkCenter,
    required this.maxHeight,
    required super.child,
  });
  final double baselineToInkCenter;
  final double? maxHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderInkAlignment(baselineToInkCenter, maxHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderInkAlignment renderObject,
  ) {
    renderObject
      ..baselineToInkCenter = baselineToInkCenter
      ..maxHeight = maxHeight;
  }
}

class _RenderInkAlignment extends RenderShiftedBox {
  _RenderInkAlignment(this._baselineToInkCenter, this._maxHeight) : super(null);
  double _baselineToInkCenter;
  double? _maxHeight;

  set maxHeight(double? value) {
    if (_maxHeight == value) return;
    _maxHeight = value;
    markNeedsLayout();
  }

  set baselineToInkCenter(double value) {
    if (_baselineToInkCenter == value) return;
    _baselineToInkCenter = value;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      child!.getDryLayout(constraints);

  @override
  void performLayout() {
    child!.layout(constraints, parentUsesSize: true);
    size = child!.size;
    final baseline = child!.getDistanceToBaseline(
      TextBaseline.alphabetic,
      onlyReal: true,
    );
    (child!.parentData! as BoxParentData).offset =
        baseline == null || (_maxHeight != null && size.height > _maxHeight!)
        ? Offset.zero
        : Offset(0, size.height / 2 - baseline + _baselineToInkCenter);
  }
}
