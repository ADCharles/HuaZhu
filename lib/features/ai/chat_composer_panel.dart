import '../../widgets/ecjtu_feedback.dart';
import '../../widgets/ios_glass.dart';
import '../../platform/ios_platform.dart';
import '../../widgets/mobile_glass_search.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'ai_chat_settings_port.dart';
import 'composer_popover.dart';
import 'service_preset.dart';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart'
    show CupertinoButton, CupertinoIcons;
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_glass.dart';

import 'package:flutter/material.dart';
import 'package:huazhu/widgets/ecjtu_scrollbar.dart';
import 'package:flutter/services.dart';

import '../../widgets/ecjtu_chat.dart';
import '../../widgets/ecjtu_dialog.dart';
import 'chat_attachment_tray.dart';
import 'chat_clipboard.dart';
import 'chat_attachment_thumbnail_cache.dart';
import 'chat_context_indicator.dart';
import 'chat_permissions_popover.dart';
import 'chat_controller.dart';
import 'chat_mode_control.dart';
import 'chat_ui_widgets.dart';
import 'provider_models.dart';

class AiChatComposerPanel extends StatelessWidget {
  const AiChatComposerPanel({
    super.key,
    required this.controller,
    required this.input,
    required this.short,
    required this.onSend,
    this.onQueue,
    required this.permissionsMenu,
    required this.onContext,
    required this.focusNode,
    this.thumbnails,
    this.onPasteImage,
    this.onContentInserted,
  });

  final AiChatController controller;
  final TextEditingController input;
  final bool short;
  final VoidCallback onSend;
  final VoidCallback? onQueue;
  final MenuController permissionsMenu;
  final VoidCallback onContext;
  final FocusNode focusNode;
  final AiChatAttachmentThumbnailCache? thumbnails;
  final Future<bool> Function()? onPasteImage;
  final ValueChanged<KeyboardInsertedContent>? onContentInserted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final config = controller.configuration;
    final idle = !controller.busy && !controller.loading && !controller.saving;
    final canAttach =
        !controller.loading &&
        !controller.saving &&
        !controller.importingAttachments;
    final canClarify =
        controller.privacyRequest != null &&
        !controller.loading &&
        !controller.saving;
    final canSubmit =
        (!controller.loading &&
            !controller.saving &&
            !controller.importingAttachments) ||
        canClarify;
    return AiChatImagePasteScope(
      onPasteImage: canAttach
          ? (onPasteImage ?? () async => false)
          : () async => false,
      child: AiChatSurface(
        key: const ValueKey('ai-composer-panel'),
        composer: true,
        padding: const EdgeInsets.fromLTRB(11, 6, 11, 8),

        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (controller.supportsAgentMode &&
                controller.mode == AiChatMode.agent)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: AiChatModeControl(
                  mode: controller.mode,
                  workspace: controller.workspace,
                  workspaces: controller.workspaces,
                  globalFiles: controller.globalFiles,
                  showMode: false,
                  enabled: idle,
                  onMode: controller.setMode,
                  onWorkspace: (path, global) =>
                      controller.setWorkspace(path, global: global),
                ),
              ),
            AiChatAttachmentTray(
              attachments: controller.stagedAttachments,
              onRemove: canAttach ? controller.removeStagedAttachment : null,
              thumbnails: thumbnails,
            ),
            if (controller.attachmentError case final error?)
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
              controller: input,
              focusNode: focusNode,
              contextMenuBuilder: (context, editable) =>
                  aiImagePasteContextMenu(
                    context,
                    editable,
                    onPasteImage: canAttach
                        ? (onPasteImage ?? () async => false)
                        : () async => false,
                  ),
              contentInsertionConfiguration: ContentInsertionConfiguration(
                allowedMimeTypes: const [
                  'image/png',
                  'image/jpeg',
                  'image/gif',
                  'image/webp',
                ],
                onContentInserted:
                    onContentInserted ??
                    (content) {
                      final bytes = content.data;
                      if (canAttach && bytes != null && bytes.isNotEmpty) {
                        controller.stageClipboardImage(bytes);
                      }
                    },
              ),
              fieldKey: const ValueKey('ai-chat-input'),
              maxLines: short ? 1 : 4,
              onSubmit: canSubmit
                  ? () {
                      if (!input.value.composing.isValid ||
                          input.value.composing.isCollapsed) {
                        onSend();
                      }
                    }
                  : null,
              textInputAction:
                  Theme.of(context).platform == TargetPlatform.android ||
                      Theme.of(context).platform == TargetPlatform.iOS
                  ? TextInputAction.send
                  : TextInputAction.newline,
              onSubmitted: canSubmit
                  ? (_) {
                      if (!input.value.composing.isValid ||
                          input.value.composing.isCollapsed) {
                        onSend();
                      }
                    }
                  : null,
              inputDecoration: aiChatInputDecoration(context),
              sendAction: const SizedBox.shrink(),
              footer: LayoutBuilder(
                builder: (context, constraints) {
                  final compact =
                      constraints.maxWidth < 560 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.3;
                  return AiChatComposerToolbar(
                    attachment: AiChatAttachmentButton(
                      working: controller.importingAttachments,
                      onPick: canAttach
                          ? (imagesOnly) => controller.pickAttachments(
                              imagesOnly: imagesOnly,
                            )
                          : null,
                    ),
                    permissions: controller.mode == AiChatMode.agent
                        ? AiChatPermissionsPopover(
                            key: const ValueKey('ai-permissions'),
                            mode: controller.permissionMode,
                            compact: compact,
                            menuController: permissionsMenu,
                            enabled: !controller.loading,
                            onSelect: controller.setPermissionMode,
                          )
                        : null,
                    contextIndicator: AiChatContextIndicator(
                      key: const ValueKey('ai-context'),
                      used: controller.estimatedContextTokens,
                      usage: controller.usageSummary,
                      limit: config.contextTokenLimit,
                      onConfigure: onContext,
                    ),
                    contextHasMetrics:
                        controller.usageSummary.tokensPerSecond != null ||
                        controller.usageSummary.cacheHitRate != null,
                    taskActions: [
                      if (controller.busy && !canClarify)
                        AiChatCompactAction(
                          key: const ValueKey('ai-steer'),
                          tooltip: '补充当前任务',
                          label: '引导',
                          showTooltip: false,
                          onPressed: () async {
                            final text = input.text;
                            if (await controller.steer(text) &&
                                input.text == text)
                              input.clear();
                          },
                        ),
                      if (controller.busy && !canClarify)
                        AiChatCompactAction(
                          key: const ValueKey('ai-enqueue'),
                          tooltip: '排队发送',
                          label: '排队',
                          showTooltip: false,
                          icon: Icons.send_outlined,
                          onPressed:
                              onQueue ??
                              () async {
                                final text = input.text;
                                if (await controller.queue(text) &&
                                    input.text == text) {
                                  input.clear();
                                }
                              },
                        ),
                      if (canClarify)
                        AiChatCompactAction(
                          key: const ValueKey('ai-send-clarification'),
                          tooltip: '发送补充说明',
                          icon: Icons.send_outlined,
                          onPressed: onSend,
                        ),
                    ],
                    model: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          fit: EcjtuMetrics.phoneLayout(context) ? FlexFit.loose : FlexFit.tight,
                          child: AiChatModelPopover(
                            key: const ValueKey('ai-model-picker'),
                            model: config.model,
                            effort: config.reasoningEffort,
                            supportedEfforts: config.supportedReasoningEfforts,
                            models: controller.configuredModels,
                            addresses: {
                              for (final s in controller.services)
                                s.id: s.configuration.baseUrl,
                            },
                            services: [
                              for (final s in controller.services)
                                (id: s.id, name: s.name),
                            ],
                            serviceId: config.serviceId,
                            onSelectService: controller.selectService,
                            loadChoices: controller.loadModelChoices,
                            onSelectChoice: controller.selectServiceModel,
                            enabled: idle,
                            onSelectModel: controller.changeModel,
                            onSelectEffort: (effort) =>
                                controller.saveConfiguration(
                                  controller.configuration.copyWith(
                                    reasoningEffort: effort,
                                  ),
                                ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        AiChatModelPopover(
                          key: const ValueKey('ai-effort-picker'),
                          effortOnly: true,
                          model: config.model,
                          effort: config.reasoningEffort,
                          supportedEfforts: config.supportedReasoningEfforts,
                          models: controller.configuredModels,
                          services: [
                            for (final s in controller.services)
                              (id: s.id, name: s.name),
                          ],
                          serviceId: config.serviceId,
                          onSelectService: controller.selectService,
                          loadChoices: controller.loadModelChoices,
                          onSelectChoice: controller.selectServiceModel,
                          enabled: idle,
                          onSelectModel: controller.changeModel,
                          onSelectEffort: (effort) =>
                              controller.saveConfiguration(
                                controller.configuration.copyWith(
                                  reasoningEffort: effort,
                                ),
                              ),
                        ),
                      ],
                    ),
                    send: AiChatSendButton(
                      busy: controller.busy,
                      onPressed: controller.loading || controller.saving
                          ? null
                          : controller.busy
                          ? controller.cancel
                          : onSend,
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
}

class AiChatModelPopover extends StatefulWidget {
  const AiChatModelPopover({
    super.key,
    required this.model,
    required this.effort,
    required this.models,
    required this.onSelectModel,
    required this.onSelectEffort,
    this.enabled = true,
    this.supportedEfforts = AiReasoningEffort.values,
    this.services = const [],
    this.addresses = const {},
    this.serviceId = '',
    this.onSelectService,
    this.loadChoices,
    this.settingsPort,
    this.onSelectChoice,
    this.effortOnly = false,
    this.combinedMenu = false,
  }) : assert(!effortOnly || !combinedMenu);
  final Map<String, String> addresses;
  final List<({String id, String name})> services;
  final String serviceId;
  final Future<void> Function(String)? onSelectService;
  final Future<List<AiModelChoice>> Function()? loadChoices;
  final AiChatSettingsPort? settingsPort;
  final Future<void> Function(String, String)? onSelectChoice;
  final String model;
  final AiReasoningEffort effort;
  final List<AiReasoningEffort> supportedEfforts;
  final List<String> models;
  final Future<void> Function(String) onSelectModel;
  final Future<void> Function(AiReasoningEffort) onSelectEffort;
  final bool enabled;
  final bool effortOnly;
  final bool combinedMenu;

  @override
  State<AiChatModelPopover> createState() => _AiChatModelPopoverState();
}

enum _ModelMenuView { root, models, effort, services }

class _AiChatModelPopoverState extends State<AiChatModelPopover> {
  final _portal = MenuController();
  final _glass = liquid.GlassPopoverController();
  String _query = '';
  bool _iosPresented = false;
  bool _glassClosing = false;
  bool get _showing => _iosPresented || _portal.isOpen || _glass.isOpen;
  final _anchor = GlobalKey();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  FocusNode? _previousFocus;
  var _view = _ModelMenuView.root;
  int _highlight = 0;
  int _choiceGeneration = 0;
  bool _working = false;
  String? _error;
  List<GlobalKey> _rowKeys = [];
  List<AiModelChoice> _choices = const [];
  Map<String, String> _remoteAddresses = const {};
  ({String serviceId, String model})? _movingTrigger;

  List<AiModelChoice> get _entries {
    if (_choices.isNotEmpty) return _choices;
    final name = widget.services.isEmpty ? '' : _serviceName;
    return [
      for (final model in {
        ...widget.models.where((model) => model.trim().isNotEmpty),
        if (widget.model.isNotEmpty) widget.model,
      })
        (serviceId: widget.serviceId, serviceName: name, model: model),
    ];
  }

  bool get _enabled => widget.enabled && !_working;
  bool _selected(AiModelChoice choice) =>
      choice.serviceId == widget.serviceId && choice.model == widget.model;
  int get _selectedModelIndex => math.max(0, _entries.indexWhere(_selected));

  String _address(String id) =>
      widget.addresses[id] ?? _remoteAddresses[id] ?? '';

  @override
  void didUpdateWidget(AiChatModelPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.effortOnly) return;
    final servicesChanged =
        !listEquals(oldWidget.services, widget.services) ||
        !mapEquals(oldWidget.addresses, widget.addresses) ||
        oldWidget.settingsPort != widget.settingsPort;
    if (!servicesChanged &&
        oldWidget.serviceId == widget.serviceId &&
        oldWidget.model == widget.model &&
        listEquals(oldWidget.models, widget.models)) {
      return;
    }
    ++_choiceGeneration;
    if (!servicesChanged && (_working || _glassClosing)) return;
    if (servicesChanged &&
        !widget.services.any((s) => s.id == _movingTrigger?.serviceId)) {
      _movingTrigger = null;
    }
    _choices = const [];
    _remoteAddresses = const {};
    if (_view == _ModelMenuView.models) _highlight = _selectedModelIndex;
    if (_showing && !_working && !_glassClosing) _loadChoices();
  }

  Future<void> _loadChoices() async {
    final generation = ++_choiceGeneration;
    bool active() => mounted && _showing && generation == _choiceGeneration;
    try {
      final port = widget.settingsPort;
      final List<AiModelChoice> choices;
      var addresses = const <String, String>{};
      if (port != null) {
        final snapshot = await port.read();
        if (!active()) return;
        addresses = {
          for (final s in snapshot.services) s.id: s.configuration.baseUrl,
        };
        choices = await loadServiceModelChoices(
          snapshot.services,
          port.loadConfiguredModels,
        );
      } else if (widget.loadChoices != null) {
        choices = await widget.loadChoices!();
      } else {
        return;
      }
      if (!active()) return;
      final ids = widget.services.map((s) => s.id).toSet();
      setState(() {
        _remoteAddresses = addresses;
        _choices = [
          for (final choice in choices)
            if (ids.contains(choice.serviceId) ||
                (ids.isEmpty && widget.serviceId.isNotEmpty))
              choice,
        ];
        if (_view == _ModelMenuView.models) _highlight = _selectedModelIndex;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealHighlight());
    } catch (_) {
      if (active()) setState(() => _error = '模型列表暂时无法读取');
    }
  }

  int get _rootCount => 2;
  String get _serviceName =>
      widget.services
          .where((s) => s.id == widget.serviceId)
          .firstOrNull
          ?.name ??
      '选择服务';

  void _close() {
    _choiceGeneration++;
    if (_glass.isOpen) _glass.close();
    if (_portal.isOpen) _portal.close();
  }

  double _menuWidth(BuildContext context) {
    final phone = EcjtuMetrics.phoneLayout(context);
    return math.min(
      phone && widget.effortOnly ? 224.0 : 340.0,
      MediaQuery.sizeOf(context).width - (phone ? 44 : 24),
    );
  }

  void _open() {
    if (_showing) {
      _close();
      return;
    }
    _previousFocus = FocusManager.instance.primaryFocus;
    setState(() {
      _choices = const [];
      _remoteAddresses = const {};
      _view = widget.combinedMenu
          ? _ModelMenuView.root
          : widget.effortOnly
          ? _ModelMenuView.effort
          : _ModelMenuView.models;
      _highlight = switch (_view) {
        _ModelMenuView.models => _selectedModelIndex,
        _ModelMenuView.effort =>
          widget.supportedEfforts.indexOf(widget.effort).clamp(0, 100),
        _ => 0,
      };
      _error = null;
    });
    final anchor = _anchor.currentContext;
    if (EcjtuMetrics.phoneLayout(context)) {
      _query = '';
      if (IosPlatform.usesSystemGlass) {
        _iosPresented = true;
      } else {
        // The overlay paints the trigger in its original bounds until handoff.
        _glass.open();
        if (!widget.effortOnly) {
          _movingTrigger = (serviceId: widget.serviceId, model: widget.model);
          _glass.dismissed.then((_) {
            if (!mounted || _glass.isOpen) return;
            setState(() {
              _movingTrigger = null;
              _glassClosing = false;
              _choices = const [];
            });
          });
        }
      }
    } else if (anchor != null) {
      openComposerMenu(anchor, _portal, _menuWidth(anchor) + 12);
    } else {
      _portal.open();
    }
    if (!widget.effortOnly) _loadChoices();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _portal.isOpen) _focus.requestFocus();
    });
  }

  void _show(_ModelMenuView view) {
    setState(() {
      _view = view;
      _highlight = view == _ModelMenuView.models
          ? _selectedModelIndex
          : view == _ModelMenuView.effort
          ? widget.supportedEfforts
                .indexOf(widget.effort)
                .clamp(0, widget.supportedEfforts.length - 1)
          : 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealHighlight());
  }

  void _revealHighlight() {
    if (!mounted || !_portal.isOpen || _highlight >= _rowKeys.length) return;
    final context = _rowKeys[_highlight].currentContext;
    if (context != null) Scrollable.ensureVisible(context, alignment: .5);
  }

  Future<void> _chooseNative(
    _ModelMenuView view,
    int index, {
    AiModelChoice? choice,
  }) async {
    if (!_enabled) return;
    _view = view;
    await _choose(index, choice: choice);
    if (mounted && _error != null) {
      showEcjtuFeedback(context, _error!);
      _error = null;
    }
  }

  Future<void> _choose(int index, {AiModelChoice? choice}) async {
    if (!_enabled || index < 0) return;
    if (_view == _ModelMenuView.models) {
      final entries = _entries;
      if (choice != null && !entries.contains(choice)) return;
      choice ??= entries.elementAtOrNull(index);
      if (choice == null) return;
    }
    if (_view == _ModelMenuView.root) {
      _show(
        index == 0
            ? _ModelMenuView.models
            : index == 1
            ? _ModelMenuView.effort
            : _ModelMenuView.services,
      );
      return;
    }
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      if (_view == _ModelMenuView.models) {
        final target = choice!;
        if (!_selected(target)) {
          if (target.serviceId.isNotEmpty && widget.onSelectChoice != null) {
            await widget.onSelectChoice!(target.serviceId, target.model);
          } else if (target.serviceId == widget.serviceId) {
            await widget.onSelectModel(target.model);
          }
        }
      } else if (_view == _ModelMenuView.services) {
        final id = widget.services[index].id;
        if (id != widget.serviceId) await widget.onSelectService!(id);
      } else {
        final effort = widget.supportedEfforts[index];
        if (effort != widget.effort) await widget.onSelectEffort(effort);
      }
      if (mounted) _close();
    } on AiProviderException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '选择未保存，请重试');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _close();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft &&
        widget.combinedMenu &&
        _view != _ModelMenuView.root) {
      _show(_ModelMenuView.root);
      return KeyEventResult.handled;
    }
    if (!_enabled) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.arrowRight) {
      _choose(_highlight);
      return KeyEventResult.handled;
    }
    final delta = key == LogicalKeyboardKey.arrowDown
        ? 1
        : key == LogicalKeyboardKey.arrowUp
        ? -1
        : 0;
    final count = _view == _ModelMenuView.root
        ? _rootCount
        : _view == _ModelMenuView.services
        ? widget.services.length
        : _view == _ModelMenuView.models
        ? _entries.length
        : widget.supportedEfforts.length;
    if (delta == 0 || count == 0) return KeyEventResult.ignored;
    setState(() => _highlight = (_highlight + delta) % count);
    _revealHighlight();
    return KeyEventResult.handled;
  }

  Widget _mobileModels(
    BuildContext context,
    Widget trigger,
    List<AiModelChoice> entries,
  ) {
    final colors = EcjtuGlass.of(context);
    final media = MediaQuery.of(context);
    final selected = entries.indexWhere(_selected);
    if (IosPlatform.usesSystemGlass) {
      return IosListPopover(
        label: '选择模型',
        items: [for (final entry in entries) entry.model],
        subtitles: [for (final entry in entries) entry.serviceName],
        selected: selected,
        search: entries.length > 8 ? '搜索模型或服务' : null,
        enabled: _enabled,
        details: [if (_error != null) _error!],
        onOpen: _open,
        onClose: () {
          _iosPresented = false;
          _choiceGeneration++;
        },
        onSelected: (index) => _chooseNative(
          _ModelMenuView.models,
          index,
          choice: entries[index],
        ),
        child: trigger,
      );
    }
    final searchable = entries.length > 8;
    final needle = _query.trim().toLowerCase();
    final matches = [
      for (var i = 0; i < entries.length; i++)
        if (needle.isEmpty ||
            entries[i].model.toLowerCase().contains(needle) ||
            entries[i].serviceName.toLowerCase().contains(needle))
          i,
    ];
    final row =
        (entries.any((e) => e.serviceName.isNotEmpty) ? 60.0 : 46.0) *
        math.max(1.0, media.textScaler.scale(15) / 15);
    final extra = (searchable ? 54.0 : 0.0) + (_error == null ? 0 : 40);
    final room = math.max(
      52.0 + extra,
      media.size.height - media.padding.top - media.viewInsets.bottom - 88,
    );
    final height = math.min(
      room,
      math.min(5, math.max(1, entries.length)) * row + 16 + extra,
    );
    final current = matches.indexOf(selected);
    final start = ((current + .5) * row - (height - extra - 16) / 2).clamp(
      0.0,
      math.max(0.0, matches.length * row - height + extra + 16),
    );
    return ComposerPopover(
      controller: _glass,
      left: true,
      width: math.min(280, media.size.width * .74),
      height: height,
      trigger: (_, _) => trigger,
      onClose: () {
        _glassClosing = true;
        ++_choiceGeneration;
      },
      content: (_, close) => Padding(
        key: const ValueKey('ai-model-popover'),
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            if (searchable)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                child: MobileGlassSearch(
                  placeholder: '搜索模型或服务',
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            if (_error != null)
              Text(
                _error!,
                maxLines: 2,
                style: TextStyle(color: colors.muted, fontSize: 13),
              ),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(
                        needle.isEmpty ? '暂无模型' : '未找到匹配的模型',
                        style: TextStyle(color: colors.muted, fontSize: 15),
                      ),
                    )
                  : _ModelOptions(
                      key: ValueKey((entries.length, needle, selected)),
                      initialOffset: start.toDouble(),
                      row: row,
                      count: matches.length,
                      builder: (context, position) {
                        final index = matches[position];
                        final entry = entries[index];
                        final active = index == selected;
                        return Semantics(
                          key: ValueKey((entry.serviceId, entry.model)),
                          selected: active,
                          child: CupertinoButton(
                            padding: const EdgeInsets.symmetric(horizontal: 15),
                            onPressed: !_enabled
                                ? null
                                : active
                                ? close
                                : () => _choose(index, choice: entry),
                            child: Row(
                              children: [
                                if (entry.serviceName.isEmpty)
                                  Icon(
                                    CupertinoIcons.cube,
                                    size: 19,
                                    color: colors.text,
                                  )
                                else
                                  ServiceMark(
                                    entry.serviceName,
                                    _address(entry.serviceId),
                                    size: 22,
                                  ),
                                const SizedBox(width: 13),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.model,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: colors.text,
                                          fontWeight: FontWeight.w500,
                                          fontSize: 16,
                                          height: 1.22,
                                        ),
                                      ),
                                      if (entry.serviceName.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          entry.serviceName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: colors.muted,
                                            fontSize: 13,
                                            height: 1.2,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox.square(
                                  dimension: 19,
                                  child: active
                                      ? Icon(
                                          CupertinoIcons.check_mark,
                                          size: 19,
                                          color: colors.text,
                                        )
                                      : null,
                                ),
                              ],
                            ),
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

  @override
  void dispose() {
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final box = _anchor.currentContext?.findRenderObject();
    final origin = box is RenderBox
        ? box.localToGlobal(Offset.zero)
        : Offset(0, media.size.height - media.viewInsets.bottom - 80);
    final phone = EcjtuMetrics.phoneLayout(context);
    final width = _menuWidth(context);
    final maxHeight = math.max(
      48.0,
      math.min(340.0, origin.dy - media.padding.top - 12),
    );
    final colors = Theme.of(context).colorScheme;
    final view = _view;
    final entries = !widget.effortOnly && (phone || view == _ModelMenuView.models)
        ? _entries
        : const <AiModelChoice>[];
    void chooseRow(int index) {
      if (view != _view) return;
      _choose(
        index,
        choice: view == _ModelMenuView.models ? entries[index] : null,
      );
    }

    final values = view == _ModelMenuView.models
        ? entries.map((choice) => choice.model).toList()
        : _view == _ModelMenuView.services
        ? widget.services.map((s) => s.name).toList()
        : [for (final effort in widget.supportedEfforts) effort.label];
    final count = _view == _ModelMenuView.root ? _rootCount : values.length;
    if ((!phone || widget.effortOnly) && _rowKeys.length != count) {
      _rowKeys = List.generate(count, (_) => GlobalKey());
    }
    final selected = _view == _ModelMenuView.models
        ? entries.indexWhere(_selected)
        : _view == _ModelMenuView.services
        ? widget.services.indexWhere((s) => s.id == widget.serviceId)
        : widget.supportedEfforts.indexOf(widget.effort);
    final triggerModel =
        _movingTrigger ?? (serviceId: widget.serviceId, model: widget.model);
    final trigger = SizedBox(
      key: _anchor,
      child: AiChatCompactAction(
        key: widget.effortOnly ? null : ValueKey(triggerModel),
        showTooltip: false,
        tooltip: widget.effortOnly ? '思考强度' : '选择模型',
        label: widget.effortOnly
            ? widget.effort.label
            : triggerModel.model.isEmpty
            ? '选择模型'
            : triggerModel.model,
        labelFlex: 4,
        flexibleSuffix: false,
        suffix: null,
        trailingIcon: Icons.expand_more,
        onPressed: widget.enabled ? _open : null,
      ),
    );
    if (phone && widget.effortOnly) {
      if (IosPlatform.usesSystemGlass) {
        return IosMenuTrigger(
          label: '思考强度',
          items: [for (final effort in widget.supportedEfforts) effort.label],
          selected: widget.supportedEfforts.indexOf(widget.effort),
          onSelected: _enabled
              ? (index) => _chooseNative(_ModelMenuView.effort, index)
              : null,
          child: trigger,
        );
      }
      final extent = math.max(44.0, media.textScaler.scale(16) + 22);
      return ComposerPopover(
        controller: _glass,
        width: 182,
        height:
            16 +
            extent * widget.supportedEfforts.length +
            (_error == null ? 0 : 52),
        trigger: (_, _) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? _open : null,
          child: trigger,
        ),
        content: (_, close) => ListView(
          key: const ValueKey('ai-model-popover'),
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (var i = 0; i < widget.supportedEfforts.length; i++)
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 21),
                onPressed: !_enabled
                    ? null
                    : widget.supportedEfforts[i] == widget.effort
                    ? close
                    : () => _choose(i),
                child: SizedBox(
                  height: extent,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.supportedEfforts[i].label,
                          style: TextStyle(
                            fontSize: 16,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      if (widget.supportedEfforts[i] == widget.effort)
                        Icon(
                          CupertinoIcons.check_mark,
                          color: colors.onSurface,
                          size: 18,
                        ),
                    ],
                  ),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(_error!),
              ),
          ],
        ),
      );
    }
    if (phone && !widget.effortOnly) {
      return _mobileModels(context, trigger, entries);
    }
    return MenuAnchor(
      controller: _portal,
      alignmentOffset: const Offset(0, 8),
      onClose: () {
        ++_choiceGeneration;
        if (_previousFocus?.context != null) _previousFocus?.requestFocus();
      },
      consumeOutsideTap: phone,
      reservedPadding: phone ? const EdgeInsets.all(16) : null,
      style: phone
          ? composerMenuStyle(context)
          : MenuStyle(
              alignment: Alignment.topLeft,
              backgroundColor: WidgetStatePropertyAll(colors.surface),
              surfaceTintColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
              padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              side: WidgetStatePropertyAll(
                BorderSide(color: colors.outlineVariant),
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              elevation: const WidgetStatePropertyAll(0),
            ),
      menuChildren: [
        Focus(
          focusNode: _focus,
          onKeyEvent: _key,
          child: Container(
            key: const ValueKey('ai-model-popover'),
            width: width,
            constraints: BoxConstraints(maxHeight: maxHeight),
            padding: const EdgeInsets.all(6),
            child: Builder(
              builder: (context) {
                final content = SingleChildScrollView(
                  controller: _scroll,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_view != _ModelMenuView.root)
                        Row(
                          children: [
                            if (widget.combinedMenu)
                              AiChatCompactAction(
                                tooltip: '返回模型选单',
                                icon: Icons.arrow_back,
                                onPressed: _working
                                    ? null
                                    : () => _show(_ModelMenuView.root),
                              ),
                            Expanded(
                              child: Text(
                                _view == _ModelMenuView.models
                                    ? '模型'
                                    : _view == _ModelMenuView.services
                                    ? '服务'
                                    : '思考强度',
                                style: phone
                                    ? Theme.of(context).textTheme.titleMedium
                                    : Theme.of(context).textTheme.labelMedium,
                              ),
                            ),
                            if (_working)
                              const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.4,
                                ),
                              ),
                          ],
                        ),
                      if (_view != _ModelMenuView.root)
                        const SizedBox(height: 4),
                      for (var index = 0; index < count; index++) ...[
                        if (view == _ModelMenuView.models &&
                            entries[index].serviceName.isNotEmpty &&
                            (index == 0 ||
                                entries[index - 1].serviceId !=
                                    entries[index].serviceId))
                          Padding(
                            key: ValueKey(entries[index].serviceId),
                            padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
                            child: Row(
                              children: [
                                ServiceMark(
                                  entries[index].serviceName,
                                  _address(entries[index].serviceId),
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    entries[index].serviceName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.labelSmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (phone && _view != _ModelMenuView.root)
                          ListTile(
                            key: _rowKeys[index],
                            minTileHeight: 46,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            title: Text(
                              values[index],
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                            selected: selected == index,
                            selectedTileColor: colors.onSurface.withValues(
                              alpha: .06,
                            ),
                            trailing: selected == index
                                ? Icon(
                                    Icons.check,
                                    size: 20,
                                    color: colors.onSurface,
                                  )
                                : null,
                            onTap: _enabled ? () => chooseRow(index) : null,
                          )
                        else
                          Semantics(
                            selected:
                                _view != _ModelMenuView.root &&
                                selected == index,
                            child: AiChatCompactAction(
                              showTooltip: false,
                              key: _rowKeys[index],
                              tooltip: _view == _ModelMenuView.root
                                  ? index == 0
                                        ? '选择模型'
                                        : index == 1
                                        ? '选择思考强度'
                                        : '选择服务'
                                  : values[index],
                              icon: _view == _ModelMenuView.root
                                  ? index == 0
                                        ? Icons.auto_awesome_outlined
                                        : index == 1
                                        ? Icons.psychology_outlined
                                        : Icons.dns_outlined
                                  : null,
                              label: _view == _ModelMenuView.root
                                  ? index == 0
                                        ? '模型'
                                        : index == 1
                                        ? '思考强度'
                                        : '服务'
                                  : values[index],
                              suffix: _view == _ModelMenuView.root
                                  ? Padding(
                                      padding: const EdgeInsets.only(left: 12),
                                      child: Text(
                                        index == 0
                                            ? widget.model
                                            : index == 1
                                            ? widget.effort.label
                                            : _serviceName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    )
                                  : null,
                              trailingIcon: _view == _ModelMenuView.root
                                  ? Icons.chevron_right
                                  : selected == index
                                  ? Icons.check
                                  : null,
                              selected: _highlight == index,
                              onPressed: _enabled ? () => chooseRow(index) : null,
                            ),
                          ),
                      ],
                      if (_view == _ModelMenuView.models && values.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            '暂无模型',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            _error!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                );
                final platform = Theme.of(context).platform;
                if (platform == TargetPlatform.android ||
                    platform == TargetPlatform.iOS) {
                  return ScrollConfiguration(
                    behavior: ScrollConfiguration.of(
                      context,
                    ).copyWith(scrollbars: false),
                    child: content,
                  );
                }
                return EcjtuScrollbar(controller: _scroll, child: content);
              },
            ),
          ),
        ),
      ],
      child: trigger,
    );
  }
}

class _ModelOptions extends StatefulWidget {
  const _ModelOptions({
    super.key,
    required this.initialOffset,
    required this.row,
    required this.count,
    required this.builder,
  });
  final double initialOffset, row;
  final int count;
  final IndexedWidgetBuilder builder;
  @override
  State<_ModelOptions> createState() => _ModelOptionsState();
}

class _ModelOptionsState extends State<_ModelOptions> {
  late final scroll = ScrollController(
    initialScrollOffset: widget.initialOffset,
    keepScrollOffset: false,
  );
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: scroll,
    child: ListView.builder(
      controller: scroll,
      padding: EdgeInsets.zero,
      itemExtent: widget.row,
      itemCount: widget.count,
      itemBuilder: widget.builder,
    ),
  );
}

class AiChatSendButton extends StatelessWidget {
  const AiChatSendButton({
    super.key,
    required this.busy,
    required this.onPressed,
  });
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (EcjtuMetrics.phoneLayout(context)) {
      final glass = EcjtuGlass.of(context);
      return Tooltip(
        message: busy ? '停止' : '发送',
        child: SizedBox.square(
          key: const ValueKey('ai-send'),
          dimension: 34,
          child: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: onPressed,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: onPressed == null
                    ? glass.text.withValues(alpha: .09)
                    : glass.text,
              ),
              child: Center(
                child: AiChatIcon(
                  busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                  size: busy ? 16 : 21,
                  color: onPressed == null ? glass.muted : glass.mobileCanvas,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Tooltip(
      message: busy ? '停止' : '发送',
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        label: busy ? '停止' : '发送',
        child: SizedBox(
          key: const ValueKey('ai-send'),
          width: 34,
          height: 34,
          child: EcjtuDialogAction(
            label: busy ? '停止' : '发送',
            onPressed: onPressed,
            selected: !busy,
            padding: EdgeInsets.zero,
            content: AiChatIcon(
              busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
              size: 18,
              color: onPressed == null
                  ? colors.onSurface.withValues(alpha: .3)
                  : colors.primary,
            ),
          ),
        ),
      ),
    );
  }
}
