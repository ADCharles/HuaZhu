import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/material.dart';
import 'action_approval_request.dart';
import 'chat_ui_widgets.dart';

class AiChatActionConfirmation extends StatefulWidget {
  const AiChatActionConfirmation({
    super.key,
    required this.request,
    required this.onConfirm,
    this.onTransfer,
  });
  final AiActionApprovalRequest request;
  final ValueChanged<bool> onConfirm;
  final void Function(String, bool)? onTransfer;
  @override
  State<AiChatActionConfirmation> createState() => _ConfirmationState();
}

class _ConfirmationState extends State<AiChatActionConfirmation> {
  String? model;
  bool full = false;
  AiActionApprovalRequest get request => widget.request;
  @override
  void didUpdateWidget(AiChatActionConfirmation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request.id != request.id) {
      model = null;
      full = false;
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.46,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                request.title,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (request.details.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 100),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      request.details,
                      contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                    ),
                  ),
                ),
              if (request.models.isNotEmpty && widget.onTransfer != null) ...[
                DropdownButton<String>(
                  isExpanded: true,
                  value: model ?? request.models.first,
                  items: [
                    for (final choice in request.models)
                      DropdownMenuItem(
                        value: choice,
                        child: Text(
                          '模型 · $choice',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => model = value),
                ),
                DropdownButton<bool>(
                  isExpanded: true,
                  value: full,
                  items: const [
                    DropdownMenuItem(value: false, child: Text('需要确认')),
                    DropdownMenuItem(
                      value: true,
                      child: Text(
                        '完全访问 · 全局文件和自动执行',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() => full = value ?? false),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  AiChatAction(
                    key: ValueKey('ai-action-allow-${request.id}'),
                    label: request.models.isEmpty ? '允许' : '转交',
                    onPressed: () {
                      if (request.models.isNotEmpty &&
                          widget.onTransfer != null) {
                        widget.onTransfer!(model ?? request.models.first, full);
                      } else {
                        widget.onConfirm(true);
                      }
                    },
                  ),
                  AiChatAction(
                    key: ValueKey('ai-action-deny-${request.id}'),
                    label: '不允许',
                    onPressed: () => widget.onConfirm(false),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
