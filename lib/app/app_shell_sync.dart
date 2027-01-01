part of 'app_shell.dart';

extension _AppShellSync on _AppShellState {
  Future<void> _restoreAuthenticationImpl() async {
    final revision = ++_authenticationRevision;
    try {
      final preferred = await _runtime.readPreferredAccount();
      await _loadSettingsForAccount(preferred?.studentId);
      final snapshot = await _runtime.restoreAuthentication(
        offline: _settings.offlineMode,
      );
      final accounts = await _runtime.readAccounts();
      if (snapshot.isOffline && !_settings.offlineMode) {
        if (!mounted || revision != _authenticationRevision) return;
        StartupSplashHost.contentReady(context);
        final useOffline = await _showOfflineAccessDialog(snapshot.message);
        if (!mounted || revision != _authenticationRevision) return;
        if (!useOffline) {
          _runtime.activeAccount = null;
          _setState(() {
            _authStatus = snapshot.preferredAccount?.authMode == AuthMode.jwxt
                ? AuthenticationStatus.needsCaptcha
                : AuthenticationStatus.needsLogin;
            _preferredAccount = snapshot.preferredAccount;
            _savedAccounts = accounts;
            _authMessage = '';
          });
          return;
        }
        widget.onSettingsChanged(_settings.copyWith(offlineMode: true));
      }
      final calendarAcademicState = snapshot.hasLocalAccess
          ? await _runtime.readCalendarAcademicState(
              snapshot.account!.studentId,
            )
          : const CalendarAcademicState();
      if (!mounted || revision != _authenticationRevision) return;
      _setState(() {
        _resetApplicationView();
        _resetAcademicState();
        _authStatus = snapshot.status;
        _preferredAccount = snapshot.preferredAccount ?? snapshot.account;
        _savedAccounts = accounts;
        _authMessage = snapshot.message;
        _calendarAcademicState = calendarAcademicState;
      });
      if (snapshot.hasLocalAccess) {
        unawaited(_showCachedCalendarForDateImpl(silent: true));
        await _restoreAcademicSnapshotForAccount(
          snapshot.account!.studentId,
          revision,
        );
        unawaited(_loadCalendarNotes(snapshot.account!.studentId));
        if (_settings.showNoticePreview) unawaited(_loadNoticePreview());
        if (snapshot.isAuthenticated &&
            snapshot.account?.authMode == AuthMode.mobile) {
          _startMobileMessagePolling();
        } else {
          _stopMobileMessagePolling();
        }
      } else {
        _stopMobileMessagePolling();
      }
      if (snapshot.isAuthenticated) {
        _scheduleStartupTask(snapshot.account!, syncBusinessData: false);
      }
      if (snapshot.hasLocalAccess && _selected == AppTab.calendar) {
        final account = snapshot.account!;
        final startup = _startupTaskFutures[_startupTaskKey(account)];
        unawaited(
          (startup ?? Future<void>.value()).then((_) async {
            if (mounted &&
                revision == _authenticationRevision &&
                _runtime.activeAccount?.studentId == account.studentId &&
                _selected == AppTab.calendar) {
              await _loadCalendarForDate(_calendarDate);
            }
          }),
        );
      }
    } catch (error) {
      if (!mounted || revision != _authenticationRevision) return;
      if (error is MissingPluginException) {
        _setState(() {
          _authStatus = AuthenticationStatus.needsLogin;
          _authMessage = '';
        });
        return;
      }
      _setState(() {
        _authStatus = AuthenticationStatus.failed;
        _authMessage = _errorText(error);
      });
    }
  }

  Future<bool> _showOfflineAccessDialog(String detail) async {
    if (!mounted) return false;
    final message = detail.trim().isEmpty ? '暂时无法恢复在线会话' : detail.trim();
    return await showDialog<bool>(
          context: _workspaceDialogContext,
          useRootNavigator: false,
          builder: (dialogContext) => EcjtuDialog(
            title: const Text('登录失败'),
            content: Text('$message\n\n可以进入离线模式查看本机保存的数据。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('继续登录'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('查看本地数据'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<CaptchaChallenge> _prepareJwxtCaptchaImpl(String studentId) {
    return _runtime.prepareJwxtLogin(studentId);
  }

  Future<AccountIdentity> _loginImpl({
    required String studentId,
    required AuthMode authMode,
    required String password,
    required String captcha,
    required bool remember,
    bool preserveSavedCredentials = false,
  }) async {
    return _loginOnceImpl(
      studentId: studentId,
      authMode: authMode,
      password: password,
      captcha: captcha,
      remember: remember,
      preserveSavedCredentials: preserveSavedCredentials,
    );
  }

  Future<AccountIdentity> _loginOnceImpl({
    required String studentId,
    required AuthMode authMode,
    required String password,
    required String captcha,
    required bool remember,
    bool preserveSavedCredentials = false,
  }) async {
    final revision = ++_authenticationRevision;
    final fromAccountManager = _showAccountManager && _hasApplicationAccess;
    final calendarAcademicFuture = _runtime.readCalendarAcademicState(
      studentId,
    );
    final academicSnapshotFuture = _runtime.readAcademicSnapshot(studentId);
    final experimentSyncTimeFuture = _runtime.readExperimentSyncAt(studentId);
    final experimentCatalogFuture = _runtime.readExperimentCatalog(studentId);
    if (mounted && !fromAccountManager) {
      _setState(() {
        _authStatus = AuthenticationStatus.authenticating;
        _authMessage = '';
      });
    }
    try {
      final identity = await _runtime.login(
        studentId: studentId,
        authMode: authMode,
        password: password,
        captcha: captcha,
        remember: remember,
        preserveSavedCredentials: preserveSavedCredentials,
        updateSavedCredentials: fromAccountManager,
      );
      await _loadSettingsForAccount(identity.studentId);
      final accounts = await _runtime.readAccounts();
      final calendarAcademicState = await calendarAcademicFuture;
      final academicSnapshot = await academicSnapshotFuture;
      final experimentSyncTime = await experimentSyncTimeFuture;
      final experimentCatalog = await experimentCatalogFuture;
      if (mounted && revision == _authenticationRevision) {
        _setState(() {
          _resetSessionReloginGuard(identity.studentId);
          _clearCalendarCacheForStudent(identity.studentId);
          _resetApplicationView();
          if (fromAccountManager) {
            _selected = AppTab.settings;
            _showAccountManager = !_accountManagerCaptchaOnly;
            if (_accountManagerCaptchaOnly) {
              _accountManagerStartEditor = false;
              _accountManagerCaptchaOnly = false;
            }
          }
          _resetAcademicState();
          _setAcademicSnapshotFallback(
            academicSnapshot,
            experimentCatalog,
            experimentSyncTime,
          );
          _calendarAcademicState = calendarAcademicState;
          _authStatus = AuthenticationStatus.authenticated;
          _preferredAccount = identity;
          _savedAccounts = accounts;
          _authMessage = '';
        });
        if (identity.authMode == AuthMode.mobile) {
          _startMobileMessagePolling();
        } else {
          _stopMobileMessagePolling();
        }
        unawaited(_loadCalendarNotes(identity.studentId));
        if (_settings.showNoticePreview) unawaited(_loadNoticePreview());
        unawaited(_loadCalendarForDate(_calendarDate));
        _deferAfterFirstFrame(revision, () {
          _scheduleStartupTask(identity);
        });
      }
      return identity;
    } catch (error) {
      if (fromAccountManager) rethrow;
      if (error is AuthenticationException &&
          error.code == 'MOBILE_CAPTCHA_REQUIRED') {
        if (mounted && revision == _authenticationRevision) {
          _setState(() {
            _authStatus = AuthenticationStatus.needsCaptcha;
            _authMessage = '';
          });
        }
        rethrow;
      }
      final offlineAccount = await _runtime.restoreOfflineAccount();
      if (offlineAccount != null &&
          mounted &&
          revision == _authenticationRevision) {
        final useOffline = await _showOfflineAccessDialog(_errorText(error));
        if (!mounted || revision != _authenticationRevision) {
          return offlineAccount;
        }
        if (useOffline) {
          widget.onSettingsChanged(_settings.copyWith(offlineMode: true));
          final accounts = await _runtime.readAccounts();
          final calendarAcademicState = await _runtime
              .readCalendarAcademicState(offlineAccount.studentId);
          _setState(() {
            _resetApplicationView();
            _resetAcademicState();
            _authStatus = AuthenticationStatus.offline;
            _preferredAccount = offlineAccount;
            _savedAccounts = accounts;
            _authMessage = '';
            _calendarAcademicState = calendarAcademicState;
          });
          await _restoreAcademicSnapshotForAccount(
            offlineAccount.studentId,
            revision,
          );
          _stopMobileMessagePolling();
          return offlineAccount;
        }
        _runtime.activeAccount = null;
      }
      if (mounted && revision == _authenticationRevision) {
        final needsCaptcha =
            error is AuthenticationException &&
            (error.code == 'CAPTCHA_FAILED' || error.code == 'NEEDS_CAPTCHA');
        _setState(() {
          _authStatus = needsCaptcha
              ? AuthenticationStatus.needsCaptcha
              : AuthenticationStatus.failed;
          _authMessage = _errorText(error);
        });
      }
      rethrow;
    }
  }

  Future<AccountIdentity> _loginSavedImpl(String studentId) async {
    final revision = ++_authenticationRevision;
    if (mounted) {
      _setState(() {
        _authStatus = AuthenticationStatus.authenticating;
        _authMessage = '';
      });
    }
    try {
      late final AccountIdentity identity;
      try {
        identity = await _runtime.loginSaved(studentId);
      } on AuthenticationException catch (error) {
        if (error.code != 'MOBILE_CAPTCHA_REQUIRED' || !mounted) rethrow;
        rethrow;
      }
      await _loadSettingsForAccount(identity.studentId);
      final accounts = await _runtime.readAccounts();
      final calendarAcademicState = await _runtime.readCalendarAcademicState(
        identity.studentId,
      );
      final academicSnapshot = await _runtime.readAcademicSnapshot(
        identity.studentId,
      );
      final experimentSyncTime = await _runtime.readExperimentSyncAt(
        identity.studentId,
      );
      final experimentCatalog = await _runtime.readExperimentCatalog(
        identity.studentId,
      );
      if (mounted && revision == _authenticationRevision) {
        _setState(() {
          _resetSessionReloginGuard(identity.studentId);
          _clearCalendarCacheForStudent(identity.studentId);
          _resetApplicationView();
          _resetAcademicState();
          _setAcademicSnapshotFallback(
            academicSnapshot,
            experimentCatalog,
            experimentSyncTime,
          );
          _calendarAcademicState = calendarAcademicState;
          _authStatus = AuthenticationStatus.authenticated;
          _preferredAccount = identity;
          _savedAccounts = accounts;
          _authMessage = '';
        });
        if (identity.authMode == AuthMode.mobile) {
          _startMobileMessagePolling();
        } else {
          _stopMobileMessagePolling();
        }
        unawaited(_loadCalendarNotes(identity.studentId));
        unawaited(_loadCalendarForDate(_calendarDate));
        _deferAfterFirstFrame(revision, () {
          _scheduleStartupTask(identity);
        });
      }
      return identity;
    } catch (error) {
      if (mounted && revision == _authenticationRevision) {
        _setState(() {
          _authStatus = AuthenticationStatus.failed;
          _authMessage = _errorText(error);
        });
      }
      rethrow;
    }
  }

  Future<void> _switchAuthModeImpl(AuthMode authMode) async {
    final account = _runtime.activeAccount;
    if (account == null ||
        account.authMode == authMode ||
        _switchingAuthMode != null)
      return;
    final revision = ++_authenticationRevision;
    _setState(() => _switchingAuthMode = authMode);
    _clearStartupTaskState(account.studentId);
    try {
      await _runtime.switchAuthMode(authMode);
      final accounts = await _runtime.readAccounts();
      if (!mounted || revision != _authenticationRevision) return;
      _setState(() {
        _clearCalendarCacheForStudent(account.studentId);
        _resetApplicationView();
        _selected = AppTab.settings;
        _resetAcademicState();
        _authStatus = authMode == AuthMode.jwxt && _runtime.jwxtSessionAvailable
            ? AuthenticationStatus.authenticated
            : AuthenticationStatus.offline;
        _preferredAccount = _runtime.activeAccount;
        _savedAccounts = accounts;
        _authMessage = '';
      });
      var restored = false;
      var switchMessage = '';
      if (authMode != AuthMode.jwxt) {
        if (await _runtime.hasSavedPassword(account.studentId, authMode)) {
          try {
            await _runtime.loginSaved(account.studentId);
            restored = true;
          } catch (error) {
            switchMessage = _errorText(error);
          }
        } else {
          switchMessage = '当前登录系统没有可用的已保存密码，请先登录后再切换';
        }
      }
      if (!mounted || revision != _authenticationRevision) return;
      _setState(() {
        _switchingAuthMode = null;
        _authStatus =
            restored ||
                (authMode == AuthMode.jwxt && _runtime.jwxtSessionAvailable)
            ? AuthenticationStatus.authenticated
            : AuthenticationStatus.offline;
        _preferredAccount = _runtime.activeAccount;
        _authMessage = switchMessage;
      });
      await _restoreAcademicSnapshotForAccount(account.studentId, revision);
      if (restored && authMode == AuthMode.mobile) {
        _startMobileMessagePolling();
      } else {
        _stopMobileMessagePolling();
      }
      if (mounted && revision == _authenticationRevision) {
        unawaited(_showCachedCalendarForDateImpl(silent: true));
        if (restored ||
            (authMode == AuthMode.jwxt && _runtime.jwxtSessionAvailable)) {
          _scheduleStartupTask(_runtime.activeAccount!);
        }
        if (!mounted || revision != _authenticationRevision) return;
        if (authMode == AuthMode.jwxt &&
            !_runtime.jwxtSessionAvailable &&
            !_settings.offlineMode) {
          await _promptJwxtCaptcha();
        } else if (switchMessage.isNotEmpty) {
          await _showAuthModeSwitchDialog('获取当前系统数据失败', switchMessage);
        }
      }
    } catch (error) {
      if (!mounted || revision != _authenticationRevision) return;
      _setState(() => _switchingAuthMode = null);
      await _showAuthModeSwitchDialog('切换失败', _errorText(error));
    }
  }

  Future<void> _showAuthModeSwitchDialog(String title, String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: _workspaceDialogContext,
      useRootNavigator: false,
      animationStyle: AnimationStyle.noAnimation,
      builder: (dialogContext) => EcjtuDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  Future<void> _promptJwxtCaptcha() async {
    final account = _runtime.activeAccount;
    if (account == null || account.authMode != AuthMode.jwxt || !mounted) {
      return;
    }
    final hasPassword = await _runtime.hasSavedPassword(
      account.studentId,
      AuthMode.jwxt,
    );
    final backdrop = await _captureAccountBackdrop();
    if (!mounted || _runtime.activeAccount?.studentId != account.studentId) {
      backdrop?.dispose();
      return;
    }
    _setState(() {
      _clearAccountBackdrop();
      _accountManagerBackdrop = backdrop;
      _selected = AppTab.settings;
      _accountManagerStartEditor = true;
      _accountManagerStartExisting = true;
      _accountManagerCaptchaOnly = hasPassword;
      _showAccountManager = true;
    });
  }

  Future<void> _loginSmartWorkImpl() async {
    if (_settings.offlineMode) return;
    final account = _runtime.activeAccount;
    if (account == null) throw StateError('请先登录');
    final studentId = account.studentId;
    _setSmartWorkSyncPending(studentId);
    final result = await _runtime.loginSmartWork(force: true);
    _applySmartWorkSyncResult(studentId, result);
    if (!mounted || _runtime.activeAccount?.studentId != studentId) return;
    _setState(() {});
  }

  Future<CalendarSource?> _changeCalendarSourceImpl(
    CalendarSource source,
  ) async {
    if (source == CalendarSource.wechat || _settings.usesCustomCalendar)
      return source;
    final account = _runtime.activeAccount;
    if (account == null || !_runtime.jwxtSessionAvailable) {
      _showDataSyncMessage('教务系统当前不可用，请登录后重试');
      return source;
    }
    final result = await _runtime.loadStudentCalendar(
      DateUtils.dateOnly(DateTime.now()),
    );
    if (result.isSuccess) return source;
    _showDataSyncMessage('教务系统当前不可用，可在设置中切换到微信日历');
    return source;
  }

  Future<void> _signOutImpl() async {
    final account = _runtime.activeAccount;
    if (account == null) return;
    final revision = ++_authenticationRevision;
    _clearStartupTaskState(account.studentId);
    _dataSyncRevision++;
    _stopMobileMessagePolling();
    _calendarRequestRevision++;
    _calendarRequestTokens.clear();
    _calendarResults.clear();
    _calendarFetchedAt.clear();
    _calendarAcademicState = const CalendarAcademicState();
    _calendarNotes = const <String, String>{};
    _clearNoticePreview();
    for (final account in _savedAccounts) {
      _clearAccountViews(account.studentId);
    }
    final removal = _runtime.removeAllAccounts();
    _setState(() {
      _resetApplicationView();
      _resetAcademicState();
      _authStatus = AuthenticationStatus.needsLogin;
      _preferredAccount = null;
      _savedAccounts = const <AccountIdentity>[];
      _authMessage = '';
    });
    try {
      await Future.wait<void>([
        removal,
        EcjtuImageCache.clear(),
        if (_nativeBrowserHost != null) _nativeBrowserHost!.closeAll(),
        if (_usesCefBrowser)
          _releaseAccountBrowser(),
      ]);
      if (!mounted || revision != _authenticationRevision) return;
      await _loadSettingsForAccount(null);
      if (!mounted || revision != _authenticationRevision) return;
      _setState(() {
        _resetApplicationView();
        _resetAcademicState();
        _authStatus = AuthenticationStatus.needsLogin;
        _preferredAccount = null;
        _savedAccounts = const <AccountIdentity>[];
        _authMessage = '';
      });
    } catch (error) {
      if (!mounted || revision != _authenticationRevision) return;
      final failure = _errorText(error);
      if (failure.isNotEmpty) _setState(() => _authMessage = failure);
    }
  }

  void _clearAccountViews(String studentId) {
    _clearCalendarCacheForStudent(studentId, clearYears: true);
    _aiAcademicTools?.clearAccount(studentId);
    _aiClassrooms?.clearAccount(studentId);
    JwxtInfoToolPage.clearAccount(_runtime.http, studentId);
  }

  Future<int> _clearCacheForCurrentAccount() async {
    final account = _runtime.activeAccount;
    if (account == null) return 0;
    _setState(() {
      _clearAccountViews(account.studentId);
      _clearNoticePreview();
      _resetAcademicState(clearDraft: false);
      _mobileMessages = const MobileMessagesResult();
      _scoreDetailsFetched = null;
      _scoreDetailsCacheInvalidated = true;
    });
    final count = await _runtime.clearCacheForAccount(account.studentId);
    if (mounted && _runtime.activeAccount?.studentId == account.studentId) {
      _noticesCalendarKey.currentState?.clearCachedContent(account.studentId);
    }
    return count;
  }

  Future<void> _scheduleHistoricalDataRefresh() async {
    final id = _runtime.activeAccount?.studentId;
    if (id == null) throw StateError('请先登录');
    await _runtime.scheduleHistoricalDataRefresh(id);
    if (!mounted || _runtime.activeAccount?.studentId != id) return;
    _setState(() {
      _dataSyncRevision++;
      _academicFeaturesLoaded.clear();
      final sources = _examSources;
      _arrangementSnapshot = _arrangementSnapshot.selectExams(ExamSources(
        wechat: sources.wechat,
        official: sources.official.invalidate(),
        wx: sources.wx.invalidate(),
      ));
      _examRequestsPending.clear();
      _examRequestErrors.clear();
      _dataSyncLoading = false;
      _arrangementLoading = false;
      _arrangementError = null;
      _scoreLoading = false;
      _scoreReading = false;
      _scoreError = null;
      _scorePlanningError = null;
      _scoreEvaluationRequired = false;
      _scoreEvaluationAvailable = null;
      _scoreDetailsFetched = null;
      _scoreDetailsCacheInvalidated = true;
      _curriculumLoading = false;
      _curriculumError = null;
      _experimentSyncState = SettingsSyncState.idle;
    });
    await _persistAcademicSnapshot(id, partial: {'exams'});
  }

  Future<void> _syncInitialDataImpl({
    bool showMessage = false,
    bool reuseFetched = false,
  }) async {
    final account = _runtime.activeAccount;
    if (account == null) return;
    if (_settings.offlineMode || _dataSyncLoading) return;
    bool canReuse(String feature) =>
        !showMessage &&
        !_examRequestErrors.containsKey(feature) &&
        !_examRequestsPending.contains(feature) &&
        _featureCacheFresh(feature);
    final reuseScores = !_scoreLoading && canReuse('scores') && _scoreError == null;
    final reuseArrangement = !_arrangementLoading &&
        _arrangementError == null && canReuse('schedule');
    final reuseExperiments =
        _experimentCatalog != null &&
        _experimentSyncState != SettingsSyncState.pending &&
        _experimentSyncState != SettingsSyncState.error &&
        canReuse('experiments');
    final visible = _selected == AppTab.academic && _academicPage == AcademicPage.arrangement
        ? _visibleArrangementFeature : null;
    final refreshExams = (showMessage || visible == 'exams') && !canReuse('exams');
    final refreshRetakes = (showMessage || visible == 'retakes') && !canReuse('retakes');
    if (reuseScores && reuseArrangement && reuseExperiments && !refreshExams && !refreshRetakes)
      return;
    if (showMessage) {
      _runtime.invalidateCreditCaches();
      _runtime.invalidateTeachingWeek();
      _todayWechatWeekKey = null;
      _todayWechatWeekValue = null;
    }
    final studentId = account.studentId;
    unawaited(_loadTodayTeachingWeek());
    unawaited(
      _loadCalendarForDate(
        DateUtils.dateOnly(DateTime.now()),
        force: showMessage,
      ),
    );
    final revision = ++_dataSyncRevision;
    final resumeCurriculum = _curriculumLoading;
    if (mounted) {
      _setState(() {
        // The retired requests cannot commit, even when their previous cache is fresh.
        _academicFeaturesLoaded.removeAll(_examRequestsPending);
        _examRequestsPending.clear();
        _curriculumLoading = false;
        _dataSyncLoading = true;
        if (!reuseArrangement) {
          _arrangementLoading = true;
          _arrangementError = null;
          _scheduleSyncState = SettingsSyncState.pending;
          _registrationSyncState = SettingsSyncState.pending;
          _batchImportState = SettingsSyncState.pending;
        }
        if (!reuseScores) {
          _scoreLoading = true;
          _scoreReading = true;
          _scoreError = null;
          _scoreSyncState = SettingsSyncState.pending;
        }
        if (!reuseExperiments) _experimentSyncState = SettingsSyncState.pending;
      });
    }
    await Future<void>.delayed(const Duration(milliseconds: 16));
    if (!mounted || revision != _dataSyncRevision) return;
    if (resumeCurriculum && !_curriculumLoading) {
      unawaited(_requestCurriculumImpl(showMessage: false, resume: true));
    }
    final currentTerm = _scoreCurrentTerm;
    final currentWeek = _settings.manualCalendarFallback
        ? _settings.manualWeek
        : _arrangementContextWeek();
    final sessionReady =
        _runtime.isDemoAccount ||
        _runtime.jwxtSessionAvailable ||
        await _reloginExpiredSession(manual: showMessage);
    if (!mounted ||
        revision != _dataSyncRevision ||
        _runtime.activeAccount?.studentId != studentId) {
      return;
    }
    final academicReady = sessionReady || _runtime.canReadWechat(_settings);
    if (sessionReady || _examSources.wechat) {
      if (refreshExams)
        unawaited(
          _requestArrangementData(
            requestedFeature: 'exams',
            manual: showMessage,
            retryFailures: true,
          ),
        );
      if (sessionReady && refreshRetakes)
        unawaited(
          _requestArrangementData(
            requestedFeature: 'retakes',
            manual: showMessage,
            retryFailures: true,
          ),
        );
    }
    final evaluationRevision = _evaluationRevision;
    if (academicReady && !reuseScores) _prepareAcademicFirstFetch('scores');
    if (academicReady && !reuseArrangement) {
      _prepareAcademicFirstFetch('schedule');
    }
    final scoreFetch = academicReady && !reuseScores
        ? _tryLoadScoresImpl(studentId)
        : null;
    final arrangementFetch = sessionReady && !reuseArrangement
        ? _tryLoadArrangement(
            terms: {
              ..._knownScoreTerms,
              ..._academicFallback.saved.arrangement.scheduleTerms,
              ..._academicFallback.saved.arrangement.registrationTerms,
            },
            currentTerm: currentTerm,
            currentWeek: currentWeek,
          )
        : null;
    final experimentFetch = sessionReady && !reuseExperiments
        ? _loadExperimentsWithRecovery()
              .then<ExperimentCatalog?>((value) => value)
              .catchError((Object _) => null)
        : null;
    final refreshed = await scoreFetch;
    final scores = academicReady && reuseScores
        ? ScoreLoadResult(snapshot: _scoreSnapshot, scoreAvailable: true)
        : refreshed?.$1;
    final arrangement = academicReady && reuseArrangement
        ? ArrangementLoadResult(
            snapshot: _arrangementSnapshot,
            registrationAvailable: true,
          )
        : await arrangementFetch;
    if (!mounted ||
        revision != _dataSyncRevision ||
        _runtime.activeAccount?.studentId != studentId) {
      return;
    }
    if (!DateUtils.isSameDay(_calendarDate, DateTime.now())) {
      unawaited(_loadCalendarForDate(_calendarDate));
    }
    final failures = {
      if (arrangement != null) ...arrangement.failures,
      if (scores != null) ...scores.failures,
      if (arrangement == null) '安排',
      if (scores == null) '成绩',
    }.toList();
    final arrangementFailure = arrangement == null
        ? '安排获取失败'
        : arrangement.failures.isEmpty
        ? null
        : arrangement.failures.join('、');
    final scoreFailure = scores == null
        ? '成绩获取失败'
        : scores.failures.isEmpty
        ? null
        : scores.failures.join('、');
    final scheduleReady = arrangement?.scheduleComplete == true;
    final scoresReady = scores?.complete == true;
    final receivedAnyResult = scheduleReady || scoresReady;
    final receivedFreshResult =
        (!reuseArrangement && scheduleReady) || (!reuseScores && scoresReady);
    final syncAt = DateTime.now();
    final registrationFailed = !scheduleReady;
    final scheduleFailed = registrationFailed;
    final scorePlanningReady = !reuseArrangement && scheduleReady;
    final previous = _academicFallback.preview(
      _arrangementSnapshot,
      fetched: _academicFeaturesLoaded,
    );
    final nextArrangement = reuseArrangement
        ? _arrangementSnapshot
        : arrangement?.applyTo(previous) ?? previous;
    _setState(() {
      _arrangementSnapshot = nextArrangement;
      _arrangementLoading = false;
      _arrangementError = arrangementFailure;
      if (scorePlanningReady) {
        _academicFeaturesLoaded.add('scorePlanning');
        _scorePlanningError = null;
      } else if (!reuseArrangement) {
        _scorePlanningError = arrangementFailure ?? '选课记录获取失败';
      }
      _scoreLoading = false;
      _scoreReading = false;
      if (!reuseScores) {
        _scoreError = scoreFailure;
        if (evaluationRevision == _evaluationRevision) {
          _applyScoreEvaluation(scores, refreshed?.$2);
        }
        _scoreSnapshot = _academicFallback.scores(
          _scoreSnapshot,
          scores?.snapshot ?? const ScoreSnapshot(),
          replaceRecords: scoresReady && !_scoreEvaluationRequired,
        );
      }
      if (!reuseArrangement)
        _scheduleSyncState = scheduleFailed
            ? SettingsSyncState.error
            : SettingsSyncState.success;
      if (!reuseScores)
        _scoreSyncState = _scoreEvaluationRequired
            ? SettingsSyncState.idle
            : scores?.scoreAvailable != true
            ? SettingsSyncState.error
            : scores!.failures.isEmpty
            ? SettingsSyncState.success
            : SettingsSyncState.partial;
      if (!reuseArrangement)
        _registrationSyncState = registrationFailed
            ? SettingsSyncState.error
            : SettingsSyncState.success;
      if (!reuseArrangement || !reuseScores)
        _batchImportState = !receivedAnyResult
            ? SettingsSyncState.error
            : failures.isEmpty
            ? SettingsSyncState.success
            : SettingsSyncState.partial;
      if (!reuseArrangement && !scheduleFailed) _scheduleSyncAt = syncAt;
      if (scheduleFailed) _scheduleSyncAt ??= _restoredFeatureTime('schedule');
      if (!reuseScores && scoresReady) _scoreSyncAt = syncAt;
      if (!scoresReady) {
        _scoreSyncAt ??= _restoredFeatureTime('scores');
      }
      if (!reuseArrangement && !registrationFailed)
        _registrationSyncAt = syncAt;
      if (registrationFailed)
        _registrationSyncAt ??= _restoredFeatureTime('scorePlanning');
      if (receivedFreshResult) _batchImportAt = syncAt;
      if (receivedFreshResult) _lastDataSyncAt = syncAt;
    });
    if (scorePlanningReady && scoresReady) {
      unawaited(
        _runtime.recordAcademicFetch(
          studentId,
          persistent: _settings.academicCachePersistent,
        ),
      );
    }
    if (!reuseScores && scoresReady) {
      _recordFeatureCache('scores');
      if (scores!.currentTermAvailable) {
        unawaited(_runtime.recordFetchedAt(
          'academic.publishedScores.$currentTerm|$studentId',
          persistent: _settings.cachePersistentFor('scores'),
        ));
      }
    }
    if (scorePlanningReady) {
      _recordFeatureCache('schedule');
      _recordFeatureCache('scorePlanning');
    }
    final partialSchedule = !reuseArrangement && !scheduleReady &&
        arrangement?.registrationTermsRead.isNotEmpty == true;
    if (receivedFreshResult || partialSchedule) {
      unawaited(_persistAcademicSnapshot(studentId, partial: {
        if (partialSchedule) 'schedule',
      }));
    }
    if (scorePlanningReady) {
      unawaited(_persistArrangementAcademicContext(studentId, nextArrangement));
    }
    final experiments = await experimentFetch;
    if (!mounted || revision != _dataSyncRevision ||
        _runtime.activeAccount?.studentId != studentId) {
      return;
    }
    _setState(() {
      if (!reuseExperiments && experiments == null) {
        _experimentCatalog ??= _experimentFallback;
        _experimentSyncAt ??= _experimentFallbackAt;
        _experimentSyncState = SettingsSyncState.error;
      }
      if (!receivedFreshResult && experiments != null) {
        _batchImportAt = syncAt;
        _lastDataSyncAt = syncAt;
      }
      _dataSyncLoading = false;
    });
    if (showMessage && failures.isNotEmpty) {
      _showDataSyncMessage('部分教务数据获取失败：${failures.join('、')}');
    } else if (showMessage) {
      _showDataSyncMessage('教务数据已更新');
    }
  }

  void _scheduleNoticePreviewRefresh() {
    _noticePreviewRefreshTimer?.cancel();
    _noticePreviewRefreshTimer = null;
    final page = _noticePreview;
    final minutes = _settings.noticeCacheMinutes;
    if (!RemoteFeatures.preview || !_settings.showNoticePreview ||
        _settings.offlineMode ||
        minutes <= 0 ||
        page == null ||
        page.stale ||
        page.updatedAt == null ||
        _selected != AppTab.calendar)
      return;
    final remaining = page.updatedAt!
        .add(Duration(minutes: minutes))
        .difference(DateTime.now());
    _noticePreviewRefreshTimer = Timer(
      remaining.isNegative ? Duration.zero : remaining,
      () {
        if (mounted &&
            _selected == AppTab.calendar &&
            _settings.showNoticePreview &&
            !_settings.offlineMode) {
          unawaited(_loadNoticePreview(force: true));
        }
      },
    );
  }

  Future<void> _loadNoticePreview({bool force = false}) async {
    final account = _runtime.activeAccount;
    if (!RemoteFeatures.preview || !_settings.showNoticePreview ||
        account == null ||
        account.authMode == AuthMode.jwxt) {
      _clearNoticePreview();
      return;
    }
    final owner = (account.studentId, account.authMode);
    if (_noticePreviewOwner != owner) {
      _resetNoticePreview();
      _noticePreviewOwner = owner;
    }
    if (_noticePreviewLoading) return;
    _noticePreviewRefreshTimer?.cancel();
    final revision = ++_noticePreviewRevision;
    if (mounted) {
      _setState(() {
        _noticePreviewLoading = true;
        _noticePreviewError = null;
      });
    }
    try {
      final result = await _runtime.loadNoticePreview(
        force: force,
        offline: _settings.offlineMode,
      );
      if (!mounted ||
          revision != _noticePreviewRevision ||
          _runtime.activeAccount?.studentId != account.studentId ||
          _runtime.activeAccount?.authMode != account.authMode) {
        return;
      }
      _setState(() {
        _noticePreview = result;
        _noticePreviewLoading = false;
        _noticePreviewError = null;
      });
      _scheduleNoticePreviewRefresh();
    } catch (error) {
      if (!mounted || revision != _noticePreviewRevision ||
          _runtime.activeAccount?.studentId != account.studentId ||
          _runtime.activeAccount?.authMode != account.authMode) return;
      _setState(() {
        _noticePreviewLoading = false;
        _noticePreviewError = _errorText(error);
      });
    }
  }

  bool _shouldSyncAfterAuthenticationImpl(
    AccountIdentity account, {
    required bool explicitLogin,
  }) {
    if (_settings.offlineMode) return false;
    return _settings.autoRefresh;
  }

  void _scheduleStartupTask(
    AccountIdentity account, {
    bool forceLogin = false,
    bool syncBusinessData = true,
  }) {
    if (_settings.offlineMode) return;
    final key = _startupTaskKey(account);
    if (_startupTaskCompleted.contains(key) ||
        _startupTaskFutures.containsKey(key)) {
      return;
    }
    final generation = _startupTaskGenerations[key] ?? 0;
    final task = _runStartupTask(
      account,
      key,
      generation,
      forceLogin: forceLogin,
      syncBusinessData: syncBusinessData,
    );
    _startupTaskFutures[key] = task;
    unawaited(task);
  }

  Future<void> _restoreCampusSessions(AccountIdentity account, bool force) async {
    final revision = _authenticationRevision;
    final ready = <SessionPartition>{};
    try {
      await _runtime.establishSecondarySessions(force: force, ready: ready);
    } finally {
      unawaited(_syncCampusSession(account, revision, ready));
    }
  }

  Future<void> _runStartupTask(
    AccountIdentity account,
    String key,
    int generation, {
    bool forceLogin = false,
    required bool syncBusinessData,
  }) async {
    try {
      {
        _setState(() {
          _secondaryLoginInProgress = true;
          _secondaryLoginError = null;
        });
        try {
          await _restoreCampusSessions(account, forceLogin);
        } catch (error) {
          if (mounted && _runtime.activeAccount?.studentId == account.studentId)
            _setState(() => _secondaryLoginError = _errorText(error));
        } finally {
          if (mounted) _setState(() => _secondaryLoginInProgress = false);
        }
      }
      if (!mounted || _runtime.activeAccount?.studentId != account.studentId)
        return;
      if (!syncBusinessData) return;
      if (_shouldSyncAfterAuthentication(account, explicitLogin: false)) {
        unawaited(_syncInitialData(initialAuthentication: true));
      }
      if (account.authMode != AuthMode.jwxt && _settings.autoSmartWorkRefresh) {
        unawaited(
          _runtime.recovery.runInitialAuthentication(
            () => _runSmartWorkSync(account.studentId),
          ),
        );
      }
    } catch (_) {
      if (_settings.autoSmartWorkRefresh)
        _setSmartWorkSyncError(account.studentId);
    } finally {
      if ((_startupTaskGenerations[key] ?? 0) == generation) {
        _startupTaskCompleted.add(key);
        _startupTaskFutures.remove(key);
        if (mounted) _setState(() {});
      }
    }
  }

  Future<bool> _runSmartWorkSync(String studentId, {bool refreshData = false}) async {
    Future<SmartWorkPersonalLoadResult> read() => refreshData
        ? _runtime.loadSmartWorkPersonal(force: true, essentialOnly: false)
        : _runtime.autoLoginSmartWork();
    if (_settings.offlineMode || !_settings.autoSmartWorkRefresh) return false;
    try {
      if (_runtime.activeAccount?.studentId != studentId) return false;
      _setSmartWorkSyncPending(studentId);
      final result = await read();
      _applySmartWorkSyncResult(studentId, result);
      return result.complete;
    } catch (_) {
      if (!mounted || _runtime.activeAccount?.studentId != studentId) {
        return false;
      }
      // The startup sync is a single shot: a transient portal timeout would
      // otherwise leave the row red until the next manual refresh. Give it
      // one delayed retry before reporting failure.
      final retryWaiter = Completer<void>();
      late final Timer retryTimer;
      retryTimer = Timer(const Duration(seconds: 4), () {
        _smartWorkRetryWaiters.remove(retryTimer);
        retryWaiter.complete();
      });
      _smartWorkRetryWaiters[retryTimer] = retryWaiter;
      await retryWaiter.future;
      if (!mounted ||
          _runtime.activeAccount?.studentId != studentId ||
          _settings.offlineMode ||
          !_settings.autoSmartWorkRefresh) {
        return false;
      }
      try {
        _setSmartWorkSyncPending(studentId);
        final retried = await read();
        _applySmartWorkSyncResult(studentId, retried);
        return retried.complete;
      } catch (_) {
        _setSmartWorkSyncError(studentId);
        return false;
      }
    }
  }

  String _startupTaskKey(AccountIdentity account) =>
      '${account.studentId}:${account.authMode.name}';

  void _clearStartupTaskState([String? studentId]) {
    final target = studentId?.trim() ?? '';
    if (target.isEmpty) {
      for (final key in {
        ..._startupTaskCompleted,
        ..._startupTaskFutures.keys,
      }) {
        _startupTaskGenerations[key] = (_startupTaskGenerations[key] ?? 0) + 1;
      }
      _startupTaskCompleted.clear();
      _startupTaskFutures.clear();
      return;
    }
    final prefix = '$target:';
    final keys = {
      ..._startupTaskCompleted.where((key) => key.startsWith(prefix)),
      ..._startupTaskFutures.keys.where((key) => key.startsWith(prefix)),
    };
    for (final key in keys) {
      _startupTaskGenerations[key] = (_startupTaskGenerations[key] ?? 0) + 1;
    }
    _startupTaskCompleted.removeWhere((key) => key.startsWith(prefix));
    _startupTaskFutures.removeWhere((key, _) => key.startsWith(prefix));
  }

  void _setSmartWorkSyncPending(String studentId) {
    if (!mounted || _runtime.activeAccount?.studentId != studentId) return;
    _setState(() {
      _smartWorkSyncState = SettingsSyncState.pending;
    });
  }

  void _applySmartWorkSyncResult(
    String studentId,
    SmartWorkPersonalLoadResult result,
  ) {
    if (!mounted || result.superseded || _runtime.activeAccount?.studentId != studentId) return;
    final hasCachedData =
        result.snapshot.studentProfile != null ||
        result.snapshot.menuItems.isNotEmpty ||
        result.snapshot.sportUpdatedAt != null ||
        result.snapshot.scholarshipUpdatedAt != null ||
        result.snapshot.evaluationUpdatedAt != null ||
        result.snapshot.sportGrades.isNotEmpty ||
        result.snapshot.scholarships.isNotEmpty ||
        result.snapshot.evaluations.isNotEmpty ||
        result.snapshot.genericRecords.isNotEmpty;
    final state = result.complete && result.fetchedSections?.isEmpty == true
        ? SettingsSyncState.idle
        : result.complete
        ? SettingsSyncState.success
        : hasCachedData && !result.sessionExpired
        ? SettingsSyncState.partial
        : SettingsSyncState.error;
    _setState(() {
      _smartWorkSyncState = state;
      if (state == SettingsSyncState.success &&
          !_settings.offlineMode &&
          result.fetchedSections?.isNotEmpty == true) {
        _smartWorkSyncAt = DateTime.now();
      } else if (state == SettingsSyncState.error) {
        _smartWorkSyncAt = null;
      }
    });
  }

  void _setSmartWorkSyncError(String studentId) {
    if (!mounted || _runtime.activeAccount?.studentId != studentId) return;
    _setState(() {
      _smartWorkSyncState = SettingsSyncState.error;
      _smartWorkSyncAt = null;
    });
  }

  /// 把上游（智慧交大/移动华交）会话失效的错误码与提示统一映射为界面文案。
  /// 只有教务系统直接登录才需要验证码，其它模式先恢复上游会话。
  String _sessionRecoveryMessage(Object? error) {
    final code = error is AuthenticationException ? error.code : '';
    final account = _runtime.activeAccount;
    final modeLabel = account == null || account.authMode == AuthMode.jwxt
        ? '教务系统'
        : account.authMode.displayName;
    return switch (code) {
      'CAPTCHA_REQUIRED' => '请先输入教务验证码重新登录教务系统',
      'PORTAL_SESSION_REQUIRED' => '请先重新登录$modeLabel，再获取教务数据',
      'PORTAL_SESSION_FAILED' => '$modeLabel会话恢复失败，请重新登录$modeLabel后重试',
      'MISSING_PASSWORD' => '该账号未保存密码，请重新登录$modeLabel',
      _ => '',
    };
  }

  /// 教务读取前的会话前置步骤：
  /// - `jwxt` 直登模式由日历的验证码入口处理，这里不静默登录；
  /// - 智慧交大/移动华交模式先恢复上游会话，再凭上游会话重新授权教务；
  /// - 上游没有保存密码等情况会给出明确提示，而不是只留一个“失败”状态。
  Future<bool> _reloginExpiredSession({bool manual = false}) async {
    final account = _runtime.activeAccount;
    if (account == null || _settings.offlineMode) return false;
    try {
      await _runtime.recoverActiveJwxtSession(manual: manual);
      return _runtime.activeAccount?.studentId == account.studentId;
    } catch (error) {
      final message = _sessionRecoveryMessage(error).trim().isEmpty
          ? _errorText(error)
          : _sessionRecoveryMessage(error);
      if (manual && mounted) {
        _showDataSyncMessage(message.isNotEmpty ? message : '教务会话未能恢复，请稍后重试');
      }
      return false;
    }
  }

  void _resetSessionReloginGuard(String studentId) {
    for (final system in const [
      'jwxt',
      'cas',
      'mobile',
      'smartWork',
      'wechat',
    ]) {
      _runtime.recovery.reset(studentId, system);
    }
  }

  bool _arrangementSessionExpired(ArrangementLoadResult? result) {
    return result?.failures.any((failure) => failure.contains('教务会话已失效')) ??
        false;
  }

  Future<ExperimentCatalog> _loadExperimentsWithRecovery({String? term}) async {
    final studentId = _runtime.activeAccount?.studentId;
    if (studentId == null) throw StateError('请先登录');
    final revision = _dataSyncRevision;
    final previousState = _experimentSyncState;
    final generation = _runtime.academicSnapshots.cacheGeneration(studentId);
    bool current() => mounted && revision == _dataSyncRevision &&
        generation == _runtime.academicSnapshots.cacheGeneration(studentId) &&
        _runtime.activeAccount?.studentId == studentId;
    if (!current()) throw StateError('账户已切换');
    _setState(() => _experimentSyncState = SettingsSyncState.pending);
    if (_experimentCatalog == null && _experimentFallback == null) {
      ExperimentCatalog? cached;
      try {
        cached = await _runtime.readExperimentCatalog(studentId);
      } catch (_) {}
      if (!current()) throw StateError('账户已切换');
      if (cached != null)
        _setState(() {
          _experimentFallback = cached;
          _experimentCatalog ??= cached;
        });
    }
    if (_runtime.recovery.manualRequest) {
      _runtime.http.invalidateAcademicFeature('experiments', studentId: studentId);
    } else {
      _prepareAcademicFirstFetch('experiments');
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        if (!_runtime.jwxtSessionAvailable && !await _reloginExpiredSession()) {
          throw StateError('教务会话不可用');
        }
        if (!current()) throw StateError('账户已切换');
        final result = await _runtime.loadExperiments(term: term);
        if (!current()) throw StateError('账户已切换');
        if (term != null && term.isNotEmpty && term != 'all') {
          final base = _experimentCatalog ?? _experimentFallback ??
              const ExperimentCatalog(terms: [], records: []);
          final merged = base.replacingTerm(term, result);
          await JwxtExperimentClient.saveCached(studentId, merged, isCurrent: current);
          if (!current()) throw StateError('账户已切换');
          _setState(() {
            _experimentCatalog = _experimentFallback = merged;
            _experimentSyncState = previousState;
          });
          return merged;
        }
        final syncedAt = DateTime.now();
        _setState(() {
          _experimentCatalog = _experimentFallback = result;
          _experimentSyncAt = _experimentFallbackAt = syncedAt;
          _experimentSyncState = SettingsSyncState.success;
        });
        unawaited(
          _runtime
              .saveExperimentSyncAt(studentId, syncedAt)
              .catchError((Object _) {}),
        );
        _recordFeatureCache('experiments');
        return result;
      } catch (error) {
        if (!current()) rethrow;
        if (attempt == 0 && error.toString().contains('教务会话已失效') &&
            await _reloginExpiredSession()) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          if (!current()) rethrow;
          continue;
        }
        if (current())
          _setState(() {
            _experimentCatalog ??= _experimentFallback;
            _experimentSyncAt ??= _experimentFallbackAt;
            _experimentSyncState = SettingsSyncState.error;
          });
        rethrow;
      }
    }
    if (current())
      _setState(() => _experimentSyncState = SettingsSyncState.error);
    throw StateError('实验安排暂时无法读取，请稍后重试');
  }

  Future<EmptyClassroomCatalog> _loadEmptyClassroomsWithRecovery(
    EmptyClassroomQuery query,
  ) async {
    final studentId = _runtime.activeAccount?.studentId;
    if (!_runtime.jwxtSessionAvailable && !await _reloginExpiredSession()) {
      throw StateError('教务会话未能恢复');
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        // An empty building requests the official filter form, not a multi-building search.
        return await _runtime.loadEmptyClassrooms(
          query.building.isEmpty ? null : query,
        );
      } catch (error) {
        if (attempt == 0 && error.toString().contains('教务会话已失效')) {
          if (!await _reloginExpiredSession()) rethrow;
          continue;
        }
        rethrow;
      }
    }
    throw StateError('空教室暂时无法读取，请稍后重试');
  }

  Future<ArrangementLoadResult?> _tryLoadArrangementImpl({
    Iterable<String> terms = const <String>[],
    String? currentTerm,
    int? currentWeek,
  }) async {
    final id = _runtime.activeAccount?.studentId;
    final revision = _dataSyncRevision;
    bool current() => mounted && revision == _dataSyncRevision &&
        id != null && _runtime.activeAccount?.studentId == id;
    if (!_runtime.jwxtSessionAvailable && !_runtime.isDemoAccount && !await _reloginExpiredSession())
      return null;
    if (!current()) return null;
    Future<ArrangementLoadResult> load() => _runtime.loadArrangement(
      previous: _academicFallback.preview(
        _arrangementSnapshot,
        fetched: _academicFeaturesLoaded,
      ),
      terms: terms,
      currentTerm: currentTerm,
      currentWeek: currentWeek,
    );
    try {
      var result = await load();
      if (current() && _arrangementSessionExpired(result) &&
          await _reloginExpiredSession() && current()) {
        result = await load();
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  String? get _arrangementContextTerm {
    if (_settings.manualCalendarFallback) {
      final manual = _settings.manualSemester.trim();
      if (RegExp(r'^20\d{2}\.[12]$').hasMatch(manual)) return manual;
    }
    final reported = _currentCalendarResult?.term?.trim() ?? '';
    if (RegExp(r'^20\d{2}\.[12]$').hasMatch(reported)) return reported;
    final stored = _calendarAcademicState.currentTerm.trim();
    if (RegExp(r'^20\d{2}\.[12]$').hasMatch(stored)) return stored;
    final anchor = _calendarAcademicState.anchorForDate(_calendarDate);
    return anchor?.term;
  }

  int? _arrangementContextWeek() {
    if (DateUtils.isSameDay(_calendarDate, DateTime.now()) ||
        CalendarContextResolver.academicTermForDate(_calendarDate) != _scoreCurrentTerm) {
      return _todayTeachingWeek;
    }
    final result = _currentCalendarResult;
    final source = _settings.calendarSource == CalendarSource.wechat
        ? CalendarResultSource.wechat
        : CalendarResultSource.student;
    final reported = result?.isSuccess == true && result?.source == source
        ? result?.teachingWeek
        : null;
    if (reported != null && reported >= 1 && reported <= 30) {
      return reported;
    }
    return null;
  }

  Future<void> _persistArrangementAcademicContext(
    String studentId,
    ArrangementSnapshot arrangement,
  ) async {
    final term = arrangement.currentTerm?.trim() ?? '';
    if (!RegExp(r'^20\d{2}\.[12]$').hasMatch(term)) return;

    final selected = _settings.selectedScheduleTerm.trim();
    if (!RegExp(r'^20\d{2}\.[12]$').hasMatch(selected)) {
      widget.onSettingsChanged(_settings.copyWith(selectedScheduleTerm: term));
    }

    final state = await _runtime.saveCalendarAcademicTerm(studentId, term);
    if (!mounted || _runtime.activeAccount?.studentId != studentId) return;
    _setState(() => _calendarAcademicState = state);
  }

  String _weekStartForTeachingWeek(DateTime date, int teachingWeek) {
    final monday = DateUtils.dateOnly(
      date,
    ).subtract(Duration(days: DateUtils.dateOnly(date).weekday - 1));
    final start = monday.subtract(Duration(days: (teachingWeek - 1) * 7));
    return '${start.year.toString().padLeft(4, '0')}-'
        '${start.month.toString().padLeft(2, '0')}-'
        '${start.day.toString().padLeft(2, '0')}';
  }

  Future<(ScoreLoadResult, JwxtEvaluationAvailability?)?> _tryLoadScoresImpl(
    String studentId,
  ) async {
    if (!_runtime.jwxtSessionAvailable && !_runtime.canReadWechat(_settings) && !await _reloginExpiredSession())
      return null;
    try {
      return await _loadScoresWithEvaluation(studentId, _scoreCurrentTerm);
    } catch (_) {
      return null;
    }
  }

  Future<void> _refreshNoticeData(AccountIdentity account) async {
    try {
      await _runtime.noticesCalendar.invalidateLists(account.studentId);
    } catch (_) {
      // Optional on-disk cache maintenance must not block an explicit read.
    }
    if (!mounted || _settings.offlineMode ||
        _runtime.activeAccount?.studentId != account.studentId ||
        _runtime.activeAccount?.authMode != account.authMode) return;
    final requested = _noticesCalendarKey.currentState?.refreshVisibleNotices();
    if (_settings.showNoticePreview && requested != true) {
      await _loadNoticePreview(force: true);
    }
  }

  void _invalidateCurrentQueries(AccountIdentity account) {
    unawaited(_runtime.http.invalidateAccountQueries(account.studentId, notify: true));
    _runtime.mobileMessages.clearDirectoryCache(account.studentId);
  }

  void _requestDataRefreshImpl() {
    if (_runtime.activeAccount == null) {
      _showDataSyncMessage('登录后可获取最新数据');
      return;
    }
    if (_settings.offlineMode) {
      _showDataSyncMessage('已开启离线模式，关闭后才能获取最新数据');
      return;
    }
    if (_dataSyncLoading) return;
    final account = _runtime.activeAccount!;
    _invalidateCurrentQueries(account);
    if (account.authMode != AuthMode.jwxt && !_runtime.isDemoAccount) {
      unawaited(_refreshNoticeData(account));
    }
    if (!_settings.autoRefresh) {
      unawaited(_refreshHeaderSessions());
      return;
    }
    if (_runtime.activeAccount?.authMode == AuthMode.jwxt) {
      _runtime.invalidateCreditCaches();
      _runtime.invalidateTeachingWeek();
      _todayWechatWeekKey = null;
      _todayWechatWeekValue = null;
      final today = DateUtils.dateOnly(DateTime.now());
      unawaited(_loadCalendarForDate(today));
      unawaited(_promptJwxtCaptcha());
      return;
    }
    final studentId = _runtime.activeAccount!.studentId;
    _resetSessionReloginGuard(studentId);
    unawaited(
      _runtime.invalidateSmartWorkFreshness(studentId).then((_) async {
        await _refreshSmartWorkAfterInvalidation(studentId);
      }),
    );
    unawaited(_syncInitialData(showMessage: true));
  }

  Future<void> _refreshSmartWorkAfterInvalidation(String studentId) async {
    if (!mounted || _runtime.activeAccount?.studentId != studentId || _settings.offlineMode) return;
    if (_showMobileApplications || _showCampusApplications || _showWorkbenchSearch) {
      _setState(() {});
    }
    final synced = _settings.autoSmartWorkRefresh && await _runSmartWorkSync(studentId, refreshData: true);
    if (mounted && _runtime.activeAccount?.studentId == studentId && !_settings.offlineMode) {
      _smartWorkKey.currentState?.refreshCurrentView(personalSynced: synced);
    }
  }

  Future<void> _refreshHeaderSessions() async {
    final account = _runtime.activeAccount;
    if (account == null || _headerSessionRefreshing) return;
    _setState(() {
      _headerSessionRefreshing = true;
      _secondaryLoginError = null;
    });
    try {
      _resetSessionReloginGuard(account.studentId);
      if (account.authMode == AuthMode.jwxt) {
        await _promptJwxtCaptcha();
      } else {
        await _runtime.invalidateSmartWorkFreshness(account.studentId);
        if (!mounted || _runtime.activeAccount?.studentId != account.studentId) return;
        await _runtime.recoverActiveJwxtSession(manual: true);
        if (_runtime.activeAccount?.studentId != account.studentId) return;
        _setState(() => _secondaryLoginInProgress = true);
        await _restoreCampusSessions(account, true);
        if (mounted) _setState(() => _secondaryLoginInProgress = false);
        await _refreshSmartWorkAfterInvalidation(account.studentId);
      }
    } catch (error) {
      if (mounted && _runtime.activeAccount?.studentId == account.studentId)
        _setState(() {
          _authMessage = _errorText(error);
          _secondaryLoginError = _errorText(error);
        });
    } finally {
      if (mounted)
        _setState(() {
          _secondaryLoginInProgress = false;
          _headerSessionRefreshing = false;
        });
    }
  }

  String get _scoreCurrentTerm {
    return CalendarContextResolver.academicTermForDate(DateTime.now());
  }

  Set<String> get _knownScoreTerms => {
    _scoreCurrentTerm,
    ...?_calendarYearTerms[_runtime.activeAccount?.studentId],
    ..._displayScoreSnapshot.terms,
    ..._displayArrangementSnapshot.registrationTerms,
    ..._displayArrangementSnapshot.scheduleTerms,
  };

  Future<(ScoreLoadResult, JwxtEvaluationAvailability?)>
  _loadScoresWithEvaluation(String studentId, String currentTerm) async {
    Future<JwxtEvaluationAvailability?>? evaluation;
    Future<ScoreLoadResult> load() => _runtime.loadScores(
      previous: _academicFallback.scores(_scoreSnapshot, const ScoreSnapshot()),
      currentTerm: currentTerm,
      availableTerms: _knownScoreTerms,
      onEvaluationRequired: (required) {
        if (required &&
            _runtime.activeAccount?.studentId == studentId &&
            !_settings.offlineMode) {
          evaluation ??= _readScoreEvaluationAvailability(studentId);
        }
      },
    );
    var scores = await load();
    if (scores.sessionExpired &&
        await _reloginExpiredSession() &&
        _runtime.activeAccount?.studentId == studentId) {
      scores = await load();
    }
    return (scores, await evaluation);
  }

  void _applyScoreEvaluation(
    ScoreLoadResult? scores,
    JwxtEvaluationAvailability? availability,
  ) {
    final required = scores?.evaluationRequired;
    if (required == null) return;
    _scoreEvaluationRequired = required;
    _scoreEvaluationAvailable = required ? availability : null;
  }

  Future<JwxtEvaluationAvailability?> _readScoreEvaluationAvailability(
    String studentId,
  ) async {
    try {
      final tasks = await _evaluationClient.loadTasks(studentId);
      return tasks.any((task) => task.submittedScore == null)
          ? JwxtEvaluationAvailability.pending
          : tasks.isNotEmpty
          ? JwxtEvaluationAvailability.completed
          : JwxtEvaluationAvailability.closed;
    } catch (_) {
      return null;
    }
  }

  Future<void> _refreshScoreEvaluationAvailability() async {
    final account = _runtime.activeAccount;
    if (account == null ||
        _settings.offlineMode ||
        _demoMode ||
        _runtime.isDemoAccount) {
      return;
    }
    final revision = _dataSyncRevision;
    final evaluationRevision = _evaluationRevision;
    final available = await _readScoreEvaluationAvailability(account.studentId);
    if (!mounted ||
        revision != _dataSyncRevision ||
        evaluationRevision != _evaluationRevision ||
        _scoreReading ||
        _runtime.activeAccount?.studentId != account.studentId ||
        _settings.offlineMode) {
      return;
    }
    if (_scoreEvaluationAvailable != available) {
      _setState(() => _scoreEvaluationAvailable = available);
    }
  }

  Future<List<RegistrationRecord>> _loadScorePlanningRegistrations(
    String studentId,
  ) async {
    if (!BusinessAccess.allows(RemoteFeature.scorePlanning)) return const [];
    final currentTerm = _scoreCurrentTerm;
    final historical = _arrangementSnapshot.registrations.isEmpty
        ? _academicFallback.saved.arrangement.registrations
        : _arrangementSnapshot.registrations;
    final terms = {
      ..._academicFallback.saved.arrangement.scheduleTerms,
      ..._academicFallback.saved.arrangement.registrationTerms,
      ..._arrangementSnapshot.scheduleTerms,
      ..._arrangementSnapshot.registrationTerms,
    };
    try {
      return await _runtime.loadPlanningRegistrations(
        studentId,
        terms: terms,
        currentTerm: currentTerm,
        historical: historical,
      );
    } catch (error) {
      if (error.toString().contains('教务会话已失效') &&
          await _reloginExpiredSession()) {
        return _runtime.loadPlanningRegistrations(
          studentId,
          terms: terms,
          currentTerm: currentTerm,
          historical: historical,
        );
      }
      rethrow;
    }
  }

  bool get _scoreDetailsFresh {
    final account = _runtime.activeAccount;
    if (account == null) return false;
    final snapshot = _displayScoreSnapshot;
    if (_settings.offlineMode) return snapshot.details.isNotEmpty;
    final fetched = _scoreDetailsFetched;
    final stamp = fetched != null && fetched.$1 == (account.studentId, _dataSyncRevision)
        ? fetched.$2
        : _scoreDetailsCacheInvalidated
        ? null
        : _runtime.cachedFetchedAt(
            'academic.scoreDetails|${account.studentId}',
            persistent: _settings.cachePersistentFor('scoreDetails'),
          );
    if (stamp == null ||
        CalendarContextResolver.academicTermForDate(stamp) != _scoreCurrentTerm ||
        !_knownScoreTerms.every(snapshot.details.containsKey)) return false;
    final age = DateTime.now().difference(stamp);
    return !age.isNegative &&
        age < Duration(minutes: _settings.cacheMinutesFor('scoreDetails'));
  }

  Future<void> _markScoreDetailsFetched(String studentId, DateTime stamp) {
    _scoreDetailsFetched = ((studentId, _dataSyncRevision), stamp);
    _scoreDetailsCacheInvalidated = false;
    return _runtime.recordFetchedAt(
      'academic.scoreDetails|$studentId',
      persistent: _settings.cachePersistentFor('scoreDetails'),
      fetchedAt: stamp,
    );
  }

  Future<void>? _requestScoreDetails() {
    final account = _runtime.activeAccount;
    if (account == null) return Future.error(StateError('请先登录教务系统'));
    if (_scoreDetailsFresh) return null;
    final key = (account.studentId, _dataSyncRevision);
    final pending = _scoreDetailsRequest;
    if (pending != null && pending.$1 == key) return pending.$2;
    late final Future<void> request;
    request = _requestScoreDetailsImpl(key).whenComplete(() {
      if (identical(_scoreDetailsRequest?.$2, request))
        _scoreDetailsRequest = null;
    });
    _scoreDetailsRequest = (key, request);
    return request;
  }

  Future<void> _requestScoreDetailsImpl((String, int) key) async {
    bool current() =>
        mounted &&
        _runtime.activeAccount?.studentId == key.$1 &&
        _dataSyncRevision == key.$2;
    if (_settings.offlineMode) {
      if (_displayScoreSnapshot.details.isEmpty) {
        throw StateError('离线缓存中没有成绩详情');
      }
      return;
    }
    if (!_runtime.jwxtSessionAvailable && !await _reloginExpiredSession()) {
      throw StateError('请先登录教务系统');
    }
    if (!current()) return;
    final terms = {..._knownScoreTerms, ..._academicFallback.saved.scores.terms};
    if (terms.length == 1 && _displayScoreSnapshot.details.isEmpty) {
      try {
        terms.addAll(await _runtime.arrangement.loadRegistrationTerms(key.$1));
      } on Exception {
        // The current term and any locally known terms can still be queried.
      }
    }
    if (!current()) return;
    var result = await _runtime.loadScoreDetails(
      _academicFallback.scores(_displayScoreSnapshot, const ScoreSnapshot()),
      availableTerms: terms,
    );
    if (!current()) return;
    var published = false;
    void publish() {
      if (!result.detailAvailable) return;
      published = true;
      _setState(() {
        _scoreSnapshot = _academicFallback.scores(
          _scoreSnapshot,
          result.snapshot,
        );
        _academicFeaturesLoaded.add('scoreDetails');
      });
    }

    publish();
    if (result.sessionExpired && await _reloginExpiredSession()) {
      if (!current()) return;
      result = await _runtime.loadScoreDetails(
        _displayScoreSnapshot,
        availableTerms: terms,
      );
      if (!current()) return;
      publish();
    }
    if (!current()) return;
    if (published) {
      await _persistAcademicSnapshot(key.$1);
    }
    if (!current()) return;
    if (result.failures.isNotEmpty) throw StateError(result.failures.join('、'));
    final stamp = result.detailFetchedAt;
    if (result.detailAvailable && !result.sessionExpired && stamp != null) {
      await _markScoreDetailsFetched(key.$1, stamp);
    }
  }

  ({bool currentFresh, bool reusable}) _scoreCacheState(
    String studentId,
    String currentTerm,
  ) {
    final fetched = _runtime.cachedFetchedAt(
      'academic.publishedScores.$currentTerm|$studentId',
      persistent: _settings.cachePersistentFor('scores'),
    );
    final currentFresh = fetched != null &&
        DateTime.now().difference(fetched) <
            Duration(minutes: _settings.cacheMinutesFor('scores'));
    return (
      currentFresh: currentFresh,
      reusable: _scoreError == null && currentFresh && _featureCacheFresh('scores'),
    );
  }

  Future<void> _requestScoresImpl({bool showMessage = true}) async {
    if (!BusinessAccess.allows(RemoteFeature.scores)) return;
    if (_settings.offlineMode || _scoreLoading) return;
    final account = _runtime.activeAccount;
    if (account == null) {
      if (showMessage) _showDataSyncMessage('登录后可获取最新数据');
      return;
    }
    final currentTerm = _scoreCurrentTerm;
    final currentKey =
        'academic.publishedScores.$currentTerm|${account.studentId}';
    final persistent = _settings.cachePersistentFor('scores');
    final cache = _scoreCacheState(account.studentId, currentTerm);
    final reuseScores = !showMessage && cache.reusable;
    final loadPlanning = showMessage || _scorePlanningError != null ||
        !_featureCacheFresh('scorePlanning');
    if (reuseScores && !loadPlanning) {
      if (_scoreEvaluationRequired) await _refreshScoreEvaluationAvailability();
      return;
    }
    if (!showMessage && !cache.currentFresh) {
      _runtime.http.invalidateAcademicFeature(
        'scores',
        studentId: account.studentId,
      );
    }
    if (showMessage) {
      final id = _runtime.activeAccount?.studentId;
      if (id != null) _resetSessionReloginGuard(id);
      _runtime.http.invalidateAcademicFeature('scores', studentId: id);
      _runtime.http.invalidateAcademicFeature('schedule', studentId: id);
    }
    final studentId = account.studentId;
    final revision = _dataSyncRevision;
    final evaluationRevision = _evaluationRevision;
    _setState(() {
      _scoreLoading = true;
      if (!reuseScores) {
        _scoreReading = true;
        _scoreError = null;
        _scoreSyncState = SettingsSyncState.pending;
      }
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        revision != _dataSyncRevision ||
        _runtime.activeAccount?.studentId != studentId)
      return;
    try {
      if (!reuseScores && !_runtime.jwxtSessionAvailable && !_runtime.canReadWechat(_settings) && !await _reloginExpiredSession()) {
        throw StateError('请重新登录教务系统');
      }
      if (!mounted || revision != _dataSyncRevision ||
          _runtime.activeAccount?.studentId != studentId) return;
      String? planningError;
      Future<List<RegistrationRecord>?> loadRegistrations() async {
        if (!loadPlanning) return null;
        try {
          return _runtime.isDemoAccount
              ? DemoAccounts.arrangement(_runtime.demoAccountIndex).registrations
              : await _loadScorePlanningRegistrations(studentId);
        } catch (error) {
          planningError = _errorText(error);
          return null;
        }
      }

      final planning = loadRegistrations();
      final loaded = reuseScores ? null : await _loadScoresWithEvaluation(
        studentId,
        currentTerm,
      );
      final registrations = await planning;
      if (!mounted ||
          revision != _dataSyncRevision ||
          _runtime.activeAccount?.studentId != studentId) {
        return;
      }
      if (registrations != null) _recordFeatureCache('scorePlanning');
      void applyPlanning() {
        _scoreLoading = false;
        if (loadPlanning) _scorePlanningError = planningError;
        if (registrations != null) {
          _registrationSyncAt = DateTime.now();
          _arrangementSnapshot = _arrangementSnapshot.copyWith(
            registrations: registrations,
          );
        }
      }
      if (loaded == null) {
        _setState(applyPlanning);
        if (registrations != null) unawaited(_persistAcademicSnapshot(studentId));
        if (_scoreEvaluationRequired) await _refreshScoreEvaluationAvailability();
        return;
      }
      final (result, evaluation) = loaded;
      final nextScores = _academicFallback.scores(
        _scoreSnapshot,
        result.snapshot,
        replaceRecords: result.complete && result.evaluationRequired != true,
      );
      if (result.complete) _recordFeatureCache('scores');
      if (result.complete && result.currentTermAvailable) {
        unawaited(_runtime.recordFetchedAt(currentKey, persistent: persistent));
      }
      _setState(() {
        _scoreSnapshot = nextScores;
        applyPlanning();
        if (evaluationRevision == _evaluationRevision) {
          _applyScoreEvaluation(result, evaluation);
        }
        _scoreReading = false;
        _scoreError = result.failures.isNotEmpty
            ? result.failures.join('、')
            : result.scoreAvailable || _scoreEvaluationRequired
            ? null
            : '成绩获取失败';
        _scoreSyncState = _scoreEvaluationRequired
            ? SettingsSyncState.idle
            : !result.scoreAvailable
            ? SettingsSyncState.error
            : result.failures.isEmpty
            ? SettingsSyncState.success
            : SettingsSyncState.partial;
        if (result.complete) {
          _scoreSyncAt = DateTime.now();
        } else {
          _scoreSyncAt ??= _restoredFeatureTime('scores');
        }
      });
      if (result.complete || registrations != null) {
        unawaited(_persistAcademicSnapshot(studentId));
      }
    } catch (error) {
      if (!mounted ||
          revision != _dataSyncRevision ||
          _runtime.activeAccount?.studentId != studentId) {
        return;
      }
      _setState(() {
        _scoreLoading = false;
        _scoreReading = false;
        _scoreSnapshot = _academicFallback.scores(
          _scoreSnapshot,
          const ScoreSnapshot(),
        );
        _scoreError = error.toString().replaceFirst('Bad state: ', '');
        _scoreSyncState = SettingsSyncState.error;
        _scoreSyncAt ??= _restoredFeatureTime('scores');
      });
    }
  }

  Future<void> _requestCurriculumImpl({
    bool showMessage = true,
    bool resume = false,
  }) async {
    if (!BusinessAccess.allows(RemoteFeature.curriculum)) return;
    if (_settings.offlineMode || _curriculumLoading ||
        (!showMessage && !resume && _curriculumError == null && _featureCacheFresh('curriculum'))) return;
    final account = _runtime.activeAccount;
    if (account == null) {
      if (showMessage) _showDataSyncMessage('登录后可获取最新数据');
      return;
    }
    final studentId = account.studentId;
    if (showMessage) _resetSessionReloginGuard(studentId);
    if (showMessage) {
      _runtime.http.invalidateAcademicFeature('curriculum', studentId: studentId);
    }
    final revision = _dataSyncRevision;
    _setState(() {
      _curriculumLoading = true;
      _curriculumError = null;
      _curriculumSyncState = SettingsSyncState.pending;
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          revision != _dataSyncRevision ||
          _runtime.activeAccount?.studentId != studentId) {
        return;
      }
      if (!_runtime.jwxtSessionAvailable && !await _reloginExpiredSession()) {
        throw StateError('教务会话暂时不可用');
      }
      bool current() => mounted && revision == _dataSyncRevision &&
          _runtime.activeAccount?.studentId == studentId;
      if (!current()) return;
      var result = await _runtime.loadCurriculum();
      if (result.sessionExpired && current() &&
          await _reloginExpiredSession() && current()) {
        result = await _runtime.loadCurriculum();
      }
      if (!mounted ||
          revision != _dataSyncRevision ||
          _runtime.activeAccount?.studentId != studentId) {
        return;
      }
      _setState(() {
        _curriculumSnapshot = result.dataAvailable
            ? result.snapshot
            : _academicFallback.curriculum(_curriculumSnapshot);
        _curriculumLoading = false;
        _curriculumSynced = true;
        _curriculumError = result.failures.isEmpty
            ? result.dataAvailable
                  ? null
                  : '培养方案获取失败'
            : result.failures.join('、');
        _curriculumSyncState = !result.dataAvailable
            ? SettingsSyncState.error
            : result.failures.isEmpty
            ? SettingsSyncState.success
            : SettingsSyncState.partial;
        if (result.dataAvailable) _curriculumSyncAt = DateTime.now();
        if (!result.dataAvailable)
          _curriculumSyncAt ??= _restoredFeatureTime('curriculum');
      });
      if (result.dataAvailable) _recordFeatureCache('curriculum');
      if (result.dataAvailable) unawaited(_persistAcademicSnapshot(studentId));
    } catch (error) {
      if (!mounted ||
          revision != _dataSyncRevision ||
          _runtime.activeAccount?.studentId != studentId) {
        return;
      }
      _setState(() {
        _curriculumLoading = false;
        _curriculumSynced = true;
        _curriculumSnapshot = _academicFallback.curriculum(_curriculumSnapshot);
        _curriculumSyncAt ??= _restoredFeatureTime('curriculum');
        _curriculumError = error.toString().replaceFirst('Bad state: ', '');
        _curriculumSyncState = SettingsSyncState.error;
      });
    }
  }

  void _deferAfterFirstFrame(int revision, VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 1300), () {
        if (!mounted || revision != _authenticationRevision) return;
        action();
      });
    });
  }

  Future<void> _restoreAcademicSnapshotForAccount(
    String studentId,
    int authenticationRevision,
  ) async {
    final dataRevision = _dataSyncRevision;
    final snapshotFuture = _runtime.readAcademicSnapshot(studentId);
    final experimentTimeFuture = _runtime.readExperimentSyncAt(studentId);
    final catalogFuture = _runtime.readExperimentCatalog(studentId);
    final snapshot = await snapshotFuture;
    final experimentTime = await experimentTimeFuture;
    final catalog = await catalogFuture;
    if (!mounted ||
        authenticationRevision != _authenticationRevision ||
        dataRevision != _dataSyncRevision ||
        _runtime.activeAccount?.studentId != studentId) {
      return;
    }
    if (!snapshot.hasData && snapshot.updatedAt == null &&
        experimentTime == null && catalog == null) return;
    _setState(() {
      _setAcademicSnapshotFallback(snapshot, catalog, experimentTime);
    });
  }

  void _setAcademicSnapshotFallback(
    AcademicSnapshotBundle snapshot,
    ExperimentCatalog? catalog,
    DateTime? experimentTime,
  ) {
    final sources = snapshot.arrangement.examSources;
    final wechat = _preferWechat(AcademicSourceFeature.exams);
    if (sources != null && sources.wechat != wechat) {
      snapshot = AcademicSnapshotBundle(
        arrangement: snapshot.arrangement.selectExams(sources.select(wechat)),
        scores: snapshot.scores, curriculum: snapshot.curriculum, updatedAt: snapshot.updatedAt,
      );
    }
    _academicFallback.saved = snapshot;
    _academicSnapshotRestoredAt = snapshot.updatedAt;
    _experimentFallback = catalog;
    _experimentFallbackAt = experimentTime;
    _experimentCatalog ??= catalog;
    if (!_settings.offlineMode && !_runtime.isDemoAccount) {
      for (final feature in [
        if (snapshot.hasData || snapshot.updatedAt != null)
          ...['scores', 'scorePlanning', 'schedule', 'exams', 'retakes', 'curriculum'],
        if (catalog != null) 'experiments',
      ]) {
        if (_academicFeaturesLoaded.contains(feature)) continue;
        if (feature == 'schedule' && !snapshot.arrangement.officialSchedule) continue;
        final stamp = _featureCacheTime(feature);
        if (stamp == null || DateTime.now().difference(stamp) >= Duration(minutes: _settings.cacheMinutesFor(feature))) continue;
        if (feature == 'scores') {
          _scoreSnapshot = snapshot.scores;
          _scoreSyncAt = stamp;
        } else if (feature == 'curriculum') {
          _curriculumSnapshot = snapshot.curriculum;
          _curriculumSynced = true;
          _curriculumSyncAt = stamp;
        } else if (feature == 'experiments') {
          _experimentSyncAt = experimentTime;
        } else {
          _arrangementSnapshot = _academicFallback.preview(_arrangementSnapshot, fetched: _academicFeaturesLoaded);
          if (feature == 'schedule') _scheduleSyncAt = stamp;
          if (feature == 'exams') _examSyncAt = stamp;
          if (feature == 'scorePlanning') _registrationSyncAt = stamp;
        }
        _academicFeaturesLoaded.add(feature);
      }
    }
    if (_settings.offlineMode || _runtime.isDemoAccount) {
      _experimentSyncAt = experimentTime;
      _experimentCatalog = catalog;
      if (snapshot.hasData || snapshot.updatedAt != null) {
        _arrangementSnapshot = snapshot.arrangement;
        _scoreSnapshot = snapshot.scores;
        _curriculumSnapshot = snapshot.curriculum;
        for (final feature in ['scores', 'scorePlanning', 'schedule', 'exams', 'retakes', 'curriculum']) {
          if (_featureCacheTime(feature) != null) {
            _academicFeaturesLoaded.add(feature);
          }
        }
        if (snapshot.curriculum.records.isNotEmpty || _academicFeaturesLoaded.contains('curriculum')) {
          _curriculumSynced = true;
          _curriculumSyncAt = _restoredFeatureTime('curriculum');
        }
        _lastDataSyncAt = snapshot.updatedAt;
        if (snapshot.arrangement.schedules.isNotEmpty || _academicFeaturesLoaded.contains('schedule'))
          _scheduleSyncAt = _restoredFeatureTime('schedule');
        if (snapshot.arrangement.registrations.isNotEmpty || _academicFeaturesLoaded.contains('scorePlanning'))
          _registrationSyncAt = _restoredFeatureTime('scorePlanning');
        if (snapshot.arrangement.exams.any((r) => r.type == ExamArrangementType.regular) ||
            _academicFeaturesLoaded.contains('exams'))
          _examSyncAt = _restoredFeatureTime('exams');
        if (snapshot.scores.records.isNotEmpty || _academicFeaturesLoaded.contains('scores'))
          _scoreSyncAt = _restoredFeatureTime('scores');
      }
    }
  }

  DateTime? _restoredFeatureTime(String feature) =>
      _featureCacheTime(feature) ??
      (_settings.offlineMode || _runtime.isDemoAccount ? _academicSnapshotRestoredAt : null);

  Future<void> _persistAcademicSnapshot(
    String studentId, {
    Set<String> partial = const {},
  }) {
    if (!mounted || _runtime.activeAccount?.studentId != studentId) {
      return Future<void>.value();
    }
    final bundle = _academicFallback.forPersistence(
      currentArrangement: _arrangementSnapshot,
      currentScores: _scoreSnapshot,
      currentCurriculum: _curriculumSnapshot,
      fetched: {..._academicFeaturesLoaded, ...partial},
    );
    _academicFallback.saved = bundle;
    return _runtime.academicSnapshots.writeBundle(studentId, bundle);
  }
}
