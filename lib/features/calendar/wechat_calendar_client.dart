import 'teaching_sections.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import 'calendar_models.dart';

class WechatCalendarClient {
  WechatCalendarClient({required this.http});

  final SchoolHttpClient http;

  Future<CalendarReadResult> read({
    required String calendarUrl,
    required DateTime date,
  }) => throw StateError('暂无本地数据');

  CalendarReadResult parseResponse(String body, DateTime date) => throw StateError('暂无本地数据');


























}
