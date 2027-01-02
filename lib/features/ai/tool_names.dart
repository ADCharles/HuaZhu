String aiCurrentToolName(String name) =>
    name.startsWith('ecjtu_') ? 'huazhu_${name.substring(6)}' : name;

String aiCanonicalToolName(String name) {
  final short = name.startsWith('huazhu_')
      ? name.substring(7)
      : name.startsWith('ecjtu_')
      ? name.substring(6)
      : name;
  return switch (short) {
    'read_text_file' => 'read',
    'write_text_file' => 'write',
    _ => short,
  };
}

Set<String> aiLegacyToolNames(String canonical) => switch (canonical) {
  'read' => {'read_text_file'},
  'write' => {'write_text_file'},
  _ => const {},
};

const _toolLabels = {
  'workbooks.download': '下载学生手册',
  'workbooks.list': '获取学生手册目录',
  'workbooks.read': '读取学生手册',
  'run_code': '执行网页操作',
  'class_task.options': '查询班级选项',
  'class_task.classes': '查询班级',
  'page.browser': '浏览器状态',
  'no_draft': '暂无草稿',
  'take_screenshot': '获取截图',
  'teacher_schedule.query': '查询教师课表',
  'teacher_assign': '教学任务',
  'credits.query': '查询学分',
  'browser.available': '浏览器可用状态',
  'open_detail': '打开详情',
  'online_learning': '学习通',
  'network_requests': '网络请求',
  'select_option': '选择选项',
  'academic_tools': '教务查询',
  'school_calendar': '校历',
  'smart_work': '智慧学工',
  'leave_draft': '请假草稿',
  'frame_content': '页面内容',
  'notice_detail': '通知详情',
  'schedule_range': '日期范围课程',
  'workbooks.search': '检索学生手册',
  'teacher_schedule': '教师课表',
  'class_schedule': '班级课表',
  'page_not_connected': '页面尚未连接',
  'repeated_failure': '重复操作未成功',
  'calendar_not_ready': '日历尚未就绪',
  'class_task': '课程任务',
  'navigate_back': '网页后退',
  'teacher_schedule.options': '教师课表选项',
  'browser_operation_failed': '网页操作未完成',
  'tool_format': '调用格式有误',
  'invalid_arguments': '参数有误',
  'action_not_approved': '操作未获准',
  'physics_catalog': '查看实验目录',
  'handoff_to_agent': '转交 Agent',
  'get_scores': '获取成绩',
  'analyze_scores': '分析成绩',
  'get_status': '查看应用状态',
  'get_data': '获取数据',
  'get_settings': '读取设置',
  'list_actions': '查找应用功能',
  'invoke_action': '执行应用操作',
  'tool_search': '查找工具',
  'search_web': '联网搜索',
  'search_images': '图片搜索',
  'fetch_url': '读取网页正文',
  'get_app_images': '获取图片',
  'list_accounts': '查看账户',
  'get_account_data': '获取账户数据',
  'get_physics_schema': '查看实验参数',
  'calculate_physics': '计算实验数据',
  'read_document': '读取文档',
  'search_document': '检索文档',
  'playwright_browser': '操作浏览器',
  'list_attachments': '查看附件',
  'list_skills': '查找技能',
  'read_skill': '读取技能',
  'update_plan': '更新计划',
  'reflect': '核对结果',
  'remember': '保存记忆',
  'search_memory': '检索记忆',
  'run_powershell': '运行命令',
  'read_process': '读取命令输出',
  'write_process': '发送命令输入',
  'stop_process': '停止命令',
  'list_processes': '查看运行中的命令',
  'save_document': '保存文件',
  'get_file_environment': '查看文件位置',
  'list_directory': '查看目录',
  'read': '读取文件',
  'write': '保存文件',
  'install_powershell': '准备运行环境',
  'academic.workbooks.list': '获取学生手册目录',
  'academic.workbooks.search': '检索学生手册',
  'academic.workbooks.read': '读取学生手册',
  'academic.workbooks.download': '下载学生手册',
};
String aiToolLabel(String name) =>
    _toolLabels[aiCanonicalToolName(name)] ??
    (name.startsWith('browser_') ? '操作浏览器' : '处理请求');

class AiToolDisplay {
  AiToolDisplay(Iterable<String> names, Map<String, String> actions) {
    labels.addAll(actions);
    for (final entry in actions.entries) {
      final index = entry.key.indexOf('.');
      if (index > 0 && entry.key.indexOf('.', index + 1) > 0) {
        labels.putIfAbsent(entry.key.substring(index + 1), () => entry.value);
      }
    }
    for (final name in names) {
      if (name.startsWith('browser_'))
        labels.putIfAbsent(name.substring(8), () => aiToolLabel(name));
      labels[name] = aiToolLabel(name);
      labels[aiCanonicalToolName(name)] = aiToolLabel(name);
    }
    for (final name in _argumentNames) {
      for (var n = 1; n < name.length; n++) {
        prefixes.add(name.substring(0, n).toLowerCase());
      }
    }
    final aliases = <String, String>{};
    for (final entry in labels.entries) {
      final key = entry.key.toLowerCase();
      if (!key.contains('_') && !key.contains('.')) continue;
      aliases[key] = entry.value;
      if (!key.contains('.') &&
          !key.startsWith('huazhu_') &&
          !key.startsWith('ecjtu_')) {
        aliases['ecjtu_$key'] = entry.value;
        aliases['huazhu_$key'] = entry.value;
      }
    }
    // Match complete names only. The model sometimes writes separators as spaces.
    final keys = aliases.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final key in keys) {
      final words = key.replaceAll('_', ' ');
      spaced[words] = aliases[key]!;
      for (int i = 1; i < words.length; i++) {
        prefixes.add(words.substring(0, i));
      }
    }
    final alternatives = keys
        .map((key) => RegExp.escape(key).replaceAll('_', r'[ _\t]+'))
        .join('|');
    pattern = RegExp(
      r'(?<![a-z0-9_])(?:functions\.|tools\.)?('
      '$alternatives'
      r')(?![a-z0-9_])',
      caseSensitive: false,
    );
  }
  final labels = <String, String>{..._toolLabels};
  late final RegExp pattern;
  final spaced = <String, String>{};
  final prefixes = <String>{'functions.', 'tools.'};
  static final _separator = RegExp(r'[ _\t]+');
  static final _tail = RegExp(
    r'[a-zA-Z0-9_.]+(?:[ \t]+[a-zA-Z0-9_.]+){0,6}[ \t]*$',
  );
  static final _sentence = RegExp(
    r'.+?(?:[。！？；!?\n]|\.(?=\s|$)|$)|\n',
    dotAll: true,
  );
  static final _dispatch = RegExp(
    r"\b(?:let(?:'s| me)|i (?:should|can|could|will|might|need to)|i'll|we (?:should|can|could)) "
    r"(?:(?:first|also|just|now|try|want to) )*(?:call|invoke|fetch(?:ing)?|use|query|read|check|run|do)\b|"
    r'\b(?:in parallel|available tools?|tool (?:list|call|search)|with tools|status/date)\b|'
    r'\b(?:year|date|term|source|action|limit)\s*=\s*\S+',
    caseSensitive: false,
  );
  static final _englishCall = RegExp(
    r'\b(?:use|read|action|fetch|invoke|try|call|query|tool|via|check|run)\b',
    caseSensitive: false,
  );
  static final _planning = RegExp(
    r'工具(?:列表|清单|目录|选择|调用|参数)|(?:什么|哪些|哪个|可用的?|[选用找调])工具|'
    r'调用(?:什么|哪个|哪些|几次)|(?:能否|能不能|可以|并行|串行|直接|同时|怎么|如何)(?:直接)?调用|'
    r'^(?:(?:那|那么)?我来做|先并行)[。！]?$',
  );
  static final _evidence = RegExp(r'结果|显示|返回|失败|成功|发现|确认|已经|查到|得到|错误|未能');
  static final _toolContext = RegExp(
    r'并行|串行|工具|调用|参数|字段|需要|可以用|先用|尝试|可用|查找工具|转交 Agent|^(?:我|让|先|再|用|直接|要不要)',
  );
  late final _searchLabel = RegExp(
    labels.values.where((v) => v.length >= 4).toSet().map(RegExp.escape).join('|'),
  );
  static final _possibleCall = RegExp(r'调用|工具|查询|并行|参数|字段');
  static const _argumentNames = [
    'query', 'fromDate', 'fromData', 'toDate', 'toData', 'earlyOnly', 'actionId',
  ];
  static final _fields = RegExp(
    r'(?<![a-z0-9_])(?:' +
        _argumentNames.map((name) => name.replaceAllMapped(
          RegExp('[A-Z]'), (m) => '[ _]?${m[0]}',
        )).join('|') +
        r')(?![a-z0-9_])',
    caseSensitive: false,
  );
  static final _invocation = RegExp(
    r'^(?:我|我们|先|接下来|现在|可以|需要|应该|打算|准备|尝试|再|让|看看|直接|要|去|用|来|调用|使用|选择|工具|函数|可用|[，,、：:\s]){1,25}$',
  );
  static String _normal(String s) =>
      s.toLowerCase().replaceAll(_separator, ' ');

  String reasoning(String text, {bool streaming = false}) {
    final result = StringBuffer();
    for (final part in _sentence.allMatches(text)) {
      final line = part[0]!;
      final start = line.trimLeft().replaceFirst(RegExp(r'^[-*#\d.、 ]+'), '');
      if (streaming && part.end == text.length &&
          (_invocation.hasMatch(start) || _possibleCall.hasMatch(start)) &&
          !RegExp(r'[。！？；!?\n]$').hasMatch(line)) {
        continue;
      }
      final command = pattern.firstMatch(start) ?? _searchLabel.firstMatch(start);
      if (_fields.hasMatch(start)) continue;
      if (!_evidence.hasMatch(start)) {
        if (_dispatch.hasMatch(start) ||
            (command != null && _englishCall.hasMatch(start))) continue;
        if (_planning.hasMatch(start)) continue;
        if (command != null) {
          final before = start.substring(0, command.start).replaceAll('\x60', '').trim();
          if (before.isEmpty || _invocation.hasMatch(before) || _toolContext.hasMatch(start)) {
            continue;
          }
        }
      }
      result.write(line);
    }
    return visible(result.toString(), streaming: streaming).trim();
  }

  static final _memoryReference = RegExp(
    r'(?:根据|依据|按照|从|结合|查看|阅读|提供的|上面的|之前的)?(?:上下文压缩|压缩后的?上下文|对话记忆|对话摘要|历史摘要|上下文摘要|压缩摘要|前文摘要|conversation summary|compacted context)(?:中|里|来看|显示|提到|指出|可知)*',
    caseSensitive: false,
  );
  String visible(String text, {bool streaming = false}) {
    text = text.replaceAll(_memoryReference, '此前对话');
    if (streaming) {
      final offset = text.length > 128 ? text.length - 128 : 0;
      final tail = _tail.firstMatch(text.substring(offset));
      if (tail != null) {
        for (final word in RegExp(
          r'(?:^|[ \t]+)(?=[a-zA-Z_])',
        ).allMatches(tail[0]!)) {
          final start = offset + tail.start + word.end;
          final suffix = _normal(text.substring(start));
          if (prefixes.contains(
                suffix.replaceFirst(RegExp(r'^(functions|tools)\.'), ''),
              ) ||
              prefixes.contains(suffix)) {
            text = text.substring(0, start);
            break;
          }
        }
      }
    }
    return text.replaceAllMapped(pattern, (m) {
      final token = m[1]!;
      // Leave ordinary English prose and resource paths intact.
      if (m.start > 0 && '/\\'.contains(text[m.start - 1])) return m[0]!;
      if (token.contains(' ') &&
          !token.contains('_') &&
          m.start > 0 &&
          !RegExp(
            r'[\u3400-\u9fff]|tool|call|huazhu|ecjtu',
            caseSensitive: false,
          ).hasMatch(text)) {
        return m[0]!;
      }
      return spaced[_normal(token)]!;
    });
  }
}
