import 'package:html/parser.dart' as html_parser;

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';


class WeixinEmptyClassroomRecord {
  const WeixinEmptyClassroomRecord({
    required this.building,
    required this.roomNumber,
    required this.rawName,
    required this.type,
    required this.seats,
  });


  final String building;


  final String roomNumber;


  final String rawName;


  final String type;


  final int seats;


  String get buildingLabel => buildingLabelOf(building);


  String get displayName =>
      rawName.isEmpty ? buildingLabel : '$buildingLabel · $rawName';
}

class WeixinEmptyClassroomOptions {
  const WeixinEmptyClassroomOptions({
    required this.terms,
    required this.weeks,
    required this.days,
    required this.classSpans,
    this.selectedTerm,
  });
  final List<String> terms;
  final List<int> weeks;
  final List<int> days;
  final List<String> classSpans;
  final String? selectedTerm;
}


String _normalizeBuilding(String building) {
  const aliases = {'南区图书馆': '南图'};
  final cleaned = building.trim();
  return aliases[cleaned] ?? cleaned;
}


String buildingLabelOf(String building) => RegExp(r'^\d+$').hasMatch(building)
    ? '$building栋'
    : _normalizeBuilding(building);


({String building, String roomNumber}) parseRoomName(String name) {
  final trimmed = name.trim();
  final dashIndex = trimmed.lastIndexOf('-');
  if (dashIndex > 0 && dashIndex < trimmed.length - 1) {
    return (
      building: _normalizeBuilding(trimmed.substring(0, dashIndex)),
      roomNumber: trimmed.substring(dashIndex + 1).trim(),
    );
  }
  final match = RegExp(r'^(.+?)(\d+)[^0-9]*$').firstMatch(trimmed);
  if (match != null && match.group(1)!.trim().length >= 2) {
    return (
      building: _normalizeBuilding(match.group(1)!),
      roomNumber: match.group(2)!,
    );
  }
  return (building: _normalizeBuilding(trimmed), roomNumber: '');
}

class WeixinEmptyClassroomClient {
  const WeixinEmptyClassroomClient(this.http, {this.studentId});
  final SchoolHttpClient http;
  final String? studentId;

  Future<WeixinEmptyClassroomOptions> loadOptions() => throw StateError('暂无本地数据');

  static WeixinEmptyClassroomOptions parseOptions(String source) => throw StateError('暂无本地数据');


  Future<List<WeixinEmptyClassroomRecord>> query({
    required String term,
    required int week,
    required int day,
    required String classSpan,
  }) => Future.value([]);

  static List<WeixinEmptyClassroomRecord> parse(String source) => [];
}
