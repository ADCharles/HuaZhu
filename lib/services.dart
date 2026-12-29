import 'dart:math' as math;

import 'package:flutter/material.dart';

part 'services/directory.dart';
part 'services/notices.dart';
part 'services/calendar.dart';
part 'services/living.dart';
part 'services/physics.dart';

class CampusServiceView extends StatefulWidget {
  const CampusServiceView({super.key, required this.page});

  final String page;

  @override
  State<CampusServiceView> createState() => _CampusServiceViewState();
}

class _CampusServiceViewState extends State<CampusServiceView> {
  final _positions = PageStorageBucket();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final inset = box.maxWidth < 420 ? 14.0 : 22.0;
      return PageStorage(
        bucket: _positions,
        child: SingleChildScrollView(
          key: PageStorageKey(widget.page),
          primary: false,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(inset, 14, inset, 28),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: SizedBox(
                width: double.infinity,
                child: _content(widget.page),
              ),
            ),
          ),
        ),
      );
    },
  );
}

Widget _content(String page) => switch (page) {
  '学工服务' || '学工信息' || '增强插件' || '移动应用' || '交大应用' => _Directory(page),
  '学工通知' => const _Inbox(),
  '物理实验' => const _Physics(),
  '通知' => const _Notices(),
  '校历' => const _Calendar(),
  '智慧电表' => const _Meter(),
  '电费充值' => const _Meter(initialSection: 2),
  '快速请假' => const _LeaveForm(),
  '我的收藏' => const _Favorites(),
  '快速评教' || '快速辅导员评价' || '快速学生互评' => _Evaluation(page),
  _ => _RecordView(page),
};

final _saved = ValueNotifier<Set<String>>({
  '体测成绩',
  '智慧电表',
  '图书借阅',
  '校历',
  _news.first.title,
});

Widget _star(String name) => ValueListenableBuilder(
  valueListenable: _saved,
  builder: (context, saved, _) {
    final active = saved.contains(name);
    return IconButton(
      tooltip: active ? '取消收藏' : '加入收藏',
      icon: Icon(active ? Icons.star_rounded : Icons.star_outline_rounded),
      color: active ? context.accent : context.muted,
      onPressed: () => _saved.value = active
          ? (Set.of(saved)..remove(name))
          : {...saved, name},
    );
  },
);

void _open(BuildContext context, String page) =>
    _show(context, page, _content(page), favorite: page);

Future<void> _show(
  BuildContext context,
  String title,
  Widget body, {
  String? favorite,
}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 22),
    constraints: const BoxConstraints(maxWidth: 720),
    backgroundColor: context.panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    child: SingleChildScrollView(
      primary: false,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      child: _column([
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: _bold.copyWith(fontSize: 18)),
              ),
            ),
            if (favorite != null) _star(favorite),
            IconButton(
              tooltip: '关闭',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          ],
        ),
        Divider(color: context.line, height: 20),
        body,
      ]),
    ),
  ),
);

extension _ServiceColors on BuildContext {
  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get ink => Theme.of(this).colorScheme.onSurface;
  Color get muted => dark ? const Color(0xFFB0BCC8) : const Color(0xFF5E6F7E);
  Color get accent => dark ? const Color(0xFF91CFFF) : const Color(0xFF155F91);
  Color get line => dark ? const Color(0xFF40454B) : const Color(0xFFDCE5ED);
  Color get panel => dark ? const Color(0xFF232527) : Colors.white;
  Color get track => dark ? const Color(0xFF2C3034) : const Color(0xFFEEF3F7);
  Color get selected => dark ? const Color(0xFF40474C) : Colors.white;
  Color get highlight => Color.alphaBlend(accent.withValues(alpha: .08), panel);
  Duration motion(int ms) => MediaQuery.disableAnimationsOf(this)
      ? Duration.zero
      : Duration(milliseconds: ms);
}

const _curve = Cubic(.25, .1, .25, 1);
const _radius = BorderRadius.all(Radius.circular(8));
const _bold = TextStyle(
  fontSize: 16,
  height: 1.35,
  fontWeight: FontWeight.w700,
);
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

Widget _heading(BuildContext context, String title, [String count = '']) =>
    Container(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 9),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Color.lerp(context.line, context.accent, .22)!,
            width: 2,
          ),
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

Widget _action(BuildContext context, String label, VoidCallback onPressed) =>
    OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: context.ink,
        backgroundColor: context.panel,
        minimumSize: const Size(48, 42),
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
      constraints: const BoxConstraints(minHeight: 42, minWidth: 104),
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
          Flexible(
            child: Text(format(value), style: const TextStyle(fontSize: 14)),
          ),
          const SizedBox(width: 8),
          Icon(Icons.expand_more_rounded, size: 19, color: context.muted),
        ],
      ),
    ),
  );
}

Widget _segments(
  BuildContext context,
  List<String> labels,
  int selected,
  ValueChanged<int> onChanged,
) => Container(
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
              color: context.selected,
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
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
                      constraints: const BoxConstraints(minHeight: 38),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Text(
                        labels[i],
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: i != selected ? context.muted : context.ink,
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

Widget _grid(
  List<Widget> items, {
  required double minWidth,
  int maxColumns = 4,
  double gap = 10,
}) => LayoutBuilder(
  builder: (context, box) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final columns =
        ((box.maxWidth + gap) ~/ (minWidth * math.max(1, scale) + gap)).clamp(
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
                Expanded(
                  child: i + j < items.length
                      ? items[i + j]
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      ],
    ]);
  },
);

Widget _tile(
  BuildContext context,
  Widget child, {
  VoidCallback? onTap,
  bool selected = false,
}) => Material(
  color: selected ? context.highlight : context.panel,
  shape: RoundedRectangleBorder(
    side: BorderSide(color: selected ? context.accent : context.line),
    borderRadius: _radius,
  ),
  clipBehavior: Clip.antiAlias,
  child: InkWell(onTap: onTap, child: child),
);

Widget _panel(BuildContext context, List<Widget> children) => _tile(
  context,
  Padding(padding: const EdgeInsets.all(15), child: _column(children)),
);

Widget _section(
  BuildContext context,
  String title,
  Widget body, [
  String count = '',
]) => _column([
  _heading(context, title, count),
  _gap,
  body,
  const SizedBox(height: 18),
]);

Widget _entry(
  BuildContext context,
  IconData icon,
  String name,
  VoidCallback open, {
  String? detail,
  Widget? trailing,
}) => _tile(
  context,
  Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    child: Row(
      children: [
        Icon(icon, size: 26, color: context.accent),
        const SizedBox(width: 14),
        Expanded(
          child: _column([
            Text(name, style: _bold),
            if (detail != null) ...[
              const SizedBox(height: 5),
              Text(detail, style: _secondary(context)),
            ],
          ]),
        ),
        const SizedBox(width: 6),
        trailing ?? Icon(Icons.chevron_right_rounded, color: context.muted),
      ],
    ),
  ),
  onTap: open,
);

Widget _fields(BuildContext context, Map<String, String> fields) =>
    LayoutBuilder(
      builder: (context, box) {
        final stack =
            box.maxWidth < 17 * MediaQuery.textScalerOf(context).scale(14);
        Widget row(MapEntry<String, String> entry) {
          final label = Text(entry.key, style: _secondary(context));
          final value = Text(
            entry.value,
            style: const TextStyle(
              fontSize: 15,
              height: 1.45,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          );
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: stack
                ? _column([label, const SizedBox(height: 3), value])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: label),
                      const SizedBox(width: 12),
                      Expanded(flex: 5, child: value),
                    ],
                  ),
          );
        }

        return _column(fields.entries.map(row).toList());
      },
    );

InputDecoration _decoration(BuildContext context, String? label) {
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: _radius,
    borderSide: BorderSide(color: color),
  );
  return InputDecoration(
    labelText: label,
    labelStyle: TextStyle(color: context.muted),
    filled: true,
    fillColor: context.panel,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    isDense: true,
    border: border(context.muted),
    enabledBorder: border(context.muted),
    focusedBorder: border(context.accent),
    errorMaxLines: 4,
  );
}

class _Search extends StatefulWidget {
  const _Search(this.label, this.onChanged);
  final String label;
  final ValueChanged<String> onChanged;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final field = TextEditingController();

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: field,
    onChanged: (text) => widget.onChanged(text.trim().toLowerCase()),
    onTapOutside: (_) => FocusScope.of(context).unfocus(),
    textInputAction: TextInputAction.search,
    textAlignVertical: TextAlignVertical.center,
    style: const TextStyle(fontSize: 15),
    decoration: _decoration(context, widget.label).copyWith(
      contentPadding: const EdgeInsets.symmetric(vertical: 9),
      prefixIcon: const Icon(Icons.search_rounded, size: 21),
      prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      suffixIconConstraints: const BoxConstraints.tightFor(
        width: 40,
        height: 40,
      ),
      suffixIcon: field.text.isEmpty
          ? null
          : IconButton(
              tooltip: '清空搜索',
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () {
                field.clear();
                widget.onChanged('');
              },
            ),
    ),
  );
}

String _two(int value) => value.toString().padLeft(2, '0');
String _day(DateTime date) => '${date.month}月${date.day}日';
String _ymd(DateTime date) =>
    '${date.year}-${_two(date.month)}-${_two(date.day)}';
