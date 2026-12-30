import 'remote_notice_audience.dart';

enum RemoteFeature {
  calendar('日历'),
  diary('日记'),
  customCalendar('自定义日历'),
  academic('教务'),
  schedule('课程表'),
  exams('考试安排'),
  retakes('补考安排'),
  experiments('实验安排'),
  scores('成绩查询'),
  academicTools('教务工具'),
  curriculum('培养方案'),
  classrooms('空教室查询'),
  credits('学分统计'),
  smallClasses('小班序号查询'),
  teacherSchedule('教师课表'),
  teacherAssignments('教师授课情况'),
  classSchedule('班级课表'),
  studentWorkbook('学生手册'),
  teachingEvaluation('快速评教'),
  communications('通讯'),
  mail('站内信'),
  contacts('通讯录'),
  chatMessages('聊天'),
  sendMessages('发送消息'),
  browser('浏览器'),
  aiDesktop('电脑操作'),
  aiActions('应用操作'),
  aiData('数据查询'),
  scorePlanning('绩点规划'),
  scoreExport('成绩导出'),
  smartWork('智慧学工'),
  smartWorkInfo('学工信息'),
  smartWorkServices('学工服务'),
  smartWorkNotifications('学工通知'),
  notices('通知'),
  schoolCalendar('校历'),
  physics('物理实验'),
  mobileApplications('移动应用'),
  campusApplications('交大应用'),
  enhancements('增强插件'),
  quickLeave('快速请假'),
  counselorEvaluation('辅导员评价'),
  mutualEvaluation('学生互评'),
  electricity('电费充值'),
  campusNetwork('校园网登录'),
  onlineLearning('学习通网页版'),
  noticePdf('导出 PDF'),
  noticeAttachments('附件下载'),
  noticePreview('通知预览'),
  ai('AI 助手'),
  aiChat('AI 对话'),
  aiAgent('Agent'),
  aiConnection('AI 连接'),
  aiTools('AI 工具'),
  aiBrowser('AI 网页操作'),
  automaticUpdates('自动更新'),
  aiAppImages('AI 读取应用图片');

  const RemoteFeature(this.label);
  final String label;
}

enum ServiceState {
  info('提示'),
  degraded('服务波动'),
  maintenance('维护中'),
  outage('暂不可用'),
  recovered('已恢复');

  const ServiceState(this.label);
  final String label;
  bool get blocking => this == maintenance || this == outage;
}

typedef ServiceNotice = ({ServiceState state, String message});

const featureGroups = <RemoteFeature, Set<RemoteFeature>>{
  RemoteFeature.ai: {RemoteFeature.aiChat, RemoteFeature.aiTools},
  RemoteFeature.aiChat: {RemoteFeature.aiAgent},
  RemoteFeature.aiTools: {
    RemoteFeature.aiAgent,
    RemoteFeature.aiConnection,
    RemoteFeature.aiBrowser,
    RemoteFeature.aiDesktop,
    RemoteFeature.aiActions,
    RemoteFeature.aiData,
    RemoteFeature.aiAppImages,
  },
  RemoteFeature.calendar: {RemoteFeature.diary, RemoteFeature.customCalendar},
  RemoteFeature.academic: {
    RemoteFeature.schedule,
    RemoteFeature.exams,
    RemoteFeature.retakes,
    RemoteFeature.experiments,
    RemoteFeature.scores,
    RemoteFeature.academicTools,
  },
  RemoteFeature.academicTools: {
    RemoteFeature.curriculum,
    RemoteFeature.classrooms,
    RemoteFeature.credits,
    RemoteFeature.smallClasses,
    RemoteFeature.teacherSchedule,
    RemoteFeature.teacherAssignments,
    RemoteFeature.classSchedule,
    RemoteFeature.studentWorkbook,
    RemoteFeature.teachingEvaluation,
  },
  RemoteFeature.communications: {
    RemoteFeature.mail,
    RemoteFeature.contacts,
    RemoteFeature.chatMessages,
    RemoteFeature.sendMessages,
  },
  RemoteFeature.browser: {RemoteFeature.aiBrowser},
  RemoteFeature.scores: {
    RemoteFeature.scorePlanning,
    RemoteFeature.scoreExport,
  },
  RemoteFeature.smartWork: {
    RemoteFeature.smartWorkServices,
    RemoteFeature.smartWorkInfo,
    RemoteFeature.smartWorkNotifications,
  },
  RemoteFeature.enhancements: {
    RemoteFeature.quickLeave,
    RemoteFeature.teachingEvaluation,
    RemoteFeature.counselorEvaluation,
    RemoteFeature.mutualEvaluation,
    RemoteFeature.electricity,
    RemoteFeature.campusNetwork,
    RemoteFeature.onlineLearning,
  },
  RemoteFeature.notices: {
    RemoteFeature.noticePreview,
    RemoteFeature.noticePdf,
    RemoteFeature.noticeAttachments,
  },
};

class RemoteFeaturePolicy {
  RemoteFeaturePolicy._(this.revision, this._rules);
  final int revision;
  final List<_Rule> _rules;

  factory RemoteFeaturePolicy.parse(Object? json) {
    if (json is! Map<String, dynamic> ||
        json.keys.any((k) => !const {'revision', 'rules'}.contains(k)) ||
        json['revision'] is! int ||
        (json['revision'] as int) < 1 ||
        (json['revision'] as int) > 9007199254740991 ||
        json['rules'] is! List ||
        (json['rules'] as List).length > 256) {
      throw const FormatException('Invalid featurePolicy');
    }
    final rules = <_Rule>[];
    final promptIds = <String>{};
    var total = 0;
    for (final raw in json['rules'] as List) {
      final rule = _Rule.parse(raw);
      if (rule.instruction case final text?) {
        total += text.length;
        if (!promptIds.add(raw['promptId'] as String) || total > 4096) {
          throw const FormatException(
            'Duplicate or excessive assistant guidance',
          );
        }
      }
      rules.add(rule);
    }
    return RemoteFeaturePolicy._(json['revision'] as int, rules);
  }

  ({
    Set<RemoteFeature> disabled,
    DateTime? next,
    Map<RemoteFeature, String> messages,
    Map<String, String> prompts,
    Map<RemoteFeature, ServiceNotice> statuses,
    Map<RemoteFeature, String> notes,
  })
  evaluate(RemoteNoticeContext context, DateTime now) {
    final disabled = <RemoteFeature>{};
    DateTime? next;
    final messages = <RemoteFeature, String>{};
    final prompts = <String, List<String>>{};
    final statuses = <RemoteFeature, ServiceNotice>{};
    final notes = <RemoteFeature, String>{};
    for (final rule in _rules) {
      if (!now.isBefore(rule.end)) continue;
      if (rule.audience != null &&
          !RemoteNoticeAudience.matches(rule.audience, context)) {
        continue;
      }
      final waiting = rule.start != null && now.isBefore(rule.start!);
      final boundary = waiting ? rule.start! : rule.end;
      if (next == null || boundary.isBefore(next)) next = boundary;
      if (waiting) continue;
      if (rule.instruction case final instruction?) {
        for (final mode in rule.modes) {
          (prompts[mode] ??= []).add(instruction);
        }
        continue;
      }
      if (rule.state case final state?) {
        for (final f in rule.targets) {
          if (state == ServiceState.info) {
            notes[f] = rule.message!;
          } else {
            statuses[f] = (state: state, message: rule.message!);
          }
        }
        continue;
      }
      disabled.addAll(rule.targets);
      if (rule.message case final message?) {
        for (final f in rule.targets) {
          messages[f] = message;
        }
      }
    }
    for (final entry in statuses.entries) {
      if (entry.value.state.blocking) {
        disabled.add(entry.key);
        messages.putIfAbsent(entry.key, () => entry.value.message);
      }
    }
    // Resolve each parent first. A child-specific note wins, but cannot reopen a paused parent.
    final visited = <RemoteFeature>{};
    void propagate(RemoteFeature parent) {
      if (!visited.add(parent)) return;
      for (final ancestor in featureGroups.entries) {
        if (ancestor.value.contains(parent)) propagate(ancestor.key);
      }
      for (final child in featureGroups[parent] ?? const <RemoteFeature>{}) {
        if (notes[parent] case final text?)
          notes.putIfAbsent(child, () => text);
        if (disabled.contains(parent)) {
          if (disabled.add(child)) statuses.remove(child);
          if (messages[parent] case final reason?)
            messages.putIfAbsent(child, () => reason);
        }
        if (statuses[parent] case final notice?) {
          if (!disabled.contains(child) || notice.state.blocking) {
            statuses.putIfAbsent(child, () => notice);
          }
        }
      }
    }

    for (final parent in featureGroups.keys) {
      propagate(parent);
    }
    return (
      disabled: Set<RemoteFeature>.unmodifiable(disabled),
      next: next,
      messages: Map<RemoteFeature, String>.unmodifiable(messages),
      statuses: Map<RemoteFeature, ServiceNotice>.unmodifiable(statuses),
      notes: Map<RemoteFeature, String>.unmodifiable(notes),
      prompts: {
        for (final entry in prompts.entries) entry.key: entry.value.join('\n'),
      },
    );
  }
}

class _Rule {
  const _Rule(
    this.targets,
    this.state,
    this.start,
    this.end,
    this.audience,
    this.message,
    this.instruction,
    this.modes,
  );
  final String? message, instruction;
  final Set<String> modes;
  final Set<RemoteFeature> targets;
  final ServiceState? state;
  final DateTime? start;
  final DateTime end;
  final Object? audience;

  static DateTime _time(Object? raw) {
    if (raw is String &&
        RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$').hasMatch(raw)) {
      final value = DateTime.tryParse(raw);
      if (value != null &&
          value.toIso8601String().replaceFirst('.000Z', 'Z') == raw) {
        return value;
      }
    }
    throw const FormatException('Use UTC time YYYY-MM-DDTHH:MM:SSZ');
  }

  factory _Rule.parse(Object? raw) {
    if (raw is! Map<String, dynamic> ||
        raw.keys.any(
          (k) => !const {
            'disable',
            'targets',
            'status',
            'startsAt',
            'endsAt',
            'audience',
            'message',
            'instruction',
            'modes',
            'promptId',
          }.contains(k),
        )) {
      throw const FormatException('Invalid feature rule');
    }
    final prompt = raw.containsKey('instruction');
    final hasStatus = raw.containsKey('status');
    final state = ServiceState.values.asNameMap()[raw['status']];
    if (hasStatus != raw.containsKey('targets') ||
        (hasStatus &&
            (state == null ||
                prompt ||
                raw.containsKey('disable') ||
                !raw.containsKey('message')))) {
      throw const FormatException('Invalid service status');
    }
    final instruction = raw['instruction'];
    final message = raw['message'];
    final modes = raw['modes'];
    if (prompt) {
      if (raw.containsKey('disable') ||
          raw.containsKey('message') ||
          instruction is! String ||
          instruction.trim().isEmpty ||
          instruction.length > 1600 ||
          RegExp(r'[\x00-\x08\x0B-\x1F]').hasMatch(instruction) ||
          raw['promptId'] is! String ||
          !RegExp(r'^[a-zA-Z0-9_.-]{1,48}$').hasMatch(raw['promptId']) ||
          modes is! List ||
          modes.isEmpty ||
          modes.length > 2 ||
          modes.toSet().length != modes.length ||
          modes.any((m) => m != 'agent' && m != 'chat')) {
        throw const FormatException('Invalid assistant guidance');
      }
    } else if (raw.containsKey('modes') ||
        raw.containsKey('promptId') ||
        (raw.containsKey('message') &&
            (message is! String ||
                message.trim().isEmpty ||
                message.length > (hasStatus ? 240 : 80) ||
                message.contains(
                  RegExp(r'[\x00-\x1F\u202a-\u202e\u2066-\u2069]'),
                )))) {
      throw const FormatException('Invalid availability message');
    }
    final names = prompt ? const [] : raw[hasStatus ? 'targets' : 'disable'];
    if (names is! List ||
        (!prompt && names.isEmpty) ||
        names.length > RemoteFeature.values.length) {
      throw const FormatException('Invalid disabled features');
    }
    final found = <RemoteFeature>{};
    final known = RemoteFeature.values.asNameMap();
    for (final name in names) {
      final feature = known[name];
      if (feature == null || !found.add(feature)) {
        throw FormatException('Unknown or duplicate feature: $name');
      }
    }
    final end = _time(raw['endsAt']);
    final start = raw.containsKey('startsAt') ? _time(raw['startsAt']) : null;
    if (start != null && !start.isBefore(end)) {
      throw const FormatException('Invalid feature interval');
    }
    final audience = raw['audience'];
    if (raw.containsKey('audience')) {
      RemoteNoticeAudience.validate(audience);
      const filters = {
        'versions',
        'excludeVersions',
        'minVersion',
        'maxVersion',
        'minBuild',
        'maxBuild',
        'builds',
        'excludeBuilds',
        'platforms',
        'excludePlatforms',
        'channels',
        'excludeChannels',
        'editions',
        'excludeEditions',
        'minTestRevision',
        'maxTestRevision',
      };
      if ((audience as Map).keys.any((k) => !filters.contains(k))) {
        throw const FormatException('Unsupported feature audience');
      }
      for (final key in [
        'platforms',
        'excludePlatforms',
        'channels',
        'excludeChannels',
      ]) {
        final values = (key == 'platforms' || key == 'excludePlatforms')
            ? const {'windows', 'ios', 'android', 'macos', 'linux'}
            : const {'dev', 'test', 'stable', 'other'};
        if (audience[key] is List &&
            (audience[key] as List).any((v) => !values.contains(v))) {
          throw FormatException('Unsupported $key');
        }
      }
    }
    return _Rule(
      found,
      state,
      start,
      end,
      audience,
      message as String?,
      instruction as String?,
      prompt ? (modes as List).cast<String>().toSet() : const {},
    );
  }
}
