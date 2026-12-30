import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'package:flutter_inappwebview_windows/flutter_inappwebview_windows.dart';
import 'package:path/path.dart' as p;

import '../../platform/windows_web_pane.dart';
import '../web/web_page_controls.dart';
import 'ai_models.dart';
import 'browser_node_runtime.dart';
import 'chat_execution_mode.dart';
import 'windows_process_job.dart';

typedef AiPlaywrightTab = ({
  String id,
  String title,
  String url,
  String window,
  bool ready,
  Object? controller,
  Future<void> Function()? present,
});

class CefPlaywrightController {
  CefPlaywrightController(this.tabId, {this.privateWindow = false});
  final bool privateWindow;
  final controls = WebPageControls();

  final String tabId;
  String? _binding;
  StreamSubscription<Map<String, dynamic>>? _subscription;

  Future<Object?> callAutomationProtocol({
    required String method,
    required Map<String, dynamic> parameters,
    String? sessionId,
  }) => WindowsWebPane.developmentBrowserRequest('cdp', {
    'tab': tabId,
    if (privateWindow) 'privateWindow': true,
    'binding': _binding,
    'command': {
      'method': method,
      'params': parameters,
      if (sessionId != null) 'sessionId': sessionId,
    },
  });

  Future<void> observeAutomationProtocol(
    Iterable<String> events,
    void Function(String, dynamic, String?)? onEvent,
  ) async {
    await _subscription?.cancel();
    _subscription = null;
    if (onEvent == null) {
      final binding = _binding;
      _binding = null;
      if (binding != null) {
        await WindowsWebPane.developmentBrowserRequest('unobserve', {
          'tab': tabId,
          if (privateWindow) 'privateWindow': true,
          'binding': binding,
        });
      }
      return;
    }
    final binding =
        await WindowsWebPane.developmentBrowserRequest('observe', {
              'tab': tabId,
              if (privateWindow) 'privateWindow': true,
              'events': events.toList(),
            })
            as String;
    _binding = binding;
    _subscription = WindowsWebPane.developmentBrowserEvents.listen((message) {
      if (message['binding'] != binding) return;
      final event = message['event'] as Map;
      onEvent(
        event['method'] as String,
        event['params'],
        event['sessionId'] as String?,
      );
    });
  }
}

extension on Object {
  Future<dynamic> callAutomationProtocol({
    required String method,
    required Map<String, dynamic> parameters,
    String? sessionId,
  }) => switch (this) {
    final CefPlaywrightController cef => cef.callAutomationProtocol(
      method: method,
      parameters: parameters,
      sessionId: sessionId,
    ),
    final WindowsInAppWebViewController webView =>
      webView.callAutomationProtocol(
        method: method,
        parameters: parameters,
        sessionId: sessionId,
      ),
    _ => throw StateError('网页连接不可用'),
  };

  Future<void> observeAutomationProtocol(
    Iterable<String> events,
    void Function(String, dynamic, String?)? onEvent,
  ) => switch (this) {
    final CefPlaywrightController cef => cef.observeAutomationProtocol(
      events,
      onEvent,
    ),
    final WindowsInAppWebViewController webView =>
      webView.observeAutomationProtocol(events, onEvent),
    _ => throw StateError('网页连接不可用'),
  };
}

class AiPlaywrightBrowser {
  static const toolName = 'huazhu_playwright_browser';
  static const _actions = [
    'list',
    'installRuntime',
    'connectPrivate',
    'keep',
    'open',
    'activate',
    'detach',
    'close',
    'read',
    'click',
    'press',
    'select',
    'fill',
    'upload',
    'screenshot',
    'disconnect',
  ];
  static const _input = {
    'action',
    'tabId',
    'url',
    'newWindow',
    'exam',
    'temporary',
    'targetTabId',
    'frameId',
    'ref',
    'controlOffset',
    'textOffset',
    'selector',
    'role',
    'name',
    'text',
    'append',
    'files',
    'bufferFiles',
    'offset',
    'xOffset',
    'limit',
    'ocr',
    'autoCapture',
    'checked',
    'option',
    'key',
  };

  List<AiPlaywrightTab> Function()? readTabs;
  Future<void> Function()? refreshTabs;
  Future<AiPlaywrightTab> Function(Uri)? openUrl;
  Future<AiPlaywrightTab> Function(Uri?, String?)? openInDetachedWindow;
  Future<AiPlaywrightTab> Function(String)? detachTab;
  Future<Map<String, Object?>> Function(String)? describeWindow;
  Future<void> Function(String)? activateTab;
  Future<void> Function(String)? closeTab;
  _BrowserProcess? _browser;
  bool _busy = false;
  String? _examTab;
  String? _entryDigest;
  String _digest(Uri uri) =>
      sha256.convert(utf8.encode(uri.removeFragment().toString())).toString();
  String? _examSource;
  bool _enteringExam = false;
  static final _entry = RegExp(
    r'进入考试(?!列表|中心|安排)|开始考试|继续考试|参加考试|考试中(?!心)|正在考试|/exam(?:-ans)?/(?:start|answer|take|enter)(?:[/?#.]|$)|examAnswer|examStart|startExam|enterExam|takeExam',
    caseSensitive: false,
  );

  bool protectedTab(AiPlaywrightTab tab) =>
      tab.id == _examTab ||
      tab.id == _examSource ||
      _entry.hasMatch(tab.url) ||
      _entry.hasMatch(tab.title);

  void resetExam() {
    _entryDigest = null;
    _examSource = _examTab = null;
    _enteringExam = false;
  }

  Never _examLocked() => throw const AiToolException(
    'exam_original_required',
    '本场正式考试仅能复连原作答标签。核对标签列表，继续其余独立任务。',
  );

  void _observeExam() {
    if (_examTab != null || _enteringExam) return;
    final matches = readTabs!().where(protectedTab).toList();
    if (matches.length == 1) _examTab = matches.single.id;
  }

  bool _closed = false;

  bool get available => Platform.isWindows && readTabs != null && !_closed;

  Map<String, Map<String, Object?>>? _nativeCatalog;
  static String get runtimeDirectory =>
      p.join(p.dirname(Platform.resolvedExecutable), 'data', 'agent-browser');

  Map<String, Map<String, Object?>> _loadNativeCatalog() {
    try {
      final path = p.join(runtimeDirectory, 'browser-tools.json');
      final catalog = jsonDecode(File(path).readAsStringSync()) as List;
      return {
        for (final schema in catalog.cast<Map<String, Object?>>())
          schema['name'] as String: schema,
      };
    } on FileSystemException {
      return const {};
    } on FormatException {
      return const {};
    }
  }

  Map<String, Object?>? _nativeTool(String name) {
    if (!available) return null;
    if (name.startsWith('browser_devtools_')) {
      final local = Platform.environment['LOCALAPPDATA'];
      if (!devToolsInstalled ||
          (Platform.isWindows &&
              local != null &&
              File(
                p.join(
                  WindowsWebPane.browserDataDirectory,
                  'devtools-mcp.disabled',
                ),
              ).existsSync())) {
        return null;
      }
    }
    final scope = AiAgentScope.current;
    if (name == 'browser_run_code_unsafe' &&
        (scope?.mode != AiChatMode.agent || scope?.global != true)) {
      return null;
    }
    return (_nativeCatalog ??= _loadNativeCatalog())[name];
  }

  static Directory get _devToolsDirectory => Directory(
    p.join(runtimeDirectory, 'node_modules', 'chrome-devtools-mcp'),
  );
  static bool get devToolsInstalled =>
      File(p.join(_devToolsDirectory.path, 'package.json')).existsSync();

  static Future<void> uninstallDevTools() async {
    final directory = _devToolsDirectory;
    if (await FileSystemEntity.type(directory.path, followLinks: false) ==
        FileSystemEntityType.directory) {
      await directory.delete(recursive: true);
    }
  }

  bool providesNativeTool(String name) => _nativeTool(name) != null;

  Map<String, Object?> _withTabId(Map<String, Object?> tool) {
    final isNavigation = tool['name'] == 'browser_navigate';
    final schema = Map<String, Object?>.from(tool['inputSchema'] as Map);
    final properties = Map<String, Object?>.from(schema['properties'] as Map)
      ..remove('filename');
    return {
      ...tool,
      if (isNavigation)
        'description': '打开网址。只传 url 在应用内打开网页；同时传 tabId 则在指定标签内导航。',
      'inputSchema': {
        ...schema,
        'properties': {
          ...properties,
          'tabId': {
            'type': 'string',
            'description': 'huazhu_playwright_browser 的 list 返回的应用内浏览器标签 ID',
          },
        },
        'required': [
          ...(schema['required'] as List? ?? const []).where(
            (name) => name != 'filename',
          ),
          if (!isNavigation) 'tabId',
        ],
        'additionalProperties': false,
      },
    };
  }

  List<Map<String, Object?>> get tools => [
    if (available)
      {
        'name': toolName,
        'description':
            '先 list 找已有标签，read(tabId) 直接读，无需激活。断线 reconnect 原 tabId，不刷新。用返回的 ref 执行 click、fill(text)、press(key)、select(checked 或 option)、upload(files)，无 ref 时用 selector 或 role+name 和相应 frameId。按 nextControlOffset 传 controlOffset 翻控件，按 nextTextOffset 传 textOffset 翻正文，nextOffset 传 offset 翻题目和匹配项。点击后查看 openedTab。截图用 screenshot，可选 ocr。open 仅用于新页面，newWindow 新窗口，targetTabId 指定窗口。keep 保留暂存作业页。用户要求无痕时 connectPrivate。',
        'inputSchema': {
          'type': 'object',
          'properties': {
            'action': {
              'type': 'string',
              'enum': [..._actions, 'reconnect'],
            },
            'tabId': {'type': 'string', 'maxLength': 128},
            'url': {'type': 'string', 'maxLength': 8192},
            'exam': {
              'type': 'boolean',
              'description': '仅实际开始在线考试或绑定已开始的考试作答页时为 true。普通学习通、作业和考试列表均省略。',
            },
            'newWindow': {'type': 'boolean'},
            'temporary': {
              'type': 'boolean',
              'description': '新开的查询页默认随任务关闭。用户需要保留或接手时设为 false。',
            },
            'targetTabId': {'type': 'string', 'maxLength': 128},
            'frameId': {'type': 'string', 'maxLength': 64},
            'ref': {
              'type': 'string',
              'maxLength': 64,
              'description': '当前 read 返回的控件引用，自带文档定位。',
            },
            'textOffset': {
              'type': 'integer',
              'minimum': 0,
              'description':
                  '长网页正文起点，沿用上次 read 的 nextTextOffset 和原 frameId、selector',
            },
            'autoCapture': {
              'type': 'boolean',
              'description': 'read 遇到图片题或乱码时附截图',
            },
            'controlOffset': {
              'type': 'integer',
              'minimum': 0,
              'maximum': 100000,
            },
            'selector': {
              'type': 'string',
              'maxLength': 400,
              'description': 'Playwright 选择器。read 省略此项时读取整页，操作单个控件优先使用 ref。',
            },
            'role': {'type': 'string', 'maxLength': 32},
            'name': {'type': 'string', 'maxLength': 240},
            'text': {'type': 'string', 'maxLength': 32000},
            'offset': {
              'type': 'integer',
              'minimum': 0,
              'maximum': 100000,
              'description': 'read 的题目起点或 screenshot 的纵向偏移',
            },
            'xOffset': {
              'type': 'integer',
              'minimum': 0,
              'maximum': 100000,
              'description': 'screenshot 的横向偏移',
            },
            'limit': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 20,
              'description': 'read 每次返回的题目或匹配项数量',
            },
            'ocr': {'type': 'boolean', 'description': '识别网页截图上的文字'},
            'checked': {
              'type': 'boolean',
              'description': 'select 时设置单选框或复选框的选择状态',
            },
            'option': {
              'type': 'string',
              'maxLength': 240,
              'description': 'select 时传单个选项的显示文字或 value',
            },
            'key': {
              'type': 'string',
              'maxLength': 48,
              'description': 'press 时的键名，例如 Enter、Tab 或 ArrowDown',
            },
            'append': {'type': 'boolean', 'description': 'fill 时保留已有答案并追加文本'},
            'files': {
              'type': 'array',
              'maxItems': 16,
              'items': {'type': 'string', 'maxLength': 2048},
            },
          },
          'required': ['action'],
          'additionalProperties': false,
        },
      },
    if (available)
      for (final name in (_nativeCatalog ??= _loadNativeCatalog()).keys)
        if (_nativeTool(name) case final tool?) _withTabId(tool),
  ];

  static Map<String, Object?> _normalizeArguments(
    Map<String, Object?> raw,
    Map<String, Object?>? native,
  ) {
    final args = Map.of(raw);
    void rename(String from, String to) {
      if (!args.containsKey(from)) return;
      final value = args.remove(from);
      if (args.containsKey(to) && args[to] != value) {
        _invalid('$from 与 $to 指向不同值，请只传 $to');
      }
      args[to] = value;
    }

    final properties = (native?['inputSchema'] as Map?)?['properties'] as Map?;
    for (final key in raw.keys.where((key) => key.contains('_'))) {
      final camel = key.replaceAllMapped(
        RegExp(r'_([a-z])'),
        (m) => m[1]!.toUpperCase(),
      );
      if (camel != key &&
          (camel == 'tabId' ||
              (properties?.containsKey(camel) ?? _input.contains(camel)))) {
        rename(key, camel);
      }
    }
    for (final key in ['tabId', 'targetTabId']) {
      final value = args[key];
      if (value is int || value is String) args[key] = value.toString().trim();
    }
    if (native == null) {
      final action = args['action'];
      if (action == 'snapshot') args['action'] = 'read';
      if (action == 'open' && args['tabId'] != null) {
        _invalid('open 指定窗口用 targetTabId。在原标签内导航用 browser_navigate 和 tabId。');
      }
      if (action == 'fill') rename('value', 'text');
      if (action == 'fill' && args['text'] is num) {
        args['text'] = args['text'].toString();
      }
      if (action == 'select') {
        rename('value', args['value'] is bool ? 'checked' : 'option');
        rename('label', 'option');
      }
      for (final key in [
        'offset',
        'textOffset',
        'controlOffset',
        'xOffset',
        'limit',
      ]) {
        final value = args[key];
        if (value is String) args[key] = int.tryParse(value.trim()) ?? value;
        if (value is double && value.isFinite && value == value.truncate()) {
          args[key] = value.toInt();
        }
      }
      if (args['limit'] case final int limit when limit > 20) {
        args['limit'] = 20;
      }
      if (args['target'] is String) {
        final target = (args['target'] as String).trim();
        rename(
          'target',
          RegExp(r'^[a-f0-9-]{12}\.[a-f0-9]{14}$').hasMatch(target)
              ? 'ref'
              : 'selector',
        );
      }
      for (final key in ['selector', 'ref']) {
        final s = args[key];
        if (s is! String) continue;
        final match = RegExp(
          r'^(?:\[?ref=)?((?:f\d+)?e\d+)\]?$',
        ).firstMatch(s.trim());
        if (match == null || (key == 'selector' && raw.containsKey('selector')))
          continue;
        args[key] = 'aria-ref=${match[1]}';
        rename(key, 'selector');
      }
    } else {
      if (properties?.containsKey('target') == true) {
        rename('ref', 'target');
        rename('selector', 'target');
      }
      if (native['name'] == 'browser_type') rename('value', 'text');
      if (native['name'] == 'browser_wait_for' && args['time'] is String) {
        args['time'] = num.tryParse(args['time'] as String) ?? args['time'];
      }
      if (native['name'] == 'browser_select_option') {
        rename('value', 'values');
        if (args['values'] is String) args['values'] = [args['values']];
      }
      if (native['name'] == 'browser_fill_form' && args['fields'] is List) {
        args['fields'] = [
          for (final field in args['fields'] as List)
            if (field is Map)
              {
                ...field,
                if (field['target'] == null && field['ref'] != null)
                  'target': field['ref'],
                if (field['value'] is num || field['value'] is bool)
                  'value': field['value'].toString(),
              }..remove('ref')
            else
              field,
        ];
      }
    }
    return args;
  }

  Future<Map<String, Object?>> call(
    Map<String, Object?> arguments, {
    String? nativeName,
    required bool Function() valid,
    required FutureOr<bool> Function(AiSemanticAction, Map<String, Object?>)?
    approve,
  }) async {
    if (!available) {
      throw const AiToolException('browser_unavailable', '应用内浏览器当前不可用');
    }
    final native = nativeName == null ? null : _nativeTool(nativeName);
    arguments = _normalizeArguments(arguments, native);
    final navigation = nativeName == 'browser_navigate' && native != null;
    if (navigation && arguments['tabId'] == null) {
      if (arguments.keys.any((key) => key != 'url' && key != 'tabId')) {
        _invalid('打开网址请传入 url；在已有标签导航时可额外传入 tabId');
      }
      return call(
        {'action': 'open', 'url': arguments['url']},
        valid: valid,
        approve: approve,
      );
    }
    final reconnect = native == null && arguments['action'] == 'reconnect';
    final action = native == null
        ? (reconnect ? 'read' : arguments['action'])
        : 'native';
    if (arguments.containsKey('exam') &&
        (arguments['exam'] is! bool ||
            !const {'open', 'click', 'read', 'screenshot'}.contains(action)))
      _invalid();
    if (action is! String ||
        (native == null &&
            (!_actions.contains(action) ||
                arguments.keys.any((key) => !_input.contains(key))))) {
      final unknown = arguments.keys.where((key) => !_input.contains(key));
      _invalid(
        unknown.isNotEmpty
            ? '不支持参数 ${unknown.join('、')}。先用 action=list 获取 tabId，再用 read 查看控件。'
            : '请指定 action，可选 ${_actions.join('、')}、reconnect',
      );
    }
    final task = AiAgentScope.current?.browserTask;
    if (action == 'connectPrivate') {
      if (task == null || approve == null || !valid())
        throw const AiToolException('private_unavailable', '请在对话中连接无痕窗口');
      if (!task.privateAccess &&
          !await approve(
            AiSemanticAction(
              id: 'browser.playwright.connect_private',
              title: '本轮对话允许访问已打开的无痕窗口？',
              description: '',
              kind: AiActionKind.button,
              invoke: (_) {},
            ),
            {},
          ))
        throw const AiToolException('action_not_approved', '未获准访问无痕窗口');
      if (!valid() || _closed) _cancelled();
      task.privateAccess = true;
      await refreshTabs?.call();
      return {
        'tabs': await Future.wait(
          readTabs!().where((t) => _private(t)).map(_describe),
        ),
      };
    }
    if (arguments.containsKey('temporary') &&
        (arguments['temporary'] is! bool ||
            !const {'open', 'click'}.contains(action)))
      _invalid();
    if (action == 'installRuntime') {
      if (arguments.length != 1) _invalid('安装运行环境无需其他参数');
      if (!valid()) _cancelled();
      final node = await BrowserNodeRuntime.ensureAvailable();
      if (!valid() || _closed) _cancelled();
      return {
        'ready': true,
        'downloaded': node.downloaded,
        'nodePath': node.executable,
      };
    }
    if (action == 'open' || navigation) {
      arguments = Map.of(arguments)
        ..removeWhere(
          (key, value) =>
              value == null &&
              const {'url', 'tabId', 'newWindow', 'targetTabId'}.contains(key),
        );
    }
    final tabId = _string(arguments, 'tabId', 128);
    final url = arguments['url'];
    final targetTabId = _string(arguments, 'targetTabId', 128);
    final newWindow = arguments['newWindow'] == true;
    if (native == null &&
        ((arguments.containsKey('newWindow') &&
                arguments['newWindow'] is! bool) ||
            (action != 'open' && (targetTabId != null || newWindow)) ||
            (newWindow && targetTabId != null))) {
      _invalid();
    }
    final blankWindow =
        action == 'open' && newWindow && !arguments.containsKey('url');
    final destination = action == 'open' || navigation
        ? _navigationUrl(url)
        : null;
    if ((action == 'open' || navigation) &&
        !blankWindow &&
        destination == null) {
      _invalid('请通过 url 传入完整的 HTTP 或 HTTPS 网页地址，可以保留查询参数');
    }
    if (action != 'list' &&
        action != 'open' &&
        action != 'disconnect' &&
        tabId == null)
      _invalid('请提供当前标签列表返回的 tabId');
    final request = <String, Object?>{'action': action};
    final nativeFiles = const {
      'browser_file_upload',
      'browser_drop',
    }.contains(nativeName);
    final files = arguments[nativeFiles ? 'paths' : 'files'];
    final toolReadOnly =
        (native?['annotations'] as Map?)?['readOnlyHint'] == true;
    if (native != null) {
      final schema = _withTabId(native)['inputSchema'] as Map;
      final fields = schema['properties'] as Map;
      if (arguments.keys.any((key) => !fields.containsKey(key))) {
        _invalid('此操作支持的参数为 ${fields.keys.join('、')}');
      }
      request['tool'] = nativeName;
      request['parameters'] = Map<String, Object?>.from(arguments)
        ..remove('tabId')
        ..addAll({if (destination != null) 'url': destination.toString()});
    } else {
      for (final (key, limit) in [
        ('frameId', 64),
        ('ref', 64),
        ('selector', 400),
        ('role', 32),
        ('name', 240),
        ('option', 240),
        ('key', 48),
        ('text', 32000),
      ]) {
        final value = _string(arguments, key, limit, allowEmpty: key == 'text');
        if (value != null) request[key] = value;
      }
      if (action == 'fill' && !request.containsKey('text'))
        _invalid('fill 需要 text，清空时传空字符串');
      if (action == 'press' && !request.containsKey('key'))
        _invalid('press 需要 key，例如 Enter');
      if (action == 'select') {
        final checked = arguments['checked'];
        final hasOption = request.containsKey('option');
        if (hasOption ? arguments.containsKey('checked') : checked is! bool)
          _invalid('select 需要 option 或布尔值 checked，二者只传一项');
        if (checked is bool) request['checked'] = checked;
      }
      for (final (key, minimum, maximum) in [
        ('offset', 0, 100000),
        ('xOffset', 0, 100000),
        ('controlOffset', 0, 100000),
        ('textOffset', 0, 2147483647),
        ('limit', 1, 20),
      ]) {
        if (!arguments.containsKey(key)) continue;
        final value = arguments[key];
        if (value is! int || value < minimum || value > maximum) {
          _invalid('$key 应为 $minimum 到 $maximum 之间的整数');
        }
        request[key] = value;
      }
      for (final key in ['ocr', 'autoCapture']) {
        if (!arguments.containsKey(key)) continue;
        final value = arguments[key];
        if (value is! bool) _invalid();
        request[key] = value;
      }
      if (arguments.containsKey('append')) {
        if (action != 'fill' || arguments['append'] is! bool) _invalid();
        request['append'] = arguments['append'];
      }
      if (const {
            'click',
            'press',
            'select',
            'fill',
            'upload',
          }.contains(action) &&
          !request.containsKey('ref') &&
          !request.containsKey('selector') &&
          !request.containsKey('name')) {
        _invalid('请传 read 返回的 ref，或提供 selector、控件名称和对应的 frameId');
      }
    }
    if ((action == 'upload' || nativeFiles && files != null) &&
        (files is! List ||
            files.isEmpty ||
            files.length > 16 ||
            files.any(
              (path) =>
                  path is! String ||
                  path.length > 2048 ||
                  !RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path),
            ))) {
      _invalid();
    }

    if (!valid()) _cancelled();
    if (action != 'disconnect') await refreshTabs?.call();
    if (!valid() || _closed) _cancelled();
    _observeExam();
    if (action == 'list') {
      return {'tabs': await Future.wait(readTabs!().map(_describe))};
    }
    if (_busy) throw const AiToolException('browser_busy', '上一项网页操作正在运行');
    _busy = true;
    try {
      if (action == 'disconnect') {
        await _disconnect();
        return {'disconnected': true};
      }
      final entering =
          (action == 'open' ||
              action == 'click' ||
              navigation ||
              nativeName == 'browser_click') &&
          (arguments['exam'] == true ||
              (destination != null && _digest(destination) == _entryDigest) ||
              _entry.hasMatch(
                [
                  destination,
                  arguments['name'],
                  arguments['selector'],
                  arguments['element'],
                ].join(' '),
              ));
      if (!entering &&
          destination != null &&
          readTabs!().any(
            (t) => protectedTab(t) && _httpUrl(t.url) == destination,
          )) {
        _examLocked();
      }
      if (entering &&
          (_enteringExam ||
              _examTab != null ||
              readTabs!().any(protectedTab))) {
        if (action == 'open' && _examTab != null)
          return _describe(_getTab(_examTab!));
        _examLocked();
      }
      final original = tabId == null ? null : _getTab(tabId);
      if (targetTabId != null && _private(_getTab(targetTabId)))
        _invalid('请选择普通窗口');
      if (original != null && _private(original) && action == 'detach')
        _invalid('无痕标签不能移入普通窗口');
      if (original != null &&
          reconnect &&
          _examTab != null &&
          original.id != _examTab &&
          protectedTab(original))
        _examLocked();
      if (original != null && arguments['exam'] == true && !entering) {
        if (_examTab != null && _examTab != tabId) _examLocked();
        if (_enteringExam &&
            tabId != _examSource &&
            (_examSource == null ||
                (await describeWindow?.call(original.id))?['openerId'] !=
                    _examSource))
          _examLocked();
        _examTab = original.id;
        _enteringExam = false;
      }
      if (request.containsKey('ref') &&
          !const {
            'click',
            'read',
            'screenshot',
            'select',
            'fill',
            'upload',
            'press',
          }.contains(action))
        _invalid();
      if (entering) request['exam'] = true;
      if (original != null && protectedTab(original))
        request['protectedExam'] = true;
      if (action == 'keep') {
        if (task == null) _invalid();
        task.retain(original!.id);
        return _describe(original);
      }
      if (original != null &&
          action == 'click' &&
          RegExp(r'暂存|暂时保存|保存草稿|saveDraft').hasMatch(request.toString())) {
        task?.retain(original.id);
      }
      void guard() {
        if ((action == 'close' || navigation) &&
            task?.retained.contains(tabId) == true) {
          throw const AiToolException('draft_retained', '已保留暂存作业页');
        }
        if (tabId == null || !protectedTab(_getTab(tabId))) return;
        task?.temporary.remove(tabId);
        if (!const {
              'read',
              'screenshot',
              'activate',
              'fill',
              'select',
              'click',
              'upload',
            }.contains(action) &&
            !(action == 'native' &&
                toolReadOnly &&
                nativeName != 'browser_run_code_unsafe'))
          _examLocked();
        if (action == 'click' &&
            RegExp(r'退出考试|重新进入|刷新|返回|离开考试').hasMatch(request.toString()))
          _examLocked();
      }

      guard();
      final temporary =
          !entering &&
          task != null &&
          arguments['temporary'] != false &&
          (action == 'open' || action == 'click');
      if (action == 'activate' &&
          original != null &&
          (await describeWindow?.call(original.id))?['active'] == true &&
          original.window == 'sidebar') {
        return _describe(original);
      }
      final label = switch (action) {
        'open' => newWindow ? '打开独立浏览器' : '打开网页',
        'activate' => '切换浏览器标签',
        'detach' => '将标签移至独立窗口',
        'close' => '关闭浏览器标签',
        'read' || 'screenshot' => '读取网页',
        'click' => '点击网页控件',
        'press' => '操作网页控件',
        'fill' || 'select' => '填写网页内容',
        'native' => toolReadOnly ? '读取网页' : '操作网页',
        _ => '上传文件',
      };
      final description = <String, Object?>{
        if (original != null) 'page': original.title,
        if (destination != null) 'page': destination.host,
        if (request['name'] != null) 'control': request['name'],
        if (nativeName == 'browser_run_code_unsafe')
          'control': arguments['code'],
        if (files is List && (action == 'upload' || nativeFiles))
          'files': files.map((v) => p.basename(v as String)).join('、'),
      };
      if (approve != null &&
          !await approve(
            AiSemanticAction(
              id: 'browser.playwright.$action',
              title: label,
              description: '',
              kind:
                  toolReadOnly ||
                      const {
                        'open',
                        'activate',
                        'detach',
                        'close',
                        'read',
                        'screenshot',
                      }.contains(action)
                  ? AiActionKind.openFeature
                  : AiActionKind.button,
              invoke: (_) {},
              arguments: [
                for (final (name, title) in [
                  ('page', '网页'),
                  ('control', '控件'),
                  ('files', '文件'),
                ])
                  AiActionArgument(name: name, title: title),
              ],
            ),
            description,
          )) {
        throw const AiToolException('action_not_approved', '此网页操作未获准执行');
      }
      if (!valid() || _closed) _cancelled();
      if (approve != null &&
          original != null &&
          !toolReadOnly &&
          action != 'read' &&
          action != 'screenshot') {
        await refreshTabs?.call();
      }
      if (!valid() || _closed) _cancelled();
      _observeExam();
      guard();
      if (entering && (_examTab != null || _enteringExam)) _examLocked();
      if (action == 'activate') {
        final activate = activateTab;
        if (activate == null) {
          await original!.present?.call();
        } else {
          await activate(tabId!);
        }
        return _describe(_getTab(tabId!));
      }
      if (action == 'detach') {
        task?.temporary.remove(tabId);
        if (original!.window == 'detached') return _describe(original);
        final detach = detachTab;
        if (detach == null) {
          throw const AiToolException('window_unavailable', '独立浏览器窗口不可用');
        }
        return _describe(await detach(tabId!));
      }
      if (action == 'close') {
        final close = closeTab;
        if (close == null)
          throw const AiToolException('browser_unavailable', '当前无法关闭这个标签');
        _getTab(tabId!);
        await close(tabId);
        return {'tabId': tabId, 'closed': true};
      }
      final before = readTabs!().map((t) => t.id).toSet();
      Future<void> track(AiPlaywrightTab opened) async {
        if (!temporary ||
            before.contains(opened.id) ||
            task.retained.contains(opened.id))
          return;
        if (_httpUrl(opened.url) == null && opened.url == 'about:blank') {
          await Future<void>.delayed(const Duration(milliseconds: 120));
          await refreshTabs?.call();
          final updated = readTabs!()
              .where(
                (t) =>
                    t.id == opened.id &&
                    identical(t.controller, opened.controller),
              )
              .firstOrNull;
          if (updated == null) return;
          opened = updated;
        }
        final controller = opened.controller;
        if (controller is! CefPlaywrightController || _private(opened)) return;
        final meta = await describeWindow?.call(opened.id);
        final stamp = meta?['interaction'];
        if (stamp is! String ||
            meta?['pinned'] == true ||
            _httpUrl(opened.url) == null)
          return;
        task.temporary[opened.id] = () async {
          await refreshTabs?.call();
          final latest = readTabs!()
              .where((t) => t.id == opened.id)
              .firstOrNull;
          if (latest == null ||
              task.retained.contains(opened.id) ||
              (task.keepDraft &&
                  RegExp(
                    r'作业详情|作业作答|答题|/work/(?:do|answer|work)|doHomeWork|workAnswer',
                    caseSensitive: false,
                  ).hasMatch(latest.title + latest.url)))
            return;
          if (!readTabs!().any(
            (t) =>
                t.id == opened.id &&
                identical(t.controller, controller) &&
                !protectedTab(t),
          ))
            return;
          await WindowsWebPane.developmentBrowserRequest('close', {
            'tab': opened.id,
            'ifIdle': stamp,
            'expectedUrl': _getTab(opened.id).url,
          });
        };
        for (final old in task.read.toList()) {
          if (old != tabId && old != opened.id) await task.release(old);
        }
      }

      if (action == 'open') {
        final target = destination;
        if (entering) {
          if (target == null) _invalid();
          final existing = readTabs!()
              .where((t) => !_private(t) && _httpUrl(t.url) == target)
              .firstOrNull;
          if (existing == null &&
              (newWindow || targetTabId != null) &&
              openInDetachedWindow == null)
            _invalid();
          _entryDigest = _digest(target);
          _enteringExam = true;
          final opened =
              existing ??
              (newWindow || targetTabId != null
                  ? await openInDetachedWindow!(target, targetTabId)
                  : await openUrl!(target));
          _examTab = opened.id;
          _enteringExam = false;
          task?.temporary.remove(opened.id);
          return _describe(opened);
        }
        if (newWindow || targetTabId != null) {
          final openDetached = openInDetachedWindow;
          if (openDetached == null) {
            throw const AiToolException('window_unavailable', '独立浏览器窗口不可用');
          }
          final tab = await openDetached(target, targetTabId);
          await track(tab);
          if (!valid() || _closed) _cancelled();
          return _describe(tab);
        }
        final existing = readTabs!()
            .where((tab) => !_private(tab) && _httpUrl(tab.url) == target)
            .firstOrNull;
        if (existing != null) {
          if (arguments['temporary'] == false)
            task?.temporary.remove(existing.id);
          if (activateTab != null) {
            await activateTab!(existing.id);
          } else {
            await existing.present?.call();
          }
          return _describe(_getTab(existing.id));
        }
        final tab = await openUrl!(target!);
        await track(tab);
        if (!valid() || _closed) _cancelled();
        return _describe(tab);
      }
      var tab = _getTab(tabId!);
      final reading = action == 'read' || action == 'screenshot';
      if (reading && refreshTabs != null) {
        for (final ms in [120, 300, 650, 1200, 1800]) {
          if (tab.ready && tab.controller != null && _httpUrl(tab.url) != null)
            break;
          await Future<void>.delayed(Duration(milliseconds: ms));
          if (!valid() || _closed) _cancelled();
          await refreshTabs!();
          tab = _getTab(tabId);
          if (!reconnect &&
              original!.controller != null &&
              !identical(tab.controller, original.controller))
            break;
        }
      }
      if (_private(tab) != _private(original!) ||
          (!reconnect &&
              (tab.url != original.url ||
                  !identical(tab.controller, original.controller)))) {
        throw const AiToolException('browser_tab_changed', '标签页已变化，请重新读取');
      }
      var controller = tab.controller;
      if (controller == null || !tab.ready) {
        return {
          'tabId': tab.id,
          'ready': false,
          'status': 'loading',
          'next': '按当前 tabId 再次读取，或先处理其他页面。若仍未就绪，检查登录或导航错误。',
        };
      }
      if (_httpUrl(tab.url) == null && !navigation) {
        throw const AiToolException(
          'browser_tab_unavailable',
          '网页尚未就绪或不可操作，请先读取标签列表',
        );
      }
      if (action == 'upload') {
        request['files'] = await Future.wait(
          (files as List).cast<String>().map(_localFile),
        );
        if (arguments['bufferFiles'] == true) request['bufferFiles'] = true;
      }
      if (nativeFiles && files is List) {
        final parameters = request['parameters'] as Map<String, Object?>;
        parameters['paths'] = await Future.wait(
          files.cast<String>().map(_localFile),
        );
      }
      bool current() =>
          valid() &&
          !_closed &&
          readTabs!().any(
            (candidate) =>
                candidate.id == tab.id &&
                identical(candidate.controller, controller),
          );
      void checkTab() {
        if (!valid() || _closed) _cancelled();
        if (!current()) {
          throw const AiToolException(
            'browser_tab_changed',
            '标签页已变化，请重新列出标签并继续',
          );
        }
      }

      checkTab();
      var browser = _browser;
      if (browser == null ||
          browser.closed ||
          !identical(browser.controller, controller)) {
        await _disconnect();
        checkTab();
        browser = await _BrowserProcess.start(controller);
        _browser = browser;
        if (!current()) {
          await _disconnect();
          checkTab();
        }
      }
      if (!toolReadOnly &&
          (arguments['temporary'] == false ||
              const {'fill', 'type', 'upload', 'select'}.contains(action)))
        task?.temporary.remove(tab.id);
      if (_private(tab) && task != null) {
        final attached = browser;
        task.onDisconnect = () async {
          if (identical(_browser, attached)) await _disconnect();
        };
      }
      Map<String, Object?> response;
      try {
        if (entering) {
          _enteringExam = true;
          _examSource = tab.id;
          if (destination != null) _entryDigest = _digest(destination);
        }
        response = await browser.execute(request, current);
      } on AiToolException catch (e) {
        if (!const {'read', 'screenshot'}.contains(action) ||
            !(e.code == 'browser_closed' ||
                RegExp(
                  r'连接已变化|session closed|target closed|binding.*expired|connection closed',
                  caseSensitive: false,
                ).hasMatch(e.message)))
          rethrow;
        await _disconnect();
        await refreshTabs?.call();
        final latest = _getTab(tab.id);
        if (latest.controller == null || _private(latest) != _private(tab)) {
          throw const AiToolException('browser_closed', '原标签暂时无法连接');
        }
        controller = latest.controller!;
        tab = latest;
        checkTab();
        browser = await _BrowserProcess.start(controller);
        _browser = browser;
        checkTab();
        if (_private(tab) && task != null) {
          final attached = browser;
          task.onDisconnect = () async {
            if (identical(_browser, attached)) await _disconnect();
          };
        }
        response = await browser.execute(request, current);
      }
      if (response.remove('savedDraftControl') == true) task?.retain(tab.id);
      if (response['performed'] == false) {
        if (entering) resetExam();
        return {'tabId': tab.id, ...response};
      }
      if (task != null && task.temporary.containsKey(tab.id))
        task.read.add(tab.id);
      if (!toolReadOnly && action != 'read' && action != 'screenshot') {
        await refreshTabs?.call();
      }
      if (entering) {
        for (final delay in [0, 150, 350, 700, 1200]) {
          if (delay > 0) {
            await Future<void>.delayed(Duration(milliseconds: delay));
            await refreshTabs?.call();
          }
          if (!valid() || _closed) _cancelled();
          final children = <AiPlaywrightTab>[];
          for (final candidate in readTabs!().where(
            (t) => !before.contains(t.id),
          )) {
            if ((await describeWindow?.call(candidate.id))?['openerId'] ==
                tab.id)
              children.add(candidate);
          }
          if (children.length > 1) _examLocked();
          if (children.isNotEmpty) {
            _examSource = null;
            _examTab = children.single.id;
            _enteringExam = false;
            return {...response, 'openedTab': await _describe(children.single)};
          }
        }
        _examTab = tab.id;
        task?.retain(tab.id);
        _enteringExam = false;
      }
      final mayOpenTab =
          action == 'click' ||
          action == 'press' ||
          nativeName == 'browser_click' ||
          nativeName == 'browser_press_key';
      final windowRequested = response.remove('_windowRequested') == true;
      if (!entering && mayOpenTab) {
        if ((temporary || windowRequested) &&
            !readTabs!().any((t) => !before.contains(t.id))) {
          await Future<void>.delayed(const Duration(milliseconds: 180));
          if (!valid() || _closed) _cancelled();
          await refreshTabs?.call();
        }
        final candidates = readTabs!()
            .where((t) => !before.contains(t.id) && !_private(t))
            .toList();
        final children = <AiPlaywrightTab>[];
        for (final child in candidates) {
          if ((await describeWindow?.call(child.id))?['openerId'] != tab.id)
            continue;
          await track(child);
          children.add(child);
        }
        if (children.isNotEmpty) {
          final child = children.first;

          return {
            'tabId': tab.id,
            ...response,
            'openedTab': await _describe(child),
            if (children.length > 1)
              'openedTabIds': children.map((t) => t.id).toList(),
          };
        }
      }
      if (!current()) {
        // A link can legitimately close its own tab. The caller can list tabs to continue.
        if (valid() && mayOpenTab) return {'tabId': tab.id, 'tabClosed': true};
        checkTab();
      }
      return {'tabId': tab.id, ...response};
    } finally {
      _busy = false;
    }
  }

  bool _private(AiPlaywrightTab t) =>
      t.controller is CefPlaywrightController &&
      (t.controller as CefPlaywrightController).privateWindow;
  AiPlaywrightTab _getTab(String id) {
    final tab = readTabs!().where((tab) => tab.id == id).firstOrNull;
    if (tab == null) {
      if (_examTab == id || _examSource == id) _examLocked();
      throw const AiToolException('browser_tab_not_found', '该标签页已关闭，请重新读取标签列表');
    }
    return tab;
  }

  Future<Map<String, Object?>> _describe(AiPlaywrightTab tab) async => {
    'tabId': tab.id,
    if (protectedTab(tab)) 'examProtected': true,
    'title': tab.title,
    'url': _httpUrl(tab.url)?.toString() ?? '',
    'window': tab.window,
    for (final entry
        in (await describeWindow?.call(tab.id) ?? const <String, Object?>{})
            .entries)
      if (entry.key != 'interaction' && entry.value != null)
        entry.key: entry.value,
    'ready': tab.ready,
  };

  static Uri? _httpUrl(String? text) {
    final uri = text == null ? null : Uri.tryParse(text);
    return uri != null &&
            const {'http', 'https'}.contains(uri.scheme) &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri
        : null;
  }

  static Uri? _navigationUrl(Object? input) {
    if (input is! String || input.length > 8192) return null;
    var text = input.trim();
    final markdown = RegExp(
      r'^\[[^\r\n]*?\]\((https?://[^\r\n]+)\)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (markdown != null) {
      text = markdown[1]!;
    } else if (text.startsWith('<') && text.endsWith('>')) {
      text = text.substring(1, text.length - 1).trim();
    }
    final absolute = _httpUrl(text);
    if (absolute != null) return absolute;
    if (text.startsWith('//')) return _httpUrl('https:$text');
    if (RegExp(
      r'^(?:[^\s/:?#@.]+\.)+[^\s/:?#@.]+(?::\d+)?(?:[/?#]|$)',
    ).hasMatch(text)) {
      return _httpUrl('https://$text');
    }
    return null;
  }

  static String? _string(
    Map<String, Object?> args,
    String key,
    int limit, {
    bool allowEmpty = false,
  }) {
    if (!args.containsKey(key)) return null;
    final value = args[key];
    if (value is! String ||
        value.length > limit ||
        (!allowEmpty && value.trim().isEmpty))
      _invalid('$key 应为长度不超过 $limit 的字符串');
    return value;
  }

  static Future<String> _localFile(String path) async {
    try {
      final file = await File(path).resolveSymbolicLinks();
      if (RegExp(r'^[A-Za-z]:[\\/]').hasMatch(file) &&
          await FileSystemEntity.type(file) == FileSystemEntityType.file)
        return file;
    } on FileSystemException {
      // The picker must receive an existing local file.
    }
    throw const AiToolException('file_unavailable', '请提供当前设备上可访问的文件');
  }

  static Never _invalid([String message = '网页操作参数有误']) =>
      throw AiToolException('invalid_arguments', message);
  static Never _cancelled() =>
      throw const AiToolException('cancelled', '网页或账户已变化，请重新读取');

  Future<void> _disconnect() async {
    final browser = _browser;
    _browser = null;
    await browser?.close();
  }

  Future<void> close() async {
    _closed = true;
    await _disconnect();
  }
}

class _BrowserProcess {
  _BrowserProcess(
    this.controller,
    this._process,
    this._job,
    this._workingOutput,
  ) {
    _output = _process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          _receive,
          onError: (Object _) => unawaited(close()),
          onDone: () => unawaited(close()),
        );
    unawaited(_process.stderr.drain<void>());
    unawaited(_process.stdin.done.catchError((Object _) {}));
  }

  static const _events = [
    'Target.attachedToTarget',
    'Target.detachedFromTarget',
    'Page.frameAttached',
    'Page.frameDetached',
    'Page.frameNavigated',
    'Page.frameRequestedNavigation',
    'Page.navigatedWithinDocument',
    'Page.lifecycleEvent',
    'Input.dragIntercepted',
    'Page.fileChooserOpened',
    'Page.windowOpen',
    'Page.javascriptDialogOpening',
    'Page.javascriptDialogClosed',
    'Runtime.executionContextCreated',
    'Runtime.executionContextDestroyed',
    'Runtime.executionContextsCleared',
    'Runtime.consoleAPICalled',
    'Runtime.exceptionThrown',
    'Log.entryAdded',
    'Inspector.targetCrashed',
    'Network.requestWillBeSent',
    'Network.responseReceived',
    'Network.loadingFinished',
    'Network.loadingFailed',
  ];
  final Object controller;
  final Process _process;
  final WindowsProcessJob _job;
  final Directory _workingOutput;
  late final StreamSubscription<String> _output;
  final _inFlight = <Future<void>>{};
  final _cleanup = <(String, String?, String?)>{};
  Future<void>? _closing;
  Completer<Map<String, Object?>>? _response;
  bool Function()? _valid;

  bool get closed => _closing != null;

  static Future<_BrowserProcess> start(Object controller) async {
    final directory = AiPlaywrightBrowser.runtimeDirectory;
    final node = await BrowserNodeRuntime.ensureAvailable();
    final output = await Directory.systemTemp.createTemp('ecjtu-browser-');
    final Process process;
    try {
      process = await Process.start(
        node.executable,
        [p.join(directory, 'ecjtu-playwright.cjs')],
        workingDirectory: directory,
        environment: {
          'ECJTU_BROWSER_OUTPUT': output.path,
          if (Platform.isWindows)
            'HUAZHU_BROWSER_DATA': WindowsWebPane.browserDataDirectory,
          'PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD': '1',
        },
      );
    } on ProcessException {
      await output.delete();
      throw const AiToolException(
        'browser_runtime_unavailable',
        '应用内浏览器连接暂不可用',
      );
    }
    final _BrowserProcess browser;
    try {
      browser = _BrowserProcess(
        controller,
        process,
        WindowsProcessJob.attach(process.pid),
        output,
      );
    } catch (_) {
      process.kill();
      await output.delete();
      rethrow;
    }
    try {
      await controller.observeAutomationProtocol(_events, (
        method,
        params,
        sessionId,
      ) {
        browser._send({
          'cdpEvent': {
            'method': method,
            'params': params,
            if (sessionId != null) 'sessionId': sessionId,
          },
        });
      });
      return browser;
    } catch (_) {
      await browser.close();
      rethrow;
    }
  }

  void _send(Map<String, Object?> message) {
    if (!closed) _process.stdin.writeln(jsonEncode(message));
  }

  void _receive(String line) {
    final message = jsonDecode(line) as Map<String, dynamic>;
    if (message['cdp'] case final Map<String, dynamic> request) {
      late final Future<void> operation;
      operation = _callProtocol(
        request,
      ).whenComplete(() => _inFlight.remove(operation));
      _inFlight.add(operation);
      return;
    }
    final response = _response;
    if (response == null || response.isCompleted) return;
    if (message['error'] case final String error) {
      response.completeError(
        AiToolException('browser_operation_failed', error),
      );
    } else {
      response.complete(Map<String, Object?>.from(message['result'] as Map));
    }
  }

  Future<void> _callProtocol(Map<String, dynamic> request) async {
    final id = request['id'];
    final method = request['method'] as String;
    final params = request['params'] as Map<String, dynamic>;
    final session = request['sessionId'] as String?;
    try {
      if (closed || _valid?.call() != true) throw StateError('标签页已变化');
      final result = await controller.callAutomationProtocol(
        method: method,
        parameters: params,
        sessionId: session,
      );
      if (method == 'Page.addScriptToEvaluateOnNewDocument' && result is Map) {
        _cleanup.add((
          'Page.removeScriptToEvaluateOnNewDocument',
          session,
          result['identifier'] as String?,
        ));
      } else if (method == 'Target.setAutoAttach' && session == null) {
        _cleanup.add((method, null, null));
      } else if (method == 'Page.setInterceptFileChooserDialog' ||
          method == 'Input.setInterceptDrags') {
        final entry = (method, session, null);
        if (params['enabled'] == true) {
          _cleanup.add(entry);
        } else {
          _cleanup.remove(entry);
        }
      }
      _send({
        'cdpResult': {'id': id, 'result': result},
      });
    } catch (error) {
      _send({
        'cdpResult': {'id': id, 'error': '网页未能执行 $method ($error)'},
      });
    }
  }

  Future<Map<String, Object?>> execute(
    Map<String, Object?> request,
    bool Function() valid,
  ) async {
    if (closed) throw const AiToolException('browser_closed', '应用内浏览器连接已关闭');
    final response = Completer<Map<String, Object?>>();
    _response = response;
    _valid = valid;
    // Cancel pending locator waits before they can act on a changed account.
    final timer = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (!valid()) unawaited(close());
    });
    try {
      _send(request);
      final wait = request['tool'] == 'browser_wait_for';
      return await response.future.timeout(Duration(seconds: wait ? 34 : 24));
    } on TimeoutException {
      await close();
      throw const AiToolException('browser_timeout', '网页操作超时，请重新读取状态');
    } finally {
      timer.cancel();
      _response = null;
      _valid = null;
    }
  }

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _job.close();
    unawaited(_process.stdin.close().catchError((Object _) {}));
    final response = _response;
    if (response != null && !response.isCompleted) {
      response.completeError(
        const AiToolException('browser_closed', '应用内浏览器连接已关闭'),
      );
    }
    await _output.cancel();
    await Future.wait(
      _inFlight,
    ).timeout(const Duration(seconds: 3), onTimeout: () => const []);
    for (final (method, session, id) in _cleanup) {
      try {
        await controller
            .callAutomationProtocol(
              method: method,
              sessionId: session,
              parameters: switch (method) {
                'Target.setAutoAttach' => {
                  'autoAttach': false,
                  'waitForDebuggerOnStart': false,
                  'flatten': true,
                },
                'Page.setInterceptFileChooserDialog' ||
                'Input.setInterceptDrags' => {'enabled': false},
                _ => {'identifier': id},
              },
            )
            .timeout(const Duration(seconds: 1));
      } catch (_) {
        // The tab or frame can disappear before its connection is released.
      }
    }
    try {
      await controller
          .observeAutomationProtocol(_events, null)
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // The native host may already have removed the subscriptions.
    }
    try {
      await _process.exitCode.timeout(const Duration(seconds: 1));
      await _workingOutput.delete(recursive: true);
    } on FileSystemException {
      // The OS may still hold a screenshot artifact open during shutdown.
    } on TimeoutException {
      // The private output directory remains under the OS temporary directory.
    }
  }
}
