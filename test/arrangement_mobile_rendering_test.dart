import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/arrangement/arrangement_models.dart';
import 'package:huazhu/features/arrangement/arrangement_page.dart';
import 'package:huazhu/features/arrangement/exam_arrangement_view.dart';
import 'package:huazhu/features/arrangement/jwxt_experiment_client.dart';
import 'package:huazhu/features/arrangement/schedule_view.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CountedCourse extends ScheduleRecord {
  _CountedCourse(String name, int day, int start)
    : super(
        term: '2026.1',
        weekday: day,
        sectionStart: start,
        sectionEnd: start + 1,
        courseName: name,
        classroom: '实验室',
        weeks: const [1, 2],
      );

  int reads = 0;

  @override
  String get compactWeekRange {
    reads++;
    return super.compactWeekRange;
  }
}

class _CountedExam extends ExamRecord {
  _CountedExam({
    required super.term,
    required super.courseName,
    required super.date,
    super.type,
  });

  int reads = 0;

  @override
  String get displayDate {
    reads++;
    return super.displayDate;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'day changes reuse the whole week until its geometry or data changes',
    (tester) async {
      final first = _CountedCourse('周一课程', 1, 1);
      final last = _CountedCourse('周二课程', 2, 11);
      var records = [first, last];
      var day = 0;
      var scale = 1.0;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) {
                update = set;
                return MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: SingleChildScrollView(
                    child: ScheduleView(
                      records: records,
                      term: '2026.1',
                      week: 1,
                      day: day,
                      compactOverride: true,
                      showCredit: false,
                      showSmallClass: false,
                      showHours: false,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final lastPeriod = find.text('11–12');
      final top = tester.getTopLeft(lastPeriod).dy;
      final before = (first.reads, last.reads);
      expect(last.reads, greaterThan(0));
      for (final index in [1, 0, 1]) {
        update(() => day = index);
        await tester.pump();
        expect(find.text(index == 0 ? '周一课程' : '周二课程'), findsOneWidget);
        expect(tester.getTopLeft(lastPeriod).dy, closeTo(top, .01));
        expect((first.reads, last.reads), before);
      }
      update(() => scale = 1.4);
      await tester.pumpAndSettle();
      expect(first.reads, greaterThan(before.$1));
      update(() => records = [first, _CountedCourse('替换课程', 2, 3)]);
      await tester.pumpAndSettle();
      expect(lastPeriod, findsNothing);
      expect(find.text('替换课程'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final section in [
    ArrangementSection.experiments,
    ArrangementSection.exams,
    ArrangementSection.retakes,
  ]) {
    testWidgets(
      '${section.name} builds visible rows and preserves the reading position on refresh',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 800);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        String term(int i) => i < 16 ? '2026.1' : '2025.2';
        final catalog = ExperimentCatalog(
          terms: const ['2026.1', '2025.2'],
          records: [
            for (var i = 31; i >= 0; i--)
              ExperimentRecord(
                term: term(i),
                course: '课程',
                courseType: '实验',
                name: '记录$i',
                method: '',
                batch: '',
                time: '第${i % 16 + 1}周 星期一 1-2节',
                location: '实验楼',
                teacher: '教师',
                isCompleted: i % 16 >= 12,
              ),
          ],
        );
        final exams = [
          for (var i = 31; i >= 0; i--)
            _CountedExam(
              term: term(i),
              courseName: '记录$i',
              type: section == ArrangementSection.retakes
                  ? ExamArrangementType.retake
                  : ExamArrangementType.regular,
              date:
                  '${i < 16 ? 2026 : 2025}-06-${(16 - i % 16).toString().padLeft(2, '0')}',
            ),
        ];
        var busy = false;
        late StateSetter update;
        await tester.pumpWidget(
          MaterialApp(
            theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, set) {
                  update = set;
                  return ArrangementPage(
                    page: AcademicPage.arrangement,
                    initialSection: section,
                    adaptiveMobileNavigation: true,
                    initialExperiments: catalog,
                    experimentSyncing: busy,
                    snapshot: ArrangementSnapshot(exams: [...exams]),
                    arrangementLoading: busy,
                    examSynced: true,
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('记录0'), findsOneWidget);
        expect(find.text('记录31'), findsNothing);
        expect(
          find.byType(ArrangementRecordRow).evaluate().length,
          lessThan(16),
        );
        int dateReads(String term) => exams
            .where((exam) => exam.term == term)
            .fold<int>(0, (sum, exam) => sum + exam.reads);
        final initialReads = dateReads('2026.1');
        if (section == ArrangementSection.exams) {
          expect(initialReads, greaterThan(0));
          expect(dateReads('2025.2'), 0);
        }
        final status = find.byKey(const ValueKey('arrangement-refresh-status'));
        final first = find.text('记录0').hitTestable();
        final bounds = tester.getRect(first);
        update(() => busy = true);
        await tester.pump();
        expect(status, findsOneWidget);
        expect(tester.getRect(first), bounds);
        update(() => busy = false);
        await tester.pump();
        expect(status, findsNothing);
        expect(tester.getRect(first), bounds);
        expect(dateReads('2026.1'), initialReads);
        final scroll = find
            .descendant(
              of: find.byType(EcjtuPageSlivers),
              matching: find.byType(Scrollable),
            )
            .first;
        final position = tester.state<ScrollableState>(scroll).position;
        position.jumpTo(680);
        await tester.pump();
        final offset = position.pixels;
        List<String> visibleTitles() {
          final viewport = tester.getRect(scroll);
          return [
            for (final row in tester.widgetList<ArrangementRecordRow>(
              find.byType(ArrangementRecordRow),
            ))
              if (tester.getRect(find.byWidget(row)).overlaps(viewport))
                row.title,
          ];
        }

        final visible = visibleTitles();
        expect(visible, isNotEmpty);
        expect(offset, greaterThan(0));
        for (final refreshing in [true, false]) {
          update(() => busy = refreshing);
          await tester.pump();
          expect(
            tester.state<ScrollableState>(scroll).position.pixels,
            closeTo(offset, .01),
          );
          expect(visibleTitles(), orderedEquals(visible));
        }
        await tester.scrollUntilVisible(
          find.text('记录31'),
          380,
          scrollable: scroll,
        );
        await tester.pumpAndSettle();
        expect(find.text('记录31').hitTestable(), findsOneWidget);
        if (section == ArrangementSection.exams) {
          expect(dateReads('2025.2'), greaterThan(0));
        }
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }
}
