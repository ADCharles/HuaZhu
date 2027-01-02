part of 'kyant_backdrop.dart';

class GlassFocus extends InheritedWidget {
  const GlassFocus({super.key, required this.sigma, required this.opacity, required super.child});
  final double sigma, opacity;

  @override
  bool updateShouldNotify(GlassFocus oldWidget) =>
      sigma != oldWidget.sigma || opacity != oldWidget.opacity;
}

class LocalBackdropScope extends InheritedWidget {
  const LocalBackdropScope({super.key, required super.child, this.source, this.platformView = false});
  final bool platformView;
  final GlobalKey? source;
  @override
  bool updateShouldNotify(LocalBackdropScope oldWidget) => oldWidget.source != source || oldWidget.platformView != platformView;
}

class NativeBackdrop {
  static Set<Completer<void>>? _starting;
  static void beginStartup() => _starting = {};

  static Future<void> settleStartup() async {
    final pending = _starting;
    if (pending == null) return;
    try {
      while (pending.isNotEmpty) {
        await Future.wait(pending.map((item) => item.future));
        await WidgetsBinding.instance.endOfFrame;
      }
    } finally {
      if (_starting == pending) _starting = null;
    }
  }

  static void cancelStartup() {
    final pending = _starting;
    _starting = null;
    if (pending != null) {
      for (final item in pending) {
        if (!item.isCompleted) item.complete();
      }
      pending.clear();
    }
  }

  static Widget surface(
      LiquidGlassSettings settings, double radius, Widget content, [Size? buffer]) {
    return Stack(fit: StackFit.passthrough, clipBehavior: Clip.none, children: [
      Positioned.fill(
          child: IgnorePointer(child: LayoutBuilder(builder: (context, limits) {
            final size = limits.biggest;
            if (!size.isFinite || size.isEmpty) return const SizedBox.shrink();
            final fixed = defaultTargetPlatform == TargetPlatform.android &&
                buffer != null && buffer.isFinite && !buffer.isEmpty;
            final host = fixed ? buffer : size;
            final panel = fixed && host.height > 44;
            final adaptive = settings.sizeAdaptive && settings.frostClamp < 0 &&
                settings.blur > 0 && host.shortestSide > 64;
            // The native renderer has one blur pass. Resolve frost at the
            // resting size so a menu animation keeps the same sample radius.
            final material = adaptive ? settings.copyWith(
              blur: resolveGlassFaceOptics(
                LiquidGlassSettings.ios26Dark.copyWith(frost: settings.blur),
                host.shortestSide,
              ).effectiveFrostSigma,
            ) : settings;
            // Compose draws the capsule at its current width inside a fixed
            // host. Scaling the host also compresses the end caps and shadow.
            final scaled = panel;
            return OverflowBox(
              alignment: Alignment.topRight,
              minWidth: host.width, maxWidth: host.width,
              minHeight: host.height, maxHeight: host.height,
              child: Transform.scale(
                alignment: Alignment.topRight,
                scaleX: scaled ? size.width / host.width : 1,
                scaleY: panel ? size.height / host.height : 1,
                child: _NativeGlass(KyantControl.button(material, null, null),
                    panel: panel,
                    radius: panel && size.shortestSide > 0
                        ? radius * host.shortestSide / size.shortestSide : radius,
                    surfaceSize: fixed && !scaled ? size : null),
              ),
            );
          }))),
      content,
    ]);
  }

  static final _chromeRelease = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 145),
    bounce: 0,
  );

  static Widget pressableLens({
    required Widget child,
    required bool dark,
    bool menu = false,
  }) => LiquidStretch(
    pressGrowth: menu ? 8 : 5,
    releaseSpring: _chromeRelease,
    stretch: .25,
    hitTestBehavior: HitTestBehavior.deferToChild,
    child: GlassGlow(
      clipper: const ShapeBorderClipper(
        shape: LiquidRoundedSuperellipse(borderRadius: 22),
      ),
      hitTestBehavior: HitTestBehavior.opaque,
      glowColor: dark ? const Color(0x92FFFFFF) : const Color(0x30000000),
      glowRadius: 1.25,
      glowBlurRadius: 10,
      pressDuration: const Duration(milliseconds: 130),
      releaseDuration: const Duration(milliseconds: 86),
      child: child,
    ),
  );

  static Widget confirmation({
    required GlobalKey source,
    required String title,
    required String cancel,
    required String confirm,
    required String message,
    required ValueChanged<bool> onResult,
    VoidCallback? onPainted,
  }) => LocalBackdropScope(
    source: source,
    child: _NativeGlass(
      const KyantControl.button(null, null, null),
      dialogLabels: [title, cancel, confirm, message],
      onAnswer: onResult,
      onPainted: onPainted,
    ),
  );

  static bool _ready = false;
  static bool get enabled => _ready;
  static ui.FragmentProgram? _trackProgram;

  static Future<void> prepareControls() async {
    if (!enabled || _trackProgram != null) return;
    try {
      _trackProgram = await ui.FragmentProgram.fromAsset(
        'packages/liquid_glass_widgets/shaders/control_lens.frag',
      );
    } catch (error) {
      debugPrint('[NativeBackdrop] Control shader unavailable: $error');
    }
  }

  static ui.FragmentProgram? _menuProgram;
  static Future<void>? _loadingMenu;
  static bool get menuReady => enabled && _menuProgram != null &&
      LensContentWarp.isReady && !ui.ImageFilter.isShaderFilterSupported;

  static Future<void> warmLens() async {
    final lens = LensContentWarp.preWarm();
    if (enabled && defaultTargetPlatform == TargetPlatform.android &&
        !ui.ImageFilter.isShaderFilterSupported && _menuProgram == null) {
      await (_loadingMenu ??= _loadMenu());
    }
    await lens;
  }

  static Future<void> _loadMenu() async {
    const asset = 'shaders/menu_backdrop.frag';
    try {
      _menuProgram = await ui.FragmentProgram.fromAsset('packages/liquid_glass_widgets/$asset');
    } catch (_) {
      try {
        _menuProgram = await ui.FragmentProgram.fromAsset(asset);
      } catch (error) {
        debugPrint('[NativeBackdrop] Menu shader unavailable: $error');
      }
    } finally {
      _loadingMenu = null;
    }
  }

  static bool isolated(BuildContext context) =>
      defaultTargetPlatform == TargetPlatform.android &&
      (context.dependOnInheritedWidgetOfExactType<LocalBackdropScope>() != null ||
       CupertinoSheetRoute.hasParentSheet(context) || ModalRoute.of(context) is PopupRoute);
  static Future<Uint8List> Function(Widget)? _icon;

  static Future<void> initialize(
      Future<Uint8List> Function(Widget) icon) async {
    _icon = icon;
    try {
      _ready = await const MethodChannel('huazhu/backdrop')
              .invokeMethod<bool>('supported') ==
          true;
      if (_ready && defaultTargetPlatform == TargetPlatform.android &&
          !ui.ImageFilter.isShaderFilterSupported) {
        unawaited(warmLens());
      }
    } on MissingPluginException {
      _ready = false;
    } on PlatformException {
      _ready = false;
    }
  }
}

class _FrameBoundary extends SingleChildRenderObjectWidget {
  const _FrameBoundary({
    required super.key, required super.child, this.motions,
    this.coveredHeader = false, this.menuRevision, this.fill,
  });
  final Color? fill;
  final ValueListenable<ui.Image?>? menuRevision;
  final bool coveredHeader;
  final Set<_BackdropPageMotionState>? motions;
  @override
  _FrameBoundaryRender createRenderObject(BuildContext context) =>
      _FrameBoundaryRender();
}

class _FrameBoundaryRender extends RenderRepaintBoundary {
  _FrameLayer? get frame => layer as _FrameLayer?;

  Offset? samplePoint(RenderBox target, Offset anchor, {bool checkOffstage = false}) {
    final stack = parent;
    var sharesStack = false;
    for (var node = target.parent; node != null; node = node.parent) {
      if (identical(node, this)) return null;
      if (checkOffstage && node is RenderOffstage && node.offstage) return null;
      if (identical(node, stack)) {
        sharesStack = true;
        if (!checkOffstage) break;
      }
    }

    // Cancel the motion common to both stack children before transforming.
    // A round trip through screen space can perturb an unchanged sample key.
    final data = parentData;
    if (sharesStack && stack is RenderStack && data is StackParentData) {
      return target.localToGlobal(anchor, ancestor: stack) - data.offset;
    }
    // An OverlayPortal can inherit a source outside its paint subtree.
    return globalToLocal(target.localToGlobal(anchor));
  }

  @override
  OffsetLayer updateCompositedLayer({required OffsetLayer? oldLayer}) =>
      oldLayer ?? _FrameLayer();
}

typedef BackdropMenuLens = ({
  Rect source, double radius, double blend, LiquidGlassSettings settings,
});

/// Skia can draw the lens as a sampler even without shader image filters.
class BackdropLensSampler extends SingleChildRenderObjectWidget {
  static GlobalKey? _sourceOf(BuildContext context) {
    final local = context.dependOnInheritedWidgetOfExactType<LocalBackdropScope>();
    if (local?.platformView == true) return null;
    return local?.source ?? context.findAncestorStateOfType<_NativeBackdropStackState>()?.source;
  }
  static bool hasSheetSource(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LocalBackdropScope>();
    if (scope?.platformView == true) return false;
    return scope?.source != null ||
        context.findAncestorStateOfType<_NativeBackdropStackState>()?.widget.sheet == true;
  }

  const BackdropLensSampler({super.key, required super.child, required this.radius, this.stationary = false, this.aperture, this.menu, this.sampleSigma, this.retainWhenPaused = true});
  final bool retainWhenPaused;
  final double radius;
  final double? sampleSigma;
  double get _sigma => sampleSigma ?? (stationary || menu != null ? 3.2 : 2.2);
  final bool stationary;
  final Rect? aperture;
  /// Both apertures are local to the fixed capture. Rect.zero omits the source.
  final BackdropMenuLens? menu;

  (double, bool)? _menuDisplay(BuildContext context) => menu == null ? null :
      (MediaQuery.devicePixelRatioOf(context), GlassTheme.brightnessOf(context) == Brightness.dark);

  GlobalKey? _sampleSource(BuildContext context) =>
      !retainWhenPaused && BackdropSampling.pausedOf(context) ? null : _sourceOf(context);

  @override
  _LensRender createRenderObject(BuildContext context) => _LensRender(
    radius, stationary || menu != null, aperture, menu, _menuDisplay(context), _sigma,
    _sampleSource(context), BackdropSampling.pausedOf(context),
  );

  @override
  void updateRenderObject(BuildContext context, _LensRender renderObject) {
    final source = _sampleSource(context);
    final paused = BackdropSampling.pausedOf(context);
    if (renderObject.paused != paused) {
      renderObject.paused = paused;
      renderObject.markNeedsPaint();
    }
    final fixed = stationary || menu != null;
    final display = _menuDisplay(context);
    if (renderObject.source != source || renderObject.radius != radius ||
        renderObject.stationary != fixed || renderObject.aperture != aperture ||
        renderObject.menu != menu || renderObject.display != display ||
        renderObject.sigma != _sigma) {
      renderObject.sigma = _sigma;
      renderObject.menu = menu;
      renderObject.display = display;
      renderObject.aperture = aperture;
      renderObject.stationary = fixed;
      renderObject.source = source;
      renderObject.radius = radius;
      renderObject.markNeedsPaint();
    }
  }
}

class _LensRender extends RenderProxyBox {
  double radius;
  double sigma;
  bool stationary;
  bool paused;
  Rect? aperture;
  BackdropMenuLens? menu;
  (double, bool)? display;
  _LensRender(this.radius, this.stationary, this.aperture, this.menu, this.display, this.sigma, this.source, this.paused) {
    if (!LensContentWarp.isReady) {
      LensContentWarp.preWarm().then((_) {
        if (attached) markNeedsPaint();
      });
    }
  }

  GlobalKey? source;
  @override
  bool get alwaysNeedsCompositing => true;

  final _lens = LayerHandle<_LensSampleLayer>();

  @override
  void dispose() {
    _lens.layer = null;
    super.dispose();
  }

  // A portal inherits its source from the widget tree but paints elsewhere.
  // Check the actual paint ancestry before attaching a live sample layer.
  bool get _insideSource {
    final boundary = source?.currentContext?.findRenderObject();
    if (boundary == null) return false;
    for (var node = parent; node != null; node = node.parent) {
      if (identical(node, boundary)) return true;
      if (identical(node, boundary.parent)) break;
    }
    return false;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final isMenu = menu != null;
    final ready = isMenu ? NativeBackdrop.menuReady : source != null && LensContentWarp.isReady;
    if (ready && !size.isEmpty && (isMenu || !_insideSource)) {
      final key = isMenu && _insideSource ? null : source;
      if (_lens.layer?.source != key || _lens.layer?.isMenu != isMenu ||
          _lens.layer?.sigma != sigma) {
        _lens.layer = _LensSampleLayer(this, key, offset, isMenu, sigma);
      }
      context.addLayer(_lens.layer!..offset = offset);
    } else {
      _lens.layer = null;
    }
    super.paint(context, offset);
  }
}

// The timeline paints before the composer. Read its retained GPU layer during
// composition so scrolling a repaint boundary also updates the lens.
class _LensSampleLayer extends Layer {
  _LensSampleLayer(this.target, this.source, this.offset, this.isMenu, this.sigma);
  final double sigma;
  late final _blur = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
  late final _outset = (sigma * 3).ceilToDouble();
  final _LensRender target;
  final GlobalKey? source;
  final bool isMenu;
  Offset offset;
  ui.Picture? _picture;
  ui.FragmentShader? _shader;
  late final _paint = Paint();
  Object? _key;
  Size? _lastSize;
  double? _lastRadius;
  bool? _lastStationary;
  Rect? _lastAperture;
  BackdropMenuLens? _lastMenu;
  (double, bool)? _lastDisplay;
  static const _noBackdrop = Object();

  bool get _sameOptics =>
      _lastSize == target.size &&
      _lastMenu == target.menu &&
      _lastDisplay == target.display &&
      _lastAperture == target.aperture &&
      _lastRadius == target.radius &&
      _lastStationary == target.stationary;

  bool get _retainSample {
    if (_picture == null || !target.attached || !target.hasSize || !_sameOptics) {
      return false;
    }
    if (isMenu && identical(_key, _noBackdrop)) return false;
    if (target.paused) return true;
    final boundary = source?.currentWidget;
    return boundary is _FrameBoundary && boundary.coveredHeader &&
        boundary.motions?.isNotEmpty == true;
  }

  @override
  bool get alwaysNeedsAddToScene => !_retainSample;

  void _configure(ui.FragmentShader shader, Size size) {
    final w = size.width, h = size.height;
    final lens = target.aperture ?? (Offset.zero & size);
    final span = lens.shortestSide;
    final uniforms = <double>[
      w, h, w, h, lens.center.dx, lens.center.dy, lens.width / 2, lens.height / 2,
      target.radius,
      target.stationary ? -math.min(15.0, span * .25) : -math.min(12.0, span * .21),
      math.min(target.stationary ? 18.0 : 16.0, span * .32), 0,
      0, 1, 1, 0, 0, 1, 0, 0, 0, 0, 0,
    ];
    for (var i = 0; i < uniforms.length; i++) {
      shader.setFloat(i, uniforms[i]);
    }
  }

  Rect _configureMenu(ui.FragmentShader shader, Size size, BackdropMenuLens menu) {
    final body = target.aperture ?? (Offset.zero & size);
    final a = menu.source.isEmpty ? Rect.zero : menu.source;
    final (dpr, dark) = target.display!;
    final settings = menu.settings;
    final shadows = dark ? null : settings.effectiveShadow;
    final shadow = shadows == null || shadows.isEmpty ? null : shadows.first;
    final shade = shadow?.color ?? const Color(0);
    final shift = shadow?.offset ?? Offset.zero;
    final sigma = shadow?.blurSigma ?? 0.0;
    final spread = shadow?.spreadRadius ?? 0.0;
    final span = body.shortestSide;
    if (_lastSize != size) {
      shader
        ..setFloat(0, size.width.ceilToDouble())
        ..setFloat(1, size.height.ceilToDouble());
    }
    shader
      ..setFloat(2, body.center.dx)..setFloat(3, body.center.dy)
      ..setFloat(4, body.width / 2)..setFloat(5, body.height / 2)
      ..setFloat(6, a.center.dx)..setFloat(7, a.center.dy)
      ..setFloat(8, a.width / 2)..setFloat(9, a.height / 2)
      ..setFloat(10, target.radius)..setFloat(11, menu.radius)
      ..setFloat(12, menu.blend)..setFloat(13, dpr)
      ..setFloat(14, -math.min(15.0, span * .25))
      ..setFloat(15, math.min(18.0, span * .32));
    if (_lastMenu?.settings != settings || _lastDisplay != target.display) {
      final tint = settings.effectiveGlassColor;
      shader
        ..setFloat(16, settings.effectiveSaturation)..setFloat(17, settings.lightAngle)
        ..setFloat(18, tint.r)..setFloat(19, tint.g)
        ..setFloat(20, tint.b)..setFloat(21, tint.a)
        ..setFloat(22, shift.dx)..setFloat(23, shift.dy)
        ..setFloat(24, sigma)..setFloat(25, spread)
        ..setFloat(26, shade.r)..setFloat(27, shade.g)
        ..setFloat(28, shade.b)..setFloat(29, shade.a);
    }
    // smoothUnion can extend the outline by at most k/4.
    final bounds = (a.isEmpty ? body : body.expandToInclude(a))
        .inflate(math.max(1 / dpr, .425) + (a.isEmpty ? 0.0 : menu.blend * .25));
    return shadow == null ? bounds :
        bounds.expandToInclude(bounds.shift(shift).inflate(1.7 * sigma + spread));
  }

  @override
  void addToScene(ui.SceneBuilder builder) {
    if (_retainSample) {
      builder.addPicture(offset, _picture!);
      return;
    }
    if (!target.attached || !target.hasSize || target.size.isEmpty) return;
    // A moving aperture changes shader uniforms, not the paused source image.
    if (target.paused && !target.stationary && target.aperture != null &&
        _lastAperture != null && _lastSize == target.size && _picture != null &&
        _key != null && !identical(_key, _noBackdrop)) {
      _draw(builder, _key!);
      return;
    }
    final box = source?.currentContext?.findRenderObject();
    final boundary = source?.currentWidget;
    if (box is! _FrameBoundaryRender || !box.attached || !box.hasSize ||
        box.frame?.revision == null || (isMenu && boundary is _FrameBoundary &&
            boundary.menuRevision != null && boundary.menuRevision!.value == null)) {
      if (isMenu) _draw(builder, _noBackdrop);
      return;
    }
    final size = target.size;
    final origin = box.samplePoint(target, Offset.zero);
    if (origin == null || !origin.isFinite || !(origin & size).overlaps(Offset.zero & box.size)) {
      if (isMenu) _draw(builder, _noBackdrop);
      return;
    }
    final layer = box.frame!;
    final rect = origin & size;
    final fill = boundary is _FrameBoundary ? boundary.fill : null;
    // The blurred sample is translation-invariant inside an opaque uniform
    // fill. Keep live edge samples if its filter can reach outside the box.
    final interior = fill != null && fill.a == 1 &&
        rect.left >= _outset && rect.top >= _outset &&
        rect.right <= box.size.width - _outset && rect.bottom <= box.size.height - _outset;
    final key = target.stationary
        ? (box, origin.dx.round(), origin.dy.round(), size,
            boundary is _FrameBoundary ? boundary.menuRevision?.value : null)
        : interior ? (fill, size) : (layer.revision, rect, target.radius);
    _draw(builder, key, layer, rect);
  }

  void _draw(ui.SceneBuilder builder, Object key, [_FrameLayer? layer, Rect? rect]) {
    final size = target.size;
    if (_key != key || !_sameOptics) {
      final shader = _shader ??= isMenu
          ? NativeBackdrop._menuProgram?.fragmentShader()
          : LensContentWarp.createSampler();
      if (shader == null) return;
      if (_key != key) {
        if (layer != null && rect != null) {
            final image = layer.lensImage(rect, _blur, _outset);
          try {
            shader.setImageSampler(0, image,
                filterQuality: isMenu ? ui.FilterQuality.low : ui.FilterQuality.none);
          } finally {
            image.dispose();
          }
        } else {
          shader.setImageSampler(0, LightweightLiquidGlass.dummyImage);
        }
      }
      final Rect bounds;
      if (isMenu) {
        bounds = _configureMenu(shader, size, target.menu!);
      } else {
        if (!_sameOptics) _configure(shader, size);
        bounds = target.aperture ?? (Offset.zero & size);
      }
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(bounds, _paint..shader = shader);
      final next = recorder.endRecording();
      _picture?.dispose();
      _picture = next;
      _lastSize = size;
      _lastRadius = target.radius;
      _lastStationary = target.stationary;
      _lastAperture = target.aperture;
      _lastMenu = target.menu;
      _lastDisplay = target.display;
      _key = key;
    }
    if (identical(key, _noBackdrop)) {
      final body = (target.aperture ?? (Offset.zero & size)).shift(offset);
      final clip = builder.pushClipRRect(RRect.fromRectAndRadius(body, Radius.circular(target.radius)));
      final blur = builder.pushBackdropFilter(_blur);
      builder.pop();
      builder.pop();
      blur.dispose();
      clip.dispose();
    }
    if (_picture != null) builder.addPicture(offset, _picture!);
  }

  @override
  void dispose() {
    _picture?.dispose();
    _shader?.dispose();
    super.dispose();
  }
}

class _FrameLayer extends OffsetLayer {
  ui.EngineLayer? get revision => engineLayer;

  // Unit-scale captures only translate the retained layer. OffsetLayer's
  // general capture path allocates and transfers a 4x4 scale matrix.
  ui.Scene _translatedScene(Rect bounds, {ui.ImageFilter? filter, double outset = 0}) {
    final builder = ui.SceneBuilder();
    final translation = builder.pushOffset(
      -bounds.left - offset.dx, -bounds.top - offset.dy,
    );
    // Soften the source before displacement to keep rim detail intact.
    final clip = filter == null ? null : builder.pushClipRect(bounds.shift(offset).inflate(outset));
    final blur = filter == null ? null : builder.pushImageFilter(filter);
    try {
      return buildScene(builder);
    } finally {
      blur?.dispose();
      clip?.dispose();
      translation.dispose();
    }
  }

  ui.Image lensImage(Rect bounds, ui.ImageFilter filter, double outset) {
    final scene = _translatedScene(bounds, filter: filter, outset: outset);
    try {
      return scene.toImageSync(bounds.width.ceil(), bounds.height.ceil());
    } finally {
      scene.dispose();
    }
  }

  @override
  Future<ui.Image> toImage(Rect bounds, {double pixelRatio = 1.0}) {
    if (pixelRatio != 1 || engineLayer == null) {
      return super.toImage(bounds, pixelRatio: pixelRatio);
    }
    return _readTranslated(bounds);
  }

  Future<ui.Image> _readTranslated(Rect bounds) async {
    final scene = _translatedScene(bounds);
    try {
      return await scene.toImage(bounds.width.ceil(), bounds.height.ceil());
    } finally {
      scene.dispose();
    }
  }

  // Reuse the scene already submitted by Flutter. Rebuilding this subtree
  // for each sample also dirties its ancestors and fires composition callbacks.
  @override
  ui.Scene buildScene(ui.SceneBuilder builder) {
    final retained = engineLayer;
    if (retained == null) return super.buildScene(builder);
    builder.addRetained(retained);
    return builder.build();
  }
}

// The toolbar is a sibling of the sliding pages. Keep its last stable
// backdrop while either page title is crossing the sampling rectangle.
class BackdropPageMotion extends StatefulWidget {
  const BackdropPageMotion({super.key, required this.moving, required this.child});
  final bool moving;
  final Widget child;
  @override
  State<BackdropPageMotion> createState() => _BackdropPageMotionState();
}

class _BackdropPageMotionState extends State<BackdropPageMotion> {
  _NativeBackdropStackState? scene;
  @override
  void deactivate() {
    scene?.motions.remove(this);
    scene = null;
    super.deactivate();
  }
  @override
  Widget build(BuildContext context) {
    final parent = context.findAncestorStateOfType<_NativeBackdropStackState>();
    if (scene != parent) scene?.motions.remove(this);
    scene = parent;
    if (widget.moving) {
      scene?.motions.add(this);
    } else {
      scene?.motions.remove(this);
    }
    return BackdropSampling(
      paused: BackdropSampling.pausedOf(context) || widget.moving,
      child: widget.child,
    );
  }
}

class BackdropSampling extends InheritedWidget {
  static bool pausedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BackdropSampling>()?.paused ?? false;

  const BackdropSampling({super.key, required this.paused, required super.child});
  final bool paused;
  @override
  bool updateShouldNotify(BackdropSampling old) => paused != old.paused;
}

class NativeBackdropStack extends StatefulWidget {
  const NativeBackdropStack({
    super.key, required this.children, this.sheet=false, this.sourceKey,
    this.coveredHeader = false, this.menuRevision,
  });
  final ValueListenable<ui.Image?>? menuRevision;
  final bool coveredHeader;
  final GlobalKey? sourceKey;
  final bool sheet;
  final List<Widget> children;
  @override
  State<NativeBackdropStack> createState() => _NativeBackdropStackState();
}

class _NativeBackdropStackState extends State<NativeBackdropStack> {
  final motions = <_BackdropPageMotionState>{};
  final _source = GlobalKey();
  GlobalKey get source => widget.sourceKey ?? _source;
  @override
  Widget build(BuildContext context) {
    final items = widget.children;
    if ((!widget.sheet && defaultTargetPlatform != TargetPlatform.iOS) ||
        !NativeBackdrop.enabled) {
      return Stack(fit: StackFit.expand, children: items);
    }
    return Stack(fit: StackFit.expand, children: [
      _FrameBoundary(
          key: source,
          motions: widget.sheet ? motions : null,
          coveredHeader: widget.coveredHeader,
          menuRevision: widget.menuRevision,
          fill: items.length == 2 && items.first is ColoredBox &&
                  (items.first as ColoredBox).child == null
              ? (items.first as ColoredBox).color : null,
          child: Stack(
              fit: StackFit.expand,
              children: items.sublist(0, items.length - 1))),
      items.last,
    ]);
  }
}

// RenderAndroidView publishes global offsets for accessibility on every frame.
// A moving texture is already positioned by Flutter. Updating the Android
// wrapper too requests a layout and a hardware canvas for each intermediate
// position. The next stationary frame publishes the final absolute offset.
class _GlassTextureController implements AndroidViewController {
  _GlassTextureController(this.view, this.moving);
  final AndroidViewController view;
  final bool Function() moving;

  @override
  Future<void> setOffset(Offset offset) {
    if (moving() && !view.requiresViewComposition) return Future<void>.value();
    return view.setOffset(offset);
  }

  @override
  int get viewId => view.viewId;
  @override
  int? get textureId => view.textureId;
  @override
  bool get requiresViewComposition => view.requiresViewComposition;
  @override
  bool get isCreated => view.isCreated;
  @override
  bool get awaitingCreation => view.awaitingCreation;
  @override
  Future<void> create({Size? size, Offset? position}) {
    _initialSize = size;
    return view.create(size: size, position: position);
  }

  Size? _initialSize;
  Completer<void>? _firstSize;
  Future<void> get sized => (_firstSize ??= Completer<void>()).future;

  @override
  Future<Size> setSize(Size size) {
    final initial = _initialSize;
    _initialSize = null;
    final result = initial == size ? Future.value(size) : view.setSize(size);
    final first = _firstSize;
    if (first == null || first.isCompleted) return result;
    return result.then((actual) {
      if (!actual.isEmpty && !first.isCompleted) first.complete();
      return actual;
    });
  }
  @override
  Future<void> setLayoutDirection(TextDirection direction) =>
      view.setLayoutDirection(direction);
  @override
  Future<void> clearFocus() => view.clearFocus();
  @override
  Future<void> dispose() {
    final first = _firstSize;
    if (first != null && !first.isCompleted) first.complete();
    return view.dispose();
  }
  @override
  PointTransformer get pointTransformer => view.pointTransformer;
  @override
  set pointTransformer(PointTransformer value) => view.pointTransformer = value;
  @override
  Future<void> dispatchPointerEvent(PointerEvent event) =>
      view.dispatchPointerEvent(event);
  @override
  Future<void> sendMotionEvent(AndroidMotionEvent event) =>
      view.sendMotionEvent(event);
  @override
  void addOnPlatformViewCreatedListener(PlatformViewCreatedCallback listener) =>
      view.addOnPlatformViewCreatedListener(listener);
  @override
  void removeOnPlatformViewCreatedListener(PlatformViewCreatedCallback listener) =>
      view.removeOnPlatformViewCreatedListener(listener);
  @override
  @visibleForTesting
  // ignore: invalid_use_of_visible_for_testing_member
  List<PlatformViewCreatedCallback> get createdCallbacks => view.createdCallbacks;
}

class _NativeGlass extends StatefulWidget {
  const _NativeGlass(this.control, {this.radius, this.surfaceSize, this.panel = false,
    this.dialogLabels, this.onAnswer, this.onPainted});
  final VoidCallback? onPainted;
  final List<String>? dialogLabels;
  final ValueChanged<bool>? onAnswer;
  final bool panel;
  final Size? surfaceSize;
  final double? radius;
  final KyantControl control;
  @override
  State<_NativeGlass> createState() => _NativeGlassState();
}

class _NativeGlassState extends State<_NativeGlass> {
  static const type = 'huazhu/backdrop';
  MethodChannel? channel;
  KyantControl get control => widget.control;
  int generation = 0;
  String? lastIcons;
  bool dark = false;
  double get overscan => switch (control.part) {
        _Part.button => 28,
        _Part.tab => 28,
        _ => 12,
      };
  GlassFocus? focus;
  Map<String, Object?> get configuration {
    final color = (control.settings ?? control.tabs?.settings)?.glassColor;
    final barAccent = dark && (control.tabs?.barHeight ?? 0) > 48
        ? control.tabs?.selectedIconColor : null;
    final tinted = widget.radius == null &&
        color != null &&
        color.a > .7 &&
        (color.r != color.b || color.g != color.b);
    return {
      'isolated': isolated,
      if (_waitForToggle) 'togglePreview': _nativePreview,
      if (widget.onAnswer != null)
        'trackBackground': dark ? 0xff202022 : 0xfff2f2f7,
      if (isolated && control.part == _Part.toggle)
        'trackBackground': color?.toARGB32(),
      'kind': widget.dialogLabels != null ? 'dialog' : widget.radius != null
          ? 'surface'
          : control.menu ? 'menu' : control.part.name == 'tab'
              ? 'tabs'
              : control.part.name,
      'radius': widget.radius,
      'surfaceWidth': widget.surfaceSize?.width,
      'surfaceHeight': widget.surfaceSize?.height,
      if (widget.radius != null) ...{
        'materialBlur': control.settings?.blur,
        'refractionHeight': control.settings?.backdropLens?.height,
        'refractionAmount': control.settings?.backdropLens?.amount,
      },
      'blurSigma': isolated ? 0.0 : focus?.sigma ?? 0.0,
      'glassAlpha': isolated ? 1.0 : focus?.opacity ?? 1.0,
      'bar': control.settings?.lensModel == GlassLensModel.backdropBar,
      'enabled': widget.onAnswer != null || control.tap != null ||
          control.select != null ||
          control.part == _Part.slider,
      'value': control.target,
      if (_waitForSlider && control.sliderPressed != null)
        'sliderPressed': control.sliderPressed,
      'showIcons': control.tabs?.tabs.any((t) => t.icon != null) ?? false,
      'labels': widget.dialogLabels ?? control.tabs?.tabs.map((e) => e.label ?? '').toList(),
      'dark': dark,
      'surface': control.part == _Part.toggle ? control.inactive?.toARGB32() : tinted ? null : color?.toARGB32(),
      'tint': control.part == _Part.toggle ? control.active?.toARGB32()
          : barAccent?.toARGB32() ?? (tinted ? color.withAlpha(255).toARGB32() : null),
    };
  }

  Future<void> send(MethodChannel messenger, Map<String, Object?> data) async {
    if (!mounted || messenger != channel) return;
    try {
      await messenger.invokeMethod<void>('update', data);
    } on MissingPluginException {
      if (mounted && messenger == channel) rethrow;
    }
  }

  Map<String, Object?>? sent;
  Future<void> update() async {
    final messenger = channel;
    if (messenger == null) return;
    final config = configuration;
    final old = sent;
    if (old != null && old.length == config.length &&
        config.keys.every((name) => name == 'labels'
            ? listEquals(old[name] as List?, config[name] as List?)
            : old[name] == config[name])) return;
    sent = config;
    if (_waitForToggle && old != null && config.length == old.length &&
        config.keys.every((k) => k == 'togglePreview' || k == 'value' ||
            k == 'enabled' || config[k] == old[k])) {
      await send(messenger, {
        'togglePreview': _nativePreview,
        'value': control.target,
        'enabled': control.select != null,
      });
      return;
    }
    final sliderOnly = _waitForSlider && control.sliderPressed != null &&
        old != null && old.length == config.length &&
        config.keys.every((k) => k == 'value' || k == 'sliderPressed' || old[k] == config[k]);
    await send(messenger, sliderOnly
        ? {'value': control.target, 'sliderPressed': control.sliderPressed}
        : config);
    if (!mounted || messenger != channel) return;
    final tabs = control.tabs?.tabs;
    if (tabs == null) return;
    final key = tabs.map((e) => e.label).join('\u0000');
    if (key == lastIcons) return;
    lastIcons = key;
    final token = ++generation;
    final icons = await Future.wait([
      for (final tab in tabs)
        if (tab.icon != null) NativeBackdrop._icon!(tab.icon!)
    ]);
    if (mounted &&
        generation == token &&
        messenger == channel &&
        icons.length == tabs.length) {
      await send(messenger, {'icons': icons});
    }
  }

  // A create request can span multiple vsyncs while Compose attaches and
  // draws. Use its existing first-draw acknowledgement for backpressure.
  static final _waiting = <_NativeGlassState>{};
  static _NativeGlassState? _drawingSwitch;
  static final _interacting = <_NativeGlassState>{};

  void _holdWarmup(bool held) {
    if (held) {
      _interacting.add(this);
    } else if (_interacting.remove(this) && _interacting.isEmpty) {
      _scheduleSwitch();
    }
  }
  static bool _scheduled = false;
  bool _admitted = false;

  static void _scheduleSwitch() {
    if (_scheduled || _drawingSwitch != null || _waiting.isEmpty) return;
    _scheduled = true;
    WidgetsBinding.instance.scheduleFrameCallback(_admitSwitch);
  }

  bool get _nearViewport {
    if (_initialDraw != null && NativeBackdrop._starting != null) return true;
    final target = context.findRenderObject();
    if (target is! RenderBox || !target.attached || !target.hasSize) return false;
    RenderObject child = target;
    for (var node = target.parent; node != null; node = node.parent) {
      if (!node.paintsChild(child)) return false;
      if (node is RenderAbstractViewport &&
          node.describeApproximatePaintClip(child) != null &&
          LiquidGlassRenderObject.isFarOutsideViewportOf(
            target, target.paintBounds, viewport: node,
          )) {
        return false;
      }
      child = node;
    }
    return true;
  }

  static Duration? _deferredSince;

  static void _admitSwitch(Duration time) {
    _scheduled = false;
    if (NativeBackdrop._starting == null && _interacting.isNotEmpty) return;
    if (_waiting.isNotEmpty && SchedulerBinding.instance.transientCallbackCount > 0 &&
        NativeBackdrop._starting == null &&
        time - (_deferredSince ??= time) < const Duration(milliseconds: 360)) {
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback(_admitSwitch);
      return;
    }
    _deferredSince = null;
    for (final next in _waiting) {
      if (next._scrolling?.value == true || next._togglePreview != null ||
          !next._nearViewport) continue;
      _waiting.remove(next);
      _drawingSwitch = next;
      next.setState(() => next._admitted = true);
      WidgetsBinding.instance.addPostFrameCallback(next._checkDrawingSwitch);
      return;
    }
    // Clipped rows can move into view without rebuilding. Observe the next
    // layout or scroll frame without requesting frames for an idle list.
    if (_waiting.isNotEmpty) {
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback(_admitSwitch);
    }
  }

  void _checkDrawingSwitch(Duration time) {
    if (_drawingSwitch != this) return;
    if (!_nearViewport) {
      _releaseSwitch();
    } else {
      WidgetsBinding.instance.addPostFrameCallback(_checkDrawingSwitch);
    }
  }

  void _releaseSwitch() {
    if (_drawingSwitch != this) return;
    _drawingSwitch = null;
    _scheduleSwitch();
  }

  bool _panelSampled = false;
  bool _foregroundReady = false;
  double _trackBufferWidth = 0;
  bool _nativeToggleActive = false;
  bool get _useToggleTexture =>
      _foregroundReady && _nativeToggleActive;

  bool get _waitForToggle => isolated && defaultTargetPlatform == TargetPlatform.android &&
      control.part == _Part.toggle && control.settings != null;
  bool get _waitForSlider => isolated && defaultTargetPlatform == TargetPlatform.android &&
      control.part == _Part.slider;
  bool get _inlineControl => _waitForToggle || _waitForSlider;
  bool get _waitForSurface => _inlineControl || (isolated && defaultTargetPlatform == TargetPlatform.android &&
      control.part == _Part.button && control.settings != null);
  (ui.EngineLayer?, Rect, double)? _sampleKey;
  Uint8List? _sentFrame;
  int _frameWidth = 0;
  _NativeBackdropStackState? _scene;
  GlobalKey? _explicitSource;
  GlobalKey? get _source => _explicitSource ?? _scene?.source;
  bool get _hasSheetSource => _explicitSource != null || _scene?.widget.sheet == true;
  bool get _sliding =>
      (control.chrome || widget.surfaceSize != null) &&
      _scene?.widget.coveredHeader == true && _scene!.motions.isNotEmpty;

  bool isolated = false;
  bool paused = false;
  ValueNotifier<bool>? _scrolling;
  void _scrollChanged() {
    // RenderAndroidView publishes its settled offset in a post-frame callback.
    if (_scrolling?.value == false) WidgetsBinding.instance.scheduleFrame();
  }

  int _sampleGeneration = 0;
  double _density = 1;
  bool _watching = false;
  bool _frameQueued = false;
  bool _sampling = false;
  bool _localTrack = false;
  bool _nativeTrackHasFrame = false;

  void _dropTrackFrame(Duration _) {
    final destination = channel;
    if (!mounted || destination == null || !_localTrack || !_nativeTrackHasFrame) return;
    _nativeTrackHasFrame = false;
    unawaited(send(destination, const {'clearFrame': true}));
  }

  bool get _liveNavigation =>
      isolated && defaultTargetPlatform == TargetPlatform.android &&
      control.part == _Part.tab && (control.tabs?.barHeight ?? 0) > 48;
  bool _pending = false;

  void _resetSampler({required bool clearFrame}) {
    _sampleGeneration++;
    _pending = false;
    if (clearFrame) {
      _sampleKey = null;
      _sentFrame = null;
    }
  }

  void _syncSampling() {
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    final samples = ios || (isolated &&
        (control.part == _Part.button || control.part == _Part.tab));
    final scene = samples
        ? context.findAncestorStateOfType<_NativeBackdropStackState>()
        : null;
    final scope = context.dependOnInheritedWidgetOfExactType<LocalBackdropScope>();
    final changed = _scene != scene || _explicitSource != scope?.source;
    _scene = scene;
    _explicitSource = scope?.source;
    // Draw the moving scene directly from the retained layer. The Compose
    // texture above it only needs its own icons for the moving selection lens.
    final wasLocal = _localTrack;
    _localTrack = _liveNavigation && _hasSheetSource &&
        scope?.platformView != true && LensContentWarp.isReady;
    final enabled = samples && !_localTrack && (ios || _hasSheetSource) && !paused &&
        TickerMode.valuesOf(context).enabled;
    final density = enabled ? MediaQuery.devicePixelRatioOf(context) : _density;
    final clearFrame = changed || density != _density || wasLocal != _localTrack;
    if (!wasLocal && _localTrack && _nativeTrackHasFrame) {
      // Drop the fallback bitmap after the local lens has been composited.
      WidgetsBinding.instance.addPostFrameCallback(_dropTrackFrame);
    }
    if (_watching != enabled || clearFrame) {
      _resetSampler(clearFrame: clearFrame);
    }
    _density = density;
    _watching = enabled;
    _queueSampleFrame();
  }

  void _queueSampleFrame() {
    if (_frameQueued || !_watching || channel == null && widget.onPainted == null) return;
    _frameQueued = true;
    WidgetsBinding.instance.addPostFrameCallback(_sampleAfterFrame);
  }

  bool get _canSample =>
      mounted && _watching && (channel != null || widget.onPainted != null) && !_sliding &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      context.getInheritedWidgetOfExactType<GlassFocus>()?.opacity != 0;

  void _sampleAfterFrame(Duration time) {
    _frameQueued = false;
    if (!mounted || !_watching || channel == null && widget.onPainted == null) return;
    if (widget.onAnswer == null || _sentFrame == null) _queueSampleFrame();
    if (!_canSample || widget.onAnswer != null && _sentFrame != null) return;
    if (_sampling) {
      _pending = true;
      return;
    }
    _sample();
  }

  void _sample() {
    final source = _source?.currentContext?.findRenderObject();
    final target = context.findRenderObject();
    if (source is! _FrameBoundaryRender ||
        target is! RenderBox ||
        !source.attached ||
        !source.hasSize ||
        !target.attached ||
        !target.hasSize ||
        target.size.isEmpty ||
        source.frame == null) return;
    final center = target.size.center(Offset.zero);
    final point = source.samplePoint(target, center, checkOffstage: true);
    if (point == null) {
      // An inline surface cannot sample the layer containing itself. A move
      // rechecks dependencies, except that a portal can relocate its render
      // child independently of the widget subtree.
      if (identical(context.findAncestorRenderObjectOfType<_FrameBoundaryRender>(), source) &&
          context.findAncestorWidgetOfExactType<OverlayPortal>() == null) {
        _watching = false;
      }
      return;
    }
    final rect = ((point - center) & target.size).inflate(overscan);
    if (!rect.isFinite || !rect.overlaps(Offset.zero & source.size)) return;
    // The tab track blurs its backdrop by 6–8 dp. Only the sampled background
    // needs filtering, the native lens, text and icons stay at device resolution.
    final ratio = isolated && defaultTargetPlatform == TargetPlatform.android
        ? math.min(_density, control.part == _Part.tab || widget.onPainted != null ? 1.0 : 1.5)
        : _density;
    final layer = source.frame!;
    final key = (layer.revision, rect, ratio);
    if (key.$1 == null || (_sentFrame != null && key == _sampleKey)) return;
    _capture(source, layer, key, channel);
  }

  // Start reading the sheet in parallel with platform view creation.
  Completer<MethodChannel?>? _binding;

  Future<void> _capture(
    _FrameBoundaryRender source,
    _FrameLayer layer,
    (ui.EngineLayer?, Rect, double) key,
    MethodChannel? initialChannel,
  ) async {
    final binding = initialChannel == null ? (_binding ??= Completer<MethodChannel?>()) : null;
    final generation = _sampleGeneration;
    final sourceKey = _source;
    // Scrolling advances the engine revision during readback. Only discard
    // the result if its consumer or source has become invalid.
    bool valid() =>
        generation == _sampleGeneration && _canSample &&
        (initialChannel == null || channel == initialChannel) && _source == sourceKey &&
        source.attached && identical(source.frame, layer);

    _sampling = true;
    try {
      final ratio = key.$3;
      final image = await layer.toImage(key.$2, pixelRatio: ratio);
      final width = image.width, height = image.height;
      final ByteData? bytes;
      try {
        if (!valid()) return;
        bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      } finally {
        image.dispose();
      }
      final destination = initialChannel ?? await binding!.future;
      if (bytes == null || destination == null || destination != channel || !valid()) return;
      _sampleKey = key;
      final pixels = Uint8List.sublistView(bytes);
      if (_frameWidth == width && equalBackdropPixels(_sentFrame, pixels)) return;
      if (_liveNavigation) _nativeTrackHasFrame = true;
      _sentFrame = pixels;
      _frameWidth = width;
      await send(destination, {
        'image': pixels,
        if (ratio != _density) 'sampleScale': ratio / _density,
        'width': width,
        'height': height,
      });
      if (mounted && widget.onPainted != null && destination == channel) {
        await destination.invokeMethod<void>('awaitDraw');
        if (mounted && channel == destination) widget.onPainted?.call();
      }
      if (mounted && widget.panel && !_panelSampled && destination == channel) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && destination == channel && !_panelSampled) {
            setState(() => _panelSampled = true);
          }
        });
        WidgetsBinding.instance.scheduleFrame();
      }
    } finally {
      _sampling = false;
      if (mounted && _pending) {
        _pending = false;
        // Only the newest completed scene matters. Never queue readbacks
        // behind previous frames or wait for another scroll tick to settle.
        if (_canSample && (widget.onAnswer == null || _sentFrame == null)) {
          _sample();
        }
      }
    }
  }

  Completer<void>? _initialDraw;
  @override
  void initState() {
    super.initState();
    if (widget.control.part == _Part.tab && !LensContentWarp.isReady) {
      LensContentWarp.preWarm().then((_) {
        if (mounted && !_localTrack && _liveNavigation && LensContentWarp.isReady) {
          setState(_syncSampling);
        }
      });
    }
    final pending = NativeBackdrop._starting;
    if (pending != null) {
      _initialDraw = Completer<void>();
      pending.add(_initialDraw!);
    }
  }

  void _finishDraw() {
    _releaseSwitch();
    final draw = _initialDraw;
    _initialDraw = null;
    if (draw == null || draw.isCompleted) return;
    NativeBackdrop._starting?.remove(draw);
    draw.complete();
  }

  Future<void> _configureFirstFrame(
    MethodChannel current,
    Future<void>? textureSized,
  ) async {
    try {
      await update();
      if (mounted && current == channel &&
          (_waitForSurface || (_initialDraw != null && NativeBackdrop._starting != null))) {
        await current.invokeMethod<void>('awaitDraw');
        if (textureSized != null && mounted && current == channel) {
          // RenderAndroidView skips painting until its asynchronous resize
          // completes. Keep the original hit path through the first paint.
          await textureSized;
          if (!mounted || current != channel) return;
          await WidgetsBinding.instance.endOfFrame;
        }
        if (mounted && current == channel && _waitForSurface) {
          setState(() => _foregroundReady = true);
          // A pointer can predate the texture. Mirror its current pressure
          // without replacing the Flutter spring mid-gesture.
          if (_waitForToggle && _togglePreview != null) await update();
        }
      }
    } on MissingPluginException {
      if (mounted && current == channel) rethrow;
    } finally {
      if (current == channel) _finishDraw();
    }
  }

  void bind(int id, [Map<String, Object?>? initial, Future<void>? textureSized]) {
    if (!mounted) return;
    channel?.setMethodCallHandler(null);
    final current = MethodChannel('$type/$id');
    channel = current;
    current.setMethodCallHandler((call) async {
      if (!mounted || current != channel) return;
      if (call.method != 'change' || _waitForToggle) return;
      final v = (call.arguments as num).toDouble();
      if (widget.onAnswer != null) {
        widget.onAnswer!(v == 1);
        return;
      }
      control.tap?.call();
      control.select?.call(v.round());
      control.onSlide?.call(v);
    });
    _panelSampled = false;
    _foregroundReady = false;
    _nativeToggleActive = false;
    if (widget.onPainted == null || _binding == null) {
      _resetSampler(clearFrame: true);
    } else {
      _binding!.complete(current);
      _binding = null;
    }
    sent = initial;
    lastIcons = null;
    _configureFirstFrame(current, textureSized);
    if (_watching) {
      _queueSampleFrame();
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  @override
  void didUpdateWidget(_NativeGlass oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.control.part != control.part) _syncSampling();
    if (_waitForToggle) {
      final changed = oldWidget.control.value != control.value;
      final interrupted = _togglePreview != null && (changed || control.select == null);
      if (interrupted) {
        _toggleInput.reset();
        _togglePreview = null;
        _holdWarmup(false);
      }
      if (changed || interrupted) {
        if (_foregroundReady && !_toggleMotion._toggleMoving) {
          _nativeToggleActive = true;
        } else if (!_useToggleTexture && _toggleMotion._allocated.isNotEmpty) {
          // A gesture creates the motion drivers. A value restored before
          // the first gesture is already drawn by the resting face.
          _toggleMotion._syncToggle(oldWidget.control.value);
        }
      }
    }
    if (_waitForSlider) {
      _holdWarmup(control.sliderPressed == true);
    } else if (!_waitForToggle || control.select == null) {
      _holdWarmup(false);
    }
    if (!_inlineControl) {
      _waiting.remove(this);
      _releaseSwitch();
    }
    update();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // In-line controls use their own track as backdrop. Hybrid composition
    // otherwise switches the entire Flutter surface on the last pop frame.
    isolated = NativeBackdrop.isolated(context) ||
        (defaultTargetPlatform == TargetPlatform.android &&
            (control.part == _Part.toggle || control.part == _Part.slider));
    final androidTexture = isolated && defaultTargetPlatform == TargetPlatform.android;
    paused = androidTexture && BackdropSampling.pausedOf(context);
    if (_drawingSwitch == this && (paused || !TickerMode.valuesOf(context).enabled)) {
      _releaseSwitch();
    }
    final scrolling = androidTexture
        ? Scrollable.maybeOf(context)?.position.isScrollingNotifier
        : null;
    if (_scrolling != scrolling) {
      _scrolling?.removeListener(_scrollChanged);
      _scrolling = scrolling;
      _scrolling?.addListener(_scrollChanged);
    }
    // Isolated textures are already composited by Flutter's opacity and blur.
    // Sampling only needs to read visibility when a frame is requested.
    focus = isolated ? null : context.dependOnInheritedWidgetOfExactType<GlassFocus>();
    final nextDark = Theme.of(context).brightness == Brightness.dark;
    if (dark != nextDark) _resetSampler(clearFrame: true);
    dark = nextDark;
    _syncSampling();
    update();
  }

  @override
  void dispose() {
    _scrolling?.removeListener(_scrollChanged);
    _waiting.remove(this);
    _holdWarmup(false);
    _finishDraw();
    _resetSampler(clearFrame: true);
    _binding?.complete(null);
    _binding = null;
    channel?.setMethodCallHandler(null);
    channel = null;
    super.dispose();
  }

  Widget _sliderFace() => LayoutBuilder(
          builder: (context, box) => _sliderTrack(
            width: box.maxWidth,
            height: box.maxHeight,
            fraction: control.value.clamp(0.0, 1.0),
            inset: 0,
            on: dark ? const Color(0xff0091ff) : const Color(0xff0088ff),
            off: dark ? const Color(0x5c787880) : const Color(0x33787878),
            thumb: const DecoratedBox(
              decoration: _sliderContact,
              child: DecoratedBox(decoration: BoxDecoration(
                color: CupertinoColors.white,
                borderRadius: BorderRadius.all(Radius.circular(12)),
                boxShadow: _sliderShadow,
              )),
            ),
          ),
        );

  late final _toggleInput = _ToggleInput();
  _KyantState get _toggleMotion => (widget as _AndroidToggle).motion;
  double? _togglePreview;
  double? get _nativePreview => _foregroundReady ? _togglePreview : null;
  bool _previewQueued = false;
  bool _firstToggleDrag = false;

  void _sendToggleDrag() {
    final current = channel;
    final previous = sent;
    final preview = _nativePreview;
    if (current == null || previous == null || preview == null ||
        previous['togglePreview'] == preview) return;
    previous['togglePreview'] = preview;
    unawaited(send(current, {'togglePreview': preview}));
  }

  void _previewToggle(double? next) {
    final pressing = _togglePreview == null && next != null;
    if (pressing) {
      _firstToggleDrag = true;
      _holdWarmup(true);
      // Flush a same-frame up before sending another down at the same value.
      if (sent?['togglePreview'] != null) update();
      if (!_useToggleTexture && _foregroundReady && !_toggleMotion._toggleMoving) {
        setState(() => _nativeToggleActive = true);
      }
    } else if (next == null) {
      _holdWarmup(false);
    }
    _togglePreview = next;
    if (!_useToggleTexture) {
      final first = _toggleMotion._allocated.isEmpty;
      _toggleMotion._showToggle(next);
      if (first) setState(() {});
      if (!_foregroundReady) return;
    }
    if (pressing) {
      update();
      return;
    }
    final binding = WidgetsBinding.instance;
    if (next == null) {
      // didUpdateWidget sends an accepted change and release together. A
      // rejected change has no rebuild, so flush its release after this frame.
      binding.addPostFrameCallback((_) {
        if (mounted && _waitForToggle && _togglePreview == null) update();
      });
      binding.ensureVisualUpdate();
    } else if (_firstToggleDrag) {
      _firstToggleDrag = false;
      _sendToggleDrag();
    } else if (!_previewQueued) {
      _previewQueued = true;
      binding.scheduleFrameCallback((_) {
        _previewQueued = false;
        if (mounted && _waitForToggle) _sendToggleDrag();
      });
    }
  }

  Widget _toggleHost(Widget child) =>
      _toggleInput.wrap(context, control, _previewToggle, child);

  @override
  Widget build(BuildContext context) {
    if (_inlineControl && !_admitted) {
      if (!paused && TickerMode.valuesOf(context).enabled) {
        _waiting.add(this);
        _scheduleSwitch();
      } else {
        _waiting.remove(this);
      }
      final face = Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
        if (_waitForSlider) _sliderFace() else _ToggleFace(control, dark, _toggleMotion),
      ]);
      return _waitForToggle ? _toggleHost(face) : face;
    }
    final sampledPanel = widget.panel && isolated && _hasSheetSource &&
        (control.settings?.blur ?? 0) > 0;
    final pad = overscan;
    final direction = Directionality.of(context);
    final Set<Factory<OneSequenceGestureRecognizer>> gestures;
    if (widget.onAnswer != null || control.part == _Part.tab || control.part == _Part.slider || control.chrome) {
      gestures = const {
        Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
      };
    } else if (control.part == _Part.toggle && !_waitForToggle) {
      gestures = const {
        Factory<HorizontalDragGestureRecognizer>(HorizontalDragGestureRecognizer.new),
      };
    } else {
      gestures = const {};
    }
    final pane = context.getInheritedWidgetOfExactType<BackdropSampling>();
    // Android applies creationParams before the view is attached. Compare
    // against that snapshot so changes made while creating still get sent.
    final initialControl = _inlineControl || widget.onPainted != null ? sent ?? configuration : null;
    final PlatformViewCreatedCallback onCreated =
        initialControl == null ? bind : (id) => bind(id, initialControl);
    final view = defaultTargetPlatform == TargetPlatform.iOS
        ? UiKitView(
            viewType: type,
            creationParams: sent ?? configuration,
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: bind,
            gestureRecognizers: gestures)
        : isolated && (_inlineControl || pane != null || _scrolling != null)
        ? PlatformViewLink(
            key: ValueKey(direction),
            viewType: type,
            surfaceFactory: (_, controller) => AndroidViewSurface(
              controller: controller as AndroidViewController,
              gestureRecognizers: gestures,
              hitTestBehavior: PlatformViewHitTestBehavior.opaque,
            ),
            onCreatePlatformView: (params) {
              final view = PlatformViewsService.initAndroidView(
                id: params.id,
                viewType: type,
                layoutDirection: direction,
                creationParams: initialControl ?? configuration,
                creationParamsCodec: const StandardMessageCodec(),
                onFocus: () => params.onFocusChanged(true),
              );
              view.addOnPlatformViewCreatedListener(params.onPlatformViewCreated);
              final controller = _GlassTextureController(
                view, () => paused || _scrolling?.value == true,
              );
              if (_inlineControl) {
                final ready = controller.sized;
                view.addOnPlatformViewCreatedListener(
                  (id) => bind(id, initialControl, ready),
                );
              } else {
                view.addOnPlatformViewCreatedListener(onCreated);
              }
              return controller;
            },
          )
        : isolated
        ? AndroidView(
            viewType: type,
            layoutDirection: direction,
            creationParams: initialControl ?? sent ?? configuration,
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: onCreated,
            gestureRecognizers: gestures)
        : PlatformViewLink(
            viewType: type,
            surfaceFactory: (_, controller) => AndroidViewSurface(
                controller: controller as AndroidViewController,
                gestureRecognizers: gestures,
                hitTestBehavior: PlatformViewHitTestBehavior.opaque),
            onCreatePlatformView: (params) {
              final controller = PlatformViewsService.initExpensiveAndroidView(
                  id: params.id,
                  viewType: type,
                  layoutDirection: direction,
                  creationParams: configuration,
                  creationParamsCodec: const StandardMessageCodec(),
                  onFocus: () => params.onFocusChanged(true));
              controller.addOnPlatformViewCreatedListener(
                  params.onPlatformViewCreated);
              controller.addOnPlatformViewCreatedListener(bind);
              controller.create();
              return controller;
            });
    Widget surface = view;
    if (_waitForSlider) {
      final width = widget.surfaceSize?.width;
      if (width != null) {
        // A changing percentage label resizes the track during a drag. Keep
        // the texture alive and resize just the end-aligned Compose content.
        if (width > _trackBufferWidth || _trackBufferWidth - width > 4 * pad) {
          _trackBufferWidth = width + 2 * pad;
        }
        final buffer = _trackBufferWidth + 2 * pad;
        surface = OverflowBox(
          alignment: AlignmentDirectional.centerEnd,
          minWidth: buffer,
          maxWidth: buffer,
          child: view,
        );
      }
      surface = IgnorePointer(
        ignoring: !_foregroundReady || control.sliderPressed != null,
        child: surface,
      );
    }
    // Android can post an empty producer buffer after its first onDraw.
    // Keep the same resting face until a gesture or a value change starts.
    final showSurface = _waitForToggle
        ? _useToggleTexture
        : (!sampledPanel || _panelSampled) && (!_waitForSurface || _foregroundReady);
    final layers = Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
      if (_localTrack)
        BackdropLensSampler(
          radius: control.tabs!.barHeight / 2,
          sampleSigma: control.tabs!.settings?.blur ?? 2.95,
          child: const SizedBox.expand(),
        ),
      // The texture is empty until the first Compose draw. Preserve the
      // existing material's tint and shadow under the Flutter foreground.
      if (_waitForToggle && !_useToggleTexture)
        _ToggleFace(control, dark, _toggleMotion)
      else if (_waitForSlider && !_foregroundReady)
        _sliderFace()
      else if (_waitForSurface && (!_foregroundReady || (sampledPanel && !_panelSampled)))
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(decoration: BoxDecoration(
              color: control.settings!.glassColor,
              borderRadius: BorderRadius.circular(widget.radius ?? 22),
              boxShadow: control.settings!.shadow?.map((shadow) => BoxShadow(
                color: shadow.color, offset: shadow.offset,
                blurRadius: shadow.blurRadius, spreadRadius: shadow.spreadRadius,
                blurStyle: ui.BlurStyle.outer,
              )).toList(growable: false),
            )),
          ),
        ),
      if (sampledPanel && !_panelSampled &&
          context.dependOnInheritedWidgetOfExactType<LocalBackdropScope>()?.platformView != true)
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.radius ?? 0),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: control.settings!.blur,
                sigmaY: control.settings!.blur,
              ),
              blendMode: BlendMode.src,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      Positioned(
        key: const ValueKey('glass-view'),
        left: -pad, right: -pad, top: -pad, bottom: -pad,
        child: sampledPanel || _waitForSurface
            ? Opacity(
                // Drain the initial clear buffer before culling a resting
                // toggle. _configureFirstFrame waits for size, draw and paint.
                opacity: showSurface ? 1 : _waitForToggle && _foregroundReady ? 0 : 1 / 255,
                child: surface,
              )
            : surface,
      ),
      if (control.child != null)
        IgnorePointer(child: Center(child: control.child)),
    ]);
    return _waitForToggle ? _toggleHost(layers) : layers;
  }
}
