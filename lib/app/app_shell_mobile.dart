part of 'app_shell.dart';

class _ProfileRoute extends RawDialogRoute<void> with PacedNavigation<void> {
  _ProfileRoute({required super.pageBuilder, required super.transitionBuilder,
    required super.barrierDismissible, required super.barrierLabel,
    required super.barrierColor, required super.transitionDuration});

  bool tracking = false;
  int _dragRevision = 0;
  Timer? _frameCheck;

  @override
  void install() {
    super.install();
    if (Platform.isAndroid) controller!.addStatusListener(_watchMotion);
  }

  void _watchMotion(AnimationStatus status) {
    _frameCheck?.cancel();
    _frameCheck = null;
    final motion = controller;
    if (motion == null || !motion.isAnimating) return;

    final lastTick = motion.lastElapsedDuration;
    _frameCheck = Timer(const Duration(milliseconds: 150), () {
      _frameCheck = null;
      final binding = WidgetsBinding.instance;
      if (!motion.isAnimating || !binding.framesEnabled ||
          binding.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      if (motion.lastElapsedDuration != lastTick) {
        _watchMotion(motion.status);
        return;
      }
      // A pending framework request suppresses scheduleFrame even if the
      // engine missed its wake-up. Re-request once, leaving the ticker in charge.
      if (binding.hasScheduledFrame) {
        binding.platformDispatcher.scheduleFrame();
      } else {
        binding.scheduleFrame();
      }
    });
  }

  @override
  void dispose() {
    _frameCheck?.cancel();
    if (Platform.isAndroid) controller?.removeStatusListener(_watchMotion);
    super.dispose();
  }

  void drag(double delta) {
    if (!isCurrent || controller == null || (!tracking && !animation!.isCompleted)) return;
    _dragRevision++;
    tracking = true;
    controller!.value = (controller!.value + delta).clamp(.01, 1.0);
  }

  Future<void> settle(double velocity, {bool cancel = false}) async {
    final motion = controller;
    if (!tracking || !isActive || motion == null || motion.isDismissed ||
        motion.status == AnimationStatus.reverse) return;
    final revision = ++_dragRevision;
    final dismiss = isCurrent && !cancel &&
        MobileDrawerMotion.shouldDismiss(motion.value, velocity);
    if (dismiss) await navigator!.maybePop();
    if (revision != _dragRevision || !isActive || controller != motion ||
        motion.status == AnimationStatus.reverse) return;
    // A sheet can cover the drawer before the drag recognizer cancels.
    // Finish restoring it even when the sheet now owns the top route.
    motion.animateTo(1, duration: MobileDrawerMotion.restore,
        curve: Curves.easeOutCubic).whenCompleteOrCancel(() {
      if (revision == _dragRevision) tracking = false;
    });
  }
}

extension _AppShellMobile on _AppShellState {
  bool get _usesFullScreenBrowserOverlay =>
      Platform.isIOS && IosPlatform.info.isPad;

  bool get _mobileCalendarDiaryOpen =>
      !_showMobileMessages &&
      _selected == AppTab.calendar &&
      _mobileDetailTabs.contains(AppTab.calendar) &&
      _activeBusinessPage == 'calendar';

  bool get _mobileNavigationRoot =>
      !_showMobileMessages &&
      switch (_selected) {
        AppTab.workbench => !_workbenchSubpageOpen,
        AppTab.academic => !_mobileDetailTabs.contains(AppTab.academic),
        AppTab.settings => !_mobileDetailTabs.contains(AppTab.settings),
        AppTab.calendar =>
          !_mobileCalendarDiaryOpen &&
          !(_showNoticesCalendar && _pendingNoticeFromCalendar),
      };

  Object get _mobileNavigationIdentity => (
    _selected,
    _activeBusinessPage,
    _academicPage,
    _arrangementSection,
    _academicToolView,
    _smartWorkPage,
    _enhancementPage,
    _physicsCatalogOpen,
    _showPhysicsCalculator,
    _physicsCalculatorId,
    _showMobileMessages,
    _noticesCalendarOpen,
    _aiSettingsSection,
    _webPageRevision,
    _showAccountManager,
    _calendarDate,
    _mobileMessagesSection,
  );

  void _dismissMobilePaneForNavigation({bool keepBrowser = false}) {
    if (_desktopShell) return;
    FocusManager.instance.primaryFocus?.unfocus(
      disposition: UnfocusDisposition.scope,
    );
    _mobileNavigationEpoch++;
    final keepAi = _hasAiPaneTab && EcjtuMobileShell.splitOf(context);
    if (!keepAi) {
      _aiDockOpen = false;
      _aiPaneSelected = false;
    }
    if (!keepBrowser) _showWebPage = false;
    _webPaneOpening = false;
  }

  void _openMobileNotices(bool calendar) {
    _openWorkbenchDestination(WorkbenchDestination.noticesAndCalendar);
    _setState(() {
      _noticesCalendarOpen = calendar;
      _noticesCalendarNavigationRevision++;
    });
  }

  bool get _mobileWorkbenchDirectoryOnly =>
      !_workbenchSubpageOpen ||
      _showMobileApplications ||
      _showCampusApplications ||
      _showWorkbenchSearch ||
      (_showEnhancements && _enhancementPage == EnhancementsPageView.menu) ||
      (_showPhysics && !_showPhysicsCalculator);

  bool get _mobileSmartWorkDirectory => {
    SmartWorkPageView.module,
    SmartWorkPageView.menu,
    SmartWorkPageView.serviceMenu,
  }.contains(_smartWorkPage);

  bool get _mobileDirectoryOnly =>
      !_showMobileMessages &&
      switch (_selected) {
        AppTab.workbench =>
          _mobileWorkbenchDirectoryOnly ||
              (_showSmartWork && _mobileSmartWorkDirectory),
        AppTab.academic =>
          !_mobileDetailTabs.contains(AppTab.academic) ||
              (_academicPage == AcademicPage.curriculum &&
                  _academicToolView == 0),
        AppTab.settings => !_mobileDetailTabs.contains(AppTab.settings),
        AppTab.calendar => false,
      };

  Widget _mobileWorkbenchBody({required bool includeWeb, required bool wide}) {
    if (!_mobileDirectoryOnly && !_showMobileMessages) {
      _mobileRetainedWorkbenchPage = _activeBusinessPage;
    }
    final previous =
        wide &&
            _mobileDirectoryOnly &&
            _mobileRetainedWorkbenchPage != _activeBusinessPage
        ? _mobileRetainedWorkbenchPage
        : null;
    final hasParent = _selected == AppTab.workbench
        ? _workbenchSubpageOpen
        : !_mobileNavigationRoot;
    final canReturn =
        hasParent &&
        !_mobileCalendarDiaryOpen &&
        (!wide || (EcjtuMobileWorkspace.layoutOf(context)?.phone ?? false));
    return EcjtuSwipeBack(
      navigationIdentity: _mobileNavigationIdentity,
      enabled:
          !_showAccountManager &&
          !(_selected == AppTab.workbench && _showNoticesCalendar) &&
          !(_selected == AppTab.workbench && _showSmartWork) &&
          (canReturn ||
              _showMobileMessages ||
              (_selected == AppTab.settings && _mobileNavigationRoot)),
      onBack: _mobileBack,
      child: LayoutBuilder(
        builder: (context, bounds) => _buildPageBody(
          includeWeb: includeWeb,
          fullPhoneMessages: false,
          backgroundPage: previous,
          foregroundWidth: previous == null
              ? null
              : EcjtuMobileShell.masterWidth(bounds.maxWidth),
        ),
      ),
    );
  }

  Widget _buildMobileBusinessPage(String page) {
    final pageBody = _buildBusinessPage(page);
    final body = page == 'workbench'
        ? EcjtuMobileRootFrame(page, child: pageBody) : pageBody;
    if (page == 'settings') {
      // In a phone workspace SettingsPage owns the complete opaque Cupertino
      // route stack, including its directory. A second transformed directory
      // stack interferes with UIKit platform-view overlay composition.
      if (!EcjtuMobileWorkspace.usesSplitNavigation(context)) return body;
      return EcjtuMobileDirectoryDetail(
        directory: _buildRootPage(AppTab.settings, settingsDirectory: true),
        business: body,
        showBusiness: _mobileDetailTabs.contains(AppTab.settings),
        animateBusiness: true,
      );
    }
    if (page == 'physics' ||
        page == 'smart-work' ||
        page == 'enhancements' ||
        page == 'academic' ||
        page == 'calendar')
      return body;
    if (page == 'workbench' ||
        page == 'workbench-search' ||
        page == 'mobile-applications' ||
        page == 'campus-applications') {
      return EcjtuMobileDirectoryDetail(
        onDirectoryBack: page == 'workbench' ? null : _mobileBack,
        directoryIdentity: page,
        directory: body,
        business: const SizedBox.shrink(),
        showBusiness: false,
      );
    }
    if (page == 'notices-calendar') {
      return EcjtuMobileDirectoryDetail(
        navigationManagedByParent: true,
        directory: _buildRootPage(
          _pendingNoticeFromCalendar ? AppTab.calendar : AppTab.workbench,
        ),
        business: body,
        showBusiness: true,
      );
    }
    return body;
  }

  EcjtuMobileMenu _buildMobileAcademicDirectory(bool detailOpen) =>
      EcjtuMobileMenu(
        title: '教务',
        showHeading: detailOpen && EcjtuMobileShell.splitOf(context),
        cards: true,
        entries: [
          for (final section in ArrangementSection.values)
            EcjtuMobileMenuEntry(
              section.title,
              () {
                _setState(() {
                  _academicPage = AcademicPage.arrangement;
                  _arrangementSection = section;
                  _mobileDetailTabs.add(AppTab.academic);
                });
                _rememberPersonal(
                  PersonalLink('academic', section.title, section.title),
                );
                _ensureAcademicPageData();
              },
              selected:
                  detailOpen &&
                  _academicPage == AcademicPage.arrangement &&
                  _arrangementSection == section,
            ),
          EcjtuMobileMenuEntry(
            '教务工具',
            () {
              _setState(() {
                _academicPage = AcademicPage.curriculum;
                _academicToolView = 0;
                _rememberPersonal(
                  const PersonalLink('academic', '教务工具', '教务工具'),
                );
                _mobileDetailTabs.add(AppTab.academic);
              });
            },
            selected: detailOpen && _academicPage == AcademicPage.curriculum,
            icon: 'shell_tools.svg',
          ),
          EcjtuMobileMenuEntry(
            '成绩',
            () {
              _setState(() {
                _academicPage = AcademicPage.scores;
                _mobileDetailTabs.add(AppTab.academic);
              });
              _rememberPersonal(const PersonalLink('academic', '成绩', '成绩'));
              _ensureAcademicPageData();
            },
            selected: detailOpen && _academicPage == AcademicPage.scores,
            icon: 'shell_scores.svg',
          ),
        ],
      );

  Widget _buildMobileSharedPane() => ColoredBox(
    color: EcjtuGlass.of(context).mobileCanvas,
    child: AppSharedPaneContent(
        visible: _sharedPaneVisible || _aiPanePreparing || _webPaneClosing,
        merged: true,
        aiSelected:
            _usesFullScreenBrowserOverlay || _aiPaneActive || _aiPanePreparing,
        aiVisible: _hasAiPaneTab || _aiPanePreparing,
        browserVisible: !_usesFullScreenBrowserOverlay && _browserPanePainted,
        browser: EcjtuPaneSurface(
          ownsSystemBack: Platform.isAndroid,
          backEnabled:
              !_usesFullScreenBrowserOverlay &&
              _browserPaneVisible &&
              !_aiPaneActive,
          child:
              !_usesFullScreenBrowserOverlay &&
                  (_webPaneTabs.isNotEmpty || _browserPanePainted)
              ? _buildAuthenticatedWebPage()
              : const SizedBox.shrink(),
        ),
        ai: EcjtuPaneSurface(
          ownsSystemBack: Platform.isAndroid,
          backEnabled: _aiPaneActive,
          child: SafeArea(
            minimum: EcjtuMetrics.mobileHomeMinimum(context),
            bottom: false,
            child: RemoteFeatures.chat && _aiDockCreated && _aiIntegration != null
                ? _retainedMobileAiChatBody()
                : const SizedBox.shrink(),
        ),
      ),
    ),
  );

  Widget _retainedMobileAiChatBody() {
    final identity = ('mobile', _aiChat, _aiIntegration!.bridge);
    if (_aiPaneBodyIdentity != identity) {
      _aiPaneBodyIdentity = identity;
      _aiPaneBody = AiProtectedControls(
        child: AiChatPage(
          key: _mobileAiPageKey,
          docked: true,
          onFloat: _launchMobileChat,
          bridge: _aiIntegration!.bridge,
          controller: _aiChat,
          draftController: _aiDraft,
          onFirstLayoutReady: () {
            final ready = _aiPaneLayoutReady;
            if (ready != null && !ready.isCompleted) ready.complete();
          },
          onBack: () => unawaited(_closeAiPane()),
        ),
      );
    }
    return _aiPaneBody!;
  }

  void _rememberPersonal(PersonalLink item) {
    final account = _runtime.activeAccount;
    if (_desktopShell || account == null || item.id.isEmpty) return;
    unawaited(
      PersonalSpace(account.studentId).visit(item).catchError((Object _) {}),
    );
  }

  Future<void> _personalDiary(AccountIdentity account) async {
    final id = account.studentId;
    if (!mounted || _runtime.activeAccount?.studentId != id) return;
    final drawer = _profileRoute;
    if (_selected != AppTab.calendar || _showMobileMessages) {
      _onRootNavigationChanged(_rootTabs.indexOf(AppTab.calendar));
    }
    if (_pendingNoticeFromCalendar && _showNoticesCalendar) {
      _returnToCalendarFromNotice();
    }

    // The drawer pops before invoking this action. Let the calendar lay out
    // behind it and start the detail transition once the toolbar is at rest.
    await drawer?.completed;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _runtime.activeAccount?.studentId != id ||
        _selected != AppTab.calendar || !_mobileNavigationRoot ||
        _showAccountManager || _profileRoute != null) return;
    await CalendarPageKey(this, id).currentState?.openDiary();
  }

  List<WorkbenchSearchEntry> get _drawerTools => [
    ...WorkbenchSearchCatalog.roots(
      noticesAvailable: _displayAccount?.authMode != AuthMode.jwxt,
    ),
    ...WorkbenchSearchCatalog.personalSections,
    for (final e in WorkbenchSearchCatalog.enhancements)
      if (e.title != '电费充值' || _displayAccount?.authMode == AuthMode.mobile) e,
  ].where(BusinessAccess.entry).toList(growable:false);

  PersonalLink _catalogLink(WorkbenchSearchEntry e) {
    final app = e.application;
    if (app != null) return _applicationLink(app, false);
    return PersonalLink(
      e.kind.name,
      e.title,
      e.title,
      icon: e.icon,
      group: switch (e.kind) {
        WorkbenchSearchKind.root => '工作台',
        WorkbenchSearchKind.enhancement => '增强插件',
        WorkbenchSearchKind.smartWorkUrl =>
          e.detail.split('·').skip(1).firstOrNull ?? '学工服务',
        _ => '学工信息',
      },
    );
  }

  PersonalLink _applicationLink(MobileApplication app, bool campus) =>
      PersonalLink(
        campus ? 'campus' : 'mobile',
        app.id,
        app.name,
        source: app.source,
        icon: mobileApplicationIcon(app),
        group: campus ? '交大应用' : '移动应用',
      );

  Stream<List<PersonalLink>> _favoriteCatalog() async* {
    final account = _runtime.activeAccount;
    if (account == null) return;
    final offline = _settings.offlineMode;
    late final cache = _runtime.readSmartWorkCached();
    final requests = <Future<({String source, bool live, List<PersonalLink> links})?>>[];
    void load(String source, bool live, Future<List<PersonalLink>> work) {
      requests.add(work.then<({String source, bool live, List<PersonalLink> links})?>(
        (links) => (source: source, live: live, links: links),
        onError: (Object _) => null,
      ));
    }
    if (BusinessAccess.mobile && account.authMode == AuthMode.mobile) {
      final fresh = !offline && _runtime.mobileApplicationsFresh;
      for (final live in [if (!fresh) false, if (!offline) true]) {
        load('mobile', live, _runtime.loadMobileApplications(
          offline: !live, allowStaleOnFailure: false,
        ).then((apps) => [for (final app in apps) _applicationLink(app, false)]));
      }
    }
    if (BusinessAccess.campus && account.authMode != AuthMode.jwxt) {
      final fresh = !offline && _runtime.campusApplicationsFresh;
      for (final live in [if (!fresh) false, if (!offline) true]) {
        load('campus', live, _runtime.loadCampusApplications(offline: !live)
            .then((apps) => [for (final app in apps) _applicationLink(app, true)]));
      }
    }
    // Both menus share a snapshot. Fresh online menus read the same snapshot
    // as the offline pass, so only request a second batch for expired sources.
    for (final live in [false, if (!offline) true]) {
      if (BusinessAccess.services && (!live || !_runtime.smartWorkServiceMenuFresh)) {
        final services = live ? _runtime.loadSmartWorkServiceMenu()
            : cache.then((data) => data.serviceMenu);
        load('service', live, services.then((items) => [
          for (final e in items) _catalogLink(WorkbenchSearchCatalog.service(e)),
        ]));
      }
      if (BusinessAccess.info && (!live || !_runtime.smartWorkPersonalMenuFresh)) {
        final personal = live ? _runtime.loadSmartWorkPersonalMenu()
            : cache.then((data) => data.menuItems);
        load('personal', live, personal.then((items) => [
          for (final e in items)
            if (e.name.isNotEmpty) _catalogLink(WorkbenchSearchCatalog.personal(e)),
        ]));
      }
    }
    final fresh = <String>{};
    final groups = <String, List<PersonalLink>>{};
    await for (final batch in Stream.fromFutures(requests)) {
      if (!mounted || _runtime.activeAccount?.studentId != account.studentId ||
          _runtime.activeAccount?.authMode != account.authMode) return;
      if (batch == null || !batch.live && fresh.contains(batch.source)) continue;
      if (batch.live) fresh.add(batch.source);
      groups[batch.source] = batch.links;
      yield List.unmodifiable(groups.values.expand((items) => items));
    }
  }

  Future<void> _openWorkbenchLookup() async {
    _prepareWorkbenchBrowser();
    final owner = _displayAccount?.studentId;
    final selected = await showMobileCatalog(
      context,
      available: {for (final e in _drawerTools.map(_catalogLink)) e.key: e},
      catalog: _favoriteCatalog(),
      recent: owner == null ? null : PersonalSpace(owner),
    );
    if (mounted && owner == _displayAccount?.studentId && selected != null)
      await _openPersonalItem(selected, fromDrawer: false);
  }

  void _trackPersonalReturn(AccountIdentity? account) {
    final target = _personalReturn;
    if (target == null) return;
    if (account == null || target.id != account.studentId) {
      _personalReturn = null;
      return;
    }
    if (_showWebPage ||
        _webPaneClosing ||
        (!_showMobileMessages && !_mobileNavigationRoot)) {
      _personalEntered = true;
      return;
    }
    if (!_personalEntered) return;
    _personalReturn = null;
    _personalEntered = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _displayAccount?.studentId != target.id ||
          _profileRoute?.isCurrent == true)
        return;
      _openProfileDrawer(
        account,
        afterOpen: () {
          if (_rootTabs.contains(target.tab) && target.tab != _selected)
            _onRootNavigationChanged(_rootTabs.indexOf(target.tab));
          if (target.messages && !_showMobileMessages) _openMobileMessages();
        },
      );
    });
  }

  Future<void> _openPersonalItem(
    PersonalLink item, {
    bool fromDrawer = true,
  }) async {
    if (!BusinessAccess.link(item.kind,item.id)) return;
    if (!_runtime.recovery.manualRequest) {
      return _runtime.recovery.runManualRequest(
        () => _openPersonalItem(item, fromDrawer: fromDrawer),
      );
    }
    final account = _runtime.activeAccount;
    if (account == null) return;
    final route = fromDrawer ? _profileRoute : null;
    if (fromDrawer && (route?.isCurrent != true || _openingPersonal != null)) return;
    _openingPersonal = route;
    bool current() => mounted &&
        _runtime.activeAccount?.studentId == account.studentId &&
        _runtime.activeAccount?.authMode == account.authMode &&
        (route == null || (route == _profileRoute && route.isCurrent));
    _personalLanding = null;
    _personalReturn = !fromDrawer
        ? null
        : (
            id: account.studentId,
            tab: _selected,
            messages: _showMobileMessages,
          );
    _personalEntered = false;
    Future<void> removeMissing() async {
      if (!current() || !fromDrawer || _settings.offlineMode || _runtime.isDemoAccount) return;
      await PersonalSpace(account.studentId).removeEntry(item);
    }
    try {
      if (item.kind == 'academic') {
        final target = _buildMobileAcademicDirectory(
          false,
        ).entries.where((e) => e.label == item.id).firstOrNull;
        if (target != null) {
          _onRootNavigationChanged(_rootTabs.indexOf(AppTab.academic));
          target.onTap();
          return;
        }
      } else if (_rootTabs.contains(AppTab.workbench)) {
        if (item.kind == 'notice') {
          _openNoticeFromCalendar(item.id);
          return;
        }
        if (item.kind != 'campus' && item.kind != 'mobile') {
          bool matches(WorkbenchSearchEntry e) =>
              e.kind.name == item.kind && e.title == item.id;
          var entry = _drawerTools.where(matches).firstOrNull;
          if (entry == null) {
            final offline = _settings.offlineMode;
            final service = item.kind == 'smartWorkUrl';
            final fresh = service ? _runtime.smartWorkServiceMenuFresh : _runtime.smartWorkPersonalMenuFresh;
            final cached = offline ? await _runtime.readSmartWorkCached() : null;
            Future<List<WorkbenchSearchEntry>> options({bool force = false}) async =>
                service
                    ? (cached?.serviceMenu ?? await _runtime.loadSmartWorkServiceMenu(force: force))
                        .map(WorkbenchSearchCatalog.service).toList()
                    : (cached?.menuItems ?? await _runtime.loadSmartWorkPersonalMenu(force: force))
                        .where((e) => e.name.isNotEmpty)
                        .map(WorkbenchSearchCatalog.personal).toList();
            var items = await options();
            entry = items.where(matches).firstOrNull;
            if (!current()) return;
            if (entry == null && fresh && fromDrawer && !offline) {
              items = await options(force: true);
              entry = items.where(matches).firstOrNull;
            }
            if (entry == null && items.isNotEmpty && !offline) await removeMissing();
          }
          if (!current()) return;
          if (entry != null) {
            _rememberPersonal(item);
            await _openWorkbenchSearchEntryImpl(entry);
            return;
          }
        }
        final campus = item.kind == 'campus';
        if (campus ||
            item.kind == 'mobile' && account.authMode == AuthMode.mobile) {
          final offline = _settings.offlineMode;
          final fresh = campus
              ? _runtime.campusApplicationsFresh
              : item.source == 'smart-work'
              ? _runtime.smartWorkServiceMenuFresh
              : _runtime.mobileApplicationsFresh;
          Future<({List<MobileApplication> items, bool verified})> apps({bool force = false}) =>
              _runtime.personalApplications(
                campus: campus, source: item.source, entryId: item.id,
                offline: offline, force: force,
              );
          MobileApplication? find(List<MobileApplication> items) => items
              .where((e) => e.id == item.id && e.source == item.source).firstOrNull;
          var directory = await apps();
          if (!current()) return;
          var app = find(directory.items);
          if (app == null && fresh && fromDrawer && !offline) {
            directory = await apps(force: true);
            if (!current()) return;
            app = find(directory.items);
          }
          if (app == null && directory.verified) await removeMissing();
          if (app != null) {
            if (campus) {
              await _openCampusApplicationImpl(app);
            } else {
              await _openMobileApplicationImpl(app);
            }
            return;
          }
        }
      }
      _personalReturn = null;
      _showDataSyncMessage('当前登录系统中找不到这个入口');
    } catch (e) {
      if (mounted) _showDataSyncMessage(_errorText(e));
    } finally {
      if (route != null && _openingPersonal == route) {
        await WidgetsBinding.instance.endOfFrame;
        if (mounted && _openingPersonal == route) {
          _setState(() => _openingPersonal = null);
          if (current() && !_showWebPage && !_sharedPaneVisible &&
              !_showMobileMessages && !_mobileNavigationRoot) {
            _personalLanding = _personalPage;
            route.navigator!.pop();
          } else {
            _personalReturn = null;
            _personalEntered = false;
          }
        }
      }
    }
  }

  void _openProfileDrawer(
    AccountIdentity account, {
    VoidCallback? afterOpen,
  }) {
    final previous = _profileRoute;
    if (previous != null) {
      if (previous.isActive) return;
      // A popped route owns the shared toolbar surface until its overlay
      // has been removed, even though it is no longer current.
      final origin = (_mobileNavigationEpoch, _mobileNavigationIdentity);
      previous.completed.then((_) {
        if (!mounted || _profileRoute != null ||
            _displayAccount?.studentId != account.studentId ||
            origin != (_mobileNavigationEpoch, _mobileNavigationIdentity)) {
          return;
        }
        _openProfileDrawer(account, afterOpen: afterOpen);
      });
      return;
    }
    final reduced = MediaQuery.disableAnimationsOf(context);
    final navigator = Navigator.of(_workspaceDialogContext);
    Future<void> manage({bool add = false}) =>
        _openAccountManagerImpl(add: add, drawerOwner: account.studentId);

    var active = account;
    if (account.className.isEmpty || account.enrollmentStatus.isEmpty) {
      final scores = _displayScoreSnapshot;
      active = account.copyWith(
        className: account.className.isEmpty ? scores.className : null,
        enrollmentStatus: account.enrollmentStatus.isEmpty
            ? scores.enrollmentStatus
            : null,
      );
    }

    Iterable<PersonalLink> academicLinks() sync* {
      for (final entry in _buildMobileAcademicDirectory(false).entries) {
        yield PersonalLink(
          'academic',
          entry.label,
          entry.label,
          icon: entry.icon ?? '',
          group: '教务',
        );
      }
    }

    var settingsOpen = false;
    var managerOrigin = Offset.zero;
    var popoverOpen = false;
    final sharedAction = _hasApplicationAccess &&
        (afterOpen != null || (_showMobileMessages ? !_mobileConversationOpen : _mobileNavigationRoot));
    late final _ProfileRoute route;
    late final rootReturn = ProfileReturnButton(
      animation: route.animation!,
      surfaceKey: _profileSurfaceKey,
    );

    Widget returnAction(double progress) {
      final detail = !_showMobileMessages && !_mobileNavigationRoot;
      final grouped = _selected == AppTab.workbench && !_showMobileMessages;
      if (!detail && !grouped) return rootReturn;
      return ProfileReturnButton(
        animation: route.animation!,
        detail: detail,
        grouped: grouped,
        surfaceKey: _profileSurfaceKey,
        dragProgress: progress,
      );
    }

    final profile = AiControlsScope.captureDialog(
        _aiWorkspaceKey.currentContext ?? context,
        ValueListenableBuilder<int>(
        valueListenable: _accountOverlayRevision,
        builder: (_, _, panel) => Stack(
          fit: StackFit.expand,
          children: [
            panel!,
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: Duration(milliseconds: reduced ? 0 : 315),
                reverseDuration: Duration(milliseconds: reduced ? 0 : 225),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, progress) => AnimatedBuilder(
                  animation: progress,
                  child: child,
                  builder: (context, panel) {
                    final size = MediaQuery.sizeOf(context);
                    final t = progress.value;
                    final from = managerOrigin - size.center(Offset.zero);
                    return IgnorePointer(
                      ignoring: progress.status != AnimationStatus.completed,
                      child: Stack(fit: StackFit.expand, children: [
                        ColoredBox(color: Colors.black.withValues(alpha: .32 * t)),
                        Transform.translate(
                          offset: from * (1 - t),
                          child: Transform.scale(
                            scale: .48 + .52 * t,
                            child: Opacity(opacity: (t * 1.5).clamp(0, 1), child: panel),
                          ),
                        ),
                      ]),
                    );
                  },
                ),
                child: _managerDrawerOwner == account.studentId && _showAccountManager
                    ? LocalBackdropScope(child: _buildAccountManagerOverlay())
                    : null,
              ),
            ),
          ],
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: MobileAccountDrawer(
            externalReturn: sharedAction,
            onPopoverChanged: (value) => popoverOpen = value,
            active: active,
            accounts: _savedAccounts,
            multi: _settings.experimentalMultiAccount,
            onSwitch: _switchAccountFromManager,
            onManage: manage,
            onManagerOrigin: (point) => managerOrigin = point,
            onAdd: () => manage(add: true),
            onSignOut: _signOut,
            onSettings: () async {
              if (settingsOpen) return;
              settingsOpen = true;
              try {
                await _settingsDrawer();
              } finally {
                settingsOpen = false;
              }
            },
            onDiary: () => _personalDiary(account),
            onOpen: _openPersonalItem,
            loadCatalog: _rootTabs.contains(AppTab.workbench)
                ? () => _favoriteCatalog()
                : null,
            workbench: _rootTabs.contains(AppTab.workbench)
                ? _drawerTools.map(_catalogLink)
                : const <PersonalLink>[],
            academic: academicLinks(),
            onSync: _settings.showDataSyncControls ? _requestDataRefresh : null,
          ),
        ),
      ));
    route = _ProfileRoute(
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: reduced
          ? Duration.zero
          : MobileDrawerMotion.duration,
      transitionBuilder: (_, _, _, child) =>
          ValueListenableBuilder<double>(
            valueListenable: _profileProgress,
            child: child,
            builder: (ctx, progress, panel) => BackdropSampling(
              paused: BackdropSampling.pausedOf(ctx) || (progress > 0 && progress < 1),
              child: Stack(fit: StackFit.expand, children: [
              FractionalTranslation(
                translation: Offset(MobileDrawerMotion.offset(progress), 0),
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragUpdate: (details) {
                    if (_showAccountManager || popoverOpen || reduced) return;
                    route.drag(details.delta.dx / MediaQuery.sizeOf(ctx).width);
                  },
                  onHorizontalDragEnd: (details) => route.settle(details.primaryVelocity ?? 0),
                  onHorizontalDragCancel: () => route.settle(0, cancel: true),
                  child: MobileSheetUnderlay(child: RepaintBoundary(child: panel)),
                ),
              ),
              if (sharedAction && progress > 0 && _selected != AppTab.settings)
                ValueListenableBuilder<int>(
                  valueListenable: _accountOverlayRevision,
                  builder: (_, __, ___) => (_managerDrawerOwner == account.studentId &&
                          _showAccountManager)
                      ? const SizedBox.shrink()
                      : Builder(builder: (scaledContext) => SafeArea(
                          minimum: EcjtuMetrics.mobileHomeMinimum(scaledContext),
                          child: Align(alignment: Alignment.topRight,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 21,
                                top: EcjtuMobileHeader.topGap +
                                  (EcjtuMobileHeader.toolbarExtent - 44) / 2),
                              child: returnAction(progress),
                            ),
                          ),
                        )),
                ),
            ])),
          ),
      pageBuilder: (_, __, ___) => profile,
    );
    _profileRoute = route;
    navigator.push(route);
    final animation = route.animation!;
    var delivered = false;
    const push = MobileDrawerMotion.curve;
    var lastTime = animation.value;
    double? returnTime;
    var returnOffset = 0.0;
    void sync() {
      if (!mounted || _profileRoute != route) return;
      final time = animation.value;
      if (animation.status == AnimationStatus.dismissed) {
        _profileProgress.value = 0;
      } else if (route.tracking && animation.status != AnimationStatus.reverse) {
        _profileProgress.value = time;
      } else if (animation.status == AnimationStatus.reverse) {
        if (returnTime == null) {
          returnTime = lastTime;
          returnOffset = _profileProgress.value;
        }
        final start = returnTime!;
        final elapsed = start == 0 ? 1.0 : (1 - time / start).clamp(0.0, 1.0);
        _profileProgress.value = returnOffset * (1 - push.transform(elapsed));
      } else {
        _profileProgress.value = push.transform(time);
      }
      lastTime = time;
      if (!delivered && animation.isCompleted) {
        delivered = true;
        afterOpen?.call();
        if (afterOpen == null && Platform.isAndroid && NativeBackdrop.enabled &&
            !ui.ImageFilter.isShaderFilterSupported) {
          final overlay = navigator.overlay;
          if (overlay != null) {
            MobileAccountDrawer.settingsEntry.schedule(
              overlay,
              canRun: () => mounted && _profileRoute == route &&
                  route.isCurrent && animation.isCompleted && !route.tracking &&
                  !settingsOpen && !popoverOpen && !_showAccountManager &&
                  !reduced && !MediaQuery.highContrastOf(context),
            );
          }
        }
      }
    }

    animation.addListener(sync);
    sync();
    route.completed.whenComplete(() {
      animation.removeListener(sync);
      if (mounted && _profileRoute == route) {
        _profileRoute = null;
        _profileProgress.value = 0;
        _warmSettingsWhenIdle();
      }
    });
  }

  Future<void> _settingsDrawer({SettingsSection? initial}) {
    final sections = <SettingsSection>[if (initial != null) initial];
    final base = sections.length;
    ModalRoute<void>? owner;
    return showMobileSheet<void>(
      context: _aiWorkspaceKey.currentContext ?? context,
      // Reading ModalRoute.of from the sheet builder subscribes the entire
      // settings tree to every change in route status, including child dialogs.
      onRouteCreated: (route) => _mobileSettingsRoute = owner = route,
      builder: (sheet) => StatefulBuilder(builder: (_, update) {
        void back() {
          if (sections.length == base) {
            Navigator.pop(sheet);
          } else {
            update(sections.removeLast);
          }
        }
        return _buildRootPage(AppTab.settings, sheet: (
            hasParent: sections.length > base,
            section: sections.lastOrNull,
            select: (section) => update(() => sections.add(section)),
            back: back,
            manage: (add) {
              final section = sections.lastOrNull;
              unawaited(_openAccountManagerImpl(
                add: add,
                settingsSheet: sheet,
                stillSelected: () => sections.lastOrNull == section,
              ));
            },
          ));
      }),
    ).whenComplete(() {
      if (identical(_mobileSettingsRoute, owner)) _mobileSettingsRoute = null;
    });
  }

  void _openMobileSettings(SettingsSection section) {
    FocusManager.instance.primaryFocus?.unfocus(
      disposition: UnfocusDisposition.scope,
    );
    if (_selected == AppTab.settings &&
        _mobileDetailTabs.contains(AppTab.settings) &&
        _aiSettingsSection == section)
      return;
    _setState(() {
      _selected = AppTab.settings;
      _showMobileMessages = false;
      _aiSettingsSection = section;
      _aiSettingsRevision++;
      _mobileDetailTabs.add(AppTab.settings);
    });
  }

  Object get _personalPage => (
    _selected, _activeBusinessPage, _academicPage, _academicToolView,
    _smartWorkPage, _enhancementPage, _physicsCatalogOpen,
    _showPhysicsCalculator, _noticesCalendarOpen,
  );

  bool _returnToPersonal() {
    final origin = _personalReturn;
    final account = _displayAccount;
    if (origin != null && account != null && origin.id == account.studentId &&
        _personalLanding == _personalPage && _profileRoute == null) {
      _personalReturn = null;
      _personalLanding = null;
      _personalEntered = false;
      _openProfileDrawer(account, afterOpen: () {
        _setState(() {
          if (_selected == AppTab.academic) {
            _mobileDetailTabs.remove(AppTab.academic);
          } else if (_selected == AppTab.workbench) {
            _showPhysics = _showSmartWork = _showEnhancements =
                _showMobileApplications = _showCampusApplications =
                _showNoticesCalendar = _showWorkbenchSearch = false;
          }
        });
        if (_selected != origin.tab) _onRootNavigationChanged(_rootTabs.indexOf(origin.tab));
        if (origin.messages) _openMobileMessages();
      });
      return true;
    }
    return false;
  }

  void _mobileBack() {
    if (_returnToPersonal()) return;
    if (_selected == AppTab.settings && _mobileNavigationRoot) {
      _onRootNavigationChanged(_rootTabs.indexOf(AppTab.calendar));
      return;
    }
    if (_showMobileMessages) {
      _setState(() => _showMobileMessages = false);
      return;
    }
    if ((_selected == AppTab.workbench || _pendingNoticeFromCalendar) &&
        _showNoticesCalendar &&
        _noticesCalendarKey.currentState != null) {
      _noticesCalendarKey.currentState!.back();
      return;
    }
    if (_selected == AppTab.workbench && _showSmartWork) {
      final page = _smartWorkKey.currentState;
      if (page != null) {
        page.back();
        return;
      }
    }
    _setState(() {
      if (_selected == AppTab.academic) {
        if (_academicPage == AcademicPage.curriculum &&
            _academicToolView != 0) {
          _academicToolView = 0;
        } else {
          _mobileDetailTabs.remove(AppTab.academic);
        }
      } else if (_selected == AppTab.settings) {
        if (const {
          SettingsSection.terms,
          SettingsSection.privacy,
          SettingsSection.personalInformation,
          SettingsSection.openSource,
        }.contains(_aiSettingsSection)) {
          _aiSettingsSection = SettingsSection.about;
          _aiSettingsRevision++;
        } else {
          _mobileDetailTabs.remove(AppTab.settings);
        }
      } else if (_selected == AppTab.workbench) {
        if (_showPhysicsCalculator) {
          _showPhysicsCalculator = false;
          _physicsCalculatorId = null;
        } else if (_showPhysics && _physicsCatalogOpen) {
          _physicsCatalogOpen = false;
        } else if (_showEnhancements &&
            _enhancementPage != EnhancementsPageView.menu) {
          _enhancementPage = EnhancementsPageView.menu;
        } else {
          _showPhysics = _showSmartWork = _showEnhancements =
              _showMobileApplications = _showCampusApplications =
                  _showNoticesCalendar = _showWorkbenchSearch = false;
        }
      }
    });
  }

  Widget _buildMobileScaffold(
    AccountIdentity? account, {
    required bool includeWeb,
  }) => ValueListenableBuilder<double>(
    valueListenable: _profileProgress,
    builder: (ctx, progress, child) => BackdropSampling(
      paused: BackdropSampling.pausedOf(ctx) || (progress > 0 && progress < 1),
      child: MobileDrawerMotion.push(progress, child!),
    ),
    child: RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = EcjtuMobileShell.splitOf(context, constraints.maxWidth);
          final enabled =
              !wide &&
              account != null &&
              _selected != AppTab.settings &&
              (_showMobileMessages
                  ? !_mobileConversationOpen
                  : _mobileNavigationRoot) &&
              !_sharedPaneVisible &&
              !_showAccountManager;
          return GestureDetector(
            onHorizontalDragEnd: enabled
                ? (details) {
                    if ((details.primaryVelocity ?? 0) > 280 &&
                        _profileRoute == null &&
                        (_showMobileMessages
                            ? !_mobileConversationOpen
                            : _mobileNavigationRoot)) {
                      _openProfileDrawer(account);
                    }
                  }
                : null,
            child: _buildMobileAdaptiveScaffold(
              account,
              includeWeb: includeWeb,
              wide: wide,
            ),
          );
        },
      ),
    ),
  );

  Widget _buildMobileAdaptiveScaffold(
    AccountIdentity? account, {
    required bool includeWeb,
    required bool wide,
  }) {
    _trackPersonalReturn(account);
    final masterTitle = _railLabel(_selected);
    final conversation = _showMobileMessages && _mobileMessagesSection == 1 && !wide &&
        _settings.messagesEnabled && _conversationHeader?.owner == account?.studentId
        ? _conversationHeader : null;
    final home =
        account != null &&
        (_showMobileMessages
            ? !_mobileConversationOpen
            : _selected != AppTab.settings &&
                (_mobileNavigationRoot || (wide && _mobileCalendarDiaryOpen)));
    final routed = account != null && !wide && (_showMobileMessages || _selected != AppTab.settings);
    final communications =
        account?.authMode == AuthMode.mobile && !_settings.hideMessagesEntry;
    final tabs = _rootTabs.where((tab) => tab != AppTab.settings).toList();
    final settingsRoot = _selected == AppTab.settings && _mobileNavigationRoot;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (Platform.isIOS &&
            _showAccountManager &&
            _accountOverlayOwner == null)
          Positioned.fill(
            child: ColoredBox(
              color: EcjtuColors.surfaceFor(context),
              child: _accountManagerBackdrop == null
                  ? null
                  : RawImage(image: _accountManagerBackdrop!, fit: BoxFit.fill),
            ),
          ),
        Offstage(
          key: const ValueKey('mobile-account-underlay'),
          offstage:
              Platform.isIOS &&
              _showAccountManager &&
              _accountOverlayOwner == null,
          child: IgnorePointer(
            key: _accountBackdropKey,
            ignoring: _showAccountManager,
            child: EcjtuNavigationActivity(
              active: !_showAccountManager,
              child: EcjtuRetainedToolbar(
                rootPage: routed && !_showMobileMessages &&
                        _selected == AppTab.workbench
                    ? AppTab.workbench.name
                    : null,
                visible: home,
                sideInset: EcjtuMobileHeader.sideInset,
                child: EcjtuMobileShell(
                showHeader: home,
                backTargets: routed
                    ? _mobileBackTargets : null,
                headerOwner: !routed ? null : _showMobileMessages
                    ? 'messages'
                    : _selected.name,
                header: EcjtuMobileHeader(
                  key: _rootToolbarKey,
                  profileSurfaceKey: _profileSurfaceKey,
                  conversation: conversation,
                  drawerProgress: home || routed ? _profileProgress : null,
                  onMenu: home || routed ? () => _openProfileDrawer(account) : null,
                  pageTitle: _showMobileMessages
                      ? conversation?.title ?? '通讯'
                      : _selected == AppTab.calendar
                      ? null
                      : masterTitle,
                  onSearch:
                      !_showMobileMessages && _selected == AppTab.workbench
                      ? _openWorkbenchLookup
                      : null,
                  messageSection:
                      _showMobileMessages && _settings.messagesEnabled && conversation == null
                      ? _mobileMessagesSection
                      : null,
                  retainedMessageSection: communications && _settings.messagesEnabled
                      ? _mobileMessagesSection
                      : null,
                  onMessageSection: (index) => _setState(() {
                    _mobileMessagesSection = index;
                    _mobileMessagesNavigationRevision++;
                  }),
                  compactBrand: true,
                  brandTitle: 'HuaZhu',
                  onCommunications:
                      account?.authMode == AuthMode.mobile &&
                          !_settings.hideMessagesEntry
                      ? _openMobileMessages
                      : null,
                  name: account?.studentName,
                  studentId: account?.studentId,
                  system: _settings.originalLoginSystem
                      ? account?.authMode.displayName
                      : null,
                  badge: AppEdition.badge,
                  date: '$_headerDateLabel ${_headerWeekLabel ?? ''}'.trim(),
                  syncStatus: _headerSyncFeedback,
                  showSync: _settings.showDataSyncControls,
                  refreshing: _headerRefreshing,
                  onRefresh: _requestDataRefresh,
                  showAccount: _settings.showMobileHeaderAccount,
                  onAi: RemoteFeatures.chat && (home || routed) && _hasApplicationAccess
                      ? () => _openAiChat(fresh: true) : null,
                  onAccount: account != null
                      ? () => _openMobileSettings(SettingsSection.profile)
                      : null,
                ),
                contentOwnsSplit: true,
                masterTitle: masterTitle,
                detailOpen: settingsRoot || !_mobileNavigationRoot,
                showNavigation: _showMobileMessages
                    ? conversation == null
                    : _selected != AppTab.settings,
                navigationCover: _showMobileMessages && !wide &&
                        _mobileMessagesSection == 1 && _settings.messagesEnabled &&
                        BusinessAccess.chat
                    ? _conversationProgress
                    : null,
                // DiaryPage owns both the reader's first back and the save guard.
                onBack: _showAccountManager || _showWebPage || _aiPaneActive ||
                        _mobileCalendarDiaryOpen
                    ? null
                    : routed && !_showMobileMessages &&
                          _selected == AppTab.academic &&
                          _academicPage == AcademicPage.scores
                    ? () => (_mobileBackTargets.values.lastOrNull ?? _mobileBack)()
                    : _mobileBack,
                destinations: [
                  for (final tab in tabs)
                    EcjtuMobileDestination(
                      tab == AppTab.calendar ? '主页' : _railLabel(tab),
                      tab == AppTab.calendar
                          ? 'mobile_home.svg'
                          : _railIcon(tab),
                    ),
                  if (communications)
                    const EcjtuMobileDestination('通讯', 'communication.svg'),
                ],
                selectedIndex: _showMobileMessages && communications
                    ? tabs.length
                    : tabs.indexOf(_selected).clamp(0, tabs.length - 1),
                onSelected: (index) {
                  _personalReturn = null;
                  if (index == tabs.length) {
                    if (!_showMobileMessages) _openMobileMessages();
                  } else {
                    _onRootNavigationChanged(_rootTabs.indexOf(tabs[index]));
                  }
                },
                content: _PersonalMotionScope(
                  suppress: _openingPersonal != null && _profileProgress.value == 1,
                  child: EcjtuDesktopNavigationScope(
                  secondaryVisible: false,
                  child: _mobileWorkbenchBody(
                    includeWeb: includeWeb,
                    wide: wide,
                  ),
                  ),
                ),
                ),
              ),
            ),
          ),
        ),
        if (_showAccountManager && _accountOverlayOwner == null)
          Positioned.fill(child: _buildAccountManagerOverlay()),
      ],
    );
  }
}

class _PersonalMotionScope extends StatelessWidget {
  const _PersonalMotionScope({required this.suppress, required this.child});
  final bool suppress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: suppress ? media.copyWith(disableAnimations: true) : media,
      child: child,
    );
  }
}
