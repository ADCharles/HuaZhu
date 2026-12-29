import 'package:flutter/material.dart';

import '../../data/demo_accounts.dart';
import '../calendar/calendar_models.dart';
import 'arrangement_models.dart';
import 'arrangement_page.dart';
import 'curriculum_models.dart';
import 'jwxt_credit_client.dart';
import 'jwxt_experiment_client.dart';
import 'local_classrooms.dart';
import 'local_evaluation.dart';
import 'score_models.dart';
import 'weixin_credit_client.dart';

export 'arrangement_models.dart' show ArrangementSection;
export 'arrangement_page.dart'
    show AcademicPage, ArrangementPage, kJwxtToolEvaluation;
export 'score_page.dart' show ScoresPage;

class LocalArrangement extends StatefulWidget {
  const LocalArrangement({
    super.key,
    this.accountIndex = 1,
    this.page = AcademicPage.arrangement,
    this.initialSection = ArrangementSection.courses,
    this.initialToolView = 0,
    this.selectedScheduleTerm,
    this.selectedScoreTerm = 'all',
    this.currentTerm,
    this.currentWeek,
    this.calendarDate,
    this.calendarContext,
    this.showPageTitle = true,
    this.showAllViews = true,
    this.initialFullSchedule,
    this.showHours = false,
    this.showCredit = false,
    this.showSmallClass = false,
    this.adaptiveMobileNavigation = false,
    this.academicDirectory,
    this.businessSelected = true,
    this.onAcademicBack,
    this.academicBackLabel = '返回教务',
    this.onToolsBack,
    this.onSectionChanged,
    this.onToolViewChanged,
    this.onSelectedScheduleTermChanged,
    this.onSelectedScoreTermChanged,
    this.onScheduleViewChanged,
    this.onShowHoursChanged,
    this.onShowCreditChanged,
    this.onShowSmallClassChanged,
  });

  final int accountIndex;
  final AcademicPage page;
  final ArrangementSection initialSection;
  final int initialToolView;
  final String? selectedScheduleTerm, currentTerm;
  final String selectedScoreTerm;
  final int? currentWeek;
  final DateTime? calendarDate;
  final CalendarAcademicContext? calendarContext;
  final bool showPageTitle, showAllViews, showHours, showCredit, showSmallClass;
  final bool? initialFullSchedule;
  final bool adaptiveMobileNavigation, businessSelected;
  final Widget? academicDirectory;
  final VoidCallback? onAcademicBack, onToolsBack;
  final String academicBackLabel;
  final ValueChanged<ArrangementSection>? onSectionChanged;
  final ValueChanged<int>? onToolViewChanged;
  final ValueChanged<String>? onSelectedScheduleTermChanged,
      onSelectedScoreTermChanged;
  final ValueChanged<bool>? onScheduleViewChanged,
      onShowHoursChanged,
      onShowCreditChanged,
      onShowSmallClassChanged;

  @override
  State<LocalArrangement> createState() => _LocalArrangementState();
}

class _LocalArrangementState extends State<LocalArrangement> {
  late ArrangementSnapshot _schedule;
  late ScoreSnapshot _scores;
  late CurriculumSnapshot _curriculum;
  late ExperimentCatalog _experiments;
  late SecondaryCreditSummary _secondary;
  late LocalClassrooms _rooms;
  late LocalEvaluation _evaluation;
  bool _wechatExams = false;
  bool _wechatClassrooms = false;
  bool _wechatCredits = true;
  int _evaluationRevision = 0;

  int get _index => widget.accountIndex == 0 ? 1 : widget.accountIndex;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LocalArrangement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountIndex != widget.accountIndex) {
      _wechatExams = false;
      _wechatClassrooms = false;
      _wechatCredits = true;
      _evaluationRevision = 0;
      _load();
    }
  }

  void _load() {
    _schedule = DemoAccounts.arrangement(_index);
    _scores = DemoAccounts.scores(_index);
    _curriculum = DemoAccounts.curriculum(_index);
    _experiments = DemoAccounts.experiments(_index);
    _secondary = DemoAccounts.secondaryCredits(_index);
    _rooms = LocalClassrooms(_schedule);
    _evaluation = LocalEvaluation(_scores.studentId, _schedule.registrations);
  }

  void _refreshSchedule() {
    setState(() {
      _schedule = DemoAccounts.arrangement(_index);
      _rooms = LocalClassrooms(_schedule);
    });
  }

  void _refreshScores() {
    setState(() => _scores = DemoAccounts.scores(_index));
  }

  Future<AcademicCreditSummary> _credits() async => AcademicCreditSummary(
    requirements: _scores.creditRequirements,
    secondary: _secondary,
  );

  @override
  Widget build(BuildContext context) {
    final term =
        widget.currentTerm ??
        widget.calendarContext?.term ??
        _schedule.currentTerm;
    final week =
        widget.currentWeek ??
        widget.calendarContext?.teachingWeek ??
        _schedule.currentWeek;
    return ArrangementPage(
      key: ValueKey(_index),
      page: widget.page,
      initialSection: widget.initialSection,
      initialToolView: widget.initialToolView,
      showPageTitle: widget.showPageTitle,
      adaptiveMobileNavigation: widget.adaptiveMobileNavigation,
      academicDirectory: widget.academicDirectory,
      businessSelected: widget.businessSelected,
      onAcademicBack: widget.onAcademicBack,
      academicBackLabel: widget.academicBackLabel,
      onToolsBack: widget.onToolsBack,
      onSectionChanged: widget.onSectionChanged,
      onToolViewChanged: widget.onToolViewChanged,
      studentId: _scores.studentId,
      snapshot: _schedule,
      calendarDate: widget.calendarDate,
      calendarContext:
          widget.calendarContext ??
          CalendarAcademicContext(term: term ?? '', teachingWeek: week),
      currentTerm: term,
      currentWeek: week,
      selectedScheduleTerm: widget.selectedScheduleTerm,
      onSelectedScheduleTermChanged: widget.onSelectedScheduleTermChanged,
      showAllViews: widget.showAllViews,
      initialFullSchedule: widget.initialFullSchedule,
      onScheduleViewChanged: widget.onScheduleViewChanged,
      showHours: widget.showHours,
      showCredit: widget.showCredit,
      showSmallClass: widget.showSmallClass,
      onShowHoursChanged: widget.onShowHoursChanged,
      onShowCreditChanged: widget.onShowCreditChanged,
      onShowSmallClassChanged: widget.onShowSmallClassChanged,
      onRequestArrangement: _refreshSchedule,
      onRequestSmallClassData: _refreshSchedule,
      examSynced: true,
      wechatExams: _wechatExams,
      onExamSourceChanged: (value) => setState(() => _wechatExams = value),
      initialExperiments: _experiments,
      onRequestExperiments: ({String? term}) async =>
          DemoAccounts.experiments(_index, term: term),
      scoreSnapshot: _scores,
      selectedScoreTerm: widget.selectedScoreTerm,
      onSelectedScoreTermChanged: widget.onSelectedScoreTermChanged,
      scoreDetailsFresh: true,
      onRequestScores: _refreshScores,
      onRequestScoreDetails: () async => _refreshScores(),
      curriculumSnapshot: _curriculum,
      curriculumSynced: true,
      onRequestCurriculum: () =>
          setState(() => _curriculum = DemoAccounts.curriculum(_index)),
      secondaryCredits: _secondary,
      loadAcademicCredits: _credits,
      wechatCredits: _wechatCredits,
      onCreditSourceChanged: (value) => setState(() => _wechatCredits = value),
      onRefreshCredits: () =>
          setState(() => _secondary = DemoAccounts.secondaryCredits(_index)),
      initialEmptyClassrooms: _rooms.catalog,
      onRequestEmptyClassrooms: _rooms.search,
      weixinEmptyClassroomClient: _rooms,
      wechatClassrooms: _wechatClassrooms,
      onClassroomSourceChanged: (value) =>
          setState(() => _wechatClassrooms = value),
      evaluationClient: _evaluation,
      evaluationStudentId: _scores.studentId,
      evaluationRevision: _evaluationRevision,
      onEvaluationSubmitted: () => setState(() => _evaluationRevision++),
    );
  }
}
