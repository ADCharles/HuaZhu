import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../settings/settings_models.dart';
import 'calendar_models.dart';
import 'calendar_cache_window.dart';

class CalendarResultCache {
  CalendarResultCache({
    this.days = 5,
    this.persistent = true,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;
  final int days;
  final bool persistent;
  static final _sessionEntries = <String, Map<String, dynamic>>{};

  static final _revisions = <String, int>{};
  static int revision(String id) => _revisions[id] ?? 0;

  static final _freshnessRevisions = <String, int>{};
  static final _disabled = <String>{};
  static int freshnessRevision(String id) => _freshnessRevisions[id] ?? 0;
  static String _freshnessKey(String id) => 'ecjtu.calendar.freshness.$id';

  static void configureFreshness(String id, int minutes) {
    if (id.isEmpty) return;
    if (minutes > 0) {
      _disabled.remove(id);
      return;
    }
    if (!_disabled.add(id)) return;
    _freshnessRevisions[id] = freshnessRevision(id) + 1;
    for (final scope in _sessionEntries.keys) {
      if (scope != id && !scope.startsWith('$id|')) continue;
      for (final entry in _sessionEntries[scope]!.values.whereType<Map>()) {
        entry.remove('epoch');
      }
    }
    unawaited(_invalidateStoredFreshness(id, revision(id)).catchError((Object _) {}));
  }

  static Future<void> _invalidateStoredFreshness(String id, int version) async {
    final preferences = await SharedPreferences.getInstance();
    if (version != revision(id)) return;
    final key = _freshnessKey(id);
    await preferences.setInt(key, (preferences.getInt(key) ?? 0) + 1);
  }

  static String scopeFor(
    String id,
    String calendarUrl,
    AppSettings settings, {
    CalendarResultSource? source,
  }) {
    final config = jsonEncode([
      source?.name ?? settings.calendarSource.storageValue,
      calendarUrl.trim(),
      if (settings.customCalendarEnabled) ...[
        settings.customCalendarMode.name,
        settings.customCalendarFormat.name,
        settings.customCalendarUrl.trim(),
      ],
    ]);
    return '$id|v2|${base64Url.encode(utf8.encode(config))}';
  }

  static void clearSession() {
    _sessionEntries.clear();
    _freshnessRevisions.clear();
    _disabled.clear();
    _pending.clear();
  }

  static Future<void> clearAccount(String studentId) async {
    final id = studentId.trim();
    if (id.isEmpty) return;
    _revisions[id] = revision(id) + 1;
    _disabled.remove(id);
    final prefix = '$id|';
    _sessionEntries.removeWhere((scope, _) => scope == id || scope.startsWith(prefix));
    await removeStoredDays(id, clearFreshness: true);
  }

  static Future<void> removeStoredDays(String id, {bool clearFreshness = false}) async {
    if (id.isEmpty) return;
    final preferences = await SharedPreferences.getInstance();
    final prefix = _key('$id|');
    for (final key in preferences.getKeys().where(
      (k) => k == _key(id) || k.startsWith(prefix) ||
          (clearFreshness && k == _freshnessKey(id)),
    )) {
      await preferences.remove(key);
    }
  }

  final DateTime Function() now;

  static String _key(String scope) => 'ecjtu.calendar.days.$scope';
  static Map<String, dynamic> encode(CalendarReadResult r) => {
    'date': r.date,
    'source': r.source.name,
    'term': r.term,
    'teachingWeek': r.teachingWeek,
    'weekday': r.weekday,
    'weekStart': r.weekStart,
    'courses': [
      for (final c in r.courses)
        {
          'courseName': c.courseName,
          'weekday': c.weekday,
          'sectionStart': c.sectionStart,
          'sectionEnd': c.sectionEnd,
          'teacher': c.teacher,
          'classroom': c.classroom,
          'weekRange': c.weekRange,
          'courseType': c.courseType,
          'teachingClass': c.teachingClass,
          'pkType': c.pkType,
          'weeks': c.weeks,
          'eventStart': c.eventStart,
          'eventEnd': c.eventEnd,
          'allDay': c.allDay,
          'personal': c.personal,
        },
    ],
  };
  static CalendarReadResult decode(Map<String, dynamic> m) =>
      CalendarReadResult(
        date: m['date'] as String,
        source: CalendarResultSource.values.byName(m['source'] as String),
        term: m['term'] as String?,
        teachingWeek: m['teachingWeek'] as int?,
        weekday: m['weekday'] as int?,
        weekStart: m['weekStart'] as String?,
        courses: [
          for (final c in m['courses'] as List)
            CalendarCourse(
              courseName: c['courseName'],
              weekday: c['weekday'],
              sectionStart: c['sectionStart'],
              sectionEnd: c['sectionEnd'],
              teacher: c['teacher'],
              classroom: c['classroom'],
              weekRange: c['weekRange'],
              courseType: c['courseType'],
              teachingClass: c['teachingClass'],
              pkType: c['pkType'],
              weeks: List<int>.from(c['weeks']),
              eventStart: c['eventStart'] as String? ?? '',
              eventEnd: c['eventEnd'] as String? ?? '',
              allDay: c['allDay'] == true,
              personal: c['personal'] == true,
            ),
        ],
      );
  static final _pending = <String, Future<void>>{};

  Future<void> _save(
    SharedPreferences preferences,
    String scope,
    Map<String, dynamic> entries,
  ) {
    final key = _key(scope);
    return _pending.putIfAbsent(scope, () => Future<void>.microtask(() async {
      _pending.remove(scope);
      if (!identical(_sessionEntries[scope], entries)) return;
      if (!persistent || entries.isEmpty) {
        if (preferences.containsKey(key)) await preferences.remove(key);
      } else {
        final encoded = jsonEncode(entries);
        if (preferences.getString(key) != encoded) {
          await preferences.setString(key, encoded);
        }
      }
    }));
  }

  bool _allowed(String date, DateTime today) {
    final day = DateTime.tryParse(date);
    return day != null && CalendarCacheWindow.contains(day, days: days, today: today);
  }

  Future<Map<String, dynamic>> _entries(
    String scope, {
    CalendarReadResult? update,
    DateTime? savedAt,
    bool reusable = true,
  }) async {
    final id = scope.split('|').first;
    final version = revision(id);
    final freshness = freshnessRevision(id);
    final preferences = await SharedPreferences.getInstance();
    if (version != revision(id)) return {};
    final epoch = preferences.getInt(_freshnessKey(id)) ?? 0;
    final key = _key(scope);
    final entries = _sessionEntries.putIfAbsent(scope, () {
      if (!persistent) return {};
      try {
        return Map<String, dynamic>.from(jsonDecode(preferences.getString(key) ?? '{}'));
      } catch (_) {
        return {};
      }
    });
    final today = now();
    final cutoff = today.subtract(const Duration(days: 30));
    final before = entries.length;
    entries.removeWhere((date, value) {
      if (value is! Map || !_allowed(date, today)) return true;
      // 离线保留期按保存时间计算，在线复用另按账号校验。
      if (value['epoch'] != epoch) value.remove('epoch');
      final stamp = DateTime.tryParse('${value['savedAt']}');
      return stamp == null || stamp.isBefore(cutoff) || stamp.isAfter(today);
    });
    var changed = before != entries.length;
    if (update != null && _allowed(update.date, today)) {
      changed = true;
      entries[update.date] = {
        'savedAt': (savedAt ?? today).toIso8601String(),
        if (reusable && !_disabled.contains(id) && freshness == freshnessRevision(id))
          'epoch': epoch,
        'result': encode(update),
      };
    }
    if (changed || (!persistent && preferences.containsKey(key))) {
      await _save(preferences, scope, entries);
    }
    return version == revision(id) ? entries : {};
  }

  static CalendarReadResult? _decodeDay(String date, dynamic entry) {
    try {
      if (entry == null) return null;
      final result = decode(Map<String, dynamic>.from(entry['result']));
      return result.date == date ? result : null;
    } catch (_) {
      return null;
    }
  }

  ({CalendarReadResult result, DateTime at})? freshSession(
    String scope, String date, Duration maxAge,
  ) {
    if (maxAge <= Duration.zero || _disabled.contains(scope.split('|').first)) return null;
    final entry = _sessionEntries[scope]?[date];
    if (entry is! Map || entry['epoch'] == null) return null;
    final stamp = DateTime.tryParse('${entry['savedAt']}');
    final current = now();
    if (stamp == null || !_allowed(date, current) || stamp.isAfter(current) ||
        current.difference(stamp) >= maxAge) return null;
    final result = _decodeDay(date, entry);
    return result != null && result.reusableFor(date) ? (result: result, at: stamp) : null;
  }

  Future<({CalendarReadResult result, DateTime savedAt, DateTime? fetchedAt})?> readEntry(
    String scope,
    String date,
  ) async {
    if (!_allowed(date, now()) && !_sessionEntries.containsKey(scope)) return null;
    try {
      final id = scope.split('|').first;
      final freshness = freshnessRevision(id);
      final entry = (await _entries(scope))[date];
      final result = _decodeDay(date, entry);
      if (result == null || !_allowed(date, now())) return null;
      final savedAt = DateTime.parse(entry['savedAt']);
      return (
        result: result,
        savedAt: savedAt,
        fetchedAt: entry['epoch'] != null && !_disabled.contains(id) &&
                freshness == freshnessRevision(id)
            ? savedAt
            : null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<CalendarReadResult?> read(String scope, String date) async =>
      (await readEntry(scope, date))?.result;

  Future<Map<String, CalendarReadResult>> readMany(
    String scope,
    Iterable<String> dates, {
    Duration? maxAge,
  }) async {
    final id = scope.split('|').first;
    final revision = freshnessRevision(id);
    final today = now();
    final requested = dates.where((date) => _allowed(date, today)).toSet();
    if (requested.isEmpty) return {};
    final entries = await _entries(scope);
    final current = now();
    CalendarReadResult checked(String date, CalendarReadResult result) {
      if (maxAge == null) return result;
      final entry = entries[date];
      final stamp = DateTime.tryParse('${entry['savedAt']}');
      final reusable = entry['epoch'] != null && !_disabled.contains(id) &&
          revision == freshnessRevision(id) && stamp != null &&
          !stamp.isAfter(current) && current.difference(stamp) < maxAge;
      return reusable ? result : result.copyWith(code: 'CACHED_EXPIRED');
    }
    return {
      for (final date in requested)
        if (_allowed(date, current))
          if (_decodeDay(date, entries[date]) case final result?) date: checked(date, result),
    };
  }

  Future<void> write(
    String scope,
    CalendarReadResult result, {
    DateTime? savedAt,
    bool reusable = true,
  }) async {
    if (!result.isSuccess || result.code != null || !_allowed(result.date, now())) return;
    await _entries(scope, update: result, savedAt: savedAt, reusable: reusable);
  }
}
