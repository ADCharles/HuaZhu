import '../../app/business_access.dart';
import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import '../../theme/source_han_fonts.dart';
import '../../widgets/mobile_glass_search.dart';
import '../../widgets/ecjtu_search_reveal.dart';
import '../../widgets/ecjtu_mobile_shell.dart';
import '../../widgets/ecjtu_ios_search_navigation.dart';
import '../../platform/ios_platform.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:math' as math;

import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show
        PipelineOwner,
        RenderAbstractViewport,
        RenderObjectVisitor,
        RenderProxyBox,
        RenderProxySliver,
        SliverGeometry;
import 'package:flutter/foundation.dart' show listEquals, mapEquals;

import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_control_palette.dart';
import '../../theme/ecjtu_glass.dart';
import '../../widgets/ecjtu_widgets.dart';
import 'arrangement_models.dart';
import 'jwxt_evaluation_client.dart';
import 'jwxt_evaluation_page.dart';
import 'score_details_page.dart';
import 'score_models.dart';
import 'score_planner_storage.dart';
import '../workbench/smart_work_widgets.dart';

const _scoreFontFamily = sourceHanFamily;

class ScoresPage extends StatefulWidget {
  const ScoresPage({
    super.key,
    required this.snapshot,
    this.showPageTitle = true,
    this.ownsScroll = false,
    this.loading = false,
    this.planningLoading,
    this.synced = true,
    this.error,
    this.planningError,
    this.evaluationRequired = false,
    this.evaluationAvailable,
    this.onOpenEvaluation,
    this.onRequestSync,
    this.onRequestDetails,
    this.active = true,
    this.registrations = const <RegistrationRecord>[],
    this.studentId = '',
    this.selectedTerm = 'all',
    this.onSelectedTermChanged,
    this.onBack,this.backLabel='返回教务',
  });

  final ScoreSnapshot snapshot;
  final bool active;
  final bool showPageTitle;
  final bool ownsScroll;
  final bool loading;
  final bool? planningLoading;
  final bool synced;
  final String? error;
  final String? planningError;
  final bool evaluationRequired;
  final JwxtEvaluationAvailability? evaluationAvailable;
  final VoidCallback? onOpenEvaluation;
  final VoidCallback? onRequestSync;
  final Future<void>? Function()? onRequestDetails;
  final List<RegistrationRecord> registrations;
  final String studentId;
  final String selectedTerm;
  final ValueChanged<String>? onSelectedTermChanged;
  final VoidCallback? onBack;
  final String backLabel;

  @override
  State<ScoresPage> createState() => _ScoresPageState();
}

class _ScoresPageState extends State<ScoresPage> {
  final _courseSectionKey = GlobalKey();
  final _scoreScroll = ScrollController();
  final _courseAnchor = ValueNotifier<double?>(null);
  final _courseSearchFieldKey = GlobalKey();
  final _courseSearchFocus = FocusNode();
  final _courseDisclosureFocus = FocusNode();
  final _targetGpaController = TextEditingController(text: '4.00');
  final _plannedScoreControllers = <String, TextEditingController>{};
  final _includeOverrides = <String, bool>{};
  final _plannedCourses = <String, PlannedCourse>{};
  late List<String> _recordTerms;
  late List<String> _courseFilters;
  String _selectedTerm = 'all';
  String _selectedPlannerTerm = '';
  String _visiblePlannerTerm = '';
  double _targetGpa = 4;
  bool _courseDetailsOpen = true;
  bool _courseSearchClosing = false;
  final _courseSearchVisibility = ValueNotifier<bool>(false);
  bool get _courseSearchOpen => _courseSearchVisibility.value;
  final _searchNames = Expando<String>();
  final _courseQueryValue = ValueNotifier<String>('');
  String get _courseQuery => _courseQueryValue.value;
  set _courseQuery(String value) => _courseQueryValue.value = value;
  bool _showScoreDetails = false;
  Widget? _scoreDirectory;
  ScoreDetailsPage? _scoreDetails;
  final _plannerStorage = ScorePlannerStorage();
  String _plannerStudentId = '';
  bool _plannerLoaded = false;
  int _plannerLoadGeneration = 0;
  List<ScoreRecord>? _recordsSource;
  List<ScoreRecord>? _recordsCache;
  Map<String, bool> _recordOverridesCache = {};
  final _summariesCache = <String, ScoreSummary>{};
  List<ScoreSummary>? _gridSummaries;
  Map<String, List<ScoreRecord>>? _completedByTerm;
  ({String term, List<ScoreRecord> records})? _filteredCache;
  ({List<ScoreRecord> records, Widget child})? _compactCourses;
  final _courseSections =
      <String, ({List<ScoreRecord> records, Widget child})>{};

  ScoreSummary _summaryFor(List<ScoreRecord> records, [String term = 'all']) =>
      _summariesCache.putIfAbsent(
        term,
        () => ScoreCalculations.summary(records, term),
      );

  @override
  void initState() {
    super.initState();
    _selectedTerm = widget.selectedTerm;
    _updateCourseFilters();
    _loadPlanner(widget.studentId);
  }

  void _updateCourseFilters() {
    _recordTerms = widget.snapshot.recordTerms;
    _courseFilters = ['all', ..._yearFilterValues(_recordTerms), ..._recordTerms];
    if (!_courseFilters.contains(_selectedTerm)) _selectedTerm = 'all';
  }

  @override
  void didUpdateWidget(covariant ScoresPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Merging detail results creates a new list even when every course
    // record is unchanged. Keep the directory mounted under the transition.
    final accountChanged =
        oldWidget.studentId != widget.studentId ||
        oldWidget.snapshot.studentId != widget.snapshot.studentId;
    if (accountChanged ||
        !listEquals(oldWidget.snapshot.records, widget.snapshot.records)) {
      _scoreDirectory = null;
      _courseSections.clear();
      _compactCourses = null;
      _completedByTerm = null;
      _recordsSource = null;
      if (accountChanged ||
          (!oldWidget.synced && oldWidget.snapshot.records.isEmpty)) {
        _selectedTerm = widget.selectedTerm;
      }
      _updateCourseFilters();
    } else if (_showScoreDetails &&
        (!listEquals(oldWidget.registrations, widget.registrations) ||
            oldWidget.selectedTerm != widget.selectedTerm)) {
      _scoreDirectory = null;
    }
    if (oldWidget.studentId != widget.studentId) {
      _loadPlanner(widget.studentId);
    }
    if (oldWidget.selectedTerm != widget.selectedTerm) {
      _selectedTerm = _courseFilters.contains(widget.selectedTerm)
          ? widget.selectedTerm
          : 'all';
    }
  }

  @override
  void dispose() {
    _scoreScroll.dispose();
    _courseAnchor.dispose();
    _courseSearchVisibility.dispose();
    _courseSearchFocus.dispose();
    _courseQueryValue.dispose();
    _courseDisclosureFocus.dispose();
    _targetGpaController.dispose();
    for (final controller in _plannedScoreControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPlanner(String studentId) async {
    final target = studentId.trim();
    _plannerStudentId = target;
    _plannerLoaded = false;
    _selectedPlannerTerm = '';
    _visiblePlannerTerm = '';
    final generation = ++_plannerLoadGeneration;
    final loaded = _plannerStorage.readLoaded(target);
    final saved = loaded ?? await _plannerStorage.read(target);
    if (!mounted || generation != _plannerLoadGeneration) return;
    _targetGpaController.text = saved.targetGpa.toStringAsFixed(2);
    _targetGpa = saved.targetGpa;
    _selectedPlannerTerm = saved.term;
    for (final controller in _plannedScoreControllers.values) {
      controller.dispose();
    }
    _plannedScoreControllers.clear();
    _plannedCourses
      ..clear()
      ..addAll(saved.courses);
    _plannerLoaded = true;
    setState(() {});
  }

  void _persistPlanner() {
    if (!_plannerLoaded || _plannerStudentId.isEmpty) return;
    final snapshot = ScorePlannerSnapshot(
      targetGpa: _targetGpa,
      term: _selectedPlannerTerm,
      courses: Map<String, PlannedCourse>.from(_plannedCourses),
    );
    _plannerStorage.write(_plannerStudentId, snapshot);
  }

  void _anchorCourses(bool active, {bool viewportOnly = false}) {
    if (widget.ownsScroll) {
      _courseAnchor.value = active && _scoreScroll.hasClients
          ? _courseAnchor.value ?? _scoreScroll.offset
          : null;
      return;
    }
    EcjtuPageScrollAnchor(
      active,
      contentEndKey: active && !viewportOnly ? _courseSectionKey : null,
      preserveViewportOnly: viewportOnly,
    ).dispatch(_courseSectionKey.currentContext ?? context);
  }

  void _setSelectedTerm(String value) {
    final searching = _courseSearchOpen || _courseQuery.trim().isNotEmpty;
    _anchorCourses(searching);
    setState(() {
      _selectedTerm = value;
      _courseDetailsOpen = true;
    });
    widget.onSelectedTermChanged?.call(value);
    if (searching) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final courseContext = _courseSectionKey.currentContext;
      if (courseContext == null) return;
      Scrollable.ensureVisible(
        courseContext,
        alignment: 0.04,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _updateCourseQuery(String value) {
    if (value == _courseQuery) return;
    if (!_courseSearchOpen && value.trim().isEmpty != _courseQuery.trim().isEmpty) {
      _anchorCourses(value.trim().isNotEmpty);
    }
    _courseQuery = value;
  }

  void _closeScoreDetails() {
    FocusManager.instance.primaryFocus?.unfocus(
      disposition: UnfocusDisposition.scope,
    );
    if (!widget.ownsScroll) {
      const EcjtuPageScrollScope(false).dispatch(context);
    }
    setState(() {
      _showScoreDetails = false;
      _scoreDetails = null;
    });
  }

  void _openScoreDetails() {
    const EcjtuPageScrollAnchor(false).dispatch(context);
    if (!widget.ownsScroll) {
      const EcjtuPageScrollScope(true).dispatch(context);
    }
    FocusManager.instance.primaryFocus?.unfocus(
      disposition: UnfocusDisposition.scope,
    );
    setState(() => _showScoreDetails = true);
  }

  Widget _details() {
    final details = _scoreDetails;
    if (details != null &&
        identical(details.snapshot, widget.snapshot) &&
        details.active == widget.active &&
        details.onRequestDetails == widget.onRequestDetails) {
      return details;
    }
    return _scoreDetails = ScoreDetailsPage(
      snapshot: widget.snapshot,
      onRequestDetails: widget.onRequestDetails,
      active: widget.active,
      onBack: _closeScoreDetails,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.ownsScroll) {
      if (!_showScoreDetails || _scoreDirectory == null) {
        _scoreDirectory = _buildScores(context);
      }
      return EcjtuMobileDirectoryDetail(
        directory: _scoreDirectory!,
        business: _showScoreDetails ? _details() : const SizedBox.shrink(),
        retainBusiness: false,
        showBusiness: _showScoreDetails,
        onBusinessBack: _closeScoreDetails,
      );
    }
    return Stack(
      fit: StackFit.loose,
      children: [
        Offstage(
          offstage: _showScoreDetails,
          child: ExcludeFocus(
            excluding: _showScoreDetails,
            child: TickerMode(
              enabled: !_showScoreDetails,
              child: _buildScores(context),
            ),
          ),
        ),
        if (_showScoreDetails) _details(),
      ],
    );
  }

  Widget _buildScores(BuildContext context) {
    final readingPage = widget.loading || (!_plannerLoaded && widget.snapshot.records.isEmpty);
    if (readingPage ||
        (widget.snapshot.records.isEmpty &&
            widget.registrations.isEmpty &&
            (widget.evaluationRequired || !widget.synced || widget.error != null))) {
      final status = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showPageTitle)
            SizedBox(
              height: EcjtuMetrics.pageHeaderHeightFor(context),
              child: EcjtuSectionTitle(
                '成绩',
                lineHeight: 1.15,
                action: widget.onBack == null
                    ? null
                    : EcjtuBackAction(label: widget.backLabel, onPressed: widget.onBack!),
              ),
            ),
          if (widget.showPageTitle)
            SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
          const FeatureAdvisory(RemoteFeature.scores,
            related: [RemoteFeature.scoreExport, RemoteFeature.scorePlanning]),
          if (readingPage)
            const SmartWorkLoading(message: '正在读取成绩')
          else if (widget.evaluationRequired)
            _evaluationNotice(withDetails: true)
          else if (!widget.synced && widget.error == null)
            const SmartWorkLoading(message: '正在读取成绩')
          else if (widget.error != null) ...[
            SmartWorkInlineMessage(message: widget.error!, error: true),
            if (widget.onRequestSync != null)
              EcjtuDialogAction(label: '重新读取', onPressed: widget.onRequestSync),
          ],
        ],
      );
      return _scoreFrame(status);
    }
    final records = _effectiveRecords;
    final filtered = _filterRecords(records);
    final history = _summaryFor(records);
    final pending = _plannedEntries(widget.registrations);
    final plannerTerms = _plannerTerms(pending).toList();
    final registeredTerms = widget.registrations
        .map((course) => course.term)
        .where(_isTerm)
        .toSet();
    final plannerTerm = _isTerm(_selectedPlannerTerm)
        ? _selectedPlannerTerm
        : _isTerm(_visiblePlannerTerm)
        ? _visiblePlannerTerm
        : plannerTerms.firstOrNull ??
              registeredTerms.fold<String>(
                '',
                (latest, term) => term.compareTo(latest) > 0 ? term : latest,
              );
    if (_isTerm(plannerTerm)) {
      _visiblePlannerTerm = plannerTerm;
      if (!plannerTerms.contains(plannerTerm)) {
        plannerTerms.insert(0, plannerTerm);
      }
    }
    final planned = pending
        .where((course) => course.term == plannerTerm)
        .toList();
    final goal = ScoreCalculations.calculateGoalPlan(
      history: history,
      plannedCourses: pending,
      targetGpa: _targetGpa,
    );

    final termSuggestions = goal.suggestions
        .where((item) => item.course.term == plannerTerm)
        .toList();
    final publishedTerm = _summaryFor(records, plannerTerm);
    final termCredits = termSuggestions.fold<double>(
      publishedTerm.credits,
      (sum, item) => sum + item.course.credit,
    );
    final termPoints = termSuggestions.fold<double>(
      publishedTerm.points,
      (sum, item) => sum + item.course.credit * item.targetGp,
    );
    final displayedGoal = GoalPlanResult(
      status: goal.status,
      targetGpa: goal.targetGpa,
      futureCredits: goal.futureCredits,
      requiredTermGpa: goal.requiredTermGpa,
      predictedGpa: goal.predictedGpa,
      maxCumulativeGpa: goal.maxCumulativeGpa,
      termGpa: termCredits == 0 ? 0 : termPoints / termCredits,
      gapGpa: goal.gapGpa,
      suggestions: termSuggestions,
    );
    final overview = <Widget>[
      if (widget.showPageTitle)
        SizedBox(
          height: EcjtuMetrics.pageHeaderHeightFor(context),
          child: EcjtuSectionTitle(
            '成绩',
            lineHeight: 1.15,
            action: widget.onBack == null
                ? null
                : EcjtuBackAction(
                    label: widget.backLabel,
                    onPressed: widget.onBack!,
                  ),
          ),
        ),
      if (widget.showPageTitle)
        SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
      const FeatureAdvisory(RemoteFeature.scores,
            related: [RemoteFeature.scoreExport, RemoteFeature.scorePlanning]),
      if (widget.evaluationRequired) ...[
        _evaluationNotice(),
        const SizedBox(height: 12),
      ] else if (records.isEmpty && widget.error != null) ...[
        SmartWorkInlineMessage(message: widget.error!, error: true),
        const SizedBox(height: 12),
      ],
      _buildSummaryGrid(context, records),
      _buildAcademicWarning(context, history: history, pending: pending),
      const SizedBox(height: 16),
    ];
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (EcjtuMetrics.phoneLayout(context))
          _ScorePaintSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: overview,
            ),
          )
        else
          ...overview,
        if (!BusinessAccess.allows(RemoteFeature.scorePlanning))
          const FeatureUnavailable(RemoteFeature.scorePlanning, inline: true)
        else _buildPlanner(
          context,
          pending,
          planned,
          plannerTerms,
          displayedGoal,
          currentGpa: history.credits > 0 ? history.gpa : null,
          term: plannerTerm,
          hasRegistrations: registeredTerms.contains(plannerTerm),
        ),
      ],
    );
    return _scoreFrame(
      summary,
      courses: KeyedSubtree(
        key: _courseSectionKey,
        child: ValueListenableBuilder<String>(
          valueListenable: _courseQueryValue,
          builder: (context, _, _) =>
              _buildCourseSection(context, _courseFilters, filtered),
        ),
      ),
    );
  }

  Widget _scoreFrame(Column summary, {Widget? courses}) {
    if (widget.ownsScroll) {
      return EcjtuPageSlivers(
        controller: _scoreScroll,
        contentFrameMaxWidth: 1580,
        slivers: [
          SliverToBoxAdapter(child: RepaintBoundary(child: summary)),
          if (courses != null) courses,
          if (courses != null)
            ValueListenableBuilder<double?>(
              valueListenable: _courseAnchor,
              builder: (context, anchor, _) {
                if (anchor == null || anchor <= 0) {
                  return const SliverToBoxAdapter();
                }
                final metrics = EcjtuMetrics.columnForContext(
                  context,
                  MediaQuery.sizeOf(context),
                );
                final bottom = metrics.bottomPadding +
                    EcjtuMobileInsets.bottomOf(context);
                return SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final gap = anchor + constraints.viewportMainAxisExtent -
                        constraints.precedingScrollExtent - bottom;
                    return SliverToBoxAdapter(
                      child: SizedBox(height: math.max(0.0, gap)),
                    );
                  },
                );
              },
            ),
        ],
      );
    }
    if (courses == null) return summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [...summary.children, courses],
    );
  }

  Widget _evaluationNotice({bool withDetails = false}) => ScoreEvaluationNotice(
    message: switch (widget.evaluationAvailable) {
      JwxtEvaluationAvailability.pending || null => '你好像有课程需要评教哦！',
      JwxtEvaluationAvailability.completed => '本轮评教已完成。',
      JwxtEvaluationAvailability.closed => '当前没有可评教的课程。',
    },
    availability: widget.evaluationAvailable,
    readingScores: widget.loading,
    onEvaluate: widget.onOpenEvaluation,
    onDetails: withDetails ? _openScoreDetails : null,
  );

  // Below the tablet breakpoint the text metrics depend only on width.
  // Subscribing to pane height here would recalculate the plan on each IME tick.
  Size _scoreTextSize(BuildContext context) {
    final width = MediaQuery.widthOf(context);
    return width < 600 ? Size.fromWidth(width) : MediaQuery.sizeOf(context);
  }

  Widget _buildAcademicWarning(
    BuildContext context, {
    required ScoreSummary history,
    required List<PlannedCourse> pending,
  }) {
    if (history.credits <= 0 || history.gpa >= 2.5) {
      return const SizedBox.shrink();
    }
    final plannedTerms = _plannerTerms(pending).length;
    final plannedCredits = pending.fold<double>(
      0,
      (sum, course) => sum + course.credit,
    );
    final recovery = ScoreCalculations.calculateRecoveryPace(
      history: history,
      futureCredits: plannedCredits,
      remainingSemesters: plannedTerms,
      targetGpa: 2.5,
    );
    final size = _scoreTextSize(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final critical = history.gpa < 2.2;
    final border = dark
        ? (critical ? const Color(0xFF70403D) : const Color(0xFF665629))
        : (critical ? const Color(0xFFFECDCA) : const Color(0xFFFEDF89));
    final surface = dark
        ? (critical ? const Color(0xFF251718) : const Color(0xFF211D13))
        : (critical ? const Color(0xFFFEF3F2) : const Color(0xFFFFFAEB));
    final accent = dark
        ? (critical ? const Color(0xFFFF9B91) : const Color(0xFFFFBD70))
        : (critical ? const Color(0xFFB42318) : const Color(0xFFB54708));
    final muted = EcjtuColors.mutedFrom(
      context,
      dark ? const Color(0xFF9EACC3) : const Color(0xFF667085),
    );
    final label = recovery.status == RecoveryPaceStatus.impossible
        ? '总绩点上限'
        : '待估课程所需绩点';
    final pace = recovery.status == RecoveryPaceStatus.impossible
        ? '所需绩点超出满绩'
        : '数字课约 ${_scoreForAverageGpa(recovery.recommendedGpa)} 分';
    Widget metric(String title, String value) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              softWrap: true,
              style: TextStyle(
                color: muted,
                fontSize: EcjtuMetrics.fontMicroFor(size),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              value,
              style: TextStyle(
                color: accent,
                fontSize: EcjtuMetrics.isCompact(size) ? 20 : 22,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: surface,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '个人学业预警',
                style: TextStyle(
                  color: dark
                      ? const Color(0xFFE9D7A7)
                      : const Color(0xFF344054),
                  fontSize: EcjtuMetrics.fontBodyFor(size),
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                critical ? '重点关注' : '提前提醒',
                style: TextStyle(
                  color: accent,
                  fontSize: EcjtuMetrics.fontCaptionFor(size),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              metric('当前总绩点', history.gpa.toStringAsFixed(2)),
              if (plannedTerms > 0) ...[
                const SizedBox(width: 8),
                metric('待出分课程', '$plannedTerms 学期'),
                const SizedBox(width: 8),
                metric(
                  label,
                  (recovery.status == RecoveryPaceStatus.impossible
                          ? recovery.maxFinalGpa
                          : recovery.recommendedGpa)
                      .toStringAsFixed(2),
                ),
              ],
            ],
          ),
          if (plannedTerms > 0) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.only(top: 11),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: dark
                        ? const Color(0xFF5D4F2D)
                        : const Color(0x29B54708),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '目标 2.50 · 实际选课 ${plannedCredits.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')} 学分',
                      softWrap: true,
                      style: TextStyle(
                        color: muted,
                        fontSize: EcjtuMetrics.fontMicroFor(size),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    pace,
                    style: TextStyle(
                      color: accent,
                      fontSize: EcjtuMetrics.fontCaptionFor(size),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<String> _plannerTerms(List<PlannedCourse> entries) {
    final terms = entries
        .map((course) => course.term)
        .where(_isTerm)
        .toSet()
        .toList();
    terms.sort((left, right) => right.compareTo(left));
    return terms;
  }

  List<ScoreRecord> _completedFor(String term) {
    if (_completedByTerm == null) {
      final completed = <String, List<ScoreRecord>>{};
      for (final record in widget.snapshot.records) {
        if (record.hasFinalScore) (completed[record.term] ??= []).add(record);
      }
      _completedByTerm = completed;
    }
    return _completedByTerm![term] ?? const <ScoreRecord>[];
  }

  String _plannerTermLabel(String term, List<PlannedCourse> entries) {
    final completed = _completedFor(term).length;
    final pendingCount = entries.where((course) => course.term == term).length;
    return '$term · $completed/${completed + pendingCount}';
  }

  int _scoreForAverageGpa(double gpa) {
    if (gpa <= 0) return 60;
    return math.max(
      60,
      math.min(100, (60 + (math.max(1, gpa) - 1) * 10 - 1e-9).ceil()),
    );
  }

  List<ScoreRecord> get _effectiveRecords {
    if (listEquals(_recordsSource, widget.snapshot.records) &&
        mapEquals(_recordOverridesCache, _includeOverrides))
      return _recordsCache!;
    _recordsSource = widget.snapshot.records;
    _recordOverridesCache = Map.of(_includeOverrides);
    _summariesCache.clear();
    _gridSummaries = null;
    _filteredCache = null;
    if (_includeOverrides.isEmpty) {
      return _recordsCache = widget.snapshot.records;
    }
    return _recordsCache = widget.snapshot.records.map((record) {
      final key = _courseKey(record);
      final override = _includeOverrides[key];
      return override == null
          ? record
          : record.copyWith(includeOverride: override);
    }).toList();
  }

  Widget _buildSummaryGrid(BuildContext context, List<ScoreRecord> records) {
    final values = _gridSummaries ??= <ScoreSummary>[
      _summaryFor(records),
      ..._termSummaries(records),
      ..._yearSummaries(records),
    ];
    return LayoutBuilder(
      builder: (context, bounds) {
        final mobile = EcjtuMetrics.phoneLayout(context);
        final minimumWidth =
            172.0 *
            math.max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
        // Narrow phone panes keep two cards. Wider panes reveal more cards
        // at the same readable size instead of stretching two across an iPad.
        final columns =
            (Theme.of(context).platform == TargetPlatform.iOS ||
                Theme.of(context).platform == TargetPlatform.android)
            ? math.max(
                2,
                ((bounds.maxWidth + 10) / (minimumWidth + 10)).floor(),
              )
            : 2;
        final cardWidth = mobile
            ? (bounds.maxWidth - (columns - 1) * 10) / columns
            : 172.0;
        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: const {
              PointerDeviceKind.mouse,
              PointerDeviceKind.touch,
              PointerDeviceKind.stylus,
              PointerDeviceKind.trackpad,
            },
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var index = 0; index < values.length; index++)
                  Padding(
                    padding: EdgeInsets.only(
                      right: index == values.length - 1 ? 0 : 10,
                    ),
                    child: SizedBox(
                      width: cardWidth,
                      child: _SummaryCard(
                        summary: values[index],
                        selected: _selectedTerm == values[index].term,
                        onPressed: () => _setSelectedTerm(values[index].term),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<ScoreSummary> _termSummaries(List<ScoreRecord> records) {
    return _recordTerms.map((term) {
      final summary = _summaryFor(records, term);
      return ScoreSummary(
        term: term,
        label: term,
        gpa: summary.gpa,
        credits: summary.credits,
        points: summary.points,
        count: summary.count,
      );
    }).toList();
  }

  List<ScoreSummary> _yearSummaries(List<ScoreRecord> records) {
    final byYear = <String, List<ScoreRecord>>{};
    for (final record in records) {
      final year = _yearOf(record.term);
      if (year.isNotEmpty) (byYear[year] ??= []).add(record);
    }
    final years = byYear.keys.toList()
      ..sort((left, right) => right.compareTo(left));
    return [for (final year in years) _summaryForYear(byYear[year]!, year)];
  }

  ScoreSummary _summaryForYear(List<ScoreRecord> records, String year) {
    final summary = ScoreCalculations.summary(records);
    return ScoreSummary(
      term: 'year:$year',
      label: '$year 学年',
      gpa: summary.gpa,
      credits: summary.credits,
      points: summary.points,
      count: summary.count,
    );
  }

  Widget _buildPlanner(
    BuildContext context,
    List<PlannedCourse> allEntries,
    List<PlannedCourse> entries,
    List<String> terms,
    GoalPlanResult result, {
    required double? currentGpa,
    required String term,
    required bool hasRegistrations,
  }) {
    final size = _scoreTextSize(context);
    final compact = EcjtuMetrics.isCompact(size);
    final plannerTitleSize = EcjtuMetrics.fontLabelFor(size);
    final plannerCaptionSize = EcjtuMetrics.fontCaptionFor(size);
    final plannerMicroSize = EcjtuMetrics.fontMicroFor(size);
    final plannerSmallSize = EcjtuMetrics.fontSmallFor(size);
    final targetFieldWidth = MediaQuery.textScalerOf(context).scale(plannerMicroSize) * 5 + 84;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final termStyle = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(fontSize: plannerCaptionSize);
    final showTermControl = terms.isNotEmpty || _isTerm(_selectedPlannerTerm);
    var termWidth = 0.0;
    for (final option in {...terms, if (showTermControl) term}) {
      final painter = TextPainter(
        text: TextSpan(
          text: _plannerTermLabel(option, allEntries),
          style: termStyle,
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      termWidth = math.max(termWidth, painter.width);
      painter.dispose();
    }
    termWidth += 52;
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: SizedBox(
            width: termWidth,
            child: EcjtuSelectBox<String>(
              compactMenu: true,
              value: term,
              items: terms,
              labelBuilder: (term) => _plannerTermLabel(term, allEntries),
              fontSize: plannerCaptionSize,
              enabled: _plannerLoaded && terms.isNotEmpty,
              onChanged: (value) => setState(() {
                _selectedPlannerTerm = value;
                _persistPlanner();
              }),
            ),
          ),
        ),
        if (entries.isNotEmpty) ...[
          SizedBox(width: compact ? 7 : 6),
          _targetGpaField(
            context,
            width: targetFieldWidth,
            labelSize: plannerMicroSize,
            inputSize: plannerSmallSize,
          ),
        ],
      ],
    );
    final mobile = EcjtuMetrics.phoneLayout(context);
    final panel = Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.only(top: 18),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF293851) : const Color(0xFFE4E7EC),
            ),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (compact || !showTermControl) ...[
            Text(
              '绩点规划',
              style: TextStyle(
                color: EcjtuColors.textFrom(
                  context,
                  dark ? const Color(0xFFF4F7FF) : const Color(0xFF1F2937),
                ),
                fontSize: plannerTitleSize,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (showTermControl) ...[const SizedBox(height: 9), controls],
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    '绩点规划',
                    style: TextStyle(
                      color: dark
                          ? const Color(0xFFF4F7FF)
                          : const Color(0xFF1F2937),
                      fontSize: plannerTitleSize,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: termWidth + (entries.isEmpty ? 0 : 6 + targetFieldWidth),
                  child: controls,
                ),
              ],
            ),
          const SizedBox(height: 12),
          if (entries.isEmpty) ...[
            if (widget.planningLoading ?? widget.loading)
              const SmartWorkLoading(message: '正在读取选课')
            else if (widget.planningError == null)
              SmartWorkPersonalNote(message: hasRegistrations
                  ? '该学期已选课程的成绩均已公布'
                  : '未读取到选课记录'),
            if (!(widget.planningLoading ?? widget.loading) &&
                widget.onRequestSync != null)
              SmartWorkHeaderAction(label: '重新读取选课和成绩', onPressed: widget.onRequestSync),
          ] else ...[
            _PlannerResult(result: result, currentGpa: currentGpa),
            const SizedBox(height: 10),
            Text(
              '${_completedFor(term).length} 门已出 · ${entries.length} 门待估 · ${_plannerStatusLabel(result.status)}',
              style: TextStyle(
                color: EcjtuColors.mutedFrom(
                  context,
                  dark ? const Color(0xFF9EACC3) : const Color(0xFF667085),
                ),
                fontSize: plannerCaptionSize,
              ),
            ),
            const SizedBox(height: 3),
            if (!mobile)
              for (final suggestion in result.suggestions)
                _buildPlanRow(context, suggestion),
          ],
          if (!mobile && widget.planningError != null)
            SmartWorkInlineMessage(message: widget.planningError!, error: true),
        ],
      ),
    );
    if (!mobile) return panel;
    // Four editable rows occupy roughly one viewport cache extent.
    const groupSize = 4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ScorePaintSection(child: panel),
        if (entries.isNotEmpty)
          for (
            var start = 0;
            start < result.suggestions.length;
            start += groupSize
          )
            _ScorePaintSection(
              cacheExtent: EcjtuMetrics.pickerHeight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final suggestion
                      in result.suggestions.skip(start).take(groupSize))
                    _buildPlanRow(context, suggestion),
                ],
              ),
            ),
        if (widget.planningError != null)
          SmartWorkInlineMessage(message: widget.planningError!, error: true),
      ],
    );
  }

  String _plannerStatusLabel(GoalPlanStatus status) => switch (status) {
    GoalPlanStatus.met => '已达目标',
    GoalPlanStatus.possible => '可达目标',
    GoalPlanStatus.impossible => '暂不可达',
    GoalPlanStatus.missing => '等待成绩',
  };

  Widget _targetGpaField(
    BuildContext context, {
    required double width,
    required double labelSize,
    required double inputSize,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: width,
      height: 30,
      child: Container(
        padding: const EdgeInsets.only(left: 8),
        decoration: BoxDecoration(
          color: EcjtuColors.surfaceFrom(
            context,
            dark ? const Color(0xFF131E32) : Colors.white,
          ),
          border: Border.all(
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF34445F) : const Color(0xFFD0D5DD),
            ),
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Text(
              '目标总绩点',
              style: TextStyle(
                color: EcjtuColors.mutedFrom(
                  context,
                  dark ? const Color(0xFF9EACC3) : const Color(0xFF667085),
                ),
                fontSize: labelSize,
              ),
            ),
            Expanded(
              child: EcjtuTextField(
                controller: _targetGpaController,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: _onTargetGpaChanged,
                style: TextStyle(
                  color: EcjtuColors.textFrom(
                    context,
                    dark ? const Color(0xFFEAF1FF) : const Color(0xFF1D2939),
                  ),
                  fontSize: inputSize,
                  fontWeight: FontWeight.w700,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 2),
                ),

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlanRow(BuildContext context, GoalSuggestion suggestion) {
    final course = suggestion.course;
    final size = _scoreTextSize(context);
    final suggestionTitleSize = EcjtuMetrics.fontSmallFor(size);
    final suggestionCaptionSize = EcjtuMetrics.fontMicroFor(size);
    final suggestionControlSize = EcjtuMetrics.fontSmallFor(size);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final controlBorder = EcjtuColors.borderFrom(
      context,
      dark ? const Color(0xFF34445F) : const Color(0xFFD0D5DD),
    );
    final controlSurface = EcjtuColors.surfaceFrom(
      context,
      dark ? const Color(0xFF131E32) : Colors.white,
    );
    final controlFocus = Theme.of(context).colorScheme.primary;
    final scoreEnabled = course.credit > 0;
    final controller = course.gradeMode == PlannedGradeMode.numeric
        ? _plannedScoreControllerFor(suggestion)
        : null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF293851) : const Color(0xFFE4E7EC),
            ),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.courseName,
                  softWrap: true,
                  style: TextStyle(
                    color: dark
                        ? const Color(0xFFF5F8FF)
                        : const Color(0xFF344054),
                    fontSize: suggestionTitleSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  course.credit > 0
                      ? '${_formatCredit(course.credit)} 学分'
                      : '学分未同步',
                  style: TextStyle(
                    color: dark
                        ? const Color(0xFFBDCBE0)
                        : const Color(0xFF667085),
                    fontSize: suggestionCaptionSize,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 58,
            height: EcjtuMetrics.pickerHeight,
            child: EcjtuSelectBox<PlannedGradeMode>(
              value: course.gradeMode,
              items: PlannedGradeMode.values,
              labelBuilder: (value) =>
                  value == PlannedGradeMode.level ? '等级' : '分数',
              textAlign: TextAlign.center,
              fontSize: suggestionControlSize,
              onChanged: (value) => setState(() {
                _plannedCourses[_plannedKey(course)] = course.copyWith(
                  gradeMode: value,
                  plannedScore: '',
                  manual: false,
                );
                _persistPlanner();
              }),
            ),
          ),
          const SizedBox(width: 5),
          SizedBox(
            width: 62,
            height: EcjtuMetrics.pickerHeight,
            child: course.gradeMode == PlannedGradeMode.level
                ? EcjtuSelectBox<String>(
                    value:
                        ScoreCalculations.levelOptions.contains(
                          course.plannedScore,
                        )
                        ? course.plannedScore
                        : suggestion.target,
                    items: ScoreCalculations.levelOptions,
                    labelBuilder: (value) => value,
                    textAlign: TextAlign.center,
                    fontSize: suggestionControlSize,
                    enabled: scoreEnabled,
                    onChanged: (value) => setState(() {
                      _plannedCourses[_plannedKey(course)] = course.copyWith(
                        plannedScore: value,
                        manual: true,
                      );
                      _persistPlanner();
                    }),
                  )
                : EcjtuTextField(
                    enabled: scoreEnabled,
                    controller: controller,
                    textAlign: TextAlign.center,
                    textAlignVertical: TextAlignVertical.center,
                    onChanged: (value) => _onPlannedScoreChanged(course, value),
                    style: TextStyle(
                      color: EcjtuColors.textFrom(
                        context,
                        dark
                            ? const Color(0xFFEAF1FF)
                            : const Color(0xFF17202F),
                      ),
                      fontSize: suggestionControlSize,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: controlSurface,
                      isDense: false,
                      constraints: const BoxConstraints.tightFor(
                        height: EcjtuMetrics.pickerHeight,
                      ),
                      hintText: suggestion.target,
                      hintStyle: TextStyle(
                        color: EcjtuColors.mutedFrom(
                          context,
                          dark
                              ? const Color(0xFF9EACC3)
                              : const Color(0xFF7B8492),
                        ),
                        fontSize: suggestionControlSize,
                        fontWeight: FontWeight.w700,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(color: controlBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(color: controlBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(color: controlFocus),
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(color: controlBorder),
                      ),
                    ),

                    contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCourseSection(
    BuildContext context,
    List<String> options,
    List<ScoreRecord> records,
  ) {
    final query = _courseQuery.trim().toLowerCase();
    final visibleRecords = query.isEmpty
        ? records
        : records
              .where(
                (record) => (_searchNames[record] ??= record.courseName.toLowerCase()).contains(query),
              )
              .toList();
    void onExpanded() {
      if (!_courseSearchOpen && _courseQuery.isEmpty) _anchorCourses(false);
    }

    final heading = _courseHeading(context, visibleRecords.length, options);
    if (widget.ownsScroll) {
      return SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 24),
              child: RepaintBoundary(child: heading),
            ),
          ),
          _CourseDetailsReveal(
            sliver: true,
            open: _courseDetailsOpen,
            onExpanded: onExpanded,
            child: _courseSliver(context, visibleRecords),
          ),
        ],
      );
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (EcjtuMetrics.phoneLayout(context))
            _ScorePaintSection(child: heading)
          else
            heading,
          _CourseDetailsReveal(
            open: _courseDetailsOpen,
            onExpanded: onExpanded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                _buildCourseList(context, visibleRecords),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _courseHeading(
    BuildContext context,
    int count,
    List<String> options,
  ) => ValueListenableBuilder<bool>(
    valueListenable: _courseSearchVisibility,
    child: _termSelect(context, options),
    builder: (context, _, term) => _buildCourseHeading(context, count, term!),
  );

  Widget _buildCourseHeading(
    BuildContext context,
    int count,
    Widget term,
  ) {
    final size = Size.fromWidth(MediaQuery.widthOf(context));
    final compact = EcjtuMetrics.isCompact(size);
    final detailCountSize = EcjtuMetrics.fontCaptionFor(size);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final title = Semantics(
      expanded: _courseDetailsOpen,
      child: InkWell(
        focusNode: _courseDisclosureFocus,
        borderRadius: BorderRadius.circular(5),
        splashFactory: NoSplash.splashFactory,
        onTap: () {
          _courseDisclosureFocus.requestFocus();
          if (_courseDetailsOpen && !_courseSearchOpen && _courseQuery.isEmpty) {
            _anchorCourses(true, viewportOnly: true);
          }
          setState(() => _courseDetailsOpen = !_courseDetailsOpen);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '课程明细',
                style: TextStyle(
                  color: dark ? const Color(0xFFF3F6FB) : const Color(0xFF1D2939),
                  fontFamily: _scoreFontFamily,
                  fontSize: compact ? 14 : 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              AnimatedRotation(
                turns: _courseDetailsOpen ? 0.5 : 0,
                duration: EcjtuAnimation.navigation,
                curve: EcjtuAnimation.curve,
                child: EcjtuChevronGlyph(
                  size: 8,
                  color: dark ? const Color(0xFFBDC9DA) : const Color(0xFF667085),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final searchButton = _CourseSearchButton(
      active: _courseSearchOpen,
      onPressed: () {
        final opening = !_courseSearchOpen;
        if (!_courseDetailsOpen) setState(() => _courseDetailsOpen = true);
        if (!opening && _courseQuery.isNotEmpty) _courseQuery = '';
        _anchorCourses(opening);
        _courseSearchVisibility.value = opening;
      },
    );
    final detailsButton = SizedBox(
      height: 34,
      child: EcjtuDialogAction(
        padding: EcjtuMetrics.phoneLayout(context) && size.width < 360
            ? const EdgeInsets.symmetric(horizontal: 6, vertical: 5)
            : null,
        label: '成绩详情',
        onPressed: _openScoreDetails,
      ),
    );
    final countLabel = Text(
      '$count 门',
      style: TextStyle(
        color: EcjtuColors.mutedFrom(
          context,
          dark ? const Color(0xFF9EACC3) : const Color(0xFF667085),
        ),
        fontSize: detailCountSize,
        fontWeight: FontWeight.w500,
        fontFamily: _scoreFontFamily,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final native = EcjtuIosSearchNavigation.supported;
        final inline = constraints.maxWidth >= 760;
        final field = native
            ? EcjtuIosSearchNavigation(
                height: IosPlatform.info.isPad ? 34 : 44,
                title: '搜索课程',
                fadeOnClose: false,
                query: _courseQuery,
                expanded: true,
                active: _courseSearchOpen,
                onQueryChanged: _updateCourseQuery,
                onDismissed: () {
                  if (!mounted) return;
                  _updateCourseQuery('');
                  setState(() => _courseSearchClosing = false);
                },
                onActiveChanged: (active) {
                  if (!active) _courseSearchClosing = true;
                  _courseSearchVisibility.value = active;
                },
              )
            : _CourseSearchField(
                key: _courseSearchFieldKey,
                focusNode: _courseSearchFocus,
                value: _courseQuery,
                onChanged: _updateCourseQuery,
                active: _courseSearchOpen,
              );
        final gap = constraints.maxWidth < 455 ? 6.0 : 10.0;
        final phone = !inline && EcjtuMetrics.phoneLayout(context);
        final leading = <Widget>[
          title,
          SizedBox(width: gap),
          if (native)
            EcjtuSearchAction(
              active: _courseSearchOpen,
              label: '搜索课程',
              hideWhenActive: inline,
              retainWhenActive: inline,
              locked: _courseSearchClosing,
              onPressed: () {
                if (_courseSearchClosing) return;
                _courseSearchClosing = _courseSearchOpen;
                searchButton.onPressed();
              },
            )
          else
            searchButton,
        ];
        final actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            detailsButton, SizedBox(width: gap), countLabel, SizedBox(width: gap), term,
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.only(left: phone && constraints.maxWidth < 310 ? 0 : 14),
              child: phone && (constraints.maxWidth < 335 ||
                      MediaQuery.textScalerOf(context).scale(14) > 14)
                  ? OverflowBar(
                      spacing: gap,
                      overflowSpacing: 6,
                      alignment: MainAxisAlignment.spaceBetween,
                      overflowAlignment: OverflowBarAlignment.end,
                      children: [
                        Row(mainAxisSize: MainAxisSize.min, children: leading),
                        FittedBox(fit: BoxFit.scaleDown, child: actions),
                      ],
                    )
                  : Row(
                      children: [
                        ...leading,
                        if (inline) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: EcjtuSearchReveal(
                              visible: _courseSearchOpen,
                              focusNode: _courseSearchFocus,
                              deferAndroidKeyboard: true,
                              fadeOnClose: false,
                              inline: true,
                              child: field,
                            ),
                          ),
                          const SizedBox(width: 12),
                        ] else
                          SizedBox(width: gap),
                        detailsButton,
                        SizedBox(width: gap),
                        countLabel,
                        SizedBox(width: gap),
                        if (inline)
                          term
                        else
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: constraints.maxWidth * .38,
                                ),
                                child: term,
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            if (!inline)
              EcjtuSearchReveal(
                visible: _courseSearchOpen,
                focusNode: _courseSearchFocus,
                deferAndroidKeyboard: true,
                fadeOnClose: false,
                child: Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: field,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _termSelect(BuildContext context, List<String> options) {
    final size = Size.fromWidth(MediaQuery.widthOf(context));
    final fontSize = EcjtuMetrics.fontSmallFor(size);
    final painter = TextPainter(
      text: TextSpan(
        text: _termLabel(_selectedTerm),
        style: TextStyle(
          fontSize: fontSize,
          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
        ),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width + 38;
    painter.dispose();
    return SizedBox(
      width: width.clamp(62.0, 160.0),
      child: EcjtuSelectBox<String>(
        compactMenu: true,
        value: _selectedTerm,
        items: options,
        labelBuilder: _termLabel,
        fontSize: fontSize,
        onChanged: _setSelectedTerm,
      ),
    );
  }

  Widget Function(ScoreRecord) _courseRowBuilder(
    BuildContext context, {
    double? cardWidth,
  }) {
    final size = Size.fromWidth(MediaQuery.widthOf(context));
    final compact = EcjtuMetrics.isCompact(size);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final titleStyle = TextStyle(
      color: dark ? const Color(0xFFF3F6FB) : const Color(0xFF1D2939),
      fontFamily: _scoreFontFamily,
      fontSize: EcjtuMetrics.fontSmallFor(size),
      fontWeight: FontWeight.w700,
    );
    final scoreStyle = TextStyle(
      color: dark ? const Color(0xFFBDCBE0) : const Color(0xFF667085),
      fontFamily: _scoreFontFamily,
      fontSize: EcjtuMetrics.fontCaptionFor(size),
    );
    final pointStyle = TextStyle(
      color: dark ? const Color(0xFFE0E8F4) : const Color(0xFF344054),
      fontSize: 15,
      fontWeight: FontWeight.w700,
      fontFamily: _scoreFontFamily,
      height: 1,
    );
    final muted = EcjtuColors.mutedFor(context);
    Widget marker(bool included) => Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: included ? theme.colorScheme.primary : Colors.transparent,
        border: Border.all(
          color: included ? theme.colorScheme.primary : muted,
        ),
        borderRadius: BorderRadius.circular(2),
      ),
      child: included
          ? Icon(Icons.check, size: 11, color: theme.colorScheme.onPrimary)
          : null,
    );
    late final checked = marker(true);
    late final unchecked = marker(false);
    const padding = EdgeInsets.symmetric(horizontal: 14, vertical: 13);
    late final decoration = BoxDecoration(
      color: compact
          ? Colors.transparent
          : EcjtuColors.surfaceFrom(
              context,
              dark ? EcjtuColors.surfaceFor(context) : Colors.white,
            ),
      border: compact
          ? null
          : Border.all(
              color: EcjtuColors.borderFrom(
                context,
                dark ? const Color(0xFF293851) : const Color(0xFFE4E7EC),
              ),
            ),
      borderRadius: compact ? BorderRadius.zero : BorderRadius.circular(8),
      boxShadow: compact || dark
          ? const []
          : const [
              BoxShadow(
                color: Color.fromRGBO(16, 24, 40, 0.025),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
    );

    Widget buildRow(ScoreRecord record) {
      final included = record.isIncluded;
      final score = record.finalScore.isEmpty ? '—' : record.finalScore;
      final gp = ScoreCalculations.gradePoint(record.finalScore);
      final content = Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(record.courseName, softWrap: true, style: titleStyle),
                const SizedBox(height: 5),
                Text(
                  '$score · ${_formatCredit(record.credit)} 学分',
                  softWrap: true,
                  style: scoreStyle,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 42,
            child: Text(
              gp?.toStringAsFixed(2) ?? '—',
              textAlign: TextAlign.right,
              style: pointStyle,
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 20,
            height: 20,
            child: Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(
                  () => _includeOverrides[_courseKey(record)] = !included,
                ),
                child: included ? checked : unchecked,
              ),
            ),
          ),
        ],
      );
      final row = cardWidth == null
          ? Padding(padding: padding, child: content)
          : Container(
              width: cardWidth,
              padding: padding,
              decoration: decoration,
              child: content,
            );
      if (cardWidth == null && included) return row;
      return Opacity(opacity: included ? 1 : 0.42, child: row);
    }

    return buildRow;
  }

  Widget _courseSliver(BuildContext context, List<ScoreRecord> records) {
    const inset = EdgeInsets.only(top: 12);
    if (MediaQuery.widthOf(context) >= EcjtuMetrics.compactBreakpoint) {
      return SliverToBoxAdapter(
        child: ClipRect(
          child: Padding(
            padding: inset,
            child: _buildCourseList(context, records),
          ),
        ),
      );
    }
    final cached = _compactCourses;
    if (cached != null && listEquals(cached.records, records)) {
      return cached.child;
    }
    final child = SliverPadding(
      padding: inset,
      sliver: Builder(
        builder: (context) {
          final row = _courseRowBuilder(context);
          return SliverList.builder(
            itemCount: records.length,
            addAutomaticKeepAlives: false,
            itemBuilder: (context, index) {
              final course = row(records[index]);
              if (index == 0) return course;
              return Padding(
                padding: const EdgeInsets.only(top: 1),
                child: course,
              );
            },
          );
        },
      ),
    );
    _compactCourses = (records: records, child: child);
    return child;
  }

  Widget _courseTermSection(String term, List<ScoreRecord> records) {
    final cached = _courseSections[term];
    if (cached != null && listEquals(cached.records, records)) {
      return cached.child;
    }
    // Opacity(1) also creates a composited layer. Keep one paint boundary
    // per term so changing a checkbox does not repaint the rest of the list.
    final child = _ScorePaintSection(
      key: ValueKey(term),
      courseList: true,
      child: Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 1,
          children: records.map(_courseRowBuilder(context)).toList(),
        ),
      ),
    );
    _courseSections[term] = (records: records, child: child);
    return child;
  }

  Widget _buildCourseList(BuildContext context, List<ScoreRecord> records) {
    final compact = MediaQuery.widthOf(context) < EcjtuMetrics.compactBreakpoint;
    if (compact && EcjtuMetrics.phoneLayout(context)) {
      final byTerm = <String, List<ScoreRecord>>{};
      for (final record in records) {
        (byTerm[record.term] ??= []).add(record);
      }
      _courseSections.removeWhere((term, _) => !byTerm.containsKey(term));
      return Listener(
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 1,
          children: [
            for (final entry in byTerm.entries)
              _courseTermSection(entry.key, entry.value),
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = compact ? 1.0 : 10.0;
        final width = compact
            ? constraints.maxWidth
            : (constraints.maxWidth - gap) / 2;
        return Container(
          width: double.infinity,
          color: Colors.transparent,
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: records
                .map(_courseRowBuilder(context, cardWidth: width))
                .toList(),
          ),
        );
      },
    );
  }

  String _formatCredit(double value) {
    return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '');
  }

  List<ScoreRecord> _filterRecords(List<ScoreRecord> records) {
    final cached = _filteredCache;
    if (cached != null && cached.term == _selectedTerm) return cached.records;
    final filtered = _selectedTerm == 'all'
        ? List<ScoreRecord>.of(records)
        : _selectedTerm.startsWith('year:')
        ? () {
            final year = _selectedTerm.substring(5);
            return records
                .where((record) => _yearOf(record.term) == year)
                .toList();
          }()
        : records.where((record) => record.term == _selectedTerm).toList();
    filtered.sort((left, right) {
      final termOrder = right.term.compareTo(left.term);
      if (termOrder != 0) return termOrder;
      return right.credit.compareTo(left.credit);
    });
    _filteredCache = (term: _selectedTerm, records: filtered);
    return filtered;
  }

  List<PlannedCourse> _plannedEntries(List<RegistrationRecord> registrations) {
    final result = <String, PlannedCourse>{};
    for (final registration in registrations) {
      if (!_isTerm(registration.term) ||
          registration.credit <= 0 ||
          registration.courseName.trim().isEmpty ||
          _completedFor(
            registration.term,
          ).any((record) => _coursesMatchRegistration(record, registration))) {
        continue;
      }
      final identity = registration.courseCode.isEmpty
          ? registration.courseName
          : registration.courseCode;
      final key = '${registration.term}|$identity';
      final saved = _plannedCourses[key];
      result[key] = PlannedCourse(
        key: key,
        term: registration.term,
        courseName: registration.courseName,
        credit: registration.credit,
        gradeMode: saved?.gradeMode ??
            PlannedGradeMode.forCourse(registration.courseName),
        maxScore: saved?.maxScore ?? 100,
        maxLevel: saved?.maxLevel ?? '优秀',
        plannedScore: saved?.plannedScore ?? '',
        manual: saved?.manual ?? false,
      );
    }
    return result.values.toList();
  }

  TextEditingController _plannedScoreControllerFor(GoalSuggestion suggestion) {
    final key = suggestion.course.key;
    final initial = suggestion.manual
        ? suggestion.course.plannedScore
        : suggestion.target;
    final controller = _plannedScoreControllers.putIfAbsent(
      key,
      () => TextEditingController(text: initial),
    );
    if (!suggestion.manual && controller.text != suggestion.target) {
      controller.value = TextEditingValue(
        text: suggestion.target,
        selection: TextSelection.collapsed(offset: suggestion.target.length),
      );
    }
    return controller;
  }

  void _onTargetGpaChanged(String value) {
    final parsed = double.tryParse(value);
    if (parsed == null) return;
    setState(() => _targetGpa = parsed.clamp(0, 5).toDouble());
    _persistPlanner();
  }

  void _onPlannedScoreChanged(PlannedCourse course, String value) {
    _plannedCourses[course.key] = course.copyWith(
      plannedScore: value,
      manual: true,
    );
    setState(() {});
    _persistPlanner();
  }

  String _courseKey(ScoreRecord record) =>
      '${record.term}|${record.courseCode.isEmpty ? record.courseName : record.courseCode}';

  String _plannedKey(PlannedCourse course) => course.key;

  bool _coursesMatchRegistration(
    ScoreRecord score,
    RegistrationRecord registration,
  ) {
    if (score.term != registration.term) return false;
    if (score.courseCode.isNotEmpty && registration.courseCode.isNotEmpty) {
      return score.courseCode == registration.courseCode;
    }
    return ScoreCalculations.courseNamesMatch(
      score.courseName,
      registration.courseName,
    );
  }

  bool _isTerm(String value) => _yearPattern.hasMatch(value);

  String _termLabel(String value) {
    if (value == 'all') return '全部';
    if (value.startsWith('year:')) return '${value.substring(5)} 学年';
    return value;
  }

  List<String> _yearFilterValues(List<String> terms) {
    final years =
        terms.map(_yearOf).where((year) => year.isNotEmpty).toSet().toList()
          ..sort((left, right) => right.compareTo(left));
    return years.map((year) => 'year:$year').toList();
  }

  static final _yearPattern = RegExp(r'^(20\d{2})\.[12]$');

  String _yearOf(String term) => _yearPattern.firstMatch(term)?.group(1) ?? '';
}

// A retained SingleChildScrollView moves its whole document. Keep sections
// laid out for anchors and focus, but only composite those near the viewport.
class _ScorePaintSection extends SingleChildRenderObjectWidget {
  _ScorePaintSection({
    super.key,
    required Widget child,
    this.cacheExtent = RenderAbstractViewport.defaultCacheExtent,
    this.courseList = false,
  }) : super(child: RepaintBoundary(child: child));

  final double cacheExtent;
  final bool courseList;

  @override
  _RenderScorePaintSection createRenderObject(BuildContext context) {
    final section = _RenderScorePaintSection();
    updateRenderObject(context, section);
    return section;
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderScorePaintSection renderObject,
  ) {
    renderObject.configure(
      Scrollable.maybeOf(context, axis: Axis.vertical)?.position,
      MediaQuery.sizeOf(context).height,
      cacheExtent,
      courseList,
    );
  }
}

class _RenderScorePaintSection extends RenderProxyBox {
  ScrollPosition? _position;
  double _windowHeight = 0;
  double _margin = 0;
  double _start = double.negativeInfinity;
  double _end = double.infinity;
  bool _painted = true;
  bool _courseList = false;
  double? _sectionTop;

  void configure(
    ScrollPosition? position,
    double height,
    double margin,
    bool courseList,
  ) {
    if (_position == position &&
        _windowHeight == height &&
        _margin == margin &&
        _courseList == courseList) {
      return;
    }
    _courseList = courseList;
    markNeedsSemanticsUpdate();
    if (attached) _position?.removeListener(_scroll);
    _position = position;
    _windowHeight = height;
    _margin = margin;
    if (attached) _position?.addListener(_scroll);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position?.addListener(_scroll);
  }

  @override
  void detach() {
    _position?.removeListener(_scroll);
    super.detach();
  }

  bool get _inRange {
    final pixels = _position?.pixels;
    return pixels == null || (pixels >= _start && pixels <= _end);
  }

  void _scroll() {
    if (_painted != _inRange) markNeedsPaint();
  }

  @override
  Rect? describeSemanticsClip(RenderObject? child) {
    final position = _position;
    final top = _sectionTop;
    if (!_courseList ||
        top == null ||
        position == null ||
        !position.hasViewportDimension)
      return null;
    // Match RenderViewport's semantic cache so accessibility focus can
    // advance to the next off-screen course in either direction.
    final start = position.pixels - top;
    const cache = RenderAbstractViewport.defaultCacheExtent;
    return Rect.fromLTRB(
      0,
      start - cache,
      size.width,
      start + position.viewportDimension + cache,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final position = _position;
    final viewport = RenderAbstractViewport.maybeOf(this);
    _sectionTop = null;
    _start = double.negativeInfinity;
    _end = double.infinity;
    if (position != null &&
        position.hasViewportDimension &&
        position.axisDirection == AxisDirection.down &&
        viewport is RenderBox) {
      // A keyboard resize can change the viewport without moving the child.
      // Use the full window as an upper bound for the visible document.
      final height = math.max(position.viewportDimension, _windowHeight);
      final top =
          localToGlobal(Offset.zero, ancestor: viewport).dy + position.pixels;
      _sectionTop = top;
      _start = top - height - _margin;
      _end = top + size.height + _margin;
    }
    _painted = _inRange;
    if (_painted) super.paint(context, offset);
  }
}

class _CourseDetailsReveal extends StatefulWidget {
  const _CourseDetailsReveal({
    required this.open,
    required this.child,
    required this.onExpanded,
    this.sliver = false,
  });

  final bool sliver;
  final bool open;
  final Widget child;
  final VoidCallback onExpanded;
  @override
  State<_CourseDetailsReveal> createState() => _CourseDetailsRevealState();
}

class _CourseDetailsRevealState extends State<_CourseDetailsReveal>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    value: widget.open ? 1 : 0,
    duration: const Duration(milliseconds: 180),
    reverseDuration: const Duration(milliseconds: 140),
  );
  late final _curve = CurvedAnimation(
    parent: _motion,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  @override
  void didUpdateWidget(_CourseDetailsReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open != oldWidget.open) {
      if (widget.open) {
        _motion.forward().whenCompleteOrCancel(() {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _motion.isCompleted) widget.onExpanded();
          });
        });
      } else {
        _motion.reverse();
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.sliver) return _boxReveal(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _motion,
      builder: (context, child) => _CourseSliverReveal(
        key: const ValueKey('course-details-reveal'),
        factor: reduced ? (widget.open ? 1.0 : 0.0) : _curve.value,
        open: widget.open,
        child: child!,
      ),
      child: ExcludeFocus(
        excluding: !widget.open,
        child: SliverIgnorePointer(ignoring: !widget.open, sliver: widget.child),
      ),
    );
  }

  Widget _boxReveal(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    builder: (context, child) => Offstage(
      offstage: MediaQuery.disableAnimationsOf(context)
          ? !widget.open
          : _motion.isDismissed,
      child: child,
    ),
    child: ClipRect(
      key: const ValueKey('course-details-reveal'),
      child: SizeTransition(
        sizeFactor: MediaQuery.disableAnimationsOf(context)
            ? AlwaysStoppedAnimation(widget.open ? 1 : 0)
            : _curve,
        axisAlignment: -1,
        child: IgnorePointer(
          ignoring: !widget.open,
          child: ExcludeFocus(
            excluding: !widget.open,
            child: ExcludeSemantics(excluding: !widget.open, child: widget.child),
          ),
        ),
      ),
    ),
  );
}

// A box SizeTransition would require laying out the entire list. Only the
// trailing edge moves; the sliver keeps its original row offsets and cache.
class _CourseSliverReveal extends SingleChildRenderObjectWidget {
  const _CourseSliverReveal({
    super.key,
    required this.factor,
    required this.open,
    required super.child,
  });

  final double factor;
  final bool open;

  @override
  _RenderCourseSliverReveal createRenderObject(BuildContext context) =>
      _RenderCourseSliverReveal()..configure(factor, open);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCourseSliverReveal renderObject,
  ) {
    renderObject.configure(factor, open);
  }
}

class _RenderCourseSliverReveal extends RenderProxySliver {
  double _factor = 1;
  bool _open = true;

  void configure(double factor, bool open) {
    if (_factor != factor) {
      _factor = factor;
      markNeedsLayout();
    }
    if (_open != open) {
      _open = open;
      markNeedsSemanticsUpdate();
    }
  }

  @override
  void performLayout() {
    super.performLayout();
    if (_factor == 1 || geometry!.scrollOffsetCorrection != null) return;
    final extent = geometry!.scrollExtent * _factor;
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: calculatePaintOffset(constraints, from: 0, to: extent),
      maxPaintExtent: extent,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      hasVisualOverflow: true,
    );
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) =>
      _factor == 1 ? null : paintBounds;

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_open) super.visitChildrenForSemantics(visitor);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_factor == 1) {
      super.paint(context, offset);
      return;
    }
    if (!geometry!.visible) return;
    context.pushClipRect(needsCompositing, offset, paintBounds, super.paint);
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.summary,
    required this.selected,
    required this.onPressed,
  });

  final ScoreSummary summary;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fullScale = !EcjtuMetrics.isCompact(size);
    final summaryCaptionSize = EcjtuMetrics.fontMicroFor(size);
    final border = selected
        ? (dark ? const Color(0xFF4A8FD1) : const Color(0xFF79B8E5))
        : (EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF30415D) : const Color(0xFFE4E7EC),
          ));
    final surface = selected
        ? (EcjtuColors.surfaceFrom(
            context,
            dark ? const Color(0xFF142A48) : const Color(0xFFF0F8FF),
          ))
        : (dark ? EcjtuColors.surfaceFor(context) : Colors.white);
    final card = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: selected
            ? EcjtuControlPalette.maybeOf(context)?.selected ?? surface
            : EcjtuColors.surfaceFrom(context, surface),
        border: Border.all(color: EcjtuColors.borderFrom(context, border)),
        borderRadius: BorderRadius.circular(8),
        boxShadow: dark
            ? const []
            : const [
                BoxShadow(
                  color: Color(0x08101828),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ],
      ),
      foregroundDecoration: selected
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border(
                left: BorderSide(
                  width: 4,
                  color:
                      EcjtuControlPalette.maybeOf(context)?.focus ??
                      const Color(0xFF0475CC),
                ),
              ),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: fullScale ? 16 : 15,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  summary.term == 'all' ? '总绩点' : summary.displayLabel,
                  softWrap: true,
                  style: TextStyle(
                    color: EcjtuColors.mutedFrom(
                      context,
                      dark ? const Color(0xFF9EACC3) : const Color(0xFF667085),
                    ),
                    fontSize: summaryCaptionSize,
                    fontFamily: _scoreFontFamily,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  summary.gpa.toStringAsFixed(2),
                  style: TextStyle(
                    color: EcjtuColors.textFrom(
                      context,
                      dark ? const Color(0xFFF4F7FF) : const Color(0xFF1F2937),
                    ),
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                    fontFamily: _scoreFontFamily,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${summary.credits.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '')} 学分',
                  style: TextStyle(
                    color: EcjtuColors.mutedFrom(
                      context,
                      dark ? const Color(0xFF9EACC3) : const Color(0xFF667085),
                    ),
                    fontSize: summaryCaptionSize,
                    fontFamily: _scoreFontFamily,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onPressed == null) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: card,
    );
  }
}

class _PlannerResult extends StatelessWidget {
  const _PlannerResult({required this.result, required this.currentGpa});

  final double? currentGpa;

  final GoalPlanResult result;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final captionSize = EcjtuMetrics.fontCaptionFor(size);
    final primaryText = dark ? EcjtuColors.textFor(context) : Colors.white;
    final secondaryText = dark
        ? EcjtuColors.mutedFor(context)
        : const Color(0xFFE5F3FF);
    final mutedText = dark
        ? EcjtuColors.mutedFor(context)
        : const Color(0xFFC6E4FA);
    final atLimit = result.status == GoalPlanStatus.impossible;
    final term = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '本学期预计绩点',
          style: TextStyle(color: secondaryText, fontSize: captionSize),
        ),
        const SizedBox(height: 9),
        Text(
          result.termGpa.toStringAsFixed(2),
          style: TextStyle(
            color: primaryText,
            fontSize: 38,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ],
    );
    final overall = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PlannerMetric(
          label: '当前总绩点',
          value: currentGpa?.toStringAsFixed(2) ?? '—',
          labelColor: mutedText,
          valueColor: primaryText,
        ),
        const SizedBox(height: 9),
        _PlannerMetric(
          label: atLimit ? '最高总绩点' : '预计总绩点',
          value: (atLimit ? result.maxCumulativeGpa : result.predictedGpa)
              .toStringAsFixed(2),
          labelColor: mutedText,
          valueColor: primaryText,
        ),
      ],
    );
    final scaler = MediaQuery.textScalerOf(context);
    final base = DefaultTextStyle.of(context).style;
    final direction = Directionality.of(context);
    double width(String text, double fontSize, {bool bold = false}) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: base.copyWith(
            fontSize: fontSize,
            fontWeight: bold ? FontWeight.w700 : null,
          ),
        ),
        textDirection: direction,
        textScaler: scaler,
      )..layout();
      final measured = painter.width.ceilToDouble();
      painter.dispose();
      return measured;
    }

    final termMin = math.max(
      width('本学期预计绩点', captionSize),
      width(result.termGpa.toStringAsFixed(2), 38, bold: true),
    );
    final overallMin = width('当前总绩点', EcjtuMetrics.fontMicroFor(size)) +
        width('0.00', 18, bold: true) + 12;
    const line = BorderSide(color: Color(0x33FFFFFF));
    return Container(
      constraints: const BoxConstraints(minHeight: 112),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      decoration: BoxDecoration(
        color: dark
            ? EcjtuColors.surfaceFor(context)
            : EcjtuGlass.of(context).green
            ? Theme.of(context).colorScheme.primary
            : const Color(0xFF075FA5),
        borderRadius: BorderRadius.circular(8),
        boxShadow: dark
            ? const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ]
            : [
                BoxShadow(
                  color:
                      (EcjtuGlass.of(context).green
                              ? Theme.of(context).colorScheme.primary
                              : const Color(0xFF0475CC))
                          .withValues(alpha: .2),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
      ),
      child: LayoutBuilder(
        builder: (context, bounds) {
          if (bounds.maxWidth < termMin + overallMin + 32) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                term,
                const SizedBox(height: 14),
                DecoratedBox(
                  decoration: const BoxDecoration(border: Border(top: line)),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: overall,
                  ),
                ),
              ],
            );
          }
          final available = bounds.maxWidth - 32;
          final right = (available * .47).clamp(overallMin, available - termMin);
          return Row(
            children: [
              Expanded(child: term),
              const SizedBox(width: 16),
              Container(
                width: right + 16,
                padding: const EdgeInsets.only(left: 16),
                decoration: const BoxDecoration(border: Border(left: line)),
                child: overall,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PlannerMetric extends StatelessWidget {
  const _PlannerMetric({
    required this.label,
    required this.value,
    required this.labelColor,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color labelColor;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final labelSize = EcjtuMetrics.fontMicroFor(size);
    return Row(
      mainAxisSize: MainAxisSize.max,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: labelColor, fontSize: labelSize),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ],
    );
  }
}

class _CourseSearchButton extends StatelessWidget {
  const _CourseSearchButton({required this.active, required this.onPressed});

  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (EcjtuMetrics.phoneLayout(context)) {
      return TextFieldTapRegion(
        enabled: Theme.of(context).platform == TargetPlatform.android,
        child: EcjtuSearchAction(
          active: active,
          label: '搜索课程',
          onPressed: onPressed,
        ),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final normalBackground = EcjtuColors.surfaceFrom(
      context,
      (dark ? const Color(0xFF16263D) : const Color(0xFFF2F8FC)),
    );
    final activeBackground = EcjtuColors.hoverFrom(
      context,
      (dark ? const Color(0xFF1B3553) : const Color(0xFFE4F1F8)),
    );
    final normalBorder = EcjtuColors.borderFrom(
      context,
      (dark ? const Color(0xFF3B5878) : const Color(0xFFA9C9DC)),
    );
    final activeBorder = dark
        ? const Color(0xFF5CA7E8)
        : const Color(0xFF287AA8);
    final foreground = EcjtuColors.textFrom(
      context,
      dark ? const Color(0xFFD9EBFF) : const Color(0xFF275B7A),
    );
    return SizedBox(
      width: 34,
      height: 34,
      child: IconButton(
        tooltip: active ? '关闭搜索' : '搜索课程',
        onPressed: onPressed,
        icon: EcjtuIcon('smart_work_search.svg', size: 16, color: foreground),
        padding: EdgeInsets.zero,
        style: ButtonStyle(
          fixedSize: const WidgetStatePropertyAll(Size(34, 34)),
          minimumSize: const WidgetStatePropertyAll(Size(34, 34)),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          foregroundColor: WidgetStatePropertyAll(foreground),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.hovered) || active
                ? activeBackground
                : normalBackground,
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.hovered) || active
                  ? activeBorder
                  : normalBorder,
            ),
          ),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(7)),
            ),
          ),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}

class _CourseSearchField extends StatefulWidget {
  const _CourseSearchField({
    super.key,
    required this.focusNode,
    required this.value,
    required this.onChanged,
    required this.active,
  });

  final bool active;
  final FocusNode focusNode;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_CourseSearchField> createState() => _CourseSearchFieldState();
}

class _CourseSearchFieldState extends State<_CourseSearchField> {
  late final _mobileField = RepaintBoundary(
    child: MobileGlassSearch(
      placeholder: '搜索课程',
      controller: _controller,
      focusNode: _focus,
    ),
  );
  late final TextEditingController _controller;
  FocusNode get _focus => widget.focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _controller.addListener(_onEditingChanged);
  }

  void _onEditingChanged() {
    if (!widget.active) return;
    final editing = _controller.value;
    if (editing.composing.isValid && !editing.composing.isCollapsed) {
      final composing = editing.composing.textInside(editing.text);
      if (RegExp(r'^[a-zA-Z\s]+$').hasMatch(composing)) return;
    }
    if (editing.text != widget.value) widget.onChanged(editing.text);
  }

  @override
  void didUpdateWidget(covariant _CourseSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.active != widget.active || oldWidget.value != widget.value) &&
        _controller.text != widget.value) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (EcjtuMetrics.phoneLayout(context)) return _mobileField;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return ListenableBuilder(
      listenable: _focus,
      builder: (context, _) => Container(
        key: const ValueKey('course-search-painted-outline'),
        height: EcjtuTextField.usesSystemSearch ? 44 : 34,
        decoration: EcjtuTextField.usesSystemSearch
            ? null
            : BoxDecoration(
                color: EcjtuColors.surfaceFrom(
                  context,
                  dark ? const Color(0xFF14263A) : Colors.white,
                ),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: _focus.hasFocus
                      ? Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: .55)
                      : EcjtuColors.borderFrom(
                          context,
                          dark
                              ? const Color(0xFF426B83)
                              : const Color(0xFFB9CFDD),
                        ),
                ),
              ),
        padding: EcjtuTextField.usesSystemSearch
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(horizontal: 11),
        child: Center(
          child: EcjtuTextField(
            controller: _controller,
            focusNode: _focus,
            textAlignVertical: TextAlignVertical.center,
            scrollPadding: EdgeInsets.zero,
            style: TextStyle(
              color: EcjtuColors.textFor(context),
              fontSize: EcjtuMetrics.fontBodyFor(size),
              height: 1.2,
            ),
            decoration: InputDecoration(
              hintText: '搜索课程',
              hintStyle: TextStyle(
                color: EcjtuColors.mutedFor(context),
                fontSize: EcjtuMetrics.fontBodyFor(size),
              ),
              isDense: true,
              isCollapsed: true,
              filled: false,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
            contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          ),
        ),
      ),
    );
  }
}
