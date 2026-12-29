import '../../widgets/mobile_sheet.dart';
import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'package:flutter/material.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/mobile_sheet_header.dart';

import 'package:flutter/services.dart';

import '../../widgets/ecjtu_widgets.dart';
import 'chat_ui_widgets.dart';

class AiChatInlinePage extends StatelessWidget {
  const AiChatInlinePage({
    super.key,
    required this.title,
    required this.onBack,
    required this.child,
    this.actions = const [],
    this.running = false,
    this.onStop,
    this.close = false,
    this.settingsHeader = false,
  });
  final String title;
  final VoidCallback onBack;
  final Widget child;
  final List<Widget> actions;
  final bool running;
  final VoidCallback? onStop;
  final bool close, settingsHeader;

  @override
  Widget build(BuildContext context) => AiChatTheme(
    child: Builder(
      builder: (context) => CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): onBack},
        child: Focus(
          autofocus: true,
          child: Material(
            color: settingsHeader && EcjtuMetrics.phoneLayout(context)
                ? mobileSheetColor(context) : Theme.of(context).colorScheme.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (settingsHeader && CupertinoSheetRoute.hasParentSheet(context)) const SizedBox.shrink()
                else if (settingsHeader && EcjtuMetrics.phoneLayout(context))
                  MobileSheetHeader(title: title, close: close, onBack: onBack)
                else AiChatHeaderBar(
                  leading: [
                    if (!close)
                      EcjtuBackAction(label: '返回AI', onPressed: onBack),
                  ],
                  title: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  actions: [
                    if (close)
                      AiChatCompactAction(
                        tooltip: '关闭设置',
                        icon: Icons.close,
                        onPressed: onBack,
                      ),
                    if (running)
                      AiChatCompactAction(
                        tooltip: '停止',
                        glyph: const EcjtuIcon('smart_work_status', size: 17),
                        label: '停止',
                        onPressed: onStop,
                      ),
                  ],
                ),
                Expanded(child: child),
                if (actions.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: actions,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
