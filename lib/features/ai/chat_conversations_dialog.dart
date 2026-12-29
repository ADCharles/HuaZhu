import '../../widgets/ios_glass.dart';
import '../../platform/ios_platform.dart';
import '../../widgets/ecjtu_mobile_shell.dart' show EcjtuMobileHeader;
import '../../widgets/mobile_sheet.dart';
import '../../widgets/mobile_sheet_header.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show LocalBackdropScope, NativeBackdropStack, NativeBackdrop;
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

import '../../widgets/ecjtu_widgets.dart';
import 'chat_controller.dart';
import 'chat_inline_page.dart';
import 'chat_ui_widgets.dart';

typedef AiChatConversationItem = ({String id, String title});

bool _idle(AiChatController controller) =>
    !controller.loading && !controller.saving;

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
    for (final session in sessions) {
      if (!visible(session)) continue;
      items.add((id: session.id, title: session.title));
      if (session.pinned) pinned.add(session.id);
    }
    return _page = AiChatConversationListPage(
      onSettings: widget.onSettings,
      sessions: items,
      pinnedSessions: pinned,
      selected: selected,
      loading: controller.loading,
      historyError: controller.memoryError,
      runningSessions: running,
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
    this.runningSessions = const {},
    this.pinnedSessions = const {},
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
  final Set<String> runningSessions, pinnedSessions;
  final Future<void> Function(String) onSelect, onDelete;
  final Future<void> Function(String, String) onRename;
  final Future<void> Function() onNew;
  @override
  State<AiChatConversationListPage> createState() =>
      _ConversationListPageState();
}

class _ConversationListPageState extends State<AiChatConversationListPage> {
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

  final _menu = liquid.GlassPopoverController();
  final _historySource = GlobalKey();
  final _menuAnchor = ValueNotifier<Rect?>(null);

  @override
  void dispose() {
    _menuAnchor.dispose();
    super.dispose();
  }
  _ConversationRowState? _menuTarget;
  String? _menuId;
  List<String> _menuItems = const [];

  void _showMenu(_ConversationRowState row) {
    if (_menu.isOpen || _selecting) return;
    final host = context.findRenderObject();
    final tile = row.context.findRenderObject();
    if (host is! RenderBox || tile is! RenderBox || !tile.hasSize) return;
    final origin = tile.localToGlobal(Offset.zero, ancestor: host);
    _menuAnchor.value = origin & tile.size;
    // The row can leave the tree before the closing overlay finishes painting.
    _menuItems = row._items;
    _menuTarget = row;
    _menuId = row.widget.session.id;
    HapticFeedback.selectionClick();
    row._highlight(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_selecting || !row.mounted || row.widget.session.id != _menuId) {
        row._highlight(false);
        return;
      }
      _menu.open();
    });
  }

  Widget _rowMenu(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    final rowHeight = (MediaQuery.textScalerOf(context).scale(17) * 1.3 + 16)
        .clamp(44.0, double.infinity);
    return liquid.GlassPopover(
      controller: _menu,
      alignment: liquid.GlassMenuAlignment.topLeft,
      anchorGap: 4,
      onClose: () => _menuTarget?._highlight(false),
      showTriggerGhost: false,
      enableInteractionGlow: false,
      interactionScale: 1,
      stretch: 0,
      inScene: NativeBackdrop.enabled && Theme.of(context).platform == TargetPlatform.android,
      settings: MobileChromeButton.menuMaterial(context),
      blurRampDuration: Duration.zero,
      popoverWidth: (MediaQuery.sizeOf(context).width - 40).clamp(160.0, 228.0),
      popoverBorderRadius: 25,
      screenPadding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      triggerBuilder: (_, _) => const IgnorePointer(child: SizedBox.square(dimension: 44)),
      contentBuilder: (_, close) {
        final target = _menuTarget;
        if (target == null || !target.mounted || target.widget.session.id != _menuId) {
          return const SizedBox.shrink();
        }
        return target._menuContent(close, colors, _menuItems, rowHeight);
      },
    );
  }

  void _startSelection(String id) => setState(() {
    _selecting = true;
    _selection.add(id);
  });

  void _toggle(String id) => setState(() {
    if (!_selection.remove(id)) _selection.add(id);
  });

  Future<void> _deleteSelected() async {
    if (_deleting) return;
    final ids = _selection.toList();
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
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.toLowerCase();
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
    final onSelect = widget.onSelect;
    final onRename = widget.onRename;
    final onDelete = widget.onDelete;
    final mobile = Theme.of(context).platform == TargetPlatform.android ||
        Theme.of(context).platform == TargetPlatform.iOS;
    final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mobile && !_selecting)
            const SizedBox(height: EcjtuMobileHeader.topGap + EcjtuMobileHeader.toolbarExtent),
          if (!mobile || _selecting)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                if (!mobile) EcjtuTextField(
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
                          ? () => setState(() {
                              _selecting = !_selecting;
                              _selection.clear();
                            })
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
                sessions.isEmpty
                ? Align(
                    alignment: Alignment.topCenter,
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
                : _ConversationList(
                    listKey: const ValueKey('ai-conversation-popover-list'),
                    sessions: sessions,
                    selected: selected,
                    enabled: enabled,
                    onSelect: onSelect,
                    onRename: onRename,
                    onDelete: onDelete,
                    selection: _selection,
                    onToggle: _selecting ? _toggle : null,
                  ),
                const SizedBox.shrink(),
              ],
            )),
          ),
          if (mobile && !_selecting)
            AiChatConversationDrawer.history(footer: true, Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Row(children: [
                  CupertinoButton(
                    color: EcjtuGlass.of(context).accent,
                    minimumSize: const Size(100,50),
                    borderRadius: BorderRadius.circular(25),
                    padding: const EdgeInsets.symmetric(horizontal: 17),
                    onPressed: enabled ? onNew : null,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(CupertinoIcons.square_pencil, size: 22, color: EcjtuGlass.of(context).dark ? Colors.black : Colors.white),
                      const SizedBox(width: 6),
                      Text('新建', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: EcjtuGlass.of(context).dark ? Colors.black : Colors.white)),
                    ]),
                  ),
                  const Spacer(),
                  if (running && onStop != null)
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: onStop,
                      child: const Icon(CupertinoIcons.stop_circle, semanticLabel: '停止'),
                    ),
                  _HistoryActions(
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      CupertinoButton(
                        minimumSize: const Size.square(50),
                        padding: EdgeInsets.zero,
                        onPressed: enabled && !widget.loading ? _search : null,
                        child: Icon(CupertinoIcons.search, color: EcjtuGlass.of(context).text, size: 23, semanticLabel: '搜索对话'),
                      ),
                      if (widget.onSettings != null)
                        CupertinoButton(
                          minimumSize: const Size.square(50),
                          padding: EdgeInsets.zero,
                          onPressed: widget.onSettings,
                          child: Icon(CupertinoIcons.gear, color: EcjtuGlass.of(context).text, size: 23, semanticLabel: 'AI 设置'),
                        ),
                    ]),
                  ),
              ]),
            )),
        ],
      );
    if (mobile) {
      return Stack(
        fit: StackFit.expand,
        children: [
          AiChatConversationDrawer.slide(body),
          if (!_selecting)
            Positioned(
              top: EcjtuMobileHeader.topGap,
              right: EcjtuMobileHeader.sideInset,
              height: EcjtuMobileHeader.toolbarExtent,
              child: Center(child: AiChatConversationDrawer.returnButton(onBack)),
            ),
          if (!IosPlatform.usesSystemGlass) ValueListenableBuilder<Rect?>(
            valueListenable: _menuAnchor,
            builder: (_, anchor, child) => anchor == null
                ? const SizedBox.shrink()
                : Positioned(
                    left: anchor.left,
                    top: anchor.top,
                    width: 44,
                    height: anchor.height,
                    child: child!,
                  ),
            child: LocalBackdropScope(
              source: _historySource,
              child: _rowMenu(context),
            ),
          ),
        ],
      );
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

class _ConversationList extends StatelessWidget {
  const _ConversationList({
    this.listKey,
    required this.sessions,
    required this.selected,
    required this.enabled,
    required this.onSelect,
    required this.onRename,
    required this.onDelete,
    this.selection = const {},
    this.onToggle,
  });
  final Key? listKey;
  final List<AiChatConversationItem> sessions;
  final String? selected;
  final bool enabled;
  final Future<void> Function(String) onSelect, onDelete;
  final Future<void> Function(String, String) onRename;
  final Set<String> selection;
  final ValueChanged<String>? onToggle;
  @override
  Widget build(BuildContext context) {
    final owner = context.findAncestorStateOfType<_ConversationListPageState>();
    final phone = AiChatConversationApi.mobileTitles && owner != null;
    final pins = owner?.widget.pinnedSessions ?? const <String>{};
    final all = owner?._allPins == true || onToggle != null;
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
          ...pinned.take(all ? pinned.length : 2),
          if (pinned.length > 2 && onToggle == null) all ? '收起' : '查看全部',
          const SizedBox(height: 26),
        ],
        if (chats.isNotEmpty) ...['聊天', ...chats],
      ];
    }
    final colors = EcjtuGlass.of(context);
    return ListView.builder(
      key:listKey,
      padding:phone ? const EdgeInsets.symmetric(horizontal:16) : const EdgeInsets.all(12),
      itemCount:rows.length,
      itemBuilder:(context,index) {
        final item=rows[index];
        if(item is Widget) return item;
        if(item is String){
          final more=item=='查看全部'||item=='收起';
          final text=Text(item,style:TextStyle(fontSize:17,color:more?colors.muted:colors.text,fontWeight:more?FontWeight.w400:FontWeight.w600));
          return Container(alignment:Alignment.centerLeft,height:48,padding:const EdgeInsets.only(left:9),
              child:more ? CupertinoButton(padding:EdgeInsets.zero,onPressed:()=>owner!._togglePins(), child:text) : text);
        }
        final session=item as AiChatConversationItem;
        return _ConversationRow(
          key: ValueKey(session.id),session:session,
          selected:session.id==selected, enabled:enabled,onSelect:onSelect,
          onRename:onRename,onDelete:onDelete,
          checked:selection.contains(session.id),onToggle:onToggle,
        );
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
    this.checked = false,
    this.onToggle,
  });
  final AiChatConversationItem session;
  final bool selected, enabled;
  final Future<void> Function(String) onSelect, onDelete;
  final Future<void> Function(String, String) onRename;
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
                      _perform(() => widget.onDelete(widget.session.id));
                    } else {
                      setState(() {
                        _title.text = AiChatConversationApi.mobileTitles
                            ? AiChatConversationApi.shortTitle(widget.session.title)
                            : widget.session.title;
                        _renaming = true;
                      });
                    }
  }

  @override
  Widget build(BuildContext context) {
    final row = _buildRow(context, EcjtuGlass.of(context));
    if (!AiChatConversationApi.mobileTitles || _renaming || _working ||
        !widget.enabled || widget.onToggle != null) {
      return row;
    }
    if (IosPlatform.usesSystemGlass) {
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
      onLongPress: () => context.findAncestorStateOfType<_ConversationListPageState>()?._showMenu(this),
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
    VoidCallback close,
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
              onTap: () {
                close();
                _act(item);
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, EcjtuGlass colors) => Padding(
    padding: EdgeInsets.only(bottom: AiChatConversationApi.mobileTitles ? 4 : 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (widget.onToggle != null)
              Checkbox(
                value: widget.checked,
                onChanged: widget.enabled
                    ? (_) => widget.onToggle!(widget.session.id)
                    : null,
              ),
            Expanded(
              child: _renaming
                  ? EcjtuTextField(
                      key: const ValueKey('ai-conversation-rename'),
                      controller: _title,
                      autofocus: true,
                      enabled: !_working,
                      maxLength: AiChatConversationApi.mobileTitles
                          ? AiChatConversationApi.mobileTitleLimit : 80,
                      decoration: const InputDecoration(counterText: ''),
                      onSubmitted: (value) {
                        if (value.trim().isNotEmpty) {
                          _perform(
                            () => widget.onRename(
                              widget.session.id,
                              value.trim(),
                            ),
                          );
                        }
                      },

                      contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                    )
                  : colors.mobile
                  ? CupertinoButton(
                      alignment: Alignment.centerLeft,
                      color: widget.selected
                          ? colors.text.withValues(alpha: .07)
                          : null,
                      borderRadius: BorderRadius.circular(14),
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      onPressed: !widget.enabled || _working ? null : () {
                        if (widget.onToggle case final toggle?) {
                          toggle(widget.session.id);
                        } else {
                          _perform(() => widget.onSelect(widget.session.id));
                        }
                      },
                      child: Text(widget.session.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 17, color: colors.text)),
                    )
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
                          if (!colors.mobile)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                                '聊天',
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
        if (_renaming) ...[
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              AiChatAction(
                label: '取消',
                onPressed: _working
                    ? null
                    : () => setState(() => _renaming = false),
              ),
              AiChatAction(
                label: '保存',
                onPressed: _working
                    ? null
                    : () {
                        if (_title.text.trim().isNotEmpty) {
                          _perform(
                            () => widget.onRename(
                              widget.session.id,
                              _title.text.trim(),
                            ),
                          );
                        }
                      },
              ),
            ],
          ),
        ],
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

class _HistoryActions extends StatelessWidget {
  const _HistoryActions({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (IosPlatform.usesSystemGlass) {
      return SizedBox(height: 50, child: IosGlassSurface(child: child));
    }
    const shape = liquid.LiquidRoundedSuperellipse(borderRadius: 25);
    final settings = MobileChromeButton.aiToolbar(context);
    if (Theme.of(context).platform == TargetPlatform.android && NativeBackdrop.enabled) {
      return SizedBox(
        height: 50,
        child: liquid.AdaptiveGlass(
          shape: shape, settings: settings,
          quality: liquid.GlassQuality.premium, child: child,
        ),
      );
    }
    return liquid.GlassContainer(
      height: 50, useOwnLayer: true, shape: shape, settings: settings,
      quality: liquid.GlassQuality.premium, child: child,
    );
  }
}
