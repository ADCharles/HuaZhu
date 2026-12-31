import '../../app/business_updates.dart';
import '../../app/business_access.dart';
import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../../widgets/ecjtu_mobile_shell.dart';

import 'jwxt_credit_client.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../data/school_http_client.dart';
import '../../data/session_store.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ecjtu_desktop_navigation_scope.dart';
import '../../widgets/ecjtu_retained_pages.dart';
import '../workbench/smart_work_widgets.dart';
import '../calendar/calendar_models.dart';
import 'arrangement_controls.dart';
import 'arrangement_models.dart';
import 'curriculum_page.dart';
import 'curriculum_models.dart';
import 'exam_arrangement_view.dart';
import 'experiment_arrangement_view.dart';
import 'jwxt_experiment_client.dart';
import 'credit_statistics_page.dart';
import '../workbench/mobile_message_controls.dart';
import 'weixin_credit_client.dart';
import 'empty_classroom_page.dart';
import 'weixin_empty_classroom_client.dart';
import 'schedule_view.dart';
import 'score_models.dart';
import 'score_page.dart';
import 'jwxt_info_tools_page.dart';
import 'jwxt_evaluation_client.dart';
import 'jwxt_evaluation_page.dart';
import 'small_class_page.dart';

export 'jwxt_evaluation_page.dart' show kJwxtToolEvaluation;

enum AcademicPage { arrangement, scores, curriculum }

class ArrangementPage extends StatefulWidget {
  const ArrangementPage({
    super.key,
    required this.page,
    this.showPageTitle = true,
    this.academicDirectory,
    this.businessSelected = true,
    this.calendarDate,
    this.calendarContext,
    this.snapshot = const ArrangementSnapshot(),
    this.showAllViews = false,
    this.arrangementLoading = false,
    this.arrangementError,
    this.examSynced = false,
    this.onRequestArrangement,
    this.onRequestSmallClassData,
    this.wechatExams = false,
    this.wechatCredits,
    this.wechatClassrooms,
    this.onCreditSourceChanged,
    this.onClassroomSourceChanged,
    this.onExamSourceChanged,
    this.onRequestExperiments,
    this.initialExperiments,
    this.experimentSyncing = false,
    this.experimentLoadFailed = false,
    this.showHours = false,
    this.showCredit = false,
    this.showSmallClass = false,
    this.onShowHoursChanged,
    this.onShowCreditChanged,
    this.onShowSmallClassChanged,
    this.selectedScheduleTerm,
    this.onSelectedScheduleTermChanged,
    this.scoreSnapshot = const ScoreSnapshot(),
    this.scoreLoading = false,
    this.scorePlanningLoading,
    this.scoresSynced = true,
    this.scoreError,
    this.scorePlanningError,
    this.scoreEvaluationRequired = false,
    this.scoreEvaluationAvailable,
    this.checkEvaluationAvailability,
    this.onOpenScoreEvaluation,
    this.evaluationClient,
    this.evaluationStudentId = '',
    this.onEvaluationSubmitted,
    this.evaluationRevision = 0,
    this.onRequestScores,
    this.onRequestScoreDetails,
    this.scoresActive = true,
    this.studentId = '',
    this.selectedScoreTerm = 'all',
    this.onSelectedScoreTermChanged,
    this.curriculumSnapshot = const CurriculumSnapshot(),
    this.curriculumLoading = false,
    this.curriculumSynced = false,
    this.curriculumError,
    this.onOpenCurriculum,
    this.onRequestCurriculum,
    this.onOpenJwxtInfoTool,
    this.jwxtHttp,
    this.jwxtSessions,
    this.onRequestEmptyClassrooms,
    this.initialEmptyClassrooms,
    this.weixinEmptyClassroomClient,
    this.weixinCreditClient,
    this.calendarUrl = '',
    this.onOpenCalendarSettings,
    this.peekAcademicCredits,
    this.loadAcademicCredits,
    this.loadCachedAcademicCredits,
    this.creditsOffline = false,
    this.onRefreshCredits,
    this.currentTerm,
    this.currentWeek,
    this.initialFullSchedule,
    this.onScheduleViewChanged,
    this.initialSection = ArrangementSection.courses,
    this.onSectionChanged,
    this.initialToolView = 0,
    this.onToolViewChanged,
    this.adaptiveMobileNavigation = false,
    this.onToolsBack,
    this.onAcademicBack,this.academicBackLabel='返回教务',
  });

  final AcademicCreditSummary? Function()? peekAcademicCredits;
  final Future<AcademicCreditSummary> Function()? loadAcademicCredits;
  final Future<AcademicCreditSummary> Function()? loadCachedAcademicCredits;
  final bool creditsOffline;
  final VoidCallback? onRefreshCredits;
  final AcademicPage page;
  final bool adaptiveMobileNavigation;
  final VoidCallback? onToolsBack;
  final VoidCallback? onAcademicBack;
  final String academicBackLabel;
  final bool showPageTitle;
  final DateTime? calendarDate;
  final CalendarAcademicContext? calendarContext;
  final ArrangementSnapshot snapshot;
  final bool showAllViews;
  final bool arrangementLoading;
  final Widget? academicDirectory;
  final bool businessSelected;
  final String? arrangementError;
  final bool examSynced;
  final VoidCallback? onRequestArrangement;
  final VoidCallback? onRequestSmallClassData;
  final bool wechatExams;
  final bool? wechatCredits;
  final bool? wechatClassrooms;
  final ValueChanged<bool>? onCreditSourceChanged;
  final ValueChanged<bool>? onClassroomSourceChanged;
  final ValueChanged<bool>? onExamSourceChanged;
  final Future<ExperimentCatalog> Function({String? term})?
  onRequestExperiments;
  final ExperimentCatalog? initialExperiments;
  final bool experimentSyncing;
  final bool experimentLoadFailed;
  final bool showHours;
  final bool showCredit;
  final bool showSmallClass;
  final ValueChanged<bool>? onShowHoursChanged;
  final ValueChanged<bool>? onShowCreditChanged;
  final ValueChanged<bool>? onShowSmallClassChanged;
  final String? selectedScheduleTerm;
  final ValueChanged<String>? onSelectedScheduleTermChanged;
  final ScoreSnapshot scoreSnapshot;
  final bool scoreLoading;
  final bool? scorePlanningLoading;
  final bool scoresSynced;
  final String? scoreError;
  final String? scorePlanningError;
  final bool scoreEvaluationRequired;
  final JwxtEvaluationAvailability? scoreEvaluationAvailable;
  final Future<void> Function()? checkEvaluationAvailability;
  final VoidCallback? onOpenScoreEvaluation, onEvaluationSubmitted;
  final JwxtEvaluationClient? evaluationClient;
  final String evaluationStudentId;
  final int evaluationRevision;
  final VoidCallback? onRequestScores;
  final Future<void>? Function()? onRequestScoreDetails;
  final bool scoresActive;
  final String studentId;
  final String selectedScoreTerm;
  final ValueChanged<String>? onSelectedScoreTermChanged;
  final CurriculumSnapshot curriculumSnapshot;
  final bool curriculumLoading;
  final bool curriculumSynced;
  final String? curriculumError;
  final VoidCallback? onOpenCurriculum;
  final VoidCallback? onRequestCurriculum;

  /// 打开教务信息查询子页（教师课表/教师授课/班级上课/学生手册），由壳层实现。
  final ValueChanged<int>? onOpenJwxtInfoTool;

  /// 教务 HTTP 会话（由壳层传入），供教师课表/教师授课/班级上课/学生手册使用。
  final SchoolHttpClient? jwxtHttp;
  final SessionStore? jwxtSessions;
  final Future<EmptyClassroomCatalog> Function(EmptyClassroomQuery)?
  onRequestEmptyClassrooms;
  final EmptyClassroomCatalog? initialEmptyClassrooms;
  final WeixinEmptyClassroomClient? weixinEmptyClassroomClient;
  final WeixinCreditClient? weixinCreditClient;
  final String calendarUrl;
  final VoidCallback? onOpenCalendarSettings;
  final String? currentTerm;
  final int? currentWeek;
  final bool? initialFullSchedule;
  final ValueChanged<bool>? onScheduleViewChanged;
  final ArrangementSection initialSection;
  final ValueChanged<ArrangementSection>? onSectionChanged;
  final int initialToolView;
  final ValueChanged<int>? onToolViewChanged;

  @override
  State<ArrangementPage> createState() => _ArrangementPageState();
}

class _ArrangementPageState extends State<ArrangementPage> {
  ArrangementSection _section = ArrangementSection.courses;
  String? _selectedTerm;
  final _examSelections = <(ExamArrangementType, bool), String>{};
  (ExamArrangementType, bool) get _examSelectionKey =>
      (_examType, _examType == ExamArrangementType.regular && widget.wechatExams);
  String get _selectedExamTerm => _examSelections[_examSelectionKey] ?? 'all';
  int? _selectedWeek;
  var _selectedDay = 0;
  void _moveDay(int delta) {
    final day = _selectedDay + delta;
    if (day < 0 || day > 6) {
      final week = _effectiveWeek;
      if (week == null || !_weeksForSelectedTerm().contains(week + delta)) return;
      _onWeekChanged(week + delta);
    }
    setState(() => _selectedDay = day % 7);
  }
  var _showFullSchedule = true;
  bool _scheduleModeTouched = false;
  String get _scheduleModeKey => 'ecjtu.schedule.full.${widget.studentId}';
  Future<void> _restoreScheduleMode() async {
    final value = (await SharedPreferences.getInstance()).getBool(
      _scheduleModeKey,
    );
    if (!mounted || _scheduleModeTouched || value == null) return;
    if (_showFullSchedule != value) {
      setState(() => _showFullSchedule = value);
    }
    _scheduleViewInitialized = true;
    widget.onScheduleViewChanged?.call(value);
  }

  bool _scheduleViewInitialized = false;
  late bool _showHours;
  late bool _showCredit;
  late bool _showSmallClass;
  var _manualTermSelection = false;
  var _manualWeekSelection = false;
  ExperimentCatalog? _experimentCatalog;
  String? _experimentTerm;
  Object? _experimentRequest;
  bool get _experimentLoading => _experimentRequest != null;
  String? _experimentError;
  late int _toolView = widget.initialToolView;
  final _evaluationPage = GlobalKey<JwxtEvaluationPageState>();
  String? _lastAcademicBusiness;
  ScrollController? _arrangementScroll;
  List<String>? _scheduleTerms;
  (String, int?, int?)? _weekInputs;
  List<int> _availableWeeks = const [];
  Object? _contentInputs;
  List<Object>? _contentRecords;
  Widget? _content;
  ArrangementFilters? _filters;
  ScheduleDisplayOptions? _displayOptions;
  WeekdaySegmentedControl? _weekdayControl;

  @override
  void dispose() {
    _arrangementScroll?.dispose();
    super.dispose();
  }

  void _selectTool(int value) {
    setState(() => _toolView = value);
    widget.onToolViewChanged?.call(value);
    if (value == 1 && BusinessAccess.allows(RemoteFeature.curriculum)) {
      if (widget.onOpenCurriculum case final open?) {
        open();
      } else if (widget.curriculumSnapshot.records.isEmpty &&
          !widget.curriculumSynced &&
          !widget.curriculumLoading) {
        widget.onRequestCurriculum?.call();
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _restoreScheduleMode();
    _section = widget.initialSection;
    _experimentCatalog = widget.initialExperiments;
    _experimentTerm = 'all';
    _selectedTerm = _normalizedTerm(widget.selectedScheduleTerm);
    _selectedDay = DateTime.now().weekday - 1;
    _showHours = widget.showHours;
    _showCredit = widget.showCredit;
    _showSmallClass = widget.showSmallClass;
    _manualTermSelection = _selectedTerm != null;
    _applyCalendarContext();
    _normalizeSelection();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_scheduleViewInitialized) {
      _showFullSchedule = widget.initialFullSchedule ?? !_compact;
      _scheduleViewInitialized = true;
    }
  }

  @override
  void didUpdateWidget(covariant ArrangementPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studentId != widget.studentId ||
        !identical(oldWidget.snapshot.schedules, widget.snapshot.schedules)) {
      _scheduleTerms = null;
      _weekInputs = null;
    }
    if (oldWidget.studentId != widget.studentId) {
      _examSelections.clear();
      _experimentTerm = 'all';
      _content = null;
      _contentRecords = null;
      _filters = null;
      _displayOptions = null;
      _weekdayControl = null;
    }
    if (oldWidget.initialFullSchedule != widget.initialFullSchedule &&
        widget.initialFullSchedule != null) {
      _showFullSchedule = widget.initialFullSchedule!;
    }
    if (oldWidget.initialToolView != widget.initialToolView) {
      _toolView = widget.initialToolView;
    }
    if (oldWidget.studentId != widget.studentId ||
        widget.initialExperiments != oldWidget.initialExperiments) {
      _experimentRequest = null;
      _experimentError = null;
      _experimentCatalog = widget.initialExperiments;
      if (_experimentCatalog?.terms.contains(_experimentTerm) != true) {
        _experimentTerm = 'all';
      }
    }
    if (oldWidget.initialSection != widget.initialSection &&
        _section != widget.initialSection) {
      _section = widget.initialSection;
      _manualTermSelection = _normalizedTerm(widget.selectedScheduleTerm) != null;
      _manualWeekSelection = false;
    }
    if (oldWidget.selectedScheduleTerm != widget.selectedScheduleTerm ||
        oldWidget.studentId != widget.studentId) {
      _selectedTerm = _normalizedTerm(widget.selectedScheduleTerm);
      _manualTermSelection = _selectedTerm != null;
    }
    if (_calendarContextChanged(oldWidget)) _applyCalendarContext();
    if (oldWidget.showHours != widget.showHours) {
      _showHours = widget.showHours;
    }
    if (oldWidget.showCredit != widget.showCredit) {
      _showCredit = widget.showCredit;
    }
    if (oldWidget.showSmallClass != widget.showSmallClass) {
      _showSmallClass = widget.showSmallClass;
    }
    _normalizeSelection();
  }

  @override
  Widget build(BuildContext context) {
    Widget scrollPage(Widget child, {bool isolateScrollPainting = false}) =>
        EcjtuPageColumn(
          isolateScrollPainting: isolateScrollPainting,
          child: WorkbenchContentFrame(child: child),
        );
    final scoreNavigation = widget.adaptiveMobileNavigation &&
        (Theme.of(context).platform == TargetPlatform.iOS ||
         Theme.of(context).platform == TargetPlatform.android);
    Widget scores() => ScoresPage(backLabel:widget.academicBackLabel,
      onBack: widget.onAcademicBack,
      showPageTitle: widget.showPageTitle,
      ownsScroll: scoreNavigation,
      key: const ValueKey('scores'),
      snapshot: widget.scoreSnapshot,
      loading: widget.scoreLoading,
      planningLoading: widget.scorePlanningLoading,
      synced: widget.scoresSynced,
      error: widget.scoreError,
      planningError: widget.scorePlanningError,
      evaluationRequired: widget.scoreEvaluationRequired,
      evaluationAvailable: widget.creditsOffline
          ? null
          : widget.scoreEvaluationAvailable,
      onOpenEvaluation: widget.onOpenScoreEvaluation,
      onRequestSync: widget.onRequestScores,
      onRequestDetails: widget.onRequestScoreDetails,
      active: widget.scoresActive && widget.page == AcademicPage.scores,
      registrations: widget.snapshot.registrations,
      studentId: widget.studentId,
      selectedTerm: widget.selectedScoreTerm,
      onSelectedTermChanged: widget.onSelectedScoreTermChanged,
    );
    Widget buildBusiness(String route) {
      final tool = route.startsWith('tool:');
      final feature = route == 'scores' ? RemoteFeature.scores
          : tool ? BusinessAccess.tool(int.parse(route.substring(5)))
          : BusinessAccess.academicSection(_section.name);
      if (!BusinessAccess.allows(feature)) {
        return FeatureUnavailable(feature, backLabel: tool ? '返回教务工具' : widget.academicBackLabel,
            back: tool ? () => _selectTool(0) : widget.onAcademicBack);
      }
      if (route == 'arrangement' &&
          widget.adaptiveMobileNavigation &&
          EcjtuMetrics.phoneLayout(context)) {
        return Builder(
          builder: (context) => _buildArrangement(context, slivers: true),
        );
      }
      if (route == 'scores' && scoreNavigation) return scores();
      if (!tool) {
        return scrollPage(route == 'arrangement' ? Builder(builder: _buildArrangement) : scores());
      }
      final view = int.parse(route.substring(5));
      if (view==0) return scrollPage(_buildAcademicTool(view));
      final ownsScroll = widget.adaptiveMobileNavigation && EcjtuMetrics.phoneLayout(context) &&
          (view == 4 || view == 1 && EcjtuMetrics.isCompact(MediaQuery.sizeOf(context)));
      final body=Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        FeatureAdvisory(feature, bounded: ownsScroll),
        if (ownsScroll)
          Expanded(child:view==4?_smallClasses(ownsScroll:true):_curriculum(ownsScroll:true))
        else
          _buildAcademicTool(view),
      ]);
      return ownsScroll ? body : scrollPage(body, isolateScrollPainting: view == kJwxtToolEvaluation);
    }

    if (!widget.adaptiveMobileNavigation) {
      return EcjtuRetainedPages(
        activePage: widget.page == AcademicPage.curriculum
            ? 'tool:$_toolView'
            : widget.page.name,
        pageBuilder: buildBusiness,
      );
    }
    final toolsDirectory =
        widget.businessSelected && widget.page == AcademicPage.curriculum;
    final showBusiness =
        widget.businessSelected && (!toolsDirectory || _toolView != 0);
    if (showBusiness) {
      _lastAcademicBusiness = toolsDirectory
          ? 'tool:$_toolView'
          : widget.page.name;
    }
    return EcjtuMobileDirectoryDetail(
      onDirectoryBack: toolsDirectory ? widget.onAcademicBack : null,
      directoryIdentity: toolsDirectory,
      directory: SmartWorkPageSwitcher(
        pageKey: ValueKey(toolsDirectory ? 'academic-tools' : 'academic-root'),
        navigationDepth: toolsDirectory ? 1 : 0,
        onBack: widget.onAcademicBack,
        child: toolsDirectory
            ? scrollPage(_buildAcademicTool(0))
            : widget.academicDirectory ?? const SizedBox.shrink(),
      ),
      showBusiness: showBusiness,
      onBusinessBack: toolsDirectory
          ? () {
              if (_toolView == kJwxtToolEvaluation &&
                  (_evaluationPage.currentState?.backToCourses() ?? false)) {
                return;
              }
              _selectTool(0);
            }
          : widget.onAcademicBack,
      business: _lastAcademicBusiness == null
          ? const SizedBox.shrink()
          : EcjtuRetainedPages(
              activePage: _lastAcademicBusiness!,
              pageBuilder: buildBusiness,
            ),
    );
  }

  CurriculumPage _curriculum({bool ownsScroll = false}) => CurriculumPage(
    key: const ValueKey('curriculum'),
    snapshot: widget.curriculumSnapshot,
    loading: widget.curriculumLoading,
    synced: widget.curriculumSynced || widget.creditsOffline,
    error: widget.curriculumError,
    onBack: () => _selectTool(0),
    ownsScroll: ownsScroll,
  );

  SmallClassPage _smallClasses({bool ownsScroll = false}) => SmallClassPage(
    ownsScroll: ownsScroll,
    snapshot: widget.snapshot,
    currentTerm: widget.currentTerm,
    loading: widget.arrangementLoading,
    error: widget.arrangementError,
    onRequest:
        widget.onRequestSmallClassData ?? widget.onRequestArrangement,
    onBack: () => _selectTool(0),
  );

  Widget _buildAcademicTool(int view) {
    final feature = BusinessAccess.tool(view);
    if (!BusinessAccess.allows(feature)) {
      return FeatureUnavailable(feature, inline: true);
    }
    if (view == kJwxtToolEvaluation) {
      return JwxtEvaluationPage(
        key: _evaluationPage,
        client: widget.evaluationClient,
        studentId: widget.evaluationStudentId,
        offline: widget.creditsOffline,
        onSubmitted: widget.onEvaluationSubmitted,
        onBack: () => _selectTool(0),
      );
    }
    if (view == 4) return _smallClasses();
    if (view == 1) return _curriculum();
    if (view == 3) {
      return CreditStatisticsPage(
        key: ValueKey(widget.studentId),
        preferWechat: widget.wechatCredits,
        onSourceChanged: widget.onCreditSourceChanged,
        peekAcademicCredits: widget.peekAcademicCredits,
        loadAcademicCredits: widget.loadAcademicCredits,
        loadCachedAcademicCredits: widget.loadCachedAcademicCredits,
        offline: widget.creditsOffline,
        onRefreshCredits: widget.onRefreshCredits,
        scoreSnapshot: widget.scoreSnapshot,
        evaluationRequired: widget.scoreEvaluationRequired,
        evaluationAvailable: widget.creditsOffline
            ? null
            : widget.scoreEvaluationAvailable,
        checkEvaluationAvailability: widget.checkEvaluationAvailability,
        onOpenEvaluation: widget.onOpenScoreEvaluation,
        evaluationRevision: widget.evaluationRevision,
        onBack: () => _selectTool(0),
        calendarUrl: widget.calendarUrl,
        onOpenCalendarSettings: widget.onOpenCalendarSettings ?? () {},
        creditClient:
            widget.weixinCreditClient ?? WeixinCreditClient(SchoolHttpClient()),
      );
    }
    if (view == 2) {
      return EmptyClassroomPage(
        key: ValueKey(widget.studentId),
        preferWechat: widget.wechatClassrooms ??
            (WeixinCreditClient.extractWeiXinId(widget.calendarUrl)?.trim().isNotEmpty ?? false),
        onSourceChanged: widget.onClassroomSourceChanged,
        initialCatalog: widget.initialEmptyClassrooms,
        onBack: () => _selectTool(0),
        onSearch: widget.onRequestEmptyClassrooms,
        currentTerm: widget.currentTerm,
        currentWeek: widget.currentWeek,
        weixinClient: widget.weixinEmptyClassroomClient,
        onRefresh: () => widget.jwxtHttp?.clearAcademicQueryCache(),
      );
    }
    if (view >= kJwxtToolTeacherSchedule) {
      return JwxtInfoToolPage(
        key: ValueKey('jwxt-info-$view'),
        title: switch (view) {
          kJwxtToolTeacherSchedule => '教师课表',
          kJwxtToolTeacherAssign => '教师授课情况',
          kJwxtToolClassTask => '班级课表',
          _ => '学生手册',
        },
        kind: view,
        studentId: widget.studentId,
        http: widget.jwxtHttp ?? SchoolHttpClient(),
        sessions: widget.jwxtSessions ?? PersistentSessionStore(),
        onBack: () => _selectTool(0),
      );
    }
    final tiles = [
      ('培养方案', 'smart_work_book.svg'),
      ('空教室', 'smart_work_grid.svg'),
      ('学分统计', 'smart_work_id_card.svg'),
      ('小班序号查询', 'smart_work_users.svg'),
      ('教师课表', 'smart_work_profile.svg'),
      ('教师授课情况', 'smart_work_search.svg'),
      ('班级课表', 'smart_work_users.svg'),
      ('学生手册', 'smart_work_book.svg'),
      ('快速评教', 'smart_work_clipboard.svg'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showPageTitle)
          SizedBox(
            height: EcjtuMetrics.pageHeaderHeightFor(context),
            child: EcjtuSectionTitle(
              '教务工具',
              lineHeight: 1.15,
              action:
                  widget.adaptiveMobileNavigation && widget.onToolsBack != null
                  ? EcjtuBackAction(
                      label: widget.academicBackLabel,
                      onPressed: widget.onToolsBack,
                    )
                  : null,
            ),
          ),
        if (widget.showPageTitle)
          SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
        const FeatureAdvisory(RemoteFeature.academicTools),
        SmartWorkTileGrid(
          itemCount: tiles.length,
          itemBuilder: (context, index, compact) => SmartWorkMenuTile(
            title: tiles[index].$1,
            icon: tiles[index].$2,
            compact: compact,
            selected: widget.adaptiveMobileNavigation && _toolView == index + 1,
            onPressed: () {
              _selectTool(index + 1);
            },
          ),
        ),
      ],
    );
  }

  Widget _scheduleRefreshLabel() => _refreshLabel('课程表');

  Widget _refreshLabel(String title) => SmartWorkLoadingText(
    message: '正在获取最新$title',
    textKey: const ValueKey('arrangement-refresh-status'),
    maxLines: 1,
  );

  ArrangementFilters _sectionFilters(bool courses, int? week) {
    final terms = _termsForSection();
    final weeks = courses ? _weeksForSelectedTerm() : const <int>[];
    final allowAll = !courses || !_displayCompactSchedule;
    final term = courses
        ? _selectedTerm
        : _section == ArrangementSection.experiments
        ? _experimentTerm
        : _selectedExamTerm;
    final previous = _filters;
    if (previous != null &&
        previous.section == _section &&
        previous.allowAllWeeks == allowAll &&
        previous.selectedTerm == term &&
        previous.selectedWeek == week &&
        listEquals(previous.terms, terms) &&
        listEquals(previous.weeks, weeks)) {
      return previous;
    }
    return _filters = ArrangementFilters(
      section: _section,
      allowAllWeeks: allowAll,
      terms: terms,
      weeks: weeks,
      selectedTerm: term,
      selectedWeek: week,
      onTermChanged: _onTermChanged,
      onWeekChanged: _onWeekChanged,
    );
  }

  ScheduleDisplayOptions _scheduleOptions() {
    final previous = _displayOptions;
    if (previous != null &&
        previous.showHours == _showHours &&
        previous.showCredit == _showCredit &&
        previous.showSmallClass == _showSmallClass) {
      return previous;
    }
    return _displayOptions = ScheduleDisplayOptions(
      showHours: _showHours,
      showCredit: _showCredit,
      showSmallClass: _showSmallClass,
      onHoursChanged: _changeShowHours,
      onCreditChanged: _changeShowCredit,
      onSmallClassChanged: _changeShowSmallClass,
    );
  }

  WeekdaySegmentedControl _weekdays() {
    final previous = _weekdayControl;
    if (previous != null && previous.selectedDay == _selectedDay) return previous;
    return _weekdayControl = WeekdaySegmentedControl(
      selectedDay: _selectedDay,
      onChanged: (value) => setState(() => _selectedDay = value),
    );
  }

  Widget _arrangementFilters(
    ArrangementFilters selector, {
    required bool desktop,
    required bool switchSource,
    required bool refreshing,
  }) {
    const gap = 12.0;
    final tabsWidth = desktop ? 176.0 : 146.0;
    final tabs = switchSource
        ? SizedBox(
            width: tabsWidth,
            child: MessageViewTabs(
              labels: const ['教务端', '微信端'],
              selected: widget.wechatExams ? 1 : 0,
              onChanged: (index) => widget.onExamSourceChanged!(index == 1),
            ),
          )
        : null;
    return LayoutBuilder(
      key: desktop ? null : const ValueKey('arrangement-filter-row'),
      builder: (context, constraints) {
        final size = MediaQuery.sizeOf(context);
        final termWidth = !desktop || EcjtuMetrics.isCompact(size) ? 112 : 132;
        final labelSize = MediaQuery.textScalerOf(context).scale(
          EcjtuMetrics.fontBodyFor(size),
        );
        final stacked = tabs != null &&
            constraints.maxWidth < termWidth + tabsWidth + 2 * gap + 5 * labelSize;
        final row = Row(
          children: [
            selector,
            if (tabs != null && !stacked) ...[const SizedBox(width: gap), tabs],
            if (refreshing) ...[
              const SizedBox(width: gap),
              Expanded(child: _refreshLabel(_section.title)),
            ],
          ],
        );
        if (!stacked) return row;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [row, const SizedBox(height: 8), tabs],
        );
      },
    );
  }

  Widget _buildArrangement(BuildContext context, {bool slivers = false}) {
    final desktop = !EcjtuMetrics.phoneLayout(context);
    final independent =
        widget.adaptiveMobileNavigation ||
        EcjtuDesktopNavigationScope.secondaryOf(context);
    final courses = _section == ArrangementSection.courses;
    final week = courses ? _effectiveWeek : null;
    final selector = _sectionFilters(courses, week);
    final refreshing = _section == ArrangementSection.experiments
        ? _experimentLoading || widget.experimentSyncing
        : widget.arrangementLoading;
    final switchSource = _section == ArrangementSection.exams &&
        widget.onExamSourceChanged != null &&
        (WeixinCreditClient.extractWeiXinId(widget.calendarUrl)?.trim().isNotEmpty ?? false);
    final filters = !courses
        ? _arrangementFilters(
            selector,
            desktop: desktop,
            switchSource: switchSource,
            refreshing: refreshing,
          )
        : !desktop
        ? Row(
            key: const ValueKey('arrangement-filter-row'),
            children: [
              selector,
              if (refreshing) ...[
                const SizedBox(width: 12),
                Expanded(child: _refreshLabel(_section.title)),
              ],
            ],
          )
        : Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              selector,
              if (refreshing) _scheduleRefreshLabel(),
            ],
          );
    final body = _buildContent(
      slivers: slivers,
      refreshing: refreshing,
      week: week,
    );
    final error = !courses && _section != ArrangementSection.experiments && !refreshing
        ? widget.arrangementError
        : null;
    final failure = error == null
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SmartWorkInlineMessage(message: error, error: true),
              if (widget.onRequestArrangement != null)
                ArrangementActionButton(
                  label: '重新读取',
                  onPressed: widget.onRequestArrangement,
                ),
            ],
          );
    final header = widget.showPageTitle
        ? _ArrangementHeader(
            backLabel: widget.academicBackLabel,
            title: independent
                ? BusinessUpdates.layout(_section.title).title ?? _section.title
                : '安排',
            filters: filters,
            showFilters: false,
            onBack: widget.onAcademicBack,
          )
        : null;
    final content = Column(
      key: const ValueKey('arrangement'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (header != null) slivers ? RepaintBoundary(child: header) : header,
        SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
        FeatureAdvisory(BusinessAccess.academicSection(_section.name)),
        if (!desktop) ...[filters, const SizedBox(height: 12)],
        if (!independent)
          ArrangementSegmentedControl(
            value: _section,
            onChanged: (value) {
              setState(() {
                _section = value;
                _normalizeSelection();
              });
              widget.onSectionChanged?.call(value);
            },
          ),
        if (desktop) ...[
          Wrap(
            key: const ValueKey('arrangement-filter-row'),
            spacing: 20,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              filters,
              if (courses) _scheduleOptions(),
            ],
          ),
          const SizedBox(height: 12),
        ] else if (!independent)
          const SizedBox(height: 12),
        if (_section == ArrangementSection.courses) ...[
          if (widget.showAllViews) ...[
            Row(
              children: [
                Expanded(
                  child: ScheduleViewModeControl(
                    showFullSchedule: _showFullSchedule,
                    onChanged: (value) {
                      _scheduleModeTouched = true;
                      setState(() => _showFullSchedule = value);
                      SharedPreferences.getInstance().then(
                        (prefs) => prefs.setBool(_scheduleModeKey, value),
                      );
                      widget.onScheduleViewChanged?.call(value);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          if (widget.arrangementError != null)
            SmartWorkInlineMessage(
              message: widget.arrangementError!,
              error: true,
            ),
          if (!desktop) ...[
            _scheduleOptions(),
            const SizedBox(height: 20),
          ],
          if (_displayCompactSchedule) ...[
            _weekdays(),
            const SizedBox(height: 14),
          ],
        ],
        if (courses)
          slivers && _displayCompactSchedule ? RepaintBoundary(child: body) : body
        else if (!slivers) ...[
          body,
          ?failure,
        ],
      ],
    );
    if (!slivers) return content;
    return EcjtuPageSlivers(
      controller: _arrangementScroll ??= ScrollController(),
      contentFrameMaxWidth: 1580,
      scrollCacheExtent: courses ? null : const ScrollCacheExtent.pixels(96),
      slivers: [
        SliverToBoxAdapter(
          child: IndexedSemantics(
            index: 0,
            child: RepaintBoundary(child: content),
          ),
        ),
        if (!courses) body,
        if (failure != null) SliverToBoxAdapter(child: failure),
      ],
    );
  }

  // Mobile previews can recreate a list with the same records on each shell
  // update. Keep only the current section's body, independent of its header.
  Widget _contentFor<T extends Object>(
    List<T> records,
    Object inputs,
    Widget Function(List<T>) build,
  ) {
    final previous = _contentRecords;
    final source = previous is List<T> && listEquals(previous, records)
        ? previous
        : List<T>.of(records, growable: false);
    if (_content != null &&
        _contentInputs == inputs &&
        identical(source, previous)) {
      return _content!;
    }
    _contentRecords = source;
    _contentInputs = inputs;
    return _content = build(source);
  }

  void _requestSchedule() => widget.onRequestArrangement?.call();

  Widget _buildContent({
    required bool slivers,
    required bool refreshing,
    required int? week,
  }) {
    if (_section == ArrangementSection.courses) {
      final slots = widget.snapshot.schedules.where((r) => r.term == _selectedTerm);
      if (!slots.any((r) => !r.noScheduledTime) && (refreshing || slots.isNotEmpty || widget.arrangementError != null)) {
        if (!refreshing && widget.arrangementError == null) {
          return Center(child: Text(BusinessUpdates.layout('课程表').empty ?? '该学期暂无排课时间'));
        }
        return const SizedBox.shrink();
      }
      final compact = _displayCompactSchedule;
      return _contentFor(
        widget.snapshot.schedules,
        (
          _section,
          compact,
          _selectedTerm,
          week,
          _selectedDay,
          _showHours,
          _showCredit,
          _showSmallClass,
          widget.onRequestArrangement != null,
        ),
        (records) => ScheduleView(
          onDayStep: _moveDay,
          compactOverride: compact,
          records: records,
          term: _selectedTerm,
          week: week,
          day: _selectedDay,
          showHours: _showHours,
          showCredit: _showCredit,
          showSmallClass: _showSmallClass,
          onRequestSync: widget.onRequestArrangement == null
              ? null
              : _requestSchedule,
        ),
      );
    }
    if (_section == ArrangementSection.experiments) {
      final currentWeek =
          widget.snapshot.currentWeek ?? widget.calendarContext?.teachingWeek;
      final cached = _experimentCatalog != null;
      final error = refreshing
          ? null
          : _experimentError ??
              (widget.experimentLoadFailed ? '实验安排暂时无法读取' : null);
      if (!cached && error == null) {
        return slivers ? const SliverToBoxAdapter() : const SizedBox.shrink();
      }
      return _contentFor(
        _experimentCatalog?.records ?? const <ExperimentRecord>[],
        (_section, slivers, _experimentTerm, currentWeek, cached, error),
        (records) => ExperimentArrangementView(
          asSliver: slivers,
          records: _experimentTerm == 'all'
              ? records
              : records
                    .where((record) => record.term == _experimentTerm)
                    .toList(),
          currentWeek: currentWeek,
          hasCachedResult: cached,
          loading: false,
          showLoadingIndicator: false,
          error: error,
          onRetry: () => _loadExperiments(force: true),
        ),
      );
    }
    final complete = _examType == ExamArrangementType.retake
        ? widget.snapshot.retakesConfirmed
        : _examFeed?.updatedAt != null;
    final synced = _selectedExamTerm == 'all'
        ? widget.examSynced || complete
        : _confirmedExamTerms.contains(_selectedExamTerm);
    return _contentFor(
      _examRecords,
      (_section, slivers, _selectedExamTerm, synced, widget.wechatExams),
      (records) => ExamArrangementView(
        asSliver: slivers,
        records: records,
        term: _selectedExamTerm,
        type: _examType,
        synced: synced,
        showSmallClass: _examType != ExamArrangementType.regular || !widget.wechatExams,
        showLoadingIndicator: false,
      ),
    );
  }

  ExamArrangementType get _examType => _section == ArrangementSection.retakes
      ? ExamArrangementType.retake
      : ExamArrangementType.regular;

  ExamFeed? get _examFeed {
    if (_examType == ExamArrangementType.retake) return null;
    final sources = widget.snapshot.examSources;
    return widget.wechatExams ? sources?.wx : sources?.official;
  }

  List<ExamRecord> get _examRecords => _examFeed?.rows ?? widget.snapshot.exams;

  Set<String> get _confirmedExamTerms => _examType == ExamArrangementType.retake
      ? widget.snapshot.retakeTerms
      : _examFeed?.terms ?? const {};

  bool get _compact => EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));

  /// Android exposes the legacy pair 全部显示 / 日程表: 全部显示 shows the in-page
  /// 日程表/完整课表 switcher, 日程表 always renders the compact day list even in
  /// landscape where the viewport is wide enough for the full grid.
  bool get _displayCompactSchedule => widget.showAllViews
      ? !_showFullSchedule
      : (Platform.isAndroid ? true : _compact);

  bool get _previewingOtherTerm {
    final current = widget.currentTerm ?? widget.calendarContext?.term ?? widget.snapshot.currentTerm;
    return current != null && current.isNotEmpty && _selectedTerm != null && current != _selectedTerm;
  }

  int? get _effectiveWeek {
    if (_selectedWeek != null) return _selectedWeek;
    final contextWeek = !_manualWeekSelection && !_previewingOtherTerm
        ? widget.calendarContext?.teachingWeek
        : null;
    if (contextWeek != null) return contextWeek;
    if (_displayCompactSchedule) {
      final weeks = _weeksForSelectedTerm();
      return weeks.isEmpty ? null : weeks.first;
    }
    return null;
  }

  List<String> _termsForSection() {
    if (_section == ArrangementSection.experiments) {
      final terms = _experimentCatalog?.terms ?? const <String>[];
      return <String>['all', ...terms];
    }
    if (_section == ArrangementSection.courses) {
      final terms = [...(_scheduleTerms ??= widget.snapshot.scheduleTerms)];
      final selected = _selectedTerm;
      if (selected != null && !terms.contains(selected)) {
        terms.insert(0, selected);
      }
      final contextTerm = widget.currentWeek != null
          ? (widget.currentTerm ?? '').trim()
          : widget.calendarContext?.term.trim() ?? '';
      if (contextTerm.isNotEmpty && !terms.contains(contextTerm)) {
        terms.insert(0, contextTerm);
      }
      return terms;
    }
    final type = _examType;
    final terms = <String>{
      ..._confirmedExamTerms,
      for (final record in _examRecords)
        if (record.type == type) record.term,
    }.toList()..sort((left, right) => right.compareTo(left));
    final selected = _normalizedTerm(_selectedExamTerm);
    if (selected != null && !terms.contains(selected)) terms.insert(0, selected);
    return <String>['all', ...terms];
  }

  List<int> _weeksForSelectedTerm() {
    final term = _selectedTerm;
    if (term == null) return const <int>[];
    final calendarWeek = term == widget.calendarContext?.term
        ? widget.calendarContext?.teachingWeek
        : null;
    final inputs = (term, widget.snapshot.currentWeek, calendarWeek);
    if (_weekInputs == inputs) return _availableWeeks;
    final current = widget.snapshot.currentWeek;
    final upper = math.max(24, current != null && current <= 40 ? current : 24);
    final weeks = <int>{
      for (var week = 1; week <= upper; week++) week,
      if (current != null) current,
      if (calendarWeek != null) calendarWeek,
      for (final record in widget.snapshot.schedules)
        if (record.term == term) ...record.weeks,
    };
    _weekInputs = inputs;
    return _availableWeeks = weeks.toList()..sort();
  }

  void _normalizeSelection() {
    final contextTerm = widget.currentWeek != null
        ? (widget.currentTerm ?? '').trim()
        : widget.calendarContext?.term.trim() ?? '';
    if (!_manualTermSelection && contextTerm.isNotEmpty) {
      _selectedTerm = contextTerm;
    } else {
      _selectedTerm ??= _normalizedTerm(widget.currentTerm) ??
          _normalizedTerm(widget.snapshot.currentTerm) ??
          (_scheduleTerms ??= widget.snapshot.scheduleTerms).firstOrNull;
    }
    if (_selectedWeek != null &&
        !_weeksForSelectedTerm().contains(_selectedWeek)) {
      _selectedWeek = null;
    }
    if (_section == ArrangementSection.exams &&
        widget.examSynced &&
        !widget.arrangementLoading &&
        _selectedExamTerm != 'all' &&
        _examFeed?.terms.contains(_selectedExamTerm) == false) {
      _examSelections.remove(_examSelectionKey);
    }
  }

  void _onTermChanged(String value) {
    if (_section == ArrangementSection.experiments) {
      setState(() => _experimentTerm = value);
      return;
    }
    setState(() {
      if (_section == ArrangementSection.courses) {
        _manualTermSelection = true;
        _selectedTerm = value;
        _manualWeekSelection = true;
        _selectedWeek = null;
      } else {
        _examSelections[_examSelectionKey] = value;
      }
    });
    if (_section == ArrangementSection.courses) {
      widget.onSelectedScheduleTermChanged?.call(value);
    }
  }

  Future<void> _loadExperiments({bool force = false}) async {
    final loader = widget.onRequestExperiments;
    if (loader == null || _experimentLoading || widget.experimentSyncing || !mounted) return;
    if (!force && _experimentCatalog != null) return;
    final request = Object();
    setState(() {
      _experimentRequest = request;
      _experimentError = null;
    });
    try {
      final catalog = await loader();
      if (!mounted || _experimentRequest != request) return;
      setState(() {
        _experimentCatalog = catalog;
        _experimentRequest = null;
      });
    } catch (error) {
      if (!mounted || _experimentRequest != request) return;
      setState(() {
        _experimentRequest = null;
        _experimentError = error.toString();
      });
    }
  }

  void _onWeekChanged(int? value) {
    setState(() {
      _manualWeekSelection = true;
      _selectedWeek = value;
    });
  }

  void _changeShowHours(bool value) {
    setState(() => _showHours = value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onShowHoursChanged?.call(value);
    });
  }

  void _changeShowCredit(bool value) {
    setState(() => _showCredit = value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onShowCreditChanged?.call(value);
    });
  }

  void _changeShowSmallClass(bool value) {
    setState(() => _showSmallClass = value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onShowSmallClassChanged?.call(value);
    });
  }

  bool _calendarContextChanged(ArrangementPage oldWidget) {
    return oldWidget.currentWeek != widget.currentWeek ||
        oldWidget.currentTerm != widget.currentTerm ||
        oldWidget.calendarDate != widget.calendarDate ||
        oldWidget.calendarContext?.term != widget.calendarContext?.term ||
        oldWidget.calendarContext?.teachingWeek !=
            widget.calendarContext?.teachingWeek;
  }

  void _applyCalendarContext() {
    final context = widget.calendarContext;
    if (context == null) return;
    final currentTerm = widget.currentWeek != null ? widget.currentTerm : null;
    if (!_manualTermSelection &&
        (currentTerm?.isNotEmpty == true || context.term.isNotEmpty)) {
      _selectedTerm = currentTerm?.isNotEmpty == true
          ? currentTerm
          : context.term;
    }
    if (!_manualWeekSelection) {
      _selectedWeek = _previewingOtherTerm ? null : widget.currentWeek ?? context.teachingWeek;
    }
    final date = widget.currentWeek != null
        ? DateTime.now()
        : widget.calendarDate;
    if (date != null && !_manualTermSelection) {
      _selectedDay = date.weekday - 1;
    }
  }

  String? _normalizedTerm(String? value) {
    final target = value?.trim() ?? '';
    return RegExp(r'^20\d{2}\.[12]$').hasMatch(target) ? target : null;
  }
}

class _ArrangementHeader extends StatelessWidget {
  final String backLabel;
  const _ArrangementHeader({required this.backLabel,
    required this.title,
    required this.filters,
    required this.showFilters,
    this.onBack,
  });

  final String title;

  final Widget filters;
  final bool showFilters;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: EcjtuMetrics.pageHeaderHeightFor(context),
            child: EcjtuSectionTitle(
              title,
              lineHeight: 1.15,
              action: onBack == null
                  ? null
                  : EcjtuBackAction(label: backLabel, onPressed: onBack),
            ),
          ),
          if (showFilters) ...[
            SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
            filters,
          ],
        ],
      );
    }
    return SizedBox(
      height: EcjtuMetrics.pageHeaderHeightFor(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SizedBox(
              height: EcjtuMetrics.pageHeaderHeightFor(context),
              child: EcjtuSectionTitle(
                title,
                lineHeight: 1.15,
                action: onBack == null
                    ? null
                    : EcjtuBackAction(label: backLabel, onPressed: onBack),
              ),
            ),
          ),
          if (showFilters) ...[const SizedBox(width: 16), filters],
        ],
      ),
    );
  }
}
