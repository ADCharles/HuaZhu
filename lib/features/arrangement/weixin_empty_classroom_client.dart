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

String buildingLabelOf(String building) =>
    RegExp(r'^\d+$').hasMatch(building) ? '$building栋' : building.trim();

abstract interface class WeixinEmptyClassroomClient {
  Future<WeixinEmptyClassroomOptions> loadOptions();
  Future<List<WeixinEmptyClassroomRecord>> query({
    required String term,
    required int week,
    required int day,
    required String classSpan,
  });
}
