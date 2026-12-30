import '../../data/app_models.dart';
import '../../data/developer_api_config.dart';
import 'dart:io';

class WebPageRequest {
  const WebPageRequest({
    required this.url,
    required this.title,
    required this.backTitle,
    required this.studentId,
    required this.partition,
    this.rawUrl,
    this.userAgent,
    this.webToken,
    this.requestHeaders = const <String, String>{},
    this.formData = const <String, String>{},
    this.courseSystem2Password,
    this.physicsCasPassword,
    this.campusPortalLogin = const <String, String>{},
    this.counselorEvaluation,
    this.enableMutualEvaluation = false,
    this.waitForMutualEvaluationState = false,
    this.enablePhysicalExperimentRecovery = false,
    this.enableSmartWorkRecovery = false,
    this.enableMobileApplicationRecovery = false,
    this.useMobilePortalContainer = false,
    this.openChaoxingLearningSpace = false,
    this.authorizationHosts,
    this.initialBackUrl,
    this.preferMobileLayout,
  });

  static const browserStartUrl =
      'https://start.ecjtu.invalid/browser/new-tab.html';
  static const browserStartTitle = '新标签页';
  static const browserScheme = 'huazhu';
  static const campusPortalAuthorizationHosts = {
    'campus.invalid',
  };

  static Uri browserLibraryUrl({required bool downloads, required bool dark}) {
    final query = <String, String>{if (dark) 'theme': 'dark'};
    return Uri.https(
      'start.ecjtu.invalid',
      downloads ? '/browser/downloads.html' : '/browser/library.html',
      query.isEmpty ? null : query,
    );
  }

  static bool isBrowserStart(String? url) {
    final parts = url?.split('#');
    if (parts == null ||
        (parts.length > 1 &&
            (parts.length != 2 || !parts[1].startsWith('shortcut=')))) {
      return false;
    }
    return parts.first == browserStartUrl ||
        parts.first == '$browserStartUrl?theme=dark';
  }

  static bool isPrivateStart(String url, {required bool incognito}) =>
      incognito && (url.isEmpty || url == 'about:blank' || isNativeNewTab(url));

  static bool isCampusOrLoopbackHttp(String? address) {
    final uri = Uri.tryParse(address ?? '');
    if (uri == null || uri.scheme != 'http' || uri.userInfo.isNotEmpty) return false;
    final host = uri.host.toLowerCase();
    return const {'localhost', 'campus.invalid'}.contains(host) ||
        InternetAddress.tryParse(host)?.isLoopback == true;
  }

  static const _browserPages = {
    'history': ('历史记录', '/browser/library.html'),
    'downloads': ('下载记录', '/browser/downloads.html'),
    'extensions': ('扩展程序', '/browser/extensions.html'),
    'settings': ('设置', '/browser/settings.html'),
    'newtab': (browserStartTitle, '/browser/new-tab.html'),
  };
  static const _newTabHosts = {
    'new-tab-page',
    'new-tab-page-third-party',
    'new-tab-page-incognito',
    'local-ntp',
  };
  static final _internalScheme = RegExp(
    r'^(?:huazhu|browser|chrome(?:-[a-z0-9-]+)?|chromewebdata|devtools|edge|'
    r'about|view-source|javascript|data|file|blob|filesystem)\s*:',
    caseSensitive: false,
  );
  static final _pagePrefix = RegExp(
    r'^(?:huazhu|browser)://([a-z]+)(?=[/?#]|$)',
    caseSensitive: false,
  );
  static final _internalTitleUrl = RegExp(
    r'\b(?:chrome(?:-[a-z0-9-]+)?|devtools|edge|browser)://[^\s<>"，。]*',
    caseSensitive: false,
  );

  static String? _browserPage(Uri? uri) {
    if (uri == null || uri.hasPort || uri.userInfo.isNotEmpty) return null;
    if (uri.scheme == 'https' && uri.host == 'start.ecjtu.invalid') {
      for (final page in _browserPages.entries) {
        if (uri.path == page.value.$2) return page.key;
      }
      return null;
    }
    if (const {'chrome', 'chrome-untrusted', 'chrome-search'}.contains(uri.scheme)) {
      if (_newTabHosts.contains(uri.host)) return 'newtab';
    } else if (uri.scheme != browserScheme && uri.scheme != 'browser') {
      return null;
    }
    return _browserPages.containsKey(uri.host) ? uri.host : null;
  }

  static bool isNativeNewTab(String? url) {
    final uri = url == null ? null : Uri.tryParse(url);
    return uri?.scheme != 'https' && _browserPage(uri) == 'newtab';
  }

  static String? browserLibraryTitle(String? address) {
    final page = _browserPage(address == null ? null : Uri.tryParse(address));
    return page == 'newtab' ? null : _browserPages[page]?.$1;
  }

  static String? browserLibraryAddress(String? address) {
    if (address == null) return null;
    final uri = Uri.tryParse(address);
    final page = _browserPage(uri);
    if (uri == null || page == null) return null;
    final local = uri.scheme == 'https';
    final path = local || uri.path.isEmpty ? '/' : uri.path;
    final query = uri.hasQuery && !(local && uri.query == 'theme=dark')
        ? '?${uri.query}' : '';
    final hash = uri.hasFragment ? '#${uri.fragment}' : '';
    return '$browserScheme://$page$path$query$hash';
  }

  static const _extensionAddress = 'chrome-extension://';
  static const _extensionDisplayAddress = '$browserScheme://extension/';
  static final _extensionId = RegExp(r'^[a-p]{32}(?=[/?#]|$)');
  static final _hiddenScheme = RegExp(
    r'^(?:chrome(?:-[a-z0-9-]+)?|edge|devtools|about|browser|huazhu|view-source):',
    caseSensitive: false,
  );

  static String? browserExtensionAddress(String address) {
    if (!address.toLowerCase().startsWith(_extensionAddress)) return null;
    final path = address.substring(_extensionAddress.length);
    return _extensionId.hasMatch(path) ? '$_extensionDisplayAddress$path' : null;
  }

  static String browserDisplayAddress(String address) {
    const source = 'view-source:';
    final prefix = address.startsWith(source) ? source : '';
    final url = address.substring(prefix.length);
    if (!_hiddenScheme.hasMatch(url) && !url.startsWith('https://start.ecjtu.invalid/')) {
      return address;
    }
    if (url.startsWith(_extensionDisplayAddress)) {
      return _extensionId.hasMatch(url.substring(_extensionDisplayAddress.length))
          ? address : '';
    }
    final display = browserLibraryAddress(url) ?? browserExtensionAddress(url);
    if (display != null) return '$prefix$display';
    return _hiddenScheme.hasMatch(url) ? '' : address;
  }

  static String browserDisplayTitle(String title) => title.replaceAllMapped(
    _internalTitleUrl,
    (match) => browserDisplayAddress(match[0]!),
  );

  static const searchEngines = {
    'baidu': ('百度', 'www.baidu.com', '/s', 'wd'),
    'bing': ('必应', 'www.bing.com', '/search', 'q'),
    'google': ('Google', 'www.google.com', '/search', 'q'),
    'duckduckgo': ('DuckDuckGo', 'duckduckgo.com', '/', 'q'),
    'sogou': ('搜狗', 'www.sogou.com', '/web', 'query'),
    'yahoo': ('Yahoo', 'search.yahoo.com', '/search', 'p'),
  };

  static Uri? searchAddress(String input, String engine) {
    if (input.trim().isEmpty) return null;
    final (_, host, path, parameter) = searchEngines[engine] ?? searchEngines['baidu']!;
    return Uri.https(host, path, {parameter: input.trim()});
  }

  static Uri? resolveAddressBarInput(
    String input, {
    required bool dark,
    String engine = 'baidu',
    bool nativeBrowser = false,
  }) {
    final text = input.trim();
    if (text.isEmpty) return null;
    if (_internalScheme.hasMatch(text.replaceAll(RegExp(r'[\r\n\t]'), ''))) {
      if (text.contains(RegExp(r'[\s\\]'))) return null;
      if (text.toLowerCase().startsWith(_extensionDisplayAddress)) {
        final path = text.substring(_extensionDisplayAddress.length);
        if (!_extensionId.hasMatch(path)) return null;
        return Uri.tryParse(nativeBrowser ? text : '$_extensionAddress$path');
      }
      final page = _pagePrefix.firstMatch(text)?[1]?.toLowerCase();
      if (!_browserPages.containsKey(page)) return null;
      final uri = Uri.tryParse(text);
      if (uri == null || uri.host != page) return null;
      return resolveBrowserLibraryAddress(uri, dark: dark, nativeBrowser: nativeBrowser);
    }
    final explicit = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(text);
    final address = Uri.tryParse(explicit ? text : 'https://$text');
    if (address != null && !text.contains(RegExp(r'\s')) &&
        const {'http', 'https'}.contains(address.scheme) &&
        address.userInfo.isEmpty && address.host.isNotEmpty &&
        (explicit || address.host.contains('.') ||
            address.host.contains(':') || address.host == 'localhost')) {
      return address;
    }
    if (explicit) return null;
    return searchAddress(text, engine);
  }

  static Uri? resolveBrowserLibraryAddress(
    Uri address, {
    required bool dark,
    bool nativeBrowser = false,
  }) {
    if ((address.scheme != browserScheme && address.scheme != 'browser') ||
        address.hasPort || address.userInfo.isNotEmpty) {
      return null;
    }
    final page = _browserPages[address.host];
    if (page == null) return null;
    if (nativeBrowser) {
      return address.replace(
        scheme: browserScheme,
        path: address.path.isEmpty ? '/' : address.path,
      );
    }
    if (address.path.isNotEmpty && address.path != '/') return null;
    final local = Uri.https('start.ecjtu.invalid', page.$2);
    return local.replace(
      query: address.hasQuery ? address.query : (dark ? 'theme=dark' : null),
      fragment: address.hasFragment ? address.fragment : null,
    );
  }

  static Uri browserSettingsUrl({required bool dark}) => Uri.https(
    'start.ecjtu.invalid', '/browser/settings.html', dark ? {'theme': 'dark'} : null,
  );

  factory WebPageRequest.browserStart(String studentId, {bool dark = false}) =>
      WebPageRequest.browserNavigation(
        Uri.parse(dark ? '$browserStartUrl?theme=dark' : browserStartUrl),
        studentId,
      );

  bool get usesBrowserAcademicSession =>
      partition == SessionPartition.jwxt &&
      authorizationHosts?.contains(url.host) == true &&
      isAcademicBrowserUrl(url);

  static bool isAcademicRoot(Uri url) =>
      isAcademicBrowserUrl(url) &&
      const {'', '/', '/sample/b5c52668e5'}.contains(url.path);

  static bool isAcademicBrowserUrl(Uri url) =>
      url.scheme == 'https' &&
      url.host == 'campus.invalid' &&
      url.port == 443 &&
      url.userInfo.isEmpty;

  factory WebPageRequest.browserNavigation(
    Uri url,
    String studentId, {
    Uri? academicSignIn,
  }) {
    final academic = isAcademicBrowserUrl(url);
    return WebPageRequest(
      url: url,
      title: isBrowserStart(url.toString())
          ? browserStartTitle
          : browserLibraryTitle(url.toString()) ?? url.host,
      rawUrl: academicSignIn?.toString(),
      backTitle: '',
      studentId: studentId,
      partition: academic ? SessionPartition.jwxt : SessionPartition.cas,
      authorizationHosts: academic
          ? const {'campus.invalid'}
          : url.host == 'campus.invalid' &&
                const {'http', 'https'}.contains(url.scheme) &&
                const {80, 443, 8080}.contains(url.port) &&
                url.userInfo.isEmpty
          ? campusPortalAuthorizationHosts
          : const {},
    );
  }

  static String get mobileApplicationMarker =>
      'weishao(${DeveloperApiConfig.activeMobileValue('version')}) wsi18n(zh)';

  static String get mobileApplicationUserAgent {
    if (Platform.isWindows) return '$desktopWindowsUserAgent $mobileApplicationMarker';
    final configured =
        DeveloperApiConfig.activeMobileValue('web_user_agent').isNotEmpty
        ? DeveloperApiConfig.activeMobileValue('web_user_agent')
        : DeveloperApiConfig.activeMobileValue('user_agent');
    return configured.replaceFirst(
      DeveloperApiConfig.defaultMobileVersion,
      DeveloperApiConfig.activeMobileValue('app_version'),
    );
  }

  static const desktopWindowsUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/146.0.0.0 Safari/537.36';

  static Map<String, String> get mobileApplicationHeaders => <String, String>{
    'X-Requested-With': DeveloperApiConfig.activeMobileValue(
      'x_requested_with',
    ),
  };

  final Uri url;
  final String title;
  final String backTitle;
  final String studentId;
  final SessionPartition partition;

  /// The exact directory-provided URL used for the first navigation.
  ///
  /// The parsed [url] remains available for host and scheme handling, but a
  /// dynamic application must not lose query encoding or parameter ordering
  /// before its server-side routing has run.
  final String? rawUrl;
  final String? userAgent;
  final String? webToken;
  final Map<String, String> campusPortalLogin;
  final Map<String, String> requestHeaders;
  final Map<String, String> formData;
  final String? courseSystem2Password;
  final String? physicsCasPassword;
  final ({String id, bool submit})? counselorEvaluation;
  final bool enableMutualEvaluation;
  final bool waitForMutualEvaluationState;
  final bool enablePhysicalExperimentRecovery;
  final bool enableSmartWorkRecovery;
  final bool enableMobileApplicationRecovery;
  String? get portalRecoveryOwner =>
      enableMobileApplicationRecovery && partition == SessionPartition.cas
          ? studentId : null;
  final bool useMobilePortalContainer;
  final bool openChaoxingLearningSpace;

  /// When set, only the request's partition seeds the browser and only these
  /// authorization hosts receive application-managed cookies.
  final Set<String>? authorizationHosts;

  bool allowsBrowserAuthorization(Uri target) =>
      authorizationHosts?.contains(target.host) ?? true;

  bool allowsCookieDomain(String domain) =>
      authorizationHosts?.any(
        (host) => host == domain || host.endsWith('.$domain'),
      ) ??
      true;
  final Uri? initialBackUrl;
  final bool? preferMobileLayout;
  bool get useMobileLayout =>
      preferMobileLayout ??
      (isMobileApplication || partition == SessionPartition.smartWork);

  String get initialUrl {
    final value = rawUrl?.trim() ?? '';
    final original = value.isEmpty ? url.toString() : value;
    if (!DeveloperApiConfig.hasActiveCustomizations) return original;
    final parsed = Uri.tryParse(original);
    return parsed == null
        ? original
        : DeveloperApiConfig.rewrite(parsed).toString();
  }

  bool get isMobileApplication => userAgent != null;

  Map<String, String> get desktopRequestHeaders => Map.unmodifiable(
    Map<String, String>.fromEntries(
      requestHeaders.entries.where(
        (entry) => !entry.key.toLowerCase().startsWith('sec-ch-ua'),
      ),
    ),
  );

  WebPageRequest redirectedTo(
    Uri target, {
    String? refreshedWebToken,
    Uri? initialBackUrl,
  }) => WebPageRequest(
    url: target,
    title: title,
    backTitle: backTitle,
    studentId: studentId,
    partition: partition,
    userAgent: userAgent,
    webToken: refreshedWebToken ?? webToken,
    requestHeaders: requestHeaders,
    formData: formData,
    campusPortalLogin: campusPortalLogin,
    courseSystem2Password: courseSystem2Password,
    physicsCasPassword: physicsCasPassword,
    counselorEvaluation: counselorEvaluation,
    enableMutualEvaluation: enableMutualEvaluation,
    waitForMutualEvaluationState: waitForMutualEvaluationState,
    enablePhysicalExperimentRecovery: enablePhysicalExperimentRecovery,
    enableSmartWorkRecovery: enableSmartWorkRecovery,
    enableMobileApplicationRecovery: enableMobileApplicationRecovery,
    useMobilePortalContainer: useMobilePortalContainer,
    openChaoxingLearningSpace: openChaoxingLearningSpace,
    authorizationHosts: authorizationHosts,
    initialBackUrl: initialBackUrl ?? this.initialBackUrl,
    preferMobileLayout: preferMobileLayout,
  );

  bool get hasCourseSystem2Credentials =>
      courseSystem2Password?.isNotEmpty == true;
}
