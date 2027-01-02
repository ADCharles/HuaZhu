import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/web/browser_chrome.dart';
import 'package:huazhu/features/web/detached_browser_chrome.dart';

void main() {
  const channel = MethodChannel('ecjtu/browser_chrome');

  testWidgets(
    'the native page stays visible while the extension backdrop is pending',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final capture = Completer<Object?>();
      final regions = <Object?>[];
      var opening = false;
      var reads = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'ready') {
          return {
            'active': 1,
            'directViewport': true,
            'supportsExtensions': true,
            'tabs': [
              {'id': 1, 'title': 'Tab', 'url': 'about:blank'},
            ],
          };
        }
        if (opening && call.method == 'popupBackdrop') {
          reads++;
          return capture.future;
        }
        if (call.method == 'popup') regions.add(call.arguments);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        const DetachedBrowserChrome(composited: true, standalone: true),
      );
      await tester.pumpAndSettle();
      opening = true;
      await tester.tap(find.byTooltip('扩展程序'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      await tester.pump();
      expect(reads, 1);
      expect(regions.whereType<Map>(), isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      capture.complete(null);
      await tester.pumpAndSettle();
      expect(regions.whereType<Map>(), isEmpty);
      expect(find.text('管理扩展程序'), findsNothing);
    },
  );

  testWidgets('solid flyout fades the surface and controls together', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Center(
            child: BrowserToolbarFlyout(
              icon: Icons.extension_outlined,
              tooltip: '扩展程序',
              color: Colors.black,
              width: 240,
              builder: (_) => const Text('管理扩展程序'),
              onBounds: (_) {},
              onOpen: () {},
              liveMenuBackdrop: () => false,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('扩展程序'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final label = find.text('管理扩展程序');
    final surface = find
        .ancestor(of: label, matching: find.byType(Material))
        .first;
    final transition = find
        .ancestor(of: surface, matching: find.byType(FadeTransition))
        .first;
    expect(
      tester.widget<FadeTransition>(transition).opacity.value,
      inExclusiveRange(0, 1),
    );
    expect(
      find.descendant(of: surface, matching: find.byType(FadeTransition)),
      findsNothing,
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 30));
    await tester.pumpAndSettle();
    expect(label, findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'toolbar glass follows the whole flyout across the page edge dark=$dark',
      (tester) async {
        final key = GlobalKey();
        const trigger = '扩展程序';
        final toolbar = dark ? const Color(0xFF152333) : Colors.white;
        final page = dark ? Colors.white : const Color(0xFF152333);
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              theme: dark ? ThemeData.dark() : ThemeData.light(),
              home: Material(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: page),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 75,
                      child: ColoredBox(color: toolbar),
                    ),
                    Positioned(
                      top: 34,
                      right: 80,
                      child: BrowserToolbarFlyout(
                        icon: Icons.extension_outlined,
                        tooltip: trigger,
                        color: page,
                        width: 260,
                        builder: (_) =>
                            const SizedBox(height: 120, child: Text('菜单')),
                        onBounds: (_) {},
                        onOpen: () {},
                        liveMenuBackdrop: () => true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        Future<List<int>> sample() async {
          return (await tester.runAsync(() async {
            final image = await boundary.toImage();
            final bytes = (await image.toByteData())!;
            final red = [
              for (final y in [72, 76, 134])
                bytes.getUint8((y * image.width + 620) * 4),
            ];
            image.dispose();
            return red;
          }))!;
        }

        final original = await sample();
        await tester.tap(find.byTooltip(trigger));
        await tester.pump();
        await tester.pump();
        final label = find.text('菜单');
        final scale = find
            .ancestor(of: label, matching: find.byType(ScaleTransition))
            .first;
        final fade = find
            .ancestor(of: label, matching: find.byType(FadeTransition))
            .first;
        final behind = find
            .ancestor(
              of: find.byType(BackdropFilter),
              matching: find.byType(ScaleTransition),
            )
            .first;
        final ink = tester.widget<ScaleTransition>(scale);
        final glass = tester.widget<ScaleTransition>(behind);
        expect(ink.filterQuality, isNotNull);
        expect(glass.filterQuality, isNull);
        expect(ink.scale, same(glass.scale));
        expect(ink.alignment, glass.alignment);
        final frames = <(double, List<int>)>[];
        Future<void> frame(int ms) async {
          await tester.pump(Duration(milliseconds: ms));
          final progress = tester.widget<FadeTransition>(fade).opacity.value;
          expect(
            tester.widget<ScaleTransition>(scale).scale.value,
            closeTo(.975 + .025 * progress, .0001),
          );
          frames.add((progress, await sample()));
        }

        await frame(17);
        await frame(48);
        await frame(74);
        await tester.pumpAndSettle();
        final settled = await sample();
        expect((settled[0] - original[0]).abs(), greaterThan(10));
        await tester.tapAt(const Offset(30, 300));
        await tester.pump();
        await frame(8);
        await frame(57);
        await tester.pumpAndSettle();
        expect(await sample(), original);
        for (final (progress, pixels) in frames) {
          for (final (i, value) in pixels.indexed) {
            final target = ui.lerpDouble(original[i], settled[i], progress)!;
            expect(
              value,
              closeTo(target, 5),
              reason: 'progress=$progress, sample=$i',
            );
          }
        }
      },
    );
  }
}
