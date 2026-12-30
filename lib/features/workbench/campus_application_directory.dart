import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';

class CampusApplicationDirectory {
  CampusApplicationDirectory(this.http);

  static const portalSource = 'campus-portal';
  static const hallSource = 'campus-hall';

  static bool isPortalShortcut(MobileApplication app) => false;

  static bool isHallAttachment(Uri url) => false;

  final SchoolHttpClient http;

  Future<List<MobileApplication>?> readCached(String id, AuthMode mode) => Future.value(null);

  Future<bool> writeCached(
    String id,
    AuthMode mode,
    List<MobileApplication> items,
    bool Function() current,
  ) => Future.value(false);

  Future<void> clearCached(String id) => Future.value();

  Future<List<MobileApplication>> load(String studentId) => Future.value([]);

  Future<Uri> launch(String studentId, MobileApplication application) => Future.value(Uri.https('campus.invalid','/launch'));

  Future<SchoolResponse> download(String studentId, Uri url) => throw StateError('暂无本地数据');

}

class CampusApplicationSessionExpired implements Exception {
  const CampusApplicationSessionExpired({this.forbidden = false});
  final bool forbidden;
  @override
  String toString() => '智慧交大会话已失效';
}
