import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart' show Brightness;
import 'package:path_provider/path_provider.dart';
import '../theme/ecjtu_glass.dart';

import '../features/web/web_page_request.dart';
import '../features/web/web_session_bridge.dart';

typedef NativeNavigationRecovery =
    Future<WebPageRequest?> Function(
      WebPageRequest request,
      Uri current,
      bool fallbackAttempted,
    );

class NativeBrowserHost {
  NativeBrowserHost({
    required this.sessions,
    required this.recover,
    required this.onError,
    required this.onEvaluation,
    required this.isDarkMode,
  });

  final WebSessionBridge sessions;
  final NativeNavigationRecovery recover;
  final void Function(String) onError;
  final void Function(String) onEvaluation;
  final bool Function() isDarkMode;
  Process? _process;
  Socket? _socket;
  Future<void>? _starting;
  final _openCommands = <String, String>{};
  final _pending = <String, Completer<void>>{};
  final _tabs = <String, WebPageRequest>{};
  final _recovering = <String>{};
  final _handled = <String, Set<String>>{};
  final _fallback = <String>{};
  int _sequence = 0;
  int _generation = 0;
  bool _disposed = false;

  Future<void> prewarm([String? account]) async {
    await _ensureStarted();
    final value = account?.trim() ?? '';
    if (value.isNotEmpty) await _send('warm', request: {'account': value});
  }

  Future<void> openDeferred(
    WebPageRequest seed,
    Future<WebPageRequest> Function() prepare,
  ) async {
    final generation = _generation;
    await _ensureStarted();
    if (_disposed || generation != _generation) return;
    final tabId = 'tab-${++_sequence}';
    _tabs[tabId] = seed;
    try {
      await _send('reserve', request: _payload(seed, tabId));
    } catch (_) {
      _tabs.remove(tabId);
      rethrow;
    }
    unawaited(() async {
      try {
        final request = await prepare();
        if (_disposed || generation != _generation || !_tabs.containsKey(tabId))
          return;
        _tabs[tabId] = request;
        await _send('load', request: _payload(request, tabId));
      } catch (error) {
        if (_tabs.containsKey(tabId)) {
          onError('网页加载失败，请重试');
          try {
            await _send('close', request: {'tabId': tabId});
          } catch (_) {}
        }
      }
    }());
  }

  Future<void> open(WebPageRequest request) {
    return _open(request);
  }

  Future<void> _open(WebPageRequest request) async {
    final generation = _generation;
    final tabId = 'tab-${++_sequence}';
    await _ensureStarted();
    if (_disposed || generation != _generation) return;
    _tabs[tabId] = request;
    try {
      await _send('open', request: _payload(request, tabId));
    } catch (_) {
      _tabs.remove(tabId);
      rethrow;
    }
  }

  Future<void> _ensureStarted() {
    if (_disposed) return Future.error(StateError('浏览器已关闭'));
    if (_starting != null) return _starting!;
    if (_process != null && _socket != null) return Future.value();
    return _starting = _start().whenComplete(() => _starting = null);
  }

  Future<void> _start() async {
    final executable = File(
      '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}browser_host${Platform.pathSeparator}HuaZhu.BrowserHost.exe',
    );
    if (!await executable.exists()) throw StateError('浏览器文件缺失，请重新安装应用');
    final ready = Completer<void>();
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final token = List.generate(
      4,
      (_) => Random.secure().nextInt(0x100000000).toRadixString(16),
    ).join();
    late final Process process;
    try {
      process = await Process.start(executable.path, [
        '--data-root',
        '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}browser-profiles',
        '--parent',
        '$pid',
        '--port',
        '${server.port}',
        '--token',
        token,
      ], workingDirectory: executable.parent.path);
    } catch (_) {
      await server.close();
      rethrow;
    }
    _process = process;
    process.stdout.drain<void>();
    process.stderr.drain<void>();
    try {
      _socket = await Future.any<Socket>([
        server.first.timeout(const Duration(seconds: 30)),
        process.exitCode.then<Socket>((_) => throw StateError('浏览器启动失败，请重试')),
      ]);
    } finally {
      await server.close();
    }
    final socket = _socket!;
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          if (_process != process || _socket != socket) return;
          try {
            final message = jsonDecode(line) as Map<String, dynamic>;
            if (message['type'] == 'ready') {
              if (message['token'] == token) {
                if (!ready.isCompleted) ready.complete();
              } else if (!ready.isCompleted) {
                ready.completeError(StateError('浏览器连接校验失败'));
              }
            } else {
              unawaited(_onMessage(message));
            }
          } catch (_) {
            /* Native diagnostics must not be treated as protocol messages. */
          }
        });
    unawaited(
      process.exitCode.then((_) {
        if (_process != process) return;
        _process = null;
        if (_socket == socket) {
          _socket = null;
          socket.destroy();
        }
        final error = StateError('浏览器已退出，请重新打开网页');
        if (!ready.isCompleted) ready.completeError(error);
        for (final completion in _pending.values) {
          if (!completion.isCompleted) completion.completeError(error);
        }
        _pending.clear();
        _tabs.clear();
      }),
    );
    try {
      await ready.future.timeout(const Duration(seconds: 30));
    } catch (_) {
      process.kill();
      socket.destroy();
      if (_socket == socket) _socket = null;
      rethrow;
    }
  }

  Future<void> _send(String command, {Map<String, Object?>? request}) async {
    final socket = _socket;
    if (socket == null) throw StateError('浏览器未启动');
    final id = '${++_sequence}';
    final completion = Completer<void>();
    _pending[id] = completion;
    final openingTab = (command == 'open' || command == 'reserve')
        ? (request?['tabId'] as String?)
        : null;
    if (openingTab != null) _openCommands[openingTab] = id;
    try {
      socket.writeln(
        jsonEncode({
          'id': id,
          'command': command,
          if (request != null) 'request': request,
        }),
      );
      await completion.future.timeout(const Duration(seconds: 45));
    } finally {
      _pending.remove(id);
      if (openingTab != null && _openCommands[openingTab] == id) {
        _openCommands.remove(openingTab);
      }
    }
  }

  Future<void> _onMessage(Map<String, dynamic> message) async {
    final type = message['type'];
    if (type == 'reply') {
      final pending = _pending[message['id']];
      if (pending != null && !pending.isCompleted) {
        if (message['success'] == true) {
          pending.complete();
        } else {
          pending.completeError(
            StateError(message['message'] as String? ?? '网页打开失败'),
          );
        }
      }
      return;
    }
    final tabId = message['tabId'] as String?;
    final request = _tabs[tabId];
    if (tabId == null || request == null) return;
    if (type == 'opened' || type == 'closed') {
      final command = _openCommands.remove(tabId);
      final completion = _pending[command];
      if (completion != null && !completion.isCompleted) completion.complete();
      if (type == 'opened') return;
    }
    if (type == 'closed') {
      _tabs.remove(tabId);
      _handled.remove(tabId);
      _fallback.remove(tabId);
      return;
    }
    if (type == 'evaluation') {
      onEvaluation(message['state'] as String? ?? '');
      return;
    }
    final current = Uri.tryParse(message['url'] as String? ?? '');
    if (current == null || !{'http', 'https'}.contains(current.scheme)) return;
    if (type == 'popup') {
      // Keep server-provided popup URLs in the same account's browser context.
      final payload = _payload(request, 'tab-${++_sequence}', url: current);
      final newId = payload['tabId']! as String;
      _tabs[newId] = request.redirectedTo(current);
      try {
        await _send('open', request: payload);
      } catch (_) {
        _tabs.remove(newId);
        onError('网页打开失败，请重试');
      }
      return;
    }
    if (type != 'navigation' || _recovering.contains(tabId)) return;
    final handled = _handled.putIfAbsent(tabId, () => <String>{});
    if (!handled.add(current.toString())) return;
    _recovering.add(tabId);
    final generation = _generation;
    try {
      final replacement = await recover(
        request,
        current,
        _fallback.contains(tabId),
      );
      if (replacement == null ||
          generation != _generation ||
          !_tabs.containsKey(tabId))
        return;
      _fallback.add(tabId);
      _tabs[tabId] = replacement;
      await _send('navigate', request: _payload(replacement, tabId));
    } catch (_) {
      if (generation == _generation) onError('网页登录恢复失败，请重新打开');
    } finally {
      _recovering.remove(tabId);
    }
  }

  Map<String, Object?> _payload(
    WebPageRequest request,
    String tabId, {
    Uri? url,
  }) {
    final payload = sessions.desktopPayload(request, tabId, url: url);
    payload['darkMode'] = isDarkMode();
    final colors = EcjtuGlass.forBrightness(
      isDarkMode() ? Brightness.dark : Brightness.light,
      EcjtuGlass.platformStyle,
    );
    payload['chromeColors'] = {
      ...colors.nativeChromeColors,
      'surfaceColor': colors.panel.toARGB32(),
      'textColor': colors.text.toARGB32(),
      'mutedColor': colors.muted.toARGB32(),
      'accentColor': colors.accent.toARGB32(),
    };
    return payload;
  }

  Future<void> closeAll() async {
    _generation++;
    _tabs.clear();
    _handled.clear();
    _fallback.clear();
    if (_process != null) {
      try {
        await _send('closeAll');
      } catch (_) {
        _process?.kill();
      }
    }
  }

  void dispose() {
    _disposed = true;
    _generation++;
    final process = _process;
    final socket = _socket;
    if (process != null && socket != null) {
      socket.writeln(jsonEncode({'id': 'shutdown', 'command': 'shutdown'}));
      unawaited(socket.flush().whenComplete(socket.destroy));
    }
  }
}
