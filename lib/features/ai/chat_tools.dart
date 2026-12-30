import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'ai_playwright_browser.dart';
import 'ai_bridge.dart';
import 'tool_names.dart';
import 'attachment_models.dart';
import 'business_discovery.dart';
import 'document_tools.dart';
import 'desktop_agent_tools.dart';
import 'agent_workflow.dart';

class AiChatTools {
  AiChatTools(
    this.bridge, {
    this.documents,
    this.hasDocuments,
    this.workflow,
    this.browserAttachments,
  });
  final AiBridge bridge;
  final AiDocumentTools? documents;
  final bool Function()? hasDocuments;
  final AiAgentWorkflow? workflow;
  final Iterable<AiAttachmentSummary> Function()? browserAttachments;

  List<Map<String, Object?>> discover(
    String task, {
    bool stableCatalog = false,
    Set<String>? unlocked,
    Iterable<String> skillTopics = const [],
  }) {
    final result = <Map<String, Object?>>[];
    final query = task.toLowerCase();
    final scoreCalculation =
        _scoreCalculationIntent(query) ||
        RegExp(r'分析|比较|对比|排名|评价|最高|最低|均分|绩点|gpa|排除|目标').hasMatch(query);
    final scoreQuery = RegExp(r'成绩|分数|绩点|gpa|score|挂科|平时分|卷面分').hasMatch(query);
    final domains = _domains();
    final business =
        RegExp(r'保存|写入').hasMatch(query) ||
        domains.any((g) => g.words.any(query.replaceAll('的', '').contains)) ||
        _messageIntent(query) != _MessageIntent.none;
    final compact = unlocked != null && !business;
    const baseNames = {
      'huazhu_get_status',
      'huazhu_get_data',
      'huazhu_get_settings',
      'huazhu_list_actions',
      'huazhu_invoke_action',
      'huazhu_get_app_images',
    };
    final provided = bridge.tools;
    final deferred = <String, Map<String, Object?>>{};
    for (final tool in [
      ...provided.where((tool) => baseNames.contains(tool['name'])),
      ...provided.where((tool) => !baseNames.contains(tool['name'])),
    ]) {
      final name = tool['name'] as String;

      final relevant = switch (name) {
        'run_powershell' || 'read_process' => true,
        'huazhu_list_accounts' || 'huazhu_get_account_data' => RegExp(
          r'账户|账号|比较|对比|切换|account|compare',
        ).hasMatch(query),
        'huazhu_get_status' => unlocked == null || business || !scoreQuery,
        'huazhu_get_data' ||
        'huazhu_list_actions' ||
        'huazhu_invoke_action' => true,
        'huazhu_get_settings' =>
          unlocked == null ||
              RegExp(r'设置|偏好|主题|切换|外观|配置|缓存|调成|应用状态|settings').hasMatch(query),
        'huazhu_get_app_images' =>
          AiBusinessDiscovery.groups['notices']!.words.any(query.contains) ||
              RegExp(r'海报|图片|图像|截图|照片|这张图').hasMatch(query),
        'huazhu_get_scores' =>
          RegExp(r'作业|结课|在修').hasMatch(query) ||
          !scoreCalculation &&
              RegExp(
                r'成绩|平时分|卷面分|绩点|学分|课程|分数|考得|学得|学业|挂科|及格|最低|最高|倒数|排名|排序|score|gpa|credit|top\s*\d|bottom\s*\d',
              ).hasMatch(query),
        'huazhu_analyze_scores' =>
          (unlocked == null || scoreCalculation) &&
              RegExp(
                r'成绩|绩点|学分|分数|评价|排除|去掉|不算|除了|挂科|最低|最高|倒数|排名|排序|score|gpa|credit|top\s*\d|bottom\s*\d',
              ).hasMatch(query),
        _ => _relevant(tool, query),
      };

      final delayed =
          !stableCatalog &&
          (!relevant ||
              (compact &&
                  baseNames.contains(name) &&
                  !const {
                    'huazhu_get_status',
                    'huazhu_get_settings',
                    'huazhu_get_app_images',
                  }.contains(name)) ||
              (const {'list_skills', 'read_skill'}.contains(name) && compact));
      if (delayed && !(unlocked?.contains(name) ?? false)) continue;
      final spec = switch (name) {
        'huazhu_list_actions' => _actionDiscovery(tool),
        'huazhu_get_data' => stableCatalog ? tool : _dataDiscovery(tool, query),
        AiPlaywrightBrowser.toolName when browserAttachments != null =>
          _browserWithAttachments(tool),
        _ => tool,
      };
      if (delayed) {
        deferred[name] = spec;
      } else {
        result.add(spec);
      }
    }
    if (stableCatalog || hasDocuments?.call() == true)
      result.addAll(documents?.tools ?? const []);
    if (bridge.hasPlaywrightBrowser &&
        browserAttachments != null &&
        (stableCatalog || browserAttachments!().isNotEmpty)) {
      result.add({
        'name': 'list_attachments',
        'description': '列出当前对话中用户提供的附件，返回文件名及可用于浏览器上传的附件 ID。',
        'inputSchema': {
          'type': 'object',
          'properties': {},
          'additionalProperties': false,
        },
      });
    }
    result.addAll(workflow?.tools ?? const []);
    if (unlocked != null) {
      final hidden = {
        for (final tool in provided)
          if (!result.any((item) => item['name'] == tool['name']))
            aiCanonicalToolName(tool['name'] as String): tool['name'] as String,
      };
      if (hidden.isNotEmpty) {
        final capabilities = hidden.keys.map(aiToolLabel).toSet()
          ..remove('处理请求');
        if (hidden.containsKey('get_data') ||
            hidden.containsKey('list_actions')) {
          capabilities.addAll(domains.map((g) => g.words.first));
        }
        if (hidden.containsKey('list_skills') && skillTopics.isNotEmpty) {
          capabilities.add('技能（${skillTopics.join("、")}）');
        }
        result.add({
          'name': 'tool_search',
          'description':
              '仅在缺少所需功能时查找并加载。多个用途用顿号合并成一次查询，已有匹配项直接使用。可查：${capabilities.join("、")}。',
          'inputSchema': {
            'type': 'object',
            'properties': {
              'query': {
                'type': 'string',
                'minLength': 1,
                'maxLength': 80,
                'description': '一次可查 1 至 8 个用途或工具名，例如 日历、考试安排',
              },
            },
            'required': ['query'],
            'additionalProperties': false,
          },
        });
      }
    }
    if (stableCatalog || unlocked != null) {
      result.sort(
        (a, b) => (a['name'] as String).compareTo(b['name'] as String),
      );
    }
    if (unlocked != null) {
      for (final name in unlocked) {
        if (deferred[name] case final spec?) result.add(spec);
      }
    }
    return result;
  }

  Iterable<({List<String> categories, List<String> words})> _domains() {
    final sources = {
      ...bridge.availableDataSources,
      for (final a in bridge.actions)
        if (a.available) a.id.split('.').first,
    };
    return AiBusinessDiscovery.groups.entries
        .where(
          (e) =>
              e.key != 'scores' &&
              (sources.contains(e.key) ||
                  e.value.categories.any(sources.contains)),
        )
        .map((e) => e.value);
  }

  Map<String, Object?> search(
    String input,
    Set<String> unlocked, {
    Iterable<String> skillTopics = const [],
  }) {
    final query = input.trim().toLowerCase();
    if (query.isEmpty || query.length > 80)
      return AiBridge.failure('invalid_arguments', '请提供简短用途');
    final terms = query
        .split(RegExp(r'[,，、;；+\n]+|(?<=[\u3400-\u9fff])\s+(?=[\u3400-\u9fff])'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet();
    if (terms.isEmpty || terms.length > 8) {
      return AiBridge.failure('invalid_arguments', '请提供一至八个查询词');
    }
    final selected = <String>{};
    final actions = <String, String>{};
    var hasExactMatch = false;
    for (final term in terms) {
      final match = _matchTools(term, skillTopics);
      selected.addAll(match.tools);
      actions.addAll(match.actions);
      hasExactMatch |= match.exact;
    }
    unlocked.addAll(selected);
    return {
      'isError': false,
      'structuredContent': {
        'available': selected.map(aiCanonicalToolName).toList(),
        if (actions.isNotEmpty)
          'actions': [
            for (final action in actions.entries.take(8))
              {'id': action.key, 'title': action.value},
          ],
        if (actions.isEmpty && !hasExactMatch)
          'hint': '可按业务分类或简短关键词继续查找。',
      },
    };
  }

  ({List<String> tools, Map<String, String> actions, bool exact}) _matchTools(
    String query,
    Iterable<String> skillTopics,
  ) {
    final requested = aiCanonicalToolName(query.replaceAll(RegExp(r'[ \t]+'), '_'));
    final ranked = <String, int>{};
    for (final tool in bridge.tools) {
      final name = tool['name'] as String;
      final short = aiCanonicalToolName(name);
      final label = aiToolLabel(name);
      final description = tool['description']?.toString() ?? '';
      final rank = requested == short || query == name
          ? 5
          : query == label
          ? 4
          : label.contains(query) ||
                short.contains(query) ||
                query.contains(label)
          ? 3
          : description.contains(query)
          ? 2
          : AiBusinessDiscovery.matches(query, '$label $short')
          ? 1
          : 0;
      if (rank > 0) ranked[name] = rank;
      if(short.contains('physics') && RegExp(r'物理|牛顿环|霍尔效应|实验计算|实验数据|physics').hasMatch(query)){
        ranked.putIfAbsent(name,()=>3);
      }
    }
    final actions = bridge.actions
        .where(
          (a) =>
              a.available &&
              AiBusinessDiscovery.matches(
                query,
                '${a.title} ${a.id} ${a.description}',
                category: a.id.split('.').first,
              ),
        )
        .take(4)
        .toList();
    if (_domains().any((g) => g.words.any(query.contains))) {
      ranked['huazhu_get_data'] = 3;
    }
    if (actions.isNotEmpty || ranked.isEmpty) {
      ranked['huazhu_list_actions'] = 3;
      ranked['huazhu_invoke_action'] = 2;
      ranked.putIfAbsent('huazhu_get_data', () => 2);
    }
    final skillQuery =
        query.contains('技能') ||
        query.contains('流程') ||
        skillTopics.any(
          (topic) => topic.contains(query) || query.contains(topic),
        );
    if (skillQuery) {
      ranked['list_skills'] = 5;
      ranked['read_skill'] = 5;
    }
    final sorted = ranked.keys.toList()
      ..sort((a, b) => ranked[b]!.compareTo(ranked[a]!));
    final selected = sorted
        .take(ranked[sorted.first]! >= 4 && !skillQuery ? 1 : 4)
        .toList();
    return (
      tools: selected,
      actions: {for (final action in actions) action.id: action.title},
      exact: ranked.values.any((n) => n > 3),
    );
  }

  static bool _scoreCalculationIntent(String task) => RegExp(
    r'计算|算算|均分|平均分|gpa.{0,8}(?:多少|降|跌|到|目标|需要)|绩点.{0,8}(?:多少|降|跌|到|目标|需要)|(?:还差|差多少|需要考|考多少|考得多差|去掉|排除|不算)',
    caseSensitive: false,
  ).hasMatch(task);

  bool _relevant(Map<String, Object?> tool, String task) {
    if (const {'list_skills', 'read_skill'}.contains(tool['name'])) return true;
    if (AiDesktopAgentTools.names.contains(tool['name']))
      return RegExp(
        r'文件|保存|下载|附件|目录|电脑|命令|脚本|软件|桌面|代码|程序|文档|作业|excel|word|ppt|powershell',
      ).hasMatch(task);
    if (tool['name'] == AiPlaywrightBrowser.toolName) {
      return RegExp(
        r'浏览器|网页|网站|浏览|学习通|超星|网课|作业|考试|答题|暂存|https?://|playwright|browser',
      ).hasMatch(task);
    }
    if (_messageIntent(task) != _MessageIntent.none &&
        _messageTool.hasMatch(
          '${tool['name']} ${tool['description']}'.toLowerCase(),
        )) {
      return true;
    }
    if ((tool['name'] as String).contains('physics') &&
        RegExp(
          r'物理|实验|电阻|电压|电流|杨氏|霍尔|牛顿|密度|折射|声速|油滴|电荷|电桥|普朗克|功函数|静电|转动|帮.*算|计算',
        ).hasMatch(task)) {
      return true;
    }
    final words = '${tool['name']} ${tool['description']}'
        .toLowerCase()
        .split(RegExp(r'[\s_，、；。:：]+'))
        .where((word) => word.length >= 2);
    return words.any(task.contains);
  }

  static String messageTaskGuidance(String task) => switch (_messageIntent(
    task.toLowerCase(),
  )) {
    _MessageIntent.chat =>
      '本次“发消息”优先理解为应用内即时聊天，不套学校消息的标题/正文表单。先查capabilities及聊天/通讯录、messages目录，以真实联系人和会话定位收件人；目录检索用chat、messages或通讯录等业务词，不把整句收件人和消息内容作为目录关键词。根据真人上下文选渠道，仍有歧义或同名联系人再简短确认。优先使用应用已有聊天，不转荐外部通讯平台。',
    _MessageIntent.school =>
      '本次明确学校消息或标题/正文，优先发现messages学校消息能力及真实字段，不改成即时聊天。依据真实收件人目录执行；若真人上下文另有明确渠道要求，先核对，必要时简短确认。',
    _MessageIntent.ambiguous =>
      '消息请求的渠道尚不明确，先查capabilities及应用内聊天/通讯录、messages两类目录，再结合本轮与真人上下文选择即时聊天或学校消息；仍无法区分才简短确认。不要仅凭“消息”一词套标题/正文表单，也不转荐外部通讯平台。',
    _MessageIntent.none => '',
  };

  static String providerTaskGuidance(String task) {
    final message = messageTaskGuidance(task);
    if (message.isEmpty &&
        !RegExp(
          r'电费|电量|充值|移动应用|移动华交|mobile apps|electricity',
          caseSensitive: false,
        ).hasMatch(task)) {
      return '';
    }
    return '消息/聊天、通讯录、电费充值和移动应用属于移动华交。先核对get_status的authSystem；不为mobile时，说明归属并询问是否切换到移动华交（速度更快、功能更全），不要直接切换系统或账户。${message.isEmpty ? '' : '\n$message'}';
  }

  Map<String, Object?> _dataDiscovery(Map<String, Object?> tool, String task) =>
      _messageIntent(task) == _MessageIntent.none
      ? tool
      : {
          ...tool,
          'description':
              '${tool['description'] ?? ''} 通讯请求先读capabilities发现聊天/通讯录与messages，数据source只选实际schema提供值；短句给某人说一句倾向即时聊天，明确标题/正文倾向学校消息。',
        };

  Map<String, Object?> _actionDiscovery(Map<String, Object?> tool) => {
    ...tool,
    'description': '按关键词或分类查应用功能和参数，每页最多 12 项，按 nextOffset 续读。使用简短业务名，例如学生手册、请假、空教室。没有匹配时省略 query 查看分类。',
    'inputSchema': {
      'type': 'object',
      'properties': {
        'query': {'type': 'string', 'maxLength': 128},
        'category': {'type': 'string', 'maxLength': 128},
        'offset': {'type': 'integer', 'minimum': 0},
        'limit': {'type': 'integer', 'minimum': 1, 'maximum': 12},
      },
      'required': <String>[],
      'additionalProperties': false,
    },
  };

  Map<String, Object?> decodeArguments(Map<String, Object?> tool, String raw) {
    final decoded = jsonDecode(raw.trim().isEmpty ? '{}' : raw);
    if (decoded is! Map<String, Object?>)
      throw const FormatException('参数必须是 JSON 对象');
    if (tool['name'] == 'tool_search' && decoded['query'] is List) {
      final terms = decoded['query'] as List;
      if (terms.isNotEmpty && terms.every((v) => v is String)) {
        decoded['query'] = terms.join('、');
      }
    }
    if (tool['name'] == 'huazhu_get_data' &&
        const {'schedule_range', 'exams', 'retakes'}.contains(decoded['source'])) {
      for (final side in ['from', 'to']) {
        final key = '${side}Date';
        final typo = '${side}Data';
        if (decoded.containsKey(typo) && !decoded.containsKey(key)) {
          decoded[key] = decoded.remove(typo);
        }
      }
    }
    final schema = tool['inputSchema'];
    if (schema is Map) _checkArguments(decoded, schema);
    if (tool['name'] == 'huazhu_invoke_action') {
      final action = bridge.actions
          .where((a) => a.id == decoded['actionId'])
          .firstOrNull;
      final args = decoded['arguments'];
      if (action != null && args is Map<String, Object?>)
        _checkArguments(args, action.inputSchema);
    }
    return decoded;
  }

  void _checkArguments(Map<String, Object?> args, Map schema) {
    final props = schema['properties'];
    if (props is! Map) return;
    for (final key in (schema['required'] as List? ?? const [])) {
      if (!args.containsKey(key)) throw FormatException('缺少必填参数 $key');
    }
    for (final key in args.keys.toList()) {
      final field = props[key];
      if (field == null && schema['additionalProperties'] == false)
        throw FormatException('不支持参数 $key，可用字段：${props.keys.join("、")}');
      if (field is! Map) continue;
      final value = args[key];
      if (field['type'] == 'integer' &&
          value is String &&
          RegExp(r'^-?(0|[1-9]\d*)$').hasMatch(value)) {
        args[key] = int.tryParse(value) ?? value;
      }
      final valid = switch (field['type']) {
        'integer' => args[key] is int,
        'number' => value is num,
        'array' => value is List,
        'object' => value is Map,
        'boolean' => value is bool,
        'string' => value is String,
        _ => true,
      };
      if (!valid) throw FormatException('$key 需要 ${field["type"]} 类型');
      final choices = field['enum'];
      if (choices is List && !choices.contains(args[key]))
        throw FormatException('$key 可选值：${choices.join("、")}');
    }
  }

  Future<Map<String, Object?>> call(
    String name,
    Map<String, Object?> args, {
    bool Function()? isCancelled,
  }) async {
    if (name == 'list_attachments' && browserAttachments != null) {
      if (args.isNotEmpty)
        return AiBridge.failure('invalid_arguments', '附件列表无需参数');
      return {
        'isError': false,
        'structuredContent': {
          'attachments': browserAttachments!()
              .map((attachment) => attachment.toJson())
              .toList(),
        },
      };
    }
    if (name == AiPlaywrightBrowser.toolName &&
        args.containsKey('attachmentIds')) {
      return _uploadAttachments(args, isCancelled);
    }
    if (AiAgentWorkflow.names.contains(name) && workflow != null)
      return workflow!.call(name, args);
    if (AiDocumentTools.names.contains(name) && documents != null) {
      return documents!.call(name, args, isCancelled: isCancelled);
    }
    if (name != 'huazhu_list_actions') {
      final arguments =
          name == 'huazhu_get_data' &&
              args['source'] == 'smart_work' &&
              args['section'] == 'workbooks'
          ? {...args, 'source': 'academic_tools'}
          : args;
      return bridge.callTool(name, arguments, isCancelled: isCancelled);
    }
    if (args.keys.any(
          (key) => !{'query', 'category', 'offset', 'limit'}.contains(key),
        ) ||
        ['query', 'category'].any(
          (key) =>
              args.containsKey(key) &&
              (args[key] is! String || (args[key] as String).length > 128),
        )) {
      return AiBridge.failure('invalid_arguments', '动作筛选参数不正确');
    }
    final offset = args['offset'] ?? 0;
    final limit = args['limit'] ?? 8;
    if (offset is! int ||
        offset < 0 ||
        limit is! int ||
        limit < 1 ||
        limit > 12) {
      return AiBridge.failure('invalid_arguments', 'offset 从 0 开始，limit 为 1 至 12 的整数');
    }
    final tool = bridge.tools.firstWhere((tool) => tool['name'] == name);
    final schema = tool['inputSchema'] as Map?;
    final properties = schema?['properties'] as Map? ?? const {};
    final paginated =
        properties.containsKey('offset') && properties.containsKey('limit');
    final forwarded = <String, Object?>{
      for (final key in ['query', 'category'])
        if (properties.containsKey(key) && args.containsKey(key))
          key: args[key],
      if (paginated) 'offset': offset,
      if (paginated) 'limit': limit,
    };
    final result = await bridge.callTool(
      name,
      forwarded,
      isCancelled: isCancelled,
    );
    if (result['isError'] == true) return result;
    final data = structuredData(result);
    final rawActions = data['actions'];
    if (rawActions is! List) {
      return AiBridge.failure('invalid_result', '动作列表暂时无法读取');
    }
    final actions = rawActions
        .whereType<Map>()
        .map((value) => Map<String, Object?>.from(value))
        .toList();
    final query = (args['query'] as String? ?? '').trim().toLowerCase();
    final category = (args['category'] as String? ?? '').trim().toLowerCase();
    final filtered = actions.where((action) {
      final searchable =
          '${action['id']} ${action['title']} ${action['description']}'
              .toLowerCase();
      return AiBusinessDiscovery.matches(
            query,
            searchable,
            category: _category(action),
          ) &&
          (category.isEmpty ||
              forwarded.containsKey('category') ||
              AiBusinessDiscovery.inCategory(
                category,
                _category(action),
                text: searchable,
              ));
    }).toList();
    final overview = query.isEmpty && category.isEmpty;
    final output = <String, Object?>{
      'categories':
          data['categories'] ??
          (actions.map(_category).toSet().toList()..sort()),
      'total': paginated ? data['total'] ?? filtered.length : filtered.length,
      'offset': offset,
      'nextOffset': paginated
          ? data['nextOffset']
          : offset + limit < filtered.length
          ? offset + limit
          : null,
      'actions': [
        for (final action in filtered.skip(paginated ? 0 : offset).take(limit))
          if (overview)
            {
              'id': action['id'],
              'title': action['title'],
              'category': _category(action),
              'available': action['available'],
            }
          else
            action,
      ],
      if (overview) 'hint': '请按类别或关键词查询参数后再执行动作',
    };
    return {
      'isError': false,
      'structuredContent': output,
      'content': [
        {'type': 'text', 'text': jsonEncode(output)},
      ],
    };
  }

  Map<String, Object?> _browserWithAttachments(Map<String, Object?> tool) {
    final schema = tool['inputSchema'] as Map<String, Object?>;
    return {
      ...tool,
      'description':
          '${tool['description']} 聊天附件先用 list_attachments 取得 ID，upload 传 attachmentIds。',
      'inputSchema': {
        ...schema,
        'properties': {
          ...schema['properties'] as Map<String, Object?>,
          'attachmentIds': {
            'type': 'array',
            'maxItems': 16,
            'items': {'type': 'string', 'maxLength': 128},
          },
        },
      },
    };
  }

  Future<Map<String, Object?>> _uploadAttachments(
    Map<String, Object?> args,
    bool Function()? isCancelled,
  ) async {
    final ids = args['attachmentIds'];
    if (args['action'] != 'upload' ||
        args.containsKey('files') ||
        ids is! List ||
        ids.isEmpty ||
        ids.length > 16 ||
        ids.any((id) => id is! String || id.length > 128)) {
      return AiBridge.failure('invalid_arguments', '请提供要上传的附件 ID');
    }
    final listed = browserAttachments
        ?.call()
        .map((attachment) => attachment.id)
        .toSet();
    if (listed == null || !ids.every(listed.contains) || documents == null) {
      return AiBridge.failure('file_unavailable', '请先读取本对话的附件列表');
    }
    final directory = await Directory.systemTemp.createTemp('ecjtu-upload-');
    final folders = <Directory>[];
    final files = <File>[];
    try {
      for (final id in ids.cast<String>()) {
        if (isCancelled?.call() == true)
          return AiBridge.failure('cancelled', '本次上传已取消');
        final attachment = await documents!.lookup(id);
        if (attachment == null || attachment.encodedData.isEmpty) {
          return AiBridge.failure('file_unavailable', '附件原文件当前不可用');
        }
        final folder = await Directory(
          p.join(directory.path, '${folders.length}'),
        ).create();
        folders.add(folder);
        final name = p.windows
            .basename(attachment.summary.name)
            .replaceAll(RegExp(r'[:*?"<>|\x00-\x1F]'), '_')
            .replaceFirst(RegExp(r'[. ]+$'), '');
        final file = File(p.join(folder.path, name.isEmpty ? '附件' : name));
        files.add(file);
        await file.writeAsBytes(base64Decode(attachment.encodedData));
      }
      return await bridge.callTool(AiPlaywrightBrowser.toolName, {
        ...(Map<String, Object?>.of(args)..remove('attachmentIds')),
        'files': files.map((file) => file.path).toList(),
        'bufferFiles': true,
      }, isCancelled: isCancelled);
    } on FileSystemException {
      return AiBridge.failure('file_unavailable', '附件无法用于本次上传');
    } finally {
      for (final entry in [...files, ...folders, directory]) {
        try {
          if (await entry.exists()) await entry.delete();
        } on FileSystemException {
          // The browser can hold a selected file open until it finishes uploading.
        }
      }
    }
  }

  String _category(Map<String, Object?> action) =>
      action['category'] as String? ??
      (action['id']?.toString() ?? '其他').split('.').first;

  static Map<String, Object?> structuredData(Map<String, Object?> result) {
    if (result['structuredContent'] case final Map value) {
      return Map<String, Object?>.from(value);
    }
    for (final block in result['content'] as List? ?? const []) {
      if (block is Map && block['type'] == 'text' && block['text'] is String) {
        try {
          final value = jsonDecode(block['text'] as String);
          if (value is Map) return Map<String, Object?>.from(value);
        } catch (_) {}
      }
    }
    return const {};
  }
}

enum _MessageIntent { none, chat, school, ambiguous }

final _schoolMessage = RegExp(
  r'(?:学校|校园|校内)(?:消息|通知)|(?:标题|title|正文|body)\s*[:：]|(?:标题|title).{0,80}(?:正文|body)|(?:正文|body).{0,80}(?:标题|title)',
);
final _chatMessage = RegExp(
  r'即时聊天|私聊|聊天|通讯录|联系人|私信|(?:给|向|跟|和).{1,48}(?:发(?:一)?(?:条|个)?(?:消息|信息)|说|聊|捎|回复)|\b(?:chat|contacts?|dm)\b',
);
final _anyMessage = RegExp(
  r'消息|信息|会话|\b(?:messages?|messaging|conversations?)\b',
);
final _messageTool = RegExp(
  r'(?:^|[_\s])(?:chat|messages?|messaging|contacts?|conversations?|recipients?)(?:$|[_\s])|聊天|通讯录|联系人|学校消息|应用消息|发送消息',
);

_MessageIntent _messageIntent(String task) {
  if (_schoolMessage.hasMatch(task)) return _MessageIntent.school;
  if (_chatMessage.hasMatch(task)) return _MessageIntent.chat;
  return _anyMessage.hasMatch(task)
      ? _MessageIntent.ambiguous
      : _MessageIntent.none;
}
