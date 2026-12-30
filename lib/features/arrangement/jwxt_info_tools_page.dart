import '../../widgets/ecjtu_feedback.dart';
import '../../widgets/mobile_glass_search.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import '../calendar/teaching_sections.dart';
import 'class_schedule_details_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import 'arrangement_controls.dart';
import 'arrangement_models.dart';
import 'schedule_view.dart';
import '../../data/school_http_client.dart';
import '../../data/session_store.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../workbench/smart_work_widgets.dart';
import 'jwxt_class_task_client.dart';
import 'jwxt_student_workbook_client.dart';
import 'jwxt_teacher_assign_client.dart';
import 'jwxt_teacher_schedule_client.dart';

/// 教务工具子页编号：5=教师课表，6=教师授课，7=班级上课，8=学生手册。
const int kJwxtToolTeacherSchedule = 5;
const int kJwxtToolTeacherAssign = 6;
const int kJwxtToolClassTask = 7;
const int kJwxtToolStudentWorkbook = 8;

/// 教师/班级信息查询共用壳：统一的「返回教务工具」页头与错误/加载反馈。
class JwxtInfoToolPage extends StatefulWidget {
  const JwxtInfoToolPage({
    super.key,
    required this.title,
    required this.kind,
    required this.studentId,
    required this.http,
    required this.sessions,
    required this.onBack,
  });

  final String title;
  final int kind;
  final String studentId;
  final SchoolHttpClient http;
  final SessionStore sessions;
  final VoidCallback onBack;

  static final _views = Expando<Map<String, Map<int, Map<String, Object?>>>>();
  static void clearAccount(SchoolHttpClient http, String studentId) {
    _views[http]?.remove(studentId);
  }

  @override
  State<JwxtInfoToolPage> createState() => _JwxtInfoToolPageState();
}

class _JwxtInfoToolPageState extends State<JwxtInfoToolPage> {
  late final JwxtTeacherScheduleClient _scheduleClient;
  late final JwxtTeacherAssignClient _assignClient;
  late final JwxtClassTaskClient _classTaskClient;
  late final JwxtStudentWorkbookClient _workbookClient;
  final _scheduleInput = TextEditingController();
  final _assignInput = TextEditingController();
  List<TeacherScheduleTermOption> _teachers = const [];
  String? _teacherId;
  List<TeacherScheduleTermOption> _teacherDepartments = const [];
  String? _teacherDepartment;
  int _teacherListRevision = 0;
  int _scheduleQueryRevision = 0;
  bool _reloadRestoredQuery = false;
  late final Map<int, Map<String, Object?>> _savedViews =
      (JwxtInfoToolPage._views[widget.http] ??= {})[widget.studentId] ??= {};
  DateTime? _fetchedAt;
  int? _resultRevision;
  (String?, String?)? _resultFilter;
  int _classListRevision = 0;
  int _classQueryRevision = 0;
  int _assignQueryRevision = 0;

  (String?, String?) get _filter => switch (widget.kind) {
    kJwxtToolTeacherAssign => (_assignTerm, _assignTeacher.trim()),
    kJwxtToolClassTask => (_classTerm, _classId),
    _ => (_scheduleTerm, _teacherId),
  };

  void _recordResult(int revision, String term, String target) {
    _resultRevision = revision;
    _resultFilter = (term, target);
    _fetchedAt = DateTime.now();
  }

  void _saveView() {
    if (widget.kind == kJwxtToolStudentWorkbook) return;
    _savedViews[widget.kind] = {
      'revision': _resultRevision,
      'at': _fetchedAt,
      'filter': _resultFilter,
      'classTerm': _classTerm,
      'classDepartment': _classDepartment,
      'classGrade': _classGrade,
      'classId': _classId,
      'scheduleTerm': _scheduleTerm,
      'department': _teacherDepartment,
      'teacherId': _teacherId,
      'keyword': _teacherKeyword,
      'teacherName': _scheduleTeacherName,
      'entries': _scheduleEntries,
      'assignTerm': _assignTerm,
      'assignTeacher': _assignTeacher,
      'rows': _assignRows,
      'queried': _assignQueried,
    };
  }

  void _restoreView() {
    final view = _savedViews[widget.kind];
    if (view == null) return;
    _classTerm = view['classTerm'] as String?;
    _classDepartment = view['classDepartment'] as String?;
    _classGrade = view['classGrade'] as String?;
    _classId = view['classId'] as String?;
    _scheduleTerm = view['scheduleTerm'] as String?;
    _teacherDepartment = view['department'] as String?;
    _teacherId = view['teacherId'] as String?;
    _teacherKeyword = view['keyword'] as String? ?? '';
    _scheduleInput.text = _teacherKeyword;
    _scheduleTeacherName = view['teacherName'] as String? ?? '';
    _assignTerm = view['assignTerm'] as String?;
    _assignTeacher = view['assignTeacher'] as String? ?? '';
    _assignInput.text = _assignTeacher;
    if (view['filter'] == null || view['filter'] != _filter) return;
    _resultFilter = _filter;
    _resultRevision = view['revision'] as int?;
    _fetchedAt = view['at'] as DateTime?;
    final age = _fetchedAt == null ? null : DateTime.now().difference(_fetchedAt!);
    final feature = widget.kind == kJwxtToolTeacherAssign
        ? 'academic_session' : 'schedule';
    final lifetime = widget.http.academicLifetimeFor?.call(feature) ??
        widget.http.academicQueryLifetime;
    _reloadRestoredQuery = _resultRevision != widget.http.academicQueryRevision.value ||
        age == null || age.isNegative || age >= lifetime;
    _scheduleEntries = view['entries'] as List<TeacherScheduleEntry>;
    _assignRows = view['rows'] as List<TeacherAssignRow>;
    _assignQueried = view['queried'] as bool;
    if (widget.kind == kJwxtToolClassTask) {
      _loadedClassTerm = _classTerm;
      _loadedClassId = _classId;
    }
  }

  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  @override
  void dispose() {
    _saveView();
    widget.http.academicQueryRevision.removeListener(_refreshQueries);
    _scheduleInput.dispose();
    _assignInput.dispose();
    super.dispose();
  }

  // 教师课表状态
  List<TeacherScheduleTermOption> _scheduleTerms = const [];
  String? _scheduleTerm;
  String _teacherKeyword = '';
  String _scheduleTeacherName = '';
  List<TeacherScheduleEntry> _scheduleEntries = const [];
  bool _scheduleLoading = false;
  bool _loadingOptions = true;
  bool _fullSchedule = false;
  int _scheduleDay = DateTime.now().weekday - 1;
  String? _scheduleError;

  // 教师授课状态
  List<TeacherAssignTerm> _assignTerms = const [];
  String? _assignTerm;
  String _assignTeacher = '';
  List<TeacherAssignRow> _assignRows = const [];
  bool _assignQueried = false;
  bool _assignLoading = false;
  String? _assignError;

  // 班级上课状态
  ClassTaskOptions? _classOptions;
  List<ClassTaskOption> _classes = const [];
  String? _classTerm;
  String? _classDepartment;
  String? _classGrade;
  String? _classId;
  String? _loadedClassTerm;
  String? _loadedClassId;

  bool _classLoading = false;
  String? _classError;

  // 学生手册状态
  List<StudentWorkbookItem> _workbooks = const [];
  bool _workbookLoading = false;
  String? _workbookError;

  @override
  void initState() {
    super.initState();
    widget.http.academicQueryRevision.addListener(_refreshQueries);
    _scheduleClient = JwxtTeacherScheduleClient(
      http: widget.http,
      sessions: widget.sessions,
    );
    _assignClient = JwxtTeacherAssignClient(
      http: widget.http,
      sessions: widget.sessions,
    );
    _classTaskClient = JwxtClassTaskClient(
      http: widget.http,
      sessions: widget.sessions,
    );
    _workbookClient = JwxtStudentWorkbookClient(
      http: widget.http,
      sessions: widget.sessions,
    );
    _restoreView();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  void _refreshQueries() {
    final revision = widget.http.academicQueryRevision.value;
    _resultRevision = null;
    _scheduleQueryRevision++;
    _assignQueryRevision++;
    _classQueryRevision++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.http.academicQueryRevision.value != revision) return;
      switch (widget.kind) {
        case kJwxtToolTeacherSchedule:
          _update(() => _scheduleLoading = false);
          _refreshTeacherList().then((_) {
            if (mounted && widget.http.academicQueryRevision.value == revision) {
              _searchTeacherSchedule();
            }
          });
        case kJwxtToolTeacherAssign:
          _update(() => _assignLoading = false);
          if (_assignTeacher.trim().isNotEmpty) _searchTeacherAssign();
        case kJwxtToolClassTask:
          _update(() => _classLoading = false);
          if (_classId != null) _searchClassTask();
        case kJwxtToolStudentWorkbook:
          if (!_workbookLoading) _loadWorkbooks();
      }
    });
  }

  Future<void> _bootstrap() async {
    if (!mounted) return;
    try {
      switch (widget.kind) {
        case kJwxtToolTeacherSchedule:
          await _loadScheduleOptions();
        case kJwxtToolTeacherAssign:
          await _loadAssignTerms();
        case kJwxtToolClassTask:
          await _loadClassOptions();
        case kJwxtToolStudentWorkbook:
          await _loadWorkbooks();
      }
      if (!mounted || _resultFilter == null) return;
      if (_filter != _resultFilter) {
        _scheduleEntries = const [];
        _assignRows = const [];
        _assignQueried = false;
        _resultFilter = null;
        return;
      }
      if (!_reloadRestoredQuery || _errorText != null) return;
      switch (widget.kind) {
        case kJwxtToolTeacherSchedule:
          await _searchTeacherSchedule();
        case kJwxtToolTeacherAssign:
          await _searchTeacherAssign();
        case kJwxtToolClassTask:
          await _searchClassTask();
      }
    } finally {
      _update(() => _loadingOptions = false);
    }
  }

  void _setError(Object error) {
    final text = error is PlatformException
        ? error.message ?? '操作失败，请重试'
        : error
              .toString()
              .replaceFirst('Bad state: ', '')
              .replaceFirst('FormatException: ', '')
              .trim();
    if (widget.kind == kJwxtToolTeacherSchedule) {
      _scheduleError = text;
    } else if (widget.kind == kJwxtToolTeacherAssign) {
      _assignError = text;
    } else if (widget.kind == kJwxtToolClassTask) {
      _classError = text;
    } else {
      _workbookError = text;
    }
  }

  Future<void> _loadScheduleOptions() async {
    try {
      final catalog = await _scheduleClient.loadOptions(
        studentId: widget.studentId,
      );
      _update(() {
        _scheduleTerms = catalog.terms;
        _scheduleTerm = catalog.terms.any((t) => t.value == _scheduleTerm)
            ? _scheduleTerm
            : catalog.selectedTerm;
        _teacherDepartments = catalog.departments;
        _teacherDepartment =
            catalog.departments.any((t) => t.value == _teacherDepartment)
            ? _teacherDepartment
            : catalog.selectedDepartment;
        _teachers = catalog.teachers;
      });
      if (mounted) await _refreshTeacherList();
    } catch (error) {
      _update(() => _setError(error));
    }
  }

  Future<void> _loadAssignTerms() async {
    try {
      final terms = await _assignClient.loadTerms(studentId: widget.studentId);
      _update(() {
        _assignTerms = terms;
        _assignTerm = terms.any((t) => t.value == _assignTerm)
            ? _assignTerm
            : terms.firstOrNull?.value;
      });
    } catch (error) {
      _update(() => _setError(error));
    }
  }

  Future<void> _loadClassOptions() async {
    try {
      final options = await _classTaskClient.loadOptions(
        studentId: widget.studentId,
      );
      _update(() {
        _classOptions = options;
        if (!options.terms.any((e) => e.value == _classTerm)) {
          _classTerm = options.selectedTerm ?? options.terms.firstOrNull?.value;
        }
        if (!options.departments.any((e) => e.value == _classDepartment)) {
          _classDepartment = options.departments.first.value;
        }
        if (!options.grades.any((e) => e.value == _classGrade)) {
          _classGrade = options.grades.first.value;
        }
      });
      if (_classDepartment != null && _classGrade != null) {
        await _refreshClasses();
      }
    } catch (error) {
      _update(() => _setError(error));
    }
  }

  Future<void> _refreshClasses() async {
    final revision = ++_classListRevision;
    try {
      final classes = await _classTaskClient.loadClasses(
        studentId: widget.studentId,
        department: _classDepartment ?? '',
        grade: _classGrade ?? '',
        term: _classTerm ?? '',
      );
      if (!mounted || revision != _classListRevision) return;
      _update(() {
        _classes = classes;
        if (!classes.any((e) => e.value == _classId)) {
          _classId = classes.firstOrNull?.value;
        }
      });
    } catch (error) {
      if (revision == _classListRevision) _update(() => _setError(error));
    }
  }

  Future<void> _loadWorkbooks() async {
    _update(() {
      _workbookLoading = true;
      _workbookError = null;
    });
    try {
      final items = await _workbookClient.loadList(studentId: widget.studentId);
      _update(() => _workbooks = items);
    } catch (error) {
      _update(() => _setError(error));
    } finally {
      if (mounted) _update(() => _workbookLoading = false);
    }
  }

  Future<void> _refreshTeacherList() async {
    final revision = ++_teacherListRevision;
    try {
      final teachers = _teacherDepartment == null
          ? await _scheduleClient.findTeachers(
              studentId: widget.studentId,
              keyword: '',
            )
          : await _scheduleClient.loadTeachersByDepartment(
              studentId: widget.studentId,
              departmentId: _teacherDepartment!,
            );
      if (!mounted || revision != _teacherListRevision) return;
      _update(() {
        _teachers = teachers;
        if (!teachers.any((t) => t.value == _teacherId)) _teacherId = null;
      });
    } catch (error) {
      if (revision == _teacherListRevision) _update(() => _setError(error));
    }
  }

  Future<void> _searchTeacherSchedule() async {
    final id = _teacherId;
    if (id == null || id.isEmpty || _scheduleTerm == null) return;
    final revision = ++_scheduleQueryRevision;
    final cacheRevision = widget.http.academicQueryRevision.value;
    final term = _scheduleTerm!;
    final name = _teachers.where((t) => t.value == id).firstOrNull?.label ?? '';
    _update(() {
      _scheduleLoading = true;
      _scheduleError = null;
    });
    try {
      final entries = await _scheduleClient.loadSchedule(
        studentId: widget.studentId,
        term: term,
        teacherId: id,
      );
      if (!mounted || revision != _scheduleQueryRevision) return;
      _update(() {
        _recordResult(cacheRevision, term, id);
        _scheduleEntries = entries;
        _scheduleTeacherName = name;
        if (entries.isNotEmpty &&
            !entries.any((entry) => entry.weekday == _scheduleDay + 1)) {
          _scheduleDay = entries.first.weekday - 1;
        }
      });
    } catch (error) {
      if (revision == _scheduleQueryRevision) _update(() => _setError(error));
    } finally {
      if (mounted && revision == _scheduleQueryRevision)
        _update(() => _scheduleLoading = false);
    }
  }

  Future<void> _searchTeacherAssign() async {
    final teacher = _assignTeacher.trim();
    if (teacher.isEmpty || _assignTerm == null) return;
    final term = _assignTerm!;
    final revision = ++_assignQueryRevision;
    final cacheRevision = widget.http.academicQueryRevision.value;
    _update(() {
      _assignLoading = true;
      _assignError = null;
    });
    try {
      final rows = await _assignClient.load(
        studentId: widget.studentId,
        term: term,
        teacherName: teacher,
      );
      if (!mounted || revision != _assignQueryRevision) return;
      _update(() {
        _recordResult(cacheRevision, term, teacher);
        _assignRows = rows;
        _assignQueried = true;
      });
    } catch (error) {
      if (revision == _assignQueryRevision) _update(() => _setError(error));
    } finally {
      if (revision == _assignQueryRevision) _update(() => _assignLoading = false);
    }
  }

  Future<void> _searchClassTask() async {
    if (_classTerm == null || _classId == null) return;
    final term = _classTerm!;
    final classId = _classId!;
    final revision = ++_classQueryRevision;
    final cacheRevision = widget.http.academicQueryRevision.value;
    _update(() {
      _classLoading = true;
      _classError = null;
    });
    try {
      final entries = await _classTaskClient.loadSchedule(
        studentId: widget.studentId,
        term: term,
        classId: classId,
      );
      if (!mounted || revision != _classQueryRevision) return;
      _update(() {
        _recordResult(cacheRevision, term, classId);
        _scheduleEntries = entries;
        _loadedClassTerm = term;
        _loadedClassId = classId;
        if (entries.isNotEmpty) _scheduleDay = entries.first.weekday - 1;
      });
    } catch (error) {
      if (revision == _classQueryRevision) _update(() => _setError(error));
    } finally {
      if (revision == _classQueryRevision) _update(() => _classLoading = false);
    }
  }

  Future<void> _downloadWorkbook(StudentWorkbookItem item) async {
    _update(() {
      _workbookError = null;
    });
    try {
      final bytes = await _workbookClient.savedFile(
        studentId: widget.studentId,
        item: item,
      );
      final path = await _workbookClient.saveTo(bytes, item.fileName);
      if (mounted && path != null && path.isNotEmpty) {
        showEcjtuFeedback(context, '学生手册已下载');
      }
    } catch (error) {
      _update(() => _setError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final controls = _loadingOptions ? const <Widget>[] : _buildControls();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SmartWorkPageHeader(
          title: widget.title,
          backTitle: '返回教务工具',
          onBack: widget.onBack,
        ),
        SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_loadingOptions)
              SmartWorkLoading(message: '正在读取${widget.title}')
            else ...[
              ...controls,
              if (controls.isNotEmpty && !_loading && _errorText == null)
                SizedBox(height: EcjtuMetrics.phoneLayout(context) && (widget.kind == kJwxtToolTeacherAssign || widget.kind == kJwxtToolTeacherSchedule) ? 4 : EcjtuMetrics.pageHeaderGapFor(context)),
              if (_loading) SmartWorkLoading(message: '正在查询${widget.title}'),
              if (_errorText != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    _errorText!,
                    style: TextStyle(
                      color: dark
                          ? const Color(0xFFFF9B91)
                          : const Color(0xFFB42318),
                      fontSize: 14,
                    ),
                  ),
                ),
              if (!_loading) ..._buildResults(dark),
            ],
          ],
        ),
      ],
    );
  }

  bool get _loading {
    if (widget.kind == kJwxtToolTeacherSchedule) return _scheduleLoading;
    if (widget.kind == kJwxtToolTeacherAssign) return _assignLoading;
    if (widget.kind == kJwxtToolClassTask) return _classLoading;
    return _workbookLoading;
  }

  String? get _errorText {
    if (widget.kind == kJwxtToolTeacherSchedule) return _scheduleError;
    if (widget.kind == kJwxtToolTeacherAssign) return _assignError;
    if (widget.kind == kJwxtToolClassTask) return _classError;
    return _workbookError;
  }

  List<Widget> _buildControls() {
    switch (widget.kind) {
      case kJwxtToolTeacherSchedule:
        return _scheduleControls();
      case kJwxtToolTeacherAssign:
        return _assignControls();
      case kJwxtToolClassTask:
        return _classControls();
      default:
        return const <Widget>[];
    }
  }

  Widget _keywordField({
    required String hint,
    required String value,
    required ValueChanged<String> onChanged,
    required VoidCallback onSearch,
  }) => Row(
    children: [
      Expanded(
        child: EcjtuMetrics.phoneLayout(context)
            ? MobileGlassSearch(
                controller: widget.kind == kJwxtToolTeacherSchedule ? _scheduleInput : _assignInput,
                placeholder: hint, onChanged: onChanged, onSubmitted: (_) => onSearch(),
              )
            : EcjtuTextField(
          controller: widget.kind == kJwxtToolTeacherSchedule
              ? _scheduleInput
              : _assignInput,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          onChanged: onChanged,
          onSubmitted: (_) => onSearch(),

          contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
        ),
      ),
      const SizedBox(width: 8),
      SizedBox(
        width: 64,
        child: ArrangementActionButton(
          label: '查询',
          onPressed: _loading ? null : onSearch,
        ),
      ),
    ],
  );

  List<Widget> _scheduleControls() => [
    Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (_scheduleTerms.isNotEmpty)
          SizedBox(
            width: _optionsWidth(_scheduleTerms.map((item) => item.label)),
            child: EcjtuSelectBox<String>(
              compactMenu: true,
              value: _scheduleTerm ?? _scheduleTerms.first.value,
              items: _scheduleTerms.map((term) => term.value).toList(),
              labelBuilder: (value) => _scheduleTerms
                  .firstWhere((term) => term.value == value)
                  .label,
              onChanged: (value) {
                _update(() => _scheduleTerm = value);
                _searchTeacherSchedule();
              },
            ),
          ),
        if (_teacherDepartments.isNotEmpty)
          SizedBox(
            width: _optionsWidth(_teacherDepartments.map((item) => item.label)),
            child: EcjtuSelectBox<String>(
              compactMenu: true,
              value: _teacherDepartment ?? _teacherDepartments.first.value,
              items: _teacherDepartments.map((t) => t.value).toList(),
              labelBuilder: (id) =>
                  _teacherDepartments.firstWhere((t) => t.value == id).label,
              onChanged: (id) {
                _update(() {
                  _scheduleQueryRevision++;
                  _scheduleLoading = false;
                  _teacherDepartment = id;
                  _teacherId = null;
                  _teacherKeyword = '';
                  _scheduleInput.clear();
                  _scheduleEntries = [];
                  _teachers = [];
                });
                _refreshTeacherList();
              },
            ),
          ),
        SizedBox(
          width: 260,
          height: EcjtuMetrics.phoneLayout(context) ? 44 : EcjtuMetrics.pickerHeight,
          child: EcjtuMetrics.phoneLayout(context)
              ? MobileGlassSearch(
                  controller: _scheduleInput, placeholder: '搜索教师',
                  onChanged: (value) => _update(() => _teacherKeyword = value),
                )
              : EcjtuTextField(
            controller: _scheduleInput,
            style: TextStyle(
              fontSize: EcjtuMetrics.fontCaptionFor(MediaQuery.sizeOf(context)),
            ),
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              constraints: BoxConstraints.tightFor(height: EcjtuMetrics.phoneLayout(context) ? 32 : EcjtuMetrics.pickerHeight),
              hintText: '搜索教师',
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            ),
            onChanged: (value) => _update(() => _teacherKeyword = value),

            contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          ),
        ),
        Builder(
          builder: (context) {
            final teachers = _teachers
                .where(
                  (t) =>
                      t.value == _teacherId ||
                      t.label.toLowerCase().contains(
                        _teacherKeyword.trim().toLowerCase(),
                      ),
                )
                .toList();
            return SizedBox(
              width: 260,
              child: EcjtuSelectBox<String>(
                compactMenu: true,
                value: _teacherId ?? '',
                items: ['', ...teachers.map((t) => t.value)],
                labelBuilder: (id) => id.isEmpty
                    ? '选择教师'
                    : teachers.firstWhere((t) => t.value == id).label,
                onChanged: (id) {
                  _update(() => _teacherId = id);
                  _searchTeacherSchedule();
                },
              ),
            );
          },
        ),
      ],
    ),
  ];

  List<Widget> _assignControls() => [
    if (_assignTerms.isNotEmpty)
      SizedBox(
        width: 210,
        child: EcjtuSelectBox<String>(
          compactMenu: true,
          value: _assignTerm ?? _assignTerms.first.value,
          items: _assignTerms.map((term) => term.value).toList(),
          labelBuilder: (value) =>
              _assignTerms.firstWhere((term) => term.value == value).label,
          onChanged: (value) => _update(() => _assignTerm = value),
        ),
      ),
    if (_assignTerms.isNotEmpty) SizedBox(height: EcjtuMetrics.phoneLayout(context) ? 4 : 10),
    SizedBox(
      width: 340,
      child: _keywordField(
        hint: '输入教师姓名',
        value: _assignTeacher,
        onChanged: (value) => _assignTeacher = value,
        onSearch: _searchTeacherAssign,
      ),
    ),
  ];

  List<Widget> _classControls() {
    final options = _classOptions;
    return [
      if (options != null) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SizedBox(
              width: _optionsWidth(options.terms.map((item) => item.label)),
              child: EcjtuSelectBox<String>(
                compactMenu: true,
                value: _classTerm ?? '',
                items: options.terms.map((term) => term.value).toList(),
                labelBuilder: (value) =>
                    options.terms.firstWhere((t) => t.value == value).label,
                onChanged: (value) {
                  _update(() => _classTerm = value);
                  _refreshClasses();
                },
              ),
            ),
            SizedBox(
              width: _optionsWidth(
                options.departments.map((item) => item.label),
              ),
              child: EcjtuSelectBox<String>(
                compactMenu: true,
                value: _classDepartment ?? '',
                items: options.departments.map((d) => d.value).toList(),
                labelBuilder: (value) => options.departments
                    .firstWhere((d) => d.value == value)
                    .label,
                onChanged: (value) async {
                  _classDepartment = value;
                  await _refreshClasses();
                  if (mounted) _update(() {});
                },
              ),
            ),
            SizedBox(
              width: _optionsWidth(options.grades.map((item) => item.label)),
              child: EcjtuSelectBox<String>(
                compactMenu: true,
                value: _classGrade ?? '',
                items: options.grades.map((g) => g.value).toList(),
                labelBuilder: (value) =>
                    options.grades.firstWhere((g) => g.value == value).label,
                onChanged: (value) async {
                  _classGrade = value;
                  await _refreshClasses();
                  if (mounted) _update(() {});
                },
              ),
            ),
            if (_classes.isNotEmpty)
              SizedBox(
                width: _optionsWidth(_classes.map((item) => item.label)),
                child: EcjtuSelectBox<String>(
                  compactMenu: true,
                  value: _classId ?? '',
                  items: _classes.map((c) => c.value).toList(),
                  labelBuilder: (value) =>
                      _classes.firstWhere((c) => c.value == value).label,
                  onChanged: (value) => _update(() => _classId = value),
                ),
              ),
            SizedBox(
              width: 80,
              child: ArrangementActionButton(
                onPressed: _classTerm != null && _classId != null
                    ? _searchClassTask
                    : null,
                label: '查询',
              ),
            ),
          ],
        ),
      ],
    ];
  }

  double _optionsWidth(Iterable<String> labels) {
    var width = 84.0;
    for (final label in labels) {
      final measured = _selectWidth(label);
      if (measured > width) width = measured;
    }
    return width;
  }

  double _selectWidth(String label) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: EcjtuMetrics.phoneLayout(context)
              ? 14
              : EcjtuMetrics.fontCaptionFor(MediaQuery.sizeOf(context)),
          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
        ),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = (painter.width + 44).clamp(
      84.0,
      MediaQuery.sizeOf(context).width - 48,
    );
    painter.dispose();
    return width;
  }

  List<Widget> _buildResults(bool dark) {
    switch (widget.kind) {
      case kJwxtToolTeacherSchedule:
        return _scheduleResult(dark);
      case kJwxtToolTeacherAssign:
        if (_assignRows.isEmpty)
          return [Text(_assignQueried ? '暂无授课记录' : '输入教师姓名后查询授课安排')];
        return [
          for (final row in _assignRows)
            _resultCard(
              dark,
              title: row.courseName,
              details: [
                '${row.teacher} · ${row.term} · ${row.credit}学分',
                '教学班：${row.teachingClassName}',
                if (row.mergedClasses.isNotEmpty) '合并班级：${row.mergedClasses}',
                '${row.courseNature} · ${row.examType} · ${row.elective}',
                '周次：${row.weekRange} · ${row.weekCount}周 · 周学时：${row.weeklyHours}',
                '学时分配：上课 ${row.lectureHours} · 实验 ${row.labHours} · 上机 ${row.computerHours} · 其他 ${row.otherHours}',
              ],
            ),
        ];
      case kJwxtToolClassTask:
        return _scheduleResult(dark);

      default:
        return _workbookResult(dark);
    }
  }

  List<Widget> _scheduleResult(bool dark) {
    if (_scheduleEntries.isEmpty) {
      return [
        Text(
          widget.kind == kJwxtToolClassTask ? '选择班级后查询课表' : '选择教师后查询课表',
          style: TextStyle(color: EcjtuColors.mutedFor(context)),
        ),
      ];
    }
    final records = <ScheduleRecord>[];
    for (final entry in _scheduleEntries) {
      final periods = TeachingSections.parse(entry.period);
      final block = <String>[];
      for (final line in entry.lines) {
        block.add(line);
        final timing = RegExp(
          r'^([\d,，、\-单双周 ]+?)\s+(\d+(?:\s*[,，、－—-]\s*\d+)*)(?:节)?$',
        ).firstMatch(line);
        if (timing == null) continue;
        final parsed = TeachingSections.parse(timing[2]!);
        final sections = parsed.start > 0 ? parsed : periods;
        final locationLine =
            block.where((value) => value.contains('@')).firstOrNull ?? '';
        final location = locationLine.split('@');
        records.add(
          ScheduleRecord(
            term: widget.kind == kJwxtToolClassTask
                ? _loadedClassTerm ?? ''
                : _scheduleTerm ?? '',
            weekday: entry.weekday,
            sectionStart: sections.start,
            sectionEnd: sections.end,
            courseName: block.first,
            teacher: location.length > 1 && location.first.trim().isNotEmpty
                ? location.first.trim()
                : widget.kind == kJwxtToolClassTask
                ? ''
                : _scheduleTeacherName,
            smallClass: block.length > 3 ? block[1] : '',
            classroom: location.length > 1 ? location.last.trim() : '',
            weekRange: timing[1]!.trim(),
          ),
        );
        block.clear();
      }
    }
    return [
      ScheduleViewModeControl(
        showFullSchedule: _fullSchedule,
        onChanged: (value) => _update(() => _fullSchedule = value),
      ),
      const SizedBox(height: 10),
      if (!_fullSchedule) ...[
        WeekdaySegmentedControl(
          selectedDay: _scheduleDay,
          onChanged: (value) => _update(() => _scheduleDay = value),
        ),
        const SizedBox(height: 10),
      ],
      ScheduleView(
        records: records,
        term: widget.kind == kJwxtToolClassTask
            ? _loadedClassTerm
            : _scheduleTerm,
        onViewDetails: widget.kind == kJwxtToolClassTask
            ? _showClassDetails
            : null,
        week: null,
        day: _scheduleDay,
        onDayStep: (step) => _update(() => _scheduleDay = (_scheduleDay + step) % 7),
        showHours: false,
        showCredit: false,
        showSmallClass: true,
        compactOverride: !_fullSchedule,
      ),
    ];
  }

  Future<void> _showClassDetails(ScheduleRecord record) async {
    await showDialog<void>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      builder: (context) => ClassScheduleDetailsDialog(
        title: '${record.courseName} · ${record.sectionLabel}节',
        details: _classTaskClient.loadDetails(
          studentId: widget.studentId,
          term: record.term,
          classId: _loadedClassId!,
          weekday: record.weekday,
          start: record.sectionStart,
        ),
        cardBuilder: (item) => _resultCard(
          Theme.of(context).brightness == Brightness.dark,
          title: '${item['studentName'] ?? ''} · ${item['studentID'] ?? ''}',
          details: [
            '${item['course'] ?? ''} · ${item['courseRequire'] ?? ''}',
            '${item['teacherName'] ?? ''} · ${item['classRoom'] ?? ''}',
            '${item['weekSpan'] ?? ''}周 · ${item['classSpan'] ?? ''}节 · ${item['parity'] ?? ''}',
            '${item['xzbClassName'] ?? ''} · ${item['studyFlagCaption'] ?? ''}',
          ],
        ),
      ),
    );
  }

  Widget _resultCard(
    bool dark, {
    required String title,
    required List<String> details,
  }) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: EcjtuColors.surfaceFrom(
        context,
        dark ? EcjtuColors.darkSegmentedSurface : Colors.white,
      ),
      border: Border.all(color: EcjtuColors.borderFor(context)),
      borderRadius: BorderRadius.circular(7),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        for (final detail in details)
          Text(
            detail,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium!.copyWith(fontSize: 14, height: 1.5),
          ),
      ],
    ),
  );

  List<Widget> _workbookResult(bool dark) {
    if (_workbooks.isEmpty && !_workbookLoading) {
      return [
        Text(
          _workbookError ?? '暂无学生手册',
          style: TextStyle(color: EcjtuColors.mutedFor(context)),
        ),
      ];
    }
    return [
      for (final item in _workbooks)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: EcjtuColors.surfaceFrom(
                context,
                dark ? EcjtuColors.darkSegmentedSurface : Colors.white,
              ),
              border: Border.all(color: EcjtuColors.borderFor(context)),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    style: TextStyle(
                      fontSize: EcjtuMetrics.fontBodyFor(
                        MediaQuery.sizeOf(context),
                      ),
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
                SizedBox(
                  width: 64,
                  child: ArrangementActionButton(
                    onPressed: () => _downloadWorkbook(item),
                    label: '下载',
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}
