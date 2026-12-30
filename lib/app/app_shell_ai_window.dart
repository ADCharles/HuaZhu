part of 'app_shell.dart';

extension _AppShellAiWindow on _AppShellState {
  void _registerAiPaneActions(AiBridge bridge) {
    bool available() =>
        !kIsWeb &&
        const {
          TargetPlatform.windows,
          TargetPlatform.macOS,
          TargetPlatform.linux,
        }.contains(defaultTargetPlatform) &&
        _hasApplicationAccess &&
        _aiIntegration != null &&
        _aiChat != null;
    bridge.registerAction(
      AiSemanticAction(
        id: 'ai.connection.open',
        title: '打开 AI 连接',
        description: '查看 MCP 与 Skill、连接状态和客户端配置',
        kind: AiActionKind.openFeature,
        requiresApproval: false,
        isAvailable: () =>
            available() && RemoteFeatures.connection && _aiIntegration!.supportsExternalConnection,
        invoke: (_) => _showSettingsSection(SettingsSection.aiConnection),
      ),
    );
    for (final operation in ['open', 'detach', 'dock']) {
      bridge.registerAction(
        AiSemanticAction(
          id: 'ai.$operation',
          title: switch (operation) {
            'open' => '打开 AI 侧栏',
            'detach' => 'AI 在独立窗口打开',
            _ => 'AI 移回侧栏',
          },
          description: switch (operation) {
            'open' => '打开 AI 侧栏，保留当前会话和主应用页面',
            'detach' => '将当前 AI 对话移到独立窗口，保留会话和输入',
            _ => '将独立 AI 窗口移回主应用侧栏，保留会话和输入',
          },
          kind: operation == 'open'
              ? AiActionKind.openFeature
              : AiActionKind.button,
          requiresApproval: operation != 'open',
          isAvailable: () =>
              RemoteFeatures.chat && available() &&
              (operation == 'open' || Platform.isWindows) &&
              (operation != 'dock' || (_aiChatWindow?.detached ?? false)),
          invoke: (_) async {
            if (operation == 'dock' ||
                (operation == 'open' && (_aiChatWindow?.detached ?? false))) {
              await _aiChatWindow?.dock();
            }
            await _openAiChat();
            if (operation == 'detach') {
              await _detachAiChat();
              if (!(_aiChatWindow?.detached ?? false)) {
                throw const AiToolException('window_open_failed', '独立窗口暂时无法打开');
              }
            } else if (!_aiPaneActive ||
                (!_sharedPaneGeometryOpen && WindowsWebPane.nativeAiWidth.value <= 0)) {
              throw const AiToolException('control_unavailable', 'AI 侧栏暂时无法打开');
            }
          },
        ),
      );
    }
  }

  void _aiWindowChanged() {
    if (!mounted) return;
    _setState(() {
      if ((_aiChatWindow?.detached ?? false) && _aiPaneSelected) {
        _aiPaneSelected = false;
        _activeWebPaneTabId = _lastWebPaneTabId ?? _webPaneTabs.lastOrNull?.id;
        _showWebPage = _webPaneTabs.isNotEmpty;
      }
    });
    if (_aiChatWindow?.detached ?? false) {
      unawaited(_closeSharedPaneIfEmpty());
      if (_sharedPaneVisible) {
        unawaited(_ensureSharedPaneOpen(_preferredSharedPaneWidth));
      }
    }
  }

  Future<void> _detachAiChat() async {
    final controller = _aiChat;
    if (!RemoteFeatures.chat || !Platform.isWindows || !mounted || controller == null) return;
    if (_aiChatWindow == null) {
      final binding = AiChatWindowBinding(
        controller: controller,
        draft: _aiDraft,
        isDark: () => Theme.of(context).brightness == Brightness.dark,
        fontFamily: () => widget.settings.displayFontFamily ?? 'SourceHanSansCN',
        colorStyle: () => widget.settings.desktopColorStyle.storageValue,
      );
      _aiChatWindow = AiChatWindowHost(
        owner: binding.changes,
        readState: binding.readState,
        onIntent: binding.invoke,
        onReleased: binding.cancelWindowOperations,
        onDock: () {
          if (mounted && RemoteFeatures.chat) unawaited(_selectAiPane());
        },
      )..addListener(_aiWindowChanged);
    }
    try {
      await _aiChatWindow!.detach(activate: !_aiOperating);
    } catch (_) {
      if (mounted && RemoteFeatures.chat) _showDataSyncMessage('独立窗口暂时无法打开');
    }
  }
}
