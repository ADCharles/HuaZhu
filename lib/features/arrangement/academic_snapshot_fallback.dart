import 'academic_snapshot_storage.dart';
import 'arrangement_models.dart';
import 'arrangement_snapshot_merge.dart';
import 'curriculum_models.dart';
import 'score_models.dart';

class AcademicSnapshotFallback {
  AcademicSnapshotBundle saved = const AcademicSnapshotBundle();

  ArrangementSnapshot preview(
    ArrangementSnapshot current, {
    required Set<String> fetched,
  }) => examPreview(current, fetched: fetched).copyWith(
    officialSchedule:
        fetched.contains('schedule') || current.schedules.isNotEmpty
        ? current.officialSchedule
        : saved.arrangement.officialSchedule,
    schedules: fetched.contains('schedule') || current.schedules.isNotEmpty
        ? current.schedules
        : saved.arrangement.schedules,
    registrations:
        fetched.contains('schedule') ||
            fetched.contains('scorePlanning') ||
            current.registrations.isNotEmpty
        ? current.registrations
        : saved.arrangement.registrations,
    currentTerm: current.currentTerm ?? saved.arrangement.currentTerm,
    currentWeek: current.currentWeek ?? saved.arrangement.currentWeek,
  );

  ArrangementSnapshot examPreview(
    ArrangementSnapshot current, {
    required Set<String> fetched,
  }) {
    final useExams = fetched.contains('exams') ||
        current.examSources != null ||
        current.exams.any((row) => row.type == ExamArrangementType.regular);
    final useRetakes = fetched.contains('retakes') ||
        current.retakesConfirmed ||
        current.retakeTerms.isNotEmpty ||
        current.exams.any((row) => row.type == ExamArrangementType.retake);
    if (useExams && useRetakes) return current;
    final exams = useExams ? current : saved.arrangement;
    final retakes = useRetakes ? current : saved.arrangement;
    return current.copyWith(
      examSources: exams.examSources,
      retakeTerms: retakes.retakeTerms,
      retakesConfirmed: retakes.retakesConfirmed,
      exams: [
        ...exams.exams.where((row) => row.type == ExamArrangementType.regular),
        ...retakes.exams.where((row) => row.type == ExamArrangementType.retake),
      ],
    );
  }

  ArrangementSnapshot schedulePreview(ArrangementSnapshot current) =>
      current.schedules.isNotEmpty
      ? current
      : current.copyWith(
          officialSchedule: saved.arrangement.officialSchedule,
          schedules: saved.arrangement.schedules,
          currentTerm: current.currentTerm ?? saved.arrangement.currentTerm,
          currentWeek: current.currentWeek ?? saved.arrangement.currentWeek,
        );

  ArrangementSnapshot withPlanningRegistrations(
    ArrangementSnapshot current,
    List<RegistrationRecord> incoming,
  ) => current.copyWith(
    registrations: arrangement(
      current,
      ArrangementSnapshot(registrations: incoming),
    ).registrations,
  );

  ArrangementSnapshot arrangement(
    ArrangementSnapshot current,
    ArrangementSnapshot incoming,
  ) => mergeArrangementSnapshots(
    mergeArrangementSnapshots(saved.arrangement, current),
    incoming,
  );

  ScoreSnapshot scores(
    ScoreSnapshot current,
    ScoreSnapshot incoming, {
    bool replaceRecords = false,
  }) => mergeScoreSnapshots(
    mergeScoreSnapshots(saved.scores, current),
    incoming,
    replaceRecords: replaceRecords,
  );

  CurriculumSnapshot curriculum(CurriculumSnapshot current) =>
      current.records.isNotEmpty ? current : saved.curriculum;

  AcademicSnapshotBundle forPersistence({
    required ArrangementSnapshot currentArrangement,
    required ScoreSnapshot currentScores,
    required CurriculumSnapshot currentCurriculum,
    required Set<String> fetched,
  }) => AcademicSnapshotBundle(
    arrangement: ArrangementSnapshot(
      officialSchedule: fetched.contains('schedule')
          ? currentArrangement.officialSchedule
          : saved.arrangement.officialSchedule,
      examSources: fetched.contains('exams')
          ? currentArrangement.examSources
          : saved.arrangement.examSources,
      retakeTerms: fetched.contains('retakes')
          ? currentArrangement.retakeTerms
          : saved.arrangement.retakeTerms,
      retakesConfirmed: fetched.contains('retakes')
          ? currentArrangement.retakesConfirmed
          : saved.arrangement.retakesConfirmed,
      schedules: fetched.contains('schedule')
          ? currentArrangement.schedules
          : saved.arrangement.schedules,
      registrations:
          fetched.contains('schedule') || fetched.contains('scorePlanning')
          ? currentArrangement.registrations
          : saved.arrangement.registrations,
      exams: [
        for (final type in ExamArrangementType.values)
          ...(fetched.contains(
                    type == ExamArrangementType.retake ? 'retakes' : 'exams',
                  )
                  ? currentArrangement.exams
                  : saved.arrangement.exams)
              .where((entry) => entry.type == type),
      ],
      currentTerm:
          currentArrangement.currentTerm ?? saved.arrangement.currentTerm,
      currentWeek:
          currentArrangement.currentWeek ?? saved.arrangement.currentWeek,
    ),
    scores: fetched.contains('scores') || fetched.contains('scoreDetails')
        ? currentScores
        : saved.scores,
    curriculum: fetched.contains('curriculum')
        ? currentCurriculum
        : saved.curriculum,
    updatedAt: DateTime.now(),
  );
}
