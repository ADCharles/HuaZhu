import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

class EcjtuScrollBehavior extends MaterialScrollBehavior {
  const EcjtuScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => switch (getPlatform(
    context,
  )) {
    TargetPlatform.android || TargetPlatform.iOS
        when CupertinoSheetRoute.hasParentSheet(context) =>
      const _SheetEdgePhysics(parent: RangeMaintainingScrollPhysics()),
    TargetPlatform.android || TargetPlatform.iOS => const _MobileEdgePhysics(
      parent: RangeMaintainingScrollPhysics(),
    ),
    _ => const ClampingScrollPhysics(parent: RangeMaintainingScrollPhysics()),
  };

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

class _MobileEdgePhysics extends BouncingScrollPhysics {
  const _MobileEdgePhysics({super.parent});

  static const double edgeTravel = 40;

  @override
  _MobileEdgePhysics applyTo(ScrollPhysics? ancestor) =>
      _MobileEdgePhysics(parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    final lower = math.min(
      position.minScrollExtent - edgeTravel,
      position.pixels,
    );
    final upper = math.max(
      position.maxScrollExtent + edgeTravel,
      position.pixels,
    );
    return value - value.clamp(lower, upper);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.outOfRange) {
      final edge = position.pixels < position.minScrollExtent
          ? position.minScrollExtent
          : position.maxScrollExtent;
      return ScrollSpringSimulation(
        spring,
        position.pixels,
        edge,
        0,
        tolerance: toleranceFor(position),
      );
    }
    final simulation = super.createBallisticSimulation(position, velocity);
    return simulation == null
        ? null
        : _MobileEdgeSimulation(
            simulation,
            position.minScrollExtent,
            position.maxScrollExtent,
          );
  }
}

class _SheetEdgePhysics extends _MobileEdgePhysics {
  const _SheetEdgePhysics({super.parent});

  @override
  _SheetEdgePhysics applyTo(ScrollPhysics? ancestor) =>
      _SheetEdgePhysics(parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (position.axis != Axis.vertical) {
      return super.applyPhysicsToUserOffset(position, offset);
    }
    final pixels = position.pixels;
    final edge = offset > 0
        ? position.minScrollExtent
        : position.maxScrollExtent;
    final remaining = (pixels - edge) * offset.sign;
    if (remaining >= offset.abs()) return offset;
    // Integrate the same rubber-band curve as the fling, including a move
    // that straddles the edge. Reversing direction immediately unwinds it.
    const limit = _MobileEdgePhysics.edgeTravel;
    final past = math.max(0.0, -remaining);
    if (past >= limit) return 0;
    final drag = offset.abs() - math.max(remaining, 0.0);
    final distance = past * limit / (limit - past) + drag * frictionFactor(0);
    return offset.sign * (remaining + distance * limit / (limit + distance));
  }
}

class _MobileEdgeSimulation extends Simulation {
  _MobileEdgeSimulation(this.simulation, this.minExtent, this.maxExtent);

  final Simulation simulation;
  final double minExtent, maxExtent;

  @override
  double x(double time) {
    final position = simulation.x(time);
    final edge = position.clamp(minExtent, maxExtent);
    final distance = position - edge;
    return edge + distance * _compression(distance);
  }

  @override
  double dx(double time) {
    final position = simulation.x(time);
    final compression = _compression(
      position - position.clamp(minExtent, maxExtent),
    );
    return simulation.dx(time) * compression * compression;
  }

  double _compression(double distance) =>
      _MobileEdgePhysics.edgeTravel /
      (_MobileEdgePhysics.edgeTravel + distance.abs());

  @override
  bool isDone(double time) => simulation.isDone(time);
}
