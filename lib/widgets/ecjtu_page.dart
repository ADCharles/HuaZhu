import 'package:liquid_glass_widgets/kyant_backdrop.dart' show LocalBackdropScope;
import 'mobile_chrome_button.dart';
import 'ecjtu_mobile_shell.dart' show EcjtuMobileHeader;
import 'ecjtu_ink_center.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:huazhu/widgets/ecjtu_scrollbar.dart';
import 'package:flutter/services.dart';
import '../theme/ecjtu_control_palette.dart';
import '../theme/ecjtu_glass.dart';

import '../theme/ecjtu_theme.dart';
import 'ecjtu_icon.dart';
import 'ecjtu_desktop_navigation_scope.dart';
import 'ecjtu_mobile_insets.dart';
import 'ecjtu_back_gesture.dart';
import 'ecjtu_navigation_motion.dart' show EcjtuLocalChromeMotion;

export 'ecjtu_dialog.dart';

class EcjtuPageScrollScope extends Notification {
  const EcjtuPageScrollScope(this.details);
  final bool details;
}

class EcjtuPageScrollAnchor extends Notification {
  const EcjtuPageScrollAnchor(
    this.active, {
    this.contentEndKey,
    this.preserveViewportOnly = false,
  });
  final bool active;
  final GlobalKey? contentEndKey;
  final bool preserveViewportOnly;
}

class _EcjtuAnchoredScrollPhysics extends ClampingScrollPhysics {
  const _EcjtuAnchoredScrollPhysics(this.maxOffset, {super.parent});

  final double Function() maxOffset;

  @override
  bool get allowImplicitScrolling => false;

  @override
  _EcjtuAnchoredScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _EcjtuAnchoredScrollPhysics(maxOffset, parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    final limit = maxOffset();
    if (value > position.pixels && value > limit) {
      return value - math.max(limit, position.pixels);
    }
    return super.applyBoundaryConditions(position, value);
  }
}

class _DesktopPageScrollBoundary extends StatefulWidget {
  const _DesktopPageScrollBoundary({
    required this.controller,
    required this.child,
  });

  final ScrollController controller;
  final Widget child;

  @override
  State<_DesktopPageScrollBoundary> createState() =>
      _DesktopPageScrollBoundaryState();
}

class _DesktopPageScrollBoundaryState
    extends State<_DesktopPageScrollBoundary> {
  static const _wheelPairInterval = Duration(milliseconds: 28);

  ({ScrollPosition position, int device, double offset, double delta})?
  _edgeWheel;
  Timer? _pendingWheel;
  double _pendingDelta = 0;

  double _verticalDelta(PointerScrollEvent event) {
    final behavior = ScrollConfiguration.of(context);
    final axesFlipped =
        event.kind == PointerDeviceKind.mouse &&
        HardwareKeyboard.instance.logicalKeysPressed.any(
          behavior.pointerAxisModifiers.contains,
        );
    return axesFlipped ? event.scrollDelta.dx : event.scrollDelta.dy;
  }

  void _resetWheel() {
    _edgeWheel = null;
    _pendingWheel?.cancel();
    _pendingWheel = null;
    _pendingDelta = 0;
  }

  void _onBoundarySignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !widget.controller.hasClients) return;
    final position = widget.controller.position;
    final delta = _verticalDelta(event);
    final offset = position.pixels;
    final pushesPastEdge =
        (delta < 0 && offset <= position.minScrollExtent) ||
        (delta > 0 && offset >= position.maxScrollExtent);
    final isWindowsWheel =
        defaultTargetPlatform == TargetPlatform.windows &&
        event.kind == PointerDeviceKind.mouse &&
        position.minScrollExtent != position.maxScrollExtent;
    if (!pushesPastEdge && isWindowsWheel && delta != 0) {
      final edge = delta < 0
          ? position.minScrollExtent
          : position.maxScrollExtent;
      if ((offset + delta - edge) * delta >= 0) {
        _edgeWheel = (
          position: position,
          device: event.device,
          offset: edge,
          delta: delta,
        );
      }
    }
    if (!pushesPastEdge) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (resolved) {
      resolved.respond(allowPlatformDefault: false);
      if (!isWindowsWheel) return;
      final remaining = _edgeWheel?.device == event.device
          ? _pendingDelta + delta
          : delta;
      _resetWheel();
      if (remaining * delta < 0) {
        position.pointerScroll(remaining);
      } else {
        _edgeWheel = (
          position: position,
          device: event.device,
          offset: offset,
          delta: delta,
        );
      }
    });
  }

  void _onEdgeDeparture(PointerSignalEvent event) {
    final edge = _edgeWheel;
    if (edge == null ||
        event is! PointerScrollEvent ||
        event.kind != PointerDeviceKind.mouse ||
        event.device != edge.device) {
      return;
    }
    final delta = _verticalDelta(event);
    final position = edge.position;
    if (!widget.controller.positions.contains(position) ||
        position.pixels != edge.offset ||
        !position.physics.shouldAcceptUserOffset(position)) {
      _resetWheel();
      return;
    }
    if (delta * edge.delta >= 0) return;
    // Windows can deliver one inverse detent and its correction even after
    // a pause at the edge. Only the gap between that pair is significant.
    GestureBinding.instance.pointerSignalResolver.register(event, (resolved) {
      resolved.respond(allowPlatformDefault: false);
      if (_pendingWheel != null) {
        final movement = _pendingDelta + delta;
        _resetWheel();
        position.pointerScroll(movement);
        return;
      }
      _pendingDelta = delta;
      _pendingWheel = Timer(_wheelPairInterval, () {
        _resetWheel();
        if (widget.controller.positions.contains(position) &&
            position.pixels == edge.offset) {
          position.pointerScroll(delta);
        }
      });
    });
  }

  @override
  void dispose() {
    _resetWheel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewport = NotificationListener<ScrollMetricsNotification>(
      onNotification: (event) {
        if (event.depth == 0) _resetWheel();
        return false;
      },
      child: Listener(
        onPointerSignal: _onBoundarySignal,
        child: widget.child,
      ),
    );
    if (defaultTargetPlatform != TargetPlatform.windows) return viewport;
    return MouseRegion(
      opaque: false,
      onExit: (_) => _resetWheel(),
      child: Listener(
        onPointerDown: (_) => _resetWheel(),
        child: Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: [
            viewport,
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerSignal: _onEdgeDeparture,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EcjtuPageColumn extends StatefulWidget {
  const EcjtuPageColumn({
    super.key,
    required this.child,
    this.contentFrameMaxWidth,
    this.controller,
    this.bottomPadding,
    this.topPadding,
    this.isolateScrollPainting = false,
  }) : _sections = null;

  EcjtuPageColumn.sections({
    super.key,
    required List<Widget> children,
    this.contentFrameMaxWidth,
  }) : _sections = children,
       child = Column(
         crossAxisAlignment: CrossAxisAlignment.start,
         children: children,
       ),
       controller = null,
       bottomPadding = null,
       topPadding = null,
       isolateScrollPainting = false;

  final List<Widget>? _sections;
  final Widget child;
  final double? contentFrameMaxWidth;
  final double? bottomPadding,topPadding;
  final ScrollController? controller;
  final bool isolateScrollPainting;

  @override
  State<EcjtuPageColumn> createState() => _EcjtuPageColumnState();
}

class _EcjtuPageColumnState extends State<EcjtuPageColumn> {
  late final _main = widget.controller ?? ScrollController();
  final _contentKey = GlobalKey();
  final _viewportKey = GlobalKey();
  double _mainOffset = 0;
  double? _anchorOffset;
  double? _searchHeight;
  double _naturalMaxOffset = 0;
  GlobalKey? _contentEndKey;

  @override
  void dispose() {
    if (widget.controller == null) _main.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sections = widget._sections;
    if (sections != null && EcjtuMetrics.phoneLayout(context)) {
      return EcjtuPageSlivers(
        controller: _main,
        contentFrameMaxWidth: widget.contentFrameMaxWidth ?? double.infinity,
        scrollCacheExtent: const ScrollCacheExtent.viewport(.5),
        slivers: [
          SliverList.list(
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: false,
            addSemanticIndexes: false,
            // Visited sections own editors and horizontal scroll positions.
            children: [
              for (final section in sections)
                KeepAlive(
                  keepAlive: true,
                  child: RepaintBoundary(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: section,
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    }
    return NotificationListener<EcjtuPageScrollAnchor>(
      onNotification: (event) {
        if (event.active &&
            _anchorOffset != null &&
            _contentEndKey == event.contentEndKey) {
          return true;
        }
        setState(() {
          if (event.active) {
            _anchorOffset = _main.hasClients ? _main.offset : 0;
            _searchHeight ??= _main.hasClients
                ? (event.preserveViewportOnly
                          ? _main.offset
                          : _main.position.maxScrollExtent) +
                      _main.position.viewportDimension
                : 0;
            _contentEndKey = event.contentEndKey;
          } else {
            _anchorOffset = null;
            _searchHeight = null;
            _contentEndKey = null;
          }
        });
        return true;
      },
      child: NotificationListener<EcjtuPageScrollScope>(
        onNotification: (event) {
          if (_main.hasClients) {
            if (event.details) {
              _mainOffset = _main.offset;
              _main.jumpTo(0);
            } else {
              _main.jumpTo(_mainOffset);
            }
          }
          return true;
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final metrics = EcjtuMetrics.columnForContext(
              context,
              Size(constraints.maxWidth, constraints.maxHeight),
            );
            final bottomPadding =
                (widget.bottomPadding ?? metrics.bottomPadding) +
                EcjtuMobileInsets.bottomOf(context);
            final rightPadding =
                metrics.horizontalPadding +
                (constraints.maxWidth >= 1000 ? 8 : 0);
            // Keep the document's display list inside the scrolling viewport.
            // The viewport can then change its offset without repainting every
            // row. The viewport clip and edge effects still follow the scroll.
            final measuredChild = switch (defaultTargetPlatform) {
              TargetPlatform.android || TargetPlatform.iOS =>
                RepaintBoundary(key: _contentKey, child: widget.child),
              _ => KeyedSubtree(key: _contentKey, child: widget.child),
            };
            final content = widget.contentFrameMaxWidth == null
                ? measuredChild
                : Align(
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      width: math.min(
                        widget.contentFrameMaxWidth!,
                        math.max(
                          0,
                          constraints.maxWidth -
                              metrics.horizontalPadding -
                              rightPadding,
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: measuredChild,
                      ),
                    ),
                  );
            if (_anchorOffset != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || _anchorOffset == null) return;
                final height = _contentKey.currentContext?.size?.height;
                if (height == null) return;
                var naturalMax = math.max(
                  0.0,
                  height +
                      (widget.topPadding ?? metrics.topPadding) +
                      bottomPadding -
                      constraints.maxHeight,
                );
                final endBox = _contentEndKey?.currentContext
                    ?.findRenderObject();
                final viewportBox = _viewportKey.currentContext
                    ?.findRenderObject();
                if (endBox is RenderBox &&
                    endBox.hasSize &&
                    viewportBox is RenderBox &&
                    viewportBox.hasSize &&
                    _main.hasClients) {
                  final endBottom = endBox
                      .localToGlobal(Offset(0, endBox.size.height))
                      .dy;
                  final viewportBottom = viewportBox
                      .localToGlobal(Offset(0, viewportBox.size.height))
                      .dy;
                  naturalMax = math.max(
                    0.0,
                    _main.offset + endBottom - viewportBottom + bottomPadding,
                  );
                }
                _naturalMaxOffset = naturalMax;
              });
            }
            final scrollView = SingleChildScrollView(
              key: _viewportKey,
              controller: _main,
              physics: _anchorOffset != null
                  ? _EcjtuAnchoredScrollPhysics(
                      () => math.max(_anchorOffset!, _naturalMaxOffset),
                    )
                  : (EcjtuMetrics.phoneLayout(context)
                        ? null
                        : const ClampingScrollPhysics()),
              padding: EdgeInsets.fromLTRB(
                metrics.horizontalPadding,
                (widget.topPadding ?? metrics.topPadding),
                rightPadding,
                bottomPadding,
              ),
              child: _searchHeight == null
                  ? content
                  : ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: math.max(
                          0,
                          _searchHeight! - (widget.topPadding ?? metrics.topPadding) - bottomPadding,
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: content,
                      ),
                    ),
            );
            final viewport = widget.isolateScrollPainting
                ? ScrollConfiguration(
                    behavior: ScrollConfiguration.of(
                      context,
                    ).copyWith(overscroll: false),
                    child: RepaintBoundary(child: scrollView),
                  )
                : scrollView;
            if (EcjtuMetrics.phoneLayout(context)) return viewport;
            return _DesktopPageScrollBoundary(
              controller: _main,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(
                  context,
                ).copyWith(scrollbars: false, overscroll: false),
                child: ScrollbarTheme(
                  data: ScrollbarTheme.of(
                    context,
                  ).copyWith(crossAxisMargin: 3, mainAxisMargin: 12),
                  child: EcjtuScrollbar(
                    controller: _main,
                    thumbVisibility: true,
                    radius: const Radius.circular(8),
                    thickness: 6,
                    interactive: true,
                    notificationPredicate: (notification) =>
                        notification is! OverscrollNotification &&
                        defaultScrollNotificationPredicate(notification),
                    child: viewport,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The same page frame with lazily laid out document/list sections.
class EcjtuPageSlivers extends StatelessWidget {
  const EcjtuPageSlivers({
    super.key,
    required this.slivers,
    required this.controller,
    this.scrollCacheExtent,
    this.contentFrameMaxWidth = double.infinity,
  });

  final List<Widget> slivers;
  final ScrollCacheExtent? scrollCacheExtent;
  final ScrollController controller;
  final double contentFrameMaxWidth;

  @override
  Widget build(BuildContext context) {
    final content = SliverMainAxisGroup(slivers: slivers);
    EdgeInsets? lastPadding;
    CustomScrollView? mobileViewport;
    return LayoutBuilder(builder: (context, constraints) {
      final metrics = EcjtuMetrics.columnForContext(
        context,
        Size(constraints.maxWidth, constraints.maxHeight),
      );
      final right =
          metrics.horizontalPadding + (constraints.maxWidth >= 1000 ? 8 : 0);
      final available = math.max(
        0.0,
        constraints.maxWidth - metrics.horizontalPadding - right,
      );
      final inset = math.max(0.0, available - contentFrameMaxWidth) / 2;
      final mobile = EcjtuMetrics.phoneLayout(context);
      final padding = EdgeInsets.fromLTRB(
        metrics.horizontalPadding + inset,
        metrics.topPadding,
        right + inset,
        metrics.bottomPadding + EcjtuMobileInsets.bottomOf(context),
      );
      // IME insets change the viewport height on every tick. The viewport
      // relayouts in place without rebuilding its delegates for identical insets.
      if (mobile && lastPadding == padding && mobileViewport != null) {
        return mobileViewport!;
      }
      final scrollView = CustomScrollView(
        controller: controller,
        scrollCacheExtent: scrollCacheExtent,
        physics: mobile ? null : const ClampingScrollPhysics(),
        slivers: [SliverPadding(padding: padding, sliver: content)],
      );
      if (mobile) {
        lastPadding = padding;
        return mobileViewport = scrollView;
      }
      return _DesktopPageScrollBoundary(
        controller: controller,
        child: EcjtuScrollbar(
          controller: controller,
          interactive: true,
          thickness: 6,
          radius: const Radius.circular(8),
          child: scrollView,
        ),
      );
    });
  }
}

class EcjtuCard extends StatelessWidget {
  const EcjtuCard({
    super.key,
    required this.child,
    this.color,
    this.borderColor,
    this.padding = const EdgeInsets.all(EcjtuMetrics.cardPadding),
  });

  final Widget child;
  final Color? color;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;

  static BoxDecoration decorationOf(BuildContext context, {Color? color, Color? borderColor}) =>
      BoxDecoration(
        color:
            color ??
            EcjtuControlPalette.maybeOf(context)?.surface ??
            (EcjtuColors.surfaceFor(context)),
        borderRadius: BorderRadius.circular(CupertinoSheetRoute.hasParentSheet(context) ? 20 : EcjtuMetrics.cardRadius),
        border: CupertinoSheetRoute.hasParentSheet(context) ? null : Border.all(
          color:
              borderColor ??
              EcjtuControlPalette.maybeOf(context)?.border ??
              (EcjtuColors.borderFor(context)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: decorationOf(context, color: color, borderColor: borderColor),
      child: child,
    );
  }
}

class EcjtuEntryCard extends StatefulWidget {
  const EcjtuEntryCard({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    this.onPressed,
    this.fixedPreview = false,
    this.selected = false,
  });

  final String icon;
  final String title;
  final String detail;
  final VoidCallback? onPressed;
  final bool fixedPreview;
  final bool selected;

  @override
  State<EcjtuEntryCard> createState() => _EcjtuEntryCardState();
}

class _EcjtuEntryCardState extends State<EcjtuEntryCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final mobile =
        Theme.of(context).platform == TargetPlatform.android ||
        Theme.of(context).platform == TargetPlatform.iOS;
    final bodyFontSize = mobile
        ? 17.0
        : EcjtuMetrics.smartWorkBodyFontSizeFor(size);
    final colors = EcjtuGlass.of(context);
    final radius = mobile ? 18.0 : 7.0;
    final palette = EcjtuControlPalette.maybeOf(context);
    final captionFontSize = mobile ? 14.0 : EcjtuMetrics.fontCaptionFor(size);
    final iconColor =
        palette?.focus ??
        (dark ? const Color(0xFF77BCEB) : EcjtuColors.smartWorkIcon);
    final accentColor = _hovered
        ? (dark ? const Color(0xFF5085A3) : const Color(0xFF8DB7D0))
        : (dark ? const Color(0xFF61ADFF) : EcjtuColors.smartWorkIcon);
    final borderColor = mobile
        ? colors.contentBorder.withValues(alpha: .45)
        : palette?.border ??
              (_hovered
                  ? (dark ? const Color(0xFF5085A3) : const Color(0xFF8DB7D0))
                  : (EcjtuColors.borderFrom(
                      context,
                      dark ? const Color(0xFF31546B) : const Color(0xFFD5E4EF),
                    )));
    final content = Container(
      width: double.infinity,
      decoration: mobile && !dark
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              boxShadow: const [
                BoxShadow(color: Color(0x0D000000), blurRadius: 9, offset: Offset(0, 2)),
              ],
            )
          : null,
      constraints: widget.fixedPreview
          ? BoxConstraints.tightFor(
              height:
                  (mobile ? 68 : 64) *
                  MediaQuery.textScalerOf(context).scale(14) /
                  14,
            )
          : BoxConstraints(minHeight: mobile ? 68 : 64),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          alignment: Alignment.centerLeft,
          padding: EdgeInsets.symmetric(
            horizontal: mobile ? 16 : 17,
            vertical: widget.fixedPreview ? 8 : (mobile ? 16 : 15),
          ),
          decoration: BoxDecoration(
            color: widget.selected && EcjtuDirectorySelection.of(context)
                ? colors.selected
                : mobile
                ? (_hovered
                      ? colors.hover
                      : colors.card)
                : palette != null
                ? (_hovered ? palette.hover : palette.surface)
                : _hovered
                ? (EcjtuColors.surfaceFrom(
                    context,
                    dark ? const Color(0xFF172B42) : const Color(0xFFEEF7FC),
                  ))
                : (EcjtuColors.surfaceFrom(
                    context,
                    dark ? const Color(0xFF101D31) : const Color(0xFFF8FBFD),
                  )),
            border: mobile && !dark ? null : Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(radius),
          ),
          foregroundDecoration: !mobile && palette == null
              ? BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: mobile
                          ? colors.accent.withValues(alpha: .65)
                          : accentColor,
                      width: 3,
                    ),
                  ),
                )
              : null,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: mobile ? 36 : 38,
                height: 28,
                child: EcjtuIcon(
                  widget.icon,
                  size: mobile ? 28 : 22,
                  color: iconColor,
                ),
              ),
              SizedBox(width: mobile ? 16 : 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.title,
                      maxLines: widget.fixedPreview ? 1 : null,
                      overflow: widget.fixedPreview ? TextOverflow.clip : null,
                      style: TextStyle(
                        color:
                            palette?.foreground ??
                            (EcjtuColors.textFrom(
                              context,
                              dark
                                  ? const Color(0xFFE1EDFF)
                                  : EcjtuColors.smartWorkStrongText,
                            )),
                        fontSize: bodyFontSize,
                        fontWeight: palette != null
                            ? FontWeight.w600
                            : FontWeight.w700,
                        letterSpacing: 0,
                        height: 1.3,
                      ),
                    ),
                    if ((widget.fixedPreview || mobile || palette == null) &&
                        widget.detail.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        widget.detail,
                        maxLines: widget.fixedPreview ? 1 : null,
                        overflow: widget.fixedPreview
                            ? TextOverflow.clip
                            : null,
                        style: TextStyle(
                          color:
                              palette?.muted ??
                              (EcjtuColors.mutedFrom(
                                context,
                                dark
                                    ? EcjtuColors.darkTextSecondary
                                    : const Color(0xFF667B8E),
                              )),
                          fontSize: captionFontSize,
                          letterSpacing: 0,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final card = content;

    if (widget.onPressed == null) return card;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Semantics(
        container: true,
        excludeSemantics: true,
        button: true,
        label: widget.detail.isEmpty
            ? widget.title
            : '${widget.title}\n${widget.detail}',
        onTap: widget.onPressed,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(radius),
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            onTap: widget.onPressed,
            child: card,
          ),
        ),
      ),
    );
  }
}

class MobileBackSlot extends InheritedWidget {
  const MobileBackSlot({required this.targets, required super.child});
  final Map<Object, VoidCallback>? targets;

  static Map<Object, VoidCallback>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MobileBackSlot>()?.targets;

  @override
  bool updateShouldNotify(MobileBackSlot oldWidget) => targets != oldWidget.targets;
}

class _BackTarget extends StatefulWidget {
  const _BackTarget(this.action);
  final VoidCallback action;

  @override
  State<_BackTarget> createState() => _BackTargetState();
}

class _BackTargetState extends State<_BackTarget> {
  Map<Object, VoidCallback>? _targets;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _targets?.remove(this);
    _targets = MobileBackSlot.of(context);
    if (EcjtuNavigationActivity.of(context) && TickerMode.of(context)) {
      _targets?[this] = () => widget.action();
    }
  }

  @override
  void deactivate() {
    _targets?.remove(this);
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.square(dimension: 44);
}

class MobileDetailHeader extends StatelessWidget {
  const MobileDetailHeader({
    super.key, required this.title, required this.backLabel, required this.onBack,
    this.trailing, this.hideBack = false, this.close = false, this.foregroundColor,
  });
  final String title, backLabel;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool hideBack, close;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final ink = foregroundColor ?? EcjtuGlass.of(context).text;
    final visibility = EcjtuVisibleDirectoryScope.returnVisibilityOf(context);
    return LocalBackdropScope(child: SizedBox(
      height: EcjtuMetrics.pageHeaderHeightFor(context),
      child: NavigationToolbar(
        middleSpacing: 8,
        leading: hideBack || onBack == null ? const SizedBox(width: 44) :
          !close && MobileBackSlot.of(context) != null ? _BackTarget(onBack!) :
          IgnorePointer(ignoring: visibility < 1, child: Opacity(
            opacity: visibility,
            child: Center(widthFactor: 1, child: Tooltip(
              triggerMode: TooltipTriggerMode.manual,
              message: backLabel,
              child: MobileChromeButton(
                onTap: onBack!,
                icon: Icon(close ? CupertinoIcons.xmark : CupertinoIcons.chevron_left, size: 21, color: ink),
              ),
            )),
          )),
        middle: Transform.translate(
          offset: MobileBackSlot.of(context) == null
              ? Offset.zero
              : Offset(0, EcjtuMobileHeader.topGap + EcjtuMobileHeader.toolbarExtent / 2 -
                  EcjtuMetrics.columnForContext(context,
                  MediaQuery.sizeOf(context)).topPadding -
                  EcjtuMetrics.pageHeaderHeightFor(context) / 2),
          child: Opacity(
            opacity: MobileBackSlot.of(context) == null ? 1.0 :
                const Interval(.76, .97, curve: Curves.easeInOut)
                    .transform(EcjtuLocalChromeMotion.of(context)),
            child: EcjtuInkCenter(
              inkCenterEm: .3795,
              text: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 19, height: 1.2, fontWeight: FontWeight.w600, color: ink)),
            ),
          ),
        ),
        trailing: trailing ?? const SizedBox(width: 44),
      ),
    ));
  }
}

class EcjtuSectionTitle extends StatelessWidget {
  const EcjtuSectionTitle(
    this.title, {
    super.key,
    this.action,
    this.fontSize,
    this.lineHeight = 1.2,
    this.fallbackTitle,
  });

  final double? fontSize;
  final String title;
  final String? fallbackTitle;
  final Widget? action;
  final double lineHeight;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final mobile = EcjtuMetrics.phoneLayout(context);
    if (mobile && action is EcjtuBackAction) {
      final back = action as EcjtuBackAction;
      return MobileDetailHeader(
        title: title, backLabel: back.label, onBack: back.onPressed,
        hideBack: EcjtuVisibleDirectoryScope.hidesReturn(context, back.label),
      );
    }
    final fontSize = this.fontSize ?? (mobile
        ? EcjtuMetrics.mobileSectionTitleFor(context)
        : EcjtuMetrics.sectionTitleFor(size));
    final scaledFontSize = MediaQuery.textScalerOf(context).scale(fontSize);
    final titleStyle = Theme.of(context).textTheme.titleLarge?.copyWith(
      fontSize: fontSize,
      fontWeight: mobile ? FontWeight.w700 : FontWeight.w600,
      height: lineHeight,
    );
    const heightBehavior = TextHeightBehavior(
      applyHeightToFirstAscent: false,
      applyHeightToLastDescent: false,
    );
    var markerOffset = 0.0;
    if (mobile) {
      final painter = TextPainter(
        text: TextSpan(text: title, style: titleStyle),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        textHeightBehavior: heightBehavior,
        maxLines: 1,
      )..layout();
      markerOffset =
          painter.computeDistanceToActualBaseline(TextBaseline.alphabetic) -
          scaledFontSize * .3795 -
          painter.height / 2;
      painter.dispose();
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ...[
          Transform.translate(
            offset: Offset(0, markerOffset),
            child: Container(
              key: ValueKey('section-title-marker-$title'),
              width: 3,
              height: mobile ? scaledFontSize * .72 : 16,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          SizedBox(width: mobile ? scaledFontSize * .5 : 10),
        ],
        Expanded(
          child: LayoutBuilder(
            builder: (context, bounds) {
              var label = title;
              if (fallbackTitle != null) {
                final painter = TextPainter(
                  text: TextSpan(text: title, style: titleStyle),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout(maxWidth: bounds.maxWidth);
                if (painter.didExceedMaxLines) label = fallbackTitle!;
                painter.dispose();
              }
              return Text(
                label,
                softWrap: false,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
                textHeightBehavior: heightBehavior,
              );
            },
          ),
        ),
        ?action,
      ],
    );
  }
}

class EcjtuSubpageTitle extends StatelessWidget {
  const EcjtuSubpageTitle({
    super.key,
    required this.title,
    required this.backTitle,
    required this.onBack,
  });
  final String title;
  final String backTitle;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: EcjtuMetrics.pageHeaderHeightFor(context),
    child: EcjtuSectionTitle(
      title,
      lineHeight: 1.15,
      action:
          const {'返回工作台', '返回教务工具', '返回智慧学工', '返回通知与校历'}.contains(backTitle) &&
              EcjtuDesktopNavigationScope.secondaryOf(context)
          ? null
          : EcjtuBackAction(label: backTitle, onPressed: onBack),
    ),
  );
}

class EcjtuBackAction extends StatelessWidget {
  const EcjtuBackAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.fontSize,
  });
  final String label;
  final VoidCallback? onPressed;
  final double? fontSize;
  static double fontSizeFor(BuildContext context) {
    if (EcjtuMetrics.phoneLayout(context)) {
      final view = View.of(context);
      final size = view.physicalSize / view.devicePixelRatio;
      return size.shortestSide >= 600 ? 15 : 13;
    }
    return EcjtuMetrics.isCompact(MediaQuery.sizeOf(context)) ? 13 : 15;
  }

  static double heightFor(BuildContext context, {double? fontSize}) => math.max(
    EcjtuMetrics.phoneLayout(context)
        ? 36
        : EcjtuMetrics.actionHeightFor(context),
    MediaQuery.textScalerOf(context).scale(fontSize ?? fontSizeFor(context)) +
        12,
  );
  static ButtonStyle styleFor(BuildContext context, {double? fontSize}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fontFamily = Theme.of(context).textTheme.bodyMedium?.fontFamily;
    final palette = EcjtuControlPalette.maybeOf(context);
    final normalBackground =
        palette?.surface ??
        (EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF14263A) : const Color(0xFFF2F8FC),
        ));
    final hoverBackground =
        palette?.hover ??
        (EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF1B334A) : const Color(0xFFE4F1F8),
        ));
    final normalBorder =
        palette?.border ??
        (EcjtuColors.borderFrom(
          context,
          dark ? const Color(0xFF426B83) : const Color(0xFFA9C9DC),
        ));
    final hoverBorder =
        palette?.focus ??
        (dark ? const Color(0xFF6797B4) : const Color(0xFF6B9FBC));
    return ButtonStyle(
      minimumSize: WidgetStatePropertyAll(
        Size(0, heightFor(context, fontSize: fontSize)),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      ),
      foregroundColor: WidgetStatePropertyAll(
        palette?.foreground ??
            EcjtuColors.textFrom(
              context,
              dark ? const Color(0xFFEDEDED) : const Color(0xFF222222),
            ),
      ),
      backgroundColor: WidgetStateProperty.resolveWith<Color?>(
        (states) => states.contains(WidgetState.hovered)
            ? hoverBackground
            : normalBackground,
      ),
      side: WidgetStateProperty.resolveWith<BorderSide?>(
        (states) => BorderSide(
          color: states.contains(WidgetState.hovered)
              ? hoverBorder
              : normalBorder,
        ),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: fontFamily,
          fontSize: fontSize ?? fontSizeFor(context),
          fontWeight: FontWeight.w600,
          height: 1,
        ),
      ),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    );
  }

  @override
  Widget build(BuildContext context) =>
      EcjtuVisibleDirectoryScope.hidesReturn(context, label)
      ? const SizedBox.shrink()
      : IgnorePointer(
          ignoring: EcjtuVisibleDirectoryScope.returnVisibilityOf(context) < 1,
          child: Opacity(
            opacity: EcjtuVisibleDirectoryScope.returnVisibilityOf(context),
            child: TextButton(
              onPressed: onPressed,
              style: styleFor(context, fontSize: fontSize),
              child: Text(
                label.startsWith('返回') ? label : '返回$label',
                textHeightBehavior: const TextHeightBehavior(
                  applyHeightToFirstAscent: false,
                  applyHeightToLastDescent: false,
                ),
              ),
            ),
          ),
        );
}
