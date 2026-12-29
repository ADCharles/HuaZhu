part of '../services.dart';

class _Calendar extends StatefulWidget {
  const _Calendar();

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  static final terms = {
    2026: [DateTime.utc(2026, 9, 7), DateTime.utc(2027, 3, 1)],
    2025: [DateTime.utc(2025, 9, 8), DateTime.utc(2026, 3, 2)],
  };
  var year = 2026;
  var term = 0;
  var week = 9;

  DateTime _monday(int number) =>
      terms[year]![term].add(Duration(days: 7 * (number - 1)));

  String _dates(int number) {
    final start = _monday(number);
    return '${_day(start)}至${_day(start.add(const Duration(days: 6)))}';
  }

  Map<int, String> get events => {
    1: '开学报到、正式上课',
    2: '课程补选截止',
    5: term == 0 ? '秋季读书节' : '春季社团招新',
    9: '期中教学检查',
    11: term == 0 ? '校园运动会' : '大学生艺术节',
    14: '下学期选课',
    16: '课程结课、实验考核',
    17: '期末集中考试',
    18: term == 0 ? '考试结束、寒假开始' : '考试结束、暑假开始',
  };

  Widget _weeks(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final small =
          box.maxWidth < MediaQuery.textScalerOf(context).scale(14) * 22;
      Widget cell(String label, {bool strong = false, bool active = false}) =>
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: strong || active
                    ? FontWeight.w700
                    : FontWeight.w400,
                color: active
                    ? context.accent
                    : strong
                    ? context.muted
                    : context.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
                fontSize: 14,
              ),
            ),
          );
      Widget row(int number) {
        final start = _monday(number);
        final selected = week == number;
        final days = [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
        return Semantics(
          button: true,
          selected: selected,
          label: '第 $number 周，${_dates(number)}',
          child: InkWell(
            onTap: () => setState(() => week = number),
            child: Ink(
              color: selected ? context.highlight : context.panel,
              child: Container(
                alignment: Alignment.center,
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: _column([
                  if (small)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        '第 $number 周　${_dates(number)}',
                        style: _bold,
                      ),
                    )
                  else
                    Row(
                      children: [
                        cell('$number', strong: true, active: selected),
                        for (final (i, day) in days.indexed)
                          cell(
                            i == 0 || day.day == 1
                                ? '${day.month}/${day.day}'
                                : '${day.day}',
                            strong: i > 4,
                            active: selected,
                          ),
                      ],
                    ),
                  if (selected)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                      child: Text(
                        '第 $number 周 · ${events[number] ?? "正常教学"}',
                        style: _secondary(context).copyWith(
                          color: context.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        );
      }

      return _tile(
        context,
        _column([
          if (!small)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  for (final day in ['周次', '一', '二', '三', '四', '五', '六', '日'])
                    cell(day, strong: true),
                ],
              ),
            ),
          for (var i = 1; i <= 18; i++) ...[
            Divider(height: 1, color: context.line),
            row(i),
          ],
        ]),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final dates = _section(
      context,
      '重要安排',
      _column([
        for (final item in events.entries)
          InkWell(
            onTap: () => setState(() => week = item.key),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: _column([
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.value,
                        style: _bold.copyWith(
                          color: week == item.key
                              ? context.accent
                              : context.ink,
                        ),
                      ),
                    ),
                    if (week == item.key)
                      Icon(
                        Icons.check_rounded,
                        color: context.accent,
                        semanticLabel: '已选择',
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '第 ${item.key} 周 · ${_dates(item.key)}',
                  style: _secondary(context),
                ),
              ]),
            ),
          ),
      ]),
    );
    final table = _section(context, '教学周次', _weeks(context), '共 18 周');
    return _column([
      _bar([
        _pick(
          context,
          '选择学年',
          year,
          terms.keys,
          (value) => setState(() {
            year = value;
            week = 1;
          }),
          label: (v) => '$v–${v + 1} 学年',
        ),
        SizedBox(
          width: 272,
          child: _segments(
            context,
            const ['第一学期', '第二学期'],
            term,
            (value) => setState(() {
              term = value;
              week = 1;
            }),
          ),
        ),
      ]),
      _gap,
      _panel(context, [
        Text('第 $week 周　${events[week] ?? "正常教学"}', style: _bold),
        const SizedBox(height: 4),
        Text(
          '${_monday(week).year} 年 ${_dates(week)}',
          style: _secondary(context),
        ),
      ]),
      _gap,
      LayoutBuilder(
        builder: (context, box) => box.maxWidth < 800
            ? _column([table, dates])
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: table),
                  const SizedBox(width: 24),
                  Expanded(flex: 3, child: dates),
                ],
              ),
      ),
    ]);
  }
}
