import 'dart:async';

import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import '../platform/ios_platform.dart';
import 'package:flutter/material.dart';

import '../theme/ecjtu_theme.dart';
import 'ecjtu_ios_switch.dart';
import '../theme/ecjtu_control_palette.dart';

class EcjtuSwitch extends StatefulWidget {
  const EcjtuSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final FutureOr<void> Function(bool)? onChanged;

  @override
  State<EcjtuSwitch> createState() => _EcjtuSwitchState();
}

class _EcjtuSwitchState extends State<EcjtuSwitch> {
  bool? _pendingValue;
  int _revision = 0;

  void _request(bool next) {
    if (!mounted || next == (_pendingValue ?? widget.value)) return;
    final result = widget.onChanged?.call(next);
    if (result is! Future<void> || !mounted) return;

    // The lens takes its destination from the first frame after release.
    // A later preference write must not replace a more recent gesture.
    final revision = ++_revision;
    setState(() => _pendingValue = next);
    unawaited(
      result.whenComplete(() {
        if (mounted && revision == _revision) {
          setState(() => _pendingValue = null);
        }
      }),
    );
  }

  @override
  void didUpdateWidget(EcjtuSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onChanged == null && _pendingValue != null) {
      _revision++;
      _pendingValue = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final change = widget.onChanged;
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
        value: _pendingValue ?? value,
        onChanged: change == null ? null : _request,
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
