part of 'app_shell.dart';

extension _AppShellMessages on _AppShellState {
  void _openMobileMessagesImpl() {
    if (_runtime.activeAccount?.authMode != AuthMode.mobile) return;
    if (!_showMobileMessages)
      _messagesReturnLabel = '返回${_messageSourceTitle()}';
    if (BusinessAccess.messages && !_settings.messagesIntroSeen) {
      final next = _settings.copyWith(messagesIntroSeen: true);
      _accountSettings = next;
      widget.onSettingsChanged(next);
    }
    _setState(() {
      _dismissMobilePaneForNavigation();
      _messagesSessionAccount = _runtime.activeAccount?.studentId;
      if (BusinessAccess.chat && _settings.messagesEnabled) _messagesSessionStarted = true;
      _showMobileMessages = true;
    });
    _startMobileMessagePolling();
  }

  Future<void> _refreshMobileMessages({bool force = false}) async {
    if (!BusinessAccess.mail || _showMobileMessages ||
        !_settings.messagesEnabled ||
        !_messagesSessionStarted ||
        _runtime.activeAccount?.authMode != AuthMode.mobile ||
        _settings.offlineMode) {
      return;
    }
    final studentId = _runtime.activeAccount!.studentId;
    try {
      final result = await _runtime.loadMobileMessages(force: force);
      if (!mounted ||
          _runtime.activeAccount?.authMode != AuthMode.mobile ||
          _runtime.activeAccount?.studentId != studentId) {
        return;
      }
      _setState(() => _mobileMessages = result);
    } catch (_) {
      // The cached list remains visible; a transient background failure is silent.
    }
  }

  void _startMobileMessagePolling() {
    _stopMobileMessagePolling();
    if (!BusinessAccess.mail) return;
    final accountId = _runtime.activeAccount?.studentId;
    final accountChanged = _messagesSessionAccount != accountId;
    final startSession =
        _settings.messagesEnabled &&
        (_settings.autoConnectMessages ||
            (!accountChanged && _messagesSessionStarted));
    if (accountChanged || startSession != _messagesSessionStarted) {
      _setState(() {
        _messagesSessionAccount = accountId;
        _messagesSessionStarted = startSession;
        if (accountChanged) _chatUnreadCount = 0;
      });
    }
    if (!_settings.messagesEnabled ||
        !_messagesSessionStarted ||
        _runtime.activeAccount?.authMode != AuthMode.mobile ||
        _settings.offlineMode) {
      _setState(() => _mobileMessages = const MobileMessagesResult());
      return;
    }
    unawaited(_refreshMobileMessages());
    _mobileMessagePollTimer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => unawaited(_refreshMobileMessages()),
    );
  }

  void _stopMobileMessagePolling() {
    _mobileMessagePollTimer?.cancel();
    _mobileMessagePollTimer = null;
  }

  Future<void> _openMobileMessageLink(Uri url) async {
    if (_blockOfflineNetworkAction()) return;
    final account = _runtime.activeAccount;
    if (account == null || !{'http', 'https'}.contains(url.scheme)) return;
    try {
      final request = await _runtime.prepareMobileApplication(
        MobileApplication.fromJson({
          'app_id': 'message-link',
          'app_name': '消息详情',
          'app_url': url.toString(),
          'type': 'websso',
          'requires_portal_session': true,
        }),
      );
      if (mounted && _runtime.activeAccount?.studentId == account.studentId) {
        _showWebPageRequest(
          WebPageRequest(
            url: request.url,
            rawUrl: request.rawUrl,
            title: request.title,
            backTitle: '返回消息',
            studentId: request.studentId,
            partition: request.partition,
            userAgent: request.userAgent,
            requestHeaders: request.requestHeaders,
            courseSystem2Password: request.courseSystem2Password,
            useMobilePortalContainer: request.useMobilePortalContainer,
            enableMobileApplicationRecovery:
                request.enableMobileApplicationRecovery,
          ),
        );
      }
    } catch (error) {
      if (mounted) _showDataSyncMessage(_errorText(error));
    }
  }

  void _openMobileMessages() => _openMobileMessagesImpl();

  String _messageSourceTitle() {
    if (!_desktopShell && _mobileNavigationRoot) {
      return _selected == AppTab.calendar ? '主页' : _railLabel(_selected);
    }
    if (_showWebPage && _webPageRequest != null) return _webPageRequest!.title;
    if (_selected != AppTab.workbench) {
      return switch (_selected) {
        AppTab.calendar => '日历',
        AppTab.academic => switch (_academicPage) {
          AcademicPage.arrangement => _arrangementSection.title,
          AcademicPage.scores => '成绩',
          AcademicPage.curriculum => '教务工具',
        },
        AppTab.settings => '设置',
        AppTab.workbench => '工作台',
      };
    }
    if (_showSmartWork) {
      return switch (_smartWorkPage) {
        SmartWorkPageView.module => '智慧学工',
        SmartWorkPageView.serviceMenu => '学工服务',
        SmartWorkPageView.notifications => '学工通知',
        SmartWorkPageView.menu => '学工信息',
        SmartWorkPageView.profile => '学籍信息',
        SmartWorkPageView.family => '家庭信息',
        SmartWorkPageView.dormitory => '宿舍成员',
        SmartWorkPageView.changes => '学籍异动',
        SmartWorkPageView.sport => '体测成绩',
        SmartWorkPageView.scholarships => '我的奖学金',
        SmartWorkPageView.evaluation => '综测信息',
        SmartWorkPageView.enrollment => '入学登记表',
        SmartWorkPageView.generic => _smartWorkGenericTarget?.name ?? '学工信息',
      };
    }
    if (_showNoticesCalendar) return _noticesCalendarOpen ? '校历' : '通知与校历';
    if (_showMobileApplications) return '移动应用';
    if (_showCampusApplications) return '交大应用';
    if (_showAccountManager) return '账户管理';
    if (_showWorkbenchSearch) return '工作台搜索';
    if (_showPhysics) return '物理实验';
    if (_showEnhancements) return '增强插件';
    return switch (_selected) {
      AppTab.calendar => '日历',
      AppTab.workbench => '工作台',
      AppTab.academic => switch (_academicPage) {
        AcademicPage.arrangement => '安排',
        AcademicPage.scores => '成绩',
        AcademicPage.curriculum => '教务工具',
      },
      AppTab.settings => '设置',
    };
  }
}
