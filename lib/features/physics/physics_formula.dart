import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_math_fork/flutter_math.dart';

class PhysicsFormula extends StatefulWidget {
  const PhysicsFormula(
    this.expression, {
    super.key,
    this.mathStyle = MathStyle.display,
    this.textStyle,
    this.onErrorFallback,
    this.wrap = true,
  });
  final String expression;
  final MathStyle mathStyle;
  final TextStyle? textStyle;
  final OnErrorFallback? onErrorFallback;
  final bool wrap;
  @override
  State<PhysicsFormula> createState() => _PhysicsFormulaState();
}

class _PhysicsFormulaState extends State<PhysicsFormula> {
  Math? _dynamic;
  List<Math>? _dynamicParts;
  TextStyle? _dynamicStyle;

  @override
  void didUpdateWidget(PhysicsFormula oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expression != widget.expression ||
        oldWidget.mathStyle != widget.mathStyle) {
      _dynamic = null;
      _dynamicParts = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.textStyle);
    final size = MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14);
    if (_dynamic == null || _dynamicStyle != style) {
      _dynamicStyle = style;
      _dynamic = Math.tex(
        widget.expression,
        mathStyle: widget.mathStyle,
        textStyle: style,
        onErrorFallback:
            widget.onErrorFallback ??
            (_) => Text(widget.expression, style: style),
      );
      _dynamicParts = _dynamic!.texBreak().parts;
    }
    if (!widget.wrap) return _dynamic!;
    return _FormulaFlow(
      spacing: size * .12,
      runSpacing: size * .3,
      hasWhole: false,
      children: _dynamicParts!,
    );
  }
}

class _FormulaFlow extends MultiChildRenderObjectWidget {
  const _FormulaFlow({
    required this.spacing,
    required this.runSpacing,
    this.hasWhole = true,
    required super.children,
  });
  final double spacing;
  final double runSpacing;
  final bool hasWhole;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFormulaFlow(spacing, runSpacing, hasWhole);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderFormulaFlow renderObject,
  ) {
    renderObject.setSpacing(spacing, runSpacing, hasWhole);
  }
}

class _FormulaFlowData extends ContainerBoxParentData<RenderBox> {
  double scale = 1;
  bool visible = false;
}

class _RenderFormulaFlow extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _FormulaFlowData> {
  _RenderFormulaFlow(this._spacing, this._runSpacing, this._hasWhole);
  double _spacing;
  double _runSpacing;
  bool _hasWhole;
  double? _firstBaseline;

  Iterable<RenderBox> getChildrenAsList() sync* {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      yield child;
    }
  }

  void setSpacing(double spacing, double runSpacing, bool hasWhole) {
    if (_spacing == spacing &&
        _runSpacing == runSpacing &&
        _hasWhole == hasWhole) {
      return;
    }
    _spacing = spacing;
    _runSpacing = runSpacing;
    _hasWhole = hasWhole;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FormulaFlowData) {
      child.parentData = _FormulaFlowData();
    }
  }

  Size _measure(BoxConstraints bounds, {required bool dry}) {
    final whole = firstChild;
    if (whole == null) return bounds.smallest;
    const natural = BoxConstraints();
    Size measure(RenderBox child) {
      if (dry) return child.getDryLayout(natural);
      child.layout(natural, parentUsesSize: true);
      return child.size;
    }

    double baseline(RenderBox child, Size size) =>
        (dry
            ? child.getDryBaseline(natural, TextBaseline.alphabetic)
            : child.getDistanceToBaseline(TextBaseline.alphabetic)) ??
        size.height;
    if (!dry) {
      for (final child in getChildrenAsList()) {
        (child.parentData! as _FormulaFlowData).visible = false;
      }
    }
    final wholeSize = measure(whole);
    final limit = bounds.maxWidth;
    if (_hasWhole &&
        (!limit.isFinite ||
            wholeSize.width <= limit ||
            childAfter(whole) == null)) {
      final scale = wholeSize.width > limit && wholeSize.width > 0
          ? limit / wholeSize.width
          : 1.0;
      if (!dry) {
        final data = whole.parentData! as _FormulaFlowData;
        data
          ..visible = true
          ..scale = scale
          ..offset = Offset.zero;
        _firstBaseline = baseline(whole, wholeSize) * scale;
      }
      return bounds.constrain(wholeSize * scale);
    }
    var top = 0.0;
    var width = 0.0;
    var runWidth = 0.0;
    var ascent = 0.0;
    var descent = 0.0;
    final run = <(RenderBox, double, double, double)>[];
    void finishRun() {
      if (run.isEmpty) return;
      if (!dry) {
        _firstBaseline ??= top + ascent;
        for (final (child, x, childBaseline, scale) in run) {
          final data = child.parentData! as _FormulaFlowData;
          data
            ..visible = true
            ..scale = scale
            ..offset = Offset(x, top + ascent - childBaseline);
        }
      }
      width = math.max(width, runWidth);
      top += ascent + descent + _runSpacing;
      run.clear();
      runWidth = ascent = descent = 0;
    }

    if (!dry) _firstBaseline = null;
    for (
      var child = _hasWhole ? childAfter(whole) : whole;
      child != null;
      child = childAfter(child)
    ) {
      final naturalSize = measure(child);
      final scale = naturalSize.width > limit && naturalSize.width > 0
          ? limit / naturalSize.width
          : 1.0;
      final childSize = naturalSize * scale;
      final childBaseline = baseline(child, naturalSize) * scale;
      final gap = run.isEmpty ? 0.0 : _spacing;
      if (run.isNotEmpty && runWidth + gap + childSize.width > limit) {
        finishRun();
      }
      final x = runWidth + (run.isEmpty ? 0.0 : _spacing);
      run.add((child, x, childBaseline, scale));
      runWidth = x + childSize.width;
      ascent = math.max(ascent, childBaseline);
      descent = math.max(descent, childSize.height - childBaseline);
    }
    finishRun();
    return bounds.constrain(Size(width, math.max(0, top - _runSpacing)));
  }

  @override
  void performLayout() => size = _measure(constraints, dry: false);

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _measure(constraints, dry: true);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _firstBaseline;

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final child = firstChild;
    if (child == null) return null;
    const natural = BoxConstraints();
    final childSize = child.getDryLayout(natural);
    if (childSize.width <= constraints.maxWidth) {
      return child.getDryBaseline(natural, baseline);
    }
    // A wrapped equation reports the first run's baseline after actual layout.
    return null;
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      firstChild?.getMaxIntrinsicWidth(height) ?? 0;

  @override
  double computeMinIntrinsicHeight(double width) =>
      computeDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    for (final child in getChildrenAsList()) {
      if ((child.parentData! as _FormulaFlowData).visible) visitor(child);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in getChildrenAsList()) {
      final data = child.parentData! as _FormulaFlowData;
      if (!data.visible) continue;
      context.pushTransform(
        needsCompositing,
        offset + data.offset,
        Matrix4.diagonal3Values(data.scale, data.scale, 1),
        (context, offset) => context.paintChild(child, offset),
      );
    }
  }
}
