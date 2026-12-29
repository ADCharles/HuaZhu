part of '../services.dart';

const _rooms = {
  '青禾苑 A 栋': ['306', '307', '308'],
  '青禾苑 B 栋': ['201', '202', '203'],
  '星影苑 C 栋': ['401', '402', '403'],
};

class _Meter extends StatefulWidget {
  const _Meter({this.initialSection = 0});
  final int initialSection;

  @override
  State<_Meter> createState() => _MeterState();
}

class _MeterState extends State<_Meter> {
  var building = _rooms.keys.first;
  var room = _rooms.values.first.first;
  late int section = widget.initialSection;
  var amount = 30;
  static const price = .55;

  @override
  Widget build(BuildContext context) {
    final id =
        _rooms.keys.toList().indexOf(building) * 3 +
        _rooms[building]!.indexOf(room);
    final balance = 37.26 + 3.07 * id;
    final units = [
      for (final v in [2.4, 3.1, 2.7, 3.2, 4.5, 3.9, 2.6]) v + id * .2,
    ];
    final average = units.reduce((a, b) => a + b) / units.length;
    final peak = units.reduce(math.max);
    final days = (balance / price / average).floor();
    final start = DateTime.utc(2026, 10, 28);
    return _column([
      _bar([
        _pick(
          context,
          '选择楼栋',
          building,
          _rooms.keys,
          (v) => setState(() {
            building = v;
            room = _rooms[v]!.first;
          }),
        ),
        _pick(
          context,
          '选择房间',
          room,
          _rooms[building]!,
          (v) => setState(() => room = v),
          label: (v) => '$v 室',
        ),
      ]),
      _gap,
      _panel(context, [
        Text('$building $room 室', style: _secondary(context)),
        _gap,
        _grid(
          [
            for (final (label, value) in [
              ('电费余额', '¥ ${balance.toStringAsFixed(2)}'),
              ('剩余电量', '${(balance / price).toStringAsFixed(1)} 度'),
              ('日均用电', '${average.toStringAsFixed(2)} 度'),
              ('预计可用', '$days 天'),
            ])
              _column([
                Text(label, style: _secondary(context)),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: _bold.copyWith(
                    color: context.accent,
                    fontSize: 21,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ]),
          ],
          minWidth: 112,
          gap: 18,
        ),
      ]),
      const SizedBox(height: 18),
      _segments(
        context,
        const ['用电记录', '充值记录', '充值试算'],
        section,
        (i) => setState(() => section = i),
      ),
      _gap,
      if (section == 0)
        _section(
          context,
          '近七天用电',
          _column([
            for (final (i, unit) in units.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(_day(start.add(Duration(days: i)))),
                    ),
                    Expanded(
                      flex: 5,
                      child: ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: unit / peak,
                          minHeight: 9,
                          borderRadius: BorderRadius.circular(5),
                          color: context.accent,
                          backgroundColor: context.track,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        '${unit.toStringAsFixed(1)} 度',
                        textAlign: TextAlign.end,
                        style: _bold.copyWith(fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
          ]),
          '合计 ${(average * units.length).toStringAsFixed(1)} 度',
        )
      else if (section == 1)
        _panel(context, [
          _fields(context, {
            '10 月 26 日': '到账 ${30 + id * 5} 元',
            '10 月 9 日': '到账 50 元',
            '9 月 8 日': '到账 ${80 + id * 5} 元',
          }),
        ])
      else
        _panel(context, [
          _heading(context, '充值金额', '电价 0.55 元 / 度'),
          _gap,
          _segments(
            context,
            const ['10 元', '30 元', '50 元', '100 元'],
            [10, 30, 50, 100].indexOf(amount),
            (i) => setState(() => amount = [10, 30, 50, 100][i]),
          ),
          _gap,
          _fields(context, {
            '可购电量': '${(amount / price).toStringAsFixed(1)} 度',
            '充值后余额': '${(amount + balance).toStringAsFixed(2)} 元',
            '预计可用': '${((balance + amount) / price / average).floor()} 天',
          }),
        ]),
    ]);
  }
}

typedef _Template = ({
  String type,
  String status,
  String reason,
  String place,
  String contact,
});

final _templates = <String, _Template>{
  '回家探亲': (
    type: '事假',
    status: '离校离市',
    reason: '周末回家探亲',
    place: '晴岚市',
    contact: '夏知秋',
  ),
  '参加竞赛': (
    type: '其他',
    status: '在校',
    reason: '参加程序设计竞赛集训',
    place: '',
    contact: '林远川',
  ),
};

final _forms = <Map<String, String>>[
  {
    '请假类型': '事假',
    '开始时间': '2026-10-16 13:30',
    '结束时间': '2026-10-16 17:00',
    '是否离校': '在校',
    '请假事由': '参加校内志愿服务培训',
    '状态': '已销假',
  },
];

Widget _leaveHistory(BuildContext context) => _column([
  for (final form in _forms) ...[
    _entry(
      context,
      Icons.event_note_outlined,
      '${form["请假类型"]} · ${form["状态"]}',
      () => _show(context, '请假单', _fields(context, form)),
      detail: '${form["开始时间"]} 至 ${form["结束时间"]}',
    ),
    _gap,
  ],
]);

class _LeaveForm extends StatefulWidget {
  const _LeaveForm();

  @override
  State<_LeaveForm> createState() => _LeaveFormState();
}

class _LeaveFormState extends State<_LeaveForm> {
  final _formAnchor = GlobalKey();
  final _issueAnchor = GlobalKey();
  final reason = TextEditingController();
  final place = TextEditingController();
  final template = TextEditingController();
  String type = '事假';
  String status = '在校';
  String contact = '夏知秋';
  String? warning;
  late DateTime start, end;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    start = DateTime(now.year, now.month, now.day + 1, 8);
    end = start.copyWith(hour: 17);
  }

  @override
  void dispose() {
    reason.dispose();
    place.dispose();
    template.dispose();
    super.dispose();
  }

  String _hm(DateTime date) => '${_two(date.hour)}:${_two(date.minute)}';
  String _stamp(DateTime date) => '${_ymd(date)} ${_hm(date)}';

  Future<void> _choose(bool first, bool date) async {
    var value = first ? start : end;
    final label = first ? '开始' : '结束';
    if (date) {
      final when = await showDatePicker(
        context: context,
        helpText: '选择$label日期',
        cancelText: '取消',
        confirmText: '确定',
        initialDate: value,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        initialEntryMode: DatePickerEntryMode.calendarOnly,
      );
      if (!mounted || when == null) return;
      value = when.copyWith(hour: value.hour, minute: value.minute);
    } else {
      final when = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(value),
        helpText: '选择$label时间',
        cancelText: '取消',
        confirmText: '确定',
        hourLabelText: '时',
        minuteLabelText: '分',
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
      );
      if (!mounted || when == null) return;
      value = value.copyWith(hour: when.hour, minute: when.minute);
    }
    setState(() {
      if (first) {
        start = value;
        if (end.isBefore(start)) end = start.add(const Duration(hours: 1));
      } else {
        end = value;
      }
      warning = null;
    });
  }

  void _reveal(GlobalKey anchor) {
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final field = anchor.currentContext;
      if (field == null) return;
      Scrollable.ensureVisible(
        field,
        duration: field.motion(180),
        curve: _curve,
      );
    });
  }

  void _apply(_Template entry) {
    setState(() {
      type = entry.type;
      status = entry.status;
      contact = entry.contact;
      reason.text = entry.reason;
      place.text = entry.place;
      warning = null;
    });
    _reveal(_formAnchor);
  }

  void _save({required bool asTemplate}) {
    final away = status != '在校';
    final name = template.text.trim().isEmpty
        ? '请假模板 ${_templates.length + 1}'
        : template.text.trim();
    String? issue;
    if (!asTemplate && !end.isAfter(start)) {
      issue = '请选择晚于开始时间的结束时间';
    } else if (away && place.text.trim().isEmpty) {
      issue = '请填写离校目的地';
    } else if (reason.text.trim().isEmpty) {
      issue = '请填写请假事由';
    } else if (asTemplate && _templates.containsKey(name)) {
      issue = '已有同名模板，请换一个名称';
    }
    setState(() => warning = issue);
    if (issue != null) {
      _reveal(_issueAnchor);
      return;
    }
    if (asTemplate) {
      setState(() {
        _templates[name] = (
          type: type,
          status: status,
          contact: contact,
          place: place.text.trim(),
          reason: reason.text.trim(),
        );
        template.clear();
      });
      return;
    }
    final form = {
      '请假类型': type,
      '开始时间': _stamp(start),
      '结束时间': _stamp(end),
      '是否离校': status,
      if (away) ...{'目的地': place.text.trim(), '紧急联系人': contact},
      '请假事由': reason.text.trim(),
      '状态': '草稿',
    };
    _forms.insert(0, form);
    _show(context, '请假单已保存', _fields(context, form));
  }

  Future<void> _remove(String name) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('删除请假模板'),
        content: Text('确定删除“$name”吗？'),
        actions: [
          _action(context, '取消', () => Navigator.pop(context, false)),
          _action(context, '删除模板', () => Navigator.pop(context, true)),
        ],
      ),
    );
    if (mounted && remove == true) setState(() => _templates.remove(name));
  }

  @override
  Widget build(BuildContext context) {
    final span = end.difference(start);
    final review = switch (span.inMinutes) {
      <= 0 => '结束时间需晚于开始时间',
      <= 1440 => '一天以内',
      <= 2880 => '一至两天',
      <= 20160 => '两天以上至十四天',
      _ => '十五天及以上',
    };
    Widget field(String label, Widget input) => _column([
      Text(label, style: _secondary(context)),
      const SizedBox(height: 6),
      input,
    ]);
    final content = _column([
      SizedBox(key: _formAnchor),
      _bar([
        _pick(context, '请假类型', type, const [
          '事假',
          '病假',
          '丧假',
          '其他',
        ], (v) => setState(() => type = v)),
        _pick(
          context,
          '是否离校',
          status,
          const ['在校', '离校不离市', '离校离市'],
          (v) => setState(() {
            status = v;
            warning = null;
          }),
        ),
        _action(context, '请假记录', () => _open(context, '请假记录')),
      ]),
      _gap,
      _grid([
        for (final (label, date, first) in [
          ('开始', start, true),
          ('结束', end, false),
        ]) ...[
          field(
            '$label日期',
            _action(context, _ymd(date), () => _choose(first, true)),
          ),
          field(
            '$label时间',
            _action(context, _hm(date), () => _choose(first, false)),
          ),
        ],
      ], minWidth: 133),
      _gap,
      _fields(context, {
        '请假审批': review,
        if (span.inMinutes > 0)
          '时长': '${span.inHours} 小时 ${span.inMinutes % 60} 分钟',
      }),
      if (status != '在校') ...[
        _gap,
        TextField(controller: place, decoration: _decoration(context, '目的地')),
        _gap,
        _bar([
          const Text('紧急联系人'),
          _pick(context, '紧急联系人', contact, const [
            '夏知秋',
            '林远川',
          ], (v) => setState(() => contact = v)),
        ]),
      ],
      const SizedBox(height: 16),
      TextField(
        controller: reason,
        minLines: 3,
        maxLines: 6,
        decoration: _decoration(
          context,
          '请假事由',
        ).copyWith(alignLabelWithHint: true),
      ),
      if (warning != null) ...[
        _gap,
        Semantics(
          key: _issueAnchor,
          liveRegion: true,
          child: Text(
            warning!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ],
      _gap,
      _bar([_action(context, '保存请假单', () => _save(asTemplate: false))]),
    ]);
    final templates = _column([
      _heading(context, '已保存模板', '${_templates.length} 个'),
      for (final pair in _templates.entries) ...[
        _gap,
        _entry(
          context,
          Icons.article_outlined,
          pair.key,
          () => _apply(pair.value),
          detail: '${pair.value.type} · ${pair.value.reason}',
          trailing: IconButton(
            tooltip: '删除模板',
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
            onPressed: () => _remove(pair.key),
          ),
        ),
      ],
      const SizedBox(height: 18),
      TextField(
        controller: template,
        decoration: _decoration(context, '模板名称（可选）'),
      ),
      _gap,
      _bar([_action(context, '保存模板', () => _save(asTemplate: true))]),
    ]);
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth < 900
          ? _column([content, const SizedBox(height: 20), templates])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: content),
                const SizedBox(width: 28),
                Expanded(child: templates),
              ],
            ),
    );
  }
}
