// Adapted from Liquidum 1.1.0, lib/src/glass_menu.dart (MIT).
// See assets/licenses/liquidum-MIT.txt.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/physics.dart';

import '../../utils/liquidum_spring.dart';

/// Liquidum's vertical launch spring opens the menu. On return the center
/// follows the contracting bounds all the way to the trigger.
class LiquidumMenuMorph {
  // The small circle becomes visible while the menu is still contracting.
  // Its horizontal travel settles before the vertical recoil. Both are in
  // units of the trigger diameter, mirrored for menus above the button.
  static const returnDuration = .54;
  static ({Offset shift, double scale}) buttonReturn({
    required Offset travel,
    required double diameter,
    required double seconds,
    double start = 1,
    double distanceFactor = 1,
  }) {
    if (seconds <= .10 || seconds >= returnDuration || start <= 0) {
      return (shift: Offset.zero, scale: seconds <= .10 ? 0.0 : 1.0);
    }
    final t = math.max(0.0, seconds - .158);
    final enter = ((seconds - .10) / .058).clamp(0.0, 1.0);
    final exit = ((returnDuration - seconds) / .08).clamp(0.0, 1.0);
    final amplitude = diameter * distanceFactor * start.clamp(0.0, 1.0) * enter * exit;
    final x = math.exp(-10.5 * t) *
        (.173 * math.cos(7.28 * t) - .067 * math.sin(7.28 * t));
    final y = math.exp(-10.23 * t) *
        (.113 * math.cos(7.95 * t) + .464 * math.sin(7.95 * t));
    final growth = math.max(0.0, seconds - .128);
    return (
      shift: Offset(travel.dx.sign * x, -travel.dy.sign * y) * amplitude,
      scale: 1 - math.exp(-29 * growth) * exit,
    );
  }

  static const _returnOmega = 12.85;

  static SpringDescription spring(bool closing, double speed) {
    final omega = (closing ? _returnOmega : 18.1) * speed;
    return SpringDescription.withDampingRatio(
      mass: 1,
      stiffness: omega * omega,
      ratio: closing ? .80 : .75,
    );
  }

  final _y = GlassSpring(response: 2 * math.pi / 18, dampingRatio: .60);
  double _elapsed = 0;
  bool? _closing;
  bool _returnFromRest = false;

  void start({
    required Rect source,
    required Rect menu,
    required bool closing,
    required bool reversing,
  }) {
    final continuing = reversing && _closing != null;
    _closing = closing;
    _returnFromRest = closing && !continuing;
    _elapsed = 0;
    final direction = (menu.center.dy - source.center.dy).sign;
    final gain = menu.height - source.height / 2;
    if (closing) {
      if (!continuing) _y.snap(menu.center.dy);
      _y.configure(2 * math.pi / 16.3, .82);

    } else {
      _y.configure(2 * math.pi / 18, .60);
      if (!continuing) {
        _y.snap(source.center.dy);
        _y.velocity = direction * 10 * gain;
      }
    }
  }

  ({Rect rect, double radius}) frame({
    required Rect source,
    required Rect menu,
    required double corner,
    required double progress,
    required double seconds,
    required bool reduced,
  }) {
    final p = math.max(0.0, progress);
    final shown = p.clamp(0.0, 1.0);
    final width = math.max(1.0, lerpDouble(source.width, menu.width, p)!);
    // Preserve Liquidum's stretch on tall menus without making a wide
    // trigger's width determine its starting height.
    final height = menu.height > menu.width && source.height < menu.width
        ? lerpDouble(menu.width, menu.height, p)! *
            lerpDouble(source.height / menu.width, 1, p)!
        : math.max(1.0, lerpDouble(source.height, menu.height, p)!);
    final center = Offset.lerp(source.center, menu.center, p)!;
    if (reduced || _closing == null) {
      _y.snap(center.dy);
    } else if (_returnFromRest) {
      // Bind the vertical return to the bounds so skipped frames land on
      // the same point as the horizontal spring.
      final excursion = (menu.center.dy - source.center.dy).clamp(-48.0, 48.0) / 16;
      final phase = seconds / .018;
      _y.snap(center.dy + excursion * phase * math.exp(1 - phase) * shown);
    } else {
      _y.target = _closing! ? source.center.dy : menu.center.dy;
      if (seconds > _elapsed) {
        _y.step(seconds - _elapsed);
        _elapsed = seconds;
      }
    }
    if (p == 0) return (rect: source, radius: source.shortestSide / 2);
    return (
      rect: Rect.fromCenter(
        center: Offset(center.dx, _y.value),
        width: width,
        height: height,
      ),
      radius: math.min(
        math.min(width, height) / 2,
        menu.width > menu.height
            ? lerpDouble(source.shortestSide / 2, corner, shown)!
            : width * lerpDouble(.5, corner / menu.width, shown * shown)!,
      ),
    );
  }

  static double contentBlur(double shown, bool closing) {
    final collapse = 1 - shown.clamp(0.0, 1.0);
    return closing ? 12 * collapse * collapse : 8 * collapse;
  }
}
