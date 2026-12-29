import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropPageMotion;
import 'mobile_sheet.dart';
import 'ecjtu_native_controls.dart';
import 'ecjtu_back_gesture.dart';
import '../theme/ecjtu_glass.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Material;

class EcjtuComponentReveal extends StatelessWidget {
  const EcjtuComponentReveal({
    super.key,
    required this.progress,
    required this.child,
  });
  final double progress;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final t = MediaQuery.disableAnimationsOf(context)
        ? (progress > .5 ? 1.0 : 0.0)
        : progress.clamp(0.0, 1.0);
    return IgnorePointer(
      ignoring: t < 1,
      child: Opacity(opacity: Curves.easeOut.transform(t), child: child),
    );
  }
}

/// A local Cupertino route stack leaves the application tabs and chrome in place.
/// Outgoing routes stay mounted until the native-style push/pop finishes.
class EcjtuPageEntrance extends StatefulWidget {
  const EcjtuPageEntrance({
    super.key,
    required this.identity,
    required this.child,
    this.enabled = true,
    this.depth = 1,
    this.onBack,
  });
  final Object identity;
  final Widget child;
  final bool enabled;
  final int depth;
  final VoidCallback? onBack;
  @override
  State<EcjtuPageEntrance> createState() => _EcjtuPageEntranceState();
}

class _EcjtuPageEntranceState extends State<EcjtuPageEntrance> {
  GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  late final List<({Object id, Object token, int depth, Widget child})> _pages;
  final _routes = <Object, _SettingsPage>{};
  Color? _routeColor;
  ScrollController? _routeScroll;
  bool? _routeSheet;
  @override
  void initState() {
    super.initState();
    _pages = [
      (
        id: widget.identity,
        token: Object(),
        depth: widget.depth,
        child: widget.child,
      ),
    ];
  }

  @override
  void didUpdateWidget(EcjtuPageEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.enabled && widget.enabled) {
      _navigator = GlobalKey<NavigatorState>();
      _pages
        ..clear()
        ..add((
          id: widget.identity,
          token: Object(),
          depth: widget.depth,
          child: widget.child,
        ));
      return;
    }
    final index = _pages.indexWhere((page) => page.id == widget.identity);
    final token = index >= 0 ? _pages[index].token : Object();
    if (index >= 0) {
      _pages.removeRange(index, _pages.length);
    } else {
      _pages.removeWhere((page) => page.depth >= widget.depth);
    }
    _pages.add((
      id: widget.identity,
      token: token,
      depth: widget.depth,
      child: widget.child,
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final sheet = CupertinoSheetRoute.hasParentSheet(context);
    // Each nested route installs a new primary controller, hiding the sheet's.
    final scroll = sheet ? PrimaryScrollController.maybeOf(context) : null;
    final color = sheet ? mobileSheetColor(context) : EcjtuGlass.of(context).content;
    if (color != _routeColor || scroll != _routeScroll || sheet != _routeSheet) {
      _routes.clear();
      _routeColor = color;
      _routeScroll = scroll;
      _routeSheet = sheet;
    }
    _routes.removeWhere((token, _) => !_pages.any((p) => p.token == token));
    final current = _pages.last;
    if (!identical(_routes[current.token]?.content, current.child)) {
      _routes.remove(current.token);
    }
    return Navigator(
      key: _navigator,
      pages: [
        for (final page in _pages)
          _routes.putIfAbsent(page.token, () => _SettingsPage(
            content: page.child,
            key: ValueKey(page.id),
            token: page.token,
            aiSheet: sheet &&
                (page.child.key == const ValueKey('ai-settings-inline') ||
                    (page.child is CallbackShortcuts &&
                        const {'directory', 'services-1', 'services-2'}
                            .contains(page.id))),
            child: Material(
              color: color,
              child: scroll == null
                  ? page.child
                  : PrimaryScrollController(controller: scroll, child: page.child),
            ),
          )),
      ],
      onDidRemovePage: (page) {
        if (page is _SettingsPage &&
            identical(page.token, _pages.last.token) &&
            page.key == ValueKey(widget.identity)) {
          widget.onBack?.call();
        }
      },
    );
  }
}

/// Cupertino's route barrier dims the parent and its edge decoration paints a
/// broad band. Keep the route/gesture lifecycle, but paint only the two pages.
class _SettingsPage extends Page<void> {
  const _SettingsPage({
    required super.key,
    required this.token,
    required this.content,
    required this.aiSheet,
    required this.child,
  });
  final Object token;
  final Widget content;
  final bool aiSheet;
  final Widget child;
  @override
  Route<void> createRoute(BuildContext context) => _SettingsRoute(this);
}

class _SettingsRoute extends PageRoute<void>
    with CupertinoRouteTransitionMixin<void>, PacedNavigation<void> {
  _SettingsRoute(_SettingsPage page) : super(settings: page);

  bool _coveredByPage = false;

  @override
  void didChangeNext(Route<dynamic>? nextRoute) {
    _coveredByPage = nextRoute is _SettingsRoute;
    super.didChangeNext(nextRoute);
  }

  @override
  AnimationController createAnimationController() {
    if (!(settings as _SettingsPage).aiSheet) {
      return super.createAnimationController();
    }
    return AnimationController(
      vsync: navigator!,
      duration: transitionDuration,
      reverseDuration: reverseTransitionDuration,
      debugLabel: debugLabel,
    );
  }

  @override
  String? get title => null;
  @override
  Duration get transitionDuration =>
      EcjtuNativeControls.pageSlideAnimation.value
      ? EcjtuNavigationTiming.push
      : Duration.zero;
  @override
  Duration get reverseTransitionDuration =>
      EcjtuNativeControls.pageSlideAnimation.value
      ? EcjtuNavigationTiming.pop
      : Duration.zero;
  @override
  bool get popGestureEnabled =>
      EcjtuNativeControls.swipeBack.value && super.popGestureEnabled;
  @override
  bool get maintainState => true;
  @override
  Color? get barrierColor => null;
  @override
  Widget buildContent(BuildContext context) => EcjtuBackGestureRegion(
    driver: EcjtuBackGestureDriver(
      handlesBack: () =>
          isCurrent && !isFirst && TickerMode.valuesOf(context).enabled,
      canStart: () =>
          isCurrent &&
          TickerMode.valuesOf(context).enabled &&
          popGestureEnabled &&
          !MediaQuery.disableAnimationsOf(context) &&
          EcjtuNativeControls.pageSlideAnimation.value,
      start: () => navigator!.didStartUserGesture(),
      update: (delta) => controller!.value -= delta,
      end: (velocity, cancel) async {
        final owner = navigator!;
        try {
          // Match Cupertino's route lifecycle: pop while the route is still
          // present, then complete its linear gesture animation. Reaching
          // dismissed before popping can remove the overlay mid-transition.
          final forward = !isCurrent
              ? isActive
              : cancel ||
                    (velocity.abs() >= 1
                        ? velocity <= 0
                        : controller!.value > .5);
          if (!forward && isCurrent) owner.pop();
          if (forward) {
            await controller!
                .animateTo(
                  1,
                  duration: EcjtuNavigationTiming.gestureRelease,
                  curve: EcjtuNavigationTiming.curve,
                )
                .orCancel;
          } else if (controller!.isAnimating) {
            await controller!
                .animateBack(
                  0,
                  duration: EcjtuNavigationTiming.gestureRelease,
                  curve: EcjtuNavigationTiming.curve,
                )
                .orCancel;
          }
        } finally {
          owner.didStopUserGesture();
        }
        return false;
      },
    ),
    child: (settings as _SettingsPage).child,
  );
  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final transition = CupertinoRouteTransitionMixin.buildPageTransitions<void>(
      this,
      context,
      animation,
      secondaryAnimation,
      child,
    );
    // The public builder supplies Cupertino's back-gesture detector. Retain it
    // rather than reimplementing gesture velocity, cancellation or route pops.
    if (transition is! CupertinoPageTransition) return transition;
    return _SettingsSlide(
      primary: animation,
      secondary: secondaryAnimation,
      linear: popGestureInProgress,
      clipBehind: _coveredByPage && CupertinoSheetRoute.hasParentSheet(context),
      // ModalRoute already isolates the page below Cupertino's transparent
      // gesture detector. A second layer would move with it on every frame.
      child: (settings as _SettingsPage).aiSheet
          ? transition.child
          : RepaintBoundary(child: transition.child),
    );
  }
}

class _SettingsSlide extends StatefulWidget {
  const _SettingsSlide({
    required this.primary,
    required this.secondary,
    required this.linear,
    required this.clipBehind,
    required this.child,
  });
  final Animation<double> primary, secondary;
  final bool linear, clipBehind;
  final Widget child;
  @override
  State<_SettingsSlide> createState() => _SettingsSlideState();
}

class _SettingsSlideState extends State<_SettingsSlide> {
  late CurvedAnimation _primary, _secondary, _cover;
  void _setup() {
    _primary = CurvedAnimation(
      parent: widget.primary,
      curve: Curves.fastEaseInToSlowEaseOut,
      reverseCurve: Curves.fastEaseInToSlowEaseOut.flipped,
    );
    _cover = CurvedAnimation(
      parent: widget.secondary,
      curve: Curves.fastEaseInToSlowEaseOut,
      reverseCurve: Curves.fastEaseInToSlowEaseOut.flipped,
    );
    _secondary = CurvedAnimation(
      parent: widget.secondary,
      curve: Curves.linearToEaseOut,
      reverseCurve: Curves.easeInToLinear,
    );
  }

  @override
  void initState() {
    super.initState();
    _setup();
  }

  @override
  void didUpdateWidget(_SettingsSlide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.primary != widget.primary ||
        oldWidget.secondary != widget.secondary ||
        oldWidget.linear != widget.linear) {
      _primary.dispose();
      _secondary.dispose();
      _cover.dispose();
      _setup();
    }
  }

  @override
  void dispose() {
    _primary.dispose();
    _secondary.dispose();
    _cover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ModalRoute already invokes buildTransitions on both animation ticks.
    final primary = widget.linear ? widget.primary : _primary;
    final secondary = widget.linear ? widget.secondary : _secondary;
    final front = widget.linear ? widget.secondary : _cover;
    final covered = widget.clipBehind && widget.secondary.isAnimating
        ? front.value
        : 0.0;
    final direction = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    return BackdropPageMotion(
      moving: widget.primary.isAnimating || widget.secondary.isAnimating,
      child: AbsorbPointer(
        absorbing: widget.linear ||
            widget.primary.status == AnimationStatus.reverse ||
            widget.primary.status == AnimationStatus.dismissed ||
            widget.secondary.status != AnimationStatus.dismissed,
        child: ClipRect(
          clipBehavior: covered > 0 ? Clip.hardEdge : Clip.none,
          clipper: _SheetPageClip(covered, direction < 0),
          child: FractionalTranslation(
            translation: Offset(-direction * secondary.value / 3, 0),
            transformHitTests: false,
            child: FractionalTranslation(
              translation: Offset(direction * (1 - primary.value), 0),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

// Opaque sheet pages slide over one another. Leave a small overlap at the
// fractional edge so that both pages paint behind a physical boundary pixel.
class _SheetPageClip extends CustomClipper<Rect> {
  const _SheetPageClip(this.covered, this.rtl);
  final double covered;
  final bool rtl;

  @override
  Rect getClip(Size size) {
    final width = (size.width * (1 - covered) + 2).clamp(0.0, size.width);
    return Rect.fromLTWH(rtl ? size.width - width : 0, 0, width, size.height);
  }

  @override
  bool shouldReclip(_SheetPageClip oldClipper) =>
      covered != oldClipper.covered || rtl != oldClipper.rtl;
}

/// Progress supplied by the owning directory transition, rather than a second timer.
class EcjtuLocalChromeMotion extends InheritedWidget {
  const EcjtuLocalChromeMotion({
    super.key,
    required this.progress,
    required super.child,
  });
  final double progress;
  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<EcjtuLocalChromeMotion>()
          ?.progress ??
      1;
  @override
  bool updateShouldNotify(EcjtuLocalChromeMotion oldWidget) =>
      progress != oldWidget.progress;
}

class EcjtuRouteComponentReveal extends StatelessWidget {
  const EcjtuRouteComponentReveal({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    final parent = EcjtuLocalChromeMotion.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([
        route?.animation,
        route?.secondaryAnimation,
      ]),
      child: child,
      builder: (context, child) {
        final visible =
            (route?.animation?.value ?? 1) *
            (1 - (route?.secondaryAnimation?.value ?? 0)) *
            parent;
        return EcjtuComponentReveal(
          progress: visible.clamp(0.0, 1.0),
          child: child!,
        );
      },
    );
  }
}
