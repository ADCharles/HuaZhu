import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/settings/settings_models.dart';
import 'package:huazhu/features/settings/settings_page.dart';
import 'package:huazhu/features/settings/settings_sync_status.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_mobile_shell.dart';
import 'package:huazhu/widgets/ecjtu_page.dart';
import 'package:huazhu/widgets/mobile_glass_search.dart';
import 'package:huazhu/widgets/mobile_chrome_button.dart' show ChromeReveal;
import 'package:huazhu/widgets/mobile_sheet.dart';
import 'package:huazhu/widgets/mobile_sheet_header.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart'
    show BackdropSampling, NativeBackdropStack;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' show GlassSearchBar;
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _open(
  WidgetTester tester, {
  SettingsSection? initial,
  double height = 650,
  ValueChanged<int>? onSync,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(390, height);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
      home: const Scaffold(),
    ),
  );
  var section = initial;
  var settings = const AppSettings();
  showMobileSheet<void>(
    context: tester.element(find.byType(Scaffold)),
    builder: (_) => StatefulBuilder(
      builder: (_, update) => SettingsPage(
        mobileHome: section == null,
        focusSection: section,
        settings: settings,
        syncItems: [
          for (var i = 0; i < 6; i++)
            SettingsSyncItem(
              label: '项目$i',
              state: SettingsSyncState.success,
              syncedAt: DateTime(2026, 1, 1, 12, i),
              onPressed: onSync == null ? null : () => onSync(i),
            ),
        ],
        onSettingsChanged: (value) => update(() => settings = value),
        onSectionBack: () => update(() => section = null),
        onSelectSection: (value) => update(() => section = value),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _end(WidgetTester tester, ScrollController scroll) async {
  for (var i = 0; i < 5 && scroll.position.extentAfter > 0; i++) {
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'settings keeps the same close and back control in both directions',
    (tester) async {
      await _open(tester);
      final close = find.byTooltip('关闭设置');
      final original = tester.element(close);
      final glyphs = find.descendant(
        of: find.byType(MobileSheetHeader),
        matching: find.byIcon(CupertinoIcons.chevron_left),
      );
      final x = find.descendant(
        of: find.byType(MobileSheetHeader),
        matching: find.byIcon(CupertinoIcons.xmark),
      );
      await tester.tap(find.text('日历设置').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      final back = find.byTooltip('返回设置');
      expect(tester.element(back), same(original));
      expect(glyphs, findsOneWidget);
      expect(x, findsOneWidget);
      await tester.pumpAndSettle();
      expect(x, findsNothing);
      await tester.tap(back);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 130));
      expect(tester.element(close), same(original));
      expect(glyphs, findsOneWidget);
      await tester.pumpAndSettle();
      expect(glyphs, findsNothing);
    },
  );

  testWidgets(
    'search hides the leading control progressively without losing its state',
    (tester) async {
      await _open(tester);
      final button = find.byTooltip('关闭设置');
      final original = tester.element(button);
      double opacity() => tester
          .widget<FadeTransition>(
            find.descendant(of: button, matching: find.byType(FadeTransition)),
          )
          .opacity
          .value;
      expect(opacity(), 1);
      await tester.tap(find.bySemanticsLabel('搜索设置').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      final start = opacity();
      expect(start, inExclusiveRange(.5, 1));
      expect(button.hitTestable(), findsNothing);
      await tester.pump(const Duration(milliseconds: 75));
      expect(opacity(), inExclusiveRange(.1, start));
      await tester.pumpAndSettle();
      expect(opacity(), 0);
      await tester.tap(find.bySemanticsLabel('关闭搜索').hitTestable().first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 96));
      final middle = opacity();
      expect(middle, inExclusiveRange(0, 1));
      await tester.tap(find.bySemanticsLabel('搜索设置').hitTestable().first);
      await tester.pump();
      expect(opacity(), closeTo(middle, .01));
      await tester.pump(const Duration(milliseconds: 48));
      expect(opacity(), inExclusiveRange(0, middle));
      await tester.tap(find.bySemanticsLabel('关闭搜索').hitTestable().first);
      await tester.pumpAndSettle();
      expect(opacity(), 1);
      expect(tester.element(button), same(original));
    },
  );

  testWidgets('search result keeps its input connection until the slide ends',
      (tester) async {
    await _open(tester, height: 880);
    await tester.tap(find.bySemanticsLabel('搜索设置').first);
    await tester.pumpAndSettle();
    final field = find.byType(MobileGlassSearch);
    final focus = tester.widget<MobileGlassSearch>(field).focusNode!;
    expect(focus.hasFocus, isTrue);
    double visibility(String label) => tester.widget<FadeTransition>(
      find.descendant(of: find.byTooltip(label), matching: find.byType(FadeTransition)),
    ).opacity.value;
    double defocus() => tester.widgetList<ChromeReveal>(
      find.descendant(of: find.byTooltip('关闭设置'), matching: find.byType(ChromeReveal)),
    ).map((effect) => effect.sigma ?? 0).reduce((a, b) => a > b ? a : b);
    expect(visibility('关闭设置'), 0);
    final press = await tester.startGesture(tester.getCenter(find.text('数据管理')));
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    await press.up();
    await tester.pump();
    expect(visibility('返回设置'), 0);
    await tester.pump(const Duration(milliseconds: 125));
    expect(visibility('返回设置'), inExclusiveRange(.2, .8));
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.pumpAndSettle();
    expect(visibility('返回设置'), 1);
    expect(focus.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(find.byTooltip('返回设置'));
    await tester.pump();
    expect(visibility('关闭设置'), 1);
    await tester.pump(const Duration(milliseconds: 125));
    expect(visibility('关闭设置'), inExclusiveRange(.2, .8));
    expect(defocus(), greaterThan(2));
    await tester.pumpAndSettle();
    expect(visibility('关闭设置'), 0);
    expect(field.hitTestable(), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('the version entry mounts when the directory reaches it', (
    tester,
  ) async {
    await _open(tester, height: 440);
    final version = find.textContaining('版本号：', skipOffstage: false);
    expect(version, findsNothing);
    final scroll = tester
        .widget<EcjtuPageSlivers>(find.byType(EcjtuPageSlivers))
        .controller;
    await _end(tester, scroll);
    expect(version.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('typing in the sheet only updates matching entries', (
    tester,
  ) async {
    await _open(tester);
    await tester.tap(find.bySemanticsLabel('搜索设置').first);
    await tester.pumpAndSettle();
    final header = tester.widget<MobileSheetHeader>(
      find.byType(MobileSheetHeader),
    );
    final input = find.byType(MobileGlassSearch);
    for (final query in ['自动', '自动获取', '自动获取学工']) {
      await tester.enterText(input, query);
      await tester.pump();
      expect(find.text('自动获取学工数据'), findsOneWidget);
      expect(
        tester.widget<MobileSheetHeader>(find.byType(MobileSheetHeader)),
        same(header),
      );
    }
    expect(find.text('自动获取教务数据'), findsNothing);
    await tester.enterText(input, '字体大小');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(EcjtuMobileCell, '字体大小'));
    await tester.pumpAndSettle();
    expect(find.text('外观模式'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (entry, query) in [('缓存管理', ''), ('显示模式', '显示')]) {
    testWidgets(
      'settings search follows the uncut directory for $entry',
      (tester) async {
        await _open(tester, height: 480);
        await tester.tap(find.bySemanticsLabel('搜索设置').first);
        await tester.pumpAndSettle();
        final field = find.byType(MobileGlassSearch);
        final glass = find.descendant(
          of: field,
          matching: find.byType(GlassSearchBar),
        );
        final row = find.widgetWithText(EcjtuMobileCell, entry);
        final header = find.byType(MobileSheetHeader);
        final input = tester.element(field);
        final start = tester.getRect(glass);
        final toolbar = tester.getTopLeft(header);
        if (query.isEmpty) {
          await tester.drag(row, const Offset(0, -64));
        } else {
          await tester.enterText(field, query);
        }
        await tester.pumpAndSettle();
        expect(tester.getRect(glass), start);
        final origin = tester.getTopLeft(row);

        bool paused() =>
            input.getInheritedWidgetOfExactType<BackdropSampling>()!.paused;
        if (query.isEmpty) expect(paused(), isFalse);

        void checkFrame() {
          final delta = tester.getTopLeft(row) - origin;
          expect(delta.dx, lessThan(0));
          expect(field, findsOneWidget);
          expect(tester.element(field), same(input));
          expect(tester.getRect(glass), rectMoreOrLessEquals(start.shift(delta)));
          expect(tester.getTopLeft(header), toolbar);
          expect(paused(), isTrue);
          expect(field.hitTestable(), findsNothing);
          final clips = find.ancestor(of: row, matching: find.byType(ClipRect));
          final shared = find.ancestor(of: field, matching: clips);
          final clipped = shared.evaluate().any((element) {
            final clip = element.widget as ClipRect;
            final size = element.size!;
            return clip.clipBehavior != Clip.none &&
                clip.clipper != null &&
                clip.clipper!.getClip(size).width < size.width;
          });
          expect(clipped, isFalse, reason: 'Directory cut off at $delta');
          final edge = find.byWidgetPredicate(
            (w) => w is PositionedDirectional && (w.start ?? 0) < 0 &&
                w.child is IgnorePointer,
          );
          expect(edge, findsOneWidget);
          expect(tester.getRect(edge).right, inInclusiveRange(0, 390));
          final background = tester.widget<DecoratedBox>(
            find.descendant(of: edge, matching: find.byType(DecoratedBox)),
          );
          final fade = (background.decoration as BoxDecoration).gradient!;
          expect(fade.colors.first.a, 0);
          expect(fade.colors.last.a, 1);
        }

        await tester.tap(row);
        await tester.pump();
        for (final ms in [32, 48, 64]) {
          await tester.pump(Duration(milliseconds: ms));
          checkFrame();
        }
        await tester.pumpAndSettle();
        expect(field, findsNothing);
        expect(tester.testTextInput.isVisible, isFalse);
        final back = find.byTooltip('返回设置');
        if (query.isEmpty) {
          await tester.tap(back);
          await tester.pump();
          checkFrame();
          for (final ms in [16, 48, 96]) {
            await tester.pump(Duration(milliseconds: ms));
            checkFrame();
          }
        } else {
          final drag = await tester.startGesture(const Offset(2, 300));
          await drag.moveBy(const Offset(30, 0));
          await tester.pump();
          for (final dx in [100.0, -40.0]) {
            await drag.moveBy(Offset(dx, 0));
            await tester.pump();
            checkFrame();
            expect(tester.testTextInput.isVisible, isFalse);
          }
          final lens = find.descendant(of: back, matching: find.byType(FadeTransition));
          expect(tester.widget<FadeTransition>(lens).opacity.value, inExclusiveRange(0, 1));
          await drag.cancel();
          await tester.pumpAndSettle();
          expect(tester.widget<FadeTransition>(lens).opacity.value, 1);
          expect(back.hitTestable(), findsOneWidget);
          expect(field, findsNothing);
          expect(tester.testTextInput.isVisible, isFalse);

          final retry = await tester.startGesture(const Offset(2, 300));
          await retry.moveBy(const Offset(30, 0));
          await tester.pump();
          await retry.moveBy(const Offset(240, 0));
          await tester.pump();
          checkFrame();
          await retry.up();
        }
        await tester.pumpAndSettle();
        expect(tester.element(field.hitTestable()), same(input));
        expect(tester.getRect(glass), start);
        expect(tester.getTopLeft(row), origin);
        expect(tester.widget<MobileGlassSearch>(field).controller!.text, query);
        if (query.isEmpty) {
          expect(paused(), isFalse);
        } else {
          expect(find.text('数据管理'), findsNothing);
        }
        NativeBackdropStack? sourceOf(Finder finder) =>
            tester.element(finder).findAncestorWidgetOfExactType<NativeBackdropStack>();
        final source = sourceOf(field);
        expect(source!.sheet, isTrue);
        expect(sourceOf(row), same(source));
        expect(sourceOf(header), isNot(same(source)));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgets(
    'data management lays out only nearby rows and keeps the table aligned',
    (tester) async {
      final taps = <int>[];
      await _open(tester, initial: SettingsSection.data, onSync: taps.add);
      final first = find.text('项目0');
      final last = find.text('项目5');
      expect(
        Material.of(tester.element(first)),
        same(Material.of(tester.element(last))),
      );
      await tester.tap(first);
      await tester.tap(last);
      await tester.tap(first);
      expect(taps, [0, 5, 0]);
      await tester.pumpAndSettle();
      expect(find.text('离线模式', skipOffstage: false), findsNothing);
      expect(
        tester.getCenter(find.text('已同步').first).dx,
        closeTo(tester.getCenter(find.text('同步状态')).dx, .01),
      );
      final scroll = tester
          .widget<EcjtuPageSlivers>(find.byType(EcjtuPageSlivers))
          .controller;
      final start = tester.getTopLeft(find.text('数据项目'));
      await _end(tester, scroll);
      expect(find.text('离线模式'), findsOneWidget);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('数据项目')), start);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('search slides a stable list without relayout on every frame', (
    tester,
  ) async {
    await _open(tester, height: 880);
    final first = find.text('数据管理');
    final initial = tester.getTopLeft(first).dy;
    await tester.tap(find.bySemanticsLabel('搜索设置').first);
    await tester.pump();
    final list = tester.renderObject<RenderBox>(find.byType(Scrollable).first);
    final heights = <double>[];
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 32));
      expect(tester.renderObject(find.byType(Scrollable).first), same(list));
      heights.add(tester.getTopLeft(first).dy);
    }
    expect(heights.first, lessThan(initial));
    for (var i = 1; i < heights.length; i++) {
      expect(heights[i], lessThan(heights[i - 1]));
    }
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(first).dy, lessThan(heights.last));
    await tester.tap(find.bySemanticsLabel('关闭搜索').first);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(first).dy, closeTo(initial, .1));
  });

  testWidgets('Android search keeps IME work out of both slide transitions', (
    tester,
  ) async {
    await _open(tester, height: 880);
    await tester.tap(find.bySemanticsLabel('搜索设置').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    final close = find.bySemanticsLabel('关闭搜索').hitTestable().first;
    final press = await tester.startGesture(tester.getCenter(close));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await press.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search clears its backdrop in both directions and on reversal', (
    tester,
  ) async {
    await _open(tester, height: 880);
    final row = find.text('数据管理');
    final start = tester.getTopLeft(row);
    final search = find.bySemanticsLabel('搜索设置');
    final close = find.bySemanticsLabel('关闭搜索');
    await tester.tap(search.first);
    await tester.pump();
    final header = tester.widget<MobileSheetHeader>(
      find.byType(MobileSheetHeader),
    );
    final field = find.byType(MobileGlassSearch);
    final fade = find
        .ancestor(of: field, matching: find.byType(FadeTransition))
        .first;
    final motion = header.editorProgress!;
    Future<void> frame() async {
      await tester.pump(const Duration(milliseconds: 16));
      final opacity = tester.widget<FadeTransition>(fade).opacity.value;
      if (opacity > 0) {
        final clearance = MobileSheetHeader.searchClearance.transform(motion.value);
        final editorClip = tester.widget<ClipRect>(
          find.ancestor(of: fade, matching: find.byType(ClipRect)).first,
        );
        final exposed = editorClip.clipper!.getClip(const Size(360, MobileSheetHeader.searchHeight)).bottom;
        expect(exposed.clamp(0, MobileSheetHeader.searchHeight),
            closeTo(MobileSheetHeader.searchHeight * clearance, .01));
        expect(
          tester.getBottomLeft(field).dy,
          lessThan(tester.getTopLeft(row).dy),
        );
      }
    }

    for (var i = 0; i < 16; i++) {
      await frame();
    }
    expect(motion.isCompleted, isTrue);
    await tester.tap(close.first);
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await frame();
    }
    final middle = tester.getTopLeft(row);
    await tester.tap(search.hitTestable().first);
    await tester.pump();
    expect(tester.getTopLeft(row).dy, closeTo(middle.dy, .01));
    await tester.pumpAndSettle();
    await tester.tap(close.first);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(tester.getTopLeft(row), start);
    expect(tester.takeException(), isNull);
  });

  testWidgets('communication expands in place and reverses without a jump', (
    tester,
  ) async {
    await _open(tester, initial: SettingsSection.components, height: 1100);
    final label = find.text('通讯 (Beta)');
    final next = find.text('课表显示');
    final closed = tester.getTopLeft(next);
    expect(tester.getTopLeft(label).dx, closed.dx);
    await tester.tap(label);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 112));
    final mid = tester.getTopLeft(next).dy;
    expect(mid, greaterThan(closed.dy));
    await tester.tap(label);
    await tester.pump();
    expect(tester.getTopLeft(next).dy, closeTo(mid, .1));
    await tester.pump(const Duration(milliseconds: 52));
    expect(tester.getTopLeft(next).dy, lessThan(mid));
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(next).dy, greaterThan(mid));
    for (final text in ['启用通讯', '启动时自动连接', '隐藏标题栏入口']) {
      expect(tester.getTopLeft(find.text(text)).dx, closed.dx);
      expect(
        tester.widget<Text>(find.text(text)).style?.fontWeight,
        tester.widget<Text>(next).style?.fontWeight,
      );
    }
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(next), closed);
    expect(find.text('启用通讯'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expanded component controls survive scrolling out and back', (
    tester,
  ) async {
    await _open(tester, initial: SettingsSection.components);
    await tester.tap(find.text('通讯 (Beta)'));
    await tester.pumpAndSettle();
    expect(find.text('启用通讯'), findsOneWidget);
    final scroll = tester
        .widget<EcjtuPageSlivers>(find.byType(EcjtuPageSlivers))
        .controller;
    await _end(tester, scroll);
    expect(find.text('通知浏览方式'), findsOneWidget);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('启用通讯'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('legal text remains selectable without repainting on scroll', (
    tester,
  ) async {
    await _open(tester, initial: SettingsSection.terms);
    final selection = find.byType(SelectionArea);
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find
          .ancestor(of: selection, matching: find.byType(RepaintBoundary))
          .first,
    );
    final scroll = Scrollable.of(tester.element(selection)).position;
    final title = find.text('1. 协议主体与适用范围');
    final start = tester.getTopLeft(title);
    expect(scroll.maxScrollExtent, greaterThan(600));
    boundary.debugResetMetrics();
    for (final offset in [240.0, 600.0, 0.0]) {
      scroll.jumpTo(offset);
      await tester.pump();
      expect(tester.getTopLeft(title).dy, closeTo(start.dy - offset, .01));
    }
    expect(boundary.debugSymmetricPaintCount, 0);
    expect(boundary.debugAsymmetricPaintCount, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('release notes mount on scroll and keep the sheet header fixed', (
    tester,
  ) async {
    await _open(tester, initial: SettingsSection.about);
    final back = find.byTooltip('返回设置');
    final start = tester.getRect(back);
    expect(find.text('开源软件声明'), findsOneWidget);
    expect(find.text('By 阿东Charles', skipOffstage: false), findsNothing);
    final scroll = tester
        .widget<EcjtuPageSlivers>(find.byType(EcjtuPageSlivers))
        .controller;
    for (var i = 0; i < 8 && find.text('2.').evaluate().isEmpty; i++) {
      scroll.jumpTo(scroll.offset + 160);
      await tester.pumpAndSettle();
    }
    Rect note(String number) => tester.getRect(
      find
          .ancestor(
            of: find.text(number, skipOffstage: false).first,
            matching: find.byType(Row, skipOffstage: false),
          )
          .first,
    );
    expect(note('2.').top - note('1.').bottom, closeTo(12, .01));
    await _end(tester, scroll);
    expect(find.text('By 阿东Charles'), findsOneWidget);
    expect(tester.getRect(back), start);
    expect(tester.takeException(), isNull);
  });
}
