import 'dart:convert';
import 'dart:typed_data';

import 'arrangement_models.dart';
import 'jwxt_class_task_client.dart';
import 'jwxt_student_workbook_client.dart';
import 'jwxt_teacher_assign_client.dart';
import 'jwxt_teacher_schedule_client.dart';
import 'score_models.dart';

class LocalAcademicData {
  LocalAcademicData(this.snapshot, this.scores);

  final ArrangementSnapshot snapshot;
  final ScoreSnapshot scores;

  List<String> get _terms => snapshot.scheduleTerms;
  String get _class => scores.className;
  String get _grade => RegExp(r'\d{4}').firstMatch(_class)?.group(0) ?? '全部年级';
  String get _department {
    final name = _class.split(RegExp(r'\d')).first;
    return name.isEmpty ? '全部院系' : name;
  }

  Future<TeacherScheduleCatalog> teacherOptions() async =>
      TeacherScheduleCatalog(
        terms: [
          for (final term in _terms)
            TeacherScheduleTermOption(value: term, label: term),
        ],
        selectedTerm: snapshot.currentTerm ?? _terms.firstOrNull,
        departments: [
          TeacherScheduleTermOption(value: _department, label: _department),
        ],
        selectedDepartment: _department,
        teachers: _teachers,
      );

  List<TeacherScheduleTermOption> get _teachers => [
    for (final teacher in snapshot.schedules.map((s) => s.teacher).toSet())
      if (teacher.isNotEmpty)
        TeacherScheduleTermOption(value: teacher, label: teacher),
  ];

  Future<List<TeacherScheduleTermOption>> teachers(String? department) async =>
      department == null || department == _department ? _teachers : const [];

  Future<List<TeacherAssignTerm>> assignmentTerms() async => [
    for (final term in _terms) TeacherAssignTerm(value: term, label: term),
  ];

  Future<ClassTaskOptions> classOptions() async => ClassTaskOptions(
    terms: [
      for (final term in _terms) ClassTaskOption(value: term, label: term),
    ],
    selectedTerm: snapshot.currentTerm ?? _terms.firstOrNull,
    departments: [ClassTaskOption(value: _department, label: _department)],
    grades: [ClassTaskOption(value: _grade, label: '$_grade 级')],
  );

  String _classFor(ScheduleRecord row) =>
      row.smallClassFull.isNotEmpty ? row.smallClassFull : _class;

  Future<List<ClassTaskOption>> classes({
    required String term,
    required String department,
    required String grade,
  }) async {
    if (department != _department || grade != _grade) return const [];
    final classes = snapshot.schedules
        .where((row) => row.term == term)
        .map(_classFor)
        .toSet();
    return [
      for (final label in classes) ClassTaskOption(value: label, label: label),
    ];
  }

  Future<List<ScheduleRecord>> schedule({
    required String term,
    String? teacherId,
    String? classId,
  }) async => [
    for (final row in snapshot.schedules)
      if (row.term == term &&
          !row.noScheduledTime &&
          (teacherId == null || row.teacher == teacherId) &&
          (classId == null || _classFor(row) == classId))
        row,
  ]..sort((a, b) => a.weekday.compareTo(b.weekday));

  Future<List<TeacherAssignRow>> assignments({
    required String term,
    required String teacherName,
  }) async {
    final classes = <(String, String, String), List<ScheduleRecord>>{};
    for (final row in snapshot.schedules) {
      if (row.term == term &&
          row.teacher.toLowerCase().contains(teacherName.toLowerCase())) {
        (classes[(row.teacher, row.courseCode, _classFor(row))] ??= []).add(
          row,
        );
      }
    }
    return [for (final rows in classes.values) _assignment(rows)];
  }

  TeacherAssignRow _assignment(List<ScheduleRecord> rows) {
    final first = rows.first;
    final weeks = rows.expand((row) => row.weeks).toSet();
    final hours = rows.fold<int>(
      0,
      (total, row) => total + row.sectionEnd - row.sectionStart + 1,
    );
    return TeacherAssignRow(
      term: first.term,
      teacher: first.teacher,
      mergedClasses: _classFor(first),
      teachingClassName: first.smallClass,
      courseName: first.courseName,
      credit: first.credit?.toString() ?? '—',
      courseNature: first.courseType,
      examType: first.examType,
      elective: first.courseType,
      weekRange: first.compactWeekRange,
      weekCount: '${weeks.length}',
      weeklyHours: '$hours',
      lectureHours: first.hours?.toStringAsFixed(0) ?? '—',
      labHours: '0',
      computerHours: '0',
      otherHours: '0',
    );
  }

  Future<List<Map<String, dynamic>>> details(
    ScheduleRecord row,
    String classId,
  ) async {
    if (_classFor(row) != classId || !snapshot.schedules.contains(row)) {
      return const [];
    }
    return [
      {
        'student': scores.studentName,
        'number': scores.studentId,
        'course': row.courseName,
        'type': row.courseType,
        'teacher': row.teacher,
        'room': row.classroom,
        'weeks': row.compactWeekRange,
        'sections': row.sectionLabel,
        'group': classId,
        'status': row.smallClass,
      },
    ];
  }

  static const _chapters = {
    '课程考核': '课程总评由平时成绩和期末成绩组成，各项成绩及权重可在成绩详情中查看。',
    '实验课准备': '课前阅读实验任务，确认分组、地点和设备清单。实验结束后整理原始记录，按小组分工归还器材。',
    '自习教室使用': '自习前请核对教室的空闲节次。下一个时段有教学安排时，请提前整理好个人物品，给上课的同学留出准备时间。',
  };

  Future<List<StudentWorkbookItem>> workbooks() async => [
    for (final (index, title) in _chapters.keys.indexed)
      StudentWorkbookItem(
        serial: '${index + 1}',
        name: title,
        relativePath: '学生手册-$title.txt',
      ),
  ];

  Uint8List workbook(StudentWorkbookItem item) {
    final content = _chapters[item.name];
    if (content == null) throw StateError('未找到手册内容');
    return utf8.encode('学生手册 · ${item.name}\n\n$content\n');
  }
}
