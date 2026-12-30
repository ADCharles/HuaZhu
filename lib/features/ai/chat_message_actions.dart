import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/source_han_fonts.dart';
import 'chat_models.dart';
import 'chat_ui_widgets.dart';

class AiChatMessageActions extends StatefulWidget {
  const AiChatMessageActions({
    super.key,
    required this.entry,
    required this.child,
    this.enabled = true,
    this.onEdit,
    this.onRegenerate,
    this.onSelectVersion,
  });
  final AiChatEntry entry;
  final Widget child;
  final bool enabled;
  final Future<bool> Function(String)? onEdit;
  final Future<bool> Function()? onRegenerate;
  final Future<void> Function(int)? onSelectVersion;

  @override
  State<AiChatMessageActions> createState() => _AiChatMessageActionsState();
}

class _AiChatMessageActionsState extends State<AiChatMessageActions> {
  TextEditingController? _edit;
  bool _working = false, _copied = false;
  String? _error;
  Timer? _copyTimer;

  @override
  void didUpdateWidget(AiChatMessageActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.entryId != widget.entry.entryId) {
      _edit?.dispose();
      _edit = null;
      _error = null;
      _copied = false;
      _copyTimer?.cancel();
    }
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.entry.text));
      if (mounted) {
        setState(() => _copied = true);
        _copyTimer?.cancel();
        _copyTimer = Timer(const Duration(seconds: 2), () {
          if (mounted) setState(() => _copied = false);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '消息未能复制，请重试');
    }
  }

  Future<void> _perform(
    Future<bool> Function() action, {
    bool editing = false,
  }) async {
    if (_working || !widget.enabled) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final accepted = await action();
      if (!mounted) return;
      setState(() {
        if (accepted && editing) {
          _edit?.dispose();
          _edit = null;
        } else if (!accepted) {
          _error = '操作未完成，请重试';
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = '操作未完成，请重试');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _cancelEdit() {
    _edit?.dispose();
    setState(() {
      _edit = null;
      _error = null;
    });
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    _edit?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final mine = entry.kind == AiChatEntryKind.user;
    final active = widget.enabled && !_working && !entry.isPending;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_edit == null) widget.child,
        if (entry.result?['delivery'] == 'queued')
          const Align(
            alignment: Alignment.centerRight,
            child: Text(
              '已排队',
              style: TextStyle(fontFamily: sourceHanFamily, fontSize: 12),
            ),
          ),
        if (entry.result?['delivery'] == 'cancelled')
          const Align(
            alignment: Alignment.centerRight,
            child: Text(
              '已取消发送',
              style: TextStyle(fontFamily: sourceHanFamily, fontSize: 12),
            ),
          ),
        if (_edit case final draft?) ...[
          const SizedBox(height: 8),
          EcjtuTextField(
            key: const ValueKey('ai-message-edit-input'),
            controller: draft,
            autofocus: true,
            maxLines: 6,
            minLines: 2,
            enabled: !_working,
            style: const TextStyle(fontFamily: sourceHanFamily, fontSize: 16),

            contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AiChatAction(
                label: '取消',
                onPressed: _working ? null : _cancelEdit,
              ),
              const SizedBox(width: 8),
              AiChatAction(
                label: '保存并发送',
                emphasized: true,
                onPressed: active
                    ? () => _perform(
                        () => widget.onEdit!(draft.text),
                        editing: true,
                      )
                    : null,
              ),
            ],
          ),
        ] else
          _footer(
            context,
            mine,
            Wrap(
              alignment: mine ? WrapAlignment.end : WrapAlignment.start,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 4,
              children: [
                AiChatCompactAction(
                  dense: true,
                  tooltip: _copied ? '已复制' : '复制消息',
                  icon: _copied ? Icons.check : Icons.content_copy_outlined,
                  onPressed: entry.text.isEmpty ? null : _copy,
                ),
                if (widget.onEdit != null)
                  AiChatCompactAction(
                    dense: true,
                    tooltip: '编辑消息',
                    icon: Icons.edit_outlined,
                    onPressed: active
                        ? () => setState(() {
                            _edit = TextEditingController(text: entry.text);
                            _error = null;
                          })
                        : null,
                  ),
                if (widget.onRegenerate != null)
                  AiChatCompactAction(
                    dense: true,
                    tooltip: '重新生成',
                    icon: Icons.refresh,
                    onPressed: active
                        ? () => _perform(widget.onRegenerate!)
                        : null,
                  ),
                if (entry.variantCount > 1 &&
                    widget.onSelectVersion != null) ...[
                  AiChatCompactAction(
                    dense: true,
                    tooltip: mine ? '上一提示词版本' : '上一回复版本',
                    icon: Icons.chevron_left,
                    onPressed: active && entry.currentVersion > 0
                        ? () => _perform(() async {
                            await widget.onSelectVersion!(
                              entry.currentVersion - 1,
                            );
                            return true;
                          })
                        : null,
                  ),
                  Text(
                    '${entry.currentVersion + 1} / ${entry.variantCount}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  AiChatCompactAction(
                    dense: true,
                    tooltip: mine ? '下一提示词版本' : '下一回复版本',
                    icon: Icons.chevron_right,
                    onPressed:
                        active && entry.currentVersion < entry.variantCount - 1
                        ? () => _perform(() async {
                            await widget.onSelectVersion!(
                              entry.currentVersion + 1,
                            );
                            return true;
                          })
                        : null,
                  ),
                ],
                if (_working)
                  const SizedBox.square(
                    dimension: 12,
                    child: CircularProgressIndicator(strokeWidth: 1.4),
                  ),
              ],
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              _error!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  Widget _footer(BuildContext context, bool mine, Widget actions) {
    final entry = widget.entry;
    final values = <String>[
      if (!mine && entry.elapsedMilliseconds != null)
        '耗时 ${(entry.elapsedMilliseconds! / 1000).toStringAsFixed(1)}s',
      if (!mine && entry.generationStats?.tokensPerSecond != null)
        '${entry.generationStats!.tokensPerSecond!.toStringAsFixed(1)} tok/s',
      if (!mine && entry.generationStats?.cacheHitRate != null)
        '缓存命中 ${(entry.generationStats!.cacheHitRate! * 100).toStringAsFixed(1)}%',
    ];
    if (values.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [if (mine) const Spacer(), actions]),
      );
    }
    final metrics = Text(
      values.join('  '),
      key: const ValueKey('ai-message-metrics'),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        height: 1.5,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final stacked =
              bounds.maxWidth < 430 ||
              entry.variantCount > 1 ||
              MediaQuery.textScalerOf(context).scale(1) > 1.3;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [metrics, const SizedBox(height: 2), actions],
            );
          }
          return Row(
            children: [
              Expanded(child: metrics),
              const SizedBox(width: 8),
              actions,
            ],
          );
        },
      ),
    );
  }
}
