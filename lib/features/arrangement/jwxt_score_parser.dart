import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../../app/business_updates.dart';
import 'score_models.dart';
import 'score_rules.dart';

typedef _ScoreRow = ({Map<String, String> cells, bool included});

final _noScores = RegExp(
  r'^(?:对不起[，,]?)?(?:[该本此]学期)?(?:你|您)?(?:暂无|没有|无|未查询到|未查到)'
  r'(?:相关|任何)?(?:课程)?(?:成绩(?:记录|信息|数据)?|记录|数据)[！!。.]?$',
);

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




















  static bool noScores(String text) => false;









  static List<String> termsIn(String source) => [];






}
