import '../features/workbench/smart_work_rules.dart';

/// Keys refer to local screen identities. Captions never become navigation
/// keys, data bindings, links or actions.
final class BusinessLayouts {
  const BusinessLayouts._(this._pages);
  static const defaults = BusinessLayouts._({});
  final Map<String, BusinessPageLayout> _pages;
  BusinessPageLayout operator [](String key) =>
      _pages[key] ?? BusinessPageLayout.defaults;

  static const _tables = {'家庭信息', '学籍异动', '我的奖学金'};
  static const _pagesWithEmpty = {'通知', '校历', '课程表', '学工通知', '我的奖学金'};
  static const _other = {
    '智慧学工',
    '学工服务',
    '学工信息',
    '学籍信息',
    '宿舍信息',
    '体测成绩',
    '入学登记表',
    '综测信息',
    '考试安排',
    '补考安排',
    '实验安排',
  };

  static BusinessLayouts parse(Object? raw) {
    if (raw == null || raw is Map && raw.isEmpty) return defaults;
    if (raw is! Map<String, dynamic> || raw.length > 48) {
      throw const FormatException('页面配置无效');
    }
    final result = <String, BusinessPageLayout>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      final generic = SmartWorkRules.paths.containsKey(key);
      final table = _tables.contains(key) || generic && key != '我的奖状';
      final supportsEmpty = generic || _pagesWithEmpty.contains(key);
      if (!table && !supportsEmpty && !_other.contains(key)) {
        throw const FormatException('未知的页面');
      }
      final keys = {
        'title',
        if (supportsEmpty) 'empty',
        if (table) ...['labels', 'order', 'compact'],
        if (key == '我的奖状') 'certificateTitle',
      };
      if (value is! Map<String, dynamic> ||
          value.isEmpty ||
          value.keys.any((k) => !keys.contains(k))) {
        throw const FormatException('页面配置字段无效');
      }
      final labels = <String, String>{};
      if (value.containsKey('labels')) {
        final map = value['labels'];
        if (map is! Map<String, dynamic> || map.isEmpty || map.length > 24) {
          throw const FormatException('列名称无效');
        }
        for (final e in map.entries) {
          labels[_text(e.key, 32)] = _text(e.value, 24);
        }
        if (labels.values.toSet().length != labels.length) {
          throw const FormatException('重复的列标题');
        }
      }
      final order = <String>[];
      if (value.containsKey('order')) {
        final list = value['order'];
        if (list is! List || list.isEmpty || list.length > 24) {
          throw const FormatException('列顺序无效');
        }
        for (final item in list) {
          order.add(_text(item, 32));
        }
        if (order.toSet().length != order.length) {
          throw const FormatException('重复的列名');
        }
      }
      if (value.containsKey('compact') && value['compact'] is! bool) {
        throw const FormatException('窄屏显示方式无效');
      }
      result[key] = BusinessPageLayout._(
        title: value.containsKey('title') ? _text(value['title'], 22) : null,
        empty: value.containsKey('empty') ? _text(value['empty'], 64) : null,
        certificateTitle: value.containsKey('certificateTitle')
            ? _text(value['certificateTitle'], 18)
            : null,
        labels: Map.unmodifiable(labels),
        order: List.unmodifiable(order),
        compact: value['compact'] as bool?,
      );
    }
    return BusinessLayouts._(Map.unmodifiable(result));
  }

  static String _text(Object? value, int max) {
    if (value is! String ||
        value.trim() != value ||
        value.isEmpty ||
        value.length > max ||
        RegExp(
          r'[<>\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]|://|www\.',
          caseSensitive: false,
        ).hasMatch(value)) {
      throw const FormatException('页面文案无效');
    }
    return value;
  }
}

final class BusinessPageLayout {
  const BusinessPageLayout._({
    this.title,
    this.empty,
    this.certificateTitle,
    this.compact,
    this.labels = const {},
    this.order = const [],
  });
  static const defaults = BusinessPageLayout._();
  final String? title, empty, certificateTitle;
  final bool? compact;
  final Map<String, String> labels;
  final List<String> order;

  ({List<String> columns, List<List<String>> rows}) table(
    List<String> columns,
    List<List<String>> rows,
  ) {
    if (labels.isEmpty && order.isEmpty ||
        columns.toSet().length != columns.length ||
        rows.any((r) => r.length != columns.length)) {
      return (columns: columns, rows: rows);
    }
    final keys = [
      ...order.where(columns.contains),
      ...columns.where((c) => !order.contains(c)),
    ];
    final displayed = [for (final key in keys) labels[key] ?? key];
    if (displayed.toSet().length != columns.length) {
      return (columns: columns, rows: rows);
    }
    final positions = keys.map(columns.indexOf).toList();
    return (
      columns: displayed,
      rows: [
        for (final row in rows) [for (final index in positions) row[index]],
      ],
    );
  }
}
