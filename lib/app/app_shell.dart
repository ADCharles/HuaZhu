import 'dart:async';
import 'dart:io';
import '../widgets/ecjtu_back_gesture.dart';
import '../features/ai/local_chat.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/app_models.dart';
import '../data/demo_accounts.dart';
import '../features/arrangement/arrangement_models.dart';
import '../features/arrangement/local_arrangement.dart';
import '../features/calendar/local_calendar.dart';
import '../features/settings/local_settings.dart';
import '../features/workbench/local_communication.dart';
import '../features/workbench/local_workbench.dart';
import '../platform/windows_close.dart';
import '../widgets/ecjtu_pane_surface.dart';
import '../widgets/ecjtu_icon.dart';
import '../theme/ecjtu_glass.dart';
import '../widgets/ecjtu_desktop_navigation_scope.dart';
import '../widgets/ecjtu_desktop_shell.dart';
import '../widgets/ecjtu_desktop_workbench_search.dart';
import '../widgets/ecjtu_dialog.dart';
import '../widgets/ecjtu_mobile_shell.dart';
import '../widgets/ecjtu_retained_pages.dart';
import '../widgets/mobile_account_drawer.dart';
import '../widgets/mobile_sheet.dart';
import '../widgets/personal_space.dart';
import 'app_edition.dart';

part 'app_shell_desktop.dart';
part 'app_shell_mobile.dart';

enum AppTab { calendar, workbench, academic, settings }

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });
  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _tabs = [AppTab.calendar, AppTab.workbench, AppTab.academic];
  void _setState(VoidCallback fn) => setState(fn);
  AppSettings get _settings => widget.settings;
  static const _rootTabs = AppTab.values;
  AppTab _selected = AppTab.calendar;
  bool _showMobileMessages = false;
  bool _desktopDetailOpen = false;
  bool _academicDetail = false;
  bool _diaryOpen = false;
  int _accountIndex = 1;
  AccountIdentity get _account => DemoAccounts.identity(_accountIndex);
  DateTime _calendarDate = DateUtils.dateOnly(DateTime.now());
  AcademicPage _academicPage = AcademicPage.arrangement;
  ArrangementSection _arrangementSection = ArrangementSection.courses;
  int _academicToolView = 0;
  String _workPage = '工作台';
  String? _notice;
  bool _fromCalendar = false;
  final _calendarKey = GlobalKey<LocalCalendarState>();
  final _workKey = GlobalKey<LocalWorkbenchState>();
  SettingsSection _section = SettingsSection.data;
  int _sectionRequest = 0;
  int _mobileMessagesSection = 0, _mobileMessagesNavigationRevision = 0;
  MobileConversationHeader? _conversation;
  bool get _desktopShell => defaultTargetPlatform == TargetPlatform.windows;
  bool get _showMessagesRailItem => !_settings.hideMessagesEntry;
  bool get _communications => _showMessagesRailItem && _showMobileMessages;
  String get _dateLabel {
    final today = DateTime.now();
    final week = DemoAccounts.calendar(_accountIndex, today).teachingWeek;
    return '${today.month}月${today.day}日 第$week周';
  }

  bool _chatOpen = false;
  void _openChat() {
    unawaited(EcjtuIconPictures.prepareAi());
    if (_desktopShell && MediaQuery.sizeOf(context).width >= 860) {
      setState(() => _chatOpen = !_chatOpen);
      return;
    }
    final navigator = Navigator.of(context);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            Scaffold(body: LocalChat(onClose: () => navigator.pop())),
      ),
    );
  }

  void _refresh() => setState(() {
    if (_selected == AppTab.calendar) _calendarKey.currentState?.refreshNotes();
  });
  void _switchAccount(int next) {
    if (next < 1 || next > DemoAccounts.ids.length || next == _accountIndex) {
      return;
    }
    setState(() {
      _accountIndex = next;
      _notice = null;
      _workPage = '工作台';
      _conversation = null;
      _diaryOpen = false;
    });
  }

  void _onRootNavigationChanged(int index) {
    final tab = _rootTabs[index];
    setState(() {
      if (_selected == tab && !_showMobileMessages) {
        if (tab == AppTab.workbench) _workPage = '工作台';
        if (tab == AppTab.academic) _academicDetail = false;
      }
      _desktopDetailOpen = false;
      _showMobileMessages = false;
      _fromCalendar = false;
      _selected = tab;
    });
  }

  void _openMobileMessages() => setState(() {
    _showMobileMessages = true;
    _desktopDetailOpen = false;
  });
  void _openDesktopDetail() => setState(() => _desktopDetailOpen = true);
  void _onCalendarDateChanged(DateTime date) =>
      setState(() => _calendarDate = date);
  void _openWorkbench(
    String page, {
    String? notice,
    bool fromCalendar = false,
  }) {
    if (page == '通讯') {
      _openMobileMessages();
      return;
    }
    setState(() {
      _selected = AppTab.workbench;
      _showMobileMessages = false;
      _workPage = page;
      _notice = notice;
      _fromCalendar = fromCalendar;
      _desktopDetailOpen = page != '工作台';
    });
  }

  void _workBack() {
    if (_fromCalendar) {
      _onRootNavigationChanged(AppTab.calendar.index);
      return;
    }
    _openWorkbench('工作台');
  }

  void _selectSettings(SettingsSection section) => setState(() {
    _selected = AppTab.settings;
    _showMobileMessages = false;
    _desktopDetailOpen = true;
    _section = section;
    _sectionRequest++;
  });
  void _openAcademic(
    AcademicPage page, {
    int toolView = 0,
    ArrangementSection? section,
  }) {
    setState(() {
      _selected = AppTab.academic;
      _showMobileMessages = false;
      _academicPage = page;
      _academicToolView = toolView;
      _academicDetail = true;
      if (section != null) _arrangementSection = section;
      _desktopDetailOpen = true;
    });
  }

  void _closeAcademicDirectory() => setState(() {
    _academicDetail = false;
    _academicToolView = 0;
    _desktopDetailOpen = false;
  });
  void _messageSection(int section) => setState(() {
    _mobileMessagesSection = section;
    _mobileMessagesNavigationRevision++;
  });
  Widget _page() {
    final mobile = !_desktopShell;
    final settings = _settings;
    if (_communications) {
      return LocalCommunication(
        accountIndex: _accountIndex,
        settings: settings,
        onSettingsChanged: widget.onSettingsChanged,
        onBack: () => setState(() => _showMobileMessages = false),
        initialSection: _mobileMessagesSection,
        navigationRevision: _mobileMessagesNavigationRevision,
        onSectionChanged: (section) {
          if (mounted && section != _mobileMessagesSection) {
            setState(() => _mobileMessagesSection = section);
          }
        },
        showNavigation: false,
        onConversationChanged: (value) {
          if (mounted && value != _conversation) {
            setState(() => _conversation = value);
          }
        },
        onConversationDismissed: () {
          if (mounted) setState(() => _conversation = null);
        },
      );
    }
    switch (_selected) {
      case AppTab.calendar:
        return LocalCalendar(
          key: _calendarKey,
          accountIndex: _accountIndex,
          viewedDate: _calendarDate,
          onDateChanged: _onCalendarDateChanged,
          onDiaryVisibilityChanged: (open) {
            if (mounted) setState(() => _diaryOpen = open);
          },
          showNoticePreview: mobile && settings.showNoticePreview,
          onOpenAllNotices: () => _openWorkbench('通知', fromCalendar: true),
          onOpenNotice: (id) =>
              _openWorkbench('通知', notice: id, fromCalendar: true),
        );
      case AppTab.academic:
        return LocalArrangement(
          key: ValueKey('academic-$_accountIndex'),
          accountIndex: _accountIndex,
          page: _academicPage,
          initialSection: _arrangementSection,
          initialToolView: _academicToolView,
          calendarDate: _calendarDate,
          selectedScheduleTerm: settings.selectedScheduleTerm.isEmpty
              ? null
              : settings.selectedScheduleTerm,
          selectedScoreTerm: settings.selectedScoreTerm,
          adaptiveMobileNavigation: mobile,
          academicDirectory: mobile
              ? EcjtuMobileRootFrame(
                  'academic',
                  child: _buildMobileAcademicDirectory(_academicDetail),
                )
              : null,
          businessSelected: !mobile || _academicDetail,
          onAcademicBack: mobile ? _closeAcademicDirectory : null,
          onToolsBack: _closeAcademicDirectory,
          showAllViews: settings.showAllScheduleViews,
          showHours: settings.showScheduleHours,
          showCredit: settings.showScheduleCredit,
          showSmallClass: settings.showScheduleSmallClass,
          onShowHoursChanged: (v) => widget.onSettingsChanged(
            _settings.copyWith(showScheduleHours: v),
          ),
          onShowCreditChanged: (v) => widget.onSettingsChanged(
            _settings.copyWith(showScheduleCredit: v),
          ),
          onShowSmallClassChanged: (v) => widget.onSettingsChanged(
            _settings.copyWith(showScheduleSmallClass: v),
          ),
          onSelectedScheduleTermChanged: (v) => widget.onSettingsChanged(
            _settings.copyWith(selectedScheduleTerm: v),
          ),
          onSelectedScoreTermChanged: (v) => widget.onSettingsChanged(
            _settings.copyWith(selectedScoreTerm: v),
          ),
          onSectionChanged: (s) => setState(() => _arrangementSection = s),
          onToolViewChanged: (v) => setState(() => _academicToolView = v),
        );
      case AppTab.workbench:
        final body = LocalWorkbench(
          key: _workKey,
          index: _accountIndex,
          page: _workPage,
          pageMode: settings.noticePageMode,
          onOpen: _openWorkbench,
          onBack: _workBack,
          initialNoticeId: _notice,
          onInitialNoticeConsumed: () => _notice = null,
          onReturnToCalendar: _fromCalendar ? _workBack : null,
          adaptiveMobileNavigation: mobile,
        );
        if (mobile && _workPage == '工作台') {
          return EcjtuMobileDirectoryDetail(
            directory: EcjtuMobileRootFrame('workbench', child: body),
            business: const SizedBox.shrink(),
            showBusiness: false,
          );
        }
        return body;
      case AppTab.settings:
        return LocalSettingsPage(
          settings: settings,
          accountIndex: _accountIndex,
          onSettingsChanged: widget.onSettingsChanged,
          focusSection: _section,
          onSelectSection: _selectSettings,
          focusSectionRequest: _sectionRequest,
          onSwitchAccount: _switchAccount,
          onSectionBack: () => setState(() => _desktopDetailOpen = false),
        );
    }
  }

  Widget _body() => SafeArea(
    top: false,
    bottom: _desktopShell,
    child: EcjtuPaneContentMotion(child: RepaintBoundary(child: _page())),
  );
  @override
  Widget build(BuildContext context) => _desktopShell ? _desktop() : _mobile();
}
