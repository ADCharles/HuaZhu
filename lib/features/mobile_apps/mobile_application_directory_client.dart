import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import 'mobile_application_ordering.dart';

class MobileApplicationDirectoryClient {
  const MobileApplicationDirectoryClient({required this.http});




  final SchoolHttpClient http;

  Future<List<MobileApplication>> load({
    required String studentId,
    required String verify,
    bool useCachedOnFailure = true,
  }) => Future.value([]);

  Future<List<MobileApplication>?> readCached({required String studentId}) => Future.value(null);

  Future<bool> writeCached(
    String studentId,
    List<MobileApplication> items,
    bool Function() current,
  ) => Future.value(false);

  Future<void> mergeCached(
    String primaryStudentId,
    String aliasStudentId,
  ) => Future.value();

  Future<void> clearCached([String? studentId]) => Future.value();
















}

class _DirectoryRejected extends StateError {
  _DirectoryRejected(super.message);
}

class MobileDirectorySessionExpired extends _DirectoryRejected {
  MobileDirectorySessionExpired(super.message);
}
