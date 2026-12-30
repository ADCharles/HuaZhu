import 'credit_cache.dart';
import 'package:html/parser.dart' as html_parser;

import '../../app/business_updates.dart';
import '../../data/app_models.dart';
import 'score_rules.dart';
import '../../data/school_http_client.dart';


class CreditSummary {
  const CreditSummary({
    required this.title,
    required this.required,
    required this.done,
    required this.lack,
  });

  final String title;
  final double required;
  final double done;
  final double lack;
}

class SecondaryCreditItem {
  const SecondaryCreditItem({required this.type, required this.credit});
  final String type;
  final double credit;
}

class SecondaryCreditSummary {
  const SecondaryCreditSummary({
    required this.name,
    required this.total,
    required this.items,
  });
  final String name;
  final double total;
  final List<SecondaryCreditItem> items;
}

class WeixinCreditClient {
  WeixinCreditClient(this.http);
  late final _cache = CreditCache(
    revision: () => http.academicQueryRevision.value,
  );
  set cachePersistent(bool value) {}
  set cacheLifetime(Duration value) {}
  void invalidateCache() {}
  void resetSession() {}
  List<CreditSummary>? peekCreditSummary(String id) => null;
  SecondaryCreditSummary? peekSecondaryCredit(String id) => null;
  final SchoolHttpClient http;




  Future<List<CreditSummary>> loadCreditSummary(
    String weiXinId, {
    bool offline = false,
  }) => Future.value([]);

  static List<CreditSummary> parseCreditSummary(
    String text, {
    ScoreRules? rules,
  }) => [];


  Future<SecondaryCreditSummary> loadSecondaryCredit(
    String weiXinId, {
    bool offline = false,
  }) => throw StateError('暂无本地数据');

  static SecondaryCreditSummary parseSecondaryCredit(
    String text, {
    ScoreRules? rules,
  }) => throw StateError('暂无本地数据');




  static String? extractWeiXinId(String calendarUrl) => null;
}
