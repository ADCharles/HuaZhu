import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Child scrollables/editors keep priority in the gesture arena. Day changes
/// use the same save/cache path as the existing previous/next buttons.
class EcjtuDaySwipe extends StatefulWidget {
  const EcjtuDaySwipe({
    super.key,
    required this.onChange,
    required this.child,
    this.enabled = true,
  });
  final FutureOr<void> Function(int days) onChange;
  final Widget child;
  final bool enabled;
  @override
  State<EcjtuDaySwipe> createState() => _EcjtuDaySwipeState();
}

class _EcjtuDaySwipeState extends State<EcjtuDaySwipe> {
  double _distance = 0;
  bool _changing = false;
  Future<void> _change(int days) async {
    if (_changing) return;
    _changing = true;
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      await widget.onChange(days);
    } finally {
      if (mounted) _changing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled =
        widget.enabled &&
        const [
          TargetPlatform.iOS,
          TargetPlatform.android,
        ].contains(defaultTargetPlatform);
    return GestureDetector(
      onHorizontalDragStart: enabled ? (_) => _distance = 0 : null,
      onHorizontalDragUpdate: enabled
          ? (details) => _distance += details.primaryDelta ?? 0
          : null,
      onHorizontalDragCancel: enabled ? () => _distance = 0 : null,
      onHorizontalDragEnd: enabled
          ? (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (_distance.abs() > 64 ||
                  (_distance.abs() > 16 &&
                      velocity.abs() > 500 &&
                      velocity.sign == _distance.sign)) {
                unawaited(_change(_distance < 0 ? 1 : -1));
              }
              _distance = 0;
            }
          : null,
      child: widget.child,
    );
  }
}
