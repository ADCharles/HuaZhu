import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'package:flutter/material.dart';

import '../../data/demo_accounts.dart';
import '../../theme/ecjtu_glass.dart';
import '../arrangement/score_models.dart';
import '../calendar/diary_backup_dialog.dart';
import '../calendar/diary_storage.dart';
import 'account_manager_page.dart';
import 'local_cache_manager.dart';
import 'settings_models.dart';
import 'settings_page.dart';
import 'settings_sync_status.dart';

export 'account_manager_page.dart';
export 'settings_models.dart';
export 'settings_page.dart';
export 'settings_storage.dart';
export 'settings_sync_status.dart';

typedef LocalSettings = LocalSettingsPage;

class LocalSettingsPage extends StatefulWidget {
  const LocalSettingsPage({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    this.accountIndex = 1,
    this.focusSection,
    this.focusSectionRequest = 0,
    this.visible = true,
    this.mobileHome,
    this.onSelectSection,
    this.onSectionBack,
    this.onSwitchAccount,
    this.onManageAccounts,
    this.accountManagement,
    this.syncItems,
    this.onRefreshHistoricalData,
    this.onClearCache,
    this.onCalendarSourceChanged,
    this.diaryStorage,
    this.onDiaryRestored,
    this.aiConnectionContent,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final int accountIndex;
  final SettingsSection? focusSection;
  final int focusSectionRequest;
  final bool visible;
  final bool? mobileHome;
  final ValueChanged<SettingsSection>? onSelectSection;
  final VoidCallback? onSectionBack;
  final FutureOr<void> Function(int index)? onSwitchAccount;
  final VoidCallback? onManageAccounts;
  final Widget? accountManagement;
  final List<SettingsSyncItem>? syncItems;
  final Future<void> Function()? onRefreshHistoricalData;
  final Future<int> Function()? onClearCache;
  final Future<CalendarSource?> Function(CalendarSource source)?
  onCalendarSourceChanged;
  final DiaryStorage? diaryStorage;
  final Future<void> Function()? onDiaryRestored;
  final Widget? aiConnectionContent;

  @override
  State<LocalSettingsPage> createState() => _LocalSettingsPageState();
}

class _LocalSettingsPageState extends State<LocalSettingsPage> {
  final _sections = <SettingsSection>[];
  final _cache = LocalCacheManager();
  int get _index => widget.accountIndex.clamp(1, DemoAccounts.ids.length);
  late ScoreSnapshot _scoreSnapshot;
  late List<SettingsSyncItem> _syncItems;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LocalSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountIndex != widget.accountIndex ||
        oldWidget.settings.autoRefresh != widget.settings.autoRefresh ||
        oldWidget.settings.autoSmartWorkRefresh !=
            widget.settings.autoSmartWorkRefresh ||
        (oldWidget.syncItems == null) != (widget.syncItems == null)) {
      _load();
    }
    if (oldWidget.focusSection != widget.focusSection ||
        oldWidget.focusSectionRequest != widget.focusSectionRequest ||
        oldWidget.mobileHome != widget.mobileHome ||
        widget.onSelectSection != null) {
      _sections.clear();
    }
  }

  void _load({bool all = false}) {
    _scoreSnapshot = DemoAccounts.scores(_index);
    _syncItems = [];
    if (widget.syncItems != null) return;

    void add(String label, bool available) {
      _syncItems.add(
        SettingsSyncItem(
          label: label,
          state: available ? SettingsSyncState.success : SettingsSyncState.idle,
          syncedAt: available ? DemoAccounts.updatedAt : null,
        ),
      );
    }

    if (all || widget.settings.autoRefresh) {
      final arrangement = DemoAccounts.arrangement(_index);
      add('成绩', _scoreSnapshot.records.isNotEmpty);
      add('课程安排', arrangement.schedules.isNotEmpty);
      add('考试安排', arrangement.exams.isNotEmpty);
      add('实验安排', DemoAccounts.experiments(_index).records.isNotEmpty);
      add('实际选课', arrangement.registrations.isNotEmpty);
    }
    if (all || widget.settings.autoSmartWorkRefresh) {
      add('学工信息', DemoAccounts.smartWork(_index).studentProfile != null);
    }
  }

  Future<void> _refresh() async {
    final index = _index;
    await widget.onRefreshHistoricalData?.call();
    if (mounted && _index == index) setState(() => _load(all: true));
  }

  void _selectSection(SettingsSection section) {
    if (_sections.lastOrNull == section) return;
    setState(() => _sections.add(section));
  }

  void _back() {
    if (_sections.isNotEmpty) {
      setState(() => _sections.removeLast());
    } else if (widget.onSectionBack case final back?) {
      back();
    } else {
      Navigator.maybePop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = _index;
    final account = DemoAccounts.identity(index);
    final requested = _sections.lastOrNull ?? widget.focusSection;
    final section =
        requested == SettingsSection.aiConnection &&
            widget.aiConnectionContent == null
        ? SettingsSection.data
        : requested;
    final mobile = EcjtuGlass.of(context).mobile;
    final select = widget.onSelectSection ?? (mobile ? _selectSection : null);
    final diary = widget.diaryStorage ?? DiaryStorage.instance;
    final diaryAccount = 'local-$index';
    final switchAccount = widget.onSwitchAccount;
    final management =
        widget.accountManagement ??
        (switchAccount == null
            ? null
            : AccountManagerPage(
                embedded: true,
                multiAccountEnabled: true,
                accounts: [
                  for (var i = 1; i <= DemoAccounts.ids.length; i++)
                    DemoAccounts.identity(i),
                ],
                activeAccount: account,
                onSwitch: (id) async => switchAccount(DemoAccounts.index(id)),
                onBack: _back,
              ));

    final page = SettingsPage(
      settings: widget.settings,
      onSettingsChanged: widget.onSettingsChanged,
      account: account,
      scoreSnapshot: _scoreSnapshot,
      visible: widget.visible,
      focusSection: section,
      focusSectionRequest: widget.focusSectionRequest,
      mobileHome: section == null && (widget.mobileHome ?? mobile),
      onSectionBack:
          _sections.isNotEmpty || CupertinoSheetRoute.hasParentSheet(context)
          ? _back
          : widget.onSectionBack,
      onSelectSection: select,
      onManageAccounts: widget.onManageAccounts,
      accountManagement: management,
      syncItems: widget.syncItems ?? _syncItems,
      onRefreshHistoricalData:
          widget.syncItems == null || widget.onRefreshHistoricalData != null
          ? _refresh
          : null,
      onClearCache: widget.onClearCache ?? _cache.clearCache,
      onExportScores: _exportScoresImpl,
      onCalendarSourceChanged: widget.onCalendarSourceChanged,
      onExportDiary: () => exportDiaryBackup(context, diary, diaryAccount),
      onImportDiary: () async {
        final message = await importDiaryBackup(context, diary, diaryAccount);
        if (message.isNotEmpty && mounted && index == _index) {
          await widget.onDiaryRestored?.call();
        }
        return message;
      },
      aiConnectionContent: widget.aiConnectionContent,
    );
    return PopScope(
      canPop: _sections.isEmpty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _sections.isNotEmpty) _back();
      },
      child: page,
    );
  }

  Future<String?> _exportScoresImpl() async {
    if (_scoreSnapshot.records.isEmpty) return null;
    final rows = <List<String>>[
      [
        '学期',
        '课程代码',
        '课程名称',
        '课程性质',
        '考试性质',
        '学分',
        '平时成绩',
        '期末成绩',
        '最终成绩',
        '计入绩点',
      ],
      for (final record in _scoreSnapshot.records)
        [
          record.term,
          record.courseCode,
          record.courseName,
          record.courseType,
          record.examType,
          _csvNumberImpl(record.credit),
          record.examScore,
          record.retestScore.isNotEmpty ? record.retestScore : '',
          record.finalScore,
          record.isIncluded ? '是' : '否',
        ],
    ];
    return rows.map((row) => row.map(_csvFieldImpl).join(',')).join('\r\n');
  }

  String _csvFieldImpl(String value) => '"${value.replaceAll('"', '""')}"';

  String _csvNumberImpl(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}
