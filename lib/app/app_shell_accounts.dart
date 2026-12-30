part of 'app_shell.dart';

extension _AppShellAccounts on _AppShellState {
  Future<ui.Image?> _captureAccountBackdrop() async {
    if (!Platform.isIOS || !mounted) return null;
    final box = _accountBackdropKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    final image = await IosPlatform.captureSurface(rect);
    if (!mounted) {
      image?.dispose();
      return null;
    }
    return image;
  }

  void _clearAccountBackdrop() {
    final previous = _accountManagerBackdrop;
    _accountManagerBackdrop = null;
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  Future<void> _openAccountManagerImpl({
    bool add = false,
    String? drawerOwner,
    BuildContext? settingsSheet,
    bool Function()? stillSelected,
  }) async {
    if (_openingAccountManager || _settingsManager != null ||
        (add && !_settings.experimentalMultiAccount))
      return;
    _openingAccountManager = true;
    final account = _runtime.activeAccount;
    final origin = (_selected, _mobileNavigationEpoch);
    // The independent native capture and Keychain read must not queue up.
    final backdropRequest = drawerOwner == null && settingsSheet == null
        ? _captureAccountBackdrop()
        : null;
    String? status;
    try {
      if (!add && !_settings.experimentalMultiAccount && account != null) {
        status = await _runtime.accountPasswordStatus(account.studentId);
      }
    } catch (_) {
      status = '暂时无法读取本机密码保存状态';
    }
    ui.Image? backdrop;
    try {
      backdrop = await backdropRequest;
    } finally {
      _openingAccountManager = false;
    }
    if (!mounted ||
        account?.studentId != _runtime.activeAccount?.studentId ||
        (drawerOwner != null && _profileRoute?.isCurrent != true) ||
        (settingsSheet != null &&
            (account == null || !settingsSheet.mounted ||
             ModalRoute.of(settingsSheet)?.isCurrent != true ||
             stillSelected?.call() == false)) ||
        origin != (_selected, _mobileNavigationEpoch)) {
      backdrop?.dispose();
      return;
    }
    if (settingsSheet != null) {
      final sheet = ModalRoute.of(settingsSheet)!;
      final dialog = DialogRoute<void>(
        context: settingsSheet,
        useSafeArea: false,
        barrierColor: AccountManagerPage.barrierColor(settingsSheet),
        barrierDismissible: false,
        builder: (_) => ValueListenableBuilder<int>(
          valueListenable: _accountOverlayRevision,
          builder: (_, _, _) => LocalBackdropScope(child: _buildAccountManagerOverlay()),
        ),
      );
      _settingsManager = (dialog: dialog, sheet: sheet);
    }
    void configureManager() {
      _clearAccountBackdrop();
      _accountManagerBackdrop = backdrop;
      _accountManagerPasswordStatus = status;
      _accountManagerStartEditor =
          add || (!_settings.experimentalMultiAccount && account != null);
      _accountManagerStartExisting = !add && _accountManagerStartEditor;
      _accountManagerCaptchaOnly = false;
      _accountOverlayOwner = settingsSheet == null ? drawerOwner : account!.studentId;
      if (_accountOverlayOwner != null) {
        _showAccountManager = true;
        return;
      }
      _selected = AppTab.settings;
      _showWorkbenchSearch = false;
      _showMobileApplications = false;
      _showCampusApplications = false;
      _showSmartWork = false;
      _showEnhancements = false;
      _showNoticesCalendar = false;
      _showMobileMessages = false;
      _showPhysics = false;
      _showPhysicsCalculator = false;
      _physicsCalculatorId = null;
      _showAccountManager = true;
    }

    final settings = _settingsManager;
    if (settings == null) {
      _setState(configureManager);
      return;
    }
    // The settings navigator owns both the overlay and its back gesture.
    // Replacing the workspace here would invalidate the underlying sheet.
    configureManager();
    try {
      await settings.sheet.navigator!.push(settings.dialog);
      await settings.dialog.completed;
    } finally {
      if (mounted && _settingsManager?.dialog == settings.dialog) {
        _settingsManager = null;
        _accountOverlayOwner = null;
        _hideAccountManager();
      }
    }
  }

  Future<void> _releaseAccountBrowser() {
    _cefLearningTab = null;
    _cefBrowserStartup = null;
    _cefApplicationPages.clear();
    _aiIntegration?.bridge.resetExam();
    _cefPlaywrightControllers.clear();
    _cefPlaywrightTabs = const [];
    return WindowsWebPane.releaseDevelopmentBrowser();
  }

  Future<void> _switchAccountFromManagerImpl(String studentId) async {
    final revision = ++_authenticationRevision;
    if (_usesCefBrowser) {
      await _releaseAccountBrowser();
      if (!mounted || revision != _authenticationRevision) return;
    }
    final windows = _detachedWebBrowsers
        .where((browser) => browser.isOpened() && browser.isOpen)
        .map((browser) => browser.whenExited)
        .toList();
    _setState(_resetApplicationView);
    await Future.wait<void>([
      for (final closed in windows) closed.timeout(
        const Duration(seconds: 2),
        onTimeout: () {},
      ),
      if (_nativeBrowserHost != null) _nativeBrowserHost!.closeAll(),
    ]);
    if (!mounted || revision != _authenticationRevision) return;
    await WebViewRuntime.selectHistoryProfile(null);
    if (!mounted || revision != _authenticationRevision) return;
    _clearStartupTaskState(_runtime.activeAccount?.studentId);
    try {
      final identity = await _runtime.switchAccount(studentId);
      if (!mounted || revision != _authenticationRevision) return;
      if (_usesCefBrowser) {
        await WindowsWebPane.claimDevelopmentBrowser(_developmentBrowserProfile());
        if (!mounted || revision != _authenticationRevision) return;
      }
      await _loadSettingsForAccount(identity.studentId);
      final accounts = await _runtime.readAccounts();
      final calendarAcademicState = await _runtime.readCalendarAcademicState(
        identity.studentId,
      );
      if (!mounted || revision != _authenticationRevision) return;
      _setState(() {
        _clearCalendarCacheForStudent(identity.studentId);
        _calendarNotes = const <String, String>{};
        _resetAcademicState();
        _calendarAcademicState = calendarAcademicState;
        _resetApplicationView();
        _showAccountManager = false;
        _authStatus = AuthenticationStatus.authenticated;
        _preferredAccount = identity;
        _savedAccounts = accounts;
        _authMessage = '';
        _mobileMessages = const MobileMessagesResult();
      });
      await _restoreNavigationState(identity.studentId);
      if (!mounted || revision != _authenticationRevision) return;
      _setState(() {
        _showAccountManager = false;
        if (identity.authMode == AuthMode.jwxt &&
            _selected == AppTab.workbench) {
          _selected = AppTab.calendar;
        }
      });
      if (identity.authMode == AuthMode.mobile) {
        _startMobileMessagePolling();
      } else {
        _stopMobileMessagePolling();
      }
      await _restoreAcademicSnapshotForAccount(identity.studentId, revision);
      unawaited(_loadCalendarNotes(identity.studentId));
      if (_settings.showNoticePreview) {
        unawaited(_loadNoticePreview());
      }
      unawaited(_showCachedCalendarForDateImpl(silent: true));
      _scheduleStartupTask(identity);
    } catch (error) {
      if (!mounted || revision != _authenticationRevision) return;
      rethrow;
    }
  }

  Future<void> _deleteAccountFromManagerImpl(String studentId) async {
    final revision = ++_authenticationRevision;
    _clearStartupTaskState(studentId);
    final deletingActive = _runtime.activeAccount?.studentId == studentId;
    if (deletingActive) {
      if (_usesCefBrowser) {
        await _releaseAccountBrowser();
      }
      await _nativeBrowserHost?.closeAll();
    }
    try {
      final identity = await _runtime.removeAccount(studentId);
      if (!mounted) return;
      _clearAccountViews(studentId);
      if (deletingActive) {
        await _loadSettingsForAccount(identity?.studentId);
      }
      _clearNavigationState(studentId);
      final accounts = await _runtime.readAccounts();
      final calendarAcademicState = identity == null
          ? const CalendarAcademicState()
          : await _runtime.readCalendarAcademicState(identity.studentId);
      if (!mounted || revision != _authenticationRevision) return;
      if (identity == null) {
        _stopMobileMessagePolling();
        _setState(() {
          _resetApplicationView();
          _resetAcademicState();
          _calendarAcademicState = const CalendarAcademicState();
          _authStatus = AuthenticationStatus.needsLogin;
          _preferredAccount = null;
          _savedAccounts = const <AccountIdentity>[];
          _authMessage = '';
          _mobileMessages = const MobileMessagesResult();
        });
        return;
      }
      _setState(() {
        if (deletingActive) {
          _clearCalendarCacheForStudent(identity.studentId);
          _calendarNotes = const <String, String>{};
          _resetAcademicState();
          _calendarAcademicState = calendarAcademicState;
        }
        _authStatus = AuthenticationStatus.authenticated;
        _preferredAccount = identity;
        _savedAccounts = accounts;
        _authMessage = '';
        if (_accountOverlayOwner == null) _selected = AppTab.settings;
        _showAccountManager = true;
        _mobileMessages = const MobileMessagesResult();
      });
      if (identity.authMode == AuthMode.mobile) {
        _startMobileMessagePolling();
      } else {
        _stopMobileMessagePolling();
      }
      unawaited(_loadCalendarNotes(identity.studentId));
      if (_settings.showNoticePreview) {
        unawaited(_loadNoticePreview());
      }
      _scheduleStartupTask(identity);
    } catch (error) {
      if (!mounted || revision != _authenticationRevision) return;
      _showDataSyncMessage(_errorText(error));
    }
  }

  Future<void> _logoutAccountFromManagerImpl(String studentId) async {
    final revision = ++_authenticationRevision;
    if (_runtime.activeAccount?.studentId == studentId) {
      if (_usesCefBrowser) {
        await _releaseAccountBrowser();
      }
      await _nativeBrowserHost?.closeAll();
    }
    if (!mounted || revision != _authenticationRevision) return;
    _clearStartupTaskState(studentId);
    try {
      await _runtime.logoutAccount(studentId);
      await _loadSettingsForAccount(studentId);
      final accounts = await _runtime.readAccounts();
      if (!mounted || revision != _authenticationRevision) return;
      _stopMobileMessagePolling();
      _setState(() {
        _resetApplicationView();
        _resetAcademicState();
        _calendarAcademicState = const CalendarAcademicState();
        _calendarNotes = const <String, String>{};
        _authStatus = AuthenticationStatus.needsLogin;
        _preferredAccount = accounts.cast<AccountIdentity?>().firstWhere(
          (item) => item!.studentId == studentId,
          orElse: () => null,
        );
        _savedAccounts = accounts;
        _authMessage = '';
        _mobileMessages = const MobileMessagesResult();
      });
    } catch (error) {
      if (!mounted || revision != _authenticationRevision) return;
      _showDataSyncMessage(_errorText(error));
    }
  }

  Future<List<AccountRefreshSummary>>
  _refreshAllAccountsFromManagerImpl() async {
    final revision = ++_authenticationRevision;
    final keepAccountManager = _showAccountManager;
    final results = await _runtime.refreshAllAccounts();
    if (!mounted || revision != _authenticationRevision) return results;
    final accounts = await _runtime.readAccounts();
    final identity = _runtime.activeAccount;
    if (identity == null) {
      _stopMobileMessagePolling();
      _setState(() {
        _resetApplicationView();
        _resetAcademicState();
        _calendarAcademicState = const CalendarAcademicState();
        _calendarNotes = const <String, String>{};
        _authStatus = AuthenticationStatus.needsLogin;
        _preferredAccount = null;
        _savedAccounts = accounts;
        _authMessage = '';
        _mobileMessages = const MobileMessagesResult();
      });
      return results;
    }
    await _loadSettingsForAccount(identity.studentId);
    final calendarAcademicState = await _runtime.readCalendarAcademicState(
      identity.studentId,
    );
    if (!mounted || revision != _authenticationRevision) return results;
    _setState(() {
      _clearCalendarCacheForStudent(identity.studentId);
      _resetAcademicState();
      _calendarAcademicState = calendarAcademicState;
      _savedAccounts = accounts;
      _preferredAccount = identity;
      _authStatus = AuthenticationStatus.authenticated;
      _authMessage = '';
      _mobileMessages = const MobileMessagesResult();
      if (keepAccountManager) {
        if (_accountOverlayOwner == null) _selected = AppTab.settings;
        _showAccountManager = true;
      }
    });
    await _restoreNavigationState(identity.studentId);
    if (keepAccountManager && mounted && revision == _authenticationRevision) {
      _setState(() {
        if (_accountOverlayOwner == null) _selected = AppTab.settings;
        _showAccountManager = true;
      });
    }
    await _restoreAcademicSnapshotForAccount(identity.studentId, revision);
    unawaited(_loadCalendarNotes(identity.studentId));
    if (_settings.showNoticePreview) {
      unawaited(_loadNoticePreview());
    }
    if (identity.authMode == AuthMode.mobile) {
      _startMobileMessagePolling();
    } else {
      _stopMobileMessagePolling();
    }
    return results;
  }

  Future<void> _openAccountManager({bool add = false}) =>
      _openAccountManagerImpl(add: add);

  Future<void> _switchAccountFromManager(String studentId) {
    return _switchAccountFromManagerImpl(studentId);
  }

  Future<void> _deleteAccountFromManager(String studentId) {
    return _deleteAccountFromManagerImpl(studentId);
  }

  Future<List<AccountRefreshSummary>> _refreshAllAccountsFromManager() {
    return _refreshAllAccountsFromManagerImpl();
  }

  Future<void> _logoutAccountFromManager(String studentId) {
    return _logoutAccountFromManagerImpl(studentId);
  }
}
