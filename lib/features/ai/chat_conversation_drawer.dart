import '../../widgets/ios_glass.dart';
import '../../platform/ios_platform.dart';
import 'dart:ui' as ui;
import '../../widgets/ecjtu_scaled_surface.dart';
import '../../widgets/ecjtu_mobile_workspace.dart' show EcjtuPaneMotion, PaneGlassPulse;
import '../../widgets/mobile_chrome_button.dart';
import '../../widgets/mobile_sheet.dart' show MobileSheetUnderlay;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling, GlassFocus, LocalBackdropScope, NativeBackdropStack;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class _HistoryMotion extends InheritedWidget {
  const _HistoryMotion({
    required this.progress,
    required this.closing,
    required this.offset,
    required this.toolbarFloatEnabled,
    required super.child,
  });

  final double progress, offset;
  final bool closing;
  final bool? toolbarFloatEnabled;

  @override
  bool updateShouldNotify(_HistoryMotion old) =>
      progress != old.progress ||
      closing != old.closing ||
      offset != old.offset ||
      toolbarFloatEnabled != old.toolbarFloatEnabled;
}

class _DrawerChrome extends InheritedWidget {
  const _DrawerChrome({required this.opacity, required this.progress, required super.child});
  final Animation<double> opacity;
  final Animation<double>? progress;

  @override
  bool updateShouldNotify(_DrawerChrome oldWidget) =>
      oldWidget.opacity != opacity || oldWidget.progress != progress;
}

class AiChatConversationDrawer extends StatefulWidget {
  const AiChatConversationDrawer({
    super.key,
    required this.chat,
    required this.open,
    required this.onClose,
    required this.drawer,
    this.covered = false,
    this.portal,
    this.prewarm = false,
    this.toolbarFloatEnabled,
  });
  final bool covered;
  final OverlayPortalController? portal;
  final bool prewarm;
  final bool? toolbarFloatEnabled;

  static Widget sourceActions(Widget child) => Builder(builder: (context) {
    final progress = context.dependOnInheritedWidgetOfExactType<_DrawerChrome>()?.progress;
    if (progress == null) return child;
    Widget actions(bool visible) => Visibility(
      visible: visible,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: child,
    );
    late final shown = actions(true);
    late final hidden = actions(false);
    return AnimatedBuilder(
      animation: progress,
      builder: (_, _) => progress.value == 0 ? shown : hidden,
    );
  });

  static Widget slide(Widget child) => Builder(builder: (context) {
    final motion = context.dependOnInheritedWidgetOfExactType<_HistoryMotion>();
    if (motion == null) return child;
    return Transform.translate(offset: Offset(motion.offset, 0), child: child);
  });

  static Widget returnButton(VoidCallback onBack) => Builder(builder: (context) {
    final motion = context.dependOnInheritedWidgetOfExactType<_HistoryMotion>();
    final ink = MobileChromeButton.ink(context);
    final arrow = Icon(CupertinoIcons.chevron_right, size: 21, color: ink,
        semanticLabel: '收起侧栏');
    Widget button(Widget icon, {double? extent}) => MobileChromeButton(
      trailingAperture: extent == null ? null : Rect.fromLTRB(92 - extent, 0, 92, 44),
      settings: MobileChromeButton.aiToolbar(context),
      inScene: true,
      icon: icon,
      onTap: onBack,
    );
    if (motion == null || motion.toolbarFloatEnabled == null) {
      return history(button(arrow));
    }

    final p = motion.progress;
    if (IosPlatform.usesSystemGlass) {
      return Offstage(
        offstage: p == 0,
        child: IosGlassToolbar(reservePair: true, color: ink, actions: [
          if (p < .5) ...[
            ('rectangle.on.rectangle', '小窗对话', motion.toolbarFloatEnabled! ? onBack : null),
            ('xmark', '关闭 AI 聊天', onBack),
          ] else ('chevron.right', '收起侧栏', onBack),
        ]),
      );
    }
    // Use the same spatial phase for an interrupted drag and its return.
    final progress = Curves.easeInOut.transform(const Interval(0, .92).transform(p));
    final width = 92 - 48 * progress;
    final arrowOpacity = const Interval(.14, .61, curve: Curves.easeInOut).transform(p);
    final extra = 1 - const Interval(0, .40, curve: Curves.easeOut).transform(p);
    final blur = 1.6 * (1 - (2 * arrowOpacity - 1).abs());
    return Offstage(
      offstage: p == 0,
      child: Transform.scale(
        alignment: Alignment(1 - 44 / width, 0),
        scale: 1 + (PaneGlassPulse.scaleAt(p) - 1) * .32,
        child: SizedBox(
          width: width,
          height: 44,
          child: button(AiToolbarActions.content(
            width: width,
            first: ChromeReveal(
              opacity: extra,
              sigma: 2 * (1 - extra),
              child: AiToolbarIcon(CupertinoIcons.rectangle_on_rectangle,
                  size: 21,
                  color: motion.toolbarFloatEnabled! ? ink : ink.withValues(alpha: .45)),
            ),
            second: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                ChromeReveal(
                  opacity: 1 - arrowOpacity,
                  sigma: blur,
                  child: AiToolbarIcon(CupertinoIcons.xmark, size: 21, color: ink),
                ),
                ChromeReveal(opacity: arrowOpacity, sigma: blur, child: arrow),
              ],
            ),
          ), extent: width),
        ),
      ),
    );
  });

  static Widget history(Widget child, {bool footer = false}) {
    final retained = RepaintBoundary(child: child);
    Widget filtered(double alpha, double sigma) => GlassFocus(
      opacity: alpha,
      sigma: sigma,
      child: Opacity(
        opacity: alpha,
        child: ImageFiltered(
          enabled: !IosPlatform.usesSystemGlass && sigma > .2,
          imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: retained,
        ),
      ),
    );
    late final revealed = filtered(1, 0);
    return Builder(builder: (ctx) {
      final motion = ctx.dependOnInheritedWidgetOfExactType<_HistoryMotion>();
      if (motion == null) return child;
      final p = motion.progress;
      final alpha = footer
          ? (motion.closing
                ? const Interval(.02, .48, curve: Curves.easeOut)
                : const Interval(.06, .42, curve: Curves.easeOut))
              .transform(p)
          : const Interval(0, .42, curve: Curves.easeOut).transform(p);
      final sigma = footer
          ? 4 * (1 - alpha)
          : 6 * (1 - const Interval(0, .62, curve: Curves.easeOutCubic).transform(p));
      return alpha == 1 && sigma == 0 ? revealed : filtered(alpha, sigma);
    });
  }

  static Widget chrome(Widget child) => Builder(builder: (context) {
    final motion = context.dependOnInheritedWidgetOfExactType<_DrawerChrome>();
    if (motion == null) return child;
    final parent = context.dependOnInheritedWidgetOfExactType<GlassFocus>();
    final paused = BackdropSampling.pausedOf(context);
    Widget filtered(double alpha) {
      final sigma = 7.0 * (1 - alpha);
      return GlassFocus(
        sigma: (parent?.sigma ?? 0) + sigma,
        opacity: (parent?.opacity ?? 1) * alpha,
        child: BackdropSampling(
          paused: paused || alpha < 1,
          child: Opacity(
            opacity: alpha,
            child: ImageFiltered(
              enabled: !IosPlatform.usesSystemGlass && sigma > .05,
              imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: child,
            ),
          ),
        ),
      );
    }

    late final hidden = filtered(0);
    return AnimatedBuilder(
      animation: motion.opacity,
      builder: (_, _) {
        final alpha = motion.opacity.value;
        return alpha == 0 ? hidden : filtered(alpha);
      },
    );
  });

  final Widget chat, drawer;
  final bool open;
  final VoidCallback onClose;
  @override
  State<AiChatConversationDrawer> createState() =>
      _AiChatConversationDrawerState();
}

class _AiChatConversationDrawerState extends State<AiChatConversationDrawer>
    with SingleTickerProviderStateMixin {
  late var _portal = widget.portal ?? OverlayPortalController();
  bool _dragging = false;
  double? _dragStart;
  // Keep the same curves through direction changes until the next endpoint.
  late bool _fromOpen;
  late bool _hasOpened = widget.open;
  bool _warmupQueued = false;
  bool _canWarm = false;
  Object? _panelInputs;
  Widget? _panel;

  void _releasePanel() {
    _panel = null;
    _panelInputs = null;
    _portal.hide();
  }

  void _syncWarmup() {
    if (_warmupQueued || _hasOpened || _portal.isShowing == _canWarm) return;
    _warmupQueued = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _warmupQueued = false;
      if (!mounted || _hasOpened || _portal.isShowing == _canWarm) return;
      if (!_canWarm) {
        _releasePanel();
        return;
      }
      // A pending frame belongs to navigation, scrolling or another update.
      // Observe it without requesting frames just to poll for idle time.
      if (binding.hasScheduledFrame || binding.transientCallbackCount != 0) {
        _syncWarmup();
        return;
      }
      _portal.show();
    });
  }

  Widget _watchPane(Widget chat) => Builder(
    builder: (context) {
      if (!_hasOpened) {
        final pane = EcjtuPaneMotion.of(context);
        final active =
            widget.prewarm &&
            !widget.covered &&
            TickerMode.valuesOf(context).enabled;
        _canWarm =
            active &&
            (pane == null ||
                (!pane.closing && pane.chromeProgress == 1) ||
                (_portal.isShowing && pane.chromeProgress > 0));
        _syncWarmup();
      }
      return chat;
    },
  );

  void _restore() {
    if (!_dragging || !widget.open) return;
    _dragging = false;
    if (_controller.isCompleted) {
      _dragStart = null;
      return;
    }
    _controller.animateTo(1, duration: const Duration(milliseconds: 190),
        curve: Curves.easeOutCubic);
  }

  late final _chromeOpacity = _controller.drive(Animatable<double>.fromCallback((p) {
    final curve = _fromOpen
        ? const Interval(.18, 1, curve: Curves.easeInCubic)
        : const Interval(0, .35, curve: Curves.easeOut);
    return 1 - curve.transform(p);
  }));

  static const _reveal = Interval(0, .72, curve: Curves.easeOutCubic);

  double _slideDistance(double p, double width) {
    // Take over at the painted offset, even halfway through the short entrance.
    final start = _dragStart ?? p;
    final anchor = math.max(start, p);
    final reveal = _fromOpen ? anchor : _reveal.transform(anchor);
    return 12 * (1 - reveal) + width * (anchor - p);
  }

  @override
  void initState() {
    super.initState();
    _fromOpen = widget.open;
    if (widget.open) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.open) _portal.show();
      });
    }
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _fromOpen = true;
        _dragStart = _dragging ? 1 : null;
      }
      if (status == AnimationStatus.dismissed) {
        _fromOpen = false;
        _dragStart = null;
        _dragging = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              !widget.open &&
              _controller.isDismissed &&
              _portal.isShowing) {
            _releasePanel();
            // Re-arm on the next pane update. Scheduling a rebuild here
            // recreates the just-dismissed history during the same transition.
            _hasOpened = false;
            _canWarm = false;
          }
        });
      }
    });
  }

  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 275),
    reverseDuration: const Duration(milliseconds: 245),
    value: widget.open ? 1 : 0,
  );
  @override
  void didUpdateWidget(AiChatConversationDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open != widget.open) {
      _dragging = false;
      if (widget.open) {
        // A standalone drawer may be opened only through its widget flag.
        // An already-attached portal keeps the laid-out list and its location.
        if (!_portal.isShowing) _portal = OverlayPortalController()..show();
        _hasOpened = true;
      }
      _animate();
    }
  }

  void _animate() {
    if (widget.covered || WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) {
      _controller.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _controller.animateTo(1);
    } else {
      _controller.animateBack(0, duration: Duration(milliseconds:
          (245 * _controller.value).round().clamp(140, 245)), curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final platform = Theme.of(context).platform;
      if (platform != TargetPlatform.iOS &&
          platform != TargetPlatform.android) {
        return _buildLocal(context, bounds);
      }
      final dark = Theme.of(context).brightness == Brightness.dark;

      final background = Theme.of(context).scaffoldBackgroundColor;
      final floatEnabled = EcjtuPaneMotion.fullScreenOf(context) == false
          ? null
          : widget.toolbarFloatEnabled;
      return OverlayPortal(
        overlayLocation: OverlayChildLocation.rootOverlay,
        controller: _portal,
        child: _DrawerChrome(
          opacity: _chromeOpacity,
          progress: floatEnabled == null ? null : _controller,
          child: _watchPane(RepaintBoundary(child: widget.chat)),
        ),
        overlayChildBuilder: (overlayContext) {
          if (widget.covered || (!_hasOpened && !widget.prewarm)) {
            _panel = null;
            _panelInputs = null;
            return const SizedBox.shrink();
          }
          final fullScreen = _hasOpened
              ? EcjtuPaneMotion.of(overlayContext)?.fullScreen
              : EcjtuPaneMotion.fullScreenOf(overlayContext);
          final box = context.findRenderObject() as RenderBox;
          final overlayBox =
              Overlay.of(context, rootOverlay: true).context.findRenderObject()
                  as RenderBox;
          final origin = box.localToGlobal(Offset.zero, ancestor: overlayBox);
          final end = box.localToGlobal(
            Offset(bounds.maxWidth, bounds.maxHeight),
            ancestor: overlayBox,
          );
          final extendsToWindow =
              fullScreen ?? (end.dx - origin.dx >= overlayBox.size.width - 1);
          final width = extendsToWindow
              ? overlayBox.size.width
              : math.min(288.0, math.max(0.0, end.dx - origin.dx - 36));
          final left = extendsToWindow ? 0.0 : origin.dx;
          final top = extendsToWindow ? 0.0 : origin.dy;
          final height = extendsToWindow
              ? overlayBox.size.height
              : end.dy - origin.dy;
          Widget scrim(double veil) => BackdropFilter(
            enabled: veil > .001,
            filter: ui.ImageFilter.blur(sigmaX: 12 * veil, sigmaY: 12 * veil),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    (dark ? const Color(0xff19191c) : const Color(0xffe8e8ea))
                        .withValues(alpha: .96 * veil),
                    background.withValues(alpha: .83 * veil),
                    background.withValues(alpha: .52 * veil),
                  ],
                  stops: const [0, .65, 1],
                ),
              ),
            ),
          );
          late final fullScrim = scrim(1);
          final barrier = Positioned(
            left: left,
            top: top,
            width: extendsToWindow ? width : end.dx - origin.dx,
            height: height,
            child: Semantics(
              button: true,
              label: '关闭对话记录',
              child: GestureDetector(
                key: const ValueKey('ai-conversation-scrim'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.onClose,
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (_, _) {
                      final p = _controller.value;
                      final veil = _fromOpen
                          ? p
                          : const Interval(0, .42, curve: Curves.easeOutCubic)
                              .transform(p);
                      return veil == 1 ? fullScrim : scrim(veil);
                    },
                  ),
                ),
              ),
            ),
          );
          final media = MediaQuery.of(
            overlayContext,
          ).copyWith(size: Size(width, height));
          final padding = extendsToWindow
              ? EdgeInsets.only(
                  top: math.max(0, origin.dy),
                  bottom: math.max(0, overlayBox.size.height - end.dy),
                )
              : EdgeInsets.zero;
          final scale = (end.dx - origin.dx) / bounds.maxWidth;
          final inputs = (widget.drawer, widget.onClose, media, padding, scale);
          if (inputs != _panelInputs) {
            _panelInputs = inputs;
            _panel = null;
          }
          final panel = AnimatedBuilder(
            animation: _controller,
            child: _panel ??= MediaQuery(
              data: media,
              child: Semantics(
                namesRoute: true,
                label: '对话记录',
                child: Listener(
                  onPointerCancel: (_) => _restore(),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onClose,
                    onHorizontalDragStart: (_) {
                      if (!widget.open || width <= 0 || _controller.value == 0) return;
                      _dragStart ??= _controller.value;
                      _dragging = true;
                      _controller.stop();
                    },
                    onHorizontalDragUpdate: (details) {
                      if (!_dragging || !widget.open) return;
                      _controller.value =
                          (_controller.value + details.primaryDelta! / width)
                              .clamp(.01, 1.0);
                    },
                    onHorizontalDragCancel: _restore,
                    onHorizontalDragEnd: (details) {
                      if (!_dragging || !widget.open) return;
                      final velocity = details.primaryVelocity ?? 0;
                      if (velocity < -400 ||
                          (velocity <= 400 && _controller.value < .5)) {
                        _dragging = false;
                        widget.onClose();
                      } else {
                        _restore();
                      }
                    },
                    child: Material(
                      key: const ValueKey('ai-conversation-drawer'),
                      type: MaterialType.transparency,
                      child: Padding(
                        padding: padding,
                        child: EcjtuScaledSurface(
                          scale: scale,
                          child: Overlay.wrap(
                            clipBehavior: Clip.none,
                            child: RepaintBoundary(
                              child: LocalBackdropScope(child: widget.drawer),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            builder: (context, history) {
              final progress = _controller.value;
              final distance = _slideDistance(progress, width);
              return _HistoryMotion(
                progress: progress,
                closing: _fromOpen,
                offset: -distance / (scale > 0 ? scale : 1),
                toolbarFloatEnabled: floatEnabled,
                child: history!,
              );
            },
          );
          final stack = NativeBackdropStack(
            sheet: true,
            children: [
              barrier,
              Positioned(
                top: top,
                height: height,
                left: left,
                width: width,
                child: panel,
              ),
            ],
          );
          final paused = BackdropSampling(paused: true, child: stack);
          final active = BackdropSampling(paused: false, child: stack);
          final suspended = !_hasOpened || BackdropSampling.pausedOf(overlayContext);
          Widget overlayBuilder = AnimatedBuilder(
            animation: _controller,
            builder: (_, _) {
              final p = _controller.value;
              return ExcludeSemantics(
                excluding: p == 0,
                child: suspended || (p > 0 && p < 1) ? paused : active,
              );
            },
          );
          if (extendsToWindow && platform == TargetPlatform.android) {
            overlayBuilder = AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                systemStatusBarContrastEnforced: false,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarContrastEnforced: false,
                systemNavigationBarIconBrightness: dark
                    ? Brightness.light
                    : Brightness.dark,
                statusBarIconBrightness: dark
                    ? Brightness.light
                    : Brightness.dark,
              ),
              child: overlayBuilder,
            );
          }
          return Visibility(
            visible: _hasOpened,
            maintainState: true,
            child: extendsToWindow
                ? MobileSheetUnderlay(child: overlayBuilder)
                : overlayBuilder,
          );
        },
      );
    },
  );

  late final _localSlide = _controller.drive(
    Tween<Offset>(begin: const Offset(-1, 0), end: Offset.zero),
  );

  Widget _buildLocal(BuildContext context, BoxConstraints bounds) {
    final colors = Theme.of(context).colorScheme;
    final width = math.min(288.0, math.max(0.0, bounds.maxWidth - 36));
    final chat = RepaintBoundary(child: widget.chat);
    final closed = Stack(fit: StackFit.expand, children: [chat]);
    late final opened = Stack(
      fit: StackFit.expand,
      children: [
        chat,
        Positioned.fill(
          child: Semantics(
            button: true,
            label: '关闭对话记录',
            child: GestureDetector(
              key: const ValueKey('ai-conversation-scrim'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onClose,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, _) => ColoredBox(
                  color: Colors.black.withValues(alpha: _controller.value * .25),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          bottom: 0,
          left: 0,
          width: width,
          child: SlideTransition(
            position: _localSlide,
            child: RepaintBoundary(
              child: Builder(
                builder: (ctx) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(
                    size: Size(width, bounds.maxHeight),
                  ),
                  child: Material(
                    key: const ValueKey('ai-conversation-drawer'),
                    color: colors.surface,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          right: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                      child: widget.drawer,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    return ClipRect(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, _) => _controller.value > 0 || widget.open ? opened : closed,
      ),
    );
  }
}
