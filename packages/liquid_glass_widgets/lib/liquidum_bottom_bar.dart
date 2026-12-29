// Liquidum 1.1.0, lib/src/tab_bar/tab_bar.dart (MIT), adapted to Kyant surfaces.
part of 'kyant_backdrop.dart';

class _LiquidumBottomBar extends StatefulWidget {
  const _LiquidumBottomBar({
    required this.control,
    required this.size,
    required this.platter,
    required this.thumb,
    required this.rtl,
  });

  final KyantControl control;
  final Size size;
  final Widget platter;
  final Widget Function(double progress, bool dark) thumb;
  final bool rtl;

  @override
  State<_LiquidumBottomBar> createState() => _LiquidumBottomBarState();
}

class _LiquidumBottomBarState extends State<_LiquidumBottomBar>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  late final _model =
      GlassTabBarPhysics(count: _count, selectedIndex: _selected)
        ..layout(widget.size, _count);
  final _frame = ValueNotifier<int>(0);
  int? _pointer;

  GlassTabBar get _bar => widget.control.tabs!;
  int get _count => _bar.tabs.length;
  int _slot(int i) => widget.rtl ? _count - i - 1 : i;
  int get _selected => _slot(widget.control.index);

  void _wake() {
    if (!_ticker.isActive) _ticker.start();
  }

  void _tick(Duration _) {
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (!_model.tick(now.inMicroseconds / 1e6)) _ticker.stop();
    _frame.value++;
  }

  @override
  void didUpdateWidget(_LiquidumBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.size != oldWidget.size ||
        _count != oldWidget.control.tabs!.tabs.length) {
      _model.layout(widget.size, _count);
    }
    if (_model.selectedIndex != _selected && _pointer == null) {
      _model.select(_selected);
      _wake();
    }
  }

  void _handlePointer(PointerEvent event) {
    final time = event.timeStamp.inMicroseconds / 1e6;
    switch (event) {
      case PointerDownEvent():
        if (_pointer != null) return;
        _pointer = event.pointer;
        _model.pointerDown(event.localPosition, time: time);
      case PointerMoveEvent():
        if (_pointer != event.pointer) return;
        _model.pointerMove(event.localPosition, time: time);
      case PointerUpEvent():
        if (_pointer != event.pointer) return;
        _pointer = null;
        final slot = _model.pointerUp(time: time);
        widget.control.select?.call(_slot(slot));
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              _pointer == null &&
              _model.selectedIndex != _selected) {
            _model.select(_selected);
            _wake();
          }
        });
      case PointerCancelEvent():
        if (_pointer != event.pointer) return;
        _pointer = null;
        _model.pointerCancel(time: time);
      default:
        return;
    }
    _wake();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Widget _item(int i) {
    final tab = _bar.tabs[i];
    final selected = i == widget.control.index;
    final icon = selected ? tab.activeIcon ?? tab.icon : tab.icon;
    final center = _model.tabCenter(_slot(i));
    return Positioned(
      left: center - _model.pillWidth / 2,
      width: _model.pillWidth,
      top: _model.padding.top,
      height: _model.pillHeight,
      child: Semantics(
        button: true,
        selected: selected,
        container: true,
        onTap: () => widget.control.select?.call(i),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) icon,
            if (tab.label != null) ...[
              if (icon != null) SizedBox(height: _bar.iconLabelSpacing),
              Text(tab.label!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: selected
                      ? _bar.selectedLabelStyle
                      : _bar.unselectedLabelStyle),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _handlePointer,
      onPointerMove: _handlePointer,
      onPointerUp: _handlePointer,
      onPointerCancel: _handlePointer,
      child: AnimatedBuilder(
        animation: _frame,
        child: Stack(clipBehavior: Clip.none, children: [
          for (var i = 0; i < _count; i++) _item(i),
        ]),
        builder: (_, items) {
          final lens = _model.lensRect;
          final transform = _model.platterTransform;
          return Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              Transform(transform: transform, child: widget.platter),
              if (_model.glowCenter != null && _model.glowAlpha >= 1 / 512)
                IgnorePointer(
                  child: CustomPaint(
                    key: const ValueKey('tab-press-highlight'),
                    painter: _PlatterGlow(
                      _model.platterRect,
                      _model.glowCenter!,
                      _model.glowSize / 2,
                      _model.glowSigma,
                      _model.glowAlpha,
                    ),
                  ),
                ),
              Transform(transform: transform, child: items),
              Positioned.fromRect(
                rect: lens,
                child: IgnorePointer(
                  child: SizedBox.expand(
                    key: const ValueKey('tab-selection-lens'),
                    child: widget.thumb(_model.liftProgress, dark),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PlatterGlow extends CustomPainter {
  const _PlatterGlow(
      this.bar, this.center, this.radius, this.sigma, this.alpha);
  final Rect bar;
  final Offset center;
  final double radius, sigma, alpha;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRRect(
        RRect.fromRectAndRadius(bar, Radius.circular(bar.shortestSide / 2)));
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlatterGlow old) =>
      old.center != center ||
      old.bar != bar ||
      old.radius != radius ||
      old.sigma != sigma ||
      old.alpha != alpha;
}
