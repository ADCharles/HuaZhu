import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/scheduler.dart' show Ticker, TickerCallback;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show NativeBackdrop;

/// Keep layout / platform-view stalls out of the transition clock. The
/// Navigator still owns the ticker and direct gesture updates bypass it.
class NavigationVsync implements TickerProvider {
  NavigationVsync(this.owner);
  final TickerProvider owner;
  late final AnimationController controller;

  static AnimationController create({
    required TickerProvider vsync,
    required Duration duration,
    required Duration reverseDuration,
    String? debugLabel,
    double value = 0,
  }) {
    final clock = NavigationVsync(vsync);
    return clock.controller = AnimationController(
      vsync: defaultTargetPlatform == TargetPlatform.android && NativeBackdrop.enabled
          ? clock : vsync,
      duration: duration,
      reverseDuration: reverseDuration,
      debugLabel: debugLabel,
      value: value,
    );
  }

  @override
  Ticker createTicker(TickerCallback onTick) {
    const budget = Duration(microseconds: 16667);
    var previous = Duration.zero;
    return owner.createTicker((elapsed) {
      final played = controller.lastElapsedDuration ?? Duration.zero;
      final delta = played == Duration.zero || elapsed < previous
          ? elapsed : elapsed - previous;
      previous = elapsed;
      onTick(played + (delta > budget ? budget : delta));
    });
  }
}

mixin PacedNavigation<T> on TransitionRoute<T> {
  @override
  AnimationController createAnimationController() =>
      NavigationVsync.create(
        vsync: navigator!,
        duration: transitionDuration,
        reverseDuration: reverseTransitionDuration,
        debugLabel: debugLabel,
      );
}


/// Cupertino's page curves, with shorter app-specific button transitions.
/// Dragging is linear; only the release uses an easing curve.
abstract final class EcjtuNavigationTiming {
  static const push = Duration(milliseconds: 320);
  static const pop = Duration(milliseconds: 280);
  // Flutter's Cupertino dropped-swipe duration; do not shrink the remaining
  // travel into an 80 ms snap when the finger releases near the endpoint.
  static const gestureRelease = Duration(milliseconds: 350);
  static const curve = Curves.fastEaseInToSlowEaseOut;
  static final reverseCurve = Curves.fastEaseInToSlowEaseOut.flipped;

  static Future<bool> settle(
    AnimationController controller,
    double velocity, {
    bool cancel = false,
    double dismissedValue = 0,
  }) async {
    final progress = dismissedValue == 0
        ? 1 - controller.value
        : controller.value;
    final dismiss =
        !cancel && (velocity.abs() >= 1 ? velocity > 0 : progress >= .5);
    final target = dismiss ? dismissedValue : 1 - dismissedValue;
    final distance = (target - controller.value).abs();
    if (distance == 0) return dismiss;
    const duration = gestureRelease;
    if (target < controller.value) {
      await controller
          .animateBack(target, duration: duration, curve: curve)
          .orCancel;
    } else {
      await controller
          .animateTo(target, duration: duration, curve: curve)
          .orCancel;
    }
    return dismiss;
  }
}

/// Paint retained outgoing pages without letting their nested handlers claim input.
class EcjtuNavigationActivity extends InheritedWidget {
  const EcjtuNavigationActivity({
    super.key,
    required this.active,
    required super.child,
  });
  final bool active;
  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<EcjtuNavigationActivity>()
          ?.active ??
      true;
  @override
  bool updateShouldNotify(EcjtuNavigationActivity oldWidget) =>
      active != oldWidget.active;
}

/// Persistent selection belongs to a visible directory/detail pair.
class EcjtuDirectorySelection extends InheritedWidget {
  const EcjtuDirectorySelection({
    super.key,
    required this.enabled,
    required super.child,
  });
  final bool enabled;
  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<EcjtuDirectorySelection>()
          ?.enabled ??
      true;
  @override
  bool updateShouldNotify(EcjtuDirectorySelection oldWidget) =>
      enabled != oldWidget.enabled;
}

class EcjtuBackGestureDriver {
  const EcjtuBackGestureDriver({
    required this.canStart,
    required this.start,
    required this.update,
    required this.end,
    this.onBack,
    this.handlesBack,
    this.finish,
  });
  final bool Function() canStart;
  final bool Function()? handlesBack;
  bool get ownsBack => handlesBack?.call() ?? canStart();
  final VoidCallback start;
  final ValueChanged<double> update;

  final FutureOr<void> Function()? onBack;
  final VoidCallback? finish;

  /// True commits this driver's back action, falling back to the host only
  /// for drivers that animate the host's own navigation.
  final Future<bool> Function(double velocity, bool cancel) end;
}

class EcjtuBackGestureRegistry extends ChangeNotifier {
  final _selectionOwners = <Object>{};
  bool _disposed = false;
  bool get selectionActive => _selectionOwners.isNotEmpty;
  void selectionChanged(Object owner, bool active) {
    if (_disposed) return;
    final before = selectionActive;
    if (active) {
      _selectionOwners.add(owner);
    } else {
      _selectionOwners.remove(owner);
    }
    if (before != selectionActive) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _selectionOwners.clear();
    super.dispose();
  }

  final _entries = <EcjtuBackGestureEntry>[];
  EcjtuBackGestureEntry add(int depth, EcjtuBackGestureDriver driver) {
    final entry = EcjtuBackGestureEntry(depth, driver);
    _entries.add(entry);
    return entry;
  }

  void remove(EcjtuBackGestureEntry entry) => _entries.remove(entry);
  EcjtuBackGestureDriver? get current {
    EcjtuBackGestureEntry? selected;
    for (final entry in _entries) {
      if ((selected == null || entry.depth >= selected.depth) &&
          entry.driver.ownsBack) {
        selected = entry;
      }
    }
    return selected?.driver;
  }
}

class EcjtuBackGestureEntry {
  EcjtuBackGestureEntry(this.depth, this.driver);
  final int depth;
  EcjtuBackGestureDriver driver;
}

class EcjtuBackGestureScope extends InheritedWidget {
  const EcjtuBackGestureScope({
    super.key,
    required this.registry,
    required super.child,
  });
  final EcjtuBackGestureRegistry registry;
  @override
  bool updateShouldNotify(EcjtuBackGestureScope oldWidget) =>
      registry != oldWidget.registry;
}

/// Register with the nearest edge handler. The deepest active page wins, so
/// a calculator returns to its catalogue instead of closing the workbench.
class EcjtuBackGestureRegion extends StatefulWidget {
  const EcjtuBackGestureRegion({
    super.key,
    required this.driver,
    required this.child,
  });
  final EcjtuBackGestureDriver driver;
  final Widget child;
  @override
  State<EcjtuBackGestureRegion> createState() => _EcjtuBackGestureRegionState();
}

class _EcjtuBackGestureRegionState extends State<EcjtuBackGestureRegion> {
  EcjtuBackGestureRegistry? _registry;
  EcjtuBackGestureEntry? _entry;
  bool _active = true;
  EcjtuBackGestureDriver get _guardedDriver {
    // A gesture owns one driver for its entire lifetime, even if the region
    // rebuilds while the outgoing page is settling.
    final driver = widget.driver;
    return EcjtuBackGestureDriver(
      handlesBack: () => mounted && _active && driver.ownsBack,
      canStart: () => mounted && _active && driver.canStart(),
      start: driver.start,
      update: driver.update,
      end: (velocity, cancel) => mounted
          ? driver.end(velocity, cancel || !_active)
          : Future<bool>.value(false),
      onBack: driver.onBack == null
          ? null
          : () async {
              if (mounted && _active) await driver.onBack!();
            },
      finish: driver.finish,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _active = EcjtuNavigationActivity.of(context);
    final registry = context
        .dependOnInheritedWidgetOfExactType<EcjtuBackGestureScope>()
        ?.registry;
    if (identical(registry, _registry)) return;
    if (_entry != null) _registry?.remove(_entry!);
    _registry = registry;
    var depth = 0;
    context.visitAncestorElements((_) {
      depth++;
      return true;
    });
    _entry = registry?.add(depth, _guardedDriver);
  }

  @override
  void didUpdateWidget(EcjtuBackGestureRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    _entry?.driver = _guardedDriver;
  }

  @override
  void dispose() {
    if (_entry != null) _registry?.remove(_entry!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      EcjtuParentBackGesture(driver: _guardedDriver, child: widget.child);
}

/// A full-screen AI/browser pane is outside its own edge handler. Expose its
/// controller downward without moving or recreating the platform-view subtree.
class EcjtuPaneBackGesture extends InheritedWidget {
  const EcjtuPaneBackGesture({
    super.key,
    required this.driver,
    required super.child,
  });
  final EcjtuBackGestureDriver driver;
  @override
  bool updateShouldNotify(EcjtuPaneBackGesture oldWidget) =>
      driver != oldWidget.driver;
}

class EcjtuParentBackGesture extends InheritedWidget {
  const EcjtuParentBackGesture({
    super.key,
    required this.driver,
    required super.child,
  });
  final EcjtuBackGestureDriver driver;
  @override
  bool updateShouldNotify(EcjtuParentBackGesture oldWidget) =>
      driver != oldWidget.driver;
}
