// Copyright 2025 Kyant. Apache-2.0, see assets/licenses/Kyant-Backdrop-Apache-2.0.txt.
// Flutter adaptation of AndroidLiquidGlass 28df770f catalog components and DampedDragAnimation.
import 'dart:async' show Completer, unawaited;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart'
    show Layer, LayerHandle, PaintingContext, RenderProxyBox,
        PlatformViewHitTestBehavior, OffsetLayer, RenderAbstractViewport,
        RenderObject, RenderOffstage, RenderRepaintBoundary, RenderStack,
        StackParentData;
import 'dart:ui' as ui;
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Theme;
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding, Ticker;
import 'src/liquidum/tab_bar_physics.dart';
import 'src/engine/stretch.dart' show LiquidStretch;
import 'liquid_glass_widgets.dart';
import 'src/engine/glass_face_optics.dart' show resolveGlassFaceOptics;
import 'src/engine/rendering/liquid_glass_render_object.dart'
    show LiquidGlassRenderObject;
import 'src/renderer/backdrop_pixels.dart' show equalBackdropPixels;
import 'src/widgets/surfaces/lens_content_warp.dart' show LensContentWarp;
part 'native_backdrop.dart';
part 'control_lens.dart';
part 'liquidum_bottom_bar.dart';

enum _Part { tab, toggle, slider, button }

class KyantControl extends StatefulWidget {
  const KyantControl.tabs(this.tabs, this.index, this.select)
      : chrome = false, menu = false, onSlide = null, sliderPressed = null,
        part = _Part.tab,
        value = 0,
        active = null,
        inactive = null,
        child = null,
        tap = null,
        settings = null;
  const KyantControl.toggle(this.value, this.select, this.active, this.inactive, [this.settings])
      : chrome = false, menu = false, onSlide = null, sliderPressed = null,
        part = _Part.toggle,
        tabs = null,
        index = 0,
        child = null,
        tap = null;
  const KyantControl.slider(this.value, this.active, this.inactive,
      {this.onSlide, this.sliderPressed})
      : chrome = false, menu = false, part = _Part.slider,
        tabs = null,
        index = 0,
        child = null,
        tap = null,
        select = null,
        settings = null;
  final bool menu, chrome;
  const KyantControl.button(this.settings, this.tap, this.child, {this.menu = false, this.chrome = false})
      : onSlide = null, sliderPressed = null,
        part = _Part.button,
        tabs = null,
        index = 0,
        active = null,
        inactive = null,
        value = 0,
        select = null;
  final ValueChanged<double>? onSlide;
  final bool? sliderPressed;
  final _Part part;
  final GlassTabBar? tabs;
  final int index;
  final ValueChanged<int>? select;
  final double value;
  final Color? active, inactive;
  final Widget? child;
  final VoidCallback? tap;
  final LiquidGlassSettings? settings;
  double get target => tabs == null ? value : index.toDouble();
  @override
  State<KyantControl> createState() => _KyantState();
}

// Liquidum SliderMetrics (iOS 26.5), shared by the first frame and the live thumb.
const _sliderShadow = [
  BoxShadow(color: Color(0x24000000), blurRadius: 8, offset: Offset(0, 1)),
];

Widget _sliderTrack({
  required double width,
  required double height,
  required double fraction,
  required double inset,
  required Color on,
  required Color off,
  required Widget thumb,
}) {
  Widget track(Color color) => DecoratedBox(
      decoration: BoxDecoration(
          color: color, borderRadius: BorderRadius.circular(999)));
  final extent = math.max(0.0, width - 2 * inset);
  // The Compose thumb stops a quarter of its width before each endpoint.
  final center = inset > 0
      ? inset + extent * fraction
      : extent < 20 ? extent / 2 : (extent * fraction).clamp(10.0, extent - 10);
  return Stack(clipBehavior: Clip.none, children: [
    Positioned(
        left: inset, top: height / 2 - 3, height: 6, width: extent,
        child: track(off)),
    PositionedDirectional(
        start: inset, top: height / 2 - 3, height: 6, width: extent * fraction,
        child: track(on)),
    PositionedDirectional(
        start: center - 20, top: height / 2 - 12, width: 40, height: 24,
        child: thumb),
  ]);
}

const _sliderContact = BoxDecoration(
  borderRadius: BorderRadius.all(Radius.circular(12)),
  boxShadow: [BoxShadow(
    color: Color(0x40000000), blurRadius: 2, offset: Offset(0, .6),
  )],
);

class _AndroidToggle extends _NativeGlass {
  const _AndroidToggle(super.control, this.motion);
  final _KyantState motion;
}

// A tap recognizer may lose to the horizontal drag on the very same event.
// Keep the press alive until the winning recognizer or the pointer ends it.
class _ToggleInput {
  int? _pointer;
  Offset? _origin;
  bool _dragging = false;
  double? _dragOrigin;
  int? _tap;
  double? preview;
  double _start = 0;

  void reset() {
    _pointer = null;
    _origin = null;
    _tap = null;
    _dragOrigin = null;
    preview = null;
    _dragging = false;
  }

  Widget wrap(BuildContext context, KyantControl control,
      ValueChanged<double?> show, Widget child, {double Function()? dragPosition}) {
    final enabled = control.select != null;
    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    void cancel() {
      final active = preview != null;
      reset();
      if (active) show(null);
    }

    void request(int? next) {
      if (next != null && next != control.value.round()) control.select?.call(next);
    }
    void move(double dx) {
      final next = ((_dragOrigin ?? _start) + dx * direction / 22).clamp(0.0, 1.0);
      if (preview == next) return;
      preview = next;
      show(next);
    }

    return Semantics(
      toggled: control.value >= .5,
      enabled: enabled,
      onTap: enabled ? () {
        if (dragPosition != null) {
          show(control.value);
          show(null);
        }
        request(1 - control.value.round());
      } : null,
      child: Listener(
        onPointerDown: enabled ? (event) {
          if (_pointer != null) {
            cancel();
            return;
          }
          if (event.buttons != kPrimaryButton) return;
          _pointer = event.pointer;
          _origin = event.localPosition;
          _start = control.value;
          _dragOrigin = dragPosition?.call();
          _tap = null;
          preview = _start;
          show(_start);
        } : null,
        onPointerMove: (event) {
          if (_pointer != event.pointer || _dragging) return;
          final delta = event.localPosition - _origin!;
          if (delta.dy.abs() > kTouchSlop && delta.dy.abs() > delta.dx.abs()) {
            cancel();
          } else if (dragPosition != null && delta.dx.abs() > delta.dy.abs() &&
              (delta.dx.abs() >= 3 || preview != _start)) {
            // The system drag slop consumes almost the entire 22 dp travel.
            // Preview immediately, but let the tap/scroll arena decide commit.
            move(delta.dx);
          }
        },
        onPointerCancel: (event) {
          if (_pointer == event.pointer) cancel();
        },
        onPointerUp: (event) {
          if (_pointer != event.pointer || _dragging) return;
          final delta = event.localPosition - _origin!;
          final shortDrag = dragPosition != null && delta.dx.abs() >= 3 &&
              delta.dx.abs() > delta.dy.abs();
          if (shortDrag) move(delta.dx);
          final next = shortDrag ? preview!.round() : 1 - _start.round();
          cancel();
          _tap = next;
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: enabled ? () {
            final next = _tap;
            _tap = null;
            request(next);
          } : null,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: enabled ? (_) => _dragging = _pointer != null : null,
          onHorizontalDragUpdate: enabled ? (event) {
            if (!_dragging) return;
            move(event.localPosition.dx - _origin!.dx);
          } : null,
          onHorizontalDragCancel: enabled ? () {
            if (_pointer != null) cancel();
          } : null,
          onHorizontalDragEnd: enabled ? (_) {
            if (!_dragging) return;
            final next = preview!.round();
            cancel();
            request(next);
          } : null,
          child: ExcludeSemantics(child: IgnorePointer(child: child)),
        ),
      ),
    );
  }
}

class _ToggleFace extends StatelessWidget {
  const _ToggleFace(this.control, this.dark, this.motion);
  final _KyantState motion;
  final KyantControl control;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    if (motion._allocated.isEmpty) return _track(context, control.value);
    return AnimatedBuilder(
      animation: motion.motion,
      builder: (context, _) => _track(context, motion.position.value.clamp(0.0, 1.0)),
    );
  }

  Widget _track(BuildContext context, double position) {
    // Compose measures in whole physical pixels, then centers the layer.
    final scale = MediaQuery.devicePixelRatioOf(context);
    final thumbWidth = (37 * scale).round();
    final thumbHeight = (24 * scale).round();
    final trackHeight = (28 * scale).round();
    final trackWidth = (63 * scale).round();
    return OverflowBox(
      minWidth: trackWidth / scale,
      maxWidth: trackWidth / scale,
      minHeight: trackHeight / scale,
      maxHeight: trackHeight / scale,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: Color.lerp(
            control.inactive ?? (dark ? const Color(0x5C787880) : const Color(0x33787878)),
            control.active ?? (dark ? const Color(0xFF30D158) : const Color(0xFF34C759)),
            position,
          ),
        ),
        child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
          PositionedDirectional(
            start: 2 + position * 22,
            top: ((trackHeight - thumbHeight) / 2).round() / scale,
            width: thumbWidth / scale,
            height: thumbHeight / scale,
            child: motion._allocated.isNotEmpty &&
                    (motion.press.value > .001 || (motion.sx.value - 1).abs() > .001 ||
                     (motion.sy.value - 1).abs() > .001)
                ? motion.thumb(motion.press.value.clamp(0.0, 1.0), dark)
                : const DecoratedBox(decoration: BoxDecoration(
                    color: CupertinoColors.white,
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    boxShadow: [BoxShadow(
                      color: Color(0x0D000000), blurRadius: 4,
                      offset: Offset(0, 4 / 6),
                    )],
                  )),
          ),
        ]),
      ),
    );
  }
}

class _KyantState extends State<KyantControl> with TickerProviderStateMixin {
  final _allocated = <AnimationController>[];
  AnimationController axis(double value) {
    final controller = AnimationController.unbounded(vsync: this, value: value);
    _allocated.add(controller);
    return controller;
  }
  late final position = axis(widget.target)..addListener(settle);
  late final expansion = axis(0),
      press = axis(0),
      sx = axis(1),
      sy = axis(1),
      speed = axis(0),
      dx = axis(0),
      dy = axis(0);
  late final drivers = [position, press, sx, sy, speed, dx, dy, expansion];
  late final motion = Listenable.merge(drivers);
  bool held = false, releasing = false;
  late double target;
  bool _native = false;
  bool _sceneTrack = false;
  ui.FragmentShader? _trackShader;
  late final _trackMotion = Listenable.merge([position, press, sx, sy, speed]);
  bool _usesBottomPhysics = false;

  @override
  void initState() {
    super.initState();
    target = widget.target;
  }

  double get range =>
      math.max(1, (widget.tabs?.tabs.length ?? 2) - 1).toDouble();
  bool get button => widget.part == _Part.button;
  bool get slider => widget.part == _Part.slider;
  bool get toggle => widget.part == _Part.toggle;
  late final _toggleInput = _ToggleInput();
  bool get _toggleMoving => held || releasing || _allocated.any((a) => a.isAnimating);

  Object? _toggleRelease;
  void _showToggle(double? preview) {
    if (preview == null) {
      // A parent rebuild can accept the release in this frame. Avoid first
      // starting a spring back to the old endpoint and then reversing it.
      final release = _toggleRelease = Object();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || release != _toggleRelease || !held) return;
        _toggleRelease = null;
        move(widget.value);
        up();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    } else if (!held || _toggleRelease != null) {
      _toggleRelease = null;
      if (_allocated.isEmpty) position.value = widget.value;
      if (held) move(widget.value);
      down();
    } else {
      if (_sceneTrack) {
        position.value = target = preview;
      } else {
        move(preview);
        spring(speed, position.velocity / 5, 300, .5);
      }
    }
  }

  void _syncToggle(double previous) {
    _toggleRelease = null;
    if (_allocated.isEmpty) position.value = previous;
    if (widget.select != null && !held) down();
    move(widget.value);
    up();
  }

  void spring(AnimationController a, double end, double k, double damping) {
    if (MediaQuery.disableAnimationsOf(context)) {
      a.value = end;
      return;
    }
    if (a.value == end && !a.isAnimating) return;
    a.animateWith(SpringSimulation(
        SpringDescription.withDampingRatio(
            mass: 1, stiffness: k, ratio: damping),
        a.value,
        end,
        a.velocity,
        snapToEnd: true));
  }

  void down() {
    if (held) return;
    held = true;
    if (widget.tabs != null) spring(expansion, 1, 1000, 1);
    releasing = false;
    spring(press, 1, button ? 300 : 1000, button ? .5 : 1);
    if (button) return;
    final scale = widget.tabs == null ? 1.5 : widget.tabs!.barHeight <= 48 ? 1.15 : 1.33;
    spring(sx, scale, 250, .6);
    spring(sy, scale, 250, .7);
  }

  void up() {
    held = false;
    releasing = true;
    settle();
  }

  void settle() {
    if ((position.value - target).abs() > .025 * range) return;
    if (!releasing) return;
    if (widget.tabs != null) spring(expansion, 0, 1000, 1);
    releasing = false;
    spring(press, 0, button ? 300 : 1000, button ? .5 : 1);
    spring(sx, 1, 250, .6);
    spring(sy, 1, 250, .7);
    spring(speed, 0, 300, .5);
    spring(dx, 0, 300, .5);
    spring(dy, 0, 300, .5);
  }

  void move(double end) {
    target = end.clamp(0, range);
    spring(position, target, 1000, 1);
  }

  @override
  void didUpdateWidget(KyantControl old) {
    super.didUpdateWidget(old);
    if (_sceneTrack && widget.part == old.part) {
      if (slider) {
        if (widget.sliderPressed != old.sliderPressed) {
          if (widget.sliderPressed == true) {
            down();
          } else {
            up();
          }
        }
        return;
      }
      if (widget.value != old.value || (held && widget.select == null)) {
        final commit = _toggleRelease != null;
        _toggleInput.reset();
        if (commit) {
          _syncToggle(old.value);
        } else {
          // A restored preference or a disabled control supersedes a drag.
          _toggleRelease = null;
          target = widget.target;
          position.value = target;
          if (held) up();
        }
      }
      return;
    }
    if (toggle && !_native && old.part == _Part.toggle &&
        (old.value != widget.value || (widget.select == null && held))) {
      _toggleInput.reset();
      _syncToggle(old.value);
      return;
    }
    if (_native || _usesBottomPhysics) {
      if (!toggle || !held) target = widget.target;
      return;
    }
    if (widget.target != old.target) {
      if (slider) {
        move(widget.target);
      } else if (!held && (widget.tabs == null || target != widget.target)) {
        down();
        move(widget.target);
        up();
      }
    }
  }

  @override
  void dispose() {
    _trackShader?.dispose();
    for (final a in _allocated) {
      a.dispose();
    }
    super.dispose();
  }

  Widget surface(LiquidGlassSettings settings, Widget child) => GlassContainer(
      useOwnLayer: true,
      quality: GlassQuality.premium,
      settings: settings,
      shape: const LiquidRoundedSuperellipse(borderRadius: 9999),
      child: child);
  Widget thumb(double p, bool dark) {
    final tab = widget.tabs != null;
    final size = toggle ? 15.0 : 30.0;
    final tint = tab
        ? (dark ? CupertinoColors.white : CupertinoColors.black)
        : CupertinoColors.white;
    final fill = tint.withValues(alpha: (tab ? (dark && widget.tabs!.barHeight > 48 ? .155 : .1) : 1) * (1 - p));
    final rest = DecoratedBox(
        decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(999),
            boxShadow: tab
                ? null
                : slider ? _sliderShadow : const [
                    BoxShadow(
                        color: Color(0x0D000000),
                        blurRadius: 4,
                        offset: Offset(0, 1))
                  ]),
        child: const SizedBox.expand());
    if (p < .001 && (sx.value - 1).abs() < .001 && (sy.value - 1).abs() < .001)
      return slider ? DecoratedBox(decoration: _sliderContact, child: rest) : rest;
    final v = speed.value / 10;
    return Transform.scale(
        scaleX: tab && widget.tabs!.barHeight <= 48 ? 1.0 : (tab ? 1 + (sx.value - 1) * .8 : sx.value) / (1 - (tab ? (v * .20).clamp(-.04, .04) : (v * .75).clamp(-.2, .2))),
        scaleY: sy.value * (1 - (tab ? (v * .12).clamp(-.035, .035) : (v * .25).clamp(-.2, .2))),
        child: p < .001
            ? rest
            : surface(
                LiquidGlassSettings.ios26Clear.copyWith(
                  lensModel: toggle
                      ? GlassLensModel.backdropToggle
                      : GlassLensModel.backdropIndicator,
                  thickness: size,
                  visibility: p,
                  blur: tab ? 0 : 8 * (1 - p),
                  glassColor: Color.fromRGBO(0, 0, 0, tab ? .03 * p : 0),
                  chromaticAberration: .06,
                  shadow: [
                    BoxShadow(
                        color: CupertinoColors.black.withValues(alpha: .1 * p),
                        blurRadius: tab ? 15 : 4,
                        offset: Offset(0, tab ? 2 : 1))
                  ],
                ),
                rest));
  }

  Widget draw(BuildContext context, BoxConstraints box) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = press.value.clamp(0.0, 1.0);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final w = box.maxWidth, h = box.maxHeight;
    if (button) {
      final r = math.min(w, h);
      double shift(double d) => r * (2 / (1 + math.exp(-.1 * d / r)) - 1);
      final scale = 1 + (widget.menu ? .18 : .105) * p;
      final angle = math.atan2(dy.value, dx.value);
      final stretch = 1 / h / math.max(w, h);
      return Transform.translate(
          offset: Offset(shift(dx.value), shift(dy.value)),
          child: Transform.scale(
              scaleX: scale +
                  stretch *
                      (math.cos(angle) * dx.value).abs() *
                      math.min(1, w / h),
              scaleY: scale +
                  stretch *
                      (math.sin(angle) * dy.value).abs() *
                      math.min(1, h / w),
              child: surface(
                  widget.settings!,
                  Stack(fit: StackFit.expand, children: [
                    if (p > 0)
                      DecoratedBox(
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: RadialGradient(
                                  center: Alignment(
                                      2 * dx.value / w, 2 * dy.value / h),
                                  radius: 1.5,
                                  stops: const [
                                    .5,
                                    1
                                  ],
                                  colors: [
                                    CupertinoColors.white
                                        .withValues(alpha: (widget.menu ? .52 : .35) * p),
                                    CupertinoColors.white
                                        .withValues(alpha: (widget.menu ? .43 : .31) * p)
                                  ]))),
                    Center(child: widget.child),
                  ]))));
    }
    final fraction = (position.value / range).clamp(0.0, 1.0);
    final f = rtl ? 1 - fraction : fraction;
    if (widget.tabs case final bar?) {
      const inset = 4.0;
      final cell = (w - 2 * inset) / bar.tabs.length;
      final drag = (dx.value / math.max(1.0, w)).clamp(-1.0, 1.0);
      final shift = 2 * drag.sign * Curves.easeOut.transform(drag.abs());
      return Transform.translate(
          offset: Offset(shift, 0),
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
                child: Transform.scale(
                    scaleX: h <= 48 ? 1.0 : 1 + .038 * expansion.value,
                    scaleY: 1 + (h <= 48 ? 0 : .023) * expansion.value,
                    child: surface(bar.settings!, const SizedBox.expand()))),
            Positioned.fill(
                left: inset,
                right: inset,
                child: Row(children: [
                  for (int i = 0; i < bar.tabs.length; i++)
                    Expanded(
                        child: Semantics(
                            button: true,
                            selected: i == widget.index,
                            child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => widget.select!(i),
                                child: Transform.scale(
                                    scale: 1 +
                                        .08 *
                                            expansion.value *
                                            (1 - (position.value - i).abs())
                                                .clamp(0.0, 1.0),
                                    child: SizedBox.expand(
                                        child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                          if (bar.tabs[i].icon != null)
                                            i == widget.index
                                                ? bar.tabs[i].activeIcon ??
                                                    bar.tabs[i].icon!
                                                : bar.tabs[i].icon!,
                                          if (bar.tabs[i].label != null) ...[
                                            if (bar.tabs[i].icon != null)
                                              const SizedBox(height: 2),
                                            Text(bar.tabs[i].label!,
                                                maxLines: 1,
                                                style: i == widget.index
                                                    ? bar.selectedLabelStyle
                                                    : bar.unselectedLabelStyle),
                                          ]
                                        ])))))),
                ])),
            Positioned(
                left: 4 + cell * f * range,
                top: 4,
                width: cell,
                height: h - 8,
                child: IgnorePointer(child: thumb(p, dark))),
          ]));
    }
    final off = widget.inactive ??
        (dark ? const Color(0x5C787880) : const Color(0x33787878));
    final on = widget.active ??
        (dark ? const Color(0xFF30D158) : const Color(0xFF34C759));
    if (slider) {
      return _sliderTrack(
        width: w, height: h, fraction: fraction, inset: 30,
        on: on, off: off, thumb: thumb(p, dark),
      );
    }
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
          color: Color.lerp(off, on, fraction), borderRadius: BorderRadius.circular(999)))),
      Positioned(
          left: 2 + (w - 44) * f,
          top: h / 2 - 12,
          width: 40,
          height: 24,
          child: thumb(p, dark)),
    ]);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scene = NativeBackdrop._trackProgram != null &&
            defaultTargetPlatform == TargetPlatform.android &&
            box.hasBoundedWidth && box.hasBoundedHeight &&
            !MediaQuery.disableAnimationsOf(context) &&
            !MediaQuery.highContrastOf(context) &&
            ((toggle && widget.settings != null && box.maxWidth == 63 && box.maxHeight == 28) ||
             (slider && widget.sliderPressed != null));
        if (scene != _sceneTrack) {
          _sceneTrack = scene;
          _toggleRelease = null;
          _toggleInput.reset();
          held = releasing = false;
          position.value = target = widget.target;
          press.value = speed.value = 0;
          sx.value = sy.value = 1;
          if (scene && widget.sliderPressed == true) down();
        }
        if (scene) {
          final theme = Theme.of(context);
          final child = RepaintBoundary(
            child: CustomPaint(
              size: box.biggest,
              painter: _TrackPainter(this, widget, theme.brightness == Brightness.dark,
                  Directionality.of(context) == TextDirection.rtl,
                  MediaQuery.devicePixelRatioOf(context),
                  widget.settings?.glassColor ?? theme.cardColor),
            ),
          );
          return slider ? child : _toggleInput.wrap(context, widget, _showToggle, child,
              dragPosition: () => position.value);
        }
        if (NativeBackdrop.enabled &&
            box.hasBoundedWidth &&
            box.hasBoundedHeight &&
            !MediaQuery.disableAnimationsOf(context) &&
            !MediaQuery.highContrastOf(context) &&
            (widget.tabs == null || widget.tabs!.tabs.length > 1)) {
          if (!_native) {
            for (final controller in _allocated) {
              controller.stop();
            }
            held = releasing = false;
            _native = true;
          }
          if (toggle && widget.settings != null &&
              defaultTargetPlatform == TargetPlatform.android) {
            return RepaintBoundary(child: _AndroidToggle(widget, this));
          }
          if (slider && widget.sliderPressed != null &&
              defaultTargetPlatform == TargetPlatform.android) {
            return _NativeGlass(widget, surfaceSize: box.biggest);
          }
          return _NativeGlass(widget);
        }
        if (_native) {
          _native = false;
          position.value = target = widget.target;
          press.value = expansion.value = speed.value = dx.value = dy.value = 0;
          sx.value = sy.value = 1;
        }
        final bar = widget.tabs;
        if (bar != null && bar.barHeight > 48 && bar.tabs.length > 1 &&
            box.hasBoundedWidth && box.hasBoundedHeight &&
            !MediaQuery.disableAnimationsOf(context) &&
            !MediaQuery.highContrastOf(context)) {
          _usesBottomPhysics = true;
          return _LiquidumBottomBar(
            control: widget,
            size: box.biggest,
            rtl: Directionality.of(context) == TextDirection.rtl,
            platter: surface(bar.settings!, const SizedBox.expand()),
            thumb: thumb,
          );
        }
        if (_usesBottomPhysics) {
          _usesBottomPhysics = false;
          position.value = target = widget.target;
        }
        final child = AnimatedBuilder(
            animation: motion, builder: (context, _) => draw(context, box));
        if (toggle) {
          final face = box.maxWidth == 63 && box.maxHeight == 28
              ? _ToggleFace(widget, Theme.of(context).brightness == Brightness.dark, this)
              : child;
          return _toggleInput.wrap(context, widget, _showToggle, face);
        }
        final direction =
            Directionality.of(context) == TextDirection.rtl ? -1 : 1;
        final unit = math.max(1.0, (box.maxWidth - 8) / (range + 1));
        final enabled = widget.select != null || widget.tap != null || slider;
        void tap() => widget.tap?.call();

        return Listener(
          onPointerDown: enabled ? (_) => down() : null,
          onPointerMove: button
              ? (e) {
                  if (!held) return;
                  final offset =
                      e.localPosition - box.biggest.center(Offset.zero);
                  spring(dx, offset.dx, 300, .5);
                  spring(dy, offset.dy, 300, .5);
                }
              : null,
          onPointerUp: enabled ? (_) => up() : null,
          onPointerCancel: enabled ? (_) => up() : null,
          child: slider
              ? child
              : Semantics(
                  button: button ? true : null,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: enabled && button ? tap : null,
                    onHorizontalDragUpdate: button || !enabled
                        ? null
                        : (d) {
                            if (widget.tabs != null) dx.value += d.delta.dx;
                            move(target + direction * d.delta.dx / unit);
                            spring(speed, position.velocity / range, 300, .5);
                          },
                    onHorizontalDragCancel: button || !enabled
                        ? null
                        : () {
                            move(widget.target);
                            up();
                          },
                    onHorizontalDragEnd: button || !enabled
                        ? null
                        : (_) {
                            final selected = target.round();
                            move(selected.toDouble());
                            if (selected != widget.target)
                              widget.select!(selected);
                            up();
                          },
                    child: child,
                  ),
                ),
        );
      });
}
