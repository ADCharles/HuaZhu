import 'dart:ui' show ImageFilter;

import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation, Tolerance;

import '../../widgets/ios_glass.dart';
import '../../platform/ios_platform.dart';
import 'package:huazhu/widgets/ecjtu_feedback.dart';
import '../../widgets/ecjtu_mobile_shell.dart' show EcjtuMobileHeader, PaneGlassPulse;
import '../../widgets/mobile_sheet.dart';
import '../../widgets/mobile_sheet_header.dart';
import 'package:flutter/services.dart' show HapticFeedback, LogicalKeyboardKey;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show GlassFocus, LocalBackdropScope, NativeBackdropStack, NativeBackdrop;
import '../../widgets/mobile_glass_search.dart';
import 'chat_models.dart';
import 'chat_conversation_drawer.dart';
import '../../widgets/mobile_chrome_button.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoIcons;
import '../../theme/ecjtu_glass.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../widgets/ecjtu_widgets.dart';
import 'chat_controller.dart';
import 'chat_inline_page.dart';
import 'chat_ui_widgets.dart';
import 'chat_execution_mode.dart';

typedef AiChatConversationItem = ({String id, String title});

class AiChatConversationSidebar extends StatelessWidget {
  const AiChatConversationSidebar({
    super.key,
    required this.controller,
    this.onSettings,
    this.onBack,
    this.backTitle = '返回工作台',
  });
  final AiChatController controller;
  final VoidCallback? onSettings, onBack;
  final String backTitle;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      border: Border(
        right: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: AiChatCompactAction(
            tooltip: '设置',
            icon: Icons.settings_outlined,
            label: '设置',
            onPressed: onSettings,
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: AiChatCompactAction(
            tooltip: '新对话',
            glyph: const EcjtuIcon('smart_work_clipboard', size: 17),
            label: '新对话',
            onPressed: _idle(controller) ? controller.newConversation : null,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _localList(
            controller,
            listKey: const ValueKey('ai-conversation-sidebar-list'),
          ),
        ),
        if (onBack != null)
          Align(
            alignment: Alignment.centerLeft,
            child: EcjtuBackAction(label: backTitle, onPressed: onBack),
          ),
      ],
    ),
  );
}

bool _idle(AiChatController controller) =>
    !controller.loading && !controller.saving;
Widget _localList(
  AiChatController controller, {
  Key? listKey,
  VoidCallback? onOpen,
}) => _ConversationList(
  listKey: listKey,
  sessions: [
    for (final session in controller.visibleSessions)
      (id: session.id, title: session.title),
  ],
  selected: controller.activeSessionId,
  enabled: _idle(controller),
  onSelect: (id) async {
    await controller.switchConversation(id);
    onOpen?.call();
  },
  onRename: controller.renameConversation,
  onDelete: controller.deleteConversation,
);

class AiChatConversationsPopover extends StatelessWidget {
  const AiChatConversationsPopover({
    super.key,
    required this.controller,
    this.onManage,
  });
  final AiChatController controller;
  final VoidCallback? onManage;
  @override
  Widget build(BuildContext context) => AiChatCompactAction(
    tooltip: '对话记录',
    glyph: const EcjtuIcon('smart_work_list', size: 17),
    onPressed: onManage,
  );
}

class AiChatConversationsDialog extends StatefulWidget {
  const AiChatConversationsDialog({
    super.key,
    required this.controller,
    this.onBack,
    this.onSettings,
    this.hasDraft = false,
    this.hasEntries,
  });
  final bool hasDraft;
  final bool? hasEntries;
  final AiChatController controller;
  final VoidCallback? onBack, onSettings;

  @override
  State<AiChatConversationsDialog> createState() => _ConversationsDialogState();
}

class _ConversationsDialogState extends State<AiChatConversationsDialog> {
  AiChatConversationListPage? _page;

  @override
  void didUpdateWidget(AiChatConversationsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.onBack != widget.onBack ||
        oldWidget.onSettings != widget.onSettings) {
      _page = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final onBack = widget.onBack;
    final sessions = controller.sessions;
    final running = controller.runningConversations;
    final selected = controller.activeSessionId;
    final mobile = AiChatConversationApi.mobileTitles;
    final agent = controller.supportsAgentMode;
    late final hasContent =
        widget.hasDraft ||
        (widget.hasEntries ?? controller.entries.isNotEmpty) ||
        controller.stagedAttachments.isNotEmpty;
    bool visible(AiChatSession session) =>
        !mobile ||
        !session.isEmptyPlaceholder ||
        running.contains(session.id) ||
        (session.id == selected && hasContent);

    // Streaming can replace the active session without changing any list row.
    // Compare only the displayed metadata, without retaining message histories.
    final page = _page;
    if (mobile &&
        !agent &&
        page != null &&
        page.selected == selected &&
        page.loading == controller.loading &&
        page.historyError == controller.memoryError &&
        page.enabled == _idle(controller) &&
        page.running == controller.busy &&
        setEquals(page.runningSessions, running)) {
      var index = 0;
      var same = true;
      for (final session in sessions) {
        if (!visible(session)) continue;
        if (index >= page.sessions.length ||
            page.sessions[index].id != session.id ||
            page.sessions[index].title != session.title ||
            page.sessionModes[session.id] != session.mode ||
            page.pinnedSessions.contains(session.id) != session.pinned) {
          same = false;
          break;
        }
        index++;
      }
      if (same && index == page.sessions.length) return page;
    }

    final items = <AiChatConversationItem>[];
    final pinned = <String>{};
    final modes = <String, AiChatMode>{};
    final workspaces = <String, String>{};
    for (final session in sessions) {
      if (!visible(session)) continue;
      items.add((id: session.id, title: session.title));
      if (session.pinned) pinned.add(session.id);
      modes[session.id] = session.mode;
      if (agent && session.mode == AiChatMode.agent) {
        workspaces[session.id] = controller.sessionWorkspace(session);
      }
    }
    return _page = AiChatConversationListPage(
      onSettings: widget.onSettings,
      sessions: items,
      pinnedSessions: pinned,
      selected: selected,
      loading: controller.loading,
      historyError: controller.memoryError,
      workspaces: agent ? controller.workspaces : const [],
      sessionModes: modes,
      sessionWorkspaces: workspaces,
      activeWorkspace: agent ? controller.workspace : '',
      runningSessions: running,
      onMove: controller.moveConversation,
      enabled: _idle(controller),
      running: controller.busy,
      onStop: controller.cancel,
      onBack: () => onBack?.call(),
      onSelect: (id) async {
        await controller.switchConversation(id);
        onBack?.call();
      },
      onNew: () async {
        await controller.newConversation();
        onBack?.call();
      },
      onRename: controller.renameConversation,
      onDelete: controller.deleteConversation,
    );
  }
}

class AiChatConversationListPage extends StatefulWidget {
  const AiChatConversationListPage({
    super.key,
    required this.sessions,
    required this.selected,
    required this.enabled,
    required this.onBack,
    required this.onSelect,
    required this.onNew,
    required this.onRename,
    required this.onDelete,
    this.running = false,
    this.onStop,
    this.navigation,
    this.loading = false,
    this.historyError,
    this.workspaces = const [],
    this.sessionWorkspaces = const {},
    this.activeWorkspace = '',
    this.runningSessions = const {},
    this.pinnedSessions = const {},
    this.onMove,
    this.sessionModes = const {},
    this.onSettings,
  });
  final VoidCallback? onSettings;
  final List<AiChatConversationItem> sessions;
  final String? selected;
  final bool enabled, running, loading;
  final String? historyError;
  final VoidCallback onBack;
  final VoidCallback? onStop;
  final Widget? navigation;
  final List<String> workspaces;
  final Map<String, String> sessionWorkspaces;
  final Map<String, AiChatMode> sessionModes;
  final String activeWorkspace;
  final Set<String> runningSessions, pinnedSessions;
  final Future<void> Function(String, String)? onMove;
  final Future<void> Function(String) onSelect, onDelete;
  final Future<void> Function(String, String) onRename;
  final Future<void> Function() onNew;
  @override
  State<AiChatConversationListPage> createState() =>
      _ConversationListPageState();
}

class _ConversationListPageState extends State<AiChatConversationListPage>
    with TickerProviderStateMixin {
  late final AnimationController _slide, _tools;
  bool _toolsFromSelection = false;

  @override
  void initState() {
    super.initState();
    _slide = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.dismissed) _selection.clear();
        if (!status.isAnimating && widget.pinnedSessions.length > 2) {
          // Discard the collapsed cells once their height reaches zero.
          setState(() {});
        }
      });
    _tools = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
  }

  void _moveSelection(bool selecting) {
    final target = selecting ? 1.0 : 0.0;
    if (!EcjtuGlass.of(context).mobile || MediaQuery.disableAnimationsOf(context)) {
      _slide.value = _tools.value = target;
      return;
    }

    final motion = SpringSimulation(
      const SpringDescription(mass: 1, stiffness: 420, damping: 40.55),
      _slide.value,
      target,
      _slide.velocity,
      tolerance: const Tolerance(distance: .001, velocity: .02),
      snapToEnd: true,
    );
    // Keep the same pulse on a reversal until the toolbar reaches either end.
    if (!_tools.isAnimating) _toolsFromSelection = !selecting;
    if (selecting) {
      _slide.animateWith(motion);
      _tools.forward();
    } else {
      _slide.animateBackWith(motion);
      _tools.reverse();
    }
  }

  String _query = '';
  Future<void> _search() async {
    final source = context
        .findAncestorWidgetOfExactType<AiChatConversationsDialog>()
        ?.controller;
    final histories = {
      for (final session in source?.sessions ?? const <AiChatSession>[])
        session.id: session.id == source?.activeSessionId
            ? source!.entries
            : session.entries,
    };
    final sessions = {for (final item in widget.sessions) item.id: item};
    var query = '';
    String? lastQuery;
    late RegExp pattern;
    final hits = <({AiChatConversationItem item, String? excerpt})>[];

    void search() {
      if (lastQuery == query) return;
      lastQuery = query;
      hits.clear();
      if (query.isEmpty) return;
      pattern = RegExp(
        RegExp.escape(query),
        caseSensitive: false,
        unicode: true,
      );
      for (final item in sessions.values) {
        String? excerpt;
        final history = histories[item.id] ?? const <AiChatEntry>[];
        for (final entry in history.reversed) {
          if (entry.kind != AiChatEntryKind.user &&
              entry.kind != AiChatEntryKind.assistant) {
            continue;
          }
          final match = pattern.firstMatch(entry.text);
          if (match == null) continue;
          final before = entry.text
              .substring(0, match.start)
              .characters
              .takeLast(9)
              .toString();
          final after = entry.text.substring(match.end).characters.take(48);
          excerpt = (before + match[0]! + after.toString()).replaceAll(
            '\n',
            ' ',
          );
          if (match.start > before.length) excerpt = '…$excerpt';
          break;
        }
        if (excerpt == null && !pattern.hasMatch(item.title)) continue;
        hits.add((item: item, excerpt: excerpt));
      }
    }

    final selected = await showMobileSheet<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
        final colors = EcjtuGlass.of(ctx);
        search();
        Widget highlight(String value, bool title) {
          final match = query.isEmpty ? null : pattern.firstMatch(value);
          return Text.rich(TextSpan(children: [
            if (match == null) TextSpan(text: value) else ...[
              TextSpan(text: value.substring(0, match.start)),
              TextSpan(text: match[0], style: TextStyle(color: colors.accent, fontWeight: FontWeight.w600)),
              TextSpan(text: value.substring(match.end)),
            ],
          ]), maxLines: title ? 1 : 2, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: title ? 17 : 15, color: title ? colors.text : colors.muted));
        }
        return Material(type: MaterialType.transparency, child: MobileSheetViewport(
          glassHeader: true,
          header: Padding(padding: const EdgeInsets.fromLTRB(20,20,20,12),
            child: SizedBox(height: 44, child: NavigationToolbar(
              leading: MobileChromeButton(settings: MobileChromeButton.aiToolbar(ctx), onTap: () => Navigator.pop(ctx),
                icon: Icon(CupertinoIcons.xmark, size: 21, color: colors.text, semanticLabel: '关闭')),
              middle: Text('搜索对话', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: colors.text)),
              trailing: const SizedBox.square(dimension: 44)))),
          search: MobileGlassSearch(key: const ValueKey('ai-conversation-search'),
            inScene: true,
            autofocus: true, placeholder: '搜索标题和消息',
            onChanged: (value) {
              final next = value.trim();
              if (next != query) refresh(() => query = next);
            }),
          content: query.isEmpty ? const SizedBox.expand() : hits.isEmpty ? const Center(child: Text('没有找到匹配的对话'))
            : ListView.builder(
              key: ValueKey(query),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, MobileSheetViewport.inset, 20, 94),
              itemCount: hits.length,
              itemBuilder: (_, index) {
                final hit = hits[index];
                return CupertinoButton(
                  key: ValueKey(hit.item.id),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  onPressed: () => Navigator.pop(ctx, hit.item.id),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    highlight(hit.item.title, true),
                    if (hit.excerpt != null) ...[const SizedBox(height: 5), highlight(hit.excerpt!, false)],
                  ]));
              }),
        ));
      }),
    );
    if (mounted && selected != null && widget.enabled) await widget.onSelect(selected);
  }

  bool _allPins = false;
  void _togglePins()=>setState(()=>_allPins=!_allPins);
  bool _selecting = false;
  bool _deleting = false;
  final _selection = <String>{};
  String? _error;

  @override
  void didUpdateWidget(covariant AiChatConversationListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selection.isEmpty) return;
    final ids = widget.sessions.map((session) => session.id).toSet();
    _selection.removeWhere((id) => !ids.contains(id));
  }

  final _historySource = GlobalKey();
  bool _menuOpen = false;
  LocalHistoryEntry? _selectionHistory;

  Future<void> _showMenu(_ConversationRowState row) async {
    if (_menuOpen || _selecting) return;
    final tile = row.context.findRenderObject();
    final overlay = Navigator.of(context, rootNavigator: true).overlay?.context.findRenderObject();
    if (tile is! RenderBox || overlay is! RenderBox || !tile.hasSize) return;
    final rect = Rect.fromPoints(
      tile.localToGlobal(Offset.zero, ancestor: overlay),
      tile.localToGlobal(tile.size.bottomRight(Offset.zero), ancestor: overlay),
    );
    final id = row.widget.session.id;
    final items = row._items;
    final colors = EcjtuGlass.of(context);
    final settings = MobileChromeButton.menuMaterial(context).copyWith(
      glassColor: colors.dark ? const Color(0xC6252529) : const Color(0xDCF9F9FB),
      blur: 12,
      backdropLens: (height: 12.0, amount: 16.0),
    );
    final media = MediaQuery.of(context);
    final width = (overlay.size.width - 32).clamp(0.0, 246.0);
    final left = rect.left.clamp(16.0, overlay.size.width - width - 16);
    final rowHeight = (media.textScaler.scale(17) * 1.3 + 18).clamp(46.0, double.infinity);
    final bottom = overlay.size.height - media.viewInsets.bottom - media.padding.bottom - 12;
    final top = media.padding.top + 12;
    final below = bottom - rect.bottom - 5;
    final above = rect.top - top - 5;
    final full = rowHeight * items.length + 21;
    final upward = below < full && above > below;
    final height = (upward ? above : below).clamp(0.0, full);
    final y = upward ? rect.top - height - 5 : rect.bottom + 5;
    _menuOpen = true;
    HapticFeedback.selectionClick();
    row._highlight(true);
    try {
      final action = await showGeneralDialog<String>(
        context: context,
        barrierLabel: '收起菜单',
        barrierDismissible: true,
        barrierColor: const Color(0x18000000),
        transitionDuration: const Duration(milliseconds: 185),
        pageBuilder: (ctx, _, _) => Stack(children: [
          Positioned(
            top: y, left: left, width: width, height: height,
            child: LocalBackdropScope(
              source: _historySource,
              child: Material(type: MaterialType.transparency,
                child: liquid.AdaptiveGlass(
                  settings: settings,
                  shape: const liquid.LiquidRoundedSuperellipse(borderRadius: 25),
                  quality: liquid.GlassQuality.premium,
                  child: row._menuContent((action) => Navigator.of(ctx).pop(action), colors, items, rowHeight),
                ),
              ),
            ),
          ),
        ]),
        transitionBuilder: (_, animation, _, child) {
          final progress = Curves.easeOutCubic.transform(animation.value);
          return Transform.scale(
            origin: Offset(left + 24 - overlay.size.width / 2,
                (upward ? y + height : y) - overlay.size.height / 2),
            scale: .88 + .12 * progress,
            child: Opacity(opacity: progress, child: child),
          );
        },
      );
      if (action != null && mounted && row.mounted && row.widget.session.id == id) {
        row._act(action);
      }
    } finally {
      _menuOpen = false;
      if (row.mounted) row._highlight(false);
    }
  }

  void _endSelection() {
    if (!mounted || !_selecting) return;
    final entry = _selectionHistory;
    _selectionHistory = null;
    _moveSelection(false);
    setState(() {
      _selecting = false;
      _query = '';
      _error = null;
    });
    entry?.remove();
  }

  void _startSelection([String? id]) {
    if (!_selecting && AiChatConversationApi.mobileTitles) {
      final route = ModalRoute.of(context);
      if (route != null) {
        _selectionHistory = LocalHistoryEntry(onRemove: () {
          _selectionHistory = null;
          if (mounted) _endSelection();
        }, impliesAppBarDismissal: false);
        route.addLocalHistoryEntry(_selectionHistory!);
      }
    }
    if (!_selecting) {
      _selection.clear();
      _moveSelection(true);
    }
    setState(() {
      _selecting = true;
      if (id != null) _selection.add(id);
    });
  }

  @override
  void dispose() {
    _selecting = false;
    _selectionHistory?.remove();
    _slide.dispose();
    _tools.dispose();
    super.dispose();
  }

  double get _toolTime => _toolsFromSelection ? 1 - _tools.value : _tools.value;

  // The second button and the centred title occupy intersecting bounds.
  // Use one reversible timeline so only one can paint in this area per frame.
  Widget _middleSlot({required bool title, required Widget child}) =>
      AnimatedBuilder(
        animation: _tools,
        child: child,
        builder: (_, content) {
          final outgoing = title == _toolsFromSelection;
          final split = _toolsFromSelection ? .26 : .36;
          final visibility = outgoing
              ? 1 - Interval(_toolsFromSelection ? 0 : .20, split,
                      curve: Curves.easeInOut)
                  .transform(_toolTime)
              : Interval(split, _toolsFromSelection ? .48 : .62,
                      curve: Curves.easeOut)
                  .transform(_toolTime);
          return Opacity(opacity: visibility, child: content);
        },
      );

  Widget _toolLabel(Widget child) => AnimatedBuilder(
    animation: _tools,
    child: child,
    builder: (_, label) {
      final sigma = PaneGlassPulse.blurAt(_toolTime);
      return ImageFiltered(
        enabled: sigma > .05,
        imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: label!,
      );
    },
  );

  Widget _pulse(Widget child, {bool besideNew = false}) => AnimatedBuilder(
    animation: _tools,
    child: child,
    builder: (_, button) {
      final scale = PaneGlassPulse.scaleAt(Curves.easeOutQuad.transform(_toolTime));
      return Transform.scale(
        alignment: besideNew ? const Alignment(-.4, 0) : Alignment.center,
        scale: 1 + (scale - 1) * (_toolsFromSelection ? 1.9 : 1.45),
        transformHitTests: false,
        child: button,
      );
    },
  );

  Widget _toolbarLayer({required bool selection, required Widget child}) {
    final active = selection == _selecting;
    return AnimatedBuilder(
      animation: _tools,
      child: child,
      builder: (_, content) {
        final t = _toolTime;
        final mix = const Interval(.16, .50, curve: Curves.easeInOut).transform(t);
        return _historyLayer(
          active: active,
          opacity: selection == _toolsFromSelection ? 1 - mix : mix,
          child: content!,
        );
      },
    );
  }

  void _toggle(String id) => setState(() {
    if (!_selection.remove(id)) _selection.add(id);
  });

  Future<void> _deleteSelected() async {
    if (_deleting) return;
    final ids = _selection.toList(growable: false);
    if (ids.isEmpty || !await _confirmConversationDelete(context, ids.length) || !mounted) return;
    setState(() {
      _error = null;
      _deleting = true;
    });
    try {
      for (final id in ids) {
        try {
          await widget.onDelete(id);
          if (mounted) setState(() => _selection.remove(id));
        } catch (_) {
          if (mounted) setState(() => _error = '部分对话未删除，请重试');
        }
      }
    } finally {
      if (mounted) {
        setState(() => _deleting = false);
        if (_selection.isEmpty) _endSelection();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final unique = {for (final item in widget.sessions) item.id: item}.values;
    final sessions = query.isEmpty
        ? unique.toList()
        : unique.where((item) => item.title.toLowerCase().contains(query)).toList();
    return _build(context, sessions);
  }

  Widget _build(BuildContext context, List<AiChatConversationItem> sessions) {
    final selected = widget.selected;
    final enabled = widget.enabled && !_deleting;
    final onBack = widget.onBack;
    final running = widget.running;
    final onStop = widget.onStop;
    final onNew = widget.onNew;
    final navigation = widget.navigation;
    final workspaces = widget.workspaces;
    final onMove = widget.onMove;
    final sessionWorkspaces = widget.sessionWorkspaces;
    final activeWorkspace = widget.activeWorkspace;
    final runningSessions = widget.runningSessions;
    final onSelect = widget.onSelect;
    final onRename = widget.onRename;
    final onDelete = widget.onDelete;
    final mobile = Theme.of(context).platform == TargetPlatform.android ||
        Theme.of(context).platform == TargetPlatform.iOS;
    final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [

          if (!mobile)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                EcjtuTextField(
                  key: const ValueKey('ai-conversation-search'),
                  decoration: const InputDecoration(hintText: '搜索对话'),
                  onChanged: (value) => setState(() => _query = value),

                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    AiChatAction(
                      label: _selecting ? '完成' : '多选',
                      onPressed: enabled
                          ? (_selecting ? _endSelection : () => _startSelection())
                          : null,
                    ),
                    if (_selecting) ...[
                      const SizedBox(width: 6),
                      AiChatAction(
                        label: '全选',
                        onPressed: !enabled
                            ? null
                            : () => setState(
                                () => _selection.addAll(
                                  sessions.map((s) => s.id),
                                ),
                              ),
                      ),
                      const Spacer(),
                      AiChatAction(
                        label: '删除 (${_selection.length})',
                        onPressed: enabled && _selection.isNotEmpty
                            ? _deleteSelected
                            : null,
                      ),
                    ],
                  ],
                ),
                if (_error != null) Text(_error!),
              ],
            ),
          ),
          if (navigation != null)
            Padding(padding: const EdgeInsets.all(12), child: navigation),
          Expanded(
            child: AiChatConversationDrawer.history(NativeBackdropStack(
              sourceKey: mobile ? _historySource : null,
              sheet: mobile,
              children: [
                _HistoryViewport(
                  mobile: mobile,
                  hasFooter: !_selecting || _selection.isNotEmpty,
                  child: sessions.isEmpty
                ? Align(
                    alignment: mobile ? Alignment.center : Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: widget.loading
                          ? const Row(mainAxisSize: MainAxisSize.min, children: [
                              SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                              SizedBox(width: 10),
                              Flexible(child: Text('正在加载对话记录…')),
                            ])
                          : Text(widget.historyError ?? (_query.trim().isEmpty
                              ? '暂无对话记录' : '没有找到匹配的对话')),
                    ),
                  )
                : workspaces.isNotEmpty && onMove != null
                ? _WorkspaceConversations(
                    workspaces: workspaces,
                    sessions: sessions,
                    sessionWorkspaces: sessionWorkspaces,
                    activeWorkspace: activeWorkspace,
                    selected: selected,
                    enabled: enabled,
                    runningSessions: runningSessions,
                    onMove: onMove,
                    onSelect: onSelect,
                    onRename: onRename,
                    onDelete: onDelete,
                    sessionModes: widget.sessionModes,
                    selection: _selection,
                    onToggle: _selecting ? _toggle : null,
                  )
                : _ConversationList(
                    listKey: const ValueKey('ai-conversation-popover-list'),
                    sessions: sessions,
                    selected: selected,
                    enabled: enabled,
                    onSelect: onSelect,
                    onRename: onRename,
                    onDelete: onDelete,
                    sessionModes: widget.sessionModes,
                    selection: _selection,
                    onToggle: _selecting ? _toggle : null,
                  ),
                ),
                const SizedBox.shrink(),
              ],
            )),
          ),
        ],
      );
    if (mobile) {
      final palette = EcjtuGlass.of(context);
      final ink = palette.text;
      final accent = palette.accent;
      Widget action(IconData icon, String label, VoidCallback? tap) =>
          CupertinoButton(
            minimumSize: const Size.square(44),
            padding: EdgeInsets.zero,
            onPressed: tap,
            child: Icon(icon, size: 21, color: tap == null
                ? palette.muted.withValues(alpha: .5)
                : ink, semanticLabel: label),
          );
      Widget group(List<Widget> actions) => LocalBackdropScope(
        source: _historySource,
        child: _HistoryActions(child: Row(mainAxisSize: MainAxisSize.min, children: actions)),
      );
      Widget command(IconData icon, String label, VoidCallback? tap, {bool primary = false}) {
        final fill = primary ? accent : Color.alphaBlend(
          accent.withValues(alpha: palette.dark ? .17 : .1), palette.mobileCanvas,
        );
        final text = tap == null
            ? palette.muted
            : primary
                ? (ThemeData.estimateBrightnessForColor(fill) == Brightness.dark
                    ? Colors.white : Colors.black87)
                : accent;
        return group([
          CupertinoButton(
            minimumSize: const Size.square(44),
            borderRadius: BorderRadius.circular(22),
            padding: const EdgeInsets.symmetric(horizontal: 13),
            color: fill,
            onPressed: tap,
            child: _toolLabel(Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 19, color: text),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w500, color: text,
              )),
            ])),
          ),
        ]);
      }
      return Stack(fit: StackFit.expand, children: [
        ColoredBox(
          color: palette.mobileCanvas,
          child: Stack(fit: StackFit.expand, children: [
            body,
            Positioned(
              top: EcjtuMobileHeader.topGap,
              left: EcjtuMobileHeader.sideInset, right: EcjtuMobileHeader.sideInset,
              height: EcjtuMobileHeader.toolbarExtent,
              child: _toolbarLayer(
                selection: true,
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  _pulse(group([CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    onPressed: enabled ? _endSelection : null,
                    child: _toolLabel(Text('完成', style: TextStyle(
                      color: accent, fontSize: 16, fontWeight: FontWeight.w500,
                    ))),
                  )])),
                  Flexible(child: _middleSlot(title: true, child: Text(_selection.isEmpty ? '选择对话' : '已选 ${_selection.length}', maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w500)))),
                  group([CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    onPressed: !enabled || sessions.isEmpty ? null : () {
                      final shown = sessions.map((s) => s.id).toSet();
                      setState(() {
                        if (_selection.containsAll(shown)) {
                          _selection.removeAll(shown);
                        } else {
                          _selection.addAll(shown);
                        }
                      });
                    },
                    child: _toolLabel(AnimatedSize(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero : const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.centerRight,
                      child: Text(sessions.isNotEmpty && sessions.every((s) => _selection.contains(s.id))
                          ? '取消全选' : '全选', style: TextStyle(color: sessions.isEmpty ? palette.muted : accent, fontSize: 16)),
                    )),
                  )]),
                ]),
              ),
            ),
            Positioned(
              right: EcjtuMobileHeader.sideInset,
              bottom: 16 + MediaQuery.paddingOf(context).bottom,
              child: _historyFooter(
                context,
                visible: _selecting && _selection.isNotEmpty,
                child: group([
                  CupertinoButton(
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    onPressed: enabled ? _deleteSelected : null,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(CupertinoIcons.trash, size: 20, color: Theme.of(context).colorScheme.error),
                      const SizedBox(width: 6),
                      Text('删除所选', style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w500,
                        color: Theme.of(context).colorScheme.error,
                      )),
                    ]),
                  ),
                ]),
              ),
            ),
            Positioned(
              top: EcjtuMobileHeader.topGap,
              left: EcjtuMobileHeader.sideInset,
              height: EcjtuMobileHeader.toolbarExtent,
              child: _toolbarLayer(
                selection: false,
                child: Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
                  command(CupertinoIcons.square_pencil, '新建',
                      enabled ? onNew : null, primary: true),
                  const SizedBox(width: 10),
                  _middleSlot(
                    title: false,
                    child: _pulse(
                      command(CupertinoIcons.checkmark_circle, '多选',
                          enabled && sessions.isNotEmpty ? () => _startSelection() : null),
                      besideNew: true,
                    ),
                  ),
                ])),
              ),
            ),
            Positioned(
              left: EcjtuMobileHeader.sideInset,
              bottom: 16 + MediaQuery.paddingOf(context).bottom,
              child: _historyFooter(
                context,
                visible: !_selecting,
                child: group([
                  action(CupertinoIcons.search, '搜索对话', enabled && !widget.loading ? _search : null),
                  if (widget.onSettings != null) action(CupertinoIcons.gear, 'AI设置', widget.onSettings),
                  if (running && onStop != null) action(CupertinoIcons.stop_circle, '停止', onStop),
                ]),
              ),
            ),
          ]),
        ),
        Positioned(
          top: EcjtuMobileHeader.topGap,
          right: EcjtuMobileHeader.sideInset,
          height: EcjtuMobileHeader.toolbarExtent,
          child: _toolbarLayer(
            selection: false,
            child: Center(child: AiChatConversationDrawer.returnButton(onBack)),
          ),
        ),
      ]);
    }
    return AiChatInlinePage(
      key: const ValueKey('ai-conversations-inline'),
      title: '对话记录',
      onBack: onBack,
      running: running,
      onStop: onStop,
      actions: [AiChatAction(label: '新对话', onPressed: enabled ? onNew : null)],
      child: body,
    );
  }
}

class _WorkspaceConversations extends StatefulWidget {
  const _WorkspaceConversations({
    required this.workspaces,
    required this.sessions,
    required this.sessionWorkspaces,
    required this.activeWorkspace,
    required this.selected,
    required this.enabled,
    required this.runningSessions,
    required this.onMove,
    required this.onSelect,
    required this.onRename,
    required this.onDelete,
    this.sessionModes = const {},
    this.selection = const {},
    this.onToggle,
  });
  final List<String> workspaces;
  final List<AiChatConversationItem> sessions;
  final Map<String, String> sessionWorkspaces;
  final String activeWorkspace;
  final String? selected;
  final bool enabled;
  final Set<String> runningSessions;
  final Future<void> Function(String, String) onMove, onRename;
  final Future<void> Function(String) onSelect, onDelete;
  final Map<String, AiChatMode> sessionModes;
  final Set<String> selection;
  final ValueChanged<String>? onToggle;
  @override
  State<_WorkspaceConversations> createState() =>
      _WorkspaceConversationsState();
}

class _WorkspaceConversationsState extends State<_WorkspaceConversations> {
  final _expanded = <String>{};
  @override
  void initState() {
    super.initState();
    _expanded.add(widget.activeWorkspace);
  }

  @override
  void didUpdateWidget(_WorkspaceConversations oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeWorkspace != widget.activeWorkspace) {
      _expanded.add(widget.activeWorkspace);
    }
  }

  Future<void> _move(String id, String path) async {
    try {
      await widget.onMove(id, path);
      if (mounted) setState(() => _expanded.add(path));
    } catch (_) {
      if (mounted)
        showEcjtuFeedback(context, '对话暂时无法移动，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = <WidgetBuilder>[];
    for (final session in widget.sessions.where(
      (s) => !widget.sessionWorkspaces.containsKey(s.id),
    )) {
      items.add(
        (context) => _ConversationRow(
          key: ValueKey(session.id),
          session: session,
          selected: session.id == widget.selected,
          enabled: widget.enabled,
          onSelect: widget.onSelect,
          onRename: widget.onRename,
          onDelete: widget.onDelete,
          mode: widget.sessionModes[session.id],
          checked: widget.selection.contains(session.id),
          onToggle: widget.onToggle,
        ),
      );
    }
    for (final workspace in widget.workspaces) {
      final sessions = widget.sessions
          .where(
            (session) =>
                p.equals(widget.sessionWorkspaces[session.id] ?? '', workspace),
          )
          .toList();
      items.add(
        (context) => DragTarget<String>(
          key: ValueKey('ai-workspace-drop-$workspace'),
          onWillAcceptWithDetails: (details) =>
              widget.enabled &&
              !widget.runningSessions.contains(details.data) &&
              widget.sessionWorkspaces.containsKey(details.data) &&
              !p.equals(widget.sessionWorkspaces[details.data]!, workspace),
          onAcceptWithDetails: (details) => _move(details.data, workspace),
          builder: (context, candidates, _) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AiChatCompactAction(
              tooltip: workspace,
              showTooltip: false,
              label: '${p.basename(workspace)}  ·  ${sessions.length}',
              glyph: const AiChatIcon(Icons.folder_open_outlined, size: 17),
              trailingIcon: _expanded.contains(workspace)
                  ? Icons.expand_more
                  : Icons.chevron_right,
              selected: candidates.isNotEmpty,
              onPressed: () => setState(() {
                if (!_expanded.remove(workspace)) _expanded.add(workspace);
              }),
            ),
          ),
        ),
      );
      if (!_expanded.contains(workspace)) continue;
      for (final session in sessions) {
        items.add((context) {
          final row = _ConversationRow(
            key: ValueKey(session.id),
            session: session,
            selected: session.id == widget.selected,
            enabled: widget.enabled,
            onSelect: widget.onSelect,
            onRename: widget.onRename,
            onDelete: widget.onDelete,
            mode: widget.sessionModes[session.id],
            checked: widget.selection.contains(session.id),
            onToggle: widget.onToggle,
          );
          return Padding(
            padding: const EdgeInsets.only(left: 14),
            child: Draggable<String>(
              key: ValueKey('ai-conversation-drag-${session.id}'),
              data: session.id,
              maxSimultaneousDrags:
                  widget.enabled && !widget.runningSessions.contains(session.id)
                  ? 1
                  : 0,
              feedback: Material(
                elevation: 2,
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 240,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      session.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              childWhenDragging: Opacity(opacity: .4, child: row),
              child: row,
            ),
          );
        });
      }
    }
    final phone = AiChatConversationApi.mobileTitles;
    if (phone) items.add(_conversationTail);
    return ListView.builder(
      key: const ValueKey('ai-workspace-conversations'),
      padding: _conversationInsets(context, phone),
      itemCount: items.length,
      itemBuilder: (context, index) => items[index](context),
    );
  }
}

class _ConversationList extends StatelessWidget {
  const _ConversationList({
    this.listKey,
    required this.sessions,
    required this.selected,
    required this.enabled,
    required this.onSelect,
    required this.onRename,
    required this.onDelete,
    this.sessionModes = const {},
    this.selection = const {},
    this.onToggle,
  });
  final Key? listKey;
  final List<AiChatConversationItem> sessions;
  final String? selected;
  final bool enabled;
  final Future<void> Function(String) onSelect, onDelete;
  final Future<void> Function(String, String) onRename;
  final Map<String, AiChatMode> sessionModes;
  final Set<String> selection;
  final ValueChanged<String>? onToggle;
  @override
  Widget build(BuildContext context) {
    final owner = context.findAncestorStateOfType<_ConversationListPageState>();
    final phone = AiChatConversationApi.mobileTitles && owner != null;
    final pins = owner?.widget.pinnedSessions ?? const <String>{};
    const visiblePins = 2;
    final changingPins = phone && pins.length > visiblePins && owner._slide.isAnimating;
    final all = owner?._allPins == true || onToggle != null || changingPins;
    final List<Object> rows;
    if (!phone) {
      rows = sessions;
    } else if (pins.isEmpty) {
      rows = [if (sessions.isNotEmpty) '聊天', ...sessions];
    } else {
      final pinned = <AiChatConversationItem>[];
      final chats = <AiChatConversationItem>[];
      for (final session in sessions) {
        (pins.contains(session.id) ? pinned : chats).add(session);
      }
      rows = [
        if (pinned.isNotEmpty) ...[
          '置顶',
          ...pinned.take(all ? pinned.length : visiblePins),
          if (pinned.length > visiblePins && (onToggle == null || changingPins))
            owner._allPins ? '收起' : '查看全部',
          const SizedBox(height: 26),
        ],
        if (chats.isNotEmpty) ...['聊天', ...chats],
      ];
    }
    if (phone) rows.add(_conversationTail(context));
    final indices = phone && pins.length > visiblePins
        ? {
            for (final (index, item) in rows.indexed)
              if (item is AiChatConversationItem) item.id: index,
          }
        : null;
    final colors = EcjtuGlass.of(context);
    return ListView.builder(
      primary: false,
      key: listKey,
      padding: _conversationInsets(context, phone),
      itemCount: rows.length,
      findChildIndexCallback: indices == null
          ? null : (key) => key is ValueKey<String> ? indices[key.value] : null,
      itemBuilder: (context, index) {
        final item = rows[index];
        if (item is Widget) return item;
        if (item is String) {
          final more = item == '查看全部' || item == '收起';
          final text = Text(item, style: TextStyle(
            fontSize: 17, color: more ? colors.muted : colors.text,
            fontWeight: more ? FontWeight.w400 : FontWeight.w600,
          ));
          final label = Container(
            alignment: Alignment.centerLeft, height: 48,
            padding: const EdgeInsets.only(left: 9),
            child: more
                ? CupertinoButton(padding: EdgeInsets.zero, onPressed: owner!._togglePins, child: text)
                : text,
          );
          if (!more) return label;
          return SizeTransition(
            sizeFactor: ReverseAnimation(owner!._slide),
            child: ExcludeSemantics(
              excluding: onToggle != null,
              child: IgnorePointer(ignoring: onToggle != null, child: label),
            ),
          );
        }
        final session = item as AiChatConversationItem;
        final row = _ConversationRow(
          key: ValueKey(session.id), session: session,
          selected: session.id == selected, enabled: enabled, onSelect: onSelect,
          onRename: onRename, onDelete: onDelete, mode: sessionModes[session.id],
          checked: selection.contains(session.id), onToggle: onToggle,
        );
        if (phone && !owner._allPins && index > visiblePins && pins.contains(session.id)) {
          return SizeTransition(
            key: row.key,
            sizeFactor: owner._slide,
            child: ExcludeSemantics(
              excluding: onToggle == null,
              child: IgnorePointer(ignoring: onToggle == null, child: row),
            ),
          );
        }
        return row;
      },
    );
  }
}

class _ConversationRow extends StatefulWidget {
  const _ConversationRow({
    super.key,
    required this.session,
    required this.selected,
    required this.enabled,
    required this.onSelect,
    required this.onRename,
    required this.onDelete,
    this.mode,
    this.checked = false,
    this.onToggle,
  });
  final AiChatConversationItem session;
  final bool selected, enabled;
  final Future<void> Function(String) onSelect, onDelete;
  final Future<void> Function(String, String) onRename;
  final AiChatMode? mode;
  final bool checked;
  final ValueChanged<String>? onToggle;
  @override
  State<_ConversationRow> createState() => _ConversationRowState();
}

class _ConversationRowState extends State<_ConversationRow> {
  TextEditingController? _editingTitle;
  TextEditingController get _title => _editingTitle ??= TextEditingController();
  bool _renaming = false, _working = false;
  bool _highlighted = false;
  // The native menu wraps the row only outside selection mode. Reparent its
  // contents so an in-flight check and highlight survive that change.
  late final _iosContent = GlobalKey();

  void _highlight(bool value) {
    if (mounted && value != _highlighted) setState(() => _highlighted = value);
  }
  String? _error;
  @override
  void dispose() {
    _editingTitle?.dispose();
    super.dispose();
  }

  Future<void> _perform(Future<void> Function() operation) async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await operation();
      if (mounted) setState(() => _renaming = false);
    } catch (_) {
      if (mounted) setState(() => _error = '对话操作未完成，请重试');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  AiChatController? get _owner => context.findAncestorWidgetOfExactType<AiChatConversationsDialog>()?.controller;
  List<String> get _items => [
    if(AiChatConversationApi.mobileTitles && _owner!=null)
      (_owner!.sessions.any((s)=>s.id==widget.session.id && s.pinned) ? 'unpin' : 'pin'),
    'rename',
    if (widget.onToggle == null && AiChatConversationApi.mobileTitles &&
        context.findAncestorStateOfType<_ConversationListPageState>() != null) 'select',
    'delete',
  ];

  String _label(String value) => switch (value) {
    'pin'=>'置顶', 'unpin'=>'取消置顶', 'rename' => '重命名', 'select' => '多选', _ => '删除',
  };

  void _act(String value) {
    if (!mounted) return;

    if (value=='pin'||value=='unpin') {
      _perform(()=>_owner!.togglePinned(widget.session.id));
      return;
    }
                    if (value == 'select') {
                      context.findAncestorStateOfType<_ConversationListPageState>()
                          ?._startSelection(widget.session.id);
                    } else if (value == 'delete') {
      final id = widget.session.id;
      final remove = widget.onDelete;
      _perform(() async {
        if (await _confirmConversationDelete(context, 1, title: widget.session.title) &&
            mounted && widget.session.id == id) await remove(id);
      });
                    } else {
                      setState(() {
                        _title.text = AiChatConversationApi.mobileTitles
                            ? AiChatConversationApi.shortTitle(widget.session.title)
                            : widget.session.title;
                        _title.selection = TextSelection(baseOffset: 0, extentOffset: _title.text.length);
                        _error = null;
                        _renaming = true;
                      });
                    }
  }

  @override
  Widget build(BuildContext context) {
    final row = _buildRow(context, EcjtuGlass.of(context));
    if (!AiChatConversationApi.mobileTitles || _renaming || _working || !widget.enabled) {
      return row;
    }
    if (IosPlatform.usesSystemGlass) {
      if (widget.onToggle != null) return row;
      final actions = _items;
      return IosRowMenu(
        identity: widget.session.id,
        onTap: () => _perform(() => widget.onSelect(widget.session.id)),
        title: AiChatConversationApi.shortTitle(widget.session.title),
        items: actions.map(_label).toList(),
        symbols: [for (final action in actions) switch (action) {
          'pin' => 'pin', 'unpin' => 'pin.slash',
          'rename' => 'square.and.pencil', 'select' => 'checkmark.circle',
          _ => 'trash',
        }],
        destructive: actions.indexOf('delete'),
        onSelected: (index) => _act(actions[index]),
        child: row,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: widget.onToggle == null
          ? () => context.findAncestorStateOfType<_ConversationListPageState>()?._showMenu(this)
          : null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: _highlighted
              ? EcjtuGlass.of(context).text.withValues(alpha: .09)
              : null,
        ),
        child: row,
      ),
    );
  }

  Widget _menuContent(
    ValueChanged<String> choose,
    EcjtuGlass colors,
    List<String> items,
    double rowHeight,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items) ...[
            if (item == 'delete')
              const liquid.GlassMenuDivider(height: 9, indent: 14),
            liquid.GlassMenuItem(
              title: _label(item),
              height: rowHeight,
              icon: Icon(_ConversationActions.icon(item)),
              isDestructive: item == 'delete',
              titleStyle: TextStyle(
                fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w400,
                color: item == 'delete'
                    ? (colors.dark ? const Color(0xFFFF453A) : const Color(0xFFFF3B30))
                    : colors.text,
              ),
              onTap: () => choose(item),
            ),
          ],
        ],
      ),
    );
  }

  void _cancelRename() {
    if (!_working) setState(() {
      _renaming = false;
      _error = null;
    });
  }

  void _saveRename() {
    final name = _title.text.trim();
    if (_working || name.isEmpty) return;
    if (name == widget.session.title) {
      _cancelRename();
      return;
    }
    _perform(() => widget.onRename(widget.session.id, name));
  }

  Widget _renameEditor(EcjtuGlass colors) {
    final compact = colors.mobile;
    Widget action(bool save, VoidCallback? onPressed) {
      final label = save ? '保存' : '取消';
      if (!compact) return AiChatAction(label: label, onPressed: onPressed);
      return Semantics(
        label: label,
        button: true,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: onPressed,
          child: Icon(
            save ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.xmark,
            size: save ? 26 : 18,
            color: save && onPressed != null ? colors.accent : colors.muted,
          ),
        ),
      );
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _cancelRename,
      },
      child: TextFieldTapRegion(
        child: Row(
          children: [
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.accent.withValues(alpha: colors.dark ? .12 : .055),
                  borderRadius: BorderRadius.circular(compact ? 14 : 8),
                  border: Border.all(color: colors.accent.withValues(alpha: .36)),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: EcjtuTextField(
                          key: const ValueKey('ai-conversation-rename'),
                          controller: _title,
                          autofocus: true,
                          enabled: !_working,
                          textInputAction: TextInputAction.done,
                          textAlignVertical: TextAlignVertical.center,
                          style: TextStyle(fontSize: compact ? 17 : 15, color: colors.text),
                          maxLength: AiChatConversationApi.mobileTitles
                              ? AiChatConversationApi.mobileTitleLimit : 80,
                          decoration: const InputDecoration(
                            counterText: '',
                            isCollapsed: true,
                            filled: false,
                            contentPadding: EdgeInsets.symmetric(vertical: 10),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                          onSubmitted: (_) => _saveRename(),
                          contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                        ),
                      ),
                      if (compact) action(false, _working ? null : _cancelRename),
                    ],
                  ),
                ),
              ),
            ),
            if (!compact) ...[
              const SizedBox(width: 6),
              action(false, _working ? null : _cancelRename),
              const SizedBox(width: 6),
            ],
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _title,
              builder: (_, value, _) => action(
                true, _working || value.text.trim().isEmpty ? null : _saveRename,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mobileRow(EcjtuGlass colors) {
    final toggle = widget.onToggle;
    final selecting = toggle != null;
    final slide = context.findAncestorStateOfType<_ConversationListPageState>()?._slide
        ?? kAlwaysDismissedAnimation;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero : const Duration(milliseconds: 160);
    final title = Expanded(child: Text(widget.session.title,
        maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 17, color: colors.text)));
    return Semantics(
      key: IosPlatform.usesSystemGlass ? _iosContent : null,
      checked: selecting ? widget.checked : null,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: selecting
              ? colors.accent.withValues(alpha: widget.checked ? .10 : 0)
              : colors.text.withValues(alpha: widget.selected ? .07 : 0),
        ),
        child: ClipRect(
          child: CupertinoButton(
            alignment: Alignment.centerLeft,
            pressedOpacity: selecting ? 1 : .45,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            onPressed: !widget.enabled || _working ? null : () {
              if (toggle != null) {
                toggle(widget.session.id);
              } else {
                _perform(() => widget.onSelect(widget.session.id));
              }
            },
            child: Row(children: [
              if (selecting || !slide.isDismissed)
                AnimatedBuilder(
                  animation: slide,
                  builder: (_, marker) {
                    final t = slide.value;
                    if (t == 0 && !selecting) return const SizedBox.shrink();
                    // The trailing edge moves with the title. Clip at the row
                    // boundary so the circle can travel through the inset.
                    return Align(
                      alignment: Alignment.centerRight,
                      widthFactor: t,
                      child: Opacity(opacity: t, child: marker),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: widget.checked ? 1 : 0),
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: const Icon(CupertinoIcons.check_mark, size: 15, color: Colors.white),
                      builder: (_, progress, check) => Container(
                        width: 20, height: 20, alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.accent.withValues(alpha: progress),
                          border: Border.all(width: 1.5,
                              color: Color.lerp(colors.muted, colors.accent, progress)!),
                        ),
                        child: Transform.scale(scale: progress, child: check),
                      ),
                    ),
                  ),
                ),
              title,
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context, EcjtuGlass colors) => Padding(
    padding: EdgeInsets.only(bottom: AiChatConversationApi.mobileTitles ? 4 : 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_renaming)
          _renameEditor(colors)
        else
        Row(
          children: [
            if (widget.onToggle != null && !colors.mobile)
              Checkbox(
                value: widget.checked,
                onChanged: widget.enabled
                    ? (_) => widget.onToggle!(widget.session.id)
                    : null,
              ),
            Expanded(
              child: colors.mobile
                  ? _mobileRow(colors)
                  : AiChatCompactAction(
                      tooltip: widget.session.title,
                      label: widget.session.title,
                      showTooltip: false,
                      selected: widget.selected,
                      onPressed: widget.enabled && !_working
                          ? widget.onToggle != null
                                ? () => widget.onToggle!(widget.session.id)
                                : () => _perform(
                                    () => widget.onSelect(widget.session.id),
                                  )
                          : null,
                    ),
            ),
            if (widget.mode != null &&
                (widget.mode == AiChatMode.agent || !colors.mobile))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  widget.mode == AiChatMode.agent ? 'Agent' : '聊天',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            if (!AiChatConversationApi.mobileTitles && widget.enabled && !_working)
              Semantics(
                container: true,
                button: true,
                label: '对话操作',
                child: _ConversationActions(
                  items: _items,
                  labelBuilder: _label,
                  onSelected: _act,
                ),
              ),
          ],
        ),
        if (_error != null) Text(_error!),
      ],
    ),
  );
}

class _ConversationActions extends StatelessWidget {
  const _ConversationActions({required this.items, required this.labelBuilder, required this.onSelected});
  final List<String> items;
  final String Function(String) labelBuilder;
  final ValueChanged<String> onSelected;

  static IconData icon(String item) => switch (item) {
    'pin'=> CupertinoIcons.pin, 'unpin'=>CupertinoIcons.pin_slash, 'rename' => CupertinoIcons.square_pencil,
    'select' => CupertinoIcons.checkmark_circle,
    _ => CupertinoIcons.trash,
  };

  @override
  Widget build(BuildContext context) => EcjtuActionMenu<String>(
    tooltip: '对话操作', width: 160, items: items,
    labelBuilder: labelBuilder, onSelected: onSelected,
  );
}

Widget _historyLayer({
  required bool active,
  required double opacity,
  required Widget child,
}) {
  if (!active && opacity == 0) return const SizedBox.shrink();
  return IgnorePointer(
    ignoring: !active,
    child: ExcludeSemantics(
      excluding: !active,
      child: ExcludeFocus(
        excluding: !active,
        child: GlassFocus(
          sigma: 0,
          opacity: opacity,
          child: Opacity(
            opacity: opacity,
            alwaysIncludeSemantics: active,
            child: child,
          ),
        ),
      ),
    ),
  );
}

Widget _historyFooter(BuildContext context, {
  required bool visible,
  required Widget child,
}) => TweenAnimationBuilder<double>(
  tween: Tween(end: visible ? 1 : 0),
  duration: MediaQuery.disableAnimationsOf(context)
      ? Duration.zero : const Duration(milliseconds: 200),
  curve: Curves.easeInOut,
  child: child,
  builder: (_, opacity, content) => _historyLayer(
    active: visible,
    opacity: opacity,
    child: content!,
  ),
);

class _HistoryViewport extends StatelessWidget {
  const _HistoryViewport({
    required this.mobile,
    required this.hasFooter,
    required this.child,
  });

  final bool mobile, hasFooter;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!mobile) return child;
    final canvas = EcjtuGlass.of(context).mobileCanvas;
    Widget edge({required bool top}) {
      final gradient = IgnorePointer(
        child: DecoratedBox(decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            stops: const [0, .65, 1],
            colors: [canvas, canvas.withValues(alpha: .96), canvas.withValues(alpha: 0)],
          ),
        )),
      );
      return Positioned(
        top: top ? 0 : null,
        bottom: top ? null : 0,
        left: 0,
        right: 0,
        height: top
            ? EcjtuMobileHeader.topGap + EcjtuMobileHeader.toolbarExtent + 12
            : 78 + MediaQuery.paddingOf(context).bottom,
        child: top ? gradient : _historyFooter(context, visible: hasFooter, child: gradient),
      );
    }
    return Stack(fit: StackFit.expand, children: [
      child,
      edge(top: true),
      edge(top: false),
    ]);
  }
}

class _HistoryActions extends StatelessWidget {
  const _HistoryActions({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (IosPlatform.usesSystemGlass) {
      return SizedBox(height: 44, child: IosGlassSurface(child: child));
    }
    const shape = liquid.LiquidRoundedSuperellipse(borderRadius: 22);
    final settings = MobileChromeButton.aiToolbar(context);
    if (Theme.of(context).platform == TargetPlatform.android && NativeBackdrop.enabled) {
      return SizedBox(
        height: 44,
        child: liquid.AdaptiveGlass(
          shape: shape, settings: settings,
          quality: liquid.GlassQuality.premium, child: child,
        ),
      );
    }
    return liquid.GlassContainer(
      height: 44, useOwnLayer: true, shape: shape, settings: settings,
      quality: liquid.GlassQuality.premium, child: child,
    );
  }
}

Widget _conversationTail(BuildContext context) => SizeTransition(
  sizeFactor: ReverseAnimation(context.findAncestorStateOfType<_ConversationListPageState>()!._slide),
  child: const SizedBox(height: 4),
);

EdgeInsets _conversationInsets(BuildContext context, bool phone) {
  if (!phone) return const EdgeInsets.all(12);
  return EdgeInsets.fromLTRB(16, EcjtuMobileHeader.topGap +
      EcjtuMobileHeader.toolbarExtent + 12, 16,
      78 + MediaQuery.paddingOf(context).bottom);
}

Future<bool> _confirmConversationDelete(BuildContext context, int count, {String? title}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => EcjtuDialog(
        maxWidth: 380,
        title: Text(title == null ? '删除选中的 $count 条对话？' : '删除对话？'),
        content: Text(title == null ? '删除后无法恢复。' : '「$title」将被删除，删除后无法恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialog, true),
            child: Text('删除',style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ],
      ),
    ) == true;
