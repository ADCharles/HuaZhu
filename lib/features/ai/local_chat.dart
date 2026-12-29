import 'package:flutter/material.dart';

import 'chat_page.dart';

class LocalChat extends StatelessWidget {
  const LocalChat({super.key, required this.onClose, this.onExpand});

  final VoidCallback onClose;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    final mobile = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    return SafeArea(
      bottom: false,
      child: AiChatPage(
        docked: true,
        onBack: onClose,
        onFloat: mobile ? onExpand : null,
        onDetach: mobile ? null : onExpand,
      ),
    );
  }
}
