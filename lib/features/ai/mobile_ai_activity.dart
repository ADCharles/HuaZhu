import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'chat_activity_row.dart';
import 'chat_controller.dart';
import 'chat_models.dart';
import 'chat_action_confirmation.dart';
import 'chat_privacy_confirmation.dart';

class _ActivitySurface extends StatelessWidget {
  const _ActivitySurface({required this.expanded, required this.child});

  final bool expanded;
  final Widget child;
  static final _blur = ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(expanded ? 20 : 26);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: _blur,
        child: Material(
          color: colors.surface.withValues(
            alpha: colors.brightness == Brightness.dark ? .73 : .68,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: colors.outlineVariant.withValues(alpha: .48),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class MobileAiActivity extends StatefulWidget {
  const MobileAiActivity({
    super.key,
    required this.title,
    required this.status,
    required this.onReturn,
    this.pinned = false,
    this.onPin,
    this.onClose,
    this.controller,
    this.draft,
    this.request = 0,
    this.initialHeight = 242,
    this.onResizeEnd,
  });
  final String title, status;
  final VoidCallback onReturn;
  final bool pinned;
  final VoidCallback? onPin, onClose;
  final AiChatController? controller;
  final TextEditingController? draft;
  final int request;
  final double initialHeight;
  final ValueChanged<double>? onResizeEnd;

  @override
  State<MobileAiActivity> createState() => _MobileAiActivityState();
}

class _MobileAiActivityState extends State<MobileAiActivity> {
  late bool expanded = widget.request > 0;
  late bool shown = widget.request > 0 || widget.controller?.busy == true;
  late bool busy = widget.controller?.busy == true;
  final anchor = ValueNotifier(const Offset(1, .12));
  final focus = FocusNode();
  late double panelHeight = widget.initialHeight;
  List<AiChatEntry>? _displayed;
  Widget? _messages;
  ColorScheme? _palette;
  Widget? _composer;
  (bool, bool, Color)? _composerState;

  @override
  void didUpdateWidget(MobileAiActivity old) {
    super.didUpdateWidget(old);
    final running = widget.controller?.busy == true;
    if (running && !busy) shown = true;
    if (old.controller != widget.controller || old.draft != widget.draft) {
      _messages = _composer = null;
    }
    if (old.initialHeight != widget.initialHeight)
      panelHeight = widget.initialHeight;
    busy = running;
    if (old.request != widget.request) {
      shown = expanded = widget.request > 0;
      if (!shown) focus.unfocus();
    }
  }

  @override
  void dispose() {
    anchor.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final chat = widget.controller!;
    final draft = widget.draft!;
    final text = draft.text;
    if (text.trim().isEmpty) return;
    final session = chat.activeSessionId;
    final wasBusy = chat.busy;
    final sending = wasBusy && chat.privacyRequest == null
        ? (chat.streamingAnswer ? chat.queue(text) : chat.steer(text))
        : chat.send(text);
    // send() completes at the end of the turn. A newly started turn has
    // already accepted the draft, even if the next draft has identical text.
    if (!wasBusy && chat.busy) {
      if (draft.text == text) draft.clear();
      return;
    }
    final accepted = await sending;
    if (!mounted || chat.activeSessionId != session) return;
    if (accepted && draft.text == text) draft.clear();
  }

  Widget messages(AiChatController chat, ColorScheme colors) {
    final privacy = chat.privacyRequest;
    final action = chat.actionRequest;
    final pending = privacy != null || action != null;
    final visible = chat.mobileEntries;
    if (!pending &&
        _messages != null &&
        colors == _palette &&
        listEquals(visible, _displayed)) {
      return _messages!;
    }
    _displayed = pending ? null : visible;
    _palette = colors;
    final entries = <({AiChatEntry entry, int count})>[];
    for (final entry in visible) {
      final last = entries.lastOrNull;
      if (last != null &&
          entry.kind == AiChatEntryKind.tool &&
          last.entry.kind == AiChatEntryKind.tool &&
          !entry.isPending &&
          !entry.isError &&
          !last.entry.isPending &&
          !last.entry.isError &&
          entry.turnId == last.entry.turnId &&
          entry.toolName == last.entry.toolName &&
          entry.toolTarget == last.entry.toolTarget &&
          (isAiChatBrowserActivity(entry) || entry.toolTarget != null) &&
          aiChatActivityName(entry) == aiChatActivityName(last.entry)) {
        entries.last = (entry: last.entry, count: last.count + 1);
      } else {
        entries.add((entry: entry, count: 1));
      }
    }
    return _messages = ListView.builder(
      primary: false,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      itemCount: entries.length + (pending ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == 0 && action != null)
          return AiChatActionConfirmation(
            key: ValueKey(action.id),
            request: action,
            onConfirm: (allow) =>
                chat.confirmAction(allow, requestId: action.id),
            onTransfer: (model, full) => chat.confirmAction(
              true,
              requestId: action.id,
              model: model,
              full: full,
            ),
          );
        if (index == 0 && privacy != null)
          return AiChatPrivacyConfirmation(
            key: ValueKey(privacy.id),
            request: privacy,
            onConfirm: (allow) =>
                chat.confirmPrivacy(allow, requestId: privacy.id),
          );
        final item = entries[index - (pending ? 1 : 0)];
        final entry = item.entry;
        if (entry.kind == AiChatEntryKind.tool) {
          return AiChatActivityRow(
            key: entry.entryId.isEmpty
                ? ObjectKey(entry)
                : ValueKey(entry.entryId),
            entry: entry,
            compact: true,
            repeatCount: item.count,
          );
        }
        final user = entry.kind == AiChatEntryKind.user;
        return Align(
          alignment: user ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: EdgeInsets.symmetric(
              horizontal: user ? 10 : 2,
              vertical: user ? 7 : 2,
            ),
            decoration: user
                ? BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  )
                : null,
            child: Text(
              entry.text,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: user
                    ? colors.onPrimaryContainer
                    : entry.isError
                    ? colors.error
                    : colors.onSurface,
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.controller;
    if (chat != null && !widget.pinned && !shown)
      return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    void toggle() {
      focus.unfocus();
      setState(() {
        shown = true;
        expanded = !expanded;
      });
    }

    return LayoutBuilder(
      builder: (context, outer) {
        final visibleHeight = MediaQuery.sizeOf(context).height - keyboard;
        final obstruction = math.max(0.0, outer.maxHeight - visibleHeight);
        return Padding(
          padding: EdgeInsets.only(bottom: obstruction),
          child: SafeArea(
            minimum: const EdgeInsets.all(10),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final width = math.min(
                  bounds.maxWidth,
                  expanded
                      ? 288.0
                      : widget.status.length > 6
                      ? 204.0
                      : 156.0,
                );
                final bottom =
                    !expanded && keyboard == 0 && bounds.maxHeight > 420
                    ? 80.0
                    : 0.0;
                final height = math.min(
                  bounds.maxHeight - bottom,
                  expanded
                      ? (chat == null
                            ? 156.0
                            : math.min(
                                panelHeight,
                                keyboard > 0
                                    ? bounds.maxHeight
                                    : bounds.maxHeight * .8,
                              ))
                      : 46.0,
                );
                if (width < 145 || height < 44) return const SizedBox.shrink();
                final dx = bounds.maxWidth - width,
                    dy = bounds.maxHeight - bottom - height;
                final open = expanded && height >= (chat == null ? 124 : 138);
                return ValueListenableBuilder<Offset>(
                  valueListenable: anchor,
                  builder: (_, position, panel) => Transform.translate(
                    offset: Offset(dx * position.dx, dy * position.dy),
                    child: panel,
                  ),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: width,
                      height: height,
                      child: RepaintBoundary(
                        child: _ActivitySurface(
                          expanded: open,
                          child: Column(
                            children: [
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanUpdate: (event) {
                                  final point = anchor.value;
                                  anchor.value = Offset(
                                    dx <= 0
                                        ? point.dx
                                        : (point.dx + event.delta.dx / dx)
                                              .clamp(0.0, 1.0),
                                    dy <= 0
                                        ? point.dy
                                        : (point.dy + event.delta.dy / dy)
                                              .clamp(0.0, 1.0),
                                  );
                                },
                                child: SizedBox(
                                  height: math.min(48, height),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          onTap: toggle,
                                          child: Row(
                                            children: [
                                              const SizedBox(width: 12),
                                              Icon(
                                                Icons.smart_toy_outlined,
                                                size: 21,
                                                color: colors.primary,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  widget.status,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 14,
                                                    color: colors.onSurface,
                                                  ),
                                                ),
                                              ),
                                              Icon(
                                                open
                                                    ? Icons.expand_more
                                                    : Icons.expand_less,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 8),
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (open && chat != null)
                                        IconButton(
                                          tooltip: '返回 AI',
                                          onPressed: widget.onReturn,
                                          icon: const Icon(
                                            Icons.open_in_full_rounded,
                                            size: 18,
                                          ),
                                        ),
                                      if (open &&
                                          widget.onPin != null &&
                                          width >= 266)
                                        IconButton(
                                          tooltip: widget.pinned
                                              ? '取消常驻悬浮窗'
                                              : '常驻悬浮窗',
                                          onPressed: widget.onPin,
                                          icon: Icon(
                                            widget.pinned
                                                ? Icons.push_pin
                                                : Icons.push_pin_outlined,
                                            size: 19,
                                          ),
                                        ),
                                      if (open &&
                                          width >= 214 &&
                                          widget.onClose != null)
                                        IconButton(
                                          tooltip: '关闭小窗',
                                          onPressed: widget.onClose,
                                          icon: const Icon(
                                            Icons.close,
                                            size: 20,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              if (open) ...[
                                if (chat == null && height >= 124)
                                  Text(
                                    widget.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                if (chat == null && height >= 124)
                                  TextButton(
                                    onPressed: widget.onReturn,
                                    child: const Text('返回 AI'),
                                  ),
                                if (chat != null) ...[
                                  Expanded(child: messages(chat, colors)),
                                  if (widget.draft != null)
                                    Builder(
                                      builder: (context) {
                                        final state = (chat.busy, width >= 245, colors.primary);
                                        if (_composerState != state ||
                                            _composer == null) {
                                          _composerState = state;
                                          _composer = SizedBox(
                                            height: 46,
                                            child: Row(
                                              children: [
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: TextField(
                                                    controller: widget.draft,
                                                    focusNode: focus,
                                                    textInputAction:
                                                        TextInputAction.send,
                                                    onSubmitted: (_) => send(),
                                                    decoration:
                                                        const InputDecoration(
                                                          isDense: true,
                                                          filled: false,
                                                          hintText: '回复 AI',
                                                          border:
                                                              InputBorder.none,
                                                        ),
                                                  ),
                                                ),
                                                if (chat.busy && width >= 245)
                                                  IconButton(
                                                    tooltip: '停止生成',
                                                    onPressed: chat.cancel,
                                                    icon: const Icon(
                                                      Icons
                                                          .stop_circle_outlined,
                                                    ),
                                                  ),
                                                IconButton(
                                                  tooltip: '发送',
                                                  onPressed: send,
                                                  icon: Icon(
                                                    Icons
                                                        .arrow_circle_up_rounded,
                                                    color: colors.primary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        }
                                        return _composer!;
                                      },
                                    ),
                                  if (keyboard == 0)
                                    GestureDetector(
                                      key: const ValueKey('ai-panel-resize'),
                                      behavior: HitTestBehavior.opaque,
                                      onVerticalDragEnd: (_) =>
                                          widget.onResizeEnd?.call(panelHeight),
                                      onVerticalDragUpdate: (event) =>
                                          setState(() {
                                            final top = dy * anchor.value.dy;
                                            panelHeight =
                                                (height + event.delta.dy).clamp(
                                                  144.0,
                                                  math.max(
                                                    144.0,
                                                    bounds.maxHeight * .8,
                                                  ),
                                                );
                                            final travel =
                                                bounds.maxHeight - panelHeight;
                                            if (travel > 0)
                                              anchor.value = Offset(
                                                anchor.value.dx,
                                                (top / travel).clamp(0.0, 1.0),
                                              );
                                          }),
                                      child: SizedBox(
                                        height: 18,
                                        width: double.infinity,
                                        child: Center(
                                          child: Container(
                                            height: 4,
                                            width: 40,
                                            decoration: BoxDecoration(
                                              color: colors.outline,
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
