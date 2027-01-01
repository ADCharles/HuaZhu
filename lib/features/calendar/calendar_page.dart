import '../../app/business_access.dart';
import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import 'package:huazhu/widgets/ecjtu_feedback.dart';
import '../../theme/source_han_fonts.dart';
import '../../widgets/ecjtu_day_swipe.dart';
import '../../widgets/ecjtu_swipe_back.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import '../../widgets/ecjtu_ink_center.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';

import 'calendar_models.dart';
import 'diary_page.dart';
import 'diary_storage.dart';
import 'teaching_sections.dart';
import '../arrangement/arrangement_models.dart';
import '../workbench/notices_calendar_models.dart';
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_control_palette.dart';
import '../../theme/ecjtu_glass.dart';
import '../../widgets/ecjtu_desktop_shell.dart';
import '../../widgets/ecjtu_mobile_shell.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ecjtu_desktop_navigation_scope.dart';

String calendarPeriodLabel(CalendarCourse course) =>
    course.sectionStart > 0 && course.sectionEnd > 0
    ? TeachingSections.needsLabel(course.sectionStart, course.sectionEnd)
          ? TeachingSections.label(course.sectionStart, course.sectionEnd)
          : '${course.sectionStart}-${course.sectionEnd}'
    : course.allDay
    ? '全天'
    : course.eventStart.isNotEmpty
    ? course.eventStart
    : '—';

// The home calendar and the retained notice directory can coexist. Only
// the home instance accepts drawer requests, scoped to its shell and account.
class CalendarPageKey extends GlobalObjectKey<CalendarPageState> {
  const CalendarPageKey(super.value, this.account);
  final String account;

  @override
  bool operator ==(Object other) =>
      other is CalendarPageKey && super == other && account == other.account;

  @override
  int get hashCode => Object.hash(super.hashCode, account);
}

class CalendarPage extends StatefulWidget {
  const CalendarPage({
    super.key,
    required this.viewedDate,
    required this.onDateChanged,
    this.availableYears = const <int>[],
    this.onLoadYears,
    this.result,
    this.loading = false,
    this.loadingLabel = '正在读取教务日历…',
    this.reloginLoading = false,
    this.authenticating = false,
    this.onRetry,
    this.showCacheViewer = false,
    this.onViewCached,
    this.recoveryLabel = '重新读取',
    this.recoveryProgress = '正在重新登录教务系统',
    this.onRequestSync,
    this.academicContext = const CalendarAcademicContext(),
    this.localExams = const <ExamRecord>[],
    this.showCourseWeekRange = false,
    this.notes = const <String, String>{},
    this.onNoteChanged,
    this.diaryAccount = '',
    this.diaryStorage,
    this.onDiaryChanged,
    this.onOpenDiary,
    this.onMobileDiaryChanged,
    this.canOpenDiary,
    this.onOpenPhoneDiary,
    this.showNoticePreview = false,
    this.noticePreview,
    this.noticePreviewLoading = false,
    this.noticePreviewError,
    this.onRetryNoticePreview,
    this.onOpenAllNotices,
    this.onOpenNotice,
  });

  final DateTime viewedDate;
  final ValueChanged<DateTime> onDateChanged;
  final List<int> availableYears;
  final Future<List<int>> Function()? onLoadYears;
  final CalendarReadResult? result;
  final bool loading;
  final String loadingLabel;
  final bool reloginLoading;

  /// True while the application is still authenticating: the calendar must
  /// show its progress state instead of the "unavailable / retry" panel.
  final bool authenticating;
  final VoidCallback? onRetry;
  final bool showCacheViewer;
  final VoidCallback? onViewCached;
  final String recoveryLabel;
  final String recoveryProgress;
  final VoidCallback? onRequestSync;
  final CalendarAcademicContext academicContext;
  final List<ExamRecord> localExams;
  final bool showCourseWeekRange;
  final Map<String, String> notes;
  final Future<void> Function(String date, String value)? onNoteChanged;
  final String diaryAccount;
  final DiaryStorage? diaryStorage;
  final Future<void> Function()? onDiaryChanged;
  final VoidCallback? onOpenDiary;
  final ValueChanged<bool>? onMobileDiaryChanged;
  final bool Function()? canOpenDiary;
  final Future<void> Function(DateTime date)? onOpenPhoneDiary;
  final bool showNoticePreview;
  final NoticePage? noticePreview;
  final bool noticePreviewLoading;
  final String? noticePreviewError;
  final VoidCallback? onRetryNoticePreview;
  final VoidCallback? onOpenAllNotices;
  final ValueChanged<String>? onOpenNotice;

  @override
  State<CalendarPage> createState() => CalendarPageState();
}

class CalendarPageState extends State<CalendarPage> {
  late final TextEditingController _noteController;
  late final FocusNode _noteFocusNode;
  Timer? _noteSaveTimer;
  bool _noteHovered = false;
  bool _diaryOpen = false;
  final _diaryKey = GlobalKey<DiaryPageState>();
  DiaryInitialData? _diaryInitialData;
  DateTime? _diaryInitialDate;
  final _notes = <String, String>{};

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController();
    _noteFocusNode = FocusNode()..addListener(_noteFocusChanged);
    _notes.addAll(widget.notes);
    _noteController.text = _notes[_dateKey(widget.viewedDate)] ?? '';
  }

  void _noteFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _noteSaveTimer?.cancel();
    for (final date in _pendingNotes.keys.toList()) {
      _persistNote(date, '');
    }
    _noteController.dispose();
    _noteFocusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CalendarPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!DateUtils.isSameDay(oldWidget.viewedDate, widget.viewedDate)) {
      _persistNote(_dateKey(oldWidget.viewedDate), _noteController.text);
    }
    final key = _dateKeyForViewedDate;
    if (oldWidget.notes != widget.notes &&
        (!_noteFocusNode.hasFocus || oldWidget.notes[key] != widget.notes[key])) {
      _notes
        ..clear()
        ..addAll(widget.notes)
        ..addAll(_pendingNotes);
      final text = _notes[key] ?? '';
      if (_noteController.text != text) _noteController.text = text;
    }
    if (!DateUtils.isSameDay(oldWidget.viewedDate, widget.viewedDate)) {
      _noteController.text = _notes[_dateKey(widget.viewedDate)] ?? '';
      _noteController.selection = TextSelection.collapsed(
        offset: _noteController.text.length,
      );
    }
  }

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String get _dateKeyForViewedDate => _dateKey(widget.viewedDate);

  String get _dateLabel =>
      '${widget.viewedDate.year}年${widget.viewedDate.month}月${widget.viewedDate.day}日';

  String get _weekdayLabel =>
      '星期${const ['一', '二', '三', '四', '五', '六', '日'][widget.viewedDate.weekday - 1]}';

  void _changeDate(DateTime date) {
    _persistNote(_dateKeyForViewedDate, _noteController.text);
    widget.onDateChanged(DateUtils.dateOnly(date));
  }

  void _saveNote(String date, String value) {
    _pendingNotes[date] = value;
    _notes[date] = value;
    _noteSaveTimer?.cancel();
    _noteSaveTimer = Timer(const Duration(milliseconds: 250), () {
      _persistNote(date, value);
    });
  }

  void _persistNote(String date, String value) {
    _noteSaveTimer?.cancel();
    final pending = _pendingNotes.remove(date);
    if (pending == null) return;
    final callback = widget.onNoteChanged;
    if (callback != null) {
      _notePending = _notePending
          .then((_) => callback(date, pending))
          .catchError((Object error) {
            _pendingNotes.putIfAbsent(date, () => pending);
            if (mounted) {
              showEcjtuFeedback(context, '今日笺保存失败，请重试');
            }
          });
    }
  }

  final _pendingNotes = <String, String>{};
  bool get _noteDirty => _pendingNotes.isNotEmpty;
  Future<void> _notePending = Future<void>.value();
  bool _openingDiary = false;
  Future<bool> openDiary({DateTime? date}) async {
    if (!BusinessAccess.diary) {
      if (!_diaryOpen) {
        setState(() => _diaryOpen = true);
        widget.onMobileDiaryChanged?.call(true);
      }
      return true;
    }
    if (_openingDiary) return false;
    final editor = _diaryKey.currentState;
    if (_diaryOpen || editor != null) {
      if (!_diaryOpen || editor == null) return false;
      return date == null || await editor.openDate(date);
    }
    _openingDiary = true;
    try {
      return await _showDiary(date);
    } finally {
      _openingDiary = false;
    }
  }

  Future<bool> _showDiary(DateTime? requested) async {
    final storage = widget.diaryStorage;
    final account = widget.diaryAccount;
    if (storage == null || account.isEmpty) return false;
    final viewed = widget.viewedDate;
    final date = requested ?? viewed;
    _persistNote(_dateKeyForViewedDate, _noteController.text);
    final pending = _notePending;
    final activity = TickerMode.getValuesNotifier(context);
    bool current() =>
        widget.diaryAccount == account &&
        widget.diaryStorage == storage &&
        DateUtils.isSameDay(viewed, widget.viewedDate) &&
        !_noteDirty &&
        identical(_notePending, pending) &&
        activity.value.enabled &&
        (widget.canOpenDiary?.call() ?? true);
    await pending;
    if (!mounted || !current()) return false;
    _noteFocusNode.unfocus();
    final openPhone = widget.onOpenPhoneDiary;
    if (openPhone != null && EcjtuMetrics.phoneLayout(context) &&
        !EcjtuMobileShell.splitOf(context)) {
      await openPhone(date);
      return true;
    }
    if (EcjtuMetrics.phoneLayout(context)) {
      DiaryInitialData? data;
      try {
        data = await DiaryInitialData.read(storage, account);
      } catch (_) {
        data = null;
      }
      if (!mounted || !current()) return false;
      _diaryInitialData = data;
    }
    widget.onOpenDiary?.call();
    setState(() {
      _diaryInitialDate = date;
      _diaryOpen = true;
    });
    widget.onMobileDiaryChanged?.call(true);
    return true;
  }

  Future<void> _reloadDiaryNotes() async {
    // The shell already reads the index and publishes it through widget.notes.
    final refresh = widget.onDiaryChanged;
    if (refresh != null) {
      await refresh();
      return;
    }
    final storage = widget.diaryStorage;
    final account = widget.diaryAccount;
    if (storage == null) return;
    final entries = await storage.readAll(account);
    if (!mounted || widget.diaryAccount != account || _noteDirty ||
        _noteFocusNode.hasFocus) return;
    setState(() {
      _notes
        ..clear()
        ..addEntries(
          entries.values.map((e) => MapEntry(e.date, e.displayTitle)),
        );
      _noteController.text = _notes[_dateKeyForViewedDate] ?? '';
    });
  }

  void _shiftDate(int days) {
    _changeDate(widget.viewedDate.add(Duration(days: days)));
  }

  Widget _buildNoticePreview(bool compact) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final items =
        widget.noticePreview?.items.take(6).toList() ?? const <NoticeItem>[];
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(top: compact ? 18 : 24),
      padding: EdgeInsets.all(compact ? 13 : 16),
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFor(context),
        border: Border.all(color: EcjtuGlass.of(context).contentOutline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '通知',
                  style: TextStyle(
                    color: EcjtuColors.textFor(context),
                    fontSize: EcjtuMetrics.fluid(
                      MediaQuery.sizeOf(context),
                      15,
                      17,
                    ),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              EcjtuDialogAction(
                label: '查看全部',
                onPressed: widget.onOpenAllNotices,
              ),
            ],
          ),
          if ((widget.noticePreviewLoading || widget.noticePreview == null) &&
              widget.noticePreviewError == null)
            _NoticePreviewState(text: '正在读取通知', dark: dark)
          else if (widget.noticePreviewError != null && items.isEmpty)
            _NoticePreviewState(
              text: '暂时无法读取通知',
              detail: widget.noticePreviewError,
              dark: dark,
              actionLabel: '重新读取',
              onPressed: widget.onRetryNoticePreview,
            )
          else if (items.isEmpty)
            _NoticePreviewState(text: '暂无通知', dark: dark)
          else
            for (var index = 0; index < items.length; index++)
              _NoticePreviewRow(
                item: items[index],
                compact: compact,
                dark: dark,
                first: index == 0,
                onPressed: widget.onOpenNotice == null
                    ? null
                    : () => widget.onOpenNotice!(items[index].id),
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    void closeDiary() {
      setState(() {
        _diaryOpen = false;
        _diaryInitialDate = null;
        _diaryInitialData = null;
      });
      widget.onMobileDiaryChanged?.call(false);
      if (BusinessAccess.diary) unawaited(_reloadDiaryNotes());
    }
    Widget diary() => !BusinessAccess.diary
        ? FeatureUnavailable(RemoteFeature.diary, backLabel:'返回日历', back:closeDiary)
        : DiaryPage(
      key: _diaryKey,
      account: widget.diaryAccount,
      initialDate: _diaryInitialDate ?? widget.viewedDate,
      storage: widget.diaryStorage!,
      initialData: _diaryInitialData,
      onClose: closeDiary,
    );
    if (EcjtuMetrics.phoneLayout(context)) {
      final calendar = Builder(builder: _buildCalendarBody);
      return EcjtuMobileDirectoryDetail(
        animateBusiness: true,
        retainBusiness: false,
        directoryBackground: EcjtuGlass.of(context).mobileCanvas,
        directory: widget.onMobileDiaryChanged == null
            ? calendar
            : EcjtuMobileRootFrame('calendar', child: calendar),
        business: _diaryOpen && widget.diaryStorage != null
            ? EcjtuSwipeBack(
                onBack: !BusinessAccess.diary ? closeDiary : () => _diaryKey.currentState?.back(),
                child: RepaintBoundary(child: diary()),
              )
            : const SizedBox.shrink(),
        showBusiness: _diaryOpen && widget.diaryStorage != null,
      );
    }
    if (_diaryOpen && widget.diaryStorage != null) return diary();
    return _buildCalendarBody(context);
  }

  Widget _buildCalendarBody(BuildContext context) => EcjtuDaySwipe(
    onChange: (days) => _changeDate(
      DateTime(
        widget.viewedDate.year,
        widget.viewedDate.month,
        widget.viewedDate.day + days,
      ),
    ),
    child: _calendarBody(context),
  );

  Widget _calendarBody(BuildContext context) {
    final compact =
        Theme.of(context).platform == TargetPlatform.iOS ||
        EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    final mobile = EcjtuMetrics.phoneLayout(context);
    Widget schedule = _buildScheduleList(compact);
    if (schedule is _CalendarStateBox) {
      final size = MediaQuery.sizeOf(context);
      final spacing = mobile &&
              EcjtuMetrics.isCompact(size) &&
              schedule.detail.isEmpty &&
              schedule.onPressed == null
          ? ((size.height - MediaQuery.paddingOf(context).vertical - 374) / 3)
                .clamp(24.0, 190.0)
          : 76.0;
      // The page already reserves the bottom navigation inset. Only keep
      // space below the status when another section follows on mobile.
      schedule = Padding(
        padding: EdgeInsets.only(
          top: spacing,
          bottom: mobile && !widget.showNoticePreview ? 0 : spacing,
        ),
        child: schedule,
      );
    }
    return EcjtuPageColumn(
      bottomPadding: Theme.of(context).platform == TargetPlatform.iOS
          ? 0
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mobile && EcjtuDesktopViewportScope.secondaryOf(context))
            const SizedBox(
              height: EcjtuDesktopMetrics.secondaryHeaderHeight - 13,
            ),
          _buildHeader(compact),
          if (mobile) const SizedBox(height: 14),
          const FeatureAdvisory(RemoteFeature.calendar),
          schedule,
          if (widget.showNoticePreview) ...[
            const FeatureAdvisory(RemoteFeature.noticePreview),
            _buildNoticePreview(compact),
          ],
        ],
      ),
    );
  }

  Widget _buildDesktopHeader(bool compact) => LayoutBuilder(
    builder: (context, constraints) {
      double measure(String label, double size, FontWeight weight) {
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: size,
              fontWeight: weight,
            ),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      }

      final fullDateWidth =
          measure(_dateLabel, 30, FontWeight.w600) +
          measure(_weekdayLabel, 30, FontWeight.w600) +
          18;
      final actionWidth =
          measure('昨天', 16, FontWeight.w600) +
          measure('明天', 16, FontWeight.w600) +
          2 * (_DayJumpButton.arrowSize(false) + _DayJumpButton.gap) +
          measure('选择日期', 16, FontWeight.w500) +
          24 +
          36;
      final inlineWidth = fullDateWidth + actionWidth + 24;
      // The secondary pane disappears at a separate breakpoint and returns
      // width to the body; it must not put these controls back on the first row.
      final windowInlineWidth = math.max(
        1050.0,
        inlineWidth +
            EcjtuDesktopMetrics.railWidth +
            EcjtuDesktopMetrics.secondaryWidth +
            60,
      );
      final inline =
          constraints.maxWidth >= inlineWidth &&
          EcjtuDesktopViewportScope.widthOf(context) >= windowInlineWidth;
      final smallDate = constraints.maxWidth < fullDateWidth;
      final titleSize = smallDate ? 22.0 : 30.0;
      final title = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.loading && widget.result?.isSuccess != true && widget.academicContext.teachingWeek == null
                ? widget.loadingLabel
                : widget.academicContext.displayText,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              for (final label in [_dateLabel, _weekdayLabel]) ...[
                if (label == _weekdayLabel)
                  SizedBox(width: smallDate ? 12 : 18),
                Text(
                  label,
                  key: ValueKey(
                    label == _dateLabel ? 'calendar-date' : 'calendar-weekday',
                  ),
                  style: TextStyle(
                    color: EcjtuColors.textFor(context),
                    fontSize: titleSize,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                  textHeightBehavior: const TextHeightBehavior(
                    applyHeightToFirstAscent: false,
                    applyHeightToLastDescent: false,
                  ),
                ),
              ],
            ],
          ),
        ],
      );
      final actions = KeyedSubtree(
        key: const ValueKey('calendar-date-actions'),
        child: _buildDateActions(compact, spread: !inline),
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (inline)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 24),
                  actions,
                ],
              )
            else ...[
              title,
              const SizedBox(height: 16),
              actions,
            ],
            if (widget.showCacheViewer) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: _CalendarCacheButton(
                  selected: widget.result?.code == 'CACHED_MANUAL',
                  onPressed: widget.onViewCached,
                ),
              ),
            ],
            _buildDailyNote(compact),
          ],
        ),
      );
    },
  );

  Widget _buildHeader(bool compact) {
    final phone =
        Theme.of(context).platform == TargetPlatform.android ||
        Theme.of(context).platform == TargetPlatform.iOS;
    if (!phone) return _buildDesktopHeader(compact);
    final title = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.loading && widget.result?.isSuccess != true && widget.academicContext.teachingWeek == null
              ? widget.loadingLabel
              : widget.academicContext.displayText,
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: phone ? 16 : 14,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _dateLabel,
                  style: TextStyle(
                    color: EcjtuColors.textFor(context),
                    fontSize: phone ? 22 : 32,
                    fontWeight: phone ? FontWeight.w800 : FontWeight.w600,
                    height: 1.15,
                  ),
                ),
                SizedBox(width: compact ? 12 : 18),
                Text(
                  _weekdayLabel,
                  style: TextStyle(
                    color: EcjtuColors.textFor(context),
                    fontSize: phone ? 22 : 32,
                    fontWeight: phone ? FontWeight.w800 : FontWeight.w600,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    final meta = _buildDateActions(compact);
    final note = _buildDailyNote(compact);
    final header = compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 14), meta, note],
          )
        : Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: title),
                  meta,
                ],
              ),
              note,
            ],
          );
    return header;
  }

  Widget _buildDateActions(bool compact, {bool spread = false}) {
    final mobile = EcjtuMetrics.phoneLayout(context);
    final distributed = (spread && !mobile) || (mobile && compact);
    final controls = Wrap(
      spacing: distributed ? 0 : 18,
      runSpacing: 8,
      alignment: distributed
          ? WrapAlignment.spaceBetween
          : mobile
          ? WrapAlignment.center
          : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _DayJumpButton(previous: true, onPressed: () => _shiftDate(-1)),
        _DateChooser(
          value: widget.viewedDate,
          availableYears: widget.availableYears,
          onLoadYears: widget.onLoadYears,
          onChanged: _changeDate,
        ),
        _DayJumpButton(previous: false, onPressed: () => _shiftDate(1)),
      ],
    );
    final actions = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (distributed)
          SizedBox(width: double.infinity, child: controls)
        else
          controls,
        if (widget.showCacheViewer &&
            (Theme.of(context).platform == TargetPlatform.android ||
                Theme.of(context).platform == TargetPlatform.iOS)) ...[
          const SizedBox(height: 9),
          _CalendarCacheButton(
            selected: widget.result?.code == 'CACHED_MANUAL',
            onPressed: widget.onViewCached,
          ),
        ],
      ],
    );
    return compact && mobile
        ? SizedBox(width: double.infinity, child: actions)
        : actions;
  }

  Widget _buildDailyNote(bool compact) {
    final phone = EcjtuMetrics.phoneLayout(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final focused = _noteFocusNode.hasFocus;
    final active = _noteHovered || focused;
    final palette = EcjtuControlPalette.maybeOf(context);
    final noteFontSize = phone && compact ? 14.0 : 16.0;
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final noteField = EcjtuTextField(
      centerSingleLineInk: true,
      controller: _noteController,
      focusNode: _noteFocusNode,
      cursorWidth: 1.5,
      cursorColor: Theme.of(context).colorScheme.primary,
      minLines: 1,
      maxLines: 3,
      maxLength: 1000,
      buildCounter:
          (
            context, {
            required currentLength,
            required isFocused,
            required maxLength,
          }) => null,
      textAlignVertical: TextAlignVertical.center,
      strutStyle: StrutStyle(
        fontFamily: phone ? 'LXGWWenKai' : 'KaiTi',
        fontSize: phone && compact ? 14 : 16,
        height: 1.35,
        forceStrutHeight: true,
      ),
      onChanged: (value) => _saveNote(_dateKeyForViewedDate, value),
      style: TextStyle(
        color:
            palette?.foreground ??
            (dark ? const Color(0xFFF0F5FF) : const Color(0xFF334155)),
        fontFamily: EcjtuMetrics.phoneLayout(context) ? 'LXGWWenKai' : 'KaiTi',
        fontSize: phone && compact ? 14 : 16,
        fontWeight: FontWeight.w400,
        height: 1.35,
      ),
      decoration: InputDecoration(
        isDense: true,
        isCollapsed: true,
        constraints: const BoxConstraints(minHeight: 0),
        filled: false,
        fillColor: Colors.transparent,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        hintText: '给今天留点什么吧',
        hintStyle: TextStyle(
          color: Color(0xFF98A2B3),
          fontFamily: EcjtuMetrics.phoneLayout(context)
              ? 'LXGWWenKai'
              : 'KaiTi',
          fontSize: phone && compact ? 14 : 16,
          fontWeight: FontWeight.w400,
          height: 1.35,
        ),
        contentPadding: phone
            ? const EdgeInsets.symmetric(vertical: 4)
            : const EdgeInsets.symmetric(vertical: 4),
      ),
      contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _noteHovered = true),
      onExit: (_) => setState(() => _noteHovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => _noteFocusNode.requestFocus(),
        child: Container(
          key: const ValueKey('calendar-note-surface'),
          width: double.infinity,
          constraints: BoxConstraints(minHeight: phone ? 48 : 40),
          margin: EdgeInsets.only(top: phone ? 14 : 12),
          padding: phone
              ? const EdgeInsets.fromLTRB(11, 4, 11, 4)
              : const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: EcjtuGlass.of(context).note,
            border: Border.all(
              color: palette != null
                  ? (focused ? palette.focus : palette.border)
                  : focused
                  ? (dark ? const Color(0xFF548BAC) : const Color(0xFF73A8CA))
                  : _noteHovered
                  ? (dark ? const Color(0xFF3D516C) : const Color(0xFFB0CCDF))
                  : (dark ? const Color(0xFF293B52) : const Color(0xFFD4E0EA)),
            ),
            borderRadius: BorderRadius.circular(8),
            boxShadow: focused && phone
                ? [
                    BoxShadow(
                      color: const Color(
                        0xFF0475CC,
                      ).withValues(alpha: dark ? 0.08 : 0.05),
                      blurRadius: 8,
                      spreadRadius: 1,
                    ),
                  ]
                : const [],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                alignment: Alignment.center,
                padding: EdgeInsets.symmetric(
                  horizontal: phone ? 5 : 7,
                  vertical: phone ? 2 : 3,
                ),
                decoration: BoxDecoration(
                  color: EcjtuGlass.of(context).noteLabel,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: EcjtuInkCenter(
                  inkCenterEm: .3825,
                  text: Text(
                    '今日笺',
                    textHeightBehavior: const TextHeightBehavior(
                      leadingDistribution: TextLeadingDistribution.even,
                    ),
                    style: TextStyle(
                      color:
                          palette?.muted ??
                          (dark
                              ? const Color(0xFF9DB3D1)
                              : const Color(0xFF4E7185)),
                      fontSize: phone ? 14 : EcjtuMetrics.fontMicroFor(size),
                      fontFamily: ios ? null : sourceHanFamily,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: phone && !EcjtuTextField.usesUIKit
                    ? EcjtuInkCenter.control(
                        fontSize: noteFontSize,
                        inkCenterEm: .362,
                        singleLineHeight: 1.35,
                        child: noteField,
                      )
                    : noteField,
              ),
              const SizedBox(width: 8),
              IconButton(
                style: IconButton.styleFrom(
                  minimumSize: const Size(28, 28),
                  maximumSize: const Size(28, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                tooltip: '打开日记',
                onPressed: widget.diaryAccount.isEmpty ? null : openDiary,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.all(4),
                constraints: BoxConstraints(
                  minWidth: phone ? 32 : 28,
                  minHeight: phone ? 32 : 28,
                ),
                icon: Icon(
                  Icons.edit_outlined,
                  size: 17,
                  color:
                      (dark ? const Color(0xFF8FA4C0) : const Color(0xFF667085))
                          .withValues(alpha: active ? 0.85 : 0.6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScheduleList(bool compact) {
    final result = widget.result;
    if (widget.loading && widget.localExams.isEmpty && result?.isSuccess != true) {
      return _CalendarStateBox(title: widget.loadingLabel, detail: '');
    }
    final currentCourses = result?.courses ?? const <CalendarCourse>[];
    if (result?.code == 'NO_CALENDAR') {
      return const _CalendarStateBox(title: '请先填写微信日历链接', detail: '');
    }
    if (widget.localExams.isEmpty && (widget.reloginLoading || widget.authenticating) &&
        result?.isSuccess != true &&
        result?.hasCourses != true) {
      return _CalendarStateBox(title: widget.recoveryProgress, detail: '');
    }
    if (currentCourses.isEmpty && widget.localExams.isEmpty) {
      if (result == null) {
        return _CalendarStateBox(title: widget.loadingLabel, detail: '');
      }
      if (result.error != null) {
        return _CalendarStateBox(
          title: '日历暂时无法读取',
          detail:
              result.code == 'NO_SESSION' || result.code == 'SESSION_EXPIRED'
              ? '登录状态已失效'
              : '重新获取当天数据',
          actionLabel: widget.recoveryLabel,
          onPressed: widget.onRetry,
        );
      }
      return const _CalendarStateBox(title: '今天好像没课哦', detail: '');
    }
    final courses =
        [
          ...currentCourses,
          for (final exam in widget.localExams)
            if (!currentCourses.any(
              (course) =>
                  course.courseName == exam.courseName &&
                  (course.pkType == '考试' || course.pkType == '补考'),
            ))
              CalendarCourse.fromExamRecord(exam),
        ]..sort((left, right) {
          final bySection = left.sectionStart.compareTo(right.sectionStart);
          if (bySection != 0) return bySection;
          return left.courseName.compareTo(right.courseName);
        });
    return LayoutBuilder(
      builder: (context, constraints) {
        final badgeStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontFamily: sourceHanFamily,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          height: 1,
        );
        final mobile =
            Theme.of(context).platform == TargetPlatform.android ||
            Theme.of(context).platform == TargetPlatform.iOS;
        var badgeWidth = 56.0;
        if (!mobile) {
        for (final periodLabel in courses.map(calendarPeriodLabel)) {
          final painter = TextPainter(
            text: TextSpan(text: periodLabel, style: badgeStyle),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          badgeWidth = math.max(badgeWidth, painter.width + 24);
          painter.dispose();
        }
        }
        if (compact || !mobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (courses.isNotEmpty)
                Container(
                  width: double.infinity,
                  color: Colors.transparent,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var index = 0; index < courses.length; index++) ...[
                        if (index > 0 && !mobile) const SizedBox(height: 10),
                        _CalendarCourseCard(
                          course: courses[index],
                          badgeWidth: badgeWidth,
                          compact: true,
                          showWeekRange: widget.showCourseWeekRange,
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (courses.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                  children: [
                    for (var index = 0; index < courses.length; index += 2)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: index + 2 < courses.length ? 20 : 0,
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _CalendarCourseCard(
                                  course: courses[index],
                                  badgeWidth: badgeWidth,
                                  compact: false,
                                  showWeekRange: widget.showCourseWeekRange,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: index + 1 < courses.length
                                    ? _CalendarCourseCard(
                                        course: courses[index + 1],
                                        badgeWidth: badgeWidth,
                                        compact: false,
                                        showWeekRange:
                                            widget.showCourseWeekRange,
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _NoticePreviewRow extends StatelessWidget {
  const _NoticePreviewRow({
    required this.item,
    required this.compact,
    required this.dark,
    required this.first,
    this.onPressed,
  });

  final NoticeItem item;
  final bool compact;
  final bool dark;
  final bool first;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 9 : 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: EcjtuColors.textFor(context),
                    fontSize: EcjtuMetrics.fluid(
                      MediaQuery.sizeOf(context),
                      13,
                      15,
                    ),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (item.issuer.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    item.issuer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: EcjtuColors.mutedFor(context),
                      fontSize: EcjtuMetrics.fluid(
                        MediaQuery.sizeOf(context),
                        11,
                        13,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    final row = Column(
      children: [
        if (!first)
          Divider(
            height: 1,
            thickness: .5,
            color: EcjtuGlass.of(context).contentOutline,
          ),
        content,
      ],
    );
    if (onPressed == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onPressed, child: row),
    );
  }
}

class _NoticePreviewState extends StatelessWidget {
  const _NoticePreviewState({
    required this.text,
    required this.dark,
    this.detail,
    this.actionLabel,
    this.onPressed,
  });

  final String text;
  final String? detail;
  final bool dark;
  final String? actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Column(
        children: [
          Text(
            text,
            style: TextStyle(
              color: dark ? const Color(0xFFA9B8D0) : const Color(0xFF667085),
              fontSize: 13,
            ),
          ),
          if (detail != null && detail!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              detail!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: dark ? const Color(0xFF8193A3) : const Color(0xFF98A2B3),
                fontSize: 12,
              ),
            ),
          ],
          if (actionLabel != null && onPressed != null) ...[
            const SizedBox(height: 8),
            EcjtuDialogAction(onPressed: onPressed, label: actionLabel!),
          ],
        ],
      ),
    );
  }
}

class _CalendarCourseCard extends StatelessWidget {
  const _CalendarCourseCard({
    required this.course,
    required this.compact,
    required this.badgeWidth,
    required this.showWeekRange,
  });

  final CalendarCourse course;
  final bool compact;
  final double badgeWidth;
  final bool showWeekRange;

  static String titleFor(CalendarCourse course) {
    final activity = course.pkType.trim();
    return activity.isEmpty
        ? course.courseName.trimRight()
        : '${course.courseName.trimRight()}($activity)';
  }

  static String detailsFor(CalendarCourse course, bool showWeekRange) => [
    if (course.classroom.isNotEmpty) course.classroom,
    if (course.eventStart.isNotEmpty && course.eventEnd.isNotEmpty)
      '${course.eventStart}–${course.eventEnd}',
    if (course.teacher.isNotEmpty) course.teacher,
    if (showWeekRange && course.weekRange.isNotEmpty) course.weekRange,
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final details = detailsFor(course, showWeekRange);
    final palette = EcjtuControlPalette.maybeOf(context);
    final desktop =
        Theme.of(context).platform != TargetPlatform.android &&
        Theme.of(context).platform != TargetPlatform.iOS;
    const rowColor = Colors.transparent;
    final titleColor =
        palette?.foreground ??
        (EcjtuColors.textFrom(
          context,
          dark ? const Color(0xFFF4F7FF) : const Color(0xFF1D2939),
        ));
    final detailColor =
        palette?.muted ??
        (EcjtuColors.mutedFrom(
          context,
          dark ? const Color(0xFFA9B8D0) : const Color(0xFF667085),
        ));
    final sectionBadge = SizedBox(
      key: ValueKey(
        'calendar-period-${course.sectionStart}-${course.courseName}',
      ),
      width: badgeWidth,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 9),
        decoration: BoxDecoration(
          color:
              palette?.subtle ??
              (dark ? const Color(0xFF142B4D) : const Color(0xFFEAF6FF)),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color:
                (desktop
                    ? EcjtuGlass.of(context).contentOutline
                    : palette?.border) ??
                (dark ? const Color(0xFF28496E) : const Color(0xFFCFE8F8)),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
              calendarPeriodLabel(course),
              textAlign: TextAlign.center,
              style: TextStyle(
                color:
                    palette?.focus ??
                    (dark ? const Color(0xFF8CC5FF) : const Color(0xFF035EAA)),
                fontFamily: sourceHanFamily,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            )),
            if (course.sectionStart > 0 && course.sectionEnd > 0) ...[
              const SizedBox(height: 4),
              Text(
                '节',
                style: TextStyle(
                  fontFamily: sourceHanFamily,
                  fontWeight: FontWeight.w500,
                  color: EcjtuColors.mutedFor(context),
                  fontSize: EcjtuMetrics.fontMicroFor(
                    MediaQuery.sizeOf(context),
                  ),
                  height: 1,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    final courseTitle = Text(
      titleFor(course),
      style: TextStyle(
        color: titleColor,
        fontSize: desktop || !compact ? 18 : 16,
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
    );
    final courseDetails = Text(
      details,
      style: TextStyle(
        color: detailColor,
        fontSize: desktop || !compact ? 15 : 13,
        height: compact ? 1.45 : 1.35,
      ),
    );
    return Container(
      key: ValueKey(
        'calendar-course-${course.sectionStart}-${course.courseName}-${course.eventStart}',
      ),
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: EcjtuMetrics.phoneLayout(context) ? 0 : 16,
        vertical: EcjtuMetrics.phoneLayout(context)
            ? 14
            : compact
            ? 15
            : 10,
      ),
      decoration: BoxDecoration(
        color: rowColor,
        border: desktop
            ? Border.all(color: EcjtuGlass.of(context).contentOutline)
            : Border(
                bottom: BorderSide(
                  color:
                      palette?.border ??
                      (dark
                          ? const Color(0xFF353535)
                          : const Color(0xFFE4E7EC)),
                ),
              ),
        borderRadius: desktop ? BorderRadius.circular(8) : null,
        boxShadow: desktop || compact
            ? const []
            : const [
                BoxShadow(
                  color: Color(0x06101828),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          sectionBadge,
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                courseTitle,
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  courseDetails,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CalendarCacheButton extends StatelessWidget {
  const _CalendarCacheButton({required this.selected, required this.onPressed});

  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return EcjtuDialogAction(
      onPressed: onPressed,
      label: selected ? '正在查看缓存数据' : '查看缓存数据',
    );
  }
}

class _CalendarStateBox extends StatelessWidget {
  const _CalendarStateBox({
    required this.title,
    required this.detail,
    this.actionLabel,
    this.onPressed,
  });

  final String title;
  final String detail;
  final String? actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = EcjtuMetrics.isCompact(size);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final captionSize = compact
        ? 11.0
        : size.width >= 1760
        ? 13.0
        : size.width >= 1360
        ? 12.0
        : 11.0;
    return Container(
      key: const ValueKey('calendar-state'),
      width: double.infinity,
      color: Colors.transparent,
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
              color: dark ? const Color(0xFFA9B8D0) : const Color(0xFF98A2B3),
              fontSize: compact ? 14 : 17,
              fontWeight: FontWeight.w400,
              height: 1.35,
            ),
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: dark ? const Color(0xFFA9B8D0) : const Color(0xFF667085),
                fontSize: captionSize,
                height: 1.45,
              ),
            ),
          ],
          if (actionLabel != null && onPressed != null) ...[
            const SizedBox(height: 14),
            EcjtuDialogAction(label: actionLabel!, onPressed: onPressed),
          ],
        ],
      ),
    );
  }
}

class _DayJumpButton extends StatelessWidget {
  const _DayJumpButton({required this.previous, required this.onPressed});

  final bool previous;
  static const gap = 6.0;
  static double arrowSize(bool phone) => phone ? 16.0 : 18.0;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final phone = EcjtuMetrics.phoneLayout(context);
    final height = phone ? 28.0 : 30.0;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor:
            EcjtuControlPalette.maybeOf(context)?.focus ?? EcjtuColors.primary,
        minimumSize: Size(0, height),
        maximumSize: Size(double.infinity, height),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        shape: const RoundedRectangleBorder(),
        overlayColor: EcjtuMetrics.phoneLayout(context)
            ? null
            : EcjtuControlPalette.maybeOf(context)?.subtle,
        textStyle: TextStyle(
          fontFamily: sourceHanFamily,
          fontFamilyFallback: sourceHanFallback,
          fontSize: phone ? 14 : 16,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: previous ? TextDirection.ltr : TextDirection.rtl,
        children: [
          Transform.flip(
            flipX: previous,
            child: Icon(Icons.arrow_forward_rounded,
                size: arrowSize(phone), textDirection: TextDirection.ltr),
          ),
          const SizedBox(width: gap),
          Text(previous ? '昨天' : '明天'),
        ],
      ),
    );
  }
}

class _DateChooser extends StatefulWidget {
  const _DateChooser({
    required this.value,
    required this.availableYears,
    this.onLoadYears,
    required this.onChanged,
  });
  final DateTime value;
  final List<int> availableYears;
  final Future<List<int>> Function()? onLoadYears;
  final ValueChanged<DateTime> onChanged;

  @override
  State<_DateChooser> createState() => _DateChooserState();
}

class _DateChooserState extends State<_DateChooser> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (anchor) => SizedBox(
      height: EcjtuMetrics.phoneLayout(context) ? 28 : 30,
      child: EcjtuDialogAction(
        label: '选择日期',
        minimumSize: Size(0, EcjtuMetrics.phoneLayout(context) ? 28 : 30),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        backgroundColor:
            EcjtuControlPalette.maybeOf(context)?.subtle ??
            (Theme.of(context).brightness == Brightness.dark
                ? EcjtuColors.darkControlSurface
                : Colors.white),
        textStyle: TextStyle(
          fontFamily: sourceHanFamily,
          fontFamilyFallback: sourceHanFallback,
          fontSize: EcjtuMetrics.phoneLayout(context) ? 13 : 15,
          fontWeight: FontWeight.w500,
          height: 1.2,
        ),
        onPressed: () async {
          if (_loading) return;
          _loading = true;
          var available = widget.availableYears;
          if (widget.onLoadYears != null) {
            try {
              available = await widget.onLoadYears!();
            } catch (error) {
              if (context.mounted)
                showEcjtuFeedback(context, error.toString());
              return;
            } finally {
              _loading = false;
            }
          }
          _loading = false;
          if (!context.mounted) return;
          final years = <int>{...available, widget.value.year}.toList()..sort();
          final date = await showEcjtuDatePicker(
            context: anchor,
            initialDate: widget.value,
            firstDate: DateTime(years.first),
            lastDate: DateTime(years.last, 12, 31),
            availableYears: years,
            minimumWidth: 320,
          );
          if (date != null && context.mounted) widget.onChanged(date);
        },
      ),
    ),
  );
}
