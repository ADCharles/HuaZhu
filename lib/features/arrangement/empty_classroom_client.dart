class EmptyClassroomQuery {
  const EmptyClassroomQuery({
    required this.term,
    required this.week,
    required this.day,
    required this.firstClass,
    required this.lastClass,
    required this.building,
  });
  final String term;
  final int week;
  final int day;
  final int firstClass;
  final int lastClass;
  final String building;
}

class EmptyClassroomRecord {
  const EmptyClassroomRecord(
    this.building,
    this.room,
    this.campus,
    this.type,
    this.seats,
    this.examSeats,
  );
  final String building;
  final String room;
  final String campus;
  final String type;
  final String seats;
  final String examSeats;
}

class EmptyClassroomCatalog {
  const EmptyClassroomCatalog({
    required this.terms,
    required this.buildings,
    required this.records,
    this.selectedTerm,
    this.weeks = const [],
    this.days = const [],
    this.firstClasses = const [],
    this.lastClasses = const [],
    this.needsRefresh = false,
  });
  final List<String> terms;
  final List<String> buildings;
  final List<EmptyClassroomRecord> records;
  final String? selectedTerm;
  final List<int> weeks;
  final List<int> days;
  final List<int> firstClasses;
  final List<int> lastClasses;
  final bool needsRefresh;
}
