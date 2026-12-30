import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/material.dart';
import 'package:huazhu/widgets/ecjtu_scrollbar.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';

import '../../theme/source_han_fonts.dart';
import 'chat_activity_row.dart';
import 'chat_models.dart';
import 'chat_ui_widgets.dart';

class AiChatActivityItem {
  const AiChatActivityItem(this.index, this.entry);
  final int index;
  final AiChatEntry entry;
}

class AiChatTimelineItem {
  AiChatTimelineItem.message(this.index, this.entry)
    : activities = const [],
      notices = const [],
      isOpen = false;
  AiChatTimelineItem.group(this.index)
    : entry = null,
      activities = [],
      notices = [],
      isOpen = true;

  final int index;
  final AiChatEntry? entry;
  final List<AiChatActivityItem> activities;
  final List<AiChatEntry> notices;
  bool isOpen;
  bool get isGroup => entry == null;
}

List<AiChatTimelineItem> buildAiChatTimelineItems(
  List<AiChatEntry> entries, {
  bool isRunning = false,
}) {
  final items = <AiChatTimelineItem>[];
  // Scan only entry metadata. Tool payloads are left untouched until expansion.
  final finals = <int, int>{};
  var turn = -1;
  var lastUser = -1;
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i];
    if (entry.kind == AiChatEntryKind.user) {
      turn = i;
      if (entry.result?['delivery'] != 'queued') lastUser = i;
    }
    if (entry.kind == AiChatEntryKind.assistant &&
        entry.isFinalReply != false &&
        !entry.isPending)
      finals[turn] = i;
    if (entry.kind == AiChatEntryKind.tool ||
        entry.kind == AiChatEntryKind.progress ||
        entry.kind == AiChatEntryKind.reasoning ||
        (entry.kind == AiChatEntryKind.notice && entry.isError))
      finals.remove(turn);
  }
  if (isRunning) finals.remove(lastUser);
  AiChatTimelineItem? group;
  turn = -1;
  for (var index = 0; index < entries.length; index++) {
    final entry = entries[index];
    if (entry.kind == AiChatEntryKind.user) {
      group?.isOpen = false;
      group = null;
      turn = index;
      items.add(AiChatTimelineItem.message(index, entry));
      continue;
    }
    final activity =
        entry.kind == AiChatEntryKind.reasoning ||
        entry.kind == AiChatEntryKind.progress ||
        entry.kind == AiChatEntryKind.tool ||
        (entry.kind == AiChatEntryKind.assistant &&
            finals.containsKey(turn) &&
            finals[turn] != index);
    if (activity) {
      if (group == null) {
        var anchor = index;
        if (entry.kind == AiChatEntryKind.assistant) {
          for (var i = index + 1; i < entries.length; i++) {
            if (entries[i].kind == AiChatEntryKind.user ||
                entries[i].kind == AiChatEntryKind.assistant)
              break;
            if (entries[i].kind == AiChatEntryKind.tool ||
                entries[i].kind == AiChatEntryKind.reasoning ||
                entries[i].kind == AiChatEntryKind.progress) {
              anchor = i;
              break;
            }
          }
        }
        group = AiChatTimelineItem.group(anchor);
        items.add(group);
      }
      group.isOpen = isRunning && turn == lastUser;
      group.activities.add(AiChatActivityItem(index, entry));
    } else {
      if (entry.kind == AiChatEntryKind.notice) group?.notices.add(entry);
      items.add(AiChatTimelineItem.message(index, entry));
      if (entry.kind == AiChatEntryKind.assistant) {
        group?.isOpen = false;
        group = null;
      }
    }
  }
  return items;
}

// Kept by the page so lazy timeline disposal and outer folding retain choices.
class AiChatActivityExpansion {
  bool expanded = false;
  final expandedEntries = <int>{};
  final expandedBrowserRuns = <int>{};
}

class AiChatActivityGroup extends StatefulWidget {
  const AiChatActivityGroup({
    super.key,
    required this.item,
    required this.expansion,
    required this.onOpenLink,
    this.isRunning = false,
  });

  final AiChatTimelineItem item;
  final AiChatActivityExpansion expansion;
  final ValueChanged<Uri> onOpenLink;
  final bool isRunning;

  @override
  State<AiChatActivityGroup> createState() => _AiChatActivityGroupState();
}

class _AiChatActivityGroupState extends State<AiChatActivityGroup> {
  final _scroll = ScrollController();
  final _rows = <int, ({AiChatEntry entry, bool expanded, Widget child})>{};
  final _reasoningChunks = <String, ({String text, Widget child})>{};

  Widget _row(AiChatActivityItem item) {
    final expanded = widget.expansion.expandedEntries.contains(item.index);
    final cached = _rows[item.index];
    if (cached != null &&
        identical(cached.entry, item.entry) &&
        cached.expanded == expanded) {
      return cached.child;
    }
    final child = AiChatActivityRow(
      key: ValueKey('ai-activity-entry-${item.index}'),
      entry: item.entry,
      expanded: expanded,
      showReasoningContent: false,
      onExpansionChanged: (value) => setState(() {
        if (value) {
          widget.expansion.expandedEntries.add(item.index);
        } else {
          widget.expansion.expandedEntries.remove(item.index);
        }
      }),
      onOpenLink: (uri) => widget.onOpenLink(uri),
    );
    if (_rows.length >= 32) _rows.remove(_rows.keys.first);
    _rows[item.index] = (entry: item.entry, expanded: expanded, child: child);
    return child;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = colors.onSurfaceVariant;
    final activities = widget.item.activities;
    final expansion = widget.expansion;
    final details = <WidgetBuilder>[];
    if (expansion.expanded) {
      for (var i = 0; i < activities.length; i++) {
        final item = activities[i];
        if (isAiChatBrowserActivity(item.entry)) {
          var end = i + 1;
          while (end < activities.length &&
              isAiChatBrowserActivity(activities[end].entry)) {
            end++;
          }
          if (end == i + 1) {
            details.add((_) => _row(item));
            continue;
          }
          final run = activities.sublist(i, end);
          i = end - 1;
          final open = expansion.expandedBrowserRuns.contains(item.index);
          final pending = run.where((item) => item.entry.isPending).lastOrNull;
          final failed = run.where((item) => item.entry.isError);
          final errors = failed.length;
          final focus = (pending ?? failed.lastOrNull ?? run.last).entry;
          final status = [
            '${run.length} 项',
            if (pending != null) '进行中',
            if (errors > 0) '$errors 项失败',
          ].join(' · ');
          details.add(
            (_) => Material(
              type: MaterialType.transparency,
              child: ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                visualDensity: VisualDensity.compact,
                minTileHeight: 32,
                leading: const AiChatIcon(Icons.language, size: 17),
                title: Text(
                  '浏览器操作 · $status',
                  style: TextStyle(color: errors > 0 ? colors.error : color),
                ),
                subtitle: open
                    ? null
                    : Text(
                        pending != null || errors > 0
                            ? aiChatActivitySummary(focus)
                            : run
                                  .map((item) => aiChatActivityName(item.entry))
                                  .toSet()
                                  .join('、'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                trailing: AiChatIcon(
                  open ? Icons.expand_more : Icons.chevron_right,
                  size: 16,
                ),
                onTap: () => setState(() {
                  if (open) {
                    expansion.expandedBrowserRuns.remove(item.index);
                  } else {
                    expansion.expandedBrowserRuns.add(item.index);
                  }
                }),
              ),
            ),
          );
          if (open) {
            for (final action in run) {
              details.add((_) => _row(action));
            }
          }
          continue;
        }
        details.add((_) => _row(item));
        if (item.entry.kind != AiChatEntryKind.reasoning ||
            !expansion.expandedEntries.contains(item.index))
          continue;
        const blockSize = 6000;
        final text = item.entry.text;
        int boundary(int offset) {
          final end = offset.clamp(0, text.length);
          return end > 0 &&
                  end < text.length &&
                  text.codeUnitAt(end - 1) >= 0xD800 &&
                  text.codeUnitAt(end - 1) <= 0xDBFF
              ? end - 1
              : end;
        }

        for (var block = 0; block * blockSize < text.length; block++) {
          final start = boundary(block * blockSize);
          final end = boundary((block + 1) * blockSize);
          final id = '${item.index}:$block';
          details.add((context) {
            final value = text.substring(start, end);
            final cached = _reasoningChunks[id];
            if (cached != null && cached.text == value) return cached.child;
            final child = Padding(
              key: ValueKey('ai-reasoning-block-$id'),
              padding: const EdgeInsets.only(left: 29, top: 4),
              child: SelectableText(
                value,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(height: 1.5),

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            );
            if (_reasoningChunks.length >= 32)
              _reasoningChunks.remove(_reasoningChunks.keys.first);
            _reasoningChunks[id] = (text: value, child: child);
            return child;
          });
        }
        details.add(
          (_) => Align(
            alignment: Alignment.centerLeft,
            child: AiChatCompactAction(
              tooltip: '复制内容',
              icon: Icons.content_copy_outlined,
              onPressed: () => Clipboard.setData(ClipboardData(text: text)),
            ),
          ),
        );
      }
    }
    final pending = activities.where((item) => item.entry.isPending).lastOrNull;
    final running = widget.isRunning || pending != null;
    final current = pending?.entry ?? activities.last.entry;
    final latestReasoning = activities
        .where(
          (item) =>
              item.entry.kind == AiChatEntryKind.reasoning &&
              item.entry.text.isNotEmpty,
        )
        .lastOrNull;
    final timed = activities
        .where(
          (item) =>
              item.entry.isPending && item.entry.elapsedMilliseconds != null,
        )
        .lastOrNull
        ?.entry;
    final tools = activities.where(
      (item) => item.entry.kind == AiChatEntryKind.tool,
    );
    final toolCount = tools.length;
    final lastTool = tools.lastOrNull?.entry;
    final stopped = widget.item.notices.any(
      (notice) => !notice.isError && notice.text.trim() == '已停止生成',
    );
    final interrupted = activities.any(
      (item) =>
          item.entry.kind == AiChatEntryKind.tool &&
          item.entry.text.trim() == '操作已中断',
    );
    final hasErrors =
        activities.any((item) => item.entry.isError) ||
        widget.item.notices.any((notice) => notice.isError);
    final countLabel = toolCount > 0
        ? '$toolCount 项操作'
        : '${activities.length} 项记录';
    final status = stopped
        ? ' · 已停止'
        : interrupted
        ? ' · 已中断'
        : hasErrors
        ? ' · 含错误'
        : '';
    final showTool =
        !expansion.expanded &&
        !stopped &&
        !interrupted &&
        lastTool != null &&
        (isAiChatBrowserActivity(lastTool) ||
            lastTool.toolName == 'huazhu_invoke_action' ||
            (lastTool.toolName == 'huazhu_get_data' &&
                lastTool.toolLabel != null));
    final summary = running && !expansion.expanded
        ? aiChatActivitySummary(current, preview: true)
        : showTool &&
              toolCount == 1 &&
              !hasErrors &&
              lastTool.fileChanges.isEmpty
        ? aiChatActivitySummary(lastTool)
        : showTool
        ? '$countLabel$status · ${aiChatActivityName(lastTool)}'
        : '处理记录 · $countLabel$status';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          excludeSemantics: true,
          button: true,
          expanded: expansion.expanded,
          label: expansion.expanded ? '收起处理记录' : '展开处理记录',
          value: summary,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              key: const ValueKey('ai-activity-group-toggle'),
              borderRadius: BorderRadius.circular(6),
              onTap: () => setState(() {
                if (expansion.expanded) FocusScope.of(context).unfocus();
                expansion.expanded = !expansion.expanded;
              }),
              child: Container(
                constraints: const BoxConstraints(minHeight: 32),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  children: [
                    AiChatIcon(
                      isAiChatBrowserActivity(current)
                          ? Icons.language
                          : running && current.kind == AiChatEntryKind.reasoning
                          ? Icons.psychology_outlined
                          : running && current.kind == AiChatEntryKind.progress
                          ? Icons.format_list_bulleted
                          : Icons.terminal_outlined,
                      size: 17,
                      color: color,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        summary,
                        key: const ValueKey('ai-activity-group-summary'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: sourceHanFamily,
                          fontSize: 13,
                          color: color,
                        ),
                      ),
                    ),
                    if (running &&
                        timed != null &&
                        (expansion.expanded ||
                            !current.text.contains('总计'))) ...[
                      const SizedBox(width: 8),
                      Text(
                        '总计 ${timed.elapsedMilliseconds! ~/ 1000}s',
                        style: TextStyle(
                          fontFamily: sourceHanFamily,
                          fontSize: 12,
                          color: color,
                        ),
                      ),
                    ],
                    if (running) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.4,
                          color: color,
                        ),
                      ),
                    ],
                    const SizedBox(width: 6),
                    AiChatIcon(
                      expansion.expanded
                          ? Icons.expand_more
                          : Icons.chevron_right,
                      size: 16,
                      color: color,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (!expansion.expanded &&
            latestReasoning != null &&
            running && !identical(current, latestReasoning.entry))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const AiChatIcon(Icons.psychology_outlined, size: 17),
              label: Text(
                aiChatActivitySummary(latestReasoning.entry, preview: true),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () => setState(() {
                expansion.expandedEntries.add(latestReasoning.index);
                expansion.expanded = true;
              }),
            ),
          ),
        if (expansion.expanded)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 6, bottom: 4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 400),
              child: Builder(
                builder: (context) {
                  final content = ListView.builder(
                    padding: EdgeInsets.zero,
                    controller: _scroll,
                    primary: false,
                    shrinkWrap: true,
                    scrollCacheExtent: const ScrollCacheExtent.pixels(0),
                    key: const ValueKey('ai-activity-list'),
                    itemCount: details.length,
                    itemBuilder: (context, index) => details[index](context),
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
    );
  }
}
