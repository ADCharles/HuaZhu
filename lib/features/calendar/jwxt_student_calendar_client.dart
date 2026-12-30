import 'dart:convert';

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';
import 'calendar_models.dart';

class JwxtStudentCalendarClient {
  JwxtStudentCalendarClient({required this.http, required this.sessions});

  final SchoolHttpClient http;
  final SessionStore sessions;

  Future<CalendarReadResult> read({
    required String studentId,
    required DateTime date,
  }) => throw StateError('暂无本地数据');

  CalendarReadResult parseResponse(String body, DateTime date) => throw StateError('暂无本地数据');






















}
