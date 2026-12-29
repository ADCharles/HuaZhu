import '../calendar/teaching_sections.dart';
import 'arrangement_models.dart';
import 'empty_classroom_client.dart';
import 'weixin_empty_classroom_client.dart';

class LocalClassrooms implements WeixinEmptyClassroomClient {
  LocalClassrooms(this._snapshot);

  final ArrangementSnapshot _snapshot;
  static const _spans = ['1,2', '3,4', '5,6', '7,8', '9,10', '11,12'];
  late final _rooms = <String, EmptyClassroomRecord>{
    for (final name in {
      for (final row in _snapshot.schedules) row.classroom,
      for (final exam in _snapshot.exams) exam.classroom,
    })
      if (name.isNotEmpty) name: _room(name),
  };

  EmptyClassroomRecord _room(String name) {
    final parts = name.split('-');
    final building = parts.length > 1 ? parts.first : '教学楼';
    final room = parts.last;
    final seats = (int.tryParse(room) ?? 0).isEven ? 80 : 60;
    return EmptyClassroomRecord(
      building,
      room,
      '主校区',
      '多媒体教室',
      '$seats',
      '${seats ~/ 2}',
    );
  }

  late final catalog = _catalog(_snapshot.currentTerm, const []);

  EmptyClassroomCatalog _catalog(
    String? term,
    List<EmptyClassroomRecord> records,
  ) => EmptyClassroomCatalog(
    terms: _snapshot.scheduleTerms,
    selectedTerm: term,
    buildings: _rooms.values.map((room) => room.building).toSet().toList(),
    weeks: [for (var week = 1; week <= 24; week++) week],
    days: [for (var day = 1; day <= 7; day++) day],
    firstClasses: [for (var i = 1; i <= 12; i++) i],
    lastClasses: [for (var i = 1; i <= 12; i++) i],
    records: records,
  );

  Iterable<EmptyClassroomRecord> _free(EmptyClassroomQuery filter) {
    bool overlaps(int start, int end) =>
        start <= filter.lastClass && end >= filter.firstClass;
    final busy = {
      for (final row in _snapshot.schedules)
        if (row.term == filter.term &&
            row.weekday == filter.day &&
            row.occursInWeek(filter.week) &&
            overlaps(row.sectionStart, row.sectionEnd))
          row.classroom,
    };
    for (final exam in _snapshot.exams) {
      if (exam.term != filter.term ||
          DateTime.tryParse(exam.date)?.weekday != filter.day ||
          exam.examWeek != '第${filter.week}周' &&
              exam.examWeek != '${filter.week}') {
        continue;
      }
      final period = TeachingSections.forExam(
        date: exam.date,
        startTime: exam.startTime,
        endTime: exam.endTime,
        classroom: exam.classroom,
      );
      if (overlaps(period.start, period.end)) busy.add(exam.classroom);
    }
    return _rooms.entries
        .where(
          (entry) =>
              !busy.contains(entry.key) &&
              (filter.building.isEmpty ||
                  entry.value.building == filter.building),
        )
        .map((entry) => entry.value);
  }

  Future<EmptyClassroomCatalog> search(EmptyClassroomQuery filter) async =>
      _catalog(filter.term, _free(filter).toList());

  @override
  Future<WeixinEmptyClassroomOptions> loadOptions() async =>
      WeixinEmptyClassroomOptions(
        terms: catalog.terms,
        selectedTerm: catalog.selectedTerm,
        weeks: catalog.weeks,
        days: catalog.days,
        classSpans: _spans,
      );

  @override
  Future<List<WeixinEmptyClassroomRecord>> query({
    required String term,
    required int week,
    required int day,
    required String classSpan,
  }) async {
    final slot = _spans.indexOf(classSpan);
    if (slot < 0) throw ArgumentError.value(classSpan, 'classSpan');
    final rooms = _free(
      EmptyClassroomQuery(
        term: term,
        week: week,
        day: day,
        firstClass: 2 * slot + 1,
        lastClass: 2 * slot + 2,
        building: '',
      ),
    );
    return [
      for (final room in rooms)
        WeixinEmptyClassroomRecord(
          building: room.building,
          roomNumber: room.room,
          rawName: room.room,
          type: room.type,
          seats: int.parse(room.seats),
        ),
    ];
  }
}
