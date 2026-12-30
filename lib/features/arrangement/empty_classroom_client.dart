import 'package:html/parser.dart' as html_parser;

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';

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

class EmptyClassroomClient {
  EmptyClassroomClient(this.http);
  final SchoolHttpClient http;
  final _options = <String, ({EmptyClassroomCatalog value, DateTime at, int revision})>{};
  final _generations = <String, int>{};

  void clearAccount(String studentId) {}

  EmptyClassroomCatalog? cachedOptions(String studentId) => null;

  Future<EmptyClassroomCatalog> load(
    String studentId, [
    EmptyClassroomQuery? query,
  ]) => throw StateError('暂无本地数据');

  static EmptyClassroomCatalog parse(String source) => throw StateError('暂无本地数据');
}
