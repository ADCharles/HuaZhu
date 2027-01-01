import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/settings/settings_rows.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_switch.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart';

const _capture = ValueKey('switch-capture');

Future<Uint8List> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_capture),
  );
  expect(boundary.size, const Size(87, 52));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  }))!;
}

void main() {
  testWidgets(
    'an enlarged toggle refracts the end of the track and the surrounding surface',
    (tester) async {
      const channel = MethodChannel('huazhu/backdrop');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => true);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, (_) async => false);
        await NativeBackdrop.initialize((_) async => Uint8List(0));
        messenger.setMockMethodCallHandler(channel, null);
      });
      await NativeBackdrop.initialize((_) async => Uint8List(0));
      await tester.runAsync(NativeBackdrop.prepareControls);

      for (final dark in [false, true]) {
        for (final rtl in [false, true]) {
          final changes = <bool>[];
          await tester.pumpWidget(
            MaterialApp(
              theme: dark ? EcjtuTheme.dark : EcjtuTheme.light,
              home: Center(
                child: Directionality(
                  textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                  child: RepaintBoundary(
                    key: _capture,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: EcjtuSwitch(value: true, onChanged: changes.add),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final control = find.byType(EcjtuSwitch);
          final idle = await _pixels(tester);
          final surface = EcjtuColors.surfaceFor(
            tester.element(control),
          ).toARGB32();
          final finger = await tester.startGesture(tester.getCenter(control));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          final down = await _pixels(tester);

          int index(int x, int y) => 4 * (87 * y + (rtl ? 86 - x : x));
          // The lens spans both the track and the row. Sample away from its rim.
          for (final (x, y) in [(75, 26), (54, 13), (54, 39)]) {
            final i = index(x, y);
            expect(down[i + 3], 255);
            for (var c = 0; c < 3; c++) {
              final channel = (surface >> (16 - c * 8)) & 255;
              expect(
                down[i + c],
                closeTo(channel, 35),
                reason: 'surface ($x,$y)',
              );
            }
          }
          for (var c = 0; c < 3; c++) {
            expect(
              down[index(54, 26) + c],
              closeTo(idle[index(20, 26) + c], 3),
            );
          }
          await tester.pump(const Duration(seconds: 4));
          await finger.up();
          await tester.pumpAndSettle();
          expect(changes, [false]);
        }
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'preference latency does not skip the middle of the toggle movement',
    (tester) async {
      const channel = MethodChannel('huazhu/backdrop');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => true);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, (_) async => false);
        await NativeBackdrop.initialize((_) async => Uint8List(0));
        messenger.setMockMethodCallHandler(channel, null);
      });
      await NativeBackdrop.initialize((_) async => Uint8List(0));
      await tester.runAsync(NativeBackdrop.prepareControls);
      final frames = <Uint8List>[];
      for (final delayed in [false, true]) {
        final value = ValueNotifier(false);
        final writes = <Completer<void>>[];
        Future<void> save(bool next) async {
          final write = Completer<void>();
          writes.add(write);
          await write.future;
          value.value = next;
        }

        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: EcjtuTheme.dark,
            home: Center(
              child: RepaintBoundary(
                key: _capture,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: ValueListenableBuilder<bool>(
                    valueListenable: value,
                    builder: (_, current, child) => SettingsSwitch(
                      value: current,
                      onChanged: delayed
                          ? (v) => save(v)
                          : (v) => value.value = v,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final control = find.byType(KyantControl);
        final finger = await tester.startGesture(tester.getCenter(control));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 64));
        await finger.up();
        await tester.pump();
        for (var i = 0; i < 16; i++) {
          if (delayed && i == 2) writes.single.complete();
          await tester.pump(const Duration(milliseconds: 16));
          final pixels = await _pixels(tester);
          if (delayed) {
            expect(pixels, orderedEquals(frames[i]), reason: 'frame $i');
          } else {
            frames.add(pixels);
          }
        }
        await tester.pumpAndSettle();
        expect(value.value, isTrue);
        if (delayed) {
          await tester.tap(control);
          await tester.pump();
          await tester.tap(control);
          await tester.pump();
          expect(writes, hasLength(3));
          writes[1].complete();
          await tester.pump();
          expect(tester.widget<KyantControl>(control).value, 1);
          writes[2].complete();
          await tester.pumpAndSettle();
          expect(value.value, isTrue);
        }
        value.dispose();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
