import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';

import '../../data/app_models.dart' show AuthMode;
import '../../data/demo_accounts.dart';
import '../../data/mobile_application_model.dart';
import '../../theme/ecjtu_theme.dart' show EcjtuMetrics;
import '../../widgets/ecjtu_mobile_insets.dart';
import '../settings/settings_models.dart' show NoticePageMode;
import '../arrangement/local_evaluation.dart';
import '../arrangement/jwxt_evaluation_page.dart';
import '../arrangement/local_arrangement.dart';
import '../physics/local_physics.dart';
import 'workbench_enhancements_page.dart';
import 'workbench_enhancement_models.dart';
import 'workbench_applications.dart';
import 'workbench_browser.dart';
import 'notices_calendar_models.dart';
import 'notices_calendar_page.dart';
import 'smart_work_models.dart';
import 'smart_work_notifications.dart';
import 'smart_work_page.dart';
import 'workbench_page.dart';
import 'workbench_search_catalog.dart';
import 'workbench_search_models.dart';
import 'workbench_search_page.dart';

export 'workbench_search_models.dart';
export '../settings/settings_models.dart' show NoticePageMode;
export 'notices_calendar_page.dart'
    show NoticesCalendarPage, NoticesCalendarPageState;
export 'smart_work_page.dart'
    show SmartWorkPage, SmartWorkPageState, SmartWorkPageView;
export 'workbench_page.dart' show WorkbenchDestination, WorkbenchPage;

class LocalWorkbench extends StatefulWidget {
  const LocalWorkbench({
    super.key,
    this.index = 1,
    this.page = '工作台',
    required this.onBack,
    required this.onOpen,
    this.visible = true,
    this.pageMode = NoticePageMode.scroll,
    this.initialNoticeId,
    this.onInitialNoticeConsumed,
    this.onReturnToCalendar,
    this.onSmartWorkChanged,
    this.adaptiveMobileNavigation = false,
    this.applications = const [],
    this.onApplication,
  });

  final int index;
  final String page;
  final VoidCallback onBack;
  final ValueChanged<String> onOpen;
  final bool visible, adaptiveMobileNavigation;
  final NoticePageMode pageMode;
  final String? initialNoticeId;
  final VoidCallback? onInitialNoticeConsumed;
  final VoidCallback? onReturnToCalendar;
  final ValueChanged<SmartWorkPageView>? onSmartWorkChanged;
  final List<MobileApplication> applications;
  final ValueChanged<MobileApplication>? onApplication;

  @override
  State<LocalWorkbench> createState() => LocalWorkbenchState();
}

class LocalWorkbenchState extends State<LocalWorkbench> {
  late LocalWorkbenchData _data = LocalWorkbenchData(widget.index);
  final _smart = GlobalKey<SmartWorkPageState>();
  final _notices = GlobalKey<NoticesCalendarPageState>();
  var _physics = GlobalKey<LocalPhysicsState>();
  var _plugins = GlobalKey<EnhancementsPageState>();
  var _browser = GlobalKey<WorkbenchBrowserState>();
  WorkbenchSearchEntry? _selection;
  (String, String)? _appRoute;
  void _returnFromPage() {
    final route = _appRoute;
    if (route != null && route.$2 == widget.page) {
      _appRoute = null;
      widget.onOpen(route.$1);
    } else {
      widget.onBack();
    }
  }

  @override
  void didUpdateWidget(covariant LocalWorkbench oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _data = LocalWorkbenchData(widget.index);
      _physics = GlobalKey<LocalPhysicsState>();
      _plugins = GlobalKey<EnhancementsPageState>();
      _browser = GlobalKey<WorkbenchBrowserState>();
      _appRoute = null;
    }
    if (oldWidget.page != widget.page || oldWidget.index != widget.index) {
      _selection = null;
      if (_appRoute?.$2 != widget.page) _appRoute = null;
    }
  }

  void back() {
    final notices = _notices.currentState;
    final smart = _smart.currentState;
    if (_physics.currentState case final state?) {
      state.back();
    } else if (_plugins.currentState case final state?) {
      state.back();
    } else if (_browser.currentState case final state?) {
      state.back();
    } else if (notices != null) {
      notices.back();
    } else if (smart != null) {
      smart.back();
    } else {
      _returnFromPage();
    }
  }

  void _openDestination(WorkbenchDestination value) =>
      widget.onOpen(switch (value) {
        WorkbenchDestination.smartWork => '智慧学工',
        WorkbenchDestination.physics => '物理实验',
        WorkbenchDestination.enhancements => '增强插件',
        WorkbenchDestination.mobileApplications => '移动应用',
        WorkbenchDestination.campusApplications => '交大应用',
        WorkbenchDestination.noticesAndCalendar => '通知',
      });

  static const _views = {
    '智慧学工': SmartWorkPageView.module,
    '学工服务': SmartWorkPageView.serviceMenu,
    '学工信息': SmartWorkPageView.menu,
    '学工通知': SmartWorkPageView.notifications,
    '学籍信息': SmartWorkPageView.profile,
    '家庭信息': SmartWorkPageView.family,
    '宿舍成员': SmartWorkPageView.dormitory,
    '学籍异动': SmartWorkPageView.changes,
    '体测成绩': SmartWorkPageView.sport,
    '我的奖学金': SmartWorkPageView.scholarships,
    '综测信息': SmartWorkPageView.evaluation,
    '入学登记表': SmartWorkPageView.enrollment,
  };

  void openResult(WorkbenchSearchEntry entry) {
    switch (entry.kind) {
      case WorkbenchSearchKind.smartWorkPersonal:
      case WorkbenchSearchKind.smartWorkGeneric:
      case WorkbenchSearchKind.smartWorkUrl:
        FocusScope.of(context).unfocus();
        if (const ['搜索', '工作台搜索', '搜索工作台'].contains(widget.page)) {
          setState(() => _selection = entry);
        } else {
          widget.onOpen(entry.title);
        }
      case WorkbenchSearchKind.mobileApplication:
        final app = entry.application;
        if (app != null) {
          _openApplication(app);
        } else {
          widget.onOpen('移动应用');
        }
      case WorkbenchSearchKind.root:
      case WorkbenchSearchKind.enhancement:
        widget.onOpen(
          entry.root == WorkbenchSearchRoot.noticesAndCalendar
              ? '通知'
              : entry.title,
        );
    }
  }

  void _openApplication(MobileApplication app) {
    if (LocalWorkbenchData.targets.contains(app.name)) {
      if (const {'移动应用', '校园应用', '交大应用'}.contains(widget.page)) {
        _appRoute = (widget.page, app.name);
      }
      widget.onOpen(app.name);
    } else if (app.launch.url.scheme == 'demo') {
      widget.onApplication?.call(app);
    }
  }

  Widget _personal(String title, VoidCallback onBack) {
    final initial = _views[title] ?? SmartWorkPageView.generic;
    final menu = _data.snapshot.menuItems
        .where((item) => item.name == title)
        .firstOrNull;
    return SmartWorkPage(
      key: _smart,
      studentId: _data.studentId,
      initialView: initial,
      initialGeneric: initial == SmartWorkPageView.generic
          ? SmartWorkGenericTarget(
              name: title,
              url: _selection?.url ?? menu?.url ?? '',
            )
          : null,
      readCached: _data.readCached,
      loadPersonal: _data.loadPersonal,
      loadGeneric: _data.loadGeneric,
      loadServiceMenu: () async => _data.snapshot.serviceMenu,
      loadPersonalMenu: () async => _data.snapshot.menuItems,
      loadUnreadCount: _data.unreadCount,
      loadNotificationGroups: _data.notificationGroups,
      loadNotificationPage: _data.notificationPage,
      markNotificationGroupRead: _data.markRead,
      onDownloadEnrollment: _data.enrollment,
      adaptiveMobileNavigation: widget.adaptiveMobileNavigation,
      onNavigationChanged: widget.onSmartWorkChanged,
      onBack: onBack,
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = _page();
    if (!EcjtuMetrics.phoneLayout(context)) return child;
    final padding = EcjtuMetrics.columnForContext(
      context,
      MediaQuery.sizeOf(context),
    ).bottomPadding;
    final inherited = EcjtuMobileInsets.bottomOf(context);
    return EcjtuMobileInsets(
      bottom: inherited + padding < 90 ? 90 - padding : inherited,
      child: child,
    );
  }

  Widget _page() {
    switch (widget.page) {
      case '工作台':
        final desktop = Theme.of(context).platform == TargetPlatform.windows;
        return WorkbenchPage(
          visible: widget.visible,
          authMode: AuthMode.mobile,
          onOpen: _openDestination,
          onSearch: desktop ? () => widget.onOpen('工作台搜索') : null,
          onSchoolCalendar: desktop ? null : () => widget.onOpen('校历'),
          onBrowser: desktop ? () => widget.onOpen('浏览器') : null,
        );
      case '工作台搜索':
      case '搜索工作台':
      case '搜索':
        final selected = _selection;
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: selected != null,
              child: TickerMode(
                enabled: selected == null,
                child: WorkbenchSearchPage(
                  refreshRevision: Object.hash(
                    widget.index,
                    widget.applications,
                  ),
                  offline: true,
                  loadEntries: ({bool offline = true}) async =>
                      _data.searchEntries(
                        widget.onApplication == null
                            ? const []
                            : widget.applications,
                      ),
                  onOpen: openResult,
                  onBack: _returnFromPage,
                ),
              ),
            ),
            if (selected != null)
              _personal(
                selected.title,
                () => setState(() => _selection = null),
              ),
          ],
        );
      case '移动应用':
      case '校园应用':
      case '交大应用':
        final campus = widget.page != '移动应用';
        final apps = _data.directory(
          campus,
          widget.applications,
          widget.onApplication != null,
        );
        return MobileApplicationsPage(
          key: ValueKey((widget.index, campus)),
          campus: campus,
          offline: true,
          refreshRevision: Object.hash(
            widget.index,
            widget.applications,
            widget.onApplication != null,
          ),
          initialApplications: apps,
          loadApplications: ({bool offline = true}) async => apps,
          onOpen: _openApplication,
          onBack: _returnFromPage,
        );
      case '物理实验':
        return KeyedSubtree(
          key: ValueKey(widget.index),
          child: LocalPhysics(
            key: _physics,
            index: widget.index,
            onBack: _returnFromPage,
          ),
        );
      case '浏览器':
        return WorkbenchBrowser(
          key: _browser,
          index: widget.index,
          onBack: _returnFromPage,
        );
      case '增强插件':
      case '快速评教':
      case '快速请假':
        return EnhancementsPage(
          key: _plugins,
          onBack: _returnFromPage,
          initialView: switch (widget.page) {
            '快速评教' => EnhancementsPageView.teachingEvaluation,
            '快速请假' => EnhancementsPageView.leave,
            _ => EnhancementsPageView.menu,
          },
          adaptiveMobileNavigation:
              widget.adaptiveMobileNavigation && widget.page == '增强插件',
          loadTemplates: _data.templates,
          saveTemplates: _data.saveTemplates,
          teachingEvaluationBuilder: (back) => JwxtEvaluationPage(
            client: _data.evaluation,
            studentId: _data.studentId,
            offline: false,
            onBack: back,
            backTitle: '返回增强插件',
          ),
        );
      case '课程表':
      case '考试安排':
      case '成绩查询':
      case '实验安排':
        return LocalArrangement(
          accountIndex: widget.index,
          page: widget.page == '成绩查询'
              ? AcademicPage.scores
              : AcademicPage.arrangement,
          initialSection: switch (widget.page) {
            '考试安排' => ArrangementSection.exams,
            '实验安排' => ArrangementSection.experiments,
            _ => ArrangementSection.courses,
          },
          onAcademicBack: _returnFromPage,
          academicBackLabel: '返回应用',
        );
      case '通知与校历':
      case '通知':
      case '校历':
        return NoticesCalendarPage(
          key: _notices,
          visible: widget.visible,
          pageMode: widget.pageMode,
          studentId: _data.studentId,
          loadNotices: _data.notices,
          loadNoticeCategories: () async => DemoAccounts.noticeCategories,
          loadNoticeDetail: _data.detail,
          loadNoticeAsset: _data.attachment,
          loadSchoolCalendars: _data.schoolCalendars,
          loadSchoolCalendarFile: DemoAccounts.schoolCalendarFile,
          initialCalendarOpen: widget.page == '校历',
          initialNoticeId: widget.initialNoticeId,
          initialNoticeFromCalendar:
              widget.onReturnToCalendar != null &&
              widget.initialNoticeId != null,
          onInitialNoticeConsumed: widget.onInitialNoticeConsumed,
          onReturnToCalendar: widget.onReturnToCalendar,
          onBack: _returnFromPage,
        );
      default:
        final title = widget.page;
        final supported =
            _views.containsKey(title) ||
            DemoAccounts.personalNames.contains(title);
        if (supported) return _personal(title, _returnFromPage);
        return WorkbenchPage(
          visible: widget.visible,
          authMode: AuthMode.mobile,
          onOpen: _openDestination,
          onSearch: () => widget.onOpen('工作台搜索'),
          onSchoolCalendar: () => widget.onOpen('校历'),
          onBrowser: () => widget.onOpen('浏览器'),
          onCommunications: () => widget.onOpen('通讯'),
        );
    }
  }
}

class LocalWorkbenchData {
  LocalWorkbenchData(this.index) {
    RangeError.checkValueInInterval(index, 1, DemoAccounts.ids.length, 'index');
  }
  final int index;
  String get studentId => DemoAccounts.ids[index - 1];
  late final SmartWorkPersonalSnapshot snapshot = DemoAccounts.smartWork(index);
  static final _readByAccount = <int, Set<(int, int)>>{};
  Set<(int, int)> get _read => _readByAccount.putIfAbsent(index, () => {});

  late final evaluation = LocalEvaluation(
    studentId,
    DemoAccounts.arrangement(index).registrations,
  );
  static final _templates = <int, List<QuickLeaveTemplate>>{};
  Future<List<QuickLeaveTemplate>> templates() async =>
      _templates[index] ?? const [];
  Future<void> saveTemplates(List<QuickLeaveTemplate> items) async {
    _templates[index] = List.unmodifiable(items);
  }

  static const _mobile = {
    '课程表': 'study',
    '考试安排': 'study',
    '成绩查询': 'study',
    '校历': 'life',
    '通知': 'office',
    '浏览器': 'other',
  };
  static const _campus = {
    '实验安排': 'study',
    '快速评教': 'study',
    '学籍信息': 'office',
    '体测成绩': 'study',
    '我的奖学金': 'office',
    '快速请假': 'office',
    '学工通知': 'office',
  };
  static final targets = {..._mobile.keys, ..._campus.keys};
  List<MobileApplication> directory(
    bool campus,
    List<MobileApplication> supplied,
    bool allowExtra,
  ) {
    final entries = campus ? _campus : _mobile;
    final apps = <String, MobileApplication>{
      for (final row in entries.entries)
        row.key: MobileApplication.fromJson({
          'id': row.key,
          'name': row.key,
          'category': row.value,
          'url': 'demo:application/${Uri.encodeComponent(row.key)}',
        }),
      if (!campus)
        for (final app in supplied)
          if (app.launch.url.scheme == 'demo' &&
              (allowExtra || targets.contains(app.name)))
            app.name: app,
    };
    return apps.values.toList(growable: false);
  }

  Future<SmartWorkPersonalSnapshot> readCached() async => snapshot;
  Future<SmartWorkPersonalLoadResult> loadPersonal({
    bool refresh = false,
    bool force = false,
  }) async => SmartWorkPersonalLoadResult(snapshot: snapshot);
  Future<SmartWorkGenericRecords> loadGeneric({
    required String name,
    String url = '',
    String source = '',
  }) async =>
      DemoAccounts.genericRecords(index, name, url: url, source: source);

  Future<List<SmartWorkNotificationGroup>> notificationGroups() async {
    final groups = <SmartWorkNotificationGroup>[];
    for (final module in SmartWorkNotificationGroup.standardModules) {
      final items = DemoAccounts.notifications(module);
      groups.add(
        SmartWorkNotificationGroup(
          modular: module,
          sendUid: 0,
          latest: items.firstOrNull?.content ?? '',
          unreadCount: _read.contains((module, 0)) ? 0 : items.length,
        ),
      );
    }
    return groups;
  }

  Future<int> unreadCount() async => (await notificationGroups()).fold<int>(
    0,
    (sum, g) => sum + g.unreadCount,
  );

  Future<SmartWorkNotificationPageResult> notificationPage({
    required int modular,
    required int sendUid,
    required int page,
    required int total,
  }) async {
    const pageSize = 20;
    final items = DemoAccounts.notifications(modular);
    return SmartWorkNotificationPageResult(
      items: items
          .skip((page - 1) * pageSize)
          .take(pageSize)
          .toList(growable: false),
      total: items.length,
    );
  }

  Future<void> markRead({required int modular, required int sendUid}) async {
    _read.add((modular, sendUid));
  }

  List<WorkbenchSearchEntry> searchEntries(List<MobileApplication> apps) {
    final seen = <String>{};
    return [
      ...WorkbenchSearchCatalog.roots(noticesAvailable: true),
      ...WorkbenchSearchCatalog.enhancements,
      ...snapshot.serviceMenu.map(WorkbenchSearchCatalog.service),
      ...snapshot.menuItems.map(WorkbenchSearchCatalog.personal),
      ...WorkbenchSearchCatalog.personalSections,
      ...directory(false, apps, true).map(WorkbenchSearchCatalog.mobile),
      ...directory(true, const [], false)
          .where(
            (app) =>
                !DemoAccounts.personalNames.contains(app.name) &&
                !app.name.startsWith('快速'),
          )
          .map(WorkbenchSearchCatalog.mobile),
    ].where((item) => seen.add(item.deduplicationKey)).toList(growable: false);
  }

  Future<NoticePage> notices({
    bool force = false,
    int page = 1,
    String keyword = '',
    String category = '',
  }) async => DemoAccounts.notices(
    index,
    page: page,
    keyword: keyword,
    category: category,
  );

  Future<NoticeDetail> detail(String id) async =>
      DemoAccounts.noticeDetail(index, id);

  Future<SchoolCalendarCatalog> schoolCalendars({
    bool force = false,
    String year = '',
  }) async => DemoAccounts.schoolCalendars(year: year);

  Future<Uint8List> attachment(Uri uri) async {
    if (uri.isScheme('data')) return UriData.fromUri(uri).contentAsBytes();
    for (final entry in DemoAccounts.schoolCalendars().entries) {
      if (uri == entry.fileUrl) {
        return (await DemoAccounts.schoolCalendarFile(
          entry.academicYear,
        )).bytes;
      }
    }
    throw const FormatException('附件不存在');
  }

  Future<({String fileName, Uint8List bytes})> enrollment() async {
    final person = snapshot.studentProfile;
    if (person == null) throw const FormatException('暂无学籍信息');
    final fields = {
      '姓名': person.name,
      '学号': person.studentId,
      '性别': person.sex,
      '民族': person.nation,
      '出生日期': person.birthday,
      '籍贯': person.nativePlace,
      '学籍状态': person.enrollmentStatus,
      '录取类型': person.admissionType,
      '培养层次': person.educationLevel,
      '学制': person.studyYears,
      '入学情况': person.enrollmentNote,
    };
    const ns = 'http://schemas.openxmlformats.org';
    String paragraph(String value, {bool title = false}) {
      final text = const HtmlEscape(HtmlEscapeMode.element).convert(value);
      return '<w:p><w:pPr><w:spacing w:after="160"/>'
          '${title ? '<w:jc w:val="center"/>' : ''}</w:pPr>'
          '<w:r><w:rPr><w:sz w:val="${title ? 36 : 24}"/></w:rPr>'
          '<w:t xml:space="preserve">$text</w:t></w:r></w:p>';
    }

    final body = StringBuffer(paragraph('入学登记表', title: true));
    for (final e in fields.entries) {
      if (e.value.isNotEmpty) body.write(paragraph('${e.key}　　${e.value}'));
    }
    final archive = Archive()
      ..addFile(
        ArchiveFile.string(
          '[Content_Types].xml',
          '<Types xmlns="$ns/package/2006/content-types">'
              '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
              '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
              '</Types>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          '_rels/.rels',
          '<Relationships xmlns="$ns/package/2006/relationships">'
              '<Relationship Id="rId1" Type="$ns/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
              '</Relationships>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'word/document.xml',
          '<w:document xmlns:w="$ns/wordprocessingml/2006/main">'
              '<w:body>$body<w:sectPr/></w:body></w:document>',
        ),
      );
    return (fileName: '入学登记表.docx', bytes: ZipEncoder().encodeBytes(archive));
  }
}
