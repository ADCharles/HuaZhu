import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../data/serialized_secure_storage.dart';

class CampusNetworkClient {
  CampusNetworkClient({
    Future<Map<String, String>> Function()? readConfig,
    Future<void> Function(Map<String, String>)? writeConfig,
    Future<String?> Function()? readDefaultPassword,
    Future<Map<String, String>> Function(String url)? getWithRedirects,
    Future<Map<String, String>> Function(
      String url, {
      Map<String, String>? body,
    })?
    postForm,
  }) : _readConfig = readConfig,
       _writeConfig = writeConfig,
       _readDefaultPassword = readDefaultPassword,
       _getWithRedirects = getWithRedirects ?? _defaultGetWithRedirects,
       _postForm = postForm ?? _defaultPostForm;

  static const portalHost = 'campus.invalid';
  static const probeUrl = '';

  static const ispSuffixes = <String, String>{
    '中国移动': '@cmcc',
    '中国电信': '@telecom',
    '中国联通': '@unicom',
  };

  final Future<Map<String, String>> Function()? _readConfig;
  final Future<void> Function(Map<String, String>)? _writeConfig;
  final Future<String?> Function()? _readDefaultPassword;
  final Future<Map<String, String>> Function(String url) _getWithRedirects;
  final Future<Map<String, String>> Function(
    String url, {
    Map<String, String>? body,
  })?
  _postForm;

  final _storage = const SerializedSecureStorage();

  CampusNetworkResult lastResult = CampusNetworkResult.idle;

  bool? sessionNeedsIsp;
  String? sessionIspLabel;
  String? sessionWlanUserIp;

  String? get sessionDescription => null;

  void clearSession() {}

  Future<CampusCredentials?> readCredentials() => Future.value(null);

  Future<void> writeCredentials(String account, String password) => Future.value();

  Future<void> clearCredentials() => Future.value();

  Future<Map<String, String>> readConfig() => Future.value({});

  Future<void> writeConfig(Map<String, String> config) => Future.value();

  Future<CampusNetworkStatus> detect() => throw StateError('暂无本地数据');

  Future<bool?> detectNeedsIsp({required String wlanUserIp}) => Future.value(null);

  Future<CampusLoginOutcome> login({
    required String account,
    required String password,
    required String? ispLabel,
    required String wlanUserIp,
  }) => throw StateError('暂无本地数据');

  Future<CampusLoginOutcome> logout() => throw StateError('暂无本地数据');

}

class CampusCredentials {
  const CampusCredentials({required this.account, required this.password});

  final String account;
  final String password;
}

enum CampusNetworkShape {

  online,

  campusOnline,

  broadbandUnauthenticated,

  portalReachable,

  offline,
}

class CampusNetworkStatus {
  const CampusNetworkStatus({
    required this.shape,
    required this.needsIsp,
    this.wlanUserIp = '',
    this.redirectUrl = '',
  });

  final CampusNetworkShape shape;
  final bool needsIsp;
  final String wlanUserIp;
  final String redirectUrl;

  bool get isCampusNetwork =>
      shape == CampusNetworkShape.campusOnline ||
      shape == CampusNetworkShape.broadbandUnauthenticated ||
      shape == CampusNetworkShape.portalReachable;

  String get label => switch (shape) {
    CampusNetworkShape.online => '外部网络·已连接',
    CampusNetworkShape.campusOnline => '校园网·已联网',
    CampusNetworkShape.broadbandUnauthenticated => '校园网·待认证',
    CampusNetworkShape.portalReachable => '校园网·门户可达',
    CampusNetworkShape.offline => '外部网络·未连接',
  };
}

class CampusLoginOutcome {
  const CampusLoginOutcome({
    required this.success,
    this.retryable = false,
    this.code = '',
    required this.message,
  });

  final bool success;
  final bool retryable;
  final String code;
  final String message;
}

class CampusNetworkResult {
  const CampusNetworkResult({
    this.success = false,
    this.message = '',
    this.isCampusNetwork = false,
  });

  final bool success;
  final String message;
  final bool isCampusNetwork;

  static const idle = CampusNetworkResult();
}

Future<Map<String, String>> _defaultGetWithRedirects(String url) => Future.value({});

Future<Map<String, String>> _defaultPostForm(
  String url, {
  Map<String, String>? body,
}) => Future.value({});
