import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'release_mirror.dart';
import 'update_sources.dart';
import 'resumable_download.dart';

import '../../app/notice_document.dart';
import '../../app/remote_notice_source.dart';
import 'update_models.dart';

class _GitHubResponseFailure extends UpdateFailure {
  const _GitHubResponseFailure(this.status, super.message);
  final int status;
}

class _PublicReleaseAsset extends ReleaseAsset {
  const _PublicReleaseAsset(
    this.tag, {
    required super.name,
    required super.size,
    required super.digest,
  }) : super(id: 0);
  final String tag;

  @override
  Uri uri(UpdateSource source) {
    if (source.test) throw const UpdateFailure('更新渠道不匹配');
    return Uri.https(
      'github.com',
      '/${source.repository}/releases/download/$tag/$name',
    );
  }
}

class GitHubUpdateClient {
  GitHubUpdateClient({
    required this.source,
    http.Client? client,
    this.accessToken,
    this.mirrorRepository = ReleaseMirror.configured,
  }) : _client = client ?? http.Client();
  final UpdateSource source;
  final String mirrorRepository;
  UpdateSources get _policy =>
      source.test ? UpdateSources.defaults : UpdateSources.current;
  bool get hasMirror => !source.test && ReleaseMirror.valid(mirrorRepository);
  final http.Client _client;
  final Future<String?> Function()? accessToken;

  void close() => _client.close();
  int _compareVersions(UpdateVersion left, UpdateVersion right) =>
      source.test ? left.compareTo(right) : left.compareProductTo(right);

  static bool trustedDownload(Uri uri) =>
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      {
        'api.github.com',
        'github.com',
        'release-assets.githubusercontent.com',
        'objects.githubusercontent.com',
      }.contains(uri.host);

  Future<http.StreamedResponse> _get(
    Uri uri, {
    bool binary = false,
    int offset = 0,
    bool mirror = false,
    void Function(Uri)? onFirstRedirect,
  }) async {
    final token = source.test ? await accessToken?.call() : null;
    if (source.test && (token == null || token.isEmpty)) {
      throw const UpdateFailure(
        '请先授权 GitHub 以获取测试版更新',
        needsAuthorization: true,
      );
    }
    for (var redirects = 0; redirects < 5; redirects++) {
      if (mirror
          ? !hasMirror || !ReleaseMirror.trusted(uri)
          : !trustedDownload(uri)) {
        throw const UpdateFailure('更新下载地址无效');
      }
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers.addAll({
        'Accept': binary
            ? 'application/octet-stream'
            : 'application/vnd.github+json',
        'User-Agent': 'HuaZhu-Updater',
        if (offset > 0) 'Range': 'bytes=$offset-',
        if (!mirror) 'X-GitHub-Api-Version': '2026-03-10',
      });
      // Signed asset redirects must never receive the user's GitHub token.
      if (token != null &&
          uri.host == 'api.github.com' &&
          uri.path.startsWith('/repos/${source.repository}/')) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if ([301, 302, 303, 307, 308].contains(response.statusCode)) {
        final location = response.headers['location'];
        await response.stream.listen(null).cancel();
        if (!binary || location == null) {
          throw const UpdateFailure('更新服务返回了无效地址');
        }
        uri = uri.resolve(location);
        if (redirects == 0) onFirstRedirect?.call(uri);
        continue;
      }
      if (response.statusCode != 200 &&
          !(offset > 0 && response.statusCode == 206)) {
        await response.stream.listen(null).cancel();
        if (source.test && [401, 404].contains(response.statusCode)) {
          throw const UpdateFailure(
            'GitHub 授权已失效或尚未获得测试仓库访问权限',
            needsAuthorization: true,
          );
        }
        if ([403, 429].contains(response.statusCode)) {
          throw _GitHubResponseFailure(
            response.statusCode,
            'GitHub 暂时限制了访问，请稍后重试',
          );
        }
        throw _GitHubResponseFailure(
          response.statusCode,
          '更新服务暂不可用（${response.statusCode}）',
        );
      }
      return response;
    }
    throw const UpdateFailure('更新下载重定向次数过多');
  }

  Future<Uint8List> businessAsset({bool mirror = false}) async {
    if (source.test || (mirror && !hasMirror))
      throw const UpdateFailure('更新渠道不匹配');
    const tag = 'huazhu-hotfix-v1';
    const name = 'hotfix.hzc';
    final url = mirror
        ? ReleaseMirror.asset(mirrorRepository, tag, name)
        : Uri.https(
            'github.com',
            '/${source.repository}/releases/download/$tag/$name',
          );
    final response = await _get(
      url.replace(
        queryParameters: {
          'v': '${DateTime.now().millisecondsSinceEpoch ~/ 900000}',
        },
      ),
      binary: true,
      mirror: mirror,
    );
    final data = BytesBuilder(copy: false);
    await for (final chunk
        in response.stream
            .where((c) => c.isNotEmpty)
            .timeout(const Duration(seconds: 30))) {
      if (data.length + chunk.length > 262656)
        throw const FormatException('Business update size');
      data.add(chunk);
    }
    if (data.isEmpty) throw const FormatException('Empty business update');
    return data.takeBytes();
  }

  Future<List<int>> _small(Uri uri, {bool binary = false}) async {
    try {
      return await _readMetadata(uri, binary);
    } on TimeoutException {
      return _readMetadata(uri, binary);
    } on http.ClientException {
      return _readMetadata(uri, binary);
    }
  }

  Future<List<int>> _readMetadata(
    Uri uri,
    bool binary, {
    void Function(Uri)? onFirstRedirect,
    bool mirror = false,
  }) async {
    final response = await _get(
      uri,
      mirror: mirror,
      binary: binary,
      onFirstRedirect: onFirstRedirect,
    );
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 30),
    )) {
      bytes.addAll(chunk);
      if (bytes.length > 2 * 1024 * 1024) {
        throw const UpdateFailure('更新信息过大');
      }
    }
    return bytes;
  }

  Future<Uint8List?> noticeAsset({
    required String tag,
    bool signedOnly = false,
  }) async {
    if (source.test ||
        !const {
          'app-notices-dev',
          'app-notices-test',
          'app-notices-v2',
          'app-notices-other',
        }.contains(tag)) {
      throw const FormatException('Notice source');
    }
    if (tag != 'app-notices-v2') return _githubNotice(tag, signedOnly);
    return _ordered<Uint8List?>(_policy.notices, (mirror) async {
      if (!mirror) return _githubNotice(tag, signedOnly);
      final url = ReleaseMirror.asset(mirrorRepository, tag, 'notices.hzc');
      final bytes = await _readMetadata(url, true, mirror: true);
      if (bytes.isEmpty || bytes.length > 262656)
        throw const FormatException('Notice size');
      return Uint8List.fromList(bytes);
    }, tryEmpty: true);
  }

  Future<T> _ordered<T>(
    List<UpdateOrigin> origins,
    Future<T> Function(bool) load, {
    bool tryEmpty = false,
  }) async {
    for (final origin in origins) {
      final mirror = origin == UpdateOrigin.cnb;
      if (mirror && !hasMirror) {
        if (origin == origins.last) throw const UpdateFailure('备用源不可用');
        continue;
      }
      try {
        final value = await load(mirror);
        if (tryEmpty && value == null && origin != origins.last) continue;
        return value;
      } on Object {
        if (origin == origins.last) rethrow;
      }
    }
    throw const UpdateFailure('更新源不可用');
  }

  Future<Uint8List?> _githubNotice(String tag, bool signedOnly) async {
    // Once migrated, a fixed release link and the in-app signature suffice for polling.
    if (!signedOnly) {
      try {
        return await _noticeFromRelease(tag);
      } on _GitHubResponseFailure catch (error) {
        if (error.status != 403 && error.status != 429) rethrow;
      }
    }
    const name = 'notices.hzc';
    final url = Uri.https(
      'github.com',
      '/${source.repository}/releases/download/$tag/$name',
      {'v': '${DateTime.now().millisecondsSinceEpoch ~/ 60000}'},
    );
    try {
      final bytes = await _small(url, binary: true);
      if (bytes.isEmpty || bytes.length > 262656)
        throw const FormatException('Notice size');
      return Uint8List.fromList(bytes);
    } on _GitHubResponseFailure catch (error) {
      if (error.status != 404) rethrow;
    }
    return null;
  }

  Future<Uint8List?> _noticeFromRelease(String tag) async {
    final release =
        jsonDecode(
              utf8.decode(
                await _small(
                  Uri.https(
                    'api.github.com',
                    '/repos/${source.repository}/releases/tags/$tag',
                    {'t': '${DateTime.now().millisecondsSinceEpoch}'},
                  ),
                ),
              ),
            )
            as Map<String, dynamic>;
    if (release['draft'] == true) return null;
    final assets = release['assets'] as List? ?? const [];
    const name = 'notices.hzc';
    final matches = assets.where((a) => a['name'] == name);
    if (matches.isEmpty) return null;
    final value = matches.single;
    final id = value['id'];
    if (id is! int || (value['size'] as num? ?? 0) > 262656)
      throw const FormatException('Notice asset');
    final bytes = await _small(
      Uri.https(
        'api.github.com',
        '/repos/${source.repository}/releases/assets/$id',
      ),
      binary: true,
    );
    final digest = value['digest'] as String?;
    if (digest == null || digest != 'sha256:${sha256Bytes(bytes)}')
      throw const FormatException('Notice digest');
    if (value['size'] != bytes.length)
      throw const FormatException('Notice size');
    return Uint8List.fromList(bytes);
  }

  Future<Map<String, dynamic>?> applicationNotices(
    RemoteNoticeSource channel,
  ) async {
    final bytes = await noticeAsset(tag: channel.tag);
    return bytes == null ? null : NoticeDocument.open(channel, bytes).config;
  }

  Future<UpdateRelease?> latest(String architecture, UpdateVersion current) =>
      _withPublicFallback(
        'windows',
        architecture,
        current,
        () => _latestWindows(architecture, current),
      );

  Future<UpdateRelease?> latestAndroid(UpdateVersion current) =>
      _withPublicFallback(
        'android',
        'arm64',
        current,
        () => _latestAndroid(current),
      );

  Future<UpdateRelease?> _withPublicFallback(
    String platform,
    String architecture,
    UpdateVersion current,
    Future<UpdateRelease?> Function() read,
  ) async {
    final policy = _policy;
    return _ordered<UpdateRelease?>(policy.metadata, (mirror) async {
      if (mirror) {
        final tag = policy.tags[platform];
        if (tag == null) throw const UpdateFailure('缺少对应平台的版本信息');
        return _publicLatest(platform, architecture, current, mirrorTag: tag);
      }
      return _githubLatest(platform, architecture, current, read);
    });
  }

  Future<UpdateRelease?> _githubLatest(
    String platform,
    String architecture,
    UpdateVersion current,
    Future<UpdateRelease?> Function() read,
  ) async {
    try {
      return await read();
    } on _GitHubResponseFailure catch (failure) {
      if (source.test || (failure.status != 403 && failure.status != 429))
        rethrow;
      try {
        return await _publicLatest(platform, architecture, current);
      } on _GitHubResponseFailure {
        throw failure;
      }
    }
  }

  Future<UpdateRelease?> _publicLatest(
    String platform,
    String architecture,
    UpdateVersion current, {
    String? mirrorTag,
  }) async {
    const invalid = UpdateFailure('更新信息校验失败');
    if (!const {'arm64', 'x64'}.contains(architecture)) throw invalid;
    final prefix = '/${source.repository}/releases';
    final name = 'update-$platform-$architecture.json';
    String? tag = mirrorTag;
    final bytes = mirrorTag != null
        ? await _readMetadata(
            ReleaseMirror.asset(mirrorRepository, mirrorTag, name),
            true,
            mirror: true,
          )
        : await _readMetadata(
            Uri.https('github.com', '$prefix/latest/download/$name'),
            true,
            onFirstRedirect: (location) {
              // Pin both files to the same release, even if another release lands mid-check.
              final parts = location.pathSegments;
              if (!trustedDownload(location) ||
                  location.host != 'github.com' ||
                  parts.length != 6 ||
                  '/${parts.take(3).join('/')}' != prefix ||
                  parts[3] != 'download' ||
                  parts[5] != name)
                throw invalid;
              tag = parts[4];
            },
          );
    final pinned = tag;
    if (pinned == null) throw invalid;
    final match = RegExp(
      r'^(?:(windows|android)-)?v(\d+\.\d+\.\d+)(?:\+(\d+))?$',
    ).firstMatch(pinned);
    if (match == null || (match[1] != null && match[1] != platform))
      throw invalid;
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map<String, dynamic> ||
        json['schema'] != 1 ||
        !validUpdateProduct(json['product']) ||
        json['channel'] != source.channel ||
        json['platform'] != platform ||
        json['architecture'] != architecture ||
        json['version'] != match[2] ||
        json['buildNumber'] is! int ||
        (match[3] != null && match[3] != json['buildNumber'].toString()))
      throw invalid;
    final version = UpdateVersion.parse(match[2]!, json['buildNumber']);
    if (version.compareProductTo(current) <= 0 ||
        (platform == 'android' && version.build <= current.build))
      return null;
    final file = json['asset'];
    final size = json['size'];
    final hash = json['sha256'];
    if (file is! String ||
        size is! int ||
        size <= 0 ||
        size > 2 * 1024 * 1024 * 1024 ||
        hash is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash))
      throw invalid;
    if (platform == 'android' &&
        !['HuaZhu', 'HuaZhu-Pro', 'ECJTU-Tools-Pro'].any(
          (product) =>
              file == '$product-android-${version.version}.apk' ||
              file == '$product-android-${version.label}.apk',
        ))
      throw invalid;
    final sums = mirrorTag != null
        ? await _readMetadata(
            ReleaseMirror.asset(mirrorRepository, pinned, 'SHA256SUMS.txt'),
            true,
            mirror: true,
          )
        : await _small(
            Uri.https('github.com', '$prefix/download/$pinned/SHA256SUMS.txt'),
            binary: true,
          );
    final checks = const LineSplitter()
        .convert(utf8.decode(sums))
        .map((s) => s.trim().split(RegExp(r'\s+')))
        .where(
          (s) => s.length == 2 && s[1].replaceFirst(RegExp(r'^\*'), '') == file,
        )
        .toList();
    if (checks.length != 1 || checks.single.first != hash) throw invalid;
    final asset = _PublicReleaseAsset(
      pinned,
      name: file,
      size: size,
      digest: 'sha256:$hash',
    );
    if (platform == 'windows')
      return UpdateRelease.fromManifest(
        json,
        source: source,
        architecture: architecture,
        tag: pinned,
        notes: '',
        assets: [asset],
      );
    return UpdateRelease(
      version: version,
      installer: asset,
      sha256: hash,
      notes: '',
      tag: pinned,
      channel: source.channel,
      architecture: 'android',
    );
  }

  Future<UpdateRelease?> _latestWindows(
    String architecture,
    UpdateVersion current,
  ) async {
    if (source.test) {
      return source.latestTest('windows', architecture, current, _small);
    }
    UpdateRelease? newest;
    for (var page = 1; page <= 5; page++) {
      final uri = source.releases.replace(
        queryParameters: {'per_page': '100', 'page': '$page'},
      );
      final releases = jsonDecode(utf8.decode(await _small(uri))) as List;
      for (final raw in releases) {
        final release = raw as Map<String, dynamic>;
        if (release['draft'] == true || release['prerelease'] != false) {
          continue;
        }
        final tag = release['tag_name'] as String;
        final match = RegExp(
          r'^(?:windows-)?v(\d+\.\d+\.\d+)(?:\+(\d+))?$',
        ).firstMatch(tag);
        if (match == null ||
            UpdateVersion.parse(match[1]!, 0).compareProductTo(current) <= 0) {
          continue;
        }
        if (match[2] != null) {
          final version = UpdateVersion.parse(match[1]!, int.parse(match[2]!));
          if (_compareVersions(version, current) <= 0 ||
              (newest != null &&
                  _compareVersions(version, newest.version) <= 0))
            continue;
        }
        final assets = (release['assets'] as List)
            .map(
              (value) => ReleaseAsset.fromJson(value as Map<String, dynamic>),
            )
            .toList();
        final manifests = assets
            .where((asset) => asset.name == source.manifestName(architecture))
            .toList();
        if (manifests.length != 1) continue;
        final bytes = await _small(manifests.single.uri(source), binary: true);
        if (manifests.single.digest != null &&
            manifests.single.digest != 'sha256:${sha256Bytes(bytes)}') {
          throw const UpdateFailure('更新信息校验失败');
        }
        final candidate = UpdateRelease.fromManifest(
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
          source: source,
          architecture: architecture,
          tag: tag,
          notes: release['body'] as String? ?? '',
          assets: assets,
        );
        if (_compareVersions(candidate.version, current) > 0 &&
            (newest == null ||
                _compareVersions(candidate.version, newest.version) > 0)) {
          newest = candidate;
        }
      }
      if (releases.length < 100) break;
    }
    return newest;
  }

  Future<UpdateRelease?> _latestAndroid(UpdateVersion current) async {
    if (source.test) {
      return source.latestTest('android', 'arm64', current, _small);
    }
    UpdateRelease? newest;
    for (var page = 1; page <= 5; page++) {
      final uri = source.releases.replace(
        queryParameters: {'per_page': '100', 'page': '$page'},
      );
      final releases = jsonDecode(utf8.decode(await _small(uri))) as List;
      for (final raw in releases) {
        final value = raw as Map<String, dynamic>;
        if (value['draft'] == true || value['prerelease'] != false) {
          continue;
        }
        final tag = value['tag_name'] as String;
        final match = RegExp(
          r'^(?:android-)?v(\d+\.\d+\.\d+)(?:\+(\d+))?$',
        ).firstMatch(tag);
        if (match == null ||
            UpdateVersion.parse(match[1]!, 0).compareProductTo(current) <= 0) {
          continue;
        }
        final assets = (value['assets'] as List)
            .map((item) => ReleaseAsset.fromJson(item as Map<String, dynamic>))
            .toList();
        final packages = assets
            .where((asset) => asset.name.endsWith('.apk'))
            .toList();
        if (packages.length != 1) continue;
        final apk = packages.single;
        Map<String, dynamic>? manifest;
        if (match[2] == null ||
            assets.any((a) => a.name == 'update-android-arm64.json')) {
          final manifests = assets
              .where((a) => a.name == 'update-android-arm64.json')
              .toList();
          if (manifests.length != 1) continue;
          final bytes = await _small(
            manifests.single.uri(source),
            binary: true,
          );
          if (manifests.single.digest != null &&
              manifests.single.digest != 'sha256:${sha256Bytes(bytes)}') {
            throw const UpdateFailure('更新信息校验失败');
          }
          manifest = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
          if (manifest['schema'] != 1 ||
              !validUpdateProduct(manifest['product']) ||
              manifest['platform'] != 'android' ||
              manifest['architecture'] != 'arm64' ||
              manifest['channel'] != source.channel ||
              manifest['version'] != match[1] ||
              manifest['buildNumber'] is! int ||
              (match[2] != null &&
                  manifest['buildNumber'] != int.parse(match[2]!)) ||
              manifest['asset'] != apk.name ||
              manifest['size'] != apk.size) {
            throw const UpdateFailure('更新包与当前版本不匹配');
          }
        }
        final version = UpdateVersion.parse(
          match[1]!,
          manifest?['buildNumber'] as int? ?? int.parse(match[2]!),
        );
        if (version.build <= current.build ||
            _compareVersions(version, current) <= 0 ||
            newest != null && _compareVersions(version, newest.version) <= 0)
          continue;
        var hash = apk.digest?.replaceFirst('sha256:', '');
        final checksum = assets
            .where(
              (asset) =>
                  asset.name == 'SHA256SUMS.txt' ||
                  asset.name == '${apk.name}.sha256',
            )
            .firstOrNull;
        hash ??= manifest?['sha256'] as String?;
        if (hash == null && checksum != null) {
          final text = utf8.decode(
            await _small(checksum.uri(source), binary: true),
          );
          for (final line in text.split('\n')) {
            final fields = line.trim().split(RegExp(r'\s+'));
            if (fields.length >= 2 &&
                fields.skip(1).join(' ').replaceFirst('*', '') == apk.name)
              hash = fields.first;
          }
        }
        if (hash == null ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
            apk.size <= 0 ||
            apk.size > 2 * 1024 * 1024 * 1024)
          throw const UpdateFailure('更新包校验信息不完整');
        if (manifest != null && manifest['sha256'] != hash) {
          throw const UpdateFailure('更新包校验信息不一致');
        }
        newest = UpdateRelease(
          version: version,
          installer: apk,
          sha256: hash,
          notes: value['body'] as String? ?? '',
          tag: tag,
          channel: source.channel,
          architecture: 'android',
        );
      }
      if (releases.length < 100) break;
    }
    return newest;
  }

  Future<void> download(
    UpdateRelease release,
    File destination,
    void Function(int received, int total) progress,
  ) async {
    if (release.channel != source.channel) throw const UpdateFailure('更新渠道不匹配');
    final size = release.installer.size;
    final order = _policy.packages
        .where((origin) => origin == UpdateOrigin.github || hasMirror)
        .toList();
    if (order.isEmpty) throw const UpdateFailure('更新源不可用');
    Future<http.StreamedResponse> open(UpdateOrigin origin, int offset) {
      if (origin == UpdateOrigin.github) {
        return _get(
          release.installer.uri(source),
          binary: true,
          offset: offset,
        );
      }
      return _get(
        ReleaseMirror.asset(
          mirrorRepository,
          release.tag,
          release.installer.name,
        ),
        binary: true,
        offset: offset,
        mirror: true,
      );
    }

    await downloadVerifiedFile(
      destination: destination,
      size: size,
      sha256: release.sha256,
      primary: (offset) => open(order.first, offset),
      mirror: order.length > 1 ? (offset) => open(order.last, offset) : null,
      onProgress: (fraction) => progress((fraction * size).round(), size),
    );
  }
}
