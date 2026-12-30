import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;
import 'package:flutter/foundation.dart';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app/app_edition.dart';

class WindowsWebPane {
  const WindowsWebPane._();

  static const _channel = MethodChannel('ecjtu/windows_web_pane');
  static const _browserSidebarWidthKey = 'windows_browser_sidebar_width';
  static Future<void> _browserProxyWrite = Future<void>.value();
  static ({String mode, String server})? _lastBrowserProxy;

  static const defaultBrowserSidebarWidth = 420;
  static const _openDetachedKey = 'windows_browser_open_detached';

  static Future<bool> prefersDetachedBrowser() async =>
      (await SharedPreferences.getInstance()).getBool(_openDetachedKey) ?? false;

  static String get browserDataDirectory {
    final local = Platform.environment['LOCALAPPDATA'];
    if (local == null || local.isEmpty) {
      throw StateError('无法确定浏览器数据目录');
    }
    return '$local\\HuaZhu\\Browser\\${AppEdition.channel}\\User Data';
  }

  static final bool hasNativeBrowser = Platform.isWindows &&
      File('${File(Platform.resolvedExecutable).parent.path}\\browser\\HuazhuBrowser.exe')
          .existsSync();

  static Future<int> preferredBrowserSidebarWidth() async =>
      (await SharedPreferences.getInstance()).getInt(_browserSidebarWidthKey) ??
      defaultBrowserSidebarWidth;

  static void syncDevelopmentBrowserProxy(String mode, String server) {
    final local = Platform.environment['LOCALAPPDATA'];
    if (!Platform.isWindows || local == null || local.isEmpty) return;
    final proxy = (mode: mode, server: server);
    _browserProxyWrite = _browserProxyWrite.then((_) async {
      if (_lastBrowserProxy == proxy) return;
      final directory = Directory(browserDataDirectory);
      await directory.create(recursive: true);
      final target = File('${directory.path}\\application-proxy.json');
      final pending = File('${target.path}.$pid.tmp');
      await pending.writeAsString(jsonEncode({
        'mode': proxy.mode,
        'server': proxy.server,
      }), flush: true);
      await pending.rename(target.path);
      await _channel.invokeMethod<void>('refreshDevelopmentBrowserProxy');
      _lastBrowserProxy = proxy;
    }).catchError((Object error) {
      debugPrint('Browser proxy settings could not be synchronized: $error');
    });
  }
  static void Function(double width)? onWorkspaceWidthChanged;
  static Future<void> Function(int browser, String payload)?
  onDevelopmentBrowserShortcut;
  static int _panePresentSequence = 0;
  static ({int token, Completer<bool> drawn})? _pendingPaneFrame;
  static final paintWidth = ValueNotifier<double?>(null);
  static final visibleClientWidth = ValueNotifier<double?>(null);
  static final nativeWorkspaceWidth = ValueNotifier<double?>(null);
  static final compositedBrowserViewport =
      ValueNotifier<({Rect frame, double layoutWidth, double borderWidth, bool fullscreen})?>(
        null,
      );
  static final nativeHeaderWidth = ValueNotifier<double?>(null);
  static final nativeAiWidth = ValueNotifier<double>(0);
  static double nativeAiLeft = 0;
  static final nativeAiRevealWidth = ValueNotifier<double>(0);
  static final paneDividers = ValueNotifier<(double?, double?)>((null, null));
  static final clientInset = ValueNotifier<double>(0);
  static final sizingWindow = ValueNotifier<bool>(false);

  static Future<void> movePaneDivider(double x, {required bool ai}) =>
      _channel.invokeMethod<void>('movePaneDivider', {'x': x, 'ai': ai});

  static Future<void> endPaneDivider({required bool ai}) =>
      _channel.invokeMethod<void>('endPaneDivider', {'ai': ai});

  static Future<void> setNativeBrowserAiWidth(
    double width, {
    bool aiOpenedFirst = false,
  }) => _channel.invokeMethod<void>(
    'setNativeBrowserAiWidth',
    aiOpenedFirst ? {'width': width, 'aiOpenedFirst': true} : width,
  );
  static final clientViewport = ValueNotifier<Size?>(null);
  static final fixedLeftResizePaneWidth = ValueNotifier<double?>(null);
  static int _nextBrowserRequest = 0;
  static final _browserRequests = <String, Completer<Map<String, dynamic>>>{};
  static final _browserChunks = <int, BytesBuilder>{};
  static final _browserEvents =
      StreamController<Map<String, dynamic>>.broadcast();

  static Stream<Map<String, dynamic>> get developmentBrowserEvents =>
      _browserEvents.stream;

  static Future<void> beginBrowserSidebarOpen(int width, int attempt) =>
      _channel.invokeMethod<void>('beginBrowserSidebarOpen', {
        'width': width,
        'attempt': attempt,
      });

  static Future<void> cancelBrowserSidebarOpen(int attempt) =>
      _channel.invokeMethod<void>('cancelBrowserSidebarOpen', attempt);

  static Future<void> claimDevelopmentBrowser(String profile) =>
      _channel.invokeMethod<void>('claimDevelopmentBrowser', {
        'profile': profile,
        'url': '',
      });

  static Future<Object?> developmentBrowserRequest(
    String operation, [
    Map<String, Object?> arguments = const {},
  ]) async {
    final id = '${pid}-${++_nextBrowserRequest}';
    final completion = Completer<Map<String, dynamic>>();
    _browserRequests[id] = completion;
    try {
      final status = await _channel.invokeMethod<int>(
        'developmentBrowserAutomation',
        jsonEncode({'request': id, 'operation': operation, ...arguments}),
      );
      if (status != 1) {
        throw PlatformException(
          code: status == 0 ? 'browser_not_running' : 'browser_unavailable',
          message: '浏览器暂时无响应',
        );
      }
      final response = await completion.future.timeout(
        Duration(seconds: operation == 'cdp' ? 20 : 3),
      );
      if (response['error'] case final String message) {
        throw PlatformException(
          code: 'browser_operation_failed',
          message: message,
        );
      }
      return response['result'];
    } finally {
      _browserRequests.remove(id);
    }
  }

  static void _receiveDevelopmentBrowserReply(Map arguments) {
    final source = arguments['source'] as int;
    final kind = arguments['kind'] as int;
    final payload = arguments['payload'] as Uint8List;
    Uint8List complete;
    if (kind == 1) {
      _browserChunks.remove(source);
      complete = payload;
    } else {
      if (kind == 2) _browserChunks[source] = BytesBuilder(copy: false);
      final buffer = _browserChunks[source];
      if (buffer == null) return;
      buffer.add(payload);
      if (buffer.length > 32 * 1024 * 1024) {
        _browserChunks.remove(source);
        return;
      }
      if (kind != 3) return;
      _browserChunks.remove(source);
      complete = buffer.takeBytes();
    }
    try {
      final response =
          jsonDecode(utf8.decode(complete)) as Map<String, dynamic>;
      if (response['request'] case final String id) {
        final pending = _browserRequests[id];
        if (pending != null && !pending.isCompleted) pending.complete(response);
      } else if (response['event'] is Map) {
        _browserEvents.add(response);
      }
    } on FormatException {
      // A process can exit while sending a multipart response.
    }
  }

  static Future<void> launchStandaloneBrowser(String profile, Uri? url, {String? shortcuts}) async {
    await Process.start(
      Platform.resolvedExecutable,
      [
        '--huazhu-browser-window', profile, '--huazhu-launch-pid=$pid',
        if (url != null) url.toString(),
        if (shortcuts != null) '--huazhu-shortcuts=$shortcuts',
      ],
      workingDirectory: File(Platform.resolvedExecutable).parent.path,
      mode: ProcessStartMode.detached,
    );
  }

  static Future<bool> browserPaneConnected() async =>
      await _channel.invokeMethod<bool>('browserPaneConnected') ?? false;

  static Future<bool> connectStandaloneBrowser({
    Uri? url,
    int? transferTab,
    int? adoptWindow,
  }) async => await _channel.invokeMethod<bool>(
    'connectStandaloneBrowser',
    jsonEncode({
      if (url != null) 'url': url.toString(),
      if (transferTab != null && transferTab > 0) 'tab': transferTab,
      if (adoptWindow != null && adoptWindow > 0) 'window': adoptWindow,
    }),
  ) ?? false;

  static Future<int?> browserDockHost() =>
      _channel.invokeMethod<int>('browserDockHost');

  static Future<int?> activateDevelopmentBrowser({
    required String url,
    required String profile,
    required bool docked,
  }) => _channel.invokeMethod<int>('activateDevelopmentBrowser', {
    'url': url,
    'profile': profile,
    'docked': docked,
  });

  static Future<void> releaseDevelopmentBrowser() {
    _browserChunks.clear();
    return _channel.invokeMethod<void>('releaseDevelopmentBrowser');
  }

  static Future<void> replyToDevelopmentBrowser(int browser, String payload) =>
      _channel.invokeMethod<void>('replyToDevelopmentBrowser', {
        'browser': browser,
        'payload': payload,
      });

  static void initialize() {
    if (!Platform.isWindows) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'developmentBrowserAutomationReply') {
        _receiveDevelopmentBrowserReply(call.arguments as Map);
        return;
      }
      if (call.method == 'developmentBrowserShortcut') {
        final data = call.arguments as Map;
        final handle = data['browser'];
        final payload = data['payload'];
        if (handle is int && payload is String) {
          await onDevelopmentBrowserShortcut?.call(handle, payload);
        }
        return;
      }
      if (call.method == 'paneFrameDrawn') {
        final pending = _pendingPaneFrame;
        if (pending != null &&
            pending.token == call.arguments &&
            !pending.drawn.isCompleted) {
          pending.drawn.complete(true);
        }
        return;
      }
      if (call.method == 'clientViewportChanged') {
        final values = call.arguments as Map;
        final browser = values['compositedBrowserBounds'];
        compositedBrowserViewport.value = browser is List && browser.length == 6
            ? (
                frame: Rect.fromLTWH(
                  (browser[0] as num).toDouble(),
                  (browser[1] as num).toDouble(),
                  (browser[2] as num).toDouble(),
                  (browser[3] as num).toDouble(),
                ),
                layoutWidth: (browser[4] as num).toDouble(),
                borderWidth: (browser[5] as num).toDouble(),
                fullscreen: values['browserFullscreen'] == true,
              )
            : null;
        nativeWorkspaceWidth.value = (values['nativeWorkspaceWidth'] as num?)?.toDouble();
        nativeAiLeft = (values['nativeAiLeft'] as num?)?.toDouble() ?? 0;
        nativeAiRevealWidth.value = (values['nativeAiRevealWidth'] as num?)?.toDouble() ?? 0;
        nativeAiWidth.value = (values['nativeAiWidth'] as num?)?.toDouble() ?? 0;
        paneDividers.value = (
          (values['browserDivider'] as num?)?.toDouble(),
          (values['aiDivider'] as num?)?.toDouble(),
        );
        clientInset.value = (values['clientInset'] as num?)?.toDouble() ?? 0;
        sizingWindow.value = values['sizingWindow'] == true;
        final fixedPaneWidth = values['fixedPaneWidth'];
        fixedLeftResizePaneWidth.value = fixedPaneWidth is num
            ? fixedPaneWidth.toDouble()
            : null;
        paintWidth.value = (values['paintWidth'] as num?)?.toDouble();
        visibleClientWidth.value = (values['visibleWidth'] as num?)?.toDouble();
        final workspaceWidth = values['workspaceWidth'];
        clientViewport.value = Size(
          (values['width'] as num).toDouble(),
          (values['height'] as num).toDouble(),
        );
        if (workspaceWidth is num) {
          onWorkspaceWidthChanged?.call(workspaceWidth.toDouble());
        }
        return;
      }
      if (call.method == 'browserHeaderWidthChanged') {
        nativeHeaderWidth.value = (call.arguments as num?)?.toDouble();
        return;
      }
      if (call.method == 'browserPlacementChanged') {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setBool(_openDetachedKey, call.arguments == true);
        return;
      }
      if (call.method == 'browserSidebarWidthChanged') {
        final width = call.arguments as int;
        final preferences = await SharedPreferences.getInstance();
        if (preferences.getInt(_browserSidebarWidthKey) != width) {
          await preferences.setInt(_browserSidebarWidthKey, width);
        }
        return;
      }
      if (call.method != 'workspaceWidthChanged') return;
      final value = call.arguments;
      if (value is num) onWorkspaceWidthChanged?.call(value.toDouble());
    });
  }

  static Future<Size?> refreshClientViewport() async {
    if (!Platform.isWindows) return null;
    try {
      final values = await _channel.invokeMapMethod<String, dynamic>(
        'getClientViewport',
      );
      if (values == null) return null;
      final size = Size(
        (values['width'] as num).toDouble(),
        (values['height'] as num).toDouble(),
      );
      clientViewport.value = size;
      return size;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> isMaximized() async {
    if (!Platform.isWindows) return false;
    try {
      return await _channel.invokeMethod<bool>('isMaximized') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<double?> setExtended(
    bool extended, {
    double paneWidth = 500,
    bool aiOnly = false,
  }) async {
    if (!Platform.isWindows) return null;
    if (!extended) fixedLeftResizePaneWidth.value = null;
    try {
      return await _channel.invokeMethod<double>('setExtended', {
        'extended': extended,
        'paneWidth': paneWidth,
        if (aiOnly) 'aiOnly': true,
      });
    } on PlatformException {
      return null;
    }
  }

  static Future<
    ({
      double viewportWidth,
      double workspaceWidth,
      double paneWidth,
      bool resizeWindow,
    })?
  >
  planExtended(
    double paneWidth, {
    bool allowGrowth = true,
    double? retainedWorkspace,
  }) async {
    if (!Platform.isWindows) return null;
    try {
      final plan = await _channel
          .invokeMapMethod<String, dynamic>('planExtended', {
            'paneWidth': paneWidth,
            'allowGrowth': allowGrowth,
            'retainedWorkspace': ?retainedWorkspace,
          });
      if (plan == null) return null;
      return (
        viewportWidth: (plan['viewportWidth'] as num).toDouble(),
        workspaceWidth: (plan['workspaceWidth'] as num).toDouble(),
        paneWidth: (plan['paneWidth'] as num).toDouble(),
        resizeWindow: plan['resizeWindow'] == true,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<double?> preparePaneExpansion(
    double paneWidth, {
    double? retainedWorkspace,
  }) async {
    if (!Platform.isWindows) return null;
    try {
      return await _channel.invokeMethod<double>('preparePaneExpansion', {
        'paneWidth': paneWidth,
        'retainedWorkspace': ?retainedWorkspace,
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> waitForPanePresent() async {
    final pending = (token: ++_panePresentSequence, drawn: Completer<bool>());
    _pendingPaneFrame = pending;
    try {
      await _channel.invokeMethod<void>('watchPaneFrame', pending.token);
      return await pending.drawn.future.timeout(
        const Duration(milliseconds: 500),
        onTimeout: () => false,
      );
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } finally {
      if (_pendingPaneFrame?.token == pending.token) _pendingPaneFrame = null;
    }
  }

  static Future<int?> resizeExtended(
    double paneWidth, {
    required bool animate,
    bool allowGrowth = true,
    double? retainedWorkspace,
  }) async {
    if (!Platform.isWindows) return null;
    try {
      return await _channel.invokeMethod<int>('resizeExtended', {
        'paneWidth': paneWidth,
        'animate': animate,
        'allowGrowth': allowGrowth,
        'retainedWorkspace': ?retainedWorkspace,
      });
    } on PlatformException catch (error) {
      if (error.code == 'paneViewportChanged') rethrow;
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> retirePaneSurface(int token) async {
    try {
      await _channel.invokeMethod<void>('retirePaneSurface', token);
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  static Future<void> setWorkspaceWidth(
    double width, {
    bool userResized = false,
  }) async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod<void>('setWorkspaceWidth', {
        'workspaceWidth': width,
        'userResized': userResized,
      });
    } on PlatformException {
      // Window sizing remains usable even if the native synchronization is
      // unavailable on an older runner.
    }
  }

  static Future<WindowsWebPaneFrame?> detachedFrame({
    required double workspaceWidth,
  }) async {
    if (!Platform.isWindows) return null;
    try {
      final value = await _channel.invokeMapMethod<String, double>(
        'getDetachedFrame',
        {'workspaceWidth': workspaceWidth},
      );
      if (value == null) return null;
      final x = value['x'];
      final y = value['y'];
      final width = value['width'];
      final height = value['height'];
      if (x == null || y == null || width == null || height == null) {
        return null;
      }
      return WindowsWebPaneFrame(x: x, y: y, width: width, height: height);
    } on PlatformException {
      return null;
    }
  }

  static Future<WindowsCursorPosition?> cursorPosition() async {
    if (!Platform.isWindows) return null;
    try {
      final value = await _channel.invokeMapMethod<String, double>(
        'getCursorPosition',
      );
      final x = value?['x'];
      final y = value?['y'];
      if (value == null || x == null || y == null) return null;
      return WindowsCursorPosition(
        position: Offset(x, y),
        clientPosition: value['clientX'] == null || value['clientY'] == null
            ? null
            : Offset(value['clientX']!, value['clientY']!),
        leftButtonDown: value['leftButtonDown'] == 1.0,
        workArea: value['workLeft'] == null
            ? null
            : Rect.fromLTRB(
                value['workLeft']!,
                value['workTop']!,
                value['workRight']!,
                value['workBottom']!,
              ),
      );
    } on PlatformException {
      return null;
    }
  }

  /// Screen-space rectangles (logical pixels) of every detached browser
  /// window, used to detect "drop a sidebar tab onto a floating window".
  static Future<List<Rect>> detachedBrowserRects() async {
    if (!Platform.isWindows) return const [];
    try {
      final value = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'getDetachedBrowserRects',
      );
      if (value == null) return const [];
      return [
        for (final item in value)
          Rect.fromLTWH(
            (item['x'] as num?)?.toDouble() ?? 0,
            (item['y'] as num?)?.toDouble() ?? 0,
            (item['width'] as num?)?.toDouble() ?? 0,
            (item['height'] as num?)?.toDouble() ?? 0,
          ),
      ];
    } on PlatformException {
      return const [];
    }
  }
}

class WindowsCursorPosition {
  const WindowsCursorPosition({
    required this.position,
    this.clientPosition,
    this.leftButtonDown = false,
    this.workArea,
  });

  final Offset position;
  final Offset? clientPosition;
  final bool leftButtonDown;

  /// Screen work area (logical px) of the monitor under the cursor; null on
  /// older runners that do not report it.
  final Rect? workArea;
}

class WindowsWebPaneFrame {
  const WindowsWebPaneFrame({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final double x;
  final double y;
  final double width;
  final double height;
}
