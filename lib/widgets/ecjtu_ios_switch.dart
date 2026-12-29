import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import '../platform/ios_platform.dart';
import '../theme/ecjtu_control_palette.dart';
import '../theme/ecjtu_theme.dart';
import 'ecjtu_mobile_workspace.dart';

/// SwiftUI Toggle on iOS 26+, UISwitch on iOS 16–25, and a Flutter fallback.
class EcjtuIosSwitch extends StatefulWidget {
  const EcjtuIosSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.dark,
  });
  final bool value, dark;
  final ValueChanged<bool>? onChanged;
  @override
  State<EcjtuIosSwitch> createState() => _EcjtuIosSwitchState();
}

class _EcjtuIosSwitchState extends State<EcjtuIosSwitch> {
  MethodChannel? _channel;
  Map<String, Object>? _sent;
  double? _nativeWidth;
  Map<String, Object> get _configuration => {
    'value': widget.value,
    'enabled': widget.onChanged != null,
    'dark': widget.dark,
    'reduceMotion': MediaQuery.disableAnimationsOf(context),
    'accent': _accent.toARGB32(),
  };
  Color get _accent =>
      EcjtuControlPalette.maybeOf(context)?.activeTrack ??
      (widget.dark ? EcjtuColors.darkPrimary : EcjtuColors.primary);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(EcjtuIosSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value ||
        oldWidget.dark != widget.dark ||
        (oldWidget.onChanged == null) != (widget.onChanged == null)) {
      _sync();
    }
  }

  void _sync() {
    final next = _configuration;
    if (_channel != null && !mapEquals(next, _sent)) {
      _sent = next;
      unawaited(_channel!.invokeMethod<void>('update', next));
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final workspace = EcjtuMobileWorkspace.of(context);
    // A retained detail stays alive behind AI, but its UIKit material must not
    // sample or participate above the opaque foreground pane.
    if (workspace?.retained == true && (workspace?.progress ?? 0) > 0) {
      _channel?.setMethodCallHandler(null);
      _channel = null;
      return const SizedBox(width: 63, height: 44);
    }
    if (defaultTargetPlatform != TargetPlatform.iOS ||
        IosPlatform.info.systemVersion.isEmpty) {
      return CupertinoSwitch(
        value: widget.value,
        onChanged: widget.onChanged,
        activeTrackColor: _accent,
      );
    }
    return SizedBox(
      width: _nativeWidth ?? 63,
      height: 44,
      child: UiKitView(
        viewType: 'ecjtu/ios_switch',
        // Keep a thumb drag out of the parent scroll view.
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
        creationParams: _configuration,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: (id) {
          if (!mounted) return;
          final channel = MethodChannel('ecjtu/ios_switch/$id');
          _channel = channel;
          channel.setMethodCallHandler((call) async {
            if (mounted && call.method == 'width' && call.arguments is num) {
              final width = (call.arguments as num).toDouble();
              if (width >= 44 && width <= 120 && _nativeWidth != width) {
                setState(() => _nativeWidth = width);
              }
              return;
            }
            if (!mounted ||
                call.method != 'change' ||
                call.arguments is! bool) {
              return;
            }
            final value = call.arguments as bool;
            widget.onChanged?.call(value);
          });
          _sent = null;
          _sync();
        },
      ),
    );
  }
}
