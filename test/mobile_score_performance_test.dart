import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/arrangement/arrangement_models.dart';
import 'package:huazhu/features/arrangement/score_details_page.dart';
import 'package:huazhu/features/arrangement/score_models.dart';
import 'package:huazhu/features/arrangement/score_page.dart';
import 'package:huazhu/widgets/ecjtu_page.dart';
import 'package:huazhu/widgets/ecjtu_search_reveal.dart';
import 'package:huazhu/widgets/ecjtu_select_box.dart';
import 'package:huazhu/widgets/mobile_glass_search.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassLensModel, GlassQuality, GlassSearchBar;

Future<void> _showPhone(
  WidgetTester tester,
  Widget page, {
  ScrollController? controller,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 852);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: EcjtuPageColumn(controller: controller, child: page),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

EcjtuSelectBox<String> _filter(WidgetTester tester) => tester.widget(
  find.byWidgetPredicate(
    (w) => w is EcjtuSelectBox<String> && w.items.contains('all'),
  ),
);

void main() {
  testWidgets('保留的成绩详情只在重新进入时按当前缓存状态读取', (tester) async {
    var checks = 0;
    var fresh = true;
    final pending = Completer<void>();
    Widget page(bool active) => MaterialApp(
      home: Scaffold(
        body: ScoreDetailsPage(
          active: active,
          snapshot: const ScoreSnapshot(),
          onBack: () {},
          onRequestDetails: () {
            checks++;
            return fresh ? null : pending.future;
          },
        ),
      ),
    );
    final status = find.text('正在获取成绩详情…');
    await tester.pumpWidget(page(false));
    expect(checks, 0);
    await tester.pumpWidget(page(true));
    expect(checks, 1);
    expect(status, findsNothing);
    await tester.pumpWidget(page(false));
    fresh = false;
    await tester.pumpWidget(page(true));
    await tester.pumpWidget(page(true));
    expect(checks, 2);
    expect(status, findsOneWidget);
    pending.complete();
    await tester.pumpAndSettle();
    expect(status, findsNothing);
  });

  testWidgets('成绩筛选只列本页有记录的学年和学期，忽略已失效的选择', (tester) async {
    const snapshot = ScoreSnapshot(
      records: [
        ScoreRecord(term: '2026.1', courseName: '操作系统', credit: 3, finalScore: '86'),
      ],
      details: {
        '2027.1': [],
        '2026.2': [],
        '2025.2': [
          ScoreDetailRecord(term: '2025.2', courseName: '程序设计', finalScore: '90'),
        ],
      },
    );
    await _showPhone(
      tester,
      const ScoresPage(snapshot: snapshot, selectedTerm: '2026.2'),
    );
    expect(_filter(tester).items, ['all', 'year:2026', '2026.1']);
    expect(_filter(tester).value, 'all');
    expect(find.text('操作系统'), findsWidgets);
    await _showPhone(
      tester,
      ScoreDetailsPage(snapshot: snapshot, onBack: () {}),
    );
    expect(_filter(tester).items, ['all', 'year:2025', '2025.2']);
    expect(find.text('程序设计'), findsOneWidget);
  });

  testWidgets('详情缓存保留空学期，首次出分后显示，数据清空后移除筛选', (tester) async {
    Widget page(bool published) => ScoreDetailsPage(
      snapshot: ScoreSnapshot(details: {
        '2026.2': [
          if (published)
            const ScoreDetailRecord(
              term: '2026.2', courseName: '网络技术', finalScore: '93',
            ),
        ],
      }),
      onBack: () {},
    );
    await _showPhone(tester, page(false));
    expect(find.byType(EcjtuSelectBox<String>), findsNothing);
    expect(find.text('暂无成绩详情'), findsOneWidget);
    await _showPhone(tester, page(true));
    expect(_filter(tester).items, ['all', 'year:2026', '2026.2']);
    _filter(tester).onChanged('2026.2');
    await tester.pumpAndSettle();
    expect(_filter(tester).value, '2026.2');
    await _showPhone(tester, page(false));
    expect(find.byType(EcjtuSelectBox<String>), findsNothing);
    await _showPhone(tester, page(true));
    expect(_filter(tester).value, 'all');
  });

  testWidgets('桌面成绩按总表更新学期，详情缓存不能重新添加空学期', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 960);
    addTearDown(tester.view.reset);
    Future<void> show(bool hasGrade) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EcjtuPageColumn(
              child: ScoresPage(
                selectedTerm: '2026.2',
                snapshot: ScoreSnapshot(
                  records: [
                    const ScoreRecord(
                      term: '2025.1',
                      courseName: '英语',
                      credit: 2,
                      finalScore: '87',
                    ),
                    if (hasGrade)
                      const ScoreRecord(
                        term: '2026.2',
                        courseName: '数学',
                        credit: 3,
                        finalScore: '92',
                      ),
                  ],
                  details: const {'2026.2': []},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(true);
    expect(_filter(tester).value, '2026.2');
    await show(false);
    expect(_filter(tester).items, ['all', 'year:2025', '2025.1']);
    expect(_filter(tester).value, 'all');
    await show(true);
    expect(_filter(tester).value, 'all');
    expect(_filter(tester).items, contains('2026.2'));
  });

  final android = TargetPlatformVariant.only(TargetPlatform.android);
  testWidgets(
    'fast grade flings paint every visible term and reuse the planner on return',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final snapshot = ScoreSnapshot(
        records: [
          for (var i = 0; i < 120; i++)
            ScoreRecord(
              term: '${2025 - i ~/ 30}.${i % 30 < 15 ? 2 : 1}',
              courseName: '测试大学课程$i',
              credit: 1 + i % 15 / 10,
              finalScore: '85',
              autoIncluded: i % 5 != 0,
            ),
        ],
      );
      await _showPhone(
        tester,
        ScoresPage(
          snapshot: snapshot,
          registrations: [
            for (var i = 0; i < 10; i++)
              RegistrationRecord(
                term: '2026.1',
                courseCode: 'c$i',
                courseName: '规划课程$i',
                courseType: '必修',
                examType: '考试',
                hours: 48,
                credit: 3,
                teachingClass: '',
                teacher: '',
                smallClassFull: '',
                smallClass: '',
                smallClassNumber: '',
                scheduleText: '',
              ),
          ],
        ),
        controller: controller,
      );
      final root = find.byType(ScoresPage);
      final list = find.byKey(const ValueKey('course-details-reveal'));
      final sections = find.descendant(
        of: list,
        matching: find.byType(RepaintBoundary),
      );
      final boxes = tester
          .renderObjectList<RenderRepaintBoundary>(sections)
          .toList();
      final max = controller.position.maxScrollExtent;
      final viewport = tester.getRect(find.byType(EcjtuPageColumn));
      final planner = find.text('本学期预计绩点');
      final original = tester
          .layerListOf(root)
          .whereType<PictureLayer>()
          .toList();
      final plannerPictures = tester
          .layerListOf(planner)
          .whereType<PictureLayer>()
          .toList();
      expect(plannerPictures, isNotEmpty);
      final editor = tester.widget<EditableText>(
        find.byType(EditableText).first,
      );
      expect(boxes, hasLength(8));
      expect(max, greaterThan(viewport.height * 8));
      expect(
        original.every((p) => p.canvasBounds.height < viewport.height * 2),
        isTrue,
      );

      void checkFrame() {
        var painted = 0;
        for (final box in boxes) {
          final rect = box.localToGlobal(Offset.zero) & box.size;
          final attached = box.debugLayer?.attached ?? false;
          if (rect.overlaps(viewport)) {
            expect(
              attached,
              isTrue,
              reason: 'Missing $rect at ${controller.offset}',
            );
          }
          if (attached) painted++;
        }
        expect(painted, lessThan(boxes.length));
        expect(controller.position.maxScrollExtent, max);
      }

      checkFrame();
      final plannerBoundary = tester.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(of: planner, matching: find.byType(RepaintBoundary))
            .first,
      );
      controller.jumpTo(
        plannerBoundary
                .localToGlobal(Offset(0, plannerBoundary.size.height))
                .dy +
            1,
      );
      await tester.pump();
      expect(
        plannerBoundary.debugLayer?.attached,
        isTrue,
        reason: 'Keep shadow overflow at the edge',
      );
      checkFrame();

      controller.jumpTo(max / 2);
      await tester.pump();
      checkFrame();
      expect(plannerBoundary.debugLayer?.attached, isFalse);
      expect(tester.layerListOf(root).whereType<LeaderLayer>(), isEmpty);
      final owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
      final labels = <String, SemanticsNode>{};
      bool visit(SemanticsNode node) {
        if (node.label.startsWith('测试大学课程')) labels[node.label] = node;
        node.visitChildren(visit);
        return true;
      }

      visit(owner.rootSemanticsNode!);
      expect(labels.length, lessThan(snapshot.records.length));
      final names = tester
          .renderObjectList<RenderParagraph>(find.textContaining('测试大学课程'))
          .toList();
      for (final name in names) {
        if ((name.localToGlobal(Offset.zero) & name.size).overlaps(viewport)) {
          expect(
            labels[name.text.toPlainText()]?.flagsCollection.isHidden,
            isFalse,
          );
        }
      }
      final above = names.lastWhere(
        (box) =>
            box.localToGlobal(Offset.zero).dy + box.size.height < viewport.top,
      );
      final below = names.firstWhere(
        (box) => box.localToGlobal(Offset.zero).dy > viewport.bottom,
      );
      expect(
        labels[above.text.toPlainText()]?.flagsCollection.isHidden,
        isTrue,
      );
      final next = labels[below.text.toPlainText()]!;
      expect(next.flagsCollection.isHidden, isTrue);
      final checkbox = find
          .descendant(of: list, matching: find.byType(GestureDetector))
          .hitTestable()
          .first;
      expect(
        tester
            .getSemantics(checkbox)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      owner.performAction(next.id, SemanticsAction.showOnScreen);
      await tester.pumpAndSettle();
      expect(below.localToGlobal(Offset.zero).dy, lessThan(viewport.bottom));
      checkFrame();
      for (final direction in [-1.0, 1.0]) {
        final start = controller.offset;
        await tester.flingFrom(
          Offset(190, direction < 0 ? 730 : 120),
          Offset(0, 500 * direction),
          7000,
        );
        for (var frame = 0; frame < 10; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          checkFrame();
        }
        expect((start - controller.offset) * direction, greaterThan(500));
      }

      controller.jumpTo(max);
      await tester.pump();
      checkFrame();
      expect(boxes.last.debugLayer?.attached, isTrue);
      expect(boxes.first.debugLayer?.attached, isFalse);
      controller.jumpTo(0);
      await tester.pump();
      checkFrame();
      expect(
        tester.layerListOf(root).whereType<PictureLayer>(),
        containsAll(plannerPictures),
      );
      expect(
        tester.widget<EditableText>(find.byType(EditableText).first).controller,
        same(editor.controller),
      );
      expect(tester.takeException(), isNull);
    },
    variant: android,
  );

  testWidgets(
    'compact scores isolate terms and retain other terms on a toggle',
    (tester) async {
      const longName = '跨学院大学生创新创业实践与项目管理课程设计及综合实训';
      await _showPhone(
        tester,
        const ScoresPage(
          snapshot: ScoreSnapshot(
            records: [
              ScoreRecord(
                term: '2025.2',
                courseName: '未计入',
                credit: 2,
                finalScore: '85',
                autoIncluded: false,
              ),
              ScoreRecord(
                term: '2026.1',
                courseName: '程序设计',
                credit: 3,
                finalScore: '90',
              ),
              ScoreRecord(
                term: '2025.2',
                courseName: '工程制图',
                credit: 1,
                finalScore: '82',
              ),
              ScoreRecord(
                term: '2026.1',
                courseName: longName,
                credit: 5,
                finalScore: '95',
              ),
            ],
          ),
        ),
      );

      final body = find.byKey(const ValueKey('course-details-reveal'));
      final sections = find.descendant(
        of: body,
        matching: find.byType(RepaintBoundary),
      );
      final opacity = find.descendant(of: body, matching: find.byType(Opacity));
      expect(sections, findsNWidgets(2));
      expect(tester.widget<Opacity>(opacity).opacity, 0.42);
      expect(
        tester.getRect(sections.last).top -
            tester.getRect(sections.first).bottom,
        closeTo(1, .01),
      );
      expect(
        tester.getRect(find.text(longName)).bottom,
        lessThan(tester.getRect(find.text('程序设计')).top),
      );
      expect(
        tester.getTopLeft(find.text(longName)).dx,
        tester.getTopLeft(find.text('课程明细')).dx,
      );
      expect(find.text('9 学分'), findsOneWidget);

      final other = tester.widget<Text>(find.text('工程制图'));
      final firstCheck = find
          .descendant(of: sections.first, matching: find.byIcon(Icons.check))
          .first;
      await tester.ensureVisible(firstCheck);
      await tester.pumpAndSettle();
      final hit = tester.getCenter(firstCheck);
      await tester.tapAt(hit);
      await tester.pump();
      expect(opacity, findsNWidgets(2));
      expect(find.text('4 学分'), findsOneWidget);
      expect(tester.widget<Text>(find.text('工程制图')), same(other));
      await tester.tapAt(hit);
      await tester.pumpAndSettle();
      expect(opacity, findsOneWidget);
      expect(find.text('9 学分'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: android,
  );

  for (final details in [false, true]) {
    final label = details ? '成绩详情' : '课程明细';
    testWidgets(
      '$label搜索错开键盘动画，保留玻璃输入框、中文组词和滚动位置',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(393, 852);
        addTearDown(tester.view.reset);
        final names = [
          '操作系统',
          '离散数学',
          for (var i = 0; i < 30; i++) '其他课程 $i',
        ];
        final snapshot = ScoreSnapshot(
          records: [
            for (var i = 0; i < names.length; i++)
              ScoreRecord(
                term: '2026.1',
                courseName: names[i],
                credit: i == 0 ? 4 : i == 1 ? 3 : 2,
                finalScore: '85',
              ),
          ],
          details: {
            '2026.1': [
              for (final name in names)
                ScoreDetailRecord(
                  term: '2026.1',
                  courseName: name,
                  usualScore: '94',
                  usualWeight: '30',
                  finalScore: '85',
                ),
            ],
          },
        );
        var requests = 0;
        final page = details
            ? ScoreDetailsPage(
                snapshot: snapshot,
                onBack: () {},
                onRequestDetails: () {
                  requests++;
                  return null;
                },
              )
            : ScoresPage(snapshot: snapshot, ownsScroll: true);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LayoutBuilder(
                builder: (context, bounds) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(size: bounds.biggest),
                  child: page,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final open = find.byTooltip('搜索课程');
        final close = find.byTooltip('关闭搜索');
        final reveal = find.byType(EcjtuSearchReveal);
        final field = find.byType(MobileGlassSearch);
        final bar = find.byType(GlassSearchBar);
        final editor = find.descendant(
          of: field,
          matching: find.byType(EditableText),
        );
        final scroll = tester
            .widget<EcjtuPageSlivers>(find.byType(EcjtuPageSlivers))
            .controller;
        scroll.jumpTo(tester.getTopLeft(open).dy - 60);
        await tester.pumpAndSettle();
        final offset = scroll.offset;
        expect(offset, greaterThan(0));
        final title = tester.widget<Text>(find.text('操作系统'));
        final viewport = tester.widget<CustomScrollView>(find.byType(CustomScrollView));
        final glass = tester.widget<GlassSearchBar>(bar);
        final input = tester.element(editor);
        final rect = tester.getRect(bar);
        expect(glass.quality, GlassQuality.premium);
        expect(glass.settings!.lensModel, GlassLensModel.backdropBar);
        expect(rect.height, MobileGlassSearch.fieldHeight);

        void checkEditor() {
          expect(tester.element(editor), same(input));
          expect(tester.widget<GlassSearchBar>(bar), same(glass));
          expect(tester.getRect(bar), rect);
          expect(tester.getCenter(editor).dy, closeTo(rect.center.dy, 1));
          expect(scroll.offset, closeTo(offset, .01));
        }

        await tester.tap(open);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.getSize(reveal).height, inExclusiveRange(0, 58));
        expect(tester.testTextInput.isVisible, isFalse);
        checkEditor();
        await tester.tap(close);
        await tester.pumpAndSettle();
        expect(tester.getSize(reveal).height, 0);
        expect(tester.testTextInput.isVisible, isFalse);

        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(glass.focusNode!.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.getSize(reveal).height, details ? 54 : 58);
        for (final height in [90.0, 210.0, 330.0]) {
          tester.view.viewInsets = FakeViewPadding(bottom: height);
          await tester.pump(const Duration(milliseconds: 16));
          checkEditor();
          expect(tester.widget<CustomScrollView>(find.byType(CustomScrollView)),
              same(viewport));
          expect(tester.widget<Text>(find.text('操作系统')), same(title));
        }

        const composing = TextEditingValue(
          text: 'caozuo',
          selection: TextSelection.collapsed(offset: 6),
          composing: TextRange(start: 0, end: 6),
        );
        tester.testTextInput.updateEditingValue(composing);
        await tester.pump();
        expect(glass.controller!.value, composing);
        expect(find.text('离散数学'), findsOneWidget);
        tester.testTextInput.enterText('操作');
        await tester.pumpAndSettle();
        expect(find.text('操作系统'), findsOneWidget);
        expect(find.text('离散数学'), findsNothing);
        checkEditor();

        tester.testTextInput.log.clear();
        final press = await tester.startGesture(tester.getCenter(close));
        await tester.pump();
        expect(glass.focusNode!.hasFocus, isTrue);
        await press.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 65));
        final height = tester.getSize(reveal).height;
        expect(height, inExclusiveRange(0, 58));
        expect(tester.testTextInput.isVisible, isTrue);
        expect(field.hitTestable(), findsNothing);
        await tester.tap(open);
        await tester.pump();
        expect(tester.getSize(reveal).height, closeTo(height, .01));
        await tester.pumpAndSettle();
        expect(
          tester.testTextInput.log.map((call) => call.method),
          isNot(contains('TextInput.clearClient')),
        );
        expect(glass.controller!.text, isEmpty);
        expect(find.text('离散数学'), findsOneWidget);
        checkEditor();

        tester.testTextInput.updateEditingValue(composing);
        await tester.pump();
        await tester.tap(close);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse);
        expect(glass.focusNode!.hasFocus, isFalse);
        expect(glass.controller!.text, isEmpty);
        expect(tester.getSize(reveal).height, 0);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        checkEditor();
        expect(find.text('离散数学'), findsOneWidget);
        expect(requests, details ? 1 : 0);
        expect(tester.takeException(), isNull);
      },
      variant: android,
    );
  }

  testWidgets(
    'course search and year filters keep the scroll anchor and original list extent',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final snapshot = ScoreSnapshot(
        records: [
          for (var i = 0; i < 40; i++)
            ScoreRecord(
              term: i.isEven ? '2026.1' : '2025.2',
              courseName: '测试课程 $i',
              credit: 2,
              finalScore: '80',
            ),
          const ScoreRecord(
            term: '2025.1',
            courseName: 'Python 实验',
            credit: 1,
            finalScore: '95',
          ),
        ],
      );
      await _showPhone(
        tester,
        ScoresPage(snapshot: snapshot),
        controller: controller,
      );
      final body = find.byKey(const ValueKey('course-details-reveal'));
      final height = tester.getSize(body).height;
      await tester.ensureVisible(find.text('课程明细'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('搜索课程'));
      await tester.pumpAndSettle();
      final offset = controller.offset;
      expect(offset, greaterThan(0));
      final input = tester
          .widget<MobileGlassSearch>(find.byType(MobileGlassSearch))
          .controller!;
      input.text = '  pYt ';
      await tester.pumpAndSettle();
      expect(find.text('Python 实验'), findsOneWidget);
      expect(find.text('1 门'), findsOneWidget);
      _filter(tester).onChanged('2026.1');
      await tester.pumpAndSettle();
      expect(find.text('0 门'), findsOneWidget);
      expect(find.text('Python 实验'), findsNothing);
      expect(controller.offset, closeTo(offset, .01));
      _filter(tester).onChanged('year:2025');
      await tester.pumpAndSettle();
      expect(find.text('Python 实验'), findsOneWidget);
      input.clear();
      await tester.pumpAndSettle();
      expect(find.text('21 门'), findsOneWidget);
      _filter(tester).onChanged('all');
      await tester.pumpAndSettle();
      expect(find.text('41 门'), findsOneWidget);
      expect(tester.getSize(body).height, height);
      expect(tester.takeException(), isNull);
    },
    variant: android,
  );

  testWidgets(
    'registration matching uses the current term and refreshed scores',
    (tester) async {
      const prior = ScoreRecord(
        term: '2025.2',
        courseName: '上学期课程',
        courseCode: 'C01',
        credit: 3,
        finalScore: '82',
      );
      final scores = ValueNotifier(const ScoreSnapshot(records: [prior]));
      addTearDown(scores.dispose);
      await _showPhone(
        tester,
        ValueListenableBuilder<ScoreSnapshot>(
          valueListenable: scores,
          builder: (_, snapshot, _) => ScoresPage(
            snapshot: snapshot,
            registrations: const [
              RegistrationRecord(
                term: '2026.1',
                courseName: '本学期课程',
                courseCode: 'C01',
                courseType: '必修',
                examType: '考试',
                credit: 3,
                hours: 48,
                teachingClass: '',
                teacher: '',
                smallClassFull: '',
                smallClass: '',
                smallClassNumber: '',
                scheduleText: '',
              ),
            ],
          ),
        ),
      );
      expect(find.textContaining('0 门已出 · 1 门待估'), findsOneWidget);
      expect(tester.takeException(), isNull);
      scores.value = const ScoreSnapshot(
        records: [
          prior,
          ScoreRecord(
            term: '2026.1',
            courseName: '本学期成绩',
            courseCode: 'C01',
            credit: 3,
            finalScore: '优秀',
            autoIncluded: false,
          ),
        ],
      );
      await tester.pumpAndSettle();
      expect(find.text('该学期已选课程的成绩均已公布'), findsOneWidget);
      expect(find.text('本学期成绩'), findsOneWidget);
      expect(find.text('2 门'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: android,
  );

  testWidgets(
    'detail results reuse unchanged cards and keep odd fields aligned',
    (tester) async {
      final request = Completer<void>();
      await _showPhone(
        tester,
        ScoreDetailsPage(
          snapshot: const ScoreSnapshot(
            details: {
              '2025.2': [
                ScoreDetailRecord(
                  term: '2025.2',
                  courseName: '电路原理',
                  usualScore: '90',
                  finalExamScore: '80',
                  finalScore: '85',
                ),
              ],
              '2026.1': [ScoreDetailRecord(term: '2026.1', courseName: '工程制图')],
            },
          ),
          onBack: () {},
          onRequestDetails: () => request.future,
        ),
      );
      final title = tester.widget<Text>(find.text('电路原理'));
      final firstPosition = tester.getTopLeft(find.text('电路原理'));
      expect(find.text('正在获取成绩详情…'), findsOneWidget);
      request.complete();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('电路原理')), firstPosition);
      expect(tester.widget<Text>(find.text('电路原理')), same(title));
      expect(
        tester.getTopLeft(find.text('电路原理')).dy,
        lessThan(tester.getTopLeft(find.text('工程制图')).dy),
      );
      final left = tester.getTopLeft(find.text('平时成绩'));
      final right = tester.getTopLeft(find.text('期末成绩'));
      final last = tester.getTopLeft(find.text('总评成绩').first);
      expect(right.dx, greaterThan(left.dx));
      expect(right.dy, left.dy);
      expect(last.dx, left.dx);
      expect(last.dy, greaterThan(left.dy));

      await tester.tap(find.byTooltip('搜索课程'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.text('电路原理')), same(title));
      final input = tester
          .widget<MobileGlassSearch>(find.byType(MobileGlassSearch))
          .controller!;
      input.text = '电路';
      await tester.pumpAndSettle();
      expect(find.text('工程制图'), findsNothing);
      _filter(tester).onChanged('year:2026');
      await tester.pumpAndSettle();
      expect(find.text('该范围暂无成绩详情'), findsOneWidget);
      input.clear();
      await tester.pumpAndSettle();
      expect(find.text('教师未公开平时成绩'), findsOneWidget);
      expect(find.text('未公布'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: android,
  );
}
