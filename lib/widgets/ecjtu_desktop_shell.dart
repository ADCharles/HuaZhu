import 'ecjtu_mobile_workspace.dart';
import 'ecjtu_ink_center.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../theme/ecjtu_glass.dart';
import '../features/authentication/authentication_copy.dart';
import '../features/settings/settings_sync_status.dart';
import '../theme/ecjtu_desktop_tokens.dart';
import '../platform/windows_close.dart';
import 'ecjtu_edition_badge.dart';
import 'ecjtu_icon.dart';
import 'ecjtu_page.dart';
import 'ecjtu_desktop_navigation_scope.dart';

Widget _desktopFluent(BuildContext context, Widget child) => fluent.FluentTheme(
  data: fluent.FluentThemeData(
    brightness: Theme.of(context).brightness,
    fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
    accentColor: fluent.ColorExtension(
      EcjtuGlass.of(context).accent,
    ).toAccentColor(),
  ),
  child: child,
);

class EcjtuDesktopMetrics {
  const EcjtuDesktopMetrics._();

  static const titleBarHeight = 44.0;
  static const railWidth = 64.0;
  static const secondaryWidth = 208.0;
  static const secondaryHeaderHeight = 72.0;
  static const captionReserve = 136.0;
  static const contentRadius = 12.0;
  static const contentGap = 8.0;
  static const minimumContentWithSecondary = 448.0;
  static double secondaryFor(double width) =>
      (width - railWidth - contentGap * 2 - 520).clamp(168.0, secondaryWidth).toDouble();
  static bool showsSecondary(double width, {double minimumContentWidth = minimumContentWithSecondary}) =>
      width - railWidth - secondaryFor(width) - contentGap * 2 >=
      minimumContentWidth;
}

class EcjtuGlassBackdrop extends StatelessWidget {
  const EcjtuGlassBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final glass = EcjtuGlass.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: glass.chromeGradient),
    );
  }
}

class EcjtuWindowDragArea extends StatefulWidget {
  const EcjtuWindowDragArea({super.key, this.child, this.gestureOnly = false});

  final Widget? child;
  final bool gestureOnly;

  @override
  State<EcjtuWindowDragArea> createState() => _EcjtuWindowDragAreaState();
}

class _EcjtuWindowDragAreaState extends State<EcjtuWindowDragArea> {
  Offset? _downPosition;
  double _horizontalRatio = 0.5;
  bool _dragStarted = false;

  Future<void> _startDrag(PointerMoveEvent event) async {
    if (!Platform.isWindows || _dragStarted || _downPosition == null) return;
    if (event.buttons & 1 == 0) return;
    if ((event.position - _downPosition!).distance < 4) return;
    _dragStarted = true;
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
      final size = await windowManager.getSize();
      await windowManager.setPosition(
        Offset(
          event.position.dx - size.width * _horizontalRatio,
          (event.position.dy - 16).clamp(0, double.infinity).toDouble(),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    await windowManager.startDragging();
  }

  Future<void> _toggleMaximize() async {
    if (!Platform.isWindows) return;
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: widget.gestureOnly
          ? null
          : () => unawaited(_toggleMaximize()),
      onPanStart: widget.gestureOnly
          ? (event) {
              _downPosition = event.globalPosition;
              _dragStarted = false;
            }
          : null,
      onPanUpdate: widget.gestureOnly
          ? (event) => unawaited(
              _startDrag(
                PointerMoveEvent(position: event.globalPosition, buttons: 1),
              ),
            )
          : null,
      onPanEnd: widget.gestureOnly ? (_) => _downPosition = null : null,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (widget.gestureOnly) return;
          final view = View.of(context);
          final screenWidth = view.physicalSize.width / view.devicePixelRatio;
          _downPosition = event.position;
          _horizontalRatio = screenWidth <= 0
              ? 0.5
              : (event.position.dx / screenWidth).clamp(0.08, 0.92).toDouble();
          _dragStarted = false;
        },
        onPointerMove: widget.gestureOnly
            ? null
            : (event) => unawaited(_startDrag(event)),
        onPointerUp: (_) => _downPosition = null,
        onPointerCancel: (_) => _downPosition = null,
        child: widget.child ?? const SizedBox.expand(),
      ),
    ),
  );
}

class EcjtuDesktopTitleBar extends StatelessWidget {
  const EcjtuDesktopTitleBar({
    super.key,
    required this.badge,
    this.accountName,
    this.studentId,
    this.accountDetail,
    this.accountTooltip,
    this.onAccountPressed,
    this.onBrandPressed,
    required this.date,
    required this.syncStatus,
    this.syncTime,
    this.refreshing = false,
    this.showSyncControls = true,
    this.reserveCaption = true,
    this.onRefresh,
  });
  final String badge;
  final String? accountName, studentId, accountDetail, accountTooltip;
  final VoidCallback? onAccountPressed, onRefresh;
  final VoidCallback? onBrandPressed;
  final String date, syncStatus;
  final String? syncTime;
  final bool refreshing, reserveCaption, showSyncControls;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: EcjtuGlass.of(context).chromeGradient,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          double measure(String value, double size, FontWeight weight) {
            final painter = TextPainter(
              text: TextSpan(
                text: value,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: size,
                  fontWeight: weight,
                  letterSpacing: value == 'HuaZhu' ? EcjtuDesktopBrand.tracking : 0,
                ),
              ),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout();
            final result = painter.width;
            painter.dispose();
            return result;
          }

          final end = reserveCaption
              ? EcjtuDesktopMetrics.captionReserve
              : 12.0;
          const brandInset = 4.0 +
              (EcjtuDesktopMetrics.railWidth - EcjtuDesktopBrand.markSize) / 2;
          final available = math.max(0.0, box.maxWidth - brandInset - end);
          final fullBrand =
              4 +
              10 +
              EcjtuDesktopBrand.markSize +
              EcjtuDesktopBrand.markGap +
              measure('HuaZhu', EcjtuDesktopBrand.titleSize, FontWeight.w700) +
              EcjtuDesktopBrand.badgeGap +
              measure(badge, EcjtuDesktopType.caption, FontWeight.w700) +
              12;
          final detailWidth = accountDetail?.isNotEmpty == true
              ? 12 +
                    measure(
                      accountDetail!,
                      EcjtuDesktopType.description,
                      FontWeight.w400,
                    )
              : 0.0;
          final fullName = studentId?.isNotEmpty == true
              ? '$accountName · $studentId'
              : accountName ?? '';
          final accountWidth = accountName == null
              ? 0.0
              : 16 +
                    20 +
                    measure(fullName, EcjtuDesktopType.body, FontWeight.w500) +
                    detailWidth;
          final shortAccount = accountName == null
              ? 0.0
              : 16 +
                    20 +
                    measure(
                      accountName!,
                      EcjtuDesktopType.body,
                      FontWeight.w500,
                    ) +
                    detailWidth;
          final syncActionsWidth = showSyncControls ? 46.0 : 0.0;
          final showBrand = available >= fullBrand + syncActionsWidth;
          final brandWidth = showBrand ? fullBrand : 4.0;
          final dateWidth =
              12 + measure(date, EcjtuDesktopType.body, FontWeight.w500);
          final syncWidth =
              25 +
              math.max(
                measure(
                  syncStatus,
                  EcjtuDesktopType.description,
                  FontWeight.w400,
                ),
                syncTime == null
                    ? 0.0
                    : measure(
                        syncTime!,
                        EcjtuDesktopType.caption,
                        FontWeight.w400,
                      ),
              );
          final showDate =
              date.isNotEmpty &&
              available >=
                  brandWidth + shortAccount + dateWidth + syncActionsWidth;
          final bylineWidth =
              12 +
              measure(
                AuthenticationCopy.byline,
                EcjtuDesktopType.caption,
                FontWeight.w400,
              );
          final showByline =
              showBrand &&
              available >=
                  brandWidth +
                      shortAccount +
                      dateWidth +
                      syncActionsWidth +
                      bylineWidth +
                      16;
          final showSync =
              showSyncControls &&
              showDate &&
              available >=
                  brandWidth +
                      accountWidth +
                      dateWidth +
                      syncWidth +
                      46 +
                      (showByline ? bylineWidth : 0);
          final maxAccount = math.max(
            0.0,
            available -
                brandWidth -
                (showByline ? bylineWidth : 0) -
                16 -
                syncActionsWidth -
                (showDate ? dateWidth : 0) -
                (showSync ? syncWidth : 0),
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              const EcjtuWindowDragArea(),
              Padding(
                padding: EdgeInsets.only(left: brandInset, right: end),
                child: Row(
                  children: [
                    InkWell(
                      onTap: onBrandPressed,
                      child: EcjtuDesktopBrand(
                        title: 'HuaZhu',
                        badge: badge,
                        showTitle: showBrand,
                      ),
                    ),
                    if (showByline) ...[
                      const SizedBox(width: 12),
                      Text(
                        AuthenticationCopy.byline,
                        maxLines: 1,
                        softWrap: false,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: EcjtuDesktopType.caption,
                          color: EcjtuGlass.of(context).muted,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                    if (accountName != null) ...[
                      const SizedBox(width: 16),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxAccount),
                        child: EcjtuDesktopAccountChip(
                          name: accountName!,
                          studentId: studentId,
                          detail: accountDetail,
                          tooltip: accountTooltip,
                          onPressed: onAccountPressed,
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (showDate) ...[
                      const SizedBox(width: 12),
                      Transform.translate(
                        offset: Offset(0, -1 / View.of(context).devicePixelRatio),
                        child: EcjtuDesktopStatus(primary: date),
                      ),
                    ],
                    if (showSync) ...[
                      const SizedBox(width: 12),
                      SizedBox(
                        height: 18,
                        child: VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: EcjtuGlass.of(
                            context,
                          ).chromeText.withValues(alpha: .32),
                        ),
                      ),
                      const SizedBox(width: 12),
                      EcjtuDesktopStatus(
                        primary: syncStatus,
                        secondary: syncTime,
                        subdued: true,
                      ),
                    ],
                    if (showSyncControls) ...[
                      const SizedBox(width: 12),
                      EcjtuDesktopIconButton(
                        icon: 'desktop_refresh.svg',
                        spinning: refreshing,
                        tooltip: DataSyncText(
                          status: syncStatus,
                          time: syncTime,
                        ).actionTooltip(refreshing: refreshing),
                        onPressed: refreshing ? null : onRefresh,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class EcjtuDesktopBrand extends StatelessWidget {
  static const markSize = 28.0;
  static const markGap = 6.0;
  static const titleSize = EcjtuDesktopType.body;
  static const tracking = .2;
  static const badgeGap = 7.0;

  const EcjtuDesktopBrand({
    super.key,
    required this.title,
    required this.badge,
    this.showTitle = true,
  });

  final String title;
  final String badge;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final glass = EcjtuGlass.of(context);
    return SizedBox(
      height: 32,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (showTitle) ...[
            const EcjtuIcon.original('huazhu_startup', size: markSize),
            const SizedBox(width: markGap),
            EcjtuInkCenter(
              inkCenterEm: .381,
              text: Text(
                title,
                maxLines: 1,
                textHeightBehavior: const TextHeightBehavior(
                  applyHeightToFirstAscent: false,
                  applyHeightToLastDescent: false,
                ),
                style: TextStyle(
                  color: glass.chromeText,
                  fontFamily: 'SourceHanSansCN',
                  fontSize: titleSize,
                  fontWeight: FontWeight.w700,
                  letterSpacing: tracking,
                  height: 1.2,
                ),
              ),
            ),
            const SizedBox(width: badgeGap),
            EcjtuEditionBadge(
              label: badge,
              centered: true,
              fontSize: EcjtuDesktopType.caption,
              color: glass.chromeText,
              borderOpacity: .65,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            ),
          ],
        ],
      ),
    );
  }
}

class EcjtuDesktopAccountChip extends StatefulWidget {
  const EcjtuDesktopAccountChip({
    super.key,
    required this.name,
    this.studentId,
    this.detail,
    this.onPressed,
    this.tooltip,
  });

  final String name;
  final String? studentId;
  final String? detail;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  State<EcjtuDesktopAccountChip> createState() =>
      _EcjtuDesktopAccountChipState();
}

class _EcjtuDesktopAccountChipState extends State<EcjtuDesktopAccountChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _buildChip(context, constraints),
  );

  Widget _buildChip(BuildContext context, BoxConstraints constraints) {
    final glass = EcjtuGlass.of(context);
    final fullName = widget.studentId?.isNotEmpty == true
        ? '${widget.name} · ${widget.studentId}'
        : widget.name;
    double measure(String value, double size, FontWeight weight) {
      final painter = TextPainter(
        text: TextSpan(
          text: value,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontSize: size, fontWeight: weight),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final detailWidth = widget.detail?.isNotEmpty == true
        ? measure(
                widget.detail!,
                EcjtuDesktopType.description,
                FontWeight.w400,
              ) +
              12
        : 0;
    final showDetail =
        detailWidth +
            20 +
            measure(widget.name, EcjtuDesktopType.body, FontWeight.w500) <=
        constraints.maxWidth;
    final name =
        measure(fullName, EcjtuDesktopType.body, FontWeight.w500) +
                detailWidth +
                20 <=
            constraints.maxWidth
        ? fullName
        : widget.name;
    final chip = MouseRegion(
      cursor: widget.onPressed == null
          ? MouseCursor.defer
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        focusColor: glass.accent.withValues(alpha: .16),
        hoverColor: Colors.transparent,
        highlightColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _hovered
                ? glass.chromeText.withValues(alpha: .10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        textHeightBehavior: const TextHeightBehavior(
                          applyHeightToFirstAscent: false,
                          applyHeightToLastDescent: false,
                        ),
                        style: TextStyle(
                          color: glass.chromeText,
                          fontSize: EcjtuDesktopType.body,
                          fontWeight: FontWeight.w500,
                          height: 1.15,
                        ),
                      ),
                    ),
                    if (showDetail && widget.detail?.isNotEmpty == true) ...[
                      const SizedBox(width: 12),
                      Text(
                        widget.detail!,
                        maxLines: 1,
                        textHeightBehavior: const TextHeightBehavior(
                          applyHeightToFirstAscent: false,
                          applyHeightToLastDescent: false,
                        ),
                        style: TextStyle(
                          color: glass.chromeMuted,
                          fontSize: EcjtuDesktopType.description,
                          fontWeight: FontWeight.w400,
                          height: 1.2,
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
    return widget.tooltip == null
        ? chip
        : Tooltip(message: widget.tooltip!, child: chip);
  }
}

class EcjtuDesktopIconButton extends StatefulWidget {
  const EcjtuDesktopIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.spinning = false,
  });

  final String icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool spinning;

  @override
  State<EcjtuDesktopIconButton> createState() => _EcjtuDesktopIconButtonState();
}

class _EcjtuDesktopIconButtonState extends State<EcjtuDesktopIconButton>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.spinning) _spin.repeat();
  }

  @override
  void didUpdateWidget(EcjtuDesktopIconButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spinning && !_spin.isAnimating) _spin.repeat();
    if (!widget.spinning && _spin.isAnimating) {
      _spin
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glass = EcjtuGlass.of(context);
    final enabled = widget.onPressed != null;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          focusColor: glass.accent.withValues(alpha: .16),
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hovered && enabled ? glass.panelHighlight : glass.panel,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: glass.panelBorder),
            ),
            child: RotationTransition(
              turns: _spin,
              child: EcjtuIcon(
                widget.icon,
                size: 17,
                color: enabled ? glass.chromeText : glass.chromeMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EcjtuDesktopStatus extends StatelessWidget {
  const EcjtuDesktopStatus({
    super.key,
    required this.primary,
    this.secondary,
    this.alignEnd = true,
    this.subdued = false,
  });

  final String primary;
  final String? secondary;
  final bool alignEnd;
  final bool subdued;

  @override
  Widget build(BuildContext context) {
    final glass = EcjtuGlass.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          primary,
          maxLines: 1,
          style: TextStyle(
            color: subdued ? glass.chromeMuted : glass.chromeText,
            fontSize: subdued
                ? EcjtuDesktopType.description
                : EcjtuDesktopType.body,
            fontWeight: subdued ? FontWeight.w400 : FontWeight.w500,
            height: 1.2,
          ),
        ),
        if (secondary?.isNotEmpty == true)
          Text(
            secondary!,
            maxLines: 1,
            style: TextStyle(
              color: glass.chromeMuted,
              fontSize: EcjtuDesktopType.caption,
              height: 1.25,
            ),
          ),
      ],
    );
  }
}

class EcjtuDesktopRailItem extends StatefulWidget {
  const EcjtuDesktopRailItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.badge = 0,
  });

  final String icon;
  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final int badge;

  @override
  State<EcjtuDesktopRailItem> createState() => _EcjtuDesktopRailItemState();
}

class _EcjtuDesktopRailItemState extends State<EcjtuDesktopRailItem> {
  @override
  Widget build(BuildContext context) {
    final glass = EcjtuGlass.of(context);
    final foreground = widget.selected ? glass.accent : glass.glyph;
    return _desktopFluent(
      context,
      Semantics(
        selected: widget.selected,
        button: true,
        label: widget.label,
        onTap: widget.onPressed,
        child: Tooltip(
          message: widget.label,
          waitDuration: const Duration(seconds: 1),
          child: fluent.HoverButton(
            onPressed: () {
              FocusManager.instance.primaryFocus?.unfocus();
              widget.onPressed();
            },
            semanticLabel: widget.label,
            builder: (context, states) => SizedBox(
              width: EcjtuDesktopMetrics.railWidth,
              height: 56,
              child: Center(
                child: fluent.FocusBorder(
                  focused: states.contains(WidgetState.focused),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: widget.selected
                          ? glass.selected
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        ExcludeSemantics(
                          child: EcjtuIcon(
                            widget.icon,
                            size: 25,
                            color: foreground,
                          ),
                        ),
                        if (widget.badge > 0)
                          Positioned(
                            top: 0,
                            right: 0,
                            child: _CountBadge(count: widget.badge),
                          ),
                      ],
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

class EcjtuDesktopSecondaryItem extends StatefulWidget {
  const EcjtuDesktopSecondaryItem({
    super.key,
    this.icon,
    required this.title,
    required this.selected,
    required this.onPressed,
    this.detail,
    this.opensDetail = true,
  });

  final String? icon;
  final String title;
  final String? detail;
  final bool selected;
  final VoidCallback onPressed;
  final bool opensDetail;

  @override
  State<EcjtuDesktopSecondaryItem> createState() =>
      _EcjtuDesktopSecondaryItemState();
}

class _EcjtuDesktopSecondaryItemState extends State<EcjtuDesktopSecondaryItem> {
  @override
  Widget build(BuildContext context) {
    final glass = EcjtuGlass.of(context);
    final selected =
        widget.selected &&
        (context
                .dependOnInheritedWidgetOfExactType<_DisclosureSelection>()
                ?.expanded ??
            true);
    void activate() {
      FocusManager.instance.primaryFocus?.unfocus();
      if (widget.opensDetail) {
        context
            .dependOnInheritedWidgetOfExactType<_DesktopSecondaryNavigation>()
            ?.onNavigate
            ?.call();
      }
      widget.onPressed();
    }

    return _desktopFluent(
      context,
      Semantics(
        container: true,
        excludeSemantics: true,
        button: true,
        label: widget.title,
        selected: selected,
        onTap: activate,
        child: fluent.ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          tileColor: WidgetStateColor.resolveWith(
            (states) => selected
                ? glass.selected
                : states.contains(WidgetState.hovered)
                ? glass.panelHighlight
                : Colors.transparent,
          ),
          onPressed: activate,
          semanticLabel: widget.title,
          margin: const EdgeInsetsDirectional.fromSTEB(8, 1, 8, 1),
          contentPadding: const EdgeInsetsDirectional.fromSTEB(8, 8, 12, 8),
          trailing: widget.opensDetail
              ? EcjtuIcon('ai_chevron_right.svg', size: 12, color: glass.muted)
              : const SizedBox(width: 12),
          leading: null,
          title: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: Text(
              widget.title,
              softWrap: true,
              style: TextStyle(
                fontSize: EcjtuDesktopType.body,
                fontWeight: FontWeight.w400,
                color: glass.text,
                height: 1.3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EcjtuDesktopSecondaryGroup extends StatefulWidget {
  const EcjtuDesktopSecondaryGroup({
    super.key,
    required this.title,
    required this.children,
    this.initiallyExpanded = false,
  });

  final String title;
  final List<Widget> children;
  final bool initiallyExpanded;

  @override
  State<EcjtuDesktopSecondaryGroup> createState() =>
      _EcjtuDesktopSecondaryGroupState();
}

class _DisclosureSelection extends InheritedWidget {
  const _DisclosureSelection({required this.expanded, required super.child});
  final bool expanded;
  @override
  bool updateShouldNotify(_DisclosureSelection oldWidget) =>
      expanded != oldWidget.expanded;
}

class _EcjtuDesktopSecondaryGroupState extends State<EcjtuDesktopSecondaryGroup>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 320);
  static const _curve = Curves.easeInOutCubic;
  late bool _expanded = widget.initiallyExpanded;
  late final _controller = AnimationController(
    vsync: this,
    duration: _duration,
    value: _expanded ? 1 : 0,
  );
  late final _animation = CurvedAnimation(parent: _controller, curve: _curve);
  void _toggle(bool value) {
    setState(() => _expanded = value);
    if (value) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _desktopFluent(
    context,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        fluent.ListTile(
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            _toggle(!_expanded);
          },
          margin: const EdgeInsetsDirectional.fromSTEB(8, 1, 8, 1),
          contentPadding: const EdgeInsetsDirectional.fromSTEB(4, 8, 12, 8),
          tileColor: WidgetStateColor.resolveWith((states) {
            final glass = EcjtuGlass.of(context);
            if (states.contains(WidgetState.pressed)) return glass.selected;
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) return glass.panelHighlight;
            return Colors.transparent;
          }),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          title: Row(children: [
            RotationTransition(
              turns: Tween<double>(begin: 0, end: .25).animate(_animation),
              child: EcjtuIcon('ai_chevron_right.svg', size: 12,
                  color: EcjtuGlass.of(context).muted),
            ),
            const SizedBox(width: 4),
            Expanded(child: Text(widget.title, style: TextStyle(
              fontSize: EcjtuDesktopType.body, height: 1.3,
              color: EcjtuGlass.of(context).text,
            ))),
          ]),
        ),
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => SizeTransition(
            sizeFactor: _animation,
            axisAlignment: -1,
            child: FadeTransition(
              opacity: _animation,
              child: IgnorePointer(
                ignoring: !_expanded,
                child: _DisclosureSelection(
                  expanded: _expanded,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _controller.isDismissed
                        ? const []
                        : widget.children,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class EcjtuDesktopSecondaryPanel extends StatelessWidget {
  const EcjtuDesktopSecondaryPanel({
    super.key,
    required this.title,
    required this.children,
    this.action,
    this.search,
    this.onNavigate,
    this.footer,
  });

  final String title;
  final Widget? action;
  final Widget? search;
  final VoidCallback? onNavigate;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final glass = EcjtuGlass.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: WindowsClose.navigationBackdrop,
      builder: (context, native, _) => DecoratedBox(
        decoration: BoxDecoration(
          color: native ? glass.navigationMaterial : glass.panel,
          border: BorderDirectional(end: BorderSide(color: glass.panelBorder)),
        ),
        child: _DesktopSecondaryNavigation(
          onNavigate: onNavigate,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: EcjtuDesktopMetrics.secondaryHeaderHeight,
                child: Padding(
                  padding: const EdgeInsets.only(left: 24, right: 16, top: 8),
                  child: Row(
                    children: [
                      Expanded(child: EcjtuSectionTitle(title)),
                      ?action,
                    ],
                  ),
                ),
              ),
              if (search != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  child: search,
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 12),
                  children: children,
                ),
              ),
              if (footer != null) ...[
                const Divider(height: 1),
                Padding(padding: const EdgeInsets.all(12), child: footer),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopSecondaryNavigation extends InheritedWidget {
  const _DesktopSecondaryNavigation({
    required this.onNavigate,
    required super.child,
  });
  final VoidCallback? onNavigate;
  @override
  bool updateShouldNotify(_DesktopSecondaryNavigation oldWidget) =>
      onNavigate != oldWidget.onNavigate;
}

class EcjtuDesktopLanding extends StatelessWidget {
  const EcjtuDesktopLanding({super.key});
  @override
  Widget build(BuildContext context) {
    final color = EcjtuGlass.of(context).muted.withValues(alpha: .16);
    final policy = EcjtuMobileWorkspace.of(context);
    return Opacity(
      opacity: (1 - (policy?.progress ?? 0) * 3).clamp(0.0, 1.0),
      child: LayoutBuilder(
        builder: (context, bounds) => OverflowBox(
          alignment: Alignment.topCenter,
          minHeight:
              bounds.maxHeight +
              (policy == null ? 0 : MediaQuery.viewInsetsOf(context).bottom),
          maxHeight:
              bounds.maxHeight +
              (policy == null ? 0 : MediaQuery.viewInsetsOf(context).bottom),
          child: IgnorePointer(
            child: Center(
              child: ExcludeSemantics(
                child: FractionalTranslation(
                  // The HZ strokes alone have an optical center at (62.4, 64)
                  // in the 128-unit mark. The edition is outside that anchor.
                  translation: const Offset(1.6 / 128, 0),
                  child: EcjtuIcon('huazhu_mark', size: 260, color: color),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EcjtuDesktopContentPanel extends StatelessWidget {
  const EcjtuDesktopContentPanel({
    super.key,
    required this.child,
    this.integrated = false,
  });

  final Widget child;
  final bool integrated;

  @override
  Widget build(BuildContext context) {
    final glass = EcjtuGlass.of(context);
    final radius = integrated
        ? BorderRadius.zero
        : BorderRadius.circular(EcjtuDesktopMetrics.contentRadius);
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: integrated ? null : Border.all(color: glass.contentBorder),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: glass.contentGradient),
          child: Theme(
            data: theme.copyWith(scaffoldBackgroundColor: Colors.transparent),
            child: LayoutBuilder(
              builder: (context, constraints) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(size: constraints.biggest),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EcjtuDesktopAdaptiveBody extends StatelessWidget {
  const EcjtuDesktopAdaptiveBody({
    super.key,
    required this.rail,
    required this.content,
    this.secondary,
    required this.detailOpen,
    required this.onBack,
    this.overlayOpen = false,
    this.preferContent = false,
    this.minimumContentWidth = EcjtuDesktopMetrics.minimumContentWithSecondary,
  });
  final Widget rail;
  final Widget content;
  final Widget? secondary;
  final bool detailOpen;
  final bool overlayOpen;
  final bool preferContent;
  final double minimumContentWidth;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide =
          secondary != null &&
          EcjtuDesktopMetrics.showsSecondary(
            constraints.maxWidth,
            minimumContentWidth: minimumContentWidth,
          ) &&
          (!preferContent ||
              constraints.maxWidth -
                      EcjtuDesktopMetrics.railWidth -
                      EcjtuDesktopMetrics.secondaryFor(constraints.maxWidth) >=
                  776);
      final listOnly =
          secondary != null &&
          !wide &&
          !detailOpen &&
          !overlayOpen &&
          !preferContent;
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 8, 8),
        child: EcjtuDesktopNavigationSurface(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: EcjtuDesktopMetrics.railWidth,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: BorderDirectional(
                      end: BorderSide(
                        color: EcjtuGlass.of(context).panelBorder,
                      ),
                    ),
                  ),
                  child: rail,
                ),
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fill(
                      left: wide ? EcjtuDesktopMetrics.secondaryFor(constraints.maxWidth) : 0,
                      child: Offstage(
                        offstage: listOnly,
                        child: Column(
                          children: [
                            if (secondary != null &&
                                !wide &&
                                detailOpen &&
                                !preferContent)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: EcjtuBackAction(
                                    onPressed: onBack,
                                    label: '返回列表',
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            Expanded(
                              child: EcjtuDesktopViewportScope(
                                secondaryVisible: wide,
                                workspaceWidth: constraints.maxWidth,
                                child: content,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (secondary != null)
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: wide ? EcjtuDesktopMetrics.secondaryFor(constraints.maxWidth) : null,
                        right: wide ? null : 0,
                        child: Offstage(
                          offstage: !wide && !listOnly,
                          child: ExcludeFocus(
                            excluding: !wide && !listOnly,
                            child: secondary!,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class EcjtuDesktopNavigationSurface extends StatelessWidget {
  const EcjtuDesktopNavigationSurface({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    const radius = BorderRadius.all(Radius.circular(12));
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: colors.navigationOutline),
        ),
        child: child,
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final glass = EcjtuGlass.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: glass.badge,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: glass.dark ? const Color(0xFF0B2044) : Colors.white,
          width: 1.5,
        ),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          height: 1.1,
        ),
      ),
    );
  }
}
