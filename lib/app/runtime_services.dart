import 'business_access.dart';
import 'remote_features.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart' show sha256;
import '../platform/windows_web_pane.dart';
import 'dart:io';
import '../features/calendar/personal_calendar_parser.dart';
import '../features/calendar/calendar_cache_window.dart';
import '../features/calendar/calendar_result_cache.dart';
import '../features/calendar/teaching_week_session.dart';
import '../features/arrangement/weixin_credit_client.dart';
import '../features/arrangement/weixin_academic_client.dart';
import '../features/arrangement/jwxt_credit_client.dart';
import '../features/arrangement/jwxt_score_parser.dart';
import '../data/demo_accounts.dart';
import 'dart:typed_data';
import '../data/session_recovery.dart';
import '../features/workbench/smart_work_authentication_client.dart';
import '../features/workbench/smart_work_notifications.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_models.dart';
import '../data/client_data.dart';
import '../data/http_cookie_jar.dart';
import '../data/school_http_client.dart';
import '../data/service_contract.dart';
import '../features/enhancements/campus_network_client.dart';
import '../data/session_store.dart';
import 'dart:async';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart' show MissingPluginException, PlatformException;
import '../features/authentication/authentication_models.dart';
import '../features/authentication/authentication_service.dart';
import '../features/authentication/jwxt_authentication_client.dart';
import '../features/arrangement/jwxt_arrangement_client.dart';
import '../features/arrangement/jwxt_experiment_client.dart';
import '../features/arrangement/empty_classroom_client.dart';
import '../features/arrangement/jwxt_curriculum_client.dart';
import '../features/arrangement/jwxt_score_client.dart';
import '../features/arrangement/arrangement_models.dart';
import '../features/arrangement/score_models.dart';
import '../features/arrangement/curriculum_models.dart';
import '../features/arrangement/academic_snapshot_storage.dart';
import '../features/arrangement/arrangement_snapshot_merge.dart';
import '../features/arrangement/score_planner_storage.dart';
import '../features/calendar/calendar_models.dart';
import '../features/calendar/calendar_academic_storage.dart';
import '../features/calendar/calendar_notes_storage.dart';
import '../features/calendar/jwxt_student_calendar_client.dart';
import '../features/calendar/wechat_calendar_client.dart';
import '../features/mobile_apps/mobile_application_directory_client.dart';
import '../features/mobile_apps/mobile_application_launcher.dart';
import '../features/mobile_apps/mobile_container_authorization.dart';
import '../features/electricity/electricity_client.dart';
import '../features/electricity/electricity_models.dart';
import '../features/electricity/electricity_storage.dart';
import '../features/enhancements/enhancement_models.dart';
import '../features/enhancements/enhancement_storage.dart';
import '../features/physics/physics_storage_scope.dart';
import '../features/workbench/smart_work_client.dart';
import '../features/workbench/smart_work_models.dart';
import '../features/workbench/workbench_search_catalog.dart';
import '../features/workbench/workbench_search_models.dart';
import '../features/workbench/notices_calendar_client.dart';
import '../features/workbench/notices_calendar_models.dart';
import '../features/workbench/mobile_messages_client.dart';
import '../features/workbench/mobile_messages_models.dart';
import '../features/settings/account_refresh_models.dart';
import '../features/settings/settings_models.dart';
import '../features/settings/settings_storage.dart';
import '../features/web/web_page_request.dart';
import '../features/web/web_session_bridge.dart';
import '../features/web/web_view_runtime.dart';
import '../features/workbench/campus_application_directory.dart';
import 'navigation_state_storage.dart';

class AppRuntimeServices {
  final recovery = SessionRecovery();
  String? loginActivity;
  void Function()? onLoginActivityChanged;
  AppRuntimeServices({
    SmartWorkClient? smartWorkClient,
    SchoolHttpClient? httpClient,
    PersistentSessionStore? sessionStore,
    ElectricityClient? electricityClient,
  }) {
    sessions = sessionStore ?? PersistentSessionStore();
    http = httpClient ?? SchoolHttpClient(sessions: sessions);
    authentication = AuthenticationService(
      http: http,
      sessions: sessions,
      identityWriter: _persistIdentity,
    );
    authentication.onLoginActivity = (system) {
      loginActivity = system;
      onLoginActivityChanged?.call();
    };
    recovery.isCurrentAccount = (id) =>
        authentication.activeAccount?.studentId == id;
    authentication.recovery = recovery;
    http.recoverAcademicSession = (studentId) async {
      await authentication.recoverJwxtSession(studentId);
    };
    http.onAcademicSessionRecovered = (id, accepted) =>
        recovery.reportRecoveredSession(id, 'jwxt', accepted: accepted);
    recovery.isConfirmedFailure = (error) =>
        error is AuthenticationException &&
            const {
              'AUTH_FAILED',
              'IDENTITY_MISMATCH',
              'PASSWORD_RESET_REQUIRED',
              'SESSION_EXPIRED',
              'MOBILE_SESSION_EXPIRED',
            }.contains(error.code) ||
        error is SmartWorkAuthenticationException && error.confirmed ||
        error is _CalendarRecoveryFailure &&
            const ['HTTP_401', 'HTTP_403'].contains(error.result.code);
    arrangement = JwxtArrangementClient(http: http, sessions: sessions);
    experiments = JwxtExperimentClient(http);
    emptyClassrooms = EmptyClassroomClient(http);
    curriculum = JwxtCurriculumClient(http: http, sessions: sessions);
    scores = JwxtScoreClient(http: http, sessions: sessions);
    academicSnapshots = AcademicSnapshotStorage();
    scorePlanner = ScorePlannerStorage();
    navigationState = NavigationStateStorage();
    studentCalendar = JwxtStudentCalendarClient(http: http, sessions: sessions);
    calendarAcademic = CalendarAcademicStorage();
    calendarNotes = CalendarNotesStorage();
    wechatCalendar = WechatCalendarClient(http: http);
    mobileApplications = MobileApplicationDirectoryClient(http: http);
    mobileApplicationLauncher = const MobileApplicationLauncher();
    webSessionBridge = WebSessionBridge(sessions: sessions);
    campusApplications = CampusApplicationDirectory(http);
    campusNetwork = CampusNetworkClient(
      readDefaultPassword: () async =>
          await authentication.readSavedSmartWorkPassword(
            authentication.activeAccount?.studentId ?? '',
          ) ??
          '',
      getWithRedirects: _campusGet,
      postForm: _campusPost,
    );
    electricity =
        electricityClient ??
        ElectricityClient(
          http: http,
          sessions: sessions,
          directory: mobileApplications,
          ensureMobileSession: authentication.ensureMobilePortalSession,
        );
    electricityStorage = ElectricityStorage();
    smartWork =
        smartWorkClient ??
        SmartWorkClient(
          http: http,
          sessions: sessions,
          readPassword: authentication.readSavedSmartWorkPassword,
          currentStudentId: () => authentication.activeAccount?.studentId,
        );
    smartWork.authentication.recovery = recovery;
    noticesCalendar = NoticesCalendarClient(
      http: http,
      sessions: sessions,
      preparePortalSession: _prepareNoticePortal,
      recoverPortalSession: (id) async {
        await authentication.recoverCasPortalSession(
          id,
          rejectedSession: () => _captureNoticePortalGrant(id),
        );
      },
      recoverMobileSession: _renewRejectedMobileNotice,
      manualAttachmentRead: _readNoticeAttachment,
    );
    mobileMessages = MobileMessagesClient(
      http: http,
      sessions: sessions,
      ensureSession: authentication.ensureMobilePortalSession,
    );
    enhancements = EnhancementStorage();
    settingsStorage = SettingsStorage();
  }

  late final PersistentSessionStore sessions;
  late final SchoolHttpClient http;
  late final weixinCredits = WeixinCreditClient(http);
  late final _wxAcademic = WeixinAcademicClient(http);

  bool get hasWechatCalendar => !isDemoAccount &&
      (WeixinCreditClient.extractWeiXinId(activeAccount?.calendarUrl ?? '')?.trim().isNotEmpty ?? false);

  bool canReadWechat(AppSettings settings) =>
      !isDemoAccount &&
      !settings.offlineMode &&
      (!settings.calendarSourceExplicit ||
          settings.calendarSource == CalendarSource.wechat) &&
      hasWechatCalendar;

  Future<T?> _wechatRead<T>(
    String studentId,
    WxPage page,
    String? term,
    Iterable<String> known,
    bool initial,
    T Function(List<WxTerm>) convert,
  ) async {
    final account = activeAccount;
    if (account == null ||
        account.studentId != studentId ||
        term == null)
      return null;
    final settings = await settingsStorage.read(studentId);
    if (activeAccount?.studentId != studentId ||
        activeAccount?.calendarUrl != account.calendarUrl)
      throw StateError('账户已切换');
    if (!canReadWechat(settings)) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyKey = 'ecjtu.wx.full.v1.$studentId.${page.name}';
      final source = sha256.convert(utf8.encode(
        WeixinCreditClient.extractWeiXinId(account.calendarUrl)!,
      )).toString();
      final generation = academicSnapshots.cacheGeneration(studentId);
      final refresh = prefs.getInt(_historicalScoreRefreshKey(studentId));
      final full = prefs.getString('$historyKey.source') != source ||
          prefs.getBool(historyKey) != true ||
          (initial && prefs.getBool('$historyKey.empty') != true);
      final covered = full ? <String>{} :
          (prefs.getStringList('$historyKey.terms') ?? const <String>[]).toSet();
      final archived = covered.where((t) => t.compareTo(term) < 0).toSet();
      var pages = await _wxAcademic.fetch(
        account,
        page,
        term,
        known,
        history: true,
        archived: archived,
      );
      if (full && pages.first.terms.isEmpty) {
        if (!jwxtSessionAvailable) await recoverActiveJwxtSession();
        if (activeAccount?.studentId != studentId) throw StateError('账户已切换');
        final directory = await arrangement.loadRegistrationTerms(studentId);
        if (directory.isEmpty) throw const FormatException();
        final missing = directory.toSet().difference(pages.map((p) => p.term).toSet());
        if (missing.isNotEmpty) {
          pages = await _wxAcademic.fetch(account, page, term, {...directory, ...known}, history: true);
        }
        pages.first.terms.addAll(directory);
      }
      if (activeAccount?.studentId != studentId ||
          activeAccount?.calendarUrl != account.calendarUrl)
        throw StateError('账户已切换');
      final converted = convert(pages);
      if (academicSnapshots.cacheGeneration(studentId) == generation &&
          prefs.getInt(_historicalScoreRefreshKey(studentId)) == refresh &&
          (!full || pages.first.terms.isNotEmpty)) {
        final before = covered.length;
        covered.addAll(pages.map((p) => p.term));
        if (full || before != covered.length) {
          await prefs.setStringList('$historyKey.terms', covered.toList());
        }
        if (full) {
          await prefs.setBool('$historyKey.empty', pages.every((p) =>
              p.scores.isEmpty && p.courses.isEmpty && p.exams.isEmpty));
          await prefs.setString('$historyKey.source', source);
          await prefs.setBool(historyKey, true);
        }
      }
      return converted;
    } catch (_) {
      if (activeAccount?.studentId != studentId ||
          activeAccount?.calendarUrl != account.calendarUrl)
        rethrow;
      if (!jwxtSessionAvailable) await recoverActiveJwxtSession();
      return null;
    }
  }

  Future<List<RegistrationRecord>?> _wxCourses(
    String id,
    String? term,
    Iterable<String> terms,
    List<RegistrationRecord> saved,
  ) async {
    final pages = await _wechatRead(id, WxPage.courses, term, terms, saved.isEmpty, (pages) {
      for (final page in pages) {
        if (page.courses.length < saved.where((r) => r.term == page.term).length) {
          throw const FormatException();
        }
      }
      return pages;
    });
    if (pages == null) return null;
    return [
      for (final r in saved)
        if (!pages.any((p) => p.term == r.term)) r,
      for (final p in pages) ...p.courses,
    ];
  }

  late final jwxtCredits = JwxtCreditClient(http);
  final _creditRequirementsInvalidated = <String>{};
  int _creditRequestRevision = 0;

  void invalidateCreditCaches() {
    _creditSnapshot = null;
    _creditRequestRevision++;
    weixinCredits.invalidateCache();
    jwxtCredits.invalidateCache();
    final account = activeAccount;
    if (account != null) _creditRequirementsInvalidated.add(account.studentId);
  }

  late final AuthenticationService authentication;
  late final JwxtArrangementClient arrangement;
  late final JwxtExperimentClient experiments;
  late final EmptyClassroomClient emptyClassrooms;
  late final JwxtCurriculumClient curriculum;
  late final JwxtScoreClient scores;
  late final AcademicSnapshotStorage academicSnapshots;
  late final ScorePlannerStorage scorePlanner;
  late final NavigationStateStorage navigationState;
  late final JwxtStudentCalendarClient studentCalendar;
  late final CalendarAcademicStorage calendarAcademic;
  late final CalendarNotesStorage calendarNotes;
  late final WechatCalendarClient wechatCalendar;
  late final MobileApplicationDirectoryClient mobileApplications;
  late final CampusApplicationDirectory campusApplications;
  final _campusApplicationCache = <(String, AuthMode), ({DateTime at, List<MobileApplication> items})>{};
  final _campusPending = <(String, AuthMode), Future<List<MobileApplication>>>{};
  late final MobileApplicationLauncher mobileApplicationLauncher;
  late final WebSessionBridge webSessionBridge;
  late final CampusNetworkClient campusNetwork;
  late final ElectricityClient electricity;
  late final ElectricityStorage electricityStorage;
  late final SmartWorkClient smartWork;
  final Map<String, Future<SmartWorkPersonalLoadResult>>
  _smartWorkSectionPending = {};
  final Map<String, Future<SmartWorkPersonalLoadResult>> _smartWorkAutoPending =
      {};
  final Map<String, int> _smartWorkFreshnessGenerations = {};
  final _refreshPolicy = Object();
  AppSettings get _cacheSettings =>
      Zone.current[_refreshPolicy] as AppSettings? ?? _calendarInterfaceSettings;
  Duration get _smartWorkCacheFreshness =>
      Duration(minutes: _cacheSettings.smartWorkCacheMinutes);
  Duration get _mobileAppsCacheFreshness =>
      Duration(minutes: _cacheSettings.mobileAppsCacheMinutes);
  final Map<String, List<MobileApplication>> _mobileAppsEnrichedMemory = {};
  final Map<String, Future<List<MobileApplication>>> _mobileAppsPending = {};
  final Map<String, Future<List<SmartWorkServiceMenuItem>>>
  _serviceMenuPending = {};
  final Map<String, Future<List<SmartWorkPersonalMenuItem>>>
  _personalMenuPending = {};
  bool get _smartWorkCachePersistent => _cacheSettings.smartWorkCachePersistent;
  bool get _mobileAppsCachePersistent => _cacheSettings.mobileAppsCachePersistent;
  // 「缓存方式」开启时获取时间戳的持久化存储（内存映射优先，其次本机存储）。
  static const _fetchedAtPrefix = 'ecjtu.cache.fetchedAt.';
  final Map<String, DateTime> _fetchedAtMemory = <String, DateTime>{};
  late final NoticesCalendarClient noticesCalendar;
  late final MobileMessagesClient mobileMessages;

  AppSettings _calendarInterfaceSettings = const AppSettings();
  void configureNetwork(AppSettings settings) {
    _calendarInterfaceSettings = settings;
    noticesCalendar.contentCacheLifetime = Duration(
      minutes: settings.noticeCacheMinutes,
    );
    noticesCalendar.contentCachePersistent = settings.noticeCachePersistent;
    recovery.enabled = settings.autoRelogin;
    recovery.offline = settings.offlineMode;
    http.academicQueryLifetime = Duration(
      minutes: settings.academicCacheMinutes,
    );
    http.academicQueryPersistent = settings.academicCachePersistent;
    final creditLifetime = Duration(
      minutes: settings.cacheMinutesFor('curriculum'),
    );
    weixinCredits.cachePersistent = settings.cachePersistentFor('curriculum');
    jwxtCredits.cachePersistent = settings.cachePersistentFor('curriculum');
    weixinCredits.cacheLifetime = creditLifetime;
    jwxtCredits.cacheLifetime = creditLifetime;
    http.academicLifetimeFor = (feature) =>
        Duration(minutes: _cacheSettings.cacheMinutesFor(feature));
    http.academicPersistentFor = (feature) => _cacheSettings.cachePersistentFor(feature);
    final routeMode = settings.networkRouteMode;
    final proxyAddress = settings.httpProxy;
    if (const String.fromEnvironment('ECJTU_EDITION') == 'dev') {
      WindowsWebPane.syncDevelopmentBrowserProxy(
        switch (routeMode) {
          NetworkRouteMode.direct => 'direct',
          NetworkRouteMode.system => 'system',
          NetworkRouteMode.httpProxy => 'fixed_servers',
        },
        routeMode == NetworkRouteMode.httpProxy ? proxyAddress : '',
      );
    }
    http.configureNetwork(
      useSystemProxy: routeMode == NetworkRouteMode.system,
      httpProxy: routeMode == NetworkRouteMode.httpProxy ? proxyAddress : '',
    );
  }

  final _academicFetchedThisSession = <String, DateTime>{};
  final _fetchedThisSession = <String>{};
  DateTime? academicCacheFetchedAt(
    String studentId, {
    required bool persistent,
  }) =>
      _academicFetchedThisSession[studentId] ??
      (persistent
          ? cachedFetchedAt('academic|$studentId', persistent: true)
          : null);
  Future<void> recordAcademicFetch(
    String studentId, {
    required bool persistent,
  }) async {
    if (_cacheSettings.academicCacheMinutes <= 0) {
      _academicFetchedThisSession.remove(studentId);
      return clearFetchedAt('academic|$studentId');
    }
    _academicFetchedThisSession[studentId] = DateTime.now();
    await recordFetchedAt('academic|$studentId', persistent: persistent);
  }

  /// 读取持久化的获取时间戳；「缓存方式」关闭时仅用内存值。
  DateTime? cachedFetchedAt(String key, {required bool persistent}) {
    if (!persistent && !_fetchedThisSession.contains(key)) return null;
    final stamp = _fetchedAtMemory[key];
    return stamp != null && stamp.isAfter(DateTime.now()) ? null : stamp;
  }

  DateTime? examCacheTime(String studentId, ExamSources sources, {required bool persistent}) {
    final stamp = cachedFetchedAt(sources.cacheKey(studentId), persistent: persistent);
    final fetched = sources.active.updatedAt;
    if (stamp == null || fetched == null ||
        fetched.millisecondsSinceEpoch > stamp.millisecondsSinceEpoch) return null;
    return fetched;
  }

  /// 记录获取时间戳；「缓存方式」开启时写入本机存储供重启后恢复。
  Future<void> recordFetchedAt(
    String key, {
    required bool persistent,
    DateTime? fetchedAt,
  }) async {
    if (!_cacheEnabled(_cacheSettings, key)) {
      await clearFetchedAt(key);
      return;
    }
    final now = fetchedAt ?? DateTime.now();
    _fetchedAtMemory[key] = now;
    _fetchedThisSession.add(key);
    try {
      final preferences = await SharedPreferences.getInstance();
      if (_fetchedAtMemory[key] != now) return;
      if (!persistent) {
        final diskKey = '$_fetchedAtPrefix$key';
        if (preferences.containsKey(diskKey)) await preferences.remove(diskKey);
        return;
      }
      await preferences.setInt(
        '$_fetchedAtPrefix$key',
        now.millisecondsSinceEpoch,
      );
    } catch (_) {}
  }

  /// 手动获取成功后按当前持久化设置更新时间戳。
  Future<void> resetFetchedAt(String key, {required bool persistent}) =>
      recordFetchedAt(key, persistent: persistent);

  Future<void> clearFetchedAt(String key) async {
    if (key.isEmpty) return;
    final group = key.endsWith('|');
    bool matches(String value) => group ? value.startsWith(key) : value == key;
    _fetchedAtMemory.removeWhere((name, _) => matches(name));
    _fetchedThisSession.removeWhere(matches);
    try {
      final preferences = await SharedPreferences.getInstance();
      final candidates = group
          ? preferences.getKeys().where((k) => k.startsWith('$_fetchedAtPrefix$key'))
          : ['$_fetchedAtPrefix$key'];
      for (final diskKey in candidates) {
        if (preferences.containsKey(diskKey) &&
            !_fetchedThisSession.contains(diskKey.substring(_fetchedAtPrefix.length))) {
          await preferences.remove(diskKey);
        }
      }
    } catch (_) {}
  }

  static bool _stampForAccount(String key, String id) {
    final parts = key.split('|');
    if (parts.length < 2 || id.isEmpty) return false;
    return switch (parts.first) {
      'mobileApps' || 'smartWorkServiceMenu' => parts.last == id,
      _ => parts[1] == id,
    };
  }

  static bool _cacheEnabled(AppSettings settings, String key) {
    final feature = key.split('|').first;
    if (feature.startsWith('academic.')) {
      return settings.cacheMinutesFor(feature.substring('academic.'.length)) > 0;
    }
    if (feature.startsWith('smartWork')) return settings.smartWorkCacheMinutes > 0;
    return switch (feature) {
      'calendar' || 'customCalendar' => settings.calendarCacheMinutes > 0,
      'mobileApps' => settings.mobileAppsCacheMinutes > 0,
      'academic' => settings.academicCacheMinutes > 0,
      _ => true,
    };
  }

  static bool _keepStamp(AppSettings settings, String key) {
    if (!_cacheEnabled(settings, key)) return false;
    final feature = key.split('|').first;
    if (feature.startsWith('academic.')) {
      final field = switch (feature.substring('academic.'.length)) {
        'creditRequirements' => 'curriculum',
        'publishedScoreHistory' => 'scores',
        final field => field,
      };
      return settings.cachePersistentFor(field);
    }
    if (feature.startsWith('smartWork')) return settings.smartWorkCachePersistent;
    return switch (feature) {
      'calendar' || 'customCalendar' => settings.calendarCachePersistent,
      'mobileApps' => settings.mobileAppsCachePersistent,
      'academic' => settings.academicCachePersistent,
      _ => true,
    };
  }

  Future<void> restoreFetchedAt(String keyPrefix, {String? studentId}) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      for (final key in preferences.getKeys().where(
        (key) => key.startsWith('$_fetchedAtPrefix$keyPrefix'),
      )) {
        final cacheKey = key.substring(_fetchedAtPrefix.length);
        if ((studentId != null && !_stampForAccount(cacheKey, studentId)) ||
            _fetchedThisSession.contains(cacheKey) ||
            !_keepStamp(_calendarInterfaceSettings, cacheKey)) continue;
        final millis = preferences.getInt(key);
        if (millis != null) {
          _fetchedAtMemory[cacheKey] = DateTime.fromMillisecondsSinceEpoch(millis);
        }
      }
    } catch (_) {}
  }

  Future<void> updateCacheRetention(
    String id,
    AppSettings previous,
    AppSettings current,
  ) async {
    if (id.isEmpty) return;
    final noticesDisabled = previous.noticeCacheMinutes > 0 &&
        current.noticeCacheMinutes <= 0;
    final noticesOff = previous.noticeCachePersistent && !current.noticeCachePersistent;
    final academicChanged =
        current.academicCachePersistent != previous.academicCachePersistent ||
        current.academicCacheMinutes != previous.academicCacheMinutes ||
        !mapEquals(current.academicFeatureCacheMinutes, previous.academicFeatureCacheMinutes) ||
        !mapEquals(current.academicFeatureCachePersistent, previous.academicFeatureCachePersistent);
    if (!noticesDisabled && !noticesOff && !academicChanged &&
        current.smartWorkCachePersistent == previous.smartWorkCachePersistent &&
        current.mobileAppsCachePersistent == previous.mobileAppsCachePersistent &&
        current.calendarCachePersistent == previous.calendarCachePersistent &&
        current.smartWorkCacheMinutes == previous.smartWorkCacheMinutes &&
        current.mobileAppsCacheMinutes == previous.mobileAppsCacheMinutes &&
        current.calendarCacheMinutes == previous.calendarCacheMinutes) {
      return;
    }
    bool disabled(String feature) =>
        previous.cacheMinutesFor(feature) > 0 && current.cacheMinutesFor(feature) <= 0;
    bool diskDisabled(String feature) =>
        previous.cachePersistentFor(feature) && !current.cachePersistentFor(feature);
    if (current.academicCacheMinutes <= 0) _academicFetchedThisSession.remove(id);
    bool drop(String name) =>
        _stampForAccount(name, id) &&
        (!_cacheEnabled(current, name) ||
            (!_fetchedThisSession.contains(name) && !_keepStamp(current, name)));
    _fetchedAtMemory.removeWhere((name, _) => drop(name));
    _fetchedThisSession.removeWhere((name) => _stampForAccount(name, id) &&
        !_cacheEnabled(current, name));

    final clears = <Future<void>>[
      if (academicChanged)
        http.updateAcademicRetention(id, disabled: disabled, diskDisabled: diskDisabled),
      if (noticesDisabled)
        noticesCalendar.invalidateContent(id)
      else if (noticesOff)
        noticesCalendar.dropPersistentContent(id),
    ];
    final preferences = await SharedPreferences.getInstance();
    for (final key in preferences.getKeys()) {
      if (!key.startsWith(_fetchedAtPrefix)) continue;
      final name = key.substring(_fetchedAtPrefix.length);
      if (_stampForAccount(name, id) && !_keepStamp(current, name)) {
        clears.add(preferences.remove(key));
      }
    }
    if (disabled('curriculum') || diskDisabled('curriculum')) {
      final wechat = await _creditSourceFor(id);
      for (final key in _creditCacheKeys(id, wechat)) {
        if (preferences.containsKey('$key.fetchedAt')) {
          clears.add(preferences.remove('$key.fetchedAt'));
        }
      }
    }
    await Future.wait(clears);
  }

  late final EnhancementStorage enhancements;
  late final SettingsStorage settingsStorage;
  AccountRefreshState _accountRefreshState = const AccountRefreshState();
  AccountIdentity? get activeAccount => authentication.activeAccount;

  /// 当前登录账号的校园网凭据（学号 + 智慧交大密码），供校园网登录默认值。
  Future<({String account, String password})?> currentCampusIdentity() async {
    final account = authentication.activeAccount;
    if (account == null) return null;
    final password = await authentication.readSavedSmartWorkPassword(
      account.studentId,
    );
    if (password == null || password.isEmpty) return null;
    return (account: account.studentId, password: password);
  }

  Future<AccountRefreshState> readAccountRefreshStatus() async =>
      _accountRefreshState;

  bool get isDemoAccount => DemoAccounts.contains(activeAccount?.studentId);
  int get demoAccountIndex => DemoAccounts.index(activeAccount?.studentId);
  MobileMessagesResult? _demoMessages;
  final _demoReadNotificationGroups = <String>{};

  (String, AuthMode)? _creditSession;

  set activeAccount(AccountIdentity? value) {
    final session = value == null ? null : (value.studentId, value.authMode);
    if (_creditSession != session) {
      _creditSnapshot = null;
      _creditSession = session;
      _creditRequestRevision++;
      weixinCredits.resetSession();
      jwxtCredits.resetSession();
    }
    http.networkDisabled = DemoAccounts.contains(value?.studentId);
    authentication.activeAccount = value;
  }

  Future<AuthenticationSnapshot> restoreAuthentication({
    bool offline = false,
  }) async {
    var preferred = await authentication.accounts.active();
    if (useLocalCatalog && preferred == null) {
      preferred = await authentication.accounts.upsert(DemoAccounts.identity(1));
    }
    if (preferred != null &&
        DemoAccounts.contains(preferred.studentId) &&
        !await authentication.accounts.isSignedOut(preferred.studentId) &&
        (useLocalCatalog ||
            await authentication.hasSavedPassword(
              preferred.studentId,
              preferred.authMode,
            ))) {
      activeAccount = preferred;
      _demoMessages = DemoAccounts.messages(demoAccountIndex);
      return AuthenticationSnapshot(
        status: offline
            ? AuthenticationStatus.offline
            : AuthenticationStatus.authenticated,
        account: preferred,
        preferredAccount: preferred,
      );
    }
    if (useLocalCatalog || DemoAccounts.contains(preferred?.studentId)) {
      activeAccount = null;
      return AuthenticationSnapshot(
        status: AuthenticationStatus.needsLogin,
        preferredAccount: preferred,
      );
    }
    final snapshot = await authentication.restore(offline: offline);
    activeAccount = authentication.activeAccount;
    return snapshot;
  }

  Future<AccountIdentity?> restoreOfflineAccount() async {
    final account = await authentication.restoreOfflineAccount();
    activeAccount = account;
    return account;
  }

  Future<List<AccountIdentity>> readAccounts() => authentication.readAccounts();

  Future<AccountIdentity?> readPreferredAccount() =>
      authentication.accounts.active();

  Future<AccountIdentity> _persistIdentity(AccountIdentity identity) async {
    final reconciliation = await authentication.reconcileIdentity(identity);
    final alias = reconciliation.aliasStudentId;
    if (alias.isNotEmpty) {
      await academicSnapshots.merge(identity.studentId, alias);
      await scorePlanner.merge(identity.studentId, alias);
      await calendarAcademic.merge(identity.studentId, alias);
      await calendarNotes.merge(identity.studentId, alias);
      await electricityStorage.merge(identity.studentId, alias);
      await smartWork.mergeCached(identity.studentId, alias);
      await mobileMessages.mergeCached(identity.studentId, alias);
      await noticesCalendar.mergeCached(identity.studentId, alias);
      await mobileApplications.mergeCached(identity.studentId, alias);
      await navigationState.merge(identity.studentId, alias);
      await enhancements.merge(identity.studentId, alias);
      await settingsStorage.merge(identity.studentId, alias);
      await PhysicsStorageScope.mergeAll(identity.studentId, alias);
    }
    return reconciliation.identity;
  }

  Future<AcademicSnapshotBundle> readAcademicSnapshot(String studentId) {
    if (DemoAccounts.contains(studentId)) {
      final index = DemoAccounts.index(studentId);
      return Future.value(
        AcademicSnapshotBundle(
          arrangement: DemoAccounts.arrangement(index),
          scores: DemoAccounts.scores(index),
          curriculum: DemoAccounts.curriculum(index),
        ),
      );
    }
    return academicSnapshots.read(studentId);
  }

  Future<CalendarAcademicState> readCalendarAcademicState(
    String studentId,
  ) async {
    final state = await calendarAcademic.read(studentId);
    teachingWeeks.restore(studentId, state, DateTime.now());
    return state;
  }

  Future<CalendarAcademicState> saveCalendarAcademicAnchor(
    String studentId,
    CalendarAcademicAnchor anchor, {
    bool setCurrentTerm = false,
  }) {
    return calendarAcademic.saveAnchor(
      studentId,
      anchor,
      setCurrentTerm: setCurrentTerm,
    );
  }

  Future<CalendarAcademicState> saveCalendarAcademicTerm(
    String studentId,
    String term,
  ) {
    return calendarAcademic.saveCurrentTerm(studentId, term);
  }

  Future<void> writeAcademicSnapshot(
    String studentId, {
    required ArrangementSnapshot arrangement,
    required ScoreSnapshot scores,
    required CurriculumSnapshot curriculum,
  }) {
    return academicSnapshots.write(
      studentId,
      arrangement: arrangement,
      scores: scores,
      curriculum: curriculum,
    );
  }

  Future<AccountIdentity?> setCalendarUrl(String calendarUrl) async {
    final account = activeAccount;
    if (account == null) return null;
    final updated = await authentication.setCalendarUrl(
      account.studentId,
      calendarUrl,
    );
    if (activeAccount?.studentId != account.studentId) return null;
    activeAccount = updated ?? activeAccount;
    if (updated != null &&
        WeixinCreditClient.extractWeiXinId(account.calendarUrl) !=
            WeixinCreditClient.extractWeiXinId(updated.calendarUrl)) {
      await Future.wait([
        clearFetchedAt('academic.scores|${account.studentId}'),
        clearFetchedAt('academic.scorePlanning|${account.studentId}'),
      ]);
    }
    return updated;
  }

  Future<AccountIdentity> switchAccount(String studentId) async {
    final identity = await authentication.switchAccount(studentId);
    activeAccount = identity;
    if (!WebViewRuntime.usesAccountProfiles) await webSessionBridge.clear();
    return identity;
  }

  Future<AccountIdentity?> removeAccount(
    String studentId, {
    bool remote = true,
    bool clearWebSession = true,
  }) async {
    final removed = studentId.trim();
    final removesLegacyPhysics = activeAccount?.studentId == removed;
    final chatJid = mobileMessages.chatCacheJid(removed);
    final wechat = await _creditSourceFor(removed);
    final identity = await authentication.removeAccount(
      removed,
      remote: remote,
    );
    await _clearAccountContent(removed, chatJid: chatJid, wechat: wechat);
    await electricityStorage.clearAccount(removed);
    await scorePlanner.clear(removed);
    await calendarAcademic.clear(removed);
    await enhancements.clearTemplates(removed);
    await settingsStorage.clear(removed);
    await PhysicsStorageScope.clearAccount(
      removed,
      clearLegacy: removesLegacyPhysics,
    );
    if (clearWebSession) await webSessionBridge.clear();
    activeAccount = identity;
    return identity;
  }

  Future<void>? _accountRemoval;

  Future<void> removeAllAccounts() {
    final existing = _accountRemoval;
    if (existing != null) return existing;
    activeAccount = null;
    authentication.activeAccount = null;
    late final Future<void> removal;
    removal = _removeAllAccounts().whenComplete(() {
      if (identical(_accountRemoval, removal)) _accountRemoval = null;
    });
    return _accountRemoval = removal;
  }

  Future<void> _removeAllAccounts() async {
    final accounts = await authentication.readAccounts();
    unawaited(authentication.logoutAccountsRemotely(accounts));
    for (final account in accounts) {
      await removeAccount(
        account.studentId,
        remote: false,
        clearWebSession: false,
      );
      activeAccount = null;
      authentication.activeAccount = null;
    }
    await authentication.signOut();
    await settingsStorage.resetMultiAccount();
    await webSessionBridge.clear();
    activeAccount = null;
  }

  Future<AccountIdentity?> logoutAccount(String studentId) async {
    final local = DemoAccounts.contains(studentId);
    final identity = await authentication.logoutAccount(studentId, remote: !local);
    if (identity == null) await settingsStorage.resetMultiAccount();
    if (!local) await webSessionBridge.clear();
    activeAccount = identity;
    return identity;
  }

  Future<List<AccountRefreshSummary>> refreshAllAccounts() async {
    invalidateCreditCaches();
    teachingWeeks.clear();
    _studentCalendarReads.clear();
    final accounts = await authentication.readAccounts();
    final original = activeAccount?.studentId;
    final schoolCalendarTask = _refreshSchoolCalendarDirectory();
    final result = <AccountRefreshSummary>[];
    final states = <String, AccountRefreshSummary>{
      for (final account in accounts)
        account.studentId: AccountRefreshSummary(
          studentId: account.studentId,
          label: account.studentName.isEmpty
              ? account.studentId
              : account.studentName,
          authMode: account.authMode,
          status: AccountRefreshStatus.waiting,
          message: '等待更新',
        ),
    };
    _publishAccountRefreshState(
      running: true,
      activeStudentId: '',
      accounts: states,
    );

    void updateState(
      AccountIdentity account,
      AccountRefreshStatus status,
      String message,
    ) {
      states[account.studentId] = AccountRefreshSummary(
        studentId: account.studentId,
        label: account.studentName.isEmpty
            ? account.studentId
            : account.studentName,
        authMode: account.authMode,
        status: status,
        message: message,
      );
      _publishAccountRefreshState(
        running: true,
        activeStudentId: account.studentId,
        accounts: states,
      );
    }

    for (final account in accounts) {
      final label = account.studentName.isEmpty
          ? account.studentId
          : account.studentName;
      if (account.authMode == AuthMode.jwxt) {
        updateState(account, AccountRefreshStatus.skipped, '教务系统模式，已跳过');
        result.add(
          AccountRefreshSummary(
            studentId: account.studentId,
            label: label,
            authMode: account.authMode,
            status: AccountRefreshStatus.skipped,
            message: '教务系统模式，已跳过',
          ),
        );
        continue;
      }
      if (!await authentication.hasSavedPassword(
        account.studentId,
        account.authMode,
      )) {
        updateState(account, AccountRefreshStatus.needsLogin, '需要输入密码');
        result.add(
          AccountRefreshSummary(
            studentId: account.studentId,
            label: label,
            authMode: account.authMode,
            status: AccountRefreshStatus.needsLogin,
            message: '需要输入密码',
          ),
        );
        continue;
      }
      try {
        updateState(account, AccountRefreshStatus.login, '正在登录');
        final identity = await authentication.loginSaved(account.studentId);
        activeAccount = identity;
        updateState(identity, AccountRefreshStatus.syncing, '正在同步数据');
        final id = identity.studentId;
        final generation = academicSnapshots.cacheGeneration(id);
        bool snapshotCurrent() => generation == academicSnapshots.cacheGeneration(id);
        final settings = await settingsStorage.read(identity.studentId);
        await runZoned(() async {
          final academicState = await calendarAcademic.read(identity.studentId);
          final previous = await academicSnapshots.read(id);
          for (final feature in ['schedule', 'scores']) {
            http.invalidateAcademicFeature(feature, studentId: id);
          }
          Object? syncError;
          Future<T?> attempt<T>(Future<T> request) async {
            try {
              return await request;
            } catch (error) {
              syncError ??= error;
              return null;
            }
          }
          final refreshed = await Future.wait<Object?>([
            attempt(arrangement.load(
              studentId: id,
              terms: {
                ...previous.arrangement.scheduleTerms,
                ...previous.arrangement.registrationTerms,
              },
              currentTerm: CalendarContextResolver.academicTermForDate(DateTime.now()),
              currentWeek: _refreshCurrentWeek(settings, academicState),
            )),
            attempt(scores.load(studentId: id)),
            attempt(smartWork.autoLoginOnly(studentId: id)),
          ]);
          final schedule = refreshed[0] as ArrangementLoadResult? ??
              const ArrangementLoadResult(snapshot: ArrangementSnapshot());
          final grades = refreshed[1] as ScoreLoadResult? ??
              const ScoreLoadResult(snapshot: ScoreSnapshot());
          if (snapshotCurrent() &&
              (schedule.scheduleComplete || schedule.registrationTermsRead.isNotEmpty ||
                  grades.complete)) {
            await academicSnapshots.write(
              id,
              arrangement: schedule.applyTo(previous.arrangement),
              scores: grades.complete
                  ? mergeScoreSnapshots(
                      previous.scores,
                      grades.snapshot,
                      replaceRecords: grades.snapshot.records.isNotEmpty,
                    )
                  : previous.scores,
              curriculum: previous.curriculum,
            );
            for (final feature in [
              if (schedule.scheduleComplete) ...['schedule', 'scorePlanning'],
              if (grades.complete) 'scores',
            ]) {
              if (!snapshotCurrent()) break;
              await recordFetchedAt(
                'academic.$feature|$id',
                persistent: settings.cachePersistentFor(feature),
              );
            }
            if (schedule.scheduleComplete && snapshotCurrent()) {
              await _persistBatchAcademicContext(id, schedule.snapshot, settings);
            }
          }
          if (syncError != null) throw syncError!;
          await _refreshWorkbenchCaches(identity);
          if (!schedule.scheduleComplete || !grades.complete) {
            final failures = [...schedule.failures, ...grades.failures];
            throw StateError(failures.isEmpty ? '成绩获取失败' : failures.join('、'));
          }
        }, zoneValues: {_refreshPolicy: settings});
        result.add(
          AccountRefreshSummary(
            studentId: account.studentId,
            label: label,
            authMode: account.authMode,
            status: AccountRefreshStatus.success,
            message: '更新完成',
          ),
        );
        updateState(identity, AccountRefreshStatus.success, '更新完成');
      } catch (error) {
        updateState(
          account,
          AccountRefreshStatus.failed,
          _refreshErrorText(error),
        );
        result.add(
          AccountRefreshSummary(
            studentId: account.studentId,
            label: label,
            authMode: account.authMode,
            status: AccountRefreshStatus.failed,
            message: _refreshErrorText(error),
          ),
        );
      }
    }
    await schoolCalendarTask;
    if (original != null && original.isNotEmpty) {
      try {
        final restored = await authentication.switchAccount(original);
        activeAccount = restored;
      } catch (_) {}
    } else {
      await webSessionBridge.clear();
      activeAccount = null;
    }
    _publishAccountRefreshState(
      running: false,
      activeStudentId: '',
      accounts: states,
    );
    return result;
  }

  Future<void> _refreshSchoolCalendarDirectory() async {
    if (!BusinessAccess.calendar) return;
    try {
      await noticesCalendar.loadSchoolCalendars(force: true);
    } catch (_) {
      // The shared school-calendar cache is optional for an account refresh.
    }
  }

  Future<void> _refreshWorkbenchCaches(AccountIdentity identity) async {
    if (identity.authMode == AuthMode.mobile) {
      try {
        await _loadMobileApplications(offline: false, force: true);
      } catch (_) {
        // Keep the account refresh result when the optional directory is unavailable.
      }
      return;
    }
    try {
      await loadSmartWorkServiceMenu(force: true);
    } catch (_) {
      // The personal workbench cache remains usable when the menu is unavailable.
    }
  }

  String? _refreshCurrentTerm(
    AppSettings settings,
    CalendarAcademicState academicState,
  ) {
    if (settings.manualCalendarFallback) {
      final manual = settings.manualSemester.trim();
      if (RegExp(r'^20\d{2}\.[12]$').hasMatch(manual)) return manual;
    }
    final stored = academicState.currentTerm.trim();
    if (RegExp(r'^20\d{2}\.[12]$').hasMatch(stored)) return stored;
    final inferred = CalendarContextResolver.academicTermForDate(
      DateTime.now(),
    );
    return RegExp(r'^20\d{2}\.[12]$').hasMatch(inferred) ? inferred : null;
  }

  int? _refreshCurrentWeek(
    AppSettings settings,
    CalendarAcademicState academicState,
  ) {
    if (settings.manualCalendarFallback) {
      return settings.manualWeek.clamp(1, 30).toInt();
    }
    return null;
  }

  Future<void> _persistBatchAcademicContext(
    String studentId,
    ArrangementSnapshot arrangementSnapshot,
    AppSettings settings,
  ) async {
    final term = arrangementSnapshot.currentTerm?.trim() ?? '';
    if (!RegExp(r'^20\d{2}\.[12]$').hasMatch(term)) return;

    if (!RegExp(r'^20\d{2}\.[12]$').hasMatch(settings.selectedScheduleTerm.trim())) {
      await settingsStorage.write(
        settings.copyWith(selectedScheduleTerm: term),
        studentId,
      );
    }

    var state = await calendarAcademic.saveCurrentTerm(studentId, term);
  }

  String _weekStartForTeachingWeek(DateTime date, int teachingWeek) {
    final normalized = DateTime(date.year, date.month, date.day);
    final monday = normalized.subtract(Duration(days: normalized.weekday - 1));
    final start = monday.subtract(Duration(days: (teachingWeek - 1) * 7));
    return '${start.year.toString().padLeft(4, '0')}-'
        '${start.month.toString().padLeft(2, '0')}-'
        '${start.day.toString().padLeft(2, '0')}';
  }

  Future<CaptchaChallenge> prepareJwxtLogin(String studentId) {
    return authentication.prepareJwxtLogin(studentId);
  }

  Future<AccountIdentity> login({
    required String studentId,
    required AuthMode authMode,
    String password = '',
    String captcha = '',
    bool remember = true,
    bool preserveSavedCredentials = false,
    bool updateSavedCredentials = false,
  }) async {
    await _accountRemoval;
    if (useLocalCatalog && !DemoAccounts.contains(studentId)) {
      throw StateError('未找到本地账号');
    }
    if (DemoAccounts.contains(studentId)) {
      if (password != DemoAccounts.password) throw StateError('密码不正确');
      final identity = DemoAccounts.identity(DemoAccounts.index(studentId))
          .copyWith(authMode: authMode);
      if (remember) {
        await authentication.credentials.save(
          studentId: studentId,
          authMode: authMode,
          password: password,
        );
      } else if (!preserveSavedCredentials) {
        await authentication.credentials.remove(studentId);
      }
      activeAccount = await authentication.accounts.upsert(identity);
      _demoMessages = DemoAccounts.messages(demoAccountIndex);
      await authentication.accounts.setSignedOut(studentId, false);
      return activeAccount!;
    }
    http.networkDisabled = false;
    _studentCalendarReads.clear();
    final identity = await authentication.login(
      studentId: studentId,
      authMode: authMode,
      password: password,
      captcha: captcha,
      remember: remember,
      preserveSavedCredentials: preserveSavedCredentials,
      updateSavedCredentials: updateSavedCredentials,
    );
    activeAccount = identity;
    await webSessionBridge.clear();
    return identity;
  }

  Future<AccountIdentity> loginSaved(String studentId) async {
    await _accountRemoval;
    if (DemoAccounts.contains(studentId)) {
      final accounts = await authentication.accounts.readAll();
      final mode = accounts.where((a) => a.studentId == studentId)
          .firstOrNull?.authMode ?? AuthMode.mobile;
      final saved = await authentication.credentials.read(studentId);
      return login(
        studentId: studentId,
        authMode: mode,
        password: saved?.passwordFor(mode) ?? '',
      );
    }
    http.networkDisabled = false;
    final identity = await authentication.loginSaved(studentId);
    activeAccount = identity;
    await webSessionBridge.clear();
    return identity;
  }

  Future<AccountIdentity> recoverActiveJwxtSession({
    bool manual = false,
    bool force = false,
  }) async {
    final account = activeAccount;
    if (account == null) throw StateError('请先登录');
    final identity = await authentication.recoverJwxtSession(
      account.studentId,
      manual: manual,
      force: force,
    );
    if (activeAccount?.studentId != account.studentId ||
        activeAccount?.authMode != account.authMode) {
      throw StateError('账户已变更');
    }
    final stored = await authentication.accounts.upsert(identity);
    if (activeAccount?.studentId != account.studentId ||
        activeAccount?.authMode != account.authMode) {
      throw StateError('账户已变更');
    }
    activeAccount = stored;
    return stored;
  }

  Future<void> _renewRejectedMobileNotice(String id) async {
    final revision = authentication.mobileAccountRevision;
    authentication.checkMobileAccount(id, revision);
    await authentication.ensureMobilePortalSession(id, force: true);
    authentication.checkMobileAccount(id, revision);
  }

  Future<bool> hasSavedPassword(String studentId, AuthMode authMode) {
    return authentication.hasSavedPassword(studentId, authMode);
  }

  Future<String> accountPasswordStatus(String studentId) async {
    final saved = await authentication.credentials.read(studentId);
    final cas = saved?.casPassword ?? '';
    final jwxt = saved?.jwxtPassword ?? '';
    if (cas.isEmpty || jwxt.isEmpty) return '两套独立系统的密码尚未完整保存';
    return cas == jwxt ? '两套独立系统的密码相同，已保存在本机' : '两套独立系统的密码不相同，已分别保存在本机';
  }

  Future<ExperimentCatalog?> readExperimentCatalog(String studentId) =>
      DemoAccounts.contains(studentId)
          ? Future.value(DemoAccounts.experiments(DemoAccounts.index(studentId)))
          : JwxtExperimentClient.readCached(studentId);

  Future<DateTime?> readExperimentSyncAt(String studentId) async {
    final preferences = await SharedPreferences.getInstance();
    return DateTime.tryParse(
      preferences.getString('ecjtu.experiments.syncedAt.$studentId') ?? '',
    );
  }

  Future<void> saveExperimentSyncAt(String studentId, DateTime value) async {
    final generation = academicSnapshots.cacheGeneration(studentId);
    final preferences = await SharedPreferences.getInstance();
    if (academicSnapshots.cacheGeneration(studentId) != generation) return;
    await preferences.setString(
      'ecjtu.experiments.syncedAt.$studentId',
      value.toIso8601String(),
    );
  }

  Future<bool> hasSavedSmartWorkPassword(String studentId) {
    return authentication.hasSavedPassword(studentId, AuthMode.cas);
  }

  Future<bool> isAccountSignedOut(String studentId) {
    return authentication.isSignedOut(studentId);
  }

  String _unavailable(RemoteFeature feature) => RemoteFeatures.current.description(feature);

  Future<MobileMessagesResult> loadMobileMessages({
    bool force = false,
    bool offline = false,
  }) async {
    if (!(BusinessAccess.allows(RemoteFeature.mail))) throw StateError(_unavailable(RemoteFeature.mail));
    if (isDemoAccount)
      return _demoMessages ??= DemoAccounts.messages(demoAccountIndex);
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      return Future.error(StateError('当前登录系统暂不提供消息'));
    }
    return mobileMessages.load(
      studentId: account.studentId,
      force: force,
      offline: offline || recovery.offline,
    );
  }

  Future<MobileMessage> loadMobileMessageDetail(
    String messageId, {
    bool offline = false,
  }) async {
    if (!(BusinessAccess.allows(RemoteFeature.mail))) throw StateError(_unavailable(RemoteFeature.mail));
    if (isDemoAccount)
      return (_demoMessages ??= DemoAccounts.messages(
        demoAccountIndex,
      )).messages.firstWhere((m) => m.id == messageId);
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      return Future.error(StateError('当前登录系统暂不提供消息'));
    }
    return mobileMessages.loadDetail(
      studentId: account.studentId,
      messageId: messageId,
      offline: offline || recovery.offline,
    );
  }

  void _checkMessagingSession(String studentId) {
    if (recovery.offline) throw const SessionRecoveryUnavailable('当前处于离线模式');
    if (activeAccount?.studentId != studentId ||
        activeAccount?.authMode != AuthMode.mobile) {
      throw StateError('账户已变更');
    }
  }

  Future<MobilePortalDirectory> loadMobileDirectory(String parentId) async {
    if (!(BusinessAccess.allows(RemoteFeature.contacts))) throw StateError(_unavailable(RemoteFeature.contacts));
    if (isDemoAccount)
      return DemoAccounts.directory(demoAccountIndex, parentId);
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      throw StateError('请先登录移动华交');
    }
    _checkMessagingSession(account.studentId);
    return mobileMessages.loadDirectory(
      studentId: account.studentId,
      parentId: parentId,
    );
  }

  Future<MobilePortalDirectory> loadMobileRecipientDirectory(
    String parentId,
  ) async {
    if (!(BusinessAccess.allows(RemoteFeature.contacts))) throw StateError(_unavailable(RemoteFeature.contacts));
    if (isDemoAccount)
      return DemoAccounts.directory(demoAccountIndex, parentId);
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      throw StateError('请先登录移动华交');
    }
    _checkMessagingSession(account.studentId);
    return mobileMessages.loadDirectory(
      studentId: account.studentId,
      parentId: parentId,
      recipientScope: true,
    );
  }

  Future<({String jid, String password})> loadMobileChatIdentity({
    bool force = false,
  }) async {
    if (!(BusinessAccess.allows(RemoteFeature.chatMessages))) throw StateError(_unavailable(RemoteFeature.chatMessages));
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      throw StateError('请先登录移动华交');
    }
    _checkMessagingSession(account.studentId);
    final revision = authentication.mobileAccountRevision;
    var snapshot = sessions.read(
      account.studentId,
      SessionPartition.mobilePortal,
    );
    if (force ||
        (snapshot.values['easep'] ?? '').isEmpty ||
        (snapshot.values['mobile_jid'] ?? '').isEmpty) {
      await authentication.ensureMobilePortalSession(
        account.studentId,
        force: true,
      );
      _checkMessagingSession(account.studentId);
      authentication.checkMobileAccount(account.studentId, revision);
      snapshot = sessions.read(
        account.studentId,
        SessionPartition.mobilePortal,
      );
    }
    final jid = snapshot.values['mobile_jid'] ?? '';
    final password = snapshot.values['easep'] ?? '';
    if (jid.isEmpty || password.isEmpty) throw StateError('聊天凭据未能获取，请重新登录移动华交');
    try {
      await mobileMessages.rememberChatCacheJid(account.studentId);
    } catch (_) {
      // A failed cache index write must not block chat sign-in.
    }
    _checkMessagingSession(account.studentId);
    authentication.checkMobileAccount(account.studentId, revision);
    final current = sessions.read(account.studentId, SessionPartition.mobilePortal);
    if (current.values['mobile_jid'] != jid || current.values['easep'] != password) {
      throw const AuthenticationException('账户已变更', code: 'ACCOUNT_CHANGED');
    }
    return (jid: jid, password: password);
  }

  Future<List<MobilePortalContact>> searchMobileContacts(String keyword) async {
    if (!(BusinessAccess.allows(RemoteFeature.contacts))) throw StateError(_unavailable(RemoteFeature.contacts));
    if (isDemoAccount)
      return DemoAccounts.contacts(
        demoAccountIndex,
      ).where((p) => p.name.contains(keyword)).toList();
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      throw StateError('请先登录移动华交');
    }
    _checkMessagingSession(account.studentId);
    return mobileMessages.searchContacts(
      studentId: account.studentId,
      keyword: keyword,
    );
  }

  Future<MobilePortalContact> loadMobileContact(String userId) async {
    if (!(BusinessAccess.allows(RemoteFeature.contacts))) throw StateError(_unavailable(RemoteFeature.contacts));
    if (isDemoAccount)
      return DemoAccounts.contacts(
        demoAccountIndex,
      ).firstWhere((p) => p.userId == userId);
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      throw StateError('请先登录移动华交');
    }
    _checkMessagingSession(account.studentId);
    return mobileMessages.loadContact(
      studentId: account.studentId,
      userId: userId,
    );
  }

  Future<MobileMessagesResult> sendMobileMessage(
    String title,
    String body,
    List<MobilePortalContact> recipients, {
    List<MobileMessageImage> images = const [],
  }) async {
    if (!(BusinessAccess.allows(RemoteFeature.sendMessages) && BusinessAccess.mail)) throw StateError(_unavailable(RemoteFeature.sendMessages));
    if (isDemoAccount) {
      final current = _demoMessages ??= DemoAccounts.messages(demoAccountIndex);
      return _demoMessages = current.copyWith(
        messages: [
          MobileMessage(
            id: 'out:local-${DateTime.now().microsecondsSinceEpoch}',
            title: title,
            body: body,
            preview: body,
            sent: true,
            sender: activeAccount!.studentName,
            recipient: recipients.map((p) => p.name).join('、'),
          ),
          ...current.messages,
        ],
      );
    }
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      throw StateError('请先登录移动华交');
    }
    _checkMessagingSession(account.studentId);
    return mobileMessages.sendMessage(
      studentId: account.studentId,
      title: title,
      body: body,
      recipients: recipients,
      images: images,
    );
  }

  Future<MobileMessagesResult> markMobileMessageRead(
    String messageId, {
    bool offline = false,
    Iterable<String> additionalIds = const [],
  }) async {
    if (!(BusinessAccess.allows(RemoteFeature.mail))) throw StateError(_unavailable(RemoteFeature.mail));
    if (isDemoAccount) {
      final ids = {messageId, ...additionalIds};
      final current = _demoMessages ??= DemoAccounts.messages(demoAccountIndex);
      return _demoMessages = current.copyWith(
        messages: [
          for (final message in current.messages)
            ids.contains(message.id) ? message.copyWith(read: true) : message,
        ],
      );
    }
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      return Future.error(StateError('当前登录系统暂不提供消息'));
    }
    return mobileMessages.markRead(
      studentId: account.studentId,
      messageId: messageId,
      additionalIds: additionalIds,
      offline: offline || recovery.offline,
      checkSession: () => _checkMessagingSession(account.studentId),
    );
  }

  Future<void> clearMobileMessagesCache([String? studentId, String? chatJid]) {
    return mobileMessages.clearCached(studentId, chatJid);
  }

  static String _publishedTermKey(String id) =>
      'ecjtu.academic.publishedTerms.$id';
  static String _historicalScoreRefreshKey(String id) =>
      'ecjtu.academic.refreshScoreHistory.$id';
  static String _historicalRegistrationRefreshKey(String id) =>
      'ecjtu.academic.refreshRegistrationHistory.$id';

  Future<void> scheduleHistoricalDataRefresh(String studentId) async {
    final preferences = await SharedPreferences.getInstance();
    final revision = DateTime.now().microsecondsSinceEpoch;
    await preferences.setInt(_historicalScoreRefreshKey(studentId), revision);
    await preferences.remove(_publishedTermKey(studentId));
    await preferences.remove('${_publishedTermKey(studentId)}.catalog');
    await preferences.setInt(
      _historicalRegistrationRefreshKey(studentId),
      revision,
    );
    for (final page in WxPage.values) {
      await preferences.remove('ecjtu.wx.full.v1.$studentId.${page.name}');
    }
    await http.clearArchivedAcademicQueries(studentId);
    for (final feature in const [
      'schedule',
      'exams',
      'retakes',
      'scores',
      'scoreDetails',
      'scorePlanning',
      'experiments',
      'curriculum',
    ]) {
      http.invalidateAcademicFeature(feature, studentId: studentId);
      await clearFetchedAt('academic.$feature|$studentId');
    }
    await clearFetchedAt(const ExamSources().cacheKey(studentId));
    await clearFetchedAt(const ExamSources(wechat: true).cacheKey(studentId));
    await clearFetchedAt('academic.scoreDetails|$studentId');
    await clearFetchedAt('academic.publishedScoreHistory|$studentId');
    await invalidateSmartWorkFreshness(studentId);
    invalidateCreditCaches();
    teachingWeeks.clear(studentId);
  }

  Future<List<RegistrationRecord>> loadPlanningRegistrations(
    String studentId, {
    required Iterable<String> terms,
    required String? currentTerm,
    required List<RegistrationRecord> historical,
  }) async {
    if (!(BusinessAccess.allows(RemoteFeature.scorePlanning))) throw StateError(_unavailable(RemoteFeature.scorePlanning));
    final preferences = await SharedPreferences.getInstance();
    final refreshKey = _historicalRegistrationRefreshKey(studentId);
    final refresh = preferences.getInt(refreshKey);
    if (refresh == null) {
      final fast = await _wxCourses(studentId, currentTerm, terms, historical);
      if (fast != null) return fast;
    }
    final records = await arrangement.loadRegistrations(
      studentId,
      terms: terms,
      currentTerm: currentTerm,
      historical: historical,
      refreshHistorical: refresh != null || historical.isEmpty,
    );
    if (refresh != null && preferences.getInt(refreshKey) == refresh) {
      await preferences.remove(refreshKey);
    }
    return records;
  }

  Future<String?> _creditSourceFor(String id) async {
    final current = activeAccount;
    if (current != null && current.studentId == id) {
      return WeixinCreditClient.extractWeiXinId(current.calendarUrl)?.trim();
    }
    for (final account in await readAccounts()) {
      if (account.studentId == id) {
        return WeixinCreditClient.extractWeiXinId(account.calendarUrl)?.trim();
      }
    }
    return null;
  }

  Future<int> clearCacheForAccount(String studentId) async {
    final target = studentId.trim();
    if (target.isEmpty) return 0;
    final preferences = await SharedPreferences.getInstance();
    final before = preferences.getKeys();
    await _clearAccountContent(target, wechat: await _creditSourceFor(target));
    await noticesCalendar.clearSchoolCalendarCache();
    return before.difference(preferences.getKeys()).length;
  }

  static Iterable<String> _creditCacheKeys(String target, String? wechat) sync* {
    yield 'ecjtu.jwxt.secondaryCredits.$target';
    if (wechat != null && wechat.isNotEmpty) {
      yield 'ecjtu.weixin.credits.$wechat';
      yield 'ecjtu.weixin.secondaryCredits.$wechat';
    }
  }

  Future<void> _clearAccountContent(
    String target, {
    String? chatJid,
    String? wechat,
  }) async {
    if (target.isEmpty) return;
    emptyClassrooms.clearAccount(target);
    _academicFetchedThisSession.remove(target);
    _fetchedAtMemory.removeWhere((key, _) => _stampForAccount(key, target));
    _fetchedThisSession.removeWhere((key) => _stampForAccount(key, target));
    if (activeAccount?.studentId == target) invalidateCreditCaches();
    final invalidate = invalidateSmartWorkFreshness(target, clearDirectories: true);
    final requests = http.clearAcademicQueryCacheForAccount(target);
    final calendar = clearCalendarCacheForAccount(target);
    final notices = noticesCalendar.clearCached(target);
    final messages = clearMobileMessagesCache(target, chatJid);
    final snapshot = academicSnapshots.clear(target);
    final personal = smartWork.clearCached(target);
    await Future.wait<void>([
      invalidate, requests, calendar, notices, messages, snapshot, personal,
    ]);
    await electricityStorage.clearSnapshot(target);
    await navigationState.clear(target);

    final preferences = await SharedPreferences.getInstance();
    final creditKeys = _creditCacheKeys(target, wechat);
    final keys = <String>{
      for (final page in WxPage.values) ...[
        'ecjtu.wx.full.v1.$target.${page.name}',
        'ecjtu.wx.full.v1.$target.${page.name}.empty',
        'ecjtu.wx.full.v1.$target.${page.name}.source',
        'ecjtu.wx.full.v1.$target.${page.name}.terms',
      ],
      for (final key in creditKeys) ...[key, '$key.fetchedAt'],
      _publishedTermKey(target),
      '${_publishedTermKey(target)}.catalog',
      'ecjtu.experiments.catalog.$target',
      'ecjtu.experiments.syncedAt.$target',
      for (final key in preferences.getKeys())
        if (key.startsWith(_fetchedAtPrefix) &&
            _stampForAccount(key.substring(_fetchedAtPrefix.length), target) &&
            !_fetchedThisSession.contains(key.substring(_fetchedAtPrefix.length))) key,
    };
    for (final key in keys) {
      if (preferences.containsKey(key)) await preferences.remove(key);
    }
  }

  Future<void> signOut() async {
    await authentication.signOut();
    await webSessionBridge.clear();
    activeAccount = null;
  }

  Future<void> switchAuthMode(AuthMode authMode) async {
    if (isDemoAccount) {
      activeAccount = activeAccount!.copyWith(authMode: authMode);
      await authentication.accounts.upsert(activeAccount!);
      return;
    }
    await authentication.switchAuthMode(authMode);
    activeAccount = authentication.activeAccount;
  }

  bool _hasJwxtSession(AccountIdentity? account) {
    if (account == null) return false;
    if (DemoAccounts.contains(account.studentId)) return true;
    final session = sessions.read(account.studentId, SessionPartition.jwxt);
    return session.cookies.isNotEmpty || session.values.isNotEmpty;
  }

  bool get jwxtSessionAvailable => _hasJwxtSession(activeAccount);

  bool get smartWorkAuthenticated {
    if (isDemoAccount) return true;
    final account = activeAccount;
    return account != null && smartWork.hasSession(account.studentId);
  }

  Future<SmartWorkSessionSnapshot> readSmartWorkSessionStatus({
    bool verify = false,
  }) async {
    if (isDemoAccount)
      return SmartWorkSessionSnapshot(
        studentId: activeAccount!.studentId,
        authenticated: true,
      );
    final account = activeAccount;
    if (account == null) return const SmartWorkSessionSnapshot();
    return smartWork.sessionStatus(account.studentId, verify: verify);
  }

  Future<SmartWorkPersonalLoadResult> loginSmartWork({
    bool force = false,
  }) async {
    if (isDemoAccount)
      return SmartWorkPersonalLoadResult(
        snapshot: DemoAccounts.smartWork(demoAccountIndex),
      );
    final account = activeAccount;
    if (account == null) throw StateError('请先登录');
    await smartWork.login(account.studentId, force: force);
    return SmartWorkPersonalLoadResult(
      snapshot: await smartWork.readCached(account.studentId),
      fetchedSections: const {},
    );
  }

  Future<SmartWorkPersonalLoadResult> autoLoginSmartWork() {
    final account = activeAccount;
    if (account == null) return Future.error(StateError('请先登录'));
    final id = account.studentId;
    final key = '$id|${smartWork.cacheGeneration(id)}';
    return _smartWorkAutoPending.putIfAbsent(key, () async {
      try {
        if (isDemoAccount) {
          return SmartWorkPersonalLoadResult(snapshot: DemoAccounts.smartWork(demoAccountIndex));
        }
        return await smartWork.autoLoginOnly(studentId: id);
      } finally {
        _smartWorkAutoPending.remove(key);
      }
    });
  }

  Future<void> establishSecondarySessions({
    bool force = false,
    Set<SessionPartition>? ready,
  }) async {
    final account = activeAccount;
    if (account == null || isDemoAccount) return;
    await recovery.runInitialAuthentication(() async {
      authentication.onLoginActivity?.call(account.authMode.displayName);
      try {
        if (account.authMode == AuthMode.jwxt) {
          final result = await authentication.jwxt.verifySession(
            account.studentId,
          );
          if (!result.isSuccess) {
            throw const AuthenticationException(
              '请重新登录教务系统',
              code: 'CAPTCHA_REQUIRED',
            );
          }
          ready?.add(SessionPartition.jwxt);
          return;
        }
        bool current() => activeAccount?.studentId == account.studentId &&
            activeAccount?.authMode == account.authMode;
        Object? failure;
        StackTrace? trace;
        Future<void> establish(SessionPartition partition, Future<void> Function() run) async {
          if (!current()) return;
          try {
            await run();
            if (current()) ready?.add(partition);
          } catch (error, stack) {
            if (partition == SessionPartition.cas &&
                account.authMode == AuthMode.mobile &&
                error is AuthenticationException && error.code == 'MISSING_PASSWORD') {
              return;
            }
            failure ??= error;
            trace ??= stack;
          }
        }
        if (account.authMode == AuthMode.mobile) {
          await establish(SessionPartition.mobilePortal, () async {
            await authentication.ensureMobilePortalSession(account.studentId, force: force);
          });
        } else {
          await establish(SessionPartition.cas, () async {
            await authentication.ensureCasPortalSession(account.studentId, force: force);
          });
        }
        await establish(SessionPartition.jwxt, () async {
          await authentication.recoverJwxtSession(account.studentId, force: force);
        });
        await establish(SessionPartition.smartWork, () async {
          authentication.onLoginActivity?.call('智慧学工');
          await smartWork.login(account.studentId, force: force);
        });
        if (account.authMode == AuthMode.mobile) {
          await establish(SessionPartition.cas, () async {
            authentication.onLoginActivity?.call('网页版');
            await authentication.ensureCasPortalSession(account.studentId, force: force);
          });
        }
        if (failure != null) Error.throwWithStackTrace(failure!, trace!);
      } finally {
        authentication.onLoginActivity?.call(null);
      }
    });
  }

  Future<ArrangementLoadResult> loadArrangement({
    ArrangementSnapshot previous = const ArrangementSnapshot(),
    Iterable<String> terms = const <String>[],
    String? currentTerm,
    int? currentWeek,
    bool includeSchedule = true,
    bool includeExams = false,
    bool includeRetakes = false,
  }) async {
    includeSchedule = includeSchedule && BusinessAccess.allows(RemoteFeature.schedule);
    includeExams = includeExams && BusinessAccess.allows(RemoteFeature.exams);
    includeRetakes = includeRetakes && BusinessAccess.allows(RemoteFeature.retakes);
    if (!includeSchedule && !includeExams && !includeRetakes) {
      return ArrangementLoadResult(snapshot: previous);
    }
    if (isDemoAccount)
      return Future.value(
        ArrangementLoadResult(
          snapshot: DemoAccounts.arrangement(demoAccountIndex).copyWith(
            schedules: includeSchedule ? null : [],
            registrations: includeSchedule ? null : [],
            exams: DemoAccounts.arrangement(demoAccountIndex).exams
                .where(
                  (item) => item.type == ExamArrangementType.regular
                      ? includeExams
                      : includeRetakes,
                )
                .toList(),
          ),
          registrationAvailable: includeSchedule,
          examAvailable: includeExams,
          retakeAvailable: includeRetakes,
        ),
      );
    final account = activeAccount;
    final sources = includeExams && !includeSchedule && !includeRetakes
        ? previous.examSources ?? ExamSources(
            wechat: _cacheSettings.useWechatFor(
              AcademicSourceFeature.exams, linked: hasWechatCalendar,
            ),
          )
        : null;
    if (sources != null && sources.wechat) {
      if (account == null || !hasWechatCalendar || currentTerm == null) {
        throw StateError('请检查微信日历链接');
      }
      final pages = await _wxAcademic.fetch(
        account, WxPage.exams, currentTerm, terms,
        // 当期空页可能没有目录。只跳过这个来源真正读过的往期，后续可补齐目录。
        history: true,
        archived: sources.active.archivedBefore(currentTerm),
      );
      return ArrangementLoadResult(
        examAvailable: true,
        examSources: sources,
        examTermsRead: {for (final page in pages) page.term},
        snapshot: ArrangementSnapshot(
          currentTerm: currentTerm, currentWeek: currentWeek,
          exams: [for (final page in pages) ...page.exams],
        ),
      );
    }
    if (account == null || !_hasJwxtSession(account)) {
      return Future.error(StateError('请先登录教务系统'));
    }
    return arrangement.load(
      studentId: account.studentId,
      terms: terms,
      currentTerm: currentTerm,
      currentWeek: currentWeek,
      includeSchedule: includeSchedule,
      includeExams: includeExams,
      examSources: sources,
      includeRetakes: includeRetakes,
    );
  }

  Future<ExperimentCatalog> loadExperiments({String? term}) {
    if (!(BusinessAccess.allows(RemoteFeature.experiments))) return Future.error(StateError(_unavailable(RemoteFeature.experiments)));
    if (isDemoAccount)
      return Future.value(
        DemoAccounts.experiments(demoAccountIndex, term: term),
      );
    final account = activeAccount;
    if (account == null || !_hasJwxtSession(account)) {
      return Future.error(StateError('请先登录教务系统'));
    }
    final id = account.studentId;
    final generation = academicSnapshots.cacheGeneration(id);
    return experiments.load(
      id,
      term: term,
      isCurrent: () => activeAccount?.studentId == id &&
          generation == academicSnapshots.cacheGeneration(id),
    );
  }

  Future<EmptyClassroomCatalog> loadEmptyClassrooms([
    EmptyClassroomQuery? query,
  ]) {
    if (!(BusinessAccess.allows(RemoteFeature.classrooms))) return Future.error(StateError(_unavailable(RemoteFeature.classrooms)));
    if (isDemoAccount) {
      final rooms = const [
        EmptyClassroomRecord('教31', '教31-202', '北区', '多媒体', '80', '40'),
        EmptyClassroomRecord('教31', '教31-302', '北区', '多媒体', '100', '50'),
        EmptyClassroomRecord('教32', '教32-301', '北区', '普通', '60', '30'),
        EmptyClassroomRecord('教32', '教32-401', '北区', '多媒体', '80', '40'),
      ];
      return Future.value(
        EmptyClassroomCatalog(
          terms: const ['2026.1', '2025.2'],
          buildings: const ['教31', '教32'],
          selectedTerm: query?.term ?? '2026.1',
          weeks: [for (var week = 1; week <= 20; week++) week],
          days: const [1, 2, 3, 4, 5, 6, 7],
          firstClasses: const [1, 3, 5, 7, 9],
          lastClasses: const [2, 4, 6, 8, 12],
          records: rooms
              .where(
                (room) =>
                    query == null ||
                    query.building.isEmpty ||
                    room.building == query.building,
              )
              .toList(),
        ),
      );
    }
    final account = activeAccount;
    if (account == null || !_hasJwxtSession(account)) {
      return Future.error(StateError('请先登录教务系统'));
    }
    return emptyClassrooms.load(account.studentId, query);
  }

  Future<ScoreLoadResult> loadScores({
    ScoreSnapshot previous = const ScoreSnapshot(),
    String? currentTerm,
    Iterable<String> availableTerms = const [],
    void Function(bool)? onEvaluationRequired,
  }) async {
    if (!(BusinessAccess.allows(RemoteFeature.scores))) throw StateError(_unavailable(RemoteFeature.scores));
    if (isDemoAccount)
      return Future.value(
        ScoreLoadResult(
          snapshot: DemoAccounts.scores(demoAccountIndex),
          scoreAvailable: true,
          detailAvailable: true,
        ),
      );
    final account = activeAccount;
    final cached = previous.studentId.isEmpty ||
            previous.studentId == account?.studentId
        ? previous
        : const ScoreSnapshot();
    if (account != null) {
      final fast = await _wechatRead(
        account.studentId,
        WxPage.scores,
        currentTerm,
        availableTerms,
        cached.records.isEmpty,
        (pages) {
          final records = <ScoreRecord>[];
          for (final p in pages) {
            if (p.scores.isEmpty) continue;
            final old = {
              for (final r in cached.records.where((r) => r.term == p.term))
                r.courseCode: r,
            };
            final codes = p.scores.map((r) => r.courseCode).toSet();
            if (codes.length != p.scores.length || !codes.containsAll(old.keys))
              throw const FormatException();
            for (final r in p.scores) {
              final prior = old[r.courseCode];
              records.add(
                ScoreRecord(
                  term: r.term,
                  courseCode: r.courseCode,
                  courseName: r.courseName,
                  courseType: r.courseType,
                  credit: r.credit,
                  examScore: r.examScore,
                  retestScore: r.retestScore,
                  retakeScore: r.retakeScore,
                  finalScore: r.finalScore,
                  finalScoreType: r.finalScoreType,
                  examType: prior?.examType ?? '',
                  autoIncluded: prior?.autoIncluded ?? true,
                ),
              );
            }
          }
          return ScoreLoadResult(
            scoreAvailable: true,
            currentTermAvailable: true,
            evaluationRequired: false,
            snapshot: mergeScoreSnapshots(
              cached,
              ScoreSnapshot(records: records),
            ),
          );
        },
      );
      if (fast != null) return fast;
    }
    if (account == null || !_hasJwxtSession(account)) {
      return Future.error(StateError('请先登录教务系统'));
    }
    final result = await scores.load(studentId: account.studentId);
    final evaluationRequired = result.evaluationRequired;
    if (evaluationRequired != null &&
        activeAccount?.studentId == account.studentId) {
      onEvaluationRequired?.call(evaluationRequired);
    }
    if (result.scoreAvailable &&
        activeAccount?.studentId == account.studentId) {
      final snapshot = result.snapshot;
      if (snapshot.className.isNotEmpty ||
          snapshot.enrollmentStatus.isNotEmpty) {
        final updated = account.copyWith(
          className: snapshot.className.isNotEmpty
              ? snapshot.className
              : account.className,
          enrollmentStatus: snapshot.enrollmentStatus.isNotEmpty
              ? snapshot.enrollmentStatus
              : account.enrollmentStatus,
        );
        final stored = await authentication.accounts.upsert(
          updated,
          makeActive: false,
        );
        if (activeAccount?.studentId == account.studentId)
          activeAccount = stored;
      }
    }
    // 总表在评教受限时会整页替换为提示。空表、缺课或读取异常均不能据此推断受限。
    if (evaluationRequired == true &&
        !result.scoreAvailable &&
        !result.sessionExpired &&
        currentTerm != null &&
        currentTerm.isNotEmpty &&
        activeAccount?.studentId == account.studentId) {
      return _publishedScoresDuringEvaluation(
        account.studentId,
        currentTerm,
        {...availableTerms, ...cached.terms},
      );
    }
    if (!result.complete || currentTerm == null || currentTerm.isEmpty) {
      return result;
    }
    // 教务总表没有学期参数，保留本次响应未覆盖的历史学期。
    final reported = result.snapshot.records.map((r) => r.term).toSet();
    final history = cached.records.where(
      (r) => r.term.compareTo(currentTerm) < 0 && !reported.contains(r.term),
    );
    return ScoreLoadResult(
      snapshot: history.isEmpty
          ? result.snapshot
          : mergeScoreSnapshots(
              result.snapshot,
              ScoreSnapshot(records: history.toList()),
            ),
      scoreAvailable: true,
      currentTermAvailable: true,
      evaluationRequired: result.evaluationRequired,
    );
  }

  Future<ScoreLoadResult> _publishedScoresDuringEvaluation(
    String studentId,
    String currentTerm,
    Set<String> known,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final generation = academicSnapshots.cacheGeneration(studentId);
    final revision = prefs.getInt(_historicalScoreRefreshKey(studentId));
    final key = _publishedTermKey(studentId);
    final coverage = prefs.getStringList(key)?.toSet() ?? <String>{};
    // 历史覆盖与普通缓存时长无关。保留目录里的未来学期，空学期也需要再次查询。
    final catalogKey = '$key.catalog';
    final catalog = prefs.getStringList(catalogKey);
    if (catalog == null || catalog.isEmpty || catalog.first != currentTerm) {
      try {
        final directory = await arrangement.loadRegistrationTerms(studentId);
        if (activeAccount?.studentId == studentId &&
            academicSnapshots.cacheGeneration(studentId) == generation &&
            prefs.getInt(_historicalScoreRefreshKey(studentId)) == revision) {
          await prefs.setStringList(catalogKey, [currentTerm, ...directory]);
        }
        known.addAll(directory);
      } on Exception {
        // 目录和成绩分开开放。先查已知学期，目录恢复后再补齐历史。
      }
    }
    if (activeAccount?.studentId != studentId) throw StateError('账户已切换');
    final published = await scores.loadDetails(
      studentId: studentId,
      cached: const ScoreSnapshot(),
      currentTerm: currentTerm,
      availableTerms: {...known, ...?catalog, ...coverage}.where(
        (term) => term.compareTo(currentTerm) >= 0 || !coverage.contains(term),
      ),
    );
    if (activeAccount?.studentId != studentId ||
        academicSnapshots.cacheGeneration(studentId) != generation ||
        prefs.getInt(_historicalScoreRefreshKey(studentId)) != revision) {
      throw StateError('成绩查询已更新');
    }
    final details = published.snapshot.details;
    final records = <ScoreRecord>[];
    for (final entry in details.entries) {
      for (final row in entry.value) {
        final credit = double.tryParse(row.credit);
        if (row.term != entry.key ||
            credit == null ||
            !credit.isFinite ||
            credit <= 0 ||
            ScoreCalculations.scoreToNumber(row.finalScore) == null) continue;
        records.add(ScoreRecord(
          term: row.term,
          courseName: row.courseName,
          courseCode: row.courseCode,
          courseType: row.courseType,
          examType: row.examType,
          credit: credit,
          examScore: row.finalScore,
          finalScore: row.finalScore,
          finalScoreType: '考试',
        ));
      }
    }
    if (details.isNotEmpty) {
      coverage.addAll(details.keys);
      await prefs.setStringList(key, coverage.toList());
    }
    // 这里只投影已发布的总评，不写详情快照和详情页成功时间。
    return ScoreLoadResult(
      snapshot: ScoreSnapshot(studentId: studentId, records: records),
      evaluationRequired: true,
      sessionExpired: published.sessionExpired,
      failures: published.failures,
      scoreAvailable: published.detailAvailable,
      currentTermAvailable: details.containsKey(currentTerm),
    );
  }

  Future<ScoreLoadResult> loadScoreDetails(
    ScoreSnapshot cached, {
    Iterable<String> availableTerms = const [],
  }) async {
    if (!(BusinessAccess.allows(RemoteFeature.scores))) throw StateError(_unavailable(RemoteFeature.scores));
    if (isDemoAccount) {
      return ScoreLoadResult(
        snapshot: DemoAccounts.scores(demoAccountIndex),
        detailAvailable: true,
      );
    }
    final account = activeAccount;
    if (account == null || !_hasJwxtSession(account)) {
      throw StateError('请先登录教务系统');
    }
    final currentTerm = CalendarContextResolver.academicTermForDate(DateTime.now());
    final preferences = await SharedPreferences.getInstance();
    if (activeAccount?.studentId != account.studentId) {
      throw StateError('账户已切换');
    }
    final refreshKey = _historicalScoreRefreshKey(account.studentId);
    final refresh = preferences.getInt(refreshKey);
    final result = await scores.loadDetails(
      studentId: account.studentId,
      cached: cached,
      currentTerm: currentTerm,
      availableTerms: availableTerms,
      refreshHistorical: refresh != null,
    );
    if (refresh != null &&
        result.failures.isEmpty &&
        !result.sessionExpired &&
        preferences.getInt(refreshKey) == refresh) {
      await preferences.remove(refreshKey);
    }
    return result;
  }

  (String, int, AcademicCreditSummary)? _creditSnapshot;

  AcademicCreditSummary? peekJwxtCredits() {
    final cached = _creditSnapshot;
    final id = activeAccount?.studentId;
    if (cached == null || id == null || cached.$1 != id ||
        !BusinessAccess.allows(RemoteFeature.credits) ||
        cached.$2 != academicSnapshots.cacheGeneration(id) ||
        _creditRequirementsInvalidated.contains(id)) return null;
    final settings = _cacheSettings;
    final stamp = cachedFetchedAt(
      'academic.creditRequirements|$id',
      persistent: settings.cachePersistentFor('curriculum'),
    );
    if (stamp == null || DateTime.now().difference(stamp) >=
        Duration(minutes: settings.cacheMinutesFor('curriculum'))) return null;
    final secondary = jwxtCredits.peekSecondary(id);
    return secondary != null && identical(secondary, cached.$3.secondary)
        ? cached.$3 : null;
  }

  Future<AcademicCreditSummary> loadJwxtCredits({
    bool cachedOnly = false,
    bool verifyEvaluation = false,
  }) async {
    if (!(BusinessAccess.allows(RemoteFeature.credits))) throw StateError(_unavailable(RemoteFeature.credits));
    final account = activeAccount;
    if (account == null) throw StateError('请先登录教务系统');
    if (isDemoAccount)
      return AcademicCreditSummary(
        requirements: DemoAccounts.scores(demoAccountIndex).creditRequirements,
        secondary: DemoAccounts.secondaryCredits(demoAccountIndex),
      );
    final generation = academicSnapshots.cacheGeneration(account.studentId);
    final revision = _creditRequestRevision;
    void ensureCurrent() {
      if (activeAccount?.studentId != account.studentId ||
          activeAccount?.authMode != account.authMode) {
        throw StateError('账户已切换');
      }
      if (revision != _creditRequestRevision ||
          generation != academicSnapshots.cacheGeneration(account.studentId)) {
        throw StateError('暂无学分缓存');
      }
    }

    final settings = await settingsStorage.read(account.studentId);
    ensureCurrent();
    final saved = await academicSnapshots.read(account.studentId);
    ensureCurrent();
    var snapshot = saved.scores;
    final creditKey = 'academic.creditRequirements|${account.studentId}';
    final creditFetched = cachedFetchedAt(
      creditKey,
      persistent: settings.cachePersistentFor('curriculum'),
    );
    final age = creditFetched == null ? null : DateTime.now().difference(creditFetched);
    final creditFresh = age != null && !age.isNegative && age <
            Duration(minutes: settings.cacheMinutesFor('curriculum'));
    if (!cachedOnly &&
        !settings.offlineMode &&
        (snapshot.creditRequirements.isEmpty ||
            verifyEvaluation ||
            !creditFresh ||
            _creditRequirementsInvalidated.contains(account.studentId))) {
      if (!_hasJwxtSession(account)) await recoverActiveJwxtSession();
      ensureCurrent();
      Future<SchoolResponse> request() => http.send(SchoolRequest(
        method: 'GET',
        timeout: const Duration(seconds: 120),
        uri: EcjtuEndpoints.jwxtScores(),
        partition: SessionPartition.jwxt,
        studentId: account.studentId,
        headers: RequestHeaders.jwxt(),
      ));
      var response = await request();
      ensureCurrent();
      if (JwxtCreditClient.sessionExpired(response)) {
        await recoverActiveJwxtSession(force: true);
        ensureCurrent();
        response = await request();
        ensureCurrent();
      }
      final parsed = JwxtScoreParser.parseScores(response.text);
      if (parsed.evaluationRequired) throw const JwxtScoreEvaluationRequired();
      if (!response.isHttpSuccess || parsed.creditRequirements.isEmpty) {
        throw StateError('主修学分暂时无法读取，请重新获取成绩后重试');
      }
      final updated = await academicSnapshots.read(account.studentId);
      ensureCurrent();
      snapshot = mergeScoreSnapshots(updated.scores, ScoreSnapshot(
        studentId: account.studentId,
        studentName: account.studentName,
        className: parsed.className.isNotEmpty
            ? parsed.className
            : account.className,
        enrollmentStatus: parsed.enrollmentStatus.isNotEmpty
            ? parsed.enrollmentStatus
            : account.enrollmentStatus,
        creditRequirements: parsed.creditRequirements,
      ));
      await academicSnapshots.write(
        account.studentId,
        arrangement: updated.arrangement,
        scores: snapshot,
        curriculum: updated.curriculum,
      );
      ensureCurrent();
      await recordFetchedAt(creditKey, persistent: settings.cachePersistentFor('curriculum'));
      ensureCurrent();
      _creditRequirementsInvalidated.remove(account.studentId);
    }
    final secondary = await jwxtCredits.loadSecondary(
      account.studentId,
      offline: cachedOnly || settings.offlineMode,
    );
    ensureCurrent();
    final value = AcademicCreditSummary(
      requirements: snapshot.creditRequirements,
      secondary: secondary,
    );
    if (!cachedOnly && !settings.offlineMode) {
      _creditSnapshot = (account.studentId, generation, value);
    }
    return value;
  }

  Future<CurriculumLoadResult> loadCurriculum() {
    if (!(BusinessAccess.allows(RemoteFeature.curriculum))) return Future.error(StateError(_unavailable(RemoteFeature.curriculum)));
    if (isDemoAccount)
      return Future.value(
        CurriculumLoadResult(
          snapshot: DemoAccounts.curriculum(demoAccountIndex),
          pageAvailable: true,
          dataAvailable: true,
        ),
      );
    final account = activeAccount;
    if (account == null || !_hasJwxtSession(account)) {
      return Future.error(StateError('请先登录教务系统'));
    }
    return curriculum.load(studentId: account.studentId);
  }

  final teachingWeeks = TeachingWeekSession();
  void invalidateTeachingWeek() {
    final id = activeAccount?.studentId;
    teachingWeeks.clear(id);
    _studentCalendarReads.removeWhere((key, _) => id == null || key.startsWith('$id|'));
    _customCalendarReads.removeWhere((key, _) => id == null || key.startsWith('$id|'));
  }

  final _customCalendarReads = <String, Future<CalendarReadResult>>{};
  final _studentCalendarReads =
      <String, ({DateTime? started, Future<CalendarReadResult> task})>{};

  Future<void> clearCalendarCacheForAccount(String studentId) async {
    final id = studentId.trim();
    if (id.isEmpty) return;
    _studentCalendarReads.removeWhere((key, _) => key.startsWith('$id|'));
    _customCalendarReads.removeWhere((key, _) => key.startsWith('$id|'));
    teachingWeeks.clear(id);
    await CalendarResultCache.clearAccount(id);
    await clearFetchedAt('calendar|$id|');
    await clearFetchedAt('customCalendar|$id|');
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('ecjtu.calendar.terms.$id');
    for (final key in preferences.getKeys().where(
      (key) => key.startsWith('customCalendar|$id|'),
    )) {
      await preferences.remove(key);
    }
  }

  Future<CalendarReadResult> loadStudentCalendar(
    DateTime date, {
    bool force = false,
  }) => _withCustomCalendar(
    date,
    CalendarResultSource.student,
    () => _readStudentCalendar(date, force: force),
    force: force,
  );

  Future<CalendarReadResult> _readStudentCalendar(
    DateTime date, {
    bool force = false,
  }) {
    if (isDemoAccount)
      return Future.value(DemoAccounts.calendar(demoAccountIndex, date));
    final account = activeAccount;
    if (account == null || !_hasJwxtSession(account)) {
      return Future.value(
        CalendarReadResult(
          date: _calendarDateKey(date),
          code: 'NO_SESSION',
          error: '教务系统当前没有可用会话',
        ),
      );
    }
    final settings = _cacheSettings;
    final id = account.studentId;
    final version = CalendarResultCache.revision(id);
    final freshness = CalendarResultCache.freshnessRevision(id);
    _studentCalendarReads.removeWhere((key, _) {
      if (!key.startsWith('${account.studentId}|')) return false;
      final cachedDate = DateTime.tryParse(key.split('|').last);
      return cachedDate == null ||
          !CalendarCacheWindow.contains(
            cachedDate,
            days: settings.calendarCacheDays,
          );
    });
    final scope = CalendarResultCache.scopeFor(
      account.studentId, account.calendarUrl, settings, source: CalendarResultSource.student,
    );
    final key = '$scope|${account.authMode.name}|$version|$freshness|${_calendarDateKey(date)}';
    final now = DateTime.now();
    final allowed = CalendarCacheWindow.contains(date, days: settings.calendarCacheDays);
    final reusable = settings.calendarCacheMinutes > 0;
    final existing = _studentCalendarReads[key];
    final started = existing?.started;
    if (allowed && reusable && !force && existing != null && started != null &&
        !started.isAfter(now) &&
        now.difference(started) < Duration(minutes: settings.calendarCacheMinutes)) {
      return existing.task;
    }
    bool current() => activeAccount?.studentId == id &&
        activeAccount?.authMode == account.authMode &&
        activeAccount?.calendarUrl == account.calendarUrl &&
        version == CalendarResultCache.revision(id) &&
        freshness == CalendarResultCache.freshnessRevision(id) &&
        CalendarCacheWindow.contains(date, days: _cacheSettings.calendarCacheDays);
    late final Future<CalendarReadResult> task;
    Future<CalendarReadResult> read() async {
      final result = await studentCalendar.read(
        studentId: account.studentId,
        date: date,
      );
      if (!identical(_studentCalendarReads[key]?.task, task) || !current()) {
        return result;
      }
      final week = result.teachingWeek;
      if (_calendarDateKey(date) == _calendarDateKey(DateTime.now())) {
        teachingWeeks.observe(account.studentId, result, date);
      }
      if (result.isSuccess &&
          week != null &&
          week >= 1 &&
          week <= 30 &&
          date.year == DateTime.now().year &&
          date.month == DateTime.now().month &&
          date.day == DateTime.now().day) {
        await calendarAcademic.saveAnchor(
          account.studentId,
          CalendarAcademicAnchor.fromDate(
            term: CalendarContextResolver.academicTermForDate(date),
            teachingWeek: week,
            date: date,
          ),
          setCurrentTerm: true,
        );
      }
      return result;
    }
    task = read().then((result) {
      if (identical(_studentCalendarReads[key]?.task, task) &&
          (!reusable || _cacheSettings.calendarCacheMinutes <= 0 || !current() ||
              !result.reusableFor(_calendarDateKey(date)))) {
        _studentCalendarReads.remove(key);
      }
      return result;
    }, onError: (Object error, StackTrace stack) {
      if (identical(_studentCalendarReads[key]?.task, task)) _studentCalendarReads.remove(key);
      Error.throwWithStackTrace(error, stack);
    });
    if (allowed) _studentCalendarReads[key] = (started: reusable ? now : null, task: task);
    if (_studentCalendarReads.length > 40) _studentCalendarReads.remove(_studentCalendarReads.keys.first);
    return task;
  }

  Future<CalendarReadResult> _withCustomCalendar(
    DateTime date,
    CalendarResultSource source,
    Future<CalendarReadResult> Function() builtin, {
    required bool force,
  }) async {
    final settings = _cacheSettings;
    final id = activeAccount?.studentId;
    if (id != null) CalendarResultCache.configureFreshness(id, settings.calendarCacheMinutes);
    if (!BusinessAccess.home) throw StateError(_unavailable(RemoteFeature.calendar));
    if (!BusinessAccess.allows(RemoteFeature.customCalendar) ||
        !settings.usesCustomCalendar || isDemoAccount) return builtin();
    if (settings.customCalendarMode == CustomCalendarMode.replace)
      return _readCustomCalendar(date, source, force: force);
    final results = await Future.wait([
      builtin(),
      _readCustomCalendar(date, source, force: force),
    ]);
    final base = results[0];
    final added = results[1];
    final courses = <CalendarCourse>[];
    final unique = <String>{};
    for (final course in [...base.courses, ...added.courses]) {
      final key =
          '${course.courseName}|${course.sectionStart}|${course.sectionEnd}|${course.eventStart}|${course.eventEnd}|${course.personal}|${course.classroom}';
      if (unique.add(key)) courses.add(course);
    }
    return CalendarReadResult(
      date: base.date,
      source: source,
      courses: courses,
      weekday: base.weekday ?? date.weekday,
      term: base.term,
      teachingWeek: base.teachingWeek,
      weekStart: base.weekStart,
      error: !base.isSuccess && !added.isSuccess ? base.error : null,
      code: !base.isSuccess && !added.isSuccess
          ? base.code
          : !base.isSuccess || !added.isSuccess || base.code != null || added.code != null
          ? 'PARTIAL_CALENDAR'
          : null,
    );
  }

  Future<CalendarReadResult> _readCustomCalendar(
    DateTime date,
    CalendarResultSource source, {
    required bool force,
  }) async {
    final account = activeAccount;
    final settings = _cacheSettings;
    final dateKey = _calendarDateKey(date);
    if (account == null) {
      return CalendarReadResult(date: dateKey, source: source, code: 'NO_SESSION', error: '请先登录');
    }
    final id = account.studentId;
    final version = CalendarResultCache.revision(id);
    final freshness = CalendarResultCache.freshnessRevision(id);
    final scope = CalendarResultCache.scopeFor(id, account.calendarUrl, settings, source: source);
    final key = '$scope|${account.authMode.name}|$version|$freshness|'
        '${settings.calendarCacheMinutes > 0}|${settings.calendarCachePersistent}|'
        '${settings.offlineMode}|$dateKey';
    final existing = _customCalendarReads[key];
    if (!force && existing != null && !settings.offlineMode) return existing;
    late final Future<CalendarReadResult> task;
    bool current() => identical(_customCalendarReads[key], task) &&
        version == CalendarResultCache.revision(id) &&
        freshness == CalendarResultCache.freshnessRevision(id) &&
        activeAccount?.studentId == id &&
        activeAccount?.authMode == account.authMode &&
        activeAccount?.calendarUrl == account.calendarUrl &&
        _cacheSettings.calendarCachePersistent == settings.calendarCachePersistent &&
        (_cacheSettings.calendarCacheMinutes > 0) == (settings.calendarCacheMinutes > 0) &&
        _cacheSettings.offlineMode == settings.offlineMode &&
        _cacheSettings.calendarSource == settings.calendarSource &&
        CalendarResultCache.scopeFor(
          id, account.calendarUrl, _cacheSettings, source: source,
        ) == scope;
    task = _fetchCustomCalendar(
      date, source, settings, scope, force, current,
    );
    _customCalendarReads[key] = task;
    try {
      final result = await task;
      if (current() && settings.customCalendarMode == CustomCalendarMode.replace &&
          result.code == null && dateKey == _calendarDateKey(DateTime.now())) {
        teachingWeeks.observe(id, result, date);
      }
      return result;
    } finally {
      if (identical(_customCalendarReads[key], task)) _customCalendarReads.remove(key);
    }
  }

  Future<CalendarReadResult> _fetchCustomCalendar(
    DateTime date,
    CalendarResultSource source,
    AppSettings settings,
    String scope,
    bool force,
    bool Function() current,
  ) async {
    final dateKey = _calendarDateKey(date);
    final cacheAllowed = CalendarCacheWindow.contains(date, days: settings.calendarCacheDays);
    final cache = CalendarResultCache(
      days: settings.calendarCacheDays,
      persistent: settings.calendarCachePersistent,
    );
    final cacheScope = settings.customCalendarMode == CustomCalendarMode.replace
        ? scope
        : '$scope|custom';
    final cached = cacheAllowed ? await cache.readEntry(cacheScope, dateKey) : null;
    CalendarReadResult parse(String body) =>
        switch (settings.customCalendarFormat) {
          CustomCalendarFormat.wechatHtml => wechatCalendar.parseResponse(
            body,
            date,
          ),
          CustomCalendarFormat.academicJson => studentCalendar.parseResponse(
            body,
            date,
          ),
          CustomCalendarFormat.eventsJson => PersonalCalendarParser.json(
            body,
            date,
          ),
          CustomCalendarFormat.ics => PersonalCalendarParser.ics(body, date),
        };
    try {
      final uri = Uri.tryParse(settings.customCalendarUrl.trim());
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty) {
        throw const FormatException('请填写有效的日历接口地址');
      }
      final fetchedAt = cached?.fetchedAt;
      final age = fetchedAt == null ? null : DateTime.now().difference(fetchedAt);
      final fresh = !force && settings.calendarCacheMinutes > 0 &&
          age != null && !age.isNegative &&
          age < Duration(minutes: settings.calendarCacheMinutes);
      if (cached != null && current() && (settings.offlineMode || fresh) &&
          CalendarCacheWindow.contains(date, days: _cacheSettings.calendarCacheDays)) {
        return cached.result.copyWith(source: source, code: fresh ? null : 'CACHED_OFFLINE');
      }
      if (settings.offlineMode) throw StateError('暂无已保存的自定义日历');
      if (cacheAllowed && !current()) throw StateError('账户已变更');
      final response = await http.send(
        SchoolRequest(
          method: 'GET',
          uri: uri.replace(
            queryParameters: {...uri.queryParameters, 'date': dateKey},
          ),
          partition: SessionPartition.mobileApplication,
          headers: const {
            'Accept': 'application/json,text/calendar,text/html;q=0.9,*/*;q=0.8',
          },
        ),
      );
      if (!response.isHttpSuccess) {
        throw StateError('日历接口返回 HTTP ${response.statusCode}');
      }
      final parsed = parse(response.text).copyWith(source: source);
      if (parsed.isSuccess && parsed.code == null && parsed.date == dateKey &&
          cacheAllowed && current() &&
          CalendarCacheWindow.contains(date, days: _cacheSettings.calendarCacheDays)) {
        await cache.write(
          cacheScope, parsed, reusable: settings.calendarCacheMinutes > 0,
        ).catchError((Object _) {});
      }
      return parsed;
    } catch (error) {
      if (cached != null && current() &&
          CalendarCacheWindow.contains(date, days: _cacheSettings.calendarCacheDays)) {
        return cached.result.copyWith(source: source, code: 'CACHED_OFFLINE');
      }
      return CalendarReadResult(
        date: dateKey,
        source: source,
        weekday: date.weekday,
        code: 'CUSTOM_CALENDAR_ERROR',
        error: '$error'.replaceFirst('Bad state: ', ''),
      );
    }
  }

  Future<CalendarReadResult> loadWechatCalendar(DateTime date, {bool force = false}) async {
    final account = activeAccount;
    final settings = _cacheSettings;
    final version = CalendarResultCache.revision(account?.studentId ?? '');
    final result = await _withCustomCalendar(
      date,
      CalendarResultSource.wechat,
      () => _readWechatCalendar(date),
      force: force,
    );
    if (account != null &&
        activeAccount?.studentId == account.studentId &&
        activeAccount?.calendarUrl == account.calendarUrl &&
        settings == _cacheSettings &&
        version == CalendarResultCache.revision(account.studentId) &&
        result.code == null &&
        _calendarDateKey(date) == _calendarDateKey(DateTime.now())) {
      teachingWeeks.observe(account.studentId, result, date);
    }
    return result;
  }

  Future<CalendarReadResult> _readWechatCalendar(DateTime date) async {
    if (isDemoAccount)
      return DemoAccounts.calendar(
        demoAccountIndex,
        date,
        source: CalendarResultSource.wechat,
      );
    final account = activeAccount;
    if (account == null || account.calendarUrl.trim().isEmpty) {
      return Future.value(
        CalendarReadResult(
          date: _calendarDateKey(date),
          source: CalendarResultSource.wechat,
          weekday: date.weekday,
          code: 'NO_CALENDAR',
          error: '请先填写微信日历链接',
        ),
      );
    }
    final result = await wechatCalendar.read(
      calendarUrl: account.calendarUrl,
      date: date,
    );
    if (result.isSuccess ||
        !recovery.enabled ||
        recovery.paused(account.studentId, 'wechat') ||
        !const ['HTTP_401', 'HTTP_403'].contains(result.code))
      return result;
    try {
      return await recovery.run(
        account.studentId,
        'wechat',
        '正在重新获取微信日历',
        () async {
          final retry = await wechatCalendar.read(
            calendarUrl: account.calendarUrl,
            date: date,
          );
          if (!retry.isSuccess) throw _CalendarRecoveryFailure(retry);
          return retry;
        },
      );
    } on _CalendarRecoveryFailure catch (error) {
      return error.result;
    } catch (_) {
      return result;
    }
  }

  Future<Map<String, String>> readCalendarNotes(String studentId) {
    return calendarNotes.read(studentId);
  }

  Future<void> saveCalendarNote({
    required String studentId,
    required String date,
    required String value,
  }) {
    return calendarNotes.writeOne(studentId, date, value);
  }

  final _directoryGenerations = <String, int>{};

  int get applicationDirectoryRevision =>
      _directoryGenerations[activeAccount?.studentId] ?? 0;

  bool _directoryCurrent(AccountIdentity account, int generation) =>
      activeAccount?.studentId == account.studentId &&
      activeAccount?.authMode == account.authMode &&
      (_directoryGenerations[account.studentId] ?? 0) == generation;

  Future<List<MobileApplication>> loadMobileApplications({
    bool offline = false,
    bool force = false,
    bool allowStaleOnFailure = true,
  }) => _loadMobileApplications(
    offline: offline,
    force: force,
    allowStaleOnFailure: allowStaleOnFailure,
  );

  bool get mobileApplicationsFresh {
    final account = activeAccount;
    if (account == null ||
        account.authMode != AuthMode.mobile ||
        _mobileAppsCacheFreshness <= Duration.zero) return false;
    final fetchedAt = cachedFetchedAt(
      'mobileApps|${account.studentId}',
      persistent: _mobileAppsCachePersistent,
    );
    return fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < _mobileAppsCacheFreshness;
  }

  List<MobileApplication>? get freshMobileApplications => mobileApplicationsFresh
      ? _mobileAppsEnrichedMemory[activeAccount!.studentId] : null;

  Future<List<MobileApplication>> _loadMobileApplications({
    required bool offline,
    bool force = false,
    bool allowStaleOnFailure = true,
  }) async {
    if (!BusinessAccess.mobile) return Future.error(StateError('此功能暂不可用'));
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      throw StateError('移动应用需要使用移动华交登录系统');
    }
    final id = account.studentId;
    final generation = _directoryGenerations[id] ?? 0;
    bool current() => _directoryCurrent(account, generation);
    Future<List<MobileApplication>?> cached() async {
      final memory = _mobileAppsEnrichedMemory[id];
      final items = memory ?? await mobileApplications.readCached(studentId: id);
      if (items == null || !current()) return null;
      final enriched = await _withSmartWorkPsychology(items, id);
      if (!current()) return null;
      if (identical(memory, _mobileAppsEnrichedMemory[id])) {
        _mobileAppsEnrichedMemory[id] = enriched;
      }
      return _mobileAppsEnrichedMemory[id];
    }

    if (offline || recovery.offline || isDemoAccount) {
      return await cached() ?? const <MobileApplication>[];
    }
    if (!force && mobileApplicationsFresh) {
      final items = await cached();
      if (items != null && current() && mobileApplicationsFresh) return items;
    }
    if (!current()) throw StateError('当前账户已变更');
    final request = _mobileAppsPending[id] ??= _fetchMobileDirectory(
      account,
      () => current() && !recovery.offline,
    );
    try {
      return await request;
    } catch (_) {
      if (allowStaleOnFailure && current()) {
        final items = await cached();
        if (items != null && current()) return items;
      }
      rethrow;
    } finally {
      if (identical(_mobileAppsPending[id], request)) {
        _mobileAppsPending.remove(id);
      }
    }
  }

  Future<List<MobileApplication>> _fetchMobileDirectory(
    AccountIdentity account,
    bool Function() directoryCurrent,
  ) async {
    final revision = authentication.mobileAccountRevision;
    bool canCommit() =>
        revision == authentication.mobileAccountRevision && directoryCurrent();
    Future<List<MobileApplication>> readDirectory(
      AccountIdentity current,
    ) async {
      if (!canCommit() || current.studentId != account.studentId ||
          current.authMode != AuthMode.mobile) {
        throw const AuthenticationException('账户已变更', code: 'ACCOUNT_CHANGED');
      }
      final verify = sessions
          .read(current.studentId, SessionPartition.mobilePortal)
          .values['verify'];
      if (verify == null || verify.isEmpty) {
        throw StateError('移动华交会话已失效，请重新登录');
      }
      try {
        return await mobileApplications.load(
          studentId: current.studentId,
          verify: verify,
          useCachedOnFailure: false,
        );
      } on MobileDirectorySessionExpired catch (error) {
        throw AuthenticationException(
          error.toString(),
          code: 'SESSION_EXPIRED',
        );
      }
    }

    var current = await authentication.ensureMobilePortalSession(
      account.studentId,
    );
    List<MobileApplication>? applications;
    try {
      applications = await readDirectory(current);
    } on AuthenticationException catch (error) {
      if (error.code != 'SESSION_EXPIRED' || !canCommit()) rethrow;
      current = await authentication.recoverMobilePortalOperation(
        account.studentId,
        (identity) async {
          applications = await readDirectory(identity);
        },
      );
    }
    applications ??= await readDirectory(current);
    if (!canCommit()) throw StateError('当前账户已变更');
    final items = applications!;
    final (enriched, saved) = await (
      _withSmartWorkPsychology(items, account.studentId),
      mobileApplications.writeCached(account.studentId, items, canCommit),
    ).wait;
    if (!canCommit()) throw StateError('当前账户已变更');
    _mobileAppsEnrichedMemory[account.studentId] = enriched;
    await recordFetchedAt(
      'mobileApps|${account.studentId}',
      persistent: saved && _mobileAppsCachePersistent &&
          _mobileAppsCacheFreshness > Duration.zero,
    );
    if (!canCommit()) throw StateError('当前账户已变更');
    return enriched;
  }

  Future<T> _applicationRead<T>(Future<T> Function() read) {
    final account = activeAccount;
    final revision = authentication.mobileAccountRevision;
    return recovery.runManualRequest(() async {
      try {
        return await read();
      } on SessionRecoveryUnavailable catch (error) {
        // The directory may have joined a speculative load started before the tap.
        if (!error.backgroundOnly || recovery.offline ||
            revision != authentication.mobileAccountRevision ||
            account?.studentId != activeAccount?.studentId ||
            account?.authMode != activeAccount?.authMode) rethrow;
        return read();
      }
    });
  }

  Future<({List<MobileApplication> items, bool verified})> personalApplications({
    required bool campus,
    required String source,
    required bool offline,
    required bool force,
    String? entryId,
  }) => _applicationRead(() async {
    final account = activeAccount;
    if (account == null) return (items: const <MobileApplication>[], verified: false);
    final id = account.studentId;
    final generation = _directoryGenerations[id] ?? 0;
    final cachedOnly = offline || recovery.offline || isDemoAccount;
    bool current() => _directoryCurrent(account, generation);
    if (campus && !force && source == CampusApplicationDirectory.portalSource &&
        entryId != null && entryId.isNotEmpty) {
      final cached = await loadCampusApplications(offline: true);
      if (!current()) return (items: const <MobileApplication>[], verified: false);
      for (final app in cached) {
        if (app.id == entryId && CampusApplicationDirectory.isPortalShortcut(app)) {
          return (items: [app], verified: false);
        }
      }
    }
    if (!campus && source == 'smart-work') {
      final before = smartWork.cacheGeneration(id);
      final menu = cachedOnly
          ? (await readSmartWorkCached()).serviceMenu
          : await loadSmartWorkServiceMenu(force: force);
      if (!current() || before != smartWork.cacheGeneration(id)) {
        return (items: const <MobileApplication>[], verified: false);
      }
      return (
        items: _mergePsychology(const [], menu),
        verified: !cachedOnly && !recovery.offline && menu.isNotEmpty,
      );
    }
    final items = campus
        ? await loadCampusApplications(offline: offline, force: force)
        : await loadMobileApplications(
            offline: offline, force: force, allowStaleOnFailure: false,
          );
    if (!current()) return (items: const <MobileApplication>[], verified: false);
    return (
      items: items,
      verified: !cachedOnly && !recovery.offline && items.any((e) => e.source == source),
    );
  });

  Future<List<MobileApplication>> _withSmartWorkPsychology(
    List<MobileApplication> applications,
    String studentId,
  ) async {
    try {
      final services = (await smartWork.readCached(studentId)).serviceMenu;
      return _mergePsychology(applications, services);
    } catch (_) {
      return applications;
    }
  }

  List<MobileApplication> _mergePsychology(
    List<MobileApplication> applications,
    List<SmartWorkServiceMenuItem> services,
  ) {
    try {
      SmartWorkServiceMenuItem? psychology;
      for (final service in services) {
        if (service.name.contains('心理') && service.url.trim().isNotEmpty) {
          psychology = service;
          break;
        }
      }
      final existing = applications
          .where((app) => app.id == 'smart-work-psychology')
          .firstOrNull;
      if (psychology == null) {
        if (existing == null || services.isEmpty) return applications;
        return [...applications.where((app) => app != existing)];
      }
      if (existing?.rawUrl == psychology.url) return applications;
      final item = MobileApplication.fromJson({
        'app_id': 'smart-work-psychology',
        'app_name': '心理服务',
        'category': 'life',
        'app_url': psychology.url,
        'type': 'web',
        'is_sso': 0,
        'requires_portal_session': false,
        'source': 'smart-work',
        'sort': -2,
      });
      return [...applications.where((value) => value.id != item.id), item];
    } catch (_) {
      return applications;
    }
  }

  String _campusStamp(String id, AuthMode mode) =>
      'mobileApps|campus|${mode.name}|$id';

  Future<void> invalidateApplicationDirectories(
    String studentId, {
    bool clear = false,
  }) async {
    final id = studentId.trim();
    if (id.isEmpty) return;
    _directoryGenerations[id] = (_directoryGenerations[id] ?? 0) + 1;
    _mobileAppsPending.remove(id);
    _mobileAppsEnrichedMemory.remove(id);
    _clearCampusApplications(id);
    final keys = [
      'mobileApps|$id',
      for (final mode in AuthMode.values) _campusStamp(id, mode),
    ];
    for (final key in keys) {
      _fetchedAtMemory.remove(key);
      _fetchedThisSession.remove(key);
    }
    Future<void> removeStamps() async {
      final prefs = await SharedPreferences.getInstance();
      await Future.wait([
        for (final key in keys)
          if (!_fetchedThisSession.contains(key)) prefs.remove('$_fetchedAtPrefix$key'),
      ]);
    }
    await Future.wait([
      removeStamps(),
      if (clear) mobileApplications.clearCached(id),
      if (clear) campusApplications.clearCached(id),
    ]);
  }

  void _clearCampusApplications(String studentId) {
    _campusApplicationCache.removeWhere((key, _) => key.$1 == studentId);
    _campusPending.removeWhere((key, _) => key.$1 == studentId);
  }

  bool get campusApplicationsFresh {
    final account = activeAccount;
    if (account == null || account.authMode == AuthMode.jwxt || isDemoAccount ||
        _mobileAppsCacheFreshness <= Duration.zero) return false;
    final at = cachedFetchedAt(
      _campusStamp(account.studentId, account.authMode),
      persistent: _mobileAppsCachePersistent,
    );
    return at != null && DateTime.now().difference(at) < _mobileAppsCacheFreshness;
  }

  Future<List<MobileApplication>> loadCampusApplications({
    bool offline = false,
    bool force = false,
  }) async {
    if (!BusinessAccess.campus) return Future.error(StateError('此功能暂不可用'));
    final account = activeAccount;
    if (account == null || account.authMode == AuthMode.jwxt || isDemoAccount) {
      return const [];
    }
    final id = account.studentId;
    final key = (id, account.authMode);
    final stamp = _campusStamp(id, account.authMode);
    final cachedOnly = offline || recovery.offline;
    final generation = _directoryGenerations[id] ?? 0;
    bool current() => _directoryCurrent(account, generation);
    if (cachedOnly || (!force && campusApplicationsFresh)) {
      final memory = _campusApplicationCache[key];
      if (memory != null) return memory.items;
      final cached = await campusApplications.readCached(id, account.authMode);
      if (!current()) return const [];
      final at = cachedFetchedAt(stamp, persistent: _mobileAppsCachePersistent);
      if (cached != null && (cachedOnly || campusApplicationsFresh)) {
        final snapshot = _campusApplicationCache[key] ??= (
          at: at ?? DateTime.fromMillisecondsSinceEpoch(0),
          items: cached,
        );
        return snapshot.items;
      }
      if (cachedOnly) return cached ?? const [];
    }
    final pending = _campusPending[key];
    if (pending != null) return pending;
    Future<List<MobileApplication>> fetch() async {
      bool canCommit() => current() && !recovery.offline;
      final items = await _withCampusPortalSession(
        account,
        () {
          if (!canCommit()) throw StateError('当前账户已变更');
          return campusApplications.load(id);
        },
      );
      if (!canCommit()) throw StateError('当前账户已变更');
      final saved = await campusApplications.writeCached(
        id, account.authMode, items, canCommit,
      );
      if (!canCommit()) throw StateError('当前账户已变更');
      _campusApplicationCache[key] = (at: DateTime.now(), items: items);
      await recordFetchedAt(
        stamp,
        persistent: saved && _mobileAppsCachePersistent &&
            _mobileAppsCacheFreshness > Duration.zero,
      );
      if (!canCommit()) throw StateError('当前账户已变更');
      return items;
    }

    final request = _campusPending[key] = fetch();
    try {
      return await request;
    } finally {
      if (identical(_campusPending[key], request)) _campusPending.remove(key);
    }
  }

  Future<void> _captureNoticePortalGrant(String id) async {
    if (!NoticesCalendarClient.isAttachmentRead ||
        !WebViewRuntime.usesAccountProfiles) {
      return _capturePortalGrant(id);
    }
    final revision = authentication.mobileAccountRevision;
    final before = sessions.read(id, SessionPartition.cas);
    // A timed-out WebView2 lookup can still finish after CAS has renewed.
    final staged = MemorySessionStore()..write(id, SessionPartition.cas, before);
    final bridge = WebSessionBridge(sessions: staged);
    try {
      await bridge.captureCampusCas(id).timeout(const Duration(seconds: 3));
    } on Exception {
      return;
    } on StateError {
      return;
    }
    if (revision != authentication.mobileAccountRevision ||
        activeAccount?.studentId != id ||
        !identical(before, sessions.read(id, SessionPartition.cas))) {
      return;
    }
    final captured = staged.read(id, SessionPartition.cas);
    if (!identical(captured, before)) {
      sessions.write(id, SessionPartition.cas, captured);
    }
  }

  Future<void> _prepareNoticePortal(String id) async {
    final revision = authentication.mobileAccountRevision;
    authentication.checkMobileAccount(id, revision);
    if (!webSessionBridge.hasStoredCampusGrant(id)) {
      await _captureNoticePortalGrant(id);
      authentication.checkMobileAccount(id, revision);
    }
    await authentication.ensureCasPortalSession(id);
    authentication.checkMobileAccount(id, revision);
  }

  Future<void> _capturePortalGrant(String id) async {
    try {
      await webSessionBridge.captureCampusCas(id);
    } on MissingPluginException {
      // Browser cookies are optional. Authentication can renew the ticket.
      return;
    } on PlatformException {
      return;
    }
  }

  Future<void> _renewRejectedPortal(String id) async {
    await authentication.recoverCasPortalSession(
      id,
      rejectedSession: () => _capturePortalGrant(id),
    );
  }

  Future<T> _withCampusPortalSession<T>(
    AccountIdentity account,
    Future<T> Function() operation,
  ) async {
    final revision = authentication.mobileAccountRevision;
    void checkAccount() {
      if (revision != authentication.mobileAccountRevision ||
          activeAccount?.studentId != account.studentId ||
          activeAccount?.authMode != account.authMode) {
        throw StateError('当前账户已变更');
      }
    }

    checkAccount();
    try {
      final value = await operation();
      checkAccount();
      return value;
    } on CampusApplicationSessionExpired {
      checkAccount();
      final id = account.studentId;
      await _renewRejectedPortal(id);
      checkAccount();
      try {
        final value = await operation();
        checkAccount();
        recovery.reportRecoveredSession(id, 'cas', accepted: true);
        return value;
      } on CampusApplicationSessionExpired catch (error) {
        checkAccount();
        if (error.forbidden) throw StateError('智慧交大拒绝了本次访问');
        recovery.reportRecoveredSession(id, 'cas', accepted: false);
        throw const AuthenticationException(
          '智慧交大未接受恢复后的会话，请重新登录后再试',
          code: 'SESSION_FAILED',
        );
      }
    }
  }

  Future<WebPageRequest> prepareCampusApplication(
    MobileApplication application,
  ) async {
    if (!BusinessAccess.campus) return Future.error(StateError('此功能暂不可用'));
    final account = activeAccount;
    if (account == null || account.authMode == AuthMode.jwxt || isDemoAccount) {
      throw StateError('请先登录智慧交大或移动华交');
    }
    final url = await _applicationRead(() => _withCampusPortalSession(
      account,
      () => campusApplications.launch(account.studentId, application),
    ));
    return WebPageRequest(
      url: url,
      title: application.name,
      backTitle: '返回交大应用',
      studentId: account.studentId,
      partition: SessionPartition.cas,
      enableMobileApplicationRecovery: true,
    );
  }

  Future<Uint8List> loadCampusAttachment(WebPageRequest request) async {
    final account = activeAccount;
    if (account == null || account.studentId != request.studentId) {
      throw StateError('当前账户已变更');
    }
    final response = await _applicationRead(() => _withCampusPortalSession(
      account,
      () => campusApplications.download(account.studentId, request.url),
    ));
    return response.bytes;
  }

  Future<WebPageRequest> prepareMobileApplication(
    MobileApplication application, {
    bool useKnownAcademicEntry = false,
  }) => _applicationRead(() => _prepareMobileApplication(
    application, useKnownAcademicEntry: useKnownAcademicEntry,
  ));

  Future<WebPageRequest> _prepareMobileApplication(
    MobileApplication application, {
    required bool useKnownAcademicEntry,
  }) async {
    if (!BusinessAccess.mobile) return Future.error(StateError('此功能暂不可用'));
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      throw StateError('移动应用需要使用移动华交登录系统');
    }
    final revision = authentication.mobileAccountRevision;
    final generation = _directoryGenerations[account.studentId] ?? 0;
    void checkCurrent() {
      authentication.checkMobileAccount(account.studentId, revision);
      if (!_directoryCurrent(account, generation)) {
        throw const AuthenticationException('账户已变更', code: 'ACCOUNT_CHANGED');
      }
    }
    if (useKnownAcademicEntry) {
      final session = sessions.read(account.studentId, SessionPartition.mobilePortal);
      final verify = session.values['verify']?.trim();
      if (verify != null && verify.isNotEmpty &&
          session.values.containsKey(MobileContainerAuthorization.userInfoKey)) {
        final request = await mobileApplicationLauncher.prepare(
          application,
          studentId: account.studentId,
          nativeMobile: Platform.isAndroid || Platform.isIOS,
          portalVerify: verify,
          directoryEntry: true,
          authorization: MobileContainerAuthorization(session),
        );
        checkCurrent();
        return request;
      }
    }
    final needsPortal = mobileApplicationLauncher.requiresMobilePortalSession(application);
    if (needsPortal) {
      await authentication.prepareMobileContainerSession(account.studentId);
      checkCurrent();
    }
    String? courseSystem2Password;
    if (application.url.host.toLowerCase() == 'campus.invalid') {
      courseSystem2Password = await authentication.readSavedPassword(
        account.studentId,
        AuthMode.jwxt,
      );
      checkCurrent();
    }
    var launchApplication = application;
    var directoryEntry = false;
    var session = sessions.read(account.studentId, SessionPartition.mobilePortal);
    final verify = session.values['verify'];
    if (needsPortal &&
        verify != null &&
        verify.isNotEmpty &&
        application.url.host != 'campus.invalid') {
      final directory = await loadMobileApplications(
        allowStaleOnFailure: false,
      );
      checkCurrent();
      for (final entry in directory) {
        if (entry.id == application.id) {
          launchApplication = entry;
          directoryEntry = true;
          break;
        }
      }
      if (!directoryEntry) {
        throw StateError('此应用已不在当前目录中，请刷新移动应用列表');
      }
      session = sessions.read(account.studentId, SessionPartition.mobilePortal);
    }
    final request = await mobileApplicationLauncher.prepare(
      launchApplication,
      studentId: account.studentId,
      courseSystem2Password: courseSystem2Password,
      nativeMobile: Platform.isAndroid || Platform.isIOS,
      portalVerify: session.values['verify'],
      directoryEntry: directoryEntry,
      authorization: MobileContainerAuthorization(session),
    );
    checkCurrent();
    return request;
  }

  Future<WebPageRequest> prepareWebPageAgain(WebPageRequest request) async {
    if (activeAccount?.studentId != request.studentId) {
      throw StateError('当前账户已变更');
    }
    if (request.title == '学习通网页版') return prepareOnlineLearningPage();
    if (request.partition == SessionPartition.smartWork) {
      return prepareSmartWorkPage(
        request.url,
        title: request.title,
        backTitle: request.backTitle,
      );
    }
    if (request.partition == SessionPartition.mobilePortal) {
      final revision = authentication.mobileAccountRevision;
      final directory = await loadMobileApplications(
        allowStaleOnFailure: false,
      );
      authentication.checkMobileAccount(request.studentId, revision);
      final matches = directory.where(
        (entry) =>
            entry.name == request.title ||
            (entry.url.host == request.url.host &&
                entry.url.path == request.url.path),
      );
      if (matches.isNotEmpty) return prepareMobileApplication(matches.first);
      throw StateError('此应用已不在当前目录中，请刷新移动应用列表');
    }
    return request;
  }

  Future<WebPageRequest> prepareOnlineLearningPage({bool reuseStoredGrant = false}) async {
    final account = activeAccount;
    if (account == null) throw StateError('请先登录');
    if (!reuseStoredGrant || !webSessionBridge.hasStoredCampusGrant(account.studentId)) {
      await webSessionBridge.captureCampusCas(account.studentId);
      await authentication.ensureCasPortalSession(account.studentId);
    }
    return WebPageRequest(
      url: EcjtuEndpoints.chaoxingSsoEcjtu(),
      title: '学习通网页版',
      backTitle: '返回增强插件',
      studentId: account.studentId,
      partition: SessionPartition.cas,
      openChaoxingLearningSpace: true,
      authorizationHosts: {EcjtuEndpoints.casOrigin.host},
    );
  }

  Future<Uri> reconnectOnlineLearningPage(
    String studentId, {
    required bool manual,
  }) async {
    if (activeAccount?.studentId != studentId) {
      throw StateError('当前账户已变更');
    }
    await authentication.ensureCasPortalSession(studentId, manual: manual);
    return EcjtuEndpoints.chaoxingSsoEcjtu();
  }

  /// 校园网门户 HTTP 适配：手动跟随 302 以拿到 Location 判定结果。
  /// 超时统一 8 秒；超时会抛 TimeoutException，由调用方与
  /// "服务端明确报错" 区分处理（慢≠失败，等待后照常重试）。
  Future<Map<String, String>> _campusGet(String url) async {
    final response = await http.send(
      SchoolRequest(
        method: 'GET',
        uri: Uri.parse(url),
        partition: SessionPartition.payment,
        followRedirects: false,
        timeout: const Duration(seconds: 8),
      ),
    );
    return {
      'location': response.headers['location'] ?? '',
      'body': response.text,
      'statusCode': response.statusCode.toString(),
    };
  }

  Future<Map<String, String>> _campusPost(
    String url, {
    Map<String, String>? body,
  }) async {
    final encoded = body == null || body.isEmpty
        ? ''
        : body.entries
              .map(
                (entry) =>
                    '${Uri.encodeComponent(entry.key)}='
                    '${Uri.encodeComponent(entry.value)}',
              )
              .join('&');
    final response = await http.send(
      SchoolRequest(
        method: 'POST',
        uri: Uri.parse(url),
        partition: SessionPartition.payment,
        followRedirects: false,
        timeout: const Duration(seconds: 8),
        body: encoded.isEmpty ? null : encoded,
        headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
      ),
    );
    return {'location': response.headers['location'] ?? ''};
  }

  Future<WebPageRequest> prepareSmartWorkPage(
    Uri url, {
    Map<String, String> formData = const <String, String>{},
    ({String id, bool submit})? counselorEvaluation,
    bool enableMutualEvaluation = false,
    bool waitForMutualEvaluationState = false,
    bool reuseStoredIdentity = false,
    String title = '工作台',
    String backTitle = '返回工作台',
  }) async {
    final account = activeAccount;
    if (account == null) throw StateError('请先登录');
    final token = await _applicationRead(() => smartWork.ensureWebSession(
      account.studentId, reuseStoredIdentity: reuseStoredIdentity,
    ));
    return WebPageRequest(
      url: url,
      title: title,
      backTitle: backTitle,
      studentId: account.studentId,
      partition: SessionPartition.smartWork,
      webToken: token,
      formData: formData,
      counselorEvaluation: counselorEvaluation,
      enableMutualEvaluation: enableMutualEvaluation,
      waitForMutualEvaluationState: waitForMutualEvaluationState,
      enableSmartWorkRecovery: true,
    );
  }

  Future<WebPageRequest> preparePhysicsOfficialPage() async {
    final account = activeAccount;
    if (account == null) throw StateError('请先登录');
    if (account.authMode == AuthMode.mobile) {
      final revision = authentication.mobileAccountRevision;
      await authentication.ensureMobilePortalSession(account.studentId);
      final current = authentication.checkMobileAccount(account.studentId, revision);
      final verify = sessions
          .read(current.studentId, SessionPartition.mobilePortal)
          .values['verify'];
      if (verify == null || verify.isEmpty) {
        throw StateError('移动华交会话已失效，请重新登录');
      }
      final target = Uri.parse('http://campus.invalid/sample/57b5a259c4');
      return WebPageRequest(
        url: EcjtuEndpoints.mobileAuthorize(
          clientId: 'local-application',
          state: 'ecjtu',
          redirectUri: EcjtuEndpoints.mobileApplicationRedirect(target),
          verify: verify,
        ),
        title: '物理实验',
        backTitle: '返回工作台',
        studentId: current.studentId,
        partition: SessionPartition.mobilePortal,
        userAgent: WebPageRequest.mobileApplicationUserAgent,
        requestHeaders: WebPageRequest.mobileApplicationHeaders,
        enablePhysicalExperimentRecovery: true,
      );
    }
    return WebPageRequest(
      url: EcjtuEndpoints.physicsExperimentOfficial,
      physicsCasPassword: await authentication.readSavedPassword(
        account.studentId,
        AuthMode.cas,
      ),
      title: '物理实验',
      backTitle: '返回工作台',
      studentId: account.studentId,
      partition: account.authMode == AuthMode.cas
          ? SessionPartition.cas
          : SessionPartition.jwxt,
      enablePhysicalExperimentRecovery: true,
    );
  }

  Future<Uri?> recoverPhysicsNavigation(Uri currentUrl) async {
    final account = activeAccount;
    if (account == null) return null;
    if (account.authMode == AuthMode.mobile &&
        (_isAtrustPublicCasLogin(currentUrl) || _isCasLogin(currentUrl))) {
      return _recoverMobileAtrustAuthorization(account);
    }
    return null;
  }

  Future<Uri?> recoverSmartWorkNavigation(Uri currentUrl, Uri targetUrl) async {
    final account = activeAccount;
    if (account == null) return null;
    if (_isAtrustCasServiceLogin(currentUrl) &&
        account.authMode == AuthMode.mobile) {
      return _recoverMobileAtrustAuthorization(account);
    }
    if (_isAtrustPortalReturn(currentUrl)) return targetUrl;
    if (_isSmartWorkLoginUrl(currentUrl)) {
      await smartWork.login(
        account.studentId,
        force: true,
        reportRecovery: false,
      );
      return targetUrl;
    }
    return null;
  }

  Future<Uri?> _recoverMobileAtrustAuthorization(
    AccountIdentity account,
  ) async {
    final revision = authentication.mobileAccountRevision;
    await authentication.ensureMobilePortalSession(account.studentId);
    if (revision != authentication.mobileAccountRevision ||
        activeAccount?.studentId != account.studentId ||
        activeAccount?.authMode != account.authMode) {
      return null;
    }
    final verify = sessions
        .read(account.studentId, SessionPartition.mobilePortal)
        .values['verify'];
    return verify == null || verify.isEmpty
        ? EcjtuEndpoints.mobileAtrustAuthorizeFallback()
        : EcjtuEndpoints.mobileAtrustAuthorize(verify: verify);
  }

  Future<Uri?> recoverMobileApplicationNavigation(
    Uri currentUrl,
    Uri targetUrl, {
    required bool fallbackAttempted,
    required String? portalOwner,
  }) async {
    if (fallbackAttempted || portalOwner == null || recovery.offline ||
        activeAccount?.studentId != portalOwner ||
        !currentUrl.hasAuthority || !{'http', 'https'}.contains(currentUrl.scheme) ||
        currentUrl.origin != EcjtuEndpoints.casOrigin.origin ||
        !_isCasLogin(currentUrl) ||
        !targetUrl.hasAuthority || targetUrl.userInfo.isNotEmpty ||
        !{'http', 'https'}.contains(targetUrl.scheme)) return null;
    final revision = authentication.mobileAccountRevision;
    await _applicationRead(() => _renewRejectedPortal(portalOwner));
    if (revision != authentication.mobileAccountRevision ||
        activeAccount?.studentId != portalOwner || recovery.offline) return null;
    return targetUrl;
  }

  Future<ElectricityRechargeState> loadElectricity(
    Map<String, String> location,
  ) {
    if (!BusinessAccess.plugin('electricity')) return Future.error(StateError('此功能暂不可用'));
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      return Future.error(StateError('电费充值需要使用移动华交登录系统'));
    }
    Future<ElectricityRechargeState> load() async {
      final settings = await settingsStorage.read(account.studentId);
      if (settings.offlineMode) {
        final cached = await electricityStorage.readSnapshot(account.studentId);
        if (cached != null)
          return ElectricityRechargeState.fromJson(cached['state']);
        throw StateError('本机暂无电费查询记录');
      }
      await http.aiNetwork?.reserveNative('electricity');
      final state = await electricity.loadState(
        studentId: account.studentId,
        selectedValues: location,
      );
      if (activeAccount?.studentId != account.studentId) {
        throw StateError('当前账户已变更');
      }
      await electricityStorage.writeSnapshot(account.studentId, state);
      return state;
    }

    return http.aiNetwork?.protect(load, feature: 'electricity') ?? load();
  }

  Future<Map<String, Object?>?> readElectricityCached() async {
    final account = activeAccount;
    if (account == null) return null;
    return electricityStorage.readSnapshot(account.studentId);
  }

  Future<ElectricityPaymentResult> createElectricityPayment({
    required Map<String, String> location,
    required String amount,
    required String payCode,
  }) {
    if (!BusinessAccess.plugin('electricity')) return Future.error(StateError('此功能暂不可用'));
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      return Future.error(StateError('电费充值需要使用移动华交登录系统'));
    }
    return electricity.createPayment(
      studentId: account.studentId,
      location: location,
      amount: amount,
      payCode: payCode,
      iosAppReturn: Platform.isIOS,
    );
  }

  Future<ElectricityPaymentStatus> loadElectricityPaymentStatus({
    required String payCode,
    required String partnerJourno,
  }) {
    if (!BusinessAccess.plugin('electricity')) return Future.error(StateError('此功能暂不可用'));
    final account = activeAccount;
    if (account == null || account.authMode != AuthMode.mobile) {
      return Future.error(StateError('电费充值需要使用移动华交登录系统'));
    }
    return electricity.paymentStatus(
      studentId: account.studentId,
      payCode: payCode,
      partnerJourno: partnerJourno,
    );
  }

  Future<List<String>> readElectricityCustomAmounts() async {
    final account = activeAccount;
    if (account == null) return const <String>[];
    return electricityStorage.readCustomAmounts(account.studentId);
  }

  Future<void> saveElectricityCustomAmounts(List<String> amounts) async {
    final account = activeAccount;
    if (account == null) return;
    return electricityStorage.writeCustomAmounts(account.studentId, amounts);
  }

  Future<ElectricityPendingPayment?> readElectricityPending() async {
    final account = activeAccount;
    if (account == null) return null;
    return electricityStorage.readLatest(account.studentId);
  }

  Future<void> saveElectricityPending(ElectricityPendingPayment payment) async {
    final account = activeAccount;
    if (account == null) return;
    return electricityStorage.writePending(account.studentId, payment);
  }

  Future<void> clearElectricityPending() async {
    final account = activeAccount;
    if (account == null) return;
    return electricityStorage.clearPending(account.studentId);
  }

  Future<SmartWorkPersonalSnapshot> readSmartWorkCached() {
    if (isDemoAccount)
      return Future.value(DemoAccounts.smartWork(demoAccountIndex));
    final account = activeAccount;
    if (account == null) return Future.value(const SmartWorkPersonalSnapshot());
    return smartWork.readCached(account.studentId);
  }

  Future<SmartWorkPersonalLoadResult> loadSmartWorkPersonal({
    bool refresh = true,
    bool force = false,
    bool essentialOnly = true,
  }) async {
    if (!BusinessAccess.info) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount)
      return SmartWorkPersonalLoadResult(
        snapshot: DemoAccounts.smartWork(demoAccountIndex),
      );
    final account = activeAccount;
    if (account == null) {
      return Future.error(StateError('请先登录'));
    }
    final key = essentialOnly ? 'smartWork' : 'smartWorkFull';
    final id = account.studentId;
    if (!refresh ||
        (!force &&
            (_isSmartWorkFresh('$key|$id') ||
                _isSmartWorkFresh('smartWorkFull|$id')))) {
      return smartWork.load(studentId: id, refresh: false);
    }
    return _refreshSmartWorkPersonal(
      account.studentId,
      essentialOnly: essentialOnly,
    );
  }

  Future<SmartWorkPersonalLoadResult> loadSmartWorkPersonalSection(
    String section,
  ) async {
    if (!BusinessAccess.info) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount)
      return SmartWorkPersonalLoadResult(
        snapshot: DemoAccounts.smartWork(demoAccountIndex),
      );
    final account = activeAccount;
    if (account == null) throw StateError('请先登录');
    final id = account.studentId;
    final key = 'smartWorkSection|$id|$section';
    if (_isSmartWorkFresh(key)) {
      return SmartWorkPersonalLoadResult(
        snapshot: await smartWork.readCached(id),
        fetchedSections: const <String>{},
      );
    }
    final generation = smartWork.cacheGeneration(id);
    final requestKey = '$key|$generation';
    final existing = _smartWorkSectionPending[requestKey];
    if (existing != null) return existing;
    late final Future<SmartWorkPersonalLoadResult> pending;
    pending = smartWork
        .load(studentId: id, section: section, essentialOnly: false)
        .then((result) async {
          if (generation == smartWork.cacheGeneration(id) &&
              identical(_smartWorkSectionPending[requestKey], pending) &&
              !result.superseded &&
              !result.sessionExpired &&
              result.failures.isEmpty) {
            final errors = result.snapshot.studentProfile?.sectionErrors;
            await Future.wait([
              for (final part in result.fetchedSections ?? <String>{section})
                if ((errors?[part] ?? '').isEmpty)
                  _stampSmartWork(id, 'smartWorkSection|$id|$part'),
            ]);
          }
          return result;
        })
        .whenComplete(() {
          if (identical(_smartWorkSectionPending[requestKey], pending)) {
            _smartWorkSectionPending.remove(requestKey);
          }
        });
    _smartWorkSectionPending[requestKey] = pending;
    return pending;
  }

  Future<SmartWorkPersonalLoadResult> _refreshSmartWorkPersonal(
    String studentId, {
    bool essentialOnly = true,
  }) async {
    final generation = smartWork.cacheGeneration(studentId);
    final result = await smartWork.load(
      studentId: studentId,
      refresh: true,
      essentialOnly: essentialOnly,
    );
    if (generation == smartWork.cacheGeneration(studentId)) {
      await _recordSmartWorkPersonalFetch(
        studentId,
        result,
        essentialOnly: essentialOnly,
      );
    }
    return result;
  }

  Future<void> _recordSmartWorkPersonalFetch(
    String studentId,
    SmartWorkPersonalLoadResult result, {
    required bool essentialOnly,
  }) async {
    if (result.superseded || result.sessionExpired) return;
    final fetched = result.fetchedSections;
    final full = !essentialOnly && result.complete;
    final essential = fetched == null
        ? !result.sessionExpired && result.failures.isEmpty
        : fetched.containsAll(const ['profile', 'sport', 'evaluation']);
    final keys = <String>{
      if (full) 'smartWorkFull|$studentId',
      if (essential) 'smartWork|$studentId',
      for (final section in fetched ?? const <String>{})
        if (section == 'menu') 'smartWorkPersonalMenu|$studentId'
        else 'smartWorkSection|$studentId|$section',
    };
    await Future.wait([
      for (final key in keys) _stampSmartWork(studentId, key),
    ]);
  }

  Future<void> _stampSmartWork(String id, String key) async {
    if (!smartWork.snapshotSaved(id)) return;
    await recordFetchedAt(key, persistent: _smartWorkCachePersistent);
  }

  bool _isSmartWorkFresh(String key) {
    if (_smartWorkCacheFreshness <= Duration.zero ||
        (!_smartWorkCachePersistent && !_fetchedThisSession.contains(key))) {
      return false;
    }
    final fetchedAt = cachedFetchedAt(
      key,
      persistent: _smartWorkCachePersistent,
    );
    final id = activeAccount?.studentId;
    return fetchedAt != null && id != null && !smartWork.clearedAfter(id, fetchedAt) &&
        DateTime.now().difference(fetchedAt) < _smartWorkCacheFreshness;
  }

  bool get smartWorkServiceMenuFresh {
    final id = activeAccount?.studentId;
    return isDemoAccount || (id != null && _isSmartWorkFresh('smartWorkServiceMenu|full|$id'));
  }

  bool get smartWorkPersonalMenuFresh {
    final id = activeAccount?.studentId;
    return isDemoAccount || (id != null &&
        (_isSmartWorkFresh('smartWorkPersonalMenu|$id') ||
         _isSmartWorkFresh('smartWorkFull|$id')));
  }

  Future<List<SmartWorkServiceMenuItem>> loadSmartWorkServiceMenu({bool force = false}) {
    if (!BusinessAccess.services) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount)
      return Future.value(DemoAccounts.smartWork(demoAccountIndex).serviceMenu);
    final account = activeAccount;
    if (account == null) return Future.error(StateError('请先登录'));
    final id = account.studentId;
    final requestKey = '$id|${account.authMode.name}|$force|${smartWork.cacheGeneration(id)}';
    return _serviceMenuPending.putIfAbsent(
      requestKey,
      () => _readServiceMenu(id, force).whenComplete(() {
        _serviceMenuPending.remove(requestKey);
      }),
    );
  }

  Future<List<SmartWorkServiceMenuItem>> _readServiceMenu(String id, bool force) async {
    final key = 'smartWorkServiceMenu|full|$id';
    final generation = smartWork.cacheGeneration(id);
    if (!force && _isSmartWorkFresh(key)) {
      final items = (await smartWork.readCached(id)).serviceMenu;
      if (items.isNotEmpty || generation != smartWork.cacheGeneration(id)) return items;
    }
    final items = await smartWork.loadServiceMenu(studentId: id);
    if (generation == smartWork.cacheGeneration(id)) {
      await _stampSmartWork(id, key);
    }
    return items;
  }

  Future<List<SmartWorkPersonalMenuItem>> loadSmartWorkPersonalMenu({bool force = false}) {
    if (!BusinessAccess.info) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount) {
      return Future.value(DemoAccounts.smartWork(demoAccountIndex).menuItems);
    }
    final account = activeAccount;
    if (account == null) return Future.error(StateError('请先登录'));
    final id = account.studentId;
    final requestKey = '$id|${account.authMode.name}|$force|${smartWork.cacheGeneration(id)}';
    return _personalMenuPending.putIfAbsent(
      requestKey,
      () => _readPersonalMenu(id, force).whenComplete(() {
        _personalMenuPending.remove(requestKey);
      }),
    );
  }

  Future<List<SmartWorkPersonalMenuItem>> _readPersonalMenu(String id, bool force) async {
    final key = 'smartWorkPersonalMenu|$id';
    final generation = smartWork.cacheGeneration(id);
    if (!force && (_isSmartWorkFresh(key) || _isSmartWorkFresh('smartWorkFull|$id'))) {
      final items = (await smartWork.readCached(id)).menuItems;
      if (items.isNotEmpty || generation != smartWork.cacheGeneration(id)) return items;
    }
    final items = await smartWork.loadPersonalMenu(studentId: id);
    if (generation == smartWork.cacheGeneration(id)) {
      await _stampSmartWork(id, key);
    }
    return items;
  }

  String get _notificationStudentId {
    final id = activeAccount?.studentId;
    if (id == null || id.isEmpty) throw StateError('请先登录');
    return id;
  }

  List<SmartWorkNotificationGroup> _demoNotificationGroups() => [
    for (final module in SmartWorkNotificationGroup.standardModules)
      SmartWorkNotificationGroup(
        modular: module,
        sendUid: 0,
        latest: DemoAccounts.notifications(module).first.content,
        unreadCount:
            _demoReadNotificationGroups.contains(
              '${activeAccount!.studentId}|$module',
            )
            ? 0
            : 1,
      ),
  ];

  Future<int> loadSmartWorkUnreadCount() => !BusinessAccess.notifications ? Future.value(0) : isDemoAccount
      ? Future.value(
          _demoNotificationGroups().fold<int>(
            0,
            (sum, group) => sum + group.unreadCount,
          ),
        )
      : _readSmartWorkUnreadCount(_notificationStudentId);

  Future<int> _readSmartWorkUnreadCount(String id) async {
    final cache = smartWork.notificationCache(id);
    final count = await smartWork.loadNotificationUnreadCount(id);
    cache.updateCount(count);
    return count;
  }

  Future<List<SmartWorkNotificationGroup>> loadSmartWorkNotificationGroups() {
    if (!BusinessAccess.notifications) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount) return Future.value(_demoNotificationGroups());
    final id = _notificationStudentId;
    return smartWork.notificationCache(id).readGroups(
      _smartWorkCacheFreshness, () => smartWork.loadNotificationGroups(id),
    );
  }

  Future<SmartWorkNotificationPageResult> loadSmartWorkNotificationPage({
    required int modular,
    required int sendUid,
    required int page,
    required int total,
  }) {
    if (!BusinessAccess.notifications) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount) return Future.value(
          SmartWorkNotificationPageResult(
            items: page == 1 ? DemoAccounts.notifications(modular) : const [],
            total: DemoAccounts.notifications(modular).length,
          ),
        );
    final id = _notificationStudentId;
    Future<SmartWorkNotificationPageResult> fetch() => smartWork.loadNotificationPage(
      id, modular: modular, sendUid: sendUid, page: page, total: total,
    );
    return page == 1
        ? smartWork.notificationCache(id).readFirst(modular, sendUid, _smartWorkCacheFreshness, fetch)
        : fetch();
  }

  Future<void> markSmartWorkNotificationGroupRead({
    required int modular,
    required int sendUid,
  }) async {
    if (!BusinessAccess.notifications) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount) {
      _demoReadNotificationGroups.add('${activeAccount!.studentId}|$modular');
      return;
    }
    final id = _notificationStudentId;
    final cache = smartWork.notificationCache(id);
    await smartWork.markNotificationGroupRead(
      id,
      modular: modular,
      sendUid: sendUid,
    );
    cache.invalidateGroups();
  }

  /// 入学登记表下载（智慧学工）。
  Future<({String fileName, Uint8List bytes})> loadEnrollmentRegistration() {
    if (isDemoAccount) return DemoAccounts.enrollment(demoAccountIndex);
    final account = activeAccount;
    if (account == null) {
      return Future.error(StateError('请先登录'));
    }
    return smartWork.loadEnrollmentRegistration(account.studentId);
  }

  /// 通知分类列表。
  Future<List<NoticeCategory>> loadNoticeCategories() {
    if (!BusinessAccess.notices) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount) return Future.value(DemoAccounts.noticeCategories);
    final account = activeAccount;
    if (account == null) {
      return Future.error(StateError('请先登录'));
    }
    return noticesCalendar.loadNoticeCategories(
      studentId: account.studentId,
      authMode: account.authMode,
    );
  }

  Future<List<WorkbenchSearchEntry>> loadWorkbenchSearchEntries({
    bool offline = false,
  }) async {
    final account = activeAccount;
    if (account == null) throw StateError('请先登录');

    final entries = <WorkbenchSearchEntry>[
      ...WorkbenchSearchCatalog.roots(
        noticesAvailable: account.authMode != AuthMode.jwxt,
      ),
      ...WorkbenchSearchCatalog.personalSections,
      ...WorkbenchSearchCatalog.enhancements,
    ];
    final id = account.studentId;
    final generation = _directoryGenerations[id] ?? 0;
    late final snapshot = readSmartWorkCached();
    Future<List<T>> menu<T>(
      Future<List<T>> Function() load,
      List<T> Function(SmartWorkPersonalSnapshot) select,
    ) async {
      if (!offline && !recovery.offline) {
        try {
          return await load();
        } catch (_) {}
      }
      try {
        return select(await snapshot);
      } catch (_) {
        return <T>[];
      }
    }

    Future<List<MobileApplication>> mobile() async {
      if (!BusinessAccess.mobile || account.authMode != AuthMode.mobile || isDemoAccount) return const [];
      try {
        return await loadMobileApplications(offline: offline);
      } catch (_) {
        return const [];
      }
    }

    final (services, personal, apps) = await (
      !BusinessAccess.services ? Future.value(<SmartWorkServiceMenuItem>[]) : menu<SmartWorkServiceMenuItem>(
        loadSmartWorkServiceMenu, (data) => data.serviceMenu,
      ),
      !BusinessAccess.info ? Future.value(<SmartWorkPersonalMenuItem>[]) : menu<SmartWorkPersonalMenuItem>(
        loadSmartWorkPersonalMenu, (data) => data.menuItems,
      ),
      mobile(),
    ).wait;
    if (!_directoryCurrent(account, generation)) return entries.where(BusinessAccess.entry).toList();
    entries.addAll(services.map(WorkbenchSearchCatalog.service));
    entries.addAll(
      personal
          .where((item) => item.name.isNotEmpty &&
              !{'家庭信息', '宿舍成员', '学籍异动'}.contains(item.name))
          .map(WorkbenchSearchCatalog.personal),
    );
    if (apps.isNotEmpty) {
      final enriched = _mergePsychology(apps, services);
      if (identical(_mobileAppsEnrichedMemory[id], apps)) {
        _mobileAppsEnrichedMemory[id] = enriched;
      }
      entries.addAll(enriched.map(WorkbenchSearchCatalog.mobile));
    }
    final unique = <String, WorkbenchSearchEntry>{};
    for (final entry in entries) {
      if (BusinessAccess.entry(entry)) unique.putIfAbsent(entry.deduplicationKey, () => entry);
    }
    return unique.values.toList(growable: false);
  }

  Future<SmartWorkGenericRecords> loadSmartWorkGeneric({
    required String name,
    String url = '',
    String source = '',
  }) async {
    if (!BusinessAccess.info) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount)
      return DemoAccounts.genericRecords(
        demoAccountIndex,
        name,
        url: url,
        source: source,
      );
    final account = activeAccount;
    if (account == null) {
      return Future.error(StateError('请先登录'));
    }
    final id = account.studentId;
    if (name == '我的奖状' && source.isEmpty) source = 'award-management';
    final key = 'smartWorkGeneric|$id|$name|$url|$source';
    final generation = smartWork.cacheGeneration(id);
    if (_isSmartWorkFresh(key)) {
      final cached = await smartWork.readCached(id);
      final records = cached.genericRecords[name];
      if (records != null && records.url == url && records.source == source) return records;
      if (generation != smartWork.cacheGeneration(id)) {
        throw const SmartWorkRequestException('无法获取该项目的信息');
      }
    }
    final records = await smartWork.loadGeneric(
      studentId: id,
      name: name,
      url: url,
      source: source,
    );
    if (generation == smartWork.cacheGeneration(id)) {
      await _stampSmartWork(id, key);
    }
    return records;
  }

  Future<void> invalidateSmartWorkFreshness(
    String studentId, {
    bool clearDirectories = false,
  }) async {
    final target = studentId.trim();
    if (target.isEmpty) return;
    final directories = invalidateApplicationDirectories(target, clear: clearDirectories);
    smartWork.invalidate(target);
    final generation = smartWork.cacheGeneration(target);
    _smartWorkFreshnessGenerations[target] = generation;
    final sectionPrefix = 'smartWorkSection|$target|';
    _smartWorkSectionPending.removeWhere(
      (key, _) => key.startsWith(sectionPrefix),
    );
    final exact = {
      'smartWork|$target', 'smartWorkFull|$target',
      'smartWorkServiceMenu|$target', 'smartWorkServiceMenu|full|$target',
      'smartWorkPersonalMenu|$target',
    };
    bool matches(String key) => exact.contains(key) ||
        key.startsWith(sectionPrefix) || key.startsWith('smartWorkGeneric|$target|');
    _fetchedAtMemory.removeWhere((key, _) => matches(key));
    _fetchedThisSession.removeWhere(matches);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_smartWorkFreshnessGenerations[target] == generation) {
        await Future.wait([
          for (final key in prefs.getKeys())
            if (key.startsWith(_fetchedAtPrefix) &&
                matches(key.substring(_fetchedAtPrefix.length)) &&
                !_fetchedThisSession.contains(key.substring(_fetchedAtPrefix.length)))
              prefs.remove(key),
        ]);
      }
    } catch (_) {}
    await directories;
  }

  Future<NoticePage> loadNoticePreview({
    bool force = false,
    bool offline = false,
  }) => loadNotices(force: force, page: 1, offline: offline);

  Future<NoticePage> loadNotices({
    bool force = false,
    int page = 1,
    bool offline = false,
    String keyword = '',
    String category = '',
  }) async {
    if (!BusinessAccess.notices) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount)
      return DemoAccounts.notices(
        demoAccountIndex,
        keyword: keyword,
        category: category,
        page: page,
      );
    final account = activeAccount;
    if (account == null) return Future.error(StateError('请先登录'));
    final revision = authentication.mobileAccountRevision;
    for (var attempt = 1; ; attempt++) {
      if (authentication.mobileAccountRevision != revision) {
        throw StateError('当前账户已变更');
      }
      try {
        return await noticesCalendar.loadNotices(
          studentId: account.studentId,
          authMode: account.authMode,
          force: force,
          page: page,
          offline: offline,
          keyword: keyword,
          category: category,
        );
      } on NoticesCalendarRequestException catch (error) {
        if (offline || attempt >= 3 || error.code != 'NOTICE_REQUEST_FAILED' ||
            error.sessionExpired) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 250 * attempt));
      }
    }
  }

  Future<NoticeDetail> loadNoticeDetail(String id, {NoticeItem? notice}) async {
    if (!BusinessAccess.notices) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount) return DemoAccounts.noticeDetail(demoAccountIndex, id);
    final account = activeAccount;
    if (account == null) return Future.error(StateError('请先登录'));
    return noticesCalendar.loadNoticeDetail(
      studentId: account.studentId,
      authMode: account.authMode,
      id: id,
      notice: notice,
    );
  }

  Future<Uint8List> _readNoticeAttachment(
    String id, AuthMode mode, Future<Uint8List> Function() read,
  ) async {
    final revision = authentication.mobileAccountRevision;
    void checkOwner() {
      if (revision != authentication.mobileAccountRevision ||
          activeAccount?.studentId != id || activeAccount?.authMode != mode) {
        throw const AuthenticationException('账户已变更', code: 'ACCOUNT_CHANGED');
      }
      if (recovery.offline) {
        throw const SessionRecoveryUnavailable('当前处于离线模式');
      }
    }

    checkOwner();
    final bytes = await _applicationRead(read);
    checkOwner();
    return bytes;
  }

  Future<Uint8List> loadNoticeAsset(Uri url, {NoticeSource? source}) async {
    if (!BusinessAccess.notices) return Future.error(StateError('此功能暂不可用'));
    final account = activeAccount;
    if (account == null) return Future.error(StateError('请先登录'));
    if (isDemoAccount) return DemoAccounts.noticeAsset(url);
    return noticesCalendar.loadNoticeAsset(
      studentId: account.studentId,
      authMode: account.authMode,
      url: url,
      source: source,
    );
  }

  Future<SchoolCalendarCatalog> loadSchoolCalendars({
    bool force = false,
    String year = '',
  }) {
    if (!BusinessAccess.calendar) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount)
      return Future.value(DemoAccounts.schoolCalendars(year: year));
    return noticesCalendar.loadSchoolCalendars(force: force, year: year);
  }

  Future<SchoolCalendarFile> loadSchoolCalendarFile(
    String year, {
    bool force = false,
  }) {
    if (!BusinessAccess.calendar) return Future.error(StateError('此功能暂不可用'));
    if (isDemoAccount) return DemoAccounts.schoolCalendarFile(year);
    return noticesCalendar.loadSchoolCalendarFile(year: year, force: force);
  }

  Future<List<QuickLeaveTemplate>> readLeaveTemplates() {
    return enhancements.readTemplates(activeAccount?.studentId);
  }

  Future<void> saveLeaveTemplates(List<QuickLeaveTemplate> templates) {
    return enhancements.writeTemplates(templates, activeAccount?.studentId);
  }

  void dispose() => http.dispose();

  String _calendarDateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String _refreshErrorText(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');

  bool _isCasLogin(Uri value) =>
      value.host.toLowerCase() == EcjtuEndpoints.casOrigin.host &&
      value.path == '/sample/a5a648eb24';

  bool _isAtrustPublicCasLogin(Uri value) =>
      value.scheme == 'https' &&
      value.host.toLowerCase() == 'campus.invalid' &&
      value.port == 4431 &&
      value.path == '/sample/d94a2451a5';

  bool _isAtrustCasServiceLogin(Uri value) {
    if (!_isCasLogin(value)) return false;
    final service = Uri.tryParse(value.queryParameters['service'] ?? '');
    return service != null &&
        service.scheme == 'https' &&
        service.host.toLowerCase() == 'campus.invalid' &&
        service.port == 4431 &&
        service.path == '/sample/51cfc072f5';
  }

  bool _isAtrustPortalReturn(Uri value) =>
      value.scheme == 'https' &&
      value.host.toLowerCase() == 'campus.invalid' &&
      (value.port == 443 || value.port == 4431) &&
      (value.path == '/sample/cd01c5a257' ||
          value.path == '/sample/ba5914e8a3');

  bool _isAtrustShortcut(Uri value) =>
      value.scheme == 'https' &&
      value.host.toLowerCase() == 'campus.invalid' &&
      value.port == 4431 &&
      value.path == '/sample/ba5914e8a3';

  bool _isSmartWorkLoginUrl(Uri value) =>
      value.scheme == 'https' &&
      value.host.toLowerCase() == EcjtuEndpoints.mobileOrigin.host &&
      (value.path.contains('/login') || value.path.contains('/oauth'));

  void _publishAccountRefreshState({
    required bool running,
    required String activeStudentId,
    required Map<String, AccountRefreshSummary> accounts,
  }) {
    _accountRefreshState = AccountRefreshState(
      running: running,
      activeStudentId: activeStudentId,
      accounts: Map<String, AccountRefreshSummary>.unmodifiable(accounts),
    );
  }
}

class _CalendarRecoveryFailure implements Exception {
  const _CalendarRecoveryFailure(this.result);
  final CalendarReadResult result;
}
