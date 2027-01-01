import 'ecjtu_search_reveal.dart';
import 'ecjtu_icon.dart';
import 'ecjtu_ios_icon_button.dart';
import 'ios_glass.dart';
import '../platform/ios_platform.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart';
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'ecjtu_mobile_workspace.dart' show EcjtuPaneMotion, PaneGlassPulse;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import '../theme/ecjtu_glass.dart';

enum MobileFlightAspect { active, push }

class MobileMenuFlight extends InheritedModel<MobileFlightAspect> {
  const MobileMenuFlight({super.key, required this.active, this.push = 0, required super.child});
  final bool active;
  final double push;
  static double pushOf(BuildContext context) =>
      InheritedModel.inheritFrom<MobileMenuFlight>(context,
          aspect: MobileFlightAspect.push)?.push ?? 0;
  static bool activeOf(BuildContext context) =>
      InheritedModel.inheritFrom<MobileMenuFlight>(context,
          aspect: MobileFlightAspect.active)?.active ?? false;
  @override
  bool updateShouldNotify(MobileMenuFlight oldWidget) =>
      active != oldWidget.active || push != oldWidget.push;

  @override
  bool updateShouldNotifyDependent(
    MobileMenuFlight oldWidget, Set<MobileFlightAspect> dependencies,
  ) =>
      (dependencies.contains(MobileFlightAspect.active) && active != oldWidget.active) ||
      (dependencies.contains(MobileFlightAspect.push) && push != oldWidget.push);
}

class ToolbarDestination extends StatelessWidget {
  const ToolbarDestination({super.key, required this.hidden, required this.child});
  final bool hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!NativeBackdrop.enabled || defaultTargetPlatform != TargetPlatform.android) {
      return Offstage(offstage: hidden, child: child);
    }
    // AndroidView needs a paint pass to present its first texture.
    final focus = context.dependOnInheritedWidgetOfExactType<GlassFocus>();
    return ExcludeSemantics(
      excluding: hidden,
      child: IgnorePointer(
        ignoring: hidden,
        child: GlassFocus(
          sigma: focus?.sigma ?? 0,
          opacity: hidden ? 0 : focus?.opacity ?? 1,
          child: Opacity(opacity: hidden ? 1 / 255 : 1, child: child),
        ),
      ),
    );
  }
}

class ChromeReveal extends StatelessWidget {
  const ChromeReveal({super.key, this.opacity = 1, this.sigma, required this.child});
  final double opacity;
  final double? sigma;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final blur = sigma ?? (1 - opacity) * 8;
    // Only equalize the two glyphs at peak defocus. Keep the actual stroke
    // contours on the way in and out.
    final mix = const Interval(.56, .98, curve: Curves.easeInOut)
        .transform((blur / 8).clamp(0.0, 1.0));
    final radius = blur.clamp(0.0, 8.0);
    final dark = CupertinoTheme.maybeBrightnessOf(context) == Brightness.dark;
    final ink = dark ? CupertinoColors.white : CupertinoColors.black;
    final densities = dark
        ? const [.115, .098, .064, .029, .008, 0.0]
        : const [.111, .098, .071, .038, .014, 0.0];
    return Opacity(
      opacity: opacity,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Opacity(
            opacity: 1 - mix,
            child: ImageFiltered(
              enabled: radius > .05 && mix < 1,
              imageFilter: ui.ImageFilter.blur(
                sigmaX: radius, sigmaY: radius, tileMode: ui.TileMode.decal,
              ),
              child: child,
            ),
          ),
          if (mix > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: OverflowBox(
                  minWidth: 52, maxWidth: 52, minHeight: 52, maxHeight: 52,
                  child: DecoratedBox(decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        for (final density in densities)
                          ink.withValues(alpha: density * mix),
                      ],
                      stops: const [0, .2, .4, .6, .8, 1],
                    ),
                  )),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// Keep the same Cupertino outlines in the moving and docked toolbars. Text
// rasterization snaps the baseline as the parent spring changes its scale.
class AiToolbarIcon extends Icon {
  const AiToolbarIcon(
    super.icon, {
    super.key,
    required super.size,
    required super.color,
    super.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final glyph = _AiToolbarInk.glyphs[icon];
    if (glyph == null) return super.build(context);
    final theme = IconTheme.of(context);
    final ink = color ?? theme.color!;
    final opacity = theme.opacity ?? 1.0;
    final capsule = icon == CupertinoIcons.rectangle_on_rectangle ||
        icon == CupertinoIcons.xmark;
    final ratio = capsule
        ? MediaQuery.maybeDevicePixelRatioOf(context) ?? View.of(context).devicePixelRatio
        : null;
    return Semantics(
      label: semanticLabel,
      child: SizedBox.square(
        dimension: size!,
        child: CustomPaint(
          painter: _AiToolbarInk(
            glyph,
            opacity == 1 ? ink : ink.withValues(alpha: ink.a * opacity),
            ratio == null ? null : (size! * ratio).round(),
          ),
        ),
      ),
    );
  }
}

class _AiToolbarInk extends CustomPainter {
  const _AiToolbarInk(this.glyph, this.color, this.pixels);
  final int? pixels;
  final (ui.Path, double) glyph;
  final Color color;

  // cupertino_icons 1.0.9 (MIT, Vladimir Kharlampidi), in the font's 512-unit
  // em. The second value is half the advance, not the ink bounding box.
  static final glyphs = <IconData, (ui.Path, double)>{
    CupertinoIcons.sidebar_left: (_history(), 253.0),
    CupertinoIcons.rectangle_on_rectangle: (_windows(), 256.0),
    CupertinoIcons.xmark: (_close(), 170.0),
  };

  static ui.Path _history() {
    final path = ui.Path()
      ..fillType = ui.PathFillType.evenOdd
      ..moveTo(67, -5)
      ..quadraticBezierTo(0, -5, 0, 61)
      ..lineTo(0, 323)
      ..quadraticBezierTo(0, 389, 67, 389)
      ..lineTo(438, 389)
      ..quadraticBezierTo(506, 389, 506, 323)
      ..lineTo(506, 61)
      ..quadraticBezierTo(506, -5, 438, -5)
      ..close()
      ..moveTo(68, 29)
      ..lineTo(163, 29)
      ..lineTo(163, 355)
      ..lineTo(68, 355)
      ..quadraticBezierTo(34, 355, 34, 321)
      ..lineTo(34, 63)
      ..quadraticBezierTo(34, 29, 68, 29)
      ..close()
      ..moveTo(438, 355)
      ..lineTo(197, 355)
      ..lineTo(197, 29)
      ..lineTo(438, 29)
      ..quadraticBezierTo(471, 29, 471, 63)
      ..lineTo(471, 321)
      ..quadraticBezierTo(471, 355, 438, 355)
      ..close();
    for (final y in const [176.0, 232.0, 287.0]) {
      path.addRRect(ui.RRect.fromLTRBR(
        64, y - 12, 134, y + 12, const ui.Radius.circular(12),
      ));
    }
    return path;
  }

  static ui.Path _windows() => ui.Path()
    ..fillType = ui.PathFillType.evenOdd
    ..moveTo(61, 61)
    ..quadraticBezierTo(0, 61, 0, 121)
    ..lineTo(0, 325)
    ..quadraticBezierTo(0, 385, 61, 385)
    ..lineTo(355, 385)
    ..quadraticBezierTo(415, 385, 415, 325)
    ..lineTo(415, 294)
    ..lineTo(451, 294)
    ..quadraticBezierTo(512, 294, 512, 234)
    ..lineTo(512, 28)
    ..quadraticBezierTo(512, -32, 451, -32)
    ..lineTo(158, -32)
    ..quadraticBezierTo(97, -32, 97, 28)
    ..lineTo(97, 61)
    ..close()
    ..moveTo(61, 92)
    ..lineTo(97, 92)
    ..lineTo(97, 234)
    ..quadraticBezierTo(97, 294, 158, 294)
    ..lineTo(384, 294)
    ..lineTo(384, 323)
    ..quadraticBezierTo(384, 354, 354, 354)
    ..lineTo(61, 354)
    ..quadraticBezierTo(31, 354, 31, 323)
    ..lineTo(31, 123)
    ..quadraticBezierTo(31, 92, 61, 92)
    ..close()
    ..moveTo(158, -1)
    ..lineTo(451, -1)
    ..quadraticBezierTo(481, -1, 481, 30)
    ..lineTo(481, 232)
    ..quadraticBezierTo(481, 262, 451, 262)
    ..lineTo(158, 262)
    ..quadraticBezierTo(128, 262, 128, 232)
    ..lineTo(128, 30)
    ..quadraticBezierTo(128, -1, 158, -1)
    ..close();

  static ui.Path _close() => ui.Path()
    ..moveTo(6, 55)
    ..lineTo(143, 192)
    ..lineTo(6, 329)
    ..quadraticBezierTo(-7, 342, 6, 356)
    ..quadraticBezierTo(19, 370, 33, 356)
    ..lineTo(170, 219)
    ..lineTo(307, 356)
    ..quadraticBezierTo(320, 370, 334, 356)
    ..quadraticBezierTo(348, 343, 334, 329)
    ..lineTo(197, 192)
    ..lineTo(334, 55)
    ..quadraticBezierTo(347, 42, 334, 28)
    ..quadraticBezierTo(320, 14, 307, 28)
    ..lineTo(170, 165)
    ..lineTo(33, 28)
    ..quadraticBezierTo(20, 16, 6, 28)
    ..quadraticBezierTo(-8, 41, 6, 55)
    ..close();

  // Re-rasterizing the outlines at each spring scale quantizes opposite
  // edges independently. Keep one untinted mask per capsule glyph at rest
  // density, including a transparent gutter for the cubic filter.
  static final _masks = <ui.Path, ui.Image>{};
  static const _gutter = 2;

  ui.Image _mask(int pixels) {
    final extent = pixels + 2 * _gutter;
    final cached = _masks[glyph.$1];
    if (cached != null && cached.width == extent) return cached;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..translate(_gutter.toDouble(), _gutter.toDouble());
    _drawGlyph(canvas, Size.square(pixels.toDouble()), const Color(0xffffffff));
    final picture = recorder.endRecording();
    try {
      final image = picture.toImageSync(extent, extent);
      cached?.dispose();
      return _masks[glyph.$1] = image;
    } finally {
      picture.dispose();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final resolution = pixels;
    if (resolution == null || resolution < 1) {
      _drawGlyph(canvas, size, color);
      return;
    }
    final mask = _mask(resolution);
    final extent = mask.width.toDouble();
    canvas.drawImageRect(
      mask,
      Rect.fromLTWH(0, 0, extent, extent),
      Rect.fromCenter(
        center: size.center(Offset.zero),
        width: size.width * extent / resolution,
        height: size.height * extent / resolution,
      ),
      Paint()
        ..filterQuality = FilterQuality.high
        ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn),
    );
  }

  void _drawGlyph(Canvas canvas, Size size, Color ink) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 512, -size.height / 512);
    canvas.translate(-glyph.$2, -192);
    canvas.drawPath(glyph.$1, Paint()..color = ink);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AiToolbarInk old) =>
      old.glyph != glyph || old.color != color || old.pixels != pixels;
}

class AiToolbarActions extends StatelessWidget {
  const AiToolbarActions({super.key, required this.first, required this.second, this.transitioning = false});
  final bool transitioning;
  final Widget first, second;

  @override
  Widget build(BuildContext context) {
    final hidden = !transitioning && MobileMenuFlight.activeOf(context);
    final motion = EcjtuPaneMotion.headerOf(context);
    final active = motion != null && motion.fullScreen && motion.blurHeader &&
        !MediaQuery.disableAnimationsOf(context);
    final width = active && !hidden && !motion.groupedActions
        ? 44 + 48 * motion.actionProgress
        : 92.0;
    final visible = !hidden && (transitioning || !active || motion.showsAiActions);
    final scale = transitioning && active
        ? PaneGlassPulse.toolbarScale(
            motion.closing ? 1 - motion.chromeProgress : motion.chromeProgress,
          )
        : 1.0;
    final source = transitioning && active && !motion.showsAiActions;
    final icons = content(
      width: width,
      scale: scale,
      rasterizeFirst: source && motion.groupedActions,
      rasterizeSecond: source,
      first: ChromeReveal(
        sigma: active && motion.groupedActions ? (1 - motion.symbolClarity) * 8 : 0,
        opacity: ((width - 74) / 18).clamp(0.0, 1.0), child: first,
      ),
      second: ChromeReveal(
        sigma: active ? (1 - motion.symbolClarity) * 8 : 0, child: second,
      ),
    );
    return SizedBox(
      width: 92,
      height: 44,
      child: Offstage(
        offstage: !visible,
        child: MobileChromeFeedback(child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Transform.scale(
              scale: scale,
              alignment: const Alignment(1 - 44 / 92, 0),
              child: Align(
                alignment: Alignment.centerRight,
                child: MobileActionSurface(
                  width: width,
                  trailingAperture: Rect.fromLTRB(92 - width, 0, 92, 44),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            icons,
          ],
        )),
      ),
    );
  }

  static Widget content({
    double width = 92,
    double scale = 1,
    bool rasterizeFirst = false,
    bool rasterizeSecond = false,
    required Widget first,
    required Widget second,
  }) {
    // Only the source toolbar needs a separate filtered layer.
    Widget slot(double right, double distance, Widget child, bool rasterizeSource) {
      final dx = right - distance * scale;
      final button = SizedBox.square(dimension: 44, child: Center(child: child));
      return Positioned(
        right: right,
        top: 0,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(scale, scale, 1)
            ..setTranslationRaw(dx, 0, 0),
          filterQuality: rasterizeSource && (scale != 1 || dx != 0)
              ? FilterQuality.high
              : null,
          child: rasterizeSource ? RepaintBoundary(child: button) : button,
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        slot(46, (width - 46).clamp(0.0, 46.0), first, rasterizeFirst),
        slot(0, 0, second, rasterizeSecond),
      ],
    );
  }
}

class MobileActionSurface extends StatelessWidget {
  const MobileActionSurface({
    super.key,
    required this.width,
    required this.child,
    this.trailingAperture,
    this.settings,
  });
  final liquid.LiquidGlassSettings? settings;
  final double width;
  final Rect? trailingAperture;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (IosPlatform.usesSystemGlass) {
      return SizedBox(
        width: width, height: 44,
        child: IosGlassSurface(interactive: true, child: child),
      );
    }
    final settings = this.settings ?? MobileChromeButton.material(context);
    const shape = liquid.LiquidRoundedSuperellipse(borderRadius: 22);
    if (defaultTargetPlatform == TargetPlatform.android && NativeBackdrop.enabled) {
      final sampled = !ui.ImageFilter.isShaderFilterSupported &&
          !MediaQuery.highContrastOf(context) &&
          BackdropLensSampler.hasSheetSource(context);
      final glass = SizedBox(
        width: width, height: 44,
        child: liquid.AdaptiveGlass(
          shape: shape,
          settings: sampled ? settings.copyWith(blur: 0) : settings,
          quality: liquid.GlassQuality.premium,
          child: child,
        ),
      );
      if (ui.ImageFilter.isShaderFilterSupported || MediaQuery.highContrastOf(context)) {
        return glass;
      }
      final lens = trailingAperture;
      if (lens == null) return BackdropLensSampler(radius: 22, child: glass);
      return Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            right: 0,
            width: lens.right,
            height: lens.bottom,
            child: IgnorePointer(
              child: BackdropLensSampler(
                radius: 22,
                aperture: lens,
                child: const SizedBox.expand(),
              ),
            ),
          ),
          glass,
        ],
      );
    }
    return liquid.GlassContainer(
      width: width, height: 44,
      useOwnLayer: true, quality: liquid.GlassQuality.premium,
      settings: settings, shape: shape, child: child,
    );
  }
}

class BrowserToolbarMotion extends InheritedWidget {
  const BrowserToolbarMotion({super.key, required this.animation, required super.child});
  final Animation<double>? animation;

  static Animation<double> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BrowserToolbarMotion>()?.animation ??
      const AlwaysStoppedAnimation(1.0);

  @override
  bool updateShouldNotify(BrowserToolbarMotion oldWidget) => animation != oldWidget.animation;
}

class MobileChromeFeedback extends StatelessWidget {
  const MobileChromeFeedback({super.key, required this.child, this.menu = false});

  final Widget child;
  final bool menu;

  static bool enabled(BuildContext context) =>
      defaultTargetPlatform == TargetPlatform.android &&
      NativeBackdrop.enabled &&
      !MediaQuery.disableAnimationsOf(context) &&
      !MediaQuery.highContrastOf(context);

  static double iconOpacity(BuildContext context) => enabled(context) ? 1 : .4;

  @override
  Widget build(BuildContext context) {
    if (!enabled(context)) return child;
    return NativeBackdrop.pressableLens(
      dark: EcjtuGlass.of(context).dark,
      menu: menu,
      child: child,
    );
  }
}

class MobileChromeButton extends StatelessWidget {
  const MobileChromeButton({
    super.key,
    required this.icon,
    this.menu = false,
    this.browserTransition = false,
    this.surfaceKey,
    this.trailingAperture,
    this.inScene = false,
    this.overContent = false,
    this.settings,
    required this.onTap,
  });
  final Widget icon;
  final bool menu;
  final bool browserTransition, inScene;
  final Key? surfaceKey;
  final Rect? trailingAperture;
  final bool overContent;
  final liquid.LiquidGlassSettings? settings;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    Widget button(Widget symbol) => SizedBox.square(
      dimension: 44,
      child: _ChromePress(surfaceKey: surfaceKey, trailingAperture: trailingAperture, inScene: inScene, settings: settings, icon: symbol, menu: menu, onTap: onTap, overContent: overContent),
    );
    if (IosPlatform.usesSystemGlass || !browserTransition) return button(icon);
    final motion = BrowserToolbarMotion.of(context);
    return AnimatedBuilder(
      animation: motion,
      child: icon,
      builder: (_, symbol) => Transform.scale(
        scale: PaneGlassPulse.scaleAt(motion.value),
        child: button(ChromeReveal(sigma: PaneGlassPulse.blurAt(motion.value), child: symbol!)),
      ),
    );
  }

  static Color ink(BuildContext context) => EcjtuGlass.of(context).dark
      ? CupertinoColors.white : CupertinoColors.black;

  static liquid.LiquidGlassSettings material(BuildContext context) {
    final dark = EcjtuGlass.of(context).dark;
    return (dark ? liquid.LiquidGlassSettings.ios26Dark
                 : liquid.LiquidGlassSettings.ios26Clear).copyWith(
      lensModel: liquid.GlassLensModel.backdropButton,
      thickness: 36,
      saturation: 1.5,
      blur: 2,
      lightAngle: .785398,
      glassColor: dark ? const Color(0x55222224) : const Color(0x80FFFFFF),
      shadow: const [
        BoxShadow(color: Color(0x12000000), blurRadius: 14, offset: Offset(0, 2)),
      ],
    );
  }

  static liquid.LiquidGlassSettings aiToolbar(BuildContext context) => material(context);

  static liquid.LiquidGlassSettings aiPanel(BuildContext context, {bool composer=false}) {
    final dark = EcjtuGlass.of(context).dark;
    return overText(context).copyWith(
      lensModel: liquid.GlassLensModel.backdropButton,
      glassColor: composer
          ? (dark ? const Color(0x551D1D20) : const Color(0x50FFFFFF))
          : (dark ? const Color(0x6619191C) : const Color(0x60FCFCFD)),
      blur: composer ? 2.0 : (dark ? 2.4 : 2.8),
      backdropLens: composer ? (height: 16.0, amount: 32.0) : (height: 13.0, amount: 26.0),
    );
  }

  static liquid.LiquidGlassSettings menuMaterial(BuildContext context) =>
      overText(context).copyWith(
        lensModel: liquid.GlassLensModel.backdropButton,
        glassColor: EcjtuGlass.of(context).dark
            ? const Color(0x99141416) : const Color(0xBFF7F7F9),
        blur: EcjtuGlass.of(context).dark ? 6.5 : 11.5,
        backdropLens: (height: 18.0, amount: 36.0),
      );

  static liquid.LiquidGlassSettings overText(BuildContext context) {
    final dark = EcjtuGlass.of(context).dark;
    return material(context).copyWith(
      glassColor: dark ? const Color(0x76202022) : const Color(0x73FFFFFF),
      blur: dark ? 3 : 4,
      lensModel: liquid.GlassLensModel.backdropBar,
      thickness: 72,
      saturation: 1.5,
    );
  }
}

class _ChromePress extends StatefulWidget {
  final liquid.LiquidGlassSettings? settings;
  final bool inScene;
  final Key? surfaceKey;
  final Rect? trailingAperture;
  const _ChromePress({this.surfaceKey, this.trailingAperture, required this.inScene, this.settings, required this.icon, required this.menu, required this.onTap, required this.overContent});
  final Widget icon;
  final bool menu;
  final bool overContent;
  final VoidCallback onTap;

  @override
  State<_ChromePress> createState() => _ChromePressState();
}

class _ChromePressState extends State<_ChromePress> with WidgetsBindingObserver {
  bool pressed = false;
  PointerDownEvent? _active;

  void _track(PointerDownEvent event) {
    if (_active != null) return;
    _active = event;
    WidgetsBinding.instance.addObserver(this);
  }

  void _untrack(PointerEvent event) {
    if (_active?.pointer != event.pointer) return;
    _active = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  void _cancelPress() {
    final down = _active;
    if (down == null) return;
    _untrack(down);
    // Both the glow and the stretch track the pointer below this button.
    // Cancel the gesture as a whole if the host lost its up event.
    WidgetsBinding.instance.cancelPointer(down.pointer);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _cancelPress();
  }

  @override
  void didChangeViewFocus(ui.ViewFocusEvent event) {
    if (event.viewId == _active?.viewId && event.state == ui.ViewFocusState.unfocused) {
      _cancelPress();
    }
  }

  @override
  void deactivate() {
    _cancelPress();
    super.deactivate();
  }

  void _press(bool next) {
    if (pressed != next) setState(() => pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    if (IosPlatform.usesSystemGlass) {
      final icon = widget.icon;
      final glyph = icon is Icon ? icon : null;
      final action = switch (icon) {
        Icon(icon: CupertinoIcons.xmark) => ('xmark', '关闭'),
        Icon(icon: CupertinoIcons.chevron_left) => ('chevron.left', '返回'),
        Icon(icon: CupertinoIcons.chevron_right) => ('chevron.right', '收起侧栏'),
        Icon(icon: CupertinoIcons.equal) => ('line.2.horizontal', '打开侧栏'),
        Icon(icon: CupertinoIcons.ellipsis) => ('ellipsis', '更多'),
        Icon(icon: CupertinoIcons.search) => ('magnifyingglass', '搜索'),
        Icon(icon: CupertinoIcons.arrow_down_to_line) => ('arrow.down.to.line', '下载'),
        Icon(icon: CupertinoIcons.check_mark) => ('checkmark', '完成'),
        Icon(icon: CupertinoIcons.arrow_down) => ('arrow.down', '回到最新消息'),
        Icon(icon: CupertinoIcons.person_crop_circle) => ('person.crop.circle', '个人名片'),
        Icon(icon: CupertinoIcons.sidebar_left) => ('sidebar.left', '对话记录'),
        EcjtuIcon(name: 'desktop_settings.svg') => ('gearshape', '设置'),
        EcjtuIcon(name: 'shell_ai.svg') => ('huazhu.ai', 'AI'),
        EcjtuSearchSymbol(:final active) => active
            ? ('xmark', '关闭搜索') : ('magnifyingglass', '搜索'),
        _ => null,
      };
      final ink = glyph?.color ?? MobileChromeButton.ink(context);
      if (action != null) {
        return IosGlassToolbar(
          key: widget.surfaceKey, color: ink,
          actions: [(action.$1, glyph?.semanticLabel ?? action.$2, widget.onTap)],
        );
      }
      return Stack(
        key: widget.surfaceKey, fit: StackFit.expand,
        children: [
          EcjtuIosIconButton(
            symbol: '', menuOnly: true, size: 44, color: ink, glass: true,
            label: glyph?.semanticLabel ?? '', onPressed: widget.onTap,
            fallback: icon,
          ),
          IgnorePointer(child: Center(child: icon)),
        ],
      );
    }
    final native = NativeBackdrop.enabled && !MediaQuery.disableAnimationsOf(context)
        && !MediaQuery.highContrastOf(context);
    final sceneButton = native && defaultTargetPlatform == TargetPlatform.android &&
        (widget.inScene || (CupertinoSheetRoute.hasParentSheet(context) &&
            !widget.overContent && widget.settings == null));
    final dark = EcjtuGlass.of(context).dark;
    final symbol = native && !sceneButton && dark
        ? ColorFiltered(
            colorFilter: ColorFilter.mode(
              pressed ? CupertinoColors.white : CupertinoColors.transparent,
              BlendMode.srcATop,
            ),
            child: widget.icon,
          )
        : widget.icon;
    final duration = Duration(milliseconds: pressed ? 100 : 180);
    final icon = native && !sceneButton ? AnimatedScale(
            scale: pressed ? (widget.menu ? 1.14 : 1.04) : 1,
            duration: duration,
            curve: Curves.easeOutCubic,
            child: symbol,
          ) : symbol;
    Widget surface(Widget child) => widget.surfaceKey == null
        ? child
        : KeyedSubtree(key: widget.surfaceKey, child: child);
    if (sceneButton) {
      return Listener(
        onPointerDown: _track,
        onPointerUp: _untrack,
        onPointerCancel: _untrack,
        child: Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Padding(
              padding: EdgeInsets.all(widget.overContent ? 4.5 : 0),
              child: surface(
                MobileChromeFeedback(
                  menu: widget.menu,
                  child: MobileActionSurface(
                    width: 44,
                    trailingAperture: widget.trailingAperture,
                    child: Center(child: icon),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final button = Listener(
      onPointerDown: !native ? null : (event) {
        _track(event);
        _press(true);
      },
      onPointerUp: (event) { _untrack(event); _press(false); },
      onPointerCancel: (event) { _untrack(event); _press(false); },
      child: Padding(
        padding: EdgeInsets.all(widget.overContent ? 4.5 : 0),
        child: surface(KyantControl.button(
          widget.settings ?? (widget.overContent && !dark
              ? MobileChromeButton.material(context).copyWith(glassColor: const Color(0xC8FAFAFA))
              : MobileChromeButton.material(context)),
          widget.onTap, icon, menu: widget.menu, chrome: true,
        )),
      ),
    );
    return widget.overContent
        ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onTap, child: button)
        : button;
  }
}
