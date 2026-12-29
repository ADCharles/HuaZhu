part of '../academics.dart';

const _buildings = ['松影楼', '星野楼', '澄光楼'];

class _Room {
  const _Room(this.building, this.number);
  final String building;
  final int number;
  String get name => '$building $number';
  int get seats => [40, 64, 96][number % 10 - 1];
  String get type => building == '澄光楼'
      ? '计算机教室'
      : seats > 80
      ? '阶梯教室'
      : '多媒体教室';

  bool free(String term, int week, int day, int slot) {
    if (_courses.any(
      (c) =>
          c.room == name &&
          c.term == term &&
          c.runs(week) &&
          c.sessions.contains((day: day, slot: slot)),
    )) {
      return false;
    }
    if (_events.any(
      (e) => e.room == name && e.term == term && e.week == week && e.day == day && e.slot == slot,
    )) {
      return false;
    }
    final rotation =
        _buildings.indexOf(building) * 3 +
        number +
        number ~/ 100 +
        _terms.indexOf(term) +
        week +
        day * 2;
    return (rotation + slot * 2) % 7 >= 2;
  }
}

final _rooms = [
  for (final building in _buildings)
    for (var floor = 1; floor <= 3; floor++)
      for (var i = 1; i <= 3; i++) _Room(building, floor * 100 + i),
];

class _Rooms extends StatefulWidget {
  const _Rooms();

  @override
  State<_Rooms> createState() => _RoomsState();
}

class _RoomsState extends State<_Rooms> {
  String _term = _terms.first, _building = '全部楼栋';
  int _week = _currentWeek, _day = 1, _minimum = 0;
  int _part = 0, _range = 0;

  void _show(BuildContext context, _Room room) {
    _dialog(
      context,
      room.name,
      _column([
        _heading(
          context,
          '${_monthDay(_date(_term, _week, _day))} ${_weekday(_day)}',
          '${room.seats} 座',
        ),
        for (var slot = 0; slot < _times.length; slot++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text('${_period(slot)} 节  ${_timeRange(slot)}'),
                if (room.free(_term, _week, _day, slot))
                  Text('空闲', style: _bold.copyWith(fontSize: 14, color: context.accent))
                else
                  Text('占用', style: _secondary(context)),
              ],
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = _part * 2;
    final labels = [
      '${_period(first)} 节',
      '${_period(first + 1)} 节',
      '${first * 2 + 1}–${first * 2 + 4} 节',
    ];
    final slots = _range == 2 ? [first, first + 1] : [first + _range];
    final available = _rooms
        .where(
          (room) =>
              (_building == '全部楼栋' || _building == room.building) &&
              room.seats >= _minimum &&
              slots.every((s) => room.free(_term, _week, _day, s)),
        )
        .toList();
    return _column([
      _bar([
        _termPicker(context, _term, (v) => setState(() => _term = v), all: false),
        _weekPicker(context, _week, (v) => setState(() => _week = v)),
        _pick(
          context,
          '星期',
          _day,
          const [1, 2, 3, 4, 5, 6, 7],
          (v) => setState(() => _day = v),
          label: _weekday,
        ),
        _pick(context, '教学楼', _building, const [
          '全部楼栋',
          ..._buildings,
        ], (v) => setState(() => _building = v)),
        _pick(
          context,
          '座位数',
          _minimum,
          const [0, 60, 90],
          (v) => setState(() => _minimum = v),
          label: (v) => v == 0 ? '不限座位数' : '至少 $v 座',
        ),
      ]),
      _gap,
      _segments(context, const ['上午', '下午', '晚上'], _part, (v) => setState(() => _part = v)),
      const SizedBox(height: 8),
      _segments(context, labels, _range, (v) => setState(() => _range = v)),
      _gap,
      _heading(
        context,
        '${_monthDay(_date(_term, _week, _day))}  ${labels[_range]}',
        '${available.length} 间空闲',
      ),
      _gap,
      if (available.isEmpty) _empty(context, '没有符合条件的教室'),
      _grid(
        [
          for (final room in available)
            _tile(
              context,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                child: _column([
                  Text(room.name, style: _bold),
                  const SizedBox(height: 5),
                  Text('${room.type} · ${room.seats} 座', style: _secondary(context)),
                ]),
              ),
              onTap: () => _show(context, room),
            ),
        ],
        minWidth: 145,
        maxColumns: 5,
      ),
    ]);
  }
}

enum _Tool {
  plan('培养方案', Icons.menu_book_outlined),
  rooms('空教室', Icons.grid_view_rounded),
  credits('学分统计', Icons.badge_outlined),
  sections('小班序号查询', Icons.groups_outlined),
  teachers('教师课表', Icons.calendar_month_outlined),
  teaching('教师授课情况', Icons.person_search_outlined),
  timetable('班级课表', Icons.view_week_outlined),
  guide('学生手册', Icons.auto_stories_outlined),
  assessment('快速评教', Icons.fact_check_outlined);

  const _Tool(this.name, this.icon);
  final String name;
  final IconData icon;
}

class _Tools extends StatefulWidget {
  const _Tools();

  @override
  State<_Tools> createState() => _ToolsState();
}

class _ToolsState extends State<_Tools> {
  String _query = '';
  final _ratings = <_Course, int>{};

  @override
  Widget build(BuildContext context) {
    final tools = _Tool.values.where((t) => t.name.contains(_query));
    return _column([
      Align(
        alignment: Alignment.centerLeft,
        child: _Search((v) => setState(() => _query = v), hint: '搜索工具'),
      ),
      _gap,
      if (tools.isEmpty) _empty(context, '未找到相关工具'),
      _grid(
        [
          for (final tool in tools)
            _tile(
              context,
              Container(
                constraints: const BoxConstraints(minHeight: 90),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(tool.icon, color: context.accent, size: 28),
                    const SizedBox(height: 7),
                    Text(
                      tool.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              onTap: () {
                final body = switch (tool) {
                  _Tool.rooms => const _Rooms(),
                  _Tool.credits => const _Credits(),
                  _Tool.guide => const _Handbook(),
                  _Tool.assessment => _Ratings(_ratings),
                  _ => _Lookup(tool),
                };
                _dialog(context, tool.name, body, width: 760);
              },
            ),
        ],
        minWidth: 100,
        maxColumns: 5,
      ),
    ]);
  }
}

class _Lookup extends StatefulWidget {
  const _Lookup(this.tool);
  final _Tool tool;

  @override
  State<_Lookup> createState() => _LookupState();
}

class _LookupState extends State<_Lookup> {
  late String _term = _timetable ? _terms.first : _allTerms;
  String _query = '';
  int _week = _currentWeek;
  String _teacher = _courses.first.teacher;

  bool get _timetable => widget.tool == _Tool.teachers || widget.tool == _Tool.timetable;

  @override
  Widget build(BuildContext context) {
    final tool = widget.tool;
    final byTeacher = tool == _Tool.teachers || tool == _Tool.teaching;
    final teachers = _courses
        .where((c) => _term == _allTerms || _term == c.term)
        .map((c) => c.teacher)
        .toSet();
    final teacher = teachers.contains(_teacher) ? _teacher : teachers.first;
    final courses = _courses
        .where((c) => c.matches(_term, _query) && (!byTeacher || teacher == c.teacher))
        .toList();
    return _column([
      _bar([
        _termPicker(context, _term, (v) => setState(() => _term = v), all: !_timetable),
        if (_timetable) _weekPicker(context, _week, (v) => setState(() => _week = v), all: true),
        if (byTeacher)
          _pick(context, '任课教师', teacher, teachers, (v) => setState(() => _teacher = v)),
        if (!_timetable) _Search((v) => setState(() => _query = v)),
      ]),
      _gap,
      if (_timetable)
        _timetableList(context, courses)
      else if (courses.isEmpty)
        _empty(context, '未找到相关课程')
      else if (tool == _Tool.plan) ...[
        for (final area in _Area.values)
          if (courses.any((c) => c.area == area)) ...[
            _heading(context, area.title, '要求 ${area.requiredCredits} 学分'),
            for (final c in courses.where((c) => c.area == area))
              _courseLine(context, c, '${c.term} · ${c.hours} 学时 · ${c.passed ? '已修' : '在修'}'),
          ],
      ] else if (tool == _Tool.sections) ...[
        for (final c in courses) _courseLine(context, c, c.group, trailing: c.term),
      ] else ...[
        _heading(context, teacher, '${courses.length} 门课程'),
        for (final c in courses) _courseLine(context, c, '${c.term} · ${c.room} · ${c.hours} 学时'),
      ],
    ]);
  }

  Widget _timetableList(BuildContext context, List<_Course> courses) {
    final lessons = _lessons(_term, _week).where((item) => courses.contains(item.$1)).toList()
      ..sort((a, b) => a.$2.slot.compareTo(b.$2.slot));
    if (lessons.isEmpty) return _empty(context, '本周没有课程');
    return _column([
      for (var day = 1; day <= 7; day++)
        if (lessons.any((entry) => entry.$2.day == day)) ...[
          _heading(context, _weekday(day), widget.tool == _Tool.timetable ? '星帆班' : ''),
          for (final (course, session) in lessons)
            if (session.day == day)
              _courseLine(context, course, course.detail, trailing: '${_period(session.slot)} 节'),
        ],
    ]);
  }
}

class _Handbook extends StatefulWidget {
  const _Handbook();
  @override
  State<_Handbook> createState() => _HandbookState();
}

class _HandbookState extends State<_Handbook> {
  static const _entries = {
    '教学周与节次': '每周从星期一开始计算。单周课在第 1、3、5 等周上课，双周课在第 2、4、6 等周上课。短学段课程以课表中的起止周为准。',
    '课程考核': '课程总评由平时成绩和期末成绩组成，分别占 40% 和 60%。总评达到 60 分即可获得课程学分。',
    '绩点与加权平均': '60 分对应 1.0 绩点，每增加 1 分，绩点增加 0.1，满分为 5.0。未及格课程的绩点为 0。将各门课程的学分与绩点相乘后相加，再除以总学分，即为平均绩点。',
    '补考与学分': '补考通过后，按补考成绩计算课程绩点。同一门课的学分只计一次。',
    '实验课准备': '课前阅读实验任务，确认分组、地点和设备清单。实验结束后整理原始记录，按小组分工归还器材。',
    '自习教室使用': '自习前请核对教室的空闲节次。下一个时段有教学安排时，请提前整理好个人物品，给上课的同学留出准备时间。',
  };
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final entries = _entries.entries.where((e) => '${e.key}${e.value}'.contains(_query));
    return _column([
      _Search((v) => setState(() => _query = v), hint: '搜索手册'),
      _gap,
      if (entries.isEmpty) _empty(context, '未找到相关条目'),
      for (final e in entries)
        ExpansionTile(
          key: ValueKey(e.key),
          tilePadding: const EdgeInsets.symmetric(horizontal: 4),
          childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
          title: Text(e.key, style: _bold),
          children: [Text(e.value, style: const TextStyle(height: 1.7))],
        ),
    ]);
  }
}

class _Ratings extends StatefulWidget {
  const _Ratings(this.ratings);
  final Map<_Course, int> ratings;

  @override
  State<_Ratings> createState() => _RatingsState();
}

class _RatingsState extends State<_Ratings> {
  int _filter = 0;

  @override
  Widget build(BuildContext context) {
    final courses = _courses.where(
      (c) =>
          c.term == _terms.first &&
          (_filter == 0 || widget.ratings.containsKey(c) == (_filter == 2)),
    );
    return _column([
      _segments(context, const ['全部课程', '待评价', '已评价'], _filter, (v) => setState(() => _filter = v)),
      if (courses.isEmpty) _empty(context, _filter == 1 ? '已完成全部评价' : '暂无评价'),
      for (final c in courses) ...[
        _heading(context, c.name, c.teacher),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (int score = 1; score <= 5; score++)
              IconButton(
                tooltip: '$score 星',
                onPressed: () => setState(() {
                  if (widget.ratings[c] == score) {
                    widget.ratings.remove(c);
                  } else {
                    widget.ratings[c] = score;
                  }
                }),
                color: context.accent,
                icon: Icon(
                  score <= (widget.ratings[c] ?? 0)
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                ),
              ),
          ],
        ),
      ],
    ]);
  }
}
