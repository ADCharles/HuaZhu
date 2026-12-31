part of 'app_shell.dart';

extension _AppShellNavigation on _AppShellState {
  Future<List<int>> _loadCalendarYearsForPicker() async {
    final account = _runtime.activeAccount;
    if (account == null) return _calendarYears;
    final studentId = account.studentId;
    if (!_calendarYearTerms.containsKey(studentId)) {
      final revision = CalendarResultCache.revision(studentId);
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getStringList(
        'ecjtu.calendar.terms.$studentId',
      );
      if (!mounted || _runtime.activeAccount?.studentId != studentId ||
          revision != CalendarResultCache.revision(studentId)) {
        return _calendarYears;
      }
      final valid = saved
          ?.where((term) => RegExp(r'^20\d{2}\.[12]$').hasMatch(term))
          .toList();
      if (valid?.isNotEmpty == true) {
        _setState(() => _calendarYearTerms[studentId] = valid!);
      }
    }
    if (_settings.offlineMode) return _calendarYears;
    final refresh = _calendarYearRefreshes.putIfAbsent(
      studentId,
      () => _refreshCalendarYearsForPicker(),
    );
    if (_calendarYearTerms[studentId]?.isNotEmpty == true) {
      unawaited(
        refresh.catchError((Object error) {
          _calendarYearRefreshes.remove(studentId);
          return _calendarYears;
        }),
      );
      return _calendarYears;
    }
    try {
      await refresh;
      return _calendarYears;
    } catch (_) {
      _calendarYearRefreshes.remove(studentId);
      rethrow;
    }
  }

  Future<List<int>> _refreshCalendarYearsForPicker() async {
    final account = _runtime.activeAccount;
    if (account == null) return _calendarYears;
    final revision = CalendarResultCache.revision(account.studentId);
    if (!_runtime.jwxtSessionAvailable && !await _reloginExpiredSession()) {
      throw StateError('请重新登录教务系统');
    }
    List<String> terms;
    try {
      terms = await _runtime.arrangement.loadRegistrationTerms(
        account.studentId,
      );
    } catch (error) {
      if (!error.toString().contains('教务会话已失效') ||
          !await _reloginExpiredSession())
        rethrow;
      await _runtime.http.invalidateAccountQueries(account.studentId);
      if (!mounted || _runtime.activeAccount?.studentId != account.studentId ||
          revision != CalendarResultCache.revision(account.studentId)) {
        return [DateTime.now().year];
      }
      terms = await _runtime.arrangement.loadRegistrationTerms(
        account.studentId,
      );
    }
    if (!mounted || _runtime.activeAccount?.studentId != account.studentId ||
        revision != CalendarResultCache.revision(account.studentId)) {
      return [DateTime.now().year];
    }
    if (terms.isNotEmpty) {
      terms = {
        ...?_calendarYearTerms[account.studentId],
        ..._arrangementSnapshot.scheduleTerms,
        ...terms,
      }.toList()..sort((a, b) => b.compareTo(a));
      if (listEquals(_calendarYearTerms[account.studentId], terms)) return _calendarYears;
      _setState(() => _calendarYearTerms[account.studentId] = terms);
      try {
        final preferences = await SharedPreferences.getInstance();
        if (revision != CalendarResultCache.revision(account.studentId)) return _calendarYears;
        await preferences.setStringList(
          'ecjtu.calendar.terms.${account.studentId}',
          terms,
        );
      } catch (_) {
        // A persistence error must not discard the validated in-memory catalog.
      }
    } else {
      _calendarYearRefreshes.remove(account.studentId);
    }
    return _calendarYears;
  }

  DateTime? _featureCacheTime(String feature) {
    final id = _runtime.activeAccount?.studentId;
    if (id == null) return null;
    final persistent = _settings.cachePersistentFor(feature);
    return feature == 'exams'
        ? _runtime.examCacheTime(id, _examSources, persistent: persistent)
        : _runtime.cachedFetchedAt('academic.$feature|$id', persistent: persistent);
  }

  bool _featureCacheFresh(String feature) {
    if (!_academicFeaturesLoaded.contains(feature)) return false;
    final stamp = _featureCacheTime(feature);
    if (stamp == null) return false;
    if (const {'schedule', 'exams', 'retakes', 'experiments', 'scores', 'scorePlanning'}
            .contains(feature) &&
        CalendarContextResolver.academicTermForDate(stamp) != _scoreCurrentTerm) {
      return false;
    }
    return DateTime.now().difference(stamp) <
        Duration(minutes: _settings.cacheMinutesFor(feature));
  }

  void _recordFeatureCache(String feature) {
    final account = _runtime.activeAccount;
    if (account == null) return;
    _academicFeaturesLoaded.add(feature);
    unawaited(
      _runtime.recordFetchedAt(
        feature == 'exams'
            ? _examSources.cacheKey(account.studentId)
            : 'academic.$feature|${account.studentId}',
        persistent: _settings.cachePersistentFor(feature),
      ),
    );
  }

  void _prepareAcademicFirstFetch(String feature) {
    if (_settings.offlineMode || _academicFeaturesLoaded.contains(feature) ||
        (_settings.cachePersistentFor(feature) && _settings.cacheMinutesFor(feature) > 0))
      return;
    _runtime.http.invalidateAcademicFeature(
      feature,
      studentId: _runtime.activeAccount?.studentId,
    );
  }

  void _ensureAcademicPageData() {
    if (!BusinessAccess.allows(RemoteFeature.academic)) return;
    if (_academicPage == AcademicPage.scores) {
      unawaited(_requestScores(showMessage: false));
    } else if (_academicPage == AcademicPage.arrangement) {
      if (_arrangementSection == ArrangementSection.experiments) {
        unawaited(_requestExperimentPageData());
      } else {
        unawaited(_requestArrangementData(retryFailures: true));
      }
    }
  }

  Future<void> _requestExperimentPageData() async {
    if (!BusinessAccess.allows(RemoteFeature.experiments)) return;
    if (_runtime.activeAccount == null ||
        _settings.offlineMode ||
        _experimentSyncState == SettingsSyncState.pending ||
        _featureCacheFresh('experiments')) {
      return;
    }
    try {
      await _loadExperimentsWithRecovery();
    } catch (_) {}
  }

  bool _preferWechat(AcademicSourceFeature feature) =>
      _settings.useWechatFor(feature, linked: _runtime.hasWechatCalendar);

  void _rememberSource(AcademicSourceFeature feature, bool wechat) {
    if (_demoMode || _runtime.activeAccount == null) return;
    final next = _settings.chooseWechat(feature, wechat);
    if (next == _settings) return;
    _accountSettings = next;
    widget.onSettingsChanged(next);
  }

  ExamSources get _examSources {
    final sources = _arrangementSnapshot.examSources ??
        _academicFallback.saved.arrangement.examSources ?? const ExamSources();
    return sources.select(_preferWechat(AcademicSourceFeature.exams));
  }

  void _selectExamSource(bool wechat) {
    if (wechat == _examSources.wechat || (wechat && !_runtime.hasWechatCalendar)) return;
    _rememberSource(AcademicSourceFeature.exams, wechat);
    _applyExamSource(_examSources, request: true);
  }

  void _applyExamSource(ExamSources sources, {required bool request}) {
    final id = _runtime.activeAccount?.studentId;
    _setState(() {
      _examSourceRevision++;
      _examRequestsPending.remove('exams');
      _examRequestErrors.remove('exams');
      _arrangementSnapshot = _arrangementSnapshot.selectExams(sources);
      _examSyncAt = _featureCacheTime('exams');
      _examSyncState = _examSyncAt == null ? SettingsSyncState.idle : SettingsSyncState.success;
      if (_examSyncAt == null) {
        _academicFeaturesLoaded.remove('exams');
      } else {
        _academicFeaturesLoaded.add('exams');
      }
    });
    if (id != null) unawaited(_persistAcademicSnapshot(id, partial: {'exams'}));
    if (request) unawaited(_requestArrangementData(requestedFeature: 'exams', retryFailures: true));
  }

  Future<void> _requestArrangementData({
    bool manual = false,
    String? requestedFeature,
    bool retryFailures = false,
  }) async {
    final feature = requestedFeature ?? _visibleArrangementFeature;
    if (!BusinessAccess.allows(BusinessAccess.academicSection(feature))) return;
    if (manual && !_runtime.recovery.manualRequest) {
      return _runtime.recovery.runManualRequest(
        () => _requestArrangementData(manual: true, requestedFeature: feature),
      );
    }
    final account = _runtime.activeAccount;
    final schedule = feature == 'schedule';
    if (account == null || _settings.offlineMode) return;
    final failed = (schedule ? _arrangementError : _examRequestErrors[feature]) != null;
    final fresh = !manual && _featureCacheFresh(feature);
    if (!schedule && fresh) return;
    if (!shouldRequestArrangement(
      pending: schedule ? _arrangementLoading : _examRequestsPending.contains(feature),
      failed: failed,
      entering: retryFailures,
      fresh: fresh,
      manual: manual,
    )) {
      return;
    }
    if (!failed && !manual) _prepareAcademicFirstFetch(feature);
    if (manual) {
      _resetSessionReloginGuard(account.studentId);
      _runtime.http.invalidateAcademicFeature(
        feature,
        studentId: account.studentId,
      );
    }
    final revision = _dataSyncRevision;
    final sourceRevision = _examSourceRevision;
    final sources = _examSources;
    bool current() => mounted && revision == _dataSyncRevision &&
        (feature != 'exams' || sourceRevision == _examSourceRevision) &&
        _runtime.activeAccount?.studentId == account.studentId;
    final currentTerm = _scoreCurrentTerm;
    _setState(() {
      if (schedule) {
        _arrangementLoading = true;
        _arrangementError = null;
      } else {
        _examRequestsPending.add(feature);
        _examRequestErrors.remove(feature);
      }
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!current()) return;
      final useWechat = feature == 'exams' && sources.wechat;
      if (!useWechat && !_runtime.jwxtSessionAvailable &&
          !await _reloginExpiredSession(manual: manual)) {
        throw StateError('请重新登录教务系统');
      }
      if (!useWechat && !schedule && (feature != 'exams' || sources.active.terms.isEmpty) &&
          _calendarYearTerms[account.studentId]?.isNotEmpty != true) {
        try {
          await _loadCalendarYearsForPicker();
        } catch (_) {
          // The exam endpoint can still supply its own directory if the shared
          // catalogue is temporarily unavailable.
        }
      }
      if (!current()) return;
      Future<ArrangementLoadResult> load() => _runtime.loadArrangement(
        previous: _academicFallback.preview(
          _arrangementSnapshot,
          fetched: _academicFeaturesLoaded,
        ).copyWith(examSources: feature == 'exams' ? sources : null),
        terms: {
          if (feature == 'exams') ...sources.active.terms,
          if (feature == 'retakes')
            ..._academicFallback.saved.arrangement.retakeTerms,
          ...?_calendarYearTerms[account.studentId],
          ..._scoreSnapshot.terms,
          ..._academicFallback.saved.arrangement.scheduleTerms,
          ..._academicFallback.saved.arrangement.registrationTerms,
          if (!schedule) ..._academicFallback.saved.arrangement.examTerms,
          ..._arrangementSnapshot.scheduleTerms,
        },
        currentTerm: currentTerm,
        currentWeek: _arrangementContextWeek(),
        includeSchedule: schedule,
        includeExams: feature == 'exams',
        includeRetakes: feature == 'retakes',
      );
      var result = await load();
      if (!useWechat && current() && _arrangementSessionExpired(result) &&
          await _reloginExpiredSession(manual: manual) && current()) {
        _runtime.http.invalidateAcademicFeature(feature, studentId: account.studentId);
        result = await load();
      }
      if (!current()) return;
      _setState(() {
        _arrangementSnapshot = result.applyTo(
          _academicFallback.preview(_arrangementSnapshot, fetched: _academicFeaturesLoaded),
        );
        if (schedule) {
          _arrangementError = result.failures.isEmpty
              ? null
              : result.failures.join('、');
          _arrangementLoading = false;
        } else {
          _examRequestsPending.remove(feature);
          final available = feature == 'retakes' ? result.retakeAvailable : result.examAvailable;
          if (result.failures.isNotEmpty || !available) {
            final title = feature == 'retakes' ? '补考安排' : '考试安排';
            _examRequestErrors[feature] = result.failures.isEmpty
                ? '$title读取失败'
                : '${result.failures.join('、')}读取失败';
          }
        }
        final stamp = DateTime.now();
        if (schedule) {
          _scheduleSyncState = _registrationSyncState = result.scheduleComplete
              ? SettingsSyncState.success
              : SettingsSyncState.error;
          if (result.scheduleComplete) {
            _scheduleSyncAt = _registrationSyncAt = stamp;
            _scorePlanningError = null;
          }
        }
        if (result.examAvailable && result.failures.isEmpty) _examSyncAt = stamp;
        if (feature == 'exams') {
          _examSyncState = result.failures.isNotEmpty
              ? SettingsSyncState.error
              : SettingsSyncState.success;
        }
        if (schedule && !result.scheduleComplete) {
          _scheduleSyncAt ??= _restoredFeatureTime('schedule');
          _registrationSyncAt ??= _restoredFeatureTime('scorePlanning');
        }
        if (feature == 'exams' && !result.examAvailable)
          _examSyncAt ??= _restoredFeatureTime('exams');
      });
      if (result.scheduleComplete) {
        _recordFeatureCache('schedule');
        _recordFeatureCache('scorePlanning');
      }
      if (result.examAvailable && result.failures.isEmpty)
        _recordFeatureCache('exams');
      if (result.retakeAvailable && result.failures.isEmpty)
        _recordFeatureCache('retakes');
      if (result.scheduleComplete || result.registrationTermsRead.isNotEmpty ||
          result.examAvailable || result.retakeAvailable) {
        unawaited(_persistAcademicSnapshot(account.studentId, partial: {
          if (result.registrationTermsRead.isNotEmpty) 'schedule',
          if (result.examAvailable) 'exams',
          if (result.retakeAvailable) 'retakes',
        }));
      }
    } catch (error) {
      if (!current()) return;
      _setState(() {
        if (schedule) {
          _arrangementLoading = false;
        } else {
          _examRequestsPending.remove(feature);
          _examRequestErrors[feature] = _errorText(error);
        }
        _arrangementSnapshot = _academicFallback.preview(
          _arrangementSnapshot,
          fetched: _academicFeaturesLoaded,
        );
        if (schedule) {
          _scheduleSyncAt ??= _restoredFeatureTime('schedule');
          _registrationSyncAt ??= _restoredFeatureTime('scorePlanning');
        }
        if (feature == 'exams') {
          _examSyncAt ??= _restoredFeatureTime('exams');
          _examSyncState = SettingsSyncState.error;
        }
        if (schedule) {
          _arrangementError = _errorText(error);
          _scheduleSyncState = _registrationSyncState = SettingsSyncState.error;
        }
      });
    }
  }

  void _discardDistantCalendarResults() {
    final current = _currentCalendarCacheKey;
    if (_calendarPreview?.$1 != current || _selected != AppTab.calendar) {
      _calendarPreview = null;
    }
    final prefix = '${_runtime.activeAccount?.studentId}|';
    final distant = _calendarResults.keys.where((key) {
      if (!key.startsWith(prefix)) return false;
      final date = DateTime.tryParse(key.split('|').last);
      return date == null ||
          !CalendarCacheWindow.contains(date, days: _settings.calendarCacheDays);
    }).toList();
    for (final key in distant) {
      final prior = _calendarResults.remove(key);
      if (prior != null && key == current && _selected == AppTab.calendar &&
          !_showMobileMessages && _calendarPreview == null) {
        _calendarPreview = (key, prior);
      }
      _calendarFetchedAt.remove(key);
    }
  }

  void _onJwxtRootNavigationChanged(int index) {
    if (index == 0) {
      _onRootNavigationChangedImpl(0);
      return;
    }
    if (index == 4) {
      _onRootNavigationChangedImpl(2);
      return;
    }
    _setState(() {
      _selected = AppTab.academic;
      _academicPage = AcademicPage.values[index - 1];
    });
    _ensureAcademicPageData();
  }

  bool _restoreFreshCalendar(DateTime date) {
    final id = _runtime.activeAccount?.studentId;
    if (id == null || !BusinessAccess.home || _settings.calendarCacheMinutes <= 0 ||
        !CalendarCacheWindow.contains(date, days: _settings.calendarCacheDays)) return false;
    final key = _calendarCacheKey(id, date);
    if (_calendarRequestTokens.containsKey(key)) return false;
    final revision = CalendarResultCache.freshnessRevision(id);
    final ageLimit = Duration(minutes: _settings.calendarCacheMinutes);
    final stamp = _calendarFetchedAt[key];
    final day = _formatCalendarDate(date);
    if (stamp != null && stamp.revision == revision &&
        _calendarResults[key]?.reusableFor(day) == true) {
      final age = DateTime.now().difference(stamp.at);
      if (!age.isNegative && age < ageLimit) return true;
    }
    final entry = CalendarResultCache(
      days: _settings.calendarCacheDays,
      persistent: _settings.calendarCachePersistent,
    ).freshSession(_calendarScope(id), day, ageLimit);
    if (entry == null) return false;
    if (_calendarPreview?.$1 == key) _calendarPreview = null;
    _calendarResults[key] = entry.result;
    _setCalendarFetchedAt(key, entry.at, revision);
    return true;
  }

  void _onRootNavigationChangedImpl(int index) {
    final next = _rootTabs[index];
    final reuseCalendar = next == AppTab.calendar && _restoreFreshCalendar(_calendarDate);
    if (!_desktopShell && next == _selected && !_showMobileMessages) {
      if (next == AppTab.calendar && !reuseCalendar) {
        unawaited(_loadCalendarForDate(_calendarDate));
      }
      return;
    }
    _setState(() {
      if (!_desktopShell) {
        _mobileWorkspaceGeneration++;
        _mobileRetainedWorkbenchPage = null;
        if (!_showPhysicsCalculator) _physicsCalculatorId = null;
      }
      _dismissMobilePaneForNavigation();
      _desktopDetails[_selected] = _desktopDetailOpen;
      _desktopDetailOpen = _desktopDetails[next] ?? false;
      if (_pendingNoticeFromCalendar && next != AppTab.calendar) {
        _showNoticesCalendar = false;
        _pendingNoticeFromCalendar = false;
        _pendingNoticeId = null;
      }
      _selected = next;
      if (_desktopShell) _discardDistantCalendarResults();
      _showMobileMessages = false;
      _showAccountManager = false;
    });
    void loadSelectedTab() {
      if (next == AppTab.workbench) _prepareWorkbenchBrowser();
      if (!_desktopShell && next == AppTab.academic &&
          _mobileDetailTabs.contains(AppTab.academic)) {
        _ensureAcademicPageData();
      }
      if (next == AppTab.calendar) {
        if (!reuseCalendar) unawaited(_loadCalendarForDate(_calendarDate));
        if (_settings.showNoticePreview) unawaited(_loadNoticePreview());
      }
    }
    if (_desktopShell) {
      loadSelectedTab();
      return;
    }
    final epoch = _mobileNavigationEpoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _mobileNavigationEpoch != epoch || _selected != next) return;
      _discardDistantCalendarResults();
      loadSelectedTab();
    });
  }

  void _onAcademicNavigationChangedImpl(int index, {int? toolView}) {
    _setState(() {
      _showMobileMessages = false;
      _desktopDetailOpen = true;
    });
    if (index == 0) {
      _setState(() => _selected = AppTab.calendar);
      unawaited(_loadCalendarForDate(_calendarDate));
      return;
    }
    _setState(() {
      _academicPage = AcademicPage.values[index - 1];
      if (toolView != null) _academicToolView = toolView;
    });
    _ensureAcademicPageData();
    if (toolView == 1) unawaited(_requestCurriculum(showMessage: false));
  }

  void _openWorkbenchDestinationImpl(
    WorkbenchDestination destination, {
    bool fromCalendar = false,
  }) {
    _setState(() {
      _dismissMobilePaneForNavigation();
      _desktopDetailOpen = true;
      _selected = fromCalendar ? AppTab.calendar : AppTab.workbench;
      _showWorkbenchSearch = false;
      _showMobileApplications =
          destination == WorkbenchDestination.mobileApplications;
      _showCampusApplications =
          destination == WorkbenchDestination.campusApplications;
      _showSmartWork = destination == WorkbenchDestination.smartWork;
      _showEnhancements = destination == WorkbenchDestination.enhancements;
      _showNoticesCalendar =
          destination == WorkbenchDestination.noticesAndCalendar;
      _showMobileMessages = false;
      _showAccountManager = false;
      _smartWorkPage =
          _desktopShell &&
              EcjtuDesktopMetrics.showsSecondary(
                MediaQuery.sizeOf(context).width,
              )
          && BusinessAccess.info ? SmartWorkPageView.menu
          : SmartWorkPageView.module;
      _smartWorkGenericTarget = null;
      _enhancementPage =
          _desktopShell &&
              EcjtuDesktopMetrics.showsSecondary(
                MediaQuery.sizeOf(context).width,
              )
          && BusinessAccess.plugin('leave') ? EnhancementsPageView.leave
          : EnhancementsPageView.menu;
      _noticesCalendarOpen = false;
      _pendingNoticeFromCalendar = fromCalendar;
      if (destination == WorkbenchDestination.physics) {
        _physicsOpenRevision++;
      }
      _showPhysics = destination == WorkbenchDestination.physics;
      _physicsCatalogOpen = false;
      _showPhysicsCalculator = false;
      // The exposed calculator remains the right-hand business until a new
      // destination replaces it or root navigation clears the presentation.
      if (_desktopShell) _physicsCalculatorId = null;
    });
    if (Platform.isAndroid && BusinessAccess.destination(destination.name) &&
        (_showMobileApplications || _showCampusApplications || _showSmartWork)) {
      _prepareWorkbenchBrowser();
    }
  }

  void _prepareWorkbenchBrowser() {
    if (!Platform.isAndroid) return;
    // Only the process-wide provider is shared. The destination owns its session.
    unawaited(SchedulerBinding.instance.scheduleTask<void>(() {
      if (!mounted || _selected != AppTab.workbench || _showWebPage ||
          _settings.offlineMode || _runtime.activeAccount == null ||
          _runtime.isDemoAccount || !BusinessAccess.browser) return;
      unawaited(AuthenticatedWebPage.prepareAndroidProvider(reserveView: true));
    }, Priority.idle));
  }

  void _openNoticeFromCalendar(String noticeId) {
    if (!BusinessAccess.notices) return;
    final id = noticeId.trim();
    if (id.isEmpty) return;
    _pendingNoticeId = id;
    _openWorkbenchDestinationImpl(
      WorkbenchDestination.noticesAndCalendar,
      fromCalendar: true,
    );
  }

  void _returnToCalendarFromNotice() {
    if (kDebugMode && Platform.isIOS)
      debugPrint('IOS_NAV notice-return selected=${_selected.name}');
    _setState(() {
      _showNoticesCalendar = false;
      _pendingNoticeId = null;
      _pendingNoticeFromCalendar = false;
      _selected = AppTab.calendar;
    });
    if (_settings.showNoticePreview) unawaited(_loadNoticePreview());
  }

  void _clearNoticePreview() {
    _resetNoticePreview();
    if (mounted) _setState(() {});
  }

  void _resetNoticePreview() {
    _noticePreviewRevision++;
    _noticePreviewOwner = null;
    _noticePreviewRefreshTimer?.cancel();
    _noticePreview = null;
    _noticePreviewLoading = false;
    _noticePreviewError = null;
  }

  void _openPhysicsCalculatorImpl(PhysicsCalculatorDefinition calculator) {
    if (!BusinessAccess.physics || !calculator.implemented) return;
    _setState(() {
      _physicsCalculatorId = calculator.id;
      _showPhysicsCalculator = true;
      _showPhysics = true;
      _physicsCatalogOpen = true;
    });
  }

  void _openWorkbenchSearchImpl() {
    _setState(() {
      _desktopDetailOpen = true;
      _selected = AppTab.workbench;
      _showWorkbenchSearch = true;
    });
  }

  void _closeWorkbenchSearchImpl() {
    _setState(() => _showWorkbenchSearch = false);
  }

  Future<void> _openWorkbenchSearchEntryImpl(WorkbenchSearchEntry entry) async {
    if (!BusinessAccess.entry(entry)) return;
    if (!_runtime.recovery.manualRequest) {
      return _runtime.recovery.runManualRequest(() => _openWorkbenchSearchEntryImpl(entry));
    }
    switch (entry.kind) {
      case WorkbenchSearchKind.root:
        final root = entry.root;
        if (root == null) return;
        _openWorkbenchDestinationImpl(switch (root) {
          WorkbenchSearchRoot.smartWork => WorkbenchDestination.smartWork,
          WorkbenchSearchRoot.physics => WorkbenchDestination.physics,
          WorkbenchSearchRoot.enhancements => WorkbenchDestination.enhancements,
          WorkbenchSearchRoot.noticesAndCalendar =>
            WorkbenchDestination.noticesAndCalendar,
        });
        return;
      case WorkbenchSearchKind.smartWorkUrl:
        final url = Uri.tryParse(entry.url);
        if (url == null) return;
        await _openSmartWorkUrlImpl(url, title: entry.title);
        return;
      case WorkbenchSearchKind.smartWorkPersonal:
        final target = entry.personalTarget;
        if (target == null) return;
        _setState(() {
          _desktopDetailOpen = true;
          _selected = AppTab.workbench;
          _showWorkbenchSearch = false;
          _showSmartWork = true;
          _showMobileApplications = false;
          _showCampusApplications = false;
          _showEnhancements = false;
          _showNoticesCalendar = false;
          _showMobileMessages = false;
          _showAccountManager = false;
          _smartWorkGenericTarget = null;
          _smartWorkPage = switch (target) {
            WorkbenchSearchPersonalTarget.studentStatus =>
              SmartWorkPageView.profile,
            WorkbenchSearchPersonalTarget.family => SmartWorkPageView.family,
            WorkbenchSearchPersonalTarget.dormitory =>
              SmartWorkPageView.dormitory,
            WorkbenchSearchPersonalTarget.changes => SmartWorkPageView.changes,
            WorkbenchSearchPersonalTarget.sport => SmartWorkPageView.sport,
            WorkbenchSearchPersonalTarget.scholarships =>
              SmartWorkPageView.scholarships,
            WorkbenchSearchPersonalTarget.evaluation =>
              SmartWorkPageView.evaluation,
          };
        });
        return;
      case WorkbenchSearchKind.smartWorkGeneric:
        if (entry.title.trim().isEmpty) return;
        _setState(() {
          _desktopDetailOpen = true;
          _selected = AppTab.workbench;
          _showWorkbenchSearch = false;
          _showSmartWork = true;
          _showMobileApplications = false;
          _showCampusApplications = false;
          _showEnhancements = false;
          _showNoticesCalendar = false;
          _showMobileMessages = false;
          _showAccountManager = false;
          _smartWorkPage = SmartWorkPageView.generic;
          _smartWorkGenericTarget = SmartWorkGenericTarget(
            name: entry.title,
            url: entry.url,
          );
        });
        return;
      case WorkbenchSearchKind.mobileApplication:
        final application = entry.application;
        if (application == null) return;
        await _openMobileApplicationImpl(application);
        return;
      case WorkbenchSearchKind.enhancement:
        if (entry.title == '学习通网页版') {
          await _openOnlineLearningImpl();
          return;
        }
        if (entry.title == '快速辅导员评价') {
          await _openCounselorEvaluation();
          return;
        }
        if (entry.title == '快速学生互评') {
          await _openMutualEvaluationImpl();
          return;
        }
        _openWorkbenchDestinationImpl(WorkbenchDestination.enhancements);
        _setState(
          () => _enhancementPage = switch (entry.title) {
            '快速评教' => EnhancementsPageView.teachingEvaluation,
            '快速请假' => EnhancementsPageView.leave,
            '电费充值' => EnhancementsPageView.electricity,
            '校园网登录' => EnhancementsPageView.campusNetwork,
            _ => EnhancementsPageView.menu,
          },
        );
        return;
    }
  }

  void _onCalendarDateChangedImpl(DateTime date) {
    final next = DateUtils.dateOnly(date);
    if (DateUtils.isSameDay(next, _calendarDate)) return;
    _setState(() {
      _calendarDate = next;
      _discardDistantCalendarResults();
    });
    if (!_restoreFreshCalendar(next)) unawaited(_loadCalendarForDate(next));
  }

  void _retryCalendarImpl() {
    unawaited(() async {
      final target = _runtime.activeAccount?.studentId;
      if (target == null) return;
      final current = _currentCalendarResult;
      final sessionExpired =
          current?.code == 'NO_SESSION' || current?.code == 'SESSION_EXPIRED';
      if (sessionExpired &&
          _settings.calendarSource == CalendarSource.student) {
        final account = _runtime.activeAccount;
        if (account?.authMode == AuthMode.jwxt) {
          final restored = await showDialog<bool>(
            context: _workspaceDialogContext,
            useRootNavigator: false,
            builder: (_) => JwxtRecoveryDialog(
              client: _runtime.authentication.jwxt,
              studentId: account!.studentId,
            ),
          );
          if (restored != true) return;
        } else if (!await _reloginExpiredSession(manual: true)) {
          _showDataSyncMessage('主系统登录尚未恢复，请稍后重试');
          return;
        }
      }
      if (!mounted || _runtime.activeAccount?.studentId != target) return;
      _runtime.recovery.reset(
        target,
        _settings.calendarSource == CalendarSource.student ? 'jwxt' : 'wechat',
      );
      _runtime.invalidateTeachingWeek();
      _todayWechatWeekKey = null;
      _todayWechatWeekValue = null;
      await _loadCalendarForDate(_calendarDate, force: true);
    }());
  }

  void _setCalendarFetchedAt(String key, DateTime? fetchedAt, int revision) {
    if (fetchedAt == null || _settings.calendarCacheMinutes <= 0) {
      _calendarFetchedAt.remove(key);
    } else {
      _calendarFetchedAt[key] = (at: fetchedAt, revision: revision);
    }
  }

  Future<void> _showCachedCalendarForDateImpl({bool silent = false}) async {
    final account = _runtime.activeAccount;
    if (account == null) return;
    CalendarResultCache.configureFreshness(account.studentId, _settings.calendarCacheMinutes);
    final authentication = _authenticationRevision;
    final freshness = CalendarResultCache.freshnessRevision(account.studentId);
    final persistent = _settings.calendarCachePersistent;
    final date = DateUtils.dateOnly(_calendarDate);
    final key = _calendarCacheKey(account.studentId, date);
    final scope = _calendarScope(account.studentId);
    if (silent && (_calendarRequestTokens.containsKey(key) ||
        _calendarResults.containsKey(key))) return;
    final saved = await CalendarResultCache(
      days: _settings.calendarCacheDays,
      persistent: _settings.calendarCachePersistent,
    ).readEntry(scope, _formatCalendarDate(date));
    if (!mounted || authentication != _authenticationRevision ||
        key != _currentCalendarCacheKey ||
        persistent != _settings.calendarCachePersistent ||
        freshness != CalendarResultCache.freshnessRevision(account.studentId)) {
      return;
    }
    if (silent &&
        (_calendarRequestTokens.containsKey(key) ||
            _calendarResults.containsKey(key))) {
      return;
    }
    if (saved == null || !CalendarCacheWindow.contains(date, days: _settings.calendarCacheDays)) {
      if (silent) return;
      showEcjtuFeedback(context, '当前日期暂无缓存数据');
      return;
    }
    _calendarRequestRevision++;
    _calendarRequestTokens.remove(key);
    _setState(() {
      _calendarPreview = null;
      _calendarResults[key] = silent
          ? saved.result
          : saved.result.copyWith(code: 'CACHED_MANUAL');
      _setCalendarFetchedAt(key, saved.fetchedAt, freshness);
    });
  }

  Future<CalendarReadResult?> _loadCalendarForDateImpl(
    DateTime date, {
    bool force = false,
  }) async {
    final account = _runtime.activeAccount;
    if (account == null || !BusinessAccess.home) return null;
    _discardDistantCalendarResults();
    final settings = _settings;
    final authentication = _authenticationRevision;
    final freshness = CalendarResultCache.freshnessRevision(account.studentId);
    final reusable = settings.calendarCacheMinutes > 0;
    final source = settings.calendarSource;
    final normalizedDate = DateUtils.dateOnly(date);
    final day = _formatCalendarDate(normalizedDate);
    final key = _calendarCacheKey(account.studentId, normalizedDate);
    final cacheScope = _calendarScope(account.studentId);
    final cache = CalendarResultCache(
      days: settings.calendarCacheDays,
      persistent: settings.calendarCachePersistent,
    );
    bool inside() => CalendarCacheWindow.contains(
      normalizedDate,
      days: _settings.calendarCacheDays,
    );
    final cacheAllowed = inside();
    final replace = BusinessAccess.allows(RemoteFeature.customCalendar) && settings.customCalendarEnabled &&
        settings.customCalendarMode == CustomCalendarMode.replace &&
        !_runtime.isDemoAccount;
    if (_calendarPreview?.$1 == key && !force) _calendarPreview = null;
    CalendarReadResult? cached = cacheAllowed ? _calendarResults[key] : null;
    if (cached?.isSuccess != true) cached = null;
    bool fresh() {
      final stamp = _calendarFetchedAt[key];
      if (!reusable || stamp == null || stamp.revision != freshness ||
          !cacheAllowed || !inside()) return false;
      final age = DateTime.now().difference(stamp.at);
      return !age.isNegative && age < Duration(minutes: settings.calendarCacheMinutes);
    }
    if (!force && cached != null && fresh()) return cached;
    final token = ++_calendarRequestRevision;
    _calendarRequestTokens[key] = token;
    bool current() => mounted &&
        authentication == _authenticationRevision &&
        freshness == CalendarResultCache.freshnessRevision(account.studentId) &&
        _calendarRequestTokens[key] == token &&
        _runtime.activeAccount?.studentId == account.studentId &&
        _runtime.activeAccount?.authMode == account.authMode &&
        _calendarCacheKey(account.studentId, normalizedDate) == key &&
        reusable == (_settings.calendarCacheMinutes > 0) &&
        settings.calendarCachePersistent == _settings.calendarCachePersistent &&
        settings.offlineMode == _settings.offlineMode;
    bool visible() => key == _currentCalendarCacheKey &&
        _selected == AppTab.calendar && !_showMobileMessages;
    void display(CalendarReadResult value) {
      if (_calendarPreview?.$1 == key) _calendarPreview = null;
      if (cacheAllowed && inside() && (value.code != 'PARTIAL_CALENDAR' || value.reusableFor(day))) {
        _calendarResults[key] = value;
      } else if (visible()) {
        _calendarPreview = (key, value);
      }
    }

    try {
      if (cacheAllowed && cached == null) {
        final saved = await cache.readEntry(cacheScope, day);
        if (!current()) return null;
        _setCalendarFetchedAt(key, reusable ? saved?.fetchedAt : null, freshness);
        if (saved != null && inside()) {
          cached = saved.result;
        }
      }
      if (!inside()) cached = null;
      final freshWindow = fresh();
      if (!force && freshWindow && cached != null) {
        display(cached);
        return cached;
      }
      if (settings.offlineMode) {
        final result = cached?.copyWith(code: 'CACHED_OFFLINE') ??
            CalendarReadResult(
              date: day,
              weekday: normalizedDate.weekday,
              code: 'OFFLINE',
              error: '当前处于离线模式',
            );
        display(result);
        return result;
      }
      if (cached == null && visible()) _setState(() {});
      if (cached != null && _calendarResults[key] == null) {
        display(cached);
        if (visible()) _setState(() {});
      }

      var academicState = await _runtime.readCalendarAcademicState(
        account.studentId,
      );
      if (!current()) return null;

      late CalendarReadResult result;
      try {
        const attempts = 3;
        result = CalendarReadResult(
          date: _formatCalendarDate(normalizedDate),
          weekday: normalizedDate.weekday,
          code: 'NETWORK_ERROR',
          error: '教务日历暂时无法读取，请稍后重试',
        );
        for (var attempt = 1; attempt <= attempts; attempt++) {
          if (!current()) return null;
          if (source == CalendarSource.wechat) {
            result = await _runtime.loadWechatCalendar(
              normalizedDate,
              force: force || !freshWindow,
            );
          } else {
            if (!replace && !_runtime.jwxtSessionAvailable) {
              await _reloginExpiredSession();
              if (!current()) return null;
            }
            result = await _runtime.loadStudentCalendar(
              normalizedDate,
              force: force || !freshWindow,
            );
            if (!replace && current() &&
                (result.sessionExpired || result.code == 'NO_SESSION') &&
                await _reloginExpiredSession()) {
              if (!current()) return null;
              result = await _runtime.loadStudentCalendar(
                normalizedDate,
                force: force || !freshWindow,
              );
            }
          }
          if (result.isSuccess ||
              const {
                'NO_CALENDAR',
                'NOT_ENROLLED',
                'NO_SESSION',
                'SESSION_EXPIRED',
              }.contains(result.code)) {
            break;
          }
          if (attempt < attempts) {
            await Future<void>.delayed(Duration(milliseconds: 250 * attempt));
          }
        }
      } catch (_) {
        result = CalendarReadResult(
          date: _formatCalendarDate(normalizedDate),
          weekday: normalizedDate.weekday,
          code: 'NETWORK_ERROR',
          error: '教务日历暂时无法读取，请稍后重试',
        );
      }
      if (!current()) return null;
      final complete = result.isSuccess && result.code == null && result.date == day;
      if (complete && result.source == CalendarResultSource.student) {
        academicState = await _runtime.readCalendarAcademicState(
          account.studentId,
        );
      }
      if (complete && result.source == CalendarResultSource.wechat) {
        final reportedTerm = result.term?.trim() ?? '';
        if (DateUtils.isSameDay(
              normalizedDate,
              DateUtils.dateOnly(DateTime.now()),
            ) &&
            RegExp(r'^20\d{2}\.[12]$').hasMatch(reportedTerm)) {
          academicState = await _runtime.saveCalendarAcademicTerm(
            account.studentId,
            reportedTerm,
          );
        }
      }
      if (complete && current() && cacheAllowed && inside() &&
          result.source == CalendarResultSource.wechat &&
          result.teachingWeek != null) {
        final term = CalendarContextResolver.academicTermForDate(
          normalizedDate,
        );
        final anchor = academicState.anchorFor(term, source: 'wechat');
        final expectedWeek = anchor?.teachingWeekFor(normalizedDate);
        if (anchor == null || expectedWeek != result.teachingWeek) {
          final calibrated = await _calibrateWechatCalendarAnchor(
            date: normalizedDate,
            current: result,
            state: academicState,
            force: force,
            isCurrent: current,
          );
          if (calibrated != null && current() && inside()) {
            academicState = await _runtime.saveCalendarAcademicAnchor(
              account.studentId,
              calibrated,
              setCurrentTerm: DateUtils.isSameDay(
                normalizedDate,
                DateUtils.dateOnly(DateTime.now()),
              ),
            );
            result = result.copyWith(
              term: calibrated.term,
              teachingWeek: calibrated.teachingWeek,
              weekday: calibrated.weekday,
              weekStart: calibrated.weekStart,
            );
          }
        }
      }
      if (!current()) return null;
      final retain = cacheAllowed && inside();
      _calendarAcademicState = academicState;
      if (!result.isSuccess && retain && cached != null) {
        result = cached.copyWith(code: 'CACHED_OFFLINE');
      }
      display(result);
      if (retain && result.reusableFor(day)) {
        final stamp = DateTime.now();
        _setCalendarFetchedAt(key, reusable ? stamp : null, freshness);
        if (complete && !replace) {
          unawaited(cache.write(
            cacheScope, result, savedAt: stamp, reusable: reusable,
          ).catchError((Object _) {}));
        }
      }
      while (_calendarResults.length > 60) {
        final oldest = _calendarResults.keys.firstWhere(
          (entry) => entry != key && entry != _currentCalendarCacheKey,
        );
        _calendarResults.remove(oldest);
        _calendarFetchedAt.remove(oldest);
      }
      return result;
    } catch (_) {
      if (!current()) return null;
      final result = (cacheAllowed && inside() ? cached : null)?.copyWith(code: 'CACHED_OFFLINE') ??
          CalendarReadResult(
            date: day,
            weekday: normalizedDate.weekday,
            code: 'NETWORK_ERROR',
            error: '日历暂时无法读取',
          );
      display(result);
      return result;
    } finally {
      // A superseded request must never clear the newer request's loading state.
      if (_calendarRequestTokens[key] == token) {
        _calendarRequestTokens.remove(key);
        if (mounted) _setState(() {});
      }
    }
  }

  Future<void> _loadTodayTeachingWeek({bool force = false}) async {
    final account = _runtime.activeAccount;
    if (account == null) return;
    if (!_settings.usesCustomCalendar &&
        _settings.calendarSource == CalendarSource.wechat &&
        account.calendarUrl.trim().isEmpty)
      return;
    final today = DateUtils.dateOnly(DateTime.now());
    if (!force &&
        _runtime.teachingWeeks.weekFor(account.studentId, today) != null) {
      return;
    }
    await _loadCalendarForDate(today, force: force);
  }

  Future<CalendarAcademicAnchor?> _calibrateWechatCalendarAnchor({
    required DateTime date,
    required CalendarReadResult current,
    required CalendarAcademicState state,
    required bool force,
    required bool Function() isCurrent,
  }) async {
    final currentWeek = current.teachingWeek;
    if (currentWeek == null || currentWeek < 1 || currentWeek > 30) {
      return null;
    }
    int? transitionOffset;
    int? sundayOffset;
    int? previousWeek;
    for (var offset = 1; offset <= 6; offset++) {
      if (!isCurrent()) return null;
      final previousDate = date.subtract(Duration(days: offset));
      CalendarReadResult previous;
      try {
        previous = await _runtime.loadWechatCalendar(previousDate, force: force);
      } catch (_) {
        break;
      }
      if (!previous.isSuccess || previous.code != null || previous.teachingWeek == null) break;
      if (previous.teachingWeek != currentWeek) {
        transitionOffset = offset;
        previousWeek = previous.teachingWeek;
        break;
      }
      if (previous.weekday == 7) {
        sundayOffset = offset;
        break;
      }
    }
    final currentWeekday = (current.weekday ?? date.weekday)
        .clamp(1, 7)
        .toInt();
    final weekDay = transitionOffset ?? sundayOffset ?? currentWeekday;
    var term = CalendarContextResolver.academicTermForDate(date);
    final semesterBoundary =
        previousWeek != null && (previousWeek - currentWeek).abs() > 1;
    if ((current.term ?? '').trim().isEmpty &&
        semesterBoundary &&
        currentWeek == 1 &&
        previousWeek >= 10 &&
        state.currentTerm == term) {
      term = _nextAcademicTerm(term) ?? term;
    }
    final weekStart = date.subtract(Duration(days: weekDay - 1));
    return CalendarAcademicAnchor(
      term: term,
      teachingWeek: currentWeek,
      weekStart: _formatCalendarDate(weekStart),
      weekday: weekDay,
      source: CalendarResultSource.wechat.name,
      updatedAt: DateTime.now(),
    );
  }

  String? _nextAcademicTerm(String term) {
    final match = RegExp(r'^(20\d{2})\.([12])$').firstMatch(term.trim());
    if (match == null) return null;
    return match.group(2) == '1'
        ? '${match.group(1)}.2'
        : '${int.parse(match.group(1)!) + 1}.1';
  }
}
