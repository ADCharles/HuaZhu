import 'dart:convert';
import 'dart:typed_data';

import '../data/ai_native_network.dart';
import '../data/school_http_client.dart';
import '../data/session_store.dart';
import '../features/arrangement/jwxt_class_task_client.dart';
import '../features/arrangement/jwxt_credit_client.dart';
import '../features/arrangement/jwxt_student_workbook_client.dart';
import '../features/arrangement/jwxt_teacher_assign_client.dart';
import '../features/arrangement/jwxt_teacher_schedule_client.dart';
import '../features/arrangement/weixin_credit_client.dart';
import '../features/workbench/pdf_content_reader.dart';
import '../features/workbench/notices_content_cache.dart';
import '../features/update/update_models.dart' show sha256Bytes;
import 'ai_app_business_actions.dart';
import '../features/arrangement/arrangement_models.dart';
import '../features/arrangement/jwxt_experiment_client.dart';
import '../features/ai/ai_models.dart';
import '../features/calendar/diary_models.dart';
import '../features/calendar/calendar_models.dart';

class AiAppAcademicData {
  static Future<Set<String>> loadMissingDays({
    required DateTime from,
    required int span,
    required Map<String, CalendarReadResult> days,
    required Set<String> loading,
    required int limit,
    required Future<CalendarReadResult?> Function(DateTime) load,
  }) async {
    final fetched = <String>{};
    for (var i = 0; i <= span && fetched.length < limit; i++) {
      final date = DateTime(from.year, from.month, from.day + i);
      final key = diaryDateKey(date);
      final hit = days[key];
      if (!loading.contains(key) && hit?.reusableFor(key) == true) continue;
      final value = await load(date);
      loading.remove(key);
      if (value == null || value.date != key) break;
      if (value.isSuccess || hit == null) days[key] = value;
      if (value.sessionExpired || !value.hasSession ||
          value.code == 'NETWORK_ERROR' || value.code == 'CACHED_OFFLINE') break;
      fetched.add(key);
    }
    return fetched;
  }

  static Map<String, Object?> readStatus({
    required bool available,
    required bool refreshed,
    required bool validCache,
    required bool pending,
    required bool failed,
    required bool offline,
    DateTime? updatedAt,
  }) {
    final current = available && (refreshed || validCache);
    return {
      'available': available,
      'freshness': !available ? 'missing' : current ? 'fresh' : 'stale',
      'cached': available && !refreshed,
      'stale': available && !current,
      if (pending) 'loading': true,
      if (failed && !pending && !offline) 'refreshFailed': true,
      if (offline) 'offline': true,
      if (updatedAt != null) 'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  static bool _isClass(CalendarCourse course) =>
      !course.personal &&
      !const {'考试', '补考', 'exam', 'retake'}.contains(course.pkType.trim().toLowerCase());

  static String _calendarFailure(String? code) => switch (code) {
    'NO_SESSION' || 'SESSION_EXPIRED' => '日历登录状态失效',
    'NO_CALENDAR' => '未配置日历链接',
    'NOT_ENROLLED' => '日历服务返回当前学年未参与学业',
    'NETWORK_ERROR' => '日历网络请求失败',
    'INVALID_RESPONSE' => '日历响应解析失败',
    'CUSTOM_CALENDAR_ERROR' => '自定义日历读取失败',
    'OFFLINE' => '离线且没有日历缓存',
    _ => '日历请求失败',
  };

  static ({String state, String summary, bool? hasClasses, int? count})
  _dayStatus(String date, CalendarReadResult? result, {
    bool loading = false,
    bool offline = false,
  }) {
    final matches = result != null && result.date == date;
    final count = matches && result.isSuccess
        ? result.courses.where(_isClass).length
        : null;
    final reason = switch (result?.code) {
      _ when loading => ('loading', '日历正在加载'),
      _ when result == null && offline => ('offline', '离线且没有日历缓存'),
      _ when result == null => ('not_loaded', '尚未读取该日日历'),
      _ when !matches => ('date_mismatch', '返回日期与查询日期不符'),
      'OFFLINE' => ('offline', _calendarFailure(result.code)),
      _ when !result.isSuccess => ('failed', _calendarFailure(result.code)),
      'PARTIAL_CALENDAR' => ('partial', '日历只读到部分数据'),
      'CACHED_OFFLINE' => ('stale', offline ? '离线，仅有缓存' : '本次刷新失败，仅有旧缓存'),
      'CACHED_EXPIRED' => ('stale', '日历缓存已过期'),
      'CACHED_MANUAL' => ('stale', '仅有手动恢复的缓存'),
      _ when offline => ('offline', '离线，仅有缓存'),
      _ => null,
    };
    if (reason != null) {
      final detail = count == null || count == 0
          ? '无法确认是否有课'
          : '已有记录含$count项课程安排，安排可能不完整';
      return (
        state: reason.$1, summary: '${reason.$2}，$detail',
        hasClasses: reason.$1 == 'partial' && (count ?? 0) > 0 ? true : null,
        count: count,
      );
    }
    final other = result!.courses.length - count!;
    final classes = count == 0 ? '当天没课' : '当天有$count项课程安排';
    return (
      state: count == 0 ? 'no_classes' : 'has_classes',
      summary: other == 0 ? classes : '$classes，另有$other项非课程安排',
      hasClasses: count > 0,
      count: count,
    );
  }

  static Map<String, Object?> calendarDay({
    required String date,
    required CalendarReadResult? result,
    CalendarAcademicContext? context,
    String? contextSource,
    int limit = 100,
    bool offline = false,
    bool loading = false,
  }) {
    final status = _dayStatus(date, result, loading: loading, offline: offline);
    final day = diaryDate(date);
    final available = result?.isSuccess == true && result?.date == date;
    final courses = available ? result!.courses : const <CalendarCourse>[];
    final actualTerm = available && result!.term?.trim().isNotEmpty == true
        ? result.term!.trim()
        : null;
    final term =
        actualTerm ?? (context?.term.isNotEmpty == true ? context!.term : null);
    final parts = term == null
        ? null
        : RegExp(r'^(20\d{2})\.([12])$').firstMatch(term);
    return {
      'date': date,
      'available': available,
      'state': status.state,
      'summary': '$date ${aiWeekdayLabel(day)}，${status.summary}${courses.length > limit ? "，明细仅列前$limit项" : ""}',
      'hasClasses': status.hasClasses,
      'classCount': status.count,
      if (result?.date == date && result?.code != null) 'code': result!.code,
      'complete': (status.state == 'has_classes' || status.state == 'no_classes') &&
          courses.length <= limit,
      'dataSource': 'daily_calendar',
      'term': term,
      'termSource': actualTerm != null ? 'daily_calendar' : contextSource,
      if (parts != null) ...{
        'academicYear': '${parts[1]}-${int.parse(parts[1]!) + 1}',
        'semester': int.parse(parts[2]!),
        'semesterLabel': parts[2] == '1' ? '第一学期' : '第二学期',
      },
      'week': available ? result!.teachingWeek ?? context?.teachingWeek : null,
      'weekSource': available && result!.teachingWeek != null
          ? 'daily_calendar'
          : contextSource,
      'weekStart': available ? result!.weekStart : null,
      'weekday': day.weekday,
      'weekdayLabel': aiWeekdayLabel(day),
      'total': available ? courses.length : null,
      'truncated': courses.length > limit,
      'courses': [
        for (final c in courses.take(limit))
          {
            'name': c.courseName,
            'teacher': c.teacher,
            'classroom': c.classroom,
            'sections': [c.sectionStart, c.sectionEnd],
            'start': c.eventStart,
            'end': c.eventEnd,
            'type': c.pkType,
            'courseType': c.courseType,
            'allDay': c.allDay,
            'personal': c.personal,
          },
      ],
      if (!available)
        'discoverActions': {
          'tool': 'huazhu_list_actions',
          'arguments': {'category': 'calendar', 'query': '获取'},
        },
    };
  }

  static Map<String, Object?> scheduleRange({
    required List<ScheduleRecord> records,
    required Map<String, Object?> args,
    required DateTime today,
    required DateTime anchorDate,
    required CalendarAcademicContext context,
    Map<String, CalendarReadResult> calendarCache = const {},
    Set<String> loadingDates = const {},
    bool offline = false,
    DateTime? updatedAt,
  }) {
    final from = args['fromDate'] == null
        ? DateTime.utc(today.year, today.month, today.day)
        : diaryDate(args['fromDate'] as String);
    final to = args['toDate'] == null
        ? from.add(const Duration(days: 7))
        : diaryDate(args['toDate'] as String);
    final span = DateTime.utc(
      to.year,
      to.month,
      to.day,
    ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
    if (span < 0 || span > 366)
      throw const AiToolException('invalid_arguments', '请选择一年以内的日期范围');
    final anchorWeek = context.teachingWeek;
    final anchor = anchorWeek == null
        ? null
        : CalendarAcademicAnchor.fromDate(
            term: context.term,
            teachingWeek: anchorWeek,
            date: anchorDate,
          );
    final term = args['term'] as String? ?? context.term;
    final early = args['earlyOnly'] == true;
    final results = <Map<String, Object?>>[];
    final missingCalendarDates = <String>[];
    final noClassDates = <String>[];
    final days = <Map<String, Object?>>[];
    final issues = <String, String>{};
    var hasConfirmedClass = false;
    final canProject = records.any((r) => r.term == term && !r.noScheduledTime);
    var cachedDays = 0, projectedDays = 0, unknownDays = 0;
    for (var day = 0; day <= span; day++) {
      final date = DateTime.utc(from.year, from.month, from.day + day);
      final key = diaryDateKey(date), cached = calendarCache[key];
      final wrongTerm = args['term'] != null && cached?.isSuccess == true && cached!.term != term;
      final status = _dayStatus(key, wrongTerm ? null : cached,
          loading: loadingDates.contains(key), offline: offline);
      final verified = status.state == 'no_classes' || status.state == 'has_classes';
      hasConfirmedClass |= status.hasClasses == true;
      final usable = status.count != null;
      final week = anchor?.teachingWeekFor(date);
      final projected = !usable && week != null && term == context.term && canProject;
      if (verified) {
        cachedDays++;
        if (status.hasClasses == false) noClassDates.add(key);
      } else {
        missingCalendarDates.add(key);
        if (projected) {
          projectedDays++;
        } else {
          unknownDays++;
        }
        if (wrongTerm || status.state != 'not_loaded') {
          issues[key] = wrongTerm ? '学期不匹配' : status.summary;
        }
      }
      if (span < 31) {
        days.add({
          'date': key,
          'weekdayLabel': aiWeekdayLabel(date),
          'state': wrongTerm ? 'term_mismatch' : status.state,
          'hasClasses': status.hasClasses,
          if (projected) 'projected': true,
        });
      }
      if (usable) {
        for (final c in cached!.courses.where(
          (c) => _isClass(c) && (!early || c.sectionStart == 1),
        )) {
          results.add({
            'date': key,
            'weekday': date.weekday,
            'weekdayLabel': aiWeekdayLabel(date),
            'week': cached.teachingWeek,
            'term': cached.term,
            'name': c.courseName,
            'teacher': c.teacher,
            'classroom': c.classroom,
            'sections': [c.sectionStart, c.sectionEnd],
            'start': c.eventStart,
            'end': c.eventEnd,
            'type': c.pkType,
            'source': verified ? 'calendar_cache' : status.state,
          });
        }
        continue;
      }
      if (!projected) continue;
      for (final c in records.where(
        (r) =>
            r.term == term &&
            !r.noScheduledTime &&
            r.weekday == date.weekday &&
            r.occursInWeek(week) &&
            (!early || r.sectionStart == 1) &&
            (!r.singleDouble.contains('单') || week.isOdd) &&
            (!r.singleDouble.contains('双') || week.isEven),
      )) {
        results.add({
          'date': key,
          'weekday': date.weekday,
          'weekdayLabel': aiWeekdayLabel(date),
          'week': week,
          'term': term,
          'name': c.courseName,
          'teacher': c.teacher,
          'classroom': c.classroom,
          'sections': [c.sectionStart, c.sectionEnd],
          'source': 'schedule_projection',
        });
      }
    }
    results.sort((a, b) {
      final date = (a['date'] as String).compareTo(b['date'] as String);
      return date == 0
          ? ((a['sections'] as List).first as int).compareTo(
              (b['sections'] as List).first as int,
            )
          : date;
    });
    final available = cachedDays > 0 || projectedDays > 0 || results.isNotEmpty;
    final uncertain = missingCalendarDates.isNotEmpty;
    final empty = noClassDates.length == span + 1;
    final description = empty ? '该范围已确认没课'
        : uncertain ? '$cachedDays天日历完整，${missingCalendarDates.length}天未核实，不能据空记录判断没课'
        : early && results.isEmpty ? '该范围没有第一节课，其他时段有课'
        : '已核实全部日期';
    return {
      'available': available,
      'hasClasses': empty ? false : hasConfirmedClass ? true : null,
      'state': uncertain ? (available ? 'partial' : 'unavailable')
          : empty ? 'no_classes' : 'has_classes',
      'summary': '$description，${early ? "第一节课" : "课程"}匹配${results.length}项${projectedDays > 0 ? "，含课表推算日期" : ""}',
      'noClassDates': noClassDates,
      if (issues.isNotEmpty) 'calendarIssues': issues,
      if (days.isNotEmpty) 'days': days,
      'fromDate': diaryDateKey(from),
      'toDate': diaryDateKey(to),
      'term': term,
      'earlyOnly': early,
      'updatedAt': updatedAt?.toUtc().toIso8601String(),
      'total': results.length,
      'cachedDays': cachedDays,
      'projectedDays': projectedDays,
      'unknownDays': unknownDays,
      'missingCalendarDates': missingCalendarDates,
      'complete':
          missingCalendarDates.isEmpty &&
          results.length <= (args['limit'] as int? ?? 100),
      'preferredSource': 'daily_calendar',
      'projectionMayOmitExperiments': uncertain,
      'records': results.take(args['limit'] as int? ?? 100).toList(),
    };
  }

  static DateTime? examDate(String raw) {
    final m = RegExp(
      r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?:$|\s)',
    ).firstMatch(raw);
    if (m == null) return null;
    final year = int.parse(m[1]!),
        month = int.parse(m[2]!),
        day = int.parse(m[3]!);
    final date = DateTime(year, month, day);
    return date.year == year && date.month == month && date.day == day
        ? date
        : null;
  }

  static Map<String, Object?> exams({
    required List<ExamRecord> records,
    required Map<String, Object?> args,
    DateTime? updatedAt,
    required DateTime today,
  }) {
    final currentTerm = CalendarContextResolver.academicTermForDate(today);
    final requested = (args['term'] as String?)?.trim() ?? '';
    final term = requested.isEmpty
        ? (args['fromDate'] == null && args['toDate'] == null ? currentTerm : null)
        : requested == 'all' ? null : requested.replaceFirst('-', '.');
    final limit = args['limit'] as int? ?? 30;
    final from = args['fromDate'] == null
        ? null
        : diaryDate(args['fromDate'] as String);
    final to = args['toDate'] == null
        ? null
        : diaryDate(args['toDate'] as String);
    if (from != null && to != null && from.isAfter(to)) {
      throw const AiToolException('invalid_arguments', '开始日期不能晚于结束日期');
    }
    final selected = records
        .where((e) => term == null || e.term.replaceFirst('-', '.') == term)
        .toList();
    final filtered =
        selected.where((e) {
          final date = examDate(e.date);
          return (from == null && to == null) ||
              (date != null &&
                  (from == null || !date.isBefore(from)) &&
                  (to == null || !date.isAfter(to)));
        }).toList()..sort((a, b) {
          final da = examDate(a.date), db = examDate(b.date);
          if (da == null) return db == null ? 0 : 1;
          if (db == null) return -1;
          final comparison = da.compareTo(db);
          return comparison == 0
              ? a.startTime.compareTo(b.startTime)
              : comparison;
        });
    return {
      'available': updatedAt != null || records.isNotEmpty,
      'updatedAt': updatedAt?.toUtc().toIso8601String(),
      'today': diaryDateKey(today),
      'currentTerm': currentTerm,
      'selectedTerm': term,
      'termsWithRecords': records.map((e) => e.term).toSet().toList()..sort(),
      'total': filtered.length,
      'unknownDateCount': selected
          .where((e) => examDate(e.date) == null)
          .length,
      'records': [
        for (final e in filtered.take(limit))
          {
            'term': e.term,
            'course': e.courseName,
            'date': e.date,
            if (examDate(e.date) case final date?) 'weekdayLabel': aiWeekdayLabel(date),
            'startTime': e.startTime,
            'endTime': e.endTime,
            'classroom': e.classroom,
            'seatNumber': e.seatNumber,
            'smallClassNumber': e.smallClassNumber,
            'type': e.type.name,
            'examWeek': e.examWeek,
          },
      ],
    };
  }

  static Map<String, Object?> experiments({
    required ExperimentCatalog? catalog,
    required Map<String, Object?> args,
    DateTime? updatedAt,
    int? teachingWeek,
  }) {
    final filtered = (catalog?.records ?? const <ExperimentRecord>[])
        .where(
          (r) =>
              (args['term'] == null || r.term == args['term']) &&
              (args['completed'] == null || r.isCompleted == args['completed']),
        )
        .toList();
    return {
      'available': catalog != null,
      'updatedAt': updatedAt?.toUtc().toIso8601String(),
      'defaultTerm': catalog?.selectedTerm,
      'terms': catalog?.terms ?? const <String>[],
      'teachingWeek': teachingWeek,
      'total': filtered.length,
      'records': [
        for (final e in filtered.take(args['limit'] as int? ?? 30)) e.toJson(),
      ],
    };
  }
}

typedef AiAcademicPdfReader =
    Future<Map<String, Object?>> Function(
      Uint8List bytes,
      int offset,
      int limit,
    );

typedef AiAcademicPdfSearch =
    Future<Map<String, Object?>> Function(
      Uint8List bytes,
      String query,
      int offset,
      int limit,
    );

class AiAppAcademicTools {
  AiAppAcademicTools({
    required this.http,
    required SessionStore sessions,
    required this.readAccountId,
    required this.canUseNetwork,
    required this.readCalendarUrl,
    this.preferWechatCredits,
    required this.loadAcademicCredits,
    WeixinCreditClient? wechatCredits,
    AiAcademicPdfReader? readPdf,
    AiAcademicPdfSearch? searchPdf,
    this.workbookCachePolicy,
  }) : _teacher = JwxtTeacherScheduleClient(http: http, sessions: sessions),
       _assign = JwxtTeacherAssignClient(http: http, sessions: sessions),
       _classes = JwxtClassTaskClient(http: http, sessions: sessions),
       _workbooks = JwxtStudentWorkbookClient(http: http, sessions: sessions),
       _wechatCredits = wechatCredits ?? WeixinCreditClient(http),
       _readPdf =
           readPdf ??
           ((bytes, offset, limit) =>
               PdfContentReader().read(bytes, offset: offset, limit: limit)),
       _searchPdf =
           searchPdf ??
           ((bytes, query, offset, limit) => _documentReader.search(
             bytes,
             isCancelled: () {
               AiActionInvocation.checkActive();
               return false;
             },
             query: query,
             offset: offset,
             limit: limit,
           ));

  static final _documentReader = PdfContentReader();

  final SchoolHttpClient http;
  final String? Function() readAccountId;
  final bool Function() canUseNetwork;
  final String? Function() readCalendarUrl;
  final bool Function()? preferWechatCredits;
  final Future<AcademicCreditSummary> Function(bool force) loadAcademicCredits;
  final JwxtTeacherScheduleClient _teacher;
  final JwxtTeacherAssignClient _assign;
  final JwxtClassTaskClient _classes;
  final JwxtStudentWorkbookClient _workbooks;
  List<Map<String, Object?>> get workbookDownloads => [
    for (final entry in _workbookIds.entries)
      {'kind': 'workbook', 'id': entry.key, 'name': entry.value.name},
  ];

  Future<({Uint8List bytes, String name})> workbookFile(String id) async {
    final context = _context();
    final item = _workbookIds[id];
    if (item == null) _invalid('学生手册');
    final bytes = await _fetch(
      context,
      _key('workbook_file', [id]),
      'academic_session',
      false,
      () => _workbooks.fetch(studentId: context.account, item: item),
    );
    _check(context);
    return (bytes: bytes, name: item.fileName);
  }

  final WeixinCreditClient _wechatCredits;
  final AiAcademicPdfReader _readPdf;
  final AiAcademicPdfSearch _searchPdf;
  final ({Duration lifetime, bool persistent}) Function()? workbookCachePolicy;
  String? _account, _wechatIdentity;
  int _generation = 0, _nextWorkbookId = 0;
  final _values = <String, Object>{};
  final _updated = <String, String>{};
  final _revisions = <String, int>{};
  final _refreshes = <String, Object>{};
  final _views = <String, Map<String, Object?>>{};
  final _workbookIds = <String, StudentWorkbookItem>{};

  static const sections = [
    {'id': 'teacher_schedule', 'label': '教师课表'},
    {'id': 'teacher_assign', 'label': '教师授课情况与教学任务'},
    {'id': 'class_task', 'label': '班级课表与教学任务'},
    {'id': 'workbooks', 'label': '学生手册'},
    {'id': 'credits', 'label': '学分统计与素质扩展学分'},
  ];

  static const fieldLabels = <String, Map<String, String>>{
    'teacher_schedule': {'period': '节次', 'weekday': '星期', 'lines': '课程文本'},
    'teacher_assign': {
      'term': '学期',
      'mergedClasses': '合并班级',
      'teachingClassName': '教学班',
      'courseName': '课程名称',
      'credit': '学分',
      'courseNature': '课程性质',
      'examType': '考核方式',
      'elective': '是否选课',
      'teacher': '主讲教师',
      'weekRange': '起止周次',
      'weekCount': '上课周数',
      'weeklyHours': '周学时',
      'lectureHours': '上课学时',
      'labHours': '实验学时',
      'computerHours': '上机学时',
      'otherHours': '其他学时',
    },
    'class_task': {
      'period': '节次',
      'weekday': '星期',
      'lines': '课程文本',
      'term': '学期',
      'mergedClasses': '合班班级',
      'courseName': '课程名称',
      'credit': '学分',
      'courseNature': '课程性质',
      'examType': '考核方式',
      'elective': '是否选课',
      'teacher': '教师',
      'weekRange': '起止周次',
      'weekCount': '上课周数',
      'weeklyHours': '周学时',
      'studentName': '姓名',
      'studentID': '学号',
      'course': '课程',
      'courseRequire': '课程要求',
      'teacherName': '教师',
      'classRoom': '教室',
      'weekSpan': '周次',
      'classSpan': '节次',
      'parity': '单双周',
      'xzbClassName': '行政班',
      'studyFlagCaption': '修读状态',
    },
    'workbooks': {
      'workbookId': '手册 ID',
      'serial': '序号',
      'name': '学生手册名称',
      'pageNumber': '页码',
      'text': '正文',
    },
    'credits': {
      'name': '名称',
      'required': '应完成学分',
      'completed': '已完成学分',
      'missing': '欠学分',
      'secondary': '素质扩展学分',
      'total': '学分总计',
      'type': '类别',
      'credit': '学分',
    },
  };

  List<AiSemanticAction> actions() => AiAppBusinessActions.academicTools(
    available: () => readAccountId()?.isNotEmpty == true,
    invoke: _invoke,
    workbookResult: (suffix, args) {
      _context();
      final view = _views.values
          .where(
            (v) =>
                v['section'] == 'workbooks' &&
                (suffix == 'workbooks.list'
                    ? v['kind'] == 'options'
                    : v['workbookId'] == args['workbookId'] &&
                          v['kind'] == 'results'),
          )
          .lastOrNull;
      return view == null ? {'available': false} : Map.of(view);
    },
  );

  void clearAccount(String account) {
    if (_account == account) reset();
  }

  void reset() {
    _generation++;
    _account = null;
    _wechatIdentity = null;
    _values.clear();
    _updated.clear();
    _revisions.clear();
    _refreshes.clear();
    _views.clear();
    _workbookIds.clear();
  }

  ({String account, int generation}) _context() {
    final account = readAccountId();
    if (account == null || account.isEmpty) {
      reset();
      throw const AiToolException('no_active_account', '请先选择账户');
    }
    final wechatIdentity = WeixinCreditClient.extractWeiXinId(
      readCalendarUrl() ?? '',
    );
    if (_account != account || _wechatIdentity != wechatIdentity) {
      reset();
      _account = account;
      _wechatIdentity = wechatIdentity;
    }
    return (account: account, generation: _generation);
  }

  void _check(({String account, int generation}) context) {
    if (readAccountId() != context.account ||
        WeixinCreditClient.extractWeiXinId(readCalendarUrl() ?? '') !=
            _wechatIdentity ||
        _generation != context.generation) {
      throw const AiToolException('account_changed', '账户已切换，请重新查询');
    }
  }

  static Never _invalid(String label) =>
      throw AiToolException('invalid_arguments', '请选择当前教务目录中的$label');
  static String _key(String operation, [List<Object?> args = const []]) =>
      jsonEncode([operation, ...args]);

  bool _fresh(String key, String feature) {
    if (_revisions[key] != http.academicQueryRevision.value) return false;
    final at = DateTime.tryParse(_updated[key] ?? '');
    if (at == null) return false;
    final age = DateTime.now().difference(at);
    final lifetime = http.academicLifetimeFor?.call(feature) ??
        http.academicQueryLifetime;
    return !age.isNegative && age < lifetime;
  }

  Future<T> _fetch<T extends Object>(
    ({String account, int generation}) context,
    String key,
    String feature,
    bool force,
    Future<T> Function() load,
  ) async {
    _check(context);
    final parts = jsonDecode(key) as List;
    final operation = parts.first;
    final policy = workbookCachePolicy?.call();
    final handbook = operation == 'workbooks' || operation == 'workbook_file';
    final cacheFeature = switch (operation) {
      'assign_options' || 'teacher_assign' || 'class_tasks' || 'class_details' =>
        'academic_session',
      _ => feature,
    };
    // The handbook library and credit clients own their original fetch times.
    final delegated = (handbook && policy != null) || feature == 'curriculum';
    if (!force && (!canUseNetwork() || (!delegated && _fresh(key, cacheFeature)))) {
      if (_values[key] case final T cached) {
        _values.remove(key);
        _values[key] = cached;
        return cached;
      }
    }
    final revision = http.academicQueryRevision.value;
    final network = AiNativeNetwork.attribution ?? http.aiNetwork;
    Future<T> request() async {
      _check(context);
      if (!canUseNetwork()) throw const AiToolException('offline', '当前处于离线模式');
      if (force) {
        _refreshes[key] = Object();
        _revisions.remove(key);
        final targets = feature == 'curriculum'
            ? (parts[1] == 'wechat' ? const <String>{} : const {'curriculum', 'scores'})
            : {cacheFeature};
        for (final target in targets) {
          http.invalidateAcademicFeature(target, studentId: context.account);
        }
      }
      final refresh = _refreshes[key];
      final result = await load();
      _check(context);
      if (!identical(refresh, _refreshes[key]) ||
          revision != http.academicQueryRevision.value) {
        throw const AiToolException('action_cancelled', '此操作已取消');
      }
      _values.remove(key);
      _values[key] = result;
      _revisions[key] = revision;
      _updated[key] = DateTime.now().toUtc().toIso8601String();
      _trim();
      return result;
    }

    Future<T> fetch() async {
      if (!canUseNetwork()) throw const AiToolException('offline', '当前处于离线模式');
      return network == null
          ? request()
          : network.protect(request, feature: feature);
    }

    if (policy == null || !handbook)
      return fetch();
    final directory = parts.first == 'workbooks';
    final path = directory ? null : _workbookIds[parts[1]]!.relativePath;
    // Only a file selected from the authenticated catalog is shared across accounts.
    final libraryKey = directory
        ? 'handbook-v1|${sha256Bytes(utf8.encode(jsonEncode(['catalog', context.account])))}'
        : JwxtStudentWorkbookClient.fileKey(path!);
    final result = await NoticesContentCache.handbookLibrary.get<T>(
      libraryKey,
      lifetime: directory && canUseNetwork()
          ? const Duration(hours: 12)
          : policy.lifetime,
      persistent: policy.persistent,
      force: force,
      load: fetch,
      cacheIf: (value) => value is! List || value.isNotEmpty,
      encode: (value) => value is Uint8List
          ? value
          : Uint8List.fromList(
              utf8.encode(
                jsonEncode([
                  for (final item in value as List<StudentWorkbookItem>)
                    [item.serial, item.name, item.relativePath],
                ]),
              ),
            ),
      decode: (bytes) => directory
          ? [
                  for (final row in jsonDecode(utf8.decode(bytes)) as List)
                    StudentWorkbookItem(
                      serial: row[0],
                      name: row[1],
                      relativePath: row[2],
                    ),
                ]
                as T
          : bytes as T,
    );
    _check(context);
    if (!identical(_values[key], result)) {
      _values[key] = result;
      _revisions[key] = revision;
      _updated[key] = DateTime.now().toUtc().toIso8601String();
      _trim();
    }
    return result;
  }

  void _remove(String key) {
    _values.remove(key);
    _revisions.remove(key);
    _refreshes.remove(key);
    _updated.remove(key);
    _views.remove(key);
  }

  void _trim() {
    while (_values.length > 64) {
      _remove(_values.keys.first);
    }
    final files = _values.entries
        .where((e) => e.value is Uint8List)
        .map((e) => e.key)
        .toList();
    var bytes = files.fold<int>(
      0,
      (total, key) => total + (_values[key] as Uint8List).lengthInBytes,
    );
    var retained = files.length;
    for (final key in files) {
      if (retained <= 8 && (bytes <= 32 * 1024 * 1024 || retained <= 1)) break;
      bytes -= (_values[key] as Uint8List).lengthInBytes;
      retained--;
      _remove(key);
    }
  }

  void _publish(String key, String section, Map<String, Object?> data) {
    _views.remove(key);
    _views[key] = {'section': section, ...data, 'updatedAt': _updated[key]};
  }

  static List<Map<String, String>> _options(Iterable<dynamic> items) => [
    for (final item in items)
      if ((item.value as String).isNotEmpty &&
          (item.label as String).isNotEmpty)
        {'value': item.value as String, 'label': item.label as String},
  ];

  static String _select(String input, Iterable<dynamic> options, String label) {
    final exact = options.where((o) => o.value == input).toList();
    if (exact.length == 1) return exact.single.value as String;
    final matches = options.where((o) => o.label == input).toList();
    if (matches.length != 1) _invalid(label);
    return matches.single.value as String;
  }

  Future<TeacherScheduleCatalog> _teacherOptions(
    ({String account, int generation}) c, {
    bool force = false,
  }) async {
    final key = _key('teacher_options');
    final value = await _fetch(
      c,
      key,
      'schedule',
      force,
      () => _teacher.loadOptions(studentId: c.account),
    );
    _publish(key, 'teacher_schedule', {
      'kind': 'options',
      'terms': _options(value.terms),
      'departments': _options(value.departments),
      'teachers': _options(value.teachers),
      'selectedTerm': value.selectedTerm,
      'selectedDepartment': value.selectedDepartment,
    });
    return value;
  }

  Future<List<TeacherAssignTerm>> _assignOptions(
    ({String account, int generation}) c, {
    bool force = false,
  }) async {
    final key = _key('assign_options');
    final value = await _fetch(
      c,
      key,
      'schedule',
      force,
      () => _assign.loadTerms(studentId: c.account),
    );
    _publish(key, 'teacher_assign', {
      'kind': 'options',
      'terms': _options(value),
    });
    return value;
  }

  Future<ClassTaskOptions> _classOptions(
    ({String account, int generation}) c, {
    bool force = false,
  }) async {
    final key = _key('class_options');
    final value = await _fetch(
      c,
      key,
      'schedule',
      force,
      () => _classes.loadOptions(studentId: c.account),
    );
    _publish(key, 'class_task', {
      'kind': 'options',
      'terms': _options(value.terms),
      'departments': _options(value.departments),
      'grades': _options(value.grades),
      'selectedTerm': value.selectedTerm,
    });
    return value;
  }

  Future<
    ({
      String term,
      String department,
      String grade,
      List<ClassTaskOption> classes,
    })
  >
  _classSelection(
    ({String account, int generation}) c,
    Map<String, Object?> args, {
    bool force = false,
  }) async {
    final options = await _classOptions(c);
    final term = _select(args['term'] as String, options.terms, '学期');
    final department = _select(
      args['department'] as String,
      options.departments,
      '学院',
    );
    final grade = _select(args['grade'] as String, options.grades, '年级');
    final key = _key('classes', [term, department, grade]);
    final classes = await _fetch(
      c,
      key,
      'schedule',
      force,
      () => _classes.loadClasses(
        studentId: c.account,
        term: term,
        department: department,
        grade: grade,
      ),
    );
    _publish(key, 'class_task', {
      'kind': 'options',
      'term': term,
      'department': department,
      'grade': grade,
      'classes': _options(classes),
    });
    return (term: term, department: department, grade: grade, classes: classes);
  }

  static List<Map<String, Object?>> _schedule(
    List<TeacherScheduleEntry> entries,
  ) => [
    for (final row in entries)
      {'period': row.period, 'weekday': row.weekday, 'lines': row.lines},
  ];

  Future<void> _invoke(String id, Map<String, Object?> args) async {
    final action = actions().where((a) => a.id == id).firstOrNull;
    if (action == null) {
      throw const AiToolException('unknown_action', '此操作当前未提供');
    }
    final error = action.validateArguments(args);
    if (error != null) throw AiToolException('invalid_arguments', error);
    final c = _context(), force = args['force'] == true;
    if (id == 'academic.workbooks.list' ||
        id == 'academic.workbooks.download') {
      for (final view in _views.values.where(
        (view) => view['section'] == 'workbooks',
      )) {
        view.remove('downloads');
      }
    }
    switch (id) {
      case 'academic.teacher_schedule.options':
        await _teacherOptions(c, force: force);
      case 'academic.teacher_schedule.teachers':
        final options = await _teacherOptions(c);
        final keyword = (args['keyword'] as String? ?? '').trim();
        final departmentInput = args['department'] as String?;
        if (departmentInput != null && keyword.isNotEmpty) _invalid('单一教师筛选');
        final department = departmentInput == null
            ? null
            : _select(departmentInput, options.departments, '学院');
        final key = _key('teachers', [department, keyword]);
        final teachers = await _fetch(
          c,
          key,
          'schedule',
          force,
          () => department == null
              ? _teacher.findTeachers(studentId: c.account, keyword: keyword)
              : _teacher.loadTeachersByDepartment(
                  studentId: c.account,
                  departmentId: department,
                ),
        );
        _publish(key, 'teacher_schedule', {
          'kind': 'options',
          'department': department,
          'keyword': keyword,
          'teachers': _options(teachers),
        });
      case 'academic.teacher_schedule.query':
        final options = await _teacherOptions(c);
        final term = _select(args['term'] as String, options.terms, '学期');
        final teachers = <String, TeacherScheduleTermOption>{
          for (final t in options.teachers) t.value: t,
          for (final entry in _views.values)
            if (entry['section'] == 'teacher_schedule' &&
                entry['teachers'] is List)
              for (final t in entry['teachers'] as List)
                (t as Map)['value'] as String: TeacherScheduleTermOption(
                  value: t['value'] as String,
                  label: t['label'] as String,
                ),
        };
        final teacherId = _select(
          args['teacherId'] as String,
          teachers.values,
          '教师',
        );
        final key = _key('teacher_schedule', [term, teacherId]);
        final rows = await _fetch(
          c,
          key,
          'schedule',
          force,
          () => _teacher.loadSchedule(
            studentId: c.account,
            term: term,
            teacherId: teacherId,
          ),
        );
        _publish(key, 'teacher_schedule', {
          'kind': 'results',
          'term': term,
          'teacherId': teacherId,
          'teacherLabel': teachers[teacherId]!.label,
          'records': _schedule(rows),
        });
      case 'academic.teacher_assign.options':
        await _assignOptions(c, force: force);
      case 'academic.teacher_assign.query':
        final terms = await _assignOptions(c);
        final term = _select(args['term'] as String, terms, '学期');
        final teacherName = (args['teacherName'] as String).trim();
        if (teacherName.isEmpty) _invalid('教师姓名');
        final key = _key('teacher_assign', [term, teacherName]);
        final rows = await _fetch(
          c,
          key,
          'schedule',
          force,
          () => _assign.load(
            studentId: c.account,
            term: term,
            teacherName: teacherName,
          ),
        );
        _publish(key, 'teacher_assign', {
          'kind': 'results',
          'term': term,
          'teacherName': teacherName,
          'records': [
            for (final r in rows)
              {
                'term': r.term,
                'mergedClasses': r.mergedClasses,
                'teachingClassName': r.teachingClassName,
                'courseName': r.courseName,
                'credit': r.credit,
                'courseNature': r.courseNature,
                'examType': r.examType,
                'elective': r.elective,
                'teacher': r.teacher,
                'weekRange': r.weekRange,
                'weekCount': r.weekCount,
                'weeklyHours': r.weeklyHours,
                'lectureHours': r.lectureHours,
                'labHours': r.labHours,
                'computerHours': r.computerHours,
                'otherHours': r.otherHours,
              },
          ],
        });
      case 'academic.class_task.options':
        await _classOptions(c, force: force);
      case 'academic.class_task.classes':
        await _classSelection(c, args, force: force);
      case 'academic.class_task.query':
      case 'academic.class_task.details':
        final selection = await _classSelection(c, args);
        final classId = _select(
          args['classId'] as String,
          selection.classes,
          '班级',
        );
        final view = id.endsWith('.details')
            ? 'details'
            : args['view'] as String;
        final base = [
          selection.term,
          selection.department,
          selection.grade,
          classId,
        ];
        final key = _key('class_$view', [
          ...base,
          if (view == 'details') ...[args['weekday'], args['start']],
        ]);
        final records = await _fetch(c, key, 'schedule', force, () async {
          if (view == 'schedule') {
            return _schedule(
              await _classes.loadSchedule(
                studentId: c.account,
                term: selection.term,
                classId: classId,
              ),
            );
          }
          if (view == 'tasks') {
            final rows = await _classes.load(
              studentId: c.account,
              term: selection.term,
              department: selection.department,
              grade: selection.grade,
              classId: classId,
            );
            return [
              for (final r in rows)
                <String, Object?>{
                  'term': r.term,
                  'mergedClasses': r.mergedClasses,
                  'courseName': r.courseName,
                  'credit': r.credit,
                  'courseNature': r.courseNature,
                  'examType': r.examType,
                  'elective': r.elective,
                  'teacher': r.teacher,
                  'weekRange': r.weekRange,
                  'weekCount': r.weekCount,
                  'weeklyHours': r.weeklyHours,
                },
            ];
          }
          final schedule =
              _values[_key('class_schedule', base)]
                  as List<Map<String, Object?>>?;
          final weekday = args['weekday'] as int, start = args['start'] as int;
          if (schedule == null ||
              !schedule.any(
                (r) =>
                    r['weekday'] == weekday &&
                    int.tryParse(
                          RegExp(
                                r'\d+',
                              ).firstMatch(r['period'] as String)?.group(0) ??
                              '',
                        ) ==
                        start,
              )) {
            _invalid('已获取课表的课程节次');
          }
          final rows = await _classes.loadDetails(
            studentId: c.account,
            term: selection.term,
            classId: classId,
            weekday: weekday,
            start: start,
          );
          return [
            for (final row in rows)
              <String, Object?>{
                for (final field in [
                  'studentName',
                  'studentID',
                  'course',
                  'courseRequire',
                  'teacherName',
                  'classRoom',
                  'weekSpan',
                  'classSpan',
                  'parity',
                  'xzbClassName',
                  'studyFlagCaption',
                ])
                  field: row[field]?.toString() ?? '',
              },
          ];
        });
        _publish(key, 'class_task', {
          'kind': 'results',
          'view': view,
          'term': selection.term,
          'department': selection.department,
          'grade': selection.grade,
          'classId': classId,
          'classLabel': selection.classes
              .where((o) => o.value == classId)
              .single
              .label,
          if (view == 'details') 'weekday': args['weekday'],
          if (view == 'details') 'start': args['start'],
          'records': records,
        });
      case 'academic.workbooks.list':
        final key = _key('workbooks');
        final items = await _fetch(
          c,
          key,
          'academic_session',
          force,
          () => _workbooks.loadList(studentId: c.account),
        );
        final oldIds = Map<String, StudentWorkbookItem>.of(_workbookIds);
        _workbookIds.clear();
        for (final item in items) {
          final previous = oldIds.entries
              .where(
                (entry) =>
                    entry.value.relativePath == item.relativePath &&
                    entry.value.name == item.name &&
                    entry.value.serial == item.serial,
              )
              .firstOrNull;
          _workbookIds[previous?.key ?? 'workbook-${++_nextWorkbookId}'] = item;
        }
        for (final removed in oldIds.keys.where(
          (id) => !_workbookIds.containsKey(id),
        )) {
          for (final key in _values.keys.where((key) {
            final parts = jsonDecode(key) as List;
            return parts.first.toString().startsWith('workbook_') &&
                parts[1] == removed;
          }).toList()) {
            _remove(key);
          }
        }
        _publish(key, 'workbooks', {
          'kind': 'options',
          'records': [
            for (final e in _workbookIds.entries)
              {
                'workbookId': e.key,
                'serial': e.value.serial,
                'name': e.value.name,
              },
          ],
        });
      case 'academic.workbooks.download':
        final workbookId = args['workbookId'] as String;
        final item = _workbookIds[workbookId];
        if (item == null) _invalid('学生手册 ID');
        final key = _key('workbook_file', [workbookId]);
        final bytes = await _fetch(
          c,
          key,
          'academic_session',
          force,
          () => _workbooks.fetch(studentId: c.account, item: item),
        );
        _check(c);
        _publish(key, 'workbooks', {
          'kind': 'downloaded',
          'workbookId': workbookId,
          'name': item.name,
          'size': bytes.lengthInBytes,
          'downloads': [
            {
              'kind': 'workbook',
              'id': workbookId,
              'name': item.name,
              'ready': true,
            },
          ],
        });
      case 'academic.workbooks.read':
      case 'academic.workbooks.search':
        final workbookId = args['workbookId'] as String;
        final item = _workbookIds[workbookId];
        if (item == null) _invalid('学生手册 ID');
        final offset = args['offset'] as int? ?? 0,
            limit = args['limit'] as int? ?? (id.endsWith('.search') ? 3 : 1);
        final query = args['query'] as String?;
        final key = _key('workbook_text', [workbookId, offset, limit, query]);
        if (!force && _values[key] is Map<String, Object?>) {
          _publish(key, 'workbooks', {
            'kind': 'results',
            'workbookId': workbookId,
            'name': item.name,
            ...(_values[key] as Map<String, Object?>),
          });
          break;
        }
        final bytes = await _fetch(
          c,
          _key('workbook_file', [workbookId]),
          'academic_session',
          force,
          () async {
            final bytes = await _workbooks.fetch(
              studentId: c.account,
              item: item,
            );
            if (bytes.length > PdfContentReader.maxBytes) {
              throw const AiToolException('invalid_document', '手册文件超过读取范围');
            }
            return bytes;
          },
        );
        _check(c);
        if (force) {
          for (final key in _values.keys.where((key) {
            final parts = jsonDecode(key) as List;
            return parts.first == 'workbook_text' && parts[1] == workbookId;
          }).toList()) {
            _remove(key);
          }
        }
        Map<String, Object?>? parsed = force
            ? null
            : _values[key] as Map<String, Object?>?;
        if (parsed == null) {
          parsed = query == null
              ? await _readPdf(bytes, offset, limit)
              : await _searchPdf(bytes, query, offset, limit);
          _check(c);
          _values[key] = parsed;
          _updated[key] = _updated[_key('workbook_file', [workbookId])]!;
          _trim();
        }
        _publish(key, 'workbooks', {
          'kind': 'results',
          'workbookId': workbookId,
          'name': item.name,
          ...parsed,
        });
      case 'academic.credits.query':
        final weiXinId = WeixinCreditClient.extractWeiXinId(
          readCalendarUrl() ?? '',
        );
        final provider = args['provider'] as String? ??
            ((preferWechatCredits?.call() ?? (weiXinId?.trim().isNotEmpty == true))
                ? 'wechat' : 'jwxt');
        if (provider == 'wechat' && (weiXinId == null || weiXinId.isEmpty)) {
          throw const AiToolException(
            'calendar_link_missing',
            '当前账户尚未配置微信日历链接',
          );
        }
        final key = _key('credits', [
          provider,
          if (provider == 'wechat') weiXinId,
        ]);
        final value = await _fetch(c, key, 'curriculum', force, () async {
          late List<Map<String, Object?>> requirements;
          SecondaryCreditSummary? secondary;
          if (provider == 'jwxt') {
            final credits = await loadAcademicCredits(force);
            requirements = [for (final r in credits.requirements) r.toJson()];
            secondary = credits.secondary;
          } else {
            if (force) _wechatCredits.invalidateCache();
            final credits = await _wechatCredits.loadCreditSummary(weiXinId!);
            secondary = await _wechatCredits.loadSecondaryCredit(weiXinId);
            requirements = [
              for (final r in credits)
                {
                  'name': r.title,
                  'required': r.required,
                  'completed': r.done,
                  'missing': r.lack,
                },
            ];
          }
          return <String, Object?>{
            'requirements': requirements,
            'secondaryAvailable': secondary != null,
            if (secondary != null)
              'secondary': {
                'name': secondary.name,
                'total': secondary.total,
                'items': [
                  for (final r in secondary.items)
                    {'type': r.type, 'credit': r.credit},
                ],
              },
          };
        });
        _publish(key, 'credits', {
          'kind': 'results',
          'provider': provider,
          ...value,
        });
    }
    _check(c);
  }

  Map<String, Object?> read(Map<String, Object?> args) {
    _context();
    final section = args['section'] as String?;
    if (section != null && !sections.any((s) => s['id'] == section)) {
      _invalid('业务分类');
    }
    final offset = args['offset'] as int? ?? 0,
        limit = args['limit'] as int? ?? 20;
    if (offset < 0 || limit < 1 || limit > 200) _invalid('读取范围');
    final query = (args['query'] as String? ?? '').trim().toLowerCase();
    final selected = _views.values.where(
      (v) =>
          (section == null || v['section'] == section) &&
          (args['term'] == null ||
              v['term'] == null ||
              v['term'] == args['term']),
    );
    return {
      'source': 'academic_tools',
      'sections': sections,
      'fieldLabels': section == null ? fieldLabels : fieldLabels[section],
      'available': selected.isNotEmpty,
      'wechatConfigured':
          WeixinCreditClient.extractWeiXinId(
            readCalendarUrl() ?? '',
          )?.isNotEmpty ==
          true,
      'queries': [
        for (final v in selected)
          {
            ...v,
            for (final name in ['teachers', 'classes'])
              if (v[name] is List)
                name: _page(v[name] as List, query, offset, limit)['records'],
            if (v['teachers'] is List || v['classes'] is List)
              'optionPages': {
                for (final name in ['teachers', 'classes'])
                  if (v[name] is List)
                    name: {..._page(v[name] as List, query, offset, limit)}
                      ..remove('records'),
              },
            if (v['records'] is List)
              ..._page(v['records'] as List, query, offset, limit),
          },
      ],
      'discoverActions': {
        'tool': 'huazhu_list_actions',
        'arguments': {'category': 'academic'},
      },
    };
  }

  static Map<String, Object?> _page(
    List records,
    String query,
    int offset,
    int limit,
  ) {
    final matches = records
        .where(
          (r) => query.isEmpty || jsonEncode(r).toLowerCase().contains(query),
        )
        .toList();
    final page = matches.skip(offset).take(limit).toList();
    final next = offset + page.length;
    return {
      'total': matches.length,
      'resultTotal': records.length,
      'records': page,
      'offset': offset,
      'nextOffset': next < matches.length ? next : null,
      'truncated': offset > 0 || next < matches.length,
    };
  }
}
