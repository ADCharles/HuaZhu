import 'dart:convert';

import 'package:html/parser.dart' as html_parser;

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';

enum EvaluationMark {
  a('A', 95),
  b('B', 85),
  c('C', 75),
  d('D', 65);

  const EvaluationMark(this.value, this.percent);
  final String value;
  final int percent;
}

enum JwxtEvaluationAvailability { pending, completed, closed }

class EvaluationTask {
  const EvaluationTask({
    required this.id,
    required this.term,
    required this.course,
    required this.teacher,
    required this.courseType,
    required this.evaluationType,
    required this.markType,
    required this.formStudentId,
    this.submittedScore,
  });

  final String id, term, course, teacher, courseType, evaluationType;
  final String markType, formStudentId;
  final num? submittedScore;

  EvaluationTask withSubmittedScore(num score) => EvaluationTask(
    id: id,
    term: term,
    course: course,
    teacher: teacher,
    courseType: courseType,
    evaluationType: evaluationType,
    markType: markType,
    formStudentId: formStudentId,
    submittedScore: score,
  );
}

class EvaluationItem {
  const EvaluationItem(this.id, this.category, this.description, this.weight);

  final String id, category, description;
  final num weight;
}

class EvaluationForm {
  const EvaluationForm(this.items);

  final List<EvaluationItem> items;

  num total(List<EvaluationMark?> marks) {
    var sum = 0.0;
    for (var index = 0; index < items.length; index++) {
      sum += items[index].weight * (marks[index]?.percent ?? 0);
    }
    return sum / 100;
  }

  List<EvaluationMark>? marksFor94() {
    final allA = List.filled(items.length, EvaluationMark.a);
    for (var index = items.length - 1; index >= 0; index--) {
      allA[index] = EvaluationMark.b;
      if ((total(allA) - 94).abs() < 0.000001 && allA.length > 1) {
        return allA;
      }
      allA[index] = EvaluationMark.a;
    }
    return null;
  }
}

class JwxtEvaluationClient {
  JwxtEvaluationClient(this.http);

  final SchoolHttpClient http;
  final _pendingTasks = <String, Future<List<EvaluationTask>>>{};





  Future<List<EvaluationTask>> loadTasks(String studentId) => Future.value([]);



  Future<EvaluationForm> loadForm(String studentId, EvaluationTask task) => throw StateError('暂无本地数据');

  Future<void> submit(
    String studentId,
    EvaluationTask task,
    EvaluationForm form,
    List<EvaluationMark> marks,
    String comment,
  ) => Future.value();






}
