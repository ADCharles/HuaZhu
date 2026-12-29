part of '../services.dart';

class _Notice {
  const _Notice(this.category, this.title, this.issuer, this.when, this.body);
  final String category, title, issuer, when, body;
}

const _news = [
  _Notice(
    '教学安排',
    '关于开放期末考试安排查询的通知',
    '教学事务中心',
    '2026-11-03 14:30',
    '本学期期末考试集中在第 17、18 周。11 月 5 日起，可在考试安排中查看课程、考场和座位号。\n\n如有两门课程考试时间重叠，请在 11 月 13 日前将课程名称和考试时间交给所在班级的学习委员。实践类课程的考核方式由任课老师另行安排。',
  ),
  _Notice(
    '校园生活',
    '图书馆延长周末开放时间',
    '图书馆',
    '2026-11-03 10:00',
    '从本周六起，一至三楼阅览区的周末开放时间调整为 8:00 至 22:00。四楼研讨室仍于 20:30 关闭。\n\n闭馆前 15 分钟停止办理借阅，归还图书可以使用一楼东门的自助还书柜。',
  ),
  _Notice(
    '学术活动',
    '星野讲堂第九讲 · 从像素到光影',
    '数字创意学院',
    '2026-11-02 16:25',
    '一张照片里有多少种光？本期讲座将通过三组校园照片，讲解曝光、色温与构图之间的关系。\n\n时间为 11 月 6 日 19:00 至 20:30，地点在星野楼 103 室。欢迎带一张自己拍摄的照片参与交流。',
  ),
  _Notice(
    '校园生活',
    '风铃馆羽毛球场预约时段调整',
    '体育中心',
    '2026-11-02 09:10',
    '11 月 7 日上午，风铃馆 3 至 6 号场用于班级联赛。1、2 号场正常开放，下午 14:00 起全部场地恢复预约。\n\n临时调整期间，北区室外球场增设两处器材借用点。',
  ),
  _Notice(
    '教学安排',
    '第十周实验课分组与课前准备',
    '实验教学中心',
    '2026-11-01 15:45',
    '第十周大学物理实验将在澄光楼二层进行。请提前核对个人分组和实验项目，准备好实验记录本。\n\n各组在上课前 10 分钟到达实验室。需要调整分组的同学请在本周五前与任课老师联系。',
  ),
  _Notice(
    '学术活动',
    '秋季读书会征集分享人',
    '通识教育中心',
    '2026-10-31 12:00',
    '本月读书会的主题是“城市里的自然”。每位分享人可用 10 分钟介绍一本书、一段散步路线或一篇观察笔记。\n\n活动于 11 月 14 日下午在图书馆二楼举行。11 月 8 日前可到二楼咨询台登记分享题目。',
  ),
  _Notice(
    '校园生活',
    '环湖步道照明维护安排',
    '校园服务中心',
    '2026-10-30 16:20',
    '11 月 2 日至 4 日，环湖步道东段将分段更换照明设施。每天 18:00 至 21:00，行人可从南花园一侧通行。',
  ),
  _Notice(
    '教学安排',
    '冬季课程作息时间表',
    '教学事务中心',
    '2026-10-29 08:40',
    '11 月 2 日起执行冬季作息。上午第一节 8:10 开始，下午第一节 13:30 开始，晚间课程 18:30 开始。\n\n实验室开放时间以各实验室公布的安排为准。',
  ),
];

const _messages = [
  _Notice(
    '日常事务',
    '宿舍公共区域检查安排',
    '青禾苑服务站',
    '2026-11-03 11:05',
    '本周五 14:00 至 16:00 检查青禾苑 A 栋公共区域。请各寝室提前整理走廊物品，保持通道畅通。\n\n如有需要维修的设施，可将位置与故障情况交给楼层联络员。',
  ),
  _Notice(
    '工作日程',
    '本周班会移至松影楼 201 室',
    '星帆班',
    '2026-11-03 09:30',
    '本周四 18:30 在松影楼 201 室召开班会。各学习小组准备一份期中学习小结，班会结束前将交流下半学期的活动计划。',
  ),
  _Notice(
    '系统通知',
    '综合测评结果已公布',
    '学生发展中心',
    '2026-11-02 17:15',
    '2025–2026 学年综合测评已完成公示。打开学工信息中的综测信息，可查看综合得分、排名和各项分值。',
  ),
  _Notice(
    '调查测试',
    '自习空间使用情况调查',
    '学生服务中心',
    '2026-11-01 13:50',
    '本次调查关注自习室的开放时间、照明和插座分布。11 月 8 日前，可将建议写在图书馆入口的意见卡上。',
  ),
  _Notice(
    '考勤打卡',
    '十月考勤月报已生成',
    '班级事务组',
    '2026-10-31 18:00',
    '十月应到 36 次，实到 35 次，事假 1 次。考勤记录已汇总，如有疑问，可在周五班会前向班长核对。',
  ),
  _Notice(
    '心理咨询',
    '秋日散步小组开放预约',
    '成长辅导中心',
    '2026-10-29 14:20',
    '每周三 16:00 从南花园出发，沿环湖步道散步约 40 分钟。每组 6 人，感兴趣的同学可到活动中心 105 室登记。',
  ),
  _Notice(
    '日常事务',
    '奖学金发放进度更新',
    '学生发展中心',
    '2026-10-26 10:10',
    '本学年第一批奖学金已发放。请在学工信息中的我的奖学金核对奖项及发放状态。',
  ),
  _Notice(
    '工作日程',
    '班级摄影活动集合提醒',
    '星帆班',
    '2026-10-23 12:10',
    '周六下午 3 点在星野楼前集合，分组拍摄秋日校园。活动结束后，每组挑选两张作品参加班级小展。',
  ),
];

final _read = ValueNotifier<Set<String>>({
  for (final item in _messages.skip(3)) item.title,
});

void _readNotice(BuildContext context, _Notice item) {
  _read.value = {..._read.value, item.title};
  _show(
    context,
    '通知详情',
    Builder(
      builder: (context) => _column([
        Text(item.title, style: _bold.copyWith(fontSize: 20, height: 1.4)),
        _gap,
        _bar([
          Text(item.issuer, style: _secondary(context)),
          Text(item.when, style: _secondary(context)),
        ]),
        const SizedBox(height: 20),
        SelectableText(
          item.body,
          style: const TextStyle(fontSize: 16, height: 1.8),
        ),
      ]),
    ),
    favorite: item.title,
  );
}

class _Inbox extends StatelessWidget {
  const _Inbox();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _read,
    builder: (context, read, _) {
      final groups = <String, List<_Notice>>{};
      for (final item in _messages) {
        (groups[item.category] ??= []).add(item);
      }
      Widget group(String name, List<_Notice> items) {
        final count = items.where((item) => !read.contains(item.title)).length;
        final icon = switch (name) {
          '工作日程' => Icons.event_outlined,
          '日常事务' => Icons.assignment_outlined,
          '调查测试' => Icons.list_alt_outlined,
          '考勤打卡' => Icons.access_time_rounded,
          '心理咨询' => Icons.favorite_border_rounded,
          _ => Icons.notifications_none_rounded,
        };
        return _entry(
          context,
          icon,
          name,
          () => _show(context, name, _Notices(group: name)),
          detail: items.first.title,
          trailing: count == 0 ? null : Badge.count(count: count),
        );
      }

      final unread = _messages
          .where((item) => !read.contains(item.title))
          .length;
      return _column([
        Row(
          children: [
            Expanded(
              child: Text(unread > 0 ? '$unread 条未读' : '全部已读', style: _bold),
            ),
            if (unread > 0)
              Flexible(
                child: _action(context, '全部已读', () {
                  _read.value = {
                    ...read,
                    for (final item in _messages) item.title,
                  };
                }),
              ),
          ],
        ),
        _gap,
        _grid(
          [for (final pair in groups.entries) group(pair.key, pair.value)],
          minWidth: 325,
          maxColumns: 2,
        ),
      ]);
    },
  );
}

class _Notices extends StatefulWidget {
  const _Notices({this.group});
  final String? group;

  @override
  State<_Notices> createState() => _NoticesState();
}

class _NoticesState extends State<_Notices> {
  var query = '';
  var category = '全部分类';
  var index = 0;

  @override
  Widget build(BuildContext context) {
    final source = widget.group == null ? _news : _messages;
    final filter = widget.group ?? category;
    final items = source
        .where(
          (item) =>
              (filter == '全部分类' || filter == item.category) &&
              item.title.toLowerCase().contains(query),
        )
        .toList();
    const pageSize = 6;
    final pages = (items.length / pageSize).ceil();
    return _column([
      _bar([
        if (widget.group == null)
          _pick(
            context,
            '选择通知分类',
            category,
            {'全部分类', for (final item in source) item.category},
            (value) {
              setState(() {
                category = value;
                index = 0;
              });
            },
          ),
        SizedBox(
          width: 280,
          child: _Search(
            '搜索通知标题',
            (value) => setState(() {
              query = value;
              index = 0;
            }),
          ),
        ),
      ]),
      _gap,
      if (items.isEmpty)
        _empty(context, '未找到“$query”，试试其他标题或分类')
      else
        ValueListenableBuilder(
          valueListenable: _read,
          builder: (context, read, _) => _tile(
            context,
            _column([
              for (final (i, item)
                  in items.skip(index * pageSize).take(pageSize).indexed) ...[
                if (i > 0) Divider(color: context.line, height: 1),
                InkWell(
                  onTap: () => _readNotice(context, item),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                      horizontal: 16,
                    ),
                    child: _column([
                      Text(item.title, style: _bold.copyWith(height: 1.45)),
                      const SizedBox(height: 6),
                      Wrap(
                        runSpacing: 3,
                        spacing: 12,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(item.issuer, style: _secondary(context)),
                          if (widget.group != null &&
                              !read.contains(item.title))
                            Text(
                              '未读',
                              style: _secondary(
                                context,
                              ).copyWith(color: context.accent),
                            ),
                          Text(item.when, style: _secondary(context)),
                        ],
                      ),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
        ),
      if (pages > 1) ...[
        _gap,
        _bar([
          if (index > 0) _action(context, '上一页', () => setState(() => index--)),
          Text('第 ${index + 1} / $pages 页'),
          if (index < pages - 1)
            _action(context, '下一页', () => setState(() => index++)),
        ]),
      ],
    ]);
  }
}

class _Favorites extends StatefulWidget {
  const _Favorites();

  @override
  State<_Favorites> createState() => _FavoritesState();
}

class _FavoritesState extends State<_Favorites> {
  var category = 0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _saved,
    builder: (context, saved, _) {
      final items = <Widget>[];
      for (final name in saved.toList().reversed) {
        final item = [
          ..._news,
          ..._messages,
        ].where((item) => item.title == name).firstOrNull;
        if (category == 1 && item != null || category == 2 && item == null) {
          continue;
        }
        items.add(
          _entry(
            context,
            item == null ? _icon(name) : Icons.article_outlined,
            name,
            () => item == null
                ? _open(context, name)
                : _readNotice(context, item),
            detail: item?.issuer,
            trailing: _star(name),
          ),
        );
      }
      return _column([
        _segments(
          context,
          const ['全部', '应用', '通知'],
          category,
          (i) => setState(() => category = i),
        ),
        _gap,
        if (items.isEmpty)
          _empty(context, '在应用或通知详情中点亮星标，就能在这里找到它。')
        else
          _grid(items, minWidth: 345, maxColumns: 2),
      ]);
    },
  );
}
