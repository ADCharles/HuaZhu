import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import '../../widgets/ios_glass.dart';
import '../../platform/ios_platform.dart';
import 'package:huazhu/widgets/ecjtu_feedback.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show LocalBackdropScope, NativeBackdropStack;
import '../../theme/source_han_fonts.dart';
import '../../widgets/mobile_sheet.dart';
import '../../widgets/ecjtu_back_gesture.dart';
import '../../widgets/ecjtu_swipe_back.dart';
import '../../widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoIcons;
import '../../widgets/mobile_chrome_button.dart';
import '../../widgets/ecjtu_mobile_shell.dart' show EcjtuMobileHeader;
import 'chat_ui_widgets.dart';
import 'composer_popover.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../widgets/ecjtu_widgets.dart';
import '../../theme/ecjtu_glass.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_back_to_top.dart';
import '../../widgets/ecjtu_desktop_shell.dart';
import 'ai_bridge.dart';
import 'chat_controller.dart';
import 'chat_conversations_dialog.dart';
import 'chat_conversation_drawer.dart';
import 'chat_dialog.dart';
import 'chat_models.dart';
import 'chat_file_link.dart';
import 'chat_file_changes.dart';
import 'chat_settings_dialog.dart';
import 'chat_settings_overlay.dart';
import 'chat_settings_local_adapter.dart';
import 'chat_attachment_tray.dart';
import 'chat_attachment_thumbnail_cache.dart';
import 'chat_clipboard.dart';
import 'provider_models.dart';
import 'chat_activity_row.dart';
import 'chat_activity_group.dart';
import 'chat_privacy_confirmation.dart';
import 'chat_action_confirmation.dart';
import 'chat_composer_panel.dart';
import 'chat_mode_control.dart';
import 'chat_timeline.dart';
import 'chat_command_overlay.dart';
import 'chat_message_actions.dart';
import 'chat_markdown_body.dart';

export 'chat_controller.dart';
export 'provider_models.dart';

class AiChatPage extends StatefulWidget {
  const AiChatPage({
    super.key,
    required this.bridge,
    this.onBack,
    this.backTitle = '返回工作台',
    this.controller,
    this.onPermissionModeChanged,
    this.onOpenLink,
    this.docked = false,
    this.draftController,
    this.onDetach,
    this.onMergeWithBrowser,
    this.onSeparatePane,
    this.onPasteImage,
    this.onContentInserted,
    this.onFirstLayoutReady,
    this.onFloat,
  });

  final AiBridge bridge;
  final VoidCallback? onFloat;
  final VoidCallback? onFirstLayoutReady;
  final VoidCallback? onBack;
  final String backTitle;
  final AiChatController? controller;
  final ValueChanged<ChatPermissionMode>? onPermissionModeChanged;
  final Future<void> Function(Uri)? onOpenLink;
  final bool docked;
  final TextEditingController? draftController;
  final VoidCallback? onDetach;
  final VoidCallback? onMergeWithBrowser, onSeparatePane;
  final Future<bool> Function()? onPasteImage;
  final ValueChanged<KeyboardInsertedContent>? onContentInserted;

  @override
  State<AiChatPage> createState() => AiChatPageState();
}

class AiChatPageState extends State<AiChatPage> with WidgetsBindingObserver {
  late AiChatController _controller;
  late TextEditingController _input;
  late bool _ownsInput;
  Offset? _dragStart;
  Offset? _dragPosition;
  final _scroll = ScrollController(keepScrollOffset: true);
  final _composerScene = GlobalKey();
  final _timelineSource = GlobalKey();
  String? _lastSession;
  AiChatSettingsSection? _settingsSection;
  bool _conversationsOpen = false;
  final _permissionsMenu = MenuController();
  final _activityExpansions = <String, AiChatActivityExpansion>{};
  final _messages = AiChatMessageCache();
  final _downloads = <Uri>{};
  late AiChatAttachmentThumbnailCache _thumbnails;
  bool _initialLayoutReported = false;
  bool _composerReady = !EcjtuTextField.usesUIKit;
  bool _layoutProbeScheduled = false;
  bool _timelineDirty = true;
  Widget? _conversationBody;
  bool? _shortBody;
  final _historyPortal = OverlayPortalController();
  Widget? _historyBody;
  bool _settingsSheetOpen = false;
  bool _historyDirty = true;
  bool _historyHadDraft = false;

  // Controller notifications can arrive throughout a reply. Keep an idle
  // preparation dormant and reconcile it on open, including unsent edits.
  Widget _historyForDrawer() {
    if (!_settingsSheetOpen && _conversationsOpen &&
        (_historyDirty || _historyHadDraft != _input.text.trim().isNotEmpty)) {
      _historyBody = null;
    }
    return _historyBody ??= Builder(
      builder: (_) {
        _prepareTimeline();
        _historyDirty = false;
        _historyHadDraft = _input.text.trim().isNotEmpty;
        return AiChatConversationsDialog(
          hasDraft: _historyHadDraft,
          hasEntries: _timelineEntries.isNotEmpty,
          onSettings: _settings,
          controller: _controller,
          onBack: _returnToChat,
        );
      },
    );
  }

  Widget _bodyForHeight(bool short) {
    if (_shortBody != short) _conversationBody = null;
    _shortBody = short;
    return _conversationBody ??= Builder(
      builder: (context) => _chat(context, false, short),
    );
  }

  List<AiChatEntry> _timelineEntries = const [];
  List<AiChatTimelineItem> _timelineItems = const [];
  Map<Key, int>? _messageIndices;
  bool? _timelineRunning;
  Object? _timelineKey;
  Widget? _timelineBody;
  Widget? _fileChanges;
  Object? _layoutKey;
  Widget? _chatLayout;

  void _prepareTimeline() {
    if (!_timelineDirty) return;
    final entries = _controller.entries;
    final running = _controller.busy;
    _timelineDirty = false;
    if (running == _timelineRunning &&
        entries.length == _timelineEntries.length) {
      var firstChange = 0;
      while (firstChange < entries.length &&
          identical(entries[firstChange], _timelineEntries[firstChange])) {
        firstChange++;
      }
      if (firstChange == entries.length) return;
      // Keep the sliver delegate and its index map while only the pending
      // assistant row changes. A grouped reply has no standalone row.
      final previous = _timelineEntries.last;
      final next = entries.last;
      if (firstChange == entries.length - 1 &&
          previous.kind == AiChatEntryKind.assistant &&
          previous.isPending &&
          next.kind == AiChatEntryKind.assistant &&
          next.isPending &&
          next.entryId == previous.entryId &&
          _timelineItems.last.index == firstChange &&
          !_timelineItems.last.isGroup) {
        if (!identical(previous.fileChanges, next.fileChanges)) {
          _fileChanges = null;
        }
        _messages._remove(previous);
        _timelineEntries = entries;
        return;
      }
    }
    _timelineRunning = running;
    _timelineEntries = entries;
    _messages.retain(entries);
    _fileChanges = null;
    _messageIndices = null;
    _timelineItems = buildAiChatTimelineItems(entries, isRunning: running);
  }

  void _probeInitialLayout() {
    if (_initialLayoutReported ||
        _layoutProbeScheduled ||
        widget.onFirstLayoutReady == null) {
      return;
    }
    _layoutProbeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _layoutProbeScheduled = false;
      if (!mounted || _initialLayoutReported) return;
      if (!_composerReady) return;
      _initialLayoutReported = true;
      widget.onFirstLayoutReady?.call();
    });
  }

  @override
  void initState() {
    super.initState();
    _ownsInput = widget.draftController == null;
    _input = widget.draftController ?? TextEditingController();
    _attach();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _controller.setForeground(
      state == null || state == AppLifecycleState.resumed,
    );
    _probeInitialLayout();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _controller.setForeground(state == AppLifecycleState.resumed);
  }

  void _attach() {
    _historyBody = null;
    _timelineDirty = true;
    _timelineRunning = null;
    assert(
      widget.controller == null ||
          identical(widget.controller!.bridge, widget.bridge),
    );
    _controller =
        widget.controller ??
        AiChatController(
          bridge: widget.bridge,
          onPermissionModeChanged: widget.onPermissionModeChanged,
        );
    _controller.bindDraft(_input);
    _lastSession = _controller.activeSessionId;
    _messages.clear();
    _thumbnails = AiChatAttachmentThumbnailCache(
      (id) => _controller.readAttachmentBytes(id),
    );
    _controller.addListener(_chatChanged);
  }

  void _chatChanged() {
    _conversationBody = null;
    _historyDirty = true;
    if (_controller.loading && !_settingsSheetOpen) _historyBody = null;
    _timelineDirty = true;
    _probeInitialLayout();
    if (_lastSession == _controller.activeSessionId) return;
    _historyBody = null;
    _lastSession = _controller.activeSessionId;
    _timelineRunning = null;
    _settingsSection = null;
    _conversationsOpen = false;
    _messages.clear();
    _thumbnails.clear();
  }

  @override
  void didUpdateWidget(AiChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _conversationBody = null;
    if (oldWidget.draftController != widget.draftController) {
      final previous = _input;
      final owned = _ownsInput;
      _ownsInput = widget.draftController == null;
      _input =
          widget.draftController ??
          TextEditingController.fromValue(previous.value);
      _controller.unbindDraft(previous);
      _controller.bindDraft(_input);
      if (owned) previous.dispose();
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.bridge != widget.bridge) {
      _controller.removeListener(_chatChanged);
      _controller.unbindDraft(_input);
      _thumbnails.dispose();
      if (oldWidget.controller == null) _controller.dispose();
      _activityExpansions.clear();
      _messages.clear();
      _attach();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_chatChanged);
    if (widget.controller == null) _controller.dispose();
    if (_ownsInput) {
      _controller.unbindDraft(_input);
      _input.dispose();
    }
    _scroll.dispose();
    _thumbnails.dispose();
    super.dispose();
  }

  void openHistory() {
    if (_conversationsOpen || _settingsSection != null) return;
    FocusScope.of(context).unfocus();
    if (EcjtuMetrics.phoneLayout(context)) _historyPortal.show();
    setState(() => _conversationsOpen = true);
  }

  void _back() {
    if (_settingsSection != null || _conversationsOpen) {
      _returnToChat();
      return;
    }
    if (widget.onBack case final callback?) {
      callback();
    } else {
      Navigator.maybePop(context);
    }
  }

  bool get _canDetach =>
      widget.onDetach != null &&
      !{
        TargetPlatform.android,
        TargetPlatform.iOS,
      }.contains(Theme.of(context).platform);

  void _finishDetachDrag() {
    final start = _dragStart;
    final position = _dragPosition;
    _dragStart = null;
    _dragPosition = null;
    final box = context.findRenderObject();
    if (!_canDetach || start == null || position == null || box is! RenderBox) {
      return;
    }
    final bounds = box.localToGlobal(Offset.zero) & box.size;
    if ((position - start).distance >= 48 && !bounds.contains(position)) {
      widget.onDetach?.call();
    }
  }

  Future<void> _settings({
    AiChatSettingsSection section = AiChatSettingsSection.configuration,
  }) async {
    final controller = _controller;
    await controller.initialConfigurationLoaded;
    if (!mounted || !identical(controller, _controller)) return;
    dismissEcjtuPopup();
    FocusScope.of(context).unfocus();
    if (widget.docked && EcjtuMetrics.phoneLayout(context) &&
        (Theme.of(context).platform == TargetPlatform.android ||
         Theme.of(context).platform == TargetPlatform.iOS)) {
      if (_settingsSheetOpen) return;
      _settingsSheetOpen = true;
      try {
        await showMobileSheet<void>(
          context: context,
          builder: (sheet) => AiChatSettingsDialog(
            port: AiChatLocalSettingsAdapter(controller),
            initialSection: section,
            onBack: () => Navigator.of(sheet).maybePop(),
            running: controller.busy,
            onStop: controller.cancel,
          ),
        );
      } finally {
        _settingsSheetOpen = false;
        if (mounted && _conversationsOpen && _historyDirty) {
          setState(() => _historyBody = null);
        }
      }
      return;
    }
    setState(() {
      _settingsSection = section;
      _conversationsOpen = false;
    });
  }

  void _returnToChat() {
    dismissEcjtuPopup();
    FocusScope.of(context).unfocus();
    setState(() {
      _settingsSection = null;
      _conversationsOpen = false;
    });
  }

  Future<void> _send({bool enqueue = false}) async {
    final input = _input.text;
    final command = await _controller.executeCommand(
      input,
      onOpenSettings: (target) => target == AiChatCommandTarget.permissions
          ? _permissions()
          : _settings(
              section: switch (target) {
                AiChatCommandTarget.agent => AiChatSettingsSection.instructions,
                AiChatCommandTarget.permissions =>
                  AiChatSettingsSection.permissions,
                _ => AiChatSettingsSection.model,
              },
            ),
    );
    if (!mounted) return;
    if (command != null) {
      if (command.clearInput && _input.text == input) _input.clear();
      return;
    }
    if (_controller.privacyRequest != null) {
      final accepted = await _controller.send(input);
      if (mounted && accepted && _input.text == input) _input.clear();
      return;
    }
    if (_controller.busy) {
      final accepted = await (enqueue
          ? _controller.queue(input)
          : _controller.steer(input));
      if (mounted && accepted && _input.text == input) _input.clear();
      return;
    }
    final future = _controller.send(input);
    if (_controller.busy && _input.text == input) _input.clear();
    await future;
  }

  Future<void> _permissions() async => _permissionsMenu.open();

  Future<void> _openLink(Uri uri) async {
    if (uri.scheme == 'file') {
      final opened = await openAiLocalDocument(uri);
      if (!opened && mounted) {
        final target = context;
        if (target.mounted) {
          showEcjtuFeedback(target, '文件无法打开，请检查文件位置');
        }
      }
      return;
    }
    if (uri.scheme == 'assistant-download') {
      if (uri.pathSegments.length != 1 ||
          !{'workbook', 'school_calendar'}.contains(uri.host) ||
          !_downloads.add(uri)) {
        return;
      }
      try {
        final save = _controller.bridge.downloadDocument;
        if (save == null) throw const FormatException();
        final path = await save(uri.host, uri.pathSegments.single);
        if (mounted && path != null && path.isNotEmpty) {
          showEcjtuFeedback(context, '文件已下载');
        }
      } catch (_) {
        if (mounted) {
          showEcjtuFeedback(context, '文件未能保存，请重试');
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
      if (!mounted) return;
      await showEcjtuDialog<void>(
        context: context,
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
  Widget build(BuildContext context) => EcjtuBackToTopBlock.wrap(
    AiChatOverlayTheme(
      child: EcjtuSwipeBack(
        onBack: _back,
        usePaneMotion: _settingsSection == null && !_conversationsOpen,
        useParentMotion: false,
        child: ComposerMenuHost(
          canPop:
              _settingsSection == null &&
              !_conversationsOpen &&
              !(widget.docked &&
                  widget.onBack != null &&
                  (Theme.of(context).platform == TargetPlatform.android ||
                      Theme.of(context).platform == TargetPlatform.iOS) &&
                  EcjtuNavigationActivity.of(context)),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && EcjtuNavigationActivity.of(context)) {
              _back();
              return;
            }
            if (didPop && widget.controller == null) _controller.cancel();
          },
          child: Scaffold(
            // 设置页顶部与标题栏同色，避免状态栏和标题栏之间露出
            // Scaffold 的白色底形成一条白线；聊天页保持原底色。
            backgroundColor: EcjtuMetrics.phoneLayout(context)
                ? (_settingsSection != null
                      ? EcjtuGlass.of(context).panel
                      : EcjtuGlass.of(context).content)
                : null,
            body: SafeArea(
              // 停靠侧栏的外层已经处理过状态栏；这里再加一次会在
              // 状态栏和标题栏之间露出一条白底。
              top: !widget.docked,
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) => LayoutBuilder(
                  builder: (context, constraints) {
                    return AiChatSettingsOverlay(
                      settings: _settingsSection == null
                          ? null
                          : AiChatSettingsDialog(
                              key: const ValueKey('ai-inline-settings-page'),
                              port: AiChatLocalSettingsAdapter(_controller),
                              initialSection: _settingsSection!,
                              onBack: _returnToChat,
                              running: _controller.busy,
                              onStop: _controller.cancel,
                            ),
                      chat: AiChatConversationDrawer(
                        open: _conversationsOpen,
                        covered: _settingsSection != null,
                        onClose: _returnToChat,
                        portal: _historyPortal,
                        prewarm: !_controller.loading,
                        toolbarFloatEnabled: widget.docked && EcjtuMetrics.phoneLayout(context)
                            ? widget.onFloat != null
                            : null,
                        drawer: _historyForDrawer(),
                        chat: _bodyForHeight(constraints.maxHeight < 420),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _chat(BuildContext context, bool sidebar, bool short) {
    _prepareTimeline();
    final entries = _timelineEntries;
    final items = _timelineItems;
    final running = _controller.busy;
    final session = _controller.activeSessionId;
    final privacyRequest = _controller.privacyRequest;
    final showStatus =
        running &&
        privacyRequest == null &&
        (entries.isEmpty || entries.last.kind != AiChatEntryKind.assistant) &&
        !entries.any((entry) => entry.isPending) &&
        !items.any((item) => item.isGroup && item.isOpen);
    final count =
        items.length +
        (entries.isEmpty ? 1 : 0) +
        (showStatus ? 1 : 0) +
        (privacyRequest == null ? 0 : 1);
    int? indexFor(Key key) {
      if (privacyRequest != null &&
          key == ValueKey('$session:privacy:${privacyRequest.id}')) {
        return count - 1;
      }
      if (showStatus && key == ValueKey('$session:status')) return items.length;
      final indices = _messageIndices ??= <Key, int>{
        for (var index = 0; index < items.length; index++)
          ValueKey(
            '$session:${items[index].isGroup ? 'activity' : 'entry'}:${items[index].index}',
          ): index,
      };
      return indices[key];
    }

    final idle = !_controller.loading && !running && !_controller.saving;
    final title = _controller.activeConversationTitle;
    final floating =
        widget.docked &&
        EcjtuMetrics.phoneLayout(context) &&
        (Theme.of(context).platform == TargetPlatform.android ||
            Theme.of(context).platform == TargetPlatform.iOS);
    final overlayHeader =
        floating &&
        _controller.memoryError == null &&
        _controller.configurationError == null;
    const headerHeight =
        EcjtuMobileHeader.topGap + EcjtuMobileHeader.toolbarExtent;
    final empty = entries.isEmpty && !running && privacyRequest == null;
    Widget timeline(BuildContext context) => Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: aiChatReadingWidth),
                child: empty
                    ? EcjtuMetrics.phoneLayout(context) ?
                       Padding(
                         padding: EdgeInsets.only(
                           top: overlayHeader ? headerHeight : 0,
                           bottom: floating ? MediaQuery.paddingOf(context).bottom : 0,
                         ),
                         child: Center(child:Opacity(opacity:.22,child:EcjtuIcon('huazhu_mark_mobile.svg',size:86,color:EcjtuGlass.of(context).text))),
                       ) :
                       Center(
                        child: Text(
                          '想先聊些什么？',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      )
                    : AiChatTimeline(
                        controller: _scroll,
                        latestFirst: true,
                        padding: EdgeInsets.fromLTRB(
                          widget.docked ? 16 : 24,
                          overlayHeader ? headerHeight + 12 : 12,
                          widget.docked ? 16 : 24,
                          12 + (floating ? MediaQuery.paddingOf(context).bottom : 0),
                        ),
                        listKey: PageStorageKey('ai-timeline-$session'),
                        itemCount: count,
                        findChildIndexCallback: indexFor,
                        itemBuilder: (context, index) {
                          final Widget content;
                          if (index == count - 1 && privacyRequest != null) {
                            content = AiChatPrivacyConfirmation(
                              key: ValueKey(
                                'ai-privacy-request-${privacyRequest.id}',
                              ),
                              request: privacyRequest,
                              onConfirm: (allow) => _controller.confirmPrivacy(
                                allow,
                                requestId: privacyRequest.id,
                              ),
                            );
                          } else if (index == count - 1 && showStatus) {
                            content = Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 7,
                                horizontal: 4,
                              ),
                              child: Row(
                                children: [
                                  const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.4,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '正在处理…',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          } else if (entries.isEmpty) {
                            content = Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Text(
                                '想先聊些什么？',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            );
                          } else {
                            final item = items[index];
                            final id = '$session:${item.index}';
                            content = item.isGroup
                                ? AiChatActivityGroup(
                                    key: ValueKey('ai-activity-group-$id'),
                                    item: item,
                                    expansion: _activityExpansions.putIfAbsent(
                                      id,
                                      AiChatActivityExpansion.new,
                                    ),
                                    isRunning: running && item.isOpen,
                                    onOpenLink: (uri) =>
                                        unawaited(_openLink(uri)),
                                  )
                                : _messageRow(item, entries, running, idle);
                          }
                          final activity =
                              (privacyRequest != null && index == count - 1) ||
                              (index < items.length &&
                                  (items[index].isGroup ||
                                      items[index].entry?.kind ==
                                          AiChatEntryKind.notice));
                          final itemKey = index < items.length
                              ? '${items[index].isGroup ? 'activity' : 'entry'}:${items[index].index}'
                              : privacyRequest != null && index == count - 1
                              ? 'privacy:${privacyRequest.id}'
                              : 'status';
                          return Padding(
                            key: ValueKey('$session:$itemKey'),
                            padding: EdgeInsets.only(bottom: activity ? 4 : 20),
                            child: content,
                          );
                        },
                      ),
              ),
            );
    final timelineKey = (
      items, session, privacyRequest, idle, widget.docked, overlayHeader, floating,
    );
    if (_timelineKey != timelineKey) {
      _timelineKey = timelineKey;
      _timelineBody = Builder(builder: timeline);
    }
    final timelineView = _timelineBody!;
    final header = _header(context, sidebar, idle, title);
    final footer = _footer(context, short, idle);
    final fileChanges = _fileChanges ??= AiChatFileChangesBar(
      key: ValueKey('file-changes-$session'),
      entries: entries,
      onOpenLink: (uri) => unawaited(_openLink(uri)),
    );
    final layoutKey = (
      timelineView,
      header,
      footer,
      fileChanges,
      _controller.actionRequest,
      _controller.memoryError,
      _controller.configurationError,
      _controller.mode,
    );
    Widget withReply(Widget child) => _PendingReply(
      timeline: timelineView,
      entries: entries,
      child: child,
    );
    if (_layoutKey == layoutKey) return withReply(_chatLayout!);
    final controls = <Widget>[
          FeatureAdvisory(
            _controller.mode.name == 'agent' ? RemoteFeature.aiAgent : RemoteFeature.aiChat,
            related: const [RemoteFeature.aiTools, RemoteFeature.aiData, RemoteFeature.aiActions,
              RemoteFeature.aiBrowser, RemoteFeature.aiAppImages, RemoteFeature.aiDesktop],
            bounded: true,
          ),
          if (_controller.actionRequest case final request?)
            AiChatActionConfirmation(
              request: request,
              onConfirm: (allow) =>
                  _controller.confirmAction(allow, requestId: request.id),
              onTransfer: (model, full) => _controller.confirmAction(
                true,
                requestId: request.id,
                model: model,
                full: full,
              ),
            ),
          fileChanges,
          NotificationListener<EcjtuNativeEditorReady>(
            onNotification: (_) {
              _composerReady = true;
              _probeInitialLayout();
              return true;
            },
            child: footer,
          ),
    ];
    final layout = AiChatBackdrop(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!overlayHeader) header,
          if (_controller.memoryError != null)
            _inlineNotice(context, _controller.memoryError!),
          if (_controller.configurationError != null)
            _inlineNotice(context, _controller.configurationError!),
          if (floating)
            Expanded(
              child: NativeBackdropStack(sourceKey: _composerScene, sheet: true, children: [
              Scaffold(
                backgroundColor: Colors.transparent,
                resizeToAvoidBottomInset: false,
                extendBody: true,
                body: NativeBackdropStack(
                  sourceKey: _timelineSource, sheet: true,
                  children: [
                    ColoredBox(
                      color: EcjtuGlass.of(context).mobileCanvas,
                      child: timelineView,
                    ),
                    if (overlayHeader)
                      Positioned(
                        top: 0, left: 0, right: 0, height: headerHeight,
                        child: IgnorePointer(child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [0, .28, .5, .67, .83, 1],
                              colors: [
                                for (final a in const [1.0, .90, .62, .32, .10, 0.0])
                                  EcjtuGlass.of(context).mobileCanvas.withValues(alpha: a),
                              ],
                            ),
                          ),
                        )),
                      ),
                    LocalBackdropScope(child: Stack(fit: StackFit.expand, children: [
                      Positioned(
                        left: 0, right: 0,
                        bottom: 10,
                        child: empty
                            ? const SizedBox.shrink()
                            : Builder(
                                builder: (ctx) => Padding(
                                  padding: EdgeInsets.only(
                                    bottom: MediaQuery.paddingOf(ctx).bottom,
                                  ),
                                  child: Center(
                                    child: AiChatConversationDrawer.chrome(
                                      _LatestMessageButton(controller: _scroll),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    if (overlayHeader)
                      Positioned(
                        top: 0, left: 0, right: 0,
                        child: AiChatConversationDrawer.chrome(
                          header,
                        ),
                      ),
                    ])),
                  ],
                ),
                bottomNavigationBar: LocalBackdropScope(
                  source: _timelineSource,
                  child: AiChatConversationDrawer.chrome(
                    ComposerScene(
                      source: _composerScene,
                      child: Column(mainAxisSize: MainAxisSize.min, children: controls),
                    ),
                  ),
                ),
              ),
              const SizedBox.shrink(),
              ]),
            )
          else ...[
            Expanded(child: timelineView),
            ...controls,
          ],
        ],
      ),
    );
    _layoutKey = layoutKey;
    _chatLayout = layout;
    return withReply(layout);
  }

  Object? _headerKey, _footerKey;
  Widget? _cachedHeader, _cachedFooter;
  Widget _header(BuildContext context, bool sidebar, bool idle, String title) {
    final phone =
        EcjtuMetrics.phoneLayout(context) &&
        !sidebar &&
        widget.docked &&
        (Theme.of(context).platform == TargetPlatform.android ||
            Theme.of(context).platform == TargetPlatform.iOS);
    final stamp = phone
        ? (widget.onFloat, Theme.of(context))
        : (
            phone,
            widget.onFloat,
            _controller.loading,
            _controller.saving,
            sidebar,
            idle,
            title,
            _canDetach,
            widget.docked,
            widget.onDetach,
            widget.onMergeWithBrowser,
            widget.onSeparatePane,
            widget.onBack,
            widget.backTitle,
            _controller,
            _controller.supportsAgentMode,
            _controller.mode,
            _controller.workspace,
            _controller.globalFiles,
            Theme.of(context),
          );
    if (_headerKey == stamp) return _cachedHeader!;
    _headerKey = stamp;
    if (phone) {
      final accent = MobileChromeButton.ink(context);
      final history = MobileChromeButton(
        settings: MobileChromeButton.aiToolbar(context),
        inScene: true,
        menu: true,
        icon: AiToolbarIcon(
          CupertinoIcons.sidebar_left,
          size: 22,
          color: accent,
          semanticLabel: '对话记录',
        ),
        onTap: openHistory,
      );
      Widget action(String label, IconData icon, VoidCallback? tap) =>
          SizedBox.square(
            dimension: 44,
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: tap,
              pressedOpacity: MobileChromeFeedback.iconOpacity(context),
              child: AiToolbarIcon(icon, size: 21, color: tap == null
                  ? accent.withValues(alpha: .45) : accent, semanticLabel: label),
            ),
          );
      Widget group(Widget first, Widget second) =>
          AiChatConversationDrawer.sourceActions(
            IosPlatform.usesSystemGlass
                ? Builder(builder: (ctx) => Offstage(
                    offstage: MobileMenuFlight.activeOf(ctx),
                    child: IosGlassToolbar(color: accent, actions: [
                      ('rectangle.on.rectangle', '小窗对话', widget.onFloat),
                      ('xmark', '关闭 AI 聊天', _back),
                    ]),
                  ))
                : AiToolbarActions(first: first, second: second),
          );
      return _cachedHeader = LocalBackdropScope(child: SizedBox(
        key: const ValueKey('ai-phone-header'),
        height: EcjtuMobileHeader.toolbarExtent + EcjtuMobileHeader.topGap,
        child: Padding(
          padding: const EdgeInsets.only(top: EcjtuMobileHeader.topGap, left: EcjtuMobileHeader.sideInset, right: EcjtuMobileHeader.sideInset),
          child: Row(children: [
            SizedBox(
              width: 92,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Builder(
                  builder: (ctx) => Offstage(
                    offstage: MobileMenuFlight.activeOf(ctx),
                    child: history,
                  ),
                ),
              ),
            ),
            const Spacer(),
            group(
              action('小窗对话', CupertinoIcons.rectangle_on_rectangle, widget.onFloat),
              action('关闭 AI 聊天', CupertinoIcons.xmark, _back),
            ),
          ]),
        ),
      ));
    }
    return _cachedHeader = AiChatHeaderBar(
      chat: true,
      settings: AiChatCompactAction(
        revealWithPane: true,
        tooltip: '设置',
        icon: Icons.settings_outlined,
        onPressed: _settings,
      ),
      leading: [
        if (widget.onFloat case final open?)
          AiChatCompactAction(
            revealWithPane: true,
            tooltip: '小窗对话',
            icon: Icons.picture_in_picture_alt_outlined,
            onPressed: open,
          ),
        if (!sidebar) ...[
          AiChatCompactAction(
            revealWithPane: true,
            tooltip: '对话记录',
            icon: Icons.menu,
            onPressed: () => setState(() => _conversationsOpen = true),
          ),
        ],
      ],
      title:
          widget.docked && !_canDetach && Theme.of(context).platform == TargetPlatform.windows
          ? EcjtuWindowDragArea(
              child: Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
              ),
            )
          : MouseRegion(
              cursor: _canDetach ? SystemMouseCursors.grab : MouseCursor.defer,
              child: GestureDetector(
                key: const ValueKey('ai-detach-drag-handle'),
                behavior: HitTestBehavior.opaque,
                onPanStart: _canDetach
                    ? (event) {
                        _dragStart = event.globalPosition;
                        _dragPosition = event.globalPosition;
                      }
                    : null,
                onPanUpdate: _canDetach
                    ? (event) => _dragPosition = event.globalPosition
                    : null,
                onPanEnd: _canDetach ? (_) => _finishDetachDrag() : null,
                onPanCancel: () {
                  _dragStart = null;
                  _dragPosition = null;
                },
                child: Text(
                  title,
                  softWrap: true,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
            ),
      mode: _controller.supportsAgentMode
          ? AiChatModeControl(
              mode: _controller.mode,
              workspace: _controller.workspace,
              globalFiles: _controller.globalFiles,
              enabled: !_controller.saving,
              showWorkspace: false,
              onMode: _controller.setMode,
              onWorkspace: (path, global) =>
                  _controller.setWorkspace(path, global: global),
            )
          : null,
      actions: [
        if (_canDetach)
          AiChatCompactAction(
            revealWithPane: true,
            key: const ValueKey('ai-detach'),
            tooltip: '在独立窗口打开',
            icon: Icons.open_in_new,
            onPressed: widget.onDetach,
          ),
        if (widget.onMergeWithBrowser != null || widget.onSeparatePane != null)
          EcjtuActionMenu<String>(
            key: const ValueKey('ai-pane-menu'),
            tooltip: '侧栏显示方式',
            width: 170,
            items: [
              if (widget.onMergeWithBrowser != null) 'merge',
              if (widget.onSeparatePane != null) 'separate',
            ],
            labelBuilder: (value) => value == 'merge' ? '与浏览器合并' : '独立侧栏',
            onSelected: (value) => value == 'merge'
                ? widget.onMergeWithBrowser?.call()
                : widget.onSeparatePane?.call(),
          ),
        if (!sidebar) ...[
          AiChatCompactAction(
            revealWithPane: true,
            tooltip: '新对话',
            icon: Icons.edit_square,
            onPressed: !_controller.loading && !_controller.saving
                ? _controller.newConversation
                : null,
          ),
          if (widget.docked)
            AiChatCompactAction(
              revealWithPane: true,
              tooltip: '关闭 AI 聊天',
              icon: Icons.close,
              onPressed: _back,
            )
          else
            EcjtuBackAction(label: widget.backTitle, onPressed: _back),
        ],
      ],
    );
  }

  Widget _footer(BuildContext context, bool short, bool idle) {
    final config = _controller.configuration;
    final stamp = (
      short,
      idle,
      _controller.busy,
      _controller.loading,
      _controller.services,
      _controller.saving,
      _controller.privacyRequest != null,
      widget.docked,
      _input,
      _controller,
      config,
      _controller.estimatedContextTokens,
      _controller.permissionMode,
      _controller.mode,
      _controller.supportsAgentMode ? _controller.workspace : null,
      _controller.globalFiles,
      _controller.configuredModels,
      Object.hashAll(_controller.stagedAttachments.map((item) => item.id)),
      _controller.importingAttachments,
      _controller.attachmentError,
      widget.onPasteImage,
      widget.onContentInserted,
      Theme.of(context),
    );
    if (_footerKey == stamp) return _cachedFooter!;
    _footerKey = stamp;
    return _cachedFooter = Padding(
      padding: EdgeInsets.fromLTRB(
        widget.docked ? 12 : 24,
        4,
        widget.docked ? 12 : 24,
        12,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: aiChatReadingWidth - (widget.docked ? 24 : 48),
          ),
          child: AiChatCommandOverlay(
            input: _input,
            onExecute: _send,
            canSend: !_controller.loading && !_controller.saving,
            builder: (context, focusNode) => AiChatComposerPanel(
              controller: _controller,
              input: _input,
              focusNode: focusNode,
              thumbnails: _thumbnails,
              onPasteImage:
                  widget.onPasteImage ??
                  () => pasteAiClipboardImage(
                    stage: _controller.stageAttachments,
                    isCurrent: _controller.captureAttachmentTarget(),
                  ),
              onContentInserted:
                  widget.onContentInserted ??
                  (content) {
                    final bytes = content.data;
                    if (bytes != null) {
                      insertAiClipboardImage(
                        bytes,
                        stage: _controller.stageAttachments,
                      );
                    }
                  },
              short: short,
              onSend: _send,
              onQueue: () => _send(enqueue: true),
              permissionsMenu: _permissionsMenu,
              onContext: () =>
                  _settings(section: AiChatSettingsSection.context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _inlineNotice(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _messageRow(
    AiChatTimelineItem item,
    List<AiChatEntry> entries,
    bool running,
    bool idle,
  ) {
    final entry = item.entry!;
    if (entry.kind != AiChatEntryKind.assistant) {
      return _entry(entry, entries, running, idle);
    }
    // Keep the same element around the actions and SelectionArea on completion.
    return Builder(
      builder: (context) {
        final current = entry.isPending && item.index == entries.length - 1
            ? _PendingReply.of(context, item)
            : entry;
        return _entry(current, entries, running, idle);
      },
    );
  }

  Widget _entry(
    AiChatEntry entry,
    List<AiChatEntry> entries,
    bool running,
    bool idle,
  ) {
    final message = _messages._resolve(
      entry,
      (uri) => unawaited(_openLink(uri)),
      thumbnails: _thumbnails,
    );
    if (entry.kind != AiChatEntryKind.user &&
        entry.kind != AiChatEntryKind.assistant) {
      return message.content;
    }
    final identified = entry.entryId.isNotEmpty;
    final finalReply =
        identified &&
        entry.kind == AiChatEntryKind.assistant &&
        isAiChatFinalAssistant(entries, entry, isRunning: running);
    final actions = message.actions;
    if (actions != null &&
        actions.enabled == idle &&
        (actions.onRegenerate != null) == finalReply) {
      return actions;
    }
    return message.actions = AiChatMessageActions(
      key: ValueKey('ai-message-actions-${entry.entryId}'),
      entry: entry,
      enabled: idle,
      onEdit: identified && entry.kind == AiChatEntryKind.user
          ? (text) => _controller.submitMessageEdit(entry.entryId, text)
          : null,
      onRegenerate: finalReply
          ? () => _controller.submitRegeneration(entry.entryId)
          : null,
      onSelectVersion:
          identified && (entry.kind == AiChatEntryKind.user || finalReply)
          ? (index) => _controller.selectMessageVersion(entry.entryId, index)
          : null,
      child: message.content,
    );
  }
}

class _PendingReply extends InheritedModel<int> {
  const _PendingReply({
    required this.timeline,
    required this.entries,
    required super.child,
  });

  final Widget timeline;
  final List<AiChatEntry> entries;

  static AiChatEntry of(BuildContext context, AiChatTimelineItem item) {
    final scope = InheritedModel.inheritFrom<_PendingReply>(
      context,
      aspect: item.index,
    )!;
    return scope.entries[item.index];
  }

  @override
  bool updateShouldNotify(_PendingReply oldWidget) =>
      identical(timeline, oldWidget.timeline) &&
      !identical(entries, oldWidget.entries);

  @override
  bool updateShouldNotifyDependent(
    _PendingReply oldWidget,
    Set<int> dependencies,
  ) => dependencies.contains(entries.length - 1);
}

class _CachedMessage {
  _CachedMessage(this.content);
  final AiChatMessageContent content;
  AiChatMessageActions? actions;
}

class AiChatMessageCache {
  final _widgets = Map<AiChatEntry, _CachedMessage>.identity();
  Widget resolve(
    AiChatEntry entry,
    ValueChanged<Uri> onOpenLink, {
    AiChatAttachmentThumbnailCache? thumbnails,
  }) => _resolve(entry, onOpenLink, thumbnails: thumbnails).content;

  _CachedMessage _resolve(
    AiChatEntry entry,
    ValueChanged<Uri> onOpenLink, {
    AiChatAttachmentThumbnailCache? thumbnails,
  }) {
    final cached = _widgets[entry];
    if (cached != null) return cached;
    if (_widgets.length >= 96) _widgets.remove(_widgets.keys.first);
    return _widgets[entry] = _CachedMessage(
      AiChatMessageContent(
        entry: entry,
        onOpenLink: onOpenLink,
        thumbnails: thumbnails,
      ),
    );
  }

  void _remove(AiChatEntry entry) => _widgets.remove(entry);
  void clear() => _widgets.clear();
  void retain(List<AiChatEntry> entries) {
    if (_widgets.isEmpty) return;
    // Bound the temporary set by the message cache, even for long histories.
    final stale = Set<AiChatEntry>.identity()..addAll(_widgets.keys);
    for (final entry in entries.reversed) {
      stale.remove(entry);
      if (stale.isEmpty) return;
    }
    for (final entry in stale) {
      _widgets.remove(entry);
    }
  }
}

class AiChatMessageContent extends StatelessWidget {
  const AiChatMessageContent({
    super.key,
    required this.entry,
    required this.onOpenLink,
    this.thumbnails,
  });
  final AiChatEntry entry;
  final ValueChanged<Uri> onOpenLink;
  final AiChatAttachmentThumbnailCache? thumbnails;

  // Theme identity controls all typography and platform defaults. The two
  // table layouts share styles across rows without retaining obsolete themes.
  static final _narrowStyles = Expando<MarkdownStyleSheet>();
  static final _wideStyles = Expando<MarkdownStyleSheet>();

  static MarkdownStyleSheet _markdownStyle(BuildContext context, bool wide) {
    final theme = Theme.of(context);
    final styles = wide ? _wideStyles : _narrowStyles;
    return styles[theme] ??= MarkdownStyleSheet.fromTheme(theme)
      .copyWith(
        p: theme.textTheme.bodyMedium?.copyWith(
          fontSize: 16,
          height: 1.65,
        ),
        code: theme.textTheme.bodyMedium?.copyWith(
          fontFamily: sourceHanFamily,
          fontFamilyFallback: sourceHanFallback,
          fontSize: 14,
        ),
        strong: const TextStyle(
          fontFamily: sourceHanFamily,
          fontFamilyFallback: sourceHanFallback,
          fontWeight: FontWeight.w700,
        ),
        em: const TextStyle(
          fontFamily: sourceHanFamily,
          fontFamilyFallback: sourceHanFallback,
          fontStyle: FontStyle.italic,
        ),
        a: TextStyle(
          fontFamily: sourceHanFamily,
          fontFamilyFallback: sourceHanFallback,
          color: theme.colorScheme.primary,
        ),
        tableHead: const TextStyle(
          fontFamily: sourceHanFamily,
          fontFamilyFallback: sourceHanFallback,
          fontWeight: FontWeight.w600,
        ),
        tableColumnWidth: wide
            ? const FlexColumnWidth()
            : const FixedColumnWidth(160),
        tableScrollbarThumbVisibility: !EcjtuMetrics.phoneLayout(
          context,
        ),
      );
  }

  @override
  Widget build(BuildContext context) => switch (entry.kind) {
    AiChatEntryKind.tool ||
    AiChatEntryKind.reasoning ||
    AiChatEntryKind.progress => AiChatActivityRow(
      entry: entry,
      onOpenLink: onOpenLink,
    ),
    AiChatEntryKind.notice => Text(
      entry.text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        height: 1.5,
      ),
    ),
    AiChatEntryKind.user => AiChatSurface(userMessage:true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (entry.text.isNotEmpty)
            SelectionArea(
              contextMenuBuilder: buildEcjtuPlatformSelectionContextMenu,
              child: Text(
                entry.text,
                style: const TextStyle(
                  fontFamily: sourceHanFamily,
                  fontFamilyFallback: sourceHanFallback,
                  fontSize: 16,
                  height: 1.65,
                ),
              ),
            ),
          AiChatAttachmentTray(
            thumbnails: thumbnails,
            attachments: [
              for (final value
                  in (entry.result?['attachments'] as List? ?? const []).take(
                    6,
                  ))
                if (value is Map) AiAttachmentSummary.fromJson(value),
            ],
          ),
        ],
      ),
    ),
    AiChatEntryKind.assistant => LayoutBuilder(
      builder: (context, bounds) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (entry.isError)
            SelectionArea(
              contextMenuBuilder: buildEcjtuPlatformSelectionContextMenu,
              child: Text(
                entry.text,
                key: const ValueKey('ai-provider-error'),
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontSize: 16, height: 1.65),
              ),
            )
          else
            AiChatMarkdownBody(
              data: entry.text,
              streaming: entry.isPending,
              renderInterval: Duration.zero,
              selectable: true,
              styleSheet: _markdownStyle(context, bounds.maxWidth >= 700),
              onTapLink: (_, href, _) {
                final uri = Uri.tryParse(href ?? '');
                if (uri != null) onOpenLink(uri);
              },
              imageBuilder: (_, _, alt) => Text(alt ?? '图片'),
            ),
          if (entry.deliveryLinks case final links when links.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final link in links)
                    AiChatLinkAction(
                      title: link.title,
                      uri: link.uri,
                      onPressed: () => onOpenLink(link.uri),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
  };
}

class _LatestMessageButton extends StatefulWidget {
  const _LatestMessageButton({required this.controller});
  final ScrollController controller;

  @override
  State<_LatestMessageButton> createState() => _LatestMessageButtonState();
}

class _LatestMessageButtonState extends State<_LatestMessageButton> {
  bool _visible = false;

  bool get _aboveThreshold =>
      widget.controller.positions.length == 1 && widget.controller.offset > 96;

  void _onScroll() {
    final visible = _aboveThreshold;
    if (_visible != visible) setState(() => _visible = visible);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(_LatestMessageButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    _visible = _aboveThreshold;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final button = MobileChromeButton(
      overContent: true,
      inScene: true,
      settings: MobileChromeButton.aiToolbar(context),
      icon: Icon(
        CupertinoIcons.arrow_down,
        size: 19,
        color: EcjtuGlass.of(context).text,
        semanticLabel: '回到最新消息',
      ),
      onTap: () {
        if (!controller.hasClients) return;
        if (reduceMotion) {
          controller.jumpTo(0);
        } else {
          controller.animateTo(
            0,
            duration: const Duration(milliseconds: 290),
            curve: Curves.easeOutCubic,
          );
        }
      },
    );
    return IgnorePointer(
      ignoring: !_visible,
      child: AnimatedOpacity(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 150),
        opacity: _visible ? 1 : 0,
        child: button,
      ),
    );
  }
}
