import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../../app/business_updates.dart';
import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import 'arrangement_models.dart';
import 'arrangement_rules.dart';
import 'jwxt_arrangement_client.dart';
import 'jwxt_score_parser.dart';
import 'score_models.dart';
import 'weixin_credit_client.dart';

enum WxPage {
  scores('ScoreQuery'),
  exams('ExamArrangeCl'),
  courses('ElectiveCourseCl');

  const WxPage(this.path);
  final String path;
}

class WeixinAcademicClient {
  WeixinAcademicClient(this.http);
  final SchoolHttpClient http;
  (String, String, Set<String>)? _directory;
  final _pending = <(String, String, WxPage, String), Future<WxTerm>>{};



  Future<List<WxTerm>> fetch(
    AccountIdentity account,
    WxPage page,
    String current,
    Iterable<String> known, {
    required bool history,
    Set<String> archived = const {},
  }) => Future.value([]);
}

class WxTerm {
  static final valid = RegExp(r'^20\d\d\.[12]$');
  final terms = <String>{};
  final scores = <ScoreRecord>[];
  final exams = <ExamRecord>[];
  final courses = <RegistrationRecord>[];
  final String term;
  WxTerm(this.term);

  static WxTerm parse(
    String source,
    WxPage page,
    String term,
    String name, {
    ArrangementRules? rules,
  }) {
    final active = rules ?? BusinessUpdates.arrangements;
    if (JwxtScoreParser.isLoginPage(source)) {
      throw const FormatException();
    }
    final doc = html.parse(source);
    final out = WxTerm(term);
    final rows = doc.querySelectorAll('.row');
    final emptyRows = rows.isEmpty ||
        page == WxPage.scores &&
            rows.length == 1 &&
            JwxtScoreParser.noScores(rows.single.text, term: term);
    if (emptyRows) {
      final message = (doc.body?.text ?? '').replaceAll(RegExp(r'\s+'), '');
      if (RegExp(r'(?:查询|请求|网络|服务器|系统)(?:失败|异常|出错|错误|超时)|请稍后重试')
          .hasMatch(message)) throw const FormatException();
      final empty = switch (page) {
        WxPage.scores => _emptyScores(doc, term),
        WxPage.exams => RegExp(r'该学期(?:你|您)?暂无考试(?:安排)?').hasMatch(message),
        WxPage.courses => RegExp(
          r'(?:该学期|本学期)?(?:你|您)?(?:暂无(?:已选课程|选课(?:记录|信息)?|所选课程)|(?:尚未|还未|还没有|没有)(?:选课|选择课程|已选课程|所选课程)|(?:该学期|本学期)(?:你|您)?暂无课程)',
        ).hasMatch(message),
      };
      if (!empty) throw const FormatException();
      if (doc.querySelector('.right span') == null) {
        out.terms.addAll(doc.querySelectorAll('.dropdown a')
            .map((e) => e.text.trim()).where(valid.hasMatch));
        return out;
      }
    }
    final nav = doc.querySelectorAll('.right span');
    if (nav.length < 2 ||
        nav[1].text.trim() != term ||
        name.trim().isEmpty ||
        nav.first.text.trim() != name.trim()) {
      throw const FormatException();
    }
    out.terms.addAll(
      doc
          .querySelectorAll('.dropdown a')
          .map((e) => e.text.trim())
          .where(valid.hasMatch),
    );
    if (!out.terms.contains(term)) throw const FormatException();
    if (emptyRows) return out;
    if (page != WxPage.courses) {
      final count = page == WxPage.scores
          ? _scoreCount(doc)
          : RegExp(r'共有\s*(\d+)\s*门')
              .firstMatch(doc.querySelector('.words')?.text ?? '')
              ?.group(1);
      if (count != rows.length.toString()) throw const FormatException();
    }
    for (final row in rows) {
      switch (page) {
        case WxPage.scores:
          out._score(row);
        case WxPage.exams:
          out._exam(row, active['weixinExams']);
        case WxPage.courses:
          out._course(row, active['weixinCourses']);
      }
    }
    return out;
  }

  static String? _scoreCount(Document doc) => RegExp(r'共(?:有)?\s*(\d+)\s*门')
      .firstMatch(doc.querySelector('.words')?.text ?? '')
      ?.group(1);

  static bool _emptyScores(Document doc, String term) {
    final count = _scoreCount(doc);
    if (count != null && count != '0') return false;
    if (doc.querySelector('.course, .grade, .score, .type .require') != null) {
      return false;
    }
    return JwxtScoreParser.isEmptyScorePage(
      doc,
      term: term,
      emptyTable: count == '0' && doc.querySelector('.right span') != null,
      requireScoreLabel: true,
    );
  }

  List<String> _three(Element row, String selector) {
    final cells = row.querySelectorAll(selector);
    if (cells.length != 3) throw const FormatException();
    return cells.map((c) => c.text.trim()).toList();
  }

  void _score(Element row) {
    final m = RegExp(
      r'^【[^】]+】\s*【([^】]+)】\s*(.+?)\s*[(（]学分[:：]\s*([\d.]+)[)）]$',
    ).firstMatch(row.querySelector('.course')?.text.trim() ?? '');
    final type = row.querySelector('.type .require mark')?.text.trim();
    if (m == null || type == null) throw const FormatException();
    final v = _three(row, '.grade .score');
    final best = ScoreCalculations.bestScore([
      for (var i = 0; i < 3; i++)
        ScoreValue(type: const ['考试', '重考', '重修'][i], raw: v[i]),
    ]);
    if (best == null || best.raw.isEmpty) throw const FormatException();
    scores.add(
      ScoreRecord(
        term: term,
        courseCode: m[1]!,
        courseName: m[2]!,
        credit: double.parse(m[3]!),
        courseType: type,
        examScore: v[0],
        retestScore: v[1],
        retakeScore: v[2],
        finalScore: best.raw,
        finalScoreType: best.type,
      ),
    );
  }

  void _exam(Element row, ArrangementRule? rule) {
    List<String> cells(String selector, List<String> keys) {
      if (rule == null) return _three(row, selector);
      final values = row.querySelectorAll(selector);
      return [
        for (final (i, key) in keys.indexed)
          (values.elementAtOrNull(rule.columns[key] ?? i) ??
                  (throw const FormatException('微信考试列缺失')))
              .text
              .trim(),
      ];
    }
    final v = cells('.text u', const ['examWeek', 'time', 'classroom']);
    final s = cells('.text span', const ['courseType', 'teachingClass', 'batch']);
    final count = RegExp(
      r'^(?:(?:考试|学生|班级|考生|参考)?人数[:：]?)?(\d+)人?$',
    ).firstMatch(s[2].replaceAll(RegExp(r'\s+'), ''));
    final m = RegExp(
      r'(\d{4})年(\d+)月(\d+)日[(（](星期.)[)）](\d+:\d+)-(\d+:\d+)',
    ).firstMatch(v[1].replaceAll(RegExp(r'\s+'), ''));
    if (m == null) throw const FormatException('微信考试时间无效');
    final date = [
      m[1]!,
      m[2]!.padLeft(2, '0'),
      m[3]!.padLeft(2, '0'),
    ].join('-');
    final name = row.querySelector('.course')?.text.trim() ?? '';
    if (name.isEmpty || v[2].isEmpty) throw const FormatException();
    exams.add(
      ExamRecord(
        term: term,
        courseName: name,
        date: date,
        weekday: m[4]!,
        startTime: m[5]!,
        endTime: m[6]!,
        classroom: v[2],
        examWeek: v[0],
        batch: count?[1] ?? '',
        courseType: s[0],
        teachingClass: s[1],
      ),
    );
  }

  void _course(Element row, ArrangementRule? rule) {
    final a = row.querySelector('.text a');
    final href = a?.attributes['href'];
    if (a == null || href == null) throw const FormatException();
    final q = Uri.parse(href).queryParameters;
    String field(String key) {
      final value = rule?.field(q, key) ?? q[key];
      if (value is! String) throw const FormatException('微信选课字段缺失');
      return value;
    }
    final s = _three(row, '.text span');
    if (a.text.trim().isEmpty || field('course') != a.text.trim()) {
      throw const FormatException();
    }
    final record = RegistrationRecord(
      term: term,
      courseCode: '',
      courseName: a.text.trim(),
      courseType: field('courseRequire'),
      examType: field('checkType'),
      hours: double.parse(field('period')),
      credit: double.parse(field('creditHour')),
      teachingClass: s[2],
      teacher: s[0],
      smallClassFull: '',
      smallClass: '',
      smallClassNumber: '',
      scheduleText: s[1],
    );
    if (s[1].isNotEmpty &&
        JwxtArrangementClient.schedulesFor([record]).first.noScheduledTime) {
      throw const FormatException();
    }
    courses.add(record);
  }
}
