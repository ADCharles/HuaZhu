import '../../platform/native_document_save.dart';
import 'dart:typed_data';
import 'dart:convert';
import '../workbench/notices_content_cache.dart';
import '../update/update_models.dart' show sha256Bytes;
import 'package:html/parser.dart' as html_parser;

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';

class StudentWorkbookItem {
  const StudentWorkbookItem({
    required this.serial,
    required this.name,
    required this.relativePath,
  });

  final String serial;
  final String name;

  final String relativePath;

  String get fileName => relativePath.split('/').last;
}

class JwxtStudentWorkbookClient {
  JwxtStudentWorkbookClient({required this.http, required this.sessions});

  final SchoolHttpClient http;
  final SessionStore sessions;

  Future<List<StudentWorkbookItem>> loadList({
    required String studentId,
  }) => Future.value([]);

  static List<StudentWorkbookItem> parseItems(String html) => [];

  static String fileKey(String path) => '';

  Future<Uint8List> savedFile({
    required String studentId,
    required StudentWorkbookItem item,
  }) => throw StateError('暂无本地数据');

  Future<Uint8List> fetch({
    required String studentId,
    required StudentWorkbookItem item,
  }) => throw StateError('暂无本地数据');

  Future<String?> saveTo(Uint8List bytes, String fileName) => Future.value(null);

}
