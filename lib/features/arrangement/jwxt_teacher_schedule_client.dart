import 'package:html/parser.dart' as html_parser;
import 'dart:convert';

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';


class TeacherScheduleEntry {
  const TeacherScheduleEntry({
    required this.period,
    required this.weekday,
    required this.lines,
  });


  final String period;


  final int weekday;


  final List<String> lines;
}

class TeacherScheduleTermOption {
  const TeacherScheduleTermOption({required this.value, required this.label});
  final String value;
  final String label;
}

class TeacherScheduleCatalog {
  const TeacherScheduleCatalog({
    required this.terms,
    this.selectedTerm,
    this.departments = const [],
    this.teachers = const [],
    this.selectedDepartment,
    this.entries = const <TeacherScheduleEntry>[],
  });


  final List<TeacherScheduleTermOption> terms;
  final String? selectedTerm;
  final List<TeacherScheduleTermOption> departments, teachers;
  final String? selectedDepartment;


  final List<TeacherScheduleEntry> entries;

  bool get hasData => entries.isNotEmpty;
}

class JwxtTeacherScheduleClient {
  JwxtTeacherScheduleClient({required this.http, required this.sessions});

  final SchoolHttpClient http;
  final SessionStore sessions;

  Future<List<TeacherScheduleTermOption>> findTeachers({
    required String studentId,
    required String keyword,
  }) => Future.value([]);

  Future<List<TeacherScheduleTermOption>> loadTeachersByDepartment({
    required String studentId,
    required String departmentId,
  }) => Future.value([]);

  static List<TeacherScheduleTermOption> parseTeachers(String source) => [];


  Future<TeacherScheduleCatalog> loadOptions({
    required String studentId,
  }) => throw StateError('暂无本地数据');


  Future<List<TeacherScheduleEntry>> loadSchedule({
    required String studentId,
    required String term,
    required String teacherId,
  }) => Future.value([]);

  static Future<List<TeacherScheduleEntry>> computeParse(String html) => Future.value([]);




  static List<TeacherScheduleEntry> parseScheduleHtml(String html) => [];




}
