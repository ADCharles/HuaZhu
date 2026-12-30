import '../data/ai_native_network.dart';
import '../data/app_models.dart';
import '../features/ai/ai_models.dart';
import '../features/enhancements/enhancement_models.dart';

class AiAppBusinessActions {
  static List<AiSemanticAction> enhancementLinks({
    required bool Function() available,
    required Future<void> Function() openEvaluation,
    required Future<void> Function() openOnlineLearning,
  }) => [
    AiSemanticAction(
      id: 'enhancements.mutual_evaluation',
      title: '快速学生互评',
      description: '增强插件中的学生互评入口，打开智慧学工互评原页面并启用已有互评辅助；不是综测成绩查询，也不会自动提交评价。',
      featureId: 'smart_work',
      kind: AiActionKind.openFeature,
      isAvailable: available,
      invoke: (_) => AiNativeNetwork.run('smart_work', openEvaluation),
    ),
    AiSemanticAction(
      id: 'enhancements.online_learning',
      title: '学习通网页版',
      description: '增强插件中的超星学习通网课入口，通过当前登录系统的单点登录打开真实网页，不依赖移动应用目录中是否有同名应用。',
      featureId: 'mobile_apps',
      kind: AiActionKind.openFeature,
      isAvailable: available,
      invoke: (_) => AiNativeNetwork.run('mobile_apps', openOnlineLearning),
    ),
  ];

  static List<AiSemanticAction> academicTools({
    Map<String, Object?> Function(String, Map<String, Object?>)? workbookResult,
    required bool Function() available,
    required Future<void> Function(String, Map<String, Object?>) invoke,
  }) {
    AiActionArgument field(String name, String title) => AiActionArgument(
      name: name,
      title: title,
      required: true,
      maxLength: 160,
      description: '使用 academic_tools 当前目录中的 value 或唯一 label',
    );
    final force = AiActionArgument(
      name: 'force',
      title: '重新获取',
      type: AiArgumentType.boolean,
    );
    final term = field('term', '学期');
    final department = field('department', '学院');
    final grade = field('grade', '年级');
    final classId = field('classId', '班级');
    AiSemanticAction action(
      String suffix,
      String title,
      String description,
      List<AiActionArgument> arguments, {
      String feature = 'schedule',
    }) {
      final id = 'academic.$suffix';
      return AiSemanticAction(
        id: id,
        title: title,
        description: description,
        featureId: feature,
        kind: AiActionKind.button,
        isAvailable: available,
        arguments: [...arguments, force],
        // The helper reserves only on a cache miss, immediately before its client.
        invoke: (args) => invoke(id, args),
        readResult:
            workbookResult != null &&
                const {
                  'workbooks.list',
                  'workbooks.search',
                  'workbooks.read',
                }.contains(suffix)
            ? (args) => workbookResult(suffix, args)
            : null,
      );
    }

    return [
      action(
        'teacher_schedule.options',
        '获取教师课表目录',
        '原生获取教师课表的真实学期、学院和初始教师目录；读取 source:academic_tools section:teacher_schedule。',
        [],
      ),
      action(
        'teacher_schedule.teachers',
        '检索教师',
        '按目录中的学院或教师姓名关键词获取真实教师列表，两种筛选不同时使用；teacherId 使用返回的 value 或唯一 label。',
        [
          AiActionArgument(name: 'department', title: '学院', maxLength: 160),
          AiActionArgument(name: 'keyword', title: '教师姓名关键词', maxLength: 160),
        ],
      ),
      action(
        'teacher_schedule.query',
        '查询教师课表',
        '按真实学期与教师目录查询教师一周课表，返回节次、星期与原始课程文本；不替代学生逐日日历。',
        [term, field('teacherId', '教师')],
      ),
      action(
        'teacher_assign.options',
        '获取教师授课学期',
        '原生读取教师授课情况的实际学期选项，包括服务返回的不限学期选项。',
        [],
      ),
      action(
        'teacher_assign.query',
        '查询教师授课与教学任务',
        '原生按学期和教师姓名模糊查询授课情况，读取全部服务端分页；含合班、教学班、课程、学分、性质、考核、周次及实验等学时。结果读取 section:teacher_assign。',
        [
          term,
          AiActionArgument(
            name: 'teacherName',
            title: '教师姓名',
            required: true,
            maxLength: 160,
          ),
        ],
      ),
      action(
        'class_task.options',
        '获取班级课表目录',
        '原生获取班级课表的实际学期、学院与年级；随后用 classes 获取对应班级。',
        [],
      ),
      action(
        'class_task.classes',
        '获取学院年级班级',
        '按目录中的学期、学院、年级原生获取班级列表，不能猜测班级 ID。',
        [term, department, grade],
      ),
      action(
        'class_task.query',
        '查询班级课表或教学任务',
        '使用对应学期/学院/年级下的真实班级；schedule 查询一周课表，tasks 查询客户端提供的班级授课教学任务表。结果读取 section:class_task。',
        [
          term,
          department,
          grade,
          classId,
          AiActionArgument(
            name: 'view',
            title: '查询内容',
            required: true,
            choices: ['schedule', 'tasks'],
          ),
        ],
      ),
      action(
        'class_task.details',
        '查询班级课表课程详情',
        '查询已获取班级课表中真实星期和开始节次的详情；字段与页面课程详情一致。',
        [
          term,
          department,
          grade,
          classId,
          AiActionArgument(
            name: 'weekday',
            title: '星期',
            type: AiArgumentType.integer,
            required: true,
            minimum: 1,
            maximum: 7,
          ),
          AiActionArgument(
            name: 'start',
            title: '开始节次',
            type: AiArgumentType.integer,
            required: true,
            minimum: 1,
            maximum: 12,
          ),
        ],
      ),
      action(
        'workbooks.list',
        '获取学生手册目录',
        '原生获取学生手册（学生工作簿）的真实文件名称与 workbookId；不需要先打开页面。',
        [],
        feature: 'academic_session',
      ),
      action(
        'workbooks.download',
        '下载学生手册',
        '先获取手册目录，选择用户要求的真实 workbookId，然后获取该 PDF 文件到应用缓存；不解析正文。结果读取 source:academic_tools section:workbooks，已下载文件提供保存入口。目录查询不等于下载完成，不下载无关年份。',
        [
          AiActionArgument(
            name: 'workbookId',
            title: '学生手册 ID',
            required: true,
            maxLength: 160,
          ),
        ],
        feature: 'academic_session',
      ),
      action(
        'workbooks.read',
        '读取学生手册内容',
        '按当前目录 workbookId 获取真实手册 PDF 并读取指定页；结果含实际页码与文字，无文字时返回 no_text。先 list，再读取 section:workbooks。',
        [
          AiActionArgument(
            name: 'workbookId',
            title: '学生手册 ID',
            required: true,
            maxLength: 160,
          ),
          AiActionArgument(
            name: 'offset',
            title: '起始页偏移',
            type: AiArgumentType.integer,
            minimum: 0,
          ),
          AiActionArgument(
            name: 'limit',
            title: '读取页数',
            type: AiArgumentType.integer,
            minimum: 1,
            maximum: 24,
          ),
        ],
        feature: 'academic_session',
      ),
      action(
        'workbooks.search',
        '搜索学生手册正文',
        '先获取手册目录，再按 workbookId 搜索正文关键词，返回匹配页码和附近段落；多个同义词用 | 分隔。优先搜索再按页读取，避免整本输入上下文。结果读取 section:workbooks。',
        [
          AiActionArgument(
            name: 'workbookId',
            title: '学生手册 ID',
            required: true,
            maxLength: 160,
          ),
          AiActionArgument(
            name: 'query',
            title: '关键词',
            required: true,
            maxLength: 256,
          ),
          AiActionArgument(
            name: 'offset',
            title: '结果偏移',
            type: AiArgumentType.integer,
            minimum: 0,
          ),
          AiActionArgument(
            name: 'limit',
            title: '结果数',
            type: AiArgumentType.integer,
            minimum: 1,
            maximum: 20,
          ),
        ],
        feature: 'academic_session',
      ),
      action(
        'credits.query',
        '查询学分统计与素质扩展学分',
        '原生查询 jwxt 教务端或 wechat 微信端真实学分统计（应完成/已完成/欠学分）及素质扩展分类。微信身份使用账户已有日历配置；不是 GPA 计算，也不以培养方案要求冒充已修学分。结果读取 section:credits。',
        [
          AiActionArgument(
            name: 'provider',
            title: '数据来源（默认跟随学分统计）',
            choices: ['jwxt', 'wechat'],
          ),
        ],
        feature: 'curriculum',
      ),
    ];
  }

  static AiSemanticAction namedOpen<T>({
    required String id,
    required String title,
    required String description,
    required String feature,
    required bool Function() available,
    required Future<List<T>> Function() readItems,
    required String Function(T) label,
    required Future<void> Function(T) open,
  }) => AiSemanticAction(
    id: id,
    title: title,
    description: description,
    featureId: feature,
    kind: AiActionKind.openFeature,
    isAvailable: available,
    arguments: [
      AiActionArgument(
        name: 'name',
        title: '功能名称',
        required: true,
        maxLength: 160,
      ),
    ],
    invoke: (args) async {
      final matches = (await readItems())
          .where((item) => label(item) == args['name'])
          .toList();
      if (matches.length != 1) {
        throw const AiToolException('invalid_arguments', '请选择当前目录中唯一的功能名称');
      }
      await AiNativeNetwork.run(feature, () => open(matches.single));
    },
  );

  static AiSemanticAction applicationOpen({
    required bool Function() available,
    required Future<List<MobileApplication>> Function() readApplications,
    required Future<void> Function(MobileApplication) open,
  }) => AiSemanticAction(
    id: 'mobile_apps.launch',
    title: '打开移动应用',
    description:
        '使用 source:apps 当前目录的真实 applicationId（records.id）或唯一显示 label 打开应用；复用应用原本授权与打开流程',
    featureId: 'mobile_apps',
    kind: AiActionKind.openFeature,
    isAvailable: available,
    arguments: [
      AiActionArgument(name: 'applicationId', title: '应用 ID', maxLength: 256),
      AiActionArgument(name: 'label', title: '应用名称', maxLength: 160),
    ],
    invoke: (args) async {
      final id = args['applicationId'] as String?;
      final label = args['label'] as String?;
      if ((id == null || id.isEmpty) && (label == null || label.isEmpty)) {
        throw const AiToolException('invalid_arguments', '请选择目录中的应用');
      }
      final matches = (await readApplications())
          .where(
            (application) =>
                (id == null || application.id == id) &&
                (label == null || application.name == label),
          )
          .toList();
      if (matches.length != 1) {
        throw const AiToolException('invalid_arguments', '请使用当前目录的唯一应用 ID 或名称');
      }
      final application = matches.single;
      await AiNativeNetwork.run(
        application.source == 'smart-work' ? 'smart_work' : 'mobile_apps',
        () => open(application),
      );
    },
  );

  static String pageId(String feature, Enum page) =>
      '$feature.${page.name.toLowerCase()}';
  static AiSemanticAction query({
    required String id,
    required String title,
    required String description,
    required String feature,
    required bool Function() available,
    required Future<void> Function(Map<String, Object?>) invoke,
    List<AiActionArgument> arguments = const [],
  }) => AiSemanticAction(
    id: id,
    title: title,
    description: description,
    featureId: feature,
    kind: AiActionKind.button,
    isAvailable: available,
    arguments: arguments,
    invoke: (args) => AiNativeNetwork.run(feature, () => invoke(args)),
  );
  static AiSemanticAction preparedLeave({
    required bool Function() available,
    required QuickLeaveDraft? Function() readDraft,
    required Future<void> Function(QuickLeaveDraft) open,
  }) => AiSemanticAction(
    id: 'leave.open',
    title: '打开官网请假页',
    description:
        '打开 leave.prepare 已填写的快速请假申请，并在官网预填开始/结束时间、请假事由等字段；仅打开和预填，后续提交由用户在官网确认',
    featureId: 'smart_work',
    kind: AiActionKind.button,
    isAvailable: available,
    invoke: (_) async {
      final draft = readDraft();
      if (draft == null)
        throw const AiToolException('leave_not_prepared', '请先填写快速请假');
      final error = validateQuickLeaveDraft(draft);
      if (error != null) throw AiToolException('invalid_arguments', error);
      await AiNativeNetwork.run('smart_work', () => open(draft));
    },
  );

  static AiSemanticAction officialLeave({
    required bool Function() available,
    required Future<void> Function() open,
  }) => AiSemanticAction(
    id: 'smart_work.leave',
    title: '智慧学工请假申请',
    description:
        '直接通过原生授权链路在浏览器打开智慧学工请假申请，不需要先打开工作台、智慧学工本体或模拟点击菜单。只打开页面，无需个人资料或快速请假草稿；明确要求预填时另用 leave.prepare 和 leave.open。',
    featureId: 'smart_work',
    kind: AiActionKind.openFeature,
    isAvailable: available,
    invoke: (_) => AiNativeNetwork.run('smart_work', open),
  );
}
