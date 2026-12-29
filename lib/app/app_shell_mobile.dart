part of 'app_shell.dart';

class _ProfileRoute extends RawDialogRoute<void> with PacedNavigation<void> {
  _ProfileRoute({
    required super.pageBuilder,
    required super.transitionBuilder,
    required super.barrierDismissible,
    required super.barrierLabel,
    required super.barrierColor,
    required super.transitionDuration,
  });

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
      if (!motion.isAnimating ||
          !binding.framesEnabled ||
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
    if (!isCurrent ||
        controller == null ||
        (!tracking && !animation!.isCompleted)) {
      return;
    }
    _dragRevision++;
    tracking = true;
    controller!.value = (controller!.value + delta).clamp(.01, 1.0);
  }

  Future<void> settle(double velocity, {bool cancel = false}) async {
    final motion = controller;
    if (!tracking ||
        !isActive ||
        motion == null ||
        motion.isDismissed ||
        motion.status == AnimationStatus.reverse) {
      return;
    }
    final revision = ++_dragRevision;
    final dismiss =
        isCurrent &&
        !cancel &&
        (velocity < -350 || (velocity <= 350 && motion.value < .68));
    if (dismiss) await navigator!.maybePop();
    if (revision != _dragRevision ||
        !isActive ||
        controller != motion ||
        motion.status == AnimationStatus.reverse) {
      return;
    }
    // A sheet can cover the drawer before the drag recognizer cancels.
    // Finish restoring it even when the sheet now owns the top route.
    motion
        .animateTo(
          1,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
        )
        .whenCompleteOrCancel(() {
          if (revision == _dragRevision) tracking = false;
        });
  }
}

extension _Mobile on _AppShellState {
  EcjtuMobileMenu _buildMobileAcademicDirectory(bool detailOpen) =>
      EcjtuMobileMenu(
        title: '教务',
        showHeading: detailOpen && EcjtuMobileShell.splitOf(context),
        cards: true,
        entries: [
          for (final section in ArrangementSection.values)
            EcjtuMobileMenuEntry(
              section.title,
              () => _openAcademic(AcademicPage.arrangement, section: section),
              selected:
                  detailOpen &&
                  _academicPage == AcademicPage.arrangement &&
                  _arrangementSection == section,
            ),
          EcjtuMobileMenuEntry(
            '教务工具',
            () => _openAcademic(AcademicPage.curriculum),
            selected: detailOpen && _academicPage == AcademicPage.curriculum,
            icon: 'shell_tools.svg',
          ),
          EcjtuMobileMenuEntry(
            '成绩',
            () => _openAcademic(AcademicPage.scores),
            selected: detailOpen && _academicPage == AcademicPage.scores,
            icon: 'shell_scores.svg',
          ),
        ],
      );

  void _mobileBack() {
    if (_communications) {
      if (_conversation != null) {
        _conversation!.back();
        return;
      }
      _setState(() => _showMobileMessages = false);
    } else if (_selected == AppTab.workbench) {
      _workKey.currentState?.back();
    } else if (_selected == AppTab.academic) {
      _closeAcademicDirectory();
    } else if (_diaryOpen) {
      _calendarKey.currentState?.back();
    } else {
      _onRootNavigationChanged(0);
    }
  }

  Future<void> _settingsDrawer([SettingsSection? section]) {
    var current = _settings;
    return showMobileSheet<void>(
      context: context,
      builder: (sheet) => StatefulBuilder(
        builder: (_, update) => LocalSettingsPage(
          settings: current,
          focusSection: section,
          accountIndex: _accountIndex,
          onSwitchAccount: (index) {
            _switchAccount(index);
            update(() {});
          },
          onSectionBack: () => Navigator.pop(sheet),
          onSettingsChanged: (next) {
            update(() => current = next);
            widget.onSettingsChanged(next);
          },
        ),
      ),
    );
  }

  void _openProfileDrawer() {
    final navigator = Navigator.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    var popoverOpen = false;
    late final _ProfileRoute route;
    route = _ProfileRoute(
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 315),
      transitionBuilder: (ctx, animation, _, child) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (ctx, panel) {
          final progress = route.tracking
              ? animation.value
              : Curves.easeOutCubic.transform(animation.value);
          return FractionalTranslation(
            translation: Offset(progress - 1, 0),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragUpdate: (details) {
                if (!popoverOpen && !reduced) {
                  route.drag(details.delta.dx / MediaQuery.sizeOf(ctx).width);
                }
              },
              onHorizontalDragEnd: (details) =>
                  route.settle(details.primaryVelocity ?? 0),
              onHorizontalDragCancel: () => route.settle(0, cancel: true),
              child: MobileSheetUnderlay(child: RepaintBoundary(child: panel)),
            ),
          );
        },
      ),
      pageBuilder: (_, _, _) => Align(
        alignment: Alignment.centerLeft,
        child: MobileAccountDrawer(
          active: _account,
          accounts: [
            for (var i = 1; i <= DemoAccounts.ids.length; i++)
              DemoAccounts.identity(i),
          ],
          multi: _settings.experimentalMultiAccount,
          onPopoverChanged: (value) => popoverOpen = value,
          onSwitch: (id) => _switchAccount(DemoAccounts.index(id)),
          onSettings: () => _settingsDrawer(),
          onManage: () => _settingsDrawer(SettingsSection.profile),
          onDiary: () {
            _onRootNavigationChanged(0);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _calendarKey.currentState?.openDiary();
            });
          },
          onOpen: (link) {
            navigator.pop();
            if (link.kind == 'academic') {
              if (link.title == '成绩') {
                _openAcademic(AcademicPage.scores);
                return;
              }
              final section = ArrangementSection.values
                  .where((s) => s.title == link.title)
                  .firstOrNull;
              _openAcademic(
                section == null
                    ? AcademicPage.curriculum
                    : AcademicPage.arrangement,
                section: section,
              );
            } else {
              _openWorkbench(link.title);
            }
          },
          academic: [
            for (final title in [
              ...ArrangementSection.values.map((s) => s.title),
              '教务工具',
              '成绩',
            ])
              PersonalLink('academic', title, title),
          ],
          workbench: [
            for (final name in ['学工服务', '学工信息', '学工通知', '通知', '校历'])
              PersonalLink('workbench', name, name),
          ],
        ),
      ),
    );
    navigator.push(route);
  }

  void _search() {
    showMobileSheet<void>(
      context: context,
      builder: (ctx) => LocalWorkbench(
        index: _accountIndex,
        page: '工作台搜索',
        onBack: () => Navigator.pop(ctx),
        onOpen: (page) {
          Navigator.pop(ctx);
          _openWorkbench(page);
        },
      ),
    );
  }

  Widget _mobile() {
    final messages = _communications;
    final academic = _selected == AppTab.academic;
    final work = _selected == AppTab.workbench;
    final detail = messages
        ? _conversation != null
        : academic
        ? _academicDetail
        : work
        ? _workPage != '工作台'
        : _diaryOpen;
    final home = messages || !detail;
    final masterTitle = messages ? '通讯' : _railLabel(_selected);
    final tabs = _AppShellState._tabs;
    final account = _account;
    final targets = <Object, VoidCallback>{};
    return PopScope(
      canPop: !detail && !messages && _selected == AppTab.calendar,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (detail || messages) {
          (targets.values.lastOrNull ?? _mobileBack)();
        } else {
          _onRootNavigationChanged(0);
        }
      },
      child: EcjtuRetainedToolbar(
        rootPage: work && !messages ? AppTab.workbench.name : null,
        visible: home,
        sideInset: EcjtuMobileHeader.sideInset,
        child: EcjtuMobileShell(
          showHeader: home,
          backTargets: targets,
          headerOwner: messages ? 'messages' : _selected.name,
          header: EcjtuMobileHeader(
            conversation: messages ? _conversation : null,
            onMenu: _openProfileDrawer,
            pageTitle: messages
                ? _conversation?.title ?? '通讯'
                : _selected == AppTab.calendar
                ? null
                : masterTitle,
            onSearch: work && !messages ? _search : null,
            messageSection:
                messages && _settings.messagesEnabled && _conversation == null
                ? _mobileMessagesSection
                : null,
            retainedMessageSection:
                _showMessagesRailItem && _settings.messagesEnabled
                ? _mobileMessagesSection
                : null,
            onMessageSection: _messageSection,
            compactBrand: true,
            brandTitle: 'HuaZhu',
            onCommunications: _showMessagesRailItem
                ? _openMobileMessages
                : null,
            name: account.studentName,
            studentId: account.studentId,
            badge: AppEdition.badge,
            date: _dateLabel,
            showSync: _settings.showDataSyncControls,
            onRefresh: _refresh,
            showAccount: _settings.showMobileHeaderAccount,
            onAi: _openChat,
            onAccount: () => _settingsDrawer(SettingsSection.profile),
          ),
          contentOwnsSplit: true,
          masterTitle: masterTitle,
          detailOpen: detail,
          showNavigation: !messages || _conversation == null,
          onBack: _diaryOpen && !messages ? null : _mobileBack,
          destinations: [
            for (final tab in tabs)
              EcjtuMobileDestination(
                tab == AppTab.calendar ? '主页' : _railLabel(tab),
                tab == AppTab.calendar ? 'mobile_home.svg' : _railIcon(tab),
              ),
            if (_showMessagesRailItem)
              const EcjtuMobileDestination('通讯', 'communication.svg'),
          ],
          selectedIndex: messages
              ? tabs.length
              : tabs.indexOf(_selected).clamp(0, tabs.length - 1),
          onSelected: (i) {
            if (i == tabs.length) {
              _openMobileMessages();
            } else {
              _onRootNavigationChanged(i);
            }
          },
          content: EcjtuDesktopNavigationScope(
            secondaryVisible: false,
            child: _body(),
          ),
        ),
      ),
    );
  }
}
