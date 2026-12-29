import 'package:flutter/material.dart';

import 'academics.dart' show coursesOn;

class CommunicationView extends StatelessWidget {
  const CommunicationView({super.key, required this.page, required this.onOpen});

  final String page;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _book,
      builder: (context, _) => switch (page) {
        'AI 助手' => _Conversation(
          key: ObjectKey(_book.current),
          thread: _book.current,
          onOpen: onOpen,
        ),
        '模型设置' => _Preferences(onOpen),
        '消息' ||
        '通讯录' ||
        '群聊' ||
        '对话记录' => _Directory(key: ValueKey(page), page: page, onOpen: onOpen),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

final _book = _Book();

String _two(int n) => n.toString().padLeft(2, '0');
String _clock(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';
String _day(DateTime d) => '${d.month}月${d.day}日';
String _weekday(DateTime d) => '周${'一二三四五六日'[d.weekday - 1]}';
DateTime _shift(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);
String _stamp(DateTime t) {
  final now = DateTime.now();
  if (DateUtils.isSameDay(now, t)) return _clock(t);
  if (DateUtils.isSameDay(_shift(now, -1), t)) return '昨天';
  return '${t.month}/${t.day}';
}

class _Line {
  _Line(this.text, {this.author = '', this.mine = false, this.schedule = false, DateTime? time})
    : time = time ?? DateTime.now();

  final String text, author;
  final bool mine, schedule;
  final DateTime time;
}

class _Thread {
  _Thread(
    this.title,
    this.lines, {
    this.detail = '',
    this.icon,
    this.members = const [],
    this.unread = 0,
    this.pinned = false,
    this.assistant = false,
  });

  _Thread.chat() : this('新对话', [], assistant: true);

  String title, draft = '';
  final String detail;
  final IconData? icon;
  final List<_Thread> members;
  final List<_Line> lines;
  final bool assistant;
  bool pinned;
  int unread;

  bool get group => members.isNotEmpty;
  String get subtitle => group ? '${members.length + 1} 人 · $detail' : detail;
  String get preview {
    final line = lines.last;
    final who = line.mine ? (line.author.isEmpty ? '我' : line.author) : line.author;
    final prefix = who.isEmpty ? '' : '$who：';
    return '$prefix${line.text.replaceAll('\n', ' ')}';
  }

  bool matches(String q) =>
      title.toLowerCase().contains(q) ||
      detail.toLowerCase().contains(q) ||
      members.any((m) => m.title.toLowerCase().contains(q)) ||
      lines.any((l) => l.text.toLowerCase().contains(q));
}

enum _Style {
  brief('课表速览', '先列上课时间和课程，方便出门前查看。'),
  plan('学习搭档', '结合课程安排，补充预习和复习建议。');

  const _Style(this.label, this.description);
  final String label, description;
}

class _Book extends ChangeNotifier {
  _Book() {
    final now = DateTime.now();
    _Line earlier(int minutes, String text, {String by = '', bool mine = false}) => _Line(
      text,
      time: now.subtract(Duration(minutes: minutes)),
      author: by,
      mine: mine,
    );

    final man = _Thread(
      '小满',
      [
        earlier(65, '明天一起去自习吗？'),
        earlier(49, '好呀，还是靠窗的那一排吧。', mine: true),
        earlier(8, '那我带上上次整理的笔记。'),
      ],
      detail: '星帆班 · 学习委员',
      unread: 1,
    );
    final he = _Thread('禾禾', [
      earlier(115, '你觉得哪张适合做封面？'),
      earlier(103, '我喜欢有树影的那张，左边正好可以放标题。', mine: true),
      earlier(78, '我也选那张！'),
    ], detail: '光影社 · 采编组');
    final che = _Thread('阿澈', [
      earlier(1500, '图书角的书签做好啦。'),
      earlier(1480, '辛苦了，我来写推荐语。', mine: true),
    ], detail: '星帆班 · 图书角');
    final xi = _Thread('小溪', [
      earlier(2980, '周六下午想去打双打，你来吗？'),
      earlier(2890, '来，我多带一副拍子。', mine: true),
    ], detail: '羽毛球社 · 双打组');
    final yun = _Thread('云老师', [
      earlier(1650, '老师，课堂上的例题可以换一种解法吗？', mine: true),
      earlier(1625, '当然。下节课我们一起比较两种解法的时间复杂度。'),
    ], detail: '数据结构 · 任课老师');
    final jian = _Thread('简老师', [
      earlier(4300, '展示时先讲清楚使用场景，再演示一次完整流程。'),
      earlier(4290, '明白了，我们会把演示安排在开头。', mine: true),
    ], detail: '交互设计基础 · 任课老师');

    people.addAll([man, he, che, xi, yun, jian]);
    groups.addAll([
      _Thread(
        '星帆班',
        [
          earlier(52, '这周的读书分享会定在周五下午。', by: '小满'),
          earlier(41, '每个人讲多久呀？', mine: true),
          earlier(35, '三分钟左右，带上想推荐的书就好。', by: '小满'),
          earlier(17, '我准备了一张新书清单，到时候放在图书角。', by: '阿澈'),
        ],
        detail: '班级交流',
        icon: Icons.sailing_outlined,
        members: [man, che, xi, yun],
        pinned: true,
      ),
      _Thread(
        '光影散步社',
        [
          earlier(125, '周末想试试拍倒影，有没有人一起？', by: '禾禾'),
          earlier(84, '我去！湖边的木栈道怎么样？', by: '小溪'),
          earlier(42, '好啊，周六傍晚在木栈道见。', by: '禾禾'),
        ],
        detail: '周末采风',
        icon: Icons.photo_camera_outlined,
        members: [he, xi, che],
        unread: 2,
      ),
      _Thread(
        '创意编程小组',
        [
          earlier(390, '第一版原型做好了，想听听大家的意见。', by: '阿澈'),
          earlier(310, '我来试试在小屏幕上操作。', mine: true),
          earlier(275, '我负责记录反馈，下次课一起过一遍。', by: '小满'),
        ],
        detail: '课程项目',
        icon: Icons.code_rounded,
        members: [che, man, jian],
      ),
      _Thread(
        '双打练习室',
        [earlier(1690, '明天下午练网前配合，先热身十分钟。', by: '小溪'), earlier(1610, '我带羽毛球。', by: '阿澈')],
        detail: '运动搭子',
        icon: Icons.sports_tennis_outlined,
        members: [xi, che],
      ),
    ]);
    history.addAll([
      _Thread('读书分享提纲', [
        earlier(96, '三分钟的读书分享怎么开场？', mine: true),
        earlier(96, '先读一句最打动你的原文，再说说它让你想起了哪件事。\n\n用半分钟开场，两分钟讲一个具体片段，最后留半分钟，给大家一个想带回去的问题。'),
      ], assistant: true),
      _Thread('小组展示准备', [
        earlier(1540, '小组展示前需要准备什么？', mine: true),
        earlier(1540, '把展示拆成三段：要解决的问题、实际演示、下一步改进。\n\n每段安排一位主讲人。最后合练一次，记下用时和需要交接的地方。'),
      ], assistant: true),
    ]);
  }

  final people = <_Thread>[], groups = <_Thread>[], history = <_Thread>[];
  _Thread current = _Thread.chat();
  _Style style = _Style.brief;
  bool showRoom = true, showTeacher = false, suggestions = true;

  void change(VoidCallback edit) {
    edit();
    notifyListeners();
  }

  void open(_Thread session) => change(() => current = session);

  void add(_Thread thread, String text) {
    if (thread.assistant && thread.lines.isEmpty) {
      thread.title = text.split('\n').first.characters.take(24).toString();
      history.add(thread);
    }
    thread.draft = '';
    thread.unread = 0;
    thread.lines.add(_Line(text, mine: true, author: thread.assistant ? '' : '仅本机'));
    if (thread.assistant) thread.lines.add(_reply(text));
    notifyListeners();
  }

  String timetable(DateTime date, {bool planning = false}) {
    final lessons = coursesOn(date);
    final label = '${_day(date)} ${_weekday(date)}';
    if (lessons.isEmpty) {
      final tip = planning ? '\n\n可以留出 25 分钟整理上次课的笔记，再选一道错题重做。' : '';
      return '$label 没有排课。$tip';
    }
    final rows = [
      '$label，共 ${lessons.length} 门课。',
      for (final c in lessons)
        [
          '${c.eventStart}–${c.eventEnd}  ${c.courseName}',
          if (showRoom) c.classroom,
          if (showTeacher) c.teacher,
        ].where((s) => s.isNotEmpty).join(' · '),
      if (planning)
        '第一节课前先翻一遍《${lessons.first.courseName}》的笔记。最后一节课 ${lessons.last.eventEnd} 结束，休息一会儿，再用 20 分钟写下当天最重要的三个知识点。',
    ];
    return rows.join('\n\n');
  }

  _Line _reply(String input) {
    final now = DateTime.now();
    final q = input.replaceAll(RegExp(r'\s+'), '');
    if (q.contains('分享') || q.contains('展示') || q.contains('汇报')) {
      return _Line('先用一句话说清主题，接着讲一个具体例子，最后回到你想让大家记住的结论。\n\n如果只有三分钟，试试把开场和结尾各控制在半分钟，中间两分钟留给例子。');
    }
    final nextWeek = RegExp('下周|下星期').hasMatch(q);
    if (RegExp('本周|这周|下周|一周|这星期|下星期').hasMatch(q) && !RegExp('(?:周|星期)[一二三四五六日天]').hasMatch(q)) {
      final monday = _shift(now, 1 - now.weekday + (nextWeek ? 7 : 0));
      final days = List.generate(7, (i) => _shift(monday, i));
      final free = <String>[], rows = <String>[];
      for (final day in days) {
        final lessons = coursesOn(day);
        if (lessons.isEmpty) free.add(_weekday(day));
        rows.add(
          '${_weekday(day)}  ${lessons.isEmpty ? '没有排课' : lessons.map((c) => c.courseName).join('、')}',
        );
      }
      return _Line(
        [
          '${_day(monday)} 至 ${_day(days.last)}，${free.isEmpty ? '每天都有课' : '${free.join('、')}没有排课'}。',
          rows.join('\n'),
        ].join('\n\n'),
        schedule: true,
      );
    }
    final date = RegExp(r'(?:(\d{4})[年/-])?(\d{1,2})[月/-](\d{1,2})').firstMatch(q);
    final week = RegExp(r'(?:周|星期)([一二三四五六日天])').firstMatch(q);
    var day = _shift(
      now,
      q.contains('后天')
          ? 2
          : RegExp('明天|明日|明早|明晚').hasMatch(q)
          ? 1
          : q.contains('昨天')
          ? -1
          : 0,
    );
    if (date != null) {
      final m = int.parse(date[2]!), d = int.parse(date[3]!);
      day = DateTime(int.tryParse(date[1] ?? '') ?? now.year, m, d);
      if (day.month != m || day.day != d) return _Line('这个日期不在日历上，换个日期再试试吧。');
    } else if (week != null) {
      final target = week[1] == '天' ? 7 : '一二三四五六日'.indexOf(week[1]!) + 1;
      day = _shift(now, target - now.weekday + (nextWeek ? 7 : 0));
    } else if (!RegExp('课|安排|日程|复习|学习|计划|今天|明天|后天|昨天|自习').hasMatch(q)) {
      return _Line('想查哪一天的课，还是准备一份复习计划？可以试试问“明天有哪些课”或“这周哪天没课”。');
    }
    return _Line(
      timetable(day, planning: style == _Style.plan || RegExp('复习|计划|学习|自习').hasMatch(q)),
      schedule: true,
    );
  }
}

extension _Palette on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get muted => dark ? const Color(0xffb0bcc8) : const Color(0xff566676);
  Color get tint =>
      Color.alphaBlend(colors.primary.withValues(alpha: dark ? .16 : .08), colors.surface);
}

const _heading = TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600);
const _body = TextStyle(fontSize: 16, height: 1.5);
const _corner = BorderRadius.all(Radius.circular(8));

class _Avatar extends StatelessWidget {
  const _Avatar(this.thread);
  final _Thread thread;

  @override
  Widget build(BuildContext context) {
    final label = thread.group || thread.title.endsWith('老师')
        ? thread.title.characters.first
        : thread.title.characters.last;
    final hue = (label.runes.first * 47 % 360).toDouble();
    final ink = HSLColor.fromAHSL(1, hue, .56, context.dark ? .77 : .32).toColor();
    return ExcludeSemantics(
      child: Container(
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Color.alphaBlend(ink.withValues(alpha: .13), context.colors.surface),
          borderRadius: _corner,
        ),
        child: thread.icon != null
            ? Icon(thread.icon, color: ink, size: 24)
            : FittedBox(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: ink),
                ),
              ),
      ),
    );
  }
}

class _Directory extends StatefulWidget {
  const _Directory({super.key, required this.page, required this.onOpen});
  final String page;
  final ValueChanged<String> onOpen;

  @override
  State<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends State<_Directory> {
  final _search = TextEditingController();
  bool _unreadOnly = false;
  _Thread? _selected;

  bool get history => widget.page == '对话记录';
  bool get contacts => widget.page == '通讯录';
  bool get inbox => widget.page == '消息';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(_Thread thread, bool split) {
    FocusScope.of(context).unfocus();
    if (history) {
      _book.open(thread);
      widget.onOpen('AI 助手');
      return;
    }
    _book.change(() {
      thread.unread = 0;
      _selected = thread;
      _unreadOnly = false;
    });
    if (split) return;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      clipBehavior: Clip.antiAlias,
      backgroundColor: context.colors.surface,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: FractionallySizedBox(
          heightFactor: .94,
          child: SafeArea(
            top: false,
            child: ListenableBuilder(
              listenable: _book,
              builder: (_, _) => _Conversation(thread: thread, onOpen: widget.onOpen, sheet: true),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tools(BuildContext context) {
    final hint = switch (widget.page) {
      '对话记录' => '搜索对话',
      '通讯录' => '搜索联系人',
      '群聊' => '搜索群聊或成员',
      _ => '搜索消息',
    };
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            style: const TextStyle(fontSize: 16),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              hintText: hint,
              hintStyle: TextStyle(color: context.muted),
              prefixIcon: const Icon(Icons.search_rounded, size: 22),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清空搜索',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => setState(_search.clear),
                    ),
              focusedBorder: OutlineInputBorder(
                borderRadius: _corner,
                borderSide: BorderSide(color: context.colors.primary),
              ),
            ),
          ),
        ),
        if (inbox) ...[
          const SizedBox(width: 4),
          IconButton(
            tooltip: _unreadOnly ? '查看全部消息' : '只看未读消息',
            isSelected: _unreadOnly,
            selectedIcon: const Icon(Icons.mark_email_unread),
            icon: const Icon(Icons.mark_email_unread_outlined),
            onPressed: () => setState(() => _unreadOnly = !_unreadOnly),
          ),
          IconButton(
            tooltip: '全部标为已读',
            icon: const Icon(Icons.done_all_rounded),
            onPressed: () => _book.change(() {
              for (final row in [..._book.groups, ..._book.people]) {
                row.unread = 0;
              }
              _unreadOnly = false;
            }),
          ),
        ],
        if (history)
          IconButton(
            tooltip: '新对话',
            icon: const Icon(Icons.edit_square),
            onPressed: () => _open(_Thread.chat(), false),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final entries = switch (widget.page) {
      '通讯录' => _book.people,
      '群聊' => _book.groups,
      '对话记录' => _book.history,
      _ => [..._book.people, ..._book.groups],
    };
    final rows = entries
        .where((t) => (!_unreadOnly || t.unread > 0) && (query.isEmpty || t.matches(query)))
        .toList();
    if (!contacts) {
      rows.sort(
        (a, b) => a.pinned == b.pinned
            ? b.lines.last.time.compareTo(a.lines.last.time)
            : a.pinned
            ? -1
            : 1,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final split =
            !history &&
            constraints.maxWidth >= (MediaQuery.textScalerOf(context).scale(16) > 22 ? 840 : 680);
        final selected = history
            ? _book.current
            : split
            ? (rows.contains(_selected) ? _selected : rows.firstOrNull)
            : null;
        final list = Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: constraints.maxHeight * .6),
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
                child: _tools(context),
              ),
            ),
            Expanded(
              child: ListView.builder(
                primary: false,
                key: PageStorageKey('directory-${widget.page}'),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: rows.isEmpty ? 1 : rows.length,
                itemBuilder: (context, index) {
                  if (rows.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(28),
                      child: Text(
                        query.isNotEmpty
                            ? '没有找到匹配的内容，换个词试试。'
                            : _unreadOnly
                            ? '消息都读完了'
                            : '还没有对话，点右上角开始新对话。',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.muted),
                      ),
                    );
                  }
                  final row = rows[index];
                  return _Entry(
                    key: ObjectKey(row),
                    thread: row,
                    selected: row == selected,
                    contact: contacts,
                    onTap: () => _open(row, split),
                  );
                },
              ),
            ),
          ],
        );
        if (!split) {
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: list),
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: (constraints.maxWidth * .36).clamp(284, 390), child: list),
            const VerticalDivider(width: 1),
            Expanded(
              child: selected == null
                  ? Icon(Icons.forum_outlined, size: 48, color: context.colors.outline)
                  : _Conversation(
                      key: ObjectKey(selected),
                      thread: selected,
                      onOpen: widget.onOpen,
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    super.key,
    required this.thread,
    required this.selected,
    required this.contact,
    required this.onTap,
  });

  final _Thread thread;
  final bool selected, contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = thread;
    final history = t.assistant;
    final unread = !contact && t.unread > 0;
    final large = MediaQuery.textScalerOf(context).scale(16) > 22;
    final time = Text(
      _stamp(t.lines.last.time),
      style: TextStyle(fontSize: 13, color: context.muted),
    );
    final preview = contact ? t.subtitle : t.preview;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? context.tint : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(14, 13, history ? 4 : 14, 13),
            child: Row(
              children: [
                if (!large) ...[
                  if (history)
                    Icon(Icons.chat_bubble_outline_rounded, color: context.muted, size: 22)
                  else
                    _Avatar(t),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              t.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: _heading.copyWith(
                                fontWeight: unread ? FontWeight.w700 : FontWeight.w600,
                              ),
                            ),
                          ),
                          if (!contact && t.pinned)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Icon(
                                Icons.push_pin_rounded,
                                size: 16,
                                color: context.muted,
                                semanticLabel: '已置顶',
                              ),
                            ),
                          if (!large && !contact) time,
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, height: 1.45, color: context.muted),
                            ),
                          ),
                          if (unread) ...[
                            const SizedBox(width: 6),
                            Badge(label: Text('${t.unread}', semanticsLabel: '${t.unread} 条未读消息')),
                          ],
                        ],
                      ),
                      if (large && !contact) time,
                    ],
                  ),
                ),
                if (contact) Icon(Icons.chevron_right, color: context.muted),
                if (history) _HistoryActions(t),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryActions extends StatelessWidget {
  const _HistoryActions(this.thread);
  final _Thread thread;

  Future<void> _edit(BuildContext context, String action) async {
    if (action == 'pin') {
      _book.change(() => thread.pinned = !thread.pinned);
      return;
    }
    final rename = action == 'rename';
    var title = thread.title;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: Text(rename ? '重命名对话' : '删除这段对话？'),
          content: rename
              ? TextFormField(
                  autofocus: true,
                  initialValue: thread.title,
                  maxLength: 40,
                  onChanged: (s) => update(() => title = s.trim()),
                  onFieldSubmitted: (_) {
                    if (title.isNotEmpty) Navigator.pop(context, true);
                  },
                  decoration: const InputDecoration(labelText: '对话名称'),
                )
              : Text('“${thread.title}”中的全部消息将被删除。'),
          actions: [
            OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
            OutlinedButton(
              onPressed: title.isEmpty ? null : () => Navigator.pop(context, true),
              style: rename
                  ? null
                  : OutlinedButton.styleFrom(foregroundColor: context.colors.error),
              child: Text(rename ? '保存' : '删除'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true) return;
    _book.change(() {
      if (rename) {
        thread.title = title;
      } else {
        _book.history.remove(thread);
        if (_book.current == thread) _book.current = _Thread.chat();
      }
    });
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: '对话操作',
    icon: const Icon(Icons.more_horiz),
    onSelected: (value) => _edit(context, value),
    itemBuilder: (_) => [
      PopupMenuItem(value: 'pin', child: Text(thread.pinned ? '取消置顶' : '置顶')),
      const PopupMenuItem(value: 'rename', child: Text('重命名')),
      const PopupMenuItem(value: 'delete', child: Text('删除对话')),
    ],
  );
}

class _Conversation extends StatefulWidget {
  const _Conversation({super.key, required this.thread, required this.onOpen, this.sheet = false});

  final _Thread thread;
  final ValueChanged<String> onOpen;
  final bool sheet;

  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation> {
  _Thread get thread => widget.thread;
  bool get ai => thread.assistant;
  late final _input = TextEditingController(text: thread.draft);
  final _scroll = ScrollController(keepScrollOffset: false);
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _submit([String? prompt]) {
    final text = (prompt ?? _input.text).trim();
    final composing = _input.value.composing;
    if (text.isEmpty || (composing.isValid && !composing.isCollapsed)) return;
    if (prompt == null) _input.clear();
    _book.add(thread, text);
    thread.draft = _input.text;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _calendar() async {
    if (ai) {
      final date = await showDatePicker(
        context: context,
        initialDate: DateTime.now(),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100, 12, 31),
        helpText: '选择上课日期',
      );
      if (mounted && date != null) _submit('${date.year}年${_day(date)}有哪些课？');
      return;
    }
    final summary = _book.timetable(DateTime.now());
    final insert = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('今日安排'),
        content: Text(summary, style: _body),
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('关闭')),
          OutlinedButton(onPressed: () => Navigator.pop(context, true), child: const Text('填入消息')),
        ],
      ),
    );
    if (!mounted || insert != true) return;
    final value = [_input.text, summary].where((s) => s.isNotEmpty).join('\n');
    _input.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    thread.draft = value;
    _focus.requestFocus();
  }

  void _showMembers() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('群成员（${thread.members.length + 1}）'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('我'),
              leading: Icon(Icons.person_outline),
            ),
            for (final m in thread.members)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _Avatar(m),
                title: Text(m.title),
                subtitle: Text(m.detail),
              ),
          ],
        ),
        actions: [OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('关闭'))],
      ),
    );
  }

  Widget _header(BuildContext context) {
    if (ai) {
      return Row(
        children: [
          IconButton(
            tooltip: '对话记录',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => widget.onOpen('对话记录'),
          ),
          Expanded(
            child: thread.lines.isEmpty
                ? const SizedBox.shrink()
                : Tooltip(
                    message: thread.title,
                    child: Text(
                      thread.title,
                      style: _heading,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
          ),
          IconButton(
            tooltip: '模型设置',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => widget.onOpen('模型设置'),
          ),
          IconButton(
            tooltip: '新对话',
            icon: const Icon(Icons.edit_square),
            onPressed: thread.lines.isEmpty ? null : () => _book.open(_Thread.chat()),
          ),
        ],
      );
    }
    return Material(
      color: context.colors.surface,
      child: Row(
        children: [
          const SizedBox(width: 14),
          Expanded(
            child: Tooltip(
              message: '${thread.title} · ${thread.subtitle}',
              child: Text(
                thread.group ? '${thread.title} (${thread.members.length + 1})' : thread.title,
                style: _heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (thread.group)
            IconButton(
              tooltip: '查看群成员',
              onPressed: _showMembers,
              icon: const Icon(Icons.people_outline_rounded),
            ),
          IconButton(
            tooltip: thread.pinned ? '取消置顶' : '置顶聊天',
            isSelected: thread.pinned,
            selectedIcon: const Icon(Icons.push_pin),
            icon: const Icon(Icons.push_pin_outlined),
            onPressed: () => _book.change(() => thread.pinned = !thread.pinned),
          ),
          if (widget.sheet)
            IconButton(
              tooltip: '关闭会话',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    );
  }

  Widget _welcome(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) => SingleChildScrollView(
        primary: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: bounds.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome_outlined, size: 44, color: context.colors.primary),
                  const SizedBox(height: 16),
                  Text(
                    '想先聊些什么？',
                    style: Theme.of(
                      context,
                    ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (_book.suggestions) ...[
                    const SizedBox(height: 22),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        for (final label in ['今天有哪些课？', '这周哪天没课？', '帮我安排复习'])
                          OutlinedButton(onPressed: () => _submit(label), child: Text(label)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _timeline(BuildContext context) {
    if (thread.lines.isEmpty) return _welcome(context);
    return ListView.builder(
      primary: false,
      controller: _scroll,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      itemCount: thread.lines.length,
      itemBuilder: (context, offset) {
        final i = thread.lines.length - offset - 1;
        final line = thread.lines[i];
        final showTime =
            !ai && (i == 0 || line.time.difference(thread.lines[i - 1].time).inMinutes >= 10);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showTime)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  DateUtils.isSameDay(line.time, DateTime.now())
                      ? _clock(line.time)
                      : '${_day(line.time)}  ${_clock(line.time)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: context.muted),
                ),
              ),
            _Bubble(line, thread, widget.onOpen),
          ],
        );
      },
    );
  }

  Widget _composer(BuildContext context, bool short) {
    final stacked = ai && !short;
    final input = TextField(
      controller: _input,
      focusNode: _focus,
      style: _body,
      minLines: 1,
      maxLines: short ? 1 : 3,
      textInputAction: TextInputAction.done,
      onChanged: (v) => thread.draft = v,
      onSubmitted: (_) => _submit(),
      onTapOutside: (_) => _focus.unfocus(),
      decoration: InputDecoration(
        isDense: true,
        filled: false,
        border: InputBorder.none,
        hintText: ai ? '问问课程或学习安排' : '写一条示例消息',
        hintMaxLines: 1,
        hintStyle: TextStyle(color: context.muted),
        contentPadding: EdgeInsets.symmetric(horizontal: stacked ? 10 : 4, vertical: 10),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 4, 12, short ? 4 : 12),
      child: ListenableBuilder(
        listenable: _focus,
        builder: (context, child) => Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ai ? 22 : 12),
            color: context.colors.surface,
            border: Border.all(
              color: _focus.hasFocus ? context.colors.primary : context.colors.outline,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: child,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (stacked) input,
            Row(
              children: [
                IconButton(
                  tooltip: ai ? '按日期查课' : '查看今日安排',
                  icon: const Icon(Icons.calendar_today_outlined, size: 21),
                  onPressed: _calendar,
                ),
                if (stacked)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => widget.onOpen('模型设置'),
                        icon: const Icon(Icons.expand_more, size: 18),
                        iconAlignment: IconAlignment.end,
                        label: Text(
                          _book.style.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  )
                else
                  Expanded(child: input),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _input,
                  builder: (context, value, _) => IconButton.filled(
                    tooltip: ai ? '提问' : '添加示例消息',
                    onPressed: value.text.trim().isEmpty ? null : () => _submit(),
                    icon: Icon(ai ? Icons.arrow_upward_rounded : Icons.add_rounded),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ai
          ? context.colors.surface
          : context.dark
          ? const Color(0xff191919)
          : const Color(0xfff2f4f6),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: LayoutBuilder(
            builder: (context, box) {
              final short =
                  box.maxHeight < 330 ||
                  (box.maxHeight < 440 && MediaQuery.textScalerOf(context).scale(16) > 22);
              return Column(
                children: [
                  if (box.maxHeight > 155) _header(context),
                  Expanded(child: _timeline(context)),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: box.maxHeight * (short ? .65 : .56)),
                    child: SingleChildScrollView(primary: false, child: _composer(context, short)),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.line, this.thread, this.onOpen);
  final _Line line;
  final _Thread thread;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final text = SelectionArea(child: Text(line.text, style: _body));
    final ai = thread.assistant;
    final mine = line.mine;
    if (ai && !mine) {
      return Semantics(
        liveRegion: thread.lines.last == line,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(2, 4, 2, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              text,
              if (line.schedule) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => onOpen('课程表'),
                  icon: const Icon(Icons.calendar_month_outlined, size: 18),
                  label: const Text('查看课程表'),
                ),
              ],
            ],
          ),
        ),
      );
    }
    final background = ai
        ? (context.dark ? const Color(0xff272729) : const Color(0xffeeeeef))
        : mine
        ? Color.alphaBlend(
            context.colors.primary.withValues(alpha: context.dark ? .24 : .12),
            context.colors.surface,
          )
        : context.dark
        ? const Color(0xff2c2c2c)
        : Colors.white;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mine && !thread.group) ...[_Avatar(thread), const SizedBox(width: 8)],
          Flexible(
            child: Column(
              crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (line.author.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(line.author, style: TextStyle(fontSize: 14, color: context.muted)),
                  ),
                Container(
                  constraints: BoxConstraints(maxWidth: ai ? 640 : 480),
                  padding: ai
                      ? const EdgeInsets.symmetric(horizontal: 16, vertical: 11)
                      : const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(ai ? 21 : 6),
                    border: ai ? null : Border.all(color: context.colors.outlineVariant),
                  ),
                  child: text,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Preferences extends StatelessWidget {
  const _Preferences(this.onOpen);
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    Widget group(String title, List<Widget> rows) => Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: _heading)),
          const SizedBox(height: 10),
          Material(
            color: context.colors.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: context.colors.outlineVariant),
            ),
            child: Column(children: rows),
          ),
        ],
      ),
    );
    Widget toggle(String title, bool value, ValueChanged<bool> change) => SwitchListTile(
      title: Text(title),
      value: value,
      onChanged: (next) => _book.change(() => change(next)),
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          primary: false,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            group('回答方式', [
              RadioGroup<_Style>(
                groupValue: _book.style,
                onChanged: (v) {
                  if (v != null) _book.change(() => _book.style = v);
                },
                child: Column(
                  children: [
                    for (final option in _Style.values)
                      RadioListTile<_Style>(
                        value: option,
                        title: Text(option.label, style: _heading),
                        subtitle: Text(
                          option.description,
                          style: TextStyle(color: context.muted, height: 1.5),
                        ),
                        selected: option == _book.style,
                        selectedTileColor: context.tint,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                  ],
                ),
              ),
            ]),
            group('课程信息', [
              toggle('显示上课地点', _book.showRoom, (v) => _book.showRoom = v),
              toggle('显示任课老师', _book.showTeacher, (v) => _book.showTeacher = v),
            ]),
            group('对话偏好', [toggle('新对话显示快捷提问', _book.suggestions, (v) => _book.suggestions = v)]),
            group('回答预览', [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _book.timetable(DateTime(2026, 11, 2), planning: _book.style == _Style.plan),
                  style: _body,
                ),
              ),
            ]),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => _book.change(() {
                    _book.style = _Style.brief;
                    _book.showRoom = true;
                    _book.showTeacher = false;
                    _book.suggestions = true;
                  }),
                  child: const Text('恢复默认'),
                ),
                OutlinedButton.icon(
                  onPressed: () => onOpen('AI 助手'),
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: const Text('继续对话'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
