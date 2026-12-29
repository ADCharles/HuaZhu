part of '../academics.dart';

class _Scores extends StatefulWidget {
  const _Scores();

  @override
  State<_Scores> createState() => _ScoresState();
}

class _ScoresState extends State<_Scores> {
  String _term = _allTerms;
  String _query = '';
  bool _detailed = false;
  final _excluded = <_Course>{};

  bool _inTerm(_Course c, String term) =>
      term == _allTerms ||
      term == c.term ||
      (term.endsWith('学年') && c.term.startsWith(term.substring(0, 4)));

  Widget _summaryCard(BuildContext context, String term) {
    final result = _summary(_completed.where((c) => _inTerm(c, term) && !_excluded.contains(c)));
    final selected = term == _term;
    return Semantics(
      selected: selected,
      button: true,
      child: _tile(
        context,
        Container(
          foregroundDecoration: selected
              ? BoxDecoration(
                  border: Border(left: BorderSide(color: context.accent, width: 4)),
                  borderRadius: _radius,
                )
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: _column([
            Text(term == _allTerms ? '总绩点' : term, style: _secondary(context)),
            const SizedBox(height: 5),
            Text(
              result.credits == 0 ? '—' : result.gpa.toStringAsFixed(2),
              style: _bold.copyWith(fontSize: 25, height: 1.15),
            ),
            const SizedBox(height: 4),
            Text('${_number(result.credits)} 学分', style: _secondary(context)),
          ]),
        ),
        selected: selected,
        onTap: () => setState(() => _term = term),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final records = _completed
        .where((c) => _inTerm(c, _term) && c.matches(_allTerms, _query))
        .toList();
    final years = _terms.map((term) => '${term.substring(0, 4)} 学年').toSet();
    return _column([
      _grid([
        for (final term in [_allTerms, ..._terms]) _summaryCard(context, term),
      ], minWidth: 124),
      _gap,
      _bar([
        _pick(context, '成绩范围', _term, [
          _allTerms,
          ...years,
          ..._terms,
        ], (v) => setState(() => _term = v)),
        _Search((v) => setState(() => _query = v)),
        _action(context, _detailed ? '收起详情' : '成绩详情', () => setState(() => _detailed = !_detailed)),
        if (_excluded.isNotEmpty) _action(context, '恢复全选', () => setState(_excluded.clear)),
      ]),
      _gap,
      _heading(
        context,
        '课程明细',
        '${records.length} 门 · ${records.where((c) => !_excluded.contains(c)).length} 门计入绩点',
      ),
      if (years.contains(_term)) ...[_gap, _summaryCard(context, _term)],
      if (records.isEmpty) _empty(context, '未找到相关课程'),
      LayoutBuilder(
        builder: (context, box) {
          final narrow = box.maxWidth < 640;
          final rows = [for (final c in records) _row(context, c, narrow)];
          return narrow
              ? _column(rows)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _grid(rows, minWidth: 310, maxColumns: 3),
                );
        },
      ),
    ]);
  }

  Map<String, String> _breakdown(_Course c) => {
    '平时成绩': '${c.marks!.$1} 分（40%）',
    '期末成绩': '${c.marks!.$2} 分（60%）',
    '总评成绩': '${c.initialMark} 分',
    if (c.retake != null) '补考成绩': '${c.retake} 分',
  };

  Widget _row(BuildContext context, _Course course, bool narrow) {
    final included = !_excluded.contains(course);
    final point = _gradePoint(course.grade!).toStringAsFixed(2);
    void show() => _dialog(
      context,
      course.name,
      _fields(context, {
        '学期': course.term,
        '课程类别': course.area.title,
        '任课教师': course.teacher,
        '学分': _number(course.credits),
        ..._breakdown(course),
        '课程绩点': point,
      }),
    );
    final content = Padding(
      padding: EdgeInsets.symmetric(horizontal: narrow ? 2 : 13, vertical: 13),
      child: _column([
        Row(
          children: [
            Expanded(
              child: _column([
                Text(
                  course.name,
                  style: _bold.copyWith(
                    fontSize: 15,
                    color: included ? context.ink : context.muted,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${course.retake == null ? '' : '补考 '}${course.grade} 分 · ${_number(course.credits)} 学分 · ${course.term}',
                  style: _secondary(context),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Text(
              point,
              semanticsLabel: '绩点 $point',
              style: _bold.copyWith(color: included ? context.ink : context.muted),
            ),
            Tooltip(
              message: '计入绩点',
              child: Checkbox(
                value: included,
                semanticLabel: '${course.name}计入绩点',
                onChanged: (value) => setState(() {
                  if (value == true) {
                    _excluded.remove(course);
                  } else {
                    _excluded.add(course);
                  }
                }),
              ),
            ),
          ],
        ),
        if (_detailed) ...[Divider(color: context.line), _fields(context, _breakdown(course))],
      ]),
    );
    if (!narrow) return _tile(context, content, onTap: show);
    return InkWell(
      onTap: show,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: context.line)),
        ),
        child: content,
      ),
    );
  }
}

class _Credits extends StatefulWidget {
  const _Credits();

  @override
  State<_Credits> createState() => _CreditsState();
}

class _CreditsState extends State<_Credits> {
  _Area? _area;
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final passed = _completed.where((c) => c.passed);
    final earned = _credits(passed);
    final required = _Area.values.fold(0, (sum, area) => sum + area.requiredCredits);
    final records = (_tab == 0 ? passed : _pending).where((c) => _area == null || c.area == _area);
    return _column([
      _heading(context, '毕业学分', '已获得 ${_number(earned)} / $required 学分'),
      _gap,
      LinearProgressIndicator(
        value: (earned / required).clamp(0.0, 1.0),
        minHeight: 8,
        borderRadius: _radius,
        color: context.accent,
        backgroundColor: context.track,
        semanticsLabel: '毕业学分完成比例',
      ),
      const SizedBox(height: 18),
      _line(context, const ['学分类型', '应完成', '已完成', '欠学分'], header: true),
      for (final a in _Area.values)
        _creditLine(context, a, _credits(passed.where((c) => c.area == a))),
      _line(context, ['合计', '$required', _number(earned), _number(required - earned)], total: true),
      const SizedBox(height: 20),
      _segments(context, const ['已获得', '在修'], _tab, (v) => setState(() => _tab = v)),
      _gap,
      _bar([
        _pick(
          context,
          '学分类型',
          _area?.title ?? '全部类别',
          ['全部类别', for (final a in _Area.values) a.title],
          (v) => setState(() => _area = _Area.values.where((a) => a.title == v).firstOrNull),
        ),
        Text('${records.length} 门 · ${_number(_credits(records))} 学分', style: _secondary(context)),
      ]),
      if (records.isEmpty) _empty(context, '该类别暂无课程'),
      for (final c in records) _courseLine(context, c, '${c.term} · ${c.area.title}'),
    ]);
  }

  Widget _creditLine(BuildContext context, _Area area, double done) => _line(context, [
    area.title,
    '${area.requiredCredits}',
    _number(done),
    _number(math.max(0, area.requiredCredits - done)),
  ], area: area);

  Widget _line(
    BuildContext context,
    List<String> values, {
    _Area? area,
    bool header = false,
    bool total = false,
  }) {
    final selected = area != null && area == _area;
    return Material(
      color: header
          ? context.track
          : selected
          ? context.highlight
          : Colors.transparent,
      child: InkWell(
        onTap: header ? null : () => setState(() => _area = selected ? null : area),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: context.line)),
          ),
          child: Row(
            children: [
              for (int i = 0; i < values.length; i++)
                Expanded(
                  flex: i == 0 ? 4 : 3,
                  child: Text(
                    values[i],
                    textAlign: i == 0 ? TextAlign.left : TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: header || total || selected ? FontWeight.w700 : FontWeight.w500,
                      color: !header && i == 2 ? context.accent : context.ink,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _courseLine(BuildContext context, _Course course, String subtitle, {String? trailing}) =>
    InkWell(
      onTap: () => _courseDetails(context, course),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: context.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: _column([
                Text(course.name, style: _bold.copyWith(fontSize: 15)),
                const SizedBox(height: 4),
                Text(subtitle, style: _secondary(context)),
              ]),
            ),
            const SizedBox(width: 10),
            Text(
              trailing ?? '${_number(course.credits)} 学分',
              style: TextStyle(color: context.accent, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );

class _Planner extends StatefulWidget {
  const _Planner();

  @override
  State<_Planner> createState() => _PlannerState();
}

class _PlannerState extends State<_Planner> {
  static const _levels = {55: '不及格', 65: '及格', 75: '中等', 85: '良好', 95: '优秀'};
  double _target = 3.60;
  final _estimates = {for (final c in _pending) c: 85};
  final _levelMode = <_Course>{};
  String _filter = '全部课程';

  void _reset() => setState(() {
    _target = 3.60;
    _levelMode.clear();
    _estimates.updateAll((c, value) => 85);
    _filter = '全部课程';
  });

  @override
  Widget build(BuildContext context) {
    final history = _summary(_completed);
    final projected = _summary(_courses, _estimates);
    final term = _summary(_courses.where((c) => c.term == _terms.first), _estimates);
    final remaining = _credits(_pending);
    final ceiling = _summary(_courses, {
      for (final c in _pending) c: _levelMode.contains(c) ? 95 : 100,
    }).gpa;
    final needed = math.max(0.0, (_target * projected.credits - history.points) / remaining);
    final possible = ceiling + 1e-9 >= _target;
    final met = projected.gpa + 1e-9 >= _target;
    final status = met
        ? '预计达标'
        : possible
        ? '可达目标'
        : '暂不可达';
    final categories = _pending.map((c) => c.area.title).toSet();
    final visible = _pending.where((c) => _filter == '全部课程' || c.area.title == _filter);
    return _column([
      _bar([
        Text('${_terms.first} 学期', style: _bold),
        Text('${_pending.length} 门待估 · ${_number(remaining)} 学分', style: _secondary(context)),
        _action(context, '重置', _reset),
      ]),
      _gap,
      _tile(
        context,
        Padding(
          padding: const EdgeInsets.all(16),
          child: _column([
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('目标总绩点  ${_target.toStringAsFixed(2)}', style: _bold),
                Text(
                  status,
                  style: _bold.copyWith(
                    color: possible ? context.accent : Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ),
            Slider(
              value: _target,
              min: 0,
              max: 5,
              divisions: 500,
              activeColor: context.accent,
              label: _target.toStringAsFixed(2),
              semanticFormatterCallback: (v) => '目标总绩点 ${v.toStringAsFixed(2)}',
              onChanged: (value) => setState(() => _target = value),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 18,
              runSpacing: 10,
              children: [
                _metric(context, '当前总绩点', history.gpa),
                _metric(context, '本学期预计绩点', term.gpa),
                _metric(context, '预计总绩点', projected.gpa, highlight: true),
              ],
            ),
            Divider(height: 26, color: context.line),
            Text(
              possible
                  ? '待估课程的加权平均绩点需达到 ${((needed * 100 - 1e-8).ceil() / 100).toStringAsFixed(2)}'
                  : '本学期结束时，最高总绩点为 ${ceiling.toStringAsFixed(2)}',
              style: _secondary(context),
            ),
          ]),
        ),
      ),
      _gap,
      _bar([
        _pick(context, '课程类别', _filter, [
          '全部课程',
          ...categories,
        ], (v) => setState(() => _filter = v)),
        Text('预计成绩', style: _bold),
      ]),
      _gap,
      _grid(
        [for (final course in visible) _estimate(context, course)],
        minWidth: 340,
        maxColumns: 2,
      ),
    ]);
  }

  Widget _metric(BuildContext context, String label, double value, {bool highlight = false}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _secondary(context)),
          const SizedBox(height: 4),
          Text(
            value.toStringAsFixed(2),
            style: _bold.copyWith(fontSize: 23, color: highlight ? context.accent : context.ink),
          ),
        ],
      );

  Widget _estimate(BuildContext context, _Course c) {
    final grade = _estimates[c]!;
    final levels = _levelMode.contains(c);
    return _tile(
      context,
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: _column([
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(c.name, style: _bold),
              Text(
                '${_number(c.credits)} 学分 · 绩点 ${_gradePoint(grade).toStringAsFixed(2)}',
                style: _secondary(context),
              ),
            ],
          ),
          _gap,
          _bar([
            _pick(
              context,
              '计分方式',
              levels ? '等级' : '分数',
              const ['分数', '等级'],
              (v) => setState(() {
                if (v == '等级') {
                  _levelMode.add(c);
                  _estimates[c] = _levels.keys.reduce(
                    (a, b) => (a - grade).abs() <= (b - grade).abs() ? a : b,
                  );
                } else {
                  _levelMode.remove(c);
                }
              }),
            ),
            if (levels)
              _pick(
                context,
                '预计等级',
                grade,
                _levels.keys,
                (v) => setState(() => _estimates[c] = v),
                label: (v) => _levels[v]!,
              )
            else
              Text('$grade 分', style: _bold.copyWith(color: context.accent)),
          ]),
          if (!levels)
            Slider(
              value: grade.toDouble(),
              min: 0,
              max: 100,
              divisions: 100,
              activeColor: context.accent,
              label: '$grade 分',
              semanticFormatterCallback: (value) => '${c.name}预计 ${value.round()} 分',
              onChanged: (v) => setState(() => _estimates[c] = v.round()),
            ),
        ]),
      ),
    );
  }
}
