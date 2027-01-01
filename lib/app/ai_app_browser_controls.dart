import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;

import '../features/ai/ai_models.dart';
import '../features/web/web_page_controls.dart';
import '../features/web/web_document_title.dart';

class AiBrowserTab {
  AiBrowserTab({
    required this.title,
    required this.active,
    required this.controls,
    required this.close,
    required this.select,
    required this.beforeBack,
    String? id,
  }) : id = id ?? newId();
  final String id;
  final String title;
  final bool active;
  final WebPageControls controls;
  final FutureOr<void> Function() close;
  final FutureOr<void> Function() select;
  final FutureOr<void> Function() beforeBack;

  static String newId() =>
      'bt_${List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';

  Map<String, Object?> describe() {
    final state = controls.snapshot;
    final ready = state['ready'] == true;
    final failed = state['loadFailed'] == true;
    final loading = state['loading'] == true;
    final loaded = ready && !failed && state['loaded'] == true;
    final back = active && state['canGoBack'] == true;
    return {
      'tabId': id,
      'title': _safeTitle(
        webDocumentTitle(
              state['title'] is String ? state['title'] as String : null,
              mobile: false,
            ) ??
            webDocumentTitle(title, mobile: false) ??
            '网页',
      ),
      'active': active,
      'ready': ready,
      'loading': loading,
      'loadFailed': failed,
      'loaded': loaded,
      'canGoBack': back,
      'loadState': failed
          ? 'failed'
          : !ready
          ? 'preparing'
          : !loaded
          ? 'loading'
          : 'loaded',
      'actions': [
        'browser.select',
        'browser.close',
        if (back) 'browser.back',
        if (active && controls.mobileReady) ...[
          'browser.read',
          'browser.scroll',
          'browser.click',
          'browser.fill',
        ],
      ],
    };
  }
}

class AiAppBrowserControls {
  AiAppBrowserControls({
    required this.readTabs,
    this.readMobileTab,
    this.refresh,
    this.mobileOpen,
    bool? android,
  }) : _android = android ?? Platform.isAndroid;
  final bool _android;
  final Future<String> Function(Uri)? mobileOpen;
  // A null ID asks for the active tab. A miss must stay a miss after an account change.
  final AiBrowserTab? Function(String? id)? readMobileTab;

  AiBrowserTab? _mobileTab(String? id) {
    final find = readMobileTab;
    final tab = find == null
        ? readTabs().where((t) => id == null ? t.active : t.id == id).firstOrNull
        : find(id);
    if (tab == null || (id == null ? !tab.active : tab.id != id)) return null;
    return tab;
  }

  Map<String, Object?> _last = const {};
  final _popups = <String, Completer<String>>{};

  void popupOpened(String opener, String tab) {
    final pending = _popups[opener];
    if (pending != null && !pending.isCompleted) pending.complete(tab);
  }

  Future<Map<String, Object?>?> _openedTab(String id) async {
    final watch = Stopwatch()..start();
    while (true) {
      AiActionInvocation.checkActive();
      final tab = _mobileTab(id);
      if (tab == null) return null;
      if (tab.controls.mobileReady || watch.elapsedMilliseconds >= 2200) {
        return {
          'tabId': id,
          'openedTab': tab.describe(),
          'next': 'browser.read',
          'hint': '已打开新标签，直接读取这个 tabId，不要重复点击。',
        };
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  final Future<void> Function()? refresh;
  final List<AiBrowserTab> Function() readTabs;
  int _revision = 0;
  List<(String, bool, bool)>? _signature;

  void _trackTabs(List<(String, bool, bool)> signature) {
    if (!listEquals(_signature, signature)) {
      _signature = signature;
      _revision++;
    }
  }

  List<AiBrowserTab> _tabsForAction() {
    final tabs = readTabs();
    _trackTabs([
      for (final tab in tabs)
        (tab.id, tab.active, tab.active && tab.controls.snapshot['canGoBack'] == true),
    ]);
    return tabs;
  }

  Map<String, Object?> status() {
    final tabs = readTabs().map((tab) => tab.describe()).toList();
    _trackTabs([
      for (final t in tabs)
        (t['tabId'] as String, t['active'] == true, t['canGoBack'] == true),
    ]);
    return {
      'available': tabs.isNotEmpty,
      'revision': _revision,
      'activeTabId': tabs
          .where((tab) => tab['active'] == true)
          .firstOrNull?['tabId'],
      'tabs': tabs,
    };
  }

  Future<Map<String, Object?>> _readAndroid(
    AiBrowserTab tab,
    Map<String, Object?> request,
    bool Function() currentTab,
  ) async {
    final watch = Stopwatch()..start();
    const budget = 6000;
    const pending = {
      'pending': true,
      'next': '页面仍在更新，请重新读取后核对内容。',
    };
    void checkTab() {
      AiActionInvocation.checkActive();
      if (!currentTab() || !tab.controls.mobileReady) {
        throw const AiToolException('controls_stale', '网页已切换，请核对当前标签');
      }
    }

    // Loading callbacks can precede or follow a JavaScript result.
    bool navigating() {
      final state = tab.controls.snapshot;
      return state['loading'] == true || state['loaded'] == false;
    }

    var waited = 0;
    int remainingMs() =>
        budget - max<int>(waited, watch.elapsedMilliseconds);

    AiActionInvocation.checkActive();
    while (true) {
      var remaining = remainingMs();
      if (remaining <= 0) return pending;
      var delay = 160;
      if (!navigating()) {
        final Map<String, Object?> page;
        try {
          page = await tab.controls
              .mobileAction(request)
              .timeout(Duration(milliseconds: remaining));
        } on TimeoutException {
          checkTab();
          return pending;
        }
        checkTab();
        if (page['error'] != null) return page;
        remaining = remainingMs();
        if (remaining <= 0) return pending;
        if (!navigating() &&
            page['readyState'] == 'complete' &&
            page['pending'] != true &&
            page['settled'] == true) {
          return Map.of(page)..remove('settled');
        }
        if (page['retryAfter'] case final int ms) {
          delay = ms.clamp(80, 600).toInt();
        }
      }
      delay = min<int>(delay, remaining);
      await Future<void>.delayed(Duration(milliseconds: delay));
      checkTab();
      waited += delay;
    }
  }

  Future<void> _mobileAction(
    String operation,
    Map<String, Object?> args,
  ) async {
    _last = const {};
    AiActionInvocation.checkActive();
    if (operation == 'open') {
      final uri = Uri.tryParse((args['url'] as String).trim());
      if (uri == null ||
          !{'http', 'https'}.contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw const AiToolException('invalid_arguments', '请提供完整的网页地址');
      }
      // Android WebView serializes a bare HTTP origin with a trailing slash.
      final id = await mobileOpen!(uri.path.isEmpty ? uri.replace(path: '/') : uri);
      final watch = Stopwatch()..start();
      while (true) {
        AiActionInvocation.checkActive();
        final tab = _mobileTab(id);
        if (tab == null || !tab.active) {
          throw const AiToolException('controls_stale', '网页已切换，请核对当前标签');
        }
        final state = tab.controls.snapshot;
        if (state['loadFailed'] == true) {
          throw const AiToolException('browser_load_failed', '网页加载失败，请核对网页地址和连接状态');
        }
        if ((state['ready'] == true && state['loaded'] == true) ||
            watch.elapsedMilliseconds >= 2200) {
          _last = {'tabId': id, 'openedTab': tab.describe(), 'next': 'browser.read'};
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
      return;
    }
    final id = args['tabId'];
    final tab = id is String ? _mobileTab(id) : null;
    if (tab == null || !tab.active || !tab.controls.mobileReady) {
      throw const AiToolException('controls_stale', '请核对当前标签并等待原网页就绪');
    }
    bool currentTab() {
      final current = _mobileTab(tab.id);
      return current != null && current.active && identical(current.controls, tab.controls);
    }
    final popup = operation == 'click' ? Completer<String>() : null;
    if (popup != null) _popups[tab.id] = popup;
    try {
      final request = {'op': operation, ...args, if (_android) 'android': true};
      final androidRead = _android && operation == 'read';
      var result = androidRead
          ? await _readAndroid(tab, request, currentTab)
          : await tab.controls.mobileAction(request);
      AiActionInvocation.checkActive();
      // Only an explicit pre-dispatch hit-test failure is safe to retry.
      if (operation == 'click' || operation == 'fill') {
        for (final delay in const [120, 240, 360]) {
          if (result['error'] != 'obscured' ||
              result['dispatched'] == true ||
              popup?.isCompleted == true) {
            break;
          }
          await Future<void>.delayed(Duration(milliseconds: delay));
          AiActionInvocation.checkActive();
          if (!currentTab() || !tab.controls.mobileReady ||
              popup?.isCompleted == true) {
            break;
          }
          result = await tab.controls.mobileAction(request);
          AiActionInvocation.checkActive();
        }
      }
      if (!androidRead &&
          operation == 'read' &&
          !args.containsKey('frame') &&
          (args['offset'] ?? 0) == 0) {
        final watch = Stopwatch()..start();
        final loading = RegExp(
          r'^(?:加载中|正在加载|请稍候|请稍等|loading)?[.…。\s]*$',
          caseSensitive: false,
        );
        var stable = 0;
        while (result['error'] == null) {
          final dialog = result['dialog'] != null;
          final empty = (result['items'] as List?)?.isEmpty == true &&
              (result['children'] as List?)?.isNotEmpty != true &&
              loading.hasMatch(result['text']?.toString() ?? '');
          final pending = result['pending'] == true ||
              (result.containsKey('readyState') && tab.controls.snapshot['loading'] == true);
          if (dialog && (!empty || watch.elapsedMilliseconds >= 900)) break;
          if (!empty && !pending && (stable > 0 || !result.containsKey('readyState'))) break;
          if (watch.elapsedMilliseconds >= 6000) {
            result = {
              if (!pending && !empty) ...result,
              'pending': true,
              'next': '页面仍在更新，请重新读取后核对内容。',
            };
            break;
          }
          await Future<void>.delayed(Duration(milliseconds: dialog ? 150 : 300));
          AiActionInvocation.checkActive();
          if (!currentTab() || !tab.controls.mobileReady) {
            throw const AiToolException('controls_stale', '网页已切换，请核对当前标签');
          }
          final next = await tab.controls.mobileAction(request);
          AiActionInvocation.checkActive();
          stable = !pending && next['text'] == result['text'] &&
                  (next['items'] as List?)?.length == (result['items'] as List?)?.length
              ? stable + 1 : 0;
          result = next;
        }
      }
      if (operation == 'read' &&
          (androidRead || (!args.containsKey('frame') && (args['offset'] ?? 0) == 0)) &&
          (result['blockedFrames'] as num? ?? 0) > 0) {
        result = {...result, 'frameStatus': '部分子页面的内容无法直接读取，加载情况未知。'};
      }
      var localChange = false;
      if (result['localChange'] == true) {
        result = Map.of(result)..remove('localChange');
        final state = tab.controls.snapshot;
        localChange = state['ready'] == true && state['loaded'] == true &&
            state['loading'] == false && state['loadFailed'] != true;
      }
      if (popup != null &&
          (popup.isCompleted || (result['dispatched'] == true && !localChange))) {
        final opened = await popup.future.timeout(
          const Duration(milliseconds: 1000),
          onTimeout: () => '',
        );
        if (opened.isNotEmpty) {
          final state = await _openedTab(opened);
          if (state != null) {
            _last = state;
            return;
          }
        }
      }
      if (!currentTab()) {
        throw const AiToolException('controls_stale', '页面已切换，请核对标签和结果，勿重复操作');
      }
      if (result['error'] case final String code) {
        throw AiToolException(code, switch (code) {
          'dialog_changed' => '网页弹框已变化，请重新读取当前弹框的控件。',
          'obscured' => '控件仍被遮挡，未执行操作。请重新读取当前页面，核对弹框或滚动位置。',
          'frame_unavailable' => '子页面暂未响应，请重读当前页核实，不要重复点击。',
          'stale_element' => '页面内容已更新，请重新读取当前标签并使用新的控件引用。',
          'unsupported_link' => '此链接需要外部应用打开。',
          'not_editable' => '此项无法直接填写。',
          'option_missing' => '未找到该选项，请核对下拉列表。',
          _ => '网页暂未就绪，请重新读取当前标签。',
        });
      }
      _last = {
        'tabId': tab.id,
        ...result,
        if (operation == 'click') 'next': '等待页面就绪后重新读取，核对当前标签和新页面内容。',
      };
    } on AiToolException {
      rethrow;
    } catch (_) {
      if (popup != null && popup.isCompleted) {
        final state = await _openedTab(await popup.future);
        if (state != null) {
          _last = state;
          return;
        }
      }
      throw const AiToolException('web_changed', '网页状态已变化，请先核对所有标签，勿重复操作');
    } finally {
      if (identical(_popups[tab.id], popup)) _popups.remove(tab.id);
    }
  }

  List<AiSemanticAction> actions() => [
    if (mobileOpen != null)
      for (final op in ['open', 'read', 'scroll', 'click', 'fill'])
        AiSemanticAction(
          id: 'browser.$op',
          title: switch (op) {
            'open' => '打开网页',
            'read' => '读取网页',
            'scroll' => '滚动网页',
            'click' => '点击网页控件',
            _ => '填写网页表单',
          },
          description: switch (op) {
            'open' => '先查看 browser 标签，已有页面直接复用。仅打开完整 HTTP 或 HTTPS 地址。',
            'read' => '读取当前页面及子页面 children。出现 dialog 时先核对弹框和其中的控件。每页20个控件，按 nextOffset 翻页，子页面传 frame。',
            'scroll' => '滚动活动标签，子框架的 frame 取控件 ref 首段数字。',
            'click' => '点击最近读取的活动网页控件或候选列表行。先核对目标，点击后重新读取并核对标题与正文，派发成功不等于已跳转。',
            _ => '按最近读取的 ref 填写普通文本框或选择下拉项，填写后核对。',
          },
          kind: op == 'read' || op == 'scroll'
              ? AiActionKind.openFeature
              : AiActionKind.button,
          isAvailable: () =>
              op == 'open' ||
              _mobileTab(null)?.controls.mobileReady == true,
          arguments: [
            if (op == 'open')
              AiActionArgument(
                name: 'url',
                title: '网页地址',
                required: true,
                maxLength: 2048,
              )
            else
              AiActionArgument(
                name: 'tabId',
                title: '网页标签',
                required: true,
                maxLength: 128,
              ),
            if (op == 'read')
              AiActionArgument(
                name: 'offset',
                title: '控件起点',
                type: AiArgumentType.integer,
                minimum: 0,
                maximum: 5000,
              ),
            if (op == 'scroll' || op == 'read') ...[
              if (op == 'scroll')
                AiActionArgument(
                  name: 'direction',
                  title: '方向',
                  choices: ['up', 'down', 'left', 'right'],
                  required: true,
                ),
              AiActionArgument(
                name: 'frame',
                title: '框架',
                type: AiArgumentType.integer,
                minimum: 0,
                maximum: 999,
              ),
            ],
            if (op == 'click' || op == 'fill')
              AiActionArgument(
                name: 'ref',
                title: '网页控件',
                required: true,
                maxLength: 96,
              ),
            if (op == 'fill')
              AiActionArgument(
                name: 'value',
                title: '填写内容',
                required: true,
                maxLength: 2000,
              ),
          ],
          invoke: (args) => _mobileAction(op, args),
          readResult: (_) {
            final result = _last;
            _last = const {};
            return result;
          },
        ),
    for (final operation in ['back', 'close', 'select'])
      AiSemanticAction(
        id: 'browser.$operation',
        title: switch (operation) {
          'back' => '网页后退',
          'close' => '关闭应用内网页',
          _ => '切换应用内网页标签',
        },
        description:
            '读取 source:browser 或 source:page.browser 后，按当前 tabId、revision 操作应用内网页标签',
        kind: AiActionKind.button,
        isAvailable: () => readTabs().isNotEmpty,
        arguments: [
          AiActionArgument(
            name: 'tabId',
            title: '网页标签',
            required: true,
            maxLength: 128,
          ),
          AiActionArgument(
            name: 'revision',
            title: '标签版本',
            type: AiArgumentType.integer,
            required: true,
            minimum: 0,
          ),
        ],
        invoke: (args) => invoke(operation, args),
      ),
  ];

  Future<void> invoke(String operation, Map<String, Object?> args) async {
    if (!const {'back', 'close', 'select'}.contains(operation) ||
        args.keys.any((key) => !const {'tabId', 'revision'}.contains(key)) ||
        args['tabId'] is! String ||
        args['revision'] is! int) {
      throw const AiToolException('invalid_arguments', '网页标签参数不正确');
    }
    await refresh?.call();
    final tabs = _tabsForAction();
    if (operation != 'select' && args['revision'] != _revision) {
      throw const AiToolException('controls_stale', '网页标签已变化，请重新读取');
    }
    final tab = tabs.where((tab) => tab.id == args['tabId']).firstOrNull;
    if (tab == null) throw const AiToolException('controls_stale', '网页标签已关闭');
    if (operation == 'close') {
      await tab.close();
    } else if (operation == 'select') {
      await tab.select();
    } else {
      if (!tab.active || tab.controls.snapshot['canGoBack'] != true) {
        throw const AiToolException('control_unavailable', '网页当前不能后退');
      }
      await tab.beforeBack();
      final currentTabs = _tabsForAction();
      if (_revision != args['revision'] ||
          !currentTabs.any(
            (current) =>
                current.id == tab.id &&
                current.active &&
                identical(current.controls, tab.controls),
          )) {
        throw const AiToolException('controls_stale', '网页标签已关闭');
      }
      await tab.controls.goBack();
    }
  }
}

String _safeTitle(String raw) {
  final title = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (RegExp(
    r'(?:[a-z][a-z0-9+.-]*://|[a-z]:[\\/]|\\\\|(?:^|\s)/[\w.])',
    caseSensitive: false,
  ).hasMatch(title)) {
    return '网页';
  }
  return title.isEmpty ? '网页' : title.substring(0, min(160, title.length));
}
