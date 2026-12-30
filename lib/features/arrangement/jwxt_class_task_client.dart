import 'dart:convert';
import 'arrangement_rules.dart';
import 'jwxt_teacher_schedule_client.dart';
import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html_parser;

import '../../app/business_updates.dart';
import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';


class ClassTaskRow {
  const ClassTaskRow({
    required this.term,
    required this.mergedClasses,
    required this.courseName,
    required this.credit,
    required this.courseNature,
    required this.examType,
    required this.elective,
    required this.teacher,
    required this.weekRange,
    required this.weekCount,
    required this.weeklyHours,
  });

  final String term;
  final String mergedClasses;
  final String courseName;
  final String credit;
  final String courseNature;
  final String examType;
  final String elective;
  final String teacher;
  final String weekRange;
  final String weekCount;
  final String weeklyHours;
}

class ClassTaskOption {
  const ClassTaskOption({required this.value, required this.label});
  final String value;
  final String label;
}


class ClassTaskOptions {
  const ClassTaskOptions({
    required this.terms,
    required this.departments,
    required this.grades,
    this.selectedTerm,
  });
  final List<ClassTaskOption> terms;
  final List<ClassTaskOption> departments;
  final List<ClassTaskOption> grades;
  final String? selectedTerm;
}

class JwxtClassTaskClient {
  JwxtClassTaskClient({required this.http, required this.sessions});

  final SchoolHttpClient http;
  final SessionStore sessions;

  ArrangementRules get arrangementRules => throw StateError('暂无本地数据');


  Future<ClassTaskOptions> loadOptions({required String studentId}) => throw StateError('暂无本地数据');


  Future<List<ClassTaskOption>> loadClasses({
    required String studentId,
    required String department,
    required String grade,
    required String term,
  }) => Future.value([]);

  Future<List<TeacherScheduleEntry>> loadSchedule({
    required String studentId,
    required String term,
    required String classId,
  }) => Future.value([]);

  static String detailClassTime(int weekday, int start) => '';

  Future<List<Map<String, dynamic>>> loadDetails({
    required String studentId,
    required String term,
    required String classId,
    required int weekday,
    required int start,
  }) => Future.value([]);


  Future<List<ClassTaskRow>> load({
    required String studentId,
    required String term,
    required String department,
    required String grade,
    required String classId,
  }) => Future.value([]);

  static Future<List<ClassTaskRow>> computeParse(String html) => Future.value([]);


  static List<ClassTaskRow> parseRows(String html) => [];




}
