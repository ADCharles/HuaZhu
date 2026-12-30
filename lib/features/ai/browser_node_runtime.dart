import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ai_models.dart';

class BrowserNodeRuntime {
  static const officialSource = 'https://nodejs.org/dist/';
  static const mirrorSource = 'https://cdn.npmmirror.com/binaries/node/';
  static const _sourceKey = 'ai.browser.node.downloadSource';
  static const _pathKey = 'ai.browser.node.executablePath';
  static const _version = 'v24.13.0';
  static const _digest =
      'd14ba95cdce1ef7dc9ad3ac74949ca5db38b27378ee30f30a23cf26f9e875a11';
  static const _maxDownload = 96 * 1024 * 1024;

  static Future<({String executable, bool downloaded})>? _resolving;
  static String? _resolved;

  static Future<String> source() async =>
      await SharedPreferencesAsync().getString(_sourceKey) ?? mirrorSource;

  static Future<String> configuredPath() async =>
      await SharedPreferencesAsync().getString(_pathKey) ?? '';

  static Future<void> saveExecutablePath(String value) async {
    final path = value.trim().replaceAll('"', '');
    final settings = SharedPreferencesAsync();
    if (path.isEmpty) {
      await settings.remove(_pathKey);
    } else {
      if (!_nodePath(path) || !await _compatible(path)) {
        throw const FormatException('请选择兼容的 node.exe 绝对路径');
      }
      await settings.setString(_pathKey, p.normalize(path));
    }
    _resolved = null;
  }

  static bool _nodePath(String path) =>
      p.isAbsolute(path) && p.basename(path).toLowerCase() == 'node.exe';

  static Future<void> saveSource(String value) async {
    final address = Uri.tryParse(value.trim());
    if (address == null ||
        address.scheme != 'https' ||
        address.host.isEmpty ||
        address.userInfo.isNotEmpty ||
        address.hasQuery ||
        address.hasFragment) {
      throw const FormatException('请输入 HTTPS 下载源地址');
    }
    final normalized = address.toString();
    await SharedPreferencesAsync().setString(
      _sourceKey,
      normalized.endsWith('/') ? normalized : '$normalized/',
    );
  }

  static Future<({String executable, bool downloaded})>
  ensureAvailable() async {
    final resolved = _resolved;
    if (resolved != null && await File(resolved).exists()) {
      return (executable: resolved, downloaded: false);
    }
    return _resolving ??= _resolve()
        .then((result) {
          _resolved = result.executable;
          return result;
        })
        .whenComplete(() => _resolving = null);
  }

  static Future<({String executable, bool downloaded})> _resolve() async {
    final environment = Platform.environment;
    final configured = await configuredPath();
    if (configured.isNotEmpty) {
      if (!_nodePath(configured) || !await _compatible(configured)) {
        throw const AiToolException(
          'node_path_unavailable',
          '配置的 Node.js 路径不可用。请在 AI 设置的隐私与通用中更正路径，或清空它以恢复自动发现。',
        );
      }
      return (executable: configured, downloaded: false);
    }
    final environmentPath = (environment['ECJTU_NODE_PATH'] ?? '').trim();
    final candidates = <String>{
      if (_nodePath(environmentPath)) environmentPath,
      for (final entry in (environment['PATH'] ?? '').split(';'))
        if (p.isAbsolute(entry.trim().replaceAll('"', '')))
          p.join(entry.trim().replaceAll('"', ''), 'node.exe'),
      if (environment['ProgramFiles'] case final directory?)
        p.join(directory, 'nodejs', 'node.exe'),
      if (environment['LOCALAPPDATA'] case final directory?)
        p.join(directory, 'Programs', 'nodejs', 'node.exe'),
    };
    for (final candidate in candidates) {
      if (await _compatible(candidate)) {
        return (executable: candidate, downloaded: false);
      }
    }
    final support = await getApplicationSupportDirectory();
    final folder = Directory(p.join(support.path, 'browser-node', _version));
    final executable = File(p.join(folder.path, 'node.exe'));
    if (await executable.exists() &&
        (await sha256.bind(executable.openRead()).first).toString() ==
            _digest) {
      return (executable: executable.path, downloaded: false);
    }
    await folder.create(recursive: true);
    final temporary = await folder.createTemp('download-');
    final pending = File(p.join(temporary.path, 'node.exe'));
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final downloadSource = await source();
      for (final origin in {downloadSource, officialSource}) {
        final url = Uri.parse(origin).resolve('$_version/win-x64/node.exe');
        try {
          await _download(client, url, pending);
          if ((await sha256.bind(pending.openRead()).first).toString() !=
              _digest) {
            continue;
          }
          await pending.rename(executable.path);
          return (executable: executable.path, downloaded: true);
        } on SocketException {
          continue;
        } on HttpException {
          continue;
        } on TlsException {
          continue;
        } on TimeoutException {
          continue;
        }
      }
      throw const AiToolException(
        'node_download_failed',
        'Node.js 下载未完成，请检查网络或在浏览器组件中切换下载源。',
      );
    } finally {
      client.close(force: true);
      if (await pending.exists()) await pending.delete();
      await temporary.delete();
    }
  }

  static Future<bool> _compatible(String path) async {
    if (!await File(path).exists()) return false;
    try {
      final process = await Process.start(path, ['--version']);
      try {
        final result = await Future.wait<Object>([
          process.stdout.transform(const SystemEncoding().decoder).join(),
          process.stderr.drain<String>(''),
          process.exitCode,
        ]).timeout(const Duration(seconds: 3));
        if (result[2] != 0) return false;
        final version = RegExp(
          r'^v(\d+)\.(\d+)\.\d+$',
        ).firstMatch((result[0] as String).trim());
        if (version == null) return false;
        final major = int.parse(version[1]!);
        final minor = int.parse(version[2]!);
        return major >= 23 ||
            major == 22 && minor >= 12 ||
            major == 20 && minor >= 19;
      } on TimeoutException {
        process.kill();
        return false;
      }
    } on ProcessException {
      return false;
    }
  }

  static Future<void> _download(HttpClient client, Uri url, File file) async {
    final request = await client
        .getUrl(url)
        .timeout(const Duration(seconds: 10));
    final response = await request.close().timeout(const Duration(seconds: 15));
    if (response.statusCode != HttpStatus.ok ||
        response.contentLength > _maxDownload) {
      await response.drain<void>().timeout(const Duration(seconds: 10));
      throw HttpException('Node.js 下载源未返回安装文件', uri: url);
    }
    var bytes = 0;
    final data = response.timeout(const Duration(seconds: 15)).map((part) {
      bytes += part.length;
      if (bytes > _maxDownload) throw HttpException('Node.js 下载文件过大', uri: url);
      return part;
    });
    final output = file.openWrite();
    try {
      await output.addStream(data);
    } finally {
      await output.close();
    }
  }
}
