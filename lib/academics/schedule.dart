part of '../academics.dart';

const _dayInk = [
  Color(0xFF0369A1),
  Color(0xFF0F766E),
  Color(0xFF6554C0),
  Color(0xFFA16207),
  Color(0xFFBE3D68),
  Color(0xFF465EB8),
  Color(0xFF52606D),
];
const _dayFill = [
  Color(0xFFEAF7FF),
  Color(0xFFEAFAF6),
  Color(0xFFF1EFFF),
  Color(0xFFFFF8E7),
  Color(0xFFFFF0F5),
  Color(0xFFEEF1FF),
  Color(0xFFF0F3F5),
];

Color _dayForeground(BuildContext context, int index) =>
    context.dark ? Color.lerp(_dayInk[index], Colors.white, .58)! : _dayInk[index];
Color _dayBackground(BuildContext context, int index) =>
    context.dark ? Color.lerp(context.panel, _dayInk[index], .32)! : _dayFill[index];

void _courseDetails(BuildContext context, _Course course) {
  _dialog(
    context,
    course.name,
    _fields(context, {
      '学期': course.term,
      '课程类别': course.area.title,
      '任课教师': course.teacher,
      '上课地点': course.room,
      '教学周': course.weeks,
      '上课时间': course.sessions
          .map((s) => '${_weekday(s.day)}  ${_period(s.slot)} 节\n${_timeRange(s.slot)}')
          .join('\n'),
      '学分学时': '${_number(course.credits)} 学分 · ${course.hours} 学时',
      '小班信息': course.group,
    }),
  );
}

class _Schedule extends StatefulWidget {
  const _Schedule();

  @override
  State<_Schedule> createState() => _ScheduleState();
}

class _ScheduleState extends State<_Schedule> {
  String _term = _terms.first;
  int _week = _currentWeek;
  int _day = 1;
  bool _allWeeks = false;
  bool? _full;
  final _options = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _full ??= PageStorage.maybeOf(context)?.readState(context, identifier: 'schedule-full') == true;
  }

  void _setMode(int value) {
    setState(() => _full = value == 1);
    PageStorage.maybeOf(context)?.writeState(context, _full, identifier: 'schedule-full');
  }

  String _supplement(_Course c) => [
    if (_options.contains('学时')) '${c.hours} 学时',
    if (_options.contains('学分')) '${_number(c.credits)} 学分',
    if (_options.contains('小班信息')) c.group,
  ].join(' · ');

  Widget _optionsBar(BuildContext context) {
    Widget option(String label) {
      final active = _options.contains(label);
      void toggle() => setState(() => active ? _options.remove(label) : _options.add(label));
      return MergeSemantics(
        child: InkWell(
          onTap: toggle,
          borderRadius: _radius,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 34,
                height: 38,
                child: FittedBox(
                  child: Switch(
                    value: active,
                    activeTrackColor: context.accent,
                    onChanged: (_) => toggle(),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Flexible(child: Text(label, style: _secondary(context))),
            ],
          ),
        ),
      );
    }

    return Wrap(spacing: 10, children: [option('学时'), option('学分'), option('小班信息')]);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final full = _full!;
      final week = full && _allWeeks ? 0 : _week;
      final wide = box.maxWidth >= 600;
      final slots = <_Slot, List<_Course>>{};
      for (final (c, session) in _lessons(_term, week)) {
        (slots[session] ??= []).add(c);
      }
      return _column([
        _bar([
          _termPicker(context, _term, (v) => setState(() => _term = v), all: false),
          _weekPicker(
            context,
            week,
            (v) => setState(() {
              _allWeeks = v == 0;
              if (v != 0) _week = v;
            }),
            all: full,
          ),
          if (wide) _optionsBar(context),
        ]),
        _gap,
        _segments(context, const ['日程表', '完整课表'], full ? 1 : 0, _setMode),
        if (!wide) ...[const SizedBox(height: 6), _optionsBar(context)],
        _gap,
        if (full)
          _table(context, box.maxWidth, slots)
        else ...[
          _segments(context, _days, _day - 1, (v) => setState(() => _day = v + 1), weekdays: true),
          _gap,
          _daily(context, box.maxWidth, slots),
        ],
      ]);
    },
  );

  Widget _daily(BuildContext context, double width, Map<_Slot, List<_Course>> slots) {
    final scaler = MediaQuery.textScalerOf(context);
    final periodWidth = math.min(width * .24, scaler.scale(44));
    final bodyWidth = math.max(1.0, width - periodWidth - 28);
    final titleStyle = DefaultTextStyle.of(context).style.merge(_bold);
    final detailStyle = DefaultTextStyle.of(context).style.merge(_secondary(context));
    final painter = TextPainter(textDirection: Directionality.of(context), textScaler: scaler);
    Size measure(String text, TextStyle style, [double max = double.infinity]) {
      painter.text = TextSpan(text: text, style: style);
      painter.layout(maxWidth: max);
      return painter.size;
    }

    final buttonSize = measure('查看详情', titleStyle.copyWith(fontSize: 14));
    final buttonWidth = math.min(bodyWidth * .46, buttonSize.width.ceilToDouble() + 28);
    final titleWidth = math.max(1.0, bodyWidth - buttonWidth - 8);
    // 每个星期共用一组节次高度，左右切换时空节也保留在原位。
    double height = 66;
    for (final c in slots.values.expand((list) => list)) {
      final title = measure(c.name, titleStyle, titleWidth);
      final detail = measure(c.detail, detailStyle, bodyWidth);
      final extra = _supplement(c);
      height = math.max(
        height,
        32 +
            math.max(title.height, math.max(36.0, buttonSize.height + 16)) +
            detail.height +
            (extra.isEmpty ? 0 : 6 + measure(extra, detailStyle, bodyWidth).height),
      );
    }
    painter.dispose();

    Widget lesson(_Course c) {
      final extra = _supplement(c);
      void details() => _courseDetails(context, c);
      return _tile(
        context,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: _column([
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(c.name, style: titleStyle),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(width: buttonWidth, child: _action(context, '查看详情', details)),
              ],
            ),
            const SizedBox(height: 4),
            Text(c.detail, style: detailStyle),
            if (extra.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(extra, style: detailStyle),
              ),
          ]),
        ),
        onTap: details,
      );
    }

    final empty = !slots.keys.any((s) => s.day == _day);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) {
        final speed = details.primaryVelocity ?? 0;
        if (speed.abs() < 80) return;
        setState(() => _day = (_day + (speed < 0 ? 1 : -1)).clamp(1, 7));
      },
      child: _column([
        for (int s = 0; s < 5; s++)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: AnimatedSize(
              duration: context.motion(180),
              curve: _curve,
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: height.ceilToDouble()),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: periodWidth,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: Text(
                          _period(s),
                          style: _secondary(context),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _column([
                        if (empty && s == 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: Text('这天没有课', style: _secondary(context)),
                          ),
                        for (final c in slots[(day: _day, slot: s)] ?? const <_Course>[]) lesson(c),
                      ]),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _table(BuildContext context, double width, Map<_Slot, List<_Course>> slots) {
    final minimum = 760.0 * math.max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
    final tableWidth = math.max(width, minimum);
    Widget label(String text, {int? day}) => Container(
      alignment: Alignment.center,
      color: day == null ? context.track : _dayBackground(context, day),
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Text(
        text,
        style: TextStyle(
          color: day == null ? context.muted : _dayForeground(context, day),
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    Widget cell(_Course c) {
      final extra = _supplement(c);
      return InkWell(
        onTap: () => _courseDetails(context, c),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: _column([
            Text(c.name, style: _bold.copyWith(fontSize: 14), textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(
              [c.room, c.teacher, c.weeks, if (extra.isNotEmpty) extra].join('\n'),
              style: _secondary(context),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 5),
            Text(
              '查看详情',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.accent),
            ),
          ]),
        ),
      );
    }

    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: const {
          PointerDeviceKind.mouse,
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.trackpad,
        },
      ),
      child: SingleChildScrollView(
        primary: false,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 10),
        child: SizedBox(
          width: tableWidth,
          child: Material(
            color: context.panel,
            borderRadius: _radius,
            clipBehavior: Clip.antiAlias,
            child: Table(
              border: TableBorder.all(color: context.line, borderRadius: _radius),
              columnWidths: {0: FixedColumnWidth(tableWidth * .075)},
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(
                  children: [
                    label('节次'),
                    for (var i = 0; i < 7; i++) label(_weekday(i + 1), day: i),
                  ],
                ),
                for (var s = 0; s < _times.length; s++)
                  TableRow(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 74),
                        child: Center(child: Text(_period(s), style: _secondary(context))),
                      ),
                      for (var day = 1; day <= 7; day++)
                        AnimatedSize(
                          duration: context.motion(180),
                          curve: _curve,
                          alignment: Alignment.topCenter,
                          child: _column([
                            for (final c in slots[(day: day, slot: s)] ?? const <_Course>[])
                              cell(c),
                          ]),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
