import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import 'package:pointycastle/digests/sha256.dart';

import '../../app/app_edition.dart';

bool validUpdateProduct(Object? product) =>
    product == 'ecjtu-tools-pro' || product == 'huazhu-pro';

bool validWindowsInstaller(
  String name, {
  required bool test,
  required String architecture,
  required UpdateVersion version,
}) {
  final match = RegExp(
    r'^(?:ECJTU-Tools-Pro|HuaZhu-Pro|HuaZhu)(-Test(?:-v\d+)?)?-windows-(x64|arm64)-(\d+\.\d+\.\d+)(?:\+(\d+))?-Setup\.exe$',
    caseSensitive: false,
  ).firstMatch(name);
  return match != null &&
      (match[1] != null) == test &&
      (!test ||
          version.testRevision == null ||
          match[1]!.toLowerCase() == '-test-v${version.testRevision}') &&
      match[2]!.toLowerCase() == architecture &&
      match[3] == version.version &&
      (match[4] == null || match[4] == version.build.toString());
}

Future<bool> verifyUpdateFile(String path, String hash, {int? size}) =>
    Isolate.run(() async {
      final file = File(path);
      if (!await file.exists() || (size != null && await file.length() != size))
        return false;
      return (await crypto.sha256.bind(file.openRead()).first).toString() ==
          hash;
    });

class UpdateFailure implements Exception {
  const UpdateFailure(this.message, {this.needsAuthorization = false});
  final String message;
  final bool needsAuthorization;
  @override
  String toString() => message;
}

class UpdateVersion implements Comparable<UpdateVersion> {
  const UpdateVersion(
    this.major,
    this.minor,
    this.patch,
    this.build, {
    this.testRevision,
  });
  final int major, minor, patch, build;
  final int? testRevision;

  factory UpdateVersion.parse(String version, int build, {int? testRevision}) {
    final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(version);
    if (match == null ||
        build < 0 ||
        testRevision != null && (testRevision < 1 || testRevision > 65535)) {
      throw const FormatException('Invalid update version');
    }
    return UpdateVersion(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
      build,
      testRevision: testRevision,
    );
  }
  String get version => '$major.$minor.$patch';
  String get label => '$version+$build';
  String displayLabel({required bool test}) => test
      ? '$version test v${testRevision ?? AppEdition.testRevision}'
      : version;

  int compareTestTo(UpdateVersion other) {
    final product = compareProductTo(other);
    if (product != 0) return product;
    return (testRevision ?? AppEdition.testRevision).compareTo(
      other.testRevision ?? AppEdition.testRevision,
    );
  }

  @override
  int compareTo(UpdateVersion other) {
    final left = [major, minor, patch, build];
    final right = [other.major, other.minor, other.patch, other.build];
    for (var i = 0; i < left.length; i++) {
      final result = left[i].compareTo(right[i]);
      if (result != 0) return result;
    }
    return 0;
  }

  int compareProductTo(UpdateVersion other) {
    final left = [major, minor, patch];
    final right = [other.major, other.minor, other.patch];
    for (var i = 0; i < left.length; i++) {
      final result = left[i].compareTo(right[i]);
      if (result != 0) return result;
    }
    return 0;
  }
}

class UpdateSource {
  const UpdateSource({required this.test});
  final bool test;
  String get channel => test ? 'test' : 'stable';
  String get repository => test
      ? 'ADCharles/HuaZhu'
      : 'ADCharles/HuaZhu';
  Uri get releases =>
      Uri.https('api.github.com', '/repos/$repository/releases');
  String manifestName(String architecture) =>
      'update-windows-$architecture.json';

  static final _testTag = RegExp(
    r'^huazhu-(windows|android|ios)-v(\d+\.\d+\.\d+)-test\.([1-9]\d{0,4})$',
  );

  UpdateVersion? parseTestTag(String platform, String tag) {
    if (!test) return null;
    final match = _testTag.firstMatch(tag);
    if (match == null || match[1] != platform) return null;
    try {
      final version = UpdateVersion.parse(
        match[2]!,
        0,
        testRevision: int.parse(match[3]!),
      );
      return version.version == match[2] ? version : null;
    } on FormatException {
      return null;
    }
  }

  // 标签只标识产品和测试修订，技术构建号由同一发布的清单提供。
  Future<UpdateRelease?> latestTest(
    String platform,
    String architecture,
    UpdateVersion current,
    Future<List<int>> Function(Uri uri, {required bool binary}) read,
  ) async {
    if (!test || (platform != 'windows' && platform != 'android')) {
      throw const UpdateFailure('更新渠道不匹配');
    }
    final manifestName = 'update-$platform-$architecture.json';
    UpdateRelease? newest;
    var hasRelease = false;
    for (var page = 1; page <= 5; page++) {
      final uri = releases.replace(
        queryParameters: {'per_page': '100', 'page': '$page'},
      );
      final items = jsonDecode(utf8.decode(await read(uri, binary: false)));
      if (items is! List) throw const UpdateFailure('更新信息校验失败');
      for (final item in items) {
        if (item is! Map<String, dynamic> ||
            item['draft'] != false ||
            item['prerelease'] != true) {
          continue;
        }
        final tag = item['tag_name'];
        if (tag is! String) continue;
        final tagged = parseTestTag(platform, tag);
        if (tagged == null) continue;
        hasRelease = true;
        if (tagged.compareTestTo(newest?.version ?? current) <= 0) continue;
        final rawAssets = item['assets'];
        if (rawAssets is! List) throw const UpdateFailure('更新信息校验失败');
        final assets = rawAssets
            .whereType<Map<String, dynamic>>()
            .map(ReleaseAsset.fromJson)
            .toList();
        final manifests = assets.where((a) => a.name == manifestName).toList();
        if (manifests.length != 1) continue;
        final file = manifests.single;
        final bytes = await read(file.uri(this), binary: true);
        if (file.digest != null &&
            file.digest != 'sha256:${sha256Bytes(bytes)}') {
          throw const UpdateFailure('更新信息校验失败');
        }
        final manifest = jsonDecode(utf8.decode(bytes));
        if (manifest is! Map<String, dynamic>) {
          throw const UpdateFailure('更新信息校验失败');
        }
        final candidate = UpdateRelease.fromManifest(
          manifest,
          source: this,
          platform: platform,
          architecture: architecture,
          tag: tag,
          notes: item['body'] as String? ?? '',
          assets: assets,
        );
        if (candidate.version.compareTo(current) <= 0 ||
            platform == 'android' && candidate.version.build <= current.build) {
          continue;
        }
        newest = candidate;
      }
      if (items.length < 100) break;
    }
    if (!hasRelease) throw const UpdateFailure('此平台暂未发布测试版更新');
    return newest;
  }
}

class ReleaseAsset {
  const ReleaseAsset({
    required this.id,
    required this.name,
    required this.size,
    this.digest,
  });
  final int id, size;
  final String name;
  final String? digest;
  factory ReleaseAsset.fromJson(Map<String, dynamic> json) => ReleaseAsset(
    id: json['id'] as int,
    name: json['name'] as String,
    size: json['size'] as int,
    digest: json['digest'] as String?,
  );
  Uri uri(UpdateSource source) => Uri.https(
    'api.github.com',
    '/repos/${source.repository}/releases/assets/$id',
  );
}

class UpdateRelease {
  const UpdateRelease({
    required this.version,
    required this.installer,
    required this.sha256,
    required this.notes,
    required this.tag,
    required this.channel,
    required this.architecture,
  });
  final UpdateVersion version;
  final ReleaseAsset installer;
  final String sha256, notes, tag, channel, architecture;

  factory UpdateRelease.fromManifest(
    Map<String, dynamic> manifest, {
    required UpdateSource source,
    String platform = 'windows',
    required String architecture,
    required String tag,
    required String notes,
    required List<ReleaseAsset> assets,
  }) {
    final androidTest =
        source.test && platform == 'android' && architecture == 'arm64';
    if (manifest['schema'] != 1 ||
        !validUpdateProduct(manifest['product']) ||
        manifest['platform'] != platform ||
        (platform != 'windows' && !androidTest) ||
        manifest['channel'] != source.channel ||
        manifest['architecture'] != architecture) {
      throw const UpdateFailure('更新包与当前版本不匹配');
    }
    final product = manifest['version'];
    final build = manifest['buildNumber'];
    final revision = manifest['testRevision'];
    final tagged = source.parseTestTag(platform, tag);
    if (product is! String ||
        build is! int ||
        build < 0 ||
        source.test &&
            (tagged == null ||
                product != tagged.version ||
                revision is! int ||
                revision != tagged.testRevision ||
                build == 0)) {
      throw const UpdateFailure('更新版本信息不一致');
    }
    final version = UpdateVersion.parse(
      product,
      build,
      testRevision: tagged?.testRevision,
    );
    if (!source.test &&
        tag != 'windows-v${version.label}' &&
        tag != 'v${version.label}' &&
        tag != 'windows-v${version.version}' &&
        tag != 'v${version.version}') {
      throw const UpdateFailure('更新版本信息不一致');
    }
    final name = manifest['asset'];
    final hash = manifest['sha256'];
    if (name is! String ||
        hash is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) {
      throw const UpdateFailure('更新包信息无效');
    }
    final validName = androidTest
        ? ['HuaZhu-Pro', 'HuaZhu', 'ECJTU-Tools-Pro'].any((brand) {
            final prefix = '$brand-Test-v$revision-android-';
            return name == '$prefix${version.label}.apk' ||
                name == '$prefix${version.version}.apk';
          })
        : validWindowsInstaller(
            name,
            test: source.test,
            architecture: architecture,
            version: version,
          );
    if (!validName) {
      throw const UpdateFailure('更新包信息无效');
    }
    final matches = assets.where((asset) => asset.name == name).toList();
    if (matches.length != 1 ||
        matches.single.size <= 0 ||
        matches.single.size > 2 * 1024 * 1024 * 1024 ||
        matches.single.size != manifest['size']) {
      throw const UpdateFailure('更新包尚未发布完整');
    }
    final asset = matches.single;
    if (asset.digest != null && asset.digest != 'sha256:$hash') {
      throw const UpdateFailure('更新包校验信息不一致');
    }
    return UpdateRelease(
      version: version,
      installer: asset,
      sha256: hash,
      notes: notes,
      tag: tag,
      channel: source.channel,
      architecture: platform == 'android' ? 'android' : architecture,
    );
  }
}

String digestHex(SHA256Digest digest) {
  final bytes = Uint8List(digest.digestSize);
  digest.doFinal(bytes, 0);
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}

String sha256Bytes(List<int> bytes) {
  final digest = SHA256Digest();
  final data = Uint8List.fromList(bytes);
  digest.update(data, 0, data.length);
  return digestHex(digest);
}
