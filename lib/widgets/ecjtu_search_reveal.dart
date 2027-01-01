import 'ios_glass.dart';
import '../platform/ios_platform.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'mobile_chrome_button.dart';
import 'mobile_glass_search.dart';
import '../theme/ecjtu_theme.dart';
import 'ecjtu_ios_search_navigation.dart';
import 'ecjtu_ios_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

/// Retains the editor at its final size, revealing its viewport immediately.
/// Keeping it mounted avoids creating a new UIKit editor on each search tap.
class EcjtuSearchReveal extends StatefulWidget {
  const EcjtuSearchReveal({
    super.key,
    required this.visible,
    required this.child,
    this.focusNode,
    this.inline = false,
    this.fadeOnClose = true,
    this.deferAndroidKeyboard = false,
    this.onCollapsed,
  });
  final bool visible;
  final Widget child;
  final FocusNode? focusNode;
  final bool inline;
  final bool fadeOnClose;
  final bool deferAndroidKeyboard;
  final VoidCallback? onCollapsed;
  @override
  State<EcjtuSearchReveal> createState() => _EcjtuSearchRevealState();
}

class _EcjtuSearchRevealState extends State<EcjtuSearchReveal>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  bool _pendingReveal = false;
  bool _holdKeyboard = false;
  double _keyboard = 0;

  void _keepEditorVisible() {
    if (!widget.visible ||
        defaultTargetPlatform != TargetPlatform.android ||
        _pendingReveal) {
      return;
    }
    _pendingReveal = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingReveal = false;
      if (!mounted || !widget.visible || !TickerMode.valuesOf(context).enabled) {
        return;
      }
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null || !focused.mounted) return;
      var inside = false;
      focused.visitAncestorElements((element) {
        inside = element == context;
        return !inside;
      });
      if (!inside) return;
      final scroll = Scrollable.maybeOf(context, axis: Axis.vertical);
      // Insets can change while the animated row is only partly expanded.
      final slot = focused
          .getElementForInheritedWidgetOfExactType<MobileSearchSlot>();
      final box = (slot ?? context).findRenderObject();
      if (scroll == null ||
          box is! RenderBox ||
          !box.hasSize ||
          box.size.height == 0 ||
          !scroll.position.hasContentDimensions) {
        return;
      }
      scroll.position.ensureVisible(
        box,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  void didChangeMetrics() {
    if (!mounted || !widget.visible) return;
    final bottom = View.of(context).viewInsets.bottom;
    if (bottom > _keyboard) _keepEditorVisible();
    _keyboard = bottom;
  }

  late bool _nativePainted = widget.visible;
  bool _nativeCollapsing = false;
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
    reverseDuration: const Duration(milliseconds: 180),
  );
  late final _curve = CurvedAnimation(
    parent: _motion,
    curve: Curves.easeOutCubic,
    // Reversing easeIn matches UIKit's forward curveEaseOut fade.
    reverseCurve: Curves.easeIn,
  );
  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.android) {
      WidgetsBinding.instance.addObserver(this);
    }
    _motion;
    _curve;
    _motion.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (_holdKeyboard) {
          _focusAfterLayout();
        } else {
          _keepEditorVisible();
        }
      }
      if (status == AnimationStatus.dismissed && !widget.visible) {
        if (_holdKeyboard) widget.focusNode?.unfocus();
        widget.onCollapsed?.call();
      }
    });
    // A restored search is already expanded. Only a new user opening focuses it.
    if (widget.visible) _motion.value = 1;
  }

  void _show() {
    _keyboard = 0;
    _nativeCollapsing = false;
    if (EcjtuIosSearchNavigation.supported) {
      _motion.value = 1;
    } else {
      _motion.forward();
      if (!_holdKeyboard) _focusAfterLayout();
    }
  }

  void _focusAfterLayout() {
    if (widget.focusNode == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.visible || EcjtuIosSearchNavigation.supported) {
        return;
      }
      final focus = widget.focusNode;
      if (focus == null || !focus.canRequestFocus) return;
      if (_holdKeyboard &&
          (!_motion.isCompleted ||
              !TickerMode.valuesOf(context).enabled ||
              ModalRoute.isCurrentOf(context) == false)) {
        return;
      }
      if (!focus.hasFocus) focus.requestFocus();
      // Focus is applied in a microtask. The IME may already be on screen.
      if (_holdKeyboard) _keepEditorVisible();
    });
  }

  @override
  void didUpdateWidget(EcjtuSearchReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible == widget.visible) return;
    _holdKeyboard = widget.deferAndroidKeyboard &&
        defaultTargetPlatform == TargetPlatform.android &&
        EcjtuMetrics.phoneLayout(context) &&
        !MediaQuery.disableAnimationsOf(context);
    if (widget.visible) {
      _nativePainted = true;
      _show();
    } else {
      if (!_holdKeyboard) {
        widget.focusNode?.unfocus(disposition: UnfocusDisposition.scope);
      }
      // UIKit reports the start of its actual dismissal independently of
      // the user's cancel request, including on an interactive reversal.
      if (!EcjtuIosSearchNavigation.supported) _motion.reverse();
    }
  }

  void _startNativeCollapse() {
    // The native dismissal notification arrives before the parent's inactive
    // value has rebuilt this widget. Start in the same frame as UIKit's fade.
    if (mounted && _nativePainted) {
      if (_nativeCollapsing) return;
      _nativeCollapsing = true;
      _motion.reverse();
    }
  }

  void _finishNativeDismiss() {
    if (!mounted || widget.visible || !_nativePainted) return;
    // Compatibility with a dismissal that did not need a UIKit transition.
    _startNativeCollapse();
    setState(() => _nativePainted = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _curve.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (EcjtuIosSearchNavigation.supported) {
      return NotificationListener<EcjtuSearchDismissing>(
        onNotification: (_) {
          _startNativeCollapse();
          return false;
        },
        child: NotificationListener<EcjtuSearchDismissed>(
          onNotification: (_) {
            _finishNativeDismiss();
            return false;
          },
          child: TickerMode(
            enabled: _nativePainted,
            child: ExcludeSemantics(
              excluding: !widget.visible,
              child: ExcludeFocus(
                excluding: !widget.visible,
                child: IgnorePointer(
                  ignoring: !widget.visible,
                  child: AnimatedBuilder(
                    animation: _curve,
                    child: Opacity(
                      opacity: _nativePainted ? 1 : 0,
                      child: widget.child,
                    ),
                    builder: (context, child) => Align(
                      alignment: Alignment.topLeft,
                      heightFactor: widget.inline
                          ? 1
                          : reduced
                          ? (widget.visible ? 1 : 0)
                          : _curve.value,
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final mobile = EcjtuMetrics.phoneLayout(context);
    if (mobile) {
      final progress = reduced
          ? (widget.visible ? kAlwaysCompleteAnimation : kAlwaysDismissedAnimation)
          : _curve;
      final editor = MobileSearchTransition(
        animation: progress,
        visible: widget.visible,
        holdKeyboard: _holdKeyboard,
        child: widget.child,
      );
      if (widget.inline) {
        return FadeTransition(opacity: progress, child: editor);
      }
      return AnimatedBuilder(
        animation: progress,
        builder: (_, child) => MobileSearchSlot.reveal(progress.value, child!),
        child: editor,
      );
    }
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        final heightFactor = widget.inline
            ? 1.0
            : reduced
            ? (widget.visible ? 1.0 : 0.0)
            : _curve.value;
        return ClipRect(
          clipBehavior: heightFactor < 1 ? Clip.hardEdge : Clip.none,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: heightFactor,
            child: child,
          ),
        );
      },
      child: ExcludeSemantics(
        excluding: !widget.visible,
        child: ExcludeFocus(
          excluding: !widget.visible,
          child: IgnorePointer(
            ignoring: !widget.visible,
            child: FadeTransition(
              opacity: reduced
                  ? AlwaysStoppedAnimation(widget.visible ? 1 : 0)
                  : !widget.fadeOnClose && !widget.visible
                  ? AlwaysStoppedAnimation(widget.inline ? 0 : 1)
                  : _curve,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchActionLayout extends InheritedWidget {
  const _SearchActionLayout({
    required this.inline,
    this.closing = false,
    required super.child,
  });
  final bool inline, closing;
  static bool closingOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_SearchActionLayout>()
          ?.closing ??
      false;
  @override
  bool updateShouldNotify(_SearchActionLayout oldWidget) =>
      inline != oldWidget.inline || closing != oldWidget.closing;
}

/// A single glyph turns through the centre of the existing button.
class EcjtuSearchSymbol extends StatelessWidget {
  const EcjtuSearchSymbol({
    super.key,
    required this.active,
    this.size = 20,
    this.color,
    this.semanticLabel,
  }) : _launcher = false;

  /// Opens a separate route whose close action lives on the route itself.
  const EcjtuSearchSymbol.launcher({super.key, this.size, this.color})
    : active = false,
      _launcher = true,
      semanticLabel = null;

  final bool active;
  final bool _launcher;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? MobileChromeButton.ink(context);
    Widget glyph(bool close) => Icon(
      close ? CupertinoIcons.xmark : CupertinoIcons.search,
      size: size,
      color: ink,
      semanticLabel: semanticLabel,
    );

    if (_launcher) return glyph(false);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        duration: reduced ? Duration.zero : const Duration(milliseconds: 200),
        curve: Curves.easeInOutCubic,
        tween: Tween<double>(end: active ? 1 : 0),
        builder: (_, value, _) {
          final pulse = 4.0 * value * (1 - value);
          return Transform.rotate(
            angle: .18 * pulse,
            child: Transform.scale(
              scale: 1 - .2 * pulse,
              child: glyph(value >= .5),
            ),
          );
        },
      ),
    );
  }
}

/// One entrance, one close action. UIKit owns the button on the system path.
class EcjtuSearchAction extends StatelessWidget {
  const EcjtuSearchAction({
    super.key,
    required this.active,
    required this.label,
    required this.onPressed,
    this.hideWhenActive = false,
    this.retainWhenActive = false,
    this.locked = false,
    this.enabled = true,
  });
  final bool active, hideWhenActive, retainWhenActive, locked, enabled;
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final system = EcjtuIosSearchNavigation.supported;
    final closing = locked || _SearchActionLayout.closingOf(context);
    final tooltip = (active || closing) && (!system || retainWhenActive)
        ? '关闭搜索' : label;
    final fallback = Icon(
      active || closing ? Icons.close_rounded : Icons.search_rounded,
      size: 20,
    );
    if (EcjtuMetrics.phoneLayout(context) && !system) {
      return SizedBox.square(
        dimension: 36,
        child: IconButton(
          padding: EdgeInsets.zero,
          onPressed: enabled && !closing ? onPressed : null,
          tooltip: tooltip,
          icon: EcjtuSearchSymbol(active: active),
        ),
      );
    }
    if (system && retainWhenActive && IosPlatform.usesSystemGlass) {
      return Tooltip(
        message: tooltip,
        child: IosGlassToolbar(
          plain: true,
          color: Theme.of(context).colorScheme.onSurface,
          actions: [
            (active || closing ? 'xmark' : 'magnifyingglass', tooltip,
             enabled && !closing ? onPressed : null),
          ],
        ),
      );
    }
    if (system) {
      return SizedBox.square(
        dimension: 34,
        child: IgnorePointer(
          ignoring: (active && !retainWhenActive) || closing,
          child: AnimatedOpacity(
            opacity: active && !retainWhenActive ? 0 : 1,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            child: TickerMode(
              enabled: !active || retainWhenActive,
              child: Tooltip(
                message: tooltip,
                child: EcjtuIosIconButton(
                  symbol: 'magnifyingglass',
                  symbolSize: 14,
                  systemAction: true,
                  label: tooltip,
                  color: Theme.of(context).colorScheme.onSurface,
                  onPressed: enabled
                      ? () {
                          if ((!active || retainWhenActive) && !closing) {
                            onPressed();
                          }
                        }
                      : null,
                  size: 34,
                  glass: false,
                  fallback: fallback,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return IconButton(
      tooltip: tooltip,
      icon: fallback,
      onPressed: enabled ? onPressed : null,
    );
  }
}

/// The actions keep their own row and never become search-controller items.
class EcjtuSearchLayout extends StatefulWidget {
  const EcjtuSearchLayout({
    super.key,
    required this.heading,
    required this.field,
    required this.visible,
    this.focusNode,
    this.headingWidth = 240,
    this.query,
    this.onQueryChanged,
    this.onSubmitted,
    this.onActiveChanged,
    this.placeholder = '搜索',
  });
  final String? query;
  final String placeholder;
  final ValueChanged<String>? onQueryChanged;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<bool>? onActiveChanged;
  final double headingWidth;
  final Widget heading, field;
  final bool visible;
  final FocusNode? focusNode;
  @override
  State<EcjtuSearchLayout> createState() => _EcjtuSearchLayoutState();
}

class _EcjtuSearchLayoutState extends State<EcjtuSearchLayout> {
  bool _closing = false;
  @override
  void didUpdateWidget(EcjtuSearchLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible &&
        !widget.visible &&
        EcjtuIosSearchNavigation.supported)
      _closing = true;
    if (widget.visible) _closing = false;
  }

  @override
  Widget build(BuildContext context) {
    final headingWidth = widget.headingWidth, visible = widget.visible;
    final onQueryChanged = widget.onQueryChanged,
        onActiveChanged = widget.onActiveChanged;
    final placeholder = widget.placeholder, query = widget.query;
    final onSubmitted = widget.onSubmitted, focusNode = widget.focusNode;
    final heading = widget.heading, field = widget.field;
    return NotificationListener<EcjtuSearchDismissed>(
      onNotification: (_) {
        if (_closing) setState(() => _closing = false);
        return false;
      },
      child: LayoutBuilder(
        builder: (context, bounds) {
          final inline = !EcjtuMetrics.phoneLayout(context) && bounds.maxWidth >= headingWidth + 220;
          final editor =
              EcjtuIosSearchNavigation.supported && onQueryChanged != null
              ? EcjtuIosSearchNavigation(
                  title: placeholder,
                  query: query ?? '',
                  expanded: true,
                  active: visible,
                  onQueryChanged: onQueryChanged,
                  onActiveChanged: onActiveChanged ?? (_) {},
                  onSubmitted: onSubmitted,
                )
              : field;
          if (inline)
            return Row(
              children: [
                SizedBox(
                  width: headingWidth,
                  child: _SearchActionLayout(
                    inline: true,
                    closing: _closing,
                    child: heading,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: EcjtuSearchReveal(
                    visible: visible,
                    inline: true,
                    focusNode: focusNode,
                    child: editor,
                  ),
                ),
              ],
            );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SearchActionLayout(
                inline: false,
                closing: _closing,
                child: heading,
              ),
              EcjtuSearchReveal(
                visible: visible,
                focusNode: focusNode,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: editor,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
