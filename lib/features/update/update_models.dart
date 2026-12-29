import 'package:crypto/crypto.dart' as crypto;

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
      ? '$version test v${testRevision ?? 1}'
      : version;

  int compareTestTo(UpdateVersion other) {
    final product = compareProductTo(other);
    if (product != 0) return product;
    return (testRevision ?? 1).compareTo(other.testRevision ?? 1);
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
}

String sha256Bytes(List<int> bytes) => crypto.sha256.convert(bytes).toString();
