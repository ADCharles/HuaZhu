part of 'app_shell.dart';

extension _Desktop on _AppShellState {
  String _railIcon(AppTab tab) => switch (tab) {
    AppTab.calendar => 'desktop_calendar.svg',
    AppTab.workbench => 'desktop_workbench.svg',
    AppTab.academic => 'desktop_academic.svg',
    AppTab.settings => 'desktop_settings.svg',
  };

  String _railLabel(AppTab tab) => switch (tab) {
    AppTab.calendar => '日历',
    AppTab.workbench => '工作台',
    AppTab.academic => '教务',
    AppTab.settings => '设置',
  };

  Widget _desktop() {
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth * .3).clamp(360.0, 480.0);
        final narrow = box.maxWidth < 860;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Offstage(
                offstage: _chatOpen && narrow,
                child: _workspace(),
              ),
            ),
            if (_chatOpen)
              SizedBox(
                width: narrow ? box.maxWidth : width,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: Size(narrow ? box.maxWidth : width, box.maxHeight),
                  ),
                  child: EcjtuPaneSurface(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const Positioned(
                          left: 0,
                          right: EcjtuDesktopMetrics.captionReserve,
                          top: 0,
                          height: EcjtuDesktopMetrics.titleBarHeight,
                          child: EcjtuWindowDragArea(),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            4,
                            EcjtuDesktopMetrics.titleBarHeight,
                            8,
                            8,
                          ),
                          child: EcjtuDesktopContentPanel(
                            child: LocalChat(
                              onClose: () => _setState(() => _chatOpen = false),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _workspace() {
    final account = _account;
    final secondary = _desktopSecondaryPanel();
    return Stack(
      fit: StackFit.expand,
      children: [
        Scaffold(
          backgroundColor: Colors.transparent,
          body: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: EcjtuDesktopMetrics.titleBarHeight),
                Expanded(
                  child: EcjtuDesktopAdaptiveBody(
                    rail: _buildDesktopRail(account),
                    secondary: secondary,
                    preferContent:
                        _selected == AppTab.calendar && !_communications,
                    detailOpen: _desktopDetailOpen,
                    minimumContentWidth:
                        _selected == AppTab.workbench && !_communications
                        ? 340
                        : EcjtuDesktopMetrics.minimumContentWithSecondary,
                    overlayOpen: false,
                    onBack: () => _setState(() => _desktopDetailOpen = false),
                    content: EcjtuDesktopContentPanel(
                      integrated: true,
                      child: EcjtuDesktopNavigationScope(
                        secondaryVisible: secondary != null,
                        child: _body(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          right: _chatOpen ? 0 : EcjtuDesktopMetrics.captionReserve - 12,
          height: EcjtuDesktopMetrics.titleBarHeight,
          child: EcjtuDesktopTitleBar(
            badge: AppEdition.badge,
            accountName: _settings.showDesktopHeaderAccount
                ? account.studentName
                : null,
            studentId: account.studentId,
            accountTooltip: '个人信息',
            onAccountPressed: () => _selectSettings(SettingsSection.profile),
            date: _dateLabel,
            syncStatus: '',
            showSyncControls: _settings.showDataSyncControls,
            refreshing: false,
            reserveCaption: false,
            onRefresh: _refresh,
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopRail(AccountIdentity? account) {
    final rootSelected = !_showMobileMessages;
    return SizedBox(
      width: EcjtuDesktopMetrics.railWidth,
      child: ValueListenableBuilder<bool>(
        valueListenable: WindowsClose.navigationBackdrop,
        builder: (context, native, child) => ColoredBox(
          color: native
              ? EcjtuGlass.of(context).rail.withValues(alpha: .97)
              : EcjtuGlass.of(context).rail,
          child: child!,
        ),
        child: Column(
          children: [
            const SizedBox(height: 4),
            for (
              var index = 0;
              index < _AppShellState._rootTabs.length;
              index++
            )
              if (_AppShellState._rootTabs[index] != AppTab.settings)
                EcjtuDesktopRailItem(
                  icon: _railIcon(_AppShellState._rootTabs[index]),
                  label: _railLabel(_AppShellState._rootTabs[index]),
                  selected:
                      rootSelected &&
                      _selected == _AppShellState._rootTabs[index],
                  onPressed: () => _onRootNavigationChanged(index),
                ),
            if (_showMessagesRailItem)
              EcjtuDesktopRailItem(
                icon: 'communication.svg',
                label: '通讯',
                selected: _showMobileMessages,
                onPressed: _openMobileMessages,
              ),
            const Spacer(),

            EcjtuDesktopRailItem(
              icon: 'desktop_ai.svg',
              label: 'AI',
              selected: false,
              onPressed: _openChat,
            ),
            EcjtuDesktopRailItem(
              icon: 'desktop_settings.svg',
              label: '设置',
              selected: rootSelected && _selected == AppTab.settings,
              onPressed: () => _onRootNavigationChanged(
                _AppShellState._rootTabs.indexOf(AppTab.settings),
              ),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  Widget _desktopSettingsLink(SettingsSection section, String title) =>
      EcjtuDesktopSecondaryItem(
        title: title,
        selected: _section == section,
        onPressed: () => _selectSettings(section),
      );
  Widget? _desktopSecondaryPanel() {
    if (_showMobileMessages) {
      return EcjtuDesktopSecondaryPanel(
        onNavigate: _openDesktopDetail,
        title: '通讯',
        children: [
          for (final (section, title) in [(0, '消息'), (1, '聊天')])
            EcjtuDesktopSecondaryItem(
              title: title,
              selected: _mobileMessagesSection == section,
              onPressed: () => _setState(() {
                _mobileMessagesSection = section;
                _mobileMessagesNavigationRevision++;
              }),
            ),
        ],
      );
    }
    if (_selected == AppTab.calendar) {
      final weekStart = DateUtils.dateOnly(
        _calendarDate,
      ).subtract(Duration(days: _calendarDate.weekday - 1));
      const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
      return EcjtuDesktopSecondaryPanel(
        onNavigate: _openDesktopDetail,
        title: '日历',
        footer: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Expanded(
              child: EcjtuDialogAction(
                label: '上一周',
                onPressed: () => _onCalendarDateChanged(
                  _calendarDate.subtract(const Duration(days: 7)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: EcjtuDialogAction(
                label: '下一周',
                onPressed: () => _onCalendarDateChanged(
                  _calendarDate.add(const Duration(days: 7)),
                ),
              ),
            ),
          ],
        ),
        children: [
          EcjtuDesktopSecondaryGroup(
            key: ValueKey('calendar-week-$weekStart'),
            title:
                '2026.1 第${DemoAccounts.calendar(_accountIndex, _calendarDate).teachingWeek}周',
            initiallyExpanded: true,
            children: [
              for (var day = 0; day < 7; day++)
                EcjtuDesktopSecondaryItem(
                  title:
                      '${weekdays[day]}  ${weekStart.add(Duration(days: day)).month}/${weekStart.add(Duration(days: day)).day}',
                  selected: _calendarDate.weekday == day + 1,
                  opensDetail: false,
                  onPressed: () => _onCalendarDateChanged(
                    weekStart.add(Duration(days: day)),
                  ),
                ),
            ],
          ),
        ],
      );
    }
    if (_selected == AppTab.settings) {
      return EcjtuDesktopSecondaryPanel(
        onNavigate: _openDesktopDetail,
        title: '设置',
        footer: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            '版本号：${AppEdition.displayVersionLabel}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        children: [
          _desktopSettingsLink(SettingsSection.data, '数据管理'),
          if (!_settings.experimentalMultiAccount)
            _desktopSettingsLink(SettingsSection.profile, '账号管理'),
          _desktopSettingsLink(SettingsSection.calendar, '日历设置'),
          _desktopSettingsLink(SettingsSection.appearance, '显示模式'),
          _desktopSettingsLink(SettingsSection.cache, '缓存管理'),
          _desktopSettingsLink(SettingsSection.components, '组件管理'),

          if (_settings.experimentalMultiAccount)
            EcjtuDesktopSecondaryGroup(
              key: const ValueKey('settings-accounts'),
              title: '账号管理',
              children: [
                _desktopSettingsLink(SettingsSection.profile, '个人信息'),

                _desktopSettingsLink(SettingsSection.accountList, '已添加账户'),
              ],
            ),
          EcjtuDesktopSecondaryGroup(
            key: const ValueKey('settings-about'),
            title: '关于',
            children: [
              _desktopSettingsLink(SettingsSection.about, '应用介绍与更新'),
              _desktopSettingsLink(SettingsSection.openSource, '开源软件声明'),
            ],
          ),
        ],
      );
    }
    if (_selected == AppTab.academic) {
      const pages = [
        (AcademicPage.arrangement, '安排', 'shell_arrangement.svg'),
        (AcademicPage.curriculum, '教务工具', 'shell_tools.svg'),
        (AcademicPage.scores, '成绩', 'shell_scores.svg'),
      ];
      return EcjtuDesktopSecondaryPanel(
        onNavigate: _openDesktopDetail,
        title: '教务',
        children: [
          for (final (page, title, _) in pages)
            if (page == AcademicPage.curriculum)
              EcjtuDesktopSecondaryGroup(
                title: title,
                key: const ValueKey('academic-tools-functions'),
                children: [
                  for (final (view, label) in [
                    (1, '培养方案'),
                    (2, '空教室'),
                    (3, '学分统计'),
                    (4, '小班序号查询'),
                    (5, '教师课表'),
                    (6, '教师授课情况'),
                    (7, '班级课表'),
                    (8, '学生手册'),
                    (kJwxtToolEvaluation, '快速评教'),
                  ])
                    EcjtuDesktopSecondaryItem(
                      title: label,
                      selected:
                          _academicPage == page && _academicToolView == view,
                      onPressed: () => _openAcademic(page, toolView: view),
                    ),
                ],
              )
            else if (page == AcademicPage.arrangement)
              EcjtuDesktopSecondaryGroup(
                key: const ValueKey('academic-arrangement'),
                title: '安排',
                children: [
                  for (final (section, label) in [
                    (ArrangementSection.courses, '课程表'),
                    (ArrangementSection.exams, '考试安排'),
                    (ArrangementSection.retakes, '补考安排'),
                    (ArrangementSection.experiments, '实验安排'),
                  ])
                    EcjtuDesktopSecondaryItem(
                      title: label,
                      selected:
                          _academicPage == page &&
                          _arrangementSection == section,
                      onPressed: () {
                        _openAcademic(page);
                        _setState(() => _arrangementSection = section);
                      },
                    ),
                ],
              )
            else
              EcjtuDesktopSecondaryItem(
                title: title,
                selected: _academicPage == page,
                onPressed: () => _openAcademic(page),
              ),
        ],
      );
    }
    if (_selected == AppTab.workbench) {
      return EcjtuDesktopSecondaryPanel(
        onNavigate: _openDesktopDetail,
        title: '工作台',
        search: EcjtuDesktopWorkbenchSearch(
          key: ValueKey(_accountIndex),
          noticesAvailable: true,
          loadEntries: () async =>
              LocalWorkbenchData(_accountIndex).searchEntries([]),
          onOpen: (entry) {
            _openDesktopDetail();
            _workKey.currentState?.openResult(entry);
          },
        ),
        children: [
          for (final (title, pages) in const [
            ('智慧学工', ['学工服务', '学工信息', '学工通知']),
            ('物理实验', <String>[]),
            ('增强插件', ['快速评教']),
            ('移动应用', <String>[]),
            ('交大应用', <String>[]),
            ('通知', <String>[]),
            ('校历', <String>[]),
            ('浏览器', <String>[]),
          ])
            if (pages.isEmpty)
              EcjtuDesktopSecondaryItem(
                title: title,
                selected: title == _workPage,
                onPressed: () => _openWorkbench(title),
              )
            else
              EcjtuDesktopSecondaryGroup(
                key: ValueKey(title),
                title: title,
                children: [
                  for (final item in pages)
                    EcjtuDesktopSecondaryItem(
                      title: item,
                      selected: _workPage == item,
                      onPressed: () => _openWorkbench(item),
                    ),
                ],
              ),
        ],
      );
    }
    return null;
  }
}
