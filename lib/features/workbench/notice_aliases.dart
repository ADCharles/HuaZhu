/// Maps only response properties. The clients still own authentication,
/// request destinations, HTML handling and attachment validation.
final class NoticeAliases {
  const NoticeAliases._(this.mobile, this.portal);
  final NoticeMapping mobile, portal;
  static const defaults = NoticeAliases._(
    NoticeMapping._({}),
    NoticeMapping._({}),
  );
  static const _fields = {
    'rows',
    'paging',
    'number',
    'size',
    'total',
    'document',
    'id',
    'title',
    'publisher',
    'time',
    'content',
    'files',
    'fileName',
    'filePath',
  };
  static final _field = RegExp(
    r'^[A-Za-z_\u4e00-\u9fff][A-Za-z_0-9\u4e00-\u9fff]{0,47}$',
  );
  static final _forbidden = RegExp(
    r'token|password|cookie|authorization|credential|secret|script|prototype|^(constructor|account|student_?id|xh|uid|pwd)$|密码|令牌|账号|学号',
    caseSensitive: false,
  );

  static NoticeAliases parse(Object? raw) {
    const invalid = FormatException('通知字段映射无效');
    if (raw == null || raw is Map && raw.isEmpty) return defaults;
    if (raw is! Map ||
        raw.keys.any((key) => key != 'mobile' && key != 'portal')) {
      throw invalid;
    }
    NoticeMapping section(String name) {
      if (!raw.containsKey(name)) return const NoticeMapping._({});
      final group = raw[name];
      if (group is! Map || group.isEmpty || group.length > _fields.length) {
        throw invalid;
      }
      final result = <String, List<List<String>>>{};
      for (final entry in group.entries) {
        final key = entry.key;
        if (key is! String || !_fields.contains(key)) throw invalid;
        final values = entry.value is List
            ? entry.value as List
            : [entry.value];
        if (values.isEmpty ||
            values.length > 6 ||
            values.toSet().length != values.length) {
          throw invalid;
        }
        result[key] = [
          for (final value in values)
            if (value is String &&
                value.length <= 160 &&
                value.split('.').length <= 5 &&
                value
                    .split('.')
                    .every(
                      (part) =>
                          _field.hasMatch(part) && !_forbidden.hasMatch(part),
                    ))
              value.split('.')
            else
              throw invalid,
        ];
      }
      return NoticeMapping._(result);
    }

    return NoticeAliases._(section('mobile'), section('portal'));
  }
}

final class NoticeMapping {
  const NoticeMapping._(this._keys);
  final Map<String, List<List<String>>> _keys;
  bool get active => _keys.isNotEmpty;

  Object? value(Map source, String key, Object? fallback) {
    for (final path in _keys[key] ?? const <List<String>>[]) {
      Object? v = source;
      for (final part in path) {
        if (v is! Map) {
          v = null;
          break;
        }
        v = v[part];
      }
      final usable = switch (key) {
        'rows' => v is List,
        'files' => v is List || v is Map && v['list'] is List,
        'document' || 'paging' => v is Map && v.isNotEmpty,
        'size' || 'total' || 'number' =>
          v is int && v >= 0 || v is String && RegExp(r'^\d{1,9}$').hasMatch(v),
        _ => v is String && v.trim().isNotEmpty || v is num,
      };
      if (usable) return v;
    }
    return fallback;
  }

  Map<String, dynamic> apply(
    Map<String, dynamic> source,
    Map<String, String> targets,
  ) {
    if (!active) return source;
    final output = {...source};
    for (final entry in targets.entries) {
      final v = value(source, entry.key, null);
      if (v != null) output[entry.value] = v;
    }
    return output;
  }

  Map<String, dynamic> page(Map<String, dynamic> source) => apply(
    source,
    const {'number': 'pageNo', 'size': 'pageSize', 'total': 'totalCount'},
  );

  Map<String, dynamic> item(
    Map<String, dynamic> source, {
    required bool portal,
  }) {
    if (!active) return source;
    final output = apply(
      source,
      portal
          ? const {
              'id': 'RESOURCE_ID',
              'title': 'PIM_TITLE',
              'publisher': 'BELONG_UNIT_NAME',
              'content': 'PIM_CONTENT',
              'files': 'affixList',
            }
          : const {
              'id': 'id',
              'title': 'title',
              'publisher': 'pubUnit',
              'time': 'createTime',
              'content': 'content',
              'files': 'affixs',
            },
    );
    if (portal) {
      final time = value(source, 'time', null);
      if (time != null) output['CREATE_TIME'] = {'time': time};
    }
    return output;
  }
}
