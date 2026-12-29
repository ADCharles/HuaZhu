import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// The EditableText reveal contract for editors hosted by UIKit.
class EcjtuIosInputReveal extends StatefulWidget {
  const EcjtuIosInputReveal({
    super.key,
    required this.active,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.caret,
    this.caretTarget,
    this.editing,
    this.revealOnEdit,
  });

  final bool active;
  final bool Function()? revealOnEdit;
  final Widget child;
  final EdgeInsets padding;
  // UIKit reports a normalized caret rectangle in its platform-view bounds.
  final ValueListenable<Rect?>? caret;
  final Listenable? editing;
  final GlobalKey? caretTarget;

  @override
  State<EcjtuIosInputReveal> createState() => _EcjtuIosInputRevealState();
}

class _EcjtuIosInputRevealState extends State<EcjtuIosInputReveal>
    with WidgetsBindingObserver {
  final _target = GlobalKey();
  bool _scheduled = false;
  bool _animate = false;
  double _lastInset = 0;
  Size? _lastViewport;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.editing?.addListener(_editingChanged);
    if (widget.active) _schedule(animate: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inset = View.of(context).viewInsets.bottom;
    final viewport = MediaQuery.sizeOf(context);
    if (widget.active &&
        (inset > _lastInset ||
            (_lastViewport != viewport && inset >= _lastInset))) {
      _schedule();
    }
    _lastInset = inset;
    _lastViewport = viewport;
  }

  @override
  void didUpdateWidget(EcjtuIosInputReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editing != widget.editing) {
      oldWidget.editing?.removeListener(_editingChanged);
      widget.editing?.addListener(_editingChanged);
    }
    if (widget.active && !oldWidget.active) _schedule(animate: true);
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final inset = View.of(context).viewInsets.bottom;
    // Like EditableText, follow the keyboard's frames without starting a new
    // animation each frame. Closing the keyboard must not pull content around.
    if (widget.active && inset > _lastInset) _schedule();
    _lastInset = inset;
  }

  void _editingChanged() {
    if (widget.active && (widget.revealOnEdit?.call() ?? true)) {
      _schedule(animate: true);
    }
  }

  void _schedule({bool animate = false}) {
    if (_scheduled) {
      _animate = _animate && animate;
      return;
    }
    _scheduled = true;
    _animate = animate;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || !widget.active || !TickerMode.valuesOf(context).enabled) {
        return;
      }
      // A scroll changes the native caret's coordinates without editing text.
      // Reveal actual input/keyboard changes only, and let a user drag finish.
      final position = Scrollable.maybeOf(context)?.position;
      if (position != null &&
          position.userScrollDirection != ScrollDirection.idle) {
        return;
      }
      final box = _target.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize || !box.attached) return;
      var rect = Offset.zero & box.size;
      final viewport = RenderAbstractViewport.maybeOf(box);
      final caret = widget.caret?.value;
      final editor = widget.caretTarget?.currentContext?.findRenderObject();
      // A tall multiline editor cannot fit as a whole; reveal its selection.
      // Single-line inputs retain the complete decoration and touch target.
      if (viewport != null &&
          box.size.height + widget.padding.vertical >
              viewport.paintBounds.height &&
          caret != null &&
          editor is RenderBox &&
          editor.hasSize) {
        final local = Rect.fromLTWH(
          caret.left * editor.size.width,
          caret.top * editor.size.height,
          caret.width * editor.size.width,
          caret.height * editor.size.height,
        );
        rect = MatrixUtils.transformRect(editor.getTransformTo(box), local);
      }
      // The framework checks both viewport edges and makes the smallest
      // movement needed. Already visible controls do not move to an alignment.
      box.showOnScreen(
        rect: widget.padding.inflateRect(rect),
        duration: _animate ? const Duration(milliseconds: 100) : Duration.zero,
        curve: Curves.fastOutSlowIn,
      );
    }, debugLabel: 'UIKit editor reveal');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.editing?.removeListener(_editingChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: _target, child: widget.child);
}
