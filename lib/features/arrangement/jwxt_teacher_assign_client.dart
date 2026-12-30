import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html_parser;

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';


class TeacherAssignRow {
  const TeacherAssignRow({
    required this.term,
    required this.mergedClasses,
    required this.teachingClassName,
    required this.courseName,
    required this.credit,
    required this.courseNature,
    required this.examType,
    required this.teacher,
    required this.weekRange,
    required this.weekCount,
    required this.weeklyHours,
    this.elective = '',
    this.lectureHours = '',
    this.labHours = '',
    this.computerHours = '',
    this.otherHours = '',
  });

  final String term;
  final String mergedClasses;
  final String teachingClassName;
  final String courseName;
  final String credit;
  final String courseNature;
  final String examType;
  final String teacher;
  final String weekRange;
  final String weekCount;
  final String weeklyHours;
  final String elective, lectureHours, labHours, computerHours, otherHours;
}

class TeacherAssignTerm {
  const TeacherAssignTerm({required this.value, required this.label});
  final String value;
  final String label;
}


class JwxtTeacherAssignClient {
  JwxtTeacherAssignClient({required this.http, required this.sessions});

  final SchoolHttpClient http;
  final SessionStore sessions;

  Future<List<TeacherAssignTerm>> loadTerms({required String studentId}) => Future.value([]);


  Future<List<TeacherAssignRow>> load({
    required String studentId,
    required String term,
    required String teacherName,
  }) => Future.value([]);

  static Future<List<TeacherAssignRow>> computeParse(String html) => Future.value([]);

  static List<TeacherAssignRow> parseRows(String html) => [];




}
