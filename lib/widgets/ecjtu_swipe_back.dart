import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/scheduler.dart';
import 'ecjtu_mobile_workspace.dart';
import 'ecjtu_native_controls.dart';
import 'ecjtu_back_gesture.dart';

/// Reserve only the edges so web content, text selection and horizontal lists
/// retain their gestures. Both the requested left swipe and iOS's leading-edge
/// back gesture call the page's existing back handler.
class EcjtuSwipeBack extends StatefulWidget {
  const EcjtuSwipeBack({
    super.key,
    required this.onBack,
    required this.child,
    this.enabled = true,
    this.navigationIdentity,
    this.onRootSwipe,
    this.usePaneMotion = false,
    this.useParentMotion = true,
    this.onBackGestureStart,
    this.directoryOnly = false,
  });
  final FutureOr<void> Function() onBack;
  final Widget child;
  final bool enabled;
  final Object? navigationIdentity;
  final ValueChanged<int>? onRootSwipe;
  final bool usePaneMotion;
  final bool directoryOnly;
  final bool useParentMotion;
  final VoidCallback? onBackGestureStart;

  @override
  State<EcjtuSwipeBack> createState() => _EcjtuSwipeBackState();
}

class _EcjtuSwipeBackState extends State<EcjtuSwipeBack> {
  double _distance = 0;
  bool _returning = false;
  final _registry = EcjtuBackGestureRegistry();
  EcjtuBackGestureDriver? _driver;
  bool _gestureActive = false;
  Object? _gestureIdentity;
  FutureOr<void> Function()? _gestureBack;

  @override
  void initState() {
    super.initState();
    _registry.addListener(_selectionChanged);
  }

  void _selectionChanged() {
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _registry.removeListener(_selectionChanged);
    _registry.dispose();
    super.dispose();
  }

  void _start() {
    if (_returning || _gestureActive || _registry.selectionActive) return;
    _gestureActive = true;
    _gestureIdentity = widget.navigationIdentity;
    _gestureBack = widget.onBack;
    _distance = 0;
    final pane = widget.usePaneMotion
        ? context.getInheritedWidgetOfExactType<EcjtuPaneBackGesture>()?.driver
        : null;
    final parent = context
        .getInheritedWidgetOfExactType<EcjtuParentBackGesture>()
        ?.driver;
    _driver =
        (pane?.ownsBack == true ? pane : null) ??
        _registry.current ??
        (widget.useParentMotion && parent?.ownsBack == true ? parent : null);
    // A child that is still entering/settling owns its return. Never borrow
    // an ancestor animation just because that child's driver is busy.
    if (_driver != null && !_driver!.canStart()) {
      _driver = null;
      _gestureActive = false;
      return;
    }
    widget.onBackGestureStart?.call();
    _driver?.start();
  }

  Future<void> _end(double velocity, {bool cancel = false}) async {
    // Flutter can cancel a recognizer before it ever starts a drag.
    if (!_gestureActive) return;
    _gestureActive = false;
    final driver = _driver;
    final identity = _gestureIdentity;
    final onBack = driver?.onBack ?? _gestureBack;
    _driver = null;
    if (driver != null) {
      _returning = true;
      try {
        if (await driver.end(
              velocity,
              cancel || widget.navigationIdentity != identity,
            ) &&
            mounted &&
            widget.enabled &&
            widget.navigationIdentity == identity) {
          FocusManager.instance.primaryFocus?.unfocus(
            disposition: UnfocusDisposition.scope,
          );
          await onBack?.call();
        }
      } on TickerCanceled {
        // Rotation, a tab change or explicit back can replace this gesture.
      } finally {
        driver.finish?.call();
        if (mounted) _returning = false;
      }
    } else if (!cancel &&
        mounted &&
        widget.enabled &&
        widget.navigationIdentity == identity &&
        !_returning &&
        (_distance > 56 || (_distance > 12 && velocity > 1))) {
      await _back(onBack);
    }
    _distance = 0;
  }

  Future<void> _back(FutureOr<void> Function()? onBack) async {
    if (_returning) return;
    _returning = true;
    try {
      FocusManager.instance.primaryFocus?.unfocus(
        disposition: UnfocusDisposition.scope,
      );
      await onBack?.call();
    } finally {
      if (mounted) _returning = false;
    }
  }

  Widget _edge({required bool leading}) => Positioned(
    left: leading ? 0 : null,
    right: leading ? null : 0,
    top: 60 + MediaQuery.paddingOf(context).top,
    bottom: 76 + MediaQuery.paddingOf(context).bottom,
    width: 24,
    child: ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => _start(),
        onHorizontalDragUpdate: (details) {
          if (_returning || !_gestureActive) return;
          final delta = (details.primaryDelta ?? 0) * (leading ? 1 : -1);
          _distance += delta;
          _driver?.update(delta / context.size!.width);
        },
        onHorizontalDragCancel: () => unawaited(_end(0, cancel: true)),
        onHorizontalDragEnd: (details) {
          final velocity = (details.primaryVelocity ?? 0) * (leading ? 1 : -1);
          unawaited(_end(velocity / context.size!.width));
        },
        child: const SizedBox.expand(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android) {
      return widget.child;
    }
    final enabled =
        widget.enabled &&
        !_registry.selectionActive &&
        EcjtuNativeControls.swipeBack.value &&
        (!EcjtuMobileWorkspace.usesSplitNavigation(context) ||
            EcjtuMobileWorkspace.directoryNavigationOf(context));
    if (enabled && widget.onRootSwipe != null) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => _distance = 0,
        onHorizontalDragUpdate: (details) =>
            _distance += details.primaryDelta ?? 0,
        onHorizontalDragCancel: () => _distance = 0,
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (_distance.abs() > 56 ||
              (_distance.abs() > 12 && velocity.abs() > 450)) {
            widget.onRootSwipe!(_distance < 0 ? 1 : -1);
          }
          _distance = 0;
        },
        child: widget.child,
      );
    }
    return EcjtuBackGestureScope(
      // A split-only handler must forward registrations to the original
      // phone handler in portrait, rather than swallow its motion drivers.
      registry:
          widget.directoryOnly &&
              !EcjtuMobileWorkspace.directoryNavigationOf(context)
          ? context
                    .dependOnInheritedWidgetOfExactType<EcjtuBackGestureScope>()
                    ?.registry ??
                _registry
          : _registry,
      child: LimitedBox(
        maxHeight: MediaQuery.sizeOf(context).height,
        maxWidth: MediaQuery.sizeOf(context).width,
        child: Stack(
        fit: StackFit.expand,
        // Keep the business subtree in the same slot when a root becomes a
        // child or the window rotates. Only the edge hit regions change.
        children: [
          widget.child,
          for (final leading in [true, false])
            if (enabled && (defaultTargetPlatform != TargetPlatform.android ||
                (leading ? MediaQuery.systemGestureInsetsOf(context).left
                         : MediaQuery.systemGestureInsetsOf(context).right) == 0))
              _edge(leading: leading),
        ],
        ),
      ),
    );
  }
}
