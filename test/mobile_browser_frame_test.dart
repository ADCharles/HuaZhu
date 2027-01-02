import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show NativeBackdrop;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassContentAwareScopeState, GlassPopover;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/web/mobile_browser_frame.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';

void main() {
  testWidgets('web menu returns to its unpressed glass bounds', (t) async {
    const channel = MethodChannel('huazhu/backdrop');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => true);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await NativeBackdrop.initialize((_) async => Uint8List(0));
    });
    t.view.devicePixelRatio = 2.75;
    t.view.physicalSize = const Size(1080, 2440);
    t.view.padding = const FakeViewPadding(top: 66);
    addTearDown(t.view.reset);
    await NativeBackdrop.initialize((_) async => Uint8List(0));
    await t.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.dark,
        home: MobileBrowserFrame(
          title: 'Example',
          address: 'https://example.org/',
          webFrame: const AlwaysStoppedAnimation<ui.Image?>(null),
          onClose: () {},
          onPrevious: null,
          onNext: null,
          onChat: null,
          onCopy: () {},
          onExternal: () {},
          onStop: null,
          onReload: () {},
          child: const ColoredBox(color: Colors.white),
        ),
      ),
    );
    await t.pumpAndSettle();
    final button = find.byTooltip('网页操作');
    final popover = t.widget<GlassPopover>(find.byType(GlassPopover));
    final aperture = find.byKey(popover.sourceBoundsKey!);
    final resting = t.getRect(aperture);
    final glyph = find.byWidget(popover.sourceForeground!);
    final panel = find.byKey(const ValueKey('anchored-menu'));
    final viewport = find.byKey(const ValueKey('browser-viewport'));
    Future<void> checkToolbarSample() async {
      final layer = t.element(find.byKey(const ValueKey('browser-backdrop')))
          .findAncestorRenderObjectOfType<RenderRepaintBoundary>()!;
      final edge = t.getRect(viewport).top.floor();
      final alpha = await t.runAsync(() async {
        final image = await layer.toImage();
        try {
          final bytes = (await image.toByteData())!;
          int opacity(int y) => bytes.getUint8((y * image.width + image.width ~/ 2) * 4 + 3);
          return (opacity(edge - 2), opacity(edge + 2));
        } finally {
          image.dispose();
        }
      });
      // With no page frame yet only the toolbar should be opaque.
      expect(alpha, (255, 0));
    }
    await checkToolbarSample();
    final buttonFade = find.ancestor(
      of: button,
      matching: find.byType(Opacity),
    ).first;
    final held = await t.startGesture(t.getCenter(button));
    await t.pump(const Duration(milliseconds: 160));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await held.up();
    await t.pumpAndSettle();
    expect(panel, findsNothing);
    expect(t.getRect(aperture), resting);
    for (final hold in [135, 32, 0]) {
      final touch = await t.startGesture(t.getCenter(button));
      await t.pump();
      await t.pump(Duration(milliseconds: hold));
      await touch.up();
      await t.pump();
      if (hold == 0) {
        await t.pump(const Duration(milliseconds: 98));
      } else {
        await t.pumpAndSettle();
      }
      expect(panel, findsOneWidget);
      if (hold != 0) {
        expect(t.getRect(panel).top, greaterThanOrEqualTo(t.getRect(viewport).top));
      }
      await t.tapAt(const Offset(45, 520));
      await t.pump();
      var mixFrames = 0;
      var landed = false;
      var peak = 0.0;
      final positions = <Offset>[];
      for (var i = 0; i < 45; i++) {
        await t.pump(const Duration(milliseconds: 8));
        final center = t.getCenter(aperture);
        positions.add(center - resting.center);
        if (panel.evaluate().isEmpty) continue;
        expect((t.getCenter(glyph) - center).distance, lessThan(.01));
        if (center.dy < resting.center.dy) peak = resting.center.dy - center.dy > peak
            ? resting.center.dy - center.dy : peak;
        final opacity = t.widget<Opacity>(buttonFade).opacity;
        if (opacity > 0 && opacity < 1) mixFrames++;
        if (opacity == 1) {
          final bounds = t.getRect(panel);
          expect((bounds.topLeft - t.getRect(aperture).topLeft).distance, lessThan(.01));
          expect(
            (bounds.bottomRight - t.getRect(aperture).bottomRight).distance,
            lessThan(.01),
          );
          landed = true;
        }
      }
      expect(mixFrames, greaterThan(2));
      expect(landed, isTrue);
      if (hold != 0) {
        expect(positions[19].dx, closeTo(-.17 * resting.width, .5));
        expect(positions[25].dx, greaterThan(positions[19].dx));
        expect(positions[25].dy, lessThan(positions[19].dy));
        expect(peak, closeTo(.17 * resting.height, .5));
        expect(positions[36].dy, lessThan(-1.0));
        expect(positions.last.dy, greaterThan(positions[36].dy));
      }
      for (var i = 1; i < positions.length; i++) {
        expect((positions[i]-positions[i-1]).distance, lessThan(1.6));
      }
      await t.pumpAndSettle();
      expect(t.getRect(aperture), resting);
      expect(button.hitTestable(), findsOneWidget);
    }
    await t.tap(button);
    await t.pumpAndSettle();
    await t.tapAt(const Offset(45, 520));
    await t.pump();
    await t.pump(const Duration(milliseconds: 302));
    final returning = t.getCenter(aperture);
    expect(returning.dy, lessThan(resting.center.dy));
    await t.tap(button);
    await t.pump();
    expect((t.getCenter(aperture) - returning).distance, lessThan(.1));
    await t.pumpAndSettle();
    expect(panel, findsOneWidget);
    expect(t.getRect(panel).right, closeTo(resting.right, .01));
    expect(t.getRect(panel).top, closeTo(t.getRect(viewport).top + 6, .01));
    await t.tapAt(const Offset(45, 520));
    await t.pumpAndSettle();
    expect(t.getRect(aperture), resting);

    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    await checkToolbarSample();
    await t.tap(button);
    await t.pumpAndSettle();
    expect(t.getRect(panel).top, closeTo(t.getRect(viewport).top + 6, .01));
    expect(t.getRect(panel).right, closeTo(t.getRect(aperture).right, .01));
    await t.tapAt(const Offset(45, 520));
    await t.pumpAndSettle();
  });

  testWidgets(
    'web chrome retains app colors and exposes a single stop action',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      final scope = GlobalKey<GlassContentAwareScopeState>();
      var stopped = 0;
      final progress = ValueNotifier(43);
      addTearDown(progress.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.light,
          home: MobileBrowserFrame(
            glassKey: scope,
            title: 'Example',
            address: 'https://example.org/',
            onClose: () {},
            onPrevious: null,
            onNext: null,
            onChat: null,
            onShare: () {},
            onCopy: () {},
            onExternal: () {},
            liveProgress: progress,
            onStop: () => stopped++,
            onReload: () {},
            child: const Column(
              children: [
                Expanded(
                  child: ColoredBox(
                    color: Color(0xff071136),
                    child: SizedBox.expand(),
                  ),
                ),
                Expanded(
                  child: ColoredBox(
                    color: Colors.white,
                    child: SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.runAsync(() async {
        for (var i = 0; i < 3; i++) {
          await scope.currentState!.sampleNow();
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
      });
      await t.pumpAndSettle();
      expect(t.widget<Text>(find.text('Example')).style!.color, Colors.black);
      final share = find.descendant(
        of: find.byTooltip('分享网页'),
        matching: find.byType(Icon),
      );
      expect(t.widget<Icon>(share).color, Colors.black);
      expect(find.byTooltip('停止加载'), findsOneWidget);
      expect(find.textContaining('43%'), findsOneWidget);
      expect(
        t
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        .43,
      );
      final page = t.element(find.byKey(const ValueKey('browser-viewport')));
      progress.value = 87;
      await t.pump();
      expect(find.textContaining('87%'), findsOneWidget);
      expect(
        t.element(find.byKey(const ValueKey('browser-viewport'))),
        same(page),
      );
      expect(
        t
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        .87,
      );
      await t.tap(find.byTooltip('停止加载'));
      await t.pumpAndSettle();
      expect(stopped, 1);
    },
  );

  for (final size in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets('browser controls and keyboard preserve web content $size', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final actions = <String>[];
      final status = size.width == 390 ? 47.0 : 0.0;
      t.view.padding = FakeViewPadding(top: status);
      final bottom = ValueNotifier<Color?>(Colors.white);
      addTearDown(bottom.dispose);
      const page = ValueKey('web');
      await t.pumpWidget(
        MaterialApp(
          theme: size.width == 320 ? EcjtuTheme.dark : EcjtuTheme.light,
          home: MobileBrowserFrame(
            bottomColor: bottom,
            onShare: () => actions.add('share'),
            title: '校园办事大厅 · 教务系统 · 一个超长的网页标题',
            address: 'https://example.org/path?private=value',
            onClose: () => actions.add('close'),
            onPrevious: () => actions.add('back'),
            onNext: null,
            onReload: () => actions.add('reload'),
            onStop: null,
            onChat: () => actions.add('ai'),
            onCopy: () => actions.add('copy'),
            onExternal: () => actions.add('open'),
            child: const ColoredBox(key: page, color: Colors.grey),
          ),
        ),
      );
      await t.pumpAndSettle();
      final name = find.text('校园办事大厅 · 教务系统 · 一个超长的网页标题');
      final domain = find.text('example.org');
      expect(t.getCenter(name).dx, closeTo(size.width / 2, .01));
      expect(t.getCenter(domain).dx, closeTo(size.width / 2, .01));
      expect(
        t.getRect(name).bottom,
        lessThanOrEqualTo(t.getRect(domain).top + 2),
      );
      expect(
        t.getRect(name).left,
        greaterThan(t.getRect(find.byTooltip('关闭网页')).right),
      );
      expect(
        t.getRect(name).right,
        lessThan(t.getRect(find.byTooltip('网页操作')).left),
      );
      final original = t.element(find.byKey(page));
      final viewport = t.getRect(find.byKey(page));
      if (size.width == 390) {
        expect(find.byTooltip('分享网页'), findsOneWidget);
      }
      final bar = t.getRect(find.byTooltip('后退'));
      await t.drag(find.byKey(page), const Offset(0, -65));
      await t.pumpAndSettle();
      expect(t.getRect(find.byTooltip('后退')), bar);
      expect(t.element(find.byKey(page)), same(original));
      final tools = find.byKey(const ValueKey('browser-tools'));
      expect(t.getRect(tools).top, viewport.bottom);
      expect(viewport.bottom, size.height - (size.height < 480 ? 48 : 52));
      for (final color in [Colors.black, Colors.white, Colors.indigo]) {
        bottom.value = color;
        await t.pumpAndSettle();
        expect(t.element(find.byKey(page)), same(original));
        expect(t.getRect(find.byTooltip('后退')), bar);
        expect(t.getRect(find.byKey(page)), viewport);
        final fill = find.descendant(
          of: tools,
          matching: find.byType(ColoredBox),
        );
        expect(
          t.widget<ColoredBox>(fill.first).color.toARGB32(),
          (size.width == 320 ? 0xff101012 : 0xfffbfbfb),
        );
      }
      final controls = [
        for (final name in ['后退', '前进', '刷新', '分享网页', 'AI 小窗'])
          t.getRect(find.byTooltip(name)),
      ];
      for (var i = 0; i < controls.length; i++) {
        final slot = controls[i];
        expect(slot.width, greaterThanOrEqualTo(44));
        expect(slot.height, greaterThanOrEqualTo(44));
        expect(slot.center.dy, controls.first.center.dy);
        if (i > 0)
          expect(slot.left, greaterThanOrEqualTo(controls[i - 1].right));
      }
      final step = controls[1].center.dx - controls[0].center.dx;
      for (var i = 1; i < controls.length; i++) {
        expect(controls[i].center.dx - controls[i - 1].center.dx,
            closeTo(step, .01));
      }
      expect(controls[2].center.dx, closeTo(size.width / 2, .01));
      expect(find.text('AI 小窗'), findsNothing);
      final close = t.getCenter(find.byTooltip('关闭网页'));
      final menu = t.getRect(find.byTooltip('网页操作'));
      expect(close.dx, controls.first.center.dx);
      expect(close.dx, size.width - menu.center.dx);
      expect(close.dy, menu.center.dy);
      expect(controls.last.right, menu.right);
      expect(viewport.top, status + (size.height < 480 ? 48 : 56));
      expect(bar.top, greaterThan(viewport.bottom));
      if (size.height >= 480) expect(find.text('example.org'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      for (final label in ['后退', '前进', '分享网页', 'AI 小窗', '刷新', '网页操作']) {
        await t.tap(find.byTooltip(label));
        await t.pumpAndSettle();
      }
      expect(find.text('在默认浏览器打开'), findsOneWidget);
      expect(find.text('刷新'), findsNothing);
      await t.tap(find.text('复制网址'));
      await t.pump();
      double? previousDistance;
      for (var frame = 0; frame < 35; frame++) {
        await t.pump(const Duration(milliseconds: 16));
        final returned = find.byTooltip('网页操作').hitTestable();
        if (returned.evaluate().isNotEmpty) {
          final live = t.getRect(returned);
          expect(live.width, closeTo(menu.width, .001));
          expect(live.height, closeTo(menu.height, .001));
          final distance = (live.center - menu.center).distance;
          expect(distance, lessThanOrEqualTo((previousDistance ?? 5.0) + .05));
          previousDistance = distance;
        }
      }
      await t.pumpAndSettle();
      expect(previousDistance, closeTo(0, .01));
      expect(t.getRect(find.byTooltip('网页操作')), menu);
      expect(actions, ['back', 'share', 'ai', 'reload', 'copy']);
      t.view.viewInsets = const FakeViewPadding(bottom: 220);
      await t.pumpAndSettle();
      expect(find.byTooltip('后退'), findsNothing);
      expect(
        t.getRect(find.byKey(page)).bottom,
        lessThanOrEqualTo(size.height - 220),
      );
      expect(t.element(find.byKey(page)), same(original));
      await t.tap(find.byTooltip('关闭网页'));
      expect(actions.last, 'close');
      expect(t.takeException(), isNull);
    });
  }
  for (final direction in [TextDirection.ltr, TextDirection.rtl]) {
    testWidgets(
      'fixed HTML actions remain visible at double text scale $direction',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(320, 640);
        t.view.padding = const FakeViewPadding(top: 32, bottom: 22);
        addTearDown(t.view.reset);
        final progress = ValueNotifier<int>(65);
        addTearDown(progress.dispose);
        final top = ValueNotifier<Color?>(const Color(0xff003c54));
        final bottom = ValueNotifier<Color?>(const Color(0xfff8f6f2));
        addTearDown(top.dispose);
        addTearDown(bottom.dispose);
        const dock = ValueKey('html-submit');
        var taps = 0;
        await t.pumpWidget(
          MaterialApp(
            theme: EcjtuTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: Directionality(textDirection: direction, child: child!),
            ),
            home: MobileBrowserFrame(
              title: '学校信息服务门户 · 事务办理 · 公告',
              address:
                  'https://example.academic-services.example.org/path?key=hidden',
              topColor: top,
              bottomColor: bottom,
              liveProgress: progress,
              onClose: () {},
              onPrevious: () {},
              onNext: null,
              onChat: () {},
              onShare: () {},
              onCopy: () {},
              onExternal: () {},
              onStop: () {},
              onReload: () {},
              child: Column(
                children: [
                  const Spacer(),
                  GestureDetector(
                    key: dock,
                    behavior: HitTestBehavior.opaque,
                    onTap: () => taps++,
                    child: const SizedBox(width: double.infinity, height: 48),
                  ),
                ],
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final rect = t.getRect(find.byKey(dock));
        final tools = find.byKey(const ValueKey('browser-tools'));
        expect(rect.bottom, t.getRect(tools).top);
        expect(t.getRect(tools).height, 52 + 22);
        expect(find.textContaining('key=hidden'), findsNothing);
        final bar = t.getRect(find.byTooltip('停止加载'));
        for (final value in [99, 100, 15, 85]) {
          progress.value = value;
          top.value = value.isOdd ? Colors.white : Colors.black;
          bottom.value = value.isEven ? Colors.white : Colors.black;
          await t.pumpAndSettle();
          expect(t.getRect(find.byKey(dock)), rect);
          expect(t.getRect(find.byTooltip('停止加载')), bar);
          await t.tapAt(rect.bottomCenter - const Offset(0, 1));
          await t.pump();
        }
        expect(taps, 4);
        await t.tap(find.byTooltip('网页操作'));
        await t.pumpAndSettle();
        expect(find.text('复制网址').hitTestable(), findsOneWidget);
        expect(find.text('在默认浏览器打开').hitTestable(), findsOneWidget);
        await t.tap(find.text('复制网址'));
        await t.pumpAndSettle();
        expect(find.byTooltip('关闭网页'), findsOneWidget);
        expect(t.getRect(find.byKey(dock)), rect);
      },
    );
  }

  testWidgets('load failure keeps retry reachable on short screens', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(480, 190);
    addTearDown(t.view.reset);
    var retries = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.dark,
        home: Scaffold(
          body: MobileBrowserLoadError(
            title: '页面加载失败',
            message: '无法连接到网站，请检查网络后重试',
            action: '重新加载',
            onRetry: () => retries++,
          ),
        ),
      ),
    );
    await t.ensureVisible(find.text('重新加载'));
    await t.pumpAndSettle();
    await t.tap(find.text('重新加载'));
    expect(retries, 1);
    expect(t.takeException(), isNull);
  });
}
