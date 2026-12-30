import 'dart:convert';
import '../features/ai/ai_models.dart';
import '../features/arrangement/empty_classroom_client.dart';
import '../features/arrangement/weixin_empty_classroom_client.dart';

class AiAppClassrooms {
  AiAppClassrooms({
    required this.readAccountId,
    required this.canUseNetwork,
    required this.readCalendar,
    required this.loadAcademic,
    required this.loadWechatOptions,
    required this.queryWechat,
    this.invalidateCache,
    this.cacheLifetime,
    this.cacheRevision,
  });
  final Duration Function()? cacheLifetime;
  final int Function()? cacheRevision;
  final String? Function() readAccountId;
  final bool Function() canUseNetwork;
  final Future<Map<String, Object?>> Function(String date) readCalendar;
  final Future<EmptyClassroomCatalog> Function(EmptyClassroomQuery query)
  loadAcademic;
  final Future<WeixinEmptyClassroomOptions> Function() loadWechatOptions;
  final void Function(String provider)? invalidateCache;
  final Future<List<WeixinEmptyClassroomRecord>> Function({
    required String term,
    required int week,
    required int day,
    required String classSpan,
  })
  queryWechat;
  final _options = <String, Map<String, Object?>>{};
  final _results = <String, Map<String, Object?>>{};
  final _generations = <String, int>{};
  final _fresh = <String, ({DateTime at, int revision})>{};

  void clearAccount(String account) {
    for (final provider in const ['jwxt', 'wechat']) {
      _generation(account, provider, refresh: true);
    }
    bool matches(String key, Object _) => key.startsWith('$account|');
    _options.removeWhere(matches);
    _results.removeWhere(matches);
    _fresh.removeWhere(matches);
  }

  bool _canReuse(String key) {
    if (!canUseNetwork()) return true;
    final stamp = _fresh[key];
    if (stamp == null || stamp.revision != (cacheRevision?.call() ?? 0)) {
      return false;
    }
    final age = DateTime.now().difference(stamp.at);
    return !age.isNegative &&
        age < (cacheLifetime?.call() ?? const Duration(minutes: 5));
  }

  List<AiSemanticAction> actions() => [
    AiSemanticAction(
      id: 'classrooms.options',
      title: '获取空教室筛选目录',
      description:
          '空教室有教务和微信两来源。获取所选来源的当前学期、周次、节次和楼栋选项，返回result.options；默认复用缓存，force=true重新获取。未加载目录不代表功能不可用。',
      featureId: 'classrooms',
      kind: AiActionKind.button,
      isAvailable: () => readAccountId() != null,
      arguments: [_provider(), _force()],
      readResult: (args) => read({'section': args['provider']}),
      invoke: (args) async {
        await _loadOptions(
          args['provider'] as String,
          force: args['force'] == true,
        );
      },
    ),
    AiSemanticAction(
      id: 'classrooms.query',
      title: '查询指定时段空教室',
      description:
          '按日期和节次查询空教室。获取classrooms.options目录；需要推断教学周或个人空闲时间时读取该日期calendar，已明确term和week则不依赖日历缓存。日历未返回term时从目录选择对应真实学期传term。未指定楼栋且目录支持该节次对时优先微信，省略building可一次获取所有楼栋。1-4、2-3等跨节次对用教务查询并选择实际楼栋。返回result.queries；也可从source:classrooms读取并筛选。缓存可疑时force=true。',
      featureId: 'classrooms',
      kind: AiActionKind.button,
      isAvailable: () => readAccountId() != null,
      arguments: [
        _provider(),
        AiActionArgument(
          name: 'date',
          title: '日期',
          description: 'YYYY-MM-DD',
          required: true,
          maxLength: 10,
        ),
        AiActionArgument(
          name: 'term',
          title: '学期',
          description: '使用classrooms.options中实际学期值；不同来源的学期编码可能不同，不直接套用日历编码',
          maxLength: 80,
        ),
        for (final name in ['firstClass', 'lastClass'])
          AiActionArgument(
            name: name,
            title: name == 'firstClass' ? '开始节次' : '结束节次',
            type: AiArgumentType.integer,
            required: false,
            minimum: 1,
            maximum: 12,
          ),
        AiActionArgument(
          name: 'building',
          title: '楼栋',
          description: '教务必须使用筛选目录的楼栋值；微信不填或空字符串查询全部楼栋，也可用31或31栋筛选',
          maxLength: 80,
        ),
        AiActionArgument(
          name: 'classSpan',
          title: '微信节次',
          description: '微信可直接传目录classSpans原值，如7,8；与firstClass/lastClass二选一',
          maxLength: 32,
        ),
        AiActionArgument(
          name: 'week',
          title: '教学周',
          type: AiArgumentType.integer,
          minimum: 1,
          maximum: 60,
          description: '省略时使用目标日期日历返回的教学周',
        ),
        AiActionArgument(
          name: 'day',
          title: '查询星期',
          type: AiArgumentType.integer,
          minimum: 1,
          maximum: 7,
          description: '省略时用实际日期星期；调休日可传已核实的执行课表星期，不修改date',
        ),
        _force(),
      ],
      invoke: _query,
      readResult: (args) =>
          read({'section': args['provider'], 'date': args['date']}),
    ),
  ];

  static AiActionArgument _provider() => AiActionArgument(
    name: 'provider',
    title: '数据来源',
    required: true,
    choices: ['jwxt', 'wechat'],
    description: 'jwxt为教务，wechat为微信',
  );
  static AiActionArgument _force() => AiActionArgument(
    name: 'force',
    title: '重新获取',
    type: AiArgumentType.boolean,
  );

  String _account() =>
      readAccountId() ??
      (throw const AiToolException('no_active_account', '请先选择账户'));
  int _generation(String account, String provider, {bool refresh = false}) {
    final key = '$account|$provider';
    final current = _generations[key] ?? 0;
    if (refresh) _generations[key] = current + 1;
    return refresh ? current + 1 : current;
  }

  void _checkAccount(String account, String provider, int generation, int revision) {
    if (readAccountId() != account) {
      throw const AiToolException('account_changed', '账户已切换，请重新查询');
    }
    if (_generation(account, provider) != generation ||
        revision != (cacheRevision?.call() ?? 0)) {
      throw const AiToolException('action_cancelled', '此操作已取消');
    }
  }

  void _network() {
    if (!canUseNetwork()) throw const AiToolException('offline', '当前处于离线模式');
  }

  Future<Map<String, Object?>> _loadOptions(
    String provider, {
    bool force = false,
    int? requestGeneration,
  }) async {
    final account = _account(), key = '$account|$provider';
    if (!force && _options[key] != null && _canReuse(key)) return _options[key]!;
    _network();
    final generation = requestGeneration ??
        _generation(account, provider, refresh: force);
    if (force) {
      _fresh.removeWhere((k, _) => k == key || k.startsWith('$key|'));
      invalidateCache?.call(provider);
    }
    final revision = cacheRevision?.call() ?? 0;
    late Map<String, Object?> value;
    if (provider == 'jwxt') {
      final catalog = await loadAcademic(
        const EmptyClassroomQuery(
          term: '',
          week: 1,
          day: 1,
          firstClass: 1,
          lastClass: 2,
          building: '',
        ),
      );
      value = {
        'terms': catalog.terms,
        'weeks': catalog.weeks,
        'days': catalog.days,
        'firstClasses': catalog.firstClasses,
        'lastClasses': catalog.lastClasses,
        'buildings': catalog.buildings,
      };
    } else {
      final options = await loadWechatOptions();
      value = {
        'terms': options.terms,
        'weeks': options.weeks,
        'days': options.days,
        'classSpans': options.classSpans,
      };
    }
    _checkAccount(account, provider, generation, revision);
    if ((value['terms'] as List).isEmpty ||
        (value['weeks'] as List).isEmpty ||
        (value['days'] as List).isEmpty ||
        (provider == 'wechat' && (value['classSpans'] as List).isEmpty) ||
        (provider == 'jwxt' && (value['buildings'] as List).isEmpty)) {
      invalidateCache?.call(provider);
      throw AiToolException(
        'classroom_catalog_invalid',
        '$provider未返回完整筛选目录，请重新获取该来源；这不是空教室查询结果。',
      );
    }
    _fresh[key] = (at: DateTime.now(), revision: revision);
    return _options[key] = {
      ...value,
      'provider': provider,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    };
  }

  Future<void> _query(Map<String, Object?> args) async {
    final account = _account(), provider = args['provider'] as String;
    final date = args['date'] as String;
    final parsed = DateTime.tryParse(date);
    if (parsed == null || parsed.toIso8601String().substring(0, 10) != date)
      _invalid();
    final span = args['classSpan'] as String?;
    final parts = span?.split(',');
    final first =
        args['firstClass'] as int? ??
        (parts?.length == 2 ? int.tryParse(parts![0]) : null);
    final last =
        args['lastClass'] as int? ??
        (parts?.length == 2 ? int.tryParse(parts![1]) : null);
    if (first == null || last == null || first < 1 || last > 12) {
      throw const AiToolException(
        'invalid_class_span',
        '请传firstClass和lastClass；微信也可使用options.classSpans中的原值',
      );
    }
    if (first > last) _invalid();
    final building = (args['building'] as String? ?? '').trim();
    if (provider == 'jwxt' && building.isEmpty) _invalid();
    final key =
        '$account|$provider|$date|$first|$last|$building|${args['term']}|${args['week']}|${args['day']}';
    if (args['force'] != true && _results[key] != null && _canReuse(key)) return;
    final force = args['force'] == true;
    if (force) _network();
    final generation = _generation(account, provider, refresh: force);
    final revision = cacheRevision?.call() ?? 0;
    final calendar = args['week'] != null && args['term'] != null
        ? <String, Object?>{}
        : await readCalendar(date);
    _checkAccount(account, provider, generation, revision);
    final week = args['week'] ?? calendar['week'];
    final day = args['day'] as int? ?? parsed.weekday;
    if (week is! int ||
        (args['week'] == null && calendar['available'] != true)) {
      throw const AiToolException('calendar_not_ready', '请先获取该日期日历，再查询空教室');
    }
    final options = await _loadOptions(provider, force: force, requestGeneration: generation);
    _checkAccount(account, provider, generation, revision);
    var term =
        args['term'] ??
        (calendar['term'] is String && (calendar['term'] as String).isNotEmpty
            ? calendar['term'] as String
            : null);
    if (args['term'] == null &&
        term is String &&
        !(options['terms'] as List).contains(term)) {
      final match = RegExp(r'^(\d{4})-\d{4}-([12])$').firstMatch(term);
      if (match != null) {
        final equivalent = '${match[1]}.${match[2]}';
        if ((options['terms'] as List).contains(equivalent)) term = equivalent;
      }
    }
    if (term is! String || term.isEmpty) {
      throw const AiToolException(
        'calendar_term_missing',
        '该日历没有学期信息，请从空教室目录中选择学期',
      );
    }
    void validate(String field, Object value, String valuesKey) {
      if (!(options[valuesKey] as List).contains(value)) {
        throw AiToolException(
          'invalid_filter',
          '$field=$value 不在当前$provider目录中。允许值：${jsonEncode(options[valuesKey])}；按目录原值修正后重试',
        );
      }
    }

    validate('term', term, 'terms');
    validate('week', week, 'weeks');
    validate('day', day, 'days');
    final records = <Map<String, Object?>>[];
    _network();
    if (provider == 'jwxt') {
      if (!(options['buildings'] as List).contains(building) ||
          !(options['firstClasses'] as List).contains(first) ||
          !(options['lastClasses'] as List).contains(last)) {
        _invalid();
      }
      final catalog = await loadAcademic(
        EmptyClassroomQuery(
          term: term,
          week: week,
          day: day,
          firstClass: first,
          lastClass: last,
          building: building,
        ),
      );
      records.addAll(
        catalog.records.map(
          (r) => {
            'building': r.building,
            'room': r.room,
            'campus': r.campus,
            'type': r.type,
            'seats': r.seats,
            'examSeats': r.examSeats,
          },
        ),
      );
    } else {
      final chosenSpan = span ?? '$first,$last';
      if (!(options['classSpans'] as List).contains(chosenSpan) ||
          chosenSpan != '$first,$last') {
        throw const AiToolException('invalid_class_span', '请选择微信目录支持的一对节次');
      }
      final found = await queryWechat(
        term: term,
        week: week,
        day: day,
        classSpan: chosenSpan,
      );
      records.addAll(
        found
            .where(
              (r) =>
                  building.isEmpty ||
                  _building(r.building) == _building(building),
            )
            .map(
              (r) => {
                'building': r.buildingLabel,
                'room': r.rawName,
                'type': r.type,
                'seats': r.seats,
              },
            ),
      );
    }
    _checkAccount(account, provider, generation, revision);
    _fresh[key] = (at: DateTime.now(), revision: revision);
    _results[key] = {
      'provider': provider,
      'date': date,
      'term': term,
      'week': week,
      'day': day,
      'sections': [first, last],
      'building': building,
      'records': records,
      'total': records.length,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    };
  }

  Map<String, Object?> read(Map<String, Object?> args) {
    final account = _account();
    final section = args['section'] as String?;
    final provider = switch (section) {
      null || '' || 'options' || 'queries' => null,
      'jwxt' || '教务' => 'jwxt',
      'wechat' || 'weixin' || '微信' => 'wechat',
      _ => throw const AiToolException(
        'invalid_filter',
        'section请选择jwxt或wechat；不填则读取两个来源',
      ),
    };
    final query = (args['query'] as String? ?? '').trim();
    final limit = args['limit'] as int? ?? 20;
    final offset = args['offset'] as int? ?? 0;
    final options = _options.entries.where(
      (e) =>
          e.key.startsWith('$account|') &&
          (provider == null || e.value['provider'] == provider),
    );
    final results = _results.entries.where(
      (e) =>
          e.key.startsWith('$account|') &&
          (provider == null || e.value['provider'] == provider) &&
          (args['date'] == null || args['date'] == e.value['date']),
    );
    return {
      'providers': const [
        {'id': 'jwxt', 'label': '教务'},
        {'id': 'wechat', 'label': '微信'},
      ],
      'options': options.map((e) => e.value).toList(),
      'queries': [
        for (final e in results)
          {
            ...e.value,
            ..._page(e.value['records'] as List, query, offset, limit),
          },
      ],
      'available':
          readAccountId() != null && (canUseNetwork() || results.isNotEmpty),
      'optionsLoaded': options.isNotEmpty,
      'resultsReady': results.isNotEmpty,
      'optionsAction': 'classrooms.options',
      'queryAction': 'classrooms.query',
      if (options.isEmpty) 'nextAction': 'classrooms.options',
    };
  }

  static Map<String, Object?> _page(
    List records,
    String query,
    int offset,
    int limit,
  ) {
    final filtered = records
        .where(
          (r) =>
              query.isEmpty ||
              '${(r as Map)['building']} ${r['room']}'.contains(query),
        )
        .toList();
    final page = filtered.skip(offset).take(limit).toList();
    final next = offset + page.length;
    final buildings = <String, int>{};
    for (final r in filtered) {
      final building = (r as Map)['building'] as String;
      buildings[building] = (buildings[building] ?? 0) + 1;
    }
    return {
      'records': page,
      'matchedTotal': filtered.length,
      'buildings': [
        for (final b in buildings.entries)
          {'building': b.key, 'count': b.value},
      ],
      'offset': offset,
      'nextOffset': next < filtered.length ? next : null,
      'truncated': next < filtered.length,
    };
  }

  static String _building(String value) =>
      value.replaceAll(RegExp(r'教|栋|号楼|\s'), '');
  static Never _invalid() =>
      throw const AiToolException('invalid_arguments', '请使用当前目录中的筛选项');
}
