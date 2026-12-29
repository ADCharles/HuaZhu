import '../features/workbench/workbench_search_models.dart';
import 'remote_features.dart';
import 'remote_feature_policy.dart' show featureGroups;

abstract final class BusinessAccess {
  static bool allows(RemoteFeature feature) =>
      RemoteFeatures.current.allows(feature);
  static bool get home => allows(RemoteFeature.calendar);
  static bool get browser => allows(RemoteFeature.browser);
  static bool get diary => allows(RemoteFeature.diary);
  static bool get messages => allows(RemoteFeature.communications);
  static bool get mail => allows(RemoteFeature.mail);
  static bool get contacts => allows(RemoteFeature.contacts);
  static bool get chat => allows(RemoteFeature.chatMessages);
  static bool get send => allows(RemoteFeature.sendMessages);

  static RemoteFeature academicSection(String name) => switch (name) {
    'exams' => RemoteFeature.exams,
    'retakes' => RemoteFeature.retakes,
    'experiments' => RemoteFeature.experiments,
    _ => RemoteFeature.schedule,
  };
  static RemoteFeature tool(int view) => switch (view) {
    1 => RemoteFeature.curriculum,
    2 => RemoteFeature.classrooms,
    3 => RemoteFeature.credits,
    4 => RemoteFeature.smallClasses,
    5 => RemoteFeature.teacherSchedule,
    6 => RemoteFeature.teacherAssignments,
    7 => RemoteFeature.classSchedule,
    8 => RemoteFeature.studentWorkbook,
    9 => RemoteFeature.teachingEvaluation,
    _ => RemoteFeature.academicTools,
  };

  static RemoteFeature? workbenchPage(
    String page, {
    required bool schoolCalendar,
    required String smart,
    required String enhancement,
  }) => switch (page) {
    'physics' => RemoteFeature.physics,
    'mobile-applications' => RemoteFeature.mobileApplications,
    'campus-applications' => RemoteFeature.campusApplications,
    'notices-calendar' =>
      schoolCalendar ? RemoteFeature.schoolCalendar : RemoteFeature.notices,
    'smart-work' => switch (smart) {
      'module' => RemoteFeature.smartWork,
      'serviceMenu' => RemoteFeature.smartWorkServices,
      'notifications' => RemoteFeature.smartWorkNotifications,
      _ => RemoteFeature.smartWorkInfo,
    },
    'enhancements' => switch (enhancement) {
      'leave' => RemoteFeature.quickLeave,
      'teachingEvaluation' => RemoteFeature.teachingEvaluation,
      'electricity' => RemoteFeature.electricity,
      'campusNetwork' => RemoteFeature.campusNetwork,
      _ => RemoteFeature.enhancements,
    },
    _ => null,
  };
  static bool get notices => allows(RemoteFeature.notices);
  static bool get calendar => allows(RemoteFeature.schoolCalendar);
  static bool get services => allows(RemoteFeature.smartWorkServices);
  static bool get info => allows(RemoteFeature.smartWorkInfo);
  static bool get notifications => allows(RemoteFeature.smartWorkNotifications);
  static bool get mobile => allows(RemoteFeature.mobileApplications);
  static bool get campus => allows(RemoteFeature.campusApplications);
  static bool get physics => allows(RemoteFeature.physics);
  static bool get smartWork => services || info || notifications;
  static bool get enhancements =>
      featureGroups[RemoteFeature.enhancements]!.any(allows);

  static bool destination(String name) => switch (name) {
    'noticesAndCalendar' => notices || calendar,
    'smartWork' => smartWork,
    'enhancements' => enhancements,
    'physics' => physics,
    'mobileApplications' => mobile,
    'campusApplications' => campus,
    _ => false,
  };

  static bool smartView(String name) => switch (name) {
    'module' => smartWork,
    'serviceMenu' => services,
    'notifications' => notifications,
    _ => info,
  };

  static bool plugin(String name) {
    final feature = pluginFeature(name);
    return name == 'menu' ? enhancements : feature != null && allows(feature);
  }

  static RemoteFeature? pluginFeature(String name) => switch (name) {
    '快速请假' || 'leave' => RemoteFeature.quickLeave,
    '快速评教' || 'teachingEvaluation' => RemoteFeature.teachingEvaluation,
    '快速辅导员评价' => RemoteFeature.counselorEvaluation,
    '快速学生互评' => RemoteFeature.mutualEvaluation,
    '电费充值' || 'electricity' => RemoteFeature.electricity,
    '校园网登录' || 'campusNetwork' => RemoteFeature.campusNetwork,
    '学习通网页版' => RemoteFeature.onlineLearning,
    _ => null,
  };

  static bool entry(WorkbenchSearchEntry entry) => switch (entry.kind) {
    WorkbenchSearchKind.root => destination(entry.root?.name ?? ''),
    WorkbenchSearchKind.smartWorkUrl => services,
    WorkbenchSearchKind.smartWorkPersonal ||
    WorkbenchSearchKind.smartWorkGeneric => info,
    WorkbenchSearchKind.mobileApplication => mobile,
    WorkbenchSearchKind.enhancement => plugin(entry.title),
  };

  static bool link(String kind, String id) => switch (kind) {
    'notice' => notices,
    'mobile' || 'mobileApplication' => mobile,
    'campus' => campus,
    'smartWorkUrl' => services,
    'smartWorkGeneric' || 'smartWorkPersonal' => info,
    'enhancement' => plugin(id),
    'root' => switch (id) {
      '智慧学工' => smartWork,
      '物理实验' => physics,
      '增强插件' => enhancements,
      '通知与校历' => notices || calendar,
      _ => true,
    },
    _ => true,
  };

  static bool data(String source) =>
      allows(RemoteFeature.aiData) &&
      switch (source) {
        'calendar' => home,
        'diary' => diary,
        'scores' => allows(RemoteFeature.scores),
        'schedule' ||
        'schedule_range' ||
        'exams' ||
        'retakes' ||
        'experiments' => allows(academicSection(source)),
        'academic_tools' => allows(RemoteFeature.academicTools),
        'curriculum' => allows(RemoteFeature.curriculum),
        'classrooms' => allows(RemoteFeature.classrooms),
        'messages' => mail,
        'contacts' => contacts,
        'chat' => chat,
        'browser' => browser,
        'notices' || 'notice_detail' => notices,
        'school_calendar' => calendar,
        'smart_work' => info || services,
        'apps' => mobile,
        'electricity' => plugin('electricity'),
        'leave_draft' => plugin('leave'),
        _ => true,
      };

  static bool action(String id) {
    if (!allows(RemoteFeature.aiActions)) return false;
    final group = id.split('.').first;
    return switch (group) {
      'calendar' => home,
      'diary' => diary,
      'messages' => id == 'messages.compose' ? mail && send : messages,
      'contacts' => contacts,
      'chat' => id == 'chat.prepare' ? chat && send : chat,
      'browser' => browser,
      'schedule' ||
      'exams' ||
      'retakes' ||
      'experiments' => allows(academicSection(group)),
      'classrooms' => allows(RemoteFeature.classrooms),
      'curriculum' => allows(RemoteFeature.curriculum),
      'scores' => allows(RemoteFeature.scores),
      'class_task' => allows(RemoteFeature.classSchedule),
      'teacher_schedule' => allows(RemoteFeature.teacherSchedule),
      'teacher_assign' => allows(RemoteFeature.teacherAssignments),
      'school_calendar' => calendar,
      'notices' => id == 'notices.school_calendar' ? calendar : notices,
      'smart_work' => switch (id) {
        'smart_work.open' => smartWork,
        'smart_work.notifications' => notifications,
        'smart_work.service' ||
        'smart_work.servicemenu' ||
        'smart_work.leave' => services,
        _ => info,
      },
      'leave' => plugin('leave'),
      'electricity' => plugin('electricity'),
      'physics' => physics,
      'campus_apps' => campus,
      'mobile_apps' => mobile,
      'enhancements' => switch (id) {
        'enhancements.leave' => plugin('leave'),
        'enhancements.teachingevaluation' => plugin('teachingEvaluation'),
        'enhancements.electricity' => plugin('electricity'),
        'enhancements.campusnetwork' => plugin('campusNetwork'),
        'enhancements.mutual_evaluation' => allows(
          RemoteFeature.mutualEvaluation,
        ),
        'enhancements.online_learning' => allows(RemoteFeature.onlineLearning),
        _ => enhancements,
      },
      _ => true,
    };
  }
}
