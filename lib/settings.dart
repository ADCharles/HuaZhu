part of 'main.dart';

final _releaseNotes = ReleaseBulletins.parse({
  version: {
    'all': [
      {
        'heading': '更新内容',
        'items': [
          {'title': '日历和今日笺', 'body': '切换日期查看当天课程，在今日笺中记录想法。'},
          {'title': '教务查询', 'body': '预览整学期的课程，查看考试安排，按课程规划绩点。'},
          {'title': '工作台', 'body': '搜索服务、收藏常用入口，按分类浏览通知。'},
        ],
      },
    ],
  },
});

extension _Settings on _WorkspaceState {
  Widget _toggle(String id, String title, {bool initial = true}) =>
      SwitchListTile.adaptive(
        title: Text(title),
        value: prefs.getBool(id) ?? initial,
        onChanged: (v) {
          prefs.setBool(id, v);
          refresh();
        },
      );
  Widget settings() {
    Widget link(String title, IconData icon) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(CupertinoIcons.chevron_right, size: 17),
      onTap: () => open(title),
    );
    final count = prefs.getKeys().where((k) => k.startsWith('journal.')).length;
    final items = <Widget>[
      ...switch (page) {
        '数据管理' => [
          link('日记记录', CupertinoIcons.book),
          link('课程表', CupertinoIcons.calendar),
          link('我的收藏', CupertinoIcons.star),
        ],
        '显示模式' => [
          for (final m in ThemeMode.values)
            ListTile(
              title: Text(switch (m) {
                ThemeMode.system => '跟随系统',
                ThemeMode.light => '浅色',
                ThemeMode.dark => '深色',
              }),
              onTap: () => widget.themeChanged(m),
              trailing: widget.mode == m
                  ? Icon(
                      CupertinoIcons.check_mark,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
            ),
          ListTile(
            title: const Text('界面字体'),
            subtitle: Text(
              widget.font.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(CupertinoIcons.chevron_right, size: 17),
            onTap: () => showDisplayFontPicker(
              context: context,
              current: widget.font,
              fonts: widget.fonts,
              onApply: widget.applyFont,
            ),
          ),
          ListTile(
            title: const Text('字体大小'),
            subtitle: Slider(
              value: widget.scale,
              min: .9,
              max: 1.2,
              divisions: 10,
              onChanged: widget.scaleChanged,
            ),
            trailing: Text('${(widget.scale * 100).round()}%'),
          ),
        ],
        '日历设置' => [
          _toggle('groups', '小班信息'),
          _toggle('journal', '今日笺'),
          link('校历', CupertinoIcons.calendar_today),
        ],
        '缓存管理' => [
          ListTile(
            title: const Text('本地日记'),
            trailing: Text('$count 篇'),
            onTap: () => open('日记记录'),
          ),
          ListTile(
            title: const Text('图像缓存'),
            trailing: Text(
              '${(PaintingBinding.instance.imageCache.currentSizeBytes / 1048576).toStringAsFixed(1)} MB',
            ),
          ),
          ListTile(
            title: const Text('清理图像缓存'),
            leading: const Icon(CupertinoIcons.trash),
            onTap: () {
              PaintingBinding.instance.imageCache.clear();
              refresh();
            },
          ),
        ],
        '组件管理' => [
          link('物理实验', CupertinoIcons.function),
          link('增强插件', CupertinoIcons.square_grid_2x2),
        ],
        'AI 连接' => [
          link('AI 助手', CupertinoIcons.chat_bubble_2),
          link('模型设置', CupertinoIcons.slider_horizontal_3),
          link('对话记录', CupertinoIcons.clock),
        ],
        '账号管理' => [
          const ListTile(
            leading: CircleAvatar(child: Text('林')),
            title: Text('林同学'),
            subtitle: Text('星帆班'),
          ),
          link('学工信息', CupertinoIcons.person),
        ],
        '关于' => [
          ListTile(
            leading: Image.asset('assets/huazhu.png', width: 54),
            title: const Text('华助  HuaZhu'),
            subtitle: const Text('版本 $version'),
          ),
          for (final group
              in _releaseNotes.lookup(
                    version,
                    Theme.of(context).platform.name,
                  ) ??
                  const <ReleaseGroup>[])
            ExpansionTile(
              title: Text(group.heading),
              children: [
                for (final entry in group.items)
                  ListTile(
                    title: Text(entry.title),
                    subtitle: Text(entry.body),
                  ),
              ],
            ),
          ListTile(
            title: const Text('第三方许可'),
            trailing: const Icon(CupertinoIcons.chevron_right, size: 17),
            onTap: () => showLicensePage(
              context: context,
              applicationName: '华助',
              applicationVersion: version,
            ),
          ),
        ],
        _ => <Widget>[],
      },
    ];
    return frame([
      _Card(
        child: Column(
          children: [
            for (final (i, item) in items.indexed) ...[
              if (i != 0) const Divider(),
              item,
            ],
          ],
        ),
      ),
    ]);
  }
}
