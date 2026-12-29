import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import 'features/calendar/calendar_models.dart' show CalendarCourse;

part 'academics/catalog.dart';
part 'academics/schedule.dart';
part 'academics/arrangements.dart';
part 'academics/results.dart';
part 'academics/tools.dart';

List<CalendarCourse> coursesOn(DateTime day) {
  final date = DateTime.utc(day.year, day.month, day.day);
  final offset = date.difference(_starts.first).inDays;
  if (offset < 0 || offset >= _teachingWeeks * 7) return [];
  final week = offset ~/ 7 + 1;
  final courses = <CalendarCourse>[];
  for (final (course, session) in _lessons(_terms.first, week)) {
    if (session.day != date.weekday) continue;
    final times = _times[session.slot];
    courses.add(
      CalendarCourse(
        courseName: course.name,
        weekday: session.day,
        sectionStart: session.slot * 2 + 1,
        sectionEnd: session.slot * 2 + 2,
        eventStart: times.start,
        eventEnd: times.end,
        teacher: course.teacher,
        classroom: course.room,
        teachingClass: course.group,
        courseType: course.area.title,
        weekRange: course.weeks,
        weeks: course.teachingWeeks,
      ),
    );
  }
  return courses..sort((a, b) => a.sectionStart.compareTo(b.sectionStart));
}

class AcademicView extends StatelessWidget {
  const AcademicView({super.key, required this.page});

  final String page;

  @override
  Widget build(BuildContext context) {
    final body = switch (page) {
      '课程表' => const _Schedule(),
      '考试安排' => const _Arrangements(_Kind.exam),
      '补考安排' => const _Arrangements(_Kind.retake),
      '实验安排' => const _Arrangements(_Kind.lab),
      '成绩查询' => const _Scores(),
      '学分统计' => const _Credits(),
      '绩点规划' => const _Planner(),
      '空闲教室' => const _Rooms(),
      '教务工具' => const _Tools(),
      _ => const SizedBox.shrink(),
    };
    return LayoutBuilder(
      builder: (context, box) {
        final inset = box.maxWidth < 420 ? 14.0 : 22.0;
        return SingleChildScrollView(
          key: PageStorageKey('academic-$page'),
          primary: false,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(inset, 14, inset, 28),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: SizedBox(width: double.infinity, child: body),
            ),
          ),
        );
      },
    );
  }
}

extension _AcademicColors on BuildContext {
  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get ink => Theme.of(this).colorScheme.onSurface;
  Color get muted => dark ? const Color(0xFFB0BCC8) : const Color(0xFF5E6F7E);
  Color get accent => dark ? const Color(0xFF91CFFF) : const Color(0xFF155F91);
  Color get line => dark ? const Color(0xFF40454B) : const Color(0xFFDCE5ED);
  Color get panel => dark ? const Color(0xFF232527) : Colors.white;
  Color get track => dark ? const Color(0xFF2C3034) : const Color(0xFFEEF3F7);
  Color get selected => dark ? const Color(0xFF40474C) : Colors.white;
  Color get highlight => Color.alphaBlend(accent.withValues(alpha: .08), panel);
  Duration motion(int ms) =>
      MediaQuery.disableAnimationsOf(this) ? Duration.zero : Duration(milliseconds: ms);
}

const _curve = Cubic(.25, .1, .25, 1);
const _radius = BorderRadius.all(Radius.circular(8));
const _bold = TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w700);
const _gap = SizedBox(height: 12);

TextStyle _secondary(BuildContext context) =>
    TextStyle(fontSize: 13, height: 1.5, color: context.muted);

Widget _column(List<Widget> children) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: children,
);

Widget _bar(List<Widget> children) => Wrap(
  spacing: 10,
  runSpacing: 10,
  crossAxisAlignment: WrapCrossAlignment.center,
  children: children,
);

Widget _heading(BuildContext context, String title, [String count = '']) => Container(
  padding: const EdgeInsets.fromLTRB(2, 10, 2, 9),
  decoration: BoxDecoration(
    border: Border(
      bottom: BorderSide(color: Color.lerp(context.line, context.accent, .22)!, width: 2),
    ),
  ),
  child: Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 4,
    children: [
      Text(title, style: _bold.copyWith(fontSize: 18)),
      if (count.isNotEmpty) Text(count, style: _secondary(context)),
    ],
  ),
);

Widget _empty(BuildContext context, String message) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 38),
  child: Text(
    message,
    textAlign: TextAlign.center,
    style: TextStyle(color: context.muted),
  ),
);

Widget _action(BuildContext context, String label, VoidCallback onPressed) => OutlinedButton(
  style: OutlinedButton.styleFrom(
    foregroundColor: context.ink,
    backgroundColor: context.panel,
    minimumSize: const Size(48, 36),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    side: BorderSide(color: context.line),
    shape: const RoundedRectangleBorder(borderRadius: _radius),
  ),
  onPressed: onPressed,
  child: Text(label, textAlign: TextAlign.center),
);

Widget _pick<T extends Object>(
  BuildContext context,
  String hint,
  T value,
  Iterable<T> options,
  ValueChanged<T> onChanged, {
  String Function(T)? label,
}) {
  String format(T item) => label?.call(item) ?? item.toString();
  return PopupMenuButton<T>(
    initialValue: value,
    tooltip: hint,
    color: context.panel,
    shape: const RoundedRectangleBorder(borderRadius: _radius),
    borderRadius: _radius,
    onSelected: (item) {
      if (item != value) onChanged(item);
    },
    itemBuilder: (context) => [
      for (final item in options)
        PopupMenuItem<T>(
          value: item,
          height: 42,
          child: Text(
            format(item),
            style: TextStyle(
              color: item == value ? context.accent : context.ink,
              fontWeight: item == value ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
    ],
    child: Container(
      constraints: const BoxConstraints(minHeight: 40, minWidth: 104),
      padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
      decoration: BoxDecoration(
        border: Border.all(color: context.line),
        color: context.panel,
        borderRadius: _radius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(format(value), style: const TextStyle(fontSize: 14))),
          const SizedBox(width: 8),
          Icon(Icons.expand_more_rounded, size: 19, color: context.muted),
        ],
      ),
    ),
  );
}

Widget _termPicker(
  BuildContext context,
  String term,
  ValueChanged<String> select, {
  bool all = true,
}) => _pick(context, '选择学期', term, [if (all) _allTerms, ..._terms], select);

Widget _weekPicker(
  BuildContext context,
  int week,
  ValueChanged<int> select, {
  bool all = false,
  int last = _teachingWeeks,
}) => _pick(
  context,
  '选择周次',
  week,
  [if (all) 0, for (int i = 1; i <= last; i++) i],
  select,
  label: (i) => i == 0 ? '全部周次' : '第 $i 周',
);

class _Search extends StatefulWidget {
  const _Search(this.onChanged, {this.hint = '搜索课程'});

  final ValueChanged<String> onChanged;
  final String hint;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: _radius,
      borderSide: BorderSide(color: color),
    );
    return SizedBox(
      width: 280,
      child: TextField(
        controller: _field,
        style: const TextStyle(fontSize: 14),
        textInputAction: TextInputAction.search,
        textAlignVertical: TextAlignVertical.center,
        onChanged: (text) => widget.onChanged(text.trim().toLowerCase()),
        onTapOutside: (_) => FocusScope.of(context).unfocus(),
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: TextStyle(color: context.muted),
          filled: true,
          fillColor: context.panel,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          prefixIcon: const Icon(Icons.search_rounded, size: 20),
          prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          suffixIconConstraints: const BoxConstraints(maxWidth: 40, maxHeight: 40),
          suffixIcon: _field.text.isEmpty
              ? null
              : IconButton(
                  tooltip: '清空搜索',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _field.clear();
                    widget.onChanged('');
                  },
                ),
          enabledBorder: border(context.line),
          focusedBorder: border(context.accent),
        ),
      ),
    );
  }
}

Widget _segments(
  BuildContext context,
  List<String> labels,
  int selected,
  ValueChanged<int> onChanged, {
  bool weekdays = false,
}) => Container(
  padding: const EdgeInsets.all(3),
  decoration: BoxDecoration(color: context.track, borderRadius: _radius),
  child: LayoutBuilder(
    builder: (context, box) => Stack(
      children: [
        AnimatedPositioned(
          duration: context.motion(140),
          curve: _curve,
          left: selected * box.maxWidth / labels.length,
          top: 0,
          bottom: 0,
          width: box.maxWidth / labels.length,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: weekdays ? _dayBackground(context, selected) : context.selected,
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [
                BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1)),
              ],
            ),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  child: InkWell(
                    borderRadius: _radius,
                    splashFactory: NoSplash.splashFactory,
                    hoverColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    onTap: () {
                      if (selected != i) onChanged(i);
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 36),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Text(
                        labels[i],
                        semanticsLabel: weekdays ? '星期${labels[i]}' : null,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: i != selected
                              ? context.muted
                              : weekdays
                              ? _dayForeground(context, i)
                              : context.ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  ),
);

Widget _grid(List<Widget> items, {required double minWidth, int maxColumns = 4, double gap = 10}) =>
    LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = ((box.maxWidth + gap) ~/ (minWidth * math.max(1, scale) + gap)).clamp(
          1,
          maxColumns,
        );
        return _column([
          for (var i = 0; i < items.length; i += columns) ...[
            if (i > 0) SizedBox(height: gap),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < columns; j++) ...[
                    if (j > 0) SizedBox(width: gap),
                    Expanded(child: i + j < items.length ? items[i + j] : const SizedBox.shrink()),
                  ],
                ],
              ),
            ),
          ],
        ]);
      },
    );

Widget _tile(BuildContext context, Widget child, {VoidCallback? onTap, bool selected = false}) =>
    Material(
      color: selected ? context.highlight : context.panel,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: selected ? context.accent : context.line),
        borderRadius: _radius,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: child),
    );

Future<void> _dialog(BuildContext context, String title, Widget content, {double width = 520}) =>
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
        constraints: BoxConstraints(maxWidth: width),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        backgroundColor: context.panel,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: _column([
            Row(
              children: [
                Expanded(child: Text(title, style: _bold.copyWith(fontSize: 18))),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            Divider(color: context.line, height: 16),
            Flexible(child: SingleChildScrollView(primary: false, child: content)),
          ]),
        ),
      ),
    );

Widget _fields(BuildContext context, Map<String, String> fields) => _column([
  for (final entry in fields.entries)
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 86, child: Text(entry.key, style: _secondary(context))),
          Expanded(
            child: Text(entry.value, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    ),
]);
