import 'package:liquid_glass_widgets/kyant_backdrop.dart'
    show BackdropPageMotion, BackdropSampling;
import 'ecjtu_navigation_motion.dart' show EcjtuLocalChromeMotion, EcjtuPageSlideSurface;
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'ecjtu_mobile_workspace.dart';
import 'ecjtu_native_controls.dart';
import 'ecjtu_back_gesture.dart';
import '../theme/ecjtu_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;

typedef ToolbarPhase = ({bool entering, double progress});

/// The floating toolbar is a sibling of the retained pages.
class EcjtuRetainedToolbar extends StatefulWidget {
  const EcjtuRetainedToolbar({
    super.key,
    required this.rootPage,
    required this.visible,
    required this.sideInset,
    required this.child,
  });

  final String? rootPage;
  final bool visible;
  final double sideInset;
  final Widget child;

  static ValueListenable<ToolbarPhase>? of(BuildContext context, {bool symbol = false}) {
    final host = context.findAncestorStateOfType<_EcjtuRetainedToolbarState>();
    if (host == null || host.widget.rootPage == null) return null;
    return symbol ? host._symbol : host._phase;
  }

  @override
  State<EcjtuRetainedToolbar> createState() => _EcjtuRetainedToolbarState();
}

class _EcjtuRetainedToolbarState extends State<EcjtuRetainedToolbar>
    with SingleTickerProviderStateMixin {
  ToolbarPhase get _settled => (entering: widget.visible, progress: 1.0);
  late final _phase = ValueNotifier<ToolbarPhase>(_settled);
  late final _symbol = ValueNotifier<ToolbarPhase>(_settled);
  // The diameter and focus samples already contain the easing. Page travel
  // runs on a different curve and can finish before the lens settles.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    value: 1,
  )..addListener(() {
    _symbol.value = (entering: _entering, progress: _pulse.value);
  });
  late bool _entering = widget.visible;
  bool _tracking = false;

  void _trackSymbol(bool tracking) {
    if (tracking) {
      _tracking = true;
      _pulse.stop();
      _symbol.value = _phase.value;
    } else if (_tracking) {
      _tracking = false;
      _symbol.value = _settled;
    }
  }

  @override
  void didUpdateWidget(EcjtuRetainedToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rootPage != oldWidget.rootPage ||
        !EcjtuNativeControls.pageSlideAnimation.value ||
        MediaQuery.disableAnimationsOf(context)) {
      _phase.value = _settled;
      _pulse.stop();
      _tracking = false;
      _symbol.value = _settled;
    } else if (widget.rootPage != null &&
        oldWidget.visible != widget.visible && !_tracking) {
      if (_pulse.isAnimating) {
        if (_entering == widget.visible) {
          _pulse.forward();
        } else {
          _pulse.reverse();
        }
      } else {
        _entering = widget.visible;
        _pulse.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _symbol.dispose();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class EcjtuRetainedPages extends StatefulWidget {
  const EcjtuRetainedPages({
    super.key,
    required this.activePage,
    required this.pageBuilder,
    this.fit = StackFit.expand,
    this.backgroundPage,
    this.foregroundWidth,
    this.freezeBackground = false,
    this.navigationOrder,
    this.navigationDepth = 0,
    this.onBack,
    this.splitDirectories = false,
    this.splitDirectoryIdentity,
  });

  final String activePage;
  final Widget Function(String page) pageBuilder;
  final StackFit fit;
  final String? backgroundPage;
  final double? foregroundWidth;
  final bool freezeBackground;
  final bool splitDirectories;
  final Object? splitDirectoryIdentity;
  final int? navigationOrder;
  final int navigationDepth;
  final FutureOr<void> Function()? onBack;

  @override
  State<EcjtuRetainedPages> createState() => _EcjtuRetainedPagesState();
}

class _EcjtuRetainedPagesState extends State<EcjtuRetainedPages>
    with SingleTickerProviderStateMixin {
  bool get _usesMobileMotion =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  late final AnimationController _transition;
  _EcjtuRetainedToolbarState? _toolbar;
  ToolbarPhase? _interrupted;
  String? _outgoing;
  bool _push = true;
  bool _canAnimate = false;
  bool _backGesture = false;
  bool _backCommitted = false;
  double _backDistanceWithoutPreview = 0;
  String? _backDestination;
  late final List<({String page, int depth})> _history;

  @override
  void initState() {
    super.initState();
    _transition = NavigationVsync.create(
        vsync: this,
        duration: _usesMobileMotion
            ? EcjtuNavigationTiming.push
            : const Duration(milliseconds: 300),
        reverseDuration: _usesMobileMotion
            ? EcjtuNavigationTiming.pop
            : const Duration(milliseconds: 300),
        value: 1,
      )
      ..addListener(_syncToolbar)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            mounted &&
            _outgoing != null &&
            !_backGesture) {
          setState(() => _outgoing = null);
        }
      });
    // Capture the initial route now. A lazy initializer first read from
    // didUpdateWidget would already see the destination and lose its parent.
    _history = [(page: widget.activePage, depth: widget.navigationDepth)];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.splitDirectories) {
      _toolbar = context.findAncestorStateOfType<_EcjtuRetainedToolbarState>();
    }
  }

  void _syncToolbar() {
    final toolbar = _toolbar;
    if (toolbar == null || !toolbar.mounted) return;
    final root = toolbar.widget.rootPage;
    if (root == null) return;
    // forward(from: 0) runs during build. The previous pose is already the
    // first frame, and the next tick will publish the new direction.
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_outgoing != null && _transition.value == 0) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncToolbar();
      });
      return;
    }
    final destination = _backDestination ?? widget.activePage;
    final entering = destination == root;
    if (!_canAnimate || _outgoing == null || (!entering && _outgoing != root)) {
      toolbar._phase.value = toolbar._settled;
      toolbar._trackSymbol(false);
      return;
    }
    final t = _slideProgress;
    final previous = _interrupted;
    if (previous == null) {
      toolbar._phase.value = (entering: entering, progress: t);
    } else {
      final end = previous.entering == entering ? 1.0 : 0.0;
      final travel = end == 0 ? Curves.easeOutQuad.transform(t) : t;
      toolbar._phase.value = (
        entering: previous.entering,
        progress: previous.progress + (end - previous.progress) * travel,
      );
    }
    toolbar._trackSymbol(_backGesture);
  }

  @override
  void didUpdateWidget(EcjtuRetainedPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    _canAnimate =
        widget.navigationOrder != null &&
        (!_usesMobileMotion || EcjtuNativeControls.pageSlideAnimation.value) &&
        !MediaQuery.disableAnimationsOf(context) &&
        (!EcjtuMobileWorkspace.usesSplitNavigation(context) ||
            widget.splitDirectories ||
            EcjtuMobileWorkspace.directoryNavigationOf(context));
    if (oldWidget.activePage == widget.activePage) {
      if (oldWidget.navigationOrder != widget.navigationOrder) {
        _history.clear();
      }
      if (_history.isEmpty || _history.last.depth != widget.navigationDepth) {
        _history.removeWhere((entry) => entry.depth >= widget.navigationDepth);
        _history.add((page: widget.activePage, depth: widget.navigationDepth));
      }
      return;
    }
    if (oldWidget.navigationOrder != widget.navigationOrder) {
      _history.clear();
    } else {
      _history.removeWhere((entry) => entry.depth >= widget.navigationDepth);
    }
    _history.add((page: widget.activePage, depth: widget.navigationDepth));
    if (_backGesture &&
        _backCommitted &&
        oldWidget.navigationOrder == widget.navigationOrder &&
        widget.activePage == _backDestination) {
      // Commit the destination without interrupting the outgoing drawing.
      _backDestination = widget.activePage;
      return;
    }
    if (_backGesture) {
      _backGesture = false;
      _backCommitted = false;
      _backDestination = null;
      _outgoing = null;
      _transition.value = 1;
      return;
    }
    final sameSplitDirectory =
        widget.splitDirectories &&
        EcjtuMobileWorkspace.usesSplitNavigation(context) &&
        widget.splitDirectoryIdentity != null &&
        widget.splitDirectoryIdentity == oldWidget.splitDirectoryIdentity;
    if (_canAnimate &&
        !sameSplitDirectory &&
        widget.navigationOrder != null &&
        widget.navigationOrder == oldWidget.navigationOrder) {
      // Retrace the current pulse instead of switching curves mid-blur.
      _interrupted = _outgoing == null ? null : _toolbar?._phase.value;
      _outgoing = oldWidget.activePage;
      _push = widget.navigationOrder == oldWidget.navigationOrder
          ? widget.navigationDepth >= oldWidget.navigationDepth
          : widget.navigationOrder! > oldWidget.navigationOrder!;
      _transition.duration = _usesMobileMotion
          ? (_push ? EcjtuNavigationTiming.push : EcjtuNavigationTiming.pop)
          : const Duration(milliseconds: 300);
      _transition.forward(from: 0);
    } else {
      _outgoing = null;
      _transition.value = 1;
    }
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  void _finishBackGesture() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_backGesture) return;
      setState(() {
        _backGesture = false;
        _backCommitted = false;
        _backDestination = null;
        _outgoing = null;
        _transition.value = 1;
      });
    });
  }

  final _visited = <String>{};
  final _pages = <String, Widget>{};
  final _media = <String, MediaQueryData>{};
  Brightness? _brightness;

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.activePage);
    // 明暗切换时只重建当前页会让保留页继续使用旧主题的组件配置，
    // 回到该页就出现“白天/黑夜组件混在一起”。这里在亮度变化时
    // 重新生成所有保留页的 widget 配置，元素和页面状态仍然复用。
    final brightness = Theme.of(context).brightness;
    if (_brightness != brightness) {
      _brightness = brightness;
      for (final page in _visited) {
        if (!widget.freezeBackground && page != widget.activePage) {
          _pages[page] = widget.pageBuilder(page);
        }
        _media[page] = MediaQuery.of(context);
      }
    }
    _pages[widget.activePage] = widget.pageBuilder(widget.activePage);
    _media[widget.activePage] = MediaQuery.of(context);
    final active = _backGesture ? _backDestination! : widget.activePage;
    final background = widget.backgroundPage == active
        ? null
        : widget.backgroundPage;
    if (background != null && _visited.contains(background)) {
      _media[background] = MediaQuery.of(context);
    }
    if (background != null &&
        _visited.contains(background) &&
        !widget.freezeBackground) {
      _media[background] = MediaQuery.of(context);
      _pages[background] = widget.pageBuilder(background);
    }
    _canAnimate =
        widget.navigationOrder != null &&
        (!_usesMobileMotion || EcjtuNativeControls.pageSlideAnimation.value) &&
        !MediaQuery.disableAnimationsOf(context) &&
        (!EcjtuMobileWorkspace.usesSplitNavigation(context) ||
            widget.splitDirectories ||
            EcjtuMobileWorkspace.directoryNavigationOf(context));
    final moving = _canAnimate ? _outgoing : null;
    final pages = [
      if (background != null && _visited.contains(background)) background,
      ..._visited.where(
        (page) => page != background && page != active && page != moving,
      ),
      if (moving != null && !_push) active,
      if (moving != null && moving != background && moving != active) moving,
      if (moving == null || _push) active,
    ];
    final content = EcjtuBackGestureRegion(
      driver: EcjtuBackGestureDriver(
        handlesBack: () {
          return mounted &&
              _canAnimate &&
              (_history.length > 1 ||
                  (widget.onBack != null && widget.navigationDepth > 0)) &&
              TickerMode.valuesOf(context).enabled;
        },
        onBack: widget.onBack,
        finish: _finishBackGesture,
        canStart: () =>
            mounted &&
            _canAnimate &&
            (_history.length > 1 ||
                (widget.onBack != null && widget.navigationDepth > 0)) &&
            !_backGesture &&
            !_transition.isAnimating &&
            TickerMode.valuesOf(context).enabled,
        start: () {
          _backDistanceWithoutPreview = 0;
          // A restored subpage may not have a painted parent yet. Its own
          // action still wins; releasing uses the normal reverse transition.
          final parent = _history.reversed
              .where((entry) => entry.page != widget.activePage)
              .firstOrNull;
          if (parent == null) return;
          setState(() {
            _backGesture = true;
            _interrupted = null;
            _backDestination = parent.page;
            _outgoing = widget.activePage;
            _push = false;
            _transition.value = 0;
          });
        },
        update: (delta) {
          if (_backGesture) {
            _transition.value += delta;
          } else {
            _backDistanceWithoutPreview += delta;
          }
        },
        end: (velocity, cancel) async {
          if (!_backGesture) {
            return !cancel &&
                (velocity.abs() >= 1
                    ? velocity > 0
                    : _backDistanceWithoutPreview >= .14);
          }
          final committing =
              widget.onBack != null &&
              !cancel &&
              (velocity.abs() >= 1 ? velocity > 0 : _transition.value >= .5);
          if (committing) {
            _backCommitted = true;
            await widget.onBack!();
          }
          if (!mounted) return false;
          final pop = await EcjtuNavigationTiming.settle(
            _transition,
            velocity,
            cancel: cancel,
            dismissedValue: 1,
          );
          if (!pop && mounted)
            setState(() {
              _backGesture = false;
              _backCommitted = false;
              _backDestination = null;
              _outgoing = null;
              _transition.value = 1;
            });
          return pop && !committing;
        },
      ),
      child: ClipRect(
        clipBehavior:
            EcjtuMobileWorkspace.directoryNavigationOf(context)
            ? Clip.hardEdge
            : Clip.none,
        child: Stack(
          clipBehavior: _usesMobileMotion && !EcjtuMobileWorkspace.usesSplitNavigation(context)
              ? Clip.none : Clip.hardEdge,
          fit: widget.fit,
          children: [
            for (final page in pages)
              _pageLayer(context, page, active, background, moving),
          ],
        ),
      ),
    );
    final toolbar = _toolbar?.widget;
    if (toolbar == null) {
      return BackdropPageMotion(moving: moving != null, child: content);
    }
    final returning = moving != null && !_push && active == toolbar.rootPage;
    final width = MediaQuery.sizeOf(context).width;
    return AnimatedBuilder(
      animation: returning ? _transition : kAlwaysCompleteAnimation,
      builder: (context, child) {
        // The outgoing page clears the rightmost lens before the slide ends.
        final clear = returning &&
            width > 0 &&
            (1 - _slideProgress) * width <= toolbar.sideInset;
        return BackdropPageMotion(
          moving: moving != null && !clear,
          child: child!,
        );
      },
      child: BackdropSampling(
        paused: moving != null || BackdropSampling.pausedOf(context),
        child: content,
      ),
    );
  }

  Widget _pageLayer(
    BuildContext context,
    String page,
    String active,
    String? background,
    String? moving,
  ) {
    final visible = page == active || page == background || page == moving;
    final foreground = page == widget.activePage && background != null
        ? widget.foregroundWidth
        : null;
    // An exposed business pane remains interactive beside its directory.
    final exposed = page == background && widget.foregroundWidth != null;
    final interactive = (!_backGesture && page == widget.activePage) || exposed;
    final split = widget.splitDirectories &&
        EcjtuMobileWorkspace.usesSplitNavigation(context);
    final content = RepaintBoundary(child: _pages[page]!);
    final sliding = moving != null && (page == active || page == moving);
    return Positioned(
      key: ValueKey(page),
      left: 0,
      top: 0,
      bottom: 0,
      right: foreground == null ? 0 : null,
      width: foreground,
      child: Offstage(
        offstage: !visible,
        child: IgnorePointer(
          ignoring: !interactive,
          child: EcjtuNavigationActivity(
            active: interactive && EcjtuNavigationActivity.of(context),
            child: _RetainedLayout(
              active: visible,
              // Only the transitioning pair listens to the animation. These
              // positioned pages are tightly constrained, so translation can
              // use the painted width without another layout pass.
              child: AnimatedBuilder(
                animation: sliding ? _transition : kAlwaysCompleteAnimation,
                child: ColoredBox(
                  color: !split && _usesMobileMotion
                      ? EcjtuGlass.of(context).content
                      : const Color(0x00000000),
                  child: MediaQuery(
                    data: _media[page]!,
                    child: ExcludeFocus(
                      excluding: page != widget.activePage && !exposed,
                      child: TickerMode(
                        enabled: visible,
                        child: widget.freezeBackground
                            ? EcjtuMobileWorkspace.retainedPane(
                                context,
                                content,
                                retained: page == background,
                                single: page == active && background != null,
                                frozen: !visible,
                              )
                            : content,
                      ),
                    ),
                  ),
                ),
                builder: (context, child) {
                  final parentProgress = EcjtuLocalChromeMotion.of(context);
                  final x = sliding ? _pageOffset(page == active) : 0.0;
                  final onTop = sliding && !split && _usesMobileMotion &&
                      ((page == active) == _push);
                  return FractionalTranslation(
                    translation: Offset(split ? 0 : x, 0),
                    child: EcjtuPageSlideSurface(
                      progress: !onTop ? 0 : _push ? _transition.value : 1 - _transition.value,
                      color: EcjtuGlass.of(context).content,
                      child: EcjtuDirectoryTransition(
                        offset: split
                            ? (page == background && page != moving ? -1 : x)
                            : 0,
                        hideBusiness: split && page == moving && page != background,
                        child: EcjtuLocalChromeMotion(
                          progress: (1 - x.abs()).clamp(0.0, parentProgress),
                          child: child!,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  double get _slideProgress => _backGesture
      ? _transition.value
      : (_usesMobileMotion ? EcjtuNavigationTiming.curve : Curves.easeInOutCubic)
            .transform(_transition.value);

  double _pageOffset(bool incoming) {
    final progress = _transition.value;
    final t = _slideProgress;
    final slide = _push ? 1 - t : t;
    if (incoming == _push) return slide;
    final secondary = _backGesture || !_usesMobileMotion
        ? t
        : (_push ? Curves.linearToEaseOut : Curves.easeInToLinear.flipped)
              .transform(progress);
    final parallax = _usesMobileMotion ? 1 / 3 : .25;
    return -(parallax * (_push ? secondary : 1 - secondary)).clamp(0.0, 1 - slide);
  }
}

// Offstage preserves state but still lays out its child on every window resize.
// A hidden page keeps its last viewport until it becomes visible again.
class _RetainedLayout extends SingleChildRenderObjectWidget {
  const _RetainedLayout({required this.active, required super.child});
  final bool active;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RetainedLayoutBox(active);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RetainedLayoutBox renderObject,
  ) {
    renderObject.active = active;
  }
}

class _RetainedLayoutBox extends RenderProxyBox {
  _RetainedLayoutBox(this._active);
  bool _active;
  BoxConstraints? _lastConstraints;
  set active(bool value) {
    if (_active == value) return;
    _active = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    if (_active || _lastConstraints == null) _lastConstraints = constraints;
    child?.layout(_lastConstraints!, parentUsesSize: true);
    size = constraints.constrain(child?.size ?? Size.zero);
  }
}
