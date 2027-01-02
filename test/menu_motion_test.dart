import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/src/liquidum/menu_morph.dart';
import 'package:liquid_glass_widgets/utils/glass_morph_controller.dart';

void main() {
  test('translated circular triggers keep a shrinking round tip on short menus', () {
    const travel = Offset(-88, 87);
    double previous = double.infinity;
    for (var ms = 184; ms <= 260; ++ms) {
      final seconds = ms / 1000;
      final shift = LiquidumMenuMorph.buttonReturn(
        travel: travel, source: const Size.square(35), seconds: seconds,
      ).shift;
      final body = Rect.fromCenter(
        center: const Offset(340, 75),
        width: 43 - (ms - 184) * .25,
        height: 22 - (ms - 184) * .125,
      );
      final tip = LiquidumMenuMorph.closingContour(
        body: body,
        lens: const Rect.fromLTWH(339, 35, 35, 35).shift(shift),
        travel: travel,
        seconds: seconds,
        start: 1,
      );
      expect(tip.height, closeTo(tip.width, 1e-6), reason: '$ms ms');
      expect(tip.height, lessThan(previous));
      previous = tip.height;
    }
  });

  test('the emerging lens starts inside the corner even with a broad blend', () {
    final joint = LiquidumMenuMorph.connectedLens(
      body: const Rect.fromLTWH(0, 0, 100, 56),
      corner: 24,
      center: const Offset(95, -40),
      radius: .1,
      diameter: 35,
      blend: 22,
    );
    expect((joint.center - const Offset(76, 24)).distance + .1, closeTo(24, .01));
  });

  test('the lens stays attached while its center clears a rounded corner', () {
    for (final sign in [-1.0, 1.0]) {
      final joint = LiquidumMenuMorph.connectedLens(
        body: const Rect.fromLTWH(0, 0, 100, 140),
        corner: 42,
        center: Offset(96, 70 + sign * 105),
        radius: 10,
        diameter: 52,
        blend: 22,
      );
      final corner = Offset(58, 70 + sign * 28);
      final gap = (joint.center - corner).distance - 42 - 10;
      expect(gap, lessThan(joint.blend / 2));
      expect((joint.center.dy - 70).sign, sign);
    }
  });

  test('the closing lobe trails the icon until their outlines merge', () {
    for (final (ms, dx) in [(208, -28), (225, -20), (250, -10)]) {
      for (final sign in [-1.0, 1.0]) {
        final contour = LiquidumMenuMorph.closingContour(
          body: Rect.fromCircle(center: Offset(0, 25 * sign), radius: 20),
          lens: Rect.fromCircle(center: Offset.zero, radius: 26),
          travel: Offset(-99, 140 * sign),
          seconds: ms / 1000,
          start: 1,
        );
        expect(contour.center.dx * 3, closeTo(dx.toDouble(), 2));
        expect(contour.center.dy.sign, sign);
      }
    }
  });

  test('return samples follow the moving source on both axes', () {
    // Time from release in ms, diameter and measured center offset in points.
    for (final (ms, diameter, dx, dy) in const [
      (158, 44.0, -7.5, -5.33),
      (200, 44.0, -4.17, -7.5),
      (242, 44.0, -1.83, -7.17),
      (300, 44.0, -.33, -5.0),
      (383, 44.0, .33, -1.83),
      (150, 52.0, -7.5, .17),
      (192, 52.0, -4.17, 3.83),
      (233, 52.0, -2.0, 4.67),
      (317, 52.0, -.17, 3.0),
      (400, 52.0, .33, 1.17),
    ]) {
      final offset = LiquidumMenuMorph.buttonReturn(
        travel: Offset(-90, diameter == 44 ? 146 : -141),
        source: Size.square(diameter),
        seconds: ms / 1000,
      ).shift;
      expect((offset - Offset(dx, dy)).distance, lessThan(.85),
          reason: '$diameter pt at $ms ms');
    }
  });

  test('button return mirrors with the anchor and scales only the travel', () {
    for (final ms in [0, 132, 158, 208, 283, 419, 518, 540]) {
      final normal = LiquidumMenuMorph.buttonReturn(
        travel: const Offset(-84, 76),
        source: const Size.square(44),
        seconds: ms / 1000,
      );
      final mirrored = LiquidumMenuMorph.buttonReturn(
        travel: const Offset(-84, -76),
        source: const Size.square(44),
        seconds: ms / 1000,
        distanceFactor: .5,
      );
      expect(mirrored.shift.dx, closeTo(normal.shift.dx * .5, 1e-6));
      expect(mirrored.shift.dy, closeTo(-normal.shift.dy * .5, 1e-6));
      expect(mirrored.scale, normal.scale);
    }
  });

  test('source motion uses both measured axes and respects near alignment', () {
    const travel = Offset(150, -200);
    Offset shift(Size size) => LiquidumMenuMorph.buttonReturn(
      travel: travel,
      source: size,
      hasBackground: false,
      seconds: .16,
    ).shift;
    final icon = shift(const Size.square(32));
    final label = shift(const Size(112, 32));
    final wide = shift(const Size(280, 32));
    expect(label.dx, greaterThan(icon.dx));
    expect(wide.dx, inExclusiveRange(label.dx, icon.dx * 2));
    expect(wide.dy, icon.dy);
    final scaled = shift(const Size(196, 56));
    expect(scaled.dx, closeTo(label.dx * 1.75, 1e-6));
    expect(scaled.dy, closeTo(label.dy * 1.75, 1e-6));
    expect(
      LiquidumMenuMorph.buttonTravel(const Offset(-2, 0), const Size(200, 34)),
      const Offset(-2, 0),
    );
  });

  test('wide popovers contract in both axes, including a one-action menu', () {
    for (final size in [
      const Size(212, 60),
      const Size(212, 108),
      const Size(284, 160),
      const Size(280, 152),
    ]) {
      const trigger = Rect.fromLTWH(320, 45, 44, 44);
      final bounds = Offset(364 - size.width, 97) & size;
      final morph = LiquidumMenuMorph();
      Rect? previous;
      for (var i = 100; i >= 0; i--) {
        final frame = morph.frame(
          source: trigger,
          menu: bounds,
          corner: 24,
          progress: i / 100,
          seconds: (100 - i) * .004,
          reduced: false,
        );
        final rect = frame.rect;
        if (previous != null) {
          expect(rect.width, lessThan(previous.width));
          expect(rect.height, lessThan(previous.height));
        } else {
          expect(rect, bounds);
        }
        expect(frame.radius, lessThanOrEqualTo(rect.shortestSide / 2 + .001));
        previous = rect;
      }
      expect(previous, trigger);
    }
  });

  testWidgets('Liquidum settles and can reverse at an intermediate frame', (
    tester,
  ) async {
    final controller = GlassMorphController(vsync: tester)..anchoredMenu = true;
    addTearDown(controller.dispose);
    controller.open();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final partial = controller.value;
    expect(partial, inExclusiveRange(0, 1));
    controller.close();
    expect(controller.value, closeTo(partial, 1e-6));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    final reversed = controller.value;
    controller.open();
    expect(controller.value, closeTo(reversed, 1e-6));
    await tester.pumpAndSettle();
    expect(controller.value, 1);
    controller.close();
    await tester.pumpAndSettle();
    expect(controller.isShowing, isFalse);
  });

  testWidgets('Liquidum opening and closing follow their measured springs', (
    tester,
  ) async {
    final controller = GlassMorphController(vsync: tester)..anchoredMenu = true;
    addTearDown(controller.dispose);
    for (final closing in [false, true]) {
      closing ? controller.close() : controller.open();
      await tester.pump();
      final omega = closing ? 12.85 : 18.1;
      final zeta = closing ? .8 : .75;
      final frequency = omega * math.sqrt(1 - zeta * zeta);
      for (var i = 1; i <= (closing ? 6 : 18); ++i) {
        await tester.pump(const Duration(milliseconds: 16));
        final t = i * .016;
        final residual =
            math.exp(-zeta * omega * t) *
            (math.cos(frequency * t) +
                zeta * omega / frequency * math.sin(frequency * t));
        expect(
          controller.value,
          closeTo(closing ? residual : 1 - residual, 1e-5),
        );
      }
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the whole trigger returns along the contracting menu path', (
    tester,
  ) async {
    for (final size in const [Size(150, 36), Size(220, 44), Size.square(36)]) {
      for (final up in [false, true]) {
        final source = const Offset(110, 360) & size;
        final menu = up
            ? Rect.fromLTWH(source.right - 212, source.top - 117, 212, 108)
            : Rect.fromLTWH(source.left, source.bottom + 9, 264, 302);
        final direction = up ? -1 : 1;
        final controller = GlassMorphController(vsync: tester)
          ..anchoredMenu = true;
        addTearDown(controller.dispose);
        final morph = LiquidumMenuMorph();
        void start(bool closing) {
          morph.start(
            source: source,
            menu: menu,
            closing: closing,
            reversing: false,
          );
          closing ? controller.close() : controller.open();
        }

        ({Rect rect, double radius}) frame() => morph.frame(
          source: source,
          menu: menu,
          corner: 24,
          progress: controller.value,
          seconds: controller.phaseElapsedSeconds,
          reduced: false,
        );

        start(false);
        await tester.pump();
        expect(frame(), (rect: source, radius: size.shortestSide / 2));
        await tester.pump(const Duration(milliseconds: 160));
        expect(
          (frame().rect.center.dy - menu.center.dy) * direction,
          greaterThan(0),
        );
        await tester.pumpAndSettle();
        expect(frame(), (rect: menu, radius: 24.0));

        start(true);
        await tester.pump();
        expect(frame(), (rect: menu, radius: 24.0));
        var previousDistance = double.infinity;
        for (var ms = 4; ms <= 328; ms += 4) {
          await tester.pump(const Duration(milliseconds: 4));
          final p = controller.value;
          final current = frame();
          final rect = current.rect;
          expect(
            current.radius,
            lessThanOrEqualTo(rect.shortestSide / 2 + .001),
          );
          expect(
            rect.left,
            closeTo(lerpDouble(source.left, menu.left, p)!, .001),
          );
          expect(
            rect.right,
            closeTo(lerpDouble(source.right, menu.right, p)!, .001),
          );
          final distance = (rect.center.dy - source.center.dy) * direction;
          final travel = (menu.center.dy - source.center.dy) * direction;
          if (ms == 4) expect(distance, greaterThan(travel));
          expect(distance, lessThanOrEqualTo(travel + 4));
          if (ms >= 16) expect(distance, lessThan(previousDistance));
          expect(distance, closeTo(travel * p, .09 * travel * p + .001));
          previousDistance = distance;
          if (ms < 328) {
            expect(controller.isShowing, isTrue);
            expect(controller.hasHandedOff, isFalse);
            expect(p, greaterThan(0));
          } else {
            expect(current, (rect: source, radius: size.shortestSide / 2));
            expect(controller.hasHandedOff, isTrue);
            expect(controller.isShowing, isFalse);
            expect(controller.animation.isAnimating, isFalse);
          }
        }
      }
    }
  });

  testWidgets('repeated interruptions keep all four edges and the radius', (
    tester,
  ) async {
    const source = Rect.fromLTWH(120, 48, 150, 36);
    const menu = Rect.fromLTWH(16, 93, 254, 290);
    final controller = GlassMorphController(vsync: tester)..anchoredMenu = true;
    addTearDown(controller.dispose);
    final morph = LiquidumMenuMorph();
    ({Rect rect, double radius}) frame() => morph.frame(
      source: source,
      menu: menu,
      corner: 24,
      progress: controller.value,
      seconds: controller.phaseElapsedSeconds,
      reduced: false,
    );

    Future<void> reverse(bool closing) async {
      final before = frame();
      morph.start(
        source: source,
        menu: menu,
        closing: closing,
        reversing: controller.animation.isAnimating,
      );
      closing ? controller.close() : controller.open();
      await tester.pump();
      final after = frame();
      expect(
        (after.rect.topLeft - before.rect.topLeft).distance,
        lessThan(.001),
      );
      expect(
        (after.rect.bottomRight - before.rect.bottomRight).distance,
        lessThan(.001),
      );
      expect(after.radius, closeTo(before.radius, .001));
    }

    await reverse(false);
    for (final (delay, returning) in [
      (32, 40),
      (80, 72),
      (160, 16),
      (260, 32),
    ]) {
      await tester.pump(Duration(milliseconds: delay));
      await reverse(true);
      await tester.pump(Duration(milliseconds: returning));
      final interrupted = controller.value;
      await reverse(false);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 8));
        expect(controller.value, greaterThan(interrupted - .02));
        expect(frame().rect.center.dy, greaterThan(source.center.dy));
      }
    }
    await reverse(true);
    await tester.pump(const Duration(milliseconds: 440));
    expect(frame().rect, source);
    expect(controller.isShowing, isFalse);
  });

  testWidgets('return timing scales with speed and skips no handoff', (
    tester,
  ) async {
    for (final speed in MorphSpeed.values) {
      final controller = GlassMorphController(vsync: tester, speed: speed)
        ..anchoredMenu = true;
      addTearDown(controller.dispose);
      controller.open();
      await tester.pumpAndSettle();
      controller.close();
      await tester.pump();
      await tester.pump(
        Duration(microseconds: (32000 / controller.speedMultiplier).round()),
      );
      expect(controller.value, closeTo(.93223, .001));
      await tester.pump(
        Duration(microseconds: (296000 / controller.speedMultiplier).round()),
      );
      expect(controller.value, 0);
      expect(controller.hasHandedOff, isTrue);

      controller.open();
      await tester.pumpAndSettle();
      controller.close();
      await tester.pump();
      await tester.pump(
        Duration(microseconds: (420000 / controller.speedMultiplier).round()),
      );
      expect(controller.value, 0);
      expect(controller.isShowing, isFalse);
    }
  });

  test('return defocus builds with contraction and keeps its full range', () {
    expect(LiquidumMenuMorph.contentBlur(1, true), 0);
    expect(LiquidumMenuMorph.contentBlur(.9, true), lessThan(.5));
    expect(LiquidumMenuMorph.contentBlur(.5, true), inExclusiveRange(1, 5));
    expect(LiquidumMenuMorph.contentBlur(0, true), 12);
    expect(LiquidumMenuMorph.contentBlur(.5, false), 4);
  });
}
