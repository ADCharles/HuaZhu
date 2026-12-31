import '../../data/campus_data.dart';
import '../../widgets/ecjtu_swipe_back.dart';
import '../../widgets/ecjtu_back_to_top.dart';
import '../../widgets/ecjtu_mobile_workspace.dart' show EcjtuPaneMotion;
import 'web_document_title.dart';
import 'web_page_controls.dart';
import 'mobile_web_actions.dart';
import 'dart:async';
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' show GlassPopoverController;
import 'dart:collection';
import 'dart:math' show Random;
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_inappwebview_android/flutter_inappwebview_android.dart' as android;
import 'package:flutter_inappwebview_windows/flutter_inappwebview_windows.dart'
    show WindowsInAppWebViewController, WindowsWebViewPresentation;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_windows/webview_windows.dart' as windows_webview;

import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_glass.dart';
import '../../widgets/ecjtu_widgets.dart';
import 'mobile_browser_frame.dart';
import 'mobile_web_pixels.dart';
import 'mobile_web_sampling.dart';
import 'mobile_web_view_host.dart';
import 'mobile_web_viewport.dart';
import '../../widgets/ecjtu_select_box.dart' show dismissEcjtuPopup;
import '../workbench/smart_work_widgets.dart';
import 'web_page_request.dart';
import 'browser_chrome.dart';
import 'browser_shortcuts.dart';
import 'browser_navigation_recovery.dart';
import 'browser_page_configuration.dart';

export 'browser_chrome.dart' show WebPaneTabInfo;
import 'web_page_scripts.dart';
import 'web_render_mode.dart';
import 'web_render_diagnostics.dart';
import 'canvas_input_diagnostics.dart';
import 'web_session_bridge.dart';
import 'web_tab_drag_geometry.dart';
import '../../platform/windows_web_pane.dart';
import '../../data/network_diagnostics.dart';
import '../../data/developer_api_config.dart';
import '../../app/app_edition.dart';
import 'web_view_runtime.dart';

class AuthenticatedWebPage extends StatefulWidget {
  static Future<void> prepareAndroidProvider({bool reserveView = false}) =>
      reserveView && MobileBrowserFrame.usesRetainedMenu
          ? android.AndroidInAppWebViewController.reserveDirectView()
          : android.AndroidInAppWebViewController.prepareWebViewProvider();

  const AuthenticatedWebPage({
    super.key,
    required this.request,
    this.requestPreparation,
    this.retryRequestPreparation,
    this.popupWindowId,
    this.onBackToOpener,
    this.onCloseGroup,
    this.tabId,
    required this.sessionBridge,
    required this.onBack,
    this.localControls,
    this.onMobileChat,
    this.embeddedPane = false,
    this.deferInitialWebView = false,
    this.embeddedChromeHeight,
    this.paneChromeKey,
    this.paneTabRowKey,
    this.showPaneChrome = true,
    this.sharesPane = false,
    this.onPhysicalNavigation,
    this.onSmartWorkNavigation,
    this.onMobileApplicationNavigation,
    this.prepareLearningReconnect,
    this.focusAddressOnStart = false,
    this.onAddressAutofocused,
    this.onBrowserLoginDocument,
    this.onMutualEvaluationState,
    this.paneTabs = const <WebPaneTabInfo>[],
    this.activePaneTabId,
    this.onPaneTabSelected,
    this.onPaneTitleChanged,
    this.onPaneIconChanged,
    this.onPaneTabClosed,
    this.onPaneTabReordered,
    this.onPaneTabDetached,
    this.onPaneTabOpened,
    this.onPanePopup,
    this.onPaneNewWindow,
    this.browserShortcuts,
    this.onInitialFrameReady,
    this.awaitingInitialFrame = false,
    this.resolveBrowserShortcut,
    this.retainedNativeView,
    this.onNativeViewCreated,
    this.windowControls = const <Widget>[],
  });

  final WebPageRequest request;
  final Future<WebPageRequest>? requestPreparation;
  final Future<WebPageRequest> Function()? retryRequestPreparation;
  final int? popupWindowId;
  final VoidCallback? onBackToOpener;
  final Future<void> Function()? onCloseGroup;
  final Future<void> Function(
    Uri,
    InAppWebViewController,
    bool Function(),
    Future<bool> Function(WebPageRequest, Future<bool> Function()),
  )? onBrowserLoginDocument;
  final int? tabId;
  final WebSessionBridge sessionBridge;
  final Future<void> Function() onBack;
  final WebPageControls? localControls;
  final VoidCallback? onMobileChat;
  final bool embeddedPane;
  final bool deferInitialWebView;
  final double? embeddedChromeHeight;
  final GlobalKey? paneChromeKey;
  final GlobalKey? paneTabRowKey;
  final bool showPaneChrome;
  final bool sharesPane;
  final Future<Uri?> Function(Uri currentUrl)? onPhysicalNavigation;
  final Future<Uri?> Function(Uri currentUrl, Uri targetUrl)?
  onSmartWorkNavigation;
  final Future<Uri?> Function(
    Uri currentUrl,
    Uri targetUrl,
    bool fallbackAttempted,
  )?
  onMobileApplicationNavigation;
  final Future<Uri> Function(bool manual)? prepareLearningReconnect;
  final bool focusAddressOnStart;
  final VoidCallback? onAddressAutofocused;
  final ValueChanged<String>? onMutualEvaluationState;
  final List<WebPaneTabInfo> paneTabs;
  final int? activePaneTabId;
  final ValueChanged<int>? onPaneTabSelected;
  final void Function(int tabId, String title)? onPaneTitleChanged;
  final void Function(int tabId, Uint8List? icon)? onPaneIconChanged;
  final ValueChanged<int>? onPaneTabClosed;
  final void Function(int source, int target)? onPaneTabReordered;
  final Future<void> Function(
    int tabId,
    Uri url,
    WebRenderMode renderMode,
    Offset? dropPosition, {
    Offset? dragGrip,
  })?
  onPaneTabDetached;
  final ValueChanged<WebPageRequest>? onPaneTabOpened;
  final void Function(int windowId, WebPageRequest request)? onPanePopup;
  final ValueChanged<WebPageRequest>? onPaneNewWindow;
  final BrowserShortcuts? browserShortcuts;
  final VoidCallback? onInitialFrameReady;
  final bool awaitingInitialFrame;
  final Future<WebPageRequest?> Function(BrowserShortcut)?
  resolveBrowserShortcut;
  final InAppWebViewKeepAlive? retainedNativeView;
  final ValueChanged<Object>? onNativeViewCreated;

  /// Window controls rendered at the end of the docked pane's chrome row.
  ///
  /// The docked pane occupies the window's top-right corner, so it carries the
  /// window's single set of minimize/maximize/close buttons instead of the
  /// main Flutter scene drawing a second set (or a second title bar) there.
  final List<Widget> windowControls;

  /// Dropping a sidebar tab onto an already-detached browser window merges
  /// it there instead of creating a new window.

  @override
  State<AuthenticatedWebPage> createState() => _AuthenticatedWebPageState();
}

class MobileWebPresentation {
  Completer<void>? _transition;
  bool _disposed = false;
  bool _closing = false;

  void observe(BuildContext context, {required bool paused}) {
    final pane = context.getInheritedWidgetOfExactType<EcjtuPaneMotion>();
    _closing = pane?.closing == true;
    if (pane != null &&
        pane.fullScreen &&
        !pane.blurHeader &&
        (paused || pane.closing || pane.chromeProgress < 1)) {
      // A jump from zero to one can skip every intermediate paused frame.
      if (!paused) EcjtuPaneMotion.of(context);
      _transition ??= Completer<void>();
    } else {
      _finish();
    }
  }

  Future<bool> waitUntilSettled() async {
    while (_transition != null) {
      await _transition!.future;
    }
    return !_disposed;
  }

  Future<void> prepareForDisplay({
    required bool Function() current,
    Future<void> Function()? prepareSession,
  }) async {
    if (_disposed || !current()) return;
    if (_closing && (!await waitUntilSettled() || !current())) return;
    // Cookie I/O can overlap the slide. Attaching the platform view must wait
    // for both the session and the last frame, including a reversed gesture.
    try {
      if (prepareSession != null) await prepareSession();
    } finally {
      if (current()) await waitUntilSettled();
    }
  }

  void _finish() {
    _transition?.complete();
    _transition = null;
  }

  void dispose() {
    _disposed = true;
    _finish();
  }
}

class _AuthenticatedWebPageState extends State<AuthenticatedWebPage> {
  static const _browserChannel = MethodChannel(
    'com.pichillilorenzo/flutter_inappbrowser',
  );

  void _releaseFlutterInputFocus() {
    if (_browserMenuOpen) dismissBrowserMenu();
    dismissEcjtuPopup();
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.findAncestorStateOfType<_AuthenticatedWebPageState>() ==
        this) {
      focus?.unfocus();
    }
  }

  Future<void> _pointerProbeWrite = Future<void>.value();

  void _recordPointerProbe(String value) {
    _pointerProbeWrite = _pointerProbeWrite
        .then((_) async {
          await File(
            '${Directory.systemTemp.path}\\ecjtu_pointer_probe.log',
          ).writeAsString(
            '${DateTime.now().toIso8601String()} $value\n',
            mode: FileMode.append,
          );
        })
        .catchError((Object _) {});
  }

  Rect? _browserMenuBounds;
  bool _browserMenuOpen = false;
  Rect? _capturedBrowserMenuBounds;
  late final _pageMenu = BrowserPageMenuController(_readDockedMenuBackdrop);

  Future<ui.Image?> _readDockedMenuBackdrop(Rect bounds) async {
    final image = await readBrowserPopupBackdrop(_browserChannel, bounds);
    _capturedBrowserMenuBounds = image == null ? null : bounds;
    return image;
  }

  WebPageRequest? _resolvedRequest;
  UserScript? _browserStartScript;
  WebPageRequest get _request => _resolvedRequest ?? widget.request;
  late Future<void> _preparation;
  InAppWebViewController? _controller;
  bool _ownsController(InAppWebViewController controller) =>
      identical(_controller?.platform, controller.platform);
  bool _webViewInstantiated = false;
  windows_webview.WebviewController? _windowsController;
  final List<StreamSubscription<dynamic>> _windowsSubscriptions = [];
  String _windowsUrl = '';
  late String _currentUrl;
  late final _frameToken = _newFrameToken();
  String _newFrameToken(){
    final random=Random.secure();
    return base64Url.encode(List.generate(24,(_)=>random.nextInt(256)));
  }
  String? _documentTitle;
  final _loadProgress = ValueNotifier<int>(0);
  int get _progress => _loadProgress.value;
  set _progress(int value) => _loadProgress.value = value;
  String? _loadError;
  bool _learningAuthorizationRejected = false;
  bool _learningEntryFinished = false;
  bool get _waitingForLearningSpace =>
      _request.openChaoxingLearningSpace && !_learningEntryFinished &&
      !_learningAuthorizationRejected && _loadError == null && !_preparationFailed;
  bool _replacingNavigation = false;
  WebUri? _navigationTarget;
  WebResourceRequest? _failedRequest;
  Timer? _navigationErrorTimer;
  bool _retriedInitialConnection = false;
  bool _preparationFailed = false;
  bool _pageLoading = true;
  bool _pageLoaded = false;
  bool _hasLoadedDocument = false;
  bool _backingOut = false;
  bool _openingBrowserShortcut = false;
  Rect? _publishedDockTarget;
  final int _dockTargetOwner = _nextDockTargetOwner++;
  static int _nextDockTargetOwner = 1;
  bool _canGoBack = false;
  bool _canGoForward = false;
  Uri? _transferredBackUrl;
  Uri? _transferredForwardUrl;
  WebRenderMode _selectedRenderMode = WebRenderMode.automatic;
  WebRenderMode _effectiveRenderMode = WebRenderMode.desktop;
  bool _renderModeResolved = false;
  bool _renderModeResolutionStarted = false;
  int _navigationRevision = 0;
  Timer? _renderModeTimer;
  final Set<int> _detachingTabIds = <int>{};
  Offset? _tabDragGrip;
  final GlobalKey _localTabRowKey = GlobalKey();
  GlobalKey get _tabRowKey => widget.paneTabRowKey ?? _localTabRowKey;
  Timer? _tabDragMonitor;
  bool _tabDragPollPending = false;
  @override
  void initState() {
    super.initState();
    widget.localControls?.attach(
      owner: this,
      read: () => {
        'ready': mounted && (_controller != null || _windowsController != null),
        'loading': (_pageLoading || _waitingForLearningSpace) &&
            !_preparationFailed && _loadError == null,
        'loaded': !_waitingForLearningSpace && _pageLoaded && !_preparationFailed && _loadError == null,
        'canGoBack': mounted && _canGoBack,
        'loadFailed': _preparationFailed || _loadError != null,
        'title': _documentTitle ?? _request.title,
        'url': _currentUrl,
      },
      back: _goBack,
      retryFailedGet: (target) async {
        final failed = _failedRequest;
        if (!mounted || !widget.showPaneChrome || failed == null ||
            failed.method?.toUpperCase() != 'GET' ||
            failed.url.uriValue != target || _isCasCallback(failed.url) ||
            _request.authorizationHosts?.isEmpty != true ||
            _request.isMobileApplication || _learningAuthorizationRejected) return;
        await _retry();
      },
      mobile: Platform.isAndroid || Platform.isIOS ? (args) async {
        final controller = _controller;
        if (!mounted || controller == null || _preparationFailed || _loadError != null) {
          throw StateError('网页暂未就绪');
        }
        if (_waitingForLearningSpace) {
          return <String, Object?>{'pending': true, 'readyState': 'loading'};
        }
        final host = (await controller.getUrl())?.host ?? Uri.tryParse(_currentUrl)?.host;
        final result = host?.endsWith('.chaoxing.com') == true
            ? (await controller.callAsyncJavaScript(functionBody: mobileFrameCall(args,_frameToken)))?.value
            : await controller.evaluateJavascript(source: mobileWebScript(args));
        if (!mounted || !_ownsController(controller) || result is! Map) {
          throw StateError('网页内容已变化');
        }
        return Map<String, Object?>.from(result);
      } : null,
      readAutomationController: () {
        final controller = _controller?.platform;
        return mounted && controller is WindowsInAppWebViewController
            ? controller
            : null;
      },
    );
    _currentUrl = _request.initialUrl;
    _transferredBackUrl = _request.initialBackUrl;
    _canGoBack = _transferredBackUrl != null || widget.onBackToOpener != null;
    if (Platform.isWindows) {
      _selectedRenderMode = _request.useMobileLayout
          ? WebRenderMode.mobile
          : WebRenderMode.desktop;
      _effectiveRenderMode = _selectedRenderMode;
      _renderModeResolved = true;
      _renderModeResolutionStarted = true;
    } else if (_request.isMobileApplication) {
      _effectiveRenderMode = WebRenderMode.mobile;
      _renderModeResolved = true;
      _renderModeResolutionStarted = true;
    }
    _preparation = _prepareRequest(widget.requestPreparation);
  }

  @override
  void didUpdateWidget(AuthenticatedWebPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showPaneChrome != widget.showPaneChrome &&
        (Platform.isAndroid || Platform.isIOS)) {
      _webSampling.reset();
      final web = _controller;
      if (web != null && widget.showPaneChrome) {
        _sampleWebContent(web);
      }
    }
  }

  WebViewEnvironment? _accountEnvironment;
  final _webPresentation = MobileWebPresentation();
  bool _stoppedBeforeCreation = false;
  bool get _standaloneAndroidPage =>
      Platform.isAndroid &&
      widget.popupWindowId == null &&
      widget.retainedNativeView == null;

  Future<void> _prepareRequest([Future<WebPageRequest>? pending]) async {
    final revision = _navigationRevision;
    final provider = _standaloneAndroidPage
        ? AuthenticatedWebPage.prepareAndroidProvider()
        : null;
    bool current() =>
        mounted &&
        (provider == null ||
            (!_stoppedBeforeCreation && revision == _navigationRevision));
    if (pending != null) {
      final request = await pending;
      if (!current()) return;
      setState(() {
        _resolvedRequest = request;
        _currentUrl = request.initialUrl;
        _navigationTarget = WebUri(request.initialUrl);
        if (request.isMobileApplication && !Platform.isWindows) {
          _effectiveRenderMode = WebRenderMode.mobile;
          _renderModeResolved = true;
          _renderModeResolutionStarted = true;
        }
      });
    }
    _accountEnvironment = await WebViewRuntime.forAccount(_request.studentId);
    final needsSession = !_request.usesBrowserAcademicSession &&
        _request.authorizationHosts?.isEmpty != true;
    if (provider != null) {
      // CookieManager and WebView share the same process-wide provider lock.
      await provider;
      return _webPresentation.prepareForDisplay(
        current: current,
        prepareSession: needsSession
            ? () => widget.sessionBridge.prepare(_request)
            : null,
      );
    }
    if (!current()) return;
    if (Platform.isWindows) {
      await WebViewRuntime.selectHistoryProfile(_request.studentId);
    }
    if (Platform.isWindows &&
        WebPageRequest.isBrowserStart(_request.initialUrl)) {
      _browserStartScript = await widget.browserShortcuts?.startPageScript();
    } else if (needsSession) {
      await widget.sessionBridge.prepare(_request);
    }
  }

  @override
  void dispose() {
    _webPresentation.dispose();
    if (Platform.isAndroid || Platform.isIOS) _webSampling.reset();
    _commitCheck?.cancel();
    _webFrame.value?.dispose();
    _loadProgress.dispose();
    _webFrame.dispose();
    _discardExitCapture();
    _exitFrame.value?.dispose();
    _exitFrame.dispose();
    _menuContrast.dispose();
    _navigationErrorTimer?.cancel();
    widget.localControls?.detach(this);
    _clearDockTarget();
    _renderModeTimer?.cancel();
    _tabDragMonitor?.cancel();
    for (final subscription in _windowsSubscriptions) {
      unawaited(subscription.cancel());
    }
    final windowsController = _windowsController;
    if (windowsController != null) unawaited(windowsController.dispose());
    super.dispose();
  }

  Future<void> _initializeWindowsWebView() async {
    final controller = windows_webview.WebviewController();
    await controller.initialize();
    await controller.setBackgroundColor(EcjtuColors.pageFor(context));
    await controller.setPopupWindowPolicy(
      windows_webview.WebviewPopupWindowPolicy.sameWindow,
    );
    final userAgent = _request.userAgent?.trim() ?? '';
    if (userAgent.isNotEmpty) await controller.setUserAgent(userAgent);
    for (final source in _initialScriptSources(_request)) {
      await controller.addScriptToExecuteOnDocumentCreated(source);
    }
    _windowsSubscriptions.add(
      controller.url.listen((url) {
        _windowsUrl = url;
        if (mounted && url.isNotEmpty && url != _currentUrl) {
          setState(() => _currentUrl = url);
        }
        final parsed = Uri.tryParse(url);
        if (parsed != null) unawaited(_recoverNavigation(parsed));
      }),
    );
    _windowsSubscriptions.add(
      controller.historyChanged.listen((history) {
        if (!mounted) return;
        setState(() {
          _canGoBack = history.canGoBack;
          _canGoForward = history.canGoForward;
        });
      }),
    );
    _windowsSubscriptions.add(controller.title.listen(_updateDocumentTitle));
    _windowsSubscriptions.add(
      controller.loadingState.listen((state) {
        if (!mounted) return;
        setState(() {
          _progress = state == windows_webview.LoadingState.loading ? 20 : 100;
          _pageLoading = state == windows_webview.LoadingState.loading;
          _pageLoaded =
              state == windows_webview.LoadingState.navigationCompleted;
        });
      }),
    );
    _windowsSubscriptions.add(
      controller.onLoadError.listen((error) {
        if (!mounted) return;
        setState(() => _loadError = error.name);
      }),
    );
    _windowsController = controller;
    await controller.loadUrl(_request.initialUrl);
  }

  @override
  Widget build(BuildContext context) => EcjtuSwipeBack(
    onBack: _mobileSystemBack,
    onBackGestureStart: () => unawaited(_endMobileEditing()),
    usePaneMotion: !_canGoBack,
    useParentMotion: false,
    child: _buildPage(context),
  );

  void _clearDockTarget() {
    if (_publishedDockTarget == null) return;
    _publishedDockTarget = null;
    unawaited(
      const MethodChannel('com.pichillilorenzo/flutter_inappbrowser')
          .invokeMethod<void>('setDockTarget', {'owner': _dockTargetOwner})
          .catchError((Object _) {}),
    );
  }

  Widget _buildPage(BuildContext context) {
    if (!Platform.isAndroid && !Platform.isIOS && widget.embeddedPane) {
      final active =
          widget.tabId == null || widget.tabId == widget.activePaneTabId;
      if (Platform.isWindows && active && widget.showPaneChrome) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              !widget.showPaneChrome ||
              widget.tabId != null && widget.tabId != widget.activePaneTabId)
            return;
          final box =
              _tabRowKey.currentContext?.findRenderObject() as RenderBox?;
          if (box == null || !box.hasSize) return;
          final bounds = box.localToGlobal(Offset.zero) & box.size;
          if (_publishedDockTarget == bounds) return;
          _publishedDockTarget = bounds;
          unawaited(
            const MethodChannel('com.pichillilorenzo/flutter_inappbrowser')
                .invokeMethod<void>('setDockTarget', {
                  'owner': _dockTargetOwner,
                  'left': bounds.left,
                  'top': bounds.top,
                  'right': bounds.right,
                  'bottom': bounds.bottom,
                })
                .catchError((Object _) {}),
          );
        });
      } else {
        _clearDockTarget();
      }
      final titleInset = Platform.isWindows
          ? 0.0
          : MediaQuery.paddingOf(context).top;
      return Material(
        color: Colors.transparent,
        child: Padding(
          padding: EdgeInsets.only(top: titleInset),
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: ColoredBox(
              color: EcjtuColors.pageFor(context),
              child: Column(
                children: [
                  if (widget.showPaneChrome)
                    _paneTitleBar()
                  else
                    SizedBox(height: widget.embeddedChromeHeight ?? 80),
                  Expanded(child: _preparedWebView()),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (Platform.isAndroid || Platform.isIOS) {
      final page = _mobileWebPage();
      return Builder(
        builder: (context) {
          _observeWebGeometry(context);
          return page;
        },
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = EcjtuMetrics.columnFor(
          Size(constraints.maxWidth, constraints.maxHeight),
        );
        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                metrics.horizontalPadding,
                metrics.topPadding,
                metrics.horizontalPadding,
                14,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SmartWorkPageHeader(
                  title: _documentTitle ?? _request.title,
                  backTitle: _request.backTitle,
                  onBack: _handleBack,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  metrics.horizontalPadding,
                  0,
                  metrics.horizontalPadding,
                  metrics.bottomPadding,
                ),
                child: _preparedWebView(),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _paneTitleBar() => BrowserChrome(
    key: widget.paneChromeKey,
    tabs: widget.paneTabs.isEmpty
        ? [
            WebPaneTabInfo(
              id: widget.activePaneTabId ?? 0,
              title: _documentTitle ?? _request.title,
              initialUrl: _request.initialUrl,
            ),
          ]
        : widget.paneTabs,
    activeTabId: widget.activePaneTabId,
    url: _currentUrl,
    loading:
        _progress < 100 &&
        _loadError == null &&
        !WebPageRequest.isBrowserStart(_currentUrl) &&
        WebPageRequest.browserLibraryTitle(_currentUrl) == null,
    tabTopInset: Platform.isWindows ? 3 : 0,
    canGoBack: _canGoBack,
    canGoForward: _canGoForward,
    onBack: _goBack,
    onForward: _goForward,
    onReload: _reload,
    onStop: _stopLoading,
    onTabSelected: (id) => widget.onPaneTabSelected?.call(id),
    onTabClosed: (id) => widget.onPaneTabClosed?.call(id),
    onNewTab: widget.onPaneTabOpened == null
        ? null
        : () => widget.onPaneTabOpened?.call(
            WebPageRequest.browserStart(
              _request.studentId,
              dark: Theme.of(context).brightness == Brightness.dark,
            ),
          ),
    onOpenHistory: widget.onPaneTabOpened == null
        ? null
        : () => unawaited(_handleMenuAction(BrowserMenuAction.history)),
    onNavigate: (url) => unawaited(_navigateAddress(url)),
    autofocusAddress: widget.focusAddressOnStart,
    onAddressAutofocused: widget.onAddressAutofocused,
    onTabReordered: widget.onPaneTabReordered,
    onTabMenuBoundsChanged: _updateBrowserMenuBounds,
    onTabMenuVisibilityChanged: _updateBrowserMenuVisibility,
    onAddressSuggestionsBounds: (bounds) async {
      if (!mounted) return;
      _updateBrowserMenuVisibility(bounds != null);
      await _updateBrowserMenuBounds(bounds, waitForPaint: false);
    },
    readTabMenuBackdrop: Platform.isWindows ? _pageMenu.readBackdrop : null,
    pageMenuController: Platform.isWindows ? _pageMenu : null,
    toolbarMenuChannel: Platform.isWindows ? _browserChannel : null,
    menuBuilder: (context, ink) => _moreMenuButton(ink),
    tabWrapper: _draggableTab,
    tabRowKey: _tabRowKey,
    height: widget.embeddedChromeHeight ?? 80,
    windowControls: widget.windowControls,
  );

  Widget _draggableTab(WebPaneTabInfo tab, Widget tabVisual) {
    return Listener(
      onPointerDown: (event) => _tabDragGrip = event.localPosition,
      child: Draggable<int>(
        data: tab.id,
        allowedButtonsFilter: (buttons) => buttons == kPrimaryMouseButton,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        maxSimultaneousDrags: _detachingTabIds.contains(tab.id) ? 0 : 1,
        feedback: const SizedBox.shrink(),
        childWhenDragging: Opacity(opacity: 0.35, child: tabVisual),
        onDragStarted: () {
          if (_detachingTabIds.contains(tab.id)) return;
          _watchTabDragRelease(tab);
        },
        onDragUpdate: (details) {
          _finishTabDrag(tab, details.globalPosition);
        },
        onDragEnd: (details) {
          if (details.wasAccepted) {
            _tabDragMonitor?.cancel();
            _tabDragMonitor = null;
            return;
          }
          unawaited(_finishTabDragAtCursor(tab, details.offset));
        },
        onDraggableCanceled: (_, __) {
          // The Flutter drag recognizer can cancel as soon as the pointer
          // leaves the host window. Keep the screen-space monitor alive until
          // mouse-up so the tab can be handed to a detached browser window.
        },
        child: tabVisual,
      ),
    );
  }

  Widget _moreMenuButton(Color color) =>
      BrowserActionMenu(
        detached: false,
        color: color,
        hasPage:
            !WebPageRequest.isBrowserStart(_currentUrl) &&
            WebPageRequest.browserLibraryTitle(_currentUrl) == null &&
            (_currentUrl.startsWith('http://') ||
                _currentUrl.startsWith('https://')),
        transferAvailable: widget.onPaneTabDetached != null,
        canNewTab: widget.onPaneTabOpened != null,
        canNewWindow: widget.onPaneNewWindow != null,
        onOverlayBoundsChanged: _updateBrowserMenuBounds,
        onVisibilityChanged: _updateBrowserMenuVisibility,
        pageMenuController: Platform.isWindows && widget.embeddedPane
            ? _pageMenu
            : null,
        toolbarMenuChannel: Platform.isWindows && widget.embeddedPane
            ? _browserChannel
            : null,
        openRecentHistory: widget.onPaneTabOpened == null
            ? null
            : (url) => widget.onPaneTabOpened!(
                WebPageRequest.browserNavigation(url, _request.studentId),
              ),
        onSelected: (action) => unawaited(_handleMenuAction(action)),
      );

  Future<void> _updateBrowserMenuBounds(
    Rect? bounds, {
    bool waitForPaint = true,
  }) async {
    final platform = _controller?.platform;
    if (waitForPaint &&
        bounds != null &&
        platform is WindowsInAppWebViewController) {
      await WindowsWebPane.waitForPanePresent();
      if (!mounted || !_browserMenuOpen) return;
    }
    if (platform is WindowsInAppWebViewController &&
        await platform.setBrowserMenuOcclusion(
          bounds,
          rounded: bounds != _capturedBrowserMenuBounds,
        ))
      return;
    if (mounted && _browserMenuBounds != bounds) {
      setState(() => _browserMenuBounds = bounds);
      if (Platform.isWindows) await WidgetsBinding.instance.endOfFrame;
    }
  }

  void _updateBrowserMenuVisibility(bool visible) {
    if (mounted && _browserMenuOpen != visible) {
      setState(() => _browserMenuOpen = visible);
    }
  }

  bool? _greenAccent;
  bool _paneMoving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!Platform.isAndroid && !Platform.isIOS) return;
    final green = EcjtuGlass.of(context).green;
    if (green == _greenAccent) return;
    _greenAccent = green;
    final controller = _controller;
    if (controller != null) {
      unawaited(_updateCampusAccent(controller));
      _sampleWebContent(controller);
    }
  }

  void _observeWebGeometry(BuildContext context) {
    _paneMoving = BackdropSampling.pausedOf(context);
    if (_standaloneAndroidPage && !_webViewInstantiated) {
      _webPresentation.observe(context, paused: _paneMoving);
    }
    final geometry = (
      size: MediaQuery.sizeOf(context),
      padding: MediaQuery.paddingOf(context),
      visible: MediaQuery.viewInsetsOf(context).bottom == 0 &&
          TickerMode.of(context) && !_paneMoving,
    );
    if (_webGeometry != geometry) {
      _webSampling.reset();
      _webGeometry = geometry;
      final web = _controller;
      if (geometry.visible && web != null) _sampleWebContent(web);
    }
  }

  Future<void> _updateCampusAccent(InAppWebViewController controller) async {
    try {
      await controller.evaluateJavascript(
        source: WebPageScripts.campusAccent(_greenAccent == true),
      );
    } on PlatformException {
      // Navigation can detach the document before the update arrives.
    }
  }

  final _mobileMenu = GlassPopoverController();
  final _menuContrast = ValueNotifier<MobileWebContrast?>(null);
  final _webFrame = ValueNotifier<ui.Image?>(null);
  final _exitFrame = ValueNotifier<ui.Image?>(null);
  late final _webSampling = MobileWebSampling(_readWebContent);
  ({Size size, EdgeInsets padding, bool visible})? _webGeometry;
  bool _documentReadyForSampling = false;
  Timer? _commitCheck;

  bool get _usesWebRaster =>
      Platform.isAndroid && MobileBrowserFrame.usesRetainedMenu;

  bool get _canSample =>
      mounted &&
      _usesWebRaster &&
      _documentReadyForSampling &&
      !_replacingNavigation &&
      _loadError == null &&
      widget.showPaneChrome &&
      _webGeometry?.visible == true;

  void _clearWebDocument({bool sameDocument = false}) {
    _discardExitCapture();
    _webSampling.reset();
    if (!sameDocument) {
      _documentReadyForSampling = false;
    }
    final previous = _webFrame.value;
    _webFrame.value = null;
    _menuContrast.value = null;
    previous?.dispose();
  }

  void _sampleWebContent(
    InAppWebViewController controller, {
    bool documentReady = false,
  }) {
    if (!mounted || !_ownsController(controller)) return;
    if (documentReady) _documentReadyForSampling = true;
    if (!_canSample) return;
    if (documentReady || _webFrame.value != null) {
      _webSampling.afterScroll();
    } else {
      _webSampling.request();
    }
  }

  Future<void> _readWebContent(bool Function() generationIsCurrent) async {
    final controller = _controller;
    if (controller == null || !_canSample) return;
    final revision = _navigationRevision;
    bool current() =>
        generationIsCurrent() &&
        _canSample &&
        _ownsController(controller) &&
        revision == _navigationRevision;

    MobileWebPixels? pixels;
    final platform = controller.platform;
    if (Platform.isAndroid && platform is android.AndroidInAppWebViewController) {
      try {
        final raw = await platform.captureViewportPixels(
          maxWidth: 180,
          // Two rows, padding, anchor gap and the lens sampling margin.
          sourceHeight: ((2 * MobileBrowserFrame.menuRowHeight(context) + 52) *
                  MediaQuery.devicePixelRatioOf(context)).ceil(),
        );
        if (!current()) return;
        pixels = MobileWebPixels.fromMap(raw);
      } on PlatformException {
        if (!current()) return;
      }
    }

    if (pixels == null) return;
    final sample = await resolveMobileWebSample(pixels, () async {
      try {
        return await controller.evaluateJavascript(source: mobileWebEdgeColors);
      } on PlatformException {
        return null;
      }
    }, backdropOnly: true);
    if (!current() || sample.pixels == null) return;
    try {
      final frame = await pixels.toImage();
      if (!current()) {
        frame.dispose();
        return;
      }
      final previous = _webFrame.value;
      _menuContrast.value = pixels.menuContrast;
      _webFrame.value = frame;
      previous?.dispose();
    } on Exception {
      // Retain the last valid backdrop until the next sample.
    }
  }

  ({Future<ui.Image?> pixels, bool Function() current})? _pendingExit;
  Timer? _exitExpiry;

  void _discardExitCapture() {
    final pending = _pendingExit;
    if (pending == null) return;
    _pendingExit = null;
    _exitExpiry?.cancel();
    _exitExpiry = null;
    unawaited(pending.pixels.then<void>((image) => image?.dispose()));
  }

  // A pointer can leave the button or be held while the page is changing.
  // Keep a single, short-lived readback and leave the live view interactive.
  void _startExitCapture() {
    if (_pendingExit != null || _exitFrame.value != null) return;
    final platform = _controller?.platform;
    if (!_standaloneAndroidPage || !_canSample || !_hasLoadedDocument ||
        !android.AndroidInAppWebViewController.supportsDirectComposition ||
        platform is! android.AndroidInAppWebViewController ||
        MediaQuery.disableAnimationsOf(context) || _mobileMenu.isOpen ||
        View.of(context).viewInsets.bottom != 0) return;
    final revision = _navigationRevision;
    final geometry = _webGeometry;
    bool current() => _canSample && !_mobileMenu.isOpen &&
        revision == _navigationRevision && geometry == _webGeometry &&
        identical(platform, _controller?.platform) &&
        View.of(context).viewInsets.bottom == 0;
    late final Future<ui.Image?> future;
    Future<ui.Image?> capture() async {
      try {
        final raw = await platform.captureViewportPixels(maxWidth: 720, presented: true);
        if (_pendingExit?.pixels != future || !current()) return null;
        final pixels = MobileWebPixels.fromMap(raw);
        if (pixels == null || !pixels.hasVisibleColor) return null;
        return await pixels.toImage();
      } on Exception {
        // A detached or secure surface can still exit with its live view.
        return null;
      }
    }

    future = capture();
    _pendingExit = (pixels: future, current: current);
    _exitExpiry = Timer(const Duration(milliseconds: 160), _discardExitCapture);
  }

  Future<void> _prepareExitFrame() async {
    if (_pendingExit?.current() == false) _discardExitCapture();
    final pending = _pendingExit;
    if (pending == null) return;
    _exitExpiry?.cancel();
    _exitExpiry = null;
    final image = await pending.pixels.timeout(
      const Duration(milliseconds: 16),
      onTimeout: () {
        _discardExitCapture();
        return null;
      },
    );
    if (_pendingExit != pending) return;
    _pendingExit = null;
    if (image == null) return;
    if (!pending.current() || !_backingOut) {
      image.dispose();
      return;
    }
    _exitFrame.value = image;
  }

  Widget _mobileViewport() {
    final view = _preparedWebView();
    if (!Platform.isAndroid) return view;
    return ValueListenableBuilder<ui.Image?>(
      valueListenable: _exitFrame,
      child: view,
      builder: (_, image, child) => Stack(
        fit: StackFit.expand,
        children: [
          Offstage(offstage: image != null, child: child),
          if (image != null)
            RawImage(image: image, fit: BoxFit.fill, filterQuality: FilterQuality.low),
        ],
      ),
    );
  }

  Widget _mobileWebPage() {
    final canShare = !WebPageRequest.isBrowserStart(_currentUrl) &&
        WebPageRequest.browserLibraryTitle(_currentUrl) == null &&
        (_currentUrl.startsWith('http://') || _currentUrl.startsWith('https://'));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !widget.showPaneChrome) return;
        unawaited(_mobileSystemBack());
      },
      child: MobileBrowserFrame(
        menuController: _mobileMenu,
        onMenuPress: () {
          if (_canSample && !_mobileMenu.isOpen) {
            _webSampling.beforeMenu(hasFrame: _webFrame.value != null);
          }
        },
        liveProgress: _loadProgress,
        menuContrast: _menuContrast,
        webFrame: Platform.isAndroid ? _webFrame : null,
        onShare: canShare ? () => unawaited(_sharePage()) : null,
        title: _documentTitle ?? _request.title,
        address: _currentUrl,
        onClosePress: Platform.isAndroid ? _startExitCapture : null,
        onCloseCancel: _discardExitCapture,
        onClose: () => unawaited(_handleBack(closeGroup: true)),
        onPrevious: _canGoBack ? () => unawaited(_goBack()) : null,
        onNext: _canGoForward ? () => unawaited(_goForward()) : null,
        onChat: widget.onMobileChat,
        onStop: _pageLoading && _loadError == null && !_preparationFailed ? _stopLoading : null,
        onReload: _reload,
        onCopy: canShare ? () => unawaited(_handleMenuAction(BrowserMenuAction.copyLink)) : null,
        onExternal: canShare ? () => unawaited(_handleMenuAction(BrowserMenuAction.openExternal)) : null,
        child: _mobileViewport(),
      ),
    );
  }

  Future<void> _mobileSystemBack() async {
    if (_mobileMenu.isOpen) {
      _mobileMenu.close();
      return;
    }
    await _handleBack(historyFirst: true);
  }

  Future<void> _sharePage() async {
    final uri = Uri.tryParse(_currentUrl);
    if (uri == null || uri.userInfo.isNotEmpty ||
        !const {'https','http'}.contains(uri.scheme) ||
        BrowserShortcuts.isAuthorizationPage(uri)) return;
    final channel = MethodChannel(Platform.isIOS ? 'ecjtu/ios_platform' : 'ecjtu/android_files');
    await channel.invokeMethod<void>('sharePage', uri.toString());
  }

  Future<void> _handleMenuAction(BrowserMenuAction action) async {
    if (action == BrowserMenuAction.settings) {
      widget.onPaneTabOpened?.call(WebPageRequest.browserNavigation(
        WebPageRequest.browserSettingsUrl(
          dark: Theme.of(context).brightness == Brightness.dark,
        ),
        _request.studentId,
      ));
      return;
    }
    if (action == BrowserMenuAction.history ||
        action == BrowserMenuAction.downloads) {
      final downloads = action == BrowserMenuAction.downloads;
      widget.onPaneTabOpened?.call(
        WebPageRequest.browserNavigation(
          WebPageRequest.browserLibraryUrl(
            downloads: downloads,
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
          _request.studentId,
        ),
      );
      return;
    }
    final uri = await _currentUri();
    switch (action) {
      case BrowserMenuAction.copyLink:
        await Clipboard.setData(ClipboardData(text: uri.toString()));
        return;
      case BrowserMenuAction.newTab:
        widget.onPaneTabOpened?.call(
          WebPageRequest.browserStart(
            _request.studentId,
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
        );
        return;
      case BrowserMenuAction.newWindow:
        widget.onPaneNewWindow?.call(_request.redirectedTo(uri));
        return;
      case BrowserMenuAction.openExternal:
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      case BrowserMenuAction.transfer:
        await _detachCurrentTab();
        return;
      case BrowserMenuAction.newEmptyWindow:
      case BrowserMenuAction.newIncognitoWindow:
      case BrowserMenuAction.history:
      case BrowserMenuAction.downloads:
      case BrowserMenuAction.extensions:
      case BrowserMenuAction.settings:
        return;
    }
  }

  Future<void> _navigateAddress(Uri url) async {
    final controller = _controller;
    if (controller == null) return;
    await _navigateBrowserRequest(
      controller,
      WebPageRequest.browserNavigation(url, _request.studentId),
    );
  }

  Future<void> _openBrowserShortcut(
    String launch,
    InAppWebViewController controller,
  ) async {
    final shortcuts = widget.browserShortcuts;
    final resolver = widget.resolveBrowserShortcut;
    if (_openingBrowserShortcut || shortcuts == null || resolver == null)
      return;
    _openingBrowserShortcut = true;
    var navigating = false;
    try {
      final request = await shortcuts.resolveFromStart(
        launch,
        () =>
            mounted &&
            _ownsController(controller) &&
            WebPageRequest.isBrowserStart(_currentUrl),
        resolver,
      );
      if (request != null && mounted && _ownsController(controller)) {
        navigating = await _navigateBrowserRequest(controller, request);
      }
    } on PlatformException {
      // The tab can close before authorization returns.
    } finally {
      _openingBrowserShortcut = false;
      if (!navigating &&
          mounted &&
          _ownsController(controller) &&
          WebPageRequest.isBrowserStart(_currentUrl)) {
        unawaited(
          controller
              .evaluateJavascript(
                source: 'window.ecjtuFinishBrowserShortcut?.()',
              )
              .then<void>((_) {})
              .catchError((Object _) {}),
        );
      }
    }
  }

  Future<bool> _navigateBrowserRequest(
    InAppWebViewController controller,
    WebPageRequest request, {
    Future<bool> Function()? guard,
  }) async {
    final target = WebUri(request.initialUrl, forceToStringRawValue: true);
    Future<bool> current() async =>
        mounted && _ownsController(controller) && (guard == null || await guard());
    try {
      if (guard != null && !await current()) return false;
      if (!request.usesBrowserAcademicSession &&
          request.authorizationHosts?.isEmpty != true) {
        await widget.sessionBridge.prepare(request);
        if (!await current()) return false;
      }
      await controller.removeAllUserScripts();
      if (!await current()) return false;
      final scripts = _initialUserScripts(request);
      if (scripts != null)
        await controller.addUserScripts(userScripts: scripts);
      if (!await current()) return false;
      _resolvedRequest = request;
      final headers = BrowserPageConfiguration.navigationHeaders(
        request,
        windows: Platform.isWindows,
      );
      setState(() => _beginRetry(target));
      await controller.loadUrl(
        urlRequest: URLRequest(
          url: target,
          headers: headers.isEmpty ? null : headers,
        ),
      );
      return true;
    } on PlatformException {
      if (mounted && _ownsController(controller)) {
        _showLoadFailure('网页加载失败', WebResourceRequest(url: target));
      }
      return false;
    }
  }

  Future<Uri> _currentUri() async {
    final url = _windowsController == null ? await _controller?.getUrl() : null;
    final current = Uri.tryParse(
      _windowsController == null
          ? url?.toString() ?? _currentUrl
          : _windowsUrl.isEmpty
          ? _currentUrl
          : _windowsUrl,
    );
    return tabTransferUri(current, Uri.parse(_request.initialUrl));
  }

  Future<bool> _travelHistory(InAppWebViewController controller, int direction) async {
    final revision = _navigationRevision;
    bool current() => mounted && _ownsController(controller) &&
        revision == _navigationRevision;
    if (Platform.isAndroid) {
      final history = await controller.getCopyBackForwardList();
      if (!current()) return true;
      final items = history?.list;
      final index = history?.currentIndex;
      if (items != null && index != null && index >= 0 && index < items.length) {
        var target = index + direction;
        if (target < 0 || target >= items.length) return false;
        final here = items[index];
        // Some routers push identical guard entries on each popstate.
        // Keep the fragment and query when comparing real destinations.
        while (target + direction >= 0 && target + direction < items.length &&
            here.url != null && here.url == items[target].url &&
            here.title == items[target].title) {
          target += direction;
        }
        await controller.goBackOrForward(steps: target - index);
        if (current()) unawaited(_updateHistoryState());
        return true;
      }
    }
    final possible = direction < 0
        ? await controller.canGoBack() : await controller.canGoForward();
    if (!current()) return true;
    if (!possible) return false;
    if (direction < 0) {
      await controller.goBack();
    } else {
      await controller.goForward();
    }
    return true;
  }

  Future<void> _goBack() async {
    final windowsController = _windowsController;
    if (windowsController != null && _canGoBack) {
      await windowsController.goBack();
      return;
    }
    final controller = _controller;
    if (controller != null && await _travelHistory(controller, -1)) return;
    final previous = _transferredBackUrl;
    if (controller == null || previous == null) {
      widget.onBackToOpener?.call();
      return;
    }
    _transferredForwardUrl = Uri.tryParse(_currentUrl);
    _transferredBackUrl = null;
    await controller.evaluateJavascript(
      source: 'window.location.replace(${jsonEncode(previous.toString())})',
    );
    await _updateHistoryState();
  }

  Future<void> _detachCurrentTab({Offset? dropPosition}) async {
    final id = widget.activePaneTabId;
    final detach = widget.onPaneTabDetached;
    if (id == null || detach == null) return;
    final target = await _currentUri();
    await _captureSession();
    await detach(id, target, WebRenderMode.desktop, dropPosition);
  }

  void _watchTabDragRelease(WebPaneTabInfo tab) {
    _tabDragMonitor?.cancel();
    if (!Platform.isWindows) return;
    _tabDragMonitor = Timer.periodic(const Duration(milliseconds: 30), (
      _,
    ) async {
      if (!mounted || _tabDragPollPending) return;
      _tabDragPollPending = true;
      try {
        final cursor = await WindowsWebPane.cursorPosition();
        if (cursor == null) return;
        if (cursor.leftButtonDown) {
          final local = cursor.clientPosition;
          if (mounted && local != null) {
            _finishTabDrag(tab, local, screenEnd: cursor.position);
            if (_detachingTabIds.contains(tab.id)) {
              _tabDragMonitor?.cancel();
              _tabDragMonitor = null;
            }
          }
          return;
        }
        _tabDragMonitor?.cancel();
        _tabDragMonitor = null;
        final local = cursor.clientPosition;
        if (!mounted || local == null) return;
        _finishTabDrag(tab, local, screenEnd: cursor.position);
      } finally {
        _tabDragPollPending = false;
      }
    });
  }

  Future<void> _finishTabDragAtCursor(
    WebPaneTabInfo tab,
    Offset fallback,
  ) async {
    if (Platform.isWindows) {
      final cursor = await WindowsWebPane.cursorPosition();
      if (mounted && cursor?.clientPosition != null) {
        _tabDragMonitor?.cancel();
        _tabDragMonitor = null;
        _finishTabDrag(
          tab,
          cursor!.clientPosition!,
          screenEnd: cursor.position,
        );
        return;
      }
    }
    _tabDragMonitor?.cancel();
    _tabDragMonitor = null;
    if (mounted) _finishTabDrag(tab, fallback);
  }

  void _finishTabDrag(WebPaneTabInfo tab, Offset end, {Offset? screenEnd}) {
    if (_detachingTabIds.contains(tab.id) ||
        !widget.paneTabs.any((candidate) => candidate.id == tab.id)) {
      return;
    }
    final box = _tabRowKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final origin = box.localToGlobal(Offset.zero);
    final bounds = origin & box.size;
    if (tabHasLeftTitleRow(end, bounds)) {
      final detach = widget.onPaneTabDetached;
      if (detach == null) return;
      final active = tab.id == widget.activePaneTabId;
      _detachingTabIds.add(tab.id);
      _tabDragMonitor?.cancel();
      _tabDragMonitor = null;
      unawaited(() async {
        try {
          final target = tabTransferUri(
            active ? Uri.tryParse(_currentUrl) : null,
            Uri.parse(tab.initialUrl),
          );
          await detach.call(
            tab.id,
            target,
            WebRenderMode.desktop,
            screenEnd ?? end,
            dragGrip: _tabDragGrip,
          );
        } catch (_) {
        } finally {
          _detachingTabIds.remove(tab.id);
        }
      }());
    }
  }

  int _historyRead = 0;

  Future<void> _updateHistoryState() async {
    final controller = _controller;
    if (controller == null) return;
    final read = ++_historyRead;
    final (back, forward) = await (controller.canGoBack(), controller.canGoForward()).wait;
    if (read != _historyRead || !mounted || !_ownsController(controller)) return;
    final canGoBack =
        back || _transferredBackUrl != null || widget.onBackToOpener != null;
    final canGoForward = forward || _transferredForwardUrl != null;
    if ((Platform.isAndroid || Platform.isIOS) &&
        canGoBack == _canGoBack && canGoForward == _canGoForward) {
      return;
    }
    setState(() {
      _canGoBack = canGoBack;
      _canGoForward = canGoForward;
    });
  }

  Widget _preparedWebView() {
    return FutureBuilder<void>(
      future: _preparation,
      builder: (context, snapshot) {
        if (_stoppedBeforeCreation) {
          return ColoredBox(color: EcjtuColors.pageFor(context));
        }
        _preparationFailed = snapshot.hasError;
        if (snapshot.hasError && widget.onInitialFrameReady != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _preparationFailed)
              widget.onInitialFrameReady?.call();
          });
        }
        if (snapshot.connectionState != ConnectionState.done ||
            (widget.deferInitialWebView &&
                !_webViewInstantiated &&
                !snapshot.hasError)) {
          return ColoredBox(color: EcjtuColors.pageFor(context));
        }
        if (snapshot.hasError) {
          return _errorPanel(_displayError(snapshot.error!));
        }
        _webViewInstantiated = true;
        return _webViewPanel();
      },
    );
  }

  Widget _webViewPanel() {
    final windowsController = _windowsController;
    if (Platform.isWindows && windowsController != null) {
      return ColoredBox(
        color: EcjtuColors.pageFor(context),
        child: Stack(
          children: [
            Positioned.fill(child: windows_webview.Webview(windowsController)),
            if (!widget.embeddedPane && _progress < 100)
              const Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (_loadError != null)
              Positioned.fill(child: _errorPanel(_loadError!)),
          ],
        ),
      );
    }
    if (Platform.isAndroid || Platform.isIOS) {
      return _webViewLayers(
        MobileWebViewHost(
          identity: (
            _preparation,
            _request,
            _request.initialUrl,
            widget.popupWindowId,
            widget.retainedNativeView,
            widget.onPanePopup != null,
            widget.onPaneIconChanged != null,
          ),
          create: _createWebView,
          deferOnExit: Platform.isAndroid && widget.popupWindowId == null &&
              widget.showPaneChrome,
        ),
      );
    }
    return _webViewLayers(_createWebView());
  }

  InAppWebView _createWebView() {
    final mobileViewport =
        Platform.isAndroid ||
        Platform.isIOS ||
        (widget.embeddedPane && _effectiveRenderMode == WebRenderMode.mobile);
    final settings = BrowserPageConfiguration.settings(
      _request,
      windows: Platform.isWindows,
      mobileViewport: mobileViewport,
    );
    if (_standaloneAndroidPage &&
        _usesWebRaster &&
        android.AndroidInAppWebViewController.supportsDirectComposition) {
      settings.useHybridComposition = true;
      settings.hardwareAcceleration = false;
    }
    final requestHeaders = BrowserPageConfiguration.navigationHeaders(
      _request,
      windows: Platform.isWindows,
    );
    if (Platform.isAndroid && widget.onPanePopup != null) {
      settings.supportMultipleWindows = true;
    }
    final headers = requestHeaders.isEmpty ? null : requestHeaders;
    final entry = WebUri(_request.initialUrl, forceToStringRawValue: true);
    final nativeEntry = _standaloneAndroidPage &&
        _request.authorizationHosts?.isEmpty == true &&
        !_request.isMobileApplication &&
        !_request.useMobilePortalContainer &&
        headers == null &&
        const {'http', 'https'}.contains(entry.scheme) &&
        entry.userInfo.isEmpty &&
        !_isCasCallback(entry) &&
        !WebPageRequest.isBrowserStart(entry.toString()) &&
        WebPageRequest.browserLibraryTitle(entry.toString()) == null;
    // Android's override callback cancels even allowed redirects and replays
    // them with loadUrl. Keep the first redirect chain in Chromium.
    final preserveChain = _standaloneAndroidPage &&
        (_request.isMobileApplication || nativeEntry) &&
        !_request.enablePhysicalExperimentRecovery &&
        !_request.enableSmartWorkRecovery &&
        !_request.openChaoxingLearningSpace;
    var followingEntry = nativeEntry;
    Future<void> restoreInterception(InAppWebViewController controller) async {
      if (!followingEntry || !mounted || !_ownsController(controller)) return;
      followingEntry = false;
      try {
        await controller.setSettings(settings: settings);
      } on PlatformException {
        if (mounted && _ownsController(controller)) followingEntry = true;
      }
    }

    bool matchesRequest(WebResourceRequest request) {
      if (_matchesNavigation(request.url)) return true;
      if (!(followingEntry || preserveChain) || !_pageLoading || request.isForMainFrame != true ||
          request.isRedirect != true) return false;
      _navigationTarget = request.url;
      return true;
    }

    Future<void> startEntry(InAppWebViewController controller) async {
      if (!mounted || !_pageLoading || !_ownsController(controller)) return;
      final revision = _navigationRevision;
      _navigationTarget = entry;
      try {
        await controller.loadUrl(urlRequest: URLRequest(url: entry));
      } on PlatformException {
        if (mounted && _ownsController(controller) &&
            revision == _navigationRevision && _loadError == null) {
          _showLoadFailure(
            '暂时无法打开页面，请稍后重试',
            WebResourceRequest(url: entry, method: 'GET', isForMainFrame: true),
          );
        }
      }
    }

    final webView = InAppWebView(
      key: ValueKey<String>(_request.initialUrl),
      keepAlive: widget.retainedNativeView,
      webViewEnvironment: _accountEnvironment,
      windowId: widget.popupWindowId,
      initialUrlRequest: widget.popupWindowId == null && !nativeEntry
          ? URLRequest(
              url: entry,
              headers: headers,
            )
          : null,
      initialSettings: nativeEntry
          ? (settings.copy()..useShouldOverrideUrlLoading = false)
          : settings,
      onLoadResource: settings.useOnLoadResource == true
          ? (controller, resource) {
              if (!mounted || !_ownsController(controller)) return;
              final target = Uri.tryParse(resource.url?.toString() ?? '');
              if (target != null) {
                DeveloperApiConfig.recordRequest(target, campus: true);
              }
            }
          : null,
      initialUserScripts: _initialUserScripts(),
      onWebViewCreated: (controller) {
        if ((Platform.isAndroid || Platform.isIOS) &&
            _controller != null && !_ownsController(controller)) {
          _clearWebDocument();
        }
        _controller = controller;
        if (controller.platform case final WindowsInAppWebViewController windows
            when widget.resolveBrowserShortcut != null ||
                widget.onPaneTabOpened != null) {
          windows.onBrowserOpenWindow = (url) {
            if (!mounted || !_ownsController(controller) ||
                !const {'http', 'https'}.contains(url.scheme) ||
                url.host.isEmpty || url.userInfo.isNotEmpty) return;
            widget.onPaneNewWindow?.call(
              WebPageRequest.browserNavigation(url, _request.studentId),
            );
          };
          windows.onBrowserShortcut = (key) {
            if (!mounted || !_ownsController(controller)) return;
            if (key == 'ecjtu:history') {
              unawaited(_handleMenuAction(BrowserMenuAction.history));
            } else {
              unawaited(_openBrowserShortcut(key, controller));
            }
          };
        }
        if (widget.onNativeViewCreated case final register?) {
          final viewId = controller.getViewId();
          if (viewId is Object) register(viewId);
        }
        if (widget.retainedNativeView != null) {
          unawaited(_restoreNativeNavigation(controller));
        }
        if (Platform.isWindows &&
            (NetworkDiagnostics.portalTraceEnabled ||
                (AppEdition.isDevelopment &&
                    DeveloperApiConfig.isCampusPortalUri(_request.url)))) {
          unawaited(_observePortalNavigation(controller));
        }
        if (kDebugMode &&
            Platform.isIOS &&
            _request.enablePhysicalExperimentRecovery) {
          unawaited(
            controller.getSettings().then((value) {
              debugPrint(
                'IOS_PHYSICS settings upgrade=${value?.upgradeKnownHostsToHTTPS}',
              );
            }),
          );
        }
        if (_usesWebRaster) {
          controller.addJavaScriptHandler(
            handlerName: 'ecjtuViewportSettled',
            callback: (_) {
              _sampleWebContent(controller);
              return null;
            },
          );
        }
        if (Platform.isAndroid || Platform.isIOS) {
          controller.addJavaScriptHandler(
            handlerName: 'ecjtuSelectPicker',
            callback: _pickWebOption,
          );
        }
        if (widget.embeddedPane &&
            Platform.environment['ECJTU_POINTER_PROBE'] == '1') {
          _recordPointerProbe('webview-created');
          controller.addJavaScriptHandler(
            handlerName: 'ecjtuPointerProbe',
            callback: (arguments) {
              if (arguments.isNotEmpty) {
                _recordPointerProbe('${arguments.first}');
              }
              return null;
            },
          );
        }
        controller.addJavaScriptHandler(
          handlerName: 'ecjtuMutualEvaluationState',
          callback: (arguments) {
            if (arguments.isNotEmpty) {
              widget.onMutualEvaluationState?.call('${arguments.first}'.trim());
            }
            return null;
          },
        );
        // The native factory runs before Dart registers the controller callbacks.
        if (nativeEntry) unawaited(startEntry(controller));
      },
      onScrollChanged: (controller, x, y) {
        if (!mounted || !(Platform.isAndroid || Platform.isIOS) ||
            !widget.showPaneChrome || !_ownsController(controller)) return;
        if (_pendingExit != null) _discardExitCapture();
        if (_canSample) _webSampling.scrolling();
        EcjtuWebScroll(
          y.toDouble(),
          () => controller.scrollTo(x: 0, y: 0, animated: true),
          context,
        ).dispatch(context);
      },
      onTitleChanged: (controller, title) {
        if (!_ownsController(controller) || _replacingNavigation || _loadError != null) return;
        if (Platform.isWindows && _pageLoading && _progress < 100) return;
        _updateDocumentTitle(title);
      },
      onReceivedIcon: widget.onPaneIconChanged == null
          ? null
          : (controller, icon) {
              final id = widget.tabId;
              if (mounted && id != null && _ownsController(controller)) {
                if (Platform.isWindows && _pageLoading && icon.isEmpty) return;
                widget.onPaneIconChanged!(id, icon.isEmpty ? null : icon);
              }
            },
      onNavigationResponse: (controller, navigation) async {
        _logPhysicsNavigation(
          'response:${navigation.response?.statusCode}',
          navigation.response?.url,
        );
        return NavigationResponseAction.ALLOW;
      },
      onLoadStart: (controller, url) {
        if (!mounted ||
            !_ownsController(controller) ||
            _isErrorPlaceholder(url) ||
            (_replacingNavigation && url != null && !_matchesNavigation(url))) {
          return;
        }
        _logPhysicsNavigation('start', url);
        _commitCheck?.cancel();
        if (mounted && (Platform.isAndroid || Platform.isIOS)) {
          _clearWebDocument();
          EcjtuWebScroll(
            0,
            () => controller.scrollTo(x: 0, y: 0, animated: true),
            context,
          ).dispatch(context);
        }
        _renderModeTimer?.cancel();
        if (!mounted) return;
        setState(() {
          _replacingNavigation = false;
          _learningAuthorizationRejected = false;
          _navigationErrorTimer?.cancel();
          _navigationRevision += 1;
          if (!_renderModeResolved &&
              _selectedRenderMode == WebRenderMode.automatic) {
            _renderModeResolutionStarted = false;
          }
          _progress = 0;
          _pageLoading = true;
          _pageLoaded = false;
          _loadError = null;
          _failedRequest = null;
          _navigationTarget = url;
          if (url != null) _currentUrl = url.toString();
        });
        if (url != null &&
            !(Platform.isIOS && _request.enablePhysicalExperimentRecovery))
          unawaited(_recoverNavigation(Uri.parse(url.toString())));
        unawaited(_updateHistoryState());
      },
      onProgressChanged: (controller, progress) {
        if (!mounted ||
            !_ownsController(controller) ||
            _replacingNavigation ||
            _loadError != null) {
          return;
        }
        if (Platform.isWindows && !_pageLoading && progress < 100) return;
        if (_progress != progress) {
          if (Platform.isAndroid || Platform.isIOS) {
            _progress = progress;
          } else {
            setState(() => _progress = progress);
          }
        }
        if (Platform.isAndroid || Platform.isIOS) {
          _commitCheck?.cancel();
          if (progress == 100 && _pageLoading) {
            final revision = _navigationRevision;
            _commitCheck = Timer(const Duration(milliseconds: 300), () async {
              bool current() => mounted && _ownsController(controller) &&
                  revision == _navigationRevision && !_replacingNavigation &&
                  _navigationErrorTimer?.isActive != true &&
                  _pageLoading && _progress == 100 && _loadError == null;
              if (!current()) return;
              try {
                final url = await controller.getUrl();
                if (!current() || url == null ||
                    (!_matchesNavigation(url) && url.toString() != _currentUrl) ||
                    !{'http', 'https'}.contains(url.scheme)) return;
                final ready = await controller.evaluateJavascript(
                  source: "document.readyState === 'complete' ? location.href : null",
                );
                if (!current() || ready is! String ||
                    Uri.tryParse(ready)?.removeFragment() != url.uriValue.removeFragment()) return;
                if (_waitingForLearningSpace) {
                  await _completeNavigation(url, revision);
                  return;
                }
                setState(() {
                  _pageLoading = false;
                  _pageLoaded = true;
                  _hasLoadedDocument = true;
                });
                if (followingEntry) unawaited(restoreInterception(controller));
                _sampleWebContent(controller, documentReady: true);
                unawaited(_updateHistoryState());
              } on PlatformException {
                // A closed tab may have already detached its platform view.
              }
            });
          }
        }
      },
      onPageCommitVisible: (controller, url) {
        if ((Platform.isAndroid || Platform.isIOS) && mounted &&
            _ownsController(controller) && !_replacingNavigation) {
          if (url != null && _pageLoading && _loadError == null &&
              (preserveChain || followingEntry || url.toString() == _currentUrl) &&
              {'http', 'https'}.contains(url.scheme) &&
              _navigationErrorTimer?.isActive != true) {
            _navigationTarget = url;
            if (url.toString() != _currentUrl) {
              setState(() => _currentUrl = url.toString());
            }
            if (followingEntry) unawaited(restoreInterception(controller));
          }
          if (url != null && !_isErrorPlaceholder(url) &&
              (url.toString() == _currentUrl || _matchesNavigation(url))) {
            _sampleWebContent(controller, documentReady: true);
          }
        }
        if (!Platform.isWindows ||
            !mounted ||
            !_ownsController(controller) ||
            _replacingNavigation ||
            _loadError != null ||
            url == null ||
            !{'http', 'https'}.contains(url.scheme))
          return;
        setState(() {
          _navigationTarget = url;
          _currentUrl = url.toString();
          _progress = 100;
          _pageLoading = false;
          _pageLoaded = true;
          _hasLoadedDocument = true;
        });
        if (!_request.openChaoxingLearningSpace &&
            !WebPageRequest.isBrowserStart(url.toString()) &&
            WebPageRequest.browserLibraryTitle(url.toString()) == null) {
          widget.onInitialFrameReady?.call();
        }
        unawaited(_updateHistoryState());
      },
      onLoadStop: (controller, url) {
        if (!mounted ||
            !_ownsController(controller) ||
            _replacingNavigation ||
            _loadError != null ||
            _navigationErrorTimer?.isActive == true ||
            _isErrorPlaceholder(url) ||
            (!Platform.isWindows && url != null && !_matchesNavigation(url))) {
          return;
        }
        if (Platform.isAndroid || Platform.isIOS) {
          unawaited(_updateCampusAccent(controller));
        }
        if (followingEntry && url != null) unawaited(restoreInterception(controller));
        _logPhysicsNavigation('finish', url);
        if (Platform.isAndroid || Platform.isIOS) {
          _sampleWebContent(controller, documentReady: true);
        }
        if (!_request.openChaoxingLearningSpace &&
            url != null &&
            (const {'http', 'https'}.contains(url.scheme) ||
                (widget.popupWindowId != null &&
                    url.toString() == 'about:blank'))) {
          widget.onInitialFrameReady?.call();
        }
        unawaited(controller.getTitle().then(_updateDocumentTitle));
        if (CanvasInputDiagnostics.enabled && widget.embeddedPane) {
          unawaited(
            Future<void>.delayed(
              const Duration(seconds: 2),
              () => CanvasInputDiagnostics.capture(controller, 'docked'),
            ),
          );
        }
        unawaited(_completeNavigation(url, _navigationRevision));
        if (!mounted) return;
        if (WebRenderDiagnostics.enabled && Platform.isWindows) {
          final width = context.size?.width;
          final dpi = MediaQuery.devicePixelRatioOf(context);
          unawaited(
            controller
                .evaluateJavascript(source: WebRenderDiagnostics.viewportScript)
                .then((metrics) {
                  WebRenderDiagnostics.record({
                    'flutterWidth': width,
                    'flutterDpr': dpi,
                    'viewport': metrics,
                  });
                })
                .catchError((_) {}),
          );
        }
        if ((Platform.isAndroid || Platform.isIOS) &&
            (url == null || _currentUrl == url.toString())) {
          _progress = 100;
        } else {
          setState(() {
            _progress = 100;
            if (url != null) _currentUrl = url.toString();
          });
        }
        unawaited(_updateHistoryState());
        if (!Platform.isWindows) {
          _scheduleRenderModeResolution(const Duration(milliseconds: 300));
        }
        final shortcutKey = url == null
            ? null
            : BrowserShortcuts.keyFromLink(url.uriValue);
        if (shortcutKey != null) {
          unawaited(controller.evaluateJavascript(
            source: 'window.ecjtuConsumeShortcutLink?.()',
          ).then((_) => _openBrowserShortcut(shortcutKey, controller))
            .catchError((Object _) {}));
        }
      },
      onUpdateVisitedHistory: (controller, url, isReload) {
        if (!mounted ||
            !_ownsController(controller) ||
            _replacingNavigation ||
            _loadError != null ||
            _isErrorPlaceholder(url)) {
          return;
        }
        if (Platform.isAndroid || Platform.isIOS) {
          if ((followingEntry || preserveChain) && _pageLoading && url != null &&
              const {'http', 'https'}.contains(url.scheme)) {
            _navigationTarget = url;
          }
          if (url != null && url.toString() != _currentUrl) {
            final previous = Uri.tryParse(_currentUrl);
            final next = url.uriValue;
            _clearWebDocument(
              sameDocument: isReload != true &&
                  previous != null &&
                  previous.hasAuthority &&
                  (previous.isScheme('http') || previous.isScheme('https')) &&
                  next.scheme == previous.scheme &&
                  next.host == previous.host &&
                  next.port == previous.port,
            );
          }
          _sampleWebContent(controller);
        }
        if (CanvasInputDiagnostics.enabled &&
            widget.embeddedPane &&
            _controller != null) {
          final current = _controller!;
          unawaited(
            Future<void>.delayed(
              const Duration(seconds: 2),
              () => CanvasInputDiagnostics.capture(current, 'docked'),
            ),
          );
        }
        if (url != null && mounted &&
            (!(Platform.isAndroid || Platform.isIOS) || _currentUrl != url.toString())) {
          setState(() => _currentUrl = url.toString());
        }
        unawaited(_updateHistoryState());
        if (url != null &&
            !(Platform.isIOS && _request.enablePhysicalExperimentRecovery))
          unawaited(_recoverNavigation(Uri.parse(url.toString())));
      },
      onReceivedServerTrustAuthRequest: Platform.isAndroid || Platform.isIOS || Platform.isWindows
          ? (_, challenge) async =>
                BrowserPageConfiguration.campusCertificateResponse(challenge)
          : null,
      onReceivedError: (controller, request, error) {
        if (!mounted ||
            !_ownsController(controller) ||
            _replacingNavigation ||
            request.isForMainFrame == false ||
            error.type == WebResourceErrorType.CANCELLED ||
            _isErrorPlaceholder(request.url) ||
            !matchesRequest(request)) {
          return;
        }
        _logPhysicsNavigation('error:${error.type}', request.url);
        final revision = _navigationRevision;
        _navigationErrorTimer?.cancel();
        void showFailure() {
          if (!mounted || !_ownsController(controller) ||
              revision != _navigationRevision ||
              !_matchesNavigation(request.url)) {
            return;
          }
          if (followingEntry) unawaited(restoreInterception(controller));
          _showLoadFailure(_loadError ?? _networkErrorMessage(error), request);
        }

        if (Platform.isAndroid &&
            !_retriedInitialConnection &&
            !_hasLoadedDocument &&
            widget.showPaneChrome &&
            request.isForMainFrame == true &&
            request.method?.toUpperCase() == 'GET' &&
            request.url.scheme == 'https' &&
            request.url.userInfo.isEmpty &&
            request.url.uriValue.removeFragment() == entry.uriValue.removeFragment() &&
            _request.authorizationHosts?.isEmpty == true &&
            !_request.isMobileApplication &&
            !_isCasCallback(request.url) &&
            const {
              'net::ERR_NETWORK_CHANGED',
              'net::ERR_CONNECTION_RESET',
              'net::ERR_CONNECTION_CLOSED',
              'net::ERR_CONNECTION_TIMED_OUT',
              'net::ERR_TIMED_OUT',
              'net::ERR_EMPTY_RESPONSE',
              'net::ERR_NAME_NOT_RESOLVED',
            }.contains(error.description)) {
          _retriedInitialConnection = true;
          _navigationErrorTimer = Timer(const Duration(milliseconds: 300), () async {
            if (!mounted || !_ownsController(controller) ||
                revision != _navigationRevision || !_matchesNavigation(request.url) ||
                !_pageLoading || _loadError != null) return;
            try {
              await controller.loadUrl(urlRequest: URLRequest(url: entry, headers: headers));
            } on Exception {
              showFailure();
            }
          });
          return;
        }
        if (defaultTargetPlatform == TargetPlatform.iOS ||
            (Platform.isAndroid && error.description == 'net::ERR_ABORTED')) {
          _navigationErrorTimer = Timer(
            const Duration(milliseconds: 250),
            showFailure,
          );
        } else {
          showFailure();
        }
      },
      onReceivedHttpError: (controller, request, response) {
        if (!mounted ||
            !_ownsController(controller) ||
            _replacingNavigation ||
            request.isForMainFrame == false ||
            !matchesRequest(request)) {
          return;
        }
        _logPhysicsNavigation('http:${response.statusCode}', request.url);
        if (followingEntry) unawaited(restoreInterception(controller));
        _showLoadFailure('HTTP ${response.statusCode}', request);
      },
      shouldOverrideUrlLoading: (controller, action) async {
        if (action.isForMainFrame == false) return NavigationActionPolicy.ALLOW;
        final url = action.request.url;
        if (url == null) return NavigationActionPolicy.ALLOW;
        _logPhysicsNavigation('navigate:${action.request.method}', url);
        if (kDebugMode &&
            Platform.isIOS &&
            _request.enablePhysicalExperimentRecovery &&
            url.host == CampusData.experimentHost) {
          final cookies = await CookieManager.instance().getCookies(url: url);
          debugPrint(
            'IOS_PHYSICS cookies=${cookies.map((c) => '${c.name}@${c.domain}:${c.value.length}').join(',')}',
          );
        }
        final scheme = url.scheme.toLowerCase();
        if (scheme == 'about' || scheme == 'data' || scheme == 'blob') {
          return NavigationActionPolicy.ALLOW;
        }
        if (scheme == 'http' || scheme == 'https') {
          final target = Uri.parse(url.toString());
          if (AppEdition.isDevelopment &&
              (DeveloperApiConfig.isCampusPortalUri(target) ||
                  DeveloperApiConfig.isCampusPortalUri(_request.url))) {
            DeveloperApiConfig.recordRequest(
              target,
              method: action.request.method,
              campus: true,
            );
          }
          final revision = _navigationRevision;
          await widget.sessionBridge.synchronizeNavigation(_request, target);
          if (!mounted || revision != _navigationRevision) {
            return NavigationActionPolicy.CANCEL;
          }
          if (!(Platform.isIOS && _request.enablePhysicalExperimentRecovery) &&
              await _recoverNavigation(target)) {
            return NavigationActionPolicy.CANCEL;
          }
          if (!mounted || revision != _navigationRevision) {
            return NavigationActionPolicy.CANCEL;
          }
          if (!Platform.isWindows) _navigationTarget = url;
          if (_request.useMobilePortalContainer &&
              Platform.isAndroid &&
              (action.request.method ?? 'GET').toUpperCase() == 'GET') {
            // Android's ALLOW path replays captured headers through loadUrl.
            // Let the cookie store supply the newly synchronized credentials.
            await controller.loadUrl(
              urlRequest: URLRequest(
                url: WebUri(url.toString(), forceToStringRawValue: true),
                headers: BrowserPageConfiguration.containerNavigationHeaders(
                  _request,
                  action.request.headers,
                ),
              ),
            );
            return NavigationActionPolicy.CANCEL;
          }
          return NavigationActionPolicy.ALLOW;
        }
        final target = Uri.tryParse(url.toString());
        if (target != null) {
          await launchUrl(target, mode: LaunchMode.externalApplication);
        }
        return NavigationActionPolicy.CANCEL;
      },
      onCloseWindow: (controller) {
        final id = widget.tabId;
        if (!mounted || !_ownsController(controller) ||
            widget.popupWindowId == null || id == null ||
            !(Platform.isAndroid || Platform.isIOS)) return;
        widget.onPaneTabClosed?.call(id);
      },
      onCreateWindow: (controller, action) async {
        final url = action.request.url;
        if (widget.onPanePopup != null) {
          final target = Uri.tryParse(url?.toString() ?? '');
          final fromLibrary =
              WebPageRequest.browserLibraryTitle(_request.initialUrl) != null;
          final request =
              target != null && {'http', 'https'}.contains(target.scheme)
              ? fromLibrary
                    ? WebPageRequest.browserNavigation(
                        target,
                        _request.studentId,
                      )
                    : _request.redirectedTo(target)
              : _request;
          widget.onPanePopup!(action.windowId, request);
          if (mounted) {
            if (Platform.isAndroid || Platform.isIOS) {
              _progress = 100;
            } else {
              setState(() => _progress = 100);
            }
          }
          return true;
        }
        if (url == null) return false;
        final target = Uri.tryParse(url.toString());
        if (target == null) return false;
        final scheme = target.scheme.toLowerCase();
        if (scheme == 'http' || scheme == 'https') {
          await widget.sessionBridge.synchronizeNavigation(_request, target);
          if (widget.onPaneTabOpened != null) {
            final fromLibrary =
                WebPageRequest.browserLibraryTitle(_request.initialUrl) != null;
            widget.onPaneTabOpened!(
              fromLibrary
                  ? WebPageRequest.browserNavigation(target, _request.studentId)
                  : _request.redirectedTo(target),
            );
            return true;
          }
          if (await _recoverNavigation(target)) return true;
          await controller.loadUrl(
            urlRequest: URLRequest(
              url: WebUri(target.toString(), forceToStringRawValue: true),
              headers: headers,
            ),
          );
          return true;
        }
        await launchUrl(target, mode: LaunchMode.externalApplication);
        return true;
      },
    );
    if (webView.platform case final android.AndroidInAppWebViewWidget platform) {
      platform.isTextureMoving = () => _paneMoving;
      platform.preserveNavigationChain = preserveChain;
    }
    return webView;
  }

  Widget _webViewLayers(Widget webView) {
    if (widget.embeddedPane) {
      return ColoredBox(
        color: EcjtuColors.pageFor(context),
        child: Stack(
          children: [
            Positioned.fill(
              child: WindowsWebViewPresentation(
                sharesPane: widget.sharesPane,
                visible: _loadError == null && !widget.awaitingInitialFrame,
                overlayBounds: _browserMenuBounds,
                showUnderMenu: _browserMenuOpen,
                retainOnTabSwitch:
                    widget.tabId != widget.activePaneTabId &&
                    widget.paneTabs.any(
                      (tab) =>
                          tab.id == widget.activePaneTabId &&
                          !tab.isVirtual &&
                          tab.readyForPresentation,
                    ),
                onFocus: _releaseFlutterInputFocus,
                child: webView,
              ),
            ),
            if (_loadError != null)
              Positioned.fill(child: _errorPanel(_loadError!)),
          ],
        ),
      );
    }
    final panel = Stack(
      children: [
        Positioned.fill(
          child: WindowsWebViewPresentation(
            visible: _loadError == null,
            overlayBounds: _browserMenuBounds,
            showUnderMenu: _browserMenuOpen,
            onFocus: _releaseFlutterInputFocus,
            child: webView,
          ),
        ),
        if (!Platform.isAndroid && !Platform.isIOS && !widget.embeddedPane && _progress < 100)
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if ((Platform.isAndroid || Platform.isIOS) && _waitingForLearningSpace)
          Positioned.fill(child: ColoredBox(color: EcjtuColors.pageFor(context))),
        if (_loadError != null)
          Positioned.fill(child: _errorPanel(_loadError!)),
      ],
    );
    if (Platform.isAndroid || Platform.isIOS) {
      // The phone surface is full-bleed: no card frame around the page.
      return ColoredBox(
        color: Theme.of(context).brightness == Brightness.dark
            ? EcjtuColors.darkPageBackground
            : Colors.white,
        child: panel,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFor(context),
        border: Border.all(color: EcjtuColors.borderFor(context)),
        borderRadius: BorderRadius.circular(EcjtuMetrics.cardRadius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(EcjtuMetrics.cardRadius),
        child: panel,
      ),
    );
  }

  void _scheduleRenderModeResolution(Duration delay) {
    if (Platform.isWindows ||
        !widget.embeddedPane ||
        _selectedRenderMode != WebRenderMode.automatic ||
        _renderModeResolved ||
        _renderModeResolutionStarted) {
      return;
    }
    _renderModeTimer?.cancel();
    _renderModeTimer = Timer(delay, () {
      if (!mounted) return;
      unawaited(_resolveRenderMode());
    });
  }

  Future<void> _resolveRenderMode() async {
    final controller = _controller;
    if (controller == null ||
        _selectedRenderMode != WebRenderMode.automatic ||
        _renderModeResolved ||
        _renderModeResolutionStarted) {
      return;
    }
    _renderModeResolutionStarted = true;
    final revision = _navigationRevision;
    try {
      final value = await controller.evaluateJavascript(
        source: r'''
(() => {
  const viewport = document.querySelector('meta[name="viewport"]')?.content || '';
  const deviceWidth = /width\s*=\s*device-width/i.test(viewport);
  const mobileShell = !!document.querySelector(
    'uni-app, uni-page, .uni-tabbar, .u-page, .van-tabbar, [class*="uni-"]'
  );
  const viewportWidth = Math.max(window.innerWidth || 0, 1);
  const documentWidth = Math.max(
    document.documentElement?.scrollWidth || 0,
    document.body?.scrollWidth || 0
  );
  return {
    deviceWidth,
    mobileShell,
    wideOverflow: documentWidth > viewportWidth * 1.25
  };
})()
''',
      );
      final mode = WebRenderModeClassifier.classify(
        mobileApplicationSource: _request.isMobileApplication,
        signals: WebRenderSignals.fromJavaScript(value),
      );
      if (!mounted ||
          revision != _navigationRevision ||
          _selectedRenderMode != WebRenderMode.automatic) {
        return;
      }
      setState(() {
        _effectiveRenderMode = mode;
        _renderModeResolved = true;
      });
      await _applyViewport(mode);
    } catch (_) {
      if (!mounted ||
          revision != _navigationRevision ||
          _selectedRenderMode != WebRenderMode.automatic) {
        return;
      }
      setState(() {
        _effectiveRenderMode = WebRenderMode.desktop;
        _renderModeResolved = true;
      });
    }
  }

  Future<void> _applyViewport(WebRenderMode mode) async {
    try {
      if (Platform.isWindows) return;
      final source = mode == WebRenderMode.mobile
          ? WebPageScripts.mobileViewport
          : WebPageScripts.restoreViewport;
      final windowsController = _windowsController;
      if (windowsController != null) {
        await windowsController.executeScript(source);
      } else {
        final controller = _controller;
        if (controller == null) return;
        final settings = await controller.getSettings();
        if (settings != null) {
          settings.useWideViewPort = mode == WebRenderMode.desktop;
          settings.loadWithOverviewMode = false;
          await controller.setSettings(settings: settings);
        }
        await controller.evaluateJavascript(source: source);
        if (Platform.isAndroid || Platform.isIOS) _sampleWebContent(controller);
      }
    } catch (_) {
      // Some WebView platforms apply viewport behavior only during navigation.
    }
  }

  late final _navigationRecovery = BrowserNavigationRecovery(
    request: () => _request,
    physicalNavigation: widget.onPhysicalNavigation,
    smartWorkNavigation: widget.onSmartWorkNavigation,
    mobileApplicationNavigation: widget.onMobileApplicationNavigation,
    prepareLearningReconnect: widget.prepareLearningReconnect,
    load: (url) async {
      if (!mounted) return;
      final target = WebUri(url.toString(), forceToStringRawValue: true);
      final controller = _controller;
      _resolvedRequest = widget.sessionBridge.currentCredentials(_request);
      final windows = _windowsController;
      if (windows == null && controller == null) return;
      setState(() {
        _beginRetry(target);
        _replacingNavigation = true;
      });
      try {
        if (windows != null) {
          await windows.loadUrl(url.toString());
          _replacingNavigation = false;
          return;
        }
        if (!_request.openChaoxingLearningSpace ||
            url == Uri.parse(_request.initialUrl)) {
          await widget.sessionBridge.prepare(_request);
          if (!mounted || !_ownsController(controller!)) return;
          await controller.removeAllUserScripts();
          final scripts = _initialUserScripts();
          if (scripts != null) {
            await controller.addUserScripts(userScripts: scripts);
          }
        }
        if (!mounted || !_ownsController(controller!)) return;
        final headers = BrowserPageConfiguration.navigationHeaders(
          _request,
          windows: Platform.isWindows,
        );
        // Starting a new navigation supersedes the pending WebView load.
        await controller.loadUrl(
          urlRequest: URLRequest(
            url: target,
            headers: headers.isEmpty ? null : headers,
          ),
        );
      } catch (_) {
        _replacingNavigation = false;
        rethrow;
      }
    },
  );

  void _updateDocumentTitle(String? title) {
    final normalized = webDocumentTitle(
      title,
      mobile: Platform.isAndroid || Platform.isIOS,
    );
    if (!mounted || normalized == null || normalized == _documentTitle) return;
    if (normalized == (_documentTitle ?? _request.title).trim()) {
      _documentTitle = normalized;
    } else {
      setState(() => _documentTitle = normalized);
    }
    final tabId = widget.tabId;
    if (tabId != null) widget.onPaneTitleChanged?.call(tabId, normalized);
  }

  Future<void> _restoreNativeNavigation(
    InAppWebViewController controller,
  ) async {
    try {
      final url = await controller.getUrl();
      final title = await controller.getTitle();
      if (!mounted || !_ownsController(controller)) return;
      setState(() {
        if (url != null) _currentUrl = url.toString();
        _progress = 100;
        _pageLoading = false;
        _pageLoaded = true;
        _hasLoadedDocument = true;
      });
      _updateDocumentTitle(title);
      await _updateHistoryState();
    } on PlatformException {
      // The tab may have closed before the retained controller replied.
    }
  }

  Future<void> _completeNavigation(WebUri? url, int revision) async {
    if (!mounted || revision != _navigationRevision || _loadError != null) {
      return;
    }
    _commitCheck?.cancel();
    final current = url == null ? null : Uri.tryParse(url.toString());
    final controller = _controller;
    if (current != null && controller != null) {
      final learning = await _navigationRecovery.completeLearningNavigation(
        current,
        (source) => controller.evaluateJavascript(source: source),
        () => mounted && revision == _navigationRevision,
      );
      if (learning == LearningNavigationResult.navigating) return;
      if (learning == LearningNavigationResult.rejected &&
          mounted &&
          revision == _navigationRevision) {
        _showLearningAuthorizationFailure(url!);
        return;
      }
      unawaited(widget.onBrowserLoginDocument?.call(
        current,
        controller,
        () => mounted && revision == _navigationRevision && _ownsController(controller),
        (request, guard) => _navigateBrowserRequest(controller, request, guard: guard),
      ));
    }
    if (Platform.isIOS &&
        _request.enablePhysicalExperimentRecovery &&
        current?.host == CampusData.mobileHost &&
        current?.path == '/login') {
      final submitted = await _controller?.evaluateJavascript(
        source: WebPageScripts.physicsMobilePortalLogin,
      );
      if (submitted == true) return;
    }
    // Physics authorization runs after the document finishes, matching the
    // working WKWebView flow. Do not cancel a still-committing CAS redirect.
    if (current != null && await _recoverNavigation(current)) return;
    if (!mounted || revision != _navigationRevision || _loadError != null ||
        _navigationErrorTimer?.isActive == true)
      return;
    setState(() {
      _pageLoading = false;
      _pageLoaded = true;
      _hasLoadedDocument = true;
      if (_request.openChaoxingLearningSpace && current != null) {
        _learningEntryFinished = true;
      }
    });
    if (_request.openChaoxingLearningSpace && current != null) {
      widget.onInitialFrameReady?.call();
    }
    if (url != null) {
      try {
        await _captureSession();
      } catch (_) {}
    }
  }

  void _logPhysicsNavigation(String event, WebUri? url) {
    if (!kDebugMode ||
        !Platform.isIOS ||
        !_request.enablePhysicalExperimentRecovery ||
        url == null)
      return;
    final parsed = Uri.tryParse(url.toString());
    debugPrint(
      'IOS_PHYSICS $event scheme=${parsed?.scheme} host=${parsed?.host} port=${parsed?.port} path=${parsed?.path}',
    );
    if (event != 'finish') return;
    unawaited(
      _controller
          ?.evaluateJavascript(
            source: r'''
JSON.stringify({host:location.host,path:location.pathname,title:document.title,
ready:document.readyState,ua:navigator.userAgent,forms:document.forms.length,
hasCasFields:!!document.querySelector('input[name="username"]'),
hasCasSubmit:typeof window.submitInfo==='function'})
''',
          )
          .then((value) => debugPrint('IOS_PHYSICS document=$value')),
    );
  }

  Future<bool> _recoverNavigation(Uri url) => _navigationRecovery.recover(url);

  Future<int?> _pickWebOption(List<dynamic> arguments) async {
    if (!mounted || arguments.isEmpty || arguments.first is! Map) return null;
    final data = arguments.first as Map;
    final raw = data['options'];
    if (raw is! List || raw.isEmpty || raw.length > 1000) return null;
    final options = raw.whereType<Map>().toList();
    if (options.isEmpty) return null;
    final selected = data['selected'] is int ? data['selected'] as int : 0;
    final rowHeight = 40.0 * MediaQuery.textScalerOf(context).scale(14) / 14;
    final visibleRows = options.length.clamp(1, 5);
    final scroll = ScrollController(
      initialScrollOffset:
          (selected - 2).clamp(0, options.length - visibleRows) * rowHeight,
    );
    try {
      return await showDialog<int>(
        context: context,
        useRootNavigator: !EcjtuPaneDialogScope.contains(context),
        builder: (context) => Dialog(
          child: SizedBox(
            width: 320,
            height: rowHeight * visibleRows,
            child: ListView.builder(
              controller: scroll,
              itemExtent: rowHeight,
              itemCount: options.length,
              itemBuilder: (context, i) {
                final option = options[i];
                final active = option['index'] == selected;
                return Semantics(
                  selected: active,
                  child: Material(
                    color: active
                        ? Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: .08)
                        : Colors.transparent,
                    child: InkWell(
                      onTap: option['disabled'] == true
                          ? null
                          : () =>
                                Navigator.pop(context, option['index'] as int),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${option['label'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: active
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              color: option['disabled'] == true
                                  ? Theme.of(context).disabledColor
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
    } finally {
      scroll.dispose();
    }
  }

  UnmodifiableListView<UserScript>? _initialUserScripts([WebPageRequest? request]) {
    final sources = _initialScriptSources(request ?? _request);
    if (sources.isEmpty && _browserStartScript == null && !_usesWebRaster) return null;
    return UnmodifiableListView<UserScript>([
      if (_browserStartScript case final script?) script,
      if (_usesWebRaster)
        UserScript(
          source: mobileWebViewportEvents,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
      for (final source in sources)
        UserScript(
          source: source,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
          allowedOriginRules: const {'*'},
          contentWorld: ContentWorld.PAGE,
        ),
    ]);
  }

  List<String> _initialScriptSources(WebPageRequest request) => [
    if (Platform.isAndroid || Platform.isIOS) ...[
      WebPageScripts.campusAccent(_greenAccent == true),
      mobileSameTabLinks,
      mobileFrameListener(_frameToken),
    ],
    ...widget.sessionBridge.identityScriptSources(request),
    ...BrowserPageConfiguration.scriptSources(
      request,
      embedded: widget.embeddedPane,
      windows: Platform.isWindows,
      mobile:
          Platform.isAndroid ||
          Platform.isIOS ||
          _selectedRenderMode == WebRenderMode.mobile,
    ),
    if (widget.embeddedPane &&
        Platform.environment['ECJTU_POINTER_PROBE'] == '1')
      r'''(() => {
          if (location.hostname !== 'METER_HOST') return;
          let lastMove = 0;
          for (const name of ['pointerdown', 'pointermove', 'pointerup',
                              'mousedown', 'mousemove', 'mouseup']) {
            document.addEventListener(name, event => {
              const now = Date.now();
              if (name.endsWith('move') && now - lastMove < 100) return;
              if (name.endsWith('move')) lastMove = now;
              try {
                const path = event.composedPath()
                  .filter(node => node instanceof Element).slice(0, 5)
                  .map(node => ({
                    tag: node.tagName,
                    cls: typeof node.className === 'string'
                      ? node.className.slice(0, 80) : '',
                    left: node.scrollLeft,
                    width: node.clientWidth,
                    total: node.scrollWidth,
                    action: getComputedStyle(node).touchAction
                  }));
                window.flutter_inappwebview.callHandler('ecjtuPointerProbe', {
                  type: name, x: Math.round(event.clientX),
                  y: Math.round(event.clientY), buttons: event.buttons,
                  pointerType: event.pointerType || '',
                  path, viewport: window.innerWidth,
                  pixelRatio: window.devicePixelRatio
                });
              } catch (_) {}
            }, true);
          }
        })();'''.replaceFirst('METER_HOST', CampusData.electricityHost),
  ];

  Future<void> _observePortalNavigation(
    InAppWebViewController controller,
  ) async {
    try {
      await controller.addDevToolsProtocolEventListener(
        eventName: 'Network.requestWillBeSent',
        callback: (data) {
          if (!mounted || !_ownsController(controller)) return;
          if (AppEdition.isDevelopment) {
            DeveloperApiConfig.recordCampusBrowserEvent(data);
          }
          if (!NetworkDiagnostics.portalTraceEnabled ||
              data is! Map ||
              data['type'] != 'Document')
            return;
          final request = data['request'];
          final redirect = data['redirectResponse'];
          if (redirect is Map) {
            NetworkDiagnostics.portalHop(
              'web',
              redirect['url'],
              status: redirect['status'],
              headers: redirect['headers'],
            );
          }
          if (request is Map) {
            NetworkDiagnostics.portalHop('web', request['url']);
          }
        },
      );
      if (!NetworkDiagnostics.portalTraceEnabled) return;
      await controller.addDevToolsProtocolEventListener(
        eventName: 'Network.responseReceived',
        callback: (data) {
          if (!mounted ||
              !_ownsController(controller) ||
              data is! Map ||
              data['type'] != 'Document')
            return;
          final response = data['response'];
          if (response is Map) {
            NetworkDiagnostics.portalHop(
              'web',
              response['url'],
              status: response['status'],
              headers: response['headers'],
            );
          }
        },
      );
    } on PlatformException {
      // The native view may close before the event observer is attached.
    }
  }

  bool _isErrorPlaceholder(WebUri? url) =>
      url?.scheme == 'chrome-error' ||
      (url?.toString() == 'about:blank' &&
          widget.popupWindowId == null &&
          _request.initialUrl != 'about:blank');

  bool _matchesNavigation(WebUri url) {
    final pending = _navigationTarget;
    return pending != null
        ? url.uriValue.removeFragment() == pending.uriValue.removeFragment()
        : url.toString() == _currentUrl;
  }

  void _showLoadFailure(String message, WebResourceRequest request) {
    if (Platform.isAndroid || Platform.isIOS) _clearWebDocument();
    setState(() {
      _loadError = message;
      _failedRequest = request;
      _currentUrl = request.url.toString();
      _progress = 100;
      _pageLoading = false;
      _pageLoaded = false;
      if (!_renderModeResolved) {
        _effectiveRenderMode = WebRenderMode.desktop;
        _renderModeResolved = true;
      }
    });
    widget.onInitialFrameReady?.call();
  }

  void _showLearningAuthorizationFailure(WebUri url) {
    _learningAuthorizationRejected = true;
    _showLoadFailure(
      '学习通未接受本次登录',
      WebResourceRequest(url: url, isForMainFrame: true),
    );
  }

  String _networkErrorMessage(WebResourceError error) {
    if (error.description == 'WEBVIEW_RENDERER_FAILED') {
      return '网页没有响应，请重新读取';
    }
    if (error.description == 'WEBVIEW_BROWSER_EXITED') {
      return '浏览器进程已退出，请关闭标签后重新打开';
    }
    if (error.type == WebResourceErrorType.FAILED_SSL_HANDSHAKE) {
      return '无法建立安全连接';
    }
    if (error.description.contains('ERR_TIMED_OUT') ||
        error.description.contains('ERR_CONNECTION_TIMED_OUT')) {
      return '连接超时，请检查当前网络能否访问该网站';
    }
    if (error.type == WebResourceErrorType.HOST_LOOKUP ||
        error.description.contains('ERR_NAME_NOT_RESOLVED')) {
      return '无法解析网站地址，请检查网络或 DNS 设置';
    }
    if (error.description.contains('ERR_CONNECTION_RESET')) return '网站连接已重置，请重新加载';
    if (error.description.contains('ERR_NETWORK_CHANGED')) return '网络已切换，请重新加载';
    if (error.description.contains('ERR_INTERNET_DISCONNECTED')) return '当前网络已断开';
    if (error.description == 'CERTIFICATE_EXPIRED') return '网站证书已过期';
    return '无法连接到网站，请检查网络后重试';
  }

  Widget _errorPanel(String message) {
    if ((Platform.isAndroid || Platform.isIOS) && widget.showPaneChrome) {
      return MobileBrowserLoadError(
        title: _learningAuthorizationRejected ? '学习通登录失败' : '页面加载失败',
        message: message,
        action: _learningAuthorizationRejected ? '重新连接学习通' : '重新加载',
        onRetry: _retry,
      );
    }
    final size = MediaQuery.sizeOf(context);
    return Material(
      color: Theme.of(context).brightness == Brightness.dark
          ? EcjtuGlass.of(context).content
          : Colors.white,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: EcjtuCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _learningAuthorizationRejected ? '学习通登录失败' : '页面加载失败',
                  style: TextStyle(
                    color: EcjtuColors.textFor(context),
                    fontSize: EcjtuMetrics.fontLabelFor(size),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: EcjtuColors.mutedFor(context),
                    fontSize: EcjtuMetrics.fontSmallFor(size),
                  ),
                ),
                const SizedBox(height: 16),
                EcjtuDialogAction(
                  onPressed: _retry,
                  label: _learningAuthorizationRejected ? '重新连接学习通' : '重新加载',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _retry() async {
    if (_pageLoading && _failedRequest == null && !_preparationFailed) return;
    if (_learningAuthorizationRejected) {
      final failedUrl = _failedRequest!.url;
      setState(() {
        _learningAuthorizationRejected = false;
        _beginRetry(WebUri(_request.initialUrl));
      });
      try {
        await _navigationRecovery.reconnectLearning(manual: true);
      } catch (_) {
        if (mounted) _showLearningAuthorizationFailure(failedUrl);
      }
      return;
    }
    final failed = _failedRequest;
    final entry = WebUri(_request.initialUrl, forceToStringRawValue: true);
    final restart = widget.retryRequestPreparation;
    final controller = _controller;
    final windowsController = _windowsController;
    final current = WebUri(_currentUrl, forceToStringRawValue: true);
    final retryingCas = _isCasCallback(failed?.url ?? current);
    final needsPreparation =
        _preparationFailed ||
        (controller == null && windowsController == null) ||
        (restart != null &&
            (retryingCas || (failed != null && !_hasLoadedDocument)));
    if (needsPreparation) {
      final pending = restart == null
          ? null
          : Future<WebPageRequest>.sync(restart);
      setState(() {
        _beginRetry(entry);
        _controller = null;
        _preparation = _prepareRequest(pending);
      });
      return;
    }
    final failedGet =
        failed != null &&
        (failed.method ?? 'GET').toUpperCase() == 'GET' &&
        !_isCasCallback(failed.url);
    final target = failedGet ? failed.url : entry;
    if ((failed != null || retryingCas) && _isCasCallback(target)) return;
    final revision = _navigationRevision + 1;
    setState(
      () => _beginRetry(failed == null && !retryingCas ? current : target),
    );
    try {
      if (windowsController != null) {
        if (failed == null && !retryingCas) {
          await windowsController.reload();
        } else {
          await windowsController.loadUrl(target.toString());
        }
      } else if (failed == null && !retryingCas) {
        await controller!.reload();
      } else {
        final headers =
            target.scheme == entry.scheme &&
                target.host == entry.host &&
                target.port == entry.port
            ? BrowserPageConfiguration.navigationHeaders(
                _request,
                windows: Platform.isWindows,
              )
            : null;
        await controller!.loadUrl(
          urlRequest: URLRequest(url: target, headers: headers),
        );
      }
    } catch (_) {
      if (mounted && revision == _navigationRevision) {
        _showLoadFailure(
          '暂时无法打开页面，请稍后重试',
          failed ?? WebResourceRequest(url: target, isForMainFrame: true),
        );
      }
    }
  }

  bool _isCasCallback(WebUri url) =>
      url.queryParameters.keys.any((name) => name.toLowerCase() == 'ticket');

  void _beginRetry(WebUri target) {
    if (Platform.isAndroid || Platform.isIOS) _clearWebDocument();
    _stoppedBeforeCreation = false;
    _navigationErrorTimer?.cancel();
    _navigationRevision++;
    _navigationTarget = target;
    _currentUrl = target.toString();
    _loadError = null;
    _failedRequest = null;
    _preparationFailed = false;
    _pageLoading = true;
    _pageLoaded = false;
    _progress = 0;
  }

  Future<void> _handleBack({bool closeGroup = false, bool historyFirst = false}) async {
    if (_backingOut) return;
    _backingOut = true;
    try {
      if (historyFirst) {
        await _endMobileEditing();
        if (!mounted || !widget.showPaneChrome) return;
        final controller = _controller;
        if (_transferredBackUrl != null || widget.onBackToOpener != null) {
          await _goBack();
          return;
        }
        if (controller != null && await _travelHistory(controller, -1)) return;
        if (!mounted || !widget.showPaneChrome || controller != _controller) return;
      }
      // Cookie capture uses the shared store, not this WebView's lifetime.
      // Preserve it in the background instead of blocking the close gesture.
      // A slow platform readback must not delay the start of the pop.
      unawaited(_prepareExitFrame());
      unawaited(_captureSession());
      if (!historyFirst) {
        if (Platform.isAndroid && View.of(context).viewInsets.bottom == 0) {
          // Dispatch clearFocus before the reverse transition. With no IME
          // inset there is no keyboard layout to settle before moving.
          unawaited(_endMobileEditing());
        } else {
          await _endMobileEditing();
        }
      }
      if (!mounted || !widget.showPaneChrome) return;
      await (closeGroup ? widget.onCloseGroup ?? widget.onBack : widget.onBack)();
    } finally {
      _backingOut = false;
      if (mounted && _exitFrame.value != null) {
        final old = _exitFrame.value;
        _exitFrame.value = null;
        old?.dispose();
      }
    }
  }

  Future<void> _endMobileEditing() async {
    if (!Platform.isIOS && !Platform.isAndroid) return;
    FocusManager.instance.primaryFocus?.unfocus(
      disposition: UnfocusDisposition.scope,
    );
    try {
      // Flutter's FocusManager cannot resign WKContentView's first responder.
      // Start UIKit's own dismissal before the page moves/disposes; don't wait
      // for a timer or for the keyboard animation to finish.
      await _controller?.clearFocus();
    } on MissingPluginException {
      // Older hosts may not expose the WebView focus method.
    } on PlatformException {
      // The platform view may already be closing.
    }
  }

  Future<void> _captureSession() async {
    if (Platform.isWindows) return;
    try {
      await widget.sessionBridge.capture(_request);
    } catch (_) {
      // A page can be closed while its platform cookie store is still busy.
    }
  }

  Future<void> _goForward() async {
    if (!_canGoForward) return;
    final windowsController = _windowsController;
    if (windowsController != null) {
      await windowsController.goForward();
      return;
    }
    final controller = _controller;
    if (controller == null) return;
    if (await _travelHistory(controller, 1)) return;
    final next = _transferredForwardUrl;
    if (next == null) return;
    _transferredBackUrl = Uri.tryParse(_currentUrl);
    _transferredForwardUrl = null;
    await controller.evaluateJavascript(
      source: 'window.location.replace(${jsonEncode(next.toString())})',
    );
    await _updateHistoryState();
  }

  void _reload() {
    unawaited(_retry());
  }

  void _stopLoading() {
    if (_standaloneAndroidPage && !_webViewInstantiated) {
      _stoppedBeforeCreation = true;
    }
    final windowsController = _windowsController;
    if (windowsController != null) {
      unawaited(windowsController.stop());
    } else {
      unawaited(_controller?.stopLoading() ?? Future<void>.value());
    }
    if (mounted) {
      setState(() {
        _progress = 100;
        _pageLoading = false;
      });
    }
  }

  String _displayError(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '').trim();
    return message.isEmpty ? '暂时无法打开页面，请稍后重试' : message;
  }
}
