import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../platform/ios_platform.dart';
import '../../theme/display_font.dart';
import 'settings_models.dart';

class SettingsStorage {
  SettingsStorage({DisplayFonts? fonts})
    : _fonts = fonts ?? DisplayFonts.instance;

  final DisplayFonts _fonts;

  // Preferences are shared by the shell and feature-specific writers.
  static Future<void>? _pendingWrite;

  static const _messagesIntroSeenKey = 'huazhu.settings.messagesIntroSeen';
  static const _messagesEnabledKey = 'huazhu.settings.messagesEnabled';
  static const _hideMessagesEntryKey = 'huazhu.settings.hideMessagesEntry';
  static const _autoConnectMessagesKey = 'huazhu.settings.autoConnectMessages';

  static const _showAllScheduleViewsKey =
      'huazhu.settings.show_all_schedule_views';
  static const _themeModeKey = 'huazhu.settings.theme_mode';
  static const _desktopColorStyleKey = 'huazhu.settings.desktop_color_style';
  static const _fontFamilyKey = 'huazhu.settings.font_family';
  static const _iosNativeSelectsKey = 'huazhu.settings.ios_native_selects';
  static const _iosNativeSearchKey = 'huazhu.settings.ios_native_search';
  static const _iosPageSlideAnimationKey =
      'huazhu.settings.ios_page_slide_animation';
  static const _iosSwipeBackKey = 'huazhu.settings.ios_swipe_back';
  static const _componentBlurKey = 'huazhu.settings.component_blur';
  static const _fullPageFontScaleKey = 'huazhu.settings.font_scale.full_page';
  static const _popupFontScaleKey = 'huazhu.settings.font_scale.popup';
  static const _academicWechatChoicesKey =
      'huazhu.settings.academic_wechat_choices';
  static const _calendarSourceKey = 'huazhu.settings.calendar_source';
  static const _calendarSourceExplicitKey =
      'huazhu.settings.calendar_source_explicit';
  static const _calendarSourceMigratedKey =
      'huazhu.settings.calendar_source_migrated';
  static const _showScheduleHoursKey = 'huazhu.settings.schedule_display.hours';
  static const _showScheduleCreditKey =
      'huazhu.settings.schedule_display.credit';
  static const _showScheduleSmallClassKey =
      'huazhu.settings.schedule_display.small_class';
  static const _autoRefreshKey = 'huazhu.settings.auto_refresh';
  static const _lazyDataSettingsKey = 'huazhu.settings.lazy_data_v1';
  static const _showDataSyncControlsKey =
      'huazhu.settings.show_data_sync_controls';
  static const _showMobileHeaderAccountKey =
      'huazhu.settings.show_mobile_header_account';
  static const _showDesktopHeaderAccountKey =
      'huazhu.settings.show_desktop_header_account';
  static const _showBackToTopKey = 'huazhu.settings.show_back_to_top';
  static const _offlineModeAutoRefreshMigratedKey =
      'huazhu.settings.offline_mode_auto_refresh_migrated';
  static const _autoSmartWorkRefreshKey =
      'huazhu.settings.auto_smart_work_refresh';
  static const _calendarCacheMinutesKey =
      'huazhu.settings.cache.calendar_minutes';
  static const _calendarCacheDaysKey = 'huazhu.settings.cache.calendar_days';
  static const _smartWorkCacheMinutesKey =
      'huazhu.settings.cache.smart_work_minutes';
  static const _academicCacheMinutesKey =
      'huazhu.settings.cache.academic_minutes';
  static const _academicFeatureCacheMinutesKey =
      'huazhu.settings.cache.academic_features_minutes';
  static const _academicFeatureCachePersistentKey =
      'huazhu.settings.cache.academic_features_persistent';
  static const _academicCachePersistentKey =
      'huazhu.settings.cache.academic_persistent';
  static const _mobileAppsCacheMinutesKey =
      'huazhu.settings.cache.mobile_apps_minutes';
  static const _calendarCachePersistentKey =
      'huazhu.settings.cache.calendar_persistent';
  static const _smartWorkCachePersistentKey =
      'huazhu.settings.cache.smart_work_persistent';
  static const _mobileAppsCachePersistentKey =
      'huazhu.settings.cache.mobile_apps_persistent';
  static const _showCalendarCacheViewerKey =
      'huazhu.settings.show_calendar_cache_viewer';
  static const _showNoticePreviewKey = 'huazhu.settings.show_notice_preview';
  static const _noticePageModeKey = 'huazhu.settings.notice_page_mode';
  static const _offlineModeKey = 'huazhu.settings.offline_mode';
  static const _experimentalMultiAccountKey =
      'huazhu.settings.experimental.multi_account';
  static const _experimentalDemoModeKey =
      'huazhu.settings.experimental.demo_mode';
  static const _customCalendarModeKey = 'huazhu.settings.custom_calendar.mode';
  static const _customCalendarEnabledKey =
      'huazhu.settings.custom_calendar.enabled';
  static const _customCalendarFormatKey =
      'huazhu.settings.custom_calendar.source';
  static const _manualCalendarFallbackKey =
      'huazhu.settings.manual_calendar_fallback';
  static const _localExamFallbackKey = 'huazhu.settings.local_exam_fallback';
  static const _manualSemesterKey = 'huazhu.settings.manual_semester';
  static const _manualWeekKey = 'huazhu.settings.manual_week';
  static const _manualWeekDayKey = 'huazhu.settings.manual_week_day';
  static const _selectedScheduleTermKey =
      'huazhu.settings.selected_schedule_term';
  static const _selectedScoreTermKey = 'huazhu.settings.selected_score_term';

  static const _accountPrefix = 'huazhu.settings.account.';

  static const _scopedKeys = <String>[
    _themeModeKey,
    _desktopColorStyleKey,
    _fontFamilyKey,
    _iosNativeSelectsKey,
    _iosNativeSearchKey,
    _componentBlurKey,
    _iosPageSlideAnimationKey,
    _iosSwipeBackKey,
    _fullPageFontScaleKey,
    _popupFontScaleKey,
    _academicWechatChoicesKey,
    _calendarSourceKey,
    _calendarSourceExplicitKey,
    _calendarSourceMigratedKey,
    _showScheduleHoursKey,
    _showScheduleCreditKey,
    _showScheduleSmallClassKey,
    _mobileAppsCacheMinutesKey,
    _academicCacheMinutesKey,
    _academicFeatureCacheMinutesKey,
    _academicFeatureCachePersistentKey,
    _academicCachePersistentKey,
    _calendarCachePersistentKey,
    _smartWorkCachePersistentKey,
    _mobileAppsCachePersistentKey,
    _showAllScheduleViewsKey,
    _autoRefreshKey,
    _lazyDataSettingsKey,
    _showDataSyncControlsKey,
    _showBackToTopKey,
    _showMobileHeaderAccountKey,
    _showDesktopHeaderAccountKey,
    _offlineModeAutoRefreshMigratedKey,
    _autoSmartWorkRefreshKey,
    _calendarCacheMinutesKey,
    _calendarCacheDaysKey,
    _smartWorkCacheMinutesKey,
    _showCalendarCacheViewerKey,
    _showNoticePreviewKey,
    _noticePageModeKey,
    _offlineModeKey,
    _customCalendarModeKey,
    _customCalendarEnabledKey,
    _customCalendarFormatKey,
    _manualCalendarFallbackKey,
    _localExamFallbackKey,
    _manualSemesterKey,
    _manualWeekKey,
    _manualWeekDayKey,
    _selectedScheduleTermKey,
    _selectedScoreTermKey,
  ];

  Future<AppSettings> read([String? studentId]) async {
    final pending = _pendingWrite;
    if (pending != null) await pending;
    final preferences = await SharedPreferences.getInstance();
    final account = _normalizeAccount(studentId);
    final values = _readValues(preferences, account: account);
    if (account == null) {
      if (preferences.get('theme') case final String theme) {
        values[_themeModeKey] ??= theme;
      }
      if (preferences.get('fontFamily') case final String font) {
        values[_fontFamilyKey] ??= font;
      }
      if (preferences.get('scale') case final double scale
          when scale.isFinite) {
        values[_fullPageFontScaleKey] ??= (scale * 100).round();
      }
    }
    for (final key in const [
      _messagesIntroSeenKey,
      _messagesEnabledKey,
      _hideMessagesEntryKey,
      _autoConnectMessagesKey,
      _experimentalMultiAccountKey,
      _experimentalDemoModeKey,
    ]) {
      values[key] = preferences.get(key);
    }
    return _settingsFromValues(values);
  }

  Future<void> write(AppSettings settings, [String? studentId]) {
    final previous = _pendingWrite;
    final result = previous == null
        ? _write(settings, studentId)
        : previous.then((_) => _write(settings, studentId));
    // Report a failed write to its caller without blocking later changes.
    final tail = result.catchError((Object _) {});
    _pendingWrite = tail;
    tail.whenComplete(() {
      if (identical(tail, _pendingWrite)) _pendingWrite = null;
    });
    return result;
  }

  Future<void> _write(AppSettings settings, String? studentId) async {
    final preferences = await SharedPreferences.getInstance();
    Future<void> setString(String key, String value) async {
      if (preferences.get(key) != value) {
        await preferences.setString(key, value);
      }
    }

    Future<void> setInt(String key, int value) async {
      if (preferences.getInt(key) != value) {
        await preferences.setInt(key, value);
      }
    }

    Future<void> setBool(String key, bool value) async {
      if (preferences.getBool(key) != value) {
        await preferences.setBool(key, value);
      }
    }

    await setBool(_messagesIntroSeenKey, settings.messagesIntroSeen);
    await setBool(_messagesEnabledKey, settings.messagesEnabled);
    await setBool(_hideMessagesEntryKey, settings.hideMessagesEntry);
    await setBool(_autoConnectMessagesKey, settings.autoConnectMessages);
    final account = _normalizeAccount(studentId);
    String key(String base) => _scopedKey(base, account);
    await setString(key(_themeModeKey), settings.themeMode.storageValue);
    await setString(
      key(_desktopColorStyleKey),
      settings.desktopColorStyle.storageValue,
    );
    await setString(key(_fontFamilyKey), settings.displayFontStorage);
    await setBool(key(_iosNativeSelectsKey), settings.iosNativeSelects);
    await setBool(key(_componentBlurKey), settings.componentBlur);
    await setBool(
      key(_iosPageSlideAnimationKey),
      settings.iosPageSlideAnimation,
    );
    await setBool(key(_iosSwipeBackKey), settings.iosSwipeBack);
    if (settings.iosNativeSearch case final value?) {
      await setBool(key(_iosNativeSearchKey), value);
    } else if (preferences.containsKey(key(_iosNativeSearchKey))) {
      await preferences.remove(key(_iosNativeSearchKey));
    }
    await setInt(key(_fullPageFontScaleKey), settings.fullPageFontScale);
    await setInt(key(_popupFontScaleKey), settings.popupFontScale);
    await setString(
      key(_academicWechatChoicesKey),
      jsonEncode(settings.academicWechatChoices),
    );
    await setString(
      key(_calendarSourceKey),
      settings.calendarSource.storageValue,
    );
    await setBool(
      key(_calendarSourceExplicitKey),
      settings.calendarSourceExplicit,
    );
    await setBool(
      key(_calendarSourceMigratedKey),
      settings.calendarSourceMigrated,
    );
    await setBool(key(_showScheduleHoursKey), settings.showScheduleHours);
    await setBool(key(_showScheduleCreditKey), settings.showScheduleCredit);
    await setBool(
      key(_showScheduleSmallClassKey),
      settings.showScheduleSmallClass,
    );
    await setBool(key(_showAllScheduleViewsKey), settings.showAllScheduleViews);
    await setBool(key(_autoRefreshKey), settings.autoRefresh);
    await setBool(key(_lazyDataSettingsKey), true);
    await setBool(key(_showDataSyncControlsKey), settings.showDataSyncControls);
    await setBool(key(_showBackToTopKey), settings.showBackToTop);
    await setBool(
      key(_showMobileHeaderAccountKey),
      settings.showMobileHeaderAccount,
    );
    await setBool(
      key(_showDesktopHeaderAccountKey),
      settings.showDesktopHeaderAccount,
    );
    await setInt(
      key(_mobileAppsCacheMinutesKey),
      settings.mobileAppsCacheMinutes,
    );
    await setBool(
      key(_calendarCachePersistentKey),
      settings.calendarCachePersistent,
    );
    await setBool(
      key(_smartWorkCachePersistentKey),
      settings.smartWorkCachePersistent,
    );
    await setBool(
      key(_mobileAppsCachePersistentKey),
      settings.mobileAppsCachePersistent,
    );
    await setBool(
      key(_offlineModeAutoRefreshMigratedKey),
      settings.offlineModeAutoRefreshMigrated,
    );
    await setBool(key(_autoSmartWorkRefreshKey), settings.autoSmartWorkRefresh);
    await setInt(key(_academicCacheMinutesKey), settings.academicCacheMinutes);
    await setString(
      key(_academicFeatureCacheMinutesKey),
      jsonEncode(settings.academicFeatureCacheMinutes),
    );
    await setString(
      key(_academicFeatureCachePersistentKey),
      jsonEncode(settings.academicFeatureCachePersistent),
    );
    await setBool(
      key(_academicCachePersistentKey),
      settings.academicCachePersistent,
    );
    await setInt(key(_calendarCacheMinutesKey), settings.calendarCacheMinutes);
    await setInt(key(_calendarCacheDaysKey), settings.calendarCacheDays);
    await setInt(
      key(_smartWorkCacheMinutesKey),
      settings.smartWorkCacheMinutes,
    );
    await setBool(
      key(_showCalendarCacheViewerKey),
      settings.showCalendarCacheViewer,
    );
    await setBool(key(_showNoticePreviewKey), settings.showNoticePreview);
    await setString(
      key(_noticePageModeKey),
      settings.noticePageMode.storageValue,
    );
    await setBool(key(_offlineModeKey), settings.offlineMode);
    await setBool(
      _experimentalMultiAccountKey,
      settings.experimentalMultiAccount,
    );
    await setBool(_experimentalDemoModeKey, settings.experimentalDemoMode);
    await setString(
      key(_customCalendarModeKey),
      settings.customCalendarMode.name,
    );
    await setBool(
      key(_customCalendarEnabledKey),
      settings.customCalendarEnabled,
    );
    await setString(
      key(_customCalendarFormatKey),
      settings.customCalendarFormat.name,
    );
    await setBool(
      key(_manualCalendarFallbackKey),
      settings.manualCalendarFallback,
    );
    await setBool(key(_localExamFallbackKey), settings.localExamFallback);
    await setString(key(_manualSemesterKey), settings.manualSemester);
    await setInt(key(_manualWeekKey), settings.manualWeek);
    await setInt(key(_manualWeekDayKey), settings.manualWeekDay);
    await setString(
      key(_selectedScheduleTermKey),
      settings.selectedScheduleTerm,
    );
    await setString(key(_selectedScoreTermKey), settings.selectedScoreTerm);
  }

  static String accountKey(String legacyKey, String studentId) {
    final target = studentId.trim();
    if (target.isEmpty) return legacyKey;
    return '$_accountPrefix${Uri.encodeComponent(target)}.$legacyKey';
  }

  Future<AppSettings> _settingsFromValues(Map<String, Object?> values) async {
    final rawFont = values[_fontFamilyKey];
    final fontKey = rawFont is String ? rawFont : null;
    return AppSettings(
      messagesEnabled: values[_messagesEnabledKey] as bool? ?? false,
      messagesIntroSeen: values[_messagesIntroSeenKey] as bool? ?? false,
      hideMessagesEntry: (values[_messagesEnabledKey] as bool? ?? false)
          ? false
          : values[_hideMessagesEntryKey] as bool? ?? false,
      autoConnectMessages: values[_autoConnectMessagesKey] as bool? ?? false,
      themeMode: AppThemeModeDetails.fromStorage(
        values[_themeModeKey] as String?,
      ),
      desktopColorStyle: DesktopColorStyleDetails.fromStorage(
        values[_desktopColorStyleKey] as String?,
      ),
      fontFamily: AppFontFamilyDetails.fromStorage(fontKey),
      displayFont: await _fonts.restore(fontKey),
      iosNativeSelects:
          values[_iosNativeSelectsKey] as bool? ?? IosPlatform.usesSystemGlass,
      iosNativeSearch: values[_iosNativeSearchKey] as bool?,
      componentBlur: values[_componentBlurKey] as bool? ?? true,
      iosPageSlideAnimation: values[_iosPageSlideAnimationKey] as bool? ?? true,
      iosSwipeBack: values[_iosSwipeBackKey] as bool? ?? true,
      fullPageFontScale: _scale(values[_fullPageFontScaleKey] as int?),
      popupFontScale: _scale(values[_popupFontScaleKey] as int?),
      academicWechatChoices: _featureValues<bool>(
        values[_academicWechatChoicesKey],
      ),
      calendarSource: CalendarSourceDetails.fromStorage(
        values[_calendarSourceKey] as String?,
      ),
      calendarSourceExplicit:
          values[_calendarSourceExplicitKey] as bool? ?? false,
      calendarSourceMigrated:
          values[_calendarSourceMigratedKey] as bool? ?? false,
      showScheduleHours: values[_showScheduleHoursKey] as bool? ?? false,
      showScheduleCredit: values[_showScheduleCreditKey] as bool? ?? false,
      showScheduleSmallClass:
          values[_showScheduleSmallClassKey] as bool? ?? false,
      showAllScheduleViews: values[_showAllScheduleViewsKey] as bool? ?? true,
      autoRefresh:
          values[_lazyDataSettingsKey] == true &&
          (values[_autoRefreshKey] as bool? ?? false),
      showDataSyncControls: values[_showDataSyncControlsKey] as bool? ?? false,
      showBackToTop: values[_showBackToTopKey] as bool? ?? false,
      showMobileHeaderAccount:
          values[_showMobileHeaderAccountKey] as bool? ?? false,
      showDesktopHeaderAccount:
          values[_showDesktopHeaderAccountKey] as bool? ?? true,
      offlineModeAutoRefreshMigrated:
          values[_offlineModeAutoRefreshMigratedKey] as bool? ?? false,
      autoSmartWorkRefresh:
          values[_lazyDataSettingsKey] == true &&
          (values[_autoSmartWorkRefreshKey] as bool? ?? false),
      calendarCacheMinutes: _cacheMinutes(
        values[_calendarCacheMinutesKey] as int?,
      ),
      calendarCacheDays: ((values[_calendarCacheDaysKey] as int?) ?? 5).clamp(
        0,
        365,
      ),
      smartWorkCacheMinutes: _cacheMinutes(
        values[_smartWorkCacheMinutesKey] as int?,
      ),
      academicCacheMinutes: _cacheMinutes(
        values[_academicCacheMinutesKey] as int?,
      ),
      academicFeatureCacheMinutes: _featureValues<int>(
        values[_academicFeatureCacheMinutesKey],
      ),
      academicFeatureCachePersistent: _featureValues<bool>(
        values[_academicFeatureCachePersistentKey],
      ),
      academicCachePersistent:
          values[_academicCachePersistentKey] as bool? ?? false,
      mobileAppsCacheMinutes: _cacheMinutes(
        values[_mobileAppsCacheMinutesKey] as int?,
      ),
      calendarCachePersistent:
          values[_calendarCachePersistentKey] as bool? ?? false,
      smartWorkCachePersistent:
          values[_smartWorkCachePersistentKey] as bool? ?? false,
      mobileAppsCachePersistent:
          values[_mobileAppsCachePersistentKey] as bool? ?? false,
      showCalendarCacheViewer:
          values[_showCalendarCacheViewerKey] as bool? ?? false,
      showNoticePreview: values[_showNoticePreviewKey] as bool? ?? false,
      noticePageMode: NoticePageModeDetails.fromStorage(
        values[_noticePageModeKey] as String?,
      ),
      offlineMode: values[_offlineModeKey] as bool? ?? false,
      experimentalMultiAccount:
          values[_experimentalMultiAccountKey] as bool? ?? false,
      experimentalDemoMode: values[_experimentalDemoModeKey] as bool? ?? false,
      customCalendarEnabled:
          values[_customCalendarEnabledKey] as bool? ?? false,
      customCalendarMode: CustomCalendarMode.values.firstWhere(
        (v) => v.name == values[_customCalendarModeKey],
        orElse: () => CustomCalendarMode.overlay,
      ),
      customCalendarFormat: CustomCalendarFormat.values.firstWhere(
        (v) => v.name == values[_customCalendarFormatKey],
        orElse: () => CustomCalendarFormat.eventsJson,
      ),
      manualCalendarFallback:
          values[_manualCalendarFallbackKey] as bool? ?? false,
      localExamFallback: values[_localExamFallbackKey] as bool? ?? false,
      manualSemester: values[_manualSemesterKey] as String? ?? '',
      manualWeek: (values[_manualWeekKey] as int? ?? 1).clamp(1, 30),
      manualWeekDay: (values[_manualWeekDayKey] as int? ?? 1).clamp(1, 7),
      selectedScheduleTerm: values[_selectedScheduleTermKey] as String? ?? '',
      selectedScoreTerm: values[_selectedScoreTermKey] as String? ?? 'all',
    );
  }

  Map<String, Object?> _readValues(
    SharedPreferences preferences, {
    String? account,
  }) {
    Object? value(String base) => preferences.get(_scopedKey(base, account));
    return {for (final key in _scopedKeys) key: value(key)};
  }

  String? _normalizeAccount(String? studentId) {
    final target = studentId?.trim() ?? '';
    return target.isEmpty ? null : target;
  }

  String _scopedKey(String legacyKey, String? account) =>
      account == null ? legacyKey : accountKey(legacyKey, account);

  int _scale(int? value) => (value ?? 100).clamp(90, 130);

  Map<String, T> _featureValues<T>(Object? raw) {
    try {
      final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
      return Map.unmodifiable({
        for (final e in decoded.entries)
          if (e.value is T)
            e.key:
                (e.value is int ? _cacheMinutes(e.value as int) : e.value) as T,
      });
    } catch (_) {
      return const {};
    }
  }

  int _cacheMinutes(int? value) => (value ?? 5).clamp(0, 23 * 60 + 59);
}
