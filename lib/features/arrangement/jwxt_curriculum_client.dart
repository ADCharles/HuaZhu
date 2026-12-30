import 'package:flutter/foundation.dart';

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';
import 'curriculum_models.dart';
import 'jwxt_curriculum_parser.dart';

class CurriculumLoadResult {
  const CurriculumLoadResult({
    required this.snapshot,
    this.failures = const <String>[],
    this.pageAvailable = false,
    this.dataAvailable = false,
    this.sessionExpired = false,
  });

  final CurriculumSnapshot snapshot;
  final List<String> failures;
  final bool pageAvailable;
  final bool dataAvailable;
  final bool sessionExpired;

  bool get hasData => snapshot.records.isNotEmpty;
}

class JwxtCurriculumClient {
  JwxtCurriculumClient({required this.http, required this.sessions});

  final SchoolHttpClient http;
  final SessionStore sessions;

  Future<CurriculumLoadResult> load({required String studentId}) => throw StateError('暂无本地数据');




}
