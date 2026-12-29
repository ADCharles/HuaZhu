import 'package:flutter/material.dart';

class EcjtuFlatRectangle extends BoxDecoration {
  EcjtuFlatRectangle({
    required Color color,
    required this.radius,
  }) : super(
         color: color,
         borderRadius: BorderRadius.circular(radius),
       );

  final double radius;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) {
    // The overlapping fills below must be opaque.
    if (color!.a != 1) return super.createBoxPainter(onChanged);
    return _FlatPainter(color!, radius);
  }
}

class _FlatPainter extends BoxPainter {
  _FlatPainter(this.color, this.radius);

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final rect = offset & configuration.size!;
    if (rect.isEmpty) return;
    final r = radius.clamp(0.0, rect.shortestSide / 2);
    final inner = rect.deflate(r);
    final paint = Paint()..color = color;

    // Resolve the straight edges on the final pixel grid, even inside a
    // composited scrolling layer. Only the four corners need antialiasing.
    canvas.save();
    canvas.clipRect(rect, doAntiAlias: false);
    for (final center in [
      inner.topLeft,
      inner.topRight,
      inner.bottomLeft,
      inner.bottomRight,
    ]) {
      canvas.drawCircle(center, r, paint);
    }
    paint.isAntiAlias = false;
    canvas.drawRect(
      Rect.fromLTRB(inner.left, rect.top, inner.right, inner.top),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTRB(inner.left, inner.bottom, inner.right, rect.bottom),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTRB(rect.left, inner.top, rect.right, inner.bottom),
      paint,
    );
    canvas.restore();
  }
}
