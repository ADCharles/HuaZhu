import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';
import 'notice_keys.dart';
import 'release_bulletins.dart';
import 'remote_feature_policy.dart';
import 'remote_notice_audience.dart';
import 'remote_notice_source.dart';

class NoticeDocument {
  NoticeDocument._(this.source, this.config, this.timestamp, this.encoded);
  final RemoteNoticeSource source;
  final Map<String, dynamic> config;
  final int timestamp;
  final String encoded;
  int get revision =>
      (config['featurePolicy'] as Map?)?['revision'] as int? ?? 0;

  bool canReplace(NoticeDocument old) {
    if (encoded == old.encoded) return true;
    if (timestamp <= old.timestamp || revision < old.revision) return false;
    return revision > old.revision ||
        jsonEncode(config['featurePolicy']) ==
            jsonEncode(old.config['featurePolicy']);
  }

  static NoticeDocument open(
    RemoteNoticeSource source,
    Uint8List wire, {
    String signer = noticeSigner,
    bool business = false,
  }) {
    if (wire.isEmpty || wire.length > 262656)
      throw const FormatException('Notice size');
    final prefix = ascii.encode('HZC1/${source.channel}/');
    final headerLength = prefix.length + 8;
    Uint8List plain;
    int timestamp = 0;
    if (wire[0] != prefix[0]) throw const FormatException('Unsigned notice');
    try {
      final modulus = base64Decode(signer);
      final end = wire.length - modulus.length;
      if (end <= headerLength + 28 ||
          end > 262144 + headerLength + 28 ||
          ascii.decode(wire.sublist(0, prefix.length)) !=
              ascii.decode(prefix)) {
        throw const FormatException('Notice channel');
      }
      final publicKey = RSAPublicKey(
        BigInt.parse(
          modulus.map((v) => v.toRadixString(16).padLeft(2, '0')).join(),
          radix: 16,
        ),
        BigInt.from(65537),
      );
      final verify = Signer('SHA-256/RSA')
        ..init(false, PublicKeyParameter<RSAPublicKey>(publicKey));
      if (!verify.verifySignature(
        Uint8List.sublistView(wire, 0, end),
        RSASignature(wire.sublist(end)),
      )) {
        throw const FormatException('Notice signature');
      }
      timestamp = ByteData.sublistView(
        wire,
      ).getInt64(prefix.length, Endian.little);
      if (timestamp <= 0) throw const FormatException('Notice timestamp');
      final aes = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(
            KeyParameter(base64Decode(noticeTransportKey)),
            128,
            wire.sublist(headerLength, headerLength + 12),
            wire.sublist(0, headerLength),
          ),
        );
      plain = aes.process(wire.sublist(headerLength + 12, end));
    } on Object {
      throw const FormatException('Notice authentication');
    }
    final config = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
    if (business != config.containsKey('hotfix') ||
        (business && source.channel != 'stable')) {
      throw const FormatException('Document purpose');
    }
    validateRemoteNoticeConfig(config);
    if (config.containsKey('releaseNotes')) {
      ReleaseBulletins.parse(config['releaseNotes']);
    }
    if (config.containsKey('featurePolicy')) {
      if (timestamp == 0) throw const FormatException('Unsigned policy');
      RemoteFeaturePolicy.parse(config['featurePolicy']);
    }
    return NoticeDocument._(source, config, timestamp, base64Encode(wire));
  }
}
