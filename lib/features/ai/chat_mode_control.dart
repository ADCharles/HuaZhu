import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import '../../widgets/ecjtu_widgets.dart';
import 'chat_execution_mode.dart';
import 'chat_ui_widgets.dart';

class AiChatModeControl extends StatefulWidget {
  const AiChatModeControl({
    super.key,
    required this.mode,
    required this.workspace,
    required this.globalFiles,
    required this.onMode,
    required this.onWorkspace,
    this.enabled = true,
    this.showMode = true,
    this.showWorkspace = true,
    this.workspaces = const [],
  });
  final AiChatMode mode;
  final String workspace;
  final bool globalFiles, enabled;
  final bool showMode, showWorkspace;
  final List<String> workspaces;
  final Future<void> Function(AiChatMode) onMode;
  final Future<void> Function(String, bool) onWorkspace;
  @override
  State<AiChatModeControl> createState() => _AiChatModeControlState();
}

class _AiChatModeControlState extends State<AiChatModeControl> {
  final _menu = MenuController();
  String? _error;
  Future<void> _select(AiChatMode mode) async {
    if (mode == widget.mode) return;
    _menu.close();
    try {
      await widget.onMode(mode);
    } catch (_) {
      if (mounted) setState(() => _error = '模式未切换，请重试');
    }
  }

  Future<void> _directory() async {
    final selected = await getDirectoryPath(initialDirectory: widget.workspace);
    if (selected == null || !mounted) return;
    try {
      await widget.onWorkspace(selected, widget.globalFiles);
    } catch (_) {
      if (mounted) setState(() => _error = '工作区未保存，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final segmented = Row(
      key: const ValueKey('ai-chat-mode'),
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final mode in AiChatMode.values) ...[
          if (mode != AiChatMode.values.first) const SizedBox(width: 6),
          AiChatAction(
            key: ValueKey('ai-mode-${mode.name}'),
            label: mode == AiChatMode.chat ? '聊天' : 'Agent',
            emphasized: widget.mode == mode,
            onPressed: widget.enabled ? () => _select(mode) : null,
          ),
        ],
      ],
    );
    final workspace = MenuAnchor(
      controller: _menu,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(theme.colorScheme.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(
          BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        elevation: const WidgetStatePropertyAll(0),
      ),
      menuChildren: [
        if (widget.mode == AiChatMode.agent)
          SizedBox(
            width: 280,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('工作区', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Text(widget.workspace, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 8),
                  for (final path in widget.workspaces.where(
                    (path) => path != widget.workspace,
                  ))
                    AiChatCompactAction(
                      label: path.split(RegExp(r'[/\\]')).last,
                      tooltip: path,
                      icon: Icons.folder_open_outlined,
                      onPressed: widget.enabled
                          ? () async {
                              _menu.close();
                              try {
                                await widget.onWorkspace(path, false);
                              } catch (_) {
                                if (mounted)
                                  setState(() => _error = '工作区未切换，请重试');
                              }
                            }
                          : null,
                    ),
                  AiChatAction(
                    label: '选择目录',
                    onPressed: widget.enabled ? _directory : null,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '访问工作区外的文件',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      EcjtuSwitch(
                        value: widget.globalFiles,
                        onChanged: !widget.enabled
                            ? null
                            : (value) async {
                                try {
                                  await widget.onWorkspace(
                                    widget.workspace,
                                    value,
                                  );
                                } catch (_) {
                                  if (mounted)
                                    setState(() => _error = '文件访问设置未保存');
                                }
                              },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
      builder: (context, menu, _) => AiChatCompactAction(
        key: const ValueKey('ai-workspace-menu'),
        icon: Icons.folder_open_rounded,
        label: widget.showMode
            ? null
            : widget.workspace.split(RegExp(r'[/\\]')).last,
        trailingIcon: Icons.expand_more,
        tooltip: '工作区',
        showTooltip: false,
        onPressed: widget.enabled
            ? () => menu.isOpen ? menu.close() : menu.open()
            : null,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.showMode) segmented,
            if (widget.showWorkspace && widget.mode == AiChatMode.agent) ...[
              const SizedBox(width: 6),
              workspace,
            ],
          ],
        ),
        if (_error != null && !_menu.isOpen)
          Text(
            _error!,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
          ),
      ],
    );
  }
}
