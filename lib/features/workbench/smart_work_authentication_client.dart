import 'dart:convert';
import '../../data/session_recovery.dart';

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';
import 'smart_work_models.dart';

typedef SmartWorkPasswordLoader = Future<String?> Function(String studentId);
typedef SmartWorkStudentIdLoader = String? Function();

class SmartWorkAuthenticationClient {
  SmartWorkAuthenticationClient({
    required this.http,
    required this.sessions,
    required this.readPassword,
    required this.currentStudentId,
  });

  final SchoolHttpClient http;
  final SessionStore sessions;
  final SmartWorkPasswordLoader readPassword;
  final SmartWorkStudentIdLoader currentStudentId;
  SessionRecovery? recovery;
  final _loginTasks = <String, Future<String>>{};
  final _webTasks = <String, Future<String>>{};

  Future<String> ensureSession(String studentId) => Future.value('');

  Future<SmartWorkSessionSnapshot> status(
    String studentId, {
    bool verify = false,
  }) => throw StateError('暂无本地数据');

  Future<String> login(
    String studentId, {
    bool force = false,
    bool reportRecovery = true,
  }) => Future.value('');

  Future<String> ensureWebSession(
    String studentId, {bool reuseStoredIdentity = false}
  ) => Future.value('');



  Future<String> recoverRejectedToken(String studentId, String rejected) => Future.value('');







  String validToken(String studentId) => '';


















}

class SmartWorkAuthenticationException implements Exception {
  const SmartWorkAuthenticationException(
    this.message, {
    this.confirmed = false,
  });
  final bool confirmed;

  final String message;

  @override
  String toString() => message;
}
