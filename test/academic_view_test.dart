import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/data/demo_accounts.dart';
import 'package:huazhu/features/arrangement/local_arrangement.dart';
import 'package:huazhu/features/arrangement/schedule_view.dart';
import 'package:huazhu/features/calendar/calendar_page.dart';
import 'package:huazhu/features/calendar/diary_models.dart';
import 'package:huazhu/features/calendar/diary_page.dart';
import 'package:huazhu/features/calendar/diary_storage.dart'
    show DiaryEditDraft;
import 'package:huazhu/features/calendar/local_calendar.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryDiary extends DiaryStorage {
  final _entries = <String, Map<String, DiaryEntry>>{};

  @override
  Future<Map<String, DiaryEntry>> readAll(String account) async => {
    ...?_entries[account],
  };

  @override
  Future<void> save(String account, DiaryEntry entry) async {
    final entries = _entries.putIfAbsent(account, () => {});
    if (entry.isEmpty) {
      entries.remove(entry.date);
    } else {
      entries[entry.date] = DiaryEntry.fromJson(entry.toJson());
    }
  }

  @override
  Future<void> setTitle(String account, String date, String title) {
    final day = diaryDate(date);
    return updateEntry(
      account,
      day,
      (entry) => (entry ?? DiaryEntry.empty(day)).withOuterTitle(title),
    );
  }

  @override
  Future<DiaryEditDraft?> readDraft(String account, DateTime date) async =>
      null;

  @override
  Future<double> readRenderScale(String account) async => 1;
}

Future<void> _show(WidgetTester t, Widget page, {bool phone = false}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = phone ? const Size(390, 844) : const Size(1440, 1000);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: (phone ? EcjtuTheme.dark : EcjtuTheme.light).copyWith(
        platform: phone ? TargetPlatform.android : TargetPlatform.windows,
      ),
      home: Scaffold(body: page),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Finder _field(String hint) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == hint,
);

Widget _calendar(
  DateTime date,
  DiaryStorage storage, {
  GlobalKey<LocalCalendarState>? key,
  ValueChanged<bool>? visibility,
}) => StatefulBuilder(
  builder: (context, update) => LocalCalendar(
    key: key,
    viewedDate: date,
    onDateChanged: (value) => update(() => date = value),
    diaryStorage: storage,
    onDiaryVisibilityChanged: visibility,
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('一周的日历课程按档案、星期和节次对应排课', () {
    for (final index in [1, 2]) {
      final schedule = DemoAccounts.arrangement(index).schedules;
      for (var offset = 0; offset < 7; offset++) {
        final day = DateTime(2026, 10, 5 + offset, 23, 59);
        final data = DemoAccounts.calendar(index, day);
        expect(data.date, diaryDateKey(day));
        expect(data.teachingWeek, 6);
        expect(data.weekday, day.weekday);
        expect(data.courses, hasLength(offset < 5 ? 2 : 0));
        final rows = schedule.where((row) => row.weekday == day.weekday);
        expect(
          data.courses.map(
            (c) => (
              c.courseName,
              c.sectionStart,
              c.sectionEnd,
              c.teacher,
              c.classroom,
              c.teachingClass,
              c.weeks.join(','),
            ),
          ),
          rows.map(
            (r) => (
              r.courseName,
              r.sectionStart,
              r.sectionEnd,
              r.teacher,
              r.classroom,
              r.smallClassFull,
              r.weeks.join(','),
            ),
          ),
        );
      }
    }
  });

  testWidgets('日程表切换星期、课程字段和完整课表', (t) async {
    final modes = <bool>[];
    final hours = <bool>[];
    await _show(
      t,
      LocalArrangement(
        initialFullSchedule: false,
        onScheduleViewChanged: modes.add,
        onShowHoursChanged: hours.add,
      ),
    );
    await _tap(t, find.text('一'));
    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.text('计算机网络'), findsOneWidget);
    expect(find.textContaining('教31-102'), findsNWidgets(2));
    expect(find.textContaining('48学时'), findsNothing);
    await _tap(t, find.text('学时'));
    expect(hours, [true]);
    expect(find.textContaining('48学时'), findsNWidgets(2));
    await _tap(t, find.text('二'));
    expect(find.text('数据库原理'), findsNothing);
    expect(find.text('操作系统'), findsOneWidget);
    await _tap(t, find.text('日'));
    expect(find.text('操作系统'), findsNothing);
    expect(t.widget<ScheduleView>(find.byType(ScheduleView)).day, 6);
    await _tap(t, find.text('完整课表'));
    expect(find.text('星期日'), findsOneWidget);
    expect(find.text('数据库原理'), findsWidgets);
    expect(find.byKey(const ValueKey('full-schedule-row-5')), findsOneWidget);
    await _tap(t, find.text('日程表'));
    expect(modes, [true, false]);
    expect(find.text('星期日'), findsNothing);
  });

  testWidgets('手机课表按周次过滤，末周仍显示课程', (t) async {
    await _show(
      t,
      const LocalArrangement(currentWeek: 17, initialFullSchedule: false),
      phone: true,
    );
    await _tap(t, find.text('一'));
    expect(find.text('数据库原理'), findsNothing);
    expect(find.text('计算机网络'), findsNothing);
    await _tap(t, find.text('第 17 周'));
    await _tap(t, find.text('第 16 周').last);
    expect(t.widget<ScheduleView>(find.byType(ScheduleView)).week, 16);
    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.text('计算机网络'), findsOneWidget);
  });

  testWidgets('考试与补考独立，切换考试来源更新座位显示', (t) async {
    final sections = <ArrangementSection>[];
    await _show(
      t,
      LocalArrangement(
        initialSection: ArrangementSection.exams,
        onSectionChanged: sections.add,
      ),
    );
    expect(find.text('数据结构'), findsOneWidget);
    expect(find.text('数据库原理'), findsNothing);
    expect(find.textContaining('座位号：12'), findsOneWidget);
    await _tap(t, find.text('微信端'));
    expect(find.textContaining('座位号：12'), findsNothing);
    expect(find.text('数据结构'), findsOneWidget);
    await _tap(t, find.text('补考安排'));
    expect(find.text('数据结构'), findsNothing);
    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.textContaining('座位号：13'), findsOneWidget);
    await _tap(t, find.text('实验安排'));
    expect(find.text('排序算法'), findsOneWidget);
    expect(find.text('单元测试'), findsOneWidget);
    expect(sections, [
      ArrangementSection.retakes,
      ArrangementSection.experiments,
    ]);
  });

  testWidgets('桌面日历按日期合并考试并在周末清空，返回后恢复', (t) async {
    await _show(t, _calendar(DateTime(2026, 10, 2, 10), _MemoryDiary()));
    CalendarPage page() => t.widget<CalendarPage>(find.byType(CalendarPage));
    expect(page().viewedDate, DateTime(2026, 10, 2));
    expect(page().localExams, hasLength(3));
    for (final (section, course) in [(3, '数据结构'), (7, '数据库原理'), (9, '计算机网络')]) {
      expect(
        find.byKey(ValueKey('calendar-period-$section-$course')),
        findsOneWidget,
      );
    }
    expect(find.text('数据结构(考试)'), findsOneWidget);
    expect(find.text('数据库原理(补考)'), findsOneWidget);
    expect(find.textContaining('座位 13'), findsOneWidget);
    expect(find.text('程序设计'), findsOneWidget);
    await _tap(t, find.text('明天  →'));
    expect(page().viewedDate, DateTime(2026, 10, 3));
    expect(page().localExams, isEmpty);
    expect(find.text('今天好像没课哦'), findsOneWidget);
    expect(find.text('数据库原理(补考)'), findsNothing);
    await _tap(t, find.text('←  昨天'));
    expect(find.text('数据结构(考试)'), findsOneWidget);
    expect(find.text('今天好像没课哦'), findsNothing);
  });

  testWidgets('手机今日笺写入后立即打开日记，编辑、阅读并返回', (t) async {
    final storage = _MemoryDiary();
    final key = GlobalKey<LocalCalendarState>();
    final events = <bool>[];
    final day = DateTime(2026, 10, 5);
    await _show(
      t,
      _calendar(day, storage, key: key, visibility: events.add),
      phone: true,
    );
    final note = _field('给今天留点什么吧');
    await t.enterText(note, '周一随记');
    await t.tap(find.byTooltip('打开日记'));
    await t.pumpAndSettle();
    expect(events, [true]);
    expect(find.byType(DiaryPage), findsOneWidget);
    final title = _field('给今天起个名字');
    expect(t.widget<TextField>(title).controller!.text, '周一随记');
    await t.enterText(title, '复习计划');
    const body = '## 数据结构\n\n整理二叉树遍历笔记';
    await t.enterText(_field('写下今天的故事'), body);
    await t.pump(const Duration(milliseconds: 600));
    await _tap(t, find.text('阅读'));
    expect(t.widget<DiaryBody>(find.byType(DiaryBody)).body, body);
    expect(await key.currentState!.back(), isTrue);
    await t.pumpAndSettle();
    expect(events, [true, false]);
    expect(t.widget<TextField>(note).controller!.text, '复习计划');
    expect((await storage.readEntry('local-1', day)).body, body);
    expect(await storage.readAll('local-2'), isEmpty);
    expect(await key.currentState!.back(), isFalse);
  });

  testWidgets('按学期查看成绩、重算加权绩点并检索课程', (t) async {
    final terms = <String>[];
    await _show(
      t,
      LocalArrangement(
        page: AcademicPage.scores,
        onSelectedScoreTermChanged: terms.add,
      ),
    );
    expect(find.text('总绩点'), findsOneWidget);
    await _tap(t, find.text('2025.2').first);
    expect(terms, ['2025.2']);
    expect(find.text('3 门'), findsWidgets);
    expect(find.text('79 · 4 学分'), findsOneWidget);
    expect(find.text('3.17'), findsWidgets);
    final scoreRow = find
        .ancestor(of: find.text('79 · 4 学分'), matching: find.byType(Row))
        .first;
    await _tap(
      t,
      find
          .descendant(of: scoreRow, matching: find.byType(GestureDetector))
          .last,
    );
    expect(find.text('3.35'), findsWidgets);
    await _tap(t, find.byTooltip('搜索课程'));
    await t.enterText(_field('搜索课程'), '结构');
    await t.pumpAndSettle();
    expect(find.text('1 门'), findsOneWidget);
    final details = find.byKey(const ValueKey('course-details-reveal'));
    expect(
      find.descendant(of: details, matching: find.text('数据结构')),
      findsOneWidget,
    );
    expect(find.text('82 · 3 学分'), findsOneWidget);
    expect(find.text('79 · 4 学分'), findsNothing);
    await _tap(t, find.byTooltip('关闭搜索'));
    expect(find.text('79 · 4 学分'), findsOneWidget);
  });

  testWidgets('切换日期立即保存今日笺，切换档案后课程与日记同步隔离', (t) async {
    final storage = _MemoryDiary();
    final profile = ValueNotifier(1);
    addTearDown(profile.dispose);
    var date = DateTime(2026, 10, 5);
    await _show(
      t,
      ValueListenableBuilder<int>(
        valueListenable: profile,
        builder: (context, index, _) => StatefulBuilder(
          builder: (context, update) => LocalCalendar(
            accountIndex: index,
            viewedDate: date,
            onDateChanged: (value) => update(() => date = value),
            diaryStorage: storage,
          ),
        ),
      ),
    );
    final field = _field('给今天留点什么吧');
    String title() => t.widget<TextField>(field).controller!.text;
    await t.enterText(field, '整理实验记录');
    await t.tap(find.text('明天  →'));
    await t.pumpAndSettle();
    expect(date, DateTime(2026, 10, 6));
    expect(title(), isEmpty);
    await _tap(t, find.text('←  昨天'));
    expect(title(), '整理实验记录');
    expect(find.textContaining('教31-102'), findsNWidgets(2));
    profile.value = 2;
    await t.pumpAndSettle();
    expect(title(), isEmpty);
    expect(find.textContaining('教32-102'), findsNWidgets(2));
    expect(find.textContaining('教31-102'), findsNothing);
    await t.enterText(field, '复习操作系统');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    expect((await storage.readEntry('local-2', date)).title, '复习操作系统');
    profile.value = 1;
    await t.pumpAndSettle();
    expect(title(), '整理实验记录');
  });
}
