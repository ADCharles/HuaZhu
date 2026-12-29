import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

class EcjtuScrollbar extends RawScrollbar {
  const EcjtuScrollbar({
    super.key,
    required super.controller,
    required super.child,
    super.thumbVisibility,
    super.minThumbLength = 44,
    super.fadeDuration = Duration.zero,
    super.interactive,
    super.radius,
    super.thickness,
    super.notificationPredicate,
  });
  @override
  RawScrollbarState<EcjtuScrollbar> createState() => _StableThumb();
}

class _StableThumb extends RawScrollbarState<EcjtuScrollbar> {
  double _pivot = 0, _trackPivot = 0, _range = 0, _travel = 0;
  double _pixels = 0, _viewport = 0;
  AxisDirection? _direction;
  Offset _start = Offset.zero;
  double _dragOrigin = 0, _pointerOrigin = 0;
  bool _dragging = false;
  bool _wheel = false;
  Drag? _drag;
  double _grip = 0, _length = 0, _cursor = 0;

  @override
  bool get showScrollbar =>
      widget.thumbVisibility ??
      (widget.controller != null &&
          switch (defaultTargetPlatform) {
            TargetPlatform.android || TargetPlatform.iOS => false,
            _ => true,
          });

  double _map(double x, double from, double to, double end, double limit) {
    if (x <= 0) return 0;
    if (x >= end) return limit;
    if (x < from) return x * to / from;
    return to + (x - from) * (limit - to) / (end - from);
  }

  double _track(double pixels) =>
      _map(pixels, _pivot, _trackPivot, _range, _travel);

  void _sync(ScrollMetrics m) {
    final range = m.maxScrollExtent;
    final view = m.viewportDimension;
    if (view <= 0 || !range.isFinite || range <= 0 || m.minScrollExtent != 0) {
      return;
    }
    final vertical = m.axis == Axis.vertical;
    final padding = scrollbarPainter.padding;
    final length =
        view -
        (vertical ? padding.vertical : padding.horizontal) -
        2 * widget.mainAxisMargin;
    if (length <= widget.minThumbLength) return;
    final travel =
        length -
        (length * view / (range + view)).clamp(widget.minThumbLength, length);
    final pixels = m.pixels.clamp(0.0, range);
    if (_viewport != view || _direction != m.axisDirection) {
      _pivot = _trackPivot = 0;
    } else if (_range != range) {
      // Preserve the visible leading edge while lazy slivers revise their estimate.
      final reversed = axisDirectionIsReversed(m.axisDirection);
      final old = _track(_wheel && !_dragging ? pixels : _pixels);
      final leading = _dragging
          ? _cursor - _grip.clamp(0.0, length - travel)
          : (reversed ? _travel - old : old);
      final next = reversed ? travel - leading : leading;
      _pivot = pixels;
      _trackPivot = next.clamp(0.0, travel);
      if (pixels == 0 ||
          pixels == range ||
          _trackPivot == 0 ||
          _trackPivot == travel) {
        _pivot = _trackPivot = 0;
      }
    }
    _length = length;
    _viewport = view;
    _direction = m.axisDirection;
    _range = range;
    _travel = travel;
    _pixels = pixels;
    if (travel > 0 && !m.outOfRange) {
      scrollbarPainter.update(
        m.copyWith(pixels: _track(pixels) * range / travel),
        m.axisDirection,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        if (widget.notificationPredicate(n.asScrollUpdate())) _sync(n.metrics);
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (widget.notificationPredicate(n)) _sync(n.metrics);
          return false;
        },
        child: Listener(
          onPointerSignal: (event) {
            if (event is! PointerScrollEvent || _wheel) return;
            _wheel = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => _wheel = false);
          },
          child: super.build(context),
        ),
      ),
    );
  }

  @override
  bool get enableGestures =>
      widget.interactive ?? ScrollbarTheme.of(context).interactive ?? true;

  @override
  void updateScrollbarPainter() {
    super.updateScrollbarPainter();
    final theme = ScrollbarTheme.of(context);
    final states = <WidgetState>{if (_dragging) WidgetState.dragged};
    final color = Theme.of(context).colorScheme.onSurface;
    scrollbarPainter
      ..color =
          theme.thumbColor?.resolve(states) ??
          color.withValues(alpha: _dragging ? 0.56 : 0.32)
      ..thickness = widget.thickness ?? theme.thickness?.resolve(states) ?? 8
      ..radius = widget.radius ?? theme.radius ?? const Radius.circular(8);
  }

  @override
  void handleThumbPressStart(Offset localPosition) {
    super.handleThumbPressStart(localPosition);
    _dragging = true;
    _start = localPosition;
    final position = widget.controller?.positions.singleOrNull;
    if (position != null) {
      _drag = position.drag(
        DragStartDetails(localPosition: localPosition),
        () => _drag = null,
      );
    }
    _dragOrigin = scrollbarPainter.getThumbScrollOffset();
    _pointerOrigin = axisDirectionIsReversed(_direction ?? AxisDirection.down)
        ? _travel - _dragOrigin
        : _dragOrigin;
    final vertical = position?.axis != Axis.horizontal;
    _grip =
        (vertical
            ? localPosition.dy -
                  scrollbarPainter.padding
                      .resolve(Directionality.of(context))
                      .top
            : localPosition.dx -
                  scrollbarPainter.padding
                      .resolve(Directionality.of(context))
                      .left) -
        _pointerOrigin;
    _cursor = _pointerOrigin + _grip;
    updateScrollbarPainter();
  }

  @override
  void handleThumbPressUpdate(Offset localPosition) {
    if (!_dragging || _travel <= 0 || _direction == null) {
      super.handleThumbPressUpdate(localPosition);
      return;
    }
    final vertical = axisDirectionToAxis(_direction!) == Axis.vertical;
    final delta = localPosition - _start;
    _cursor = _pointerOrigin + _grip + (vertical ? delta.dy : delta.dx);
    final visual =
        _pointerOrigin +
        (vertical ? delta.dy : delta.dx) +
        (_grip -
            _grip.clamp(0.0, (_length - _travel).clamp(0.0, double.infinity)));
    final reverse = axisDirectionIsReversed(_direction!);
    final track = reverse ? _travel - visual : visual;
    final pixels = _map(track, _trackPivot, _pivot, _travel, _range);
    final position = widget.controller?.positions.singleOrNull;
    if (_drag == null || position == null) {
      super.handleThumbPressUpdate(localPosition);
      return;
    }
    final distance = (position.pixels - pixels) * (reverse ? -1 : 1);
    _drag!.update(
      DragUpdateDetails(
        delta: vertical ? Offset(0, distance) : Offset(distance, 0),
        primaryDelta: distance,
        localPosition: localPosition,
        globalPosition: (context.findRenderObject() as RenderBox).localToGlobal(
          localPosition,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _drag?.cancel();
    super.dispose();
  }

  @override
  void handleThumbPressEnd(Offset localPosition, Velocity velocity) {
    _dragging = false;
    _drag?.end(DragEndDetails(primaryVelocity: 0));
    _drag = null;
    super.handleThumbPressEnd(localPosition, velocity);
    updateScrollbarPainter();
  }
}
