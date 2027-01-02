import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/ai/composer_popover.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart'
    show BackdropLensSampler, NativeBackdrop;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

const _anchor = ValueKey('entry');
const _panel = ValueKey('anchored-menu');

void main() {
  testWidgets(
    'composer controls recoil without a lens while a glass button keeps its rim',
    (t) async {
      const channel = MethodChannel('huazhu/backdrop');
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => true);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        await NativeBackdrop.initialize((_) async => Uint8List(0));
      });
      await NativeBackdrop.initialize((_) async => Uint8List(0));
      await t.runAsync(NativeBackdrop.warmLens);
      final panel = find.byKey(_panel);
      final sampler = find.byType(BackdropLensSampler);
      Rect lens() => t.widget<BackdropLensSampler>(sampler).menu!.source;
      bool hidden(Finder target) => t
          .widgetList<Opacity>(
            find.ancestor(of: target, matching: find.byType(Opacity)),
          )
          .any((layer) => layer.opacity == 0);

      Future<Offset> measure(Size size, {bool glassButton = false}) async {
        final controller = glass.GlassPopoverController();
        final key = GlobalKey();
        final entry = find.byKey(key);
        Widget trigger(BuildContext context, VoidCallback tap) => GestureDetector(
          onTap: tap,
          child: SizedBox.fromSize(
            size: size,
            key: key,
            child: size.width == size.height
                ? const Icon(Icons.add)
                : const Center(child: Text('Model')),
          ),
        );
        Widget content(BuildContext context, VoidCallback close) =>
            const Center(child: Text('Option'));
        await t.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Center(
              child: ComposerScene(
                source: GlobalKey(),
                child: glassButton
                    ? glass.GlassPopover(
                        controller: controller,
                        showTriggerGhost: false,
                        sourceBoundsKey: key,
                        sourceForeground: const Icon(Icons.add),
                        popoverWidth: 280,
                        popoverHeight: 164,
                        inScene: true,
                        alignment: glass.GlassMenuAlignment.bottomLeft,
                        triggerBuilder: trigger,
                        contentBuilder: content,
                      )
                    : ComposerPopover(
                        controller: controller,
                        width: 280,
                        height: 164,
                        left: true,
                        trigger: trigger,
                        content: content,
                      ),
              ),
            ),
          ),
        ));
        final origin = t.getRect(entry);
        controller.open();
        await t.pump();
        await t.pump(const Duration(milliseconds: 24));
        expect(lens().isEmpty, !glassButton);
        expect(hidden(panel), !glassButton);
        await t.pumpAndSettle();
        expect(hidden(panel), isFalse);
        expect(hidden(entry), isTrue);
        controller.close();
        await t.pump();
        await t.pump(const Duration(milliseconds: 132));
        expect(lens().isEmpty, !glassButton);
        expect(hidden(panel), isFalse);
        await t.pump(const Duration(milliseconds: 76));
        expect(lens().isEmpty, !glassButton);
        expect(hidden(panel), !glassButton);
        if (!glassButton) expect(hidden(entry), isFalse);
        final delta = t.getCenter(entry) - origin.center;
        expect(delta.dx, greaterThan(0));
        expect(delta.dy, greaterThan(0));
        await t.pump(const Duration(milliseconds: 120));
        expect(panel, findsNothing);
        expect((t.getCenter(entry) - origin.center).dy, inExclusiveRange(0, delta.dy));
        await t.pumpAndSettle();
        expect(t.getRect(entry), origin);
        return delta;
      }

      final icon = await measure(const Size.square(34));
      final model = await measure(const Size(120, 34));
      expect(model.dx, greaterThan(icon.dx));
      expect(model.dy, closeTo(icon.dy, .01));
      await measure(const Size.square(44), glassButton: true);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final mirrored in [false, true]) {
    for (final up in [false, true]) {
      testWidgets(
        'anchored menu up=$up rtl=$mirrored keeps its origin on reversal',
        (t) async {
          t.view.physicalSize = const Size(360, 640);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final control = glass.GlassPopoverController();
          final entry = find.byKey(_anchor);
          final panel = find.byKey(_panel);
          final width = up ? 120.0 : 40.0;
          var closes = 0;
          await t.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Directionality(
                  textDirection: mirrored
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 32, 16, 40),
                    child: Align(
                      alignment: AlignmentDirectional(1, up ? 1 : -1),
                      child: glass.GlassPopover(
                        controller: control,
                        anchorGap: 9,
                        popoverHeight: 174,
                        popoverWidth: 278,
                        alignment: up
                            ? glass.GlassMenuAlignment.bottomCenter
                            : glass.GlassMenuAlignment.topCenter,
                        showTriggerGhost: false,
                        onClose: () => closes++,
                        enableInteractionGlow: false,
                        triggerBuilder: (_, tap) => GestureDetector(
                          onTap: tap,
                          behavior: HitTestBehavior.opaque,
                          child: SizedBox(
                            key: _anchor,
                            width: width,
                            height: 40,
                          ),
                        ),
                        contentBuilder: (_, close) => Center(
                          child: TextButton(
                            onPressed: close,
                            child: const Text('A'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          final start = t.getRect(entry);
          final toward = up ? -1 : 1;
          await t.tapAt(start.center);
          await t.pump();
          final initial = t.getRect(panel);
          expect(initial.center, start.center);
          expect(initial.size, start.size);
          await t.pump(const Duration(milliseconds: 70));
          final expanding = t.getRect(panel);
          expect(
            (expanding.center.dy - start.center.dy) * toward,
            greaterThan(0),
          );
          expect(expanding.width, inExclusiveRange(initial.width, 278));
          control.close();
          await t.pump();
          expect(
            (t.getRect(panel).center - expanding.center).distance,
            lessThan(.1),
          );
          await t.pump(const Duration(milliseconds: 32));
          final interrupted = t.getRect(panel);
          control.open();
          await t.pump();
          expect(
            (t.getRect(panel).center - interrupted.center).distance,
            lessThan(.1),
          );
          expect(t.getRect(panel).width, closeTo(interrupted.width, .1));
          await t.pumpAndSettle();
          final resting = t.getRect(panel);
          expect(resting.size, const Size(278, 174));
          expect(
            up ? start.top - resting.bottom : resting.top - start.bottom,
            closeTo(9, .1),
          );
          expect(resting.left, greaterThanOrEqualTo(12));
          expect(resting.right, lessThanOrEqualTo(348));
          await t.tap(find.text('A'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 48));
          final shrinking = t.getRect(panel);
          expect(shrinking.width, inExclusiveRange(start.width, resting.width));
          expect(shrinking.height, inExclusiveRange(start.height, resting.height));
          expect(t.widget(panel), isNot(isA<Opacity>()));
          expect(
            t
                .widgetList<Opacity>(
                  find.ancestor(of: panel, matching: find.byType(Opacity)),
                )
                .every((opacity) => opacity.opacity == 1),
            isTrue,
          );
          await t.pump(const Duration(milliseconds: 38));
          expect(
            (t.getCenter(panel) - start.center).distance,
            lessThan((shrinking.center - start.center).distance),
          );
          await t.pumpAndSettle();
          expect(panel, findsNothing);
          expect(t.getRect(entry), start);
          expect(closes, 2);
          expect(control.isOpen, isFalse);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
