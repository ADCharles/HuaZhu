import 'package:flutter/material.dart';

class AiChatSettingsOverlay extends StatelessWidget {
  const AiChatSettingsOverlay({super.key, required this.chat, this.settings});
  final Widget chat;
  final Widget? settings;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Offstage(offstage: settings != null, child: chat),
      if (settings != null)
        Positioned.fill(
          child: Material(
            key: const ValueKey('ai-settings-panel'),
            // 设置页是整块面板，不应再画圆角和描边；深色下
            // outlineVariant 会在状态栏/标题栏之间形成一条白线。
            color: Theme.of(context).colorScheme.surface,
            child: settings,
          ),
        ),
    ],
  );
}
