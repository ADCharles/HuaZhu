import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart'
    show InkWell, Theme, Tooltip, TooltipTriggerMode;

import '../../theme/ecjtu_glass.dart';
import '../../widgets/mobile_chrome_button.dart';
import '../../widgets/mobile_glass_search.dart';
import '../../widgets/mobile_sheet_header.dart';

class PreviewMousePan extends StatefulWidget {
  const PreviewMousePan({
    super.key,
    required this.horizontal,
    required this.vertical,
    required this.child,
  });

  final ScrollController horizontal, vertical;
  final Widget child;

  @override
  State<PreviewMousePan> createState() => _PreviewMousePanState();
}

class _PreviewMousePanState extends State<PreviewMousePan> {
  bool _dragging = false;

  void _drag(bool active) {
    if (_dragging != active) setState(() => _dragging = active);
  }

  void _move(ScrollController controller, double delta) {
    if (delta == 0 || !controller.hasClients) return;
    final position = controller.position;
    if (position.hasContentDimensions) position.pointerScroll(-delta);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: _dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
    child: GestureDetector(
      supportedDevices: const {PointerDeviceKind.mouse},
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      dragStartBehavior: DragStartBehavior.down,
      onPanStart: (_) => _drag(true),
      onPanUpdate: (details) {
        _move(widget.horizontal, details.delta.dx);
        _move(widget.vertical, details.delta.dy);
      },
      onPanEnd: (_) => _drag(false),
      onPanCancel: () => _drag(false),
      child: widget.child,
    ),
  );
}

class PreviewActionGroup extends StatelessWidget {
  const PreviewActionGroup({
    super.key,
    required this.width,
    required this.child,
    this.overPaper = false,
  });
  final bool overPaper;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: 44,
    child: Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        IgnorePointer(
          child: MobileActionSurface(
            width: width,
            settings: overPaper
                ? MobileChromeButton.overText(context).copyWith(
                    glassColor: EcjtuGlass.of(context).dark
                        ? const Color(0xCA1C1C1E)
                        : const Color(0xD9FFFFFF),
                  )
                : null,
            child: const SizedBox.expand(),
          ),
        ),
        child,
      ],
    ),
  );
}

class PreviewTableBar extends StatelessWidget {
  const PreviewTableBar({
    super.key,
    required this.active,
    required this.onSearch,
    required this.field,
    required this.zoom,
    required this.results,
  });

  final bool active;
  final VoidCallback onSearch;
  final Widget field, zoom, results;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final duration = Duration(milliseconds: reduced ? 0 : 260);
    return TextFieldTapRegion(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final maxWidth = bounds.maxWidth.clamp(260.0, 560.0);
          final actions = maxWidth < 330 ? 192.0 : 204.0;
          final editor = maxWidth - actions - 8;
          final bar = TweenAnimationBuilder<double>(
            tween: Tween(end: active ? 1 : 0),
            duration: duration,
            curve: MobileSheetHeader.searchCurve,
            builder: (context, t, child) {
              final width = 44 + (editor - 44) * t;
              final reveal = const Interval(
                .45,
                1,
                curve: Curves.easeOut,
              ).transform(t);
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: width,
                    height: 44,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        if (t < 1)
                          IgnorePointer(
                            ignoring: active,
                            child: Opacity(
                              opacity: 1 - reveal,
                              child: PreviewActionGroup(
                                width: width,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Opacity(
                                    opacity:
                                        1 -
                                        const Interval(.14, .45).transform(t),
                                    child: PreviewAction(
                                      '查找',
                                      CupertinoIcons.search,
                                      onSearch,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (t > 0)
                          OverflowBox(
                            minWidth: editor,
                            maxWidth: editor,
                            child: Transform.scale(
                              scaleX: width / editor,
                              child: Opacity(
                                opacity: reveal,
                                child: MobileSearchSlot(
                                  active: active && t == 1,
                                  holdFocus: !active,
                                  child: field,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PreviewActionGroup(
                    width: 146 + (actions - 146) * t,
                    child: AnimatedSwitcher(
                      duration: duration,
                      transitionBuilder: MobileSheetHeader.symbol,
                      layoutBuilder: (current, previous) => Stack(
                        clipBehavior: Clip.none,
                        fit: StackFit.expand,
                        children: [
                          for (final old in previous)
                            ExcludeSemantics(child: IgnorePointer(child: old)),
                          ?current,
                        ],
                      ),
                      child: KeyedSubtree(
                        key: ValueKey(active),
                        child: active ? results : zoom,
                      ),
                    ),
                  ),
                ],
              );
            },
          );
          return bounds.maxWidth >= maxWidth
              ? bar
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(width: maxWidth, child: bar),
                );
        },
      ),
    );
  }
}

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
    final symbol = icon != null
        ? Icon(icon, size: icon == CupertinoIcons.search ? 23 : 19, color: ink)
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
          );
    return Tooltip(
      message: label,
      triggerMode: colors.mobile
          ? TooltipTriggerMode.manual
          : TooltipTriggerMode.longPress,
      child: SizedBox(
        height: 44,
        width: icon == null ? null : 44,
        child: colors.mobile
            ? Semantics(
                button: true,
                enabled: onTap != null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: onTap == null
                      ? Center(child: symbol)
                      : MobileChromeFeedback(child: Center(child: symbol)),
                ),
              )
            : InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onTap,
                child: Center(child: symbol),
              ),
      ),
    );
  }
}
