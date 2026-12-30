import 'dart:convert';

final class SmartWorkRules {
  const SmartWorkRules._(this._items);

  static const defaults = SmartWorkRules._({});
  static const honorPath = '/local/route1';
  static const awardPath = '/local/route2';
  static const competitionPath = '/local/route3';
  static const paths = {
    '我的荣誉': honorPath,
    '我的奖状': awardPath,
    '学科竞赛': competitionPath,
    '体育竞赛': competitionPath,
    '文艺竞赛': competitionPath,
    '我的处分': '/local/route4',
    '论文专著': '/local/route5',
    '文艺作品': '/local/route6',
    '专利发明': '/local/route7',
    '课题项目': '/local/route8',
    '媒体文章': '/local/route9',
    '技能证书': '/local/route10',
    '社会实践': '/local/route11',
    '社会工作': '/local/route12',
  };

  static const _queryBounds = {
    'page': (1, 10000),
    'rows': (1, 100),
    'total': (0, 1000000),
    'state': (-1, 4),
    'type': (1, 3),
    'othertype': (1, 3),
  };

  static const awardFields = {
    'awardname': ['荣誉名称', '获奖名称', '奖项名称', 'awardname', 'awardName', 'honorName', 'name', 'title'],
    'academicyear': ['学年', '学年学期', 'academicyear', 'xnxq', 'schoolYear', 'year'],
    'xm': ['姓名', '学生姓名', 'xm', 'studentName'],
    'awardyear': ['awardyear'],
    'awardmonth': ['awardmonth'],
    'issueDate': ['颁发日期', '获奖日期', '日期', 'issueDate', 'awardDate', 'createTime'],
    'downloadpath': ['downloadpath', 'downloadPath', 'pdfUrl', 'fileUrl'],
  };

  final Map<String, SmartWorkRule> _items;

  SmartWorkRule? operator [](String name) => _items[name];

  static SmartWorkRules parse(Object? raw) {
    if (raw == null || raw is Map && raw.isEmpty) return defaults;
    final entries = _object(raw, paths.keys);
    return SmartWorkRules._({
      for (final entry in entries.entries) entry.key: _parseItem(entry.key, entry.value),
    });
  }

  static SmartWorkRule _parseItem(String name, Object? raw) {
    final item = _object(raw, const {'path', 'query', 'listPath', 'fields'});
    final path = item.containsKey('path') ? item['path'] : paths[name];
    if (path is! String) throw const FormatException('智慧学工接口路径无效');
    final basePath = _readEndpoint(name, path);
    final query = <String, String>{};
    if (item.containsKey('query')) {
      final params = _object(item['query'], _queryBounds.keys);
      for (final entry in params.entries) {
        final (min, max) = _queryBounds[entry.key]!;
        final value = switch (entry.value) {
          int number => number,
          String text when text.length <= 7 => int.tryParse(text, radix: 10),
          _ => null,
        };
        if (value == null ||
            value < min ||
            value > max ||
            value.toString() != entry.value.toString()) {
          throw const FormatException('智慧学工查询参数无效');
        }
        query[entry.key] = value.toString();
      }
    }
    final listPaths = item.containsKey('listPath')
        ? _candidates(item['listPath'])
        : const <String>[];
    for (final candidate in listPaths) {
      const roots = {'data', 'result', 'payload', 'list', 'items', 'rows', 'records'};
      if (!roots.contains(candidate.split('.').first.toLowerCase())) {
        throw const FormatException('智慧学工列表路径无效');
      }
    }
    final fields = <String, SmartWorkField>{};
    if (item.containsKey('fields')) {
      final targets = switch (name) {
        '我的荣誉' => const {'荣誉名称', '等级', '审核状态'},
        '我的奖状' => awardFields.keys,
        '我的处分' => const {'处分种类', '原因', '处分日期', '状态', '解除日期'},
        '社会工作' => const {'工作名称', '任职时间', '工作单位', '审核状态'},
        _ => const {'项目名称', '学年', '日期', '等级', '审核状态'},
      };
      final mapping = _object(item['fields'], targets);
      for (final target in targets) {
        if (mapping.containsKey(target)) {
          fields[target] = _field(target, mapping[target]);
        }
      }
    }
    return SmartWorkRule._(path, basePath, query, listPaths, fields);
  }

  // 只扩展版本号、当前业务的资源名和列表动作，不能只凭 Get 前缀判定只读。
  static final _route = RegExp(
    r'^/local/route13(?:v[1-9][0-9]?/)?Student([A-Z][a-zA-Z]{1,40})(?:V[1-9][0-9]?)?/'
    r'([A-Z][a-zA-Z]{1,48})(?:V[1-9][0-9]?)?$',
  );
  static final _listAction = RegExp(
    r'^(?:(?:Get|Query)(?:My|Student)?(?:List|PageList|Page|Records|RecordList|Items)'
    r'(?:ByStudent)?|List(?:Mine|ByStudent)?)$',
  );

  static String _readEndpoint(String name, String path) {
    final original = paths[name]!;
    if (path == original) return original;
    final match = path.length <= 128 ? _route.firstMatch(path) : null;
    if (match == null) throw const FormatException('智慧学工接口路径无效');
    final controller = match[1]!;
    final action = match[2]!;
    final resources = switch (name) {
      '我的荣誉' || '我的奖状' => const ['Honor', 'Award', 'AwardCertificate', 'HonorCertificate'],
      '学科竞赛' => const ['Competition', 'DisciplineCompetition'],
      '体育竞赛' => const ['Competition', 'SportsCompetition'],
      '文艺竞赛' => const ['Competition', 'LiteraryCompetition'],
      _ => [original.split('/')[2].substring('Student'.length)],
    };
    for (final resource in resources) {
      if (controller != resource &&
          controller != '${resource}s' &&
          controller != '${resource}Record' &&
          controller != '${resource}Records') {
        continue;
      }
      if (!_listAction.hasMatch(action) &&
          !{
            'GetMy${resource}s',
            'Get${resource}List',
            'GetMy${resource}List',
            'Get${resource}PageList',
            'GetMy${resource}PageList',
            'Get${resource}ListByStudent',
          }.contains(action)) {
        break;
      }
      if (resource == 'Honor') return honorPath;
      if (resource == 'Award' || resource.endsWith('Certificate')) return awardPath;
      return original;
    }
    throw const FormatException('智慧学工接口与项目不匹配或不是只读列表');
  }

  static SmartWorkField _field(String target, Object? raw) {
    final config = raw is Map
        ? _object(raw, const {'paths', 'enum', 'format', 'optional'})
        : {'paths': raw};
    final file = target == 'downloadpath';
    final candidates = _candidates(config['paths'], file: file);
    final optional = config.containsKey('optional') ? config['optional'] : file;
    if (optional is! bool ||
        (config.containsKey('enum') && config.containsKey('format')) ||
        ((file || target == 'xm') &&
            (config.containsKey('enum') || config.containsKey('format')))) {
      throw const FormatException('智慧学工字段转换无效');
    }
    String? format;
    if (config.containsKey('format')) {
      const formats = {'date', 'dateTime', 'cnDate', 'yearMonth', 'year', 'month', 'day'};
      final value = config['format'];
      if (value is! String ||
          !formats.contains(value) ||
          target == 'awardyear' && value != 'year' ||
          target == 'awardmonth' && value != 'month') {
        throw const FormatException('智慧学工日期格式无效');
      }
      format = value;
    }
    final values = <String, String>{};
    if (config.containsKey('enum')) {
      final table = config['enum'];
      if (table is! Map || table.isEmpty || table.length > 32) {
        throw const FormatException('智慧学工枚举表无效');
      }
      for (final entry in table.entries) {
        final code = entry.key;
        final label = entry.value;
        if (code is! String ||
            !_enumCode.hasMatch(code) ||
            label is! String ||
            !_enumLabel.hasMatch(label) ||
            label.trim() != label ||
            _reserved.hasMatch(label)) {
          throw const FormatException('智慧学工枚举值无效');
        }
        values[code] = label;
      }
    }
    return SmartWorkField._(candidates, optional, format, values);
  }

  static final _enumCode = RegExp(r'^[\w\u4e00-\u9fff.-]{1,32}$');
  static final _enumLabel = RegExp(r'^[\w\u4e00-\u9fff .（）、·-]{1,48}$');

  static Map<String, Object?> _object(Object? raw, Iterable<String> keys) {
    if (raw is! Map ||
        raw.isEmpty ||
        raw.length > keys.length ||
        raw.keys.any((key) => key is! String || !keys.contains(key))) {
      throw const FormatException('智慧学工规则包含无效项目或字段');
    }
    return Map<String, Object?>.from(raw);
  }

  static final _identifier = RegExp(r'^[a-zA-Z\u4e00-\u9fff][a-zA-Z0-9_\u4e00-\u9fff]{0,47}$');
  static final _reserved = RegExp(
    r'token|password|passwd|cookie|authorization|credential|secret|javascript|'
    r'session|ticket|bearer|account|api_?key|private_?key|student_?id|user_?id|open_?id|'
    r'^(script|constructor|prototype|xh|uid|pwd|sfzhm?|headers?|errors?|exception|auth|login|username)$|'
    r'密码|令牌|账号|学号|凭据|身份证|密钥',
    caseSensitive: false,
  );
  static final _link = RegExp(r'url|href|link|path|地址|路径|链接', caseSensitive: false);

  static bool safeField(String name, {bool file = false}) =>
      _identifier.hasMatch(name) && !_reserved.hasMatch(name) && (file || !_link.hasMatch(name));

  static List<String> _candidates(Object? raw, {bool file = false}) {
    final inputs = raw is List ? raw : [raw];
    if (inputs.isEmpty || inputs.length > 6) {
      throw const FormatException('智慧学工候选路径数量无效');
    }
    final paths = <String>{};
    for (final value in inputs) {
      if (value is! String || value.length > 160 || !paths.add(value)) {
        throw const FormatException('智慧学工响应字段路径无效');
      }
      final parts = value.split('.');
      if (parts.length > 5 || !parts.every((key) => safeField(key, file: file))) {
        throw const FormatException('智慧学工响应字段路径无效');
      }
    }
    return List.unmodifiable(paths);
  }
}

Object? _lookup(Map<String, dynamic> object, String path) {
  Object? current = object;
  for (final key in path.split('.')) {
    if (current is! Map) return null;
    current = current[key];
  }
  return current;
}

final class SmartWorkRule {
  SmartWorkRule._(
    this.path,
    this.basePath,
    Map<String, String> query,
    this.listPaths,
    Map<String, SmartWorkField> fields,
  ) : query = Map.unmodifiable(query),
      fields = Map.unmodifiable(fields);

  final String path;
  final String basePath;
  final Map<String, String> query;
  final List<String> listPaths;
  final Map<String, SmartWorkField> fields;

  List<Object?>? findRows(Map<String, dynamic> payload) {
    for (final path in listPaths) {
      final rows = _lookup(payload, path);
      if (rows is List) return rows;
    }
    return null;
  }

  // 键顺序不影响规则，候选路径的先后顺序会影响实际选值。
  late final String cacheKey = jsonEncode([
    path,
    {for (final key in query.keys.toList()..sort()) key: query[key]},
    listPaths,
    {for (final field in fields.entries) field.key: field.value._signature},
  ]);
}

final class SmartWorkField {
  SmartWorkField._(this.paths, this.optional, this.format, Map<String, String> values)
    : values = Map.unmodifiable(values);

  final List<String> paths;
  final bool optional;
  final String? format;
  final Map<String, String> values;

  List<Object?> get _signature => [
    paths,
    optional,
    format,
    {for (final code in values.keys.toList()..sort()) code: values[code]},
  ];

  static final _unsafeText = RegExp(
    r'<[^>]*>|(?:javascript|data|https?|file):|(?:token|password|cookie|authorization)\s*[:=]|'
    r'\bbearer\s+\S+|[\x00-\x08\x0b\x0c\x0e-\x1f]',
    caseSensitive: false,
  );

  static bool safeText(String text) => !_unsafeText.hasMatch(text);

  String? read(Map<String, dynamic> item, {bool file = false}) {
    var malformed = false;
    for (final path in paths) {
      final value = _lookup(item, path);
      if (value == null) continue;
      if (value is Map || value is List) {
        malformed = true;
        continue;
      }
      final text = value.toString().trim();
      if (text.isEmpty) continue;
      if (text.length > 4096 || (!file && !safeText(text))) {
        throw const FormatException('智慧学工字段值无效');
      }
      if (format == null) return values[text] ?? text;
      if (_number.hasMatch(text)) {
        final part = int.tryParse(text);
        if (part != null && part > 0) {
          if (format == 'year' && text.length == 4) return text;
          if (text.length <= 2 &&
              (format == 'month' && part <= 12 || format == 'day' && part <= 31)) {
            return text.padLeft(2, '0');
          }
        }
      }
      final date = _schoolDate(text);
      if (date != null) return _formatDate(date);
      malformed = true;
    }
    if (malformed) throw const FormatException('智慧学工字段类型或日期无效');
    return null;
  }

  static final _number = RegExp(r'^\d{1,4}$');
  static final _epoch = RegExp(r'^(?:[0-9]{10}|[0-9]{13})$');
  static final _compact = RegExp(r'^[0-9]{8}$');
  static final _calendar = RegExp(
    r'^(\d{4})([-./])(\d{1,2})\2(\d{1,2})'
    r'(?:[ T](\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d{1,9})?)?'
    r'(Z|[+-](?:0\d|1[0-4]):?[0-5]\d)?)?$',
  );
  static final _chineseDate = RegExp(r'^(\d{4})年(\d{1,2})月(\d{1,2})日$');
  static const _schoolOffset = Duration(hours: 8);

  // 无时区的校历日期按原值处理，绝对时间统一换算成北京时间。
  static DateTime? _schoolDate(String text) {
    if (_epoch.hasMatch(text)) {
      final ms = int.parse(text) * (text.length == 10 ? 1000 : 1);
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).add(_schoolOffset);
    }
    if (_compact.hasMatch(text)) {
      text = '${text.substring(0, 4)}-${text.substring(4, 6)}-${text.substring(6)}';
    }
    final chinese = _chineseDate.firstMatch(text);
    if (chinese != null) text = [chinese[1], chinese[2], chinese[3]].join('-');
    final match = _calendar.firstMatch(text);
    if (match == null) return null;
    int part(int index) => int.parse(match[index] ?? '0');
    final date = DateTime.utc(part(1), part(3), part(4), part(5), part(6), part(7));
    if (date.year != part(1) ||
        date.month != part(3) ||
        date.day != part(4) ||
        date.hour != part(5) ||
        date.minute != part(6) ||
        date.second != part(7)) {
      return null;
    }
    final zone = match[8];
    if (zone == null) return date;
    if (zone == 'Z') return date.add(_schoolOffset);
    final offset = zone.substring(1).replaceAll(':', '');
    final minutes = int.parse(offset.substring(0, 2)) * 60 + int.parse(offset.substring(2));
    if (minutes > 14 * 60) return null;
    return date
        .add(_schoolOffset)
        .subtract(Duration(minutes: zone.startsWith('-') ? -minutes : minutes));
  }

  String _formatDate(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    final year = date.year.toString().padLeft(4, '0');
    final month = two(date.month);
    final day = two(date.day);
    final ymd = '$year-$month-$day';
    return switch (format) {
      'year' => year,
      'month' => month,
      'day' => day,
      'yearMonth' => '$year-$month',
      'cnDate' => '$year年${date.month}月${date.day}日',
      'dateTime' => '$ymd ${two(date.hour)}:${two(date.minute)}:${two(date.second)}',
      _ => ymd,
    };
  }
}
