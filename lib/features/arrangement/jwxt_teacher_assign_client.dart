class TeacherAssignRow {
  const TeacherAssignRow({
    required this.term,
    required this.mergedClasses,
    required this.teachingClassName,
    required this.courseName,
    required this.credit,
    required this.courseNature,
    required this.examType,
    required this.teacher,
    required this.weekRange,
    required this.weekCount,
    required this.weeklyHours,
    this.elective = '',
    this.lectureHours = '',
    this.labHours = '',
    this.computerHours = '',
    this.otherHours = '',
  });

  final String term;
  final String mergedClasses;
  final String teachingClassName;
  final String courseName;
  final String credit;
  final String courseNature;
  final String examType;
  final String teacher;
  final String weekRange;
  final String weekCount;
  final String weeklyHours;
  final String elective, lectureHours, labHours, computerHours, otherHours;
}

class TeacherAssignTerm {
  const TeacherAssignTerm({required this.value, required this.label});
  final String value;
  final String label;
}
