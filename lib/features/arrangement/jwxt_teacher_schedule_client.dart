class TeacherScheduleEntry {
  const TeacherScheduleEntry({
    required this.period,
    required this.weekday,
    required this.lines,
  });

  final String period;

  final int weekday;

  final List<String> lines;
}

class TeacherScheduleTermOption {
  const TeacherScheduleTermOption({required this.value, required this.label});
  final String value;
  final String label;
}

class TeacherScheduleCatalog {
  const TeacherScheduleCatalog({
    required this.terms,
    this.selectedTerm,
    this.departments = const [],
    this.teachers = const [],
    this.selectedDepartment,
    this.entries = const <TeacherScheduleEntry>[],
  });

  final List<TeacherScheduleTermOption> terms;
  final String? selectedTerm;
  final List<TeacherScheduleTermOption> departments, teachers;
  final String? selectedDepartment;

  final List<TeacherScheduleEntry> entries;

  bool get hasData => entries.isNotEmpty;
}
