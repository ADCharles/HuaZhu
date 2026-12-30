part of 'app_shell.dart';

extension _AppShellAiLayout on _AppShellState {
  Widget _buildApplicationShell(AccountIdentity? account) {
    return _buildWorkspaceShell(account);
  }

  static const aiPaneTabId = -1;

  bool get _hasAiPaneTab => _aiDockOpen && !(_aiChatWindow?.detached ?? false);

  bool get _aiPaneActive =>
      _hasAiPaneTab &&
      (_desktopShell ? (!_aiPaneMerged || _aiPaneSelected) : _aiPaneSelected);

  bool get _browserPaneVisible => _showWebPage && _webPageRequest != null;

  bool get _usesNativeAiPane =>
      Platform.isWindows &&
      (WindowsClose.nativeBrowserAttached.value ||
          WindowsWebPane.nativeAiWidth.value > 0 ||
          (_desktopShell && WindowsWebPane.hasNativeBrowser && !_browserPaneVisible));

  bool get _browserPanePainted =>
      (_showWebPage || _webPaneClosing) && _webPageRequest != null;

  bool get _separateAiAndBrowser =>
      !_aiPaneMerged && _hasAiPaneTab && _browserPaneVisible;

  double get _preferredSharedPaneWidth => _separateAiAndBrowser
      ? _browserSplitWidth + 1 + _aiDockWidth
      : (_aiPaneActive || _webPageRequest == null
            ? _aiDockWidth
            : _retainedBrowserPaneWidth ??
                  _preferredWebPaneWidth(_webPageRequest!));

  bool get _sharedPaneVisible =>
      _hasAiPaneTab || (_showWebPage && _webPageRequest != null);

  List<WebPaneTabInfo> get _sharedPaneTabs => [
    for (final tab in _webPaneTabs)
      WebPaneTabInfo(
        id: tab.id,
        title: tab.pageTitle ?? tab.request.title,
        initialUrl: tab.request.initialUrl,
        favicon: tab.favicon,
        readyForPresentation: !tab.awaitingInitialFrame,
      ),
    if (_hasAiPaneTab && _aiPaneMerged)
      const WebPaneTabInfo(
        id: aiPaneTabId,
        title: 'AI 助手',
        initialUrl: '',
        isVirtual: true,
      ),
  ];

  Widget _buildSharedPane({required bool visible}) => AppSharedPaneContent(
    visible: visible,
    aiSelected: _aiPaneActive || _aiPaneClosing,
    merged: _aiPaneMerged,
    browserVisible: _browserPanePainted,
    aiVisible: _hasAiPaneTab || _aiPaneClosing,
    browserWidth: _browserSplitWidth,
    retainedBrowserWidth: _webPaneOpening && !_aiPaneMerged && !_hasAiPaneTab
        ? _preferredSharedPaneWidth
        : null,
    onBrowserWidthChanged: (width) =>
        _setState(() => _browserSplitWidth = width),
    browser: EcjtuPaneSurface(
      contentKey: _browserPaneContextKey,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned(
            left: 0,
            right: EcjtuDesktopMetrics.captionReserve,
            top: 0,
            height: EcjtuDesktopMetrics.titleBarHeight,
            child: EcjtuWindowDragArea(),
          ),
          Padding(
            padding: EdgeInsets.only(
              left: 4,
              right: 8,
              bottom: 8,
              top: Platform.isWindows
                  ? EcjtuDesktopMetrics.titleBarHeight
                  : MediaQuery.paddingOf(context).top,
            ),
            child: EcjtuDesktopContentPanel(
              child: Padding(
                padding: EdgeInsets.all(Platform.isWindows ? 1 : 0),
                child: _buildAuthenticatedWebPage(
                  embeddedPane: true,
                  embeddedChromeHeight: Platform.isWindows
                      ? BrowserChrome.windowsHeight
                      : BrowserChrome.standardHeight,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    ai: _usesNativeAiPane ? const SizedBox.shrink() : _buildAiPane(),
  );

  Widget _retainedAiChatBody() {
    final identity = (
      _aiChat,
      _aiIntegration!.bridge,
      _aiPaneMerged,
      _webPaneTabs.isNotEmpty,
    );
    if (_aiPaneBodyIdentity != identity) {
      _aiPaneBodyIdentity = identity;
      _aiPaneBody = AiChatPage(
        docked: true,
        bridge: _aiIntegration!.bridge,
        controller: _aiChat,
        draftController: _aiDraft,
        onDetach: Platform.isWindows ? _detachAiChat : null,
        onMergeWithBrowser: !_aiPaneMerged && _webPaneTabs.isNotEmpty
            ? () => unawaited(_setAiPaneMerged(true))
            : null,
        onSeparatePane: _aiPaneMerged
            ? () => unawaited(_setAiPaneMerged(false))
            : null,
        onBack: () => unawaited(_closeAiPane()),
      );
    }
    return _aiPaneBody!;
  }

  Widget _buildAiPane() {
    if (!RemoteFeatures.chat || !_aiDockCreated || _aiIntegration == null) {
      return const SizedBox.shrink();
    }
    return EcjtuPaneSurface(
      contentKey: _aiPaneContextKey,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned(
            left: 0,
            right: EcjtuDesktopMetrics.captionReserve,
            top: 0,
            height: EcjtuDesktopMetrics.titleBarHeight,
            child: EcjtuWindowDragArea(),
          ),
          AiProtectedControls(
            child: Padding(
              padding: EdgeInsets.only(
                left: 4,
                right: 8,
                bottom: 8,
                top: Platform.isWindows
                    ? EcjtuDesktopMetrics.titleBarHeight
                    : MediaQuery.paddingOf(context).top,
              ),
              child: EcjtuDesktopContentPanel(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: Column(
                    children: [
                      Offstage(
                        offstage: !_aiPaneMerged,
                        child: Material(
                          color: Colors.transparent,
                          child: BrowserChrome(
                            tabs: _sharedPaneTabs,
                            activeTabId: aiPaneTabId,
                            url: '',
                            showNavigation: false,
                            height: 40,
                            canGoBack: false,
                            canGoForward: false,
                            onBack: () {},
                            onForward: () {},
                            onReload: () {},
                            onTabSelected: _selectWebPaneTab,
                            onTabClosed: _closeWebPaneTab,
                            menuBuilder: (_, _) => const SizedBox.shrink(),
                            windowControls: const [],
                          ),
                        ),
                      ),
                      Expanded(child: _retainedAiChatBody()),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AppSharedPaneContent extends StatelessWidget {
  const AppSharedPaneContent({
    super.key,
    required this.browser,
    required this.ai,
    required this.aiSelected,
    required this.visible,
    this.merged = true,
    this.browserVisible = true,
    this.aiVisible = true,
    this.browserWidth = 540,
    this.retainedBrowserWidth,
    this.onBrowserWidthChanged,
  });

  final Widget browser;
  final Widget ai;
  final bool aiSelected;
  final bool visible;
  final bool merged;
  final bool browserVisible;
  final bool aiVisible;
  final double browserWidth;
  final double? retainedBrowserWidth;
  final ValueChanged<double>? onBrowserWidthChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final showBrowser = visible && (merged ? !aiSelected : browserVisible);
      final showAi = visible && (merged ? aiSelected : aiVisible);
      final split = !merged && showBrowser && showAi;
      final minimum = math.min(
        320.0,
        math.max(0.0, (constraints.maxWidth - 1) / 2),
      );
      final maximum = math.max(minimum, constraints.maxWidth - minimum - 1);
      final leftWidth = split
          ? browserWidth.clamp(minimum, maximum).toDouble()
          : (retainedBrowserWidth ?? constraints.maxWidth);
      final aiLeft = split ? leftWidth + 1 : 0.0;
      Widget surface(Widget child, bool show) => Offstage(
        offstage: !show,
        child: ExcludeFocus(
          excluding: !show,
          child: TickerMode(
            enabled: show,
            child: RepaintBoundary(child: child),
          ),
        ),
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            key: const ValueKey('shared-browser-surface'),
            left: 0,
            top: 0,
            bottom: 0,
            width: leftWidth,
            child: ScaffoldMessenger(child: surface(browser, showBrowser)),
          ),
          Positioned(
            key: const ValueKey('shared-ai-surface'),
            left: aiLeft,
            top: 0,
            bottom: 0,
            width: math.max(0.0, constraints.maxWidth - aiLeft),
            child: AiProtectedControls(
              child: ScaffoldMessenger(
                child: _AiPaneVisibility(visible: showAi, child: ai),
              ),
            ),
          ),
          if (split)
            Positioned(
              key: const ValueKey('shared-pane-divider'),
              left: leftWidth - 6,
              top: MediaQuery.paddingOf(context).top,
              bottom: 0,
              width: 13,
              child: _DeferredPaneDivider(
                workspaceWidth: leftWidth,
                minimumWorkspaceWidth: minimum,
                maximumWorkspaceWidth: maximum,
                color: Theme.of(context).brightness == Brightness.dark
                    ? EcjtuColors.darkBorder
                    : EcjtuColors.border,
                lineTop: 0,
                onCommitted: (value) => onBrowserWidthChanged?.call(value),
                onDragEnded: () {},
              ),
            ),
        ],
      );
    },
  );
}

class _AiPaneVisibility extends StatelessWidget {
  const _AiPaneVisibility({required this.visible, required this.child});
  final bool visible;
  final Widget child;
  @override
  Widget build(BuildContext context) => Offstage(
    offstage: !visible,
    child: ExcludeFocus(
      excluding: !visible,
      child: TickerMode(
        enabled: visible,
        child: RepaintBoundary(child: child),
      ),
    ),
  );
}

class AppSharedPaneLayout extends StatelessWidget {
  const AppSharedPaneLayout({
    super.key,
    required this.workspace,
    required this.pane,
    required this.visible,
    required this.workspaceWidth,
    required this.minimumWorkspaceWidth,
    required this.maximumWorkspaceWidth,
    required this.onWidthChanged,
    required this.onDragEnded,
    required this.dividerColor,
    this.dividerTop = 0,
    this.retainedPaneWidth = 460,
    this.presentationWidth,
    this.revealPaneWidth,
    this.animateWorkspace = false,
  });

  final Widget workspace;
  final Widget pane;
  final bool visible;
  final double workspaceWidth;
  final double minimumWorkspaceWidth;
  final double maximumWorkspaceWidth;
  final ValueChanged<double> onWidthChanged;
  final VoidCallback onDragEnded;
  final Color dividerColor;
  final double dividerTop;
  final double retainedPaneWidth;
  final double? presentationWidth;
  final double? revealPaneWidth;
  final bool animateWorkspace;
  static const slideDuration = Duration(milliseconds: 180);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final viewportWidth = math.min(
        presentationWidth ?? constraints.maxWidth,
        constraints.maxWidth,
      );
      final targetWidth = visible
          ? workspaceWidth
                .clamp(
                  0.0,
                  math.max(
                    0.0,
                    viewportWidth -
                        (revealPaneWidth == null
                            ? math.min(360.0, retainedPaneWidth) + 1
                            : 0),
                  ),
                )
                .toDouble()
          : viewportWidth;
      final workspaceContent = MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(size: Size(targetWidth, constraints.maxHeight)),
        child: RepaintBoundary(child: workspace),
      );
      final paneContent = RepaintBoundary(child: pane);
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: targetWidth, end: targetWidth),
        duration: animateWorkspace ? slideDuration : Duration.zero,
        curve: Curves.easeOutCubic,
        builder: (context, animatedWidth, _) {
          final mainWidth = animatedWidth.clamp(0.0, viewportWidth);
          final paneWidth = visible
              ? revealPaneWidth ?? math.max(0.0, viewportWidth - mainWidth - 1)
              : retainedPaneWidth;
          return Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: viewportWidth,
              height: constraints.maxHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    key: const ValueKey('application-workspace'),
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: mainWidth,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: targetWidth,
                        maxWidth: targetWidth,
                        child: workspaceContent,
                      ),
                    ),
                  ),
                  Positioned(
                    key: const ValueKey('application-web-pane'),
                    left: visible ? mainWidth + 1 : viewportWidth,
                    top: 0,
                    bottom: 0,
                    width: paneWidth,
                    child: Offstage(
                      offstage: !visible,
                      child: ClipRect(
                        child: MediaQuery(
                          data: MediaQuery.of(context).copyWith(
                            size: Size(paneWidth, constraints.maxHeight),
                          ),
                          child: paneContent,
                        ),
                      ),
                    ),
                  ),
                  if (visible)
                    Positioned(
                      key: const ValueKey('application-pane-divider'),
                      left: mainWidth - 6,
                      top: 0,
                      bottom: 0,
                      width: 13,
                      child: _DeferredPaneDivider(
                        workspaceWidth: mainWidth,
                        minimumWorkspaceWidth: minimumWorkspaceWidth,
                        maximumWorkspaceWidth: maximumWorkspaceWidth,
                        color: dividerColor,
                        lineTop: dividerTop,
                        onCommitted: onWidthChanged,
                        onDragEnded: onDragEnded,
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class AppAiDockLayout extends StatelessWidget {
  const AppAiDockLayout({
    super.key,
    required this.workspace,
    required this.dock,
    required this.open,
    required this.width,
    required this.onWidthChanged,
  });

  final Widget workspace;
  final Widget dock;
  final bool open;
  final double width;
  final ValueChanged<double> onWidthChanged;

  static const dividerWidth = 8.0;
  static const minimumWorkspaceWidth = 480.0;
  static const minimumDockWidth = 320.0;
  static const maximumDockWidth = 640.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final maximum = math.min(
        maximumDockWidth,
        math.max(
          0.0,
          constraints.maxWidth - minimumWorkspaceWidth - dividerWidth,
        ),
      );
      final minimum = math.min(minimumDockWidth, maximum);
      final dockWidth = width.clamp(minimum, maximum).toDouble();
      final visibleWidth = open ? dockWidth : 0.0;
      final mainWidth = math.max(
        0.0,
        constraints.maxWidth - visibleWidth - (open ? dividerWidth : 0),
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(size: Size(mainWidth, constraints.maxHeight)),
              child: workspace,
            ),
          ),
          Offstage(
            offstage: !open,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              child: GestureDetector(
                key: const ValueKey('ai-dock-divider'),
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (details) => onWidthChanged(
                  (dockWidth - details.delta.dx)
                      .clamp(minimum, maximum)
                      .toDouble(),
                ),
                child: SizedBox(
                  width: dividerWidth,
                  child: Center(child: VerticalDivider(width: 1, thickness: 1)),
                ),
              ),
            ),
          ),
          Offstage(
            offstage: !open,
            child: SizedBox(
              key: const ValueKey('ai-dock'),
              width: dockWidth,
              child: ClipRect(
                child: MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(size: Size(dockWidth, constraints.maxHeight)),
                  child: dock,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
