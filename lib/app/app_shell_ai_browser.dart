part of 'app_shell.dart';

extension _AppShellAiBrowser on _AppShellState {
  bool get _aiOperating =>
      AiBridge.isMcpRequest ||
      AiActionInvocation.isActive ||
      AiAgentScope.current != null ||
      AiNetworkScope.currentTicket != null;

  bool get _chatInputFocused =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<AiChatPage>() !=
      null;

  void _registerAiBrowserControls(AiBridge bridge) {
    if (Platform.isWindows) {
      bridge.registerPlaywrightBrowser(
        readTabs: _playwrightTabs,
        refreshTabs: _refreshCefPlaywrightTabs,
        openUrl: _openPlaywrightUrl,
        openInDetachedWindow: _openPlaywrightDetachedUrl,
        detachTab: _detachPlaywrightTab,
        describeWindow: _playwrightWindowDetails,
        activateTab: _activatePlaywrightTab,
        closeTab: _closePlaywrightTab,
      );
    }
    List<AiBrowserTab> tabs({String? mobileId, bool activeOnly = false}) =>
        !RemoteFeatures.browser ? const <AiBrowserTab>[] : [
        if (mobileId == null && !activeOnly && _usesCefBrowser &&
            _cefPlaywrightRevision == _authenticationRevision)
          for (final tab in _cefPlaywrightTabs)
            if (!bridge.protectedBrowserTab(tab) && _cefPlaywrightWindows[tab.id]?['privateWindow'] != true &&
                tab.controller is CefPlaywrightController)
              AiBrowserTab(
                id: tab.id,
                title: tab.title,
                active: _cefPlaywrightWindows[tab.id]?['active'] == true,
                controls: (tab.controller as CefPlaywrightController).controls,
                select: () => _activatePlaywrightTab(tab.id),
                close: () => _closePlaywrightTab(tab.id),
                beforeBack: () {},
              ),
        for (final tab in _webPaneTabs)
          if ((mobileId == null || tab.aiId == mobileId) &&
              (!activeOnly || tab.id == _activeWebPaneTabId) &&
              tab.request.studentId == _runtime.activeAccount?.studentId)
          AiBrowserTab(
            id: tab.aiId,
            title: tab.pageTitle ?? tab.request.title,
            active: tab.id == _activeWebPaneTabId,
            controls: tab.localControls,
            select: () async {
              await _presentWebPaneTabForAi(tab.id);
              await WidgetsBinding.instance.endOfFrame;
            },
            close: () async {
              if (_webPaneTabs.length == 1) {
                await _closeLastWebPaneTab(tab.id);
              } else {
                _closeWebPaneTab(tab.id);
                await WidgetsBinding.instance.endOfFrame;
              }
            },
            beforeBack: () async {
              final feature = _aiBrowserFeature(tab.request);
              _aiAttribution?.bindPage(
                features: {
                  feature,
                  'authentication',
                  'mobile_session',
                  'academic_session',
                },
              );
            },
          ),
      ];

    _aiBrowserControls = AiAppBrowserControls(
      refresh: _refreshCefPlaywrightTabs,
      mobileOpen: Platform.isAndroid || Platform.isIOS ? (uri) async {
        final existing = _webPaneTabs.where((tab) =>
            tab.request.studentId == _runtime.activeAccount?.studentId &&
            (tab.localControls.snapshot['url'] ?? tab.request.initialUrl) == uri.toString()).firstOrNull;
        if (existing != null) {
          await _presentWebPaneTab(existing.id);
          if (existing.localControls.snapshot['loadFailed'] == true) {
            await WidgetsBinding.instance.endOfFrame;
            if (mounted && _activeWebPaneTabId == existing.id &&
                _runtime.activeAccount?.studentId == existing.request.studentId) {
              await existing.localControls.retryFailedGet(uri);
            }
          }
          return existing.aiId;
        }
        return (await _openPlaywrightUrl(uri)).id;
      } : null,
      readTabs: () => tabs(),
      readMobileTab: (id) => tabs(mobileId: id, activeOnly: id == null).firstOrNull,
    );
    for (final action in _aiBrowserControls!.actions()) {
      bridge.registerAction(action);
    }
  }

  List<AiPlaywrightTab> _playwrightTabs() {
    final studentId = _runtime.activeAccount?.studentId;
    if (!RemoteFeatures.browser || !mounted || studentId == null) return const [];
    return [
      if (_cefPlaywrightRevision == _authenticationRevision)
        ..._cefPlaywrightTabs.where(
          (tab) =>
              _cefPlaywrightWindows[tab.id]?['privateWindow'] != true ||
              AiAgentScope.current?.browserTask?.privateAccess == true,
        ),
      for (final tab in _webPaneTabs)
        if (tab.request.studentId == studentId && !tab.isDetached)
          _playwrightPaneTab(tab),
      for (final browser in _detachedWebBrowsers)
        if (browser.isOpen &&
            browser.automationListed &&
            !browser._docking &&
            browser.automationTab.request.studentId == studentId)
          (
            id: browser.automationTab.aiId,
            title:
                browser._automationTitle ?? browser.automationTab.request.title,
            url: (browser._visitedUri ?? browser.initialUri)?.toString() ?? '',
            window: 'detached',
            ready: browser._ready && browser.webViewController != null,
            present: () => _presentDetachedForAi(browser),
            controller: switch (browser.webViewController?.platform) {
              final WindowsInAppWebViewController controller => controller,
              _ => null,
            },
          ),
    ];
  }

  bool get _usesCefBrowser =>
      WindowsWebPane.hasNativeBrowser;

  bool _isCefPlaywrightTab(String id) =>
      _cefPlaywrightRevision == _authenticationRevision &&
      _cefPlaywrightControllers.containsKey(id);

  Future<void> _refreshCefPlaywrightTabs() async {
    if (!_usesCefBrowser || !mounted || _runtime.activeAccount == null) return;
    final revision = _authenticationRevision;
    final profile = _developmentBrowserProfile();
    List<dynamic> entries;
    try {
      await WindowsWebPane.claimDevelopmentBrowser(profile);
      if (!mounted || revision != _authenticationRevision) return;
      entries = await WindowsWebPane.developmentBrowserRequest('list') as List;
      if (AiAgentScope.current?.browserTask?.privateAccess == true) {
        final extra =
            await WindowsWebPane.developmentBrowserRequest('list', {
                  'privateWindow': true,
                })
                as List;
        entries = [...entries, ...extra];
      }
    } on PlatformException catch (error) {
      if (error.code != 'browser_not_running') rethrow;
      entries = const [];
    }
    if (!mounted || revision != _authenticationRevision) return;
    if (_cefPlaywrightRevision != revision) _cefPlaywrightControllers.clear();
    _cefPlaywrightRevision = revision;
    final tabs = entries.cast<Map<String, dynamic>>();
    _cefPlaywrightWindows = {
      for (final entry in tabs)
        entry['id'] as String: {
          'windowId': entry['windowId'],
          'active': entry['active'],
          for (final key in [
            'privateWindow',
            'pinned',
            'interaction',
            'openerId',
            'loading',
            'canGoBack',
          ])
            key: entry[key],
        },
    };
    _cefPlaywrightTabs = tabs.map(_cefPlaywrightTab).toList();
    for (final tab in _cefPlaywrightTabs) {
      final controller = tab.controller as CefPlaywrightController;
      if (controller.privateWindow) continue;
      final info = _cefPlaywrightWindows[tab.id]!;
      controller.controls.attach(
        owner: controller,
        read: () => {
          'ready': tab.ready,
          'loaded': tab.ready && info['loading'] != true,
          'loading': info['loading'],
          'canGoBack': info['canGoBack'],
        },
        back: () async {
          if (revision != _authenticationRevision)
            throw const AiToolException('account_changed', '当前账户已变化');
          await WindowsWebPane.developmentBrowserRequest('back', {
            'tab': tab.id,
            'expectedUrl': tab.url,
          });
        },
      );
    }
    _cefPlaywrightControllers.removeWhere(
      (id, _) => !_cefPlaywrightWindows.containsKey(id),
    );
  }

  AiPlaywrightTab _cefPlaywrightTab(Map<String, dynamic> data) {
    final id = data['id'] as String;
    final address = data['url'] as String;
    final title = data['title'] as String;
    return (
      id: id,
      title: title.isNotEmpty ? title : address,
      url: address,
      window: data['window'] as String,
      ready: data['ready'] == true,
      controller: _cefPlaywrightControllers.putIfAbsent(
        id,
        () => CefPlaywrightController(
          id,
          privateWindow: data['privateWindow'] == true,
        ),
      ),
      present: () => _presentCefPlaywrightTab(id),
    );
  }

  Future<void> _presentCefPlaywrightTab(String id) async {
    await WindowsWebPane.developmentBrowserRequest('activate', {
      'tab': id,
      if (_cefPlaywrightWindows[id]?['privateWindow'] == true)
        'privateWindow': true,
      'foreground': false,
    });
    await _refreshCefPlaywrightTabs();
  }

  Future<AiPlaywrightTab> _openCefPlaywrightTab(
    Uri? url, {
    required bool detached,
    String? targetTabId,
  }) async {
    final account = _runtime.activeAccount;
    final revision = _authenticationRevision;
    if (account == null) {
      throw const AiToolException('no_active_account', '请先在应用中选择账户');
    }
    if (url != null && !WebPageRequest.isBrowserStart(url.toString())) {
      await _aiAttribution?.beforeNavigation(
        _aiBrowserFeature(
          WebPageRequest.browserNavigation(url, account.studentId),
        ),
        url,
      );
    }
    final request = url == null
        ? null
        : WebPageRequest.browserNavigation(url, account.studentId);
    if (request != null &&
        request.usesBrowserAcademicSession &&
        _settings.browserAutoSignIn) {
      await _prepareBrowserVisitAuthorization(request);
      if (!mounted || revision != _authenticationRevision)
        throw const AiToolException('account_changed', '当前账户已变化');
    }
    final data = await _requestCefOpen(
      url,
      foreground: false,
      cookies:
          request != null &&
              _settings.browserAutoSignIn &&
              request.usesBrowserAcademicSession
          ? _cefBrowserCookies(request, request.url)
          : const [],
      detached: detached,
      targetWindow: targetTabId != null,
      targetTabId: targetTabId,
      revision: revision,
    );
    await _refreshCefPlaywrightTabs();
    if (!mounted || revision != _authenticationRevision) {
      throw const AiToolException('account_changed', '当前账户已变化');
    }
    return _cefPlaywrightTabs
            .where((tab) => tab.id == data['id'])
            .firstOrNull ??
        _cefPlaywrightTab(data);
  }

  _DetachedWebBrowser? _detachedForAi(String tabId) => _detachedWebBrowsers
      .where(
        (browser) =>
            browser.isOpen &&
            browser.automationListed &&
            !browser._docking &&
            browser.automationTab.aiId == tabId &&
            browser.automationTab.request.studentId ==
                _runtime.activeAccount?.studentId,
      )
      .firstOrNull;

  MethodChannel _detachedAiChannel(_DetachedWebBrowser browser) =>
      MethodChannel(
        'com.pichillilorenzo/flutter_inappbrowser_${browser.platform.id}',
      );

  Future<void> _presentDetachedForAi(_DetachedWebBrowser browser) async {
    final ready = await _detachedAiChannel(browser)
        .invokeMethod<bool>('activateForAutomation', false)
        .timeout(const Duration(seconds: 3), onTimeout: () => false);
    if (ready != true) {
      throw const AiToolException('browser_tab_changed', '无法切换到该标签，请重新读取标签列表');
    }
  }

  Future<Map<String, Object?>> _playwrightWindowDetails(String tabId) async {
    if (_isCefPlaywrightTab(tabId))
      return _cefPlaywrightWindows[tabId] ?? const {};
    final detached = _detachedForAi(tabId);
    if (detached != null) {
      try {
        return await _detachedAiChannel(
              detached,
            ).invokeMapMethod<String, Object?>('getAutomationWindow') ??
            const {};
      } on PlatformException {
        return const {};
      }
    }
    return {
      'windowId': 'sidebar',
      'active':
          _browserPaneVisible &&
          !_aiPaneSelected &&
          _webPaneTabs.any(
            (tab) => tab.aiId == tabId && tab.id == _activeWebPaneTabId,
          ),
    };
  }

  Future<void> _activatePlaywrightTab(String tabId) async {
    if (_isCefPlaywrightTab(tabId)) return _presentCefPlaywrightTab(tabId);
    if (_detachedForAi(tabId) case final detached?) {
      await _presentDetachedForAi(detached);
      return;
    }
    final tab = _playwrightTabs().where((tab) => tab.id == tabId).firstOrNull;
    await tab?.present?.call();
  }

  Future<void> _closePlaywrightTab(String tabId) async {
    if (_isCefPlaywrightTab(tabId)) {
      await WindowsWebPane.developmentBrowserRequest('close', {
        'tab': tabId,
        if (_cefPlaywrightWindows[tabId]?['privateWindow'] == true)
          'privateWindow': true,
      });
      return;
    }
    if (_detachedForAi(tabId) case final detached?) {
      await detached.close();
      return;
    }
    final tab = _webPaneTabs
        .where(
          (tab) =>
              tab.aiId == tabId &&
              tab.request.studentId == _runtime.activeAccount?.studentId,
        )
        .firstOrNull;
    if (tab == null)
      throw const AiToolException('browser_tab_changed', '该标签已关闭，请重新读取标签列表');
    if (_webPaneTabs.length == 1) {
      await _closeLastWebPaneTab(tab.id);
    } else {
      _closeWebPaneTab(tab.id);
    }
  }

  Future<void> _presentWebPaneTabForAi(int tabId) async {
    if (_desktopShell && _chatInputFocused && _aiPaneMerged && _aiPaneSelected) {
      final selected = _webPaneTabs.where((tab) => tab.id == tabId).firstOrNull;
      if (selected == null) return;
      _setState(() {
        _activeWebPaneTabId = tabId;
        _lastWebPaneTabId = tabId;
        _webPageRequest = selected.request;
      });
      return;
    }
    await _presentWebPaneTab(tabId);
  }

  Future<AiPlaywrightTab> _detachPlaywrightTab(String tabId) async {
    if (_isCefPlaywrightTab(tabId)) {
      final data = await WindowsWebPane.developmentBrowserRequest('detach', {
        'tab': tabId,
        'foreground': false,
      });
      await _refreshCefPlaywrightTabs();
      return _cefPlaywrightTab(data as Map<String, dynamic>);
    }
    final account = _runtime.activeAccount;
    final tab = _webPaneTabs
        .where(
          (tab) =>
              tab.aiId == tabId && tab.request.studentId == account?.studentId,
        )
        .firstOrNull;
    if (tab == null) {
      throw const AiToolException('browser_tab_changed', '该标签已离开侧栏，请重新读取标签列表');
    }
    final url = Uri.tryParse(_playwrightPaneTab(tab).url) ?? tab.request.url;
    await _detachWebPaneTab(
      tab.id,
      url,
      WebRenderMode.desktop,
      null,
      preserveChatFocus: true,
    );
    return _requireDetachedPlaywrightTab(tabId);
  }

  Future<AiPlaywrightTab> _openPlaywrightDetachedUrl(
    Uri? url,
    String? targetTabId,
  ) async {
    if (_usesCefBrowser &&
        (targetTabId == null || _isCefPlaywrightTab(targetTabId))) {
      return _openCefPlaywrightTab(
        url,
        detached: true,
        targetTabId: targetTabId,
      );
    }
    final account = _runtime.activeAccount;
    if (account == null) {
      throw const AiToolException('no_active_account', '请先在应用中选择账户');
    }
    final target = targetTabId == null ? null : _detachedForAi(targetTabId);
    if (targetTabId != null && target == null) {
      throw const AiToolException(
        'browser_tab_changed',
        '指定的独立窗口已变化，请重新读取标签列表',
      );
    }
    final request = url == null || WebPageRequest.isBrowserStart(url.toString())
        ? WebPageRequest.browserStart(account.studentId, dark: _browserDarkMode)
        : WebPageRequest.browserNavigation(url, account.studentId);
    if (url != null && !WebPageRequest.isBrowserStart(url.toString())) {
      await _aiAttribution?.beforeNavigation(_aiBrowserFeature(request), url);
    }
    if (!mounted || _runtime.activeAccount?.studentId != account.studentId) {
      throw const AiToolException('account_changed', '当前账户已变化');
    }
    final source = _WebPaneTab(id: ++_webPageRevision, request: request);
    await _detachWebPaneTab(
      source.id,
      request.url,
      WebRenderMode.desktop,
      null,
      detachedTab: source,
      mergeTarget: target,
      preserveChatFocus: true,
    );
    return _requireDetachedPlaywrightTab(source.aiId);
  }

  AiPlaywrightTab _requireDetachedPlaywrightTab(String tabId) {
    final tab = _playwrightTabs()
        .where((tab) => tab.id == tabId && tab.window == 'detached')
        .firstOrNull;
    if (tab == null) {
      throw const AiToolException('window_unavailable', '独立窗口未就绪，请重新读取标签列表');
    }
    return tab;
  }

  AiPlaywrightTab _playwrightPaneTab(_WebPaneTab tab) {
    final state = tab.localControls.snapshot;
    return (
      id: tab.aiId,
      title: state['title'] as String? ?? tab.pageTitle ?? tab.request.title,
      url: state['url'] as String? ?? tab.request.initialUrl,
      window: 'sidebar',
      ready: state['ready'] == true && !tab.awaitingInitialFrame,
      controller: tab.localControls.automationController,
      present: () async {
        if (_activeWebPaneTabId == tab.id &&
            _browserPaneVisible &&
            !_aiPaneSelected)
          return;
        await _presentWebPaneTabForAi(tab.id);
        if (_aiPaneMerged && _aiPaneSelected) return;
        await WidgetsBinding.instance.endOfFrame;
        await WindowsWebPane.waitForPanePresent();
      },
    );
  }

  Future<AiPlaywrightTab> _openPlaywrightUrl(Uri url) async {
    if (_usesCefBrowser) return _openCefPlaywrightTab(url, detached: false);
    final account = _runtime.activeAccount;
    if (account == null) {
      throw const AiToolException('no_active_account', '请先在应用中选择账户');
    }
    final request = WebPageRequest.browserNavigation(url, account.studentId);
    await _showAiCheckedWebPageRequest(request);
    final tab = _webPaneTabs
        .where((tab) => identical(tab.request, request))
        .firstOrNull;
    if (tab == null || _runtime.activeAccount?.studentId != account.studentId) {
      throw const AiToolException('browser_open_failed', '网页未能打开，请读取标签列表');
    }
    return _playwrightPaneTab(tab);
  }

  String _aiBrowserFeature(WebPageRequest request) {
    if (request.campusPortalLogin.isNotEmpty) return 'campus_network';
    if (request.enableMobileApplicationRecovery) return 'mobile_apps';
    if (request.enablePhysicalExperimentRecovery) return 'physics';
    return switch (request.partition) {
      SessionPartition.smartWork => 'smart_work',
      SessionPartition.mobilePortal => 'mobile_apps',
      SessionPartition.payment => 'electricity',
      _ => 'smart_work',
    };
  }

  Future<void> _showAiCheckedWebPageRequest(
    WebPageRequest request, {
    bool visible = true,
    Future<WebPageRequest>? preparation,
    Future<WebPageRequest> Function()? retryPreparation,
    bool fallbackOnPreparationError = true,
    BrowserShortcut? shortcut,
  }) async {
    if (!mounted) return;
    final revision = _authenticationRevision;
    final cef =
        _usesCefBrowser && visible && _canOpenDevelopmentBrowserPage(request);
    if (cef && preparation != null) {
      await _openPreparingApplication(
        request.title,
        preparation,
        revision,
        fallback: fallbackOnPreparationError ? request : null,
        checkNavigation: true,
      );
      if (mounted && revision == _authenticationRevision) {
        final entry = shortcut ?? _shortcutForAppPage(request);
        if (entry != null) _recordBrowserShortcut(entry);
      }
      return;
    }
    if (AiNetworkScope.currentTicket != null && preparation != null) {
      try {
        request = await preparation;
      } catch (_) {
        if (!fallbackOnPreparationError) rethrow;
      }
      preparation = null;
      if (!mounted) return;
    }
    await _aiAttribution?.beforeNavigation(
      _aiBrowserFeature(request),
      Uri.parse(request.initialUrl),
    );
    if (!mounted) return;
    if (AiNetworkScope.currentTicket != null) {
      _aiAttribution?.bindPage(
        features: {
          _aiBrowserFeature(request),
          'authentication',
          'mobile_session',
          'academic_session',
        },
      );
    }
    if (cef) {
      if (!mounted || revision != _authenticationRevision) return;
      await _openCefApplicationRequest(request, revision);
      if (mounted && revision == _authenticationRevision) {
        final entry = shortcut ?? _shortcutForAppPage(request);
        if (entry != null) _recordBrowserShortcut(entry);
      }
      return;
    }
    _showWebPageRequest(
      request,
      visible:
          visible &&
          !(_desktopShell && AiNetworkScope.currentTicket != null &&
              _chatInputFocused &&
              (_aiPaneMerged || !_browserPaneVisible)),
      preparation: preparation,
      retryPreparation: retryPreparation,
      fallbackOnPreparationError: fallbackOnPreparationError,
      shortcut: shortcut,
    );
    if (AiNetworkScope.currentTicket == null) return;
    final tab = _webPaneTabs.lastOrNull;
    if (tab == null || !identical(tab.request, request)) {
      throw const AiToolException('browser_open_failed', '网页未能打开');
    }
    try {
      await WidgetsBinding.instance.endOfFrame;
      await tab.localControls.waitUntilReady(
        timeout: Duration(seconds: _desktopShell ? 15 : 4),
      );
    } catch (_) {
      throw const AiToolException('browser_open_failed', '网页宿主暂未就绪，请读取浏览器状态');
    }
    if (!_desktopShell && mounted && _webPaneTabs.contains(tab) &&
        _runtime.activeAccount?.studentId == request.studentId) return;
    try {
      await tab.localControls.waitUntilLoaded();
    } on TimeoutException {
      throw const AiToolException('browser_load_timeout', '网页仍在加载，请读取浏览器状态');
    } catch (_) {
      throw const AiToolException('browser_load_failed', '网页加载失败，请读取浏览器状态');
    }
    if (!mounted ||
        !_webPaneTabs.contains(tab) ||
        _runtime.activeAccount?.studentId != request.studentId) {
      throw const AiToolException('account_changed', '网页或当前账户已变化');
    }
  }
}
