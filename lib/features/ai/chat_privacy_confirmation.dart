import 'package:flutter/material.dart';

import '../../theme/source_han_fonts.dart';
import 'chat_models.dart';
import 'chat_ui_widgets.dart';

class AiChatPrivacyConfirmation extends StatefulWidget {
  const AiChatPrivacyConfirmation({
    super.key,
    required this.request,
    required this.onConfirm,
  });
  final AiChatPrivacyRequest request;
  final ValueChanged<bool> onConfirm;

  @override
  State<AiChatPrivacyConfirmation> createState() =>
      _AiChatPrivacyConfirmationState();
}

class _AiChatPrivacyConfirmationState extends State<AiChatPrivacyConfirmation> {
  bool _answered = false;

  @override
  void didUpdateWidget(AiChatPrivacyConfirmation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request.id != widget.request.id) _answered = false;
  }

  void _confirm(bool allowed) {
    if (_answered) return;
    setState(() => _answered = true);
    widget.onConfirm(allowed);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final colors = Theme.of(context).colorScheme;
      final label = Row(
        children: [
          Icon(Icons.shield_outlined, size: 17, color: colors.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.request.label,
              key: const ValueKey('ai-privacy-request-label'),
              style: const TextStyle(
                fontFamily: sourceHanFamily,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
        ],
      );
      final actions = Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          AiChatAction(
            key: const ValueKey('ai-privacy-allow'),
            label: '允许本次使用',
            onPressed: _answered ? null : () => _confirm(true),
          ),
          AiChatAction(
            key: const ValueKey('ai-privacy-deny'),
            label: '不允许',
            onPressed: _answered ? null : () => _confirm(false),
          ),
        ],
      );
      return Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child:
              constraints.maxWidth < 640 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.3
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [label, const SizedBox(height: 8), actions],
                )
              : Row(
                  children: [
                    Expanded(child: label),
                    const SizedBox(width: 12),
                    actions,
                  ],
                ),
        ),
      );
    },
  );
}
