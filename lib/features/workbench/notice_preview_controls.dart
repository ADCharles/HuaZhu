import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Theme, Tooltip, TooltipTriggerMode;

import '../../theme/ecjtu_glass.dart';

class PreviewAction extends StatelessWidget {
  const PreviewAction(this.label, this.icon, this.onTap, {super.key})
    : text = null;
  const PreviewAction.text(this.label, this.text, this.onTap, {super.key})
    : icon = null;

  final String label;
  final String? text;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    final ink = onTap == null
        ? colors.text.withValues(alpha: .32)
        : colors.text;
    return Tooltip(
      message: label,
      triggerMode: TooltipTriggerMode.longPress,
      child: SizedBox(
        height: 44,
        width: icon == null ? null : 44,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          onPressed: onTap,
          child: icon != null
              ? Icon(icon, size: 19, color: ink)
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    text!,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
