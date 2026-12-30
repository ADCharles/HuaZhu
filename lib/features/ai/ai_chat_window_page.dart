import 'package:huazhu/widgets/ecjtu_feedback.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import '../settings/settings_models.dart';
import '../../theme/display_font.dart';
import '../../theme/ecjtu_desktop_theme.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../platform/ai_chat_window_host.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_chat.dart';
import '../../widgets/ecjtu_window_title_bar.dart';
import '../../widgets/ecjtu_client_viewport.dart';
import '../../widgets/ecjtu_scroll_behavior.dart';
import '../../widgets/ecjtu_widgets.dart';
import 'chat_activity_group.dart';
import 'chat_command_overlay.dart';
import 'chat_composer_panel.dart';
import 'chat_mode_control.dart';
import 'chat_timeline.dart';
import 'chat_execution_mode.dart';
import 'chat_dialog.dart';
import 'chat_models.dart';
import 'chat_file_link.dart';
import 'chat_file_changes.dart';
import 'chat_settings_dialog.dart';
import 'chat_settings_overlay.dart';
import 'chat_settings_remote_adapter.dart';
import 'ai_chat_settings_port.dart';
import 'chat_conversations_dialog.dart';
import 'chat_conversation_drawer.dart';
import 'chat_context_indicator.dart';
import 'chat_permissions_popover.dart';
import 'chat_message_actions.dart';
import 'chat_attachment_tray.dart';
import 'attachment_models.dart';
import 'chat_attachment_thumbnail_cache.dart';
import 'chat_clipboard.dart';
import 'chat_page.dart' show AiChatMessageCache;
import 'chat_privacy_confirmation.dart';
import 'chat_action_confirmation.dart';
import 'action_approval_request.dart';
import 'chat_ui_widgets.dart';
import 'provider_models.dart';

class AiChatWindowPage extends StatefulWidget {
  const AiChatWindowPage({
    super.key,
    required this.client,
    this.onOpenLink,
    this.settingsPort,
  });

  final AiChatWindowClient client;
  final AiChatSettingsPort? settingsPort;
  final Future<void> Function(Uri)? onOpenLink;

  @override
  State<AiChatWindowPage> createState() => _AiChatWindowPageState();
}

class _AiChatWindowPageState extends State<AiChatWindowPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController(keepScrollOffset: true);
  final _navigator = GlobalKey<NavigatorState>();
  final _expansions = <String, AiChatActivityExpansion>{};
  final _messages = AiChatMessageCache();
  final _downloads = <Uri>{};
  late _WindowSnapshot _view;
  final _windowFont = WindowDisplayFont();
  (bool, DesktopColorStyle, TargetPlatform, DisplayFont?)? _themeKey;
  late ThemeData _windowTheme;
  bool _applyingDraft = false;
  bool _sending = false;
  bool _clarifying = false;
  bool _commanding = false;
  int _privacyAttempt = 0;
  bool _initializing = false;
  String? _error;
  AiChatSettingsSection? _settingsSection;
  bool _conversationsOpen = false;
  final _permissionsMenu = MenuController();
  late AiChatSettingsPort _settingsPort;
  late AiChatAttachmentThumbnailCache _thumbnails;
  String _lastInput = '';
  String? _expectedDraft;
  String? _submittedDraft;
  ({String? session, String text})? _queuedDraft;
  Future<bool>? _draftFlight;

  bool get _running => _view.busy || _sending;
  bool get _idle => widget.client.revision >= 0 && !_running && !_view.loading;
  bool get _canSend =>
      widget.client.revision >= 0 &&
      ((!_view.loading && !_view.saving && !_view.importingAttachments) ||
          (_view.privacy != null && !_clarifying));

  void _updateWindowFont() {
    _windowFont.update(widget.client.state['font'] as String?, () {
      if (mounted) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    _updateWindowFont();
    _settingsPort =
        widget.settingsPort ??
        AiChatRemoteSettingsAdapter.forClient(widget.client);
    _view = _WindowSnapshot(widget.client.state);
    _thumbnails = AiChatAttachmentThumbnailCache(_readThumbnail);
    _applyDraft(_view.draft);
    _input.addListener(_draftChanged);
    widget.client.addListener(_snapshotChanged);
    if (widget.client.revision < 0) unawaited(_initialize());
  }

  @override
  void didUpdateWidget(AiChatWindowPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client == widget.client) return;
    _updateWindowFont();
    _settingsSection = null;
    _conversationsOpen = false;
    oldWidget.client.removeListener(_snapshotChanged);
    _queuedDraft = null;
    _expectedDraft = null;
    _submittedDraft = null;
    _draftFlight = null;
    _initializing = false;
    _sending = false;
    _clarifying = false;
    _commanding = false;
    _error = null;
    _expansions.clear();
    _messages.clear();
    _thumbnails.dispose();
    _thumbnails = AiChatAttachmentThumbnailCache(_readThumbnail);
    _settingsPort =
        widget.settingsPort ??
        AiChatRemoteSettingsAdapter.forClient(widget.client);
    _view = _WindowSnapshot(widget.client.state);
    _applyDraft(_view.draft);
    widget.client.addListener(_snapshotChanged);
    if (widget.client.revision < 0) unawaited(_initialize());
  }

  Future<void> _initialize() async {
    if (_initializing) return;
    _initializing = true;
    final client = widget.client;
    try {
      await client.initialize();
    } catch (_) {
      if (mounted && widget.client == client) {
        setState(() => _error = '聊天暂时无法连接');
      }
    } finally {
      _initializing = false;
    }
  }

  void _applyDraft(String text) {
    if (_input.text == text) return;
    _applyingDraft = true;
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _lastInput = text;
    _applyingDraft = false;
  }

  void _snapshotChanged() {
    if (!mounted) return;
    _updateWindowFont();
    final next = _WindowSnapshot(widget.client.state, previous: _view);
    final switched = next.session != _view.session;
    if (switched) {
      _messages.clear();
      _thumbnails.clear();
      _queuedDraft = null;
      _expectedDraft = null;
      _submittedDraft = null;
      _sending = false;
      _clarifying = false;
      _commanding = false;
      _error = null;
    }
    // A streamed snapshot may precede the acknowledgement of a newer edit.
    // Keep that edit until its own echo, or an authoritative session change.
    if (_expectedDraft == next.draft) _expectedDraft = null;
    if (next.busy &&
        !_view.busy &&
        next.draft.isEmpty &&
        _submittedDraft == _input.text &&
        _expectedDraft == _submittedDraft) {
      _expectedDraft = null;
    }
    if (switched || _expectedDraft == null) _applyDraft(next.draft);
    setState(() => _view = next);

  }

  void _draftChanged() {
    if (_applyingDraft || _lastInput == _input.text) return;
    _lastInput = _input.text;
    _expectedDraft = _input.text;
    _queuedDraft = (session: _view.session, text: _input.text);
    unawaited(_flushDraft());
  }

  Future<bool> _flushDraft() {
    if (_draftFlight != null) return _draftFlight!;
    if (_queuedDraft == null) return Future.value(true);
    late final Future<bool> flight;
    flight = _drainDrafts().whenComplete(() {
      if (identical(_draftFlight, flight)) _draftFlight = null;
    });
    _draftFlight = flight;
    return flight;
  }

  Future<bool> _drainDrafts() async {
    final client = widget.client;
    while (mounted && client == widget.client && _queuedDraft != null) {
      final draft = _queuedDraft!;
      _queuedDraft = null;
      try {
        await client.invoke(
          AiChatWindowIntent(
            operation: AiChatWindowOperation.draft,
            conversationId: draft.session,
            arguments: {'text': draft.text},
          ),
        );
      } catch (_) {
        if (mounted &&
            client == widget.client &&
            draft.session == _view.session) {
          _queuedDraft ??= draft;
          setState(() => _error = '草稿尚未同步，请重试');
          return false;
        }
      }
    }
    return true;
  }

  Future<Object?> _invoke(
    AiChatWindowOperation operation, [
    Map<String, Object?> arguments = const {},
  ]) async {
    final client = widget.client;
    final session = _view.session;
    try {
      if (operation != AiChatWindowOperation.draft &&
          const {AiChatWindowOperation.selectConversation,
          AiChatWindowOperation.newConversation,
          AiChatWindowOperation.setChatMode,
          AiChatWindowOperation.setWorkspace}.contains(operation)) {
        if(!await _flushDraft() || !mounted || client!=widget.client || session!=_view.session) return null;
      }
      final result = await client.invoke(
        AiChatWindowIntent(
          operation: operation,
          conversationId: session,
          arguments: arguments,
        ),
      );
      if (mounted && widget.client == client && _error != null) {
        setState(() => _error = null);
      }
      return result;
    } catch (error) {
      if (mounted && widget.client == client && session == _view.session) {
        setState(() {
          _error =
              error is PlatformException && error.code == 'conversation_stale'
              ? '对话已更新，请重试'
              : '操作未完成，请重试';
        });
      }
      return false;
    }
  }

  void _openSettings([
    AiChatSettingsSection section = AiChatSettingsSection.configuration,
  ]) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _settingsSection = section;
      _conversationsOpen = false;
    });
  }

  void _returnToChat() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _settingsSection = null;
      _conversationsOpen = false;
    });
  }

  Future<void> _conversationIntent(
    AiChatWindowOperation operation, [
    Map<String, Object?> args = const {},
  ]) async {
    final result = await _invoke(operation, args);
    if (result == false) {
      throw const AiProviderException('conversation', '对话操作未完成，请重试');
    }
  }

  Future<void> _send({bool enqueue = false}) async {
    if (_input.text.trim().toLowerCase() == '/permissions') {
      _input.clear();
      _permissionsMenu.open();
      return;
    }
    final uiSection = switch (_input.text.trim().toLowerCase()) {
      '/model' => AiChatSettingsSection.model,
      '/agent' => AiChatSettingsSection.instructions,
      _ => null,
    };
    if (uiSection != null) {
      _input.clear();
      _openSettings(uiSection);
      return;
    }
    final text = _input.text;
    if (_running && _view.privacy == null && !text.trimLeft().startsWith('/')) {
      if (text.trim().isEmpty || !_canSend) return;
      if (await _invoke(
                enqueue
                    ? AiChatWindowOperation.enqueue
                    : AiChatWindowOperation.steer,
                {'text': text},
              ) ==
              true &&
          _input.text == text)
        _input.clear();
      return;
    }
    final command = text.trimLeft().startsWith('/');
    final canCommand =
        widget.client.revision >= 0 &&
        !_view.loading &&
        !_view.saving &&
        !_commanding;
    if ((command ? !canCommand : !_canSend) ||
        (text.trim().isEmpty && _view.attachments.isEmpty)) {
      return;
    }
    final client = widget.client;
    final session = _view.session;
    final clarification = _view.privacy != null;
    setState(() {
      if (command) {
        _commanding = true;
      } else if (clarification) {
        _clarifying = true;
      } else {
        _sending = true;
      }
    });
    try {
      if (!await _flushDraft() ||
          !mounted ||
          client != widget.client ||
          session != _view.session ||
          _input.text != text) {
        return;
      }
      _submittedDraft = text;
      final result = await _invoke(AiChatWindowOperation.send, {'text': text});
      if (result is Map &&
          mounted &&
          widget.client == client &&
          session == _view.session) {
        final section = AiChatSettingsSection.values
            .where((item) => item.name == result['settingsSection'])
            .firstOrNull;
        if (section != null) {
          if (_input.text == text) _input.clear();
          _openSettings(section);
        }
      }
      if (result == true &&
          mounted &&
          widget.client == client &&
          session == _view.session &&
          _input.text == text) {
        _expectedDraft = null;
        if (_view.draft.isEmpty) _applyDraft('');
      }
    } finally {
      if (mounted && client == widget.client && session == _view.session) {
        if (_submittedDraft == text) _submittedDraft = null;
        setState(() {
          if (command) {
            _commanding = false;
          } else if (clarification) {
            _clarifying = false;
          } else {
            _sending = false;
          }
        });
      }
    }
  }

  Future<void> _dock() async {
    if (await _flushDraft() && mounted) {
      await _invoke(AiChatWindowOperation.dock);
    }
  }

  Future<Uint8List?> _readThumbnail(String id) async {
    final client = widget.client;
    final session = _view.session;
    final result = await client.invoke(
      AiChatWindowIntent(
        operation: AiChatWindowOperation.readAttachment,
        conversationId: session,
        arguments: {'id': id},
      ),
    );
    return mounted &&
            client == widget.client &&
            session == _view.session &&
            result is Uint8List
        ? result
        : null;
  }

  Future<bool> _pasteImage() async {
    if (_view.loading || _view.importingAttachments) return false;
    try {
      return await widget.client.invoke(
            AiChatWindowIntent(
              operation: AiChatWindowOperation.pasteImage,
              conversationId: _view.session,
            ),
          ) ==
          true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _attachmentIntent(String name, Map<String, Object?> args) async {
    final operation = AiChatWindowOperation.values
        .where((item) => item.name == name)
        .firstOrNull;
    if (operation != null) {
      await _invoke(operation, args);
    } else {
      setState(() => _error = '附件暂时无法添加，请重试');
    }
  }

  Future<Object?> _actionIntent(String name, Map<String, Object?> args) async {
    final operation = AiChatWindowOperation.values
        .where((item) => item.name == name)
        .firstOrNull;
    if (operation == null) {
      throw const AiProviderException('window_operation', '操作暂时无法完成，请重试');
    }
    final result = await _invoke(operation, args);
    if (result == false) {
      throw const AiProviderException('window_operation', '操作未完成，请重试');
    }
    return result;
  }

  Widget _message(AiChatEntry entry) {
    final content = _messages.resolve(
      entry,
      (uri) => unawaited(_openLink(uri)),
      thumbnails: _thumbnails,
    );
    if (entry.kind != AiChatEntryKind.user &&
        entry.kind != AiChatEntryKind.assistant) {
      return content;
    }
    final identified = entry.entryId.isNotEmpty;
    return AiChatMessageActions(
      key: ValueKey('ai-message-actions-${entry.entryId}'),
      entry: entry,
      enabled: _idle,
      onEdit: identified && entry.kind == AiChatEntryKind.user
          ? (text) async =>
                await _actionIntent('editUserMessage', {
                  'entryId': entry.entryId,
                  'text': text,
                }) ==
                true
          : null,
      onRegenerate:
          identified &&
              isAiChatFinalAssistant(_view.entries, entry, isRunning: _running)
          ? () async =>
                await _actionIntent('regenerate', {'entryId': entry.entryId}) ==
                true
          : null,
      onSelectVersion:
          identified &&
              (entry.kind == AiChatEntryKind.user ||
                  isAiChatFinalAssistant(
                    _view.entries,
                    entry,
                    isRunning: _running,
                  ))
          ? (index) => _actionIntent('selectMessageVersion', {
              'entryId': entry.entryId,
              'versionIndex': index,
            })
          : null,
      child: content,
    );
  }

  Future<void> _confirmPrivacy(AiChatPrivacyRequest request, bool allow) async {
    final result = await _invoke(AiChatWindowOperation.confirmPrivacy, {
      'id': request.id,
      'allow': allow,
    });
    if (result == false && mounted && _view.privacy?.id == request.id) {
      setState(() => _privacyAttempt++);
    }
  }

  Future<void> _openLink(Uri uri) async {
    if (uri.scheme == 'file') {
      final opened = await openAiLocalDocument(uri);
      if (!opened && mounted) {
        final target = _navigator.currentContext;
        if (target != null && target.mounted)
          showEcjtuFeedback(target, '文件无法打开，请检查文件位置');
      }
      return;
    }
    if (uri.scheme == 'assistant-download') {
      if (uri.pathSegments.length != 1 ||
          !{'workbook', 'school_calendar'}.contains(uri.host) ||
          !_downloads.add(uri))
        return;
      try {
        final path = await _invoke(AiChatWindowOperation.downloadDocument, {
          'kind': uri.host,
          'id': uri.pathSegments.single,
        });
        final target = _navigator.currentContext;
        if (path is String && path.isNotEmpty && target != null && target.mounted) {
          showEcjtuFeedback(target, '文件已下载');
        }
      } catch (_) {
        final target = _navigator.currentContext;
        if (mounted && target != null && target.mounted) {
          showEcjtuFeedback(target, '文件未能保存，请重试');
        }
      } finally {
        _downloads.remove(uri);
      }
      return;
    }
    if (!{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return;
    }
    try {
      if (widget.onOpenLink case final callback?) {
        await callback(uri);
      } else if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw const FormatException();
      }
    } catch (_) {
      final dialogContext = _navigator.currentContext;
      if (!mounted || dialogContext == null || !dialogContext.mounted) return;
      await showEcjtuDialog<void>(
        context: dialogContext,
        builder: (context) => AiChatDialogTheme(
          child: AiChatDialogViewport(
            child: EcjtuDialog(
              title: const Text('链接'),
              content: SelectableText(
                uri.toString(),
                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
              actions: [
                AiChatAction(
                  label: '关闭',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    widget.client.removeListener(_snapshotChanged);
    _input.removeListener(_draftChanged);
    _input.dispose();
    _scroll.dispose();
    _thumbnails.dispose();
    super.dispose();
  }

  ThemeData _themeFor(TargetPlatform platform) {
    // New theme extensions invalidate Markdown's inherited theme and reparse it.
    final font = _windowFont.value;
    final key = (_view.dark, _view.colorStyle, platform, font);
    if (_themeKey != key) {
      final brightness = _view.dark ? Brightness.dark : Brightness.light;
      _windowTheme = EcjtuDesktopTheme.apply(
        font == null
            ? (_view.dark ? EcjtuTheme.dark : EcjtuTheme.light)
            : EcjtuTheme.forDisplayFont(brightness, font),
        style: _view.colorStyle,
      ).copyWith(platform: platform);
      _themeKey = key;
    }
    return _windowTheme;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigator,
    themeAnimationDuration: Duration.zero,
    debugShowCheckedModeBanner: false,
    title: 'AI 聊天',
    scrollBehavior: const EcjtuScrollBehavior(),
    theme: _themeFor(Theme.of(context).platform),
    builder: (context, child) => ValueListenableBuilder<Size?>(
      valueListenable: widget.client.viewport,
      child: child,
      builder: (context, viewport, content) => EcjtuClientViewport(
        size: viewport,
        child: DefaultTextStyle(
          style: Theme.of(context).textTheme.bodyMedium!,
          child: AiChatTheme(
            child: ValueListenableBuilder<bool>(
              valueListenable: widget.client.maximized,
              builder: (context, maximized, _) => EcjtuIndependentWindowFrame(
                maximized: maximized,
                child: content!,
              ),
            ),
          ),
        ),
      ),
    ),
    home: AiChatOverlayTheme(
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final settings = _settingsSection == null
                  ? null
                  : AiChatSettingsDialog(
                      key: const ValueKey('ai-window-inline-settings'),
                      port: _settingsPort,
                      initialSection: _settingsSection!,
                      onBack: _returnToChat,
                      running: _running,
                      onStop: () => _invoke(AiChatWindowOperation.stop),
                    );
              final conversations = AiChatConversationListPage(
                sessions: _view.sessions,
                loading: _view.loading,
                historyError: _view.memoryError,
                workspaces: _view.supportsAgentMode
                    ? _view.workspaces
                    : const [],
                sessionModes: _view.sessionModes,
                sessionWorkspaces: _view.sessionWorkspaces,
                activeWorkspace: _view.workspace,
                runningSessions: _view.runningConversations,
                onMove: (id, path) => _conversationIntent(
                  AiChatWindowOperation.moveConversation,
                  {'id': id, 'path': path},
                ),
                selected: _view.session,
                enabled: !_view.loading && !_view.saving,
                onBack: _returnToChat,
                running: _running,
                onStop: () => _invoke(AiChatWindowOperation.stop),
                onNew: () async {
                  await _conversationIntent(
                    AiChatWindowOperation.newConversation,
                  );
                  _returnToChat();
                },
                onSelect: (id) async {
                  await _conversationIntent(
                    AiChatWindowOperation.selectConversation,
                    {'id': id},
                  );
                  _returnToChat();
                },
                onRename: (id, title) => _conversationIntent(
                  AiChatWindowOperation.renameConversation,
                  {'id': id, 'title': title},
                ),
                onDelete: (id) => _conversationIntent(
                  AiChatWindowOperation.deleteConversation,
                  {'id': id},
                ),
              );
              return AiChatSettingsOverlay(
                settings: settings,
                chat: AiChatConversationDrawer(
                  open: _conversationsOpen,
                  onClose: _returnToChat,
                  drawer: conversations,
                  chat: AiChatBackdrop(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AiChatHeaderBar(
                          chat: true,
                          settings: AiChatCompactAction(
                            tooltip: '设置',
                            icon: Icons.settings_outlined,
                            onPressed: _openSettings,
                          ),
                          leading: [
                            AiChatCompactAction(
                              tooltip: '对话记录',
                              icon: Icons.menu,
                              onPressed: () =>
                                  setState(() => _conversationsOpen = true),
                            ),
                          ],
                          title: Text(
                            _view.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w500),
                          ),
                          mode: _view.supportsAgentMode
                              ? AiChatModeControl(
                                  mode: _view.chatMode,
                                  workspace: _view.workspace,
                                  globalFiles: _view.globalFiles,
                                  showWorkspace: false,
                                  enabled: !_view.loading && !_view.saving,
                                  onMode: (mode) async {
                                    await _invoke(
                                      AiChatWindowOperation.setChatMode,
                                      {'mode': mode.name},
                                    );
                                  },
                                  onWorkspace: (path, global) async {
                                    await _invoke(
                                      AiChatWindowOperation.setWorkspace,
                                      {'path': path, 'global': global},
                                    );
                                  },
                                )
                              : null,
                          actions: [
                            AiChatCompactAction(
                              tooltip: '新对话',
                              icon: Icons.edit_square,
                              onPressed: !_view.loading && !_view.saving
                                  ? () => _invoke(
                                      AiChatWindowOperation.newConversation,
                                    )
                                  : null,
                            ),
                            AiChatCompactAction(
                              key: const ValueKey('ai-window-dock'),
                              tooltip: '返回侧栏',
                              icon: Icons.vertical_split_outlined,
                              onPressed: _dock,
                            ),
                          ],
                        ),
                        for (final error in [
                          _view.memoryError,
                          _view.configurationError,
                          _error,
                        ])
                          if (error != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              child: Text(
                                error,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                        if (widget.client.revision < 0)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: AiChatCompactAction(
                              tooltip: '重新连接',
                              label: '重新连接',
                              icon: Icons.refresh,
                              onPressed: _initialize,
                            ),
                          ),
                        Expanded(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: aiChatReadingWidth,
                              ),
                              child: _timeline(context),
                            ),
                          ),
                        ),
                        if (widget.client.state['actionRequest']
                            case final Map request)
                          AiChatActionConfirmation(
                            request: AiActionApprovalRequest.fromJson(request),
                            onTransfer:(model,full)=>_invoke(AiChatWindowOperation.confirmAction,
                              {'id':request['id'],'allow':true,'model':model,'full':full}),
                            onConfirm: (allow) => _invoke(
                              AiChatWindowOperation.confirmAction,
                              {'id': request['id'], 'allow': allow},
                            ),
                          ),
                        AiChatFileChangesBar(
                          key: ValueKey('file-changes-${_view.session}'),
                          entries: _view.entries,
                          onOpenLink: (uri) => unawaited(_openLink(uri)),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: aiChatReadingWidth - 32,
                              ),
                              child: AiChatCommandOverlay(
                                input: _input,
                                onExecute: _send,
                                canSend: _canSend,
                                builder: (context, focus) => _composer(
                                  context,
                                  focus,
                                  bounds.maxHeight < 420,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _timeline(BuildContext context) {
    final entries = _view.entries;
    _messages.retain(entries);
    final items = buildAiChatTimelineItems(entries, isRunning: _running);
    final privacy = _view.privacy;
    final showStatus =
        _running &&
        privacy == null &&
        !items.any((item) => item.isGroup && item.isOpen) &&
        !entries.any((entry) => entry.isPending) &&
        (entries.isEmpty || entries.last.kind != AiChatEntryKind.assistant);
    if (entries.isEmpty && !_running && privacy == null) {
      return Center(
        child: Text(
          _view.loading ? '正在读取对话…' : '想先聊些什么？',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    final count = items.length + (privacy != null || showStatus ? 1 : 0);
    final itemIndices = <Key, int>{
      for (var index = 0; index < items.length; index++)
        ValueKey('ai-window-item-${_view.session}:${items[index].index}'):
            index,
    };
    return AiChatTimeline(
      controller: _scroll,
      latestFirst:true,
      listKey: PageStorageKey('ai-window-timeline-${_view.session}'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      itemCount: count,
      findChildIndexCallback: (key) => itemIndices[key],
      itemBuilder: (context, index) {
        if (index == items.length) {
          return privacy != null
              ? AiChatPrivacyConfirmation(
                  key: ValueKey(
                    'ai-window-privacy-${privacy.id}-$_privacyAttempt',
                  ),
                  request: privacy,
                  onConfirm: (allow) =>
                      unawaited(_confirmPrivacy(privacy, allow)),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 1.4),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '正在处理…',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                );
        }
        final item = items[index];
        final id = '${_view.session}:${item.index}';
        final activity =
            item.isGroup || item.entry?.kind == AiChatEntryKind.notice;
        return Padding(
          key: ValueKey('ai-window-item-$id'),
          padding: EdgeInsets.only(bottom: activity ? 4 : 20),
          child: item.isGroup
              ? AiChatActivityGroup(
                  key: ValueKey('ai-window-activity-$id'),
                  item: item,
                  expansion: _expansions.putIfAbsent(
                    id,
                    AiChatActivityExpansion.new,
                  ),
                  isRunning: _running && item.isOpen,
                  onOpenLink: (uri) => unawaited(_openLink(uri)),
                )
              : _message(item.entry!),
        );
      },
    );
  }

  Widget _composer(BuildContext context, FocusNode focus, bool short) {
    final colors = Theme.of(context).colorScheme;
    final platform = Theme.of(context).platform;
    return AiChatImagePasteScope(
      onPasteImage: _pasteImage,
      child: AiChatSurface(
        key: const ValueKey('ai-composer-panel'),
        composer: true,
        padding: const EdgeInsets.fromLTRB(11, 6, 11, 8),

        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_view.supportsAgentMode && _view.chatMode == AiChatMode.agent)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _modeControl(showMode: false),
              ),
            AiChatAttachmentTray(
              attachments: _view.attachments,
              thumbnails: _thumbnails,
              onRemove: !_view.loading && !_view.importingAttachments
                  ? (id) => _attachmentIntent('removeAttachment', {'id': id})
                  : null,
            ),
            if (_view.attachmentError case final error?)
              Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  error,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            EcjtuChatComposer(
              followCaret: true,
              controller: _input,
              focusNode: focus,
              contentInsertionConfiguration: ContentInsertionConfiguration(
                allowedMimeTypes: const [
                  'image/png',
                  'image/jpeg',
                  'image/gif',
                  'image/webp',
                ],
                onContentInserted: (content) {
                  final bytes = content.data;
                  if (!_view.loading &&
                      !_view.importingAttachments &&
                      bytes != null) {
                    _invoke(AiChatWindowOperation.insertImage, {
                      'bytes': bytes,
                    });
                  }
                },
              ),
              contextMenuBuilder: (context, editable) =>
                  aiImagePasteContextMenu(
                    context,
                    editable,
                    onPasteImage: _pasteImage,
                  ),
              fieldKey: const ValueKey('ai-chat-input'),
              maxLines: short ? 2 : 5,
              onSubmit: _canSend ? _send : null,
              textInputAction:
                  {
                    TargetPlatform.android,
                    TargetPlatform.iOS,
                  }.contains(platform)
                  ? TextInputAction.send
                  : TextInputAction.newline,
              onSubmitted: _canSend
                  ? (_) {
                      if (!_input.value.composing.isValid ||
                          _input.value.composing.isCollapsed) {
                        unawaited(_send());
                      }
                    }
                  : null,
              inputDecoration: aiChatInputDecoration(context),
              sendAction: const SizedBox.shrink(),
              footer: LayoutBuilder(
                builder: (context, bounds) {
                  final compact =
                      bounds.maxWidth < 560 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.3;
                  return AiChatComposerToolbar(
                    attachment: AiChatAttachmentButton(
                      working: _view.importingAttachments,
                      onPick: !_view.loading && !_view.importingAttachments
                          ? (imagesOnly) => _attachmentIntent(
                              'pickAttachments',
                              {'imagesOnly': imagesOnly},
                            )
                          : null,
                    ),
                    permissions: _view.chatMode == AiChatMode.agent
                        ? AiChatPermissionsPopover(
                            key: const ValueKey('ai-permissions'),
                            mode: _view.permission,
                            compact: compact,
                            menuController: _permissionsMenu,
                            enabled: !_view.loading,
                            onSelect: (mode) => _actionIntent(
                              'setPermissionMode',
                              {'mode': mode.name},
                            ),
                          )
                        : null,
                    contextIndicator: AiChatContextIndicator(
                      key: const ValueKey('ai-context'),
                      used: _view.contextTokens,
                      usage: _view.usage,
                      limit: _view.contextLimit,
                      onConfigure: () =>
                          _openSettings(AiChatSettingsSection.context),
                    ),
                    contextHasMetrics:
                        _view.usage.tokensPerSecond != null ||
                        _view.usage.cacheHitRate != null,
                    model: AiChatModelPopover(
                      combinedMenu: true,
                      key: const ValueKey('ai-model-picker'),
                      model: _view.model,
                      effort: _view.effort,
                      supportedEfforts: _view.supportedEfforts,
                      models: _view.models,
                      services: _view.services,
                      serviceId: _view.serviceId,
                      loadChoices: () async {
                        final snapshot = await _settingsPort.read();
                        final groups = await Future.wait([
                          for (final service in snapshot.services)
                            () async {
                              final models = await _settingsPort
                                  .loadConfiguredModels(service.configuration);
                              return [
                                for (final model in {
                                  ...models,
                                  if (service.configuration.model.isNotEmpty)
                                    service.configuration.model,
                                })
                                  (
                                    serviceId: service.id,
                                    serviceName: service.name,
                                    model: model,
                                  ),
                              ];
                            }(),
                        ]);
                        return [for (final group in groups) ...group];
                      },
                      onSelectChoice: (serviceId, model) async {
                        final result = await _invoke(
                          AiChatWindowOperation.changeModel,
                          {'serviceId': serviceId, 'model': model},
                        );
                        if (result == false)
                          throw const AiProviderException(
                            'model_selection',
                            '选择未保存，请重试',
                          );
                      },
                      onSelectService: _settingsPort is AiChatServicesPort
                          ? (_settingsPort as AiChatServicesPort).selectService
                          : null,
                      enabled: _idle,
                      onSelectModel: (model) async {
                        final result = await _invoke(
                          AiChatWindowOperation.changeModel,
                          {'model': model},
                        );
                        if (result == false) {
                          throw const AiProviderException(
                            'model_selection',
                            '选择未保存，请重试',
                          );
                        }
                      },
                      onSelectEffort: (effort) async {
                        final result = await _invoke(
                          AiChatWindowOperation.changeReasoning,
                          {'reasoningEffort': effort.name},
                        );
                        if (result == false) {
                          throw const AiProviderException(
                            'reasoning_selection',
                            '选择未保存，请重试',
                          );
                        }
                      },
                    ),
                    taskActions: [
                      if (_running && _view.privacy == null)
                        AiChatCompactAction(
                          key: const ValueKey('ai-steer'),
                          tooltip: '补充当前任务',
                          label: '引导',
                          showTooltip: false,
                          onPressed: !_canSend
                              ? null
                              : () async {
                                  final text = _input.text;
                                  if (await _invoke(
                                            AiChatWindowOperation.steer,
                                            {'text': text},
                                          ) ==
                                          true &&
                                      _input.text == text)
                                    _input.clear();
                                },
                        ),
                      if (_running && _view.privacy == null)
                        AiChatCompactAction(
                          tooltip: '排队发送',
                          label: '排队',
                          showTooltip: false,
                          icon: Icons.send_outlined,
                          onPressed: _canSend
                              ? () => _send(enqueue: true)
                              : null,
                        ),
                      if (_view.privacy != null)
                        AiChatCompactAction(
                          tooltip: '发送补充说明',
                          icon: Icons.send_outlined,
                          onPressed: _canSend ? _send : null,
                        ),
                    ],
                    send: AiChatSendButton(
                      busy: _running,
                      onPressed: _running
                          ? () => _invoke(AiChatWindowOperation.stop)
                          : _canSend
                          ? _send
                          : null,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeControl({
    bool showMode = true,
    bool showWorkspace = true,
    bool? enabled,
  }) => AiChatModeControl(
    mode: _view.chatMode,
    workspace: _view.workspace,
    workspaces: _view.workspaces,
    globalFiles: _view.globalFiles,
    showMode: showMode,
    showWorkspace: showWorkspace,
    enabled: enabled ?? _idle,
    onMode: (mode) async {
      await _invoke(AiChatWindowOperation.setChatMode, {'mode': mode.name});
    },
    onWorkspace: (path, global) async {
      await _invoke(AiChatWindowOperation.setWorkspace, {
        'path': path,
        'global': global,
      });
    },
  );
}

class _WindowSnapshot {
  _WindowSnapshot(Map<String, Object?> state, {_WindowSnapshot? previous})
    : session = state['conversationId'] as String?,
      title = state['title'] as String? ?? '新对话',
      rawEntries = (state['entries'] as List? ?? const [])
          .whereType<Map>()
          .toList(),
      sessions = [
        for (final session
            in (state['sessions'] as List? ?? const []).whereType<Map>())
          (id: session['id'] as String, title: session['title'] as String),
      ],
      sessionModes = {
        for (final session
            in (state['sessions'] as List? ?? const []).whereType<Map>())
          session['id'] as String: session['mode'] == 'agent'
              ? AiChatMode.agent
              : AiChatMode.chat,
      },
      workspaceSessions = [
        for (final session
            in (state['workspaceSessions'] as List? ??
                    state['sessions'] as List? ??
                    const [])
                .whereType<Map>())
          (id: session['id'] as String, title: session['title'] as String),
      ],
      sessionWorkspaces = {
        for (final session
            in (state['workspaceSessions'] as List? ??
                    state['sessions'] as List? ??
                    const [])
                .whereType<Map>())
          session['id'] as String:
              session['workspace'] as String? ??
              state['workspace'] as String? ??
              '',
      },
      runningConversations =
          (state['runningConversations'] as List? ?? const [])
              .whereType<String>()
              .toSet(),
      busy = state['busy'] == true,
      loading = state['loading'] == true,
      saving = state['saving'] == true,
      dark = state['dark'] == true,
      colorStyle = DesktopColorStyleDetails.fromStorage(
        state['colorStyle'] as String?,
      ),
      model = state['model'] as String? ?? '',
      serviceId = state['serviceId'] as String? ?? '',
      services = [
        for (final s in (state['services'] as List? ?? const []).take(32))
          if (s is Map && s['id'] is String && s['name'] is String)
            (id: s['id'] as String, name: s['name'] as String),
      ],
      models = (state['models'] as List? ?? const [])
          .whereType<String>()
          .toList(),
      effort =
          AiReasoningEffort.values
              .where((effort) => effort.name == state['reasoningEffort'])
              .firstOrNull ??
          AiReasoningEffort.off,
      supportedEfforts = aiReasoningLevelsFromJson(
        state['supportedReasoningEfforts'],
      ),
      permission = ChatPermissionMode.fromName(state['permissionMode']),
      chatMode = state['chatMode'] == 'agent'
          ? AiChatMode.agent
          : AiChatMode.chat,
      workspace = state['workspace'] as String? ?? '',
      workspaces = (state['workspaces'] as List? ?? const [])
          .whereType<String>()
          .toList(),
      globalFiles = state['globalFiles'] == true,
      supportsAgentMode = state['supportsAgentMode'] == true,
      contextTokens = state['contextTokens'] as int? ?? 0,
      contextLimit = state['contextLimit'] as int? ?? 0,
      usage = AiChatUsageSummary.fromJson(
        state['usageSummary'] as Map? ?? const {},
      ),
      memoryError = state['memoryError'] as String?,
      configurationError = state['configurationError'] as String?,
      draft = state['draft'] as String? ?? '',
      importingAttachments = state['importingAttachments'] == true,
      attachmentError = state['attachmentError'] as String?,
      attachments = [
        for (final item
            in (state['stagedAttachments'] as List? ?? const []).take(6))
          if (item is Map) AiAttachmentSummary.fromJson(item),
      ],
      privacy = switch (state['privacyRequest']) {
        final Map request => AiChatPrivacyRequest(
          id: request['id'] as int,
          group: request['group'] as String,
          label: request['label'] as String,
        ),
        _ => null,
      } {
    entries = [
      for (var i = 0; i < rawEntries.length; i++)
        if (previous != null &&
            previous.session == session &&
            i < previous.entries.length &&
            _sameSnapshotEntry(previous.rawEntries[i], rawEntries[i]))
          previous.entries[i]
        else
          AiChatEntry.fromJson(rawEntries[i]),
    ];
  }

  final String? session;
  final String title, model, draft, serviceId;
  final List<({String id, String name})> services;
  final String? memoryError, configurationError;
  late final List<AiChatEntry> entries;
  final List<Map> rawEntries;
  final List<String> models;
  final List<({String id, String title})> sessions;
  final List<AiChatConversationItem> workspaceSessions;
  final Map<String, String> sessionWorkspaces;
  final Map<String, AiChatMode> sessionModes;
  final Set<String> runningConversations;
  final bool busy, loading, saving, dark;
  final DesktopColorStyle colorStyle;
  final AiReasoningEffort effort;
  final List<AiReasoningEffort> supportedEfforts;
  final ChatPermissionMode permission;
  final AiChatMode chatMode;
  final String workspace;
  final List<String> workspaces;
  final bool globalFiles, supportsAgentMode;
  final int contextTokens, contextLimit;
  final AiChatUsageSummary usage;
  final AiChatPrivacyRequest? privacy;
  final List<AiAttachmentSummary> attachments;
  final bool importingAttachments;
  final String? attachmentError;
}

bool _sameSnapshotEntry(Map previous, Map next) {
  // Bound comparisons; a large changed result is never scanned on every tick.
  var remaining = 256;
  bool same(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (--remaining < 0) return false;
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.entries.every(
            (entry) =>
                b.containsKey(entry.key) && same(entry.value, b[entry.key]),
          );
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!same(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  return same(previous, next);
}
