final class BusinessRoutes {
  const BusinessRoutes._(this._routes);
  static const defaults = BusinessRoutes._({});
  static const _readers = {
    'jwxtScores',
    'jwxtScoreDetails',
    'jwxtCurriculumPage',
    'jwxtCurriculumData',
    'jwxtTerms',
    'jwxtRegistrations',
    'jwxtExaminationTerms',
    'jwxtExperiments',
    'jwxtExaminationPage',
    'jwxtExaminations',
    'jwxtRetakes',
    'jwxtStudentCalendar',
    'jwxtTeacherSchedulePage',
    'jwxtTeacherScheduleData',
    'jwxtTeacherList',
    'jwxtTeacherListByDepartment',
    'jwxtClassTaskPage',
    'jwxtClassTaskClasses',
    'jwxtClassTaskData',
    'mobileNoticeList',
    'mobileNoticeTypeList',
    'mobileNoticeDetail',
    'portalNoticeApi',
    'schoolCalendarIndex',
  };
  final Map<String, ({String? path, Map<String, String> keys})> _routes;

  factory BusinessRoutes.parse(Object? json) {
    if (json == null) return defaults;
    const error = FormatException('读取路径无效');
    if (json is! Map) throw error;
    final segment = RegExp(r'^[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*$');
    final field = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$');
    final routes = <String, ({String? path, Map<String, String> keys})>{};
    for (final entry in json.entries) {
      final value = entry.value;
      if (!_readers.contains(entry.key) ||
          value is! Map ||
          value.isEmpty ||
          value.keys.any((k) => k != 'path' && k != 'queryKeys'))
        throw error;
      final path = value['path'];
      if (value.containsKey('path') &&
          (path is! String ||
              path.length > 240 ||
              !path.startsWith('/') ||
              !path.substring(1).split('/').every(segment.hasMatch)))
        throw error;
      final keys = <String, String>{};
      if (value.containsKey('queryKeys')) {
        final aliases = value['queryKeys'];
        if (aliases is! Map || aliases.isEmpty || aliases.length > 32)
          throw error;
        for (final alias in aliases.entries) {
          if (alias.key is! String ||
              alias.value is! String ||
              !field.hasMatch(alias.key) ||
              !field.hasMatch(alias.value) ||
              keys.containsValue(alias.value))
            throw error;
          keys[alias.key] = alias.value;
        }
      }
      routes[entry.key] = (path: path as String?, keys: keys);
    }
    return BusinessRoutes._(routes);
  }

  Uri apply(String reader, Uri original) {
    final rule = _routes[reader];
    if (rule == null) return original;
    if (rule.keys.isEmpty || !original.hasQuery)
      return original.replace(path: rule.path);
    final result = <String, List<String>>{};
    for (final pair in original.queryParametersAll.entries) {
      final key = rule.keys[pair.key] ?? pair.key;
      if (result.containsKey(key)) return original;
      result[key] = pair.value;
    }
    return original.replace(path: rule.path, queryParameters: result);
  }
}
