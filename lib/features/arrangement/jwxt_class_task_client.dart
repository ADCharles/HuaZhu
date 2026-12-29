class ClassTaskRow {
  const ClassTaskRow({
    required this.term,
    required this.mergedClasses,
    required this.courseName,
    required this.credit,
    required this.courseNature,
    required this.examType,
    required this.elective,
    required this.teacher,
    required this.weekRange,
    required this.weekCount,
    required this.weeklyHours,
  });

  final String term;
  final String mergedClasses;
  final String courseName;
  final String credit;
  final String courseNature;
  final String examType;
  final String elective;
  final String teacher;
  final String weekRange;
  final String weekCount;
  final String weeklyHours;
}

class ClassTaskOption {
  const ClassTaskOption({required this.value, required this.label});
  final String value;
  final String label;
}

class ClassTaskOptions {
  const ClassTaskOptions({
    required this.terms,
    required this.departments,
    required this.grades,
    this.selectedTerm,
  });
  final List<ClassTaskOption> terms;
  final List<ClassTaskOption> departments;
  final List<ClassTaskOption> grades;
  final String? selectedTerm;
}
