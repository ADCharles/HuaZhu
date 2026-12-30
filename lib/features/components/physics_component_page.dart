import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_inappwebview_windows/flutter_inappwebview_windows.dart'
    show WindowsWebViewPresentation;
import 'package:printing/printing.dart';
import '../physics/physics_storage_scope.dart';
import '../../theme/ecjtu_theme.dart';
import '../web/web_view_runtime.dart';
import '../workbench/smart_work_widgets.dart';
import 'physics_component_manager.dart';

class PhysicsComponentPage extends StatefulWidget {
  const PhysicsComponentPage({
    super.key,
    required this.calculatorId,
    required this.studentId,
    required this.onBack,
    required this.visible,
  });
  final bool visible;
  final String? calculatorId;
  final String studentId;
  final VoidCallback onBack;
  @override
  State<PhysicsComponentPage> createState() => _PhysicsComponentPageState();
}

class _PhysicsComponentPageState extends State<PhysicsComponentPage> {
  HttpServer? _server;
  String? _url;
  String? _error;
  bool _leased = false;
  bool _starting = false;
  bool _ready = false;
  bool _engineReady = false;
  InAppWebViewController? _controller;
  Timer? _readyTimer;
  HeadlessInAppWebView? _headless;
  final _keepAlive = InAppWebViewKeepAlive();
  bool _headlessStarted = false;
  bool _attached = false;
  final _token = List.generate(
    32,
    (_) => Random.secure().nextInt(256),
  ).map((v) => v.toRadixString(16).padLeft(2, '0')).join();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_starting) {
      _starting = true;
      unawaited(_start());
    }
  }

  @override
  void didUpdateWidget(covariant PhysicsComponentPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.calculatorId != oldWidget.calculatorId) {
      _ready = false;
      if (_engineReady && widget.visible) unawaited(_showCalculator());
    }
  }

  Future<void> _showCalculator() async {
    await _controller?.evaluateJavascript(
      source:
          'globalThis.ecjtuPhysicsOpen(${jsonEncode(widget.calculatorId ?? '')})',
    );
  }

  Future<void> _start() async {
    try {
      await WebViewRuntime.ensureInitialized();
      if (!mounted) return;
      final manager = PhysicsComponentManager.instance;
      await manager.initialize();
      if (!manager.installed) throw StateError('请在组件管理中安装物理实验');
      if (!mounted) return;
      manager.leases++;
      _leased = true;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      if (!mounted) {
        await server.close(force: true);
        return;
      }
      _server = server;
      final options = {
        'calculator': widget.calculatorId ?? '',
        'font':
            Theme.of(context).textTheme.bodyMedium?.fontFamily ??
            EcjtuTheme.platformFontSentinel,
        'platform': Platform.isAndroid ? 'android' : (Platform.isIOS ? 'ios' : 'windows'),
        'dark': '${Theme.of(context).brightness == Brightness.dark}',
        'textScale': '${MediaQuery.textScalerOf(context).scale(1)}',
      };
      final url = Uri(
        scheme: 'http',
        host: '127.0.0.1',
        port: server.port,
        path: '/$_token/index.html',
        queryParameters: options,
      );
      server.listen((request) {
        unawaited(_handle(request));
      });
      _url = url.toString();
      _headless = HeadlessInAppWebView(
        webViewEnvironment: WebViewRuntime.environment,
        initialSize: MediaQuery.sizeOf(context),
        initialUrlRequest: URLRequest(url: WebUri(_url!)),
        initialSettings: _webSettings(),
        onWebViewCreated: (controller) => _controller = controller,
        shouldOverrideUrlLoading: (_, action) async => _navigation(action),
        onReceivedError: (_, request, error) => _receivedError(request),
      );
      await _headless!.run();
      if (!mounted) {
        await _headless!.dispose();
        return;
      }
      setState(() => _headlessStarted = true);
      _readyTimer = Timer(const Duration(seconds: 45), () {
        if (mounted && !_ready) setState(() => _error = '物理实验载入超时，请返回后重试');
      });
    } catch (e) {
      if (mounted)
        setState(() => _error = e is StateError ? '${e.message}' : '物理实验载入失败');
    }
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final segments = request.uri.pathSegments;
      if (segments.isEmpty ||
          segments.first != _token ||
          ![
            InternetAddress.loopbackIPv4.address,
            '::1',
          ].contains(request.connectionInfo?.remoteAddress.address)) {
        request.response.statusCode = 404;
        return;
      }
      final path = segments.skip(1).join('/');
      if (path == 'bridge' && request.method == 'POST') {
        final origin = request.headers.value('origin');
        if (origin != 'http://127.0.0.1:${_server?.port}') {
          request.response.statusCode = 403;
          return;
        }
        final bytes = <int>[];
        await for (final chunk in request.timeout(
          const Duration(seconds: 15),
        )) {
          bytes.addAll(chunk);
          if (bytes.length > 32 * 1024 * 1024)
            throw const FormatException('Request size');
        }
        final payload = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        final data = payload['data'] as Map<String, dynamic>? ?? {};
        Object? reply;
        switch (payload['method']) {
          case 'ready':
            reply = true;
            _readyTimer?.cancel();
            _engineReady = true;
            if (mounted) {
              if (data['calculator'] == (widget.calculatorId ?? '')) {
                setState(() => _ready = true);
              } else {
                unawaited(_showCalculator());
              }
            }
          case 'error':
            reply = true;
            _readyTimer?.cancel();
            if (mounted) setState(() => _error = '物理实验载入失败，请返回后重试');
          case 'read':
            final key = data['key'] as String;
            if (!PhysicsStorageScope.baseKeys.contains(key))
              throw const FormatException('Storage key');
            reply = await PhysicsStorageScope.readRaw(key, widget.studentId);
          case 'write':
            final key = data['key'] as String;
            final value = data['value'] as String;
            if (!PhysicsStorageScope.baseKeys.contains(key) ||
                value.length > 512 * 1024) {
              throw const FormatException('Storage payload');
            }
            await PhysicsStorageScope.writeRaw(key, value, widget.studentId);
            reply = true;
          case 'pdf':
            final bytes = base64Decode(data['bytes'] as String);
            var name = data['name'] as String;
            name = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
            if (bytes.length < 5 ||
                ascii.decode(bytes.take(5).toList()) != '%PDF-') {
              throw const FormatException('PDF payload');
            }
            reply = await Printing.sharePdf(
              bytes: bytes,
              filename: name.endsWith('.pdf') ? name : '$name.pdf',
            );
          case 'back':
            reply = true;
            if (mounted) widget.onBack();
          default:
            throw const FormatException('Unknown operation');
        }
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(reply));
      } else if (request.method == 'GET') {
        if (path.isEmpty ||
            segments
                .skip(1)
                .any(
                  (s) =>
                      s.isEmpty ||
                      s == '.' ||
                      s == '..' ||
                      s.contains('\\') ||
                      s.contains(':'),
                )) {
          request.response.statusCode = 404;
          return;
        }
        if (path == 'fonts/system.ttf' && Platform.isWindows) {
          final file = File(
            '${Platform.environment['WINDIR'] ?? 'C:/Windows'}/Fonts/msyh.ttc',
          );
          request.response.headers.set('Content-Type', 'font/ttf');
          await request.response.addStream(file.openRead());
          return;
        }
        if (path == 'fonts/system.ttf' && Platform.isAndroid) {
          final file = File('/system/fonts/NotoSansCJK-Regular.ttc');
          if (await file.exists()) {
            request.response.headers.set('Content-Type', 'font/ttf');
            await request.response.addStream(file.openRead());
            return;
          }
        }
        if (path == 'fonts/system.ttf' && Platform.isIOS) {
          final data = await rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf');
          request.response.headers.set('Content-Type', 'font/ttf');
          request.response.add(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
          return;
        }
        if (path.startsWith('assets/assets/fonts/')) {
          final asset = path.substring('assets/'.length);
          final data = await rootBundle.load(asset);
          request.response.headers.set(
            'Content-Type',
            path.endsWith('.otf') ? 'font/otf' : 'font/ttf',
          );
          request.response.add(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
          return;
        }
        final file = File(
          '${PhysicsComponentManager.instance.directory.path}/$path',
        );
        if (!await file.exists()) {
          request.response.statusCode = 404;
          return;
        }
        final extension = path.split('.').last;
        final mime = switch (extension) {
          'html' => 'text/html; charset=utf-8',
          'js' => 'application/javascript',
          'wasm' => 'application/wasm',
          'json' => 'application/json',
          'svg' => 'image/svg+xml',
          'ttf' => 'font/ttf',
          'otf' => 'font/otf',
          _ => 'application/octet-stream',
        };
        request.response.headers.set('Content-Type', mime);
        request.response.headers.set('Cache-Control', 'no-store');
        await request.response.addStream(file.openRead());
      } else {
        request.response.statusCode = 405;
      }
    } catch (_) {
      request.response.statusCode = 400;
    } finally {
      await request.response.close();
    }
  }

  InAppWebViewSettings _webSettings() => InAppWebViewSettings(
    javaScriptEnabled: true,
    transparentBackground: true,
    supportZoom: false,
    useShouldOverrideUrlLoading: true,
  );
  NavigationActionPolicy _navigation(NavigationAction action) {
    final url = action.request.url;
    return url != null &&
            url.host == '127.0.0.1' &&
            url.port == _server?.port &&
            url.path.startsWith('/$_token/')
        ? NavigationActionPolicy.ALLOW
        : NavigationActionPolicy.CANCEL;
  }

  void _receivedError(WebResourceRequest request) {
    if (request.isForMainFrame == true && mounted)
      setState(() => _error = '物理实验载入失败');
  }

  @override
  void dispose() {
    _readyTimer?.cancel();
    if (_headless?.isRunning() == true) unawaited(_headless!.dispose());
    if (_attached)
      unawaited(InAppWebViewController.disposeKeepAlive(_keepAlive));
    _server?.close(force: true);
    if (_leased) PhysicsComponentManager.instance.leases--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.expand();
    if (_error != null)
      return Column(
        children: [
          SmartWorkPageHeader(
            title: '物理实验',
            backTitle: '返回计算器',
            onBack: widget.onBack,
          ),
          Padding(padding: const EdgeInsets.all(24), child: Text(_error!)),
        ],
      );
    if (_url == null || !_headlessStarted)
      return const SmartWorkLoading(message: '正在载入物理实验');
    final background = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      fit: StackFit.expand,
      children: [
        WindowsWebViewPresentation(
          visible: widget.visible,
          child: InAppWebView(
            headlessWebView: _headless,
            keepAlive: _keepAlive,
            webViewEnvironment: WebViewRuntime.environment,
            initialSettings: _webSettings(),
            onWebViewCreated: (controller) {
              _attached = true;
              _controller = controller;
              if (_engineReady) unawaited(_showCalculator());
            },
            shouldOverrideUrlLoading: (_, action) async => _navigation(action),
            onReceivedError: (_, request, error) => _receivedError(request),
          ),
        ),
        if (!_ready)
          ColoredBox(
            color: background,
            child: const SmartWorkLoading(message: '正在载入物理实验'),
          ),
      ],
    );
  }
}
