import '../../widgets/ios_glass.dart';
import '../../platform/ios_platform.dart';
import 'composer_popover.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoButton;
import '../../theme/ecjtu_theme.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'chat_ui_widgets.dart';
import 'chat_models.dart';

class AiChatContextIndicator extends StatelessWidget {
  const AiChatContextIndicator({
    super.key,
    required this.used,
    required this.limit,
    required this.onConfigure,
    this.usage,
  });
  final int used, limit;
  final VoidCallback onConfigure;
  final AiChatUsageSummary? usage;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ratio = limit <= 0 ? 0.0 : (used / limit).clamp(0.0, 1.0);
    final percent = limit <= 0 ? 0 : (used / limit * 100).round();
    final phone = EcjtuMetrics.phoneLayout(context);
    final width = math.min(262.0, MediaQuery.sizeOf(context).width - 72);
    if (phone) {
      final lines = <String>[
        '已用 $used / 上限 $limit tokens',
        if (usage?.tokensPerSecond case final speed?)
          '${speed.toStringAsFixed(1)} tok/s',
        if (usage?.cacheHitRate case final rate?)
          '缓存 ${(rate * 100).toStringAsFixed(1)}%',
        if (usage case final t? when t.requestCount > 0) ...[
          '累计输入 ${t.inputRequests == 0 ? '—' : t.inputTokens} / 输出 ${t.outputRequests == 0 ? '—' : t.outputTokens} tokens',
          if (t.cacheRequests != t.requestCount)
            '缓存数据已报告 ${t.cacheRequests}/${t.requestCount} 次请求',
        ],
      ];
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      Widget trigger(VoidCallback toggle) => AiChatCompactAction(
          tooltip: '上下文：已用 $used / $limit tokens · $percent%',
          glyph: SizedBox.square(
            dimension: 18,
            child: CustomPaint(
              painter: AiChatContextRingPainter(
                fraction: ratio,
                usedColor: colors.primary,
                remainingColor: colors.onSurface.withValues(alpha: .38),
              ),
            ),
          ),
          onPressed: toggle,
        );
      if (IosPlatform.usesSystemGlass) {
        return IosListPopover(
          label: '上下文 · $percent%',
          items: const ['调整上下文'],
          symbols: const ['slider.horizontal.3'],
          details: lines,
          onSelected: (_) => onConfigure(),
          child: trigger(() {}),
        );
      }
      return ComposerPopover(
        opensSheet: true,
        width: 278,
        height: 106 + (26 + lines.length * 23) * scale,
        trigger: (_, toggle) => trigger(toggle),
        content: (_, close) => ListView(
          key: const ValueKey('ai-context-details'),
          padding: const EdgeInsets.fromLTRB(20, 17, 20, 6),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '上下文',
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '$percent%',
                  style: TextStyle(fontSize: 16, color: colors.onSurface),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 5,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            for (final line in lines)
              Text(
                line,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.6,
                  color: colors.onSurfaceVariant,
                ),
              ),
            const Divider(height: 14, thickness: .5),
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () {
                close();
                onConfigure();
              },
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '调整上下文',
                      style: TextStyle(fontSize: 16, color: colors.onSurface),
                    ),
                  ),
                  Icon(
                    CupertinoIcons.chevron_right,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return MenuAnchor(
      alignmentOffset: const Offset(0, 8),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.surface),
        elevation: const WidgetStatePropertyAll(0),
        side: WidgetStatePropertyAll(BorderSide(color: colors.outlineVariant)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      menuChildren: [
        Builder(
          builder: (context) => Padding(
            key: const ValueKey('ai-context-details'),
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '上下文 · 已用 $percent%',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '已用 $used / 上限 $limit tokens',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (usage?.tokensPerSecond case final speed?)
                    Text(
                      '${speed.toStringAsFixed(1)} tok/s',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (usage?.cacheHitRate case final rate?)
                    Text(
                      '缓存 ${(rate * 100).toStringAsFixed(1)}%',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (usage case final totals?
                      when totals.requestCount > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      '累计输入 ${totals.inputRequests == 0 ? '—' : totals.inputTokens} / 输出 ${totals.outputRequests == 0 ? '—' : totals.outputTokens} tokens',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (totals.cacheRequests != totals.requestCount)
                      Text(
                        '缓存数据已报告 ${totals.cacheRequests}/${totals.requestCount} 次请求',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                  const SizedBox(height: 10),
                  AiChatAction(
                    label: '调整上下文',
                    onPressed: () {
                      MenuController.maybeOf(context)?.close();
                      onConfigure();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      builder: (context, menu, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AiChatCompactAction(
            tooltip: '上下文：已用 $used / $limit tokens · $percent%',
            glyph: SizedBox.square(
              dimension: 18,
              child: CustomPaint(
                painter: AiChatContextRingPainter(
                  fraction: ratio,
                  usedColor: colors.primary,
                  remainingColor: colors.outlineVariant,
                ),
              ),
            ),
            onPressed: () => menu.isOpen
                ? menu.close()
                : openComposerMenu(context, menu, width + 36),
          ),
        ],
      ),
    );
  }
}

class AiChatContextRingPainter extends CustomPainter {
  const AiChatContextRingPainter({
    required this.fraction,
    required this.usedColor,
    required this.remainingColor,
  });
  final double fraction;
  final Color usedColor, remainingColor;
  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) / 2 - 2;
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = remainingColor;
    canvas.drawCircle(center, radius, paint);
    if (fraction > 0) {
      paint.color = usedColor;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * fraction.clamp(0, 1),
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(AiChatContextRingPainter old) =>
      old.fraction != fraction ||
      old.usedColor != usedColor ||
      old.remainingColor != remainingColor;
}
