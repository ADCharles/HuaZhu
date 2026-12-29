import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/academics.dart';

const pages = ['课程表', '考试安排', '补考安排', '实验安排', '成绩查询', '学分统计', '绩点规划', '空闲教室', '教务工具'];

Future<void> open(
  WidgetTester t,
  String page, {
  double width = 360,
  double height = 720,
  double scale = 1,
  bool dark = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, height);
  await t.pumpWidget(
    MaterialApp(
      themeAnimationDuration: Duration.zero,
      theme: ThemeData(
        useMaterial3: true,
        platform: width > 720 ? TargetPlatform.windows : TargetPlatform.android,
        brightness: dark ? Brightness.dark : Brightness.light,
      ),
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, height), textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: Column(
            children: [
              const SizedBox(height: 53),
              Expanded(child: AcademicView(page: page)),
            ],
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull, reason: page);
}

Future<void> hit(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> tap(WidgetTester t, String label) => hit(t, find.text(label).first);

Future<void> choose(WidgetTester t, String current, String value) async {
  await tap(t, current);
  await hit(t, find.text(value).last);
}

Future<void> closeDialog(WidgetTester t) => hit(t, find.byTooltip('关闭').last);

void main() {
  testWidgets('日程、周次、完整课表与课程详情共用排课', (t) async {
    await open(t, '课程表');
    expect(find.text('数字电路实验'), findsOneWidget);
    await tap(t, '查看详情');
    expect(find.text('上课时间'), findsOneWidget);
    expect(find.textContaining('08:10–09:45'), findsOneWidget);
    await closeDialog(t);
    await choose(t, '第 9 周', '第 8 周');
    expect(find.text('科技写作'), findsOneWidget);
    expect(find.text('数字电路实验'), findsNothing);
    await tap(t, '四');
    expect(find.text('程序设计实践'), findsOneWidget);
    await tap(t, '完整课表');
    await choose(t, '第 8 周', '全部周次');
    expect(find.text('光影与构图'), findsOneWidget);
    expect(find.text('科技写作'), findsOneWidget);
    await tap(t, '日程表');
    expect(find.text('第 8 周'), findsOneWidget);
    await tap(t, '日');
    expect(find.text('这天没有课'), findsOneWidget);
  });

  testWidgets('考试搜索、补考按学期筛选、实验进度', (t) async {
    await open(t, '考试安排', width: 320);
    await t.enterText(find.byType(TextField), '数据结构');
    await t.pumpAndSettle();
    expect(find.text('1 场考试'), findsOneWidget);
    await hit(t, find.widgetWithText(InkWell, '数据结构').last);
    expect(find.text('座位号'), findsOneWidget);
    await closeDialog(t);
    await hit(t, find.byTooltip('清空搜索'));
    expect(find.text('4 场考试'), findsOneWidget);
    await open(t, '补考安排');
    expect(find.text('线性代数'), findsOneWidget);
    await choose(t, '全部学期', '2025.2');
    expect(find.text('没有符合条件的补考'), findsOneWidget);
    await open(t, '实验安排');
    await choose(t, '全部实验', '待完成');
    final initial = find.text('标为完成').evaluate().length;
    expect(initial, greaterThan(0));
    await tap(t, '标为完成');
    expect(find.text('标为完成'), findsNWidgets(initial - 1));
  });

  testWidgets('成绩重算、检索与明细，学分分类与在修清单', (t) async {
    await open(t, '成绩查询', width: 1024, height: 860);
    await tap(t, '2026.2');
    expect(find.byType(Checkbox), findsNWidgets(2));
    expect(find.text('3.95'), findsWidgets);
    await hit(t, find.byType(Checkbox).first);
    expect(find.text('3.95'), findsNothing);
    expect(find.text('3.70'), findsWidgets);
    await tap(t, '恢复全选');
    await tap(t, '总绩点');
    await t.enterText(find.byType(TextField), '线性代数');
    await t.pumpAndSettle();
    expect(find.byType(Checkbox), findsOneWidget);
    await tap(t, '成绩详情');
    expect(find.text('补考成绩'), findsOneWidget);
    expect(find.text('75 分'), findsOneWidget);
    await open(t, '学分统计');
    await tap(t, '在修');
    await tap(t, '专业必修');
    expect(find.text('数据结构'), findsOneWidget);
    expect(find.text('大学英语（三）'), findsNothing);
  });

  testWidgets('绩点目标、等级估分及重置', (t) async {
    await open(t, '绩点规划', height: 880);
    await t.drag(find.byType(Slider).first, const Offset(320, 0));
    await t.pumpAndSettle();
    expect(find.text('暂不可达'), findsOneWidget);
    await choose(t, '分数', '等级');
    await choose(t, '良好', '优秀');
    expect(find.textContaining('绩点 4.50'), findsOneWidget);
    await tap(t, '重置');
    expect(find.text('优秀'), findsNothing);
    expect(find.textContaining('目标总绩点  3.60'), findsOneWidget);
  });

  testWidgets('教室筛选会排除课表占用和考试占用', (t) async {
    await open(t, '空闲教室');
    expect(find.text('松影楼 201'), findsNothing);
    await choose(t, '全部楼栋', '松影楼');
    await choose(t, '第 9 周', '第 17 周');
    expect(find.text('松影楼 102'), findsNothing);
    await tap(t, '下午');
    await tap(t, '5–8 节');
    expect(find.textContaining('星野楼'), findsNothing);
    await tap(t, '松影楼 202');
    expect(find.text('占用'), findsWidgets);
  });

  testWidgets('工具目录的九项内容均可打开，评教可筛选', (t) async {
    await open(t, '教务工具', width: 320, height: 620, dark: true);
    for (final (name, item) in [
      ('培养方案', '通识必修'),
      ('空教室', '全部楼栋'),
      ('学分统计', '毕业学分'),
      ('小班序号查询', '星帆班 · 小班序号 101'),
      ('教师课表', '数据结构'),
      ('教师授课情况', '数据结构'),
      ('班级课表', '星期一'),
      ('学生手册', '课程考核'),
      ('快速评教', '待评价'),
    ]) {
      await tap(t, name);
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text(item)),
        findsWidgets,
        reason: name,
      );
      if (name == '快速评教') {
        await hit(t, find.byTooltip('4 星').first);
        await tap(t, '已评价');
        expect(find.byIcon(Icons.star_rounded), findsNWidgets(4));
      }
      await closeDialog(t);
    }
    await t.enterText(find.byType(TextField), '教师');
    await t.pumpAndSettle();
    expect(find.text('教师课表'), findsOneWidget);
    expect(find.text('班级课表'), findsNothing);
  });

  test('2026.2 date range, weekdays, week parity and course details', () {
    final start = DateTime.utc(2026, 9, 7);
    expect(coursesOn(DateTime(2026, 9, 6, 23, 59)), isEmpty);
    expect(coursesOn(DateTime(2027, 1, 11)), isEmpty);
    expect(coursesOn(DateTime(2026, 3, 2)), isEmpty);
    expect(coursesOn(start).map((c) => c.courseName), ['数据结构', '大学英语（三）', '数字电路实验', '科技写作']);
    expect(coursesOn(DateTime(2026, 9, 14)).map((c) => c.courseName), ['数据结构', '大学英语（三）', '科技写作']);
    expect(coursesOn(DateTime(2026, 9, 17)).map((c) => c.courseName), ['数据结构', '程序设计实践']);
    expect(coursesOn(DateTime(2026, 11, 2)).last.courseName, '光影与构图');
    expect(coursesOn(DateTime(2026, 12, 30)).first.courseName, '创意编程课程设计');
    expect(coursesOn(DateTime(2027, 1, 4)), isNotEmpty);
    final titles = <String>{};
    for (int i = 0; i < 126; i++) {
      final date = start.add(Duration(days: i));
      final day = coursesOn(date);
      final local = coursesOn(DateTime(date.year, date.month, date.day, 23, 59));
      expect(day.map((c) => c.courseName), local.map((c) => c.courseName));
      var last = 0;
      var end = '';
      for (final c in day) {
        titles.add(c.courseName);
        expect(c.weekday, date.weekday);
        expect(c.weeks, contains(i ~/ 7 + 1));
        expect(c.eventStart, matches(RegExp(r'^([01]\d|2[0-3]):[0-5]\d$')));
        expect(c.eventEnd, matches(RegExp(r'^([01]\d|2[0-3]):[0-5]\d$')));
        expect(c.eventStart.compareTo(end), isPositive);
        expect(c.eventEnd.compareTo(c.eventStart), isPositive);
        expect(c.sectionStart, greaterThan(last));
        expect(c.sectionEnd, c.sectionStart + 1);
        expect(c.teacher, isNotEmpty);
        expect(c.classroom, isNotEmpty);
        expect(c.teachingClass, contains('小班序号'));
        last = c.sectionEnd;
        end = c.eventEnd;
      }
    }
    expect(titles.length, 13);
  });

  for (final (w, h, scale, dark) in [
    (320.0, 620.0, 1.0, false),
    (280.0, 480.0, 1.6, true),
    (610.0, 360.0, 1.25, false),
    (1240.0, 840.0, 1.0, true),
  ]) {
    testWidgets('all pages ${w}x$h scale $scale', (t) async {
      for (final page in pages) {
        await open(t, page, width: w, height: h, scale: scale, dark: dark);
        expect(find.byType(SingleChildScrollView), findsWidgets);
        if (page == '课程表') {
          await tap(t, '完整课表');
          expect(find.text('星期日'), findsOneWidget);
          await tap(t, '小班信息');
          await tap(t, '日程表');
          await tap(t, '学分');
        }
      }
    });
  }
}
