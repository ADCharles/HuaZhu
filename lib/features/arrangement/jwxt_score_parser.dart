

import 'package:html/dom.dart';

import 'score_models.dart';
import 'score_rules.dart';

class ParsedScorePage {
  const ParsedScorePage({
    required this.records,
    required this.terms,
    required this.studentName,
    this.enrollmentStatus = '',
    this.className = '',
    this.creditRequirements = const [],
    this.evaluationRequired = false,
    this.hasScoreTable = false,
    required this.pageGpa,
  });

  final List<ScoreRecord> records;
  final List<String> terms;
  final String studentName;
  final String enrollmentStatus;
  final String className;
  final List<CreditRequirement> creditRequirements;
  final String pageGpa;
  final bool evaluationRequired;
  final bool hasScoreTable;
}

class JwxtScoreParser {
  const JwxtScoreParser._();

  static ParsedScorePage parseScores(
    String source, {
    ScoreRules? rules,
    String? studentId,
    bool requireCredits = true,
  }) => throw StateError('暂无本地数据');

  static bool isScoreDetailsPage(String source, {ScoreRules? rules}) => false;

  static List<ScoreDetailRecord> parseScoreDetails(
    String source, {
    String fallbackTerm = '',
    ScoreRules? rules,
  }) => [];

  static (bool, List<ScoreDetailRecord>) readDetails(
    String source, {
    String fallbackTerm = '',
    String? studentId,
    ScoreRules? rules,
  }) => throw StateError('暂无本地数据');

  static bool isLoginPage(String source) => false;

  static bool noScores(String text, {String term = ''}) => false;

  static bool isEmptyScorePage(
    Document document, {
    String term = '',
    bool emptyTable = false,
    bool requireScoreLabel = false,
  }) => false;

  static List<String> termsIn(String source) => [];

}
