part of 'app_shell.dart';

extension _AppShellAi on _AppShellState {
  void _remoteFeaturesChanged() {
    if (!mounted) return;
    final previous = _blockedFeatures;
    _blockedFeatures = RemoteFeatures.current.disabled;
    if (setEquals(previous, _blockedFeatures)) return;
    bool resumed(RemoteFeature feature) =>
        previous.contains(feature) && !_blockedFeatures.contains(feature);
    _reconcileWorkbenchAccess();
    if (!BusinessAccess.mail) _stopMobileMessagePolling();
    if (_hasApplicationAccess) {
      if (resumed(RemoteFeature.mail)) _startMobileMessagePolling();
      if (BusinessAccess.home && (resumed(RemoteFeature.calendar) ||
          (_settings.customCalendarEnabled &&
              previous.contains(RemoteFeature.customCalendar) !=
              _blockedFeatures.contains(RemoteFeature.customCalendar)))) {
        unawaited(_loadCalendarForDate(_calendarDate, force: true));
      }
      final section = _academicPage == AcademicPage.scores
          ? RemoteFeature.scores
          : BusinessAccess.academicSection(_arrangementSection.name);
      if (_selected == AppTab.academic && resumed(section)) {
        _ensureAcademicPageData();
      }
    }
    if (!BusinessAccess.browser && _showWebPage) unawaited(_closeWebPage());
    final chatClosed = _chatAvailable && !RemoteFeatures.chat;
    final connectionChanged = _connectionAvailable != RemoteFeatures.connection;
    final previewChanged = _previewAvailable != RemoteFeatures.preview;
    _chatAvailable = RemoteFeatures.chat;
    _connectionAvailable = RemoteFeatures.connection;
    _previewAvailable = RemoteFeatures.preview;
    if (chatClosed) {
      _mobileFloatRequest.value = -(_mobileFloatRequest.value.abs() + 1);
      final ready = _aiPaneLayoutReady;
      if (ready != null && !ready.isCompleted) ready.complete();
      _aiPanePreparing = false;
      final route = _aiChatRoute;
      if (route != null && route.isActive) route.navigator?.removeRoute(route);
      final window = _aiChatWindow;
      if (window != null && (window.detached || window.opening)) {
        unawaited(window.dock().catchError((Object _) {}));
      }
      if (_aiDockOpen) unawaited(_closeAiPane());
    }
    if (connectionChanged) {
      if (!RemoteFeatures.connection && _aiSettingsSection == SettingsSection.aiConnection) {
        _aiSettingsSection = SettingsSection.data;
        _aiSettingsRevision++;
      }
      unawaited(_syncAiConnection());
    }
    if (previewChanged) {
      if (!RemoteFeatures.preview) {
        _resetNoticePreview();
      } else if (_settings.showNoticePreview && _hasApplicationAccess && _selected == AppTab.calendar) {
        unawaited(_loadNoticePreview());
      }
    }
    _aiIntegration?.bridge.notifyContextChanged();
    _setState(() {});
  }

  Future<void> _syncAiConnection() {
    // A rapid stop/start must finish closing the old listener before rebinding.
    final shouldRun = RemoteFeatures.connection;
    return _connectionUpdate = _connectionUpdate.then((_) async {
      final service = _aiIntegration;
      if (!mounted || !_desktopShell || service == null) return;
      if (!shouldRun || !RemoteFeatures.connection) {
        await service.stop();
      } else if (service.supportsExternalConnection && service.endpoint == null) {
        await service.start();
      }
    }).catchError((Object _) {});
  }

  Future<void> _initializeAi() async {
    if (!mounted) return;
    final scope = AiNetworkScope(
      unlimited: true,
      readAccountId: () => _runtime.activeAccount?.studentId,
    );
    _aiAttribution = AiNetworkAttribution(scope);
    AiNativeNetwork.attribution = _aiAttribution;
    _runtime.http.aiNetwork = _aiAttribution;
    EcjtuImageCache.aiNetwork = _aiAttribution;
    _aiApproval = AppAiApproval(
      context: () => mounted
          ? (_aiPaneActive
                ? _aiPaneContextKey.currentContext ?? _workspaceDialogContext
                : _workspaceDialogContext)
          : null,
    );
    _aiControls = AiLocalControls(
      rootContext: () => _aiWorkspaceKey.currentContext,
      scope: scope,
    );
    final bridge = AiBridge(
      toolsEnabled: () => RemoteFeatures.tools,
      browserEnabled: () => RemoteFeatures.browser,
      actionEnabled: BusinessAccess.action,
      dataEnabled: BusinessAccess.data,
      initialActions: [_createAiControlsAction()],
      networkScope: scope,
      beforeAction: _approveAiAction,
      prepareNavigation: _prepareAiNavigation,
      readDocumentFile: _readAiDocumentFile,
      downloadDocument: (kind, id) async {
        final file = await _readAiDocumentFile(kind, id);
        return saveNativeDocument(file.bytes, file.name);
      },
      readPrivacyEnabled: () =>
          _aiChat?.configuration.privacyProtection ?? true,
      readPrivacyFields: _readAiPrivacyFields,
      readMultiAccountAvailable: () =>
          mounted &&
          _hasApplicationAccess &&
          _settings.experimentalMultiAccount,
      readMultiAccountEnabled: () =>
          _aiChat?.configuration.multiAccountInteraction ?? false,
      readAccounts: () async => [
        for (final a in await _runtime.readAccounts())
          AiMultiAccountTarget(
            accountId: a.studentId,
            displayName: a.studentName,
          ),
      ],
      readAccountData: _readAiAccountData,
      switchAccount: _switchAiAccount,
      readSettings: () => AiAppSettings.describe(_settings),
      readData: _readAiData,
      readCurrentData: _readCurrentAiData,
      loadCurrentScores: _loadAiScores,
      readApplicationImages: (args) async {
        if (args['noticeId'] is String) return _readNoticeImages(args);
        await _revealAiWorkspace();
        return _aiControls!.readImages(args);
      },
      readCurrentAccount: _aiAccountSnapshot,
    );
    _aiIntegration = AiIntegrationController(
      bridge: bridge,
      server: AiMcpServer(
        bridge: bridge,
        enabled: () => RemoteFeatures.connection,
        canUseDeveloperTools: AiDeveloperSystemPrompt.toolsEnabled,
        readDeveloperToolRejection: AiDeveloperSystemPrompt.readToolsRejection,
      ),
    );
    bool available() =>
        mounted && _hasApplicationAccess && _runtime.activeAccount != null;
    bool canRefresh() =>
        available() && !_settings.offlineMode && !_dataSyncLoading;
    void open(
      String id,
      String title,
      VoidCallback action, {
      bool Function()? enabled,
    }) {
      bridge.registerAction(
        AiSemanticAction(
          id: id,
          title: title,
          description: '打开$title',
          kind: AiActionKind.openFeature,
          isAvailable: enabled ?? available,
          invoke: (_) {
            _dismissAiPage();
            action();
            return WidgetsBinding.instance.endOfFrame;
          },
        ),
      );
    }

    void root(AppTab tab) => _onRootNavigationChanged(_rootTabs.indexOf(tab));
    open('calendar.open', _desktopShell ? '日历' : '主页', () => root(AppTab.calendar));
    bridge.registerAction(AiSemanticAction(
      id: 'sidebar.close',
      title: '收起个人侧栏',
      description: '回到侧栏下方的应用页面',
      kind: AiActionKind.button,
      isAvailable: () => available() && _profileRoute?.isCurrent == true,
      invoke: (_) => _closeAiProfileDrawer(),
    ));
    open(
      'workbench.open',
      '工作台',
      () => root(AppTab.workbench),
      enabled: () => available() && _rootTabs.contains(AppTab.workbench),
    );
    for (final entry in {
      AcademicPage.scores: ('scores.open', '成绩'),
      AcademicPage.arrangement: ('schedule.open', '课程安排'),
      AcademicPage.curriculum: ('curriculum.open', '培养方案'),
    }.entries) {
      open(entry.value.$1, entry.value.$2, () => _openAcademicPage(entry.key));
    }
    for (final entry in {
      WorkbenchDestination.smartWork: ('smart_work.open', '智慧学工'),
      WorkbenchDestination.noticesAndCalendar: ('notices.open', '通知与校历'),
      WorkbenchDestination.mobileApplications: ('mobile_apps.open', '移动应用'),
      WorkbenchDestination.campusApplications: ('campus_apps.open', '交大应用'),
      WorkbenchDestination.enhancements: ('enhancements.open', '增强插件'),
    }.entries) {
      open(
        entry.value.$1,
        entry.value.$2,
        () => _openWorkbenchDestination(entry.key),
        enabled: () =>
            available() &&
            _runtime.activeAccount?.authMode != AuthMode.jwxt &&
            (entry.key != WorkbenchDestination.mobileApplications ||
                _runtime.activeAccount?.authMode == AuthMode.mobile),
      );
    }
    bridge.registerScoreRefresh(
      isAvailable: () => available() && !_settings.offlineMode && !_demoMode,
    );
    bridge.registerAction(
      AiSemanticAction(
        id: 'data.refresh',
        title: '同步数据',
        description: '获取当前账户最新数据',
        kind: AiActionKind.button,
        isAvailable: () => canRefresh() && !_runtime.isDemoAccount,
        invoke: (_) async {
          final account = _runtime.activeAccount;
          if (account == null || _settings.offlineMode) return;
          _invalidateCurrentQueries(account);
          await _syncInitialData(showMessage: true);
          if (_scoreSyncState == SettingsSyncState.error ||
              _scheduleSyncState == SettingsSyncState.error) {
            throw const AiToolException('fetch_failed', '部分数据暂未同步成功，请查看获取状态');
          }
        },
      ),
    );
    bridge.registerAction(
      AiSemanticAction(
        id: 'calendar.date',
        title: '选择日历日期',
        description: '打开指定日期的日历',
        kind: AiActionKind.button,
        isAvailable: available,
        arguments: [
          AiActionArgument(
            name: 'date',
            title: '日期',
            required: true,
            description: 'YYYY-MM-DD',
            maxLength: 10,
          ),
        ],
        invoke: (args) {
          final date = _aiDate(args['date'], diary: false);
          _dismissAiPage();
          root(AppTab.calendar);
          _onCalendarDateChanged(date);
        },
      ),
    );
    (String, CalendarReadResult)? fetchedDay;
    bridge.registerAction(
      AiSemanticAction(
        id: 'calendar.fetch',
        title: '获取指定日期课程',
        description: '优先读取指定日期缓存；无缓存时获取。用户质疑数据或要求最新数据时设force=true重新获取，再读取日历。',
        kind: AiActionKind.button,
        isAvailable: () => available() && !_settings.offlineMode,
        arguments: [
          AiActionArgument(
            name: 'date',
            title: '日期',
            description: 'YYYY-MM-DD',
            required: true,
            maxLength: 10,
          ),
          AiActionArgument(
            name: 'force',
            title: '重新获取',
            description: '忽略缓存重新获取；近期日期仍沿用日历免费访问窗口。',
            type: AiArgumentType.boolean,
          ),
        ],
        invoke: (args) async {
          final date = _aiDate(args['date'], diary: false);
          final account = _runtime.activeAccount!.studentId;
          final key = _calendarCacheKey(account, date);
          final force = args['force'] == true;
          final result = await _loadCalendarForDate(date, force: force);
          if (!mounted || _runtime.activeAccount?.studentId != account) {
            throw const AiToolException('account_changed', '当前账户已变更');
          }
          if (key != _calendarCacheKey(account, date)) {
            throw const AiToolException('account_changed', '日历来源已变更，请重新查询');
          }
          if (result == null || !result.isSuccess || result.date != diaryDateKey(date) ||
              (force && result.code != null)) {
            final report = AiAppAcademicData.calendarDay(
              date: diaryDateKey(date), result: result, offline: _settings.offlineMode,
            );
            throw AiToolException('fetch_failed', report['summary'] as String);
          }
          fetchedDay = (key, result);
          Timer.run(() => fetchedDay = null);
        },
        readResult: (args) {
          final day = fetchedDay;
          fetchedDay = null;
          final account = _runtime.activeAccount;
          final date = _aiDate(args['date'], diary: false);
          if (!mounted || account == null || day == null ||
              day.$1 != _calendarCacheKey(account.studentId, date)) {
            throw const AiToolException('account_changed', '当前账户已变更');
          }
          final data = AiAppAcademicData.calendarDay(
            date: diaryDateKey(date),
            result: _demoMode && !_runtime.isDemoAccount
                ? DemoModeData.calendar(day.$2)
                : day.$2,
            offline: _settings.offlineMode,
          );
          return data;
        },
      ),
    );
    bridge.registerAction(
      AiSemanticAction(
        id: 'diary.open',
        title: '今日笺',
        description: '打开今天或指定日期的日记',
        kind: AiActionKind.openFeature,
        isAvailable: available,
        arguments: [
          AiActionArgument(
            name: 'date',
            title: '日期',
            description: 'YYYY-MM-DD',
            maxLength: 10,
          ),
        ],
        invoke: (args) async {
          final date = args['date'] == null
              ? DateUtils.dateOnly(DateTime.now())
              : _aiDate(args['date'], diary: true);
          final account = _runtime.activeAccount!.studentId;
          _dismissAiPage();
          root(AppTab.calendar);
          if (_pendingNoticeFromCalendar && _showNoticesCalendar) {
            _returnToCalendarFromNotice();
          }
          if (_calendarYears.contains(date.year)) _onCalendarDateChanged(date);
          await WidgetsBinding.instance.endOfFrame;
          if (!available() || _runtime.activeAccount?.studentId != account) {
            throw const AiToolException('account_changed', '当前账户已变化');
          }
          final calendar = CalendarPageKey(this, account).currentState;
          if (_selected != AppTab.calendar || calendar == null ||
              !await calendar.openDiary(date: date)) {
            throw const AiToolException('diary_unavailable', '未能打开指定日期的日记');
          }
          await WidgetsBinding.instance.endOfFrame;
        },
      ),
    );
    _registerAiSettings(bridge);
    _registerAiLeave(bridge);
    _registerAiPages(bridge);
    _registerAiAcademicRefresh(bridge);
    _aiAcademicTools = AiAppAcademicTools(
      wechatCredits: _runtime.weixinCredits,
      workbookCachePolicy: () => (
        lifetime: const Duration(days: 36500),
        persistent: true,
      ),
      http: _runtime.http,
      sessions: _runtime.sessions,
      readAccountId: () => mounted && _hasApplicationAccess
          ? _runtime.activeAccount?.studentId
          : null,
      canUseNetwork: () => !_settings.offlineMode && !_runtime.isDemoAccount,
      readCalendarUrl: () => _runtime.activeAccount?.calendarUrl,
      preferWechatCredits: () => _preferWechat(AcademicSourceFeature.credits),
      loadAcademicCredits: (force) async {
        if (force) _runtime.invalidateCreditCaches();
        return _runtime.loadJwxtCredits();
      },
    );
    for (final action in _aiAcademicTools!.actions()) {
      bridge.registerAction(action);
    }
    final pdfReader = PdfContentReader();
    _aiSchoolCalendar = AiAppSchoolCalendar(
      available: available,
      canUseNetwork: () => !_settings.offlineMode,
      readCatalog: () => AiCachedNoticesReader.schoolCalendar({'limit': 100}),
      peekFile: (year) async => _demoMode
          ? await DemoAccounts.schoolCalendarFile(year)
          : await _runtime.noticesCalendar.peekSchoolCalendarFile(year),
      loadFile: (year, force) =>
          _runtime.loadSchoolCalendarFile(year, force: force),
      readPdf: (file, offset, limit) => pdfReader.read(
        file.bytes,
        offset: offset,
        limit: limit.clamp(1, PdfContentReader.maxPagesPerRead),
      ),
    );
    bridge.registerAction(_aiSchoolCalendar!.readAction());
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      bridge.registerAction(
        AiSemanticAction(
          id: 'files.save_text',
          requiresAgent: true,
          title: '保存文件',
          kind: AiActionKind.button,
          description:
              '将用户要求导出的文本、Markdown、CSV或JSON保存为新文件。path可为用户指定的绝对路径（包括E盘）或工作区内文件名；不修改、覆盖已有文件。',
          isAvailable: available,
          arguments: [
            AiActionArgument(name: 'path', title: '保存路径', required: true),
            AiActionArgument(
              name: 'content',
              title: '文件内容',
              required: true,
              maxLength: 1000000,
            ),
          ],
          invoke: (a) async {
            await _aiExports.saveText(
              a['path'] as String,
              a['content'] as String,
            );
          },
        ),
      );
      bridge.registerAction(
        AiSemanticAction(
          id: 'school_calendar.save_file',
          requiresAgent: true,
          title: '保存校历PDF',
          kind: AiActionKind.button,
          description: '把已获取的校历原始PDF保存到用户指定的绝对路径或工作区。先获取校历；不覆盖同名文件。',
          isAvailable: available,
          arguments: [
            AiActionArgument(
              name: 'year',
              title: '目录中的学年',
              required: true,
              maxLength: 32,
            ),
            AiActionArgument(name: 'path', title: 'PDF保存路径', required: true),
          ],
          invoke: (a) async {
            final year = a['year'] as String;
            final file = _demoMode
                ? await DemoAccounts.schoolCalendarFile(year)
                : await _runtime.noticesCalendar.peekSchoolCalendarFile(year);
            if (file == null)
              throw const AiToolException('data_unavailable', '请先获取该学年校历');
            await _aiExports.saveBytes(a['path'] as String, file.bytes);
          },
        ),
      );
    }
    WeixinEmptyClassroomClient wechatClassrooms() => WeixinEmptyClassroomClient(
      _runtime.http,
      studentId: _runtime.activeAccount?.studentId,
    );
    _aiClassrooms = AiAppClassrooms(
      cacheLifetime: () => Duration(minutes: _settings.cacheMinutesFor('classrooms')),
      cacheRevision: () => _runtime.http.academicQueryRevision.value,
      readAccountId: () =>
          _hasApplicationAccess ? _runtime.activeAccount?.studentId : null,
      canUseNetwork: () => !_settings.offlineMode,
      readCalendar: (date) async {
        final args=<String,Object?>{'date':date,'limit':100};
        return scope.run('calendar', () => _readCurrentAiData('calendar', args));
      },
      loadAcademic: _loadEmptyClassroomsWithRecovery,
      invalidateCache: (_) {
        final id = _runtime.activeAccount?.studentId;
        if (id != null) _runtime.emptyClassrooms.clearAccount(id);
        _runtime.http.invalidateAcademicFeature('classrooms', studentId: id);
      },
      loadWechatOptions: () async {
        if (!_demoMode) return wechatClassrooms().loadOptions();
        final catalog = await _runtime.loadEmptyClassrooms();
        return WeixinEmptyClassroomOptions(
          terms: catalog.terms,
          weeks: catalog.weeks,
          days: catalog.days,
          classSpans: const ['1,2', '3,4', '5,6', '7,8', '9,10', '11,12'],
        );
      },
      queryWechat:
          ({
            required term,
            required week,
            required day,
            required classSpan,
          }) async {
            if (!_demoMode)
              return wechatClassrooms().query(
                term: term,
                week: week,
                day: day,
                classSpan: classSpan,
              );
            final catalog = await _runtime.loadEmptyClassrooms();
            return catalog.records
                .map(
                  (r) => WeixinEmptyClassroomRecord(
                    building: r.building.replaceFirst('教', ''),
                    roomNumber: r.room,
                    rawName: r.room,
                    type: r.type,
                    seats: int.tryParse(r.seats) ?? 0,
                  ),
                )
                .toList();
          },
    );
    for (final action in _aiClassrooms!.actions()) {
      bridge.registerAction(action);
    }
    _aiMessaging = AiAppMessaging(
      readAccountId: () => mounted && _hasApplicationAccess
          ? _runtime.activeAccount?.studentId
          : null,
      readAuthSystem: () => _runtime.activeAccount?.authMode.name,
      enabled: () => mounted && _hasApplicationAccess,
      loadDirectory: _runtime.loadMobileDirectory,
      loadRecipientDirectory: _runtime.loadMobileRecipientDirectory,
      searchContacts: _runtime.searchMobileContacts,
      loadContact: _runtime.loadMobileContact,
      binding: _aiMessagingBinding,
      showMessages: () async {
        _dismissAiPage();
        _openMobileMessages();
        await WidgetsBinding.instance.endOfFrame;
      },
    );
    for (final action in _aiMessaging!.actions) {
      bridge.registerAction(action);
    }
    open(
      'messages.open',
      '通讯',
      _openMobileMessages,
      enabled: () =>
          available() && _runtime.activeAccount?.authMode == AuthMode.mobile,
    );
    _registerAiBrowserControls(bridge);
    _registerAiPaneActions(bridge);
    _aiChat = AiChatController(
      bridge: bridge,
      canUseDeveloperTools: AiDeveloperSystemPrompt.toolsEnabled,
      readDeveloperToolRejection: AiDeveloperSystemPrompt.readToolsRejection,
    )..bindDraft(_aiDraft);
    if (mounted && !_desktopShell) _setState(() {});
    if (RemoteFeatures.connection) await _syncAiConnection();
  }

  AiAccountSnapshot? _aiAccountSnapshot({
    List<String> scoreFailures = const [],
    AiScoreSource scoreSource = AiScoreSource.cache,
    List<String> detailFailures = const [],
    bool detailsLoaded = false,
  }) {
    final account = _displayAccount;
    if (!mounted || !_hasApplicationAccess || account == null) return null;
    final scores = _displayScoreSnapshot;
    return AiAccountSnapshot(
      accountId: account.studentId,
      displayName: account.studentName,
      className: account.className,
      authSystem: account.authMode.name,
      scores: BusinessAccess.data('scores') ? scores : const ScoreSnapshot(),
      updatedAt: _scoreSyncAt,
      demoMode: _demoMode,
      scoreEvaluationRequired: _scoreEvaluationRequired,
      scoreFailures: scoreFailures,
      scoreSource: _demoMode
          ? AiScoreSource.demo
          : _settings.offlineMode ? AiScoreSource.offline : scoreSource,
      scoreFetchAllowed: !_demoMode && !_settings.offlineMode,
      scoreDetailFailures: detailFailures,
      scoreDetailsLoaded: detailsLoaded,
      scoresReady: BusinessAccess.data('scores') && (_demoMode || _scoreSyncAt != null || scores.records.isNotEmpty),
    );
  }

  Future<AiAccountSnapshot> _loadAiScores(
    String accountId,
    bool includeDetails,
    bool force,
  ) async {
    final key = (accountId, _dataSyncRevision);
    AiAccountSnapshot current({
      List<String> warnings = const [],
      AiScoreSource source = AiScoreSource.cache,
      List<String> detailFailures = const [],
      bool detailsLoaded = false,
    }) {
      final snapshot = _aiAccountSnapshot(
        scoreFailures: warnings,
        scoreSource: source,
        detailFailures: detailFailures,
        detailsLoaded: detailsLoaded,
      );
      if (snapshot == null || snapshot.accountId != accountId ||
          key.$2 != _dataSyncRevision) {
        throw const AiToolException('account_changed', '当前账户已变更');
      }
      return snapshot;
    }
    var snapshot = current();
    if (snapshot.demoMode || _settings.offlineMode) return snapshot;
    if (_scoreLoading) {
      await _waitForAiSync('scores', () { current(); });
      snapshot = current();
      if (_scoreLoading) throw const AiToolException('scores_loading', '成绩仍在获取中，请稍后再查');
    }
    final term = _scoreCurrentTerm;
    final persistent = _settings.cachePersistentFor('scores');
    final cache = _scoreCacheState(accountId, term);
    if (force || !snapshot.matchesAccount || !cache.reusable) {
      final pending = _aiScoreRequest;
      if (pending != null && pending.$1 == key) {
        snapshot = await pending.$2;
        current();
        if (force && snapshot.scoreSource == AiScoreSource.fallback) {
          throw const AiToolException('scores_not_ready', '未能刷新成绩，原缓存已保留');
        }
      } else {
        late final Future<AiAccountSnapshot> request;
        request = Future<AiAccountSnapshot>.sync(() async {
          if (force || !cache.currentFresh) {
            _runtime.http.invalidateAcademicFeature('scores', studentId: accountId);
          }
          if (!_runtime.jwxtSessionAvailable && !_runtime.canReadWechat(_settings) && !await _reloginExpiredSession()) {
            current();
            _setState(() {
              _scoreError = '请重新登录教务系统';
              _scoreSyncState = SettingsSyncState.error;
            });
            if (!force && snapshot.matchesAccount) {
              return current(
                source: AiScoreSource.fallback,
                warnings: ['教务会话已失效，已返回缓存成绩'],
              );
            }
            throw const AiToolException('jwxt_session_required', '请重新登录教务系统');
          }
          current();
          final evaluationRevision = _evaluationRevision;
          final (result, evaluation) = await _loadScoresWithEvaluation(accountId, term);
          current();
          final failure = result.failures.isNotEmpty
              ? result.failures.join('、')
              : result.sessionExpired ? '教务会话已失效' : '暂未取得已发布的成绩';
          _setState(() {
            if (evaluationRevision == _evaluationRevision) {
              _applyScoreEvaluation(result, evaluation);
            }
            _scoreError = result.complete ? null : failure;
            _scoreSyncState = _scoreEvaluationRequired
                ? SettingsSyncState.idle
                : !result.scoreAvailable
                ? SettingsSyncState.error
                : result.complete
                ? SettingsSyncState.success
                : SettingsSyncState.partial;
            if (result.scoreAvailable) {
              _scoreSnapshot = _academicFallback.scores(
                _scoreSnapshot,
                result.snapshot,
                replaceRecords: result.complete && result.evaluationRequired != true,
              );
              if (result.complete) {
                _scoreSyncAt = DateTime.now();
                _recordFeatureCache('scores');
              }
            }
          });
          if (!result.scoreAvailable) {
            if (force || !snapshot.matchesAccount) {
              throw AiToolException(
                result.sessionExpired ? 'jwxt_session_required' : 'scores_not_ready',
                failure,
              );
            }
            return current(source: AiScoreSource.fallback, warnings: [failure]);
          }
          if (result.complete && result.currentTermAvailable) {
            unawaited(_runtime.recordFetchedAt(
              'academic.publishedScores.$term|$accountId',
              persistent: persistent,
            ));
          }
          unawaited(_persistAcademicSnapshot(accountId));
          return current(
            source: result.complete ? AiScoreSource.refreshed : AiScoreSource.partial,
            warnings: result.complete ? const [] : [failure],
          );
        }).whenComplete(() {
          if (identical(_aiScoreRequest?.$2, request)) _aiScoreRequest = null;
        });
        _aiScoreRequest = (key, request);
        snapshot = await request;
      }
    }
    if (!includeDetails || _scoreDetailsFresh) return snapshot;
    AiAccountSnapshot withDetails({List<String> failures = const []}) => current(
      source: snapshot.scoreSource,
      warnings: snapshot.scoreFailures,
      detailFailures: failures,
      detailsLoaded: failures.isEmpty,
    );
    try {
      final request = _requestScoreDetails();
      if (request == null) return snapshot;
      await request;
    } on TimeoutException {
      return withDetails(failures: ['成绩详情读取超时']);
    } on StateError catch (error) {
      return withDetails(failures: ['${error.message}']);
    }
    return withDetails();
  }

  Future<({Uint8List bytes, String name})> _readAiDocumentFile(
    String kind,
    String id,
  ) async {
    final account = _runtime.activeAccount?.studentId;
    if (!_hasApplicationAccess || account == null)
      throw const AiToolException('no_active_account', '请先选择账户');
    final ({Uint8List bytes, String name}) file;
    if (kind == 'workbook') {
      file = await _aiAcademicTools!.workbookFile(id);
    } else if (kind == 'school_calendar') {
      final calendar = await _runtime.loadSchoolCalendarFile(id, force: false);
      file = (bytes: calendar.bytes, name: calendar.fileName);
    } else {
      throw const AiToolException('file_unavailable', '文件暂不可用，请重新获取目录');
    }
    if (_runtime.activeAccount?.studentId != account)
      throw const AiToolException('account_changed', '账户已切换，请重新选择文件');
    return file;
  }

  Future<bool> _approveAiAction(
    AiSemanticAction action,
    Map<String, Object?> args,
  ) {
    if (!RemoteFeatures.tools || (!RemoteFeatures.browser && action.id.startsWith('browser.'))) {
      return Future.value(false);
    }
    if (AiBridge.isMcpRequest) return Future.value(RemoteFeatures.connection);
    if (!RemoteFeatures.chat) return Future.value(false);
    if (action.id == 'account.switch') {
      final number = (args['accountRef'] as String).split('-').last;
      return _aiApproval!.approve(
        AiSemanticAction(
          id: action.id,
          title: '切换到账户$number',
          description: '',
          kind: action.kind,
          invoke: (_) {},
        ),
        const {},
      );
    }
    if (action.id != 'ui.invoke') return _aiApproval!.approve(action, args);
    final control = _aiControls!.describe(
      args['controlId'] as String,
      args['revision'] as int,
    );
    final label = control['label'] as String;
    final operation = control['operation'] as String;
    final display = AiSemanticAction(
      id: action.id,
      title: switch (operation) {
        'click' => label,
        'scroll' => label,
        'submit' => '提交$label',
        _ => '更改$label',
      },
      description: action.description,
      kind: AiActionKind.button,
      invoke: (_) {},
      arguments: [
        AiActionArgument(
          name: 'value',
          title: '内容',
          maxLength: AiLocalControls.maxTextLength,
        ),
      ],
    );
    return _aiApproval!.approve(display, {
      if (args.containsKey('value')) 'value': args['value'],
    });
  }

  Future<Map<String, Object?>> _readAiAccountData(
    String accountId,
    String source,
    Map<String, Object?> args,
  ) async {
    final accounts = await _runtime.readAccounts();
    final account = accounts.where((a) => a.studentId == accountId).firstOrNull;
    if (account == null)
      throw const AiToolException('account_not_found', '此账户当前不可用');
    final limit = args['limit'] as int? ?? 200;
    if (source == 'scores') {
      final bundle = await _runtime.readAcademicSnapshot(accountId);
      if (bundle.scores.studentId.isNotEmpty &&
          bundle.scores.studentId != accountId) {
        throw const AiToolException('scores_not_ready', '此账户成绩缓存暂不可用');
      }
      final entries = AiScoreAnalysis.select(bundle.scores, {
        if (args.containsKey('term')) 'term': args['term'],
      });
      return {
        'source': source,
        'available': bundle.scores.records.isNotEmpty,
        'updatedAt': bundle.updatedAt?.toUtc().toIso8601String(),
        'total': entries.length,
        'truncated': entries.length > limit,
        'records': [for (final entry in entries.take(limit)) entry.toJson()],
        'summary': AiScoreAnalysis.summary(entries.map((e) => e.record)),
        'pageGpa': bundle.scores.pageGpa,
        'definitions': AiScoreAnalysis.definitions,
      };
    }
    if (source == 'calendar') {
      final date = _aiDate(args['date'], diary: false);
      final settings = await _settingsStorage.read(accountId);
      final scope = CalendarResultCache.scopeFor(accountId, account.calendarUrl, settings);
      final revision = CalendarResultCache.revision(accountId);
      final result =
          !CalendarCacheWindow.contains(date, days: settings.calendarCacheDays)
          ? null
          : _calendarResults['$scope|$revision|${diaryDateKey(date)}'] ??
                await CalendarResultCache(
                  days: settings.calendarCacheDays,
                  persistent: settings.calendarCachePersistent,
                ).read(scope, diaryDateKey(date));
      if (revision != CalendarResultCache.revision(accountId)) {
        throw const AiToolException('account_changed', '当前账户已变更');
      }
      final data = AiAppAcademicData.calendarDay(
        date: diaryDateKey(date),
        result: result,
        context: CalendarAcademicContext(
          term: CalendarContextResolver.academicTermForDate(date),
        ),
        contextSource: 'date_inferred',
        offline: settings.offlineMode,
        limit: limit,
      );
      data.remove('discoverActions');
      return {'source': source, ...data};
    }
    throw const AiToolException('data_unavailable', '此数据当前未提供');
  }

  Future<void> _switchAiAccount(String accountId) async {
    if (!mounted || !_hasApplicationAccess)
      throw const AiToolException('action_unavailable', '此操作当前不可用');
    // Unlike the manual switch, this restores local state without scheduling refreshes.
    final revision = ++_authenticationRevision;
    _clearStartupTaskState(_runtime.activeAccount?.studentId);
    _stopMobileMessagePolling();
    await _nativeBrowserHost?.closeAll();
    if (!mounted || revision != _authenticationRevision)
      throw const AiToolException('action_cancelled', '此操作已取消');
    if (!(AiMultiAccountScope.current?.active ?? false)) {
      throw const AiToolException('action_cancelled', '此操作已取消');
    }
    if (_usesCefBrowser) {
      await _releaseAccountBrowser();
      if (!mounted || revision != _authenticationRevision ||
          !(AiMultiAccountScope.current?.active ?? false)) {
        throw const AiToolException('action_cancelled', '此操作已取消');
      }
    }
    final identity = await _runtime.switchAccount(accountId);
    if (_usesCefBrowser && mounted && revision == _authenticationRevision) {
      await WindowsWebPane.claimDevelopmentBrowser(_developmentBrowserProfile());
    }
    await _loadSettingsForAccount(accountId);
    final accounts = await _runtime.readAccounts();
    final calendarState = await _runtime.readCalendarAcademicState(accountId);
    if (!mounted ||
        revision != _authenticationRevision ||
        _runtime.activeAccount?.studentId != accountId) {
      throw const AiToolException('account_changed', '当前账户已变更');
    }
    _setState(() {
      _calendarNotes = const <String, String>{};
      _resetAcademicState();
      _calendarAcademicState = calendarState;
      _resetApplicationView();
      _authStatus = AuthenticationStatus.authenticated;
      _preferredAccount = identity;
      _savedAccounts = accounts;
      _authMessage = '';
      _mobileMessages = const MobileMessagesResult();
    });
    await _restoreAcademicSnapshotForAccount(accountId, revision);
    await _loadCalendarNotes(accountId);
  }

  AiSemanticAction _createAiControlsAction() => _aiControls!.action(
    id: 'ui.invoke',
    title: '操作页面控件',
    description:
        '先读取 controls，使用当前 controlId、revision 与控件给出的 value 选项；页面变化后重新读取。',
    kind: AiActionKind.button,
    isAvailable: () =>
        mounted &&
        _hasApplicationAccess &&
        _aiWorkspaceKey.currentContext != null,
    invoke: (args) async {
      _dismissAiPage();
      _aiAttribution!.bindPage(features: _aiPageFeatures);
      await _aiControls!.invoke(args, frameHandledByCaller: true);
      _aiAttribution!.bindPage(features: _aiPageFeatures);
      await WidgetsBinding.instance.endOfFrame;
    },
  );

  Set<String> get _aiPageFeatures {
    final common = {
      'authentication',
      'mobile_session',
      'academic_session',
      'notice_assets',
    };
    if (_showWebPage && _webPageRequest != null) {
      return {...common, _aiBrowserFeature(_webPageRequest!)};
    }
    if (_showSmartWork) return {...common, 'smart_work'};
    if (_showNoticesCalendar) return {...common, 'notices', 'calendar'};
    if (_showMobileMessages) return {...common, 'messages'};
    if (_showMobileApplications) return {...common, 'mobile_apps'};
    if (_showEnhancements)
      return {...common, 'electricity', 'campus_network', 'smart_work'};
    return {
      ...common,
      ...switch (_selected) {
        AppTab.calendar => {'calendar', 'notices'},
        AppTab.academic => switch (_academicPage) {
          AcademicPage.scores => {'scores', 'scoreDetails', 'curriculum'},
          AcademicPage.curriculum => {'curriculum'},
          AcademicPage.arrangement => {
            'schedule',
            'exams',
            'experiments',
            'classrooms',
          },
        },
        AppTab.settings => {
          'calendar',
          'notices',
          'messages',
          'mobile_apps',
          'smart_work',
          'electricity',
        },
        _ => <String>{},
      },
    };
  }

  DateTime _aiDate(Object? value, {required bool diary}) {
    try {
      final date = diaryDate(value as String);
      final allowed = diary
          ? !date.isBefore(DateTime(1900)) &&
                !date.isAfter(DateTime(2200, 12, 31))
          : _calendarYears.contains(date.year);
      if (allowed) return date;
    } catch (_) {}
    throw const AiToolException('invalid_arguments', '请选择有效日期');
  }

  Future<void> _closeAiProfileDrawer() async {
    final route = _profileRoute;
    if (route == null) return;
    if (route.isCurrent) route.navigator!.pop();
    if (route.isActive) {
      throw const AiToolException('modal_open', '请先关闭侧栏上方的弹窗');
    }
    await route.completed;
  }

  Future<void> _prepareAiNavigation(AiSemanticAction action) async {
    if (_desktopShell || (action.kind != AiActionKind.openFeature &&
        !const {'calendar.date', 'physics.fill', 'notices.open_detail',
          'electricity.prepare', 'electricity.order', 'leave.prepare'}.contains(action.id))) return;
    final sheet = _mobileSettingsRoute;
    if (sheet != null) {
      if (sheet.isCurrent) sheet.navigator!.pop();
      if (sheet.isActive) throw const AiToolException('modal_open', '请先处理设置中的弹窗');
      await sheet.completed;
    }
    await _closeAiProfileDrawer();
  }

  void _dismissAiPage() {
    _aiAttribution?.bindPage();
    // Reveal the actual destination even when it was already selected behind
    // the AI pane. The retained chat/controller keeps executing its tool run.
    if (!_desktopShell &&
        !EcjtuMobileWorkspace.splits(
          context,
          MediaQuery.sizeOf(context).width,
        ) &&
        (_aiDockOpen || _aiPaneSelected)) {
      FocusManager.instance.primaryFocus?.unfocus();
      _setState(() {
        _aiDockOpen = false;
        _aiPaneSelected = false;
      });
    }
  }

  Future<void> _warmDesktopPanes() async {
    if (_desktopShell) unawaited(WebViewRuntime.ensureInitialized());
    try {
      await _aiInitialization;
      if (!mounted || !RemoteFeatures.chat) return;
      if (_desktopShell) {
        await _aiChat?.initialConfigurationLoaded;
        await _aiChat?.retryConversationMemory();
        await EcjtuIconPictures.prepareAi();
      } else {
        // Attach the retained mobile page/editor while local configuration and
        // history restore independently, rather than delaying the warm layout
        // behind disk/Keychain work until the first tap.
        unawaited(EcjtuIconPictures.prepareAi());
        final account = _runtime.activeAccount;
        if (mounted && Platform.isAndroid && account != null) {
          unawaited(LocalStudentAvatar.prepare(context, account.studentId));
        }
      }
      if (mounted && RemoteFeatures.chat && _hasApplicationAccess && !_aiDockCreated) {
        final ready = _aiPaneLayoutReady = Completer<void>();
        _setState(() {
          _aiDockCreated = true;
          _aiPanePreparing = !_desktopShell;
        });
        if (!_desktopShell) {
          try {
            await ready.future.timeout(const Duration(seconds: 2));
            // Platform views are composed after layout, once their surfaces attach.
            if (Platform.isAndroid && mounted && !_aiPaneActive) {
              await WidgetsBinding.instance.endOfFrame;
              await WidgetsBinding.instance.endOfFrame;
            }
          } on TimeoutException {
          } finally {
            if (identical(_aiPaneLayoutReady, ready)) _aiPaneLayoutReady = null;
            if (mounted) _setState(() => _aiPanePreparing = false);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _openAiChat({bool fresh = false}) async {
    if (!RemoteFeatures.chat) return;
    final navigationEpoch = _mobileNavigationEpoch;
    final mobile =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    // The mobile pane can render its shell while settings/history are restored.
    // Waiting for encrypted history or icon decoding here made the first tap
    // look frozen for about two seconds.
    if (mobile) {
      try {
        await _aiInitialization;
      } catch (_) {}
      if (!mounted ||
          !_hasApplicationAccess ||
          navigationEpoch != _mobileNavigationEpoch)
        return;
      final chat = _aiChat;
      if (fresh && chat != null) {
        await chat.initialConfigurationLoaded;
        if (!mounted || navigationEpoch != _mobileNavigationEpoch ||
            !identical(_aiChat, chat) || !_hasApplicationAccess) return;
        await chat.retryConversationMemory();
        if (!mounted || navigationEpoch != _mobileNavigationEpoch ||
            !identical(_aiChat, chat) || !_hasApplicationAccess) return;
        await chat.newConversation();
      } else {
        unawaited(chat?.retryConversationMemory());
      }
      unawaited(EcjtuIconPictures.prepareAi());
    } else {
      try {
        await _aiInitialization;
        unawaited(_aiChat?.initialConfigurationLoaded ?? Future<void>.value());
        unawaited(_aiChat?.retryConversationMemory());
        unawaited(EcjtuIconPictures.prepareAi());
      } catch (_) {
        if (mounted) _showDataSyncMessage('AI 助手暂时无法打开');
        return;
      }
    }
    if (!mounted || !RemoteFeatures.chat || !_hasApplicationAccess || _aiChatRoute?.isActive == true)
      return;
    if (!_desktopShell && navigationEpoch != _mobileNavigationEpoch) return;
    if (_aiIntegration == null) {
      _showDataSyncMessage('AI 助手暂时无法打开');
      return;
    }
    if (mobile) {
      if (!_aiDockCreated) {
        final ready = _aiPaneLayoutReady = Completer<void>();
        _setState(() {
          _aiDockCreated = true;
          _aiPanePreparing = true;
        });
        // Layout readiness is only a warm-up signal. It must not block the
        // navigation tap or the pane's native transition.
        unawaited(
          ready.future
              .timeout(const Duration(seconds: 2))
              .catchError((_) {})
              .whenComplete(() {
                if (identical(_aiPaneLayoutReady, ready))
                  _aiPaneLayoutReady = null;
                if (mounted) _setState(() => _aiPanePreparing = false);
              }),
        );
      }
      await _selectAiPane();
      return;
    }
    if (!kIsWeb &&
        const {
          TargetPlatform.windows,
          TargetPlatform.macOS,
          TargetPlatform.linux,
        }.contains(defaultTargetPlatform)) {
      if (_aiChatWindow?.detached ?? false) {
        await _aiChatWindow!.detach();
        return;
      }
      if (!_aiDockCreated) {
        final ready = _aiPaneLayoutReady = Completer<void>();
        _setState(() {
          _aiDockCreated = true;
          _aiPanePreparing = !_desktopShell;
        });
        if (!_desktopShell) {
          try {
            await ready.future.timeout(const Duration(seconds: 2));
          } on TimeoutException {
          } finally {
            if (identical(_aiPaneLayoutReady, ready)) _aiPaneLayoutReady = null;
            if (mounted) _setState(() => _aiPanePreparing = false);
          }
        }
      }
      await _selectAiPane();
      return;
    }
    final route = PageRouteBuilder<void>(
      opaque: false,
      pageBuilder: (routeContext, animation, secondaryAnimation) => AiChatPage(
        bridge: _aiIntegration!.bridge,
        controller: _aiChat,
        backTitle: '返回应用',
        onBack: () => Navigator.pop(routeContext),
      ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    _aiChatRoute = route;
    unawaited(
      Navigator.of(context).push(route).whenComplete(() {
        if (identical(_aiChatRoute, route)) _aiChatRoute = null;
      }),
    );
  }

  void _onAiPointer(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerScrollEvent) {
      _aiAttribution?.manualInteraction();
    }
  }

  bool _onAiKey(KeyEvent event) {
    if (event is KeyDownEvent) _aiAttribution?.manualInteraction();
    return false;
  }
}
