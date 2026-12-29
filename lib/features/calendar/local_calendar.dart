import 'package:flutter/material.dart';

import '../../data/demo_accounts.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_feedback.dart';
import '../../widgets/ecjtu_mobile_insets.dart';
import 'calendar_models.dart';
import 'calendar_page.dart';
import 'diary_storage.dart';

export 'calendar_models.dart' show CalendarResultSource;
export 'diary_storage.dart' show DiaryStorage;

class LocalCalendar extends StatefulWidget {
  const LocalCalendar({
    super.key,
    required this.viewedDate,
    required this.onDateChanged,
    this.accountIndex = 1,
    this.source = CalendarResultSource.student,
    this.onDiaryVisibilityChanged,
    this.diaryStorage,
    this.showCourseWeekRange = false,
    this.showNoticePreview = false,
    this.onOpenAllNotices,
    this.onOpenNotice,
  });

  final DateTime viewedDate;
  final ValueChanged<DateTime> onDateChanged;
  final int accountIndex;
  final CalendarResultSource source;
  final ValueChanged<bool>? onDiaryVisibilityChanged;
  final DiaryStorage? diaryStorage;
  final bool showCourseWeekRange;
  final bool showNoticePreview;
  final VoidCallback? onOpenAllNotices;
  final ValueChanged<String>? onOpenNotice;

  int get _index => accountIndex.clamp(1, DemoAccounts.ids.length);
  String get diaryAccount => 'local-$_index';
  DiaryStorage get _storage => diaryStorage ?? DiaryStorage.instance;

  @override
  LocalCalendarState createState() => LocalCalendarState();
}

class LocalCalendarState extends State<LocalCalendar> {
  static final _years = [for (var year = 1900; year <= 2200; year++) year];
  var _pageKey = GlobalKey<CalendarPageState>();
  Map<String, String> _notes = const {};
  bool _diaryOpen = false;
  int _readId = 0;

  bool get diaryOpen => _diaryOpen;
  String get diaryAccount => widget.diaryAccount;

  Future<bool> openDiary({DateTime? date}) async =>
      await _pageKey.currentState?.openDiary(date: date) ?? false;

  Future<bool> back() async => await _pageKey.currentState?.back() ?? false;

  @override
  void initState() {
    super.initState();
    refreshNotes();
  }

  @override
  void didUpdateWidget(LocalCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.diaryAccount == oldWidget.diaryAccount &&
        widget._storage == oldWidget._storage) {
      return;
    }
    _pageKey = GlobalKey<CalendarPageState>();
    _notes = const {};
    if (_diaryOpen) {
      _diaryOpen = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_diaryOpen) {
          widget.onDiaryVisibilityChanged?.call(false);
        }
      });
    }
    refreshNotes();
  }

  Future<void> refreshNotes() async {
    final readId = ++_readId;
    try {
      final entries = await widget._storage.readAll(diaryAccount);
      if (!mounted || readId != _readId) return;
      setState(() {
        _notes = {
          for (final entry in entries.values) entry.date: entry.displayTitle,
        };
      });
    } catch (_) {
      // A failed index read must not clear the last readable titles.
      if (!mounted || readId != _readId) return;
      showEcjtuFeedback(context, '暂时无法读取日记');
    }
  }

  void _diaryChanged(bool visible) {
    _diaryOpen = visible;
    widget.onDiaryVisibilityChanged?.call(visible);
  }

  @override
  Widget build(BuildContext context) {
    final index = widget._index;
    final date = DateUtils.dateOnly(widget.viewedDate);
    final result = DemoAccounts.calendar(index, date, source: widget.source);
    final arrangement = DemoAccounts.arrangement(index);
    final storage = widget._storage;
    final account = diaryAccount;
    final page = CalendarPage(
      key: _pageKey,
      viewedDate: date,
      onDateChanged: widget.onDateChanged,
      availableYears: _years,
      result: result,
      academicContext: CalendarContextResolver.resolve(
        result: result,
        arrangement: arrangement,
        date: date,
      ),
      localExams: [
        for (final exam in arrangement.exams)
          if (exam.date == result.date) exam,
      ],
      showCourseWeekRange: widget.showCourseWeekRange,
      notes: _notes,
      onNoteChanged: (day, value) => storage.setTitle(account, day, value),
      diaryAccount: account,
      diaryStorage: storage,
      onDiaryChanged: refreshNotes,
      onMobileDiaryChanged: _diaryChanged,
      showNoticePreview: widget.showNoticePreview,
      noticePreview: widget.showNoticePreview
          ? DemoAccounts.notices(index)
          : null,
      onOpenAllNotices: widget.onOpenAllNotices,
      onOpenNotice: widget.onOpenNotice,
    );
    if (EcjtuMetrics.phoneLayout(context) &&
        context.dependOnInheritedWidgetOfExactType<EcjtuMobileInsets>() == null) {
      return EcjtuMobileInsets(bottom: 90, child: page);
    }
    return page;
  }
}
