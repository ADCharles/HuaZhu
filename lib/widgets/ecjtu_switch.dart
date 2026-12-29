import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import '../platform/ios_platform.dart';
import 'package:flutter/material.dart';

import '../theme/ecjtu_theme.dart';
import 'ecjtu_ios_switch.dart';
import '../theme/ecjtu_control_palette.dart';

class EcjtuSwitch extends StatelessWidget {
  const EcjtuSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  void _request(bool next) {
    if (next != value) onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final change = onChanged == null ? null : _request;
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (IosPlatform.usesNativeTabs) {
      return EcjtuIosSwitch(value: value, onChanged: change, dark: dark);
    }
    final palette = EcjtuControlPalette.maybeOf(context);
    if ({TargetPlatform.iOS, TargetPlatform.android}.contains(Theme.of(context).platform) &&
        !MediaQuery.highContrastOf(context)) {
      return liquid.GlassSwitch(
        width: 63, height: 28,
        settings: liquid.LiquidGlassSettings.ios26Indicator.copyWith(
          lensModel: liquid.GlassLensModel.backdropToggle,
          glassColor: EcjtuColors.surfaceFor(context),
          thickness: 15,
          refractiveIndex: 1.38,
          rimShade: 1,
          rimShadeEnds: .56,
          rimLight: 1,
          chromaticAberration: .06,
        ),
        value: value, onChanged: change,
        activeColor: palette?.activeTrack ?? (dark ? EcjtuColors.darkPrimary : EcjtuColors.primary),
        inactiveColor: palette?.inactiveTrack,
        thumbShadow: const [],
      );
    }
    return Semantics(
      toggled: value,
      enabled: change != null,
      button: true,
      child: InkWell(
        onTap: change == null ? null : () => change(!value),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 48,
          height: 28,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: value
                ? palette?.activeTrack ??
                      (dark ? EcjtuColors.darkPrimary : EcjtuColors.primary)
                : palette?.inactiveTrack ??
                      (EcjtuColors.borderFrom(
                        context,
                        dark ? EcjtuColors.darkBorder : EcjtuColors.switchOff,
                      )),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Align(
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: palette?.thumb ?? Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
