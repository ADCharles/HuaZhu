import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html_parser;

import '../../app/business_updates.dart';
import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';
import '../calendar/calendar_models.dart' show CalendarContextResolver;
import 'jwxt_score_parser.dart';
import 'score_models.dart';
import 'score_rules.dart';

class JwxtScoreEvaluationRequired implements Exception {
  const JwxtScoreEvaluationRequired();
}

class ScoreLoadResult {
  const ScoreLoadResult({
    required this.snapshot,
    this.failures = const <String>[],
    this.scoreAvailable = false,
    this.detailAvailable = false,
    this.sessionExpired = false,
    this.currentTermAvailable = false,
    this.evaluationRequired,
  });

  final ScoreSnapshot snapshot;
  final List<String> failures;
  final bool scoreAvailable;
  final bool detailAvailable;
  final bool sessionExpired;
  final bool currentTermAvailable;
  final bool? evaluationRequired;

  bool get hasData => snapshot.records.isNotEmpty;
  bool get complete => scoreAvailable && !sessionExpired && failures.isEmpty;
}

class JwxtScoreClient {
  JwxtScoreClient({required this.http, required this.sessions});

  final SchoolHttpClient http;
  final SessionStore sessions;
  ScoreRules get scoreRules => throw StateError('暂无本地数据');

  Future<ScoreLoadResult> load({required String studentId}) => throw StateError('暂无本地数据');

  Future<ScoreSnapshot?> loadPublishedTermScores({
    required String studentId,
    required String term,
    String? archiveBeforeTerm,
  }) => Future.value(null);

  Future<ScoreLoadResult> loadDetails({
    required String studentId,
    required ScoreSnapshot cached,
    required String currentTerm,
    Iterable<String> availableTerms = const [],
    bool refreshHistorical = false,
  }) => throw StateError('暂无本地数据');










}
