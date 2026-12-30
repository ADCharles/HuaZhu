import '../theme/source_han_fonts.dart';
import '../features/settings/settings_models.dart';
import '../features/ai/ai_models.dart';

class AiAppSetting {
  const AiAppSetting(
    this.key,
    this.title,
    this.section,
    this.description, {
    this.choices,
    this.minimum,
    this.maximum,
    this.integer = false,
  });
  final String key, title, section, description;
  final List<String>? choices;
  final int? minimum, maximum;
  final bool integer;
  AiActionArgument get argument => AiActionArgument(
    name: 'value',
    title: title,
    description: description,
    required: true,
    type: choices != null
        ? AiArgumentType.string
        : integer
        ? AiArgumentType.integer
        : AiArgumentType.boolean,
    choices: choices,
    minimum: minimum,
    maximum: maximum,
  );
  Map<String, Object?> describe(Object? value) => {
    'key': key,
    'title': title,
    'value': value,
    'section': section,
    'location': '设置 → ${sectionTitles[section]} → $title',
    'description': description,
    'schema': argument.toSchema(),
  };
  static const sectionTitles = {
    'appearance': '显示模式',
    'calendar': '日历',
    'data': '数据管理',
    'cache': '缓存管理',
    'about': '关于',
    'accounts': '账号管理',
  };
}

class AiAppSettings {
  static const definitions = [
    AiAppSetting(
      'themeMode',
      '显示模式',
      'appearance',
      '选择白天、黑夜或跟随系统',
      choices: ['system', 'light', 'dark'],
    ),
    if (bundleSourceHan)
      AiAppSetting(
        'fontFamily',
        '字体',
        'appearance',
        '系统黑体或思源黑体',
        choices: ['system', 'source-han'],
      ),
    AiAppSetting(
      'fullPageFontScale',
      '页面文字比例',
      'appearance',
      '页面文字大小百分比',
      integer: true,
      minimum: 90,
      maximum: 130,
    ),
    AiAppSetting(
      'popupFontScale',
      '弹窗文字比例',
      'appearance',
      '弹窗文字大小百分比',
      integer: true,
      minimum: 90,
      maximum: 130,
    ),
    AiAppSetting('showScheduleHours', '显示课时', 'appearance', '课程安排显示课时'),
    AiAppSetting('showScheduleCredit', '显示学分', 'appearance', '课程安排显示学分'),
    AiAppSetting('showScheduleSmallClass', '显示小班', 'appearance', '课程安排显示小班信息'),
    AiAppSetting('showAllScheduleViews', '显示全部课表视图', 'appearance', '显示更多课表视图'),
    AiAppSetting('autoRefresh', '自动获取数据', 'data', '数据过期时自动获取'),
    AiAppSetting('autoRelogin', '自动重新登录', 'data', '登录失效时恢复已保存的账户会话'),
    AiAppSetting('autoSmartWorkRefresh', '自动获取智慧学工', 'data', '数据过期时自动获取学工数据'),
    AiAppSetting('offlineMode', '离线模式', 'data', '使用本机已有数据'),
    AiAppSetting('showNoticePreview', '通知预览', 'calendar', '日历下方展示校内通知'),
    AiAppSetting(
      'showCalendarCacheViewer',
      '显示日历缓存入口',
      'calendar',
      '显示查看日历缓存数据的按钮',
    ),
    AiAppSetting(
      'calendarCacheMinutes',
      '日历缓存时间',
      'cache',
      '缓存有效时间，单位分钟',
      integer: true,
      minimum: 0,
      maximum: 1439,
    ),
    AiAppSetting(
      'smartWorkCacheMinutes',
      '智慧学工缓存时间',
      'cache',
      '缓存有效时间，单位分钟',
      integer: true,
      minimum: 0,
      maximum: 1439,
    ),
    AiAppSetting('calendarCacheDays', '日历缓存范围', 'cache', '今天前后各缓存的天数', integer: true, minimum: 0, maximum: 365),
    AiAppSetting(
      'academicCacheMinutes',
      '教务缓存时间',
      'cache',
      '缓存有效时间，单位分钟',
      integer: true,
      minimum: 0,
      maximum: 1439,
    ),
    AiAppSetting(
      'mobileAppsCacheMinutes',
      '移动应用缓存时间',
      'cache',
      '缓存有效时间，单位分钟',
      integer: true,
      minimum: 0,
      maximum: 1439,
    ),
    AiAppSetting('calendarCachePersistent', '保存日历缓存', 'cache', '重启后保留查询缓存'),
    AiAppSetting('smartWorkCachePersistent', '保存智慧学工缓存', 'cache', '重启后保留查询缓存'),
    AiAppSetting('academicCachePersistent', '保存教务缓存', 'cache', '重启后保留查询缓存'),
    AiAppSetting('mobileAppsCachePersistent', '保存移动应用缓存', 'cache', '重启后保留查询缓存'),
    AiAppSetting(
      'noticePageMode',
      '通知浏览方式',
      'appearance',
      '滑动加载或分页浏览',
      choices: ['scroll', 'pages'],
    ),
    AiAppSetting('messagesEnabled', '通讯', 'data', '开启通讯功能'),
    AiAppSetting('hideMessagesEntry', '隐藏消息入口', 'appearance', '隐藏尚未开启的消息入口'),
    AiAppSetting('autoConnectMessages', '自动连接消息', 'data', '登录后连接消息服务'),
  ];
  static Object? value(AppSettings s, String key) => switch (key) {
    'themeMode' => s.themeMode.storageValue,
    'fontFamily' => s.fontFamily.storageValue,
    'fullPageFontScale' => s.fullPageFontScale,
    'popupFontScale' => s.popupFontScale,
    'showScheduleHours' => s.showScheduleHours,
    'showScheduleCredit' => s.showScheduleCredit,
    'showScheduleSmallClass' => s.showScheduleSmallClass,
    'showAllScheduleViews' => s.showAllScheduleViews,
    'autoRefresh' => s.autoRefresh,
    'autoRelogin' => s.autoRelogin,
    'autoSmartWorkRefresh' => s.autoSmartWorkRefresh,
    'offlineMode' => s.offlineMode,
    'showNoticePreview' => s.showNoticePreview,
    'showCalendarCacheViewer' => s.showCalendarCacheViewer,
    'calendarCacheMinutes' => s.calendarCacheMinutes,
    'calendarCacheDays' => s.calendarCacheDays,
    'smartWorkCacheMinutes' => s.smartWorkCacheMinutes,
    'academicCacheMinutes' => s.academicCacheMinutes,
    'mobileAppsCacheMinutes' => s.mobileAppsCacheMinutes,
    'calendarCachePersistent' => s.calendarCachePersistent,
    'smartWorkCachePersistent' => s.smartWorkCachePersistent,
    'academicCachePersistent' => s.academicCachePersistent,
    'mobileAppsCachePersistent' => s.mobileAppsCachePersistent,
    'noticePageMode' => s.noticePageMode.storageValue,
    'messagesEnabled' => s.messagesEnabled,
    'hideMessagesEntry' => s.hideMessagesEntry,
    'autoConnectMessages' => s.autoConnectMessages,
    _ => null,
  };
  static Map<String, Object?> describe(AppSettings settings) => {
    'settings': [
      for (final d in definitions) d.describe(value(settings, d.key)),
    ],
    'sections': AiAppSetting.sectionTitles,
  };
  static AppSettings update(AppSettings s, String key, Object? value) {
    final definition = definitions.where((d) => d.key == key).firstOrNull;
    if (definition == null)
      throw const AiToolException('invalid_arguments', '设置项不存在');
    final error = definition.argument.validate(value);
    if (error != null) throw AiToolException('invalid_arguments', error);
    return switch (key) {
      'themeMode' => s.copyWith(
        themeMode: AppThemeModeDetails.fromStorage(value as String),
      ),
      'fontFamily' => s.copyWith(
        fontFamily: AppFontFamilyDetails.fromStorage(value as String),
      ),
      'fullPageFontScale' => s.copyWith(fullPageFontScale: value as int),
      'popupFontScale' => s.copyWith(popupFontScale: value as int),
      'showScheduleHours' => s.copyWith(showScheduleHours: value as bool),
      'showScheduleCredit' => s.copyWith(showScheduleCredit: value as bool),
      'showScheduleSmallClass' => s.copyWith(
        showScheduleSmallClass: value as bool,
      ),
      'showAllScheduleViews' => s.copyWith(showAllScheduleViews: value as bool),
      'autoRefresh' => s.copyWith(autoRefresh: value as bool),
      'autoRelogin' => s.copyWith(autoRelogin: value as bool),
      'autoSmartWorkRefresh' => s.copyWith(autoSmartWorkRefresh: value as bool),
      'offlineMode' => s.copyWith(offlineMode: value as bool),
      'showNoticePreview' => s.copyWith(showNoticePreview: value as bool),
      'showCalendarCacheViewer' => s.copyWith(
        showCalendarCacheViewer: value as bool,
      ),
      'calendarCacheMinutes' => s.copyWith(calendarCacheMinutes: value as int),
      'calendarCacheDays' => s.copyWith(calendarCacheDays: value as int),
      'smartWorkCacheMinutes' => s.copyWith(
        smartWorkCacheMinutes: value as int,
      ),
      'academicCacheMinutes' => s.copyWith(academicCacheMinutes: value as int),
      'mobileAppsCacheMinutes' => s.copyWith(
        mobileAppsCacheMinutes: value as int,
      ),
      'calendarCachePersistent' => s.copyWith(
        calendarCachePersistent: value as bool,
      ),
      'smartWorkCachePersistent' => s.copyWith(
        smartWorkCachePersistent: value as bool,
      ),
      'academicCachePersistent' => s.copyWith(
        academicCachePersistent: value as bool,
      ),
      'mobileAppsCachePersistent' => s.copyWith(
        mobileAppsCachePersistent: value as bool,
      ),
      'noticePageMode' => s.copyWith(
        noticePageMode: NoticePageModeDetails.fromStorage(value as String),
      ),
      'messagesEnabled' => s.copyWith(messagesEnabled: value as bool),
      'hideMessagesEntry' => s.copyWith(hideMessagesEntry: value as bool),
      'autoConnectMessages' => s.copyWith(autoConnectMessages: value as bool),
      _ => s,
    };
  }
}
