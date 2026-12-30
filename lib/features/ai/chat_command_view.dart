import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import 'chat_models.dart';
import 'chat_ui_widgets.dart';
import '../../theme/ecjtu_control_palette.dart';

Map? aiChatCommandExecution(AiChatEntry entry) {
  if (!const {
    'run_powershell',
    'read_process',
    'write_process',
    'stop_process',
  }.contains(entry.toolName))
    return null;
  final data = entry.result?['structuredContent'] ?? entry.result;
  return data is Map && data['execution'] is Map
      ? data['execution'] as Map
      : null;
}

class AiChatCommandView extends StatefulWidget {
  const AiChatCommandView({super.key, required this.entry});
  final AiChatEntry entry;

  @override
  State<AiChatCommandView> createState() => _AiChatCommandViewState();
}

class _AiChatCommandViewState extends State<AiChatCommandView> {
  final _scroll = ScrollController();
  String? _command, _output, _error;
  String _transcript = '';

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final execution = aiChatCommandExecution(widget.entry) ?? const {};
    String field(String name) =>
        execution[name] is String ? execution[name] as String : '';
    final command = field('command');
    final output = field('text');
    final error = field('error');
    final data =
        widget.entry.result?['structuredContent'] ?? widget.entry.result;
    final running =
        widget.entry.isPending || data is Map && data['running'] == true;
    final failed =
        widget.entry.isError ||
        execution['exitCode'] is int && execution['exitCode'] != 0;
    final status = running
        ? '执行中'
        : failed
        ? '执行失败'
        : execution['exitCode'] == 0
        ? '执行成功'
        : '已结束';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.bodySmall?.copyWith(height: 1.55);
    final statusColor = !failed && !running && execution['exitCode'] == 0
        ? EcjtuControlPalette.maybeOf(context)?.success ??
              colors.onSurfaceVariant
        : colors.onSurfaceVariant;
    if (_command != command || _output != output || _error != error) {
      _command = command;
      _output = output;
      _error = error;
      _transcript = [
        command,
        if (output.isNotEmpty) output,
        if (error.isNotEmpty) error,
      ].join('\n');
    }
    final text = _transcript;
    const blockSize = 4000;
    int boundary(int offset) {
      final end = offset.clamp(0, text.length);
      return end > 0 &&
              end < text.length &&
              text.codeUnitAt(end - 1) >= 0xD800 &&
              text.codeUnitAt(end - 1) <= 0xDBFF
          ? end - 1
          : end;
    }

    final blocks = (text.length / blockSize).ceil();
    final sample = text.substring(0, text.length.clamp(0, 1024));
    final estimatedLines =
        sample.split('\n').length + (sample.length / 85).ceil();
    final height = (estimatedLines * 21.0 + 8).clamp(42.0, 150.0);
    final milliseconds = widget.entry.elapsedMilliseconds;
    final duration = milliseconds == null
        ? null
        : '${(milliseconds / 1000).toStringAsFixed(1)}s';
    return AiChatSurface(
      key: const ValueKey('ai-command-transcript'),
      padding: const EdgeInsets.fromLTRB(10, 4, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  [
                    field('shell'),
                    field('directory'),
                  ].where((value) => value.isNotEmpty).join(' · '),
                  key: const ValueKey('ai-command-location'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style?.copyWith(color: colors.onSurfaceVariant),
                ),
              ),
              AiChatCompactAction(
                tooltip: '复制命令',
                icon: Icons.content_copy_outlined,
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: command)),
              ),
            ],
          ),
          SizedBox(
            height: height,
            child: ListView.builder(
              key: const ValueKey('ai-command-output'),
              controller: _scroll,
              primary: false,
              padding: const EdgeInsets.symmetric(vertical: 4),
              scrollCacheExtent: const ScrollCacheExtent.pixels(0),
              addAutomaticKeepAlives: false,
              itemCount: blocks,
              itemBuilder: (_, index) => SelectableText(
                text.substring(
                  boundary(index * blockSize),
                  boundary((index + 1) * blockSize),
                ),
                style: style,

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ),
          ),
          Row(
            children: [
              AiChatCompactAction(
                tooltip: '复制输出',
                icon: Icons.content_copy_outlined,
                onPressed: output.isEmpty && error.isEmpty
                    ? null
                    : () => Clipboard.setData(
                        ClipboardData(
                          text: [
                            output,
                            error,
                          ].where((value) => value.isNotEmpty).join('\n'),
                        ),
                      ),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (!running) ...[
                      AiChatIcon(
                        failed ? Icons.close : Icons.check,
                        size: 13,
                        color: statusColor,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        [
                          status,
                          if (failed && execution['exitCode'] != null)
                            '退出码 ${execution['exitCode']}',
                          ?duration,
                        ].join(' · '),
                        key: const ValueKey('ai-command-status'),
                        maxLines: 2,
                        textAlign: TextAlign.right,
                        style: style?.copyWith(color: statusColor),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
