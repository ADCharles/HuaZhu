import 'dart:async';
import 'ai_controls_scope.dart';
import 'dart:math' show pi;

import 'package:flutter/cupertino.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling;
import '../theme/ecjtu_glass.dart';
import 'ecjtu_back_gesture.dart' show EcjtuNavigationTiming;

Color mobileSheetColor(BuildContext context) => EcjtuGlass.of(context).dark
    ? const Color(0xff1c1c1c)
    : const Color(0xfff2f2f7);

// Cupertino paints eight discrete positions per second. Keep the SDK painter
// and invalidate the sheet's glass source only when a tick actually changes.
class SheetActivityIndicator extends StatefulWidget {
  const SheetActivityIndicator({super.key, this.radius = 10});
  final double radius;

  @override
  State<SheetActivityIndicator> createState() => _SheetActivityIndicatorState();
}

class _SheetActivityIndicatorState extends State<SheetActivityIndicator> {
  Timer? _timer;
  int _step = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.of(context)) {
      _timer?.cancel();
      _timer = null;
    } else if (_timer == null) {
      final start = _step;
      _timer = Timer.periodic(const Duration(milliseconds: 125), (timer) {
        final next = (start + timer.tick) % 8;
        if (next != _step && WidgetsBinding.instance.framesEnabled) {
          setState(() => _step = next);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: _step * (pi / 4),
    child: CupertinoActivityIndicator(animating: false, radius: widget.radius),
  );
}

// A modal sheet owns its keyboard. Keep the covered route at its original
// viewport while the IME animates, including the system gesture inset.
class MobileSheetUnderlay extends StatelessWidget {
  const MobileSheetUnderlay({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final covered =
        media.viewInsets.bottom > 0 &&
        _MobileSheetRoute._active.any(
          (route) => route.navigator == Navigator.maybeOf(context),
        ) &&
        ModalRoute.isCurrentOf(context) == false;
    return MediaQuery(
      data: covered
          ? media.copyWith(
              viewInsets: media.viewInsets.copyWith(bottom: 0),
              padding: media.padding.copyWith(bottom: media.viewPadding.bottom),
            )
          : media,
      child: child,
    );
  }
}

const _sheetRadius = 38.0;

/// Creates an owned controller for a page that can outlive its visibility
/// in a sheet's nested Navigator. Only the dismissal gesture is shared.
ScrollController createMobileSheetScrollController(BuildContext context) {
  final primary = PrimaryScrollController.maybeOf(context);
  return primary is _SheetScrollController
      ? _SheetScrollController(primary.route)
      : ScrollController();
}

Future<T?> showMobileSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  ValueChanged<ModalRoute<T>>? onRouteCreated,
  double heightFactor = .93,
  bool handOffAfterDismissal = false,
}) {
  assert(heightFactor >= .1 && heightFactor <= 1);
  FocusManager.instance.primaryFocus?.unfocus();
  final body = SafeArea(
    top: false,
    child: AiControlsScope.captureDialog(
      context, RepaintBoundary(child: Builder(builder: builder)),
    ),
  );
  final route = _MobileSheetRoute<T>(
    dim: EcjtuGlass.of(context).dark
        ? const Color(0x59000000)
        : const Color(0x2B000000),
    topGap: (1 - heightFactor).clamp(0.0, .9),
    scrollableBuilder: (sheet, _) => Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * heightFactor,
        child: ClipRSuperellipse(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(_sheetRadius),
          ),
          child: ColoredBox(
            color: mobileSheetColor(sheet),
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(sheet).bottom,
              ),
              child: MediaQuery.removeViewInsets(
                context: sheet,
                removeBottom: true,
                child: body,
              ),
            ),
          ),
        ),
      ),
    ),
    handOffAfterDismissal: handOffAfterDismissal,
  );
  onRouteCreated?.call(route);
  final result = Navigator.of(context, rootNavigator: true).push<T>(route);
  return handOffAfterDismissal ? route.completed : result;
}

class _MobileSheetRoute<T> extends CupertinoSheetRoute<T> {
  _MobileSheetRoute({
    required this.dim,
    required this.handOffAfterDismissal,
    required super.topGap,
    required super.scrollableBuilder,
  });

  final bool handOffAfterDismissal;

  @override
  bool didPop(T? result) {
    if (handOffAfterDismissal && result != null && !_interactive) {
      controller!.reverseDuration = EcjtuNavigationTiming.pop;
    }
    return super.didPop(result);
  }

  static final _active = <_MobileSheetRoute<dynamic>>{};

  late final CurvedAnimation _sheetProgress;
  Animation<double> get _progress =>
      _interactive || popGestureInProgress ? animation! : _sheetProgress;

  @override
  void install() {
    super.install();
    _sheetProgress = CurvedAnimation(
      parent: animation!,
      curve: EcjtuNavigationTiming.curve,
      reverseCurve: EcjtuNavigationTiming.reverseCurve,
    );
    _active.add(this);
  }

  @override
  void dispose() {
    _sheetProgress.dispose();
    _active.remove(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget buildModalBarrier() {
    if (offstage) return super.buildModalBarrier();
    // Keep the same full-screen layer through entrance, drag and rebound.
    return RepaintBoundary(
      child: AnimatedModalBarrier(
        color: _progress.drive(ColorTween(begin: dim.withAlpha(0), end: dim)),
        dismissible: barrierDismissible,
        semanticsLabel: barrierLabel,
        barrierSemanticsDismissible: semanticsDismissible,
      ),
    );
  }

  // The standard sheet pop gesture blocks the entire Navigator until the
  // cancelled drag finishes animating. Keep a reversible drag local to this
  // sheet and start a route pop only when the dismissal is committed.
  late final _scroll = _SheetScrollController(this);
  bool _interactive = false;
  bool get _displaced => _interactive && !controller!.isCompleted;
  double get _height => navigator!.context.size!.height * (1 - topGap);

  @override
  Widget buildContent(BuildContext context) {
    Widget content = super.buildContent(context);
    // Our opaque 38dp shell already clips the same top corners. Preserve
    // Cupertino's sheet scope and gestures if the SDK adds its own outer clip.
    if (content is MediaQuery) {
      final outer = content.child;
      if (outer is ClipRSuperellipse &&
          outer.clipper == null &&
          outer.child != null &&
          outer.borderRadius ==
              const BorderRadius.vertical(top: Radius.circular(12))) {
        content = MediaQuery(data: content.data, child: outer.child!);
      }
    }
    // Hero measurement can mark the route's proxy animation complete for
    // one offstage frame. Only resume sampling when the controller settles.
    return _SheetSampling(
      animation: controller!.view,
      child: PrimaryScrollController(controller: _scroll, child: content),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return CupertinoSheetTransition(
      primaryRouteAnimation: _progress,
      secondaryRouteAnimation: secondaryAnimation,
      linearTransition: true,
      topGap: topGap,
      child: Listener(
        onPointerDown: (event) {
          if (_interactive && isCurrent && controller!.isAnimating) {
            controller!.stop();
            _held = event.pointer;
          }
        },
        onPointerCancel: (event) {
          _held = null;
          _release(0, cancel: true);
        },
        onPointerUp: (event) {
          if (event.pointer != _held) return;
          _held = null;
          _release(0, cancel: true);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragUpdate: (event) => _drag(event.primaryDelta!),
          onVerticalDragEnd: (event) => _release(event.primaryVelocity ?? 0),
          child: child,
        ),
      ),
    );
  }

  int? _held;
  double _drag(double delta) {
    if (!isCurrent || offstage) return delta;
    final motion = controller!;
    if (!_interactive && (delta <= 0 || !motion.isForwardOrCompleted)) {
      return delta;
    }
    if (motion.isCompleted && delta <= 0) return delta;
    // Catch a still-opening sheet at its painted position, before switching
    // from the entrance curve to direct finger tracking.
    final progress = _progress.value;
    if (!_interactive) {
      _interactive = true;
      final focus = FocusManager.instance.primaryFocus;
      if (focus is! FocusScopeNode) focus?.unfocus();
      changedInternalState();
    }
    _held = null;
    final height = _height;
    final distance = (1 - progress) * height;
    motion.value = 1 - ((distance + delta) / height).clamp(0.0, 1.0);
    return (distance + delta).clamp(-double.infinity, 0.0);
  }

  void _release(double velocity, {bool cancel = false}) {
    if (!_interactive || !isActive) return;
    final motion = controller!;
    final speed = velocity / _height;
    if (motion.isAnimating) return;
    if (!cancel &&
        isCurrent &&
        !motion.isCompleted &&
        (speed.abs() >= 2 ? speed > 0 : motion.value <= .52)) {
      navigator!.pop();
      if (motion.isAnimating) {
        motion.animateBack(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
      return;
    }
    void finish() {
      if (!isActive || !motion.isCompleted) return;
      _interactive = false;
      changedInternalState();
    }

    if (motion.isCompleted) {
      finish();
    } else {
      motion
          .animateTo(
            1,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          )
          .then<void>((_) => finish());
    }
  }

  final Color dim;
  @override
  Color get barrierColor => dim;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => '关闭';
}

class _SheetScrollController extends ScrollController {
  _SheetScrollController(this.route);
  final _MobileSheetRoute<dynamic> route;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _SheetPosition(
    route,
    physics: physics.applyTo(const AlwaysScrollableScrollPhysics()),
    context: context,
    oldPosition: oldPosition,
  );
}

class _SheetPosition extends ScrollPositionWithSingleContext {
  _SheetPosition(
    this.route, {
    required super.physics,
    required super.context,
    super.oldPosition,
  });
  final _MobileSheetRoute<dynamic> route;
  bool _movingSheet = false;
  bool _scrollingContent = false;

  @override
  void applyUserOffset(double delta) {
    // A returning sheet can be caught over a list that was scrolled
    // before the header was pulled. Restore the sheet before the list moves.
    if (!route._displaced &&
        (_scrollingContent || pixels > minScrollExtent || delta < 0)) {
      // Keep a scroll with the list even when it crosses the leading edge.
      _scrollingContent = true;
      super.applyUserOffset(delta);
      return;
    }
    if (route._displaced || (delta > 0 && pixels <= minScrollExtent)) {
      _movingSheet = true;
      delta = route._drag(delta);
      if (delta == 0) return;
    }
    if (maxScrollExtent > minScrollExtent) super.applyUserOffset(delta);
  }

  @override
  void goBallistic(double velocity) {
    _scrollingContent = false;
    if (_movingSheet) {
      _movingSheet = false;
      final stopList = route._displaced || pixels <= minScrollExtent;
      route._release(-velocity);
      if (stopList) velocity = 0;
    }
    super.goBallistic(maxScrollExtent == minScrollExtent ? 0 : velocity);
  }
}

class _SheetSampling extends StatusTransitionWidget {
  const _SheetSampling({required super.animation, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => BackdropSampling(
    paused: BackdropSampling.pausedOf(context) || !animation.isCompleted,
    child: child,
  );
}
