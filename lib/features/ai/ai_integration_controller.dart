import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'ai_bridge.dart';
import 'ai_mcp_server.dart';
import 'mcp_client_config.dart';

enum AiConnectionState { stopped, starting, running, stopping, failed }

class AiIntegrationController extends ChangeNotifier {
  AiIntegrationController({
    required this.bridge,
    AiMcpServer? server,
    String? connectorExecutable,
  }) : server = server ?? AiMcpServer(bridge: bridge),
       _connectorExecutable =
           connectorExecutable ??
           File.fromUri(
             File(
               Platform.resolvedExecutable,
             ).uri.resolve(Platform.isWindows ? 'HuaZhu-MCP.exe' : 'huazhu-mcp'),
           ).path {
    if (!identical(this.server.bridge, bridge)) {
      throw ArgumentError('Server and controller must share the same bridge');
    }
    _subscription = bridge.changes.listen((_) => _notify());
  }

  final AiBridge bridge;
  final AiMcpServer server;
  late final StreamSubscription<void> _subscription;
  AiConnectionState _state = AiConnectionState.stopped;
  String? _error;
  bool _disposed = false;
  Future<void>? _closing;
  String _connectorExecutable;

  AiConnectionState get state => _state;
  String? get error => _error;
  Uri? get endpoint => server.endpoint;
  bool get supportsExternalConnection => server.supportsExternalConnection;
  String get connectorExecutable => _connectorExecutable;
  void selectConnectorExecutable(String path) {
    if (_disposed || !supportsExternalConnection) return;
    _connectorExecutable = File(path).absolute.path;
    _notify();
  }

  String get clientConfiguration =>
      mcpClientConfiguration(connectorExecutable, endpoint);

  Future<String> connectionPrompt() async {
    final executable = connectorExecutable;
    final hasConnector = await File(executable).exists();
    final address = endpoint;
    final lines = [
      '请帮我连接这台电脑上运行的华助（HuaZhu），连接名称为 $mcpServerName。'
          '如果已有可用的连接，请直接复用。',
      if (hasConnector) ...[
        '如需添加连接，请使用以下 MCP stdio 配置，保留已有的其他服务：',
        mcpClientConfiguration(executable, address),
      ],
      if (address != null) '也可以通过本机 Streamable HTTP 连接 $address。',
      if (hasConnector)
        '如果当前客户端无法直接添加 MCP，但可以在本机运行命令，'
            '请按配置中的 command 和 args 调用连接器，追加 tools 参数列出工具。'
            '后续可用 call <工具名> --args-json <JSON对象> 调用工具。',
      '请实际列出工具，再调用 read_skill（参数 {"skillId":"huazhu"}）读取华助操作指南。'
          '连接成功后告诉我工具数量和能协助的事项。若无法连接，请说明具体原因。'
          '本次只验证连接，无需读取个人数据或执行其他操作。',
    ];
    return lines.join('\n');
  }

  bool get busy =>
      state == AiConnectionState.starting ||
      state == AiConnectionState.stopping;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<bool> start() async {
    if (_disposed || _closing != null || busy) return false;
    if (!supportsExternalConnection) return false;
    _state = AiConnectionState.starting;
    _error = null;
    _notify();
    try {
      await server.start();
      if (_disposed || _closing != null) return false;
      _state = AiConnectionState.running;
      return true;
    } catch (_) {
      if (!_disposed && _closing == null) {
        _state = AiConnectionState.failed;
        _error = '连接服务未能启动，请检查端口是否被占用后重试';
      }
      return false;
    } finally {
      _notify();
    }
  }

  Future<void> stop() async {
    if (_disposed || _closing != null) return;
    _state = AiConnectionState.stopping;
    _notify();
    await server.stop();
    _state = AiConnectionState.stopped;
    _error = null;
    _notify();
  }

  /// Await before disposing the shell; the shell owns and closes the bridge.
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    await server.stop();
    _state = AiConnectionState.stopped;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    unawaited(close());
    super.dispose();
  }
}
