import '../../widgets/ecjtu_navigation.dart';
import '../arrangement/arrangement_controls.dart';
import '../settings/settings_rows.dart';
import 'package:flutter/material.dart';
import '../../data/app_models.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../settings/settings_models.dart';
import '../../theme/ecjtu_theme.dart';

enum MessageActionStyle { primary, secondary, quiet }

int mobileMessagesEntryBadgeCount({
  required AppSettings settings,
  required AuthMode? authMode,
  int mailUnread = 0,
  int chatUnread = 0,
}) {
  if (authMode != AuthMode.mobile || settings.hideMessagesEntry) return 0;
  if (!settings.messagesIntroSeen) return 1;
  if (!settings.messagesEnabled) return 0;
  return mailUnread + chatUnread;
}

class MessageAction extends StatelessWidget {
  const MessageAction({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.kind = MessageActionStyle.secondary,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final MessageActionStyle kind;
  @override
  Widget build(BuildContext context) {
    final fontSize = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context))
        ? 13.0
        : 16.0;
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
        ),
      ),
      textDirection: Directionality.of(context),
    )..layout();
    final width = painter.width + 34;
    painter.dispose();
    if (kind == MessageActionStyle.primary) {
      return SizedBox(
        height: 32,
        width: width,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            minimumSize: const Size(0, 32),
            maximumSize: const Size(double.infinity, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
            alignment: Alignment.center,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
            ),
            textStyle: EcjtuTheme.buttonTextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              height: 1,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            textHeightBehavior: const TextHeightBehavior(
              applyHeightToFirstAscent: false,
              applyHeightToLastDescent: false,
            ),
          ),
        ),
      );
    }
    return Semantics(
      enabled: onPressed != null,
      child: IgnorePointer(
        ignoring: onPressed == null,
        child: SizedBox(
          width: width,
          child: ArrangementActionButton(label: label, onPressed: onPressed),
        ),
      ),
    );
  }
}

class MessageViewTabs extends StatelessWidget {
  const MessageViewTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.blue = false,
  });
  final bool blue;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  static double widthFor(double availableWidth) =>
      availableWidth < 480 ? availableWidth.clamp(0, 140) : 224;
  static double preferredWidthFor(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: '最近聊天',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: EcjtuBackAction.fontSizeFor(context),
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final minimum = (painter.width + 8) * 2 + 8;
    painter.dispose();
    final normal = widthFor(MediaQuery.sizeOf(context).width);
    return minimum > normal ? minimum : normal;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        heightFactor: 1,
        child: SizedBox(
          width: preferredWidthFor(context).clamp(0, constraints.maxWidth),
          height: EcjtuBackAction.heightFor(context),
          child: EcjtuSlidingSegments(
            items: labels,
            selectedIndex: selected,
            onChanged: onChanged,
            height: EcjtuBackAction.heightFor(context),
            fontSize: EcjtuBackAction.fontSizeFor(context),
          ),
        ),
      ),
    );
  }
}

const communicationBetaTitle = '通讯 (Beta)';
const communicationBetaIntroduction =
    '通讯提供消息收发、应用提醒和聊天，目前仍在测试中，学校服务可能出现连接或收发异常。';

class MobileMessageSettingsContent extends StatelessWidget {
  const MobileMessageSettingsContent({
    super.key,
    required this.settings,
    required this.onChanged,
  });
  final AppSettings settings;
  final ValueChanged<AppSettings> onChanged;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          communicationBetaIntroduction,
          style: TextStyle(fontSize: 13, height: 1.45, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
      SettingsRow(
        nested: true,
        title: '启用通讯',
        trailing: SettingsSwitch(
          value: settings.messagesEnabled,
          onChanged: (value) =>
              onChanged(settings.copyWith(messagesEnabled: value)),
        ),
      ),
      SettingsRow(
        nested: true,
        title: '启动时自动连接',
        detail: '应用启动后自动连接通讯并接收消息和聊天',
        trailing: SettingsSwitch(
          value: settings.autoConnectMessages,
          onChanged: settings.messagesEnabled
              ? (value) =>
                    onChanged(settings.copyWith(autoConnectMessages: value))
              : null,
        ),
      ),
      SettingsRow(
        nested: true,
        title: '隐藏标题栏入口',
        showBottomBorder: false,
        detail: '隐藏后可在设置 → 组件管理中重新显示通讯入口',
        trailing: SettingsSwitch(
          value: settings.hideMessagesEntry,
          onChanged: settings.messagesEnabled
              ? null
              : (value) =>
                    onChanged(settings.copyWith(hideMessagesEntry: value)),
        ),
      ),
    ],
  );
}

Future<void> showMobileMessageSettings(
  BuildContext context,
  AppSettings initial,
  ValueChanged<AppSettings> onChanged,
) async {
  var settings = initial;
  await showDialog<void>(
    context: context,
    useRootNavigator: !EcjtuPaneDialogScope.contains(context),
    animationStyle: AnimationStyle.noAnimation,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => EcjtuDialog(
        maxWidth: 760,
        title: const Text('通讯设置'),
        content: MobileMessageSettingsContent(
          settings: settings,
          onChanged: (next) {
            setState(() => settings = next);
            onChanged(next);
          },
        ),
        actions: [
          MessageAction(
            label: '完成',
            kind: MessageActionStyle.secondary,
            onPressed: () => Navigator.pop(dialogContext),
          ),
        ],
      ),
    ),
  );
}
