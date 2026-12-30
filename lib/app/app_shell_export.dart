part of 'app_shell.dart';

extension _AppShellExport on _AppShellState {
  bool _blockOfflineNetworkAction() {
    if (!_settings.offlineMode) return false;
    if (AiNetworkScope.currentTicket != null) {
      throw const AiToolException('offline_mode', '离线模式下不能打开联网网页');
    }
    _showDataSyncMessage('已开启离线模式，当前只能查看本机已保存的数据。');
    return true;
  }

  Future<String?> _exportScoresImpl() async {
    if (_scoreSnapshot.records.isEmpty) return null;
    final rows = <List<String>>[
      [
        '学期',
        '课程代码',
        '课程名称',
        '课程性质',
        '考试性质',
        '学分',
        '平时成绩',
        '期末成绩',
        '最终成绩',
        '计入绩点',
      ],
      for (final record in _scoreSnapshot.records)
        [
          record.term,
          record.courseCode,
          record.courseName,
          record.courseType,
          record.examType,
          _csvNumberImpl(record.credit),
          record.examScore,
          record.retestScore.isNotEmpty ? record.retestScore : '',
          record.finalScore,
          record.isIncluded ? '是' : '否',
        ],
    ];
    return rows.map((row) => row.map(_csvFieldImpl).join(',')).join('\r\n');
  }

  String _csvFieldImpl(String value) => '"${value.replaceAll('"', '""')}"';

  String _csvNumberImpl(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';

  Future<void> _openSmartWorkUrlImpl(Uri url, {String? title}) async {
    if (_blockOfflineNetworkAction()) return;
    final studentId = _runtime.activeAccount?.studentId;
    if (studentId == null) return;
    try {
      final preparation = _runtime.prepareSmartWorkPage(
        url,
        title: title?.trim().isNotEmpty == true ? title!.trim() : '智慧学工',
      );
      final prepared = AiNetworkScope.currentTicket == null
          ? null
          : await preparation;
      if (!mounted || _runtime.activeAccount?.studentId != studentId) {
        throw const AiToolException('account_changed', '当前账户已变更');
      }
      await _showAiCheckedWebPageRequest(
        prepared ??
            WebPageRequest(
              url: url,
              title: title?.trim().isNotEmpty == true ? title!.trim() : '智慧学工',
              backTitle: '返回工作台',
              studentId: studentId,
              partition: SessionPartition.smartWork,
              enableSmartWorkRecovery: true,
            ),
        preparation: prepared == null ? preparation : null,
      );
    } catch (error) {
      if (AiNetworkScope.currentTicket != null) rethrow;
      _showDataSyncMessage(_errorText(error));
    }
  }

  /// 在内置浏览器打开校园网登录页，并用用户保存的校园网凭据自动填表。
  Future<void> _openCampusPortalImpl(Map<String, String> payload) async {
    final account = _runtime.authentication.activeAccount;
    try {
      // The page charges the native dispatch; this boundary shares its feature
      // reservation without counting the same dispatch as a second request.
      await _aiAttribution?.reserveNative('campus_network');
      if (!mounted) return;
      final request = WebPageRequest(
        url: Uri.http(CampusData.networkHost, '/'),
        title: '校园网登录',
        backTitle: '返回增强插件',
        studentId: account?.studentId ?? '',
        partition: SessionPartition.payment,
        campusPortalLogin: payload,
      );
      await _showAiCheckedWebPageRequest(request);
    } catch (error) {
      if (AiNetworkScope.currentTicket != null || AiNetworkScope.isLocalRead) {
        rethrow;
      }
      _showDataSyncMessage(_errorText(error));
    }
  }

  Future<void> _openSmartWorkCertificateImpl(Uri url) async {
    if (!BusinessAccess.info) return;
    final isAllowed =
        url.scheme == 'https' &&
        url.host.toLowerCase() == CampusData.studentHost &&
        url.path.startsWith('/upload/Award/');
    if (!isAllowed) return;
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      _showDataSyncMessage('证书打开失败');
    }
  }

  Future<void> _openSmartWorkLeaveImpl(QuickLeaveDraft draft) async {
    if (!BusinessAccess.plugin('leave')) {
      _showDataSyncMessage(RemoteFeatures.current.description(RemoteFeature.quickLeave));
      return;
    }
    if (_blockOfflineNetworkAction()) return;
    try {
      final request = await _runtime.prepareSmartWorkPage(
        EcjtuEndpoints.smartWorkLeave,
        title: '请假申请',
        formData: {
          'start': '${draft.startDate} ${draft.startTime}',
          'end': '${draft.endDate} ${draft.endTime}',
          'reason': draft.reason,
          'leaveType': draft.leaveType,
          'approval': draft.approval,
          'campusStatus': draft.campusStatus,
          'destination': draft.destination,
          'emergencyContact': draft.emergencyContact,
          'contact': draft.contact,
          'leaveCampusTime': draft.leaveCampusDate,
          'returnSchoolTime': draft.returnSchoolDate,
        },
      );
      await _showAiCheckedWebPageRequest(request);
    } catch (error) {
      if (AiNetworkScope.currentTicket != null) rethrow;
      _showDataSyncMessage(_errorText(error));
    }
  }

  Future<void> _openCounselorEvaluation() async {
    if (!BusinessAccess.plugin('快速辅导员评价')) {
      _showDataSyncMessage(RemoteFeatures.current.description(RemoteFeature.counselorEvaluation));
      return;
    }
    if (_blockOfflineNetworkAction()) return;
    final submit = await showEcjtuDialog<bool>(
      context: context,
      builder: (context) => EcjtuDialog(
        title: const Text('快速辅导员评价'),
        content: const Text('每道评分题选择 10 分。若有多位辅导员，请在列表中选择评价对象，再使用悬浮窗操作。'),
        actions: [
          EcjtuDialogAction(label: '取消', onPressed: () => Navigator.pop(context)),
          EcjtuDialogAction(label: '快速 100 分', onPressed: () => Navigator.pop(context, false)),
          EcjtuDialogAction(label: '快速 100 分并提交', onPressed: () => Navigator.pop(context, true)),
        ],
      ),
    );
    if (!mounted || submit == null) return;
    final revision = _authenticationRevision;
    try {
      final request = await _runtime.prepareSmartWorkPage(
        EcjtuEndpoints.smartWorkCounselorEvaluation,
        title: '辅导员评价',
        counselorEvaluation: (id: DateTime.now().microsecondsSinceEpoch.toString(), submit: submit),
        waitForMutualEvaluationState: true,
      );
      if (!mounted || revision != _authenticationRevision) return;
      await _showAiCheckedWebPageRequest(request);
    } catch (error) {
      if (mounted) _showDataSyncMessage(_errorText(error));
    }
  }

  Future<void> _openMutualEvaluationImpl() async {
    if (!BusinessAccess.plugin('快速学生互评')) {
      _showDataSyncMessage(RemoteFeatures.current.description(RemoteFeature.mutualEvaluation));
      return;
    }
    if (_blockOfflineNetworkAction()) return;
    try {
      final request = await _runtime.prepareSmartWorkPage(
        EcjtuEndpoints.smartWorkMutualEvaluation,
        enableMutualEvaluation: true,
        waitForMutualEvaluationState: true,
      );
      await _showAiCheckedWebPageRequest(request);
    } catch (error) {
      if (AiNetworkScope.currentTicket != null) rethrow;
      _showDataSyncMessage(_errorText(error));
    }
  }

  Future<void> _openCampusApplicationImpl(MobileApplication application) async {
    if (!BusinessAccess.campus) return;
    if (_blockOfflineNetworkAction()) return;
    try {
      final request = await _runtime.prepareCampusApplication(application);
      if (!mounted || _runtime.activeAccount?.studentId != request.studentId)
        return;
      if (CampusApplicationDirectory.isHallAttachment(request.url)) {
        final bytes = await _runtime.loadCampusAttachment(request);
        if (!mounted || _runtime.activeAccount?.studentId != request.studentId)
          return;
        final filePath = request.url.queryParameters['filePath'] ?? '';
        final extension =
            RegExp(
              r'\.[a-z0-9]{1,8}$',
              caseSensitive: false,
            ).stringMatch(filePath) ??
            '';
        final saved = await saveNativeDocument(bytes, '${request.title}$extension');
        if (mounted && saved != null && saved.isNotEmpty) {
          showEcjtuFeedback(context, '附件已下载');
        }
        return;
      }
      _rememberPersonal(PersonalLink('campus',application.id,application.name,source:application.source));
      await _showAiCheckedWebPageRequest(
        request,
        shortcut: _catalogShortcut(application, campus: true),
        retryPreparation: () async {
          if (_runtime.activeAccount?.studentId != request.studentId) {
            throw StateError('当前账户已变更');
          }
          return _runtime.prepareCampusApplication(application);
        },
      );
    } catch (error) {
      if (mounted) _showDataSyncMessage(_errorText(error));
    }
  }

  Future<void> _openMobileApplicationImpl(MobileApplication application) async {
    if (!BusinessAccess.mobile) return;
    if (_blockOfflineNetworkAction()) return;
    try {
      final account = _runtime.activeAccount;
      if (account == null) return;
      Future<WebPageRequest> prepare() async {
        if (_runtime.activeAccount?.studentId != account.studentId) {
          throw StateError('当前账户已变更');
        }
        return application.source == 'smart-work'
            ? _runtime.prepareSmartWorkPage(
                application.url,
                title: application.name,
                backTitle: '返回移动应用',
              )
            : _runtime.prepareMobileApplication(application);
      }

      final preparation = prepare();
      final prepared = AiNetworkScope.currentTicket == null
          ? null
          : await preparation;
      if (!mounted || _runtime.activeAccount?.studentId != account.studentId) {
        throw const AiToolException('account_changed', '当前账户已变更');
      }
      _rememberPersonal(PersonalLink('mobile',application.id,application.name,source:application.source));
      await _showAiCheckedWebPageRequest(
        prepared ??
            WebPageRequest(
              url: application.url,
              title: application.name,
              backTitle: '返回移动应用',
              preferMobileLayout: !{
                '选课系统1',
                '选课系统2',
                '教务系统',
              }.contains(application.name.replaceAll(RegExp(r'\s+'), '')),
              studentId: account.studentId,
              partition: application.source == 'smart-work'
                  ? SessionPartition.smartWork
                  : SessionPartition.mobilePortal,
              enableSmartWorkRecovery: application.source == 'smart-work',
            ),
        preparation: prepared == null ? preparation : null,
        retryPreparation: prepare,
        fallbackOnPreparationError: false,
        shortcut: _catalogShortcut(application, campus: false),
      );
    } catch (error) {
      if (AiNetworkScope.currentTicket != null) rethrow;
      _showDataSyncMessage(_errorText(error));
    }
  }

  Future<void> _openOnlineLearningImpl() async {
    if (!BusinessAccess.plugin('学习通网页版')) {
      _showDataSyncMessage(RemoteFeatures.current.description(RemoteFeature.onlineLearning));
      return;
    }
    final revision = _authenticationRevision;
    if (_openingLearningRevision == revision || _blockOfflineNetworkAction()) return;
    if (_usesCefBrowser) {
      _openingLearningRevision = revision;
      try {
        if (_cefLearningTab case (revision: final previousRevision, id: final id)
            when previousRevision == revision) {
          await _refreshCefPlaywrightTabs();
          if (!mounted || revision != _authenticationRevision) return;
          final previous = _cefPlaywrightTabs.where((tab) => tab.id == id).firstOrNull;
          final previousUrl = Uri.tryParse(previous?.url ?? '');
          final host = previousUrl?.host ?? '';
          if (host.endsWith('.chaoxing.com') &&
              host != CampusData.courseSsoHost &&
              !(host == CampusData.courseHost &&
                  previousUrl?.path == '/portal')) {
            await _presentCefPlaywrightTab(id);
            _recordBrowserShortcut(BrowserShortcut.learning);
            return;
          }
        }
        final data = await _openPreparingApplication(
          '学习通网页版',
          _runtime.prepareOnlineLearningPage(reuseStoredGrant: true),
          revision,
          checkNavigation: true,
        );
        _cefLearningTab = (revision: revision, id: data['id'] as String);
        _recordBrowserShortcut(BrowserShortcut.learning);
      } catch (error) {
        if (AiNetworkScope.currentTicket != null) rethrow;
        if (mounted) _showDataSyncMessage(_errorText(error));
      } finally {
        if (_openingLearningRevision == revision) _openingLearningRevision = null;
      }
      return;
    }
    final existing = _webPaneTabs
        .where(
          (tab) =>
              tab.request.openChaoxingLearningSpace &&
              tab.request.studentId == _runtime.activeAccount?.studentId &&
              tab.request.url == EcjtuEndpoints.chaoxingSsoEcjtu(),
        )
        .firstOrNull;
    if (existing != null) {
      _selectWebPaneTab(existing.id);
      _recordBrowserShortcut(BrowserShortcut.learning);
      return;
    }
    _openingLearningRevision = revision;
    try {
      final account = _runtime.activeAccount;
      if (account == null) return;
      await _showAiCheckedWebPageRequest(
        WebPageRequest(
          url: EcjtuEndpoints.chaoxingSsoEcjtu(),
          title: '学习通网页版',
          backTitle: '返回增强插件',
          studentId: account.studentId,
          partition: SessionPartition.cas,
          authorizationHosts: {EcjtuEndpoints.casOrigin.host},
          openChaoxingLearningSpace: true,
        ),
        preparation: _runtime.prepareOnlineLearningPage(),
        fallbackOnPreparationError: false,
      );
    } catch (error) {
      if (AiNetworkScope.currentTicket != null) rethrow;
      _showDataSyncMessage(_errorText(error));
    } finally {
      if (_openingLearningRevision == revision) _openingLearningRevision = null;
    }
  }

  Future<void> _openPhysicsOfficialImpl() async {
    if (!BusinessAccess.physics) return;
    if (_blockOfflineNetworkAction()) return;
    try {
      if (Platform.isIOS) {
        final account = _runtime.activeAccount;
        if (account == null) throw StateError('请先登录');
        await _showAiCheckedWebPageRequest(
          WebPageRequest(
            url: EcjtuEndpoints.physicsExperimentOfficial,
            title: '物理实验',
            backTitle: '返回工作台',
            studentId: account.studentId,
            partition: account.authMode == AuthMode.mobile
                ? SessionPartition.mobilePortal
                : account.authMode == AuthMode.cas
                ? SessionPartition.cas
                : SessionPartition.jwxt,
            enablePhysicalExperimentRecovery: true,
          ),
          preparation: _runtime.preparePhysicsOfficialPage(),
          fallbackOnPreparationError: false,
        );
      } else {
        final request = await _runtime.preparePhysicsOfficialPage();
        await _showAiCheckedWebPageRequest(request);
      }
    } catch (error) {
      _showDataSyncMessage(_errorText(error));
    }
  }

  Future<void> _prepareBrowserVisitAuthorization(
    WebPageRequest request, {
    bool force = false,
  }) async {
    final account = _runtime.activeAccount;
    if (account == null || account.studentId != request.studentId) {
      throw StateError('当前账户已变更');
    }
    if (account.authMode != AuthMode.jwxt) {
      if (account.authMode == AuthMode.cas) {
        await _runtime.webSessionBridge.captureCampusCas(account.studentId);
        if (_runtime.activeAccount?.studentId != account.studentId ||
            _runtime.activeAccount?.authMode != account.authMode) {
          throw StateError('当前账户已变更');
        }
      }
      await _runtime.recoverActiveJwxtSession(manual: true, force: force);
    } else if (!_runtime.jwxtSessionAvailable) {
      throw StateError('请先登录教务系统');
    }
    await _runtime.webSessionBridge.prepare(request);
    await _runtime.webSessionBridge.rememberVerifiedAcademicBrowserSession(request.studentId, account.authMode);
  }

  void _showWebPageRequest(
    WebPageRequest request, {
    bool visible = true,
    Future<WebPageRequest>? preparation,
    Future<WebPageRequest> Function()? retryPreparation,
    bool fallbackOnPreparationError = true,
    BrowserShortcut? shortcut,
    bool recordShortcut = true,
    bool focusAddressOnStart = false,
  }) {
    if (!mounted || _browserUnavailable()) return;
    if (visible && recordShortcut &&
        _runtime.activeAccount?.studentId == request.studentId) {
      final entry = shortcut ?? _shortcutForAppPage(request);
      if (entry != null) _recordBrowserShortcut(entry);
    }
    if (Platform.isAndroid || Platform.isIOS) {
      _appendWebPageRequest(
        request,
        visible: visible,
        preparation: preparation,
        retryPreparation: retryPreparation,
      );
      _setState(() {
        _showWebPage = visible;
        _webPaneOpening = false;
      });
      return;
    }
    if (_usesCefBrowser && visible &&
        _canOpenDevelopmentBrowserPage(request)) {
      unawaited(_openDevelopmentBrowserInPane(
        request,
        focusAddressOnStart,
        preparation: preparation,
        fallbackOnPreparationError: fallbackOnPreparationError,
      ));
      return;
    }
    if (fallbackOnPreparationError) {
      preparation = preparation?.catchError((Object error) => request);
    }
    _appendWebPageRequest(
      request,
      visible: visible,
      preparation: preparation,
      retryPreparation: retryPreparation,
      focusAddressOnStart: focusAddressOnStart,
    );
    if (visible) {
      unawaited(
        _showFirstWebPageRequest(
          request,
        ).then((_) => _prepareNextWebPaneStart()),
      );
    }
  }

  Future<void> _openNativeBrowser(WebPageRequest request) async {
    if (_browserUnavailable()) return;
    final host = _browserHost();
    try {
      await host.open(request);
    } catch (error) {
      if (mounted) _showDataSyncMessage(_errorText(error));
    }
  }

  NativeBrowserHost _browserHost() {
    return _nativeBrowserHost ??= NativeBrowserHost(
      sessions: _runtime.webSessionBridge,
      isDarkMode: () => _browserDarkMode,
      onError: (message) {
        if (mounted) _showDataSyncMessage(message);
      },
      onEvaluation: (state) {
        if (mounted && state == 'empty') _showDataSyncMessage('学生互评尚未开始');
      },
      recover: (original, current, fallbackAttempted) async {
        if (_runtime.activeAccount?.studentId != original.studentId)
          return null;
        Uri? target;
        if (original.enableMobileApplicationRecovery) {
          target = await _runtime.recoverMobileApplicationNavigation(
            current,
            Uri.parse(original.initialUrl),
            fallbackAttempted: fallbackAttempted,
            portalOwner: original.portalRecoveryOwner,
          );
        } else if (original.enablePhysicalExperimentRecovery) {
          target = await _runtime.recoverPhysicsNavigation(current);
        } else if (original.enableSmartWorkRecovery) {
          if (fallbackAttempted) return null;
          target = await _runtime.recoverSmartWorkNavigation(
            current,
            Uri.parse(original.initialUrl),
          );
          if (target != null && target != current) {
            return _runtime.prepareSmartWorkPage(
              target,
              title: original.title,
              backTitle: original.backTitle,
              formData: original.formData,
              counselorEvaluation: original.counselorEvaluation,
              enableMutualEvaluation: original.enableMutualEvaluation,
              waitForMutualEvaluationState:
                  original.waitForMutualEvaluationState,
            );
          }
        }
        if (target == null || target == current) return null;
        return original.redirectedTo(target);
      },
    );
  }

  Future<void> _showFirstWebPageRequest(WebPageRequest request) async {
    await _ensureSharedPaneOpen(_preferredWebPaneWidth(request));
  }

  Future<void> _ensureSharedPaneOpen(
    double targetPaneWidth, {
    double? retainedWorkspace,
  }) {
    if (!_desktopShell) {
      _webPaneOpening = false;
      return Future.value();
    }
    if (_sharedPaneOpening != null) return _sharedPaneOpening!;
    if (!_webPaneClosing &&
        _sharedPaneGeometryOpen &&
        _sharedPaneSplitGeometry == _separateAiAndBrowser) {
      return Future.value();
    }
    _webPaneOpening = true;
    if (!_sharedPaneGeometryOpen) {
      _setWebWorkspaceWidth(
        _paneSurfaceRetirement?.width ??
            _workspaceLayoutWidth ??
            MediaQuery.sizeOf(context).width,
      );
    }
    late final Future<void> opening;
    opening = _sharedPaneTransition
        .then(
          (_) => _openSharedPane(
            targetPaneWidth,
            retainedWorkspace: retainedWorkspace,
          ),
        )
        .whenComplete(() {
          if (identical(_sharedPaneOpening, opening)) _sharedPaneOpening = null;
        });
    _sharedPaneOpening = opening;
    _sharedPaneTransition = opening.catchError((Object _) {});
    return opening;
  }

  Future<void> _openSharedPane(
    double targetPaneWidth, {
    double? retainedWorkspace,
  }) async {
    try {
      if (!mounted || !_sharedPaneVisible) return;
      targetPaneWidth = _preferredSharedPaneWidth;
      if (_sharedPaneGeometryOpen &&
          _sharedPaneSplitGeometry == _separateAiAndBrowser)
        return;
      final first = !_sharedPaneGeometryOpen;
      final viewportWidth =
          _paneSurfaceRetirement?.width ??
          _workspaceLayoutWidth ??
          MediaQuery.sizeOf(context).width;
      if (first) {
        _draggedWorkspaceWidth = null;
        _webPaneInitialWorkspaceWidth = viewportWidth;
        final width = await WindowsWebPane.setExtended(
          true,
          paneWidth: targetPaneWidth,
          aiOnly: _hasAiPaneTab && !_browserPaneVisible,
        );
        _nativeWebPaneExtended = width != null;
      }
      final allowGrowth = first || _separateAiAndBrowser;
      if (!first) {
        retainedWorkspace ??=
            _webWorkspaceWidthNotifier.value ?? _webWorkspaceWidth;
      }
      final plan = await WindowsWebPane.planExtended(
        targetPaneWidth,
        allowGrowth: allowGrowth,
        retainedWorkspace: retainedWorkspace,
      );
      if (!mounted || !_sharedPaneVisible) return;
      var workspaceWidth =
          plan?.workspaceWidth ??
          (viewportWidth - targetPaneWidth - 1)
              .clamp(360.0, double.infinity)
              .toDouble();
      final resizeWindow =
          (plan?.resizeWindow ?? false) && _nativeWebPaneExtended;
      final animatePane = !MediaQuery.disableAnimationsOf(context);
      _changePaneGeometry(() {
        _webPaneFlutterAnimation = animatePane && !resizeWindow;
        _sharedPaneRevealWidth = plan?.paneWidth ?? targetPaneWidth;
        _setWebWorkspaceWidth(workspaceWidth);
      });
      int? surfaceToken;
      double? retiringWidth;
      if (resizeWindow && plan!.viewportWidth > viewportWidth) {
        final preparedWidth = await WindowsWebPane.preparePaneExpansion(
          targetPaneWidth,
          retainedWorkspace: retainedWorkspace,
        );
        if (!mounted || !_sharedPaneVisible) return;
        if (preparedWidth != null) {
          _stopWaitingForPaneRetirementFrame();
          _changePaneGeometry(() {
            _paneSurfaceRetirement = null;
            _sharedPaneTransitionViewportWidth = preparedWidth;
          });
        }
        final frameReady =
            preparedWidth != null &&
            preparedWidth >= plan.viewportWidth - .5 &&
            await _waitForExpandedPaneFrame(preparedWidth);
        if (!mounted || !_sharedPaneVisible) return;
        try {
          surfaceToken = await WindowsWebPane.resizeExtended(
            targetPaneWidth,
            animate: animatePane && frameReady,
            allowGrowth: allowGrowth,
            retainedWorkspace: retainedWorkspace,
          );
        } on PlatformException catch (error) {
          if (error.code != 'paneViewportChanged') rethrow;
          if (!mounted || !_sharedPaneVisible) return;
          surfaceToken = await WindowsWebPane.resizeExtended(
            targetPaneWidth,
            animate: false,
            allowGrowth: allowGrowth,
            retainedWorkspace: retainedWorkspace,
          );
        }
      } else if (resizeWindow) {
        surfaceToken = await WindowsWebPane.resizeExtended(
          targetPaneWidth,
          animate: animatePane,
          allowGrowth: allowGrowth,
          retainedWorkspace: retainedWorkspace,
        );
      }
      if (!resizeWindow && animatePane) {
        await WidgetsBinding.instance.endOfFrame;
        await Future<void>.delayed(AppSharedPaneLayout.slideDuration);
      }
      if (!mounted) return;
      retiringWidth ??= surfaceToken == null ? null : plan!.viewportWidth;
      final actualWidth =
          retiringWidth ??
          (resizeWindow
              ? (await WindowsWebPane.refreshClientViewport())?.width ??
                    viewportWidth
              : _workspaceLayoutWidth ?? viewportWidth);
      if (!mounted) return;
      final token = surfaceToken;
      final surfaceWidth = retiringWidth;
      if (token != null && surfaceWidth != null) {
        _changePaneGeometry(() {
          _paneSurfaceRetirement = (token: token, width: surfaceWidth);
        });
        _waitForPaneRetirementFrame(token);
      }
      if (!_sharedPaneVisible) return;
      final reservedPaneWidth = _separateAiAndBrowser ? 640.0 : 360.0;
      final maximumWorkspace = math.max(
        0.0,
        actualWidth - reservedPaneWidth - 1,
      );
      final settledWidth = workspaceWidth
          .clamp(0.0, maximumWorkspace)
          .toDouble();
      _setWebWorkspaceWidth(settledWidth);
      await WindowsWebPane.setWorkspaceWidth(settledWidth);
      if (!mounted) return;
      _sharedPaneGeometryOpen = true;
      _sharedPaneSplitGeometry = _separateAiAndBrowser;
    } finally {
      if (mounted) {
        _changePaneGeometry(() {
          _webPaneOpening = false;
          _sharedPaneRevealWidth = null;
          _sharedPaneTransitionViewportWidth = null;
        });
      } else {
        _webPaneOpening = false;
      }
    }
  }

  void _appendWebPageRequest(
    WebPageRequest request, {
    bool visible = true,
    Future<WebPageRequest>? preparation,
    Future<WebPageRequest> Function()? retryPreparation,
    bool focusAddressOnStart = false,
  }) {
    if (!mounted) return;
    final waitForFrame = visible && Platform.isWindows && _desktopShell;
    final prepared =
        waitForFrame &&
            WebPageRequest.isBrowserStart(request.initialUrl) &&
            _preparedWebPaneStart?.request.studentId == request.studentId &&
            _preparedWebPaneStart?.request.initialUrl == request.initialUrl
        ? _preparedWebPaneStart
        : null;
    if (prepared == null) _retainedBrowserPaneWidth = null;
    _mutualEvaluationProbeTimer?.cancel();
    _setState(() {
      final tab =
          prepared ??
          (_WebPaneTab(
            id: ++_webPageRevision,
            request: request,
            preparation: preparation,
            retryPreparation: retryPreparation,
          )..awaitingInitialFrame = waitForFrame);
      tab.focusAddressOnStart = focusAddressOnStart;
      if (prepared != null) _preparedWebPaneStart = null;
      _webPaneTabs.add(tab);
      if (visible || _webPageRequest == null) {
        _lastWebPaneTabId = tab.id;
        _webPageRequest = request;
      }
      if (visible) {
        _activeWebPaneTabId = tab.id;
        _aiPaneSelected = false;
        _showWebPage = true;
      }
    });
  }

  Future<void> _activatePreparedWebPaneTab(_WebPaneTab tab) async {
    if (tab.localControls.snapshot['loadFailed'] != true &&
        WebPageRequest.browserLibraryTitle(tab.request.initialUrl) == null) {
      await tab.prepareFrame();
    }
    if (!mounted || !tab.awaitingInitialFrame) return;
    if (identical(_preparedWebPaneStart, tab)) {
      tab.awaitingInitialFrame = false;
      return;
    }
    if (!_webPaneTabs.contains(tab)) return;
    _setState(() => tab.awaitingInitialFrame = false);
  }

  bool _browserUnavailable() {
    if (BusinessAccess.browser) return false;
    _showDataSyncMessage(RemoteFeatures.current.description(RemoteFeature.browser));
    return true;
  }

  Future<void> _openBrowserFromWorkbench() async {
    if (_browserUnavailable()) return;
    if (_usesCefBrowser) {
      final attempt = ++_browserSidebarOpenAttempt;
      final revision = _authenticationRevision;
      _browserSidebarOpening.value = true;
      try {
        if (await WindowsWebPane.prefersDetachedBrowser() &&
            !WindowsClose.nativeBrowserAttached.value) {
          if (mounted && revision == _authenticationRevision &&
              attempt == _browserSidebarOpenAttempt) {
            await _requestCefOpen(null, detached: true, revision: revision);
          }
          return;
        }
        final width = await WindowsWebPane.preferredBrowserSidebarWidth();
        if (!mounted || revision != _authenticationRevision) return;
        if (_hasAiPaneTab && WindowsWebPane.nativeAiWidth.value == 0) {
          await _sharedPaneTransition;
        }
        if (!mounted || revision != _authenticationRevision ||
            attempt != _browserSidebarOpenAttempt) return;
        await WindowsWebPane.beginBrowserSidebarOpen(width, attempt);
        await _requestCefOpen(
          null, detached: false, revision: revision, paneWidth: width,
          reuseDocked: true, sidebarAttempt: attempt,
        );
      } catch (error) {
        if (mounted && attempt == _browserSidebarOpenAttempt &&
            revision == _authenticationRevision) {
          await WindowsWebPane.cancelBrowserSidebarOpen(attempt);
          if (!mounted) return;
          _showDataSyncMessage(
            error is TimeoutException
                ? '浏览器侧栏未能打开，请重试'
                : _errorText(error),
          );
        }
      } finally {
        if (mounted && attempt == _browserSidebarOpenAttempt) {
          _browserSidebarOpening.value = false;
        }
      }
      return;
    }
    final account = _runtime.activeAccount;
    if (account == null) return;
    _showWebPageRequest(
      WebPageRequest.browserStart(account.studentId, dark: _browserDarkMode),
      recordShortcut: false,
    );
  }

  bool _onBrowserHistoryKey(KeyEvent event) {
    final cefDocked = _usesCefBrowser &&
        WindowsClose.nativeBrowserAttached.value;
    if (!Platform.isWindows || !_desktopShell ||
        (!_browserPaneVisible && !cefDocked) ||
        (_aiPaneMerged && _aiPaneActive) || event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyH) return false;
    final keys = HardwareKeyboard.instance;
    if (!keys.isControlPressed || keys.isShiftPressed || keys.isAltPressed ||
        keys.isMetaPressed) return false;
    final account = _runtime.activeAccount;
    if (account == null) return false;
    if (cefDocked) {
      unawaited(() async {
        try {
          final dockHost = await WindowsWebPane.browserDockHost();
          if (dockHost == null || !mounted ||
              _runtime.activeAccount?.studentId != account.studentId) return;
          await _openDevelopmentBrowser(
            WebPageRequest.browserLibraryUrl(
              downloads: false,
              dark: _browserDarkMode,
            ),
            dockHost: dockHost,
          );
        } on ProcessException catch (error) {
          if (mounted) _showDataSyncMessage(_errorText(error));
        }
      }());
      return true;
    }
    _showWebPageRequest(
      WebPageRequest.browserNavigation(
        WebPageRequest.browserLibraryUrl(downloads: false, dark: _browserDarkMode),
        account.studentId,
      ),
      recordShortcut: false,
    );
    return true;
  }

  Future<void> _prepareNextWebPaneStart() async {
    if (!Platform.isWindows || !_desktopShell) return;
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted || !_browserPaneVisible || _preparedWebPaneStart != null) {
      return;
    }
    final request = WebPageRequest.browserStart(
      _webPageRequest!.studentId,
      dark: Theme.of(context).brightness == Brightness.dark,
    );
    _setState(() {
      _preparedWebPaneStart = _WebPaneTab(
        id: ++_webPageRevision,
        request: request,
      )..awaitingInitialFrame = true;
    });
  }

  void _openWebPanePopup(
    int windowId,
    WebPageRequest request, {
    int? openerTabId,
  }) {
    if (!mounted || windowId < 0) return;
    final waitForFrame = Platform.isWindows && _desktopShell;
    _setState(() {
      final tabId = ++_webPageRevision;
      _webPaneTabs.add(
        _WebPaneTab(
          id: tabId,
          request: request,
          popupWindowId: windowId,
          openerTabId: openerTabId,
        )..awaitingInitialFrame = waitForFrame,
      );
      _activeWebPaneTabId = tabId;
      _lastWebPaneTabId = tabId;
      _aiPaneSelected = false;
      _webPageRequest = request;
      _showWebPage = true;
    });
    if (!_desktopShell && openerTabId != null) {
      final opener = _webPaneTabs.where((tab) => tab.id == openerTabId).firstOrNull;
      if (opener != null) {
        _aiBrowserControls?.popupOpened(opener.aiId, _webPaneTabs.last.aiId);
      }
    }
    unawaited(_ensureSharedPaneOpen(_preferredWebPaneWidth(request)));
  }

  void _updateWebPaneTabTitle(int tabId, String title) {
    final normalized = webDocumentTitle(
      title,
      mobile: Platform.isAndroid || Platform.isIOS,
    );
    if (normalized == null) return;
    final index = _webPaneTabs.indexWhere((tab) => tab.id == tabId);
    if (index < 0 || _webPaneTabs[index].pageTitle == normalized) return;
    _setState(() => _webPaneTabs[index].pageTitle = normalized);
  }

  void _updateWebPaneTabIcon(int tabId, Uint8List? icon) {
    final tab = _webPaneTabs.where((tab) => tab.id == tabId).firstOrNull;
    if (tab == null || listEquals(tab.favicon, icon)) return;
    _setState(() => tab.favicon = icon);
  }

  void _selectWebPaneTab(int tabId) => unawaited(_presentWebPaneTab(tabId));

  Future<void> _presentWebPaneTab(int tabId) async {
    if (tabId == _AppShellAiLayout.aiPaneTabId) {
      unawaited(_selectAiPane());
      return;
    }
    final index = _webPaneTabs.indexWhere((tab) => tab.id == tabId);
    if (index < 0) return;
    if (_activeWebPaneTabId == tabId && _showWebPage && !_aiPaneSelected)
      return;
    final selected = _webPaneTabs[index];
    _setState(() {
      _activeWebPaneTabId = tabId;
      _lastWebPaneTabId = tabId;
      _aiPaneSelected = false;
      _webPageRequest = selected.request;
      _showWebPage = true;
    });
    unawaited(_ensureSharedPaneOpen(_preferredWebPaneWidth(selected.request)));
  }

  void _reorderWebPaneTabs(int source, int target) {
    final from = _webPaneTabs.indexWhere((tab) => tab.id == source);
    final to = _webPaneTabs.indexWhere((tab) => tab.id == target);
    if (from < 0 || to < 0 || from == to) return;
    _setState(() => _webPaneTabs.insert(to, _webPaneTabs.removeAt(from)));
  }

  Future<void> _closeMobileWebGroup(int id) async {
    final parents = {for (final tab in _webPaneTabs) tab.id: tab.openerTabId};
    if (!parents.containsKey(id)) return;
    int root(int key) {
      while (parents[key] != null && parents.containsKey(parents[key])) {
        key = parents[key]!;
      }
      return key;
    }
    final origin = root(id);
    final group = parents.keys.where((key) => root(key) == origin).toList();
    if (group.length == parents.length) return _closeWebPage();
    for (final key in group.where((key) => key != id)) {
      _closeWebPaneTab(key);
    }
    _closeWebPaneTab(id);
  }

  void _closeWebPaneTab(int tabId) {
    if (tabId == _AppShellAiLayout.aiPaneTabId) {
      unawaited(_closeAiPane());
      return;
    }
    final index = _webPaneTabs.indexWhere((tab) => tab.id == tabId);
    if (index < 0) return;
    if (_webPaneTabs.length == 1) {
      unawaited(_closeLastWebPaneTab(tabId));
      return;
    }
    final closingActive = _activeWebPaneTabId == tabId;
    final outgoing = _webPaneTabs[index];
    final keepThroughSwitch =
        closingActive && Platform.isWindows && _desktopShell;
    _setState(() {
      final closingLast = _lastWebPaneTabId == tabId;
      _webPaneTabs.removeAt(index);
      if (keepThroughSwitch) {
        _outgoingWebPaneTabs.add(outgoing);
      } else {
        outgoing.disposeNativeView();
      }
      if (closingActive || closingLast) {
        final opener = !_desktopShell && outgoing.popupWindowId != null
            ? _webPaneTabs.where((tab) => tab.id == outgoing.openerTabId).firstOrNull
            : null;
        final next = opener ?? _webPaneTabs[math.min(index, _webPaneTabs.length - 1)];
        if (closingActive) _activeWebPaneTabId = next.id;
        _lastWebPaneTabId = next.id;
        _webPageRequest = next.request;
      }
    });
    if (keepThroughSwitch) unawaited(_disposeOutgoingWebPaneTab(outgoing));
  }

  Future<void> _disposeOutgoingWebPaneTab(_WebPaneTab tab) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_outgoingWebPaneTabs.contains(tab)) return;
    await WindowsWebPane.waitForPanePresent();
    if (!mounted) return;
    _setState(() {
      _outgoingWebPaneTabs.remove(tab);
      tab.disposeNativeView();
    });
  }

  Future<void> _closeLastWebPaneTab(int tabId) async {
    if (!mounted) return;
    final index = _webPaneTabs.indexWhere((tab) => tab.id == tabId);
    if (index < 0 || _webPaneTabs.length != 1) {
      return;
    }
    if (!_hasAiPaneTab || _usesFullScreenBrowserOverlay) {
      await _closeWebPageImpl();
      return;
    }
    _setState(() {
      _showWebPage = false;
      _webPaneTabs.removeAt(index).disposeNativeView();
      _activeWebPaneTabId = null;
      _lastWebPaneTabId = null;
      _webPageRequest = null;
      _preparedWebPaneStart?.disposeNativeView();
      _preparedWebPaneStart = null;
      if (_hasAiPaneTab) _aiPaneSelected = true;
    });
    await _closeSharedPaneIfEmpty();
    if (_sharedPaneVisible)
      await _ensureSharedPaneOpen(_preferredSharedPaneWidth);
  }

  Future<void> _selectAiPane() async {
    if (!mounted || !RemoteFeatures.chat) return;
    if (_usesNativeAiPane) {
      _setState(() {
        _aiDockCreated = true;
        _aiDockOpen = true;
        _aiPaneSelected = true;
        _aiPaneMerged = false;
      });
      await WindowsWebPane.setNativeBrowserAiWidth(_aiDockWidth);
      return;
    }
    double? retainedWorkspace;
    if (Platform.isWindows &&
        !_aiDockOpen &&
        !_aiPaneMerged &&
        _browserPaneVisible) {
      if (_visibleBrowserPane() case final pane?) {
        _browserSplitWidth = pane.width;
        retainedWorkspace = pane.left - 1;
      }
    }
    _setState(() {
      if (!_sharedPaneGeometryOpen) {
        _webPaneOpening = true;
        if (Platform.isWindows) _sharedPaneRevealWidth = 0;
      }
      _aiDockCreated = true;
      _aiDockOpen = true;
      _aiPaneSelected = true;
      _lastWebPaneTabId = _activeWebPaneTabId ?? _lastWebPaneTabId;
      if (_desktopShell && _aiPaneMerged) _activeWebPaneTabId = null;
    });
    await _ensureSharedPaneOpen(
      _aiDockWidth,
      retainedWorkspace: retainedWorkspace,
    );
  }

  void _seatAiBesideNativeBrowser() {
    if (!mounted || !WindowsClose.nativeBrowserAttached.value ||
        !_hasAiPaneTab) return;
    _changePaneGeometry(() {
      _sharedPaneGeometryOpen = false;
      _nativeWebPaneExtended = false;
      _webPaneOpening = false;
      _webPaneClosing = false;
      _sharedPaneRevealWidth = null;
      _sharedPaneTransitionViewportWidth = null;
    });
    if (WindowsWebPane.nativeAiWidth.value > 0) return;
    unawaited(WindowsWebPane.setNativeBrowserAiWidth(
      _aiDockWidth,
      aiOpenedFirst: true,
    ));
  }

  Rect? _visibleBrowserPane() {
    final root = _aiWorkspaceKey.currentContext?.findRenderObject();
    final pane = _browserPaneContextKey.currentContext?.findRenderObject();
    if (root is! RenderBox || pane is! RenderBox || !pane.hasSize) return null;
    return pane.localToGlobal(Offset.zero, ancestor: root) & pane.size;
  }

  Future<void> _setAiPaneMerged(bool merged) async {
    if (!mounted || _aiPaneMerged == merged || (merged && _webPaneTabs.isEmpty))
      return;
    _setState(() {
      _aiPaneMerged = merged;
      _aiPaneSelected = true;
      _activeWebPaneTabId = merged ? null : _lastWebPaneTabId;
    });
    await _ensureSharedPaneOpen(_preferredSharedPaneWidth);
  }

  Future<void> _closeAiPane() async {
    if (!mounted || _aiPaneClosing) return;
    if (Platform.isWindows &&
        (WindowsWebPane.nativeAiWidth.value > 0 ||
            (WindowsClose.nativeBrowserAttached.value && !_sharedPaneGeometryOpen))) {
      _setState(() {
        _aiPaneClosing = true;
        _nativeAiPaneClosing = true;
      });
      final width = WindowsWebPane.nativeAiWidth;
      final closed = Completer<void>();
      void onViewport() {
        if (width.value == 0 && !closed.isCompleted) closed.complete();
      }
      width.addListener(onViewport);
      try {
        await WindowsWebPane.setNativeBrowserAiWidth(0);
        onViewport();
        await closed.future.timeout(const Duration(seconds: 2), onTimeout: () {});
      } finally {
        width.removeListener(onViewport);
        if (mounted) {
          _setState(() {
            if (width.value == 0) {
              _aiDockOpen = false;
              _aiPaneSelected = false;
            }
            _aiPaneClosing = false;
            _nativeAiPaneClosing = false;
          });
        }
      }
      return;
    }
    final browserPane = _separateAiAndBrowser ? _visibleBrowserPane() : null;
    if (_separateAiAndBrowser) {
      final paneContext = _aiPaneContextKey.currentContext;
      final actualAiWidth = paneContext?.size?.width ?? _aiDockWidth;
      final totalWidth =
          _workspaceLayoutWidth ?? MediaQuery.sizeOf(context).width;
      final workspaceWidth =
          _webWorkspaceWidth ?? _webWorkspaceWidthNotifier.value;
      _retainedBrowserPaneWidth =
          browserPane?.width ??
          (workspaceWidth == null
              ? _browserSplitWidth
              : math.max(0.0, totalWidth - workspaceWidth - actualAiWidth - 2));
    }
    _setState(() {
      _aiPaneClosing = _desktopShell && !_browserPaneVisible;
      if (_aiPaneClosing) _webPaneClosing = true;
      _aiDockOpen = false;
      _aiPaneSelected = false;
      _activeWebPaneTabId = _lastWebPaneTabId ?? _webPaneTabs.lastOrNull?.id;
      _showWebPage = _webPaneTabs.isNotEmpty;
    });
    try {
      await _closeSharedPaneIfEmpty();
    } finally {
      if (mounted) _setState(() => _aiPaneClosing = false);
    }
    if (_sharedPaneVisible)
      await _ensureSharedPaneOpen(
        _preferredSharedPaneWidth,
        retainedWorkspace: browserPane == null ? null : browserPane.left - 1,
      );
  }

  Future<void> _closeSharedPaneIfEmpty() {
    if (Platform.isWindows && WindowsWebPane.nativeAiWidth.value > 0) {
      return _hasAiPaneTab
          ? Future<void>.value()
          : WindowsWebPane.setNativeBrowserAiWidth(0);
    }
    if (!_desktopShell) {
      return () async {
        // didUpdateWidget starts the actual reverse transition in this frame.
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        await _mobilePaneLayoutKey.currentState?.waitUntilSettled();
        await _mobileBrowserLayoutKey.currentState?.waitUntilSettled();
        if (mounted) await WidgetsBinding.instance.endOfFrame;
      }();
    }
    final closing = _sharedPaneTransition.then((_) async {
      if (!mounted || _sharedPaneVisible) return;
      final draggedWidth = _draggedWorkspaceWidth;
      if (draggedWidth != null) {
        await WindowsWebPane.setWorkspaceWidth(draggedWidth, userResized: true);
      }
      if (!mounted || _sharedPaneVisible) return;
      final closePlan = await WindowsWebPane.planExtended(0);
      if (!mounted || _sharedPaneVisible) return;
      final viewport =
          _workspaceLayoutWidth ?? MediaQuery.sizeOf(context).width;
      final workspace = _webWorkspaceWidth ?? viewport;
      final resizeWindow = closePlan?.resizeWindow ?? false;
      final animatePane = !MediaQuery.disableAnimationsOf(context);
      _changePaneGeometry(() {
        _webPaneClosing = true;
        _webPaneFlutterAnimation = animatePane && !resizeWindow;
        _sharedPaneTransitionViewportWidth = viewport;
        _sharedPaneRevealWidth = math.max(0.0, viewport - workspace - 1);
        if (!resizeWindow) _setWebWorkspaceWidth(viewport);
      });
      var restoringWindow = false;
      int? closingSurfaceToken;
      try {
        if (animatePane && !resizeWindow) {
          await WidgetsBinding.instance.endOfFrame;
          await Future<void>.delayed(AppSharedPaneLayout.slideDuration);
        }
        if (!mounted || _sharedPaneVisible) return;
        restoringWindow = true;
        closingSurfaceToken = await _restoreNativeWebPane(
          resizeWindow: resizeWindow,
          animate: animatePane,
        );
      } finally {
        if (mounted && _sharedPaneVisible && !restoringWindow) {
          _changePaneGeometry(() {
            _webPaneClosing = false;
            _sharedPaneTransitionViewportWidth = null;
            _webPaneFlutterAnimation = false;
            _sharedPaneRevealWidth = null;
            if (!resizeWindow) _setWebWorkspaceWidth(workspace);
          });
        } else if (mounted) {
          _changePaneGeometry(() {
            _webPaneClosing = false;
            _sharedPaneTransitionViewportWidth = null;
            _sharedPaneRevealWidth = null;
            _webPaneFlutterAnimation = false;
            _sharedPaneGeometryOpen = false;
            _sharedPaneSplitGeometry = false;
            _draggedWorkspaceWidth = null;
            _setWebWorkspaceWidth(null);
            _webPaneInitialWorkspaceWidth = null;
            if (closingSurfaceToken != null) {
              _paneSurfaceRetirement = (
                token: closingSurfaceToken,
                width: closePlan!.viewportWidth,
              );
            }
          });
          final surface = _paneSurfaceRetirement;
          if (surface != null && surface.token == closingSurfaceToken) {
            _waitForPaneRetirementFrame(surface.token);
          }
        }
      }
    });
    _sharedPaneTransition = closing.catchError((Object _) {});
    return closing;
  }

  /// Keeps a detached browser window on screen: without this, a tab dragged
  /// out past the top/side of the app produced a window whose title bar sat
  /// off-screen (the tab looked like it "vanished").
  double _clampedFrameX(double x, double width, Rect? workArea) {
    if (workArea != null) {
      final low = workArea.left - width + 160.0;
      final high = math.max(workArea.left, workArea.right - 160.0);
      return x.clamp(math.min(low, high), high);
    }
    final screen = MediaQuery.sizeOf(context);
    final low = -width + 160.0;
    final high = math.max(0.0, screen.width - 160.0);
    return x.clamp(math.min(low, high), high);
  }

  double _clampedFrameY(double y, double height, Rect? workArea) {
    if (workArea != null) {
      final low = workArea.top;
      final high = math.max(workArea.top, workArea.bottom - 120.0);
      return y.clamp(low, high);
    }
    final screen = MediaQuery.sizeOf(context);
    final low = 0.0;
    final high = math.max(0.0, screen.height - 120.0);
    return y.clamp(low, high);
  }

  void _prepareBrowserStart(WebPageRequest request) {
    final prepared = _preparedBrowserStart;
    if (prepared != null &&
        prepared.$1.studentId == request.studentId &&
        prepared.$1.url == request.url)
      return;
    _discardPreparedBrowserStart();
    final future = () async {
      _DetachedWebBrowser? warm;
      await _openDetachedWebPaneTab(
        _WebPaneTab(id: ++_webPageRevision, request: request),
        request.url,
        null,
        movingTab: false,
        onPrepared: (browser) => warm = browser,
      );
      return warm;
    }();
    _preparedBrowserStart = (request, future);
  }

  void _discardPreparedBrowserStart() {
    final prepared = _preparedBrowserStart;
    _preparedBrowserStart = null;
    if (prepared == null) return;
    unawaited(
      prepared.$2
          .then((browser) async {
            if (browser?.isOpen == true) await browser!.close();
          })
          .catchError((Object _) {}),
    );
  }

  bool _canOpenDevelopmentBrowserPage(WebPageRequest request) {
    final address = Uri.tryParse(request.initialUrl);
    return address != null &&
      (address.scheme == 'https' || address.scheme == 'http') &&
      address.host.isNotEmpty &&
      address.userInfo.isEmpty &&
      request.initialBackUrl == null;
  }

  Future<void> _openDevelopmentBrowserInPane(
    WebPageRequest request,
    bool focusAddress, {
    Future<WebPageRequest>? preparation,
    bool fallbackOnPreparationError = true,
  }) async {
    final revision = _authenticationRevision;
    try {
      if (preparation != null) {
        await _openPreparingApplication(
          request.title, preparation, revision,
          fallback: fallbackOnPreparationError ? request : null,
        );
        return;
      }
      if (!mounted || revision != _authenticationRevision) return;
      await _openCefApplicationRequest(request, revision, focusAddress: focusAddress);
    } catch (error) {
      if (mounted && revision == _authenticationRevision) {
        _showDataSyncMessage(_errorText(error));
      }
    }
  }

  Future<Map<String, dynamic>> _openPreparingApplication(
    String title,
    Future<WebPageRequest> preparation,
    int revision, {
    WebPageRequest? fallback,
    bool checkNavigation = false,
  }) async {
    String? tab;
    try {
      final results = await Future.wait<Object>([
        _requestCefOpen(
          null, detached: false, revision: revision,
          pendingTitle: title.isEmpty ? '正在加载' : title,
        ).then((value) {
          tab = value['id'] as String;
          return value;
        }),
        if (fallback == null) preparation else preparation.catchError((_) => fallback),
      ]);
      final request = results.last as WebPageRequest;
      if (!mounted || revision != _authenticationRevision) {
        throw const AiToolException('account_changed', '当前账户已变化');
      }
      if (checkNavigation) {
        await _aiAttribution?.beforeNavigation(
          _aiBrowserFeature(request), Uri.parse(request.initialUrl),
        );
        if (AiNetworkScope.currentTicket != null) {
          _aiAttribution?.bindPage(features: {
            _aiBrowserFeature(request), 'authentication',
            'mobile_session', 'academic_session',
          });
        }
      }
      return await _openCefApplicationRequest(request, revision, pendingTab: tab);
    } catch (_) {
      if (tab != null && mounted && revision == _authenticationRevision) {
        try {
          await WindowsWebPane.developmentBrowserRequest('cancelPending', {'tab': tab});
        } on PlatformException {
          // The window may already have closed during authorization.
        }
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _openCefApplicationRequest(
    WebPageRequest request,
    int revision, {
    bool detached = false,
    bool focusAddress = false,
    String? pendingTab,
  }) {
    final target = Uri.parse(request.initialUrl);
    return _requestCefOpen(
      target,
      detached: detached,
      revision: revision,
      focusAddress: focusAddress,
      targetTabId: pendingTab,
      finishPending: pendingTab != null,
      cookies: _cefBrowserCookies(request, target),
      learningRedirect: request.openChaoxingLearningSpace
          ? BrowserNavigationRecovery.learningSpaceRedirect : null,
      application: _registerCefApplicationPage(request, revision),
    );
  }

  Future<Map<String, dynamic>> _requestCefOpen(
    Uri? address, {
    required bool detached,
    required int revision,
    bool foreground = true,
    bool targetWindow = false,
    String? targetTabId,
    String? pendingTitle,
    bool finishPending = false,
    bool focusAddress = false,
    List<Map<String, Object?>> cookies = const [],
    String? learningRedirect,
    Map<String, Object?>? application,
    bool reuseDocked = false,
    int? paneWidth,
    int? sidebarAttempt,
  }) async {
    void checkAccount() {
      if (!BusinessAccess.browser) {
        throw AiToolException('browser_unavailable', RemoteFeatures.current.description(RemoteFeature.browser));
      }
      if (!mounted || revision != _authenticationRevision) {
        throw const AiToolException('account_changed', '当前账户已变化');
      }
    }

    checkAccount();
    if (!detached && targetTabId == null && sidebarAttempt == null) {
      detached = await WindowsWebPane.prefersDetachedBrowser() &&
          !WindowsClose.nativeBrowserAttached.value;
      if (!detached) paneWidth = await WindowsWebPane.preferredBrowserSidebarWidth();
    }
    if (application != null && !detached &&
        (targetTabId == null || WindowsClose.nativeBrowserAttached.value)) {
      application = _withSidebarPresentation(application);
    }
    if (!detached && _hasAiPaneTab && !_browserPaneVisible &&
        WindowsWebPane.nativeAiWidth.value == 0) {
      await _sharedPaneTransition;
    }
    checkAccount();
    await WindowsWebPane.claimDevelopmentBrowser(_developmentBrowserProfile());
    final deadline = DateTime.now().add(const Duration(seconds: 8));
    var starting = false;
    while (true) {
      checkAccount();
      try {
        final data = await WindowsWebPane.developmentBrowserRequest('open', {
          'url': address?.toString() ?? '',
          'detached': detached,
          'foreground': foreground && !_aiOperating,
          'focusAddress': focusAddress && foreground && !_aiOperating,
          if (reuseDocked) 'reuseDocked': true,
          if (paneWidth != null && !detached) 'paneWidth': paneWidth,
          if (sidebarAttempt != null) 'sidebarAttempt': sidebarAttempt,
          if (targetTabId != null) 'tab': targetTabId,
          if (targetWindow) 'targetWindow': true,
          if (pendingTitle != null) 'pendingTitle': pendingTitle,
          if (finishPending) 'finishPending': true,
          if (cookies.isNotEmpty) 'cookies': cookies,
          if (learningRedirect != null) 'learningRedirect': learningRedirect,
          if (application != null) 'application': application,
        });
        checkAccount();
        _cefBrowserStartup = null;
        return data as Map<String, dynamic>;
      } on PlatformException catch (error) {
        if (targetTabId != null ||
            (error.code != 'browser_not_running' &&
                !(reuseDocked && error.code == 'browser_unavailable'))) {
          rethrow;
        }
      }
      if (!starting) {
        checkAccount();
        starting = await _startDevelopmentBrowser(revision);
        if (!starting) break;
      }
      if (DateTime.now().isAfter(deadline)) break;
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    throw AiToolException(
      'browser_open_failed',
      reuseDocked ? '浏览器未能启动，请重试' : '网页未能打开，请读取标签列表',
    );
  }

  Future<bool> _startDevelopmentBrowser(int revision) {
    final startup = _cefBrowserStartup;
    final now = DateTime.now();
    if (startup != null && startup.revision == revision &&
        now.difference(startup.started) < const Duration(seconds: 8)) {
      return startup.launched;
    }
    final launched = () async {
      final dockHost = await WindowsWebPane.browserDockHost();
      if (!mounted || revision != _authenticationRevision) return false;
      await WindowsWebPane.claimDevelopmentBrowser(_developmentBrowserProfile());
      if (!mounted || revision != _authenticationRevision) return false;
      return _openDevelopmentBrowser(null, dockHost: dockHost, awaitRequest: true);
    }();
    _cefBrowserStartup = (revision: revision, started: now, launched: launched);
    return launched;
  }

  String _developmentBrowserProfile() => browserProfile(_runtime.activeAccount);

  Future<bool> _openDevelopmentBrowser(
    Uri? url, {
    int? dockHost,
    bool awaitRequest = false,
  }) async {
    if (!_usesCefBrowser) return false;
    final revision = _authenticationRevision;
    final profile = _developmentBrowserProfile();
    final directory = File(Platform.resolvedExecutable).parent.path;
    final nativeBrowser = File('$directory\\browser\\HuazhuBrowser.exe');
    if (await nativeBrowser.exists()) {
      if (!mounted || revision != _authenticationRevision) return true;
      await WindowsWebPane.claimDevelopmentBrowser(profile);
      if (!mounted || revision != _authenticationRevision) return true;
      if (dockHost == null) {
        final snapshot = await _browserShortcutSnapshot();
        if (!mounted || revision != _authenticationRevision) return true;
        await WindowsWebPane.launchStandaloneBrowser(profile, url, shortcuts: snapshot);
        return true;
      }
      final shortcutSnapshot = await _browserShortcutSnapshot();
      if (!mounted || revision != _authenticationRevision) return true;
      final paneWidth = await WindowsWebPane.preferredBrowserSidebarWidth();
      if (!mounted || revision != _authenticationRevision) return true;
      await Process.start(
        nativeBrowser.path,
        [
          '--no-first-run',
          '--user-data-dir=${WindowsWebPane.browserDataDirectory}',
          '--enable-features=CDPScreenshotNewSurface',
          '--disable-features=OverlayScrollbar,FluentOverlayScrollbar,OmniboxEverywhere,OmniboxEverywhereFre,'
          'HttpsFirstBalancedModeAutoEnable,HttpsFirstModeV2ForEngagedSites,HttpsFirstModeV2ForTypicallySecureUsers',
          '--profile-directory=${profile == 'default' ? 'Default' : 'Profile $profile'}',
          '--huazhu-workbench=$dockHost',
          '--huazhu-profile=$profile',
          if (awaitRequest) '--huazhu-await-request',
          '--huazhu-pane-width=${(paneWidth * View.of(context).devicePixelRatio).round()}',
          if (shortcutSnapshot != null) '--huazhu-shortcuts=$shortcutSnapshot',
          if (url != null && !awaitRequest) url.toString(),
        ],
        workingDirectory: nativeBrowser.parent.path,
        mode: ProcessStartMode.detached,
      );
      return true;
    }
    return false;
  }

  Future<void> _openBrowserStartInWindow(
    WebPageRequest request,
    _DetachedWebBrowser target,
  ) async {
    _prepareBrowserStart(request);
    final prepared = _preparedBrowserStart?.$2;
    _preparedBrowserStart = null;
    final browser = await prepared;
    if (!mounted ||
        !target.isOpen ||
        _runtime.activeAccount?.studentId != request.studentId) {
      if (browser?.isOpen == true) await browser!.close();
      return;
    }
    if (browser != null && await browser.mergeInto(target)) {
      browser.automationListed = true;
      _prepareBrowserStart(request);
      return;
    }
    if (browser?.isOpen == true) await browser!.close();
    await _openWebPageInDetachedWindow(request, mergeTarget: target);
    if (mounted && target.isOpen &&
        _runtime.activeAccount?.studentId == request.studentId) {
      _prepareBrowserStart(request);
    }
  }

  Future<bool> _openWebPageInDetachedWindow(
    WebPageRequest request, {
    _DetachedWebBrowser? mergeTarget,
    int? popupWindowId,
  }) async {
    if (_usesCefBrowser && mergeTarget == null && popupWindowId == null &&
        _canOpenDevelopmentBrowserPage(request)) {
      await _openCefApplicationRequest(request, _authenticationRevision, detached: true);
      return true;
    }
    final key = (request.studentId, request.url, mergeTarget, popupWindowId);
    final freshTab = WebPageRequest.isBrowserStart(request.url.toString());
    if (!freshTab && !_pendingDetachedOpens.add(key)) return false;
    final tabId = ++_webPageRevision;
    try {
      await _detachWebPaneTab(
        tabId,
        request.url,
        WebRenderMode.desktop,
        null,
        mergeTarget: mergeTarget,
        popupWindowId: popupWindowId,
        detachedTab: _WebPaneTab(id: tabId, request: request),
      );
      return _detachedWebBrowsers.any(
        (browser) => browser.automationTab.id == tabId &&
            browser.isOpen && browser.automationListed,
      );
    } finally {
      if (!freshTab) _pendingDetachedOpens.remove(key);
    }
  }

  Future<void> _detachWebPaneTab(
    int tabId,
    Uri url,
    WebRenderMode renderMode,
    Offset? dropPosition, {
    Offset? dragGrip,
    _DetachedWebBrowser? mergeTarget,
    int? popupWindowId,
    _WebPaneTab? detachedTab,
    bool preserveChatFocus = false,
  }) async {
    final index = _webPaneTabs.indexWhere((tab) => tab.id == tabId);
    if (index < 0 && detachedTab == null) return;
    final sourceTab = detachedTab ?? _webPaneTabs[index];
    if (!mounted || sourceTab.transferPending) return;
    sourceTab.transferPending = true;
    try {
      await _openDetachedWebPaneTab(
        sourceTab,
        url,
        dropPosition,
        dragGrip: dragGrip,
        movingTab: detachedTab == null,
        mergeTarget: mergeTarget,
        popupWindowId: popupWindowId,
        preserveChatFocus: preserveChatFocus,
      );
    } finally {
      sourceTab.transferPending = false;
    }
  }

  Future<void> _openDetachedWebPaneTab(
    _WebPaneTab sourceTab,
    Uri url,
    Offset? dropPosition, {
    Offset? dragGrip,
    required bool movingTab,
    bool preserveChatFocus = false,
    _DetachedWebBrowser? mergeTarget,
    int? popupWindowId,
    ValueChanged<_DetachedWebBrowser>? onPrepared,
  }) async {
    final tabId = sourceTab.id;
    final nativeViewId = movingTab ? await sourceTab.waitForNativeView() : null;
    if (!mounted || (movingTab && !_webPaneTabs.contains(sourceTab))) return;
    if (movingTab && nativeViewId == null) return;
    final retainedView = movingTab
        ? (sourceTab.retainedView ??= InAppWebViewKeepAlive())
        : null;
    final request = sourceTab.request;
    final accountId = _runtime.activeAccount?.studentId;
    final browserAuthRevision = _authenticationRevision;
    final preparedRequest = sourceTab.preparation ?? Future.value(request);
    if (!mounted || (movingTab && !_webPaneTabs.contains(sourceTab))) {
      return;
    }
    final appSize = MediaQuery.sizeOf(context);
    final sourcePaneWidth =
        (appSize.width - (_webWorkspaceWidth ?? appSize.width / 2) - 8)
            .clamp(360.0, 960.0)
            .toDouble();
    final detachedWidth = sourcePaneWidth.clamp(480.0, 760.0).toDouble();
    final detachedHeight = appSize.height.clamp(620.0, 840.0).toDouble();
    final cursor = dropPosition == null
        ? null
        : await WindowsWebPane.cursorPosition();
    final frame = cursor == null && onPrepared == null && mergeTarget == null
        ? await WindowsWebPane.detachedFrame(
            workspaceWidth: _webWorkspaceWidth ?? appSize.width / 2,
          )
        : null;
    if (!mounted || (movingTab && !_webPaneTabs.contains(sourceTab))) return;
    late final _DetachedWebBrowser browser;
    var resolvedRequest = request;
    Uri? latestNavigation;
    var reconnecting = false;
    var manualNavigation = false;
    var openingShortcut = false;
    final fromNewTab = WebPageRequest.isBrowserStart(request.url.toString());
    final localDocument = fromNewTab ||
        WebPageRequest.browserLibraryTitle(request.initialUrl) != null;
    final environment = await WebViewRuntime.forAccount(request.studentId);
    final shortcuts = _browserShortcuts;
    final startPageScript = fromNewTab
        ? await shortcuts?.startPageScript()
        : null;
    if (!mounted || browserAuthRevision != _authenticationRevision ||
        _runtime.activeAccount?.studentId != request.studentId ||
        (movingTab && !_webPaneTabs.contains(sourceTab))) return;
    if (mergeTarget == null || !localDocument) {
      await WebViewRuntime.selectHistoryProfile(request.studentId);
    }
    if (!mounted || browserAuthRevision != _authenticationRevision ||
        _runtime.activeAccount?.studentId != request.studentId) {
      return;
    }

    UnmodifiableListView<UserScript>? scriptsFor(WebPageRequest request) {
      final scripts = _detachedBrowserScripts(request);
      if (startPageScript == null) return scripts;
      return UnmodifiableListView([startPageScript, ...?scripts]);
    }

    Future<bool> navigateRequest(
      WebPageRequest next, {
      Future<bool> Function()? guard,
    }) async {
      final controller = browser.webViewController;
      if (!browser.isOpen || controller == null ||
          _runtime.activeAccount?.studentId != next.studentId) return false;
      if (guard == null) resolvedRequest = next;
      bool current() => browser.isOpen &&
          _runtime.activeAccount?.studentId == next.studentId &&
          identical(browser.webViewController?.platform, controller.platform) &&
          (guard != null || identical(resolvedRequest, next));
      Future<bool> canNavigate() async =>
          current() && (guard == null || await guard());
      try {
        if (guard != null && !await canNavigate()) return false;
        if (!next.usesBrowserAcademicSession &&
            next.authorizationHosts?.isEmpty != true) {
          await _runtime.webSessionBridge.prepare(next);
        }
        if (!await canNavigate()) return false;
        await controller.removeAllUserScripts();
        if (!await canNavigate()) return false;
        final scripts = scriptsFor(next);
        if (scripts != null)
          await controller.addUserScripts(userScripts: scripts);
        if (!await canNavigate()) return false;
        resolvedRequest = next;
        final headers = next.desktopRequestHeaders;
        await controller.loadUrl(
          urlRequest: URLRequest(
            url: WebUri(next.initialUrl, forceToStringRawValue: true),
            headers: headers.isEmpty ? null : headers,
          ),
        );
        return true;
      } catch (_) {
        if (mounted && current()) _showDataSyncMessage('网页加载失败');
        return false;
      }
    }

    Future<void> openShortcut(String launch) async {
      final controller = browser.webViewController;
      if (openingShortcut ||
          shortcuts == null ||
          controller == null ||
          _browserShortcuts?.accountKey != shortcuts.accountKey)
        return;
      openingShortcut = true;
      var navigating = false;
      try {
        final next = await shortcuts.resolveFromStart(
          launch,
          () => browser.isOpen &&
              WebPageRequest.isBrowserStart(
                (browser._visitedUri ?? browser.initialUri)?.toString(),
              ),
          _resolveBrowserShortcut,
        );
        if (next != null && browser.isOpen) {
          manualNavigation = false;
          navigating = await navigateRequest(next);
        }
      } on PlatformException {
        // The window can close while the request is being prepared.
      } finally {
        openingShortcut = false;
        if (!navigating && browser.isOpen &&
            WebPageRequest.isBrowserStart((browser._visitedUri ?? browser.initialUri)?.toString())) {
          unawaited(controller.evaluateJavascript(
            source: 'window.ecjtuFinishBrowserShortcut?.()',
          ).then<void>((_) {}).catchError((Object _) {}));
        }
      }
    }

    final navigation = BrowserNavigationRecovery(
      request: () => resolvedRequest,
      prepareLearningReconnect: request.openChaoxingLearningSpace || fromNewTab
          ? (manual) => _runtime.reconnectOnlineLearningPage(
              request.studentId,
              manual: manual,
            )
          : null,
      physicalNavigation: request.enablePhysicalExperimentRecovery || fromNewTab
          ? _runtime.recoverPhysicsNavigation
          : null,
      smartWorkNavigation: request.enableSmartWorkRecovery || fromNewTab
          ? _runtime.recoverSmartWorkNavigation
          : null,
      mobileApplicationNavigation:
          request.enableMobileApplicationRecovery || fromNewTab
          ? (current, target, fallback) =>
                _runtime.recoverMobileApplicationNavigation(
                  current,
                  target,
                  fallbackAttempted: fallback,
                  portalOwner: resolvedRequest.portalRecoveryOwner,
                )
          : null,
      load: (target) async {
        if (!browser.isOpen) return;
        latestNavigation = target;
        resolvedRequest = _runtime.webSessionBridge.currentCredentials(
          resolvedRequest,
        );
        if (resolvedRequest.authorizationHosts == null ||
            (resolvedRequest.openChaoxingLearningSpace &&
                target == EcjtuEndpoints.chaoxingSsoEcjtu())) {
          await _runtime.webSessionBridge.prepare(resolvedRequest);
        }
        if (!browser.isOpen) return;
        if (!resolvedRequest.openChaoxingLearningSpace) {
          await browser.webViewController?.removeAllUserScripts();
          final scripts = scriptsFor(resolvedRequest);
          if (scripts != null) {
            await browser.webViewController?.addUserScripts(
              userScripts: scripts,
            );
          }
        }
        await browser.webViewController?.loadUrl(
          urlRequest: URLRequest(
            url: WebUri(target.toString(), forceToStringRawValue: true),
            headers: resolvedRequest.desktopRequestHeaders.isEmpty
                ? null
                : resolvedRequest.desktopRequestHeaders,
          ),
        );
      },
    );
    var transferred = false;
    var failed = false;
    var redocking = false;
    final opened = Completer<void>();
    Timer? openTimeout;
    void completeOpen() {
      openTimeout?.cancel();
      if (!opened.isCompleted) opened.complete();
    }

    browser = _DetachedWebBrowser(
      environment: environment,
      automationTab: sourceTab,
      campusPortal:
          DeveloperApiConfig.isCampusPortalUri(request.url) ||
          DeveloperApiConfig.isCampusPortalUri(url),
      onFaviconChanged: movingTab
          ? (icon) {
              if (_webPaneTabs.contains(sourceTab)) {
                _updateWebPaneTabIcon(sourceTab.id, icon);
              } else {
                sourceTab.favicon = icon;
              }
            }
          : null,
      onClosed: () {
        _detachedWebBrowsers.remove(browser);
        if (onPrepared == null && _detachedWebBrowsers.length <= 1) {
          _discardPreparedBrowserStart();
        }
        if (movingTab && !redocking && !_webPaneTabs.contains(sourceTab)) {
          sourceTab.isDetached = false;
          sourceTab.disposeNativeView();
        }
        completeOpen();
      },
      initialUserScripts: startPageScript == null
          ? null
          : UnmodifiableListView([startPageScript]),
      onLearningDocumentLoaded: (url, controller) async {
        latestNavigation = url;
        final shortcutKey = BrowserShortcuts.keyFromLink(url);
        if (shortcutKey != null) {
          await controller.evaluateJavascript(
            source: 'window.ecjtuConsumeShortcutLink?.()',
          );
          await openShortcut(shortcutKey);
          return;
        }
        if (WebPageRequest.isBrowserStart(url.toString())) return;
        unawaited(_installBrowserLogin(
          request.studentId,
          url,
          controller,
          () => browser.isOpen && latestNavigation == url &&
              identical(browser.webViewController?.platform, controller.platform),
          (request, guard) => navigateRequest(request, guard: guard),
        ));
        final result = await navigation.completeLearningNavigation(
          url,
          (source) => controller.evaluateJavascript(source: source),
          () => browser.isOpen && latestNavigation == url,
        );
        if (result == LearningNavigationResult.rejected && browser.isOpen) {
          await browser.showLearningAuthorizationError();
        }
      },
      onLearningReconnect: () async {
        if (reconnecting) return;
        reconnecting = true;
        try {
          await navigation.reconnectLearning(manual: true);
        } catch (_) {
          if (browser.isOpen) await browser.showLearningAuthorizationError();
        } finally {
          reconnecting = false;
        }
      },
      onNavigation: (url) async {
        latestNavigation = url;
        if (manualNavigation) return false;
        await _runtime.webSessionBridge.synchronizeNavigation(
          resolvedRequest,
          url,
        );
        return navigation.recover(url);
      },
      onControllerReady: (controller) async {
        if (controller.platform case final WindowsInAppWebViewController windows) {
          if (shortcuts != null) {
            windows.onBrowserShortcut = (key) => unawaited(openShortcut(key));
          }
          windows.onBrowserOpenWindow = (url) {
            if (!mounted || !browser.isOpen ||
                _runtime.activeAccount?.studentId != request.studentId ||
                !const {'http', 'https'}.contains(url.scheme) ||
                url.host.isEmpty || url.userInfo.isNotEmpty) return;
            unawaited(_openWebPageInDetachedWindow(
              WebPageRequest.browserNavigation(url, request.studentId),
            ));
          };
        }
        if (movingTab) {
          if (mergeTarget == null) {
            unawaited(browser.prepareChrome().catchError((Object _) {}));
          }
          browser.revealWhenReady();
          unawaited(
            preparedRequest
                .then<void>((value) {
                  if (!manualNavigation) resolvedRequest = value;
                })
                .catchError((Object _) {}),
          );
          return;
        }
        if (mergeTarget == null && onPrepared == null) {
          unawaited(browser.prepareChrome().catchError((Object _) {}));
        }
        browser.revealWhenReady();
        if (localDocument) return;
        try {
          final resolved = await preparedRequest.timeout(
            const Duration(seconds: 45),
          );
          if (!browser.isOpen || manualNavigation) return;
          resolvedRequest = resolved;
          if (popupWindowId == null &&
              !resolved.usesBrowserAcademicSession &&
              resolved.authorizationHosts?.isEmpty != true) {
            if (_runtime.activeAccount?.studentId != resolved.studentId) return;
            await _runtime.webSessionBridge.prepare(resolved);
            if (!browser.isOpen || manualNavigation ||
                _runtime.activeAccount?.studentId != resolved.studentId) return;
          }
          controller.addJavaScriptHandler(
            handlerName: 'ecjtuMutualEvaluationState',
            callback: (args) {
              if (args.isNotEmpty)
                _onMutualEvaluationState('${args.first}'.trim());
              return null;
            },
          );
          final scripts = scriptsFor(resolved);
          if (scripts != null)
            await controller.addUserScripts(userScripts: scripts);
          if (!browser.isOpen || manualNavigation) return;
          final target = url.toString() == request.initialUrl
              ? resolved.initialUrl
              : url.toString();
          if (popupWindowId == null) {
            await controller.loadUrl(
              urlRequest: URLRequest(
                url: WebUri(target, forceToStringRawValue: true),
                headers: resolved.desktopRequestHeaders.isEmpty
                    ? null
                    : resolved.desktopRequestHeaders,
              ),
            );
          }
        } catch (_) {
          if (request.partition == SessionPartition.mobilePortal) {
            browser.onFailed();
            return;
          }
          if (browser.isOpen && popupWindowId == null) {
            try {
              await controller.loadUrl(
                urlRequest: URLRequest(url: WebUri(url.toString())),
              );
            } catch (_) {
              browser.onFailed();
            }
          }
        }
      },
      onDock: (currentUrl, previousUrl) async {
        if (movingTab) {
          if (!mounted) return;
          redocking = true;
          try {
            await browser.closeTransferredTab();
            await browser.whenExited.timeout(const Duration(seconds: 5));
            if (_webPaneClosing) await _sharedPaneTransition;
            if (!mounted || _runtime.activeAccount?.studentId != accountId) {
              sourceTab.isDetached = false;
              sourceTab.disposeNativeView();
              return;
            }
            sourceTab.isDetached = false;
            sourceTab.restoreNativeView = true;
            _setState(() {
              if (!_webPaneTabs.contains(sourceTab))
                _webPaneTabs.add(sourceTab);
            });
            _selectWebPaneTab(tabId);
          } catch (_) {
            redocking = false;
            if (!browser.isOpen) {
              sourceTab.isDetached = false;
              sourceTab.disposeNativeView();
            }
            if (mounted) _showDataSyncMessage('网页移回侧栏失败，请重试');
          }
          return;
        }
        if (!mounted || _webPaneClosing) return;
        final fallback = resolvedRequest.url;
        final backUrl =
            previousUrl ??
            (fallback != currentUrl && fallback.host == currentUrl.host
                ? fallback
                : null);
        try {
          await browser.closeTransferredTab();
        } catch (_) {
          // A window already closed by the OS can still supply its last URL.
        }
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        _showWebPageRequest(
          resolvedRequest.redirectedTo(currentUrl, initialBackUrl: backUrl),
          recordShortcut: false,
        );
      },
      onNewWindow: (currentUrl) async {
        if (!mounted) return;
        final externalPage = (currentUrl.scheme == 'https' ||
                currentUrl.scheme == 'http') &&
            currentUrl.host.isNotEmpty &&
            currentUrl.userInfo.isEmpty &&
            currentUrl.host != 'start.ecjtu.invalid' &&
            resolvedRequest.authorizationHosts?.isNotEmpty != true;
        if (externalPage) {
          try {
            if (await _openDevelopmentBrowser(currentUrl)) return;
          } on ProcessException catch (error) {
            if (mounted) _showDataSyncMessage(_errorText(error));
            return;
          }
        }
        if (!mounted) return;
        await _openWebPageInDetachedWindow(
          resolvedRequest.redirectedTo(currentUrl),
        );
      },
      onNewTab: () async {
        if (mounted) {
          await _openBrowserStartInWindow(
            WebPageRequest.browserStart(
              request.studentId,
              dark: _browserDarkMode,
            ),
            browser,
          );
        }
      },
      onOpenBrowserLibrary: (downloads) async {
        if (!mounted) return;
        await _openWebPageInDetachedWindow(
          WebPageRequest.browserNavigation(
            WebPageRequest.browserLibraryUrl(
              downloads: downloads,
              dark: Theme.of(context).brightness == Brightness.dark,
            ),
            request.studentId,
          ),
          mergeTarget: browser,
        );
      },
      onOpenBrowserSettings: () async {
        if (!mounted || _runtime.activeAccount?.studentId != request.studentId) return;
        await _openWebPageInDetachedWindow(
          WebPageRequest.browserNavigation(
            WebPageRequest.browserSettingsUrl(dark: _browserDarkMode),
            request.studentId,
          ),
          mergeTarget: browser,
        );
      },
      onOpenHistoryVisit: (target) async {
        if (!mounted || !browser.isOpen ||
            _runtime.activeAccount?.studentId != request.studentId) return;
        await _openWebPageInDetachedWindow(
          WebPageRequest.browserNavigation(target, request.studentId),
          mergeTarget: browser,
        );
      },
      onAddressSubmitted: (target) async {
        manualNavigation = true;
        await navigateRequest(
          WebPageRequest.browserNavigation(target, request.studentId),
        );
      },
      onPopup: (windowId, popupUrl) async {
        if (!mounted || !browser.isOpen) return false;
        final target =
            popupUrl != null &&
                (popupUrl.scheme == 'http' || popupUrl.scheme == 'https')
            ? popupUrl
            : resolvedRequest.url;
        final fromLibrary = WebPageRequest.browserLibraryTitle(resolvedRequest.initialUrl) != null;
        final popupRequest = fromLibrary
            ? WebPageRequest.browserNavigation(target, request.studentId)
            : resolvedRequest.redirectedTo(target);
        if (fromLibrary && !popupRequest.usesBrowserAcademicSession &&
            popupRequest.authorizationHosts?.isNotEmpty == true) {
          try {
            await _runtime.webSessionBridge.prepare(popupRequest);
          } catch (error) {
            if (mounted) _showDataSyncMessage(_errorText(error));
            return false;
          }
          if (!mounted || !browser.isOpen ||
              _runtime.activeAccount?.studentId != request.studentId) return false;
        }
        return _openWebPageInDetachedWindow(
          popupRequest,
          mergeTarget: browser,
          popupWindowId: windowId,
        );
      },
      popupWindowId: popupWindowId,
      onFailed: () {
        if (failed || (transferred && movingTab)) return;
        failed = true;
        if (browser.isOpened()) {
          unawaited(browser.close().catchError((Object _) {}));
        }
        _detachedWebBrowsers.remove(browser);
        completeOpen();
        if (mounted && onPrepared == null) {
          _showDataSyncMessage(
            mergeTarget == null ? '独立窗口打开失败，请重试' : '标签页打开失败，请重试',
          );
        }
      },
      onReady: () async {
        if (transferred || failed) return;
        if (!mounted ||
            !browser.isOpen ||
            browserAuthRevision != _authenticationRevision ||
            _runtime.activeAccount?.studentId != request.studentId ||
            (movingTab && !_webPaneTabs.contains(sourceTab))) {
          browser.onFailed();
          return;
        }
        try {
          if (!mounted || !browser.isOpen) {
            browser.onFailed();
            return;
          }
          if (onPrepared != null) {
            transferred = true;
            onPrepared(browser);
            completeOpen();
            return;
          }
          if (!movingTab && !(localDocument && mergeTarget != null)) {
            await browser.updateChromeStyle(
              dark: Theme.of(context).brightness == Brightness.dark,
              colorStyle: widget.settings.desktopColorStyle.storageValue,
              font: widget.settings.displayFontFamily,
              textScale:
                  widget.settings.fullPageFontScale /
                  100.0 *
                  MediaQuery.textScalerOf(context).scale(1),
            );
          }
          if (mergeTarget != null) {
            if (!await browser.mergeInto(mergeTarget)) {
              browser.onFailed();
              return;
            }
          } else if (dropPosition != null) {
            await browser.showForDrag(dragGrip);
          } else if (preserveChatFocus || _aiOperating) {
            await browser.showWithoutActivation();
          } else {
            await browser.show();
          }
          if (failed || !browser.isOpen) return;
          if (movingTab && (!mounted || !_webPaneTabs.contains(sourceTab))) {
            browser.onFailed();
            return;
          }
          transferred = true;
          browser.automationListed = true;
          if (mounted && movingTab && _webPaneTabs.contains(sourceTab)) {
            sourceTab.isDetached = true;
            _closeWebPaneTab(tabId);
            browser.webViewController?.addJavaScriptHandler(
              handlerName: 'ecjtuMutualEvaluationState',
              callback: (args) {
                if (args.isNotEmpty) {
                  _onMutualEvaluationState('${args.first}'.trim());
                }
                return null;
              },
            );
          }
          if (mergeTarget == null &&
              _runtime.activeAccount?.studentId == request.studentId) {
            _prepareBrowserStart(
              WebPageRequest.browserStart(
                request.studentId,
                dark: _browserDarkMode,
              ),
            );
          }
          completeOpen();
        } catch (_) {
          browser.onFailed();
        }
      },
    );
    browser.initialUri = url;
    _detachedWebBrowsers.add(browser);
    try {
      if (mergeTarget == null || !localDocument) await const MethodChannel(
        'com.pichillilorenzo/flutter_inappbrowser',
      ).invokeMethod<void>('setChromeDefaults', {
        'dark': Theme.of(context).brightness == Brightness.dark,
        'font': widget.settings.displayFontFamily ?? 'SourceHanSansCN',
        'colorStyle': widget.settings.desktopColorStyle.storageValue,
        ...EcjtuGlass.of(context).nativeChromeColors,
        'textScale':
            widget.settings.fullPageFontScale /
            100.0 *
            MediaQuery.textScalerOf(context).scale(1),
      });
      final settings = InAppBrowserClassSettings(
        browserSettings: InAppBrowserSettings(
          hidden: true,
          windowType: WindowType.WINDOW,
          windowFrame: InAppWebViewRect(
            x: _clampedFrameX(
              cursor == null
                  ? frame?.x ?? 120
                  : cursor.position.dx - ((dragGrip?.dx ?? 84) + 6),
              detachedWidth,
              cursor?.workArea,
            ),
            y: _clampedFrameY(
              cursor == null
                  ? frame?.y ?? 80
                  : cursor.position.dy - ((dragGrip?.dy ?? 11) + 5),
              detachedHeight,
              cursor?.workArea,
            ),
            width: detachedWidth,
            height: detachedHeight,
          ),
        ),
        webViewSettings: BrowserPageConfiguration.settings(
          request,
          windows: true,
        ),
      );
      openTimeout = Timer(Duration(seconds: movingTab ? 8 : 50), () {
        if (!transferred && !failed) browser.onFailed();
      });
      if (movingTab) {
        await (browser.platform as WindowsInAppBrowser).openFromPlatformView(
          sourceId: nativeViewId is int ? nativeViewId : null,
          retainedView: retainedView!,
          settings: settings,
        );
      } else {
        await browser.openUrlRequest(
          urlRequest: URLRequest(
            url: WebUri(localDocument ? request.initialUrl : 'about:blank'),
          ),
          settings: settings,
        );
        browser.revealWhenReady();
      }
      await opened.future;
    } catch (_) {
      browser.onFailed();
    }
  }

  UnmodifiableListView<UserScript>? _detachedBrowserScripts(
    WebPageRequest request,
  ) => BrowserPageConfiguration.scripts(request, windows: true);

  void _onMutualEvaluationState(String state) {
    if (!mounted || _webPageRequest?.waitForMutualEvaluationState != true) {
      return;
    }
    if (!{'empty', 'ready', 'unsupported', 'timeout'}.contains(state)) return;
    _mutualEvaluationProbeTimer?.cancel();
    if (state == 'empty' || state == 'timeout') {
      final counselor = _webPageRequest?.counselorEvaluation != null;
      final tabId = _activeWebPaneTabId ?? _lastWebPaneTabId;
      if (tabId != null) _closeWebPaneTab(tabId);
      _showDataSyncMessage(counselor ? '辅导员评价暂未开启' :
          state == 'empty' ? '学生互评尚未开始' : '无法确认学生互评状态，请稍后重试');
      return;
    }
    _setState(() => _showWebPage = true);
  }

  Future<void> _closeWebPageImpl() async {
    if (!mounted || _webPaneClosing) return;
    final closingIds = _webPaneTabs.map((tab) => tab.id).toSet();
    final closingRequest = _webPageRequest;
    _setState(() {
      _showWebPage = false;
      _webPaneClosing = !_hasAiPaneTab || _usesFullScreenBrowserOverlay;
      if (_hasAiPaneTab) _aiPaneSelected = true;
    });
    // Native views must survive until the outgoing pane has left the viewport.
    await _closeSharedPaneIfEmpty();
    if (!mounted) return;
    _setState(() {
      _webPaneClosing = false;
      if (_showWebPage || _webPageRequest != closingRequest) return;
      _webPaneTabs.removeWhere((tab) {
        if (!closingIds.contains(tab.id)) return false;
        tab.disposeNativeView();
        return true;
      });
      _activeWebPaneTabId = null;
      _lastWebPaneTabId = null;
      _webPageRequest = null;
      _preparedWebPaneStart?.disposeNativeView();
      _preparedWebPaneStart = null;
    });
  }

  double _preferredWebPaneWidth(WebPageRequest request) {
    if (request.useMobileLayout || request.enableSmartWorkRecovery) {
      return 420;
    }
    return 700;
  }

  Future<int?> _restoreNativeWebPane({
    required bool resizeWindow,
    required bool animate,
  }) async {
    if (!_nativeWebPaneExtended) return null;
    _nativeWebPaneExtended = false;
    final surface = await WindowsWebPane.resizeExtended(
      0,
      animate: resizeWindow && animate,
    );
    await WindowsWebPane.setExtended(false);
    return surface;
  }

  Future<bool> _waitForExpandedPaneFrame(double width) async {
    final binding = WidgetsBinding.instance;
    final ready = Completer<bool>();
    void markFrame(Duration _) {
      if (ready.isCompleted) return;
      if (!mounted || !_sharedPaneVisible) {
        ready.complete(false);
      } else if ((_workspaceLayoutWidth ?? 0) >= width - 0.5) {
        ready.complete(true);
      } else {
        binding.addPostFrameCallback(markFrame);
      }
    }

    binding.addPostFrameCallback(markFrame);
    binding.ensureVisualUpdate();
    final submitted = await ready.future.timeout(
      const Duration(milliseconds: 500),
      onTimeout: () {
        ready.complete(false);
        return false;
      },
    );
    return submitted && mounted && await WindowsWebPane.waitForPanePresent();
  }

  void _waitForPaneRetirementFrame(int token) {
    _stopWaitingForPaneRetirementFrame();
    final binding = WidgetsBinding.instance;
    int? retirementFrame;
    _paneRetirementTimings = (timings) {
      final frame = retirementFrame;
      if (frame == null ||
          !timings.any((timing) => timing.frameNumber >= frame)) {
        return;
      }
      _stopWaitingForPaneRetirementFrame();
      unawaited(_releasePaneSurface(token));
    };
    binding.addTimingsCallback(_paneRetirementTimings!);
    binding.addPostFrameCallback((_) {
      if (mounted && _paneSurfaceRetirement?.token == token) {
        retirementFrame = binding.platformDispatcher.frameData.frameNumber;
      }
    });
  }

  void _stopWaitingForPaneRetirementFrame() {
    final callback = _paneRetirementTimings;
    if (callback == null) return;
    WidgetsBinding.instance.removeTimingsCallback(callback);
    _paneRetirementTimings = null;
  }

  Future<void> _releasePaneSurface(int token) async {
    await WindowsWebPane.retirePaneSurface(token);
    if (mounted && _paneSurfaceRetirement?.token == token) {
      _changePaneGeometry(() => _paneSurfaceRetirement = null);
    }
  }
}
