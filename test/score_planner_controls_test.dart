import 'package:huazhu/features/arrangement/arrangement_models.dart';
import 'package:huazhu/features/arrangement/score_models.dart';
import 'package:huazhu/features/arrangement/score_page.dart';
import 'package:huazhu/features/arrangement/academic_snapshot_fallback.dart';
import 'package:huazhu/features/arrangement/academic_snapshot_storage.dart';
import 'package:huazhu/theme/ecjtu_desktop_theme.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_select_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

RegistrationRecord registration(String term, String name) => RegistrationRecord(
  term: term,
  courseCode: name,
  courseName: name,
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
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('the target is edited once and the overall estimates stay distinct',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const history = ScoreSnapshot(records: [
      ScoreRecord(term: '2025.2', courseName: '课程 A', credit: 3, finalScore: '85'),
      ScoreRecord(term: '2026.1', courseName: '课程 B', credit: 3, finalScore: '95'),
    ]);
    Future<void> show(double width, double scale) async {
      tester.view.physicalSize = Size(width, 1024);
      await tester.pumpWidget(MaterialApp(
        theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 1024), textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(width: width - 46, child: ScoresPage(
                snapshot: history,
                registrations: [registration('2026.1', '课程 C')],
              )),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    void checkMetric(String name, String expected) {
      final label = find.text(name);
      final row = find.ancestor(of: label, matching: find.byType(Row)).first;
      final value = find.descendant(of: row, matching: find.text(expected));
      expect(value, findsOneWidget);
      final render = tester.renderObject<RenderParagraph>(label);
      final lines = render.getBoxesForSelection(TextSelection(
        baseOffset: 0, extentOffset: name.length,
      ));
      expect(lines.map((e) => e.top).toSet(), hasLength(1));
      expect(tester.getRect(label).right, lessThan(tester.getRect(value).left));
    }

    for (final (width, scale) in [(393.0, 1.05), (360.0, 1.15), (320.0, 1.2)]) {
      await show(width, scale);
      expect(find.text('目标总绩点'), findsOneWidget);
      expect(find.text('大学目标绩点'), findsNothing);
      expect(find.text('累计预计'), findsNothing);
      checkMetric('当前总绩点', '4.00');
      checkMetric('预计总绩点', '4.00');
      expect(tester.takeException(), isNull);
    }
    await show(393.0, 1.05);
    await tester.enterText(find.byType(EditableText).first, '3.90');
    await tester.pumpAndSettle();
    checkMetric('当前总绩点', '4.00');
    checkMetric('预计总绩点', '3.90');
    await tester.enterText(find.byType(EditableText).first, '5.00');
    await tester.pumpAndSettle();
    checkMetric('当前总绩点', '4.00');
    checkMetric('最高总绩点', '4.33');
    expect(tester.takeException(), isNull);
  });

  testWidgets('course design starts with levels and respects a manual change', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: EcjtuTheme.light,
      home: Scaffold(body: SingleChildScrollView(child: ScoresPage(
        snapshot: const ScoreSnapshot(records: [
          ScoreRecord(term: '2025.2', courseName: '数学', credit: 3, finalScore: '80'),
        ]),
        registrations: [registration('2026.1', '操作系统课程设计 ')],
      ))),
    ));
    await tester.pumpAndSettle();
    EcjtuSelectBox<PlannedGradeMode> mode() =>
        tester.widget(find.byType(EcjtuSelectBox<PlannedGradeMode>));
    expect(mode().value, PlannedGradeMode.level);
    mode().onChanged(PlannedGradeMode.numeric);
    await tester.pumpAndSettle();
    expect(mode().value, PlannedGradeMode.numeric);
    expect(PlannedGradeMode.forCourse('课程设计基础'), PlannedGradeMode.numeric);
  });

  testWidgets('first score view waits for the planning registrations', (tester) async {
    const snapshot = ScoreSnapshot(records: [
      ScoreRecord(term: '2026.1', courseName: '已出分课程', credit: 3, finalScore: '86'),
    ]);
    Future<void> show({required bool loading, required List<RegistrationRecord> registrations}) =>
        tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
          child: ScoresPage(snapshot: snapshot, loading: loading,
            planningLoading: loading, registrations: registrations),
        ))));

    await show(loading: true, registrations: []);
    await tester.pump();
    expect(find.text('正在读取成绩'), findsOneWidget);
    expect(find.text('已出分课程'), findsNothing);
    expect(find.text('绩点规划'), findsNothing);

    await show(loading: false, registrations: [registration('2026.1', '待估课程')]);
    expect(find.text('正在读取成绩'), findsNothing);
    expect(find.text('已出分课程'), findsOneWidget);
    expect(find.text('待估课程'), findsOneWidget);
    expect(find.text('绩点规划'), findsOneWidget);
  });
  test(
    'refreshing default registrations retains next term from current and saved data',
    () {
      final fallback = AcademicSnapshotFallback()
        ..saved = AcademicSnapshotBundle(
          arrangement: ArrangementSnapshot(
            registrations: [registration('2026.2', '数据结构')],
          ),
        );
      final current = ArrangementSnapshot(
        registrations: [registration('2026.1', '旧课')],
      );
      final updated = fallback.withPlanningRegistrations(current, [
        registration('2026.1', '更新课'),
      ]);
      expect(updated.registrations.map((course) => course.courseName).toSet(), {
        '更新课',
        '数据结构',
      });
      expect(current.registrations.single.courseName, '旧课');
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'next term is selectable and numeric painted border matches selector $dark',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1200, 1400);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: EcjtuDesktopTheme.apply(
              (dark ? EcjtuTheme.dark : EcjtuTheme.light).copyWith(
                platform: TargetPlatform.windows,
              ),
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: ScoresPage(
                  snapshot: const ScoreSnapshot(
                    records: [
                      ScoreRecord(
                        term: '2025.2',
                        courseName: '数学',
                        credit: 3,
                        finalScore: '80',
                      ),
                    ],
                  ),
                  registrations: [
                    registration('2026.1', '程序设计'),
                    registration('2026.2', '数据结构'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('数据结构'), findsOneWidget);
        expect(find.text('程序设计'), findsNothing);
        final selector = find.byType(EcjtuSelectBox<PlannedGradeMode>);
        expect(selector, findsOneWidget);
        final numeric = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.hintText != null &&
              w.decoration?.constraints?.maxHeight == EcjtuMetrics.pickerHeight,
        );
        expect(numeric, findsOneWidget);
        final border = find.descendant(
          of: numeric,
          matching: find.byWidgetPredicate(
            (w) =>
                w is CustomPaint &&
                w.foregroundPainter.runtimeType.toString() ==
                    '_InputBorderPainter',
          ),
        );
        expect(tester.getSize(border).height, tester.getSize(selector).height);
        expect(
          tester.getRect(border).top,
          closeTo(tester.getRect(selector).top, .01),
        );
        expect(
          tester.getRect(border).bottom,
          closeTo(tester.getRect(selector).bottom, .01),
        );
        final termSelector = find.byWidgetPredicate(
          (w) => w is EcjtuSelectBox<String> && w.items.contains('2026.2'),
        );
        await tester.tap(termSelector);
        await tester.pumpAndSettle();
        final firstTerm = find.text('2026.1 · 0/1');
        expect(firstTerm, findsOneWidget);
        await tester.tap(firstTerm);
        await tester.pumpAndSettle();
        expect(find.text('程序设计'), findsOneWidget);
        expect(find.text('数据结构'), findsNothing);
        final mode = tester.widget<EcjtuSelectBox<PlannedGradeMode>>(selector);
        mode.onChanged(PlannedGradeMode.level);
        await tester.pumpAndSettle();
        final grade = find.byWidgetPredicate(
          (w) => w is EcjtuSelectBox<String> && w.items.contains('优秀'),
        );
        expect(grade, findsOneWidget);
        expect(tester.getRect(grade).height, tester.getRect(selector).height);
        expect(
          tester.getRect(grade).top,
          closeTo(tester.getRect(selector).top, .01),
        );
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
}
