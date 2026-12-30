import 'dart:io';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'web_page_request.dart';
import 'web_page_scripts.dart';
import 'desktop_site_presentation.dart';
import '../../app/app_edition.dart';
import '../../data/developer_api_config.dart';

class BrowserPageConfiguration {
  const BrowserPageConfiguration._();

  static ServerTrustAuthResponse? campusCertificateResponse(
    URLAuthenticationChallenge challenge,
  ) {
    final space = challenge.protectionSpace;
    final host = space.host.toLowerCase();
    final expired =
        Platform.isWindows ||
        (Platform.isAndroid && space.sslError?.code == SslErrorType.EXPIRED) ||
        ((Platform.isIOS || Platform.isAndroid) &&
            (space.sslCertificate?.validNotAfterDate?.isBefore(DateTime.now()) ?? false));
    final allow = expired && space.protocol?.toLowerCase() == 'https' &&
        (host == 'campus.invalid' || host.endsWith('.campus.invalid'));
    if (Platform.isIOS && !allow) return null;
    return ServerTrustAuthResponse(
      action: allow ? ServerTrustAuthResponseAction.PROCEED : ServerTrustAuthResponseAction.CANCEL,
    );
  }

  static Map<String, String> navigationHeaders(
    WebPageRequest request, {
    required bool windows,
  }) {
    final headers = Map<String, String>.of(
      windows || request.isMobileApplication
          ? request.desktopRequestHeaders
          : request.requestHeaders,
    );
    return headers;
  }

  static Map<String, String> containerNavigationHeaders(
    WebPageRequest request,
    Map<String, String>? incoming,
  ) {
    final headers = <String, String>{};
    void add(Map<String, String> values) {
      for (final entry in values.entries) {
        final name = entry.key.toLowerCase();
        if (name == 'cookie' ||
            name == 'user-agent' ||
            name == 'host' ||
            name.startsWith('sec-ch-ua'))
          continue;
        headers.removeWhere((key, _) => key.toLowerCase() == name);
        headers[entry.key] = entry.value;
      }
    }

    add(incoming ?? const {});
    // The launch referrer applies only to the first load. Redirects retain
    // their browser-generated referrer so the gateway sees the actual chain.
    add(
      Map.fromEntries(
        navigationHeaders(
          request,
          windows: false,
        ).entries.where((entry) => entry.key.toLowerCase() != 'referer'),
      ),
    );
    return headers;
  }

  static List<String> scriptSources(
    WebPageRequest request, {
    bool embedded = true,
    bool mobile = false,
    bool windows = false,
    bool separateEvaluation = false,
  }) {
    final sources = <String>[
      if (windows) DesktopSitePresentation.smartWork,
      if (windows && embedded) WebPageScripts.desktopScrollbars,
      if (mobile && !windows) WebPageScripts.mobileSelectPicker,
    ];
    final physicsPassword = request.physicsCasPassword;
    if (physicsPassword != null && physicsPassword.isNotEmpty) {
      sources.add(
        WebPageScripts.physicsCasLogin(
          request.studentId,
          physicsPassword,
          ios: Platform.isIOS,
        ),
      );
    }
    if (windows && embedded && !request.isMobileApplication) {
      sources.add(WebPageScripts.desktopPanePresentation);
    }
    if (windows && request.isMobileApplication) {
      sources.add(WebPageScripts.mobileViewport);
    }
    if (request.isMobileApplication) {
      sources.add(
        WebPageScripts.mobileApplicationRequestHeadersFor(
          DeveloperApiConfig.activeMobileValue('x_requested_with'),
        ),
      );
    }
    if (request.hasCourseSystem2Credentials) {
      sources.add(
        WebPageScripts.courseSystem2Credentials(
          studentId: request.studentId,
          password: request.courseSystem2Password!,
        ),
      );
    }
    final token = request.webToken?.trim() ?? '';
    if (token.isNotEmpty) {
      sources.add(WebPageScripts.smartWorkToken(token, request.studentId));
    }
    if (request.campusPortalLogin.isNotEmpty) {
      final payload = request.campusPortalLogin;
      sources.add(
        WebPageScripts.campusPortalLogin(
          account: payload['account'] ?? '',
          password: payload['password'] ?? '',
          ispSuffix: payload['ispSuffix'] ?? '',
        ),
      );
    }
    if (request.formData.isNotEmpty) {
      sources.add(WebPageScripts.quickLeave(request.formData));
    }
    if (request.counselorEvaluation case final mode? when !separateEvaluation) {
      sources.add(WebPageScripts.counselorEvaluation(mode));
    }
    if (request.enableMutualEvaluation) {
      sources.add(WebPageScripts.mutualEvaluation);
    }
    return sources;
  }

  static UnmodifiableListView<UserScript>? scripts(
    WebPageRequest request, {
    bool embedded = true,
    bool mobile = false,
    bool windows = false,
  }) {
    final sources = scriptSources(
      request,
      embedded: embedded,
      mobile: mobile,
      windows: windows,
    );
    if (sources.isEmpty) return null;
    return UnmodifiableListView(
      sources
          .map(
            (source) => UserScript(
              source: source,
              injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
              forMainFrameOnly: false,
              allowedOriginRules: const {'*'},
              contentWorld: ContentWorld.PAGE,
            ),
          )
          .toList(),
    );
  }

  static InAppWebViewSettings settings(
    WebPageRequest request, {
    required bool windows,
    bool mobileViewport = false,
  }) => InAppWebViewSettings(
    javaScriptEnabled: true,
    isInspectable: windows,
    upgradeKnownHostsToHTTPS: false,
    // The Android plugin implements suppression by navigating to about:blank.
    // That extra navigation races the next redirect and discards the failed URL.
    disableDefaultErrorPage: !Platform.isAndroid,
    useHybridComposition: false,
    domStorageEnabled: true,
    thirdPartyCookiesEnabled: true,
    supportMultipleWindows: windows,
    mixedContentMode: request.isMobileApplication
        ? MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW
        : null,
    javaScriptCanOpenWindowsAutomatically: true,
    useShouldOverrideUrlLoading: true,
    useOnLoadResource:
        !windows &&
        AppEdition.isDevelopment &&
        DeveloperApiConfig.isCampusPortalUri(request.url),
    useOnNavigationResponse:
        kDebugMode &&
        Platform.isIOS &&
        request.enablePhysicalExperimentRecovery,
    useWideViewPort: !(mobileViewport || request.isMobileApplication),
    loadWithOverviewMode: false,
    horizontalScrollBarEnabled: windows,
    verticalScrollBarEnabled: true,
    scrollbarFadingEnabled: !windows,
    disableHorizontalScroll: false,
    disableVerticalScroll: false,
    overScrollMode: Platform.isAndroid ? OverScrollMode.NEVER : null,
    alwaysBounceVertical: false,
    applicationNameForUserAgent: !windows && request.isMobileApplication
        ? WebPageRequest.mobileApplicationMarker
        : null,
    userAgent: windows
        ? (request.isMobileApplication
              ? request.userAgent ?? WebPageRequest.mobileApplicationUserAgent
              : WebPageRequest.desktopWindowsUserAgent)
        : Platform.isIOS && request.enablePhysicalExperimentRecovery
        ? WebPageRequest.mobileApplicationUserAgent
        : null,
  );
}
