final class ArrangementRules {
  const ArrangementRules._(this._rules);

  static const defaults = ArrangementRules._({});
  final Map<String, ArrangementRule> _rules;

  ArrangementRule? operator [](String name) => _rules[name];

  static const _tables = {
    'exams': {
      'term',
      'courseName',
      'courseType',
      'teachingClass',
      'batch',
      'examWeek',
      'time',
      'classroom',
      'seatNumber',
      'smallClassNumber',
    },
    'retakes': {
      'term',
      'courseName',
      'courseType',
      'examWeek',
      'time',
      'classroom',
    },
    'registrations': {
      'term',
      'teachingClass',
      'courseName',
      'courseType',
      'examType',
      'hours',
      'credit',
      'scheduleText',
      'teacher',
      'smallClassFull',
      'smallClassNumber',
    },
  };

  static const _fields = {
    'classDetails': {
      'course',
      'courseRequire',
      'teacherName',
      'classRoom',
      'weekSpan',
      'classSpan',
      'parity',
      'xzbClassName',
      'studyFlagCaption',
    },
    'weixinCourses': {
      'course',
      'courseRequire',
      'checkType',
      'period',
      'creditHour',
    },
  };

  // 微信考试页的 u 和 span 各自从第 0 列开始计数。
  static const _wxGroups = [
    ['examWeek', 'time', 'classroom'],
    ['courseType', 'teachingClass', 'batch'],
  ];

  static ArrangementRules parse(Object? raw) {
    if (raw == null || raw is Map && raw.isEmpty) return defaults;
    final entries = _object(raw, {
      ..._tables.keys,
      ..._fields.keys,
      'weixinExams',
    });
    return ArrangementRules._(
      Map.unmodifiable({
        for (final entry in entries.entries)
          entry.key: _parseRule(entry.key, entry.value),
      }),
    );
  }

  static ArrangementRule _parseRule(String name, Object? raw) {
    final table = _tables[name];
    final wxExam = name == 'weixinExams';
    final item = _object(raw, {
      if (table != null) 'headers',
      if (table != null || wxExam) 'columns',
      if (_fields.containsKey(name)) 'fields',
      if (name == 'classDetails') 'listPath',
    });
    final keys =
        table ?? _fields[name] ?? _wxGroups.expand((group) => group).toSet();
    final names = <String, List<String>>{};
    final property = table == null ? 'fields' : 'headers';
    if (item.containsKey(property)) {
      for (final entry in _object(item[property], keys).entries) {
        names[entry.key] = _candidates(
          entry.value,
          header: table != null,
          nested: name == 'classDetails',
        );
      }
    }
    if (table != null) {
      final labels = <String, String>{};
      for (final key in table) {
        for (final label in [
          ...?names[key],
          ...ArrangementRule._labels[key]!,
        ]) {
          if (labels.putIfAbsent(label, () => key) != key) {
            throw const FormatException('教务列标题重复');
          }
        }
      }
    }
    final columns = <String, int>{};
    if (item.containsKey('columns')) {
      for (final entry in _object(item['columns'], keys).entries) {
        final index = entry.value;
        if (index is! int || index < 0 || index >= (wxExam ? 16 : 64)) {
          throw const FormatException('教务列序号无效');
        }
        columns[entry.key] = index;
      }
      if (wxExam) {
        for (final group in _wxGroups) {
          final indexes = {
            for (final (i, key) in group.indexed) columns[key] ?? i,
          };
          if (indexes.length != group.length) {
            throw const FormatException('微信考试列序号重复');
          }
        }
      } else if (columns.values.toSet().length != columns.length) {
        throw const FormatException('教务列序号重复');
      }
    }
    final paths = item.containsKey('listPath')
        ? _candidates(item['listPath'], nested: true)
        : const <String>[];
    return ArrangementRule._(
      Map.unmodifiable(names),
      Map.unmodifiable(columns),
      paths,
      table ?? const {},
    );
  }

  static Map<String, Object?> _object(Object? raw, Set<String> keys) {
    if (raw is! Map ||
        raw.isEmpty ||
        raw.length > keys.length ||
        raw.keys.any((key) => key is! String || !keys.contains(key))) {
      throw const FormatException('教务规则字段无效');
    }
    return Map<String, Object?>.from(raw);
  }

  static final _key = RegExp(
    r'^[A-Za-z\u4e00-\u9fff][A-Za-z0-9_\u4e00-\u9fff]{0,47}$',
  );
  static final _title = RegExp(
    r'^[A-Za-z0-9\u4e00-\u9fff][A-Za-z0-9\u4e00-\u9fff ()（）_-]{0,47}$',
  );
  static final _reserved = RegExp(
    r'password|token|cookie|authorization|credential|secret|script|prototype|'
    r'^(constructor|account|student_?(?:id|name)|user_?(?:id|name)|xh|uid|pwd|url|href|eval)$|'
    r'密码|令牌|账号|学号|学生姓名',
    caseSensitive: false,
  );

  static List<String> _candidates(
    Object? raw, {
    bool header = false,
    bool nested = false,
  }) {
    final items = raw is List ? raw : [raw];
    if (items.isEmpty || items.length > 6) {
      throw const FormatException('教务候选字段数量无效');
    }
    final result = <String>{};
    for (final value in items) {
      if (value is! String ||
          value.length > 160 ||
          value.trim() != value ||
          !result.add(value)) {
        throw const FormatException('教务候选字段无效');
      }
      final parts = value.split('.');
      if (parts.length > (nested ? 5 : 1) ||
          parts.any(
            (part) =>
                !(header ? _title : _key).hasMatch(part) ||
                _reserved.hasMatch(part),
          )) {
        throw const FormatException('教务字段路径无效');
      }
    }
    return List.unmodifiable(result);
  }
}

final class ArrangementRule {
  const ArrangementRule._(this._names, this.columns, this._paths, this._table);

  final Map<String, List<String>> _names;
  final Map<String, int> columns;
  final List<String> _paths;
  final Set<String> _table;

  static const _labels = {
    'term': ['学期', '学年学期'],
    'courseName': ['课程名称'],
    'courseType': ['课程要求', '课程性质', '课程类型'],
    'teachingClass': ['教学班', '教学班级', '教学班名称'],
    'examType': ['考核方式', '考试方式'],
    'hours': ['学时', '总学时'],
    'credit': ['学分'],
    'scheduleText': ['上课时间', '上课时间地点', '上课时间及地点'],
    'teacher': ['任课教师', '教师', '授课教师'],
    'smallClassFull': ['小班名称', '小班'],
    'smallClassNumber': ['小班序号', '小班号', '小班编号'],
    'batch': ['人数', '考试人数', '考试批次'],
    'examWeek': ['考试周次', '考试周', '补考周次', '补考周'],
    'time': ['考试时间', '补考时间', '考试日期', '补考日期'],
    'classroom': ['考试地点', '考试教室', '补考地点', '补考教室'],
    'seatNumber': ['座位号', '座位'],
  };

  Map<String, int>? header(List<String> cells) {
    final found = <String, int>{};
    for (final key in _table) {
      for (final name in [...?_names[key], ..._labels[key]!]) {
        final index = cells.indexOf(name);
        if (index >= 0) {
          found[key] = index;
          break;
        }
      }
    }
    if (found.length < 2 ||
        !found.containsKey('courseName') &&
            !found.containsKey('time') &&
            !found.containsKey('credit')) {
      return null;
    }
    final resolved = {...columns, ...found};
    if (resolved.values.toSet().length != resolved.length) {
      throw const FormatException('教务表头和列序号冲突');
    }
    return resolved;
  }

  static Object? _read(Map row, String path) {
    Object? value = row;
    for (final part in path.split('.')) {
      if (value is! Map) return null;
      value = value[part];
    }
    return value;
  }

  Object? field(Map row, String key) {
    for (final path in _names[key] ?? const <String>[]) {
      final value = _read(row, path);
      if (value is String && value.trim().isNotEmpty ||
          value is num && value.isFinite) {
        return value;
      }
    }
    return row[key];
  }

  List<Map<String, dynamic>> classDetails(Object? payload) {
    Object? rows = payload;
    if (payload is Map) {
      for (final path in _paths) {
        rows = _read(payload, path);
        if (rows is List) break;
      }
    }
    if (rows is! List) throw const FormatException('课表详情列表无效');
    return rows.map((row) {
      if (row is! Map<String, dynamic>) throw const FormatException('课表详情行无效');
      return <String, dynamic>{
        ...row,
        for (final key in _names.keys) key: ?field(row, key),
      };
    }).toList();
  }
}
