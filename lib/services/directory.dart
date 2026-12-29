part of '../services.dart';

const _groups = {
  '学工服务': {
    '日常事务': ['快速请假', '请假记录', '宿舍成员', '活动报名', '学工通知'],
    '奖助管理': ['我的奖学金', '勤工助学', '困难认定', '我的奖状'],
    '成长档案': ['体测成绩', '综测信息', '志愿服务', '社会实践', '学科竞赛'],
  },
  '学工信息': {
    '': [
      '学籍信息',
      '家庭信息',
      '宿舍成员',
      '入学登记表',
      '学籍异动',
      '体测成绩',
      '我的奖学金',
      '综测信息',
      '我的奖状',
      '学科竞赛',
      '技能证书',
      '社会实践',
      '社会工作',
    ],
  },
  '增强插件': {
    '': ['快速评教', '快速辅导员评价', '快速学生互评', '快速请假', '电费充值', '校园网用量', '课程学习'],
  },
  '移动应用': {
    '教学': ['课程学习', '物理实验', '校历', '快速评教'],
    '办公': ['通知', '学工通知', '快速请假'],
    '科研': ['创新项目', '学科竞赛'],
    '生活': ['校园卡', '智慧电表', '校车时刻', '图书借阅', '场馆预约'],
    '校园服务': ['志愿服务', '勤工助学', '活动报名', '校园网用量'],
  },
  '交大应用': {
    '服务大厅': ['校园卡', '图书借阅', '自习室预约', '场馆预约', '校车时刻', '智慧电表'],
    '教学应用': ['课程学习', '学籍信息', '物理实验', '校历', '技能证书'],
    '办公应用': ['通知', '快速请假', '请假记录', '学工通知'],
    '其他应用': ['志愿服务', '体育活动', '创新项目', '活动报名'],
  },
};

IconData _icon(String name) => switch (name) {
  '学籍信息' || '入学登记表' => Icons.school_outlined,
  '家庭信息' => Icons.family_restroom_rounded,
  '宿舍成员' => Icons.bed_outlined,
  '学籍异动' => Icons.swap_horiz_rounded,
  '体测成绩' || '体育活动' => Icons.directions_run_rounded,
  '我的奖学金' => Icons.workspace_premium_outlined,
  '综测信息' => Icons.analytics_outlined,
  '我的奖状' || '技能证书' => Icons.card_membership_outlined,
  '志愿服务' => Icons.volunteer_activism_outlined,
  '学科竞赛' => Icons.emoji_events_outlined,
  '创新项目' => Icons.lightbulb_outline_rounded,
  '社会工作' || '勤工助学' => Icons.work_outline_rounded,
  '困难认定' => Icons.assignment_ind_outlined,
  '社会实践' => Icons.explore_outlined,
  '校园卡' => Icons.credit_card_rounded,
  '快速请假' => Icons.edit_calendar_outlined,
  '请假记录' => Icons.history_rounded,
  '校历' => Icons.calendar_month_outlined,
  '图书借阅' => Icons.local_library_outlined,
  '课程学习' => Icons.menu_book_rounded,
  '物理实验' => Icons.science_outlined,
  '通知' || '学工通知' => Icons.notifications_none_rounded,
  '校园网用量' => Icons.wifi_rounded,
  '智慧电表' || '电费充值' => Icons.electric_meter_outlined,
  '场馆预约' => Icons.sports_tennis_outlined,
  '自习室预约' => Icons.event_seat_outlined,
  '校车时刻' => Icons.directions_bus_outlined,
  '活动报名' => Icons.event_available_outlined,
  '快速学生互评' => Icons.groups_outlined,
  '快速辅导员评价' => Icons.person_outline_rounded,
  _ => Icons.fact_check_outlined,
};

class _Directory extends StatefulWidget {
  const _Directory(this.page);
  final String page;

  @override
  State<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends State<_Directory> {
  var query = '';

  @override
  Widget build(BuildContext context) {
    final groups = _groups[widget.page]!;
    final compact = MediaQuery.sizeOf(context).width < 600;
    final sections = <Widget>[];
    for (final group in groups.entries) {
      final names = group.value.where(
        (name) => name.contains(query) || group.key.contains(query),
      );
      if (names.isEmpty) continue;
      final grid = _grid(
        [
          for (final name in names)
            _tile(
              context,
              Container(
                constraints: BoxConstraints(minHeight: compact ? 74 : 82),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(_icon(name), size: 28, color: context.accent),
                    const SizedBox(height: 5),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              onTap: () => _open(context, name),
            ),
        ],
        minWidth: compact ? 96 : 142,
        maxColumns: 7,
      );
      sections.add(
        group.key.isEmpty ? grid : _section(context, group.key, grid),
      );
    }
    return _column([
      if (groups.length > 1) ...[
        _Search(
          widget.page == '学工服务' ? '搜索服务' : '搜索应用',
          (value) => setState(() => query = value),
        ),
        _gap,
      ],
      if (sections.isEmpty) _empty(context, '没有找到“$query”，试试其他关键词'),
      ...sections,
    ]);
  }
}

const _records = {
  '学籍信息': {
    '基本信息': {'姓名': '林小禾', '学号': 'XH25-A07', '年级': '2025 级', '学籍状态': '在读'},
    '培养信息': {
      '学院': '数字创意学院',
      '专业': '计算机科学与技术',
      '班级': '星帆班',
      '学制': '四年',
      '培养层次': '本科',
    },
  },
  '家庭信息': {
    '家庭成员': {'父亲': '林远川', '母亲': '夏知秋', '常住地': '晴岚市 · 星河区', '紧急联系人': '夏知秋'},
  },
  '宿舍成员': {
    '青禾苑 A 栋 306': {'1 号床': '林小禾', '2 号床': '唐小满', '3 号床': '江星遥', '4 号床': '许木棉'},
    '宿舍事务': {'寝室长': '江星遥', '本周值日': '唐小满', '下次检查': '11 月 6 日下午'},
  },
  '入学登记表': {
    '新生登记': {
      '姓名': '林小禾',
      '学号': 'XH25-A07',
      '专业': '计算机科学与技术',
      '报到时间': '2025 年 9 月 6 日',
      '登记状态': '已确认',
    },
  },
  '学籍异动': {
    '专业分流': {
      '办理时间': '2026 年 8 月 28 日',
      '原班级': '信息技术大类 2501 班',
      '现班级': '星帆班',
      '进度': '已完成',
    },
  },
  '体测成绩': {
    '2026 学年 · 良好': {
      '总分': '87.5',
      '肺活量': '3,250 mL',
      '50 米跑': '8.2 秒',
      '立定跳远': '193 cm',
      '坐位体前屈': '19.8 cm',
      '800 米跑': '3 分 36 秒',
    },
    '2025 学年 · 良好': {
      '总分': '83.0',
      '肺活量': '3,110 mL',
      '50 米跑': '8.5 秒',
      '立定跳远': '185 cm',
      '坐位体前屈': '18.6 cm',
      '800 米跑': '3 分 48 秒',
    },
  },
  '我的奖学金': {
    '2025–2026 学年': {
      '奖项': '学业进步奖学金',
      '等级': '二等奖',
      '金额': '1,200 元',
      '状态': '已发放',
    },
  },
  '综测信息': {
    '2025–2026 学年': {
      '综合得分': '89.60',
      '班级排名': '5 / 32',
      '学业表现': '65.10',
      '德育表现': '14.50',
      '实践创新': '10.00',
    },
  },
  '我的奖状': {
    '优秀志愿者': {'颁发单位': '青年志愿者中心', '获奖时间': '2026 年 6 月', '服务项目': '绘本漂流计划'},
    '校园摄影展': {'奖项': '最佳构图奖', '作品': '《屋檐下的春天》', '获奖时间': '2026 年 5 月'},
  },
  '学科竞赛': {
    '校园算法挑战赛': {'赛道': '程序设计', '队伍': '纸飞机', '成绩': '校级二等奖', '获奖时间': '2026 年 5 月'},
  },
  '技能证书': {
    '程序设计能力认证': {'方向': '算法与数据结构', '等级': '中级', '获得时间': '2026 年 6 月'},
  },
  '社会实践': {
    '暑期社区课堂': {
      '主题': '旧物再设计',
      '实践时间': '2026 年 7 月 13 日至 17 日',
      '实践时长': '20 小时',
      '考核结果': '优秀',
    },
  },
  '社会工作': {
    '班级工作': {
      '职务': '学习委员',
      '任期': '2026 年 9 月至 2027 年 6 月',
      '职责': '整理学习资料，组织课程互助小组',
    },
  },
  '勤工助学': {
    '图书整理岗': {
      '地点': '图书馆二楼',
      '值班时间': '周四 14:00–16:00',
      '本月工时': '8 小时',
      '状态': '在岗',
    },
  },
  '困难认定': {
    '2026–2027 学年': {
      '申请时间': '9 月 7 日至 18 日',
      '申请记录': '本学年未申请',
      '咨询地点': '学生服务中心 2 号窗口',
    },
  },
  '创新项目': {
    '教室光照与节能研究': {
      '项目阶段': '中期检查',
      '指导教师': '方老师',
      '小组任务': '补充阴天与晴天的采样记录',
      '截止时间': '11 月 18 日',
    },
  },
  '校园卡': {
    '账户余额': {'可用余额': '86.40 元', '卡片状态': '正常', '本月消费': '128.60 元'},
    '最近交易': {
      '11 月 3 日 12:08': '一楼餐厅　−12.50 元',
      '11 月 3 日 07:40': '早餐窗口　−5.00 元',
      '11 月 2 日 18:20': '校园超市　−8.60 元',
    },
  },
  '校园网用量': {
    '11 月流量': {'已使用': '6.8 GB', '本月剩余': '43.2 GB', '在线时长': '16 小时 20 分钟'},
    '设备记录': {'平板电脑': '图书馆 · 11 月 3 日 14:10', '笔记本电脑': '青禾苑 · 11 月 2 日 20:15'},
  },
  '校车时刻': {
    '青禾苑 → 星野楼': {
      '早班': '07:30　07:50　08:20',
      '午班': '12:40　13:00　13:15',
      '晚班': '17:40　18:00',
    },
    '星野楼 → 青禾苑': {
      '午班': '11:45　12:00　12:20',
      '晚班': '17:05　17:30　20:10',
      '途经': '图书馆、风铃馆',
    },
  },
};

const _tasks = {
  '志愿服务': (
    '报名',
    '已报名',
    ['绘本漂流计划', '周六 09:00–11:30 · 图书馆一楼'],
    ['周末植物观察', '周日 14:00–16:00 · 南花园'],
  ),
  '活动报名': (
    '报名',
    '已报名',
    ['校园摄影漫步', '11 月 7 日 15:00 · 星野楼前'],
    ['纸艺工作坊', '11 月 8 日 10:00 · 活动中心'],
  ),
  '图书借阅': ('续借', '已续借', ['《星星与风的地图》', '11 月 14 日'], ['《写给春天的算法》', '11 月 21 日']),
  '自习室预约': (
    '预约',
    '已预约',
    ['图书馆 2 层 A16', '11 月 5 日 08:00–11:30'],
    ['松影楼 301 室 B07', '11 月 5 日 18:30–21:00'],
  ),
  '场馆预约': (
    '预约',
    '已预约',
    ['羽毛球 2 号场', '11 月 7 日 10:00–11:00'],
    ['乒乓球 6 号台', '11 月 7 日 16:00–17:00'],
  ),
  '体育活动': (
    '报名',
    '已报名',
    ['晨跑小组', '周五 07:00 · 环湖步道'],
    ['飞盘体验课', '周日 16:00 · 南区运动场'],
  ),
  '课程学习': ('标为完成', '已完成', ['数据结构', '第九章　图的遍历练习'], ['概率与统计', '随机变量与分布习题']),
};

final _chosen = <String>{};

class _RecordView extends StatefulWidget {
  const _RecordView(this.name);
  final String name;

  @override
  State<_RecordView> createState() => _RecordViewState();
}

class _RecordViewState extends State<_RecordView> {
  @override
  Widget build(BuildContext context) {
    final name = widget.name;
    if (name == '请假记录') return _leaveHistory(context);
    if (_records[name] case final data?) {
      return _column([
        for (final section in data.entries)
          _section(context, section.key, _fields(context, section.value)),
      ]);
    }
    final task = _tasks[name];
    if (task == null) return const SizedBox.shrink();
    final (action, done, first, second) = task;
    final loan = name == '图书借阅';
    return _column([
      if (name == '志愿服务') _heading(context, '累计服务', '36 小时'),
      for (final item in [first, second]) ...[
        _gap,
        _panel(context, [
          Text(item.first, style: _bold),
          const SizedBox(height: 6),
          Text(
            loan
                ? '应还日期　${_chosen.contains(item.first) ? (item == first ? "11 月 28 日" : "12 月 5 日") : item.last}'
                : item.last,
            style: _secondary(context),
          ),
          _gap,
          _bar([
            if (_chosen.contains(item.first)) ...[
              Text(done, style: _bold.copyWith(color: context.accent)),
              _action(
                context,
                '撤销',
                () => setState(() => _chosen.remove(item.first)),
              ),
            ] else
              _action(
                context,
                action,
                () => setState(() => _chosen.add(item.first)),
              ),
          ]),
        ]),
      ],
    ]);
  }
}

final _scores = <String, int>{};

class _Evaluation extends StatefulWidget {
  const _Evaluation(this.page);
  final String page;

  @override
  State<_Evaluation> createState() => _EvaluationState();
}

class _EvaluationState extends State<_Evaluation> {
  var current = 0;
  int? rating;

  @override
  Widget build(BuildContext context) {
    final people = switch (widget.page) {
      '快速评教' => ['数据结构 · 云老师', '概率与统计 · 江老师', '交互设计基础 · 简老师'],
      '快速辅导员评价' => ['辅导员 · 沐老师'],
      _ => ['唐小满', '江星遥', '许木棉'],
    };
    final subject = people[current];
    final score = rating ?? _scores[subject] ?? 90;
    return _column([
      _heading(
        context,
        '评价对象',
        '已评 ${people.where(_scores.containsKey).length} / ${people.length}',
      ),
      for (final (i, person) in people.indexed) ...[
        _gap,
        _tile(
          context,
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  i == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: context.accent,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(person)),
                if (_scores[person] case final value?) Text('$value 分'),
              ],
            ),
          ),
          selected: current == i,
          onTap: () => setState(() {
            current = i;
            rating = null;
          }),
        ),
      ],
      _gap,
      _heading(context, '综合评分', '$score 分'),
      Slider(
        min: 0,
        max: 100,
        divisions: 100,
        value: score.toDouble(),
        label: '$score 分',
        semanticFormatterCallback: (v) => '${v.round()} 分',
        onChanged: (v) => setState(() => rating = v.round()),
      ),
      _bar([
        _action(
          context,
          '保存评分',
          () => setState(() => _scores[subject] = score),
        ),
        if (people.length > 1)
          _action(
            context,
            '全部设为 95 分',
            () => setState(() {
              for (final person in people) {
                _scores[person] = 95;
              }
              rating = null;
            }),
          ),
      ]),
    ]);
  }
}
