import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:huazhu/widgets/ecjtu_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/widgets/ecjtu_select_box.dart';
import 'package:huazhu/features/calendar/diary_page.dart';
import 'package:huazhu/features/calendar/diary_storage.dart';
import 'package:huazhu/features/calendar/diary_models.dart';
import 'package:huazhu/features/calendar/diary_image.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/theme/ecjtu_desktop_theme.dart';
import 'package:huazhu/features/calendar/calendar_page.dart';

void main() {
  late Directory directory;
  late DiaryStorage storage;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ecjtu-diary-widget-');
    storage = _MemoryDiary();
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });
  Future<void> settleIo(WidgetTester tester) async {
    await tester.pumpAndSettle();
  }

  testWidgets(
    'phone diary retains shell and uses the standard subpage header',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
          home: Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  const SizedBox(
                    height: 53,
                    child: Center(child: Text('应用标题栏')),
                  ),
                  Expanded(
                    child: CalendarPage(
                      viewedDate: DateTime(2026, 10, 14),
                      onDateChanged: (_) {},
                      diaryAccount: 'account',
                      diaryStorage: storage,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final header = tester.getRect(find.text('应用标题栏'));
      await tester.tap(find.byTooltip('打开日记'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final slide = find.byKey(const ValueKey('mobile-detail-slide'));
      expect(
        tester.widget<Transform>(slide).transform.storage[12],
        greaterThan(0),
      );
      expect(tester.getRect(find.text('应用标题栏')), header);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Transform>(slide).transform.storage[12],
        closeTo(0, .1),
      );
      expect(find.byType(DiaryPage), findsOneWidget);
      final diaryContext = tester.element(find.byType(DiaryPage));
      final titleRect = tester.getRect(find.byType(EcjtuSubpageTitle));
      final diaryRect = tester.getRect(find.byType(DiaryPage));
      final metrics = EcjtuMetrics.columnForContext(
        diaryContext,
        MediaQuery.sizeOf(diaryContext),
      );
      expect(titleRect.left, closeTo(metrics.horizontalPadding, .1));
      expect(titleRect.top - diaryRect.top, closeTo(metrics.topPadding, .1));
      expect(
        titleRect.height,
        closeTo(EcjtuMetrics.pageHeaderHeightFor(diaryContext), .1),
      );
      expect(
        tester
                .getTopLeft(
                  find.byKey(const ValueKey('diary-mode-switch')),
                )
                .dy -
            titleRect.bottom,
        closeTo(EcjtuMetrics.pageHeaderGapFor(diaryContext), .1),
      );
      expect(
        find
            .descendant(
              of: find.byKey(const ValueKey('diary-editor-toolbar')),
              matching: find.text('添加图片'),
            )
            .hitTestable(),
        findsOneWidget,
      );
      expect(find.byType(AppBar), findsNothing);
      expect(tester.getRect(find.text('应用标题栏')), header);
      expect(find.text('应用标题栏').hitTestable(), findsOneWidget);
      expect(find.byTooltip('返回日历').hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('今日笺')).dy,
        greaterThan(header.bottom),
      );
      await tester.tap(find.byTooltip('返回日历'));
      await tester.pumpAndSettle();
      expect(find.byType(DiaryPage), findsNothing);
      expect(tester.getRect(find.text('应用标题栏')), header);
      await tester.tap(find.byTooltip('打开日记'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(DiaryPage), findsNothing);
      expect(find.byType(CalendarPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('leaving diary does not reflow a focused editor', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final pending = _PendingDiary();
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
        home: DiaryPage(
          account: 'account',
          initialDate: DateTime(2026, 10, 14),
          storage: pending,
          initialData: const DiaryInitialData({}, 1),
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.bySubtype<TextField>().last;
    await tester.ensureVisible(field);
    await tester.enterText(field, '日记正文');
    await tester.pump();
    final before = tester.getRect(field);
    final selectors = find.byWidgetPredicate(
      (widget) => widget is EcjtuSelectBox,
    );
    final enabledBefore = tester
        .widgetList<EcjtuSelectBox>(selectors)
        .map((widget) => widget.enabled)
        .toList();
    key.currentState!.maybePop();
    await tester.pump();
    expect(tester.getRect(field), before);
    expect(
      tester
          .widgetList<EcjtuSelectBox>(selectors)
          .map((widget) => widget.enabled)
          .toList(),
      enabledBefore,
    );
    pending.done.complete();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'desktop diary stays inside calendar content and saves before returning',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 850);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuDesktopTheme.apply(
            EcjtuTheme.light.copyWith(platform: TargetPlatform.windows),
          ),
          home: Scaffold(
            body: Column(
              children: [
                const Text('应用标题栏'),
                Expanded(
                  child: Row(
                    children: [
                      const SizedBox(width: 200, child: Text('应用导航')),
                      Expanded(
                        child: CalendarPage(
                          viewedDate: DateTime(2026, 10, 14),
                          onDateChanged: (_) {},
                          diaryAccount: 'account',
                          diaryStorage: storage,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('打开日记'));
      await tester.pumpAndSettle();
      expect(find.byType(DiaryPage), findsOneWidget);
      expect(find.text('应用标题栏').hitTestable(), findsOneWidget);
      expect(find.text('应用导航').hitTestable(), findsOneWidget);
      expect(find.text('无标题'), findsNothing);
      await tester.ensureVisible(find.bySubtype<TextField>().last);
      await tester.enterText(find.bySubtype<TextField>().last, '日记正文');
      await tester.ensureVisible(find.text('返回日历'));
      await tester.tap(find.text('返回日历'));
      await tester.pumpAndSettle();
      expect(find.byType(DiaryPage), findsNothing);
      expect(
        (await storage.readEntry('account', DateTime(2026, 10, 14)))?.body,
        '日记正文',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('first edit saves, date switch retains body and selected scale', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.light,
        home: DiaryPage(
          account: 'account',
          initialDate: DateTime(2026, 10, 6),
          storage: storage,
        ),
      ),
    );
    await settleIo(tester);
    final fields = find.bySubtype<TextField>();
    await tester.enterText(fields.at(0), '独立标题');
    await tester.enterText(fields.at(1), '#### 正文中的标题\n\n完整的日记正文');
    await tester.pump(const Duration(milliseconds: 600));
    await settleIo(tester);
    final first = await tester.runAsync(
      () => storage.readEntry('account', DateTime(2026, 10, 6)),
    );
    expect(first?.displayTitle, '独立标题');
    await tester.ensureVisible(find.text('文字 100%'));
    final scaleControl = tester.widget<EcjtuSelectBox<double>>(
      find.byType(EcjtuSelectBox<double>),
    );
    expect(scaleControl.items, contains(1.4));
    scaleControl.onChanged(1.4);
    await settleIo(tester);
    await tester.ensureVisible(find.text('后一天'));
    await tester.tap(find.text('后一天'));
    await settleIo(tester);
    expect(
      tester.widget<TextField>(find.bySubtype<TextField>().first).controller!.text,
      isEmpty,
    );
    expect(find.text('文字 140%'), findsOneWidget);
    await tester.ensureVisible(find.bySubtype<TextField>().last);
    await tester.enterText(find.bySubtype<TextField>().last, '第二天');
    await tester.ensureVisible(find.text('前一天'));
    await tester.tap(find.text('前一天'));
    await settleIo(tester);
    expect(
      tester.widget<TextField>(find.bySubtype<TextField>().last).controller!.text,
      contains('完整的日记正文'),
    );
    final next = await tester.runAsync(
      () => storage.readEntry('account', DateTime(2026, 10, 7)),
    );
    expect(next?.body, '第二天');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final size in [
    const Size(390, 844),
    const Size(844, 390),
    const Size(1024, 768),
  ]) {
    testWidgets('diary layout does not overflow at $size with scaled text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.dark.copyWith(platform: TargetPlatform.android),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: DiaryPage(
            account: 'account',
            initialDate: DateTime(2026, 10, 6),
            storage: storage,
          ),
        ),
      );
      await settleIo(tester);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('image dimensions can be entered precisely or dragged', (
    tester,
  ) async {
    double width = 1;
    await tester.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.light,
        home: Scaffold(
          body: SizedBox(
            width: 400,
            child: DiaryImage(
              loadFile: () async => File('not-a-real-image.png'),
              width: width,
              alt: '测试图片',
              onWidthChanged: (value) => width = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('调整大小'));
    await tester.pumpAndSettle();
    await tester.enterText(find.bySubtype<TextField>(), '62.5');
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(width, .625);
    await tester.drag(find.bySemanticsLabel('调整图片大小'), const Offset(-80, 0));
    await tester.pumpAndSettle();
    expect(width, closeTo(.425, .06));
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final mobile in [true, false]) {
    testWidgets(
      'render live diary for ${mobile ? 'phone' : 'desktop'} review',
      (tester) async {
        tester.view.physicalSize = mobile
            ? const Size(430, 932)
            : const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(() async {
          for (final (family, asset) in [
            ('LXGWWenKai', 'LXGWWenKai-Regular.ttf'),
            ('KaiTi', 'LXGWWenKai-Regular.ttf'),
            ('SourceHanSansCN', 'SourceHanSansCN-Regular.otf'),
          ]) {
            await (FontLoader(
              family,
            )..addFont(rootBundle.load('assets/fonts/$asset'))).load();
          }
          await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
              .load();
        });
        await storage.save(
          'account',
          DiaryEntry.empty(DateTime(2026, 10, 6)).edit(
            body:
                '### 秋日的一页\n\n阳光经过窗边，新的故事从这里开始。\n\n'
                '#### 今天的小事\n\n- 把新的想法写下来\n- 记住生活中的小确幸\n\n'
                '| 时间 | 心情 |\n| --- | --- |\n| 上午 | 平静 |\n| 下午 | 愉快 |',
          ),
        );
        final boundary = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: (mobile ? EcjtuTheme.light : EcjtuTheme.dark).copyWith(
              platform: mobile
                  ? TargetPlatform.android
                  : TargetPlatform.windows,
            ),
            home: RepaintBoundary(
              key: boundary,
              child: DiaryPage(
                account: 'account',
                initialDate: DateTime(2026, 10, 6),
                storage: storage,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('预览'), findsNothing);
        final bytes = (await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!.buffer.asUint8List();
          image.dispose();
          return data;
        }))!;
        Directory('build/diary-quality').createSync(recursive: true);
        File(
          'build/diary-quality/${mobile ? 'phone' : 'desktop'}-preview.png',
        ).writeAsBytesSync(bytes);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}

class _PendingDiary extends _MemoryDiary {
  final done = Completer<void>();
  @override
  Future<DiaryEntry> saveEditedEntry(
    String account,
    DiaryEntry entry, {
    DateTime? expectedUpdatedAt,
  }) async {
    await done.future;
    return entry;
  }
}

class _MemoryDiary extends DiaryStorage {
  final entries = <String, Map<String, DiaryEntry>>{};
  final scales = <String, double>{};
  @override
  Future<Map<String, DiaryEntry>> readAll(String account) async => {
    ...?entries[account],
  };
  @override
  Future<void> save(String account, DiaryEntry entry) async {
    (entries[account] ??= {})[entry.date] = entry;
  }

  @override
  Future<double> readRenderScale(String account) async => scales[account] ?? 1;
  @override
  Future<void> setRenderScale(String account, double scale) async {
    scales[account] = scale;
  }
}
