import '../data/campus_data.dart';
import 'remote_features.dart';
import 'business_access.dart';
import '../widgets/feature_unavailable.dart';
import 'package:huazhu/widgets/ecjtu_feedback.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling, LocalBackdropScope, NativeBackdrop;
import '../widgets/mobile_sheet.dart';
import '../widgets/personal_space.dart';
import '../widgets/mobile_account_drawer.dart';
import '../widgets/ecjtu_back_gesture.dart';
import '../widgets/ecjtu_swipe_back.dart';
import '../features/authentication/account_access_challenge.dart';
import '../features/physics/physics_native_calculator.dart';
import 'ai_app_messaging.dart';
import '../features/ai/desktop_file_exports.dart';
import '../platform/native_document_save.dart';
import 'package:path_provider/path_provider.dart';
import '../features/physics/physics_storage_scope.dart';
import '../features/ai/ai_physics_calculations.dart';
import 'dart:convert';
import 'app_edition.dart';
import '../data/demo_accounts.dart';
import '../widgets/ecjtu_desktop_workbench_search.dart';
import '../widgets/ecjtu_retained_pages.dart';
import '../widgets/mobile_drawer_motion.dart';
import '../features/web/browser_navigation_recovery.dart';
import 'browser_account_session.dart';
import '../features/web/browser_login.dart';
import '../features/web/browser_shortcuts.dart';
import '../features/web/browser_page_configuration.dart';
import '../features/web/web_page_scripts.dart';
import '../features/web/web_pane_stack.dart';
import '../features/web/canvas_input_diagnostics.dart';
import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/ecjtu_mobile_shell.dart';
import '../theme/ecjtu_glass.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_inappwebview_windows/flutter_inappwebview_windows.dart'
    show WindowsInAppBrowser, WindowsInAppWebViewController;
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import '../data/app_models.dart';
import '../data/developer_api_config.dart';
import '../data/demo_mode_data.dart';
import '../data/service_contract.dart';
import '../features/calendar/calendar_page.dart';
import '../features/calendar/diary_models.dart';
import '../features/ai/ai.dart';
import '../features/ai/attachment_models.dart';
import '../features/ai/attachment_reader.dart';
import '../features/ai/provider_models.dart' show AiChatCancellation;
import '../features/ai/chat_page.dart';
import '../platform/ai_chat_window_host.dart';
import 'ai_chat_window_binding.dart';
import '../data/ai_network_attribution.dart';
import '../data/ai_native_network.dart';
import '../data/ai_calendar_request_policy.dart';
import '../data/mobile_application_model.dart' show MobileApplication;
import '../data/ai_notice_request_policy.dart';
import '../widgets/ecjtu_image_cache.dart';
import 'ai_app_approval.dart';
import 'ai_app_settings.dart';
import 'ai_app_academic_data.dart';
import 'ai_app_business_actions.dart';
import 'ai_app_browser_controls.dart';
import 'ai_app_classrooms.dart';
import 'ai_app_school_calendar.dart';
import '../features/workbench/pdf_content_reader.dart';
import '../features/web/web_page_controls.dart';
import '../features/web/web_document_title.dart';
import 'ai_notice_query_memory.dart';
import 'ai_local_controls.dart';
import '../features/ai/mobile_ai_activity.dart';
import '../widgets/ai_controls_scope.dart';
import '../features/calendar/calendar_models.dart';
import '../features/calendar/calendar_result_cache.dart';
import '../features/calendar/calendar_cache_window.dart';
import '../features/arrangement/arrangement_page.dart';
import '../features/arrangement/jwxt_info_tools_page.dart';
import '../features/arrangement/weixin_empty_classroom_client.dart';
import '../features/arrangement/weixin_credit_client.dart';
import '../features/arrangement/arrangement_models.dart';
import '../features/arrangement/academic_snapshot_storage.dart';
import '../features/arrangement/academic_snapshot_fallback.dart';
import '../features/arrangement/curriculum_models.dart';
import '../features/arrangement/jwxt_arrangement_client.dart';
import '../features/arrangement/jwxt_experiment_client.dart';
import '../features/arrangement/empty_classroom_client.dart';
import '../features/arrangement/jwxt_curriculum_client.dart';
import '../features/arrangement/jwxt_score_client.dart';
import '../features/arrangement/jwxt_evaluation_client.dart';
import '../features/arrangement/jwxt_evaluation_page.dart' show JwxtEvaluationPage;
import '../features/arrangement/score_models.dart';
import '../features/authentication/authentication_models.dart';
import '../features/authentication/authentication_page.dart';
import '../features/authentication/jwxt_recovery_dialog.dart';
import 'startup_splash.dart';
import '../platform/ios_platform.dart';
import '../features/authentication/jwxt_authentication_client.dart';
import '../features/mobile_apps/mobile_applications_page.dart';
import '../features/workbench/campus_application_directory.dart';
import '../features/enhancements/enhancements_page.dart';
import '../features/electricity/electricity_page.dart';
import '../features/enhancements/enhancement_models.dart';
import '../features/physics/physics_catalog.dart';
import '../features/physics/physics_page.dart';
import '../features/settings/settings_page.dart';
import '../features/settings/settings_models.dart';
import '../features/settings/settings_storage.dart';
import '../features/settings/settings_sync_status.dart';
import '../features/settings/account_manager_page.dart';
import '../features/settings/account_refresh_models.dart';
import '../features/workbench/workbench_page.dart';
import '../features/workbench/workbench_search_page.dart';
import '../features/workbench/workbench_search_catalog.dart';
import '../features/workbench/workbench_search_models.dart';
import '../features/workbench/smart_work_page.dart';
import '../features/workbench/smart_work_models.dart';
import '../features/workbench/notices_calendar_page.dart';
import '../features/workbench/notices_calendar_models.dart';
import '../features/workbench/mobile_messages_models.dart';
import '../features/workbench/mobile_messages_page.dart';
import '../features/workbench/mobile_message_controls.dart';
import '../features/web/authenticated_web_page.dart';
import '../features/web/browser_chrome.dart' show BrowserChrome;
import '../features/web/web_page_request.dart';
import '../features/ai/ai_playwright_browser.dart';
import '../features/ai/chat_execution_mode.dart' show AiAgentScope;
import '../features/web/web_render_mode.dart';
import '../features/web/web_view_runtime.dart';
import '../platform/windows_web_pane.dart';
import '../features/web/detached_browser_chrome.dart';
import '../features/ai/ai_mcp_server.dart';
import '../features/ai/chat_system_prompt.dart';
import '../platform/native_browser_host.dart';
import '../platform/windows_close.dart';
import '../theme/ecjtu_theme.dart';
import '../widgets/ecjtu_widgets.dart';
import '../widgets/ecjtu_native_controls.dart';
import '../widgets/ecjtu_desktop_shell.dart';
import '../widgets/ecjtu_desktop_navigation_scope.dart';
import 'runtime_services.dart';
import 'navigation_state_storage.dart';

part 'app_shell_view.dart';
part 'app_shell_navigation.dart';
part 'app_shell_sync.dart';
part 'app_shell_export.dart';
part 'app_shell_browser_shortcuts.dart';
part 'app_shell_messages.dart';
part 'app_shell_accounts.dart';
part 'app_shell_navigation_state.dart';
part 'app_shell_ai.dart';
part 'app_shell_ai_browser.dart';
part 'app_shell_ai_privacy.dart';
part 'app_shell_ai_data.dart';
part 'app_shell_ai_smart_work.dart';
part 'app_shell_ai_pages.dart';
part 'app_shell_ai_window.dart';
part 'app_shell_desktop.dart';
part 'app_shell_mobile.dart';

enum AppTab { calendar, workbench, academic, settings }

class _WebPaneTab {
  _WebPaneTab({
    required this.id,
    required this.request,
    this.preparation,
    this.retryPreparation,
    this.popupWindowId,
    this.openerTabId,
  });

  final int id;
  final WebPageRequest request;
  final String aiId = AiBrowserTab.newId();
  final WebPageControls localControls = WebPageControls();
  final Future<WebPageRequest>? preparation;
  final Future<WebPageRequest> Function()? retryPreparation;
  final int? popupWindowId;
  final int? openerTabId;
  String? pageTitle;
  Uint8List? favicon;
  Object? nativeViewId;
  final _nativeViewReady = Completer<Object?>();
  InAppWebViewKeepAlive? retainedView;
  bool restoreNativeView = false;
  bool isDetached = false;
  bool transferPending = false;
  bool awaitingInitialFrame = false;
  bool focusAddressOnStart = false;
  Future<void>? preparingFrame;

  Future<void> prepareFrame() {
    final id = nativeViewId;
    if (!Platform.isWindows || id is! int) return Future.value();
    return preparingFrame ??=
        const MethodChannel('com.pichillilorenzo/flutter_inappwebview_manager')
            .invokeMethod<void>('prepareTabFrame', {'id': id})
            .timeout(const Duration(milliseconds: 500))
            .catchError((Object _) {})
            .whenComplete(() => preparingFrame = null);
  }

  void registerNativeView(Object viewId) {
    nativeViewId = viewId;
    if (!_nativeViewReady.isCompleted) _nativeViewReady.complete(viewId);
  }

  Future<Object?> waitForNativeView() async =>
      nativeViewId ??
      await _nativeViewReady.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => null,
      );

  void disposeNativeView() {
    if (!_nativeViewReady.isCompleted) _nativeViewReady.complete(null);
    final view = retainedView;
    if (view == null || isDetached) return;
    retainedView = null;
    unawaited(
      InAppWebViewController.disposeKeepAlive(view).catchError((Object _) {}),
    );
  }
}

class _DetachedWebBrowser extends InAppBrowser {
  _DetachedWebBrowser({
    required this.automationTab,
    required this.onClosed,
    required this.onReady,
    required this.onFailed,
    required this.onDock,
    required this.onNewWindow,
    required this.onNewTab,
    required this.onOpenBrowserLibrary,
    required this.onOpenBrowserSettings,
    required this.onAddressSubmitted,
    required this.onOpenHistoryVisit,
    required this.onPopup,
    required this.onControllerReady,
    required this.onNavigation,
    required this.onLearningDocumentLoaded,
    required this.onLearningReconnect,
    required this.campusPortal,
    this.onFaviconChanged,
    required UnmodifiableListView<UserScript>? initialUserScripts,
    required WebViewEnvironment? environment,
    int? popupWindowId,
  }) : super(
         webViewEnvironment: environment,
         initialUserScripts: initialUserScripts,
         windowId: popupWindowId,
       ) {
    (platform as WindowsInAppBrowser).onAutomationTabRemoved = () =>
        automationListed = false;
    (platform as WindowsInAppBrowser).onAddressSubmitted = (address, newTab) {
      final url = Uri.tryParse(address);
      if (url != null &&
          const {'http', 'https'}.contains(url.scheme) &&
          url.host.isNotEmpty &&
          url.userInfo.isEmpty) {
        unawaited(newTab ? onOpenHistoryVisit(url) : onAddressSubmitted(url));
      }
    };
    addMenuItems([
      InAppBrowserMenuItem(
        id: 9106,
        title: '重新连接学习通',
        onClick: () => unawaited(onLearningReconnect()),
      ),
      InAppBrowserMenuItem(
        id: 9101,
        title: '复制链接',
        onClick: () => unawaited(_copyLink()),
      ),
      InAppBrowserMenuItem(
        id: 9102,
        title: '在默认浏览器中打开',
        onClick: () => unawaited(_openExternal()),
      ),
      InAppBrowserMenuItem(
        id: 9103,
        title: '移回侧栏',
        onClick: () => unawaited(_dock()),
      ),
      InAppBrowserMenuItem(
        id: 9104,
        title: '在新独立窗口打开',
        onClick: () => unawaited(_openNewWindow()),
      ),
      InAppBrowserMenuItem(
        id: 9105,
        title: '新建标签页',
        onClick: () => unawaited(onNewTab()),
      ),
      InAppBrowserMenuItem(
        id: 9107,
        title: '历史记录',
        onClick: () => unawaited(onOpenBrowserLibrary(false)),
      ),
      InAppBrowserMenuItem(
        id: 9108,
        title: '下载记录',
        onClick: () => unawaited(onOpenBrowserLibrary(true)),
      ),
      InAppBrowserMenuItem(
        id: 9109,
        title: '设置',
        onClick: () => unawaited(onOpenBrowserSettings()),
      ),
    ]);
  }

  final _WebPaneTab automationTab;
  bool automationListed = false;
  String? _automationTitle;

  final VoidCallback onClosed;
  final VoidCallback onReady;
  final VoidCallback onFailed;
  final Future<void> Function(Uri url, Uri? previousUrl) onDock;
  final Future<void> Function(Uri url) onNewWindow;
  final Future<void> Function() onNewTab;
  final Future<void> Function(bool downloads) onOpenBrowserLibrary;
  final Future<void> Function() onOpenBrowserSettings;
  final Future<void> Function(Uri url) onAddressSubmitted, onOpenHistoryVisit;
  final Future<bool> Function(int windowId, Uri? url) onPopup;
  final Future<bool> Function(Uri url) onNavigation;
  final Future<void> Function(Uri url, InAppWebViewController controller)
  onLearningDocumentLoaded;
  final Future<void> Function() onLearningReconnect;
  final bool campusPortal;
  final ValueChanged<Uint8List?>? onFaviconChanged;
  final Future<void> Function(InAppWebViewController controller)
  onControllerReady;
  bool _ready = false;
  bool _exited = false;
  final Completer<void> _exit = Completer<void>();
  Future<void> get whenExited => _exit.future;
  bool get isOpen => !_exited;
  (bool, String, double, String)? _chromeStyle;
  Uri? initialUri;
  Uri? _visitedUri, _previousVisitedUri;
  bool _docking = false;

  @override
  void onReceivedIcon(Uint8List icon) {
    if (!_exited) onFaviconChanged?.call(icon.isEmpty ? null : icon);
  }

  Future<void> updateChromeStyle({
    required bool dark,
    String? font,
    double textScale = 1,
    String colorStyle = 'blue',
  }) async {
    final style = (dark, font ?? 'SourceHanSansCN', textScale, colorStyle);
    if (_exited || _chromeStyle == style) return;
    try {
      await MethodChannel(
        'com.pichillilorenzo/flutter_inappbrowser_${platform.id}',
      ).invokeMethod<void>('setChromeStyle', {
        'dark': dark,
        'font': style.$2,
        'textScale': textScale,
        'colorStyle': colorStyle,
        ...EcjtuGlass.forBrightness(
          dark ? Brightness.dark : Brightness.light,
          DesktopColorStyleDetails.fromStorage(colorStyle),
        ).nativeChromeColors,
      });
      _chromeStyle = style;
    } on PlatformException {
      // Retry after the native window registers its channel.
    } on MissingPluginException {
      // Retry after the native window registers its channel.
    }
  }

  Future<Uri?> _currentUri() async {
    final value = await webViewController?.getUrl();
    final uri = value == null ? null : Uri.tryParse(value.toString());
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https')
        ? uri
        : initialUri;
  }

  Future<void> _copyLink() async {
    final url = await _currentUri();
    if (url != null) {
      await Clipboard.setData(ClipboardData(text: url.toString()));
    }
  }

  Future<void> _openExternal() async {
    final url = await _currentUri();
    if (url != null) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _dock() async {
    if (_docking || _exited) return;
    final url = _visitedUri ?? initialUri;
    if (url == null) return;
    _docking = true;
    try {
      await onDock(
        url,
        _previousVisitedUri?.host == url.host ? _previousVisitedUri : null,
      );
    } finally {
      _docking = false;
    }
  }

  Future<void> _openNewWindow() async {
    final url = await _currentUri();
    if (url != null) await onNewWindow(url);
  }

  Future<bool> mergeInto(_DetachedWebBrowser target) async {
    if (_exited || !target.isOpen) return false;
    try {
      final merged =
          await MethodChannel(
            'com.pichillilorenzo/flutter_inappbrowser_${platform.id}',
          ).invokeMethod<bool>('mergeInto', target.platform.id) ??
          false;
      if (merged) automationListed = true;
      return merged;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> closeTransferredTab() => MethodChannel(
    'com.pichillilorenzo/flutter_inappbrowser_${platform.id}',
  ).invokeMethod<void>('closeTransferredTab');

  Future<void> showWithoutActivation() => MethodChannel(
    'com.pichillilorenzo/flutter_inappbrowser_${platform.id}',
  ).invokeMethod<void>('showWithoutActivation');

  Future<void> showForDrag(Offset? grip) async {
    final channel = MethodChannel(
      'com.pichillilorenzo/flutter_inappbrowser_${platform.id}',
    );
    await channel.invokeMethod<void>('showForDrag', {
      'x': grip?.dx ?? 84.0,
      'y': grip?.dy ?? 11.0,
    });
  }

  Future<void> prepareChrome() => MethodChannel(
    'com.pichillilorenzo/flutter_inappbrowser_${platform.id}',
  ).invokeMethod<void>('prepareChrome');

  Future<void> showLearningAuthorizationError() => MethodChannel(
    'com.pichillilorenzo/flutter_inappbrowser_${platform.id}',
  ).invokeMethod<void>('showLearningAuthorizationError');

  void _reveal() {
    if (_ready || _exited) return;
    _ready = true;
    onReady();
  }

  void revealWhenReady() => _reveal();

  @override
  void onBrowserCreated() {
    final controller = webViewController;
    if (controller != null) {
      if (AppEdition.isDevelopment && campusPortal) {
        unawaited(_observeCampusRequests(controller));
      }
      unawaited(onControllerReady(controller));
    }
  }

  Future<void> _observeCampusRequests(InAppWebViewController controller) async {
    try {
      await controller.addDevToolsProtocolEventListener(
        eventName: 'Network.requestWillBeSent',
        callback: (data) {
          if (!_exited) DeveloperApiConfig.recordCampusBrowserEvent(data);
        },
      );
    } on PlatformException {
      // The browser view may close while the listener is being registered.
    }
  }

  @override
  void onPageCommitVisible(WebUri? url) {
    if (url != null && (url.scheme == 'http' || url.scheme == 'https')) {
      _reveal();
    }
  }

  @override
  void onLoadStop(WebUri? url) {
    final controller = webViewController;
    if (controller != null && url != null) {
      unawaited(onLearningDocumentLoaded(url.uriValue, controller));
    }
    if (CanvasInputDiagnostics.enabled && webViewController != null) {
      final controller = webViewController!;
      unawaited(
        Future<void>.delayed(const Duration(seconds: 2), () async {
          if (!_exited) {
            await CanvasInputDiagnostics.capture(controller, 'detached');
          }
        }),
      );
    }
    onPageCommitVisible(url);
  }

  @override
  Future<ServerTrustAuthResponse?> onReceivedServerTrustAuthRequest(
    URLAuthenticationChallenge challenge,
  ) async => BrowserPageConfiguration.campusCertificateResponse(challenge);

  @override
  void onReceivedHttpError(
    WebResourceRequest request,
    WebResourceResponse response,
  ) {
    if (request.isForMainFrame == true) {
      onPageCommitVisible(request.url);
    }
  }

  @override
  void onTitleChanged(String? title) {
    _automationTitle = title;
  }

  @override
  void onUpdateVisitedHistory(WebUri? url, bool? isReload) {
    if (url != null && {'http', 'https'}.contains(url.scheme)) {
      final current = Uri.parse(url.toString());
      if (current != _visitedUri) {
        _previousVisitedUri = _visitedUri;
        _visitedUri = current;
      }
    }
    if (CanvasInputDiagnostics.enabled && webViewController != null) {
      final controller = webViewController!;
      unawaited(
        Future<void>.delayed(const Duration(seconds: 2), () async {
          if (!_exited) {
            await CanvasInputDiagnostics.capture(controller, 'detached');
          }
        }),
      );
    }
    if (url != null && (url.scheme == 'http' || url.scheme == 'https')) {
      unawaited(onNavigation(Uri.parse(url.toString())));
    }
  }

  @override
  Future<NavigationActionPolicy> shouldOverrideUrlLoading(
    NavigationAction action,
  ) async {
    if (action.isForMainFrame == false) return NavigationActionPolicy.ALLOW;
    final uri = Uri.tryParse(action.request.url?.toString() ?? '');
    if (uri == null || const {'about', 'data'}.contains(uri.scheme)) {
      return NavigationActionPolicy.ALLOW;
    }
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      if (AppEdition.isDevelopment &&
          (campusPortal || DeveloperApiConfig.isCampusPortalUri(uri))) {
        DeveloperApiConfig.recordRequest(
          uri,
          method: action.request.method,
          campus: true,
        );
      }
      return await onNavigation(uri)
          ? NavigationActionPolicy.CANCEL
          : NavigationActionPolicy.ALLOW;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    return NavigationActionPolicy.CANCEL;
  }

  @override
  Future<bool> onCreateWindow(CreateWindowAction action) async {
    final uri = Uri.tryParse(action.request.url?.toString() ?? '');
    return onPopup(action.windowId, uri);
  }

  @override
  void onReceivedError(WebResourceRequest request, WebResourceError error) {
    if (request.isForMainFrame == true) {
      onPageCommitVisible(request.url);
    }
  }

  @override
  void onExit() {
    _exited = true;
    if (!_exit.isCompleted) _exit.complete();
    Future<void>.delayed(const Duration(milliseconds: 500), onClosed);
  }

  /// Screen bounds (logical pixels) of this detached browser window.
  Future<Map<String, double>?> getBounds() async {
    final id = platform.id;
    final channel = MethodChannel(
      'com.pichillilorenzo/flutter_inappbrowser_$id',
    );
    try {
      final result = await channel.invokeMapMethod<String, dynamic>(
        'getBounds',
      );
      if (result == null) return null;
      return {
        'x': (result['x'] as num?)?.toDouble() ?? 0,
        'y': (result['y'] as num?)?.toDouble() ?? 0,
        'width': (result['width'] as num?)?.toDouble() ?? 0,
        'height': (result['height'] as num?)?.toDouble() ?? 0,
      };
    } on PlatformException {
      return null;
    }
  }
}

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    this.onSettingsAccountChanged,
    this.onExportScores,
    this.onClearCache,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final ValueChanged<String?>? onSettingsAccountChanged;
  final Future<String?> Function()? onExportScores;
  final Future<int> Function()? onClearCache;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _PaneGeometryNotifier extends ValueNotifier<double?> {
  _PaneGeometryNotifier() : super(null);

  void invalidate() => notifyListeners();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  // Extension method tear-offs need a stable identity when unregistering.
  late final _featureListener = _remoteFeaturesChanged;
  late final _aiPointerRoute = _onAiPointer;
  late final _aiKeyHandler = _onAiKey;
  late final _historyKeyHandler = _onBrowserHistoryKey;

  ({String id, AppTab tab, bool messages})? _personalReturn;
  bool _personalEntered = false;
  String? _accountOverlayOwner;
  ({DialogRoute<void> dialog, ModalRoute<dynamic> sheet})? _settingsManager;
  String? get _managerDrawerOwner =>
      _settingsManager == null ? _accountOverlayOwner : null;
  final _accountOverlayRevision = ValueNotifier<int>(0);
  final _profileProgress = ValueNotifier<double>(0);
  RawDialogRoute<void>? _profileRoute;
  ModalRoute<dynamic>? _mobileSettingsRoute;
  RawDialogRoute<void>? _openingPersonal;
  Object? _personalLanding;
  late final Future<void> Function() _prepareExit;
  final _aiWorkspaceKey = GlobalKey();
  final _workspacePaneContextKey = GlobalKey();
  final _accountBackdropKey = GlobalKey();
  final _rootToolbarKey = GlobalKey();
  final _profileSurfaceKey = GlobalKey();
  final _mobileBackTargets = <Object, VoidCallback>{};
  ui.Image? _accountManagerBackdrop;
  final _aiPaneContextKey = GlobalKey();
  final _browserPaneContextKey = GlobalKey();
  BuildContext get _workspaceDialogContext =>
      _workspacePaneContextKey.currentContext ?? context;
  AiLocalControls? _aiControls;
  bool _chatAvailable = RemoteFeatures.chat;
  bool _connectionAvailable = RemoteFeatures.connection;
  bool _previewAvailable = RemoteFeatures.preview;
  Set<RemoteFeature> _blockedFeatures = RemoteFeatures.current.disabled;
  Future<void> _connectionUpdate = Future.value();
  AiIntegrationController? _aiIntegration;
  late final Future<void> _aiInitialization;
  AiNetworkAttribution? _aiAttribution;
  AiAppBrowserControls? _aiBrowserControls;
  final _cefPlaywrightControllers = <String, CefPlaywrightController>{};
  List<AiPlaywrightTab> _cefPlaywrightTabs = const [];
  Map<String, Map<String, Object?>> _cefPlaywrightWindows = const {};
  int? _cefPlaywrightRevision;
  ({int revision, DateTime started, Future<bool> launched})? _cefBrowserStartup;
  int? _cefBrowserWarmRevision;
  final _cefApplicationPages = <String, _CefApplicationPage>{};
  StreamSubscription<Map<String, dynamic>>? _cefPageEvents;
  ({int revision, String id})? _cefLearningTab;
  AiAppClassrooms? _aiClassrooms;
  AiAppAcademicTools? _aiAcademicTools;
  AiAppSchoolCalendar? _aiSchoolCalendar;
  final _aiMessagingBinding = AiMessagingPageBinding();
  final _aiElectricity = ElectricityPageController();
  AiAppMessaging? _aiMessaging;
  final _aiExports = AiDesktopFileExports(
    workspace: () async => Directory(
      AiAgentScope.current?.workspace ??
          File(Platform.resolvedExecutable).parent.path,
    ),
  );
  AppAiApproval? _aiApproval;
  AiChatController? _aiChat;
  AiChatWindowHost? _aiChatWindow;
  final _aiDraft = TextEditingController();
  PageRoute<void>? _aiChatRoute;
  bool _aiDockOpen = false;
  bool _aiDockCreated = false;
  bool _desktopPanesWarmScheduled = false;
  Object? _aiPaneBodyIdentity;
  Widget? _aiPaneBody;
  bool _aiPanePreparing = false;
  Completer<void>? _aiPaneLayoutReady;
  int _mobileNavigationEpoch = 0;
  final double _aiDockWidth = 460;
  final _mobileAiPinned = ValueNotifier<bool>(false);
  final _mobileFloatRequest = ValueNotifier<int>(0);
  final _activityPortal = OverlayPortalController()..show();

  Future<void> _launchMobileChat() async {
    if (!mounted || !RemoteFeatures.chat) return;
    _mobileFloatRequest.value = _mobileFloatRequest.value.abs() + 1;
    if (_aiPaneActive) await _closeAiPane();
  }
  static const _pinKey = 'mobile.ai.pinned';
  static const _panelHeightKey = 'mobile.ai.height';
  double _mobilePanelHeight = 242;
  void _rememberMobileHeight(double height) {
    if (height == _mobilePanelHeight) return;
    _mobilePanelHeight = height;
    unawaited(SharedPreferences.getInstance().then((p) => p.setDouble(_panelHeightKey, height)));
  }
  Future<void> _loadMobilePin() async {
    final preferences = await SharedPreferences.getInstance();
    if (mounted) {
      final saved = preferences.getDouble(_panelHeightKey);
      if (saved != null && saved.isFinite && saved >= 144) _mobilePanelHeight = saved;
      _mobileAiPinned.value = preferences.getBool(_pinKey) ?? false;
      _mobileAiPinned.addListener(_saveMobilePin);
    }
  }

  void _saveMobilePin() {
    final pinned = _mobileAiPinned.value;
    unawaited(SharedPreferences.getInstance().then((p) => p.setBool(_pinKey, pinned)));
  }

  bool _aiPaneSelected = false;
  bool _aiPaneMerged = false;
  double _browserSplitWidth = 540;
  double? _retainedBrowserPaneWidth;
  bool _sharedPaneSplitGeometry = false;
  QuickLeaveDraft? _aiLeaveDraft;
  int _aiLeaveRevision = 0;
  int _aiPhysicsRevision = 0;
  final _aiNoticeMemory = AiNoticeQueryMemory();
  SettingsSection? _aiSettingsSection;
  int _aiSettingsRevision = 0;
  bool _desktopDetailOpen = false;
  final _desktopDetails = <AppTab, bool>{};
  AppTab _selected = AppTab.calendar;
  AcademicPage _academicPage = AcademicPage.arrangement;
  ArrangementSection _arrangementSection = ArrangementSection.courses;
  bool? _lastFullScheduleView;
  bool _showMobileApplications = false;
  bool _showCampusApplications = false;
  bool _showSmartWork = false;
  SmartWorkPageView _smartWorkPage = SmartWorkPageView.module;
  SmartWorkGenericTarget? _smartWorkGenericTarget;
  bool _showEnhancements = false;
  EnhancementsPageView _enhancementPage = EnhancementsPageView.menu;
  bool _showPhysics = false;
  bool _physicsCatalogOpen = false;
  bool _showPhysicsCalculator = false;
  String? _physicsCalculatorId;
  int _physicsOpenRevision = 0;
  bool _showWorkbenchSearch = false;
  final _noticesCalendarKey = GlobalKey<NoticesCalendarPageState>();
  final _smartWorkKey = GlobalKey<SmartWorkPageState>();
  bool _showNoticesCalendar = false;
  bool _noticesCalendarOpen = false;
  bool _showMobileMessages = false;
  String _messagesReturnLabel = '返回工作台';
  bool _messagesSessionStarted = false;
  String? _messagesSessionAccount;
  int _chatUnreadCount = 0;
  ((String, int), Future<void>)? _scoreDetailsRequest;
  ((String, int), Future<AiAccountSnapshot>)? _aiScoreRequest;
  Completer<void>? _aiSyncChange;
  ((String, int), DateTime)? _scoreDetailsFetched;
  bool _scoreDetailsCacheInvalidated = false;
  bool _showAccountManager = false;
  bool _accountManagerStartEditor = false;
  bool _accountManagerStartExisting = false;
  String? _accountManagerPasswordStatus;
  bool _openingAccountManager = false;
  bool _accountManagerCaptchaOnly = false;
  String? _pendingNoticeId;
  bool _pendingNoticeFromCalendar = false;
  bool _showWebPage = false;
  WebPageRequest? _webPageRequest;
  int _webPageRevision = 0;
  int? _openingLearningRevision;
  final List<_WebPaneTab> _webPaneTabs = <_WebPaneTab>[];
  final _webPaneChromeKey = GlobalKey();
  final _webPaneTabRowKey = GlobalKey();
  final List<_WebPaneTab> _outgoingWebPaneTabs = <_WebPaneTab>[];
  _WebPaneTab? _preparedWebPaneStart;
  final _pendingDetachedOpens = <(String, Uri, _DetachedWebBrowser?, int?)>{};
  final List<_DetachedWebBrowser> _detachedWebBrowsers =
      <_DetachedWebBrowser>[];
  (WebPageRequest, Future<_DetachedWebBrowser?>)? _preparedBrowserStart;
  int? _activeWebPaneTabId;
  int? _lastWebPaneTabId;
  double? _webWorkspaceWidth;
  double? _draggedWorkspaceWidth;
  final _webWorkspaceWidthNotifier = _PaneGeometryNotifier();
  double? _workspaceLayoutWidth;
  double? _webPaneInitialWorkspaceWidth;
  bool _nativeWebPaneExtended = false;
  bool _webPaneOpening = false;
  double? _sharedPaneRevealWidth;
  bool _webPaneClosing = false;
  bool _aiPaneClosing = false;
  bool _nativeAiPaneClosing = false;
  bool _webPaneFlutterAnimation = false;
  ({int token, double width})? _paneSurfaceRetirement;
  double? _sharedPaneTransitionViewportWidth;
  TimingsCallback? _paneRetirementTimings;
  Future<void>? _sharedPaneOpening;
  Future<void> _sharedPaneTransition = Future<void>.value();
  bool _sharedPaneGeometryOpen = false;
  Timer? _mutualEvaluationProbeTimer;
  AuthenticationStatus _authStatus = AuthenticationStatus.restoring;
  bool _secondaryLoginInProgress = false;
  bool _headerSessionRefreshing = false;
  final _academicFeaturesLoaded = <String>{};
  final _academicFallback = AcademicSnapshotFallback();
  DateTime? _academicSnapshotRestoredAt;
  ExperimentCatalog? _experimentFallback;
  DateTime? _experimentFallbackAt;
  String? _secondaryLoginError;
  AccountIdentity? _preferredAccount;
  List<AccountIdentity> _savedAccounts = const <AccountIdentity>[];
  String _authMessage = '';
  ArrangementSnapshot _arrangementSnapshot = const ArrangementSnapshot();
  bool _arrangementLoading = false;
  String? _arrangementError;
  final _examRequestsPending = <String>{};
  int _examSourceRevision = 0;
  final _examRequestErrors = <String, String>{};
  String get _visibleArrangementFeature =>
      _academicPage == AcademicPage.curriculum && _academicToolView == 4
      ? 'schedule'
      : switch (_arrangementSection) {
          ArrangementSection.exams => 'exams',
          ArrangementSection.retakes => 'retakes',
          _ => 'schedule',
        };
  ScoreSnapshot _scoreSnapshot = const ScoreSnapshot();
  bool _scoreLoading = false;
  bool _scoreReading = false;
  String? _scoreError;
  String? _scorePlanningError;
  bool _scoreEvaluationRequired = false;
  JwxtEvaluationAvailability? _scoreEvaluationAvailable;
  int _evaluationRevision = 0;
  final _workspaceModalBarrier = ValueNotifier<Color?>(null);
  late final _evaluationClient = JwxtEvaluationClient(_runtime.http);
  CurriculumSnapshot _curriculumSnapshot = const CurriculumSnapshot();
  int _academicToolView = 0;
  MobileConversationHeader? _conversationHeader;
  bool get _mobileConversationOpen => _conversationHeader != null;
  final _conversationProgress = ValueNotifier<double>(0);
  int _mobileMessagesSection = 0;
  int _mobileMessagesNavigationRevision = 0;
  final _mobileDetailTabs = <AppTab>{};
  final _mobileSharedPaneKey = GlobalKey();
  final _mobileAiPageKey = GlobalKey<AiChatPageState>();
  final _mobilePaneLayoutKey = GlobalKey<EcjtuMobilePaneLayoutState>();
  final _mobileBrowserLayoutKey = GlobalKey<EcjtuMobilePaneLayoutState>();
  String? _mobileRetainedWorkbenchPage;
  int _mobileWorkspaceGeneration = 0;
  int _noticesCalendarNavigationRevision = 0;
  bool _curriculumLoading = false;
  bool _curriculumSynced = false;
  String? _curriculumError;
  SettingsSyncState _scheduleSyncState = SettingsSyncState.idle;
  SettingsSyncState _scoreSyncState = SettingsSyncState.idle;
  SettingsSyncState _examSyncState = SettingsSyncState.idle;
  SettingsSyncState _experimentSyncState = SettingsSyncState.idle;
  SettingsSyncState _registrationSyncState = SettingsSyncState.idle;
  SettingsSyncState _curriculumSyncState = SettingsSyncState.idle;
  SettingsSyncState _batchImportState = SettingsSyncState.idle;
  SettingsSyncState _smartWorkSyncState = SettingsSyncState.idle;
  DateTime? _scheduleSyncAt;
  DateTime? _scoreSyncAt;
  DateTime? _examSyncAt;
  DateTime? _experimentSyncAt;
  ExperimentCatalog? _experimentCatalog;
  DateTime? _registrationSyncAt;
  DateTime? _curriculumSyncAt;
  DateTime? _batchImportAt;
  DateTime? _smartWorkSyncAt;
  bool _dataSyncLoading = false;
  AuthMode? _switchingAuthMode;
  DateTime? _lastDataSyncAt;
  DateTime _calendarDate = DateUtils.dateOnly(DateTime.now());
  final _calendarYearTerms = <String, List<String>>{};
  final _calendarYearRefreshes = <String, Future<List<int>>>{};
  final _calendarResults = <String, CalendarReadResult>{};
  int _calendarSettingsFocusRevision = 0;
  String? _todayWechatWeekKey;
  int? _todayWechatWeekValue;
  (String, CalendarReadResult)? _calendarPreview;
  final _calendarLoads = <String, Future<CalendarReadResult?>>{};
  (String, String, AppSettings, String)? _calendarScopeMemo;
  final _calendarFetchedAt = <String, ({DateTime at, int revision})>{};
  CalendarAcademicState _calendarAcademicState = const CalendarAcademicState();
  final _settingsPageKey = GlobalKey<SettingsPageState>();
  Map<String, String> _calendarNotes = const <String, String>{};
  int _calendarNotesRevision = 0;
  final _calendarRequestTokens = <String, int>{};
  int _calendarRequestRevision = 0;
  int _authenticationRevision = 0;
  int _browserSidebarOpenAttempt = 0;
  final _browserSidebarOpening = ValueNotifier<bool>(false);
  int _dataSyncRevision = 0;
  MobileMessagesResult _mobileMessages = const MobileMessagesResult();
  NoticePage? _noticePreview;
  (String, AuthMode)? _noticePreviewOwner;
  bool _noticePreviewLoading = false;
  String? _noticePreviewError;
  int _noticePreviewRevision = 0;
  Timer? _noticePreviewRefreshTimer;
  Timer? _mobileMessagePollTimer;
  late final AppRuntimeServices _runtime;
  NativeBrowserHost? _nativeBrowserHost;
  late final NavigationStateStorage _navigationStateStorage;
  Future<void> _navigationWrite = Future<void>.value();
  bool _navigationPersistenceScheduled = false;
  final _settingsStorage = SettingsStorage();
  AppSettings? _accountSettings;
  final _startupTaskFutures = <String, Future<void>>{};
  final _smartWorkRetryWaiters = <Timer, Completer<void>>{};
  final _startupTaskCompleted = <String>{};
  final _startupTaskGenerations = <String, int>{};

  AppSettings get _settings => _accountSettings ?? widget.settings;

  bool get _demoMode =>
      _settings.experimentalDemoMode || _runtime.isDemoAccount;

  AccountIdentity? get _displayAccount => _demoMode && !_runtime.isDemoAccount
      ? DemoModeData.account(_runtime.activeAccount)
      : _runtime.activeAccount;

  CalendarReadResult? get _displayCalendarResult =>
      _demoMode && !_runtime.isDemoAccount
      ? DemoModeData.calendar(_calendarWithLocalCourses)
      : _calendarWithLocalCourses;

  CalendarReadResult? get _calendarWithLocalCourses {
    final result = _currentCalendarResult;
    if (result?.isSuccess == true) return result;
    if (!_settings.manualCalendarFallback) return result;
    final academic = _calendarContext;
    if (academic.teachingWeek == null) return result;
    final courses = _arrangementSnapshot.schedules
        .where(
          (course) =>
              course.term == academic.term &&
              course.weekday == _calendarDate.weekday &&
              !course.noScheduledTime &&
              course.occursInWeek(academic.teachingWeek),
        )
        .map(CalendarCourse.fromScheduleRecord)
        .toList(growable: false);
    if (courses.isEmpty) return result;
    return (result ??
            CalendarReadResult(date: _formatCalendarDate(_calendarDate)))
        .copyWith(courses: courses);
  }

  ArrangementSnapshot get _displayArrangementSnapshot =>
      _demoMode && !_runtime.isDemoAccount
      ? DemoModeData.arrangement(_arrangementSnapshot)
      : !_desktopShell
      ? _academicFallback.preview(
          _arrangementSnapshot,
          fetched: _academicFeaturesLoaded,
        )
      : _academicFeaturesLoaded.contains('schedule')
      ? _arrangementSnapshot
      : _academicFallback.schedulePreview(_arrangementSnapshot);

  ScoreSnapshot get _displayScoreSnapshot =>
      _demoMode && !_runtime.isDemoAccount
      ? DemoModeData.scores(_scoreSnapshot)
      : _scoreSnapshot;

  CurriculumSnapshot get _displayCurriculumSnapshot =>
      _demoMode && !_runtime.isDemoAccount
      ? DemoModeData.curriculum(_curriculumSnapshot)
      : _academicFallback.curriculum(_curriculumSnapshot);

  CalendarAcademicContext get _displayCalendarContext =>
      _demoMode && !_runtime.isDemoAccount
      ? DemoModeData.calendarContext(_calendarContext)
      : _calendarContext;

  bool get _hasApplicationAccess =>
      _authStatus == AuthenticationStatus.authenticated ||
      _authStatus == AuthenticationStatus.offline;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid || Platform.isIOS) unawaited(_loadMobilePin());
    WindowsClose.nativeBrowserAttached.addListener(_seatAiBesideNativeBrowser);
    WidgetsBinding.instance.addObserver(this);
    _prepareExit = () async {
      await _aiInitialization;
      await _aiChat?.prepareForShutdown();
    };
    WindowsClose.beforeExit = _prepareExit;
    WindowsWebPane.initialize();
    if (_usesCefBrowser) {
      _cefPageEvents = WindowsWebPane.developmentBrowserEvents.listen((event) {
        if (event['event'] case {'method': 'ecjtu.browserSignIn'}) {
          unawaited(_handleCefSignIn(event['event'] as Map));
          return;
        }
        unawaited(_handleCefApplicationPage(event));
      });
    }
    if (Platform.isWindows) {
      WindowsWebPane.onDevelopmentBrowserShortcut = _openDevelopmentBrowserShortcut;
      WindowsWebPane.onWorkspaceWidthChanged = (width) {
        if (!mounted || !_nativeWebPaneExtended) return;
        if (_draggedWorkspaceWidth != null &&
            !_webPaneOpening &&
            !_webPaneClosing) {
          _draggedWorkspaceWidth = width;
        }
        _setWebWorkspaceWidth(width);
      };
    }
    _runtime = AppRuntimeServices();
    _runtime.authentication.onAccountAccessChallenge = () async {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return false;
      return showAccountAccessChallenge(_workspaceDialogContext);
    };
    RemoteFeatures.current.addListener(_featureListener);
    _aiInitialization = _initializeAi().catchError((Object _) {});
    GestureBinding.instance.pointerRouter.addGlobalRoute(_aiPointerRoute);
    HardwareKeyboard.instance.addHandler(_aiKeyHandler);
    HardwareKeyboard.instance.addHandler(_historyKeyHandler);
    _runtime.recovery.onChanged = () {
      if (mounted) setState(() {});
    };
    _runtime.onLoginActivityChanged = () {
      if (mounted) setState(() {});
    };
    _runtime.configureNetwork(widget.settings);
    _runtime.noticesCalendar.onFirstPageLoaded = (studentId, authMode, page) {
      if (!mounted ||
          !RemoteFeatures.preview ||
          !_settings.showNoticePreview ||
          _runtime.activeAccount?.studentId != studentId ||
          _runtime.activeAccount?.authMode != authMode)
        return;
      final owner = (studentId, authMode);
      if (_noticePreviewOwner != owner) {
        _resetNoticePreview();
        _noticePreviewOwner = owner;
      }
      _setState(() => _noticePreview = page);
      _scheduleNoticePreviewRefresh();
    };
    _navigationStateStorage = NavigationStateStorage();
    // 同步等待时间戳恢复，避免启动任务与磁盘恢复竞态误判缓存过期。
    unawaited(_restoreAuthentication());
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      final account = _runtime.activeAccount;
      final previous = _accountSettings ?? oldWidget.settings;
      if (account != null && previous != widget.settings) {
        unawaited(_runtime.updateCacheRetention(
          account.studentId, previous, widget.settings,
        ));
      }
      _accountSettings = widget.settings;
      if (account != null && _hasApplicationAccess &&
          oldWidget.settings.calendarCacheMinutes != _settings.calendarCacheMinutes) {
        CalendarResultCache.configureFreshness(
          account.studentId, _settings.calendarCacheMinutes,
        );
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _aiChatWindow?.refreshAppearance();
      });
      _runtime.configureNetwork(widget.settings);
      final resumedOnline =
          oldWidget.settings.offlineMode && !_settings.offlineMode;
      if ((!oldWidget.settings.autoRefresh || resumedOnline) &&
          _settings.autoRefresh &&
          !_settings.offlineMode &&
          _hasApplicationAccess) {
        unawaited(_syncInitialData(reuseFetched: true));
      }
      if ((!oldWidget.settings.autoSmartWorkRefresh || resumedOnline) &&
          _settings.autoSmartWorkRefresh &&
          !_settings.offlineMode &&
          _runtime.activeAccount?.authMode != AuthMode.jwxt &&
          _runtime.activeAccount != null) {
        if (_smartWorkSyncState != SettingsSyncState.success) {
          unawaited(_runSmartWorkSync(_runtime.activeAccount!.studentId));
        }
      }
      if (oldWidget.settings.messagesEnabled != _settings.messagesEnabled ||
          oldWidget.settings.autoConnectMessages !=
              _settings.autoConnectMessages ||
          oldWidget.settings.offlineMode != _settings.offlineMode) {
        if (!_settings.messagesEnabled) {
          _messagesSessionStarted = false;
          _chatUnreadCount = 0;
        }
        if (_settings.messagesEnabled &&
            (_showMobileMessages || _settings.autoConnectMessages)) {
          _messagesSessionStarted = true;
        }
        _startMobileMessagePolling();
      }
    }
    if (oldWidget.settings.calendarCachePersistent != _settings.calendarCachePersistent ||
        oldWidget.settings.calendarCacheDays != _settings.calendarCacheDays) {
      final id = _runtime.activeAccount?.studentId;
      if (id != null && _hasApplicationAccess) {
        if (!_settings.calendarCachePersistent && oldWidget.settings.calendarCachePersistent) {
          unawaited(CalendarResultCache.removeStoredDays(id).catchError((Object _) {}));
        }
        _discardDistantCalendarResults();
      }
    }
    if ((oldWidget.settings.calendarSource != _settings.calendarSource ||
            oldWidget.settings.customCalendarEnabled !=
                _settings.customCalendarEnabled ||
            oldWidget.settings.customCalendarFormat !=
                _settings.customCalendarFormat ||
            oldWidget.settings.customCalendarMode !=
                _settings.customCalendarMode ||
            oldWidget.settings.customCalendarUrl !=
                _settings.customCalendarUrl) &&
        _hasApplicationAccess) {
      _clearCalendarCacheForStudent(_runtime.activeAccount?.studentId ?? '');
      _runtime.invalidateTeachingWeek();
      unawaited(_loadCalendarForDate(_calendarDate, force: true));
      if (!DateUtils.isSameDay(_calendarDate, DateTime.now())) {
        unawaited(_loadTodayTeachingWeek(force: true));
      }
    }
    if ((oldWidget.settings.noticeCacheMinutes !=
                _settings.noticeCacheMinutes ||
            oldWidget.settings.noticeCachePersistent !=
                _settings.noticeCachePersistent) &&
        _settings.showNoticePreview &&
        _hasApplicationAccess) {
      unawaited(_loadNoticePreview());
    }
    if (oldWidget.settings.showNoticePreview != _settings.showNoticePreview) {
      if (_settings.showNoticePreview) {
        unawaited(_loadNoticePreview());
      } else {
        _clearNoticePreview();
      }
    }
    if (oldWidget.settings.offlineMode != _settings.offlineMode &&
        _settings.showNoticePreview &&
        _runtime.activeAccount?.authMode != AuthMode.jwxt &&
        _runtime.activeAccount != null) {
      unawaited(_loadNoticePreview());
    }
    if (!oldWidget.settings.experimentalDemoMode &&
        _settings.experimentalDemoMode) {
      unawaited(_runtime.clearElectricityPending());
    }
  }

  Future<AppSettings> _loadSettingsForAccount(String? studentId) async {
    widget.onSettingsAccountChanged?.call(studentId);
    var settings = await _settingsStorage.read(studentId);
    final target = studentId?.trim() ?? '';
    if (target.isNotEmpty) {
      AccountIdentity? account = _runtime.activeAccount;
      if (account?.studentId != target) {
        account = (await _runtime.readAccounts())
            .where((candidate) => candidate.studentId == target).firstOrNull;
      }
      if (account != null) {
        final previous = settings;
        settings = settings.resolveCalendarLink(linked: account.calendarUrl.trim().isNotEmpty);
        if (!settings.calendarSourceMigrated) {
          settings = settings.copyWith(calendarSourceMigrated: true);
        }
        if (account.authMode == AuthMode.mobile &&
            !settings.offlineModeAutoRefreshMigrated) {
          settings = settings.copyWith(offlineModeAutoRefreshMigrated: true);
        }
        if (settings != previous) await _settingsStorage.write(settings, target);
      }
    }
    if (!mounted) return settings;
    _runtime.configureNetwork(settings);
    if (target.isNotEmpty) await _runtime.restoreFetchedAt('', studentId: target);
    if (!mounted) return settings;
    _setState(() => _accountSettings = settings);
    widget.onSettingsChanged(settings);
    return settings;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (RemoteFeatures.chat) unawaited(_aiChat?.retryConversationMemory());
      if (_selected == AppTab.academic &&
          _academicPage == AcademicPage.scores && _scoreEvaluationRequired) {
        unawaited(_refreshScoreEvaluationAvailability());
      }
      if (_hasApplicationAccess &&
          _settings.showNoticePreview &&
          _selected == AppTab.calendar) {
        unawaited(_loadNoticePreview());
      }
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_aiChat?.flushConversations().catchError((Object _) {}));
    }
  }

  @override
  void dispose() {
    _profileProgress.dispose();
    _accountOverlayRevision.dispose();
    _mobileAiPinned.dispose();
    _mobileFloatRequest.dispose();
    WindowsClose.nativeBrowserAttached.removeListener(_seatAiBesideNativeBrowser);
    _browserSidebarOpening.dispose();
    unawaited(_cefPageEvents?.cancel());
    _cefApplicationPages.clear();
    _clearAccountBackdrop();
    if (Platform.isWindows) {
      WindowsWebPane.onDevelopmentBrowserShortcut = null;
      WindowsWebPane.onWorkspaceWidthChanged = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    if (identical(WindowsClose.beforeExit, _prepareExit))
      WindowsClose.beforeExit = null;
    RemoteFeatures.current.removeListener(_featureListener);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_aiPointerRoute);
    HardwareKeyboard.instance.removeHandler(_aiKeyHandler);
    HardwareKeyboard.instance.removeHandler(_historyKeyHandler);
    _aiApproval?.dispose();
    _aiChatWindow?.removeListener(_aiWindowChanged);
    _aiChatWindow?.dispose();
    _aiDraft.dispose();
    _aiChat?.dispose();
    _aiSyncChange?.complete();
    _aiSyncChange = null;
    if (identical(EcjtuImageCache.aiNetwork, _aiAttribution)) {
      EcjtuImageCache.aiNetwork = null;
    }
    if (identical(AiNativeNetwork.attribution, _aiAttribution)) {
      AiNativeNetwork.attribution = null;
    }
    for (final entry in _smartWorkRetryWaiters.entries) {
      entry.key.cancel();
      if (!entry.value.isCompleted) entry.value.complete();
    }
    _smartWorkRetryWaiters.clear();
    _nativeBrowserHost?.dispose();
    _stopWaitingForPaneRetirementFrame();
    _webWorkspaceWidthNotifier.dispose();
    _workspaceModalBarrier.dispose();
    _conversationProgress.dispose();
    _stopMobileMessagePolling();
    _mutualEvaluationProbeTimer?.cancel();
    _noticePreviewRefreshTimer?.cancel();
    _runtime.noticesCalendar.onFirstPageLoaded = null;
    _runtime.dispose();
    final ai = _aiIntegration;
    if (ai != null) {
      ai.dispose();
      unawaited(ai.bridge.close());
    }
    super.dispose();
  }

  List<AppTab> get _rootTabs =>
      _runtime.activeAccount?.authMode == AuthMode.jwxt
      ? const [AppTab.calendar, AppTab.academic, AppTab.settings]
      : AppTab.values;

  int get _rootIndex =>
      _rootTabs.indexOf(_selected).clamp(0, _rootTabs.length - 1);

  int get _jwxtRootIndex => switch (_selected) {
    AppTab.calendar => 0,
    AppTab.settings => 4,
    AppTab.academic => _academicPage.index + 1,
    AppTab.workbench => 0,
  };

  int get _academicIndex => _academicPage.index + 1;

  void _changePaneGeometry(VoidCallback change) {
    if (!mounted) return;
    change();
    _webWorkspaceWidthNotifier.invalidate();
  }

  void _setWebWorkspaceWidth(double? value) {
    _webWorkspaceWidth = value;
    _webWorkspaceWidthNotifier.value = value;
  }

  @override
  Widget build(BuildContext context) {
    AuthModeDetails.originalLoginSystem = _settings.originalLoginSystem;
    if (_authStatus != AuthenticationStatus.restoring) {
      StartupSplashHost.contentReady(
        context,
        nativeTabs: _hasApplicationAccess && IosPlatform.usesNativeTabs,
      );
    }
    if (Platform.isIOS) {
      EcjtuNativeControls.systemSelect.value = _settings.iosNativeSelects;
      EcjtuNativeControls.systemSearch.value = _settings.iosNativeSearch;
      EcjtuNativeControls.componentBlur.value = _settings.componentBlur;
    }
    if (Platform.isIOS || Platform.isAndroid) {
      EcjtuNativeControls.pageSlideAnimation.value =
          _settings.iosPageSlideAnimation;
      EcjtuNativeControls.swipeBack.value = _settings.iosSwipeBack;
    }
    if (_usesCefBrowser &&
        _hasApplicationAccess &&
        _runtime.activeAccount != null &&
        _cefBrowserWarmRevision != _authenticationRevision) {
      final revision = _authenticationRevision;
      _cefBrowserWarmRevision = revision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && revision == _authenticationRevision) {
          unawaited(_startDevelopmentBrowser(revision).then<void>(
            (_) {}, onError: (Object _) {},
          ));
        }
      });
    }
    final account = _displayAccount;
    final dark = Theme.of(context).brightness == Brightness.dark;
    for (final browser in _detachedWebBrowsers) {
      unawaited(
        browser.updateChromeStyle(
          dark: dark,
          colorStyle: widget.settings.desktopColorStyle.storageValue,
          font: widget.settings.displayFontFamily,
          textScale:
              widget.settings.fullPageFontScale /
              100.0 *
              MediaQuery.textScalerOf(context).scale(1),
        ),
      );
    }
    final headerGradient =
        _hasApplicationAccess ||
        (Platform.isWindows && _authStatus == AuthenticationStatus.restoring);
    if (WindowsClose.titleBarGradient.value != headerGradient) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        WindowsClose.titleBarGradient.value = headerGradient;
      });
    }
    return Stack(
      children: [
        EcjtuWindowFrame(
          edgeToEdge: true,
          child: _hasApplicationAccess
              ? Platform.isWindows
              ? _buildApplicationShell(account)
              : EcjtuScaledSurface(
                  scale: widget.settings.fullPageFontScale / 100.0,
                  child: _buildApplicationShell(account),
                )
              : _authStatus == AuthenticationStatus.restoring
              ? const StartupSplashView()
              : AuthenticationPage(
                  status: _authStatus,
                  preferredAccount: _preferredAccount,
                  savedAccounts: _savedAccounts,
                  message: _authMessage,
                  onPrepareCaptcha: _prepareJwxtCaptcha,
                  onRefreshMobileCaptcha:
                      _runtime.authentication.refreshMobileCaptcha,
                  onLogin: _login,
                ),
        ),
      ],
    );
  }

  String _calendarScope(String studentId) {
    final url = _runtime.activeAccount?.calendarUrl ?? '';
    final memo = _calendarScopeMemo;
    if (memo != null && memo.$1 == studentId && memo.$2 == url &&
        identical(memo.$3, _settings)) return memo.$4;
    final scope = CalendarResultCache.scopeFor(studentId, url, _settings);
    _calendarScopeMemo = (studentId, url, _settings, scope);
    return scope;
  }

  String _calendarCacheKey(String studentId, DateTime date) =>
      '${_calendarScope(studentId)}|${CalendarResultCache.revision(studentId)}|'
      '${_formatCalendarDate(date)}';

  String? get _currentCalendarCacheKey {
    final studentId = _runtime.activeAccount?.studentId;
    return studentId == null
        ? null
        : _calendarCacheKey(studentId, _calendarDate);
  }

  CalendarReadResult? get _currentCalendarResult {
    final key = _currentCalendarCacheKey;
    final preview = _calendarPreview;
    if (preview != null && preview.$1 == key) return preview.$2;
    return key == null ? null : _calendarResults[key];
  }

  bool get _calendarLoading =>
      _calendarRequestTokens.containsKey(_currentCalendarCacheKey);

  CalendarAcademicContext get _calendarContext {
    final result =
        _currentCalendarResult ??
        CalendarReadResult(
          date: _formatCalendarDate(_calendarDate),
          weekday: _calendarDate.weekday,
        );
    final dateTerm = CalendarContextResolver.academicTermForDate(_calendarDate);
    final academicAnchor =
        _calendarAcademicState.anchorFor(dateTerm) ??
        _calendarAcademicState.anchorFor(result.term ?? '');
    final context = CalendarContextResolver.resolve(
      result: result,
      arrangement: _arrangementSnapshot,
      date: _calendarDate,
      manualFallback: _settings.manualCalendarFallback,
      manualSemester: _settings.manualSemester,
      manualWeek: _settings.manualWeek,
      manualWeekDay: _settings.manualWeekDay,
      academicAnchor: academicAnchor,
    );
    return context;
  }

  List<ExamRecord> get _calendarFallbackExams {
    if (!_settings.manualCalendarFallback && !_settings.localExamFallback) {
      return const <ExamRecord>[];
    }
    if (_currentCalendarResult?.source == CalendarResultSource.wechat &&
        _currentCalendarResult?.isSuccess == true) {
      return const <ExamRecord>[];
    }
    final term = _calendarContext.term;
    final date = _formatCalendarDate(_calendarDate);
    return _arrangementSnapshot.exams
        .where(
          (exam) => exam.date == date && (term.isEmpty || exam.term == term),
        )
        .toList(growable: false);
  }

  List<ExamRecord> get _displayCalendarFallbackExams =>
      _demoMode && !_runtime.isDemoAccount
      ? DemoAccounts.arrangement(1).exams
            .where((exam) => exam.date == _formatCalendarDate(_calendarDate))
            .toList()
      : _calendarFallbackExams;

  String get _headerDateLabel {
    final today = DateTime.now();
    return '${today.month}月${today.day}日';
  }

  int? get _todayWechatWeek {
    final studentId = _runtime.activeAccount?.studentId;
    if (studentId == null ||
        _runtime.activeAccount?.calendarUrl.trim().isEmpty != false) {
      return null;
    }
    final today = DateUtils.dateOnly(DateTime.now());
    final key = _calendarCacheKey(studentId, today);
    if (_todayWechatWeekKey == key && _todayWechatWeekValue != null) {
      return _todayWechatWeekValue;
    }
    final result = _calendarResults[key];
    final week =
        result?.source == CalendarResultSource.wechat &&
            result?.isSuccess == true
        ? result?.teachingWeek
        : null;
    return week != null && week >= 1 && week <= 30 ? week : null;
  }

  int? get _todayTeachingWeek {
    final studentId = _runtime.activeAccount?.studentId;
    if (studentId == null) return null;
    final today = DateUtils.dateOnly(DateTime.now());
    final fixed = _runtime.teachingWeeks.weekFor(studentId, today);
    if (fixed != null) return fixed;
    final result = _calendarResults[_calendarCacheKey(studentId, today)];
    if (result != null)
      _runtime.teachingWeeks.observe(studentId, result, today);
    return _runtime.teachingWeeks.weekFor(studentId, today) ??
        _calendarAcademicState.anchorForDate(today)?.teachingWeekFor(today);
  }

  String? get _todayScheduleTerm => _todayTeachingWeek == null
      ? null
      : CalendarContextResolver.academicTermForDate(DateTime.now());

  List<int> get _calendarYears {
    final currentYear = DateTime.now().year;
    final years = <int>{currentYear};
    for (final term in {
      ..._arrangementSnapshot.scheduleTerms,
      ...?_calendarYearTerms[_runtime.activeAccount?.studentId],
    }) {
      final match = RegExp(r'^(20\d{2})\.([12])$').firstMatch(term);
      if (match == null) continue;
      final startYear = int.parse(match.group(1)!);
      years.add(startYear);
      if (match.group(2) == '2') years.add(startYear + 1);
    }
    final first = years.reduce((a, b) => a < b ? a : b);
    final last = years.reduce((a, b) => a > b ? a : b);
    return [for (var year = first; year <= last; year++) year];
  }

  String? get _headerWeekLabel {
    final week = _todayTeachingWeek;
    return week == null ? null : '（第$week周）';
  }

  bool get _calendarNeedsLogin {
    final code = _currentCalendarResult?.code;
    return code == 'NO_SESSION' || code == 'SESSION_EXPIRED';
  }

  String get _activeRecoveryLabel {
    final active = _runtime.activeAccount;
    if (active == null) return '';
    for (final system in ['jwxt', 'smartWork', active.authMode.storageValue]) {
      final label = _runtime.recovery.labelFor(active.studentId, system);
      if (label.isNotEmpty) return label;
    }
    return '';
  }

  String get _headerSyncFeedback {
    if (_switchingAuthMode case final mode?) {
      return '正在登录${mode.displayName}';
    }
    // 登录活动本身就带系统名（移动华交 / 智慧交大 / 教务 / 智慧学工），
    // 桌面和手机标题栏都直接显示，不能只给一个笼统的“正在登录”。
    if (_runtime.loginActivity case final system?) {
      return '正在登录$system';
    }
    final recoveryLabel = _activeRecoveryLabel;
    if (recoveryLabel.isNotEmpty) return recoveryLabel;
    if (_secondaryLoginInProgress) return '正在登录智慧学工';
    if (_headerSessionRefreshing) return '正在登录教务';
    if (_secondaryLoginError != null) return _secondaryLoginError!;
    if (_authStatus == AuthenticationStatus.offline || _settings.offlineMode)
      return '离线模式';
    if (!_hasApplicationAccess) return '未登录';
    final syncItems = _syncItems(includeFetched: true);
    // 没有开启自动获取、也没有主动获取过数据时，这里只是登录状态，
    // 不应显示“尚未获取数据”误导成同步失败。
    if (!_settings.autoRefresh &&
        !_dataSyncLoading &&
        !_headerRefreshing &&
        _lastDataSyncAt == null &&
        syncItems.every((item) => item.state == SettingsSyncState.idle)) {
      return '已登录';
    }
    if (_dataSyncLoading ||
        syncItems.any((item) => item.state == SettingsSyncState.pending)) {
      return '正在获取数据';
    }
    final states = syncItems.map((item) => item.state).toList();
    if (states.contains(SettingsSyncState.error) ||
        states.contains(SettingsSyncState.partial)) {
      return states.contains(SettingsSyncState.success) ? '部分数据获取失败' : '数据获取失败';
    }
    if (!states.contains(SettingsSyncState.success)) return '已登录';
    final timestamps = <DateTime>[
      if (_lastDataSyncAt case final value?) value,
      for (final item in syncItems)
        if (item.syncedAt case final value?) value,
    ];
    final timestamp = timestamps.isEmpty
        ? null
        : timestamps.reduce(
            (left, right) => left.isAfter(right) ? left : right,
          );
    if (timestamp == null) return '已登录';
    final local = timestamp.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '数据已同步\n${local.year}.$month.$day $hour:$minute';
  }

  Widget get _rootPages => _buildRootPage(_selected);

  Widget _buildRootPage(AppTab tab, {bool settingsDirectory = false, ({SettingsSection? section, bool hasParent, ValueChanged<SettingsSection> select, VoidCallback back, ValueChanged<bool> manage})? sheet}) {
    if (tab == AppTab.calendar) {
      final diaryAccount = _runtime.activeAccount?.studentId ?? '';
      if (!BusinessAccess.home) return const FeatureUnavailable(RemoteFeature.calendar,inline:true);
      final mobileHome = !_desktopShell && _activeBusinessPage == 'calendar';
      return CalendarPage(
        key: _desktopShell || mobileHome
            ? CalendarPageKey(this, diaryAccount)
            : ValueKey('calendar:$diaryAccount'),
        viewedDate: _calendarDate,
        availableYears: _calendarYears,
        onLoadYears: _loadCalendarYearsForPicker,
        onDateChanged: _onCalendarDateChanged,
        result: _displayCalendarResult,
        loading: _calendarLoading,
        loadingLabel: _settings.calendarSource == CalendarSource.wechat
            ? '正在读取微信日历…'
            : '正在读取教务日历…',
        reloginLoading: _runtime.recovery.isBusy(
          _runtime.activeAccount?.studentId ?? '',
          _settings.calendarSource == CalendarSource.student
              ? 'jwxt'
              : 'wechat',
        ),
        // Authentication and the startup sync both keep the calendar pending:
        // while either is running the page must show progress, never the
        // "unavailable / retry" panel that made it look broken mid-login.
        authenticating:
            _authStatus == AuthenticationStatus.authenticating ||
            _authStatus == AuthenticationStatus.restoring ||
            _authStatus == AuthenticationStatus.needsLogin ||
            _authStatus == AuthenticationStatus.needsCaptcha ||
            _dataSyncLoading ||
            _startupTaskFutures.isNotEmpty ||
            _activeRecoveryLabel.isNotEmpty ||
            _smartWorkSyncState == SettingsSyncState.pending,
        recoveryProgress: _calendarNeedsLogin ? '正在重新登录' : '正在获取数据',
        recoveryLabel: _calendarNeedsLogin ? '重新登录' : '重新读取',
        onRetry: _retryCalendar,
        showCacheViewer: false,
        onViewCached: null,
        onRequestSync: _requestDataRefresh,
        academicContext: _displayCalendarContext,
        localExams: _displayCalendarFallbackExams,
        showCourseWeekRange:
            _settings.manualCalendarFallback &&
            _currentCalendarResult?.isSuccess != true,
        notes: BusinessAccess.diary ? _calendarNotes : const {},
        onNoteChanged: (date, value) =>
            _saveCalendarNote(date, value, studentId: diaryAccount),
        diaryAccount: diaryAccount,
        diaryStorage: _runtime.calendarNotes.diary,
        onDiaryChanged: () => _loadCalendarNotes(diaryAccount),
        onMobileDiaryChanged: mobileHome
            ? (open) {
                if (!mounted || _runtime.activeAccount?.studentId != diaryAccount) return;
                _setState(() {
                  if (open) {
                    _mobileDetailTabs.add(AppTab.calendar);
                  } else {
                    _mobileDetailTabs.remove(AppTab.calendar);
                  }
                });
              }
            : null,
        canOpenDiary: () =>
            _runtime.activeAccount?.studentId == diaryAccount &&
            (_desktopShell || (_selected == AppTab.calendar &&
                !_showMobileMessages && !_showAccountManager)),
        onOpenDiary: () {
          if (_sharedPaneVisible || _aiPanePreparing || _webPaneOpening) {
            _setState(_dismissMobilePaneForNavigation);
          }
        },
        showNoticePreview:
            RemoteFeatures.preview && _settings.showNoticePreview &&
            _runtime.activeAccount?.authMode != AuthMode.jwxt &&
            _runtime.activeAccount != null,
        noticePreview: _noticePreview,
        noticePreviewLoading: _noticePreviewLoading,
        noticePreviewError: _noticePreviewError,
        onRetryNoticePreview: () => unawaited(_loadNoticePreview(force: true)),
        onOpenAllNotices: () =>
            _openWorkbenchDestination(WorkbenchDestination.noticesAndCalendar),
        onOpenNotice: _openNoticeFromCalendar,
      );
    } else if (tab == AppTab.workbench) {
      return WorkbenchPage(
        key: const ValueKey('workbench'),
        onSchoolCalendar: _desktopShell ? null : () => _openMobileNotices(true),
        visible:
            _selected == AppTab.workbench &&
            !_showWorkbenchSearch &&
            !_showSmartWork &&
            !_showMobileApplications &&
            !_showCampusApplications &&
            !_showEnhancements &&
            !_showNoticesCalendar &&
            !_showAccountManager,
        authMode: _runtime.activeAccount?.authMode,
        onOpen: _openWorkbenchDestination,
        onSearch: _desktopShell ? _openWorkbenchSearch : null,
        onCommunications: null,
        onBrowser: _desktopShell && Platform.isWindows ? _openBrowserFromWorkbench : null,
      );
    } else if (tab == AppTab.academic) {
      final feature = _visibleArrangementFeature;
      final previewExams = _desktopShell && !_demoMode &&
          _academicPage == AcademicPage.arrangement &&
          (feature == 'exams' || feature == 'retakes');
      return ArrangementPage(
        adaptiveMobileNavigation: !_desktopShell,
        academicDirectory: _desktopShell
            ? null
            : EcjtuMobileRootFrame(
                'academic',
                child: _buildMobileAcademicDirectory(
                  _mobileDetailTabs.contains(AppTab.academic),
                ),
              ),
        businessSelected:
            _desktopShell || _mobileDetailTabs.contains(AppTab.academic),
        academicBackLabel: _personalReturn == null ? '返回教务' : '返回侧栏',
        onToolsBack: _closeAcademicDirectory,
        onAcademicBack: _desktopShell ? null : _closeAcademicDirectory,
        showPageTitle: true,
        key: ValueKey('academic-${_runtime.activeAccount?.studentId ?? ''}'),
        page: _academicPage,
        initialSection: _arrangementSection,
        onSectionChanged: _onArrangementSectionChanged,
        calendarDate: _calendarDate,
        calendarContext: _displayCalendarContext,
        snapshot: previewExams
            ? _academicFallback.examPreview(
                _displayArrangementSnapshot,
                fetched: _academicFeaturesLoaded,
              )
            : _displayArrangementSnapshot,
        arrangementLoading: feature == 'schedule'
            ? _arrangementLoading
            : _examRequestsPending.contains(feature),
        arrangementError: feature == 'schedule'
            ? _arrangementError
            : _examRequestErrors[feature],
        wechatExams: _examSources.wechat,
        wechatCredits: _preferWechat(AcademicSourceFeature.credits),
        wechatClassrooms: _preferWechat(AcademicSourceFeature.classrooms),
        onCreditSourceChanged: (wx) => _rememberSource(AcademicSourceFeature.credits, wx),
        onClassroomSourceChanged: (wx) => _rememberSource(AcademicSourceFeature.classrooms, wx),
        onExamSourceChanged: _runtime.hasWechatCalendar && !_demoMode
            ? _selectExamSource : null,
        examSynced: _academicFeaturesLoaded.contains(feature) ||
            (feature == 'retakes' &&
                _academicSnapshotRestoredAt != null &&
                _featureCacheTime(feature) != null),
        onRequestArrangement: () =>
            unawaited(_requestArrangementData(manual: true)),
        onRequestSmallClassData: () =>
            unawaited(_requestArrangementData(requestedFeature: 'schedule', retryFailures: true)),
        onRequestExperiments: ({String? term}) => _runtime.recovery
            .runManualRequest(() => _loadExperimentsWithRecovery(term: term)),
        initialExperiments: _experimentCatalog,
        experimentSyncing: _experimentSyncState == SettingsSyncState.pending,
        experimentLoadFailed: _experimentSyncState == SettingsSyncState.error,
        showHours: _settings.showScheduleHours,
        showCredit: _settings.showScheduleCredit,
        showSmallClass: _settings.showScheduleSmallClass,
        showAllViews: _settings.showAllScheduleViews,
        initialFullSchedule: _lastFullScheduleView,
        onScheduleViewChanged: (value) => _lastFullScheduleView = value,
        onShowHoursChanged: (value) => widget.onSettingsChanged(
          _settings.copyWith(showScheduleHours: value),
        ),
        onShowCreditChanged: (value) => widget.onSettingsChanged(
          _settings.copyWith(showScheduleCredit: value),
        ),
        onShowSmallClassChanged: (value) {
          widget.onSettingsChanged(_settings.copyWith(showScheduleSmallClass: value));
        },
        selectedScheduleTerm: _settings.selectedScheduleTerm,
        weixinEmptyClassroomClient: WeixinEmptyClassroomClient(
          _runtime.http,
          studentId: _runtime.activeAccount?.studentId,
        ),
        onSelectedScheduleTermChanged: (value) {
          widget.onSettingsChanged(_settings.copyWith(selectedScheduleTerm: value));
        },
        scoreSnapshot: _displayScoreSnapshot,
        scoreLoading: _scoreReading,
        scorePlanningLoading: _scoreLoading,
        scoresSynced: _academicFeaturesLoaded.contains('scores'),
        scoreError: _scoreError,
        scorePlanningError: _scorePlanningError,
        scoreEvaluationRequired: _scoreEvaluationRequired,
        scoreEvaluationAvailable: _scoreEvaluationAvailable,
        checkEvaluationAvailability: _refreshScoreEvaluationAvailability,
        onOpenScoreEvaluation: _openScoreEvaluation,
        evaluationClient: _evaluationClient,
        evaluationStudentId: _demoMode || _runtime.isDemoAccount
            ? ''
            : _runtime.activeAccount?.studentId ?? '',
        onEvaluationSubmitted: _refreshScoresAfterEvaluation,
        evaluationRevision: _evaluationRevision,
        onRequestScores: _requestScoresFromPage,
        onRequestScoreDetails: _requestScoreDetails,
        scoresActive: _selected == AppTab.academic &&
            (_desktopShell || _mobileDetailTabs.contains(AppTab.academic)),
        studentId: _displayAccount?.studentId ?? '',
        selectedScoreTerm: _settings.selectedScoreTerm,
        onSelectedScoreTermChanged: (value) => widget.onSettingsChanged(
          _settings.copyWith(selectedScoreTerm: value),
        ),
        curriculumSnapshot: _displayCurriculumSnapshot,
        initialToolView: _academicToolView,
        onToolViewChanged: (value) {
          _setState(() => _academicToolView = value);
          if (value == 4) _ensureAcademicPageData();
        },
        curriculumLoading: _curriculumLoading,
        curriculumSynced: _curriculumSynced,
        curriculumError: _curriculumError,
        onOpenCurriculum: () =>
            unawaited(_requestCurriculum(showMessage: false)),
        onRequestCurriculum: _requestCurriculumFromPage,
        jwxtHttp: _runtime.http,
        jwxtSessions: _runtime.sessions,
        onRequestEmptyClassrooms: _loadEmptyClassroomsWithRecovery,
        initialEmptyClassrooms: _runtime.emptyClassrooms.cachedOptions(
          _runtime.activeAccount?.studentId ?? '',
        ),
        currentTerm: _todayScheduleTerm ?? _arrangementContextTerm,
        currentWeek: _todayTeachingWeek,
        calendarUrl: _displayAccount?.calendarUrl ?? '',
        onOpenCalendarSettings: _openCalendarSettingsFromCredit,
        peekAcademicCredits: _runtime.peekJwxtCredits,
        loadAcademicCredits: () => _runtime.loadJwxtCredits(
          verifyEvaluation: _scoreEvaluationRequired,
        ),
        loadCachedAcademicCredits: () =>
            _runtime.loadJwxtCredits(cachedOnly: true),
        weixinCreditClient: _runtime.weixinCredits,
        creditsOffline: _settings.offlineMode,
        onRefreshCredits: _runtime.invalidateCreditCaches,
      );
    } else if (tab == AppTab.settings) {
      final diaryAccount = _runtime.activeAccount?.studentId ?? '';
      return SettingsPage(
        inspectAiCatalog: RemoteFeatures.chat && RemoteFeatures.tools ? _aiChat?.inspectCatalog : null,
        key: sheet != null ? const ValueKey("settings-sheet") : settingsDirectory
            ? const ValueKey('mobile-settings-directory')
            : _settingsPageKey,
        mobileHome: sheet != null ? sheet.section == null :
            !_desktopShell &&
            (settingsDirectory || !_mobileDetailTabs.contains(AppTab.settings)),
        onSelectSection: sheet?.select ?? (_desktopShell ? null : _openMobileSettings),
        onSectionBack: sheet?.back ?? (_desktopShell ? null : _mobileBack),
        sheetHasParent: sheet?.hasParent ?? false,
        visible: sheet != null ||
            _selected == AppTab.settings &&
            (_desktopShell ||
                !EcjtuMobileShell.splitOf(context) ||
                _mobileDetailTabs.contains(AppTab.settings)),
        allowAiControls: true,
        calendarLinkFocusRequest: _desktopShell || sheet != null ? _calendarSettingsFocusRevision : 0,
        onCalendarLinkFocusHandled: () {
          if (_calendarSettingsFocusRevision != 0) {
            setState(() => _calendarSettingsFocusRevision = 0);
          }
        },
        settings: _settings,
        syncItems: sheet == null || sheet.section == SettingsSection.data
            ? _settingsSyncItems
            : const [],
        account: _displayAccount,
        scoreSnapshot: _displayScoreSnapshot,
        onSettingsChanged: widget.onSettingsChanged,
        onAuthModeChanged: (mode) => unawaited(_switchAuthMode(mode)),
        onCalendarUrlChanged: _saveCalendarUrl,
        onCalendarSourceChanged: _changeCalendarSource,
        onManageAccounts: sheet == null ? _openAccountManager : () => sheet.manage(false),
        onAddAccount: sheet != null ? () => sheet.manage(true) : () => unawaited(_openAccountManager(add: true)),
        onSignOut: _signOut,
        accountManagement: _desktopShell && _settings.experimentalMultiAccount
            ? AccountManagerPage(
                key: ValueKey(
                  'settings-account-management-${_runtime.activeAccount?.studentId}-$_aiSettingsSection',
                ),
                embedded: true,
                startEditor: _aiSettingsSection == SettingsSection.addAccount,
                showAddAction: false,
                accounts: _savedAccounts,
                activeAccount: _runtime.activeAccount,
                onSwitch: _switchAccountFromManager,
                onLogin: _login,
                onPrepareCaptcha: _prepareJwxtCaptcha,
                onRefreshMobileCaptcha:
                    _runtime.authentication.refreshMobileCaptcha,
                onDelete: _deleteAccountFromManager,
                onRefreshAll: _refreshAllAccountsFromManager,
                readRefreshStatus: _runtime.readAccountRefreshStatus,
                readPasswordStatus: _runtime.accountPasswordStatus,
                multiAccountEnabled: _settings.experimentalMultiAccount,
                onBack: _desktopShell ? () {} : _mobileBack,
              )
            : null,

        onExportScores: BusinessAccess.allows(RemoteFeature.scoreExport)
            ? (widget.onExportScores ?? _exportScores)
            : () async => RemoteFeatures.current.description(RemoteFeature.scoreExport),
        diaryAccount: diaryAccount,
        diaryStorage: _runtime.calendarNotes.diary,
        diaryPasswordLoader: () =>
            _runtime.authentication.readSavedSmartWorkPassword(diaryAccount),
        onDiaryRestored: () => _loadCalendarNotes(diaryAccount),

        onClearCache: _clearCacheForCurrentAccount,
        onRefreshHistoricalData: _scheduleHistoricalDataRefresh,
        aiConnectionContent: RemoteFeatures.connection && _desktopShell && _aiIntegration != null
            ? AiIntegrationPage(controller: _aiIntegration!)
            : null,
        focusSection: sheet == null ? _aiSettingsSection : sheet.section,
        focusSectionRequest: _aiSettingsRevision,
      );
    }
    return const SizedBox.shrink();
  }

  void _warmSettingsWhenIdle() {
    if (!Platform.isAndroid ||
        !NativeBackdrop.enabled ||
        ui.ImageFilter.isShaderFilterSupported) {
      return;
    }
    final media = context.getInheritedWidgetOfExactType<MediaQuery>()?.data;
    if (media == null || media.disableAnimations || media.highContrast) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final overlay = navigator.overlay;
    if (overlay == null) return;
    MobileAccountDrawer.settingsEntry.schedule(
      overlay,
      canRun: () =>
          mounted &&
          navigator.mounted &&
          _hasApplicationAccess &&
          _profileRoute == null &&
          !_showAccountManager &&
          !_showWebPage &&
          !_aiPaneActive &&
          !navigator.canPop(),
    );
  }

  Widget _buildWorkspaceShell(AccountIdentity? account) {
    if (!_desktopPanesWarmScheduled) {
      _desktopPanesWarmScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (Platform.isAndroid && NativeBackdrop.enabled) {
          unawaited(NativeBackdrop.warmLens());
          unawaited(PersonalSpace.prepare());
          _warmSettingsWhenIdle();
        }
        unawaited(_warmDesktopPanes());
      });
    }
    return AiControlsScope(
      wrapDialog: (origin, child) =>
          _aiControls?.wrapDialog(origin, child) ?? child,
      child: LayoutBuilder(
        key: _aiWorkspaceKey,
        builder: (context, constraints) {
          final workspaceChild = EcjtuPaneSurface(
            contentKey: _workspacePaneContextKey,
            ownsSystemBack: Platform.isAndroid && (!_mobileNavigationRoot || _selected == AppTab.settings || _showAccountManager),
            backEnabled: _desktopShell || !_sharedPaneVisible,
            onModalBarrierChanged: (color) {
              if (mounted) _workspaceModalBarrier.value = color;
            },
            child: RepaintBoundary(
              child: _buildMainScaffold(account, includeWeb: false),
            ),
          );
          return AnimatedBuilder(
            animation: Listenable.merge([
              _webWorkspaceWidthNotifier,
              WindowsWebPane.fixedLeftResizePaneWidth,
              WindowsWebPane.visibleClientWidth,
              WindowsWebPane.nativeWorkspaceWidth,
              WindowsWebPane.compositedBrowserViewport,
              WindowsWebPane.nativeAiWidth,
              WindowsWebPane.nativeAiRevealWidth,
              WindowsWebPane.paneDividers,
              WindowsWebPane.nativeHeaderWidth,
              WindowsClose.nativeBrowserAttached,
            ]),
            child: workspaceChild,
            builder: (context, workspaceChild) {
              final desktopLayout = _desktopShell;
              if (!desktopLayout) {
                final fullScreenBrowser = _usesFullScreenBrowserOverlay;
                final mobileWorkspace = EcjtuMobilePaneLayout(
                  key: _mobilePaneLayoutKey,
                  onHistory: () => _mobileAiPageKey.currentState?.openHistory(),
                  onFloat: _launchMobileChat,
                  onClose: () => unawaited(_closeAiPane()),
                  presentationGeneration: _mobileWorkspaceGeneration,
                  chromeExtent:
                      MediaQuery.paddingOf(context).top +
                      EcjtuMobileHeader.toolbarExtent,
                  preparePane: _aiPanePreparing,
                  groupedActions: !_showMobileMessages && _selected == AppTab.workbench,
                  // 根目录页不再被拉伸；详情页打开 AI 时左侧才挤压成手机。
                  animateWorkspace: _showMobileMessages ? _mobileConversationOpen : !_mobileNavigationRoot,
                  allowSplit:
                      (fullScreenBrowser ? _hasAiPaneTab : _aiPaneActive) ||
                      (_aiPanePreparing && !_browserPaneVisible),
                  workspace: Platform.isWindows
                    ? EcjtuScaledSurface(
                        scale: widget.settings.fullPageFontScale / 100.0,
                        child: workspaceChild!,
                      )
                    : workspaceChild!,
                  visible: fullScreenBrowser
                      ? _hasAiPaneTab
                      : _sharedPaneVisible,
                  pane: KeyedSubtree(
                    key: _mobileSharedPaneKey,
                    child: _buildMobileSharedPane(),
                  ),
                );
                Widget withActivity(Widget body) => OverlayPortal(
                  controller: _activityPortal,
                  overlayLocation: OverlayChildLocation.rootOverlay,
                  overlayChildBuilder: (_) {
                    if (!RemoteFeatures.chat || !_hasApplicationAccess || _aiPaneActive || _aiChat == null) {
                      return const SizedBox.shrink();
                    }
                    return SizedBox.expand(child: AiProtectedControls(
                        child: ListenableBuilder(
                          listenable: Listenable.merge([_aiChat!, _mobileAiPinned, _mobileFloatRequest]),
                          builder: (context, _) {
                            final chat = _aiChat;
                            final status = chat?.mobileActivity;
                            if (chat == null) {
                              return const SizedBox.shrink();
                            }
                            return MobileAiActivity(
                              key: ValueKey((_runtime.activeAccount?.studentId, chat.activeSessionId)),
                              controller: chat,
                              draft: _aiDraft,
                              request: _mobileFloatRequest.value,
                              initialHeight: _mobilePanelHeight,
                              onResizeEnd: _rememberMobileHeight,
                              onClose: () {
                                _mobileFloatRequest.value = -(_mobileFloatRequest.value.abs()+1);
                                if (_mobileAiPinned.value) _mobileAiPinned.value = false;
                              },
                              status: status ?? (chat.mobileEntries.firstOrNull?.kind.name == 'assistant' ? '查看回复' : 'AI 助手'),
                              pinned: _mobileAiPinned.value,
                              onPin: () => _mobileAiPinned.value = !_mobileAiPinned.value,
                              title: chat.activeConversationTitle,
                              onReturn: () => unawaited(_openAiChat()),
                            );
                          },
                        ),
                      ));
                  },
                  child: body,
                );
                if (!fullScreenBrowser) return withActivity(mobileWorkspace);
                // Web navigation owns an independent full-window presentation.
                // Keep the business and AI layout intact underneath it.
                return withActivity(EcjtuMobilePaneLayout(
                  key: _mobileBrowserLayoutKey,
                  allowSplit: false,
                  visible: _browserPaneVisible && !_aiPaneActive,
                  workspace: mobileWorkspace,
                  pane: EcjtuPaneSurface(
                        backEnabled: _browserPaneVisible && !_aiPaneActive,
                        child: _webPaneTabs.isNotEmpty || _browserPanePainted
                            ? _buildAuthenticatedWebPage()
                            : const SizedBox.shrink(),
                  ),
                ));
              }
              final shouldExtend =
                  _sharedPaneVisible || _webPaneOpening || _webPaneClosing;
              final nativeAiWidth = WindowsWebPane.nativeAiWidth.value;
              final showPane = shouldExtend && _sharedPaneRevealWidth != 0 &&
                  nativeAiWidth == 0 && !_nativeAiPaneClosing &&
                  !(_usesNativeAiPane && !_browserPaneVisible) &&
                  (!WindowsClose.nativeBrowserAttached.value || _browserPaneVisible);
              final visibleWidth = math.min(
                constraints.maxWidth,
                WindowsWebPane.nativeWorkspaceWidth.value ??
                    WindowsWebPane.visibleClientWidth.value ??
                    constraints.maxWidth,
              );
              final viewportWidth = math.min(
                constraints.maxWidth,
                _sharedPaneTransitionViewportWidth ?? visibleWidth,
              );
              _workspaceLayoutWidth = viewportWidth;
              const dividerWidth = 1.0;
              final preferredPaneWidth = showPane
                  ? _preferredSharedPaneWidth
                  : 0.0;
              final configuredWorkspaceWidth =
                  _webWorkspaceWidthNotifier.value ?? _webWorkspaceWidth;
              final fixedLeftResizePaneWidth =
                  WindowsWebPane.fixedLeftResizePaneWidth.value;
              final minimumWorkspaceWidth = math.min(
                math.min(360.0, _webPaneInitialWorkspaceWidth ?? 360.0),
                math.max(0.0, viewportWidth - dividerWidth),
              );
              final maximumWorkspaceWidth = _webPaneOpening || _webPaneClosing
                  ? math.max(minimumWorkspaceWidth, viewportWidth)
                  : math.max(
                      minimumWorkspaceWidth,
                      viewportWidth -
                          (_separateAiAndBrowser ? 640 : 360) -
                          dividerWidth,
                    );
              final workspaceWidth = showPane
                  ? (fixedLeftResizePaneWidth != null
                            ? viewportWidth -
                                  fixedLeftResizePaneWidth -
                                  dividerWidth
                            : configuredWorkspaceWidth ??
                                  viewportWidth -
                                      preferredPaneWidth -
                                      dividerWidth)
                        .clamp(minimumWorkspaceWidth, maximumWorkspaceWidth)
                        .toDouble()
                  : viewportWidth;
              final titleGradientExtent = showPane
                  ? (workspaceWidth / viewportWidth).clamp(0.01, 1.0)
                  : 1.0;
              if ((WindowsClose.titleGradientExtent.value - titleGradientExtent)
                      .abs() >
                  0.0001) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  WindowsClose.titleGradientExtent.value = titleGradientExtent;
                });
              }
              final paneLayout = AppSharedPaneLayout(
                visible: showPane,
                workspaceWidth: workspaceWidth,
                presentationWidth: viewportWidth,
                retainedPaneWidth: _aiDockWidth,
                revealPaneWidth: _webPaneOpening || _webPaneClosing
                    ? (_sharedPaneRevealWidth ?? preferredPaneWidth)
                    : null,
                animateWorkspace:
                    (_webPaneOpening || _webPaneClosing) &&
                    _webPaneFlutterAnimation,
                minimumWorkspaceWidth: minimumWorkspaceWidth,
                maximumWorkspaceWidth: maximumWorkspaceWidth,
                workspace: Platform.isWindows
                    ? EcjtuScaledSurface(
                        scale: widget.settings.fullPageFontScale / 100.0,
                        child: workspaceChild!,
                      )
                    : workspaceChild!,
                pane: _buildSharedPane(visible: showPane),
                dividerColor: Colors.transparent,
                dividerTop: _desktopTitleBarHeight,
                onWidthChanged: _setWebWorkspaceWidth,
                onDragEnded: () {
                  final value = _webWorkspaceWidth;
                  if (value != null) {
                    _draggedWorkspaceWidth = value;
                    unawaited(
                      WindowsWebPane.setWorkspaceWidth(value, userResized: true),
                    );
                  }
                },
              );
              final headerWidth = math.min(
                constraints.maxWidth,
                WindowsWebPane.nativeHeaderWidth.value ??
                    WindowsWebPane.visibleClientWidth.value ?? constraints.maxWidth,
              );
              final desktopHeader = PositionedDirectional(
                start: 0,
                top: 0,
                width: Platform.isWindows
                    ? math.max(0.0, headerWidth - (EcjtuDesktopMetrics.captionReserve - 12))
                    : headerWidth,
                height: _desktopTitleBarHeight,
                child: ValueListenableBuilder<Color?>(
                  valueListenable: _workspaceModalBarrier,
                  child: _buildDesktopTitleBar(account, reserveCaption: false),
                  builder: (context, barrier, titleBar) => Stack(
                    fit: StackFit.expand,
                    children: [
                      titleBar!,
                      if (barrier != null)
                        PositionedDirectional(
                          start: 0,
                          top: 0,
                          bottom: 0,
                          width: workspaceWidth,
                          child: AbsorbPointer(
                            child: ColoredBox(color: barrier),
                          ),
                        ),
                    ],
                  ),
                ),
              );
              final showNativeAi = nativeAiWidth > 0 &&
                  (_hasAiPaneTab || _aiPaneClosing);
              final nativeAiLayoutWidth =
                  nativeAiWidth > 0 ? nativeAiWidth : _aiDockWidth;
              final aiLeft = WindowsWebPane.nativeAiLeft;
              final browser = WindowsWebPane.compositedBrowserViewport.value;
              final (browserDivider, aiDivider) =
                  WindowsWebPane.paneDividers.value;
              return Stack(
                fit: StackFit.expand,
                children: [
                  paneLayout,
                  if (browser != null)
                    Positioned.fromRect(
                      key: const ValueKey('native-browser-pane'),
                      rect: browser.frame,
                      child: _CompositedBrowserPane(
                        layoutWidth: browser.layoutWidth,
                        borderWidth: browser.borderWidth,
                        height: browser.frame.height,
                      ),
                    ),
                  if (_usesNativeAiPane && _aiDockCreated)
                    Positioned(
                      key: const ValueKey('native-ai-pane'),
                      left: showNativeAi ? aiLeft : 0,
                      top: 0,
                      bottom: 0,
                      width: showNativeAi
                          ? WindowsWebPane.nativeAiRevealWidth.value
                          : 0,
                      child: _AiPaneVisibility(
                        visible: showNativeAi && browser?.fullscreen != true,
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: Alignment.centerLeft,
                            minWidth: nativeAiLayoutWidth,
                            maxWidth: nativeAiLayoutWidth,
                            child: MediaQuery(
                              data: MediaQuery.of(context).copyWith(
                                size: Size(nativeAiLayoutWidth, constraints.maxHeight),
                              ),
                              child: _buildAiPane(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (browser?.fullscreen != true) desktopHeader,
                  for (final (position, ai) in [
                    (browserDivider, false),
                    (aiDivider, true),
                  ])
                    if (position != null && browser?.fullscreen != true)
                      Positioned(
                        key: ValueKey(('pane-divider', ai)),
                        left: position - EcjtuDesktopMetrics.contentGap / 2,
                        top: EcjtuDesktopMetrics.titleBarHeight,
                        bottom: EcjtuDesktopMetrics.contentGap,
                        width: EcjtuDesktopMetrics.contentGap,
                        child: _DeferredPaneDivider(
                          workspaceWidth: position,
                          minimumWorkspaceWidth: 0,
                          maximumWorkspaceWidth: constraints.maxWidth,
                          color: Colors.transparent,
                          lineTop: 0,
                          onCommitted: (x) =>
                              unawaited(WindowsWebPane.movePaneDivider(x, ai: ai)),
                          onDragEnded: () =>
                              unawaited(WindowsWebPane.endPaneDivider(ai: ai)),
                        ),
                      ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildMainScaffold(
    AccountIdentity? account, {
    bool includeWeb = true,
  }) {
    if (_desktopShell) {
      return _buildDesktopScaffold(account, includeWeb: includeWeb);
    }
    return _buildMobileScaffold(account, includeWeb: includeWeb);
  }

  Widget _buildPageBody({
    required bool includeWeb,
    required bool fullPhoneMessages,
    String? businessPage,
    String? backgroundPage,
    double? foregroundWidth,
  }) => SafeArea(
    top: fullPhoneMessages,
    bottom: _desktopShell,
    child: EcjtuPaneContentMotion(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: _showMobileMessages,
              child: TickerMode(
                enabled: !_showMobileMessages,
                child: _buildActivePage(
                  includeWeb: includeWeb,
                  businessPage: businessPage,
                  backgroundPage: backgroundPage,
                  foregroundWidth: foregroundWidth,
                ),
              ),
            ),
            if (_runtime.activeAccount?.authMode == AuthMode.mobile &&
                (_showMobileMessages ||
                    (_messagesSessionStarted && _settings.messagesEnabled)))
              Offstage(
                offstage: !_showMobileMessages,
                child: TickerMode(
                  enabled: _showMobileMessages,
                  child: EcjtuMobileRootFrame('messages', child: _buildMobileMessagesPage()),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _buildAccountManagerOverlay() => AccountManagerPage(
    key: ValueKey(
      '$_accountManagerStartEditor:$_accountManagerStartExisting:$_accountManagerCaptchaOnly',
    ),
    startEditor: _accountManagerStartEditor,
    presentation: _settingsManager != null
        ? AccountManagerPresentation.dialog
        : _managerDrawerOwner != null
        ? AccountManagerPresentation.drawer
        : AccountManagerPresentation.workspace,
    startExisting: _accountManagerStartExisting,
    initialPasswordStatus: _accountManagerPasswordStatus,
    captchaOnly: _accountManagerCaptchaOnly,
    accounts: _savedAccounts,
    activeAccount: _runtime.activeAccount,
    onSwitch: _switchAccountFromManager,
    onLogin: _login,
    onPrepareCaptcha: _prepareJwxtCaptcha,
    onRefreshMobileCaptcha: _runtime.authentication.refreshMobileCaptcha,
    onDelete: _deleteAccountFromManager,
    onRefreshAll: _refreshAllAccountsFromManager,
    readRefreshStatus: _runtime.readAccountRefreshStatus,
    readPasswordStatus: _runtime.accountPasswordStatus,
    multiAccountEnabled: _settings.experimentalMultiAccount,
    onBack: _closeAccountManagerOverlay,
  );

  void _closeAccountManagerOverlay() {
    final settings = _settingsManager;
    if (settings != null) {
      if (settings.dialog.isCurrent) settings.dialog.navigator!.pop();
      return;
    }
    if (_accountOverlayOwner != null) {
      _accountOverlayOwner = null;
      _accountOverlayRevision.value++;
    }
    _hideAccountManager();
  }

  void _hideAccountManager() => setState(() {
    _clearAccountBackdrop();
    _showAccountManager = false;
    _accountManagerStartEditor = false;
    _accountManagerStartExisting = false;
    _accountManagerCaptchaOnly = false;
  });

  Widget _buildAuthenticatedWebPage({
    bool embeddedPane = false,
    double? embeddedChromeHeight,
  }) {
    final request = _webPageRequest;
    if (request == null) return const SizedBox.shrink();
    if ((embeddedPane || !_desktopShell) && _webPaneTabs.isNotEmpty) {
      final activeId =
          _activeWebPaneTabId ?? _lastWebPaneTabId ?? _webPaneTabs.last.id;
      final activeIndex = _webPaneTabs.indexWhere((tab) => tab.id == activeId);
      final visibleTab = activeIndex < 0
          ? _webPaneTabs.last.id
          : _webPaneTabs[activeIndex].id;
      return WebPaneStack(
        index: activeIndex < 0 ? _webPaneTabs.length - 1 : activeIndex,
        children: [
          for (final tab in [
            ..._webPaneTabs,
            ..._outgoingWebPaneTabs,
            if (_preparedWebPaneStart case final prepared?) prepared,
          ])
            TickerMode(
              key: ValueKey<String>('web-pane-scope-${tab.id}'),
              enabled: tab.id == visibleTab,
              child: _buildWebPageForRequest(
                tab.request,
                key: ValueKey<String>('web-pane-${tab.id}'),
                embeddedPane: embeddedPane,
                embeddedChromeHeight: embeddedChromeHeight,
                tabId: tab.id,
                preparation: tab.preparation,
                retryPreparation: tab.retryPreparation,
                popupWindowId: tab.popupWindowId,
                openerTabId: tab.openerTabId,
                nativeTab: tab,
                showPaneChrome: tab.id == visibleTab,
              ),
            ),
        ],
      );
    }
    final activeTab = _webPaneTabs
        .where((tab) => tab.id == _activeWebPaneTabId)
        .firstOrNull;
    return _buildWebPageForRequest(
      request,
      key: ValueKey<String>('web-${_webPageRevision}-$embeddedPane'),
      embeddedPane: embeddedPane,
      embeddedChromeHeight: embeddedChromeHeight,
      preparation: activeTab?.preparation,
      retryPreparation: activeTab?.retryPreparation,
      popupWindowId: activeTab?.popupWindowId,
      openerTabId: activeTab?.openerTabId,
    );
  }

  Widget _buildWebPageForRequest(
    WebPageRequest request, {
    required Key key,
    required bool embeddedPane,
    double? embeddedChromeHeight,
    bool showPaneChrome = true,
    int? tabId,
    Future<WebPageRequest>? preparation,
    Future<WebPageRequest> Function()? retryPreparation,
    int? popupWindowId,
    int? openerTabId,
    _WebPaneTab? nativeTab,
  }) {
    return AuthenticatedWebPage(
      key: key,
      onMobileChat: RemoteFeatures.chat && !_desktopShell && _aiChat != null ? _launchMobileChat : null,
      localControls: _webPaneTabs
          .where((tab) => tab.id == (tabId ?? _activeWebPaneTabId))
          .firstOrNull
          ?.localControls,
      request: request,
      requestPreparation: preparation,
      retryRequestPreparation:
          retryPreparation ??
          (preparation == null
              ? null
              : () => _runtime.prepareWebPageAgain(request)),
      popupWindowId: popupWindowId,
      onCloseGroup: !_desktopShell && tabId != null ? () => _closeMobileWebGroup(tabId) : null,
      onBackToOpener:
          openerTabId != null &&
              _webPaneTabs.any((tab) => tab.id == openerTabId)
          ? () => _selectWebPaneTab(openerTabId)
          : null,
      tabId: tabId,
      retainedNativeView: nativeTab?.restoreNativeView == true
          ? nativeTab?.retainedView
          : null,
      onNativeViewCreated: Platform.isWindows && nativeTab != null
          ? nativeTab.registerNativeView
          : null,
      sessionBridge: _runtime.webSessionBridge,
      onBack: tabId == null
          ? _closeWebPage
          : () async => _closeWebPaneTab(tabId),
      embeddedPane: embeddedPane,
      deferInitialWebView: _desktopShell && embeddedPane && _webPaneOpening,
      embeddedChromeHeight: embeddedChromeHeight,
      paneChromeKey: embeddedPane && tabId != null ? _webPaneChromeKey : null,
      paneTabRowKey: embeddedPane && tabId != null ? _webPaneTabRowKey : null,
      showPaneChrome: showPaneChrome,
      sharesPane: embeddedPane && _separateAiAndBrowser,
      paneTabs: embeddedPane ? _sharedPaneTabs : const <WebPaneTabInfo>[],
      activePaneTabId: embeddedPane
          ? (_aiPaneMerged && _aiPaneActive
                ? _AppShellAiLayout.aiPaneTabId
                : _activeWebPaneTabId)
          : null,
      onPaneTabSelected: embeddedPane ? _selectWebPaneTab : null,
      onPaneTabReordered: embeddedPane ? _reorderWebPaneTabs : null,
      onPaneTitleChanged: embeddedPane ? _updateWebPaneTabTitle : null,
      onPaneIconChanged: embeddedPane ? _updateWebPaneTabIcon : null,
      onPaneTabClosed: embeddedPane || (!_desktopShell && popupWindowId != null)
          ? _closeWebPaneTab
          : null,
      onPaneTabDetached: embeddedPane ? _detachWebPaneTab : null,
      onPaneTabOpened: embeddedPane
          ? (request) => _showWebPageRequest(
              request,
              focusAddressOnStart: WebPageRequest.isBrowserStart(request.initialUrl),
            )
          : null,
      onPanePopup: embeddedPane || (!_desktopShell && tabId != null)
          ? (windowId, request) =>
                _openWebPanePopup(windowId, request, openerTabId: tabId)
          : null,
      onPaneNewWindow: embeddedPane ? _openWebPageInDetachedWindow : null,
      focusAddressOnStart: nativeTab?.focusAddressOnStart ?? false,
      onAddressAutofocused: nativeTab == null
          ? null
          : () => _setState(() => nativeTab.focusAddressOnStart = false),
      onBrowserLoginDocument: (url, controller, isCurrent, navigate) =>
          _installBrowserLogin(request.studentId, url, controller, isCurrent, navigate),
      browserShortcuts: embeddedPane ? _browserShortcuts : null,
      awaitingInitialFrame: nativeTab?.awaitingInitialFrame == true,
      onInitialFrameReady: nativeTab?.awaitingInitialFrame == true
          ? () => unawaited(_activatePreparedWebPaneTab(nativeTab!))
          : null,
      resolveBrowserShortcut: embeddedPane ? _resolveBrowserShortcut : null,
      prepareLearningReconnect:
          (request.openChaoxingLearningSpace ||
              WebPageRequest.isBrowserStart(request.url.toString()))
          ? (manual) => _runtime.reconnectOnlineLearningPage(
              request.studentId,
              manual: manual,
            )
          : null,
      onPhysicalNavigation:
          (request.enablePhysicalExperimentRecovery ||
              WebPageRequest.isBrowserStart(request.url.toString()))
          ? _runtime.recoverPhysicsNavigation
          : null,
      onSmartWorkNavigation:
          (request.enableSmartWorkRecovery ||
              WebPageRequest.isBrowserStart(request.url.toString()))
          ? (current, target) =>
                _runtime.recoverSmartWorkNavigation(current, target)
          : null,
      onMobileApplicationNavigation:
          (request.enableMobileApplicationRecovery ||
              WebPageRequest.isBrowserStart(request.url.toString()))
          ? (current, target, fallbackAttempted) =>
                _runtime.recoverMobileApplicationNavigation(
                  current,
                  target,
                  fallbackAttempted: fallbackAttempted,
                  portalOwner: request.portalRecoveryOwner,
                )
          : null,
      onMutualEvaluationState: _onMutualEvaluationState,
    );
  }

  Widget _buildActivePage({
    bool includeWeb = true,
    String? businessPage,
    String? backgroundPage,
    double? foregroundWidth,
  }) {
    final webVisible = includeWeb && _showWebPage && _webPageRequest != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: webVisible,
          child: ExcludeFocus(
            excluding: webVisible,
            child: TickerMode(
              enabled: !webVisible,
              child: EcjtuRetainedPages(
                key: ValueKey(
                  'pages-${_runtime.activeAccount?.studentId}-${_runtime.activeAccount?.authMode}',
                ),
                freezeBackground: !_desktopShell,
                splitDirectories: !_desktopShell,
                splitDirectoryIdentity:
                    (businessPage ?? _activeBusinessPage) == 'notices-calendar'
                    ? (_pendingNoticeFromCalendar ? 'calendar' : 'workbench')
                    : businessPage ?? _activeBusinessPage,
                onBack: !_desktopShell ? _mobileBack : null,
                navigationOrder: !_desktopShell ? _rootIndex : null,
                navigationDepth:
                    (_selected == AppTab.workbench &&
                            _activeBusinessPage != 'workbench') ||
                        (_selected == AppTab.calendar &&
                            _pendingNoticeFromCalendar)
                    ? 1
                    : 0,
                activePage: businessPage ?? _activeBusinessPage,
                backgroundPage: backgroundPage,
                foregroundWidth: foregroundWidth,
                pageBuilder: _desktopShell
                    ? _buildBusinessPage
                    : _buildMobileBusinessPage,
              ),
            ),
          ),
        ),
        if (webVisible) _buildAuthenticatedWebPage(),
      ],
    );
  }

  String get _activeBusinessPage {
    if (_desktopWorkbenchLanding) return 'landing';
    if (_desktopShell &&
        _selected == AppTab.academic &&
        !_desktopDetailOpen &&
        !_showMobileMessages) {
      return 'landing';
    }
    if (_selected == AppTab.calendar &&
        _showNoticesCalendar &&
        _pendingNoticeFromCalendar)
      return 'notices-calendar';
    if (_selected != AppTab.workbench) return _selected.name;
    if (_showWorkbenchSearch) return 'workbench-search';
    if (_showPhysics || _showPhysicsCalculator) return 'physics';
    if (_showMobileApplications) return 'mobile-applications';
    if (_showCampusApplications) return 'campus-applications';
    if (_showSmartWork) return 'smart-work';
    if (_showEnhancements) return 'enhancements';
    if (_showNoticesCalendar) return 'notices-calendar';
    return AppTab.workbench.name;
  }

  Widget _buildBusinessPage(String page) {
    if (page == 'landing') return const EcjtuDesktopLanding();
    for (final tab in AppTab.values) {
      if (page == tab.name) return _buildRootPage(tab);
    }
    final feature = BusinessAccess.workbenchPage(page, schoolCalendar: _noticesCalendarOpen,
        smart: _smartWorkPage.name, enhancement: _enhancementPage.name);
    if (feature != null && !BusinessAccess.allows(feature)) {
      return FeatureUnavailable(feature, backLabel: '返回工作台', back: () {
        if (_pendingNoticeFromCalendar) { _returnToCalendarFromNotice(); return; }
        if (_returnToPersonal()) return;
        _setState(() {
          _showPhysics = _showPhysicsCalculator = _showMobileApplications =
             _showCampusApplications = _showSmartWork = _showEnhancements =
             _showNoticesCalendar = _desktopDetailOpen = false;
          _physicsCalculatorId = null;
          _pendingNoticeId = null;
        });
      });
    }
    if (page == 'workbench-search') {
      return WorkbenchSearchPage(
        loadEntries: _runtime.loadWorkbenchSearchEntries,
        refreshRevision: _runtime.applicationDirectoryRevision,
        offline: _settings.offlineMode,
        onBack: _closeWorkbenchSearch,
        onOpen: _openWorkbenchSearchEntry,
      );
    }
    if (page == 'physics') {
      final directory = PhysicsPage(
        key: ValueKey<String>('physics-$_physicsOpenRevision'),
        onBack: () {
          if (_returnToPersonal()) return;
          _setState(() {
          _showPhysics = false;
          _showPhysicsCalculator = false;
          _physicsCatalogOpen = false;
          });
        },
        onOpenOfficial: _openPhysicsOfficial,
        onOpenCalculator: _openPhysicsCalculator,
        initialCatalogOpen: _physicsCatalogOpen,
        selectedCalculatorId: _physicsCalculatorId,
        onNavigationChanged: _onPhysicsNavigationChanged,
      );
      final calculator = _physicsCalculatorId == null
          ? const SizedBox.shrink()
          : PhysicsNativeCalculator(
              key: ValueKey(
                'physics-${_runtime.activeAccount?.studentId}-$_physicsCalculatorId-$_aiPhysicsRevision',
              ),
              id: _physicsCalculatorId!,
              studentId: _runtime.activeAccount?.studentId ?? '',
              onBack: () => _setState(() {
                _showPhysicsCalculator = false;
                _physicsCalculatorId = null;
              }),
            );
      if (!_desktopShell)
        return EcjtuMobileDirectoryDetail(
          directory: directory,
          business: calculator,
          onBusinessBack: () => _setState(() {
            _showPhysicsCalculator = false;
            _physicsCalculatorId = null;
          }),
          showBusiness: _showPhysicsCalculator && _physicsCalculatorId != null,
        );
      return _showPhysicsCalculator ? calculator : directory;
    } else if (page == 'campus-applications') {
      return MobileApplicationsPage(
        key: ValueKey('campus-apps-${_runtime.activeAccount?.studentId}'),
        campus: true,
        loadApplications: _runtime.loadCampusApplications,
        refreshRevision: _runtime.applicationDirectoryRevision,
        offline: _settings.offlineMode,
        onOpen: _openCampusApplicationImpl,
        onBack: () => _setState(() => _showCampusApplications = false),
      );
    } else if (page == 'mobile-applications') {
      return MobileApplicationsPage(
        initialApplications: _runtime.freshMobileApplications,
        refreshRevision: _runtime.applicationDirectoryRevision,
        loadApplications: ({offline = false}) =>
            _runtime.loadMobileApplications(offline: offline),
        offline: _settings.offlineMode,
        onOpen: _openMobileApplication,
        onBack: () => setState(() {
          _showMobileApplications = false;
        }),
      );
    } else if (page == 'smart-work') {
      return SmartWorkPage(
        key: _smartWorkKey,
        adaptiveMobileNavigation: !_desktopShell,
        loadPersonal: _runtime.loadSmartWorkPersonal,
        loadPersonalSection: _runtime.loadSmartWorkPersonalSection,
        readCached: _runtime.readSmartWorkCached,
        serviceMenuFresh: () => _runtime.smartWorkServiceMenuFresh,
        personalMenuFresh: () => _runtime.smartWorkPersonalMenuFresh,
        loadGeneric: _runtime.loadSmartWorkGeneric,
        loadServiceMenu: _runtime.loadSmartWorkServiceMenu,
        loadPersonalMenu: _runtime.loadSmartWorkPersonalMenu,
        loadUnreadCount: _runtime.loadSmartWorkUnreadCount,
        loadNotificationGroups: _runtime.loadSmartWorkNotificationGroups,
        loadNotificationPage: _runtime.loadSmartWorkNotificationPage,
        markNotificationGroupRead: _runtime.markSmartWorkNotificationGroupRead,
        authenticated:
            _runtime.smartWorkAuthenticated &&
            !_runtime.recovery.paused(
              _runtime.activeAccount?.studentId ?? '',
              'smartWork',
            ),
        authenticating:
            (_smartWorkSyncState == SettingsSyncState.pending ||
            _runtime.recovery.isBusy(
              _runtime.activeAccount?.studentId ?? '',
              'smartWork',
            )),
        studentId: _runtime.activeAccount?.studentId ?? '',
        demoMode: _demoMode,
        localDemoAccount: _runtime.isDemoAccount,
        readHasSavedPassword: () => _runtime.hasSavedSmartWorkPassword(
          _runtime.activeAccount?.studentId ?? '',
        ),
        onManageAccounts: _openAccountManager,
        onLogin: _loginSmartWork,
        onOpenCertificate: _openSmartWorkCertificate,
        onShortcutBack: _returnToPersonal,
        initialView: _smartWorkPage,
        initialGeneric: _smartWorkGenericTarget,
        onNavigationChanged: _onSmartWorkNavigationChanged,
        offline: _settings.offlineMode,
        onBack: () {
          if (!_returnToPersonal()) _setState(() => _showSmartWork = false);
        },
        onOpenUrl: _openSmartWorkUrl,
        onDownloadEnrollment: _runtime.loadEnrollmentRegistration,
      );
    } else if (page == 'enhancements') {
      return EnhancementsPage(
        adaptiveMobileNavigation: !_desktopShell,
        loadTemplates: _runtime.readLeaveTemplates,
        saveTemplates: _runtime.saveLeaveTemplates,
        electricityAvailable:
            _runtime.activeAccount?.authMode == AuthMode.mobile,
        campusNetworkClient: _runtime.campusNetwork,
        defaultAccount: _runtime.activeAccount?.studentId ?? '',
        loadIdentity: _runtime.currentCampusIdentity,
        onOpenCampusPortal: _openCampusPortal,
        electricityController: _aiElectricity,
        electricityAccountId: _runtime.activeAccount?.studentId ?? '',
        loadElectricity: _runtime.loadElectricity,
        createElectricityPayment: _runtime.createElectricityPayment,
        loadElectricityPaymentStatus: _runtime.loadElectricityPaymentStatus,
        readElectricityCustomAmounts: _runtime.readElectricityCustomAmounts,
        saveElectricityCustomAmounts: _runtime.saveElectricityCustomAmounts,
        readElectricityPending: _runtime.readElectricityPending,
        saveElectricityPending: _runtime.saveElectricityPending,
        clearElectricityPending: _runtime.clearElectricityPending,
        demoMode: _demoMode,
        onShortcutBack: _returnToPersonal,
        initialView: _enhancementPage,
        initialDraft: _aiLeaveDraft,
        draftRevision: _aiLeaveRevision,
        onDraftChanged: (draft) => _aiLeaveDraft = draft,
        onNavigationChanged: _onEnhancementNavigationChanged,
        onBack: () {
          if (!_returnToPersonal()) _setState(() => _showEnhancements = false);
        },
        onOpenUrl: _openSmartWorkUrl,
        onOpenLeavePage: _openSmartWorkLeave,
        teachingEvaluationBuilder: (back) => JwxtEvaluationPage(
          client: _evaluationClient,
          studentId: _demoMode || _runtime.isDemoAccount ? '' : _runtime.activeAccount?.studentId ?? '',
          offline: _settings.offlineMode,
          onSubmitted: _refreshScoresAfterEvaluation,
          backTitle: '返回增强插件',
          onBack: back,
        ),
        onOpenCounselorEvaluation: _openCounselorEvaluation,
        onOpenEvaluationPage: _openMutualEvaluation,
        onOpenOnlineLearning: _openOnlineLearning,
      );
    } else if (page == 'notices-calendar') {
      return NoticesCalendarPage(
        key: _noticesCalendarKey,
        onOpenLink: (url) {
          if (_blockOfflineNetworkAction()) return;
          final account = _runtime.activeAccount;
          if (account == null) return;
          _showWebPageRequest(WebPageRequest.browserNavigation(url, account.studentId));
        },
        studentId: _runtime.activeAccount?.studentId,
        isCalendarCurrent: _runtime.isDemoAccount
            ? null
            : _runtime.noticesCalendar.isCalendarCurrent,
        isNoticeCurrent: (page) {
          final account = _runtime.activeAccount;
          return account != null && _runtime.noticesCalendar.isCurrent(
            account.studentId, account.authMode, page,
          );
        },
        visible:
            (_selected == AppTab.workbench || _pendingNoticeFromCalendar) &&
            _showNoticesCalendar &&
            !_showMobileMessages,
        authMode: _runtime.activeAccount?.authMode,
        pageMode: _settings.noticePageMode,
        offline: _settings.offlineMode,
        loadNotices: _runtime.loadNotices,
        loadNoticeCategories: _runtime.loadNoticeCategories,
        loadNoticeDetail: _runtime.loadNoticeDetail,
        loadNoticeAsset: _runtime.loadNoticeAsset,
        previewSource: (file) {
          final account = _runtime.activeAccount;
          if (account == null || _runtime.isDemoAccount) return null;
          return _runtime.noticesCalendar.previewSource(
            file, account.studentId, authMode: account.authMode,
          );
        },
        loadNoticeItem: (item) => _runtime.loadNoticeDetail(item.id, notice: item),
        loadPortalNoticeAsset: (url) =>
            _runtime.loadNoticeAsset(url, source: NoticeSource.portal),
        loadSchoolCalendars: _runtime.loadSchoolCalendars,
        loadSchoolCalendarFile: _runtime.loadSchoolCalendarFile,
        initialNoticeId: _pendingNoticeId,
        initialNoticeFromCalendar: _pendingNoticeFromCalendar,
        onInitialNoticeConsumed: () => _setState(() {
          // The request is consumed; its return origin lives until dismissal.
          _pendingNoticeId = null;
        }),
        onReturnToCalendar: _returnToCalendarFromNotice,
        initialCalendarOpen: _noticesCalendarOpen,
        navigationRevision: _noticesCalendarNavigationRevision,
        onNavigationChanged: _onNoticesCalendarNavigationChanged,
        onBack: () {
          if (!_returnToPersonal()) _setState(() => _showNoticesCalendar = false);
        },
        demoMode: _demoMode,
      );
    } else if (_showMobileMessages) {
      return const SizedBox.shrink();
    } else if (_showAccountManager) {
      return _rootPages;
    }
    return const SizedBox.shrink();
  }

  Widget _buildMobileMessagesPage() {
    if (!BusinessAccess.messages) {
      return FeatureUnavailable(RemoteFeature.communications, backLabel: _messagesReturnLabel,
          back: () => _setState(() => _showMobileMessages = false));
    }
    final accountId = _runtime.activeAccount?.studentId;
    return MobileMessagesPage(
      showNavigation: _desktopShell,
      onConversationChanged: (value) {
        if (!mounted) return;
        _setState(() => _conversationHeader = value);
      },
      conversationProgress: _conversationProgress,
      initialSection: _mobileMessagesSection,
      navigationRevision: _mobileMessagesNavigationRevision,
      onSectionChanged: (value) =>
          _setState(() => _mobileMessagesSection = value),
      key: ValueKey(
        'mobile-messages:${_runtime.activeAccount?.studentId}:${_runtime.activeAccount?.authMode}',
      ),
      backLabel: _messagesReturnLabel,
      visible: _showMobileMessages,
      authMode: _runtime.activeAccount?.authMode,
      offline: _settings.offlineMode,
      settings: _settings,
      startChat: _messagesSessionStarted && _settings.messagesEnabled,
      aiBinding: _aiMessagingBinding,
      aiAccountId: accountId,
      onSettingsChanged: widget.onSettingsChanged,
      onMessagesChanged: (result) {
        if (mounted && accountId == _runtime.activeAccount?.studentId) {
          if (_desktopShell && result.unreadCount != _mobileMessages.unreadCount) {
            _setState(() => _mobileMessages = result);
          } else {
            _mobileMessages = result;
          }
        }
      },
      onChatUnreadChanged: (count) {
        if (mounted &&
            accountId == _runtime.activeAccount?.studentId &&
            count != _chatUnreadCount) {
          _setState(() => _chatUnreadCount = count);
        }
      },
      onOpenApplicationLink: _openMobileMessageLink,
      loadMessages: _runtime.loadMobileMessages,
      loadDetail: _runtime.loadMobileMessageDetail,
      markRead: _runtime.markMobileMessageRead,
      loadDirectory: _runtime.loadMobileDirectory,
      loadRecipientDirectory: _runtime.loadMobileRecipientDirectory,
      searchContacts: _runtime.searchMobileContacts,
      loadContact: _runtime.loadMobileContact,
      sendMessage: _runtime.sendMobileMessage,
      sendImageMessage: (title, body, recipients, images) =>
          _runtime.sendMobileMessage(title, body, recipients, images: images),
      loadChatIdentity: _runtime.loadMobileChatIdentity,
      onBack: () => setState(() {
        _showMobileMessages = false;
      }),
      demoMode: _demoMode,
      localDemo: _runtime.isDemoAccount,
      demoAccountIndex: _runtime.demoAccountIndex,
    );
  }

  void _onRootNavigationChanged(int index) {
    if (kDebugMode && Platform.isIOS)
      debugPrint(
        'IOS_NAV root index=$index from=${_selected.name} '
        '${StackTrace.current.toString().split('\n').skip(1).take(4).join(' | ')}',
      );
    _onRootNavigationChangedImpl(index);
  }

  void _onAcademicNavigationChanged(int index, {int? toolView}) {
    _onAcademicNavigationChangedImpl(index, toolView: toolView);
  }

  void _closeAcademicDirectory() {
    if (!_returnToPersonal()) _setState(() => _mobileDetailTabs.remove(AppTab.academic));
  }

  void _openAcademicPage(AcademicPage page) {
    _setState(() {
      _selected = AppTab.academic;
      _academicPage = page;
      if (_desktopShell) {
        _desktopDetailOpen = true;
      } else {
        _mobileDetailTabs.add(AppTab.academic);
      }
    });
    _ensureAcademicPageData();
  }

  void _openScoreEvaluation() {
    _setState(() {
      _dismissMobilePaneForNavigation();
      _selected = AppTab.academic;
      _academicPage = AcademicPage.curriculum;
      _academicToolView = kJwxtToolEvaluation;
      _desktopDetailOpen = true;
      _mobileDetailTabs.add(AppTab.academic);
    });
  }

  void _refreshScoresAfterEvaluation() {
    _setState(() {
      _academicFeaturesLoaded.remove('scores');
      _scoreEvaluationAvailable = null;
      _evaluationRevision++;
    });
    _runtime.http.invalidateAcademicFeature(
      'scores',
      studentId: _runtime.activeAccount?.studentId,
    );
    _runtime.invalidateCreditCaches();
  }

  List<SettingsSyncItem> get _settingsSyncItems => _syncItems();

  List<SettingsSyncItem> _syncItems({bool includeFetched = false}) => [
    if (_settings.autoRefresh || includeFetched) ...[
      SettingsSyncItem(
        label: '成绩',
        state: _scoreSyncState,
        syncedAt: _scoreSyncAt,
        onPressed: () => _openAcademicPage(AcademicPage.scores),
      ),
      SettingsSyncItem(
        label: '课程安排',
        state: _scheduleSyncState,
        syncedAt: _scheduleSyncAt,
        onPressed: () => _openAcademicPage(AcademicPage.arrangement),
      ),
      SettingsSyncItem(
        label: '考试安排',
        state: _examSyncState,
        syncedAt: _examSyncAt,
        onPressed: () => _openAcademicPage(AcademicPage.arrangement),
      ),
      SettingsSyncItem(
        label: '实验安排',
        state: _experimentSyncState,
        syncedAt: _experimentSyncAt,
        onPressed: () {
          _openAcademicPage(AcademicPage.arrangement);
          _onArrangementSectionChanged(ArrangementSection.experiments);
        },
      ),
      SettingsSyncItem(
        label: '实际选课',
        state: _registrationSyncState,
        syncedAt: _registrationSyncAt,
        onPressed: () => _openAcademicPage(AcademicPage.arrangement),
      ),
    ],
    if ((_settings.autoSmartWorkRefresh || includeFetched) &&
        _runtime.activeAccount?.authMode != AuthMode.jwxt)
      SettingsSyncItem(
        label: '学工信息',
        state: _smartWorkSyncState,
        syncedAt: _smartWorkSyncAt,
        onPressed: () {
          _setState(() => _selected = AppTab.workbench);
          _openWorkbenchDestination(WorkbenchDestination.smartWork);
        },
      ),
  ];

  void _openWorkbenchDestination(WorkbenchDestination destination) {
    _openWorkbenchDestinationImpl(destination);
  }

  void _openPhysicsCalculator(PhysicsCalculatorDefinition calculator) {
    _openPhysicsCalculatorImpl(calculator);
  }

  void _openWorkbenchSearch() {
    _openWorkbenchSearchImpl();
  }

  void _openWorkbenchSearchEntry(WorkbenchSearchEntry entry) {
    unawaited(_openWorkbenchSearchEntryImpl(entry));
  }

  void _closeWorkbenchSearch() {
    _closeWorkbenchSearchImpl();
  }

  void _onCalendarDateChanged(DateTime date) {
    _onCalendarDateChangedImpl(date);
  }

  void _retryCalendar() {
    _retryCalendarImpl();
  }

  void _showCachedCalendarForDate() {
    unawaited(_showCachedCalendarForDateImpl());
  }

  Future<CalendarReadResult?> _loadCalendarForDate(
    DateTime date, {
    bool force = false,
  }) async {
    final id = _runtime.activeAccount?.studentId;
    if (id == null) return null;
    CalendarResultCache.configureFreshness(id, _settings.calendarCacheMinutes);
    final key = _calendarCacheKey(id, date);
    final requestKey = '$key|$_authenticationRevision|${_runtime.activeAccount?.authMode.name}|'
        '${CalendarResultCache.freshnessRevision(id)}|'
        '${_settings.calendarCacheMinutes > 0}|${_settings.offlineMode}|'
        '${_settings.calendarCachePersistent}';
    final pending = _calendarLoads[requestKey];
    if (!force && pending != null && _calendarRequestTokens.containsKey(key)) {
      return pending;
    }
    final task = AiCalendarRequestPolicy.run<CalendarReadResult?>(
      date,
      () => _aiAttribution == null
          ? _loadCalendarForDateImpl(date, force: force)
          : _aiAttribution!.protect(
              () => _loadCalendarForDateImpl(date, force: force),
              feature: 'calendar',
            ),
    );
    _calendarLoads[requestKey] = task;
    try {
      return await task;
    } finally {
      if (identical(_calendarLoads[requestKey], task)) _calendarLoads.remove(requestKey);
    }
  }

  Future<void> _restoreAuthentication() async {
    return _restoreAuthenticationImpl();
  }

  Future<CaptchaChallenge> _prepareJwxtCaptcha(String studentId) {
    return _prepareJwxtCaptchaImpl(studentId);
  }

  Future<AccountIdentity> _login({
    required String studentId,
    required AuthMode authMode,
    required String password,
    required String captcha,
    required bool remember,
    bool preserveSavedCredentials = false,
  }) {
    return _loginImpl(
      studentId: studentId,
      authMode: authMode,
      password: password,
      captcha: captcha,
      remember: remember,
      preserveSavedCredentials: preserveSavedCredentials,
    );
  }

  Future<void> _loginSmartWork() => _loginSmartWorkImpl();

  Future<void> _switchAuthMode(AuthMode authMode) async {
    return _switchAuthModeImpl(authMode);
  }

  Future<void> _signOut() async {
    return _signOutImpl();
  }

  Future<void> _syncInitialData({
    bool showMessage = false,
    bool initialAuthentication = false,
    bool reuseFetched = false,
  }) async {
    if (showMessage) {
      return _runtime.recovery.runManualRequest(
        () => _syncInitialDataImpl(showMessage: true),
      );
    }
    if (initialAuthentication) {
      return _runtime.recovery.runInitialAuthentication(
        () => _syncInitialDataImpl(showMessage: showMessage),
      );
    }
    return _syncInitialDataImpl(
      showMessage: showMessage,
      reuseFetched: reuseFetched,
    );
  }

  Future<void> _saveCalendarUrl(String value) async {
    final account = _runtime.activeAccount;
    if (account == null) return;
    final previous = _examSources;
    final updated = await _runtime.setCalendarUrl(value);
    if (!mounted || updated == null ||
        _runtime.activeAccount?.studentId != account.studentId) return;
    final accounts = await _runtime.readAccounts();
    if (!mounted || _runtime.activeAccount?.studentId != updated.studentId ||
        _runtime.activeAccount?.calendarUrl != updated.calendarUrl) return;
    _clearCalendarCacheForStudent(updated.studentId);
    _runtime.invalidateTeachingWeek();
    _setState(() {
      _preferredAccount = updated;
      _savedAccounts = accounts;
    });
    final resolved = _settings.resolveCalendarLink(linked: updated.calendarUrl.trim().isNotEmpty);
    if (resolved != _settings) {
      _accountSettings = resolved;
      widget.onSettingsChanged(resolved);
    } else if (_settings.calendarSource == CalendarSource.wechat) {
      unawaited(_loadCalendarForDate(_calendarDate, force: true));
    }
    final oldId = WeixinCreditClient.extractWeiXinId(account.calendarUrl);
    final newId = WeixinCreditClient.extractWeiXinId(updated.calendarUrl);
    if (oldId != newId) {
      final sources = _examSources;
      final next = ExamSources(wechat: sources.wechat, official: sources.official);
      unawaited(_runtime.clearFetchedAt(sources.select(true).cacheKey(updated.studentId)));
      if (previous.wechat || next.wechat) {
        _applyExamSource(next, request: _selected == AppTab.academic &&
            _academicPage == AcademicPage.arrangement && _visibleArrangementFeature == 'exams');
      } else {
        _arrangementSnapshot = _arrangementSnapshot.selectExams(next);
        unawaited(_persistAcademicSnapshot(updated.studentId, partial: {'exams'}));
      }
    }
  }

  Future<void> _saveCalendarNote(
    String date,
    String value, {
    required String studentId,
  }) async {
    if (studentId.isEmpty) return;
    ++_calendarNotesRevision;
    final notes = <String, String>{..._calendarNotes};
    if (value.trim().isEmpty) {
      notes.remove(date);
    } else {
      notes[date] = value;
    }
    if (mounted && _runtime.activeAccount?.studentId == studentId)
      _setState(() => _calendarNotes = notes);
    await _runtime.saveCalendarNote(
      studentId: studentId,
      date: date,
      value: value,
    );
  }

  Future<void> _loadCalendarNotes(String studentId) async {
    final revision = ++_calendarNotesRevision;
    final notes = await _runtime.readCalendarNotes(studentId);
    if (mounted &&
        _runtime.activeAccount?.studentId == studentId &&
        revision == _calendarNotesRevision) {
      _setState(() => _calendarNotes = notes);
    }
  }

  void _clearCalendarCacheForStudent(String studentId, {bool clearYears = false}) {
    final prefix = '$studentId|';
    if (clearYears) {
      _calendarYearTerms.remove(studentId);
      _calendarYearRefreshes.remove(studentId);
    }
    if (_calendarScopeMemo?.$1 == studentId) _calendarScopeMemo = null;
    if (_calendarPreview?.$1.startsWith(prefix) == true) _calendarPreview = null;
    _calendarLoads.removeWhere((key, _) => key.startsWith(prefix));
    _calendarResults.removeWhere((key, _) => key.startsWith(prefix));
    _calendarFetchedAt.removeWhere((key, _) => key.startsWith(prefix));
    _calendarRequestTokens.removeWhere((key, _) => key.startsWith(prefix));
  }

  String _formatCalendarDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  bool _shouldSyncAfterAuthentication(
    AccountIdentity account, {
    required bool explicitLogin,
  }) {
    return _shouldSyncAfterAuthenticationImpl(
      account,
      explicitLogin: explicitLogin,
    );
  }

  Future<ArrangementLoadResult?> _tryLoadArrangement({
    Iterable<String> terms = const <String>[],
    String? currentTerm,
    int? currentWeek,
  }) {
    return _tryLoadArrangementImpl(
      terms: terms,
      currentTerm: currentTerm,
      currentWeek: currentWeek,
    );
  }

  void _resetApplicationView() {
    if (kDebugMode && Platform.isIOS)
      debugPrint(
        'IOS_NAV reset ${StackTrace.current.toString().split('\n').take(4).join(' | ')}',
      );
    _desktopDetails.clear();
    _mobileDetailTabs.clear();
    _desktopDetailOpen = false;
    if (!_hasAiPaneTab) unawaited(_closeSharedPaneIfEmpty());
    _selected = AppTab.calendar;
    _academicPage = AcademicPage.arrangement;
    _arrangementSection = ArrangementSection.courses;
    _showMobileApplications = false;
    _showCampusApplications = false;
    _showSmartWork = false;
    _smartWorkPage = SmartWorkPageView.module;
    _smartWorkGenericTarget = null;
    _showEnhancements = false;
    _enhancementPage = EnhancementsPageView.menu;
    _showNoticesCalendar = false;
    _noticesCalendarOpen = false;
    _showMobileMessages = false;
    _showAccountManager = false;
    _clearAccountBackdrop();
    _showPhysics = false;
    _physicsCatalogOpen = false;
    _showPhysicsCalculator = false;
    _physicsCalculatorId = null;
    _showWorkbenchSearch = false;
    _mobileRetainedWorkbenchPage = null;
    for (final tab in _webPaneTabs) {
      tab.disposeNativeView();
    }
    _discardPreparedBrowserStart();
    for (final browser in List.of(_detachedWebBrowsers)) {
      if (browser.isOpened()) {
        unawaited(browser.close().catchError((Object _) {}));
      }
    }
    _webPaneTabs.clear();
    for (final outgoing in _outgoingWebPaneTabs) {
      outgoing.disposeNativeView();
    }
    _outgoingWebPaneTabs.clear();
    _preparedWebPaneStart?.disposeNativeView();
    _preparedWebPaneStart = null;
    _mobileFloatRequest.value = 0;
    _activeWebPaneTabId = null;
    _lastWebPaneTabId = null;
    _aiPaneSelected = _hasAiPaneTab;
    _showWebPage = false;
    _webPageRequest = null;
    _pendingNoticeId = null;
    _pendingNoticeFromCalendar = false;
  }

  void _resetAcademicState({bool clearDraft = true}) {
    final active = _runtime.activeAccount;
    if (active == null || _noticePreviewOwner != (active.studentId, active.authMode)) {
      _resetNoticePreview();
    }
    _academicFeaturesLoaded.clear();
    _examSourceRevision++;
    _examRequestsPending.clear();
    _examRequestErrors.clear();
    _academicFallback.saved = const AcademicSnapshotBundle();
    _academicSnapshotRestoredAt = null;
    _experimentFallback = null;
    _experimentFallbackAt = null;
    _secondaryLoginError = null;
    if (clearDraft) {
      _aiControls?.reset();
      _aiLeaveDraft = null;
      _aiLeaveRevision++;
    }
    _aiNoticeMemory.clear();
    _dataSyncRevision++;
    _arrangementSnapshot = const ArrangementSnapshot();
    _arrangementLoading = false;
    _arrangementError = null;
    _scoreSnapshot = const ScoreSnapshot();
    _scoreLoading = false;
    _scoreReading = false;
    _scoreError = null;
    _scorePlanningError = null;
    _scoreEvaluationRequired = false;
    _scoreEvaluationAvailable = null;
    _curriculumSnapshot = const CurriculumSnapshot();
    _curriculumLoading = false;
    _curriculumSynced = false;
    _curriculumError = null;
    _scheduleSyncState = SettingsSyncState.idle;
    _scoreSyncState = SettingsSyncState.idle;
    _examSyncState = SettingsSyncState.idle;
    _experimentSyncState = SettingsSyncState.idle;
    _registrationSyncState = SettingsSyncState.idle;
    _curriculumSyncState = SettingsSyncState.idle;
    _batchImportState = SettingsSyncState.idle;
    _smartWorkSyncState = SettingsSyncState.idle;
    _scheduleSyncAt = null;
    _scoreSyncAt = null;
    _examSyncAt = null;
    _experimentSyncAt = null;
    _experimentCatalog = null;
    _registrationSyncAt = null;
    _curriculumSyncAt = null;
    _batchImportAt = null;
    _smartWorkSyncAt = null;
    _dataSyncLoading = false;
    _lastDataSyncAt = null;
  }

  String _errorText(Object error) {
    if (error is AuthenticationException) return error.message;
    if (error is MissingPluginException) return '';
    return error.toString().replaceFirst('Bad state: ', '');
  }

  void _showDataSyncMessage(String message) {
    if (mounted) showEcjtuFeedback(context, message);
  }

  void _setState(VoidCallback callback) {
    final before = _mobileNavigationIdentity;
    final webRevision = _webPageRevision;
    setState(() {
      callback();
      if (!_desktopShell && before != _mobileNavigationIdentity) {
        _dismissMobilePaneForNavigation(
          keepBrowser: webRevision != _webPageRevision,
        );
      }
    });
    _aiSyncChange?.complete();
    _aiSyncChange = null;
    if (_accountOverlayOwner != null) {
      final changedAccount = _displayAccount?.studentId != _accountOverlayOwner;
      if (!_showAccountManager || changedAccount) {
        final settings = _settingsManager;
        _settingsManager = null;
        _accountOverlayOwner = null;
        if (settings != null) {
          if (settings.dialog.isActive) {
            settings.dialog.navigator!.removeRoute(settings.dialog);
          }
          if (settings.sheet.isActive) {
            settings.sheet.navigator!.removeRoute(settings.sheet);
          }
          _showAccountManager = false;
        }
        if (_profileRoute?.isCurrent == true) _profileRoute!.navigator?.pop();
      }
      _accountOverlayRevision.value++;
    }
    _scheduleNavigationPersistence();
    _aiIntegration?.bridge.notifyContextChanged();
  }

  Future<String?> _exportScores() async {
    return _exportScoresImpl();
  }

  Future<void> _openSmartWorkUrl(Uri url, {String? title}) async {
    await _aiAttribution?.reserveNative('smart_work');
    return _openSmartWorkUrlImpl(url, title: title);
  }

  Future<CalendarSource?> _changeCalendarSource(CalendarSource source) {
    return _changeCalendarSourceImpl(source);
  }

  Future<void> _openSmartWorkCertificate(Uri url) async {
    return _openSmartWorkCertificateImpl(url);
  }

  Future<void> _openSmartWorkLeave(QuickLeaveDraft draft) async {
    return _openSmartWorkLeaveImpl(draft);
  }

  Future<void> _openCampusPortal(Map<String, String> payload) {
    return _openCampusPortalImpl(payload);
  }

  Future<void> _openMutualEvaluation() async {
    return _openMutualEvaluationImpl();
  }

  Future<void> _openMobileApplication(MobileApplication application) async {
    await _aiAttribution?.reserveNative(
      application.source == 'smart-work' ? 'smart_work' : 'mobile_apps',
    );
    return _openMobileApplicationImpl(application);
  }

  Future<void> _openPhysicsOfficial() async {
    return _openPhysicsOfficialImpl();
  }

  Future<void> _openOnlineLearning() async {
    return _openOnlineLearningImpl();
  }

  Future<void> _closeWebPage() async {
    return _closeWebPageImpl();
  }

  void _requestDataRefresh() {
    _requestDataRefreshImpl();
  }

  Future<void> _requestScores({bool showMessage = true}) async {
    if (showMessage)
      return _runtime.recovery.runManualRequest(
        () => _requestScoresImpl(showMessage: true),
      );
    return _requestScoresImpl(showMessage: showMessage);
  }

  void _requestScoresFromPage() {
    _requestScores();
  }

  Future<void> _requestCurriculum({bool showMessage = true}) async {
    if (showMessage)
      return _runtime.recovery.runManualRequest(
        () => _requestCurriculumImpl(showMessage: true),
      );
    return _requestCurriculumImpl(showMessage: showMessage);
  }

  void _requestCurriculumFromPage() {
    _requestCurriculum();
  }
}

class _DeferredPaneDivider extends StatefulWidget {
  const _DeferredPaneDivider({
    required this.workspaceWidth,
    required this.minimumWorkspaceWidth,
    required this.maximumWorkspaceWidth,
    required this.color,
    required this.lineTop,
    required this.onCommitted,
    required this.onDragEnded,
  });

  final double workspaceWidth;
  final double minimumWorkspaceWidth;
  final double maximumWorkspaceWidth;
  final Color color;
  final double lineTop;
  final ValueChanged<double> onCommitted;
  final VoidCallback onDragEnded;

  @override
  State<_DeferredPaneDivider> createState() => _DeferredPaneDividerState();
}

class _CompositedBrowserPane extends StatelessWidget {
  const _CompositedBrowserPane({
    required this.layoutWidth,
    required this.borderWidth,
    required this.height,
  });

  final double layoutWidth;
  final double borderWidth;
  final double height;

  @override
  Widget build(BuildContext context) {
    final radius = borderWidth == 0
        ? BorderRadius.zero
        : const BorderRadius.all(Radius.circular(EcjtuDesktopMetrics.contentRadius));
    final insets = EdgeInsets.all(borderWidth);
    final contentWidth = math.max(0.0, layoutWidth - insets.horizontal);
    final contentHeight = math.max(0.0, height - insets.vertical);
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: borderWidth == 0 ? null : Border.all(
            color: EcjtuGlass.of(context).contentBorder,
            width: borderWidth,
          ),
        ),
        child: Padding(
          padding: insets,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: contentWidth,
            maxWidth: contentWidth,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: Size(contentWidth, contentHeight),
              ),
              child: ValueListenableBuilder<bool>(
                valueListenable: WindowsWebPane.sizingWindow,
                builder: (_, sizingWindow, _) => RepaintBoundary(
                  child: DetachedBrowserChrome(
                    channel: const MethodChannel('ecjtu/composited_browser_chrome'),
                    composited: true,
                    sizingWindow: sizingWindow,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeferredPaneDividerState extends State<_DeferredPaneDivider> {
  int? _activePointer;
  double? _dragWidth;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (_activePointer != null) return;
          _activePointer = event.pointer;
          _dragWidth = widget.workspaceWidth;
        },
        onPointerMove: (event) {
          if (_activePointer != event.pointer) return;
          final next = ((_dragWidth ?? widget.workspaceWidth) + event.delta.dx)
              .clamp(widget.minimumWorkspaceWidth, widget.maximumWorkspaceWidth)
              .toDouble();
          _dragWidth = next;
          widget.onCommitted(next);
        },
        onPointerUp: (event) {
          if (_activePointer != event.pointer) return;
          widget.onDragEnded();
          _activePointer = null;
          _dragWidth = null;
        },
        onPointerCancel: (event) {
          if (_activePointer != event.pointer) return;
          widget.onDragEnded();
          _activePointer = null;
          _dragWidth = null;
        },
        child: Padding(
          padding: EdgeInsets.only(top: widget.lineTop),
          child: Center(child: Container(width: 1, color: widget.color)),
        ),
      ),
    );
  }
}
