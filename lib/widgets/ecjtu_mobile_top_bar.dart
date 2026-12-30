import 'package:flutter/material.dart';

import 'ecjtu_page.dart' show MobileDetailHeader;

class EcjtuMobileTopBar extends StatelessWidget {
  const EcjtuMobileTopBar({
    super.key,
    required this.title,
    required this.backLabel,
    required this.onBack,
    this.foregroundColor,
    this.progress,
  });

  final String title, backLabel;
  final VoidCallback? onBack;
  final Color? foregroundColor;
  final int? progress;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: MobileDetailHeader(
        title: title,
        close: true,
        foregroundColor: foregroundColor,
        backLabel: '关闭网页',
        onBack: onBack,
        trailing: SizedBox(
          width: 44,
          child: progress != null && progress! < 100
              ? Center(child: Text('${progress}%', style: TextStyle(
                  fontSize: 12, color: foregroundColor?.withValues(alpha: .72))))
              : null,
        ),
      ),
    ),
  );
}
