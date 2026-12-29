part of 'main.dart';

extension _Calendar on _WorkspaceState {
  String get _key => 'journal.${diaryDateKey(date)}';
  DiaryEntry? entry(String key) {
    try {
      final json = prefs.getString(key);
      return json == null ? null : DiaryEntry.fromJson(jsonDecode(json));
    } on Object {
      return null;
    }
  }

  Future<void> chooseDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (selected != null && mounted) moveDate(selected);
  }

  Widget calendar() {
    if (page == '日记记录') {
      final keys =
          prefs.getKeys().where((key) => key.startsWith('journal.')).toList()
            ..sort((a, b) => b.compareTo(a));
      return frame([
        if (keys.isEmpty)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: Text('还没有日记')),
          ),
        for (final key in keys)
          if (entry(key) case final item?)
            _Card(
              child: ListTile(
                title: Text(
                  item.displayTitle.isEmpty ? item.date : item.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${item.date}   ${item.body}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(CupertinoIcons.chevron_right),
                onTap: () {
                  moveDate(diaryDate(item.date));
                  open('今日笺');
                },
              ),
            ),
      ]);
    }
    final colors = Theme.of(context).colorScheme;
    final today = page == '日历';
    final list = coursesOn(date);
    final journal = entry(_key);
    return frame([
      _Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    date.day.toString().padLeft(2, '0'),
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 46,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${date.year}年${date.month}月',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(_weekday(date)),
                      ],
                    ),
                  ),
                  if (!today)
                    IconButton(
                      tooltip: '日记记录',
                      onPressed: () => open('日记记录'),
                      icon: const Icon(CupertinoIcons.book),
                    ),
                  if (today)
                    IconButton(
                      tooltip: '今日笺',
                      onPressed: () => open('今日笺'),
                      icon: const Icon(CupertinoIcons.square_pencil),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (today && !wide)
                Row(
                  children: [
                    for (int i = 1; i <= 7; i++) Expanded(child: _mobileDay(i)),
                  ],
                ),
              if (!today || wide)
                Wrap(
                  spacing: 8,
                  runSpacing: 5,
                  children: [
                    OutlinedButton(
                      onPressed: () => shift(-1),
                      child: const Text('前一天'),
                    ),
                    OutlinedButton(
                      onPressed: chooseDate,
                      child: const Text('选择日期'),
                    ),
                    OutlinedButton(
                      onPressed: () => shift(1),
                      child: const Text('后一天'),
                    ),
                    OutlinedButton(
                      onPressed: () => moveDate(DateTime.now()),
                      child: const Text('今天'),
                    ),
                  ],
                ),
              if (today && !wide)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: () => shift(-7),
                      tooltip: '上一周',
                      icon: const Icon(CupertinoIcons.chevron_left, size: 18),
                    ),
                    Flexible(
                      child: TextButton(
                        onPressed: chooseDate,
                        child: Text(
                          _term(date),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => shift(7),
                      tooltip: '下一周',
                      icon: const Icon(CupertinoIcons.chevron_right, size: 18),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      if (!today)
        _Editor(
          key: ValueKey(_key),
          wide: wide,
          initial: journal ?? DiaryEntry.empty(date),
          save: (e) => e.isEmpty
              ? prefs.remove('journal.${e.date}')
              : prefs.setString('journal.${e.date}', jsonEncode(e.toJson())),
        )
      else ...[
        Row(
          children: [
            const Expanded(
              child: Text(
                '课程安排',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
              ),
            ),
            OutlinedButton(
              onPressed: () => open('课程表'),
              child: const Text('完整课表'),
            ),
          ],
        ),
        _Card(
          child: Column(
            children: [
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(child: Text('当天暂无课程')),
                ),
              for (final (i, course) in list.indexed) ...[
                if (i > 0) const Divider(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 68,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.eventStart,
                              style: TextStyle(
                                color: colors.primary,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              course.eventEnd,
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.courseName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text('${course.classroom}   ${course.teacher}'),
                            if (prefs.getBool('groups') ?? true)
                              Text(
                                course.teachingClass,
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (prefs.getBool('journal') ?? true)
          _Card(
            child: ListTile(
              leading: const Icon(CupertinoIcons.book),
              title: const Text('今日笺'),
              subtitle: Text(
                journal == null
                    ? '记下今天的故事'
                    : journal.displayTitle.isEmpty
                    ? journal.body
                    : journal.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(CupertinoIcons.chevron_right, size: 17),
              onTap: () => open('今日笺'),
            ),
          ),
      ],
    ]);
  }

  Widget _mobileDay(int i) {
    final d = DateTime(date.year, date.month, date.day + i - date.weekday);
    final active = i == date.weekday;
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: active ? colors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () => moveDate(d),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Text(
            '${_weekdays[i - 1]}\n${d.day}',
            textAlign: TextAlign.center,
            style: TextStyle(
              height: 1.55,
              color: active ? colors.onPrimary : colors.onSurface,
              fontWeight: active ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  Widget frame(List<Widget> children) => SingleChildScrollView(
    key: PageStorageKey('frame-$page'),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: EdgeInsets.fromLTRB(wide ? 24 : 14, 14, wide ? 24 : 14, 34),
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i != 0) const SizedBox(height: 16),
              child,
            ],
          ],
        ),
      ),
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({
    super.key,
    required this.initial,
    required this.wide,
    required this.save,
  });
  final DiaryEntry initial;
  final bool wide;
  final Future<bool> Function(DiaryEntry) save;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final title = TextEditingController(text: widget.initial.title);
  late final body = TextEditingController(text: widget.initial.body);
  bool reading = false;
  String status = '';
  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final draft = widget.initial.edit(title: title.text, body: body.text);
    final ok = await widget.save(draft);
    if (mounted && draft.body == body.text && draft.title == title.text) {
      setState(() => status = ok ? '已保存' : '保存失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title.text, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        SelectableText(
          body.text,
          style: const TextStyle(height: 1.8, fontSize: 17),
        ),
      ],
    );
    final editor = Column(
      children: [
        TextField(
          controller: title,
          onChanged: (_) => setState(() => status = ''),
          decoration: const InputDecoration(
            labelText: '标题',
            hintText: '给今天起个名字',
          ),
        ),
        const Divider(height: 20),
        TextField(
          controller: body,
          onChanged: (_) => setState(() => status = ''),
          minLines: 9,
          maxLines: null,
          decoration: const InputDecoration(
            labelText: '正文',
            hintText: '写下今天的故事',
            alignLabelWithHint: true,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!widget.wide)
              OutlinedButton(
                onPressed: () => setState(() => reading = !reading),
                child: Text(reading ? '返回编辑' : '纯净阅读'),
              ),
            OutlinedButton(onPressed: save, child: const Text('保存')),
            Text(status),
          ],
        ),
        const SizedBox(height: 10),
        _Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: widget.wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: editor),
                      const SizedBox(width: 28),
                      Expanded(child: preview),
                    ],
                  )
                : reading
                ? preview
                : editor,
          ),
        ),
      ],
    );
  }
}
