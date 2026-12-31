import '../calendar/teaching_sections.dart';

class ExamFeed {
  const ExamFeed({this.rows = const [], this.terms = const {}, this.updatedAt});
  final List<ExamRecord> rows;
  final Set<String> terms;
  final DateTime? updatedAt;

  ExamFeed invalidate() => ExamFeed(rows: rows);

  Set<String> archivedBefore(String term) => {
    for (final t in terms)
      if (t.compareTo(term) < 0) t,
  };

  ExamFeed refresh(
    Iterable<ExamRecord> incoming,
    Set<String> read,
    DateTime now, {
    required bool complete,
  }) {
    final retained = rows
        .where((e) => !read.contains(e.term) || (terms.contains(e.term) && e.endedBy(now)))
        .toList();
    final positions = {for (var i = 0; i < retained.length; i++) retained[i].identity: i};
    for (final exam in incoming) {
      if (!read.contains(exam.term)) continue;
      final index = positions[exam.identity];
      if (index == null) {
        positions[exam.identity] = retained.length;
        retained.add(exam);
      } else if (retained[index].batch.isEmpty && exam.batch.isNotEmpty) {
        retained[index] = retained[index].withBatch(exam.batch);
      }
    }
    return ExamFeed(
      rows: retained,
      terms: {...terms, ...read},
      updatedAt: complete ? now : updatedAt,
    );
  }
}

class ExamSources {
  const ExamSources({
    this.wechat = false,
    this.official = const ExamFeed(),
    this.wx = const ExamFeed(),
  });
  final bool wechat;
  final ExamFeed official, wx;
  ExamFeed get active => wechat ? wx : official;
  String cacheKey(String studentId) =>
      'academic.exams|$studentId|${wechat ? 'wx' : 'official'}';

  ExamSources select(bool value) =>
      ExamSources(wechat: value, official: official, wx: wx);
  ExamSources update(ExamFeed value) => ExamSources(
    wechat: wechat,
    official: wechat ? official : value,
    wx: wechat ? value : wx,
  );
}

class ArrangementSnapshot {
  const ArrangementSnapshot({
    this.schedules = const <ScheduleRecord>[],
    this.exams = const <ExamRecord>[],
    this.examSources,
    this.retakeTerms = const {},
    this.retakesConfirmed = false,
    this.officialSchedule = false,
    this.registrations = const <RegistrationRecord>[],
    this.currentTerm,
    this.currentWeek,
  });

  final List<ScheduleRecord> schedules;
  final List<ExamRecord> exams;
  final ExamSources? examSources;
  final Set<String> retakeTerms;
  final bool retakesConfirmed;
  final bool officialSchedule;
  final List<RegistrationRecord> registrations;
  final String? currentTerm;
  final int? currentWeek;

  ArrangementSnapshot selectExams(ExamSources sources) => copyWith(
    examSources: sources,
    exams: [
      ...sources.active.rows,
      ...exams.where((e) => e.type == ExamArrangementType.retake),
    ],
  );

  ArrangementSnapshot copyWith({
    List<ScheduleRecord>? schedules,
    List<ExamRecord>? exams,
    ExamSources? examSources,
    Set<String>? retakeTerms,
    bool? retakesConfirmed,
    bool? officialSchedule,
    List<RegistrationRecord>? registrations,
    String? currentTerm,
    int? currentWeek,
  }) {
    return ArrangementSnapshot(
      schedules: schedules ?? this.schedules,
      exams: exams ?? this.exams,
      examSources: examSources ?? this.examSources,
      retakeTerms: retakeTerms ?? this.retakeTerms,
      retakesConfirmed: retakesConfirmed ?? this.retakesConfirmed,
      officialSchedule: officialSchedule ?? this.officialSchedule,
      registrations: registrations ?? this.registrations,
      currentTerm: currentTerm ?? this.currentTerm,
      currentWeek: currentWeek ?? this.currentWeek,
    );
  }

  List<String> get scheduleTerms =>
      _uniqueSorted(schedules.map((record) => record.term));

  List<String> get examTerms =>
      _uniqueSorted(exams.map((record) => record.term));

  List<String> get registrationTerms =>
      _uniqueSorted(registrations.map((record) => record.term));

  List<int> weeksFor(String term) {
    final weeks = <int>{};
    for (final record in schedules.where((item) => item.term == term)) {
      weeks.addAll(record.weeks);
    }
    if (currentWeek != null) weeks.add(currentWeek!);
    return weeks.toList()..sort();
  }

  static List<String> _uniqueSorted(Iterable<String> values) {
    final result = values
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList();
    result.sort((left, right) => right.compareTo(left));
    return result;
  }
}

enum ArrangementSection { courses, exams, retakes, experiments }

extension ArrangementSectionDetails on ArrangementSection {
  String get title {
    switch (this) {
      case ArrangementSection.courses:
        return '课程表';
      case ArrangementSection.exams:
        return '考试安排';
      case ArrangementSection.retakes:
        return '补考安排';
      case ArrangementSection.experiments:
        return '实验安排';
    }
  }
}

class ScheduleRecord {
  const ScheduleRecord({
    required this.term,
    required this.weekday,
    required this.sectionStart,
    required this.sectionEnd,
    required this.courseName,
    this.courseCode = '',
    this.courseType = '',
    this.examType = '',
    this.teacher = '',
    this.classroom = '',
    this.weekRange = '',
    this.singleDouble = '',
    this.weeks = const <int>[],
    this.hours,
    this.credit,
    this.smallClassFull = '',
    this.smallClass = '',
    this.smallClassNumber = '',
    this.noScheduledTime = false,
  });

  final String term;
  final int weekday;
  final int sectionStart;
  final int sectionEnd;
  final String courseName;
  final String courseCode;
  final String courseType;
  final String examType;
  final String teacher;
  final String classroom;
  final String weekRange;
  final String singleDouble;
  final List<int> weeks;
  final double? hours;
  final double? credit;
  final String smallClassFull;
  final String smallClass;
  final String smallClassNumber;
  final bool noScheduledTime;

  String get sectionLabel => TeachingSections.label(sectionStart, sectionEnd);
  bool get needsSectionLabel =>
      TeachingSections.needsLabel(sectionStart, sectionEnd);

  bool occursInWeek(int? week) {
    if (week == null || weeks.isEmpty) return true;
    return weeks.contains(week);
  }

  String get compactWeekRange {
    if (weekRange.trim().isNotEmpty) return weekRange.trim();
    if (weeks.isEmpty) return '';
    final sorted = weeks.toSet().toList()..sort();
    final groups = <String>[];
    var start = sorted.first;
    var previous = start;
    for (final week in sorted.skip(1)) {
      if (week == previous + 1) {
        previous = week;
        continue;
      }
      groups.add(start == previous ? '$start' : '$start-$previous');
      start = previous = week;
    }
    groups.add(start == previous ? '$start' : '$start-$previous');
    return groups.join(',');
  }
}

class RegistrationRecord {
  const RegistrationRecord({
    required this.term,
    required this.courseCode,
    required this.courseName,
    required this.courseType,
    required this.examType,
    required this.hours,
    required this.credit,
    required this.teachingClass,
    required this.teacher,
    required this.smallClassFull,
    required this.smallClass,
    required this.smallClassNumber,
    required this.scheduleText,
  });

  final String term;
  final String courseCode;
  final String courseName;
  final String courseType;
  final String examType;
  final double hours;
  final double credit;
  final String teachingClass;
  final String teacher;
  final String smallClassFull;
  final String smallClass;
  final String smallClassNumber;
  final String scheduleText;
}

enum ExamArrangementType { regular, retake }

class ExamRecord {
  const ExamRecord({
    required this.term,
    required this.courseName,
    this.date = '',
    this.weekday = '',
    this.teachingClass = '',
    this.startTime = '',
    this.endTime = '',
    this.classroom = '',
    this.seatNumber = '',
    this.smallClassNumber = '',
    this.courseType = '',
    this.examWeek = '',
    this.batch = '',
    this.type = ExamArrangementType.regular,
  });

  final String term;
  final String courseName;
  final String date;
  final String weekday;
  final String teachingClass;
  final String startTime;
  final String endTime;
  final String classroom;
  final String seatNumber;
  final String smallClassNumber;
  final String courseType;
  final String examWeek;
  final String batch;
  final ExamArrangementType type;

  (String, String, String, String, String) get identity =>
      (term, courseName, teachingClass, date, startTime);

  ExamRecord withBatch(String value) => ExamRecord(
    term: term,
    courseName: courseName,
    date: date,
    weekday: weekday,
    teachingClass: teachingClass,
    startTime: startTime,
    endTime: endTime,
    classroom: classroom,
    seatNumber: seatNumber,
    smallClassNumber: smallClassNumber,
    courseType: courseType,
    examWeek: examWeek,
    batch: value,
    type: type,
  );

  bool endedBy(DateTime now) {
    final day = DateTime.tryParse(date);
    if (day == null) return false;
    final time = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(endTime);
    final end = DateTime.utc(
      day.year,
      day.month,
      day.day,
      time == null ? 24 : int.parse(time[1]!),
      time == null ? 0 : int.parse(time[2]!),
    ).subtract(const Duration(hours: 8));
    return !end.isAfter(now);
  }

  String get displayDate {
    final match = RegExp(
      r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})',
    ).firstMatch(date);
    if (match == null) return date;
    return '${match.group(2)}月${match.group(3)}日';
  }
}
