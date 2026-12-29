import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Theme;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show IconButton;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import '../platform/ios_platform.dart';
import 'ecjtu_mobile_workspace.dart';

/// UIKit handles highlighting, accessibility and the current OS material.
class EcjtuIosIconButton extends StatefulWidget {
  const EcjtuIosIconButton({
    super.key,
    required this.symbol,
    required this.label,
    required this.color,
    required this.onPressed,
    required this.fallback,
    this.size = 34,
    this.menuOnly = false,
    this.systemAction = false,
    this.symbolSize = 17,
    this.glass = false,
    this.animateWithPane = false,
    this.menu = const [],
    this.menuSymbols = const [],
    this.selectedIndex = -1,
    this.onSelected,
  });
  final String symbol, label;
  final Color color;
  final VoidCallback? onPressed;
  final Widget fallback;
  final double size, symbolSize;
  final bool menuOnly, systemAction;
  final bool glass;

  /// Only incoming AI chrome participates in the pane reveal.
  final bool animateWithPane;
  final List<String> menu, menuSymbols;
  final int selectedIndex;
  final ValueChanged<int>? onSelected;
  @override
  State<EcjtuIosIconButton> createState() => _EcjtuIosIconButtonState();
}

class _EcjtuIosIconButtonState extends State<EcjtuIosIconButton> {
  MethodChannel? _channel;
  Map<String, Object>? _sent;
  Map<String, Object> get _configuration => {
    'symbol': widget.symbol,
    'size': widget.size,
    'symbolSize': widget.symbolSize,
    'visible': _visible,
    'opacity': _reveal == 0 ? 0.0 : 1.0,
    'menuOnly': widget.menuOnly,
    'glass': widget.glass,
    'label': widget.label,
    'color': widget.color.toARGB32(),
    'enabled': widget.onPressed != null,
    'dark': Theme.of(context).brightness == Brightness.dark,
    'menu': widget.menu,
    'menuSymbols': widget.menuSymbols,
    'selected': widget.selectedIndex,
  };
  bool get _visible {
    final workspace = EcjtuMobileWorkspace.of(context);
    // Full-screen means the AI pane owns the phone surface; it is not a
    // reason to hide the AI controls. Only a retained outgoing pane is
    // suppressed while it is being covered.
    return TickerMode.valuesOf(context).enabled &&
        !(workspace?.retained == true && (workspace?.progress ?? 0) > 0);
  }

  double get _reveal {
    if (!widget.animateWithPane || widget.menuOnly) return 1;
    return EcjtuPaneMotion.of(context)?.incomingControlOpacity ?? 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_sync());
  }

  @override
  void didUpdateWidget(EcjtuIosIconButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    unawaited(_sync());
  }

  Future<void> _sync() async {
    final channel = _channel;
    if (channel == null) return;
    final next = _configuration;
    if (_sent != null &&
        next.keys.every(
          (key) => key == 'menu' || key == 'menuSymbols'
              ? listEquals(
                  next[key] as List<String>,
                  _sent![key] as List<String>,
                )
              : next[key] == _sent![key],
        )) {
      return;
    }
    _sent = next;
    await channel.invokeMethod<void>('update', next);
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS ||
        IosPlatform.info.systemVersion.isEmpty) {
      return CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: Size.square(widget.size),
        onPressed: widget.onPressed,
        child: widget.fallback,
      );
    }
    if (!IosPlatform.usesNativeTabs && widget.menu.isEmpty && !widget.systemAction) {
      return SizedBox.square(dimension: widget.size, child: IconButton(
        tooltip: widget.label, padding: EdgeInsets.zero, color: widget.color,
        onPressed: _visible && _reveal != 0 ? widget.onPressed : null,
        icon: widget.fallback,
      ));
    }
    final view = UiKitView(
      viewType: 'ecjtu/ios_icon_button',
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
      creationParams: _configuration,
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (id) {
        if (!mounted) return;
        final channel = MethodChannel('ecjtu/ios_icon_button/$id');
        _channel = channel;
        channel.setMethodCallHandler((call) async {
          if (!mounted || !_visible || _reveal == 0) return;
          if (call.method == 'press') widget.onPressed?.call();
          if (call.method == 'select' && call.arguments is int) {
            final index = call.arguments as int;
            if (index >= 0 && index < widget.menu.length) {
              widget.onSelected?.call(index);
            }
          }
        });
        _sent = null;
        unawaited(_sync());
      },
    );
    if (widget.menuOnly) return IgnorePointer(ignoring: !_visible, child: view);
    return IgnorePointer(
        ignoring: !_visible || _reveal == 0,
        child: Opacity(opacity: _reveal, child: SizedBox.square(dimension: widget.size, child: view)),
    );
  }
}
