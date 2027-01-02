// Adapted from Liquidum 1.1.0, lib/src/glass_menu.dart (MIT).
// See assets/licenses/liquidum-MIT.txt.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/physics.dart';

import '../../utils/liquidum_spring.dart';

/// Liquidum's vertical launch spring opens the menu. On return the center
/// follows the contracting bounds all the way to the trigger.
class LiquidumMenuMorph {
  // The sheet accelerates away from its anchor before its corners relax.
  // Keep this impulse bounded by travel so a short menu doesn't overshoot by
  // the same number of pixels as a full-height menu.
  static double openingLead(double seconds, double travel) {
    final t = seconds / .06;
    if (t <= 0 || t >= 6) return 0;
    final pulse = t * math.exp(1 - t);
    return travel * .17 * pulse * pulse * pulse * pulse;
  }

  // The control continues recoiling after the overlay hands it back.
  static const returnDuration = .54;

  // The shader joins two rounded rectangles with a smooth minimum. At
  // distance k/2 the bridge closes completely. Constrain the emerging lens
  // to its nearest corner until the free trajectory is inside that range.
  static ({Offset center, double blend}) connectedLens({
    required Rect body,
    required double corner,
    required Offset center,
    required double radius,
    required double diameter,
    required double blend,
  }) {
    if (radius <= 0 || diameter <= 0) return (center: center, blend: blend);
    final r = math.min(body.shortestSide * .5, corner);
    final halfX = body.width * .5 - r;
    final halfY = body.height * .5 - r;
    final local = center - body.center;
    final nearest = body.center + Offset(
      local.dx.clamp(-halfX, halfX),
      local.dy.clamp(-halfY, halfY),
    );
    final delta = center - nearest;
    final distance = delta.distance;
    if (distance <= r) return (center: center, blend: blend);
    final growth = (radius / (diameter * .08)).clamp(0.0, 1.0);
    final separation = ((distance - r) / (2 * radius)).clamp(0.0, 1.0);
    final k = math.max(blend, diameter * growth * separation);
    final reveal = ((2 * radius / diameter - .46) / .19).clamp(0.0, 1.0);
    // Start inside the platter. A finite bridge on a zero-radius lens
    // otherwise leaves a cusp before the lens is large enough to round it.
    final u = (2 * radius / (diameter * .46)).clamp(0.0, 1.0);
    final reach = lerpDouble(
      math.max(0.0, r - radius),
      r + radius + k * (.11 + .225 * reveal),
      u * u * (3 - 2 * u),
    )!;
    return (
      center: distance > reach ? nearest + delta * (reach / distance) : center,
      blend: k,
    );
  }

  // A long label should not travel a quarter of the whole row. The harmonic
  // mean leaves a square unchanged and keeps either axis below two short sides.
  static Offset buttonTravel(Offset travel, Size source) {
    if (source.isEmpty) return Offset.zero;
    final span = 2 * source.width * source.height / (source.width + source.height);
    final dx = math.min(source.width, span);
    final dy = math.min(source.height, span);
    return Offset(travel.dx.clamp(-dx, dx), travel.dy.clamp(-dy, dy));
  }

  static ({Offset shift, double scale}) buttonReturn({
    required Offset travel,
    required Size source,
    required double seconds,
    bool hasBackground = true,
    double start = 1,
    double distanceFactor = 1,
  }) {
    const liftOff = .02;
    const release = .14;
    if (seconds <= liftOff || seconds >= returnDuration || start <= 0) {
      return (shift: Offset.zero, scale: seconds <= liftOff ? 0.0 : 1.0);
    }
    final t = seconds - release;
    final fade = ((returnDuration - seconds) / .08).clamp(0.0, 1.0);
    final exit = fade * fade * (3 - 2 * fade);
    final amplitude = buttonTravel(travel, source) *
        (distanceFactor * start.clamp(0.0, 1.0) * exit);
    // Match the velocity at separation. A linear ramp into a spring changes
    // direction abruptly just as the icon becomes legible.
    double axis(double a, double b, double omega, double damping) {
      if (t >= 0) {
        return math.exp(-damping * t) *
            (a * math.cos(omega * t) + b * math.sin(omega * t));
      }
      const duration = release - liftOff;
      final u = (seconds - liftOff) / duration;
      final velocity = b * omega - a * damping;
      return u * u * (a * (3 - 2 * u) + duration * velocity * (u - 1));
    }
    // The 44–52 pt calibration measures the damping of the toolbar lens.
    // Bare controls scale the same spring directly to their measured bounds.
    final size = hasBackground
        ? ((source.shortestSide - 44) / 8).clamp(0.0, 1.0)
        : 0.0;
    final x = axis(.214 - .052 * size, -.052 + .009 * size, 7.25, 10.3);
    final y = axis(.057 - .073 * size, .586 - .223 * size, 7.9, 10.3);
    final growth = math.max(0.0, seconds - .096);
    return (
      shift: amplitude.scale(x, -y),
      scale: 1 - math.exp(-17 * growth) * exit,
    );
  }

  // The retracting lobe and the returning control have distinct centers.
  // Keep the neck oblique until the smaller lobe is absorbed by the lens.
  static Rect closingContour({
    required Rect body,
    required Rect lens,
    required Offset travel,
    required double seconds,
    required double start,
  }) {
    final u = ((seconds - .118) / .065).clamp(0.0, 1.0);
    if (u == 0) return body;
    final mix = u * u * (3 - 2 * u) * start.clamp(0.0, 1.0);
    final remaining = math.max(0.0, .267 - seconds);
    final x = lens.center.dx + travel.dx * (remaining / .60);
    final size = ((lens.shortestSide - 44) / 8).clamp(0.0, 1.0);
    final lift = travel.dy.sign * (1 - size) * lens.shortestSide * .10;
    // Shorten the neck before handing off to the restored button. Changing
    // the whole bounds here would also pull the leading edge sideways.
    final v = ((seconds - .205) / .065).clamp(0.0, 1.0);
    final pull = v * v * (3 - 2 * v);
    final y = lerpDouble(body.center.dy + lift, lens.center.dy,
        pull * (.41 - size * .11))!;
    final phase = (seconds - .206) / .043;
    final rim = math.max(0.0, 1 - phase * phase);
    // Subtracting translated edges can leave a subpixel difference on one axis.
    final circular = (lens.width - lens.height).abs() < 1e-6;
    final width = body.width +
        (circular ? size * lens.width * .075 * rim * rim : 0);
    // A short, wide menu would retain a flat end even when it is smaller
    // than the button. Round its tip using the area of the shrinking lobe.
    final short = circular && body.height < body.width;
    final round = short
        ? (width + math.sqrt(width * body.height)) * .5
        : math.min(body.height, width);
    final tail = Rect.fromCenter(
      center: Offset(x, y),
      width: short ? round : width,
      height: round,
    );
    return Rect.lerp(body, tail, mix)!;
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
