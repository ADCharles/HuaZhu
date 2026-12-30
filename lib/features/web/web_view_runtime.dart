import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../settings/settings_models.dart';

class WebViewRuntime {
  WebViewRuntime._();

  static final _profiles = <String, Future<WebViewEnvironment>>{};
  static WebViewEnvironment? environment;
  static Future<void>? _initialization;
  static int _historyRevision = 0;
  static NetworkRouteMode activeNetworkRouteMode = NetworkRouteMode.system;
  static String activeHttpProxy = '';

  static void configure({
    NetworkRouteMode networkRouteMode = NetworkRouteMode.system,
    String httpProxy = '',
  }) {
    activeNetworkRouteMode = networkRouteMode;
    activeHttpProxy = httpProxy;
  }

  static bool get usesAccountProfiles =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static Future<void> ensureInitialized() async {
    if (!usesAccountProfiles) return;
    await (_initialization ??= () async {
      try {
        environment = await _createEnvironment(null);
      } catch (_) {
        environment = null;
      }
    }());
  }

  static Future<WebViewEnvironment?> forAccount(String studentId) async {
    if (!usesAccountProfiles) return null;
    if (studentId.isEmpty) throw StateError('请先选择账户');
    return _profiles.putIfAbsent(studentId, () async {
      try {
        final root = await _accountFolder(studentId);
        return await _createEnvironment(root);
      } catch (_) {
        _profiles.remove(studentId);
        rethrow;
      }
    });
  }

  static Future<String> _accountFolder(String studentId) async {
    final data = await getApplicationSupportDirectory();
    return p.join(
      data.path,
      'browser-profiles',
      sha256.convert(utf8.encode(studentId)).toString(),
    );
  }

  static Future<void> selectHistoryProfile(String? studentId) async {
    if (!usesAccountProfiles) return;
    final revision = ++_historyRevision;
    final root = studentId == null ? null : await _accountFolder(studentId);
    if (revision != _historyRevision) return;
    await const MethodChannel(
      'com.pichillilorenzo/flutter_inappbrowser',
    ).invokeMethod<void>('selectBrowserProfile', root);
  }

  static Future<WebViewEnvironment> _createEnvironment(String? root) async {
    final networkRouteMode = activeNetworkRouteMode;
    final httpProxy = activeHttpProxy;
    final availableVersion = await WebViewEnvironment.getAvailableVersion()
        .timeout(const Duration(seconds: 4));
    if (availableVersion == null) throw StateError('WebView2 不可用');
    // WebView2's fluent overlay scrollbars stay hidden until hover and
    // ignore ::-webkit-scrollbar styling, which makes the horizontal
    // scrollbar in the narrow sidebar pane appear missing. Disable that
    // style so the classic custom-drawn scrollbars from the injected CSS
    // apply instead.
    const scrollbarFeatureDisable =
        '--disable-features=msOverlayScrollbarWinStyle,msFluentOverlayScrollbar,msOverlayScrollbarWinAnimations,OverlayScrollbar,HttpsUpgrades,HttpsFirstModeV2,HttpsFirstBalancedModeAutoEnable,HttpsFirstModeIncognito';
    const language = '--lang=zh-CN --accept-lang=zh-CN,zh,en-US,en';
    final arguments = switch (networkRouteMode) {
      NetworkRouteMode.direct =>
        '$scrollbarFeatureDisable $language --no-proxy-server',
      NetworkRouteMode.system => '$scrollbarFeatureDisable $language',
      NetworkRouteMode.httpProxy =>
        '$scrollbarFeatureDisable $language ${_proxyArgument(httpProxy)}',
    };
    return await WebViewEnvironment.create(
      settings: WebViewEnvironmentSettings(
        userDataFolder: root,
        language: 'zh-CN',
        additionalBrowserArguments: arguments,
      ),
    ).timeout(const Duration(seconds: 8));
  }

  static String _proxyArgument(String value) {
    final normalized = value.trim();
    final uri = Uri.tryParse(
      normalized.contains('://') ? normalized : 'http://$normalized',
    );
    if (uri == null || uri.host.isEmpty || !uri.hasPort) {
      return '--no-proxy-server';
    }
    return '--proxy-server=http://${uri.host}:${uri.port}';
  }
}
