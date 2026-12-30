import '../../widgets/mobile_drawer_motion.dart';
import '../../widgets/ecjtu_scaled_surface.dart';
import '../../widgets/ecjtu_mobile_workspace.dart' show EcjtuPaneMotion;
import '../../widgets/mobile_chrome_button.dart';
import '../../widgets/mobile_sheet.dart' show MobileSheetUnderlay;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling, LocalBackdropScope, NativeBackdropStack;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  static Widget returnButton(VoidCallback onBack) => Builder(
    builder: (context) => MobileChromeButton(
      settings: MobileChromeButton.aiToolbar(context),
      inScene: true,
      icon: Icon(CupertinoIcons.chevron_right, size: 21,
          color: MobileChromeButton.ink(context), semanticLabel: '收起侧栏'),
      onTap: onBack,
    ),
  );

  static Widget chrome(Widget child) => child;
  static Widget sourceActions(Widget child) => child;
  static Widget history(Widget child, {bool footer = false}) => child;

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
    if (_controller.isCompleted) return;
    _controller.animateTo(1, duration: MobileDrawerMotion.restore,
        curve: Curves.easeOutCubic);
  }


  @override
  void initState() {
    super.initState();
    if (widget.open) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.open) _portal.show();
      });
    }
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) {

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
    duration: MobileDrawerMotion.duration,
    reverseDuration: MobileDrawerMotion.duration,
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
      _controller.animateTo(1, curve: MobileDrawerMotion.curve);
    } else {
      _controller.animateBack(0, curve: MobileDrawerMotion.curve);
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


      return OverlayPortal(
        overlayLocation: OverlayChildLocation.nearestOverlay,
        controller: _portal,
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _controller,
            child: _watchPane(RepaintBoundary(child: widget.chat)),
            builder: (context, chat) {
              final full = EcjtuPaneMotion.fullScreenOf(context) ??
                  bounds.maxWidth >= MediaQuery.sizeOf(context).width - 1;
              final fraction = full || bounds.maxWidth <= 0
                  ? 1.0
                  : math.min(288.0, math.max(0.0, bounds.maxWidth - 36)) / bounds.maxWidth;
              return BackdropSampling(
                paused: BackdropSampling.pausedOf(context) || _controller.isAnimating || _dragging,
                child: MobileDrawerMotion.push(_controller.value * fraction, chat!),
              );
            },
          ),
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
              Overlay.of(context).context.findRenderObject()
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
                child: const SizedBox.expand(),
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
                    onTap: () {},
                    onHorizontalDragStart: (_) {
                      if (!widget.open || width <= 0 || _controller.value == 0) return;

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
                      if (MobileDrawerMotion.shouldDismiss(_controller.value, velocity)) {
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
              return FractionalTranslation(
                translation: Offset(MobileDrawerMotion.offset(_controller.value), 0),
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
