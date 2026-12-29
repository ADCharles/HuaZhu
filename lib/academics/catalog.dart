part of '../academics.dart';

const _terms = ['2026.2', '2026.1', '2025.2'];
const _allTerms = '全部学期';
const _teachingWeeks = 18;
const _currentWeek = 9;
const _days = ['一', '二', '三', '四', '五', '六', '日'];
const _times = [
  (start: '08:10', end: '09:45'),
  (start: '10:05', end: '11:40'),
  (start: '13:30', end: '15:05'),
  (start: '15:25', end: '17:00'),
  (start: '18:30', end: '20:05'),
  (start: '20:15', end: '21:50'),
];
String _timeRange(int slot) => '${_times[slot].start}–${_times[slot].end}';
final _starts = [DateTime.utc(2026, 9, 7), DateTime.utc(2026, 3, 2), DateTime.utc(2025, 9, 8)];

String _period(int slot) => '${slot * 2 + 1}–${slot * 2 + 2}';
String _number(num value) => value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
String _weekday(int day) => '星期${_days[day - 1]}';
DateTime _date(String term, int week, int day) =>
    _starts[_terms.indexOf(term)].add(Duration(days: (week - 1) * 7 + day - 1));
String _monthDay(DateTime date) => '${date.month}月${date.day}日';

enum _Area {
  foundation('通识必修', 36),
  core('专业必修', 54),
  option('专业选修', 20),
  practice('实践教学', 24),
  general('通识选修', 10);

  const _Area(this.title, this.requiredCredits);
  final String title;
  final int requiredCredits;
}

typedef _Slot = ({int day, int slot});

class _Course {
  const _Course(
    this.term,
    this.name,
    this.credits,
    this.area,
    this.teacher,
    this.room,
    this.day,
    this.slot, {
    this.second,
    this.start = 1,
    this.end = 16,
    this.oddWeeks,
    this.marks,
    this.retake,
    this.examWeek,
  });

  final String term, name, teacher, room;
  final double credits;
  final _Area area;
  final int day, slot;
  _Slot get first => (day: day, slot: slot);
  final _Slot? second;
  final int start, end;
  final bool? oddWeeks;
  final (int, int)? marks;
  final int? retake;
  final int? examWeek;

  List<_Slot> get sessions => [first, ?second];
  bool runs(int week) =>
      week == 0 || (week >= start && week <= end && (oddWeeks == null || oddWeeks == week.isOdd));
  String get weeks {
    final cycle = switch (oddWeeks) {
      true => '（单周）',
      false => '（双周）',
      null => '',
    };
    return '第 $start–$end 周$cycle';
  }

  String get section => '${day}0${slot + 1}';
  String get group => '星帆班 · 小班序号 $section';
  int get hours => sessions.length * 2 * teachingWeeks.length;
  List<int> get teachingWeeks => [
    for (var week = start; week <= end; week++)
      if (runs(week)) week,
  ];
  int? get initialMark => marks == null ? null : (marks!.$1 * .4 + marks!.$2 * .6).round();
  int? get grade => retake ?? initialMark;
  bool get passed => (grade ?? 0) >= 60;
  String get detail => '$room · $teacher · $weeks';

  bool matches(String termFilter, String search) =>
      (termFilter == _allTerms || term == termFilter) &&
      '$name $teacher $room $section'.toLowerCase().contains(search);
}

Iterable<(_Course, _Slot)> _lessons(String term, int week) sync* {
  for (final course in _courses) {
    if (course.term != term || !course.runs(week)) continue;
    for (final session in course.sessions) {
      yield (course, session);
    }
  }
}

const _courses = [
  _Course(
    '2026.2',
    '数据结构',
    4,
    _Area.core,
    '云老师',
    '松影楼 201',
    1,
    0,
    second: (day: 4, slot: 1),
    examWeek: 17,
  ),
  _Course('2026.2', '大学英语（三）', 2, _Area.foundation, '夏老师', '星野楼 302', 1, 1, examWeek: 17),
  _Course('2026.2', '数字电路实验', 1, _Area.practice, '方老师', '澄光楼 203', 1, 3, oddWeeks: true),
  _Course(
    '2026.2',
    '概率与统计',
    4,
    _Area.foundation,
    '江老师',
    '松影楼 301',
    2,
    1,
    second: (day: 5, slot: 0),
    examWeek: 18,
  ),
  _Course('2026.2', '交互设计基础', 2, _Area.option, '简老师', '星野楼 202', 2, 2),
  _Course(
    '2026.2',
    '计算机组成原理',
    4,
    _Area.core,
    '叶老师',
    '澄光楼 102',
    3,
    0,
    second: (day: 5, slot: 2),
    examWeek: 18,
  ),
  _Course('2026.2', '羽毛球', 1, _Area.foundation, '陶老师', '风铃馆 2 号场', 3, 3, start: 3, end: 18),
  _Course('2026.2', '程序设计实践', 1, _Area.practice, '云老师', '澄光楼 301', 4, 3, oddWeeks: false),
  _Course('2026.2', '光影与构图', 1, _Area.general, '池老师', '星野楼 103', 1, 4, start: 9),
  _Course(
    '2026.2',
    '创意编程课程设计',
    1,
    _Area.practice,
    '简老师',
    '澄光楼 201',
    1,
    2,
    second: (day: 3, slot: 1),
    start: 15,
    end: 18,
  ),
  _Course(
    '2026.2',
    '传感器综合实训',
    1,
    _Area.practice,
    '方老师',
    '澄光楼 303',
    2,
    3,
    second: (day: 4, slot: 0),
    start: 15,
    end: 18,
  ),
  _Course('2026.2', '科技写作', 1, _Area.general, '白老师', '星野楼 103', 1, 4, end: 8, marks: (95, 90)),
  _Course('2026.2', '设计思维工作坊', 1, _Area.practice, '简老师', '澄光楼 101', 6, 1, end: 8, marks: (90, 85)),

  _Course(
    '2026.1',
    '高等数学（二）',
    4,
    _Area.foundation,
    '江老师',
    '松影楼 201',
    1,
    0,
    second: (day: 3, slot: 1),
    marks: (88, 78),
    examWeek: 17,
  ),
  _Course(
    '2026.1',
    '面向对象程序设计',
    4,
    _Area.core,
    '云老师',
    '澄光楼 301',
    1,
    2,
    second: (day: 4, slot: 1),
    marks: (96, 91),
    examWeek: 17,
  ),
  _Course(
    '2026.1',
    '线性代数',
    2,
    _Area.foundation,
    '孟老师',
    '松影楼 302',
    2,
    0,
    marks: (68, 49),
    retake: 75,
    examWeek: 18,
  ),
  _Course(
    '2026.1',
    '大学英语（二）',
    2,
    _Area.foundation,
    '夏老师',
    '星野楼 302',
    2,
    3,
    marks: (88, 83),
    examWeek: 18,
  ),
  _Course(
    '2026.1',
    '大学物理',
    4,
    _Area.foundation,
    '方老师',
    '松影楼 203',
    3,
    0,
    second: (day: 5, slot: 1),
    marks: (86, 81),
    examWeek: 17,
  ),
  _Course(
    '2026.1',
    '物理实验',
    1,
    _Area.practice,
    '方老师',
    '澄光楼 203',
    4,
    2,
    oddWeeks: true,
    marks: (97, 92),
  ),
  _Course('2026.1', '信息可视化', 2, _Area.option, '简老师', '星野楼 202', 5, 2, marks: (91, 86)),
  _Course('2026.1', '音乐欣赏', 1, _Area.general, '池老师', '星野楼 103', 2, 4, end: 8, marks: (96, 91)),

  _Course(
    '2025.2',
    '高等数学（一）',
    4,
    _Area.foundation,
    '江老师',
    '松影楼 301',
    1,
    0,
    second: (day: 4, slot: 0),
    marks: (90, 80),
    examWeek: 17,
  ),
  _Course(
    '2025.2',
    '程序设计基础',
    4,
    _Area.core,
    '云老师',
    '澄光楼 302',
    1,
    1,
    second: (day: 3, slot: 2),
    marks: (92, 87),
    examWeek: 17,
  ),
  _Course(
    '2025.2',
    '大学英语（一）',
    2,
    _Area.foundation,
    '夏老师',
    '星野楼 302',
    2,
    1,
    marks: (86, 81),
    examWeek: 18,
  ),
  _Course('2025.2', '计算机导论', 2, _Area.core, '叶老师', '松影楼 203', 2, 3, marks: (95, 90), examWeek: 18),
  _Course(
    '2025.2',
    '离散数学',
    2,
    _Area.core,
    '孟老师',
    '松影楼 302',
    3,
    0,
    marks: (65, 50),
    retake: 72,
    examWeek: 17,
  ),
  _Course('2025.2', '工程制图', 2, _Area.option, '简老师', '星野楼 201', 4, 2, marks: (90, 85)),
  _Course(
    '2025.2',
    '电子工艺实训',
    1,
    _Area.practice,
    '方老师',
    '澄光楼 103',
    5,
    1,
    oddWeeks: false,
    marks: (96, 86),
  ),
  _Course('2025.2', '阅读与表达', 1, _Area.general, '白老师', '星野楼 103', 3, 4, end: 8, marks: (92, 87)),
];

final _completed = _courses.where((c) => c.grade != null).toList();
final _pending = _courses.where((c) => c.grade == null).toList();
double _credits(Iterable<_Course> records) => records.fold(0.0, (total, c) => total + c.credits);
double _gradePoint(int mark) => mark < 60 ? 0 : 1 + (mark - 60) * .1;

({double credits, double points, double gpa}) _summary(
  Iterable<_Course> records, [
  Map<_Course, int> estimates = const {},
]) {
  var credits = 0.0;
  var points = 0.0;
  for (final course in records) {
    final grade = course.grade ?? estimates[course];
    if (grade == null) continue;
    credits += course.credits;
    points += course.credits * _gradePoint(grade);
  }
  return (credits: credits, points: points, gpa: credits == 0 ? 0 : points / credits);
}
