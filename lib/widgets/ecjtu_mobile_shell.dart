import 'ios_glass.dart';
import 'mobile_sheet_header.dart' show MobileSheetHeader;
import 'dart:math' as math;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling, NativeBackdropStack, NativeBackdrop, GlassFocus, LocalBackdropScope, BackdropPageMotion;
import 'package:flutter/services.dart' show MethodChannel;
import 'mobile_chrome_button.dart';
import 'ecjtu_ios_icon_button.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import 'dart:async';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'ecjtu_search_reveal.dart';
import 'ecjtu_native_controls.dart';
import 'mobile_glass_search.dart';
import 'ecjtu_ink_center.dart';
import 'ecjtu_navigation_motion.dart';
import 'ecjtu_retained_pages.dart' show EcjtuRetainedToolbar;
import 'ecjtu_back_gesture.dart';
import 'ecjtu_swipe_back.dart';
import 'ecjtu_mobile_workspace.dart';
export 'ecjtu_mobile_workspace.dart';
import '../platform/ios_platform.dart';
import '../features/authentication/authentication_copy.dart';
import '../features/settings/settings_sync_status.dart';
import 'ecjtu_ios_navigation.dart';
import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:tdesign_flutter/tdesign_flutter.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show
        PaintingBinding,
        RenderObject,
        RenderProxyBox,
        RenderOffstage,
        PaintingContext;
import '../theme/ecjtu_theme.dart';
import 'ecjtu_page.dart';
import 'ecjtu_desktop_navigation_scope.dart';
import 'ecjtu_desktop_shell.dart'
    show EcjtuDesktopLanding, EcjtuDesktopIconButton;

import '../theme/ecjtu_glass.dart';
import 'ecjtu_edition_badge.dart';
import 'ecjtu_icon.dart';
import 'ecjtu_mobile_insets.dart';
import 'ecjtu_navigation.dart';
export 'ecjtu_mobile_insets.dart';

class EcjtuMobileDestination {
  const EcjtuMobileDestination(this.label, this.icon);
  final String label;
  final String icon;
}

class EcjtuMobileBusinessSurface extends SingleChildRenderObjectWidget {
  const EcjtuMobileBusinessSurface({super.key, required super.child});

  static bool isVisibleIn(BuildContext? context) {
    if (context == null) return false;
    var found = false;
    void visit(RenderObject object) {
      if (found) return;
      if (object is RenderOffstage && object.offstage) return;
      if (object is _RenderMobileBusinessSurface) {
        found = true;
        return;
      }
      object.visitChildren(visit);
    }

    final root = context.findRenderObject();
    if (root != null) visit(root);
    return found;
  }

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMobileBusinessSurface();
}

class _RenderMobileBusinessSurface extends RenderProxyBox {}

class _MobileChromeViewport extends InheritedWidget {
  const _MobileChromeViewport({required this.width, required super.child});
  final double width;
  static double widthOf(BuildContext context, double fallback) =>
      context
          .dependOnInheritedWidgetOfExactType<_MobileChromeViewport>()
          ?.width ??
      fallback;
  @override
  bool updateShouldNotify(_MobileChromeViewport oldWidget) =>
      width != oldWidget.width;
}

class _MobileSplitDividerScope extends InheritedWidget {
  const _MobileSplitDividerScope({required super.child});

  static bool ownsDivider(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MobileSplitDividerScope>() !=
      null;

  @override
  bool updateShouldNotify(_MobileSplitDividerScope oldWidget) => false;
}

class EcjtuMobileDirectoryDetail extends StatefulWidget {
  const EcjtuMobileDirectoryDetail({
    super.key,
    required this.directory,
    required this.business,
    required this.showBusiness,
    this.retainBusiness = true,
    this.directoryBackground,
    this.animateBusiness = false,
    this.navigationManagedByParent = false,
    this.onBusinessBack,
    this.progress,
    this.onDirectoryBack,
    this.directoryIdentity,
  });
  final Widget directory, business;
  final bool showBusiness, retainBusiness, animateBusiness;
  final bool navigationManagedByParent;
  final VoidCallback? onBusinessBack, onDirectoryBack;
  final ValueNotifier<double>? progress;
  final Object? directoryIdentity;
  final Color? directoryBackground;
  @override
  State<EcjtuMobileDirectoryDetail> createState() =>
      _EcjtuMobileDirectoryDetailState();
}

class _EcjtuMobileDirectoryDetailState extends State<EcjtuMobileDirectoryDetail>
    with SingleTickerProviderStateMixin {
  bool get _usesMobileMotion =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  late final AnimationController _slide = NavigationVsync.create(
    vsync: this,
    duration: _usesMobileMotion
        ? EcjtuNavigationTiming.push
        : const Duration(milliseconds: 350),
    reverseDuration: _usesMobileMotion
        ? EcjtuNavigationTiming.pop
        : const Duration(milliseconds: 300),
    value: widget.showBusiness ? 1 : 0,
  )..addListener(_slideChanged);

  // Gesture updates can jump straight between endpoints. Only entering or
  // leaving an endpoint changes visibility, input or backdrop sampling.
  ({bool start, bool end}) get _edges =>
      (start: _slide.value == 0, end: _slide.value == 1);
  late final _slideEdges = ValueNotifier(_edges);
  double get _progress => _backGesture ? _slide.value : _directoryCurve.value;

  void _slideChanged() {
    _slideEdges.value = _edges;
    final progress = widget.progress;
    if (progress == null || progress.value == _progress) return;
    if (WidgetsBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && progress == widget.progress) progress.value = _progress;
      });
    } else {
      progress.value = _progress;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.progress != null) _slideChanged();
  }

  late final CurvedAnimation _directoryCurve = CurvedAnimation(
    parent: _slide,
    curve: _usesMobileMotion ? EcjtuNavigationTiming.curve : Curves.easeOutQuart,
    reverseCurve: _usesMobileMotion
        ? EcjtuNavigationTiming.reverseCurve
        : Curves.easeOutCubic.flipped,
  );
  late final CurvedAnimation _backgroundCurve = CurvedAnimation(
    parent: _slide,
    curve: Curves.linearToEaseOut,
    reverseCurve: Curves.easeInToLinear,
  );
  Widget? _business;
  bool _backGesture = false;
  int? _presentationGeneration;

  @override
  void didUpdateWidget(EcjtuMobileDirectoryDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress != widget.progress) _slideChanged();
    if (oldWidget.showBusiness != widget.showBusiness) {
      if (_backGesture) return;
      if (_usesMobileMotion && !EcjtuNativeControls.pageSlideAnimation.value) {
        _slide.value = widget.showBusiness ? 1 : 0;
      } else {
        widget.showBusiness ? _slide.forward() : _slide.reverse();
      }
    }
  }

  @override
  void dispose() {
    _directoryCurve.dispose();
    _backgroundCurve.dispose();
    _slideEdges.dispose();
    _slide.dispose();
    super.dispose();
  }

  Widget _directoryMotion({
    required bool animated,
    required bool split,
    required double width,
    required Widget child,
  }) => AnimatedBuilder(
    animation: animated ? _slide : kAlwaysCompleteAnimation,
    child: child,
    builder: (context, child) {
      final outer = EcjtuDirectoryTransition.of(context)?.offset ?? 0.0;
      final parent = EcjtuLocalChromeMotion.of(context);
      final progress = animated ? _progress : 0.0;
      final parallax = animated
          ? ((_usesMobileMotion ? 1 / 3 : .25) *
                    (_backGesture ? _slide.value : _backgroundCurve.value))
                .clamp(0.0, progress)
          : 0.0;
      return ClipRect(
        clipBehavior: outer == 0 ? Clip.none : Clip.hardEdge,
        child: Transform.translate(
          offset: Offset((outer - parallax) * width, 0),
          child: EcjtuLocalChromeMotion(
            progress: !split && animated
                ? math.min(1 - progress / 3, parent)
                : parent,
            child: child!,
          ),
        ),
      );
    },
  );

  Widget _businessMotion({
    required bool animated,
    required double width,
    required Widget child,
  }) => AnimatedBuilder(
    animation: animated ? _slide : kAlwaysCompleteAnimation,
    child: child,
    builder: (context, child) {
      final progress = animated ? _progress : 1.0;
      return Transform.translate(
        key: const ValueKey('mobile-detail-slide'),
        offset: Offset(width * (1 - progress), 0),
        child: EcjtuPageSlideSurface(
          progress: animated && _usesMobileMotion && (_slide.isAnimating || _backGesture) ? _slide.value : 0,
          color: EcjtuGlass.of(context).content,
          child: EcjtuLocalChromeMotion(progress: progress, child: child!),
        ),
      );
    },
  );

  Widget _businessVisibility({required bool visible, required Widget child}) =>
      Builder(
        builder: (context) => Offstage(
          offstage: !visible ||
              (EcjtuDirectoryTransition.of(context)?.hideBusiness ?? false),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (widget.showBusiness) _business = widget.business;
    return ValueListenableBuilder(
      valueListenable: _slideEdges,
      builder: (context, edges, _) => LayoutBuilder(
        builder: (context, bounds) {
          final policy = EcjtuMobileWorkspace.directoryOf(context);
          final generation = policy?.presentationGeneration ?? 0;
          if (_presentationGeneration != generation) {
            if (!widget.showBusiness) _business = null;
            _presentationGeneration = generation;
          }
          final split = EcjtuMobileWorkspace.splits(context, bounds.maxWidth);
          final phone =
              split &&
              (widget.showBusiness || !edges.start) &&
              (policy?.phone ?? false) &&
              !(policy?.retained ?? false);
          final leading = split
              ? EcjtuMobileShell.masterWidth(bounds.maxWidth)
              : bounds.maxWidth;
          final motion = phone ? policy!.progress : 0.0;
          final animated =
              !widget.navigationManagedByParent &&
              (widget.animateBusiness ||
                  Theme.of(context).platform == TargetPlatform.iOS ||
                  Theme.of(context).platform == TargetPlatform.android) &&
              !EcjtuMobileWorkspace.usesSplitNavigation(context) &&
              EcjtuNativeControls.pageSlideAnimation.value &&
              (!split || phone) &&
              !MediaQuery.disableAnimationsOf(context);
          final atStart = animated ? edges.start : !widget.showBusiness;
          final atEnd = animated ? edges.end : widget.showBusiness;
          if (!widget.retainBusiness && !widget.showBusiness && atStart) {
            _business = null;
          }
          final businessVisible = split || !atStart;
          final businessInteractive =
              _business != null &&
              (split || (widget.showBusiness && atEnd));
          final detailLeft = split ? (leading + 1) * (1 - motion) : 0.0;
          final rightWidth = split
              ? bounds.maxWidth - leading - 1
              : bounds.maxWidth;
          final detailWidth = rightWidth + (leading - rightWidth) * motion;
          final colors = EcjtuGlass.of(context);
          // A left foreground directory can already be constrained to one
          // pane while another retained page supplies the right business.
          // Window navigation policy, not local geometry, identifies it.
          final directoryGestures =
              EcjtuMobileWorkspace.usesSplitNavigation(context) &&
              !(policy?.phone ?? false) &&
              !(policy?.retained ?? false);
          Widget viewport(
            Widget child,
            double width, {
            required bool detail,
          }) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(size: Size(width, bounds.maxHeight)),
            child: detail
                ? EcjtuMobileWorkspace.singlePane(
                    context,
                    EcjtuVisibleDirectoryScope(
                      visible: split && !phone,
                      hideAll: split && !phone,
                      returnVisibility:
                          Theme.of(context).platform == TargetPlatform.iOS &&
                              split
                          ? motion
                          : 1,
                      child: EcjtuMobileInsets(
                        bottom: split && !phone
                            ? 0
                            : EcjtuMobileInsets.bottomOf(context),
                        child: child,
                      ),
                    ),
                    retained:
                        !widget.showBusiness || (policy?.retained ?? false),
                  )
                : EcjtuMobileWorkspace.singlePane(
                    context,
                    EcjtuDirectoryNavigation(
                      enabled: directoryGestures,
                      child: EcjtuSwipeBack(
                        directoryOnly: true,
                        enabled:
                            directoryGestures && widget.onDirectoryBack != null,
                        onBack: () => widget.onDirectoryBack?.call(),
                        navigationIdentity: widget.directoryIdentity,
                        useParentMotion: false,
                        child: child,
                      ),
                    ),
                  ),
          );
          return BackdropPageMotion(
            moving: animated && (!atStart && !atEnd || _backGesture),
            child: EcjtuBackGestureRegion(
            driver: EcjtuBackGestureDriver(
              handlesBack: () =>
                  mounted &&
                  widget.showBusiness &&
                  animated &&
                  TickerMode.valuesOf(context).enabled,
              finish: () => WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || !_backGesture) return;
                setState(() {
                  _backGesture = false;
                  _slide.value = widget.showBusiness ? 1 : 0;
                });
              }),
              canStart: () =>
                  mounted &&
                  widget.showBusiness &&
                  animated &&
                  _slide.isCompleted &&
                  !_backGesture &&
                  TickerMode.valuesOf(context).enabled,
              start: () => setState(() => _backGesture = true),
              update: (delta) => _slide.value -= delta,
              end: (velocity, cancel) async {
                final commitBack = widget.onBusinessBack;
                final committing =
                    commitBack != null &&
                    !cancel &&
                    (velocity.abs() >= 1 ? velocity > 0 : _slide.value <= .5);
                // Commit navigation when the gesture is accepted, as a
                // Cupertino route does. The retained business still paints
                // until its exit finishes; the directory is already current.
                if (committing) commitBack();
                final pop = await EcjtuNavigationTiming.settle(
                  _slide,
                  velocity,
                  cancel: cancel,
                );
                if (mounted) {
                  // Keep linear progress at the dismissed endpoint until the
                  // business back callback updates showBusiness next frame.
                  if (!pop)
                    setState(() => _backGesture = false);
                  else
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) setState(() => _backGesture = false);
                    });
                }
                return pop && !committing;
              },
            ),
            child: ClipRect(
              clipBehavior: split ? Clip.hardEdge : Clip.none,
              child: Stack(
                clipBehavior: split ? Clip.hardEdge : Clip.none,
                fit: StackFit.expand,
                children: [
                  Positioned(
                    key: const ValueKey('mobile-directory-detail-list'),
                    left: -leading * motion,
                    top: 0,
                    bottom: 0,
                    width: leading,
                    child: _directoryMotion(
                      animated: animated,
                      split: split,
                      width: leading,
                      child: EcjtuDirectoryTransition(
                        offset: 0,
                        child: Offstage(
                          offstage: split ? motion == 1 : atEnd,
                          child: IgnorePointer(
                            ignoring: !split && (widget.showBusiness || !atStart),
                            child: ColoredBox(
                              color:
                                  widget.directoryBackground ??
                                  (split ? colors.directory : colors.content),
                              child: RepaintBoundary(
                                child: viewport(
                                  EcjtuNavigationActivity(
                                    active:
                                        EcjtuNavigationActivity.of(context) &&
                                        (split
                                            ? motion < 1
                                            : !widget.showBusiness && atStart),
                                    child: ExcludeFocus(
                                      excluding:
                                          !split && widget.showBusiness,
                                      child: TickerMode(
                                        enabled: split ? motion < 1 : !atEnd,
                                        child: EcjtuDirectorySelection(
                                          enabled: split,
                                          child: widget.directory,
                                        ),
                                      ),
                                    ),
                                  ),
                                  leading,
                                  detail: false,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    key: const ValueKey('mobile-directory-detail-business'),
                    left: detailLeft,
                    top: 0,
                    bottom: 0,
                    width: detailWidth,
                    child: _businessVisibility(
                      visible: businessVisible,
                      child: IgnorePointer(
                        ignoring: !businessInteractive,
                        child: ExcludeFocus(
                          excluding: !businessInteractive,
                          child: TickerMode(
                            enabled: businessVisible,
                            child: _businessMotion(
                              animated: animated,
                              width: detailWidth,
                              child: ColoredBox(
                                color: colors.content,
                                // This shell already consumed the outer
                                // directory motion. A business may contain its
                                // own directory/detail layout (e.g. notices);
                                // it must not inherit that left-pane offset.
                                child: EcjtuDirectoryTransition(
                                  offset: 0,
                                  child: viewport(
                                    _business == null
                                        ? const EcjtuDesktopLanding()
                                        : EcjtuNavigationActivity(
                                            active:
                                                businessInteractive &&
                                                EcjtuNavigationActivity.of(
                                                  context,
                                                ),
                                            child: EcjtuMobileBusinessSurface(
                                              child: _business!,
                                            ),
                                          ),
                                    detailWidth,
                                    detail: true,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (split &&
                      !(policy?.phone ?? false) &&
                      !_MobileSplitDividerScope.ownsDivider(context))
                    Positioned(
                      left: leading,
                      top: 0,
                      bottom: 0,
                      width: 1,
                      child: ColoredBox(color: colors.contentOutline),
                    ),
                ],
              ),
            ),
          ));
        },
      ),
    );
  }
}

class EcjtuMobilePaneLayout extends StatefulWidget {
  const EcjtuMobilePaneLayout({
    super.key,
    required this.workspace,
    required this.pane,
    this.onHistory,
    this.onClose,
    this.onFloat,
    required this.visible,
    this.allowSplit = true,
    this.preparePane = false,
    this.animateWorkspace = true,
    this.blurHeader = false,
    this.chromeExtent = 0,
    this.groupedActions = false,
    this.presentationGeneration = 0,
  });
  final Widget workspace, pane;
  final VoidCallback? onHistory, onClose, onFloat;
  final bool visible, allowSplit;
  final bool preparePane;
  final bool animateWorkspace, blurHeader;
  final double chromeExtent;
  final bool groupedActions;
  final int presentationGeneration;
  @override
  State<EcjtuMobilePaneLayout> createState() => EcjtuMobilePaneLayoutState();
}

class EcjtuMobilePaneLayoutState extends State<EcjtuMobilePaneLayout>
    with TickerProviderStateMixin {
  bool _backGesture = false;
  late bool _sharedActionsClosing;
  final _settledWaiters = <Completer<void>>[];
  // The web texture itself follows SlideTransition. Layout, hit testing and
  // backdrop capture only need the start and end of the flight.
  late final _webPhase = ValueNotifier(_motion.status);

  Future<void> waitUntilSettled() {
    if (!_motion.isAnimating) return Future<void>.value();
    final waiter = Completer<void>();
    _settledWaiters.add(waiter);
    return waiter.future;
  }

  void _completeSettledWaiters(AnimationStatus status) {
    if (status != AnimationStatus.completed &&
        status != AnimationStatus.dismissed)
      return;
    for (final waiter in _settledWaiters) {
      if (!waiter.isCompleted) waiter.complete();
    }
    _settledWaiters.clear();
  }

  @override
  void initState() {
    super.initState();
    _motion.addStatusListener(_completeSettledWaiters);
    _motion.addStatusListener((status) => _webPhase.value = status);
    // Like CurvedAnimation, retrace the current curve on an interrupted flight.
    // Switching curves mid-flight jumps both the capsule width and its spring.
    _sharedActionsClosing = widget.visible;
    _motion.addStatusListener((status) {
      if (status.isCompleted) _sharedActionsClosing = true;
      if (status.isDismissed) _sharedActionsClosing = false;
    });
  }

  late Widget _paintedPane = widget.pane;
  late bool _paintedAllowSplit = widget.allowSplit;
  late bool _paintedBlurHeader = widget.blurHeader;
  late final AnimationController _motion = NavigationVsync.create(
    vsync: this,
    duration: Duration(milliseconds: widget.blurHeader ? 400 : 355),
    reverseDuration: const Duration(milliseconds: 255),
    value: widget.visible ? 1 : 0,
  );
  late final CurvedAnimation _paneCurve = CurvedAnimation(
    parent: _motion,
    curve: Curves.fastEaseInToSlowEaseOut,
    reverseCurve: Curves.fastEaseInToSlowEaseOut.flipped,
  );
  late final CurvedAnimation _webCurve = CurvedAnimation(
    parent: _motion,
    curve: Curves.linearToEaseOut,
    reverseCurve: Curves.easeInOut,
  );
  late final Animation<double> _outgoingToolbar = ReverseAnimation(_motion);
  late final Animation<Offset> _webSlide = Tween<Offset>(
    begin: const Offset(0, 1),
    end: Offset.zero,
  ).animate(_webCurve);
  late final Animation<Offset> _paneSlide = Tween<Offset>(
    begin: const Offset(1, 0),
    end: Offset.zero,
  ).animate(_paneCurve);
  late final Animation<Offset> _linearPaneSlide = Tween<Offset>(
    begin: const Offset(1, 0),
    end: Offset.zero,
  ).animate(_motion);
  @override
  void didUpdateWidget(EcjtuMobilePaneLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible || widget.preparePane || _motion.isDismissed) {
      _paintedPane = widget.pane;
      _paintedAllowSplit = widget.allowSplit;
      _paintedBlurHeader = widget.blurHeader;
    }
    if (oldWidget.visible != widget.visible) {
      if (_backGesture) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _motion.value = widget.visible ? 1 : 0;
        return;
      }
      _motion.duration = Duration(milliseconds: _paintedBlurHeader ? 400 : 355);
      _motion.reverseDuration = Duration(milliseconds: _paintedBlurHeader ? 265 : _paintedAllowSplit ? 255 : 355);
      if (widget.visible) {
        _motion.forward();
      } else {
        _motion.reverse();
      }
    }
  }

  @override
  void dispose() {
    _completeSettledWaiters(AnimationStatus.dismissed);
    _webPhase.dispose();
    _webCurve.dispose();
    _paneCurve.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final window = Size(bounds.maxWidth, bounds.maxHeight);
      final split =
          EcjtuMobileWorkspace.deviceAllowsSplit(context) &&
          window.width >= 640 &&
          window.width > window.height;
      final sideBySide =
          split &&
          (!widget.visible && _motion.value > 0
              ? _paintedAllowSplit
              : widget.allowSplit);
      final leading = split
          ? EcjtuMobileShell.masterWidth(window.width)
          : window.width;
      final paneWidth = sideBySide ? window.width - leading - 1 : window.width;
      // SlideTransition keeps the editor, history and gesture host outside
      // the per-frame builder, following Cupertino's retained-child pattern.
      final verticalFlight = !_paintedAllowSplit && !sideBySide &&
          !_paintedBlurHeader && !_backGesture;
      final Listenable sceneMotion = verticalFlight ? _webPhase : _motion;
      final paneContent = MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(size: Size(paneWidth, window.height)),
        child: EcjtuPaneBackGesture(
          driver: EcjtuBackGestureDriver(
            handlesBack: () =>
                mounted &&
                !sideBySide &&
                widget.visible &&
                EcjtuNativeControls.pageSlideAnimation.value &&
                !MediaQuery.disableAnimationsOf(context),
            canStart: () =>
                mounted &&
                !sideBySide &&
                widget.visible &&
                _motion.isCompleted &&
                !_backGesture &&
                EcjtuNativeControls.pageSlideAnimation.value &&
                !MediaQuery.disableAnimationsOf(context),
            start: () => setState(() => _backGesture = true),
            update: (delta) => _motion.value -= delta,
            end: (velocity, cancel) async {
              final pop = await EcjtuNavigationTiming.settle(
                _motion,
                velocity,
                cancel: cancel,
              );
              if (!pop && mounted)
                setState(() => _backGesture = false);
              else
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _backGesture = false);
                });
              return pop;
            },
          ),
          child: Stack(
            key: const ValueKey('mobile-application-pane'),
            fit: StackFit.expand,
            children: [
              EcjtuMobileWorkspace.singlePane(
                context,
                ColoredBox(
                  color: EcjtuGlass.of(context).content,
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: sceneMotion,
                      child: _paintedPane,
                      builder: (context, child) => EcjtuPaneMotion(
                        progress: MediaQuery.disableAnimationsOf(context)
                            ? (widget.visible ? 1.0 : 0.0)
                            : (_backGesture ? _motion.value : _paneCurve.value),
                        chromeProgress: _motion.value,
                        groupedActions: widget.groupedActions,
                        closing: _motion.status == AnimationStatus.reverse,
                        blurHeader: _paintedBlurHeader && !_backGesture,
                        fullScreen: !sideBySide,
                        child: child!,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      final reduced = MediaQuery.disableAnimationsOf(context);
      final browser =
          !_paintedAllowSplit &&
          !sideBySide &&
          (!_paintedBlurHeader || _backGesture);
      final dissolve = _paintedBlurHeader && !sideBySide && !_backGesture;
      final parentFocus = browser
          ? context.dependOnInheritedWidgetOfExactType<GlassFocus>()
          : null;

      // Switching transition parents would deactivate the entire retained
      // editor and navigator when the prepared pane goes offstage and returns.
      Widget transition({required bool preparing, required double mix}) {
        final vertical = browser && !preparing;
        return CupertinoFullscreenDialogTransition(
          primaryRouteAnimation: kAlwaysCompleteAnimation,
          secondaryRouteAnimation: kAlwaysDismissedAnimation,
          linearTransition: _backGesture,
          child: SlideTransition(
            position: vertical
                ? _webSlide
                : preparing || dissolve
                ? const AlwaysStoppedAnimation(Offset.zero)
                : reduced
                ? AlwaysStoppedAnimation(
                    widget.visible ? Offset.zero : const Offset(1, 0),
                  )
                : _backGesture
                ? _linearPaneSlide
                : _paneSlide,
            child: GlassFocus(
              sigma: vertical ? parentFocus?.sigma ?? 0 : 0,
              opacity: preparing
                  ? 0
                  : dissolve
                  ? mix
                  : parentFocus?.opacity ?? 1,
              child: BrowserToolbarMotion(
                animation: vertical && !reduced ? _motion : null,
                child: paneContent,
              ),
            ),
          ),
        );
      }

      return AnimatedBuilder(
        animation: sceneMotion,
        child: dissolve || (widget.preparePane && !widget.visible)
            ? null
            : transition(preparing: false, mix: 1),
        builder: (context, slidingPane) {
          final progress = reduced
              ? (widget.visible ? 1.0 : 0.0)
              : (_backGesture ? _motion.value : _paneCurve.value);
          final mix = dissolve && !reduced
              ? EcjtuPaneMotion.mixAt(
                  _motion.value,
                  closing: _motion.status == AnimationStatus.reverse,
                )
              : progress;
          final blur =
              dissolve && _motion.value > 0 && _motion.value < 1 && !reduced
              ? EcjtuPaneMotion.focusRadius(
                  EcjtuPaneMotion.elapsedAt(
                    _motion.value,
                    _motion.status == AnimationStatus.reverse,
                  ),
                )
              : 0.0;
          final pushProgress = _paintedAllowSplit && !sideBySide && !dissolve
              ? progress
              : 0.0;
          final inMotion = !reduced &&
              (_motion.isAnimating || (_motion.value > 0 && _motion.value < 1));
          final sharedMenu =
              !widget.animateWorkspace &&
              _paintedAllowSplit &&
              !sideBySide &&
              !dissolve &&
              inMotion;
          final liveActions = widget.visible && !_backGesture &&
              _motion.status == AnimationStatus.forward;
          final painted = widget.visible || (verticalFlight ? !_motion.isDismissed : _motion.value > 0);
          final preparing = widget.preparePane && !painted;
          // Native editors require one composition before the first transition.
          // Keep their keyed subtree behind the workspace while it is prepared.
          final paintBehind = preparing &&
              (NativeBackdrop.enabled || defaultTargetPlatform == TargetPlatform.iOS);
          final paneSlot = Positioned(
            key: const ValueKey('mobile-sliding-pane'),
            left: sideBySide ? leading + 1 : 0,
            top: 0,
            bottom: 0,
            width: paneWidth,
            child: Offstage(
              offstage: !painted && !preparing,
              child: TickerMode(
                enabled: painted || preparing,
                child: ExcludeSemantics(
                  excluding: !painted,
                  child: IgnorePointer(
                    ignoring: !widget.visible,
                    child: ExcludeFocus(
                      excluding: !widget.visible,
                      child: Opacity(
                        opacity: preparing
                            ? (paintBehind ? 1 : 0)
                            : dissolve ? mix.clamp(1 / 255, 1.0) : 1,
                        child: slidingPane ?? transition(preparing: preparing, mix: mix),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          return EcjtuMobileWorkspace(
            window: window,
            split: split,
            splitNavigation: split && (!painted || sideBySide),
            phone: sideBySide && painted,
            progress: verticalFlight ? 0 : progress,
            presentationGeneration: widget.presentationGeneration,
            child: BrowserToolbarMotion(
              animation: verticalFlight && !reduced ? _outgoingToolbar : null,
              child: MobileMenuFlight(
              active: sharedMenu,
              push: sharedMenu ? pushProgress : 0,
              child: BackdropSampling(
              paused: BackdropSampling.pausedOf(context) ||
                  (!sideBySide && inMotion),
              child: _PaneCompositeBlur(
              sigma: blur,
              child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (paintBehind) paneSlot,
                  Positioned.fill(
                    key: const ValueKey('mobile-application-workspace'),
                    child: _MobileChromeViewport(
                      width: sideBySide && painted
                          ? window.width + (leading - window.width) * progress
                          : window.width,
                      child: Offstage(
                        offstage: browser ? _motion.isCompleted : !sideBySide && (dissolve ? mix : progress) == 1,
                        child: ExcludeSemantics(
                          excluding: !sideBySide && widget.visible,
                          child: ExcludeFocus(
                            excluding: !sideBySide && widget.visible,
                            child: IgnorePointer(
                              ignoring: !sideBySide && widget.visible,
                              child: ColoredBox(
                                color: EcjtuGlass.of(context).content,
                                child: FractionalTranslation(
                                  translation: Offset(-pushProgress, 0),
                                  child: EcjtuPaneMotion(
                                  progress: browser ? 0 : progress - pushProgress,
                                  chromeProgress: browser ? 0 : _motion.value,
                                  closing: _motion.status == AnimationStatus.reverse,
                                  blurHeader: _paintedBlurHeader && !_backGesture,
                                  fullScreen: !sideBySide,
                                  child: GlassFocus(
                                    sigma: 0, opacity: dissolve ? 1 - mix : 1,
                                    child: RepaintBoundary(child: widget.workspace),
                                  ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!paintBehind) paneSlot,
                  if (sharedMenu)
                    Positioned(
                      key: const ValueKey('shared-actions-right'),
                      right: math.max(MediaQuery.paddingOf(context).right,
                          EcjtuMetrics.mobileHomeMinimum(context).right) +
                          EcjtuMobileHeader.sideInset,
                      top: math.max(MediaQuery.paddingOf(context).top,
                          EcjtuMetrics.mobileHomeMinimum(context).top) +
                          EcjtuMobileHeader.topGap + (EcjtuMobileHeader.toolbarExtent - 44) / 2,
                      child: IgnorePointer(ignoring: !liveActions, child: EcjtuPaneMotion(
                        progress: progress, chromeProgress: _motion.value,
                        fullScreen: true, blurHeader: true,
                        closing: _sharedActionsClosing,
                        groupedActions: widget.groupedActions,
                        child: LocalBackdropScope(
                          child: _FlyingActions(onFloat: widget.onFloat, onClose: widget.onClose),
                        ),
                      )),
                    ),
                  if (sharedMenu)
                    Positioned(
                      key: const ValueKey('shared-actions-left'),
                      left: math.max(MediaQuery.paddingOf(context).left,
                          EcjtuMetrics.mobileHomeMinimum(context).left) +
                          EcjtuMobileHeader.sideInset,
                      top: math.max(MediaQuery.paddingOf(context).top,
                          EcjtuMetrics.mobileHomeMinimum(context).top) +
                          EcjtuMobileHeader.topGap + (EcjtuMobileHeader.toolbarExtent - 44) / 2,
                      child: IgnorePointer(
                          ignoring: !liveActions,
                          child: EcjtuPaneMotion(
                            progress: progress,
                            chromeProgress: _motion.value,
                            fullScreen: true,
                            blurHeader: true,
                            closing: _sharedActionsClosing,
                            child: LocalBackdropScope(
                              child: PaneGlassPulse(child: _FlyingMenu(onTap: widget.onHistory)),
                            ),
                          ),
                      ),
                    ),
                  if (sideBySide && painted)
                    Positioned(
                      left: leading,
                      top: widget.chromeExtent,
                      bottom: 0,
                      width: 1,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: progress.clamp(0.0, 1.0),
                          child: ColoredBox(
                            key: const ValueKey('mobile-ai-workspace-divider'),
                            color: EcjtuGlass.of(context).contentOutline,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ))))),
          );
        },
      );
    },
  );
}

// Android hybrid composition puts native glass and Flutter overlays in separate
// render nodes. Filter their common parent once so they resolve together.
class _PaneCompositeBlur extends StatefulWidget {
  const _PaneCompositeBlur({required this.sigma, required this.child});
  final double sigma;
  final Widget child;
  @override
  State<_PaneCompositeBlur> createState() => _PaneCompositeBlurState();
}

class _PaneCompositeBlurState extends State<_PaneCompositeBlur> {
  static const _channel = MethodChannel('huazhu/backdrop');
  bool get native => defaultTargetPlatform == TargetPlatform.android && NativeBackdrop.enabled;
  int applied = 0;

  void _sync(double value) {
    final step = (value * 4).round();
    if (applied == step) return;
    applied = step;
    unawaited(_channel.invokeMethod<void>('paneBlur', step / 4));
  }

  @override
  void didUpdateWidget(_PaneCompositeBlur old) {
    super.didUpdateWidget(old);
    _sync(native ? widget.sigma : 0);
  }

  @override
  void dispose() {
    _sync(0);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (native) return widget.child;
    return Stack(fit: StackFit.expand, children: [
      widget.child,
      if (widget.sigma > .05)
        Positioned.fill(
          top: MediaQuery.viewPaddingOf(context).top +
              EcjtuMobileHeader.topGap + EcjtuMobileHeader.toolbarExtent,
          child: IgnorePointer(child: ClipRect(child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: widget.sigma, sigmaY: widget.sigma,
                tileMode: TileMode.clamp),
            child: const SizedBox.expand(),
          ))),
        ),
    ]);
  }
}

class _RootToolbar extends InheritedWidget {
  const _RootToolbar({required this.owner, required this.bar, required super.child});
  final String? owner;
  final Widget bar;

  @override
  bool updateShouldNotify(_RootToolbar old) => owner != old.owner || bar != old.bar;
}

class EcjtuMobileRootFrame extends StatelessWidget {
  const EcjtuMobileRootFrame(this.page, {super.key, required this.child});
  static bool hasToolbar(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RootToolbar>()?.owner != null;
  final String page;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final toolbar = context.dependOnInheritedWidgetOfExactType<_RootToolbar>();
    // Retained pages must keep their original viewport while sliding offstage.
    final reserve = toolbar?.owner != null && switch (page) {
      'messages' => toolbar!.owner != 'chat',
      'chat' => toolbar!.owner == 'chat',
      _ => true,
    };
    const height = EcjtuMobileHeader.topGap + EcjtuMobileHeader.toolbarExtent;
    return Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
      Padding(padding: EdgeInsets.only(top: reserve ? height : 0), child: child),
      if (reserve && toolbar!.owner == page)
        Positioned(
          left: 0, top: 0, right: 0, height: height,
          child: Builder(
            builder: (context) => Opacity(
              opacity: const Interval(.85, .97, curve: Curves.easeInOut)
                  .transform(EcjtuLocalChromeMotion.of(context)),
              child: toolbar.bar,
            ),
          ),
        ),
    ]);
  }
}

class EcjtuMobileShell extends StatelessWidget {
  const EcjtuMobileShell({
    super.key,
    required this.header,
    required this.content,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.master,
    this.contentOwnsSplit = false,
    this.detailOpen = false,
    this.onBack,
    this.masterTitle = '',
    this.showNavigation = true,
    this.navigationCover,
    this.showHeader = true,
    this.headerOwner,
    this.backTargets,
  });
  final String? headerOwner;
  final Map<Object, VoidCallback>? backTargets;
  final bool showHeader;
  final bool showNavigation;
  final ValueListenable<double>? navigationCover;
  final Widget header, content;
  final Widget? master;
  final bool detailOpen;
  final bool contentOwnsSplit;
  final String masterTitle;
  final VoidCallback? onBack;
  final List<EcjtuMobileDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  static bool showsSplit(double width) => width >= 640;
  static bool splitOf(BuildContext context, [double? width]) =>
      EcjtuMobileWorkspace.splits(
        context,
        width ?? MediaQuery.sizeOf(context).width,
      );
  static double masterWidth(double width) =>
      EcjtuMobileWorkspace.leadingWidth(width);
  static double tabletTextScale(Size size) => size.shortestSide < 600
      ? 1
      : (1.08 + (size.shortestSide - 600) / 240 * .06).clamp(1.08, 1.14);

  @override
  Widget build(BuildContext context) => IosPlatform.usesNativeTabs
      ? ValueListenableBuilder<double?>(
          valueListenable: IosPlatform.nativeTabBarHeight,
          builder: (context, _, _) => _buildShell(context),
        )
      : _buildShell(context);

  Widget _buildShell(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    final view = View.of(context);
    final device = view.physicalSize / view.devicePixelRatio;
    final tabletScale =
        Theme.of(context).platform == TargetPlatform.iOS ||
            device.width > device.height
        ? 1.0
        : tabletTextScale(MediaQuery.sizeOf(context));
    final compactTop = header is EcjtuMobileHeader
        ? (header as EcjtuMobileHeader).usesCompactBrand(context)
        : false;
    final routed = headerOwner != null && compactTop && !splitOf(context);
    final conversation = header is EcjtuMobileHeader ? (header as EcjtuMobileHeader).conversation : null;
    final toolbar = EcjtuRetainedToolbar.of(context);
    final toolbarDuration = toolbar != null || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : showHeader ? EcjtuNavigationTiming.pop : EcjtuNavigationTiming.push;
    Widget toolbarTransition(
      bool visible,
      Widget Function(BuildContext, bool, double) builder, {
      bool symbol = false,
    }) {
      if (symbol && IosPlatform.usesSystemGlass) return builder(context, visible, 1);
      final motion = symbol ? EcjtuRetainedToolbar.of(context, symbol: true) : toolbar;
      return TweenAnimationBuilder<double>(
        duration: symbol && toolbarDuration != Duration.zero
            ? const Duration(milliseconds: 500) : toolbarDuration,
        tween: Tween(end: visible ? 1.0 : 0.0),
        builder: (context, value, _) => ListenableBuilder(
          listenable: motion ?? kAlwaysCompleteAnimation,
          builder: (context, _) {
            final phase = motion?.value;
            return builder(
              context,
              phase?.entering ?? visible,
              phase?.progress ?? (visible ? value : 1 - value),
            );
          },
        ),
      );
    }

    final headerColor = !showHeader && !showNavigation
        ? colors.content
        : compactTop
        ? colors.mobileCanvas
        : colors.panel;
    return Scaffold(
      backgroundColor: headerColor,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        minimum: (routed || showHeader) && compactTop
            ? EcjtuMetrics.mobileHomeMinimum(context)
            : EdgeInsets.zero,
        bottom: false,
        child: Column(
          verticalDirection: VerticalDirection.up,
          children: [
            Expanded(
              child: RepaintBoundary(
                key: const ValueKey('mobile-stable-body'),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final split =
                        master != null &&
                        splitOf(context, constraints.maxWidth);
                    final leadingWidth = split
                        ? masterWidth(constraints.maxWidth)
                        : constraints.maxWidth;
                    final navigationWidth =
                        splitOf(context, constraints.maxWidth)
                        ? masterWidth(constraints.maxWidth)
                        : leadingWidth;
                    final showContent = master == null || detailOpen || split;
                    final keyboard =
                        MediaQuery.viewInsetsOf(context).bottom > 0;
                    final hideNavigationForKeyboard =
                        keyboard &&
                        !(IosPlatform.info.isPad &&
                            splitOf(context, constraints.maxWidth));
                    final navigationHeight = IosPlatform.usesNativeTabs
                        ? EcjtuIosNavigationBar.heightFor(context)
                        : 66.0 + _tabBottomGap(context);
                    final cover = !MediaQuery.disableAnimationsOf(context) &&
                            EcjtuNativeControls.pageSlideAnimation.value
                        ? navigationCover
                        : null;
                    final inset = !showNavigation && cover == null
                        ? 0.0
                        : (navigationHeight -
                                  MediaQuery.viewInsetsOf(context).bottom)
                              .clamp(0.0, navigationHeight);
                    Widget viewport(
                      Widget child,
                      double width,
                      double bottom,
                    ) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        size: Size(width, constraints.maxHeight),
                        textScaler: tabletScale == 1
                            ? MediaQuery.textScalerOf(context)
                            : TextScaler.linear(
                                MediaQuery.textScalerOf(context).scale(1) *
                                    tabletScale,
                              ),
                        padding: MediaQuery.paddingOf(
                          context,
                        ).copyWith(top: 0, bottom: 0),
                      ),
                      child: EcjtuMobileInsets(bottom: bottom, child: child),
                    );
                    final handlesBack =
                        detailOpen &&
                        EcjtuNavigationActivity.of(context) &&
                        (!split || contentOwnsSplit) &&
                        onBack != null;
                    return PopScope(
                      canPop: !handlesBack,
                      onPopInvokedWithResult: (didPop, _) {
                        if (!didPop && handlesBack) onBack?.call();
                      },
                      child: MobileBackSlot(targets: backTargets, child: NativeBackdropStack(
                        sheet: true,
                        children: [
                          if (master != null)
                            Positioned(
                              key: const ValueKey('mobile-master-pane'),
                              left: 0,
                              top: 0,
                              bottom: MediaQuery.viewInsetsOf(context).bottom,
                              width: leadingWidth,
                              child: Offstage(
                                offstage: !split && detailOpen,
                                child: ColoredBox(
                                  color: split
                                      ? colors.directory
                                      : colors.content,
                                  child: viewport(master!, leadingWidth, inset),
                                ),
                              ),
                            ),
                          Positioned(
                            key: const ValueKey('mobile-content-pane'),
                            left: split ? leadingWidth + 1 : 0,
                            right: 0,
                            top: 0,
                            bottom: MediaQuery.viewInsetsOf(context).bottom,
                            child: Offstage(
                              offstage: !showContent,
                              child: ExcludeFocus(
                                excluding: !showContent,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colors.content,
                                  ),
                                  child: viewport(
                                    Column(
                                      children: [
                                        Expanded(
                                          key: const ValueKey(
                                            'mobile-page-content',
                                          ),
                                          child: EcjtuVisibleDirectoryScope(
                                            visible: split,
                                            child: contentOwnsSplit
                                                ? _MobileSplitDividerScope(
                                                    child: _RootToolbar(
                                                      owner: routed ? headerOwner : null,
                                                      bar: ColoredBox(
                                                        color: headerColor,
                                                        child: Padding(
                                                          padding: const EdgeInsets.only(top: EcjtuMobileHeader.topGap),
                                                          child: LocalBackdropScope(child: header),
                                                        ),
                                                      ),
                                                      child: content,
                                                    ),
                                                  )
                                                : content,
                                          ),
                                        ),
                                      ],
                                    ),
                                    constraints.maxWidth -
                                        (split ? leadingWidth + 1 : 0),
                                    split ? 0 : inset,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (split ||
                              (contentOwnsSplit &&
                                  splitOf(context, constraints.maxWidth)))
                            Positioned(
                              left: navigationWidth,
                              top: 0,
                              bottom: 0,
                              width: 1,
                              child: IgnorePointer(
                                child: EcjtuPaneContentMotion(
                                  child: Builder(
                                    builder: (context) {
                                      final policy = EcjtuMobileWorkspace.of(
                                        context,
                                      );
                                      return Opacity(
                                        opacity: policy?.phone == true
                                            ? 1 -
                                                  policy!.progress.clamp(
                                                    0.0,
                                                    1.0,
                                                  )
                                            : 1,
                                        child: ColoredBox(
                                          color: colors.contentOutline,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          LocalBackdropScope(child: Stack(
                            fit: StackFit.expand, clipBehavior: Clip.none, children: [
                          Positioned(
                            left: 0,
                            bottom: 0,
                            width: navigationWidth,
                            child: ValueListenableBuilder<double>(
                              valueListenable: cover ?? (showNavigation
                                  ? kAlwaysDismissedAnimation
                                  : kAlwaysCompleteAnimation),
                              builder: (context, progress, child) {
                                final hidden = progress >= 1 ||
                                    (hideNavigationForKeyboard && defaultTargetPlatform == TargetPlatform.android);
                                return Offstage(
                                  offstage: hidden,
                                  child: TickerMode(
                                    enabled: !hidden,
                                    child: IgnorePointer(
                                      ignoring: !showNavigation || progress > 0 || hideNavigationForKeyboard,
                                      child: FractionalTranslation(
                                        translation: Offset(-progress, 0),
                                        child: child,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              child: AnimatedSlide(
                                  offset:
                                      hideNavigationForKeyboard &&
                                          defaultTargetPlatform != TargetPlatform.android &&
                                          !IosPlatform.usesNativeTabs
                                      ? const Offset(0, 1)
                                      : Offset.zero,
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 320),
                                  curve: const Cubic(0.22, 1, 0.36, 1),
                                  child: EcjtuPaneContentMotion(
                                    portraitOnly: true,
                                    child: LocalBackdropScope(
                                      child: EcjtuMobileNavigationBar(
                                        selectedIndex: selectedIndex,
                                        onSelected: onSelected,
                                        destinations: destinations,
                                      ),
                                    ),
                                  ),
                              ),
                            ),
                          ),
                      if (backTargets != null && header is EcjtuMobileHeader &&
                          ((header as EcjtuMobileHeader).messageSection != null ||
                           (header as EcjtuMobileHeader).retainedMessageSection != null))
                        Positioned(
                          key: const ValueKey('communication-selector'),
                          top: EcjtuMobileHeader.topGap + (EcjtuMobileHeader.toolbarExtent - 44) / 2,
                          left: 0, right: 0, height: 44,
                          child: Center(
                            child: _ProfileMovingItem(
                              progress: (header as EcjtuMobileHeader).drawerProgress,
                              child: Builder(builder: (ctx) {
                                final bar = header as EcjtuMobileHeader;
                                final width = math.min(166.0, math.max(0.0,
                                    constraints.maxWidth - 2 * (EcjtuMobileHeader.sideInset + 52)));
                                return bar._messageSelector(ctx, width, cover: cover);
                              }),
                            ),
                          ),
                        ),
                      if (backTargets != null && header is EcjtuMobileHeader &&
                          ((header as EcjtuMobileHeader).onAi != null || conversation != null))
                        Positioned(
                          right: 21,
                          top: EcjtuMobileHeader.topGap + (EcjtuMobileHeader.toolbarExtent - 44) / 2,
                          child: IgnorePointer(
                            ignoring: !showHeader && conversation == null,
                            child: toolbarTransition(
                              showHeader || conversation != null,
                              (context, entering, t) {
                                final reveal = entering
                                    ? const Interval(.14, .55, curve: Curves.easeInOut).transform(t)
                                    : 1 - const Interval(.05, .35, curve: Curves.easeInOut).transform(t);
                                return ExcludeSemantics(
                                  excluding: !showHeader && conversation == null,
                                  child: Opacity(
                                    // MobileActionSurface is painted in Flutter. A nearly
                                    // transparent layer still samples the page on every scroll.
                                    opacity: reveal,
                                    child: MobileSheetHeader.pulse(
                                      context,
                                      conversation != null,
                                      (header as EcjtuMobileHeader)._buildHeader(
                                        context, actionsOnly: true,
                                        actionBlur: PaneGlassPulse.blurAt(Curves.easeOutQuad.transform(t)),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      if (backTargets != null && header is EcjtuMobileHeader)
                        Positioned(
                          left: 21,
                          top: EcjtuMobileHeader.topGap + (EcjtuMobileHeader.toolbarExtent - 44) / 2,
                          child: _ProfileMovingItem(
                            leading: true,
                            progress: (header as EcjtuMobileHeader).drawerProgress,
                            child: Tooltip(
                              triggerMode: TooltipTriggerMode.manual,
                              message: showHeader ? '打开侧栏' : conversation != null ? '返回聊天' : '返回',
                              child: toolbarTransition(
                                showHeader,
                                (context, entering, t) {
                                  if (IosPlatform.usesSystemGlass) {
                                    return IosGlassToolbar(
                                      color: MobileChromeButton.ink(context),
                                      actions: [
                                        if (showHeader)
                                          ('line.2.horizontal', '打开侧栏', (header as EcjtuMobileHeader).onMenu)
                                        else
                                          ('chevron.left', conversation == null ? '返回' : '返回聊天',
                                           () => (conversation?.back ?? backTargets!.values.lastOrNull ?? onBack)?.call()),
                                      ],
                                    );
                                  }
                                  final menu = entering == (t >= .32);
                                  return Transform.scale(
                                    scale: PaneGlassPulse.scaleAt(t),
                                    child: MobileChromeButton(
                                      inScene: true,
                                      browserTransition: true,
                                      menu: true,
                                      onTap: () {
                                        if (showHeader) {
                                          (header as EcjtuMobileHeader).onMenu?.call();
                                        } else {
                                          (conversation?.back ?? backTargets!.values.lastOrNull ?? onBack)?.call();
                                        }
                                      },
                                      icon: ChromeReveal(
                                        sigma: PaneGlassPulse.blurAt(t),
                                        child: Icon(menu ? CupertinoIcons.equal : CupertinoIcons.chevron_left,
                                          size: menu ? 25 : 21, color: MobileChromeButton.ink(context)),
                                      ),
                                    ),
                                  );
                                },
                                symbol: true,
                              ),
                            ),
                          ),
                        ),
                          ])),
                        ],
                      )),
                    );
                  },
                ),
              ),
            ),
            if (showHeader && !routed)
              ColoredBox(
                color: headerColor,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Builder(
                      builder: (context) {
                        final chromeWidth = _MobileChromeViewport.widthOf(
                          context,
                          MediaQuery.sizeOf(context).width,
                        );
                        return SizedBox(
                          width: MediaQuery.sizeOf(context).width,
                          height: EcjtuMobileHeader.toolbarExtent,
                          child: OverflowBox(
                            alignment: Alignment.topLeft,
                            minWidth: chromeWidth,
                            maxWidth: chromeWidth,
                            child: MediaQuery(
                              data: MediaQuery.of(context).copyWith(
                                size: Size(
                                  chromeWidth,
                                  MediaQuery.sizeOf(context).height,
                                ),
                              ),
                              child: LocalBackdropScope(child: header),
                            ),
                          ),
                        );
                      },
                    ),
                    if ((master != null || contentOwnsSplit) &&
                        splitOf(context))
                      Positioned(
                        key: const ValueKey('mobile-continuous-header-divider'),
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 1,
                        child: ColoredBox(
                          color: colors.dark
                              ? const Color(0xFF383838)
                              : const Color(0xFFCBCBCB),
                        ),
                      ),
                  ],
                ),
              ),
            if (showHeader && !routed && compactTop)
              const SizedBox(height: EcjtuMobileHeader.topGap),
          ],
        ),
      ),
    );
  }
}

class EcjtuMobileNavigationBar extends StatelessWidget {
  const EcjtuMobileNavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });
  final List<EcjtuMobileDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final opaque = MediaQuery.highContrastOf(context);
    if (IosPlatform.usesNativeTabs) {
      return EcjtuIosNavigationBar(
        labels: [for (final destination in destinations) destination.label],
        icons: [for (final destination in destinations) destination.icon],
        selectedIndex: selectedIndex,
        onSelected: onSelected,
        accent: colors.accent,
        dark: dark,
      );
    }
    final selectedLabel = dark
        ? colors.blue ? colors.accent : const Color(0xff64b5ff)
        : Color.alphaBlend(const Color(0x1A000000), colors.accent);
    final tint = dark ? colors.card : const Color(0xFFF9F9F9);
    final labelStyle = Theme.of(context).textTheme.labelSmall!.copyWith(
      fontSize: 11,
      height: 1.25,
      fontWeight: FontWeight.w500,
    );
    if ((defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS) &&
        !opaque &&
        !MediaQuery.disableAnimationsOf(context)) {
      return Padding(
        padding: EdgeInsets.fromLTRB(21, 0, 21, _tabBottomGap(context)),
        child: SizedBox(
          key: const ValueKey('mobile-bottom-tabs'),
          height: 62,
          child: TweenAnimationBuilder<double>(
            tween: Tween(
              end: destinations.length == 2
                  ? EcjtuIosNavigationBar.communicationsWidth
                  : 1.0,
            ),
            duration: EcjtuIosNavigationBar.widthTransition,
            curve: Curves.easeOutCubic,
            builder: (_, width, child) =>
                FractionallySizedBox(widthFactor: width, child: child),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, progress) => FadeTransition(
                opacity: progress,
                child: ScaleTransition(
                  scale: Tween(begin: .92, end: 1.0).animate(progress),
                  child: child,
                ),
              ),
              layoutBuilder: (current, outgoing) => Stack(
                fit: StackFit.expand,
                children: [
                  for (final old in outgoing)
                    IgnorePointer(child: ExcludeSemantics(child: old)),
                  if (current != null) current,
                ],
              ),
              child: CustomPaint(
                key: ValueKey(destinations.length),
                child: liquid.GlassTabBar.bottom(
                  key: const ValueKey('mobile-bottom-material'),
                  horizontalPadding: 0,
                  verticalPadding: 0,
                  barHeight: 62,
                  backgroundQuality: ImageFilter.isShaderFilterSupported
                      ? liquid.GlassQuality.premium
                      : liquid.GlassQuality.standard,
                  barBorderRadius: 31,
                  interactionGlowColor: Colors.white,
                  quality: liquid.GlassQuality.premium,
                  indicatorSettings: liquid.LiquidGlassSettings.ios26Indicator.copyWith(
                    lensModel: liquid.GlassLensModel.backdropIndicator,
                    thickness: 30,
                  ),
                  indicatorJelly: liquid.IndicatorJellyPhysics.native,
                  indicatorPinchStrength: .45,
                  indicatorColor: dark
                      ? const Color(0x27FFFFFF)
                      : const Color(0x1A000000),
                  settings: MobileChromeButton.material(context).copyWith(
                    lensModel: liquid.GlassLensModel.backdropBar,
                    thickness: 72,
                    blur: 2.95,
                    glassColor: dark
                        ? const Color(0x78222224)
                        : const Color(0x5CFAFAFA),
                    saturation: 1.5,
                  ),
                  indicatorBorderRadius: 27,
                  iconLabelSpacing: 2,
                  iconSize: 25,
                  selectedIndex: selectedIndex,
                  onTabSelected: onSelected,
                  selectedIconColor: dark ? selectedLabel : colors.accent,
                  unselectedIconColor: colors.text,
                  selectedLabelColor: selectedLabel,
                  unselectedLabelColor: colors.text,
                  selectedLabelStyle: labelStyle.copyWith(color: selectedLabel),
                  unselectedLabelStyle: labelStyle.copyWith(color: colors.text),
                  tabs: [
                    for (final destination in destinations)
                      liquid.GlassTab(
                        icon: EcjtuIcon(
                          destination.icon,
                          size: 25,
                          color: colors.text,
                        ),
                        activeIcon: EcjtuIcon(
                          destination.icon,
                          size: 25,
                          color: dark ? selectedLabel : colors.accent,
                        ),
                        label: destination.label,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, _tabBottomGap(context)),
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          key: const ValueKey('mobile-bottom-tabs'),
          child: BackdropFilter(
            enabled: !opaque && defaultTargetPlatform != TargetPlatform.iOS,
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              key: const ValueKey('mobile-bottom-material'),
              decoration: BoxDecoration(
                color: tint.withValues(
                  alpha: opaque || defaultTargetPlatform == TargetPlatform.iOS
                      ? 1
                      : .55,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: dark
                      ? const Color(0x66FFFFFF)
                      : const Color(0xFFBCC8D0),
                  width: 1,
                ),
              ),
              child: Padding(
                padding: EdgeInsets.only(bottom: 0),
                child: TDBottomTabBar(
                  TDBottomTabBarBasicType.iconText,
                  componentType: TDBottomTabBarComponentType.normal,
                  currentIndex: selectedIndex,
                  barHeight: 60,
                  centerDistance: 2,
                  useSafeArea: false,
                  showTopBorder: false,
                  backgroundColor: Colors.transparent,
                  selectedBgColor: Colors.transparent,
                  unselectedBgColor: Colors.transparent,
                  navigationTabs: [
                    for (var index = 0; index < destinations.length; index++)
                      TDBottomTabBarTabConfig(
                        tabText: destinations[index].label,
                        onTap: () => onSelected(index),
                        selectedIcon: EcjtuIcon(
                          destinations[index].icon,
                          size: 28,
                          color: colors.accent,
                        ),
                        unselectedIcon: EcjtuIcon(
                          destinations[index].icon,
                          size: 28,
                          color: colors.text,
                        ),
                        selectTabTextStyle: labelStyle.copyWith(
                          color: selectedLabel,
                        ),
                        unselectTabTextStyle: labelStyle.copyWith(
                          color: colors.text,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EcjtuMobileHeaderSurface extends StatelessWidget {
  const EcjtuMobileHeaderSurface({super.key, required this.child});

  static const double toolbarExtent = 53;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    return Container(
      height: toolbarExtent,
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(
          bottom: BorderSide(
            color: colors.dark
                ? const Color(0xFF383838)
                : const Color(0xFFCBCBCB),
          ),
        ),
      ),
      child: child,
    );
  }
}

class _MenuFlightDestination extends StatelessWidget {
  const _MenuFlightDestination({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ToolbarDestination(
    hidden: MobileMenuFlight.activeOf(context),
    child: child,
  );
}

class _ProfileMovingItem extends StatelessWidget {
  const _ProfileMovingItem({required this.progress, required this.child, this.leading = false});
  final ValueListenable<double>? progress;
  final Widget child;
  final bool leading;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    final item = leading
        ? _MenuFlightDestination(child: LocalBackdropScope(child: child))
        : child;
    final push = leading ? 0.0 : MobileMenuFlight.pushOf(context);
    double titleOpacity(double fraction) {
      final gap = width * (.5 - fraction) - 109;
      return Curves.easeInOut.transform((gap / 48).clamp(0.0, 1.0));
    }
    if (progress == null) {
      return leading ? item : Opacity(opacity: titleOpacity(push), child: item);
    }
    return ValueListenableBuilder<double>(
      valueListenable: progress!,
      child: item,
      builder: (_, fraction, content) {
        if (!leading) {
          final fade = const Interval(0, .28, curve: Curves.easeOut).transform(fraction);
          return Transform.translate(
            offset: Offset(-width * fraction, 0),
            child: Opacity(
              opacity: (1 - fade) * titleOpacity(push),
              child: ImageFiltered(
                enabled: !IosPlatform.usesSystemGlass && fade > .005 && fade < 1,
                imageFilter: ImageFilter.blur(sigmaX: 10 * fade, sigmaY: 10 * fade),
                child: content!,
              ),
            ),
          );
        }
        final fade = const Interval(0, .28, curve: Curves.easeOut).transform(fraction);
        final sigma = 10 * fade;
        return Transform.translate(
          offset: Offset(-width * fraction, 0),
          child: GlassFocus(sigma: sigma, opacity: 1 - fade,
            child: Opacity(opacity: (1 - fade).clamp(NativeBackdrop.enabled ? 1 / 255 : 0.0, 1.0), child: ImageFiltered(
              enabled: !IosPlatform.usesSystemGlass && sigma > .05 && fade < 1,
              imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: content!,
            )),
          ),
        );
      },
    );
  }
}

class _ProfileSourceAction extends StatelessWidget {
  const _ProfileSourceAction({required this.progress, required this.child});
  final ValueListenable<double>? progress;
  final Widget child;
  @override
  Widget build(BuildContext context) => progress == null ? child :
      ValueListenableBuilder<double>(valueListenable: progress!, child: child,
        builder: (_, value, content) => value > 0 ? const SizedBox.shrink() : content!);
}

class _ConversationHeading extends StatefulWidget {
  const _ConversationHeading({
    required this.progress,
    required this.title,
    required this.child,
  });

  final ValueListenable<double> progress;
  final String? title;
  final Widget child;

  @override
  State<_ConversationHeading> createState() => _ConversationHeadingState();
}

class _ConversationHeadingState extends State<_ConversationHeading> {
  late String? _lastTitle = widget.title;

  @override
  void didUpdateWidget(_ConversationHeading oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The route drops its callbacks on pop. Only keep the outgoing text.
    if (widget.title != null || widget.progress.value == 0) _lastTitle = widget.title;
  }

  @override
  Widget build(BuildContext context) {
    final title = _lastTitle;
    return ValueListenableBuilder<double>(
      valueListenable: widget.progress,
      child: widget.child,
      builder: (context, progress, selector) {
        final tabs = 1 - const Interval(.04, .32, curve: Curves.easeInOut)
            .transform(progress);
        final opacity = const Interval(.32, .66, curve: Curves.easeInOut)
            .transform(progress);
        return Stack(
          alignment: Alignment.center,
          children: [
            ToolbarDestination(
              hidden: tabs == 0,
              child: IgnorePointer(
                ignoring: progress > 0,
                child: Opacity(opacity: tabs, child: selector),
              ),
            ),
            if (title != null && opacity > 0)
              IgnorePointer(
                child: Opacity(
                  opacity: opacity,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 78),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(title, maxLines: 1, style: TextStyle(
                        color: EcjtuGlass.of(context).text,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      )),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

typedef MobileConversationHeader = ({String? owner, String title, VoidCallback back, VoidCallback profile});

class EcjtuMobileHeader extends StatelessWidget {
  final GlobalKey? profileSurfaceKey;
  final MobileConversationHeader? conversation;
  final ValueListenable<double>? drawerProgress;
  static const double sideInset = 21;
  static const double topGap = 10;
  static const double toolbarExtent = EcjtuMobileHeaderSurface.toolbarExtent;
  const EcjtuMobileHeader({
    super.key,
    this.name,
    this.studentId,
    this.system,
    this.onAccount,
    this.onBrand,
    this.onAi,
    this.showAccount = true,
    this.date,
    this.syncStatus,
    this.showSync = false,
    this.refreshing = false,
    this.onRefresh,
    this.badge,
    this.brandTitle = 'HuaZhu',
    this.compactBrand = false,
    this.onMenu,
    this.drawerProgress,
    this.pageTitle,
    this.onSearch,
    this.conversation,
    this.profileSurfaceKey,
    this.messageSection,
    this.retainedMessageSection,
    this.onMessageSection,
    this.onCommunications,
  });
  final String? name, studentId, system, date, syncStatus, badge;
  final bool compactBrand;
  final String? pageTitle;
  final VoidCallback? onSearch;
  final int? messageSection, retainedMessageSection;
  final ValueChanged<int>? onMessageSection;
  final VoidCallback? onMenu;
  final String brandTitle;
  final VoidCallback? onCommunications;
  final bool showSync, refreshing;
  final bool showAccount;
  final VoidCallback? onBrand;
  final VoidCallback? onAi;
  final VoidCallback? onAccount, onRefresh;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      PaintingBinding.instance.systemFonts,
      IosPlatform.headerSafeInsets,
    ]),
    builder: (context, _) {
      return ClipRect(
        clipBehavior: Clip.none,
        child: _HeaderTextBoundary(
          leading: onCommunications == null
              ? 0
              : (showSync ? 8 : 16) +
                    IosPlatform.headerSafeInsets.value.left +
                    42,
          child: _buildHeader(context),
        ),
      );
    },
  );

  Widget _messageSelector(BuildContext context, double segmentWidth, {
    ValueListenable<double>? cover,
  }) {
    final colors = EcjtuGlass.of(context);
    final visible = messageSection != null;
    final selector = LocalBackdropScope(
        child: SizedBox(
          height: 44,
          width: segmentWidth,
          child: IosPlatform.usesSystemGlass
                ? Center(child: SizedBox(
                    height: 34,
                    child: IosGlassSegments(
                      labels: const ['消息', '聊天'],
                      index: (messageSection ?? retainedMessageSection)!,
                      onChanged: onMessageSection,
                    ),
                  ))
                : liquid.GlassTabBar.bottom(
              barHeight: 44,
            horizontalPadding: 0,
            verticalPadding: 0,
            quality: liquid.GlassQuality.premium,
            settings: MobileChromeButton.material(context).copyWith(
              lensModel: liquid.GlassLensModel.backdropBar,
              thickness: 72,
              blur: 5,
              glassColor: colors.dark ? const Color(0x66121212) : const Color(0x66FAFAFA),
            ),
            tabs: const [
              liquid.GlassTab(label: '消息'),
              liquid.GlassTab(label: '聊天'),
            ],
            selectedIndex: (messageSection ?? retainedMessageSection)!,
            onTabSelected: onMessageSection!,
            selectedLabelStyle: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: colors.accent,
            ),
            unselectedLabelStyle: TextStyle(fontSize: 16, color: colors.muted),
          ),
        ),
    );
    if (cover != null || conversation != null) {
      return _ConversationHeading(
        progress: cover ?? kAlwaysCompleteAnimation,
        title: conversation?.title,
        child: selector,
      );
    }
    return ToolbarDestination(
      hidden: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: Duration(milliseconds: visible && !MediaQuery.disableAnimationsOf(context) ? 245 : 0),
        curve: Curves.easeInCubic,
        child: selector,
      ),
    );
  }

  Widget _homeMark() => SvgPicture.asset(
    switch (onMenu == null ? null : badge) {
      'Dev' => 'assets/icons/hz_mobile_dev.svg',
      'TEST' => 'assets/icons/hz_mobile_test.svg',
      'Pro' => 'assets/icons/hz_mobile_pro.svg',
      _ => 'assets/icons/huazhu_mark_mobile.svg',
    },
    width: onMenu == null || badge == null ? 34 : null,
    height: onMenu != null && badge != null ? 24 : null,
    semanticsLabel: onMenu == null ? null : '华助 ${badge ?? ""}',
  );
  bool usesCompactBrand(BuildContext context) =>
      onMenu != null ||
      compactBrand &&
          MediaQuery.orientationOf(context) == Orientation.portrait &&
          !showAccount &&
          !showSync &&
          View.of(context).physicalSize.shortestSide /
                  View.of(context).devicePixelRatio <
              600;
  Widget _buildHeader(BuildContext context, {bool actionsOnly = false, double actionBlur = 0}) {
    final colors = EcjtuGlass.of(context);
    final viewport = MediaQuery.sizeOf(context);
    final obstruction = IosPlatform.headerSafeInsets.value;
    final deviceSize =
        View.of(context).physicalSize / View.of(context).devicePixelRatio;
    final tablet = deviceSize.shortestSide >= 600;
    if (usesCompactBrand(context)) {
      Widget action(String name, String asset, VoidCallback press) => Tooltip(
        triggerMode: TooltipTriggerMode.manual,
        message: name,
        child: MobileChromeButton(
          menu: asset.isEmpty,
          onTap: press,
          icon: asset.isEmpty
              ? Icon(CupertinoIcons.equal, size: 25, color: MobileChromeButton.ink(context))
              : EcjtuIcon(asset, size: 23, color: MobileChromeButton.ink(context)),
        ),
      );
      if (onMenu != null && (pageTitle != null || badge != null)) {
        final grouped = onSearch != null && onAi != null;
        final pane = EcjtuPaneMotion.headerOf(context);
        final switching = pane != null && pane.chromeProgress > 0 && pane.chromeProgress < 1;
        final ai = switching && pane.showsAiActions;
        final width = grouped ? 92.0 : 44.0;
        final reveal = switching ? pane.actionProgress : 0.0;
        Widget tool(String label, Widget icon, VoidCallback press) =>
            SizedBox.square(
              dimension: 44,
              child: Semantics(
                label: label,
                button: true,
                child: CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: press,
                  pressedOpacity: MobileChromeFeedback.iconOpacity(context),
                  child: icon,
                ),
              ),
            );
        return TweenAnimationBuilder<double>(
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context)
                ? 0
                : (width > 44 ? 245 : 155),
          ),
          curve: Curves.easeOutCubic,
          tween: Tween(end: width),
          builder: (_, base, __) {
            final browser = BrowserToolbarMotion.of(context);
            return AnimatedBuilder(animation: browser, builder: (_, _) {
            final time = browser.value;
            final growth = const Interval(.30, .94, curve: Curves.easeOutCubic).transform(time);
            final target = base + (92 - base) * reveal;
            final extent = 44 + (target - 44) * growth;
            final segmentWidth = math.min(166.0,
                math.max(0.0, viewport.width - 2 * (sideInset + 44 + 8)));
            Widget actions() => IosPlatform.usesSystemGlass
                ? _MenuFlightDestination(child: _ProfileSourceAction(
                    progress: drawerProgress,
                    child: IosGlassToolbar(
                      key: profileSurfaceKey,
                      color: MobileChromeButton.ink(context),
                      actions: [
                        if (grouped) ('magnifyingglass', '搜索工作台', onSearch),
                        if (conversation != null)
                          ('person.crop.circle', '个人名片', conversation!.profile)
                        else
                          ('huazhu.ai', 'AI', onAi),
                      ],
                    ),
                  ))
                : SizedBox(
                      width: extent,
                      height: 44,
                      child: Transform.scale(
                        scale: time < 1 ? PaneGlassPulse.scaleAt(time) : 1,
                        alignment: Alignment(1 - 44 / extent, 0),
                        child: _MenuFlightDestination(child: _ProfileSourceAction(progress: drawerProgress, child: LocalBackdropScope(child: MobileChromeFeedback(child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              right: 0, top: 0, height: 44,
                              width: extent,
                              child: GlassFocus(sigma: 0, opacity: switching ? 1 - pane.headerHandoff : 1, child: MobileActionSurface(
                                key: profileSurfaceKey,
                                width: extent,
                                child: const SizedBox.expand(),
                              )),
                            ),
                            if (extent > 46)
                              Positioned(
                                right: extent - 46, top: 0,
                                child: IgnorePointer(
                                  ignoring: switching || !grouped || extent < 86,
                                  child: ChromeReveal(
                                    sigma: switching && grouped ? (1 - pane.symbolClarity) * 8 : math.max(actionBlur, PaneGlassPulse.blurAt(time)),
                                    opacity: Curves.easeInOut.transform(((extent - 56) / 34).clamp(0.0, 1.0)),
                                    child: ai || (!grouped && switching)
                                        ? SizedBox.square(dimension: 44,
                                            child: Center(child: AiToolbarIcon(CupertinoIcons.rectangle_on_rectangle, size: 21, color: MobileChromeButton.ink(context))))
                                        : !grouped
                                            ? SizedBox.square(dimension: 44, child: Center(
                                                child: const EcjtuSearchSymbol.launcher(size: 23)))
                                            : tool('搜索工作台',
                                            const EcjtuSearchSymbol.launcher(size: 23),
                                            onSearch ?? () {}),
                                  ),
                                ),
                              ),
                            Positioned(
                              right: 0, top: 0,
                              child: ChromeReveal(
                                sigma: switching ? (1 - pane.symbolClarity) * 8 : math.max(actionBlur, PaneGlassPulse.blurAt(time)),
                                child: ai
                                  ? SizedBox.square(dimension: 44, child: Center(
                                      child: AiToolbarIcon(CupertinoIcons.xmark, size: 21, color: MobileChromeButton.ink(context))))
                                  : AnimatedSwitcher(
                                      duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 500),
                                      transitionBuilder: MobileSheetHeader.symbol,
                                      child: KeyedSubtree(
                                        key: ValueKey(conversation != null),
                                        child: conversation != null
                                            ? tool('个人名片', Icon(CupertinoIcons.person_crop_circle, size: 22,
                                                color: MobileChromeButton.ink(context)), conversation!.profile)
                                            : tool('AI', EcjtuIcon('shell_ai.svg',
                                                size: 23, color: MobileChromeButton.ink(context)), onAi!),
                                      ),
                                    )),
                            ),
                          ],
                      )))))),
                    );
            if (actionsOnly) return actions();
            return SizedBox(
            height: toolbarExtent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: sideInset),
              child: Row(
                children: [
                  SizedBox(
                    width: extent,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: MobileBackSlot.of(context) != null
                          ? const SizedBox.square(dimension: 44)
                          : _ProfileMovingItem(progress: drawerProgress, leading: true,
                        child: IosPlatform.usesNativeTabs
                          ? EcjtuIosIconButton(
                              symbol: 'line.2.horizontal',
                              label: '打开侧栏',
                              size: 44,
                              glass: true,
                              color: MobileChromeButton.ink(context),
                              onPressed: onMenu,
                              fallback: Icon(
                                CupertinoIcons.equal,
                                color: MobileChromeButton.ink(context),
                              ),
                            )
                          : action('打开侧栏', '', onMenu!)),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: _ProfileMovingItem(
                        progress: drawerProgress,
                        child: PaneChromeFocus(
                          child: Stack(
                            alignment: Alignment.center,
                            clipBehavior: Clip.none,
                            children: [
                              if (MobileBackSlot.of(context) == null && messageSection != null)
                                _messageSelector(context, segmentWidth),
                              if (messageSection == null &&
                                  !(conversation != null && retainedMessageSection != null &&
                                      MobileBackSlot.of(context) != null))
                                pageTitle == null
                                    ? _homeMark()
                                    : FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          pageTitle!,
                                          style: TextStyle(color: colors.text, fontWeight: FontWeight.w600, fontSize: conversation == null ? 21 : 17),
                                        ),
                                      ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (onAi != null || conversation != null)
                    MobileBackSlot.of(context) == null ? actions() : SizedBox(width: extent)
                  else
                    SizedBox(
                      width: 44,
                      child: onSearch != null
                          ? MobileChromeButton(
                              icon: const EcjtuSearchSymbol.launcher(),
                              onTap: onSearch!,
                            )
                          : null,
                    ),
                ],
              ),
            ),
          );
            });
          },
        );
      }
      return SizedBox(
        height: toolbarExtent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: sideInset),
          child: Row(
            children: [
              if (onMenu != null && !IosPlatform.usesNativeTabs)
                action('打开侧栏', '', onMenu!)
              else if (onMenu != null)
                EcjtuIosIconButton(
                  symbol: 'line.2.horizontal',
                  label: '打开侧栏',
                  size: 44,
                  glass: true,
                  color: colors.accent,
                  onPressed: onMenu,
                  fallback: Icon(CupertinoIcons.equal, color: colors.accent),
                ),
              Expanded(
                child: Align(
                  alignment: onMenu != null
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _homeMark(),
                        if (onMenu == null) ...[
                          const SizedBox(width: 7),
                          EcjtuInkCenter(
                            inkCenterEm: .3795,
                            text: Text(
                              brandTitle,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: colors.text,
                                letterSpacing: .25,
                              ),
                            ),
                          ),
                          if (badge != null) ...[
                            const SizedBox(width: 5),
                            EcjtuEditionBadge(
                              label: badge!,
                              fontSize: 10,
                              color: colors.muted,
                              compact: true,
                              centered: true,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 1,
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (onMenu == null && onCommunications != null)
                action('通讯', 'communication.svg', onCommunications!),
              if (onAi != null) ...[
                if (onMenu == null) const SizedBox(width: 12),
                action('AI', 'shell_ai.svg', onAi!),
              ] else if (onMenu != null)
                const SizedBox(width: 44),
            ],
          ),
        ),
      );
    }
    final textStyle = Theme.of(context).textTheme.bodyMedium!;
    double widthOf(String value, TextStyle style) {
      final measure = TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = measure.width;
      measure.dispose();
      return width;
    }

    final bylineStyle = textStyle.copyWith(
      fontSize: 11,
      color: colors.muted,
      fontWeight: FontWeight.w400,
    );
    final bylineWidth = widthOf(AuthenticationCopy.byline, bylineStyle);
    final coreBrandWidth =
        widthOf(
          brandTitle,
          textStyle.copyWith(
            fontSize: tablet ? 18 : 16,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w600,
          ),
        ) +
        (badge?.isNotEmpty == true
            ? widthOf(
                    badge!,
                    textStyle.copyWith(
                      fontSize: tablet ? 11 : 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ) +
                  12
            : 0);
    bool bylineFits(double width) =>
        viewport.width > viewport.height &&
        viewport.width >= 600 &&
        width >= coreBrandWidth + bylineWidth + 12;

    return EcjtuMobileHeaderSurface(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          showSync ? 8 : 16,
          4,
          showSync ? 8 : 16,
          4,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compactPhone =
                showAccount &&
                (EcjtuMobileWorkspace.layoutOf(context)?.phone ?? false);
            final aiWidth = onAi == null
                ? 0.0
                : ((!showAccount && showSync) || compactPhone ? 32.0 : 44.0);
            final communicationWidth = onCommunications == null ? 0.0 : 36.0;
            final leadingInset = obstruction.left;
            final sideWidth =
                ((constraints.maxWidth -
                            (showAccount
                                ? (aiWidth + communicationWidth == 0 ? 64 : 100)
                                : aiWidth + 12)) /
                        2)
                    .clamp(
                      0.0,
                      showAccount
                          ? 132.0 +
                                (aiWidth > communicationWidth
                                    ? aiWidth
                                    : communicationWidth) +
                                (viewport.width > viewport.height &&
                                        constraints.maxWidth >= 600
                                    ? bylineWidth + 12
                                    : 0)
                          : double.infinity,
                    );
            final identityWidth = (constraints.maxWidth - sideWidth * 2 - 12)
                .clamp(0.0, double.infinity);
            final title = name?.isNotEmpty == true ? name! : '尚未登录';
            final full = studentId?.isNotEmpty == true
                ? '$title · $studentId'
                : title;
            final identityStyle = textStyle.copyWith(
              color: colors.text,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.3,
            );
            final showId =
                MediaQuery.sizeOf(context).width >= 600 &&
                widthOf(full, identityStyle) <= identityWidth;
            final statusStyle = textStyle.copyWith(
              color: colors.muted,
              fontSize: 11,
              height: 1.4,
            );
            final status = showSync ? syncStatus : null;
            Widget syncFeedback(double width) {
              final sync = DataSyncText.fromFeedback(status ?? '');
              final availableText = (width - 38).clamp(0.0, double.infinity);
              var time = sync.time;
              if (time != null &&
                  viewport.width <= viewport.height &&
                  widthOf(time, statusStyle) > availableText) {
                time =
                    RegExp(
                      r'(\d{1,2}:\d{2})(?::\d{2})?',
                    ).firstMatch(time)?.group(1) ??
                    time;
              }
              final statusWidth = widthOf(sync.status, statusStyle);
              final timeWidth = time == null ? 0.0 : widthOf(time, statusStyle);
              final textWidth =
                  (statusWidth > timeWidth ? statusWidth : timeWidth).clamp(
                    0.0,
                    availableText,
                  );
              return Tooltip(
                message: sync.details,
                child: SizedBox(
                  width: width,
                  height: 44,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: textWidth,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _outgoingHeaderText(
                              context,
                              Text(
                                sync.status,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: statusStyle,
                              ),
                            ),
                            if (time != null)
                              _outgoingHeaderText(
                                context,
                                Text(
                                  time,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: statusStyle,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      EcjtuDesktopIconButton(
                        icon: 'desktop_refresh.svg',
                        tooltip: sync.actionTooltip(refreshing: refreshing),
                        spinning: refreshing,
                        onPressed: refreshing ? null : onRefresh,
                      ),
                    ],
                  ),
                ),
              );
            }

            Widget brand(double width, {bool includeByline = false}) =>
                SizedBox(
                  width: width,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _outgoingHeaderText(
                          context,
                          EcjtuInkCenter(
                            inkCenterEm: .3795,
                            text: Text(
                              brandTitle,
                              style: textStyle.copyWith(
                                color: colors.text,
                                fontSize: tablet ? 18 : 16,
                                letterSpacing: 1.1,
                                fontWeight: FontWeight.w600,
                              ),
                              textHeightBehavior: const TextHeightBehavior(
                                applyHeightToFirstAscent: false,
                                applyHeightToLastDescent: false,
                              ),
                            ),
                          ),
                        ),
                        if (badge?.isNotEmpty == true) ...[
                          const SizedBox(width: 4),
                          Transform.translate(
                            offset: Offset.zero,
                            child: _outgoingHeaderText(
                              context,
                              EcjtuEditionBadge(
                                label: badge!,
                                fontSize: tablet ? 11 : 10,
                                color: colors.text,
                                centered: true,
                                compact: true,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                  vertical: 1,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (includeByline) ...[
                          const SizedBox(width: 12),
                          _outgoingHeaderText(
                            context,
                            Text(
                              AuthenticationCopy.byline,
                              maxLines: 1,
                              softWrap: false,
                              style: bylineStyle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );

            if ((!showAccount && showSync) || compactPhone) {
              final sync = DataSyncText.fromFeedback(
                showSync ? status ?? '' : date ?? '',
              );
              final syncTextWidth = widthOf(sync.status, statusStyle);
              final syncTimeWidth = widthOf(sync.time ?? '', statusStyle);
              final desiredFeedbackWidth =
                  (syncTextWidth > syncTimeWidth
                      ? syncTextWidth
                      : syncTimeWidth) +
                  38;
              final showByline =
                  bylineFits(constraints.maxWidth) &&
                  constraints.maxWidth >=
                      communicationWidth +
                          leadingInset +
                          coreBrandWidth +
                          bylineWidth +
                          12 +
                          8 +
                          desiredFeedbackWidth +
                          aiWidth;
              final minimumFeedback = widthOf('00:00', statusStyle) + 40;
              final availableBrand =
                  (constraints.maxWidth -
                          communicationWidth -
                          leadingInset -
                          aiWidth -
                          8 -
                          minimumFeedback)
                      .clamp(0.0, double.infinity);
              final desiredBrand =
                  coreBrandWidth + (showByline ? bylineWidth + 12 : 0);
              return Row(
                children: [
                  if (onCommunications != null)
                    SizedBox(
                      width: 36 + leadingInset,
                      height: 44,
                      child: Padding(
                        padding: EdgeInsets.only(left: leadingInset),
                        child: IconButton(
                          tooltip: '通讯',
                          padding: EdgeInsets.zero,
                          onPressed: onCommunications,
                          icon: _outgoingHeaderIcon(
                            context,
                            EcjtuIcon(
                              'communication.svg',
                              size: 24,
                              color: colors.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (compactPhone)
                    SizedBox(
                      width: desiredBrand.clamp(0.0, availableBrand),
                      child: Semantics(
                        button: onAccount != null,
                        label: '个人信息',
                        child: InkWell(
                          onTap: onAccount,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: _outgoingHeaderText(
                                      context,
                                      Text(
                                        brandTitle,
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style: textStyle.copyWith(
                                          color: colors.text,
                                          fontSize: tablet ? 18 : 16,
                                          letterSpacing: 1.1,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (badge?.isNotEmpty == true) ...[
                                    const SizedBox(width: 4),
                                    _outgoingHeaderText(
                                      context,
                                      EcjtuEditionBadge(
                                        label: badge!,
                                        fontSize: 10,
                                        color: colors.text,
                                        centered: true,
                                        compact: true,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 3,
                                          vertical: 1,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              _outgoingHeaderText(
                                context,
                                Text(
                                  [
                                    title,
                                    if (system?.isNotEmpty == true) system!,
                                  ].join(' · '),
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: statusStyle.copyWith(fontSize: 10),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    brand(
                      desiredBrand.clamp(0.0, availableBrand),
                      includeByline: showByline,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, space) => showSync
                          ? syncFeedback(space.maxWidth)
                          : Align(
                              alignment: Alignment.centerRight,
                              child: _outgoingHeaderText(
                                context,
                                Text(
                                  (date ?? '').replaceFirst(
                                    RegExp(r'\s+'),
                                    '\n',
                                  ),
                                  maxLines: 2,
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: statusStyle,
                                ),
                              ),
                            ),
                    ),
                  ),
                  if (onAi != null)
                    SizedBox(
                      width: aiWidth,
                      height: 44,
                      child: IconButton(
                        tooltip: 'AI',
                        padding: EdgeInsets.zero,
                        onPressed: onAi,
                        icon: _outgoingHeaderIcon(
                          context,
                          EcjtuIcon(
                            'shell_ai.svg',
                            size: 24,
                            color: colors.accent,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            }

            if (!showAccount) {
              final lines = (date ?? '').replaceFirst(RegExp(r'\s+'), '\n');
              final feedbackWidth = lines
                  .split('\n')
                  .fold<double>(
                    0,
                    (value, line) => value > widthOf(line, statusStyle)
                        ? value
                        : widthOf(line, statusStyle),
                  );
              final showLeadingByline =
                  bylineFits(constraints.maxWidth) &&
                  constraints.maxWidth >=
                      coreBrandWidth +
                          2 * (44 + leadingInset + bylineWidth + 2);
              final reservedSide =
                  (feedbackWidth + aiWidth + 8) > (44 + leadingInset)
                  ? feedbackWidth + aiWidth + 8
                  : 44 + leadingInset;
              final logoWidth = (constraints.maxWidth - 2 * reservedSide).clamp(
                60.0,
                double.infinity,
              );
              return SizedBox(
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (onCommunications != null || showLeadingByline)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.only(left: leadingInset),
                          child: SizedBox(
                            width:
                                44 + (showLeadingByline ? bylineWidth + 2 : 0),
                            height: 44,
                            child: Row(
                              children: [
                                if (onCommunications != null)
                                  SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: IconButton(
                                      tooltip: '通讯',
                                      onPressed: onCommunications,
                                      icon: _outgoingHeaderIcon(
                                        context,
                                        EcjtuIcon(
                                          'communication.svg',
                                          size: 24,
                                          color: colors.accent,
                                        ),
                                      ),
                                    ),
                                  ),
                                if (showLeadingByline) ...[
                                  const SizedBox(width: 2),
                                  _outgoingHeaderText(
                                    context,
                                    Text(
                                      AuthenticationCopy.byline,
                                      style: bylineStyle,
                                      maxLines: 1,
                                      softWrap: false,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    brand(logoWidth),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showSync)
                            syncFeedback(feedbackWidth)
                          else
                            _outgoingHeaderText(
                              context,
                              Text(
                                lines,
                                textAlign: TextAlign.center,
                                style: statusStyle,
                              ),
                            ),
                          if (onAi != null)
                            SizedBox(
                              width: aiWidth,
                              height: 44,
                              child: IconButton(
                                tooltip: 'AI',
                                padding: EdgeInsets.zero,
                                onPressed: onAi,
                                icon: _outgoingHeaderIcon(
                                  context,
                                  EcjtuIcon(
                                    'shell_ai.svg',
                                    size: 24,
                                    color: colors.accent,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (onCommunications != null)
                  SizedBox(
                    width: 36 + leadingInset,
                    height: 44,
                    child: Padding(
                      padding: EdgeInsets.only(left: leadingInset),
                      child: IconButton(
                        tooltip: '通讯',
                        onPressed: onCommunications,
                        padding: EdgeInsets.zero,
                        icon: _outgoingHeaderIcon(
                          context,
                          EcjtuIcon(
                            'communication.svg',
                            size: 24,
                            color: colors.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                SizedBox(
                  width: (sideWidth - communicationWidth - leadingInset).clamp(
                    0.0,
                    double.infinity,
                  ),
                  child: InkWell(
                    onTap: null,
                    child: FittedBox(
                      alignment: Alignment.center,
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _outgoingHeaderText(
                            context,
                            EcjtuInkCenter(
                              inkCenterEm: .3795,
                              text: Text(
                                brandTitle,
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                ),
                                maxLines: 1,
                                softWrap: false,
                                style: textStyle.copyWith(
                                  color: colors.text,
                                  fontSize: tablet ? 18 : 16,
                                  letterSpacing: 1.1,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          if (badge?.isNotEmpty == true) ...[
                            const SizedBox(width: 4),
                            Transform.translate(
                              offset: Offset.zero,
                              child: _outgoingHeaderText(
                                context,
                                EcjtuEditionBadge(
                                  label: badge!,
                                  fontSize: tablet ? 11 : 10,
                                  color: colors.text,
                                  centered: true,
                                  compact: true,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 1,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (bylineFits(sideWidth - communicationWidth)) ...[
                            const SizedBox(width: 12),
                            _outgoingHeaderText(
                              context,
                              Text(
                                AuthenticationCopy.byline,
                                maxLines: 1,
                                softWrap: false,
                                style: bylineStyle,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: InkWell(
                    onTap: showAccount ? onAccount : null,
                    child: Semantics(
                      button: onAccount != null,
                      label: '个人信息',
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (showAccount) ...[
                              _outgoingHeaderText(
                                context,
                                Text(
                                  showId ? full : title,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: identityStyle,
                                ),
                              ),
                              if (system?.isNotEmpty == true)
                                _outgoingHeaderText(
                                  context,
                                  Text(
                                    system!,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: textStyle.copyWith(
                                      color: colors.muted,
                                      fontSize: tablet ? 11 : 10,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: (sideWidth - aiWidth).clamp(0.0, double.infinity),
                  child: showSync
                      ? syncFeedback(
                          (sideWidth - aiWidth).clamp(0.0, double.infinity),
                        )
                      : date?.isNotEmpty == true
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: _outgoingHeaderText(
                            context,
                            Text(
                              date!.replaceFirst(RegExp(r'\s+'), '\n'),
                              maxLines: 2,
                              softWrap: false,
                              textAlign: TextAlign.center,
                              style: statusStyle,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                if (onAi != null)
                  IconButton(
                    tooltip: 'AI',
                    style: IconButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      maximumSize: const Size(44, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.standard,
                    ),
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 44,
                    ),
                    onPressed: onAi,
                    icon: _outgoingHeaderIcon(
                      context,
                      EcjtuIcon('shell_ai.svg', size: 24, color: colors.accent),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class EcjtuMobileMenuEntry {
  const EcjtuMobileMenuEntry(
    this.label,
    this.onTap, {
    this.selected = false,
    this.icon,
  });
  final String label;
  final String? icon;
  final VoidCallback onTap;
  final bool selected;
}

class EcjtuMobileMenu extends StatefulWidget {
  const EcjtuMobileMenu({
    super.key,
    required this.title,
    required this.entries,
    this.searchable = false,
    this.showHeading = true,
    this.cards = false,
  });
  final bool searchable, showHeading;
  final bool cards;
  final String title;
  final List<EcjtuMobileMenuEntry> entries;
  @override
  State<EcjtuMobileMenu> createState() => _EcjtuMobileMenuState();
}

class _EcjtuMobileMenuState extends State<EcjtuMobileMenu> {
  String _query = '';
  bool _searching = false;
  final _searchInput = TextEditingController();
  final _searchFocus = FocusNode();
  @override
  void dispose() {
    _searchInput.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _query.isEmpty
        ? widget.entries
        : widget.entries.where((entry) => entry.label.contains(_query)).toList();
    return EcjtuPageColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHeading) ...[
            EcjtuSearchLayout(
              visible: widget.searchable && _searching,
              query: _query,
              placeholder: '搜索设置',
              onActiveChanged: (active) => setState(() {
                _searching = active;
                if (!active) {
                  _query = '';
                  _searchInput.clear();
                }
              }),
              onQueryChanged: widget.searchable
                  ? (value) => setState(() => _query = value.trim())
                  : null,
              focusNode: _searchFocus,
              heading: SizedBox(
                height: EcjtuMetrics.pageHeaderHeightFor(context),
                child: EcjtuSectionTitle(
                  widget.title,
                  action: widget.searchable
                      ? EcjtuSearchAction(
                          label: '搜索设置',
                          active: _searching,
                          onPressed: () => setState(() {
                            _searching = !_searching;
                            if (!_searching) {
                              _query = '';
                              _searchInput.clear();
                            }
                          }),
                        )
                      : null,
                ),
              ),
              field: widget.searchable
                  ? SizedBox(
                      height: 44,
                      child: MobileGlassSearch(
                        controller: _searchInput,
                        autofocus: _searching,
                        focusNode: _searchFocus,
                        placeholder: '搜索设置',
                        onChanged: (value) =>
                            setState(() => _query = value.trim()),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
          ],
          for (final (index, entry) in entries.indexed)
            if (widget.cards)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: EcjtuEntryCard(
                  icon: entry.icon ?? 'shell_academic.svg',
                  title: entry.label,
                  detail: '',
                  selected: entry.selected,
                  onPressed: entry.onTap,
                ),
              )
            else
              EcjtuMobileCell(
                label: entry.label,
                showBottomBorder: index + 1 < entries.length,
                selected: entry.selected,
                onTap: entry.onTap,
              ),
        ],
      ),
    );
  }
}

class EcjtuMobileCell extends StatelessWidget {
  const EcjtuMobileCell({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.showBottomBorder = false,
    this.onTap,
  });
  final bool showBottomBorder;
  final String label;
  final String? icon;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    return TDCell(
      releaseFeedbackDelay: defaultTargetPlatform == TargetPlatform.iOS
          ? Duration.zero
          : const Duration(milliseconds: 100),
      titleWidget: Text(
        label,
        style: Theme.of(context).textTheme.bodyLarge!.copyWith(
          color: colors.text,
          fontSize: 14,
          height: 1.5,
        ),
      ),
      leftIconWidget: icon == null
          ? null
          : EcjtuIcon(icon!, size: 24, color: colors.accent),
      rightIconWidget: Icon(
        CupertinoIcons.chevron_forward,
        size: 16,
        color: colors.muted,
      ),
      showBottomBorder: showBottomBorder,
      style: TDCellStyle(
        backgroundColor: selected && EcjtuDirectorySelection.of(context)
            ? colors.selected
            : colors.card,
        clickBackgroundColor: colors.hover,
        borderedColor: colors.contentBorder,
        // TDCell includes the 0.5 dp rule in its content insets.
        padding: EdgeInsets.fromLTRB(20, 16, 20, showBottomBorder ? 16 : 16.5),
      ),
      onClick: onTap == null ? null : (_) => onTap!(),
    );
  }
}

class EcjtuMobileSegmented extends StatelessWidget {
  const EcjtuMobileSegmented({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
  });
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) => EcjtuSlidingSegments(
    items: labels,
    selectedIndex: selectedIndex,
    onChanged: onSelected,
  );
}

Widget _outgoingHeaderIcon(BuildContext context, Widget icon) =>
    _OutgoingHeaderIcon(child: icon);

class _OutgoingHeaderIcon extends StatelessWidget {
  const _OutgoingHeaderIcon({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final motion = EcjtuPaneMotion.headerOf(context);
    final opacity = motion == null ? 1.0 : 1 - motion.headerHandoff;
    return IgnorePointer(
      ignoring: opacity < 1,
      child: Opacity(opacity: opacity, child: child),
    );
  }
}

Widget _outgoingHeaderText(BuildContext context, Widget child) =>
    _OutgoingHeaderText(child: child);

class _OutgoingHeaderText extends StatelessWidget {
  const _OutgoingHeaderText({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final progress = EcjtuPaneMotion.contentProgressOf(context);
    return _MovingHeaderText(
      shift: -MediaQuery.sizeOf(context).width * progress * .29,
      child: PaneChromeFocus(child: child),
    );
  }
}

// Text shares the header's leading boundary; clipping each individual label
// would remove its first glyph before it reaches the communication button.
class _HeaderTextBoundary extends SingleChildRenderObjectWidget {
  const _HeaderTextBoundary({required this.leading, required super.child});
  final double leading;
  @override
  _RenderHeaderTextBoundary createRenderObject(BuildContext context) =>
      _RenderHeaderTextBoundary(leading);
  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHeaderTextBoundary object,
  ) {
    object.leading = leading;
  }
}

class _RenderHeaderTextBoundary extends RenderProxyBox {
  _RenderHeaderTextBoundary(this.leading);
  double leading;
}

class _MovingHeaderText extends SingleChildRenderObjectWidget {
  const _MovingHeaderText({required this.shift, required super.child});
  final double shift;
  @override
  _RenderMovingHeaderText createRenderObject(BuildContext context) =>
      _RenderMovingHeaderText(shift);
  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMovingHeaderText object,
  ) {
    object.shift = shift;
  }
}

class _RenderMovingHeaderText extends RenderProxyBox {
  _RenderMovingHeaderText(this._shift);
  double _shift;
  set shift(double value) {
    if (_shift == value) return;
    _shift = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    RenderObject? ancestor = parent;
    while (ancestor != null && ancestor is! _RenderHeaderTextBoundary) {
      ancestor = ancestor.parent;
    }
    if (_shift == 0 || ancestor is! _RenderHeaderTextBoundary) {
      super.paint(context, offset);
      return;
    }
    // Convert from the common header into each label's local coordinates. This
    // also respects FittedBox scaling, safe-area padding and the account layout.
    final toHeader = getTransformTo(ancestor);
    final fromHeader = Matrix4.copy(toHeader)..invert();
    final viewport = MatrixUtils.transformRect(
      fromHeader,
      Rect.fromLTRB(
        ancestor.leading,
        0,
        ancestor.size.width,
        ancestor.size.height,
      ),
    );
    final scaleX = toHeader.storage[0];
    final localShift = scaleX == 0 ? _shift : _shift / scaleX;
    context.pushClipRect(needsCompositing, offset, viewport, (context, offset) {
      context.paintChild(child!, offset + Offset(localShift, 0));
    });
  }
}

/// The body follows the same horizontal travel as its owning full-screen pane.
class EcjtuPaneContentMotion extends StatelessWidget {
  const EcjtuPaneContentMotion({
    super.key,
    required this.child,
    this.portraitOnly = false,
  });
  final Widget child;
  final bool portraitOnly;
  @override
  Widget build(BuildContext context) {
    final shift = portraitOnly
        ? 0.0
        : -MediaQuery.sizeOf(context).width *
              EcjtuPaneMotion.contentProgressOf(context) *
              .29;
    return Transform.translate(offset: Offset(shift, 0), child: child);
  }
}

double _tabBottomGap(BuildContext context) {
  final inset = MediaQuery.viewPaddingOf(context).bottom;
  return (inset + 4).clamp(
    MediaQuery.sizeOf(context).height < 500 ? 10.0 : 21.0,
    double.infinity,
  );
}

class _FlyingMenu extends StatelessWidget {
  const _FlyingMenu({required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final motion = EcjtuPaneMotion.of(context)!;
    final ai = motion.showsAiActions;
    if (IosPlatform.usesSystemGlass) {
      return IosGlassToolbar(color: MobileChromeButton.ink(context), actions: [
        if (ai) ('sidebar.left', '对话记录', onTap)
        else ('line.2.horizontal', '打开侧栏', () {}),
      ]);
    }
    final symbol = ChromeReveal(
        sigma: (1 - motion.symbolClarity) * 8,
        child: ai
            ? AiToolbarIcon(CupertinoIcons.sidebar_left, size: 22, color: MobileChromeButton.ink(context))
            : Icon(CupertinoIcons.equal, size: 25, color: MobileChromeButton.ink(context)),
    );
    if (defaultTargetPlatform == TargetPlatform.android && NativeBackdrop.enabled) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque, onTap: ai ? onTap : null,
        child: MobileChromeFeedback(
          menu: true,
          child: MobileActionSurface(width: 44, child: Center(child: symbol)),
        ),
      );
    }
    return MobileChromeButton(menu: true, onTap: () { if (ai) onTap?.call(); }, icon: symbol);
  }
}

class _FlyingActions extends StatelessWidget {
  const _FlyingActions({required this.onFloat, required this.onClose});
  final VoidCallback? onFloat, onClose;

  @override
  Widget build(BuildContext context) {
    final motion = EcjtuPaneMotion.of(context)!;
    final ai = motion.showsAiActions;
    final ink = MobileChromeButton.ink(context);
    if (IosPlatform.usesSystemGlass) {
      return IosGlassToolbar(reservePair: true, color: ink, actions: [
        if (ai) ...[
          ('rectangle.on.rectangle', '小窗对话', onFloat),
          ('xmark', '关闭 AI 聊天', onClose),
        ] else ...[
          if (motion.groupedActions) ('magnifyingglass', '搜索工作台', () {}),
          ('huazhu.ai', 'AI', () {}),
        ],
      ]);
    }
    Widget symbol(Widget icon, VoidCallback? action) => SizedBox.square(
      dimension: 44,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque, onTap: ai ? action : null,
        child: Center(child: icon),
      ),
    );
    return AiToolbarActions(
      transitioning: true,
      first: symbol(ai || !motion.groupedActions
          ? AiToolbarIcon(CupertinoIcons.rectangle_on_rectangle, size: 21, color: ink)
          : EcjtuSearchSymbol.launcher(size: 23, color: ink),
          motion.groupedActions || motion.actionProgress > .85 ? onFloat : null),
      second: symbol(ai ? AiToolbarIcon(CupertinoIcons.xmark, size: 21, color: ink)
          : EcjtuIcon('shell_ai.svg', size:23, color:ink), onClose),
    );
  }
}
