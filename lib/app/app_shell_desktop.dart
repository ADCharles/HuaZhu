part of 'app_shell.dart';

extension _AppShellDesktop on _AppShellState {
  bool get _desktopShell =>
      !kIsWeb &&
      !Platform.isAndroid &&
      !Platform.isIOS &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  bool get _headerRefreshing =>
      _runtime.loginActivity != null ||
      _secondaryLoginInProgress ||
      _headerSessionRefreshing ||
      _switchingAuthMode != null ||
      _dataSyncLoading ||
      _activeRecoveryLabel.isNotEmpty ||
      _syncItems(
        includeFetched: true,
      ).any((item) => item.state == SettingsSyncState.pending);

  bool get _showMessagesRailItem =>
      _runtime.activeAccount?.authMode == AuthMode.mobile &&
      !_settings.hideMessagesEntry;

  bool get _workbenchSubpageOpen =>
      _showWorkbenchSearch ||
      _showSmartWork ||
      _showPhysics ||
      _showEnhancements ||
      _showMobileApplications ||
      _showCampusApplications ||
      _showNoticesCalendar;

  bool get _desktopWorkbenchLanding =>
      _desktopShell && _selected == AppTab.workbench && !_workbenchSubpageOpen;

  void _openDesktopDetail() => _setState(() => _desktopDetailOpen = true);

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

  Widget _buildDesktopScaffold(
    AccountIdentity? account, {
    required bool includeWeb,
  }) {
    final titleHeight = _desktopTitleBarHeight;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: titleHeight),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final secondary = _desktopSecondaryPanel();
                  return EcjtuDesktopAdaptiveBody(
                    rail: IgnorePointer(
                      ignoring: _showAccountManager,
                      child: _buildDesktopRail(account),
                    ),
                    secondary: secondary,
                    preferContent:
                        _selected == AppTab.calendar && !_showMobileMessages,
                    detailOpen: _desktopDetailOpen &&
                        (!_desktopWorkbenchLanding || _showMobileMessages),
                    minimumContentWidth: _selected == AppTab.workbench && !_showMobileMessages
                        ? 340
                        : EcjtuDesktopMetrics.minimumContentWithSecondary,
                    overlayOpen: _showAccountManager,
                    onBack: () => _setState(() => _desktopDetailOpen = false),
                    content: EcjtuDesktopContentPanel(
                      integrated: true,
                      child: EcjtuDesktopNavigationScope(
                        secondaryVisible: secondary != null,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            IgnorePointer(
                              ignoring: _showAccountManager,
                              child: _buildPageBody(
                                includeWeb: includeWeb,
                                fullPhoneMessages: false,
                              ),
                            ),
                            if (_showAccountManager)
                              Positioned.fill(
                                child: _buildAccountManagerOverlay(),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  double get _desktopTitleBarHeight => math.max(
    MediaQuery.paddingOf(context).top,
    EcjtuDesktopMetrics.titleBarHeight,
  );

  Widget _buildDesktopTitleBar(
    AccountIdentity? account, {
    required bool reserveCaption,
  }) {
    final week = _headerWeekLabel;
    final sync = DataSyncText.fromFeedback(_headerSyncFeedback);
    return EcjtuDesktopTitleBar(
      badge: AppEdition.badge,
      accountName: _settings.showDesktopHeaderAccount
          ? account?.studentName
          : null,
      studentId: account?.studentId,
      accountDetail: _settings.originalLoginSystem ? account?.authMode.displayName : null,
      accountTooltip: account != null ? '个人信息' : null,
      onAccountPressed: account != null
          ? () {
              _onRootNavigationChanged(_rootTabs.indexOf(AppTab.settings));
              _setState(() {
                _desktopDetailOpen = true;
                _aiSettingsSection = SettingsSection.profile;
                _aiSettingsRevision++;
              });
            }
          : null,
      date: '$_headerDateLabel ${week?.replaceAll(RegExp('[（）]'), '') ?? ''}'
          .trim(),
      syncStatus: sync.status,
      syncTime: sync.time,
      refreshing: _headerRefreshing,
      showSyncControls: _settings.showDataSyncControls,
      reserveCaption: reserveCaption,
      onRefresh: _requestDataRefresh,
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
            for (var index = 0; index < _rootTabs.length; index++)
              if (_rootTabs[index] != AppTab.settings)
                EcjtuDesktopRailItem(
                  icon: _railIcon(_rootTabs[index]),
                  label: _railLabel(_rootTabs[index]),
                  selected: rootSelected && _selected == _rootTabs[index],
                  onPressed: () => _onRootNavigationChanged(index),
                ),
            if (_showMessagesRailItem)
              EcjtuDesktopRailItem(
                icon: 'communication.svg',
                label: '通讯',
                selected: _showMobileMessages,
                badge: mobileMessagesEntryBadgeCount(
                  settings: _settings,
                  authMode: account?.authMode,
                  mailUnread: _mobileMessages.unreadCount,
                  chatUnread: _chatUnreadCount,
                ),
                onPressed: _openMobileMessages,
              ),
            const Spacer(),
            if (RemoteFeatures.chat && _hasApplicationAccess)
              EcjtuDesktopRailItem(
                icon: 'desktop_ai.svg',
                label: 'AI',
                selected: false,
                onPressed: () => unawaited(_openAiChat()),
              ),
            EcjtuDesktopRailItem(
              icon: 'desktop_settings.svg',
              label: '设置',
              selected: rootSelected && _selected == AppTab.settings,
              onPressed: () =>
                  _onRootNavigationChanged(_rootTabs.indexOf(AppTab.settings)),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  Widget? _desktopSecondaryPanel() {
    if (_showMobileMessages)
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
            title: _displayCalendarContext.displayText,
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
        footer: AiProtectedControls(
          child: InkWell(
            onTap: () => _settingsPageKey.currentState?.handleVersionTap(),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                '版本号：${AppEdition.displayVersionLabel}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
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
          if (RemoteFeatures.connection)
            _desktopSettingsLink(SettingsSection.aiConnection, 'AI 连接'),
          _desktopSettingsLink(SettingsSection.donation, '支持开发'),
          if (_settings.experimentalMultiAccount)
            EcjtuDesktopSecondaryGroup(
              key: const ValueKey('settings-accounts'),
              title: '账号管理',
              children: [
                _desktopSettingsLink(SettingsSection.profile, '个人信息'),
                _desktopSettingsLink(SettingsSection.addAccount, '添加账户'),
                _desktopSettingsLink(SettingsSection.accountList, '已添加账户'),
              ],
            ),
          EcjtuDesktopSecondaryGroup(
            key: const ValueKey('settings-about'),
            title: '关于',
            children: [
              _desktopSettingsLink(SettingsSection.about, '应用介绍与更新'),
              _desktopSettingsLink(SettingsSection.terms, '用户协议'),
              _desktopSettingsLink(SettingsSection.privacy, '隐私政策'),
              _desktopSettingsLink(
                SettingsSection.personalInformation,
                '个人信息收集清单',
              ),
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
          for (final (page, title, icon) in pages)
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
                      onPressed: () => _onAcademicNavigationChanged(
                        page.index + 1,
                        toolView: view,
                      ),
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
                        _onAcademicNavigationChanged(page.index + 1);
                        _onArrangementSectionChanged(section);
                      },
                    ),
                ],
              )
            else
              EcjtuDesktopSecondaryItem(
                title: title,
                selected: _academicPage == page,
                onPressed: () => _onAcademicNavigationChanged(page.index + 1),
              ),
        ],
      );
    }
    if (_selected == AppTab.workbench) {
      final entries = WorkbenchCatalog.forAuthMode(
        _runtime.activeAccount?.authMode, includeUnavailable: true,
      );
      bool open(WorkbenchDestination destination) => switch (destination) {
        WorkbenchDestination.smartWork => _showSmartWork,
        WorkbenchDestination.physics => _showPhysics,
        WorkbenchDestination.enhancements => _showEnhancements,
        WorkbenchDestination.mobileApplications => _showMobileApplications,
        WorkbenchDestination.campusApplications => _showCampusApplications,
        WorkbenchDestination.noticesAndCalendar => _showNoticesCalendar,
      };
      return EcjtuDesktopSecondaryPanel(
        onNavigate: _openDesktopDetail,
        title: '工作台',
        search: EcjtuDesktopWorkbenchSearch(
          key: ValueKey(
            'desktop-search-${_runtime.activeAccount?.studentId}-${_settings.offlineMode}-${RemoteFeatures.current.generation}',
          ),
          noticesAvailable: _runtime.activeAccount?.authMode != AuthMode.jwxt,
          loadEntries: () => _runtime.loadWorkbenchSearchEntries(
            offline: _settings.offlineMode,
          ),
          onOpen: (entry) {
            _openDesktopDetail();
            _openWorkbenchSearchEntry(entry);
          },
        ),
        children: [
          for (final entry in entries)
            if (entry.destination == WorkbenchDestination.smartWork)
              EcjtuDesktopSecondaryGroup(
                key: const ValueKey('workbench-smartwork-functions'),
                title: entry.title,
                children: [
                  for (final (view, title, icon) in [
                    (
                      SmartWorkPageView.serviceMenu,
                      '学工服务',
                      'smart_work_grid.svg',
                    ),
                    (SmartWorkPageView.menu, '学工信息', 'desktop_academic.svg'),
                    (
                      SmartWorkPageView.notifications,
                      '学工通知',
                      'desktop_messages.svg',
                    ),
                  ])
                    EcjtuDesktopSecondaryItem(
                      title: title,
                      selected:
                          (_showSmartWork &&
                          (_smartWorkPage == view ||
                              (view == SmartWorkPageView.menu &&
                                  !const {
                                    SmartWorkPageView.module,
                                    SmartWorkPageView.serviceMenu,
                                    SmartWorkPageView.notifications,
                                  }.contains(_smartWorkPage)))),
                      onPressed: () {
                        _openWorkbenchDestination(
                          WorkbenchDestination.smartWork,
                        );
                        _setState(() => _smartWorkPage = view);
                      },
                    ),
                ],
              )
            else if (entry.destination == WorkbenchDestination.enhancements)
              EcjtuDesktopSecondaryGroup(
                key: const ValueKey('workbench-enhancement-functions'),
                title: entry.title,
                children: [
                  EcjtuDesktopSecondaryItem(
                    title: '快速辅导员评价',
                    selected: false,
                    onPressed: _openCounselorEvaluation,
                  ),
                  EcjtuDesktopSecondaryItem(
                    title: '快速学生互评',
                    selected: false,
                    onPressed: () async {
                      if (await confirmQuickStudentEvaluation(context) &&
                          mounted) {
                        await _openMutualEvaluation();
                      }
                    },
                  ),
                  for (final (view, title, icon) in [
                    (
                      EnhancementsPageView.teachingEvaluation,
                      '快速评教',
                      'smart_work_clipboard.svg',
                    ),
                    (
                      EnhancementsPageView.leave,
                      '快速请假',
                      'smart_work_clipboard.svg',
                    ),
                    if (_runtime.activeAccount?.authMode == AuthMode.mobile)
                      (
                        EnhancementsPageView.electricity,
                        '电费充值',
                        'smart_work_wallet.svg',
                      ),
                    (
                      EnhancementsPageView.campusNetwork,
                      '校园网登录',
                      'smart_work_lock.svg',
                    ),
                  ])
                    EcjtuDesktopSecondaryItem(
                      title: title,
                      selected: _showEnhancements && _enhancementPage == view,
                      onPressed: () {
                        _openWorkbenchDestination(
                          WorkbenchDestination.enhancements,
                        );
                        _setState(() => _enhancementPage = view);
                      },
                    ),
                  EcjtuDesktopSecondaryItem(
                    title: '学习通网页版',
                    selected: false,
                    onPressed: () => unawaited(_openOnlineLearning()),
                  ),
                ],
              )
            else if (entry.destination == WorkbenchDestination.physics)
              EcjtuDesktopSecondaryGroup(
                title: entry.title,
                key: const ValueKey('workbench-physics-functions'),
                children: [
                  EcjtuDesktopSecondaryItem(
                    title: '物理实验官网',
                    selected: false,
                    onPressed: () => unawaited(_openPhysicsOfficial()),
                  ),
                  EcjtuDesktopSecondaryItem(
                    title: '物理实验计算器',
                    selected: _showPhysics,
                    onPressed: () {
                      _openWorkbenchDestination(WorkbenchDestination.physics);
                      _setState(() => _physicsCatalogOpen = true);
                    },
                  ),
                ],
              )
            else if (entry.destination ==
                WorkbenchDestination.noticesAndCalendar) ...[
              for (final (calendar, label) in [(false, '通知'), (true, '校历')])
                EcjtuDesktopSecondaryItem(
                  title: label,
                  selected:
                      _showNoticesCalendar && _noticesCalendarOpen == calendar,
                  onPressed: () {
                    _openWorkbenchDestination(
                      WorkbenchDestination.noticesAndCalendar,
                    );
                    _setState(() {
                      _noticesCalendarOpen = calendar;
                      _noticesCalendarNavigationRevision++;
                    });
                  },
                ),
            ] else
              EcjtuDesktopSecondaryItem(
                title: entry.title,
                selected: !_showWorkbenchSearch && open(entry.destination),
                onPressed: () => _openWorkbenchDestination(entry.destination),
              ),
          if (Platform.isWindows)
            ValueListenableBuilder<bool>(
              valueListenable: _browserSidebarOpening,
              builder: (context, opening, child) => EcjtuDesktopSecondaryItem(
                title: '浏览器',
                selected: opening || (_browserPaneVisible && !_aiPaneActive),
                opensDetail: false,
                onPressed: _openBrowserFromWorkbench,
              ),
            ),
        ],
      );
    }
    return null;
  }

  Widget _desktopSettingsLink(SettingsSection section, String title) =>
      EcjtuDesktopSecondaryItem(
        title: title,
        selected:
            _selected == AppTab.settings &&
            (_aiSettingsSection ?? SettingsSection.data) == section,
        onPressed: () => _showSettingsSection(section),
      );

  void _showSettingsSection(SettingsSection? section) {
    if (section == SettingsSection.aiConnection && !RemoteFeatures.connection) return;
    _dismissAiPage();
    if (_selected != AppTab.settings) {
      _onRootNavigationChanged(_rootTabs.indexOf(AppTab.settings));
    }
    _setState(() {
      _aiSettingsSection = section;
      if (!_desktopShell) _mobileDetailTabs.add(AppTab.settings);
      _aiSettingsRevision++;
    });
  }
}
