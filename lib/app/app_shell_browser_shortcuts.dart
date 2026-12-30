part of 'app_shell.dart';

extension _AppShellBrowserLogin on _AppShellState {
  Future<void> _handleCefSignIn(Map event) {
    final revision = _authenticationRevision;
    return handleBrowserSignIn(_runtime, event,
        () => mounted && revision == _authenticationRevision && _settings.browserAutoSignIn,
        _prepareAcademicBrowserAuthorization);
  }

  Future<void> _syncCampusSession(AccountIdentity account, int revision,
      Set<SessionPartition> ready) async {
    bool current() => mounted && _usesCefBrowser && !_settings.offlineMode &&
        !_runtime.isDemoAccount && revision == _authenticationRevision &&
        _runtime.activeAccount?.studentId == account.studentId &&
        _runtime.activeAccount?.authMode == account.authMode;
    await syncCampusSession(_runtime, account, ready, current);
  }

  Future<void> _installBrowserLogin(
    String studentId,
    Uri url,
    InAppWebViewController controller,
    bool Function() documentIsCurrent,
    Future<bool> Function(WebPageRequest, Future<bool> Function()) navigate,
  ) async {
    final account = _runtime.activeAccount;
    if (account == null || account.studentId != studentId) return;
    final revision = _authenticationRevision;
    bool accountIsCurrent() =>
        mounted &&
        revision == _authenticationRevision &&
        _runtime.activeAccount?.studentId == studentId &&
        _runtime.activeAccount?.authMode == account.authMode;
    await BrowserLogin.install(
      controller: controller,
      url: url,
      account: account,
      isCurrent: () => accountIsCurrent() && documentIsCurrent(),
      enabled: () async {
        if (controller.platform case final WindowsInAppWebViewController windows) {
          return windows.browserAutoSignIn();
        }
        return _settings.browserAutoSignIn;
      },
      password: (mode) => _runtime.authentication.readSavedPassword(studentId, mode),
      academicAuthorization: () => _prepareAcademicBrowserAuthorization(account),
      navigate: navigate,
    );
  }
}

extension _AppShellBrowserShortcuts on _AppShellState {
  Map<String, Object?>? _registerCefApplicationPage(WebPageRequest request, int revision) {
    final origins = _cefApplicationOrigins(request);
    final portal = request.partition == SessionPartition.cas &&
        (request.url.host == EcjtuEndpoints.portalHome().host ||
         request.openChaoxingLearningSpace);
    if (!portal && !request.useMobileLayout && !request.enableSmartWorkRecovery &&
        !request.enablePhysicalExperimentRecovery && !request.enableMobileApplicationRecovery &&
        request.webToken == null && request.userAgent == null &&
        request.requestHeaders.isEmpty && request.formData.isEmpty &&
        request.campusPortalLogin.isEmpty && !request.hasCourseSystem2Credentials &&
        !request.enableMutualEvaluation && request.counselorEvaluation == null) return null;
    _cefApplicationPages.removeWhere((_, page) => page.revision != revision);
    final random = math.Random.secure();
    final key = List.generate(24, (_) => random.nextInt(256))
        .map((value) => value.toRadixString(16).padLeft(2, '0')).join();
    _cefApplicationPages[key] = _CefApplicationPage(request, revision, portal);
    return _cefApplicationPayload(request, key, origins);
  }

  Set<String> _cefApplicationOrigins(WebPageRequest request) {
    final target = Uri.parse(request.initialUrl);
    return {
      target.origin,
      request.url.origin,
      if (request.authorizationHosts case final hosts?)
        for (final host in hosts) Uri.https(host).origin,
      if (request.enablePhysicalExperimentRecovery) ...{
        EcjtuEndpoints.casOrigin.origin,
        EcjtuEndpoints.mobileOrigin.origin,
        EcjtuEndpoints.physicsExperimentOfficial.origin,
      },
      if (request.partition == SessionPartition.smartWork)
        EcjtuEndpoints.smartWorkAppOrigin.origin,
    };
  }

  Map<String, Object?> _withSidebarPresentation(Map<String, Object?> payload) {
    final key = payload['key'];
    final page = _cefApplicationPages[key];
    if (page == null) return payload;
    return _cefApplicationPayload(page.request, key as String,
        _cefApplicationOrigins(page.request), embedded: true);
  }

  Map<String, Object?> _cefApplicationPayload(
    WebPageRequest request, String key, Set<String> origins, {
    bool embedded = false,
  }) {
    final sources = [
      if (request.enableMutualEvaluation) '''
        if (location.origin === 'https://campus.invalid') {
          window.flutter_inappwebview = {
            callHandler(name, state) {
              if (name === 'ecjtuMutualEvaluationState') {
                console.debug('ecjtu-page-$key:' + state);
              }
            }
          };
        }
      ''',
      if (request.enablePhysicalExperimentRecovery && request.isMobileApplication)
        "document.addEventListener('DOMContentLoaded', () => { ${WebPageScripts.physicsMobilePortalLogin} }, {once:true});",
      if (request.useMobileLayout && !request.isMobileApplication)
        WebPageScripts.mobileViewport,
      ...BrowserPageConfiguration.scriptSources(request, embedded: embedded, windows: true, separateEvaluation: true),
      ..._runtime.webSessionBridge.identityScriptSources(request),
    ];
    return {
      'key': key,
      if (request.waitForMutualEvaluationState) 'waitForEvaluation': true,
      if (request.isMobileApplication &&
          request.userAgent == WebPageRequest.mobileApplicationUserAgent)
        'userAgentSuffix': WebPageRequest.mobileApplicationMarker,
      if (request.userAgent != null) 'userAgent': request.userAgent,
      if (request.desktopRequestHeaders.isNotEmpty) 'headers': request.desktopRequestHeaders,
      if (request.desktopRequestHeaders.isNotEmpty) 'origins': origins.toList(),
      if (request.formData.isNotEmpty)
        'leaveScript': WebPageScripts.quickLeave(request.formData),
      if (request.counselorEvaluation case final mode?)
        'evaluationScript': '''
          window.flutter_inappwebview = {
            callHandler(name, state) { console.info('ecjtu-page-$key:' + state); }
          };
          ${WebPageScripts.counselorEvaluation(mode)}
        ''',
      'documentScript': '''
        (() => {
          if (!${jsonEncode(origins.toList())}.includes(location.origin)) return;
          ${sources.map((source) => '{\n$source\n}').join('\n')}
        })();
      ''',
    };
  }

  Future<void> _handleCefApplicationPage(Map<String, dynamic> envelope) async {
    final event = envelope['event'];
    if (event is! Map || event['method'] != 'ecjtu.applicationPage') return;
    final key = event['key'];
    final tab = event['tab'];
    final navigation = event['navigation'];
    if (key is! String || tab is! String || navigation is! int) return;
    final page = _cefApplicationPages[key];
    if (page == null || !mounted || page.revision != _authenticationRevision) return;
    if (event['kind'] == 'closed') {
      _cefApplicationPages.remove(key);
      return;
    }
    final value = event['value'];
    if (value is! String) return;
    final scope = {'tab': tab, 'key': key, 'navigation': navigation};
    try {
      if (event['kind'] == 'evaluation' && page.request.waitForMutualEvaluationState) {
        if (value == 'empty' || value == 'timeout') {
          await WindowsWebPane.developmentBrowserRequest('applicationClose', scope);
          if (mounted && page.revision == _authenticationRevision) {
            _showDataSyncMessage(page.request.counselorEvaluation != null
                ? '辅导员评价暂未开启'
                : value == 'empty' ? '学生互评尚未开始' : '无法确认学生互评状态，请稍后重试');
          }
        }
        return;
      }
      if (event['kind'] != 'loaded' || page.recovering) return;
      final current = Uri.tryParse(value);
      if (current == null) return;
      page.recovering = true;
      try {
        Future<void> navigate(Uri replacement) async {
          if (!mounted || page.revision != _authenticationRevision) return;
          final updated = _runtime.webSessionBridge.currentCredentials(page.request);
          await WindowsWebPane.developmentBrowserRequest('applicationNavigate', {
            ...scope,
            'url': replacement.toString(),
            'cookies': _cefBrowserCookies(updated, replacement),
            'application': _cefApplicationPayload(updated, key, {
              ..._cefApplicationOrigins(updated),
              replacement.origin,
            }),
          });
        }

        if (page.portal && !page.request.enableMobileApplicationRecovery && !page.portalRetried &&
            current.origin == EcjtuEndpoints.casOrigin.origin &&
            current.path == '/local/route1') {
          page.portalRetried = true;
          await _runtime.authentication.ensureCasPortalSession(page.request.studentId, force: true);
          await navigate(Uri.parse(page.request.initialUrl));
          return;
        }
        page.load = navigate;
        page.recovery ??= BrowserNavigationRecovery(
          request: () => page.request,
          load: (target) => page.load!(target),
          physicalNavigation: page.request.enablePhysicalExperimentRecovery
              ? _runtime.recoverPhysicsNavigation : null,
          smartWorkNavigation: page.request.enableSmartWorkRecovery
              ? _runtime.recoverSmartWorkNavigation : null,
          mobileApplicationNavigation: page.request.enableMobileApplicationRecovery
              ? (current, target, fallback) => _runtime.recoverMobileApplicationNavigation(
                  current, target, fallbackAttempted: fallback,
                  portalOwner: page.request.portalRecoveryOwner)
              : null,
        );
        await page.recovery!.recover(current);
      } finally {
        page.recovering = false;
      }
    } on PlatformException {
      // The current document or browser can change while authorization runs.
    } catch (error) {
      if (mounted && page.revision == _authenticationRevision) {
        _showDataSyncMessage(_errorText(error));
      }
    }
  }

  bool get _browserDarkMode => switch (_settings.themeMode) {
    AppThemeMode.dark => true,
    AppThemeMode.light => false,
    AppThemeMode.system =>
      View.of(context).platformDispatcher.platformBrightness == Brightness.dark,
  };
  BrowserShortcuts? get _browserShortcuts {
    final account = _runtime.activeAccount;
    return !Platform.isWindows || account == null || _runtime.isDemoAccount
        ? null
        : BrowserShortcuts(
            '${account.studentId}.${account.authMode.name}',
            account.authMode,
          );
  }

  BrowserShortcut _catalogShortcut(
    MobileApplication application, {
    required bool campus,
  }) {
    final source = campus
        ? 'campus.${application.source}'
        : 'mobile.${application.source}';
    final item = BrowserShortcut(application.id, application.name, 'grid', source: source);
    return BrowserShortcut(
      application.id,
      application.name,
      'grid',
      source: source,
      launchUrl: campus &&
              application.source == CampusApplicationDirectory.portalSource
          ? application.url
          : BrowserShortcuts.publicCatalogAddress(item, application),
    );
  }

  BrowserShortcut? _shortcutForAppPage(WebPageRequest request) {
    if (request.backTitle.isEmpty) return null;
    if (request.openChaoxingLearningSpace) return BrowserShortcut.learning;
    if (request.enablePhysicalExperimentRecovery) {
      return BrowserShortcut.defaults.firstWhere((entry) => entry.id == 'physics');
    }
    final url = request.url;
    if (WebPageRequest.isAcademicRoot(url) ||
        url == EcjtuEndpoints.jwxtDcpLogin()) return BrowserShortcut.academic;
    if (!{'http', 'https'}.contains(url.scheme) ||
        url.host.isEmpty || url.userInfo.isNotEmpty ||
        BrowserShortcuts.isAuthorizationPage(url) ||
        url.host == 'start.ecjtu.invalid') return null;
    final sensitive = RegExp(
      r'token|ticket|secret|password|credential|session|verify|signature|^code$|^skey$|^auth',
      caseSensitive: false,
    );
    final parameters = Map<String, List<String>>.of(url.queryParametersAll)
      ..removeWhere((key, _) => sensitive.hasMatch(key));
    final entryUrl = url.removeFragment().replace(
      queryParameters: parameters.isEmpty ? null : parameters,
      query: parameters.isEmpty ? '' : null,
    );
    final fragment = url.fragment;
    final stableUrl = fragment.startsWith('/') && !sensitive.hasMatch(fragment)
        ? entryUrl.replace(fragment: fragment)
        : entryUrl;
    final address = stableUrl.toString();
    if (address.length > 470) return null;
    return BrowserShortcut(
      address, request.title, 'grid', source: 'web.${request.partition.name}',
    );
  }

  void _recordBrowserShortcut(BrowserShortcut shortcut) {
    final shortcuts = _browserShortcuts;
    if (shortcuts == null) return;
    final revision = _authenticationRevision;
    unawaited(() async {
      try {
        await shortcuts.record(shortcut);
        if (!_usesCefBrowser ||
            !mounted || revision != _authenticationRevision) return;
        final snapshot = await _browserShortcutSnapshot();
        if (snapshot == null || !mounted || revision != _authenticationRevision) {
          return;
        }
        await WindowsWebPane.developmentBrowserRequest(
          'syncShortcuts', {'shortcuts': snapshot},
        );
      } catch (_) {
        // The next browser startup reads the account's stored ranking.
      }
    }());
  }

  Future<String?> _browserShortcutSnapshot() async {
    final shortcuts = await _browserShortcuts?.ranked();
    return shortcuts == null ? null : base64UrlEncode(
      utf8.encode(jsonEncode([
        for (final item in shortcuts)
          {
            'key': item.key,
            'name': item.name,
            'icon': item.icon,
            if (_cefShortcutAddress(item) case final address?)
              'address': address.toString(),
          },
      ])),
    );
  }

  Uri? _cefShortcutAddress(BrowserShortcut shortcut) {
    final uri = BrowserShortcuts.publicCatalogAddress(shortcut) ?? shortcut.launchUrl ??
        (shortcut.source.startsWith('web.') ? Uri.tryParse(shortcut.id) : null) ??
        switch (shortcut.key) {
          'builtIn:academic' => EcjtuEndpoints.jwxtIndex(),
          'builtIn:portal' => EcjtuEndpoints.portalHome(),
          'builtIn:hall' => Uri.http('campus.invalid', '/sample/c4f89aaec3',
              {'path': '/sample/df07d35bf6', 'p': 'hjdHome'}),
          'builtIn:learning' => EcjtuEndpoints.chaoxingSsoEcjtu(),
          'builtIn:smart-work' => EcjtuEndpoints.smartWorkAppUrl,
          'builtIn:physics' => EcjtuEndpoints.physicsExperimentOfficial,
          'builtIn:card' => Uri.https('campus.invalid', '/'),
          'builtIn:software' => Uri.https('campus.invalid', '/'),
          _ => null,
        };
    if (uri == null || uri.userInfo.isNotEmpty ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        (uri.host != 'campus.invalid' && !uri.host.endsWith('.campus.invalid') &&
          uri.origin != EcjtuEndpoints.chaoxingSsoOrigin.origin) ||
        uri.queryParameters.keys.any(RegExp(
          r'token|ticket|secret|session|verify|signature|^code$|password',
          caseSensitive: false,
        ).hasMatch)) return null;
    return uri;
  }

  List<Map<String, Object?>> _cefBrowserCookies(WebPageRequest request, Uri target) =>
      browserCookies(_runtime, request, target);

  Future<void> _openDevelopmentBrowserShortcut(int browser, String message) async {
    final Object? incoming;
    try {
      incoming = jsonDecode(message);
    } on FormatException {
      return;
    }
    if (incoming is! Map || incoming['key'] is! String ||
        incoming['tab'] is! int || incoming['request'] is! int) return;
    final revision = _authenticationRevision;
    String? url;
    List<Map<String, Object?>> cookies = const [];
    String? learningRedirect;
    Map<String, Object?>? application;
    try {
      final shortcut = await _browserShortcuts?.find(incoming['key'] as String);
      if (shortcut != null && mounted && revision == _authenticationRevision) {
        final request = await _resolveBrowserShortcut(shortcut, cef: true);
        if (request != null && mounted && revision == _authenticationRevision) {
          final sensitive = RegExp(
            r'token|ticket|secret|session|verify|signature|^code$|password',
            caseSensitive: false,
          );
          for (final target in [Uri.tryParse(request.initialUrl), request.url]) {
            if (target == null || target.userInfo.isNotEmpty ||
                !const {'https', 'http'}.contains(target.scheme) ||
                target.host.isEmpty ||
                (target.queryParameters.keys.any(sensitive.hasMatch) &&
                  !BrowserShortcuts.isPreparedMobileTarget(shortcut, request, target) &&
                  !(target.origin == EcjtuEndpoints.mobileOrigin.origin &&
                    target.path == '/oauth/authorize' &&
                    (request.isMobileApplication ||
                     request.enablePhysicalExperimentRecovery)))) {
              continue;
            }
            url = target.toString();
            cookies = _cefBrowserCookies(request, target);
            if (request.openChaoxingLearningSpace) {
              learningRedirect = BrowserNavigationRecovery.learningSpaceRedirect;
            }
            application = _registerCefApplicationPage(request, revision);
            if (application != null && WindowsClose.nativeBrowserAttached.value) {
              application = _withSidebarPresentation(application);
            }
            break;
          }
        }
      }
    } finally {
      if (mounted && revision == _authenticationRevision) {
        await WindowsWebPane.replyToDevelopmentBrowser(browser, jsonEncode({
          'tab': incoming['tab'],
          'request': incoming['request'],
          'url': url,
          'cookies': cookies,
          if (learningRedirect != null) 'learningRedirect': learningRedirect,
          if (application != null) 'application': application,
        }));
      }
    }
  }

  Future<WebPageRequest?> _resolveBrowserShortcut(
    BrowserShortcut shortcut, {bool cef = false}
  ) async {
    final account = _runtime.activeAccount;
    if (account == null ||
        _browserShortcuts?.allows(shortcut) != true ||
        _blockOfflineNetworkAction()) return null;
    bool current() =>
        mounted &&
        _runtime.activeAccount?.studentId == account.studentId &&
        _runtime.activeAccount?.authMode == account.authMode;
    try {
      var request = shortcut.source == 'builtIn'
          ? await _prepareBuiltInShortcut(shortcut, account, cef: cef)
          : shortcut.source.startsWith('web.')
          ? await _prepareAppPageShortcut(shortcut, account)
          : await _prepareCatalogShortcut(shortcut, current);
      if (request == null || !current()) return null;
      final academicShortcut = shortcut.key == BrowserShortcut.academic.key;
      if (CampusApplicationDirectory.isHallAttachment(request.url)) {
        final bytes = await _runtime.loadCampusAttachment(request);
        if (current()) await saveNativeDocument(bytes, request.title);
        return null;
      }
      if (WebPageRequest.isAcademicBrowserUrl(request.url) &&
          request.rawUrl == null &&
          !academicShortcut) {
        final url = request.url;
        final bridge = _runtime.webSessionBridge;
        request = WebPageRequest.browserNavigation(url, account.studentId);
        if (!await bridge.hasVerifiedAcademicBrowserSession(account.studentId, account.authMode)) {
          if (!current()) return null;
          if (_runtime.jwxtSessionAvailable) {
            await bridge.prepare(request);
          } else if (WebPageRequest.isAcademicRoot(url) &&
              account.authMode == AuthMode.cas &&
              await bridge.hasCampusBrowserGrant(account.studentId)) {
            request = WebPageRequest.browserNavigation(
              url,
              account.studentId,
              academicSignIn: EcjtuEndpoints.jwxtDcpLogin(),
            );
          } else {
            if (!current()) return null;
            await _prepareBrowserVisitAuthorization(request);
          }
        }
        if (!current()) return null;
      }
      _recordBrowserShortcut(
        shortcut.source == 'campus.${CampusApplicationDirectory.portalSource}'
            ? BrowserShortcut(shortcut.id, shortcut.name, shortcut.icon,
                source: shortcut.source, launchUrl: request.url)
            : shortcut,
      );
      return request;
    } catch (error) {
      if (current()) _showDataSyncMessage(_errorText(error));
      return null;
    }
  }

  Future<WebPageRequest> _prepareAppPageShortcut(
    BrowserShortcut shortcut, AccountIdentity account,
  ) async {
    final url = Uri.parse(shortcut.id);
    final partition = SessionPartition.values.byName(shortcut.source.substring(4));
    if (partition == SessionPartition.smartWork) {
      return _runtime.prepareSmartWorkPage(
        url, title: shortcut.name, reuseStoredIdentity: true,
      );
    }
    if (partition == SessionPartition.mobilePortal) {
      return _runtime.prepareMobileApplication(MobileApplication.fromJson({
        'app_id': shortcut.id,
        'app_name': shortcut.name,
        'app_url': shortcut.id,
        'requires_portal_session': true,
      }));
    }
    return WebPageRequest(
      url: url, title: shortcut.name, backTitle: '',
      studentId: account.studentId, partition: partition,
    );
  }

  Future<WebPageRequest?> _prepareCatalogShortcut(
    BrowserShortcut shortcut,
    bool Function() current,
  ) async {
    final direct = BrowserShortcuts.publicCatalogAddress(shortcut);
    if (direct != null && current()) {
      return WebPageRequest.browserNavigation(direct, _runtime.activeAccount!.studentId);
    }
    final campus = shortcut.source.startsWith('campus.');
    final source = shortcut.source.substring(shortcut.source.indexOf('.') + 1);
    final launchUrl = shortcut.launchUrl;
    if (campus &&
        source == CampusApplicationDirectory.portalSource &&
        launchUrl != null &&
        const {'http', 'https'}.contains(launchUrl.scheme) &&
        launchUrl.host == EcjtuEndpoints.portalHome().host &&
        const {80, 443}.contains(launchUrl.port) &&
        launchUrl.userInfo.isEmpty &&
        launchUrl.path == '/local/route2' &&
        launchUrl.queryParameters['appid'] == shortcut.id &&
        current()) {
      return WebPageRequest.browserNavigation(
        launchUrl,
        _runtime.activeAccount!.studentId,
      );
    }
    Future<List<MobileApplication>> load({bool offline = false}) => campus
        ? _runtime.loadCampusApplications(offline: offline)
        : _runtime.loadMobileApplications(offline: offline);
    MobileApplication? find(List<MobileApplication> entries) => entries
        .where((entry) => entry.id == shortcut.id && entry.source == source)
        .firstOrNull;
    final app =
        find(await load(offline: true)) ??
        (current() ? find(await load()) : null);
    if (app == null || !current()) return null;
    final publicUrl = BrowserShortcuts.publicCatalogAddress(shortcut, app);
    if (publicUrl != null) {
      return WebPageRequest.browserNavigation(publicUrl, _runtime.activeAccount!.studentId);
    }
    if (campus) return _runtime.prepareCampusApplication(app);
    if (app.source == 'smart-work') {
      return _runtime.prepareSmartWorkPage(app.url, title: app.name);
    }
    return _runtime.prepareMobileApplication(app);
  }

  Future<WebPageRequest> _prepareNetworkTeaching(
    AccountIdentity account,
  ) async {
    bool current() =>
        _runtime.activeAccount?.studentId == account.studentId &&
        _runtime.activeAccount?.authMode == account.authMode;
    final mobile = account.authMode == AuthMode.mobile;
    Future<List<MobileApplication>> load({bool offline = false}) => mobile
        ? _runtime.loadMobileApplications(offline: offline)
        : _runtime.loadCampusApplications(offline: offline);
    MobileApplication? find(List<MobileApplication> entries) {
      for (final entry in entries) {
        final name = entry.name.replaceAll(RegExp(r'\s+'), '');
        if (name == '网络教学' || name == '网络教学平台') return entry;
      }
      return null;
    }

    final entry =
        find(await load(offline: true)) ??
        (current() ? find(await load()) : null);
    if (!current()) throw StateError('当前账户已变更');
    if (entry == null) throw StateError('当前应用目录没有网络教学入口');
    return mobile
        ? _runtime.prepareMobileApplication(entry)
        : _runtime.prepareCampusApplication(entry);
  }

  Future<WebPageRequest> _prepareBuiltInShortcut(
    BrowserShortcut shortcut,
    AccountIdentity account, {bool cef = false}
  ) async {
    if (shortcut.id == 'academic') {
      if (account.authMode == AuthMode.mobile) {
        return _prepareMobileAcademicShortcut(account, useKnownEntry: true);
      }
      return WebPageRequest.browserNavigation(
        EcjtuEndpoints.jwxtIndex(),
        account.studentId,
        academicSignIn: account.authMode == AuthMode.cas
            ? EcjtuEndpoints.jwxtDcpLogin()
            : null,
      );
    }
    switch (shortcut.id) {
      case 'portal':
      case 'hall':
        if (cef && _runtime.webSessionBridge.hasStoredCampusGrant(account.studentId)) break;
        await _runtime.webSessionBridge.captureCampusCas(account.studentId);
        if (_runtime.activeAccount?.studentId != account.studentId ||
            _runtime.activeAccount?.authMode != account.authMode) {
          throw StateError('当前账户已变更');
        }
        await _runtime.authentication.ensureCasPortalSession(account.studentId);
        break;
      case 'network-teaching':
        return _prepareNetworkTeaching(account);
      case 'learning':
        return _runtime.prepareOnlineLearningPage(reuseStoredGrant: cef);
      case 'physics':
        return _runtime.preparePhysicsOfficialPage();
      case 'smart-work':
        return _runtime.prepareSmartWorkPage(
          EcjtuEndpoints.smartWorkAppUrl,
          title: shortcut.name,
          reuseStoredIdentity: cef,
        );
    }
    return WebPageRequest(
      url: switch (shortcut.id) {
        'portal' => EcjtuEndpoints.portalHome(),
        'hall' => Uri.http('campus.invalid', '/sample/c4f89aaec3', {
          'path': '/sample/df07d35bf6',
          'p': 'hjdHome',
        }),
        'card' => Uri.parse('https://campus.invalid/'),
        'software' => Uri.parse('https://campus.invalid/'),
        _ => throw StateError('入口已失效'),
      },
      title: shortcut.name,
      backTitle: '',
      studentId: account.studentId,
      authorizationHosts: switch (shortcut.id) {
        'portal' || 'hall' => WebPageRequest.campusPortalAuthorizationHosts,
        _ => null,
      },
      partition: switch (shortcut.id) {
        'card' => SessionPartition.payment,
        _ => SessionPartition.cas,
      },
    );
  }

  Future<WebPageRequest> _prepareAcademicBrowserAuthorization(
    AccountIdentity account,
  ) async {
    if (account.authMode == AuthMode.mobile) {
      return _prepareMobileAcademicShortcut(account);
    }
    final request = WebPageRequest.browserNavigation(
      EcjtuEndpoints.jwxtIndex(),
      account.studentId,
    );
    await _prepareBrowserVisitAuthorization(request, force: true);
    return request;
  }

  Future<WebPageRequest> _prepareMobileAcademicShortcut(
    AccountIdentity account, {
    bool useKnownEntry = false,
  }) async {
    bool current() =>
        mounted &&
        _runtime.activeAccount?.studentId == account.studentId &&
        _runtime.activeAccount?.authMode == AuthMode.mobile;

    final redirect = EcjtuEndpoints.mobileApplicationRedirect(
      EcjtuEndpoints.jwxtDcpLogin(),
    );
    MobileApplication? find(List<MobileApplication> entries) {
      return entries.where((entry) {
        final url = entry.url;
        final target = Uri.tryParse(url.queryParameters['redirect_uri'] ?? '');
        return entry.launch.requiresPortalSession &&
            url.origin == EcjtuEndpoints.mobileOrigin.origin &&
            url.path == '/oauth/authorize' &&
            target == redirect;
      }).firstOrNull;
    }

    final fresh = _runtime.freshMobileApplications;
    final entry = (fresh == null ? null : find(fresh)) ??
        find(await _runtime.loadMobileApplications(offline: true)) ??
        (current() ? find(await _runtime.loadMobileApplications()) : null);
    if (!current()) throw StateError('当前账户已变更');
    if (entry == null) throw StateError('移动应用目录里暂时没有教务系统');
    return _runtime.prepareMobileApplication(
      entry,
      useKnownAcademicEntry: useKnownEntry,
    );
  }
}

class _CefApplicationPage {
  _CefApplicationPage(this.request, this.revision, this.portal);

  final WebPageRequest request;
  final int revision;
  final bool portal;
  bool portalRetried = false;
  bool recovering = false;
  Future<void> Function(Uri)? load;
  BrowserNavigationRecovery? recovery;
}
