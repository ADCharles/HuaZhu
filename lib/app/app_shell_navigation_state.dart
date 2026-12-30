part of 'app_shell.dart';

extension _AppShellNavigationState on _AppShellState {
  void _scheduleNavigationPersistence() {
    if (_navigationPersistenceScheduled) return;
    _navigationPersistenceScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigationPersistenceScheduled = false;
      if (mounted) _persistNavigationState();
    });
  }

  AppNavigationState _navigationSnapshot() {
    var root = _selected.name;
    var surface = 'workbench';
    if (_showAccountManager) {
      root = AppTab.settings.name;
      surface = 'account-manager';
    } else if (_selected == AppTab.workbench) {
      if (_showWorkbenchSearch) {
        surface = 'workbench-search';
      } else if (_showSmartWork) {
        surface = 'smart-work';
      } else if (_showPhysicsCalculator) {
        surface = 'physics-calculator';
      } else if (_showPhysics) {
        surface = 'physics';
      } else if (_showEnhancements) {
        surface = 'enhancements';
      } else if (_showMobileApplications) {
        surface = 'mobile-applications';
      } else if (_showCampusApplications) {
        surface = 'campus-applications';
      } else if (_showNoticesCalendar) {
        surface = 'notices-calendar';
      } else if (_showMobileMessages) {
        surface = 'mobile-messages';
      }
    }
    return AppNavigationState(
      root: root,
      academicPage: _academicPage.name,
      arrangementSection: _arrangementSection.name,
      surface: surface,
      physicsCatalogOpen: _physicsCatalogOpen,
      physicsCalculatorId: _physicsCalculatorId,
      smartWorkPage: _smartWorkPage.name,
      enhancementPage: _enhancementPage.name,
      noticesCalendarOpen: _noticesCalendarOpen,
    );
  }

  void _persistNavigationState() {
    final studentId = _runtime.activeAccount?.studentId.trim() ?? '';
    if (studentId.isEmpty) return;
    final state = _navigationSnapshot();
    _navigationWrite = _navigationWrite
        .then((_) => _navigationStateStorage.write(studentId, state))
        .catchError((_) {});
  }

  void _clearNavigationState(String studentId) {
    final target = studentId.trim();
    if (target.isEmpty) return;
    _navigationWrite = _navigationWrite
        .then((_) => _navigationStateStorage.clear(target))
        .catchError((_) {});
  }

  void _applySavedNavigation(AppNavigationState? saved) {
    if (saved == null) return;
    final root = _appTabFromName(saved.root);
    final surface = saved.surface;
    if (root == AppTab.workbench &&
        _runtime.activeAccount?.authMode == AuthMode.jwxt) {
      _resetApplicationView();
      _persistNavigationState();
      return;
    }
    _resetApplicationView();
    _selected = root;
    _academicPage = _academicPageFromName(saved.academicPage);
    _arrangementSection = _arrangementSectionFromName(saved.arrangementSection);
    _physicsCatalogOpen = saved.physicsCatalogOpen;
    _physicsCalculatorId = _validPhysicsCalculatorId(saved.physicsCalculatorId);
    _smartWorkPage = _smartWorkPageFromName(saved.smartWorkPage);
    _enhancementPage = _enhancementPageFromName(saved.enhancementPage);
    _noticesCalendarOpen = saved.noticesCalendarOpen;
    if (root == AppTab.workbench) {
      _showWorkbenchSearch = surface == 'workbench-search';
      _showSmartWork = surface == 'smart-work';
      _showPhysics = surface == 'physics' || surface == 'physics-calculator';
      _showPhysicsCalculator =
          surface == 'physics-calculator' && _physicsCalculatorId != null;
      _showEnhancements = surface == 'enhancements';
      _showMobileApplications = surface == 'mobile-applications';
      _showCampusApplications = surface == 'campus-applications';
      _showNoticesCalendar = surface == 'notices-calendar';
      _showMobileMessages = surface == 'mobile-messages';
    }
    _showAccountManager =
        root == AppTab.settings && surface == 'account-manager';
    _reconcileWorkbenchAccess();
  }

  void _reconcileWorkbenchAccess() {
    if (!BusinessAccess.info) _smartWorkGenericTarget = null;
    if (!BusinessAccess.physics) {
      _showPhysicsCalculator = _physicsCatalogOpen = false;
      _physicsCalculatorId = null;
    }
    if (!BusinessAccess.notices) _pendingNoticeId = null;
    if (!BusinessAccess.home) _mobileDetailTabs.remove(AppTab.calendar);
    if (!BusinessAccess.messages || !BusinessAccess.chat) _conversationHeader = null;
    if (_selected == AppTab.workbench && !_workbenchSubpageOpen) _desktopDetailOpen = false;
  }

  Future<void> _restoreNavigationState(String studentId) async {
    final saved = await _navigationStateStorage.read(studentId);
    if (!mounted || _runtime.activeAccount?.studentId != studentId) return;
    if (saved == null) return;
    _setState(() => _applySavedNavigation(saved));
  }

  void _onArrangementSectionChanged(ArrangementSection value) {
    _setState(() => _arrangementSection = value);
    _ensureAcademicPageData();
    _persistNavigationState();
  }

  void _openCalendarSettingsFromCredit() {
    if (!_desktopShell) {
      _calendarSettingsFocusRevision++;
      _settingsDrawer(initial: SettingsSection.calendar).whenComplete(() {
        _calendarSettingsFocusRevision = 0;
      });
      return;
    }
    _setState(() {
      _calendarSettingsFocusRevision++;
      _selected = AppTab.settings;
      _showMobileApplications = false;
      _showCampusApplications = false;
      _showSmartWork = false;
      _showEnhancements = false;
      _showNoticesCalendar = false;
      _showMobileMessages = false;
      _showAccountManager = false;
      _showPhysics = false;
      _showPhysicsCalculator = false;
      _physicsCalculatorId = null;
      _physicsCatalogOpen = false;
      _noticesCalendarOpen = false;
      _showWorkbenchSearch = false;
    });
    widget.onSettingsChanged(_settings);
  }

  void _onSmartWorkNavigationChanged(SmartWorkPageView value) {
    if (!BusinessAccess.smartView(value.name)) return;
    _setState(() {
      _dismissMobilePaneForNavigation();
      _smartWorkPage = value;
    });
    _persistNavigationState();
  }

  void _onEnhancementNavigationChanged(EnhancementsPageView value) {
    if (!BusinessAccess.plugin(value.name)) return;
    _setState(() {
      _dismissMobilePaneForNavigation();
      _enhancementPage = value;
    });
    _persistNavigationState();
  }

  void _onPhysicsNavigationChanged(bool catalogOpen) {
    _setState(() {
      _dismissMobilePaneForNavigation();
      _physicsCatalogOpen = catalogOpen;
      if (!_desktopShell) _showPhysicsCalculator = false;
    });
    _persistNavigationState();
  }

  void _onNoticesCalendarNavigationChanged(bool calendarOpen) {
    if (!(calendarOpen ? BusinessAccess.calendar : BusinessAccess.notices)) return;
    _setState(() {
      _dismissMobilePaneForNavigation();
      _noticesCalendarOpen = calendarOpen;
    });
    _persistNavigationState();
  }

  AppTab _appTabFromName(String value) => AppTab.values.firstWhere(
    (item) => item.name == value,
    orElse: () => AppTab.calendar,
  );

  AcademicPage _academicPageFromName(String value) =>
      AcademicPage.values.firstWhere(
        (item) => item.name == value,
        orElse: () => AcademicPage.arrangement,
      );

  ArrangementSection _arrangementSectionFromName(String value) =>
      ArrangementSection.values.firstWhere(
        (item) => item.name == value,
        orElse: () => ArrangementSection.courses,
      );

  SmartWorkPageView _smartWorkPageFromName(String value) =>
      SmartWorkPageView.values.firstWhere(
        (item) => item.name == value,
        orElse: () => SmartWorkPageView.module,
      );

  EnhancementsPageView _enhancementPageFromName(String value) =>
      EnhancementsPageView.values.firstWhere(
        (item) => item.name == value,
        orElse: () => EnhancementsPageView.menu,
      );

  String? _validPhysicsCalculatorId(String? value) {
    final target = value?.trim() ?? '';
    if (target.isEmpty) return null;
    return PhysicsCatalog.calculators.any((item) => item.id == target)
        ? target
        : null;
  }
}
