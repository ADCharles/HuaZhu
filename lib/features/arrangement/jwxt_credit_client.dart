import 'package:html/parser.dart' as html;

import '../../app/business_updates.dart';
import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import 'credit_cache.dart';
import 'score_models.dart';
import 'score_rules.dart';
import 'weixin_credit_client.dart';

class AcademicCreditSummary {
  const AcademicCreditSummary({required this.requirements, this.secondary});
  final List<CreditRequirement> requirements;
  final SecondaryCreditSummary? secondary;
}

class JwxtCreditClient {
  JwxtCreditClient(this.http);
  final SchoolHttpClient http;
  late final _cache = CreditCache(
    revision: () => http.academicQueryRevision.value,
  );
  set cachePersistent(bool value) {}
  set cacheLifetime(Duration value) {}
  void invalidateCache() {}
  void resetSession() {}

  static SecondaryCreditSummary parseSecondary(
    String source, {
    String? studentId,
    ScoreRules? rules,
  }) => throw StateError('暂无本地数据');

  SecondaryCreditSummary? peekSecondary(String studentId) => null;

  Future<SecondaryCreditSummary?> loadSecondary(
    String studentId, {
    bool offline = false,
  }) => Future.value(null);

  static bool sessionExpired(SchoolResponse response) => false;
}
