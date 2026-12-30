import 'arrangement_rules.dart';

final class ScoreRules {
  const ScoreRules._(this.summary, this.details, this.credits, this.secondary);

  final ScoreTable summary, details, credits, secondary;

  static const _course = {
    'term': ['学期', '学年学期'],
    'courseCode': ['课程代码', '课程编号', '课程号'],
    'courseName': ['课程名称', '课程名'],
    'courseType': ['课程要求', '课程性质', '课程类型'],
    'examType': ['考核方式', '考试方式'],
    'credit': ['学分', '课程学分'],
  };

  static const defaults = ScoreRules._(
    ScoreTable._({
      ..._course,
      'examScore': ['考试', '考试成绩', '正考成绩', '成绩'],
      'retestScore': ['重考', '重考成绩', '补考', '补考成绩'],
      'retakeScore': ['重修', '重修成绩'],
    }),
    ScoreTable._({
      ..._course,
      'selectionType': ['选课类型'],
      'usualScore': ['平时成绩', '平时分'],
      'usualWeight': ['平时成绩占比', '平时成绩比例', '平时占比'],
      'finalExamScore': ['期末成绩', '期末考试成绩', '卷面成绩'],
      'finalScore': ['总评成绩', '总评'],
      'remark': ['备注'],
    }),
    ScoreTable._({
      'graduation': ['毕业要求', '毕业学分要求'],
      'warning': ['学业预警情况'],
      'name': ['学分类型', '学分类别', '学分项目'],
      'required': ['应完成', '应修学分'],
      'completed': ['已完成', '已修学分'],
      'missing': ['欠学分', '未修学分'],
    }),
    ScoreTable._({
      'art': ['文体艺术'],
      'total': ['学分总计', '总学分', '合计'],
      'type': ['类别', '类型', '学分类型', '项目'],
      'credit': ['学分', '获得学分'],
    }),
  );

  static ScoreRules parse(Object? raw) {
    if (raw == null || raw is Map && raw.isEmpty) return defaults;
    final sections = _object(raw, {
      'summary',
      'details',
      'credits',
      'secondary',
    });
    ScoreTable parseTable(String name, ScoreTable base) {
      if (!sections.containsKey(name)) return base;
      final rule = _object(sections[name], {
        'headers',
        if (name != 'secondary') ...['fields', 'listPath'],
      });
      final paths = rule['listPath'];
      if (rule.containsKey('listPath')) {
        // 路径沿用教务规则的白名单。读取时还要逐层核对学号和响应状态。
        ArrangementRules.parse({
          'classDetails': {'listPath': paths},
        });
      }
      return ScoreTable._(
        base._titles,
        _aliases(rule, 'headers', base),
        _aliases(rule, 'fields', base),
        paths == null
            ? const []
            : List<String>.unmodifiable(paths is List ? paths : [paths]),
      );
    }

    return ScoreRules._(
      parseTable('summary', defaults.summary),
      parseTable('details', defaults.details),
      parseTable('credits', defaults.credits),
      parseTable('secondary', defaults.secondary),
    );
  }

  static Map<String, Object?> _object(Object? raw, Set<String> keys) {
    if (raw is! Map ||
        raw.isEmpty ||
        raw.length > keys.length ||
        raw.keys.any((key) => key is! String || !keys.contains(key))) {
      throw const FormatException('成绩规则字段无效');
    }
    return Map<String, Object?>.from(raw);
  }

  static final _title = RegExp(
    r'^[a-zA-Z\u4e00-\u9fff][a-zA-Z0-9\u4e00-\u9fff _-]{0,47}$',
  );
  static final _field = RegExp(
    r'^[a-zA-Z\u4e00-\u9fff][a-zA-Z0-9\u4e00-\u9fff_]{0,47}$',
  );
  static final _reserved = RegExp(
    r'password|token|cookie|authorization|credential|secret|script|prototype|'
    r'constructor|account|studentid|studentno|studentnumber|studentname|userid|username|url|href|eval|'
    r'^(xh|uid|pwd|id|gpa|rank|gradepoint|autoincluded|includeoverride)$|'
    r'密码|令牌|账号|学号|姓名|排名|绩点|最高|平均|满分|学分绩|bonus|maximum|minimum|average',
  );

  // 数值列只接受同一指标的别称，避免把满分、排名等其他数字当作成绩。
  static final _measurements = {
    'examScore': RegExp(
      r'^(?:(?:正考|首考|初考|初修|首次考试|首次|考试|原始|课程|考核|笔试|正考考试)?(?:得分|分数|成绩|分值|结果|分)|正考|首考|初考|(?:exam|original|initial|first|regular|test|primary|course|raw)?(?:mark|score|grade|result|points)|kscj|zkcj|cj)$',
    ),
    'retestScore': RegExp(
      r'^(?:(?:补考|重考|补测)(?:得分|分数|成绩|分值|结果|分)?|(?:retest|makeup|resit|reexam)(?:mark|score|grade|result|points)?|bkcj|ckcj)$',
    ),
    'retakeScore': RegExp(
      r'^(?:重修(?:得分|分数|成绩|分值|结果|分)?|(?:retake|repeat|restudy)(?:mark|score|grade|result|points)?|cxcj)$',
    ),
    'usualScore': RegExp(
      r'^(?:(?:平时|日常|过程|过程性)(?:得分|分数|成绩|分值|考核|分)|(?:usual|regular|daily|coursework|process)(?:mark|score|grade|points)?|pscj)$',
    ),
    'usualWeight': RegExp(
      r'^(?:(?:平时|日常|过程|过程性)(?:成绩)?(?:占比|权重|比例|比重)|(?:usual|daily|regular|coursework|process)?(?:weight|ratio|percent)|pszb)$',
    ),
    'finalExamScore': RegExp(
      r'^(?:(?:期末|卷面|期末考试|期考|终结性)(?:得分|分数|成绩|分值|考核|分)|(?:finalexam|paper|exam|written)(?:mark|score|grade|points)?|qmcj|jmcj)$',
    ),
    'finalScore': RegExp(
      r'^(?:(?:总评|综合|总|最终|总评定|课程总评)(?:得分|分数|成绩|分值|结果|分)|(?:overall|total|final|composite|result)(?:mark|score|grade|points)?|zpcj|zcj)$',
    ),
    'credit': RegExp(
      r'^(?:(?:课程|本课|修读|所得|所获|取得|获得|活动|项目|素拓)?学分(?:数|值)?|(?:course|earned|module)?credits?(?:hours?|value|points?)?|xf)$',
    ),
    'required': RegExp(
      r'^(?:(?:应修|要求|规定|需修|应获|应完成|计划|最低要求|必需|目标|所需|应得)(?:学分数?|数)?|(?:required|need|target|plan|planned|expected)(?:credits?)?|ywx|yxxf)$',
    ),
    'completed': RegExp(
      r'^(?:(?:已修|取得|已获|已完成|完成|实修|已得|已取得|已通过|获得)(?:学分数?|数)?|(?:earned|completed|finished|actual|obtained|done|passed)(?:credits?)?|yxf)$',
    ),
    'missing': RegExp(
      r'^(?:(?:未修|欠|差|缺|还需|尚需|待修|待完成|未完成|剩余|还差|不足|仍需|尚欠|剩下)(?:学分数?|数)?|(?:gap|missing|lack|remaining|short|pending|deficit)(?:credits?)?|qxf)$',
    ),
    'total': RegExp(r'^(?:总计|总学分|合计|学分合计|学分总数|累计学分|素拓总学分|total(?:credits?)?)$'),
  };

  static bool _validAlias(String key, String field) {
    var known = false;
    for (final table in [
      defaults.summary,
      defaults.details,
      defaults.credits,
      defaults.secondary,
    ]) {
      final original = table._builtin(key);
      if (original == field) return true;
      if (original != null) known = true;
    }
    if (known) return false;
    final stem = key.replaceFirst(RegExp(r'(?:v?\d+|新版|new)$'), '');
    return _measurements[field]?.hasMatch(stem) ?? true;
  }

  static Map<String, String> _aliases(
    Map<String, Object?> rule,
    String kind,
    ScoreTable base,
  ) {
    if (!rule.containsKey(kind)) return const {};
    final header = kind == 'headers';
    final keys = base._titles.keys.toSet();
    if (!header) keys.removeAll(['graduation', 'warning']);
    final aliases = <String, String>{};
    for (final entry in _object(rule[kind], keys).entries) {
      final raw = entry.value;
      final names = raw is List ? raw : [raw];
      if (names.isEmpty || names.length > 6) {
        throw const FormatException('成绩候选字段数量无效');
      }
      for (final value in names) {
        if (value is! String ||
            value.length > 48 ||
            value.trim() != value ||
            !(header ? _title : _field).hasMatch(value)) {
          throw const FormatException('成绩候选字段无效');
        }
        final key = ScoreTable.normalize(value);
        if (_reserved.hasMatch(key) ||
            aliases.containsKey(key) ||
            !_validAlias(key, entry.key)) {
          throw const FormatException('成绩字段冲突');
        }
        aliases[key] = entry.key;
      }
    }
    return Map.unmodifiable(aliases);
  }
}

final class ScoreTable {
  const ScoreTable._(
    this._titles, [
    this._headers = const {},
    this._fields = const {},
    this.listPaths = const [],
  ]);

  final Map<String, List<String>> _titles;
  final Map<String, String> _headers, _fields;
  final List<String> listPaths;

  static final _decoration = RegExp(r'[\s_-]+|[（(]%[）)]$|[：:%]$');
  static String normalize(String label) =>
      label.trim().replaceAll(_decoration, '').toLowerCase();

  String? _builtin(String key) {
    for (final entry in _titles.entries) {
      if (entry.key.toLowerCase() == key || entry.value.contains(key)) {
        return entry.key;
      }
    }
    return null;
  }

  String? label(String title) {
    final key = normalize(title);
    return _builtin(key) ?? _headers[key];
  }

  // 已有列即使值为空也优先，别名只补缺列。
  Map<String, int> header(List<String> cells, {bool json = false}) {
    final known = <String, int>{};
    final extra = <String, int>{};
    final ambiguous = <String>{};
    for (final (index, title) in cells.indexed) {
      final key = normalize(title);
      final original = _builtin(key);
      if (original != null) {
        if (json && title == original) {
          known[original] = index;
        } else {
          known.putIfAbsent(original, () => index);
        }
      } else if ((json ? _fields : _headers)[key] case final field?) {
        if (extra.containsKey(field)) ambiguous.add(field);
        extra[field] = index;
      }
    }
    for (final key in ambiguous) {
      extra.remove(key);
    }
    return {...extra, ...known};
  }
}
