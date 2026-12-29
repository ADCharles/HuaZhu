import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/ecjtu_theme.dart';

final _feedbackEntries = Expando<_FeedbackEntry>();

void showEcjtuFeedback(BuildContext context, String message) {
  if (!context.mounted || message.trim().isEmpty) return;
  final overlay =
      Overlay.maybeOf(context, rootOverlay: true) ??
      Navigator.maybeOf(context, rootNavigator: true)?.overlay;
  if (overlay == null || !overlay.mounted) return;
  final current = _feedbackEntries[overlay];
  if (current != null) {
    current.message = message;
    current.revision++;
    current.entry.markNeedsBuild();
    return;
  }
  final feedback = _FeedbackEntry(overlay, message);
  _feedbackEntries[overlay] = feedback;
  overlay.insert(feedback.entry);
}

class _FeedbackEntry {
  _FeedbackEntry(this.overlay, this.message);
  final OverlayState overlay;
  String message;
  int revision = 0;
  late final entry = OverlayEntry(
    builder: (_) => _FeedbackBubble(message, revision, remove),
  );

  void remove() {
    if (_feedbackEntries[overlay] != this) return;
    _feedbackEntries[overlay] = null;
    entry.remove();
    entry.dispose();
  }
}

class _FeedbackBubble extends StatefulWidget {
  const _FeedbackBubble(this.message, this.revision, this.onDismiss);
  final String message;
  final int revision;
  final VoidCallback onDismiss;

  @override
  State<_FeedbackBubble> createState() => _FeedbackBubbleState();
}

class _FeedbackBubbleState extends State<_FeedbackBubble>
    with SingleTickerProviderStateMixin {
  late final _opacity = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 135),
    reverseDuration: const Duration(milliseconds: 160),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(_FeedbackBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _show();
  }

  void _show() {
    _timer?.cancel();
    _opacity.forward();
    final delay = (1550 + widget.message.length * 60).clamp(1850, 5500);
    _timer = Timer(Duration(milliseconds: delay), () {
      _opacity.reverse().then((_) {
        if (mounted && _opacity.isDismissed) widget.onDismiss();
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final compact = MediaQuery.sizeOf(context).shortestSide < 600;
    return Positioned.fill(
      child: IgnorePointer(
        child: SafeArea(
          minimum: const EdgeInsets.symmetric(horizontal: 18),
          child: Padding(
            padding: EdgeInsets.only(
              bottom: keyboard > 0
                  ? keyboard + 16
                  : compact
                  ? 92
                  : 32,
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FadeTransition(
                opacity: _opacity,
                child: Semantics(
                  liveRegion: true,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 408),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: EcjtuColors.surfaceFor(context),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: EcjtuColors.borderFor(context),
                        width: .6,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x18000000),
                          blurRadius: 18,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      widget.message,
                      textAlign: TextAlign.center,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: EcjtuColors.textFor(context),
                        fontWeight: FontWeight.w500,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
