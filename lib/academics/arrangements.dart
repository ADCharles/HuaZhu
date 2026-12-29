part of '../academics.dart';

enum _Kind {
  exam('考试'),
  retake('补考'),
  lab('实验');

  const _Kind(this.label);
  final String label;
}

class _Event {
  const _Event(
    this.kind,
    this.course,
    this.term,
    this.week,
    this.day,
    this.slot,
    this.room, {
    this.project,
    this.seat = 0,
  });

  final _Kind kind;
  final _Course course;
  final String term, room;
  final String? project;
  final int week, day, slot, seat;

  DateTime get date => _date(term, week, day);
  String get name => project ?? course.name;
  String get time => _timeRange(slot);
  String get dateLabel => '${_monthDay(date)} ${_weekday(day)}';
}

Iterable<_Event> _arrangements() sync* {
  const experiments = {
    '数字电路实验': ['逻辑门特性测试', '组合逻辑电路设计', '时序电路与计数器', '数字时钟装调'],
    '程序设计实践': ['表达式求值', '最短路径搜索', '校园导览图设计', '索引与查找'],
    '物理实验': ['光的干涉', '测量介质的折射率', '示波器的使用', '电桥测电阻'],
    '电子工艺实训': ['基本焊接训练', '元件识别与检测', '音频放大器装配', '整机调试'],
  };
  for (final term in _terms) {
    var index = 0;
    for (final course in _courses.where((c) => c.term == term)) {
      if (course.examWeek case final week?) {
        yield _Event(
          _Kind.exam,
          course,
          term,
          week,
          1 + (index * 2) % 5,
          index.isEven ? 0 : 2,
          ['松影楼 102', '星野楼 201', '松影楼 303'][index % 3],
          seat: 7 + index * 4,
        );
        index++;
      }
      if (course.retake != null) {
        final next = _terms[_terms.indexOf(term) - 1];
        yield _Event(_Kind.retake, course, next, 2, 6, 1, '松影楼 202', seat: 16);
      }
      if (experiments[course.name] case final projects?) {
        for (int i = 0; i < projects.length; i++) {
          final week = 3 + 4 * i + (course.oddWeeks == false ? 1 : 0);
          yield _Event(
            _Kind.lab,
            course,
            term,
            week,
            course.first.day,
            course.first.slot,
            course.room,
            project: projects[i],
          );
        }
      }
    }
  }
}

final _events = _arrangements().toList();

class _Arrangements extends StatefulWidget {
  const _Arrangements(this.kind);
  final _Kind kind;

  @override
  State<_Arrangements> createState() => _ArrangementsState();
}

class _ArrangementsState extends State<_Arrangements> {
  String _term = _allTerms;
  String _query = '';
  String _status = '全部实验';
  final _done = {
    for (final e in _events)
      if (e.kind == _Kind.lab && (e.term != _terms.first || e.week < _currentWeek)) e,
  };

  bool get _lab => widget.kind == _Kind.lab;

  @override
  Widget build(BuildContext context) {
    final filtered =
        _events.where((e) {
          if (e.kind != widget.kind || (_term != _allTerms && e.term != _term)) return false;
          if (_lab && _status != '全部实验' && _done.contains(e) != (_status == '已完成')) return false;
          return '${e.name} ${e.course.name} ${e.course.teacher} ${e.room} ${e.dateLabel}'
              .toLowerCase()
              .contains(_query);
        }).toList()..sort((a, b) {
          final term = b.term.compareTo(a.term);
          if (term != 0) return term;
          if (_done.contains(a) != _done.contains(b)) return _done.contains(a) ? 1 : -1;
          final date = a.date.compareTo(b.date);
          return date != 0 ? date : a.slot.compareTo(b.slot);
        });
    final grouped = <String, List<_Event>>{};
    for (final event in filtered) {
      (grouped[event.term] ??= []).add(event);
    }
    return _column([
      _bar([
        _termPicker(context, _term, (v) => setState(() => _term = v)),
        if (_lab)
          _pick(context, '实验进度', _status, const [
            '全部实验',
            '待完成',
            '已完成',
          ], (v) => setState(() => _status = v)),
        _Search((v) => setState(() => _query = v), hint: _lab ? '搜索实验或课程' : '搜索课程或考场'),
      ]),
      if (filtered.isEmpty) _empty(context, '没有符合条件的${widget.kind.label}'),
      for (final group in grouped.entries) ...[
        _gap,
        _heading(
          context,
          group.key,
          '${group.value.length} ${_lab ? '项' : '场'}${widget.kind.label}',
        ),
        for (final event in group.value) _record(context, event),
      ],
    ]);
  }

  void _details(BuildContext context, _Event event) {
    final course = event.course;
    _dialog(
      context,
      event.name,
      _fields(context, {
        '课程名称': course.name,
        '学期': event.term,
        '日期': '${event.date.year}年${event.dateLabel}',
        '时间': event.time,
        '地点': event.room,
        if (_lab) '指导教师': course.teacher,
        if (!_lab) '座位号': '${event.seat}',
        '小班信息': course.group,
        '课程类别': course.area.title,
        if (event.kind == _Kind.retake) '原修学期': course.term,
      }),
    );
  }

  Widget _record(BuildContext context, _Event e) => LayoutBuilder(
    builder: (context, box) {
      final done = _done.contains(e);
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final narrow = box.maxWidth < 620 * scale;
      final stacked = box.maxWidth < 242 * scale;
      final course = e.course;
      final title = _bold.copyWith(fontSize: narrow ? 16 : 18);
      final date = Text(
        _lab ? '第${e.week}周' : _monthDay(e.date),
        textAlign: TextAlign.center,
        style: title.copyWith(color: done ? context.muted : context.accent),
      );
      final day = Text(
        _lab ? '${_weekday(e.day)}\n${_period(e.slot)} 节' : _weekday(e.day),
        textAlign: TextAlign.center,
        style: _secondary(context),
      );
      final info = [
        if (_lab) ...[
          e.room,
          e.time,
        ] else ...[
          '考试时间  ${e.time}',
          '考试地点  ${e.room}',
          '座位号  ${e.seat}',
          '小班序号  ${course.section}',
        ],
      ];
      final body = _column([
        Text(e.name, style: title),
        const SizedBox(height: 4),
        Text(
          _lab ? '${course.name} · ${course.area.title}' : '星帆班 · ${course.teacher}',
          style: _secondary(context),
        ),
        const SizedBox(height: 6),
        DefaultTextStyle.merge(
          style: TextStyle(
            fontSize: narrow ? 14 : 15,
            height: 1.45,
            fontWeight: FontWeight.w600,
            color: context.dark ? context.ink : const Color(0xFF294B62),
          ),
          child: Wrap(
            spacing: 18,
            runSpacing: 3,
            children: [
              for (final value in info)
                SizedBox(width: narrow ? double.infinity : null, child: Text(value)),
            ],
          ),
        ),
        const SizedBox(height: 4),
        if (_lab)
          _bar([
            Text('分组实验 · ${course.teacher}', style: _secondary(context)),
            _action(
              context,
              done ? '已完成' : '标为完成',
              () => setState(() {
                if (done) {
                  _done.remove(e);
                } else {
                  _done.add(e);
                }
              }),
            ),
          ])
        else
          Text('${course.area.title} · 第 ${e.week} 周', style: _secondary(context)),
      ]);

      return Material(
        color: done ? context.track : Colors.transparent,
        child: InkWell(
          onTap: () => _details(context, e),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: narrow ? 14 : 18),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: context.line)),
            ),
            child: stacked
                ? _column([
                    _bar([date, day]),
                    _gap,
                    body,
                  ])
                : Row(
                    children: [
                      SizedBox(
                        width: (narrow ? 82 : 98) * scale,
                        child: Column(children: [date, const SizedBox(height: 4), day]),
                      ),
                      SizedBox(width: narrow ? 10 : 18),
                      Expanded(child: body),
                    ],
                  ),
          ),
        ),
      );
    },
  );
}
