import '../../widgets/ecjtu_ios_icon_button.dart';
import '../../widgets/ios_glass.dart';
import '../../platform/ios_platform.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoIcons;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:liquid_glass_widgets/kyant_backdrop.dart'
    show LocalBackdropScope, NativeBackdropStack, NativeBackdrop;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import '../../theme/ecjtu_glass.dart';
import 'mobile_web_pixels.dart' show MobileWebContrast;
import '../../widgets/ecjtu_ink_center.dart';
import '../../widgets/ecjtu_widgets.dart' show EcjtuIcon;
import '../../widgets/mobile_chrome_button.dart';
import '../../widgets/mobile_sheet_header.dart' show MobileSheetHeader;

class MobileBrowserFrame extends StatefulWidget {
  const MobileBrowserFrame({
    super.key,
    required this.title,
    required this.address,
    required this.onClose,
    required this.onPrevious,
    required this.onNext,
    required this.onReload,
    required this.onStop,
    required this.onChat,
    required this.onCopy,
    required this.onExternal,
    this.glassKey,
    this.menuController,
    this.onMenuPress,
    this.onClosePress,
    this.onCloseCancel,
    this.topColor,
    this.webFrame,
    this.menuContrast,
    this.bottomColor,
    this.progress = 100,
    this.liveProgress,
    this.onShare,
    required this.child,
  });

  static double menuRowHeight(BuildContext context) =>
      math.max(48.0, MediaQuery.textScalerOf(context).scale(16) * 1.5 + 12);

  static bool get usesRetainedMenu =>
      NativeBackdrop.enabled && !ui.ImageFilter.isShaderFilterSupported;

  final GlobalKey<liquid.GlassContentAwareScopeState>? glassKey;
  final liquid.GlassPopoverController? menuController;
  final VoidCallback? onMenuPress, onClosePress, onCloseCancel;
  final ValueListenable<Color?>? topColor, bottomColor;
  final int progress;
  final ValueListenable<int>? liveProgress;
  final ValueListenable<ui.Image?>? webFrame;
  final VoidCallback? onShare;
  final ValueListenable<MobileWebContrast?>? menuContrast;
  final Widget child;
  final String title, address;
  final VoidCallback onClose, onReload;
  final VoidCallback? onPrevious, onNext, onStop, onChat, onCopy, onExternal;

  @override
  State<MobileBrowserFrame> createState() => _MobileBrowserFrameState();
}

class _MobileBrowserFrameState extends State<MobileBrowserFrame> {
  final _pageSource = GlobalKey();
  final _menuBounds = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final compact = MediaQuery.sizeOf(context).height < 480;
    final scale = MediaQuery.textScalerOf(context);
    final headerHeight = math.max(
      compact ? 48.0 : 56.0,
      scale.scale(16) * 1.25 + scale.scale(12) * 1.3 + 10,
    );
    final head = padding.top + headerHeight;
    final toolsHeight = compact ? 48.0 : 52.0;
    final footerHeight = toolsHeight + padding.bottom;
    final foot = keyboard ? 0.0 : footerHeight;
    final raster = widget.webFrame;
    final progress =
        widget.liveProgress ?? AlwaysStoppedAnimation(widget.progress);
    final page = Positioned.fill(
      key: const ValueKey('browser-viewport'),
      top: head,
      left: padding.left,
      right: padding.right,
      bottom: foot,
      child: raster == null && !IosPlatform.usesSystemGlass
          ? liquid.GlassContentAwareContent(child: widget.child)
          : widget.child,
    );
    final surface = EcjtuGlass.of(context).mobileCanvas;
    final scaffold = Scaffold(
        backgroundColor: surface,
        body: NativeBackdropStack(
          sourceKey: _pageSource,
          menuRevision: raster,
          sheet: true,
          children: [
            // Without the toolbar fill, the blurred raster fades to transparent
            // here and lets the sharp WebView edge show through the moving lens.
            if (raster != null)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: head,
                child: ColoredBox(color: surface),
              ),
            // The menu can sample the retained raster without taking a frame
            // from the live Android platform texture.
            if (raster == null)
              page
            else
              Positioned.fill(
                key: const ValueKey('browser-backdrop'),
                top: head,
                bottom: foot,
                left: padding.left,
                right: padding.right,
                child: ValueListenableBuilder<ui.Image?>(
                  valueListenable: raster,
                  builder: (_, image, _) =>
                      RawImage(image: image, fit: BoxFit.contain, alignment: Alignment.topCenter),
                ),
              ),
            LocalBackdropScope(
              key: const ValueKey('browser-chrome'),
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  if (raster != null) page,
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: head,
                    child: _BrowserEdge(
                      upper: true,
                      builder: (context, ink) =>
                          _header(context, ink, progress, headerHeight),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    height: footerHeight,
                    child: Visibility(
                      visible: !keyboard,
                      maintainState: true,
                      child: _BrowserEdge(
                        upper: false,
                        builder: (context, ink) =>
                            _footer(context, ink, progress),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    if (IosPlatform.usesSystemGlass) return scaffold;
    return liquid.GlassContentAwareScope(key: widget.glassKey, child: scaffold);
  }

  Widget _header(
    BuildContext context,
    Color ink,
    ValueListenable<int> progress,
    double headerHeight,
  ) {
    final uri = Uri.tryParse(widget.address);
    final host = uri != null && (uri.scheme == 'http' || uri.scheme == 'https')
        ? uri.host
        : '';
    final title = widget.title.trim();
    final separateTitle =
        title.isNotEmpty &&
        title.toLowerCase() != host.toLowerCase() &&
        !RegExp(r'^https?://', caseSensitive: false).hasMatch(title);
    final name = separateTitle ? title : (host.isNotEmpty ? host : '网页');
    final actions = [
      if (widget.onCopy != null)
        ('复制网址', CupertinoIcons.doc_on_doc, widget.onCopy!),
      if (widget.onExternal != null)
        ('在默认浏览器打开', CupertinoIcons.arrow_up_right_square, widget.onExternal!),
    ];
    Widget button(String label, IconData icon, VoidCallback tap) => Tooltip(
      triggerMode: TooltipTriggerMode.manual,
      message: label,
      child: MobileChromeButton(
        browserTransition: true,
        surfaceKey: icon == CupertinoIcons.ellipsis ? _menuBounds : null,
        menu: icon == CupertinoIcons.ellipsis,
        inScene: MobileBrowserFrame.usesRetainedMenu,
        overContent: true,
        settings: MobileChromeButton.material(context),
        icon: Icon(icon, size: 18, color: ink),
        onTap: tap,
      ),
    );
    final subtitle = separateTitle && host.isNotEmpty;
    final retainedMenu =
        MobileBrowserFrame.usesRetainedMenu && widget.webFrame != null;
    final material = MobileChromeButton.menuMaterial(context);
    return Row(
      children: [
        Listener(
          onPointerDown: (_) => widget.onClosePress?.call(),
          onPointerCancel: (_) => widget.onCloseCancel?.call(),
          child: button('关闭网页', CupertinoIcons.xmark, widget.onClose),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Tooltip(
            message: subtitle ? '$name\n$host' : name,
            excludeFromSemantics: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                LayoutBuilder(
                  builder: (context, bounds) {
                    final style = TextStyle(
                      fontSize: subtitle ? 15 : 16,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    );
                    var heading = name;
                    final split = name.lastIndexOf(RegExp(r'\s+[-–—|]\s+'));
                    if (subtitle && split > 0) {
                      final measure = TextPainter(
                        text: TextSpan(
                          text: name,
                          style: DefaultTextStyle.of(
                            context,
                          ).style.merge(style),
                        ),
                        textDirection: Directionality.of(context),
                        textScaler: MediaQuery.textScalerOf(context),
                        maxLines: 1,
                        ellipsis: '…',
                      )..layout(maxWidth: bounds.maxWidth);
                      if (measure.didExceedMaxLines)
                        heading = name.substring(0, split).trimRight();
                      measure.dispose();
                    }
                    return EcjtuInkCenter(
                      inkCenterEm: separateTitle ? .37 : .27,
                      text: Text(
                        heading,
                        semanticsLabel: name,
                        textAlign: TextAlign.center,
                        textDirection: separateTitle ? null : TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
                    );
                  },
                ),
                if (subtitle || widget.onStop != null) ...[
                  const SizedBox(height: 2),
                  _OriginLine(
                    host: subtitle ? host : '',
                    ink: ink,
                    loading: widget.onStop != null,
                    progress: progress,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        if (actions.isNotEmpty && IosPlatform.usesSystemGlass)
          EcjtuIosIconButton(
            symbol: 'ellipsis', label: '网页操作', color: ink,
            size: 44, glass: true,
            menu: [for (final action in actions) action.$1],
            menuSymbols: [
              if (widget.onCopy != null) 'doc.on.doc',
              if (widget.onExternal != null) 'arrow.up.right.square',
            ],
            onPressed: () {},
            onSelected: (index) => actions[index].$3(),
            fallback: const Icon(CupertinoIcons.ellipsis),
          )
        else if (actions.isNotEmpty)
          SizedBox.square(
            dimension: 44,
            child: LocalBackdropScope(
              source: _pageSource,
              platformView: !retainedMenu,
              child: ValueListenableBuilder<MobileWebContrast?>(
                valueListenable:
                    widget.menuContrast ??
                    const AlwaysStoppedAnimation<MobileWebContrast?>(null),
                builder: (context, contrast, _) {
                  final dark = contrast?.dark;
                  final mixed = contrast?.mixed ?? false;
                  final menuInk = dark == null
                      ? ink
                      : dark
                      ? Colors.white
                      : Colors.black;
                  final sourceMaterial = MobileChromeButton.material(context);
                  final settings = material.copyWith(
                    shadow: (dark ?? EcjtuGlass.of(context).dark)
                        ? material.effectiveShadow
                        : const [BoxShadow(color: Color(0x1B000000), blurRadius: 28, offset: Offset(0, 5), spreadRadius: -1)],
                    blur: retainedMenu ? .55 : material.blur,
                    glassColor: (dark ?? EcjtuGlass.of(context).dark)
                        ? Color(mixed ? 0x97141416 : 0x63141416)
                        : Color(mixed ? 0x82F7F7F9 : 0x6BF7F7F9),
                  );
                  return liquid.GlassPopover(
                    sourceBoundsKey: _menuBounds,
                    sourceShadow: sourceMaterial.effectiveShadow,
                    sourceGlassColor: sourceMaterial.effectiveGlassColor,
                    sourceForeground: Icon(CupertinoIcons.ellipsis, size: 18, color: ink),
                    controller: widget.menuController,
                    inScene: retainedMenu,
                    platformViewBackdrop:
                        !retainedMenu && NativeBackdrop.enabled,
                    alignment: liquid.GlassMenuAlignment.topRight,
                    // The retained raster starts below the chrome. Placing
                    // actions above it would expose the title through the lens.
                    screenPadding: EdgeInsets.fromLTRB(12, headerHeight + 6, 12, 12),
                    showTriggerGhost: false,
                    enableInteractionGlow: false,
                    interactionScale: 1,
                    stretch: 0,
                    useRootOverlay: true,
                    settings: settings,
                    popoverWidth: math.min(
                      math.max(
                        212.0,
                        MediaQuery.textScalerOf(context).scale(16) * 9 + 68,
                      ),
                      MediaQuery.sizeOf(context).width - 24,
                    ),
                    popoverHeight: math.min(
                      actions.length * MobileBrowserFrame.menuRowHeight(context) + 12,
                      MediaQuery.sizeOf(context).height - 100,
                    ),
                    popoverBorderRadius: 24,
                    triggerBuilder: (_, toggle) => SizedBox.expand(
                      // Only the popover samples the web viewport. Its trigger
                      // shares the header source with the close button.
                      child: Listener(
                        onPointerDown: (_) => widget.onMenuPress?.call(),
                        child: LocalBackdropScope(
                          child: button('网页操作', CupertinoIcons.ellipsis, toggle),
                        ),
                      ),
                    ),
                    contentBuilder: (_, close) => ListView(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      children: [
                        for (final action in actions)
                          CupertinoButton(
                            minimumSize: const Size(44, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 6,
                            ),
                            onPressed: () {
                              close();
                              action.$3();
                            },
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    action.$1,
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: menuInk,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(action.$2, size: 19, color: menuInk),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          )
        else
          const SizedBox.square(dimension: 44),
      ],
    );
  }

  Widget _footer(
    BuildContext context,
    Color ink,
    ValueListenable<int> progress,
  ) {
    final loading = widget.onStop != null;
    if (IosPlatform.usesSystemGlass) {
      return ValueListenableBuilder<int>(
        valueListenable: progress,
        builder: (context, value, _) => IosGlassToolbar(
          color: ink,
          browser: true,
          progress: loading ? value : null,
          actions: [
            ('chevron.backward', '后退', widget.onPrevious),
            ('chevron.forward', '前进', widget.onNext),
            if (loading) ('xmark', '停止加载', widget.onStop)
            else ('arrow.clockwise', '刷新', widget.onReload),
            ('square.and.arrow.up', '分享网页', widget.onShare),
            if (widget.onChat != null) ('huazhu.ai', 'AI 小窗', widget.onChat),
          ],
        ),
      );
    }
    final disabled = ink.withValues(alpha: .36);
    Widget nav(String label, IconData icon, VoidCallback? action) => _Tool(
      label: label,
      onPressed: action,
      child: Icon(icon, size: 21, color: action == null ? disabled : ink),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        nav('后退', CupertinoIcons.chevron_back, widget.onPrevious),
        nav('前进', CupertinoIcons.chevron_forward, widget.onNext),
        _Tool(
          label: loading ? '停止加载' : '刷新',
          onPressed: widget.onStop ?? widget.onReload,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (loading)
                Positioned(
                  width: 28,
                  height: 28,
                  child: RepaintBoundary(
                    child: ValueListenableBuilder<int>(
                      valueListenable: progress,
                      builder: (_, value, _) => CircularProgressIndicator(
                        strokeWidth: 2.25,
                        color: ink,
                        backgroundColor: ink.withValues(alpha: .14),
                        value: value <= 0 ? null : value.clamp(1, 100) / 100,
                      ),
                    ),
                  ),
                ),
              AnimatedSwitcher(
                duration: Duration(
                  milliseconds: MediaQuery.disableAnimationsOf(context)
                      ? 0
                      : 360,
                ),
                transitionBuilder: MobileSheetHeader.symbol,
                child: Icon(
                  loading
                      ? CupertinoIcons.xmark
                      : CupertinoIcons.arrow_clockwise,
                  key: ValueKey(loading),
                  size: loading ? 15 : 21,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
        nav('分享网页', CupertinoIcons.square_arrow_up, widget.onShare),
        if (widget.onChat case final ai?)
          _Tool(
            label: 'AI 小窗',
            onPressed: ai,
            child: EcjtuIcon('shell_ai.svg', size: 22, color: ink),
          ),
      ],
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({
    required this.label,
    required this.onPressed,
    required this.child,
  });
  final String label;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 44,
    child: Tooltip(
      message: label,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        child: ExcludeSemantics(child: child),
      ),
    ),
  );
}

class _OriginLine extends StatelessWidget {
  const _OriginLine({
    required this.host,
    required this.ink,
    required this.loading,
    required this.progress,
  });
  final String host;
  final Color ink;
  final bool loading;
  final ValueListenable<int> progress;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 12,
      height: 1.3,
      fontWeight: FontWeight.w400,
      color: ink.withValues(alpha: .62),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (host.isNotEmpty)
          Flexible(
            child: EcjtuInkCenter(
              inkCenterEm: .25,
              text: Text(
                host,
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ),
        if (loading && host.isNotEmpty) const SizedBox(width: 10),
        if (loading)
          RepaintBoundary(
            child: ValueListenableBuilder<int>(
              valueListenable: progress,
              builder: (context, value, _) {
                final label = value <= 0 ? '加载中' : '${value.clamp(0, 100)}%';
                return EcjtuInkCenter(
                  inkCenterEm: .31,
                  text: Text(
                    label,
                    maxLines: 1,
                    style: style.copyWith(
                      color: ink,
                      fontFeatures: const [ui.FontFeature.tabularFigures()],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _BrowserEdge extends StatelessWidget {
  const _BrowserEdge({required this.upper, required this.builder});
  final bool upper;
  final Widget Function(BuildContext, Color) builder;

  @override
  Widget build(BuildContext context) {
    final palette = EcjtuGlass.of(context);
    final dark = palette.dark;
    final fill = ColoredBox(color: palette.mobileCanvas);
    final tone = dark ? Brightness.dark : Brightness.light;
    final ink = dark ? Colors.white : Colors.black;
    final overlay = dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    final controls = SafeArea(
      top: upper,
      bottom: !upper,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Theme(
              data: Theme.of(context).copyWith(brightness: tone),
              child: Builder(builder: (ctx) => builder(ctx, ink)),
            ),
          ),
        ),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: upper
          ? NativeBackdropStack(sheet: true, children: [fill, controls])
          : Stack(
              key: const ValueKey('browser-tools'),
              fit: StackFit.expand,
              children: [
                fill,
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: ink.withValues(alpha: .12),
                        width: 0,
                      ),
                    ),
                  ),
                ),
                controls,
              ],
            ),
    );
  }
}

class MobileBrowserLoadError extends StatelessWidget {
  const MobileBrowserLoadError({
    super.key,
    required this.title,
    required this.message,
    required this.action,
    required this.onRetry,
  });

  final String title, message, action;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    final foreground = colors.dark ? Colors.white : const Color(0xff191a1e);
    return ColoredBox(
      color: colors.mobileCanvas,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.globe,
                        size: 40,
                        color: foreground.withValues(alpha: .55),
                      ),
                      const SizedBox(height: 16),
                      Semantics(
                        header: true,
                        liveRegion: true,
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 19,
                            height: 1.35,
                            color: foreground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.5,
                          color: foreground.withValues(alpha: .72),
                        ),
                      ),
                      const SizedBox(height: 22),
                      CupertinoButton(
                        color: foreground,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 11,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        onPressed: onRetry,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.arrow_clockwise,
                              color: colors.mobileCanvas,
                              size: 17,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                action,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  height: 1.4,
                                  fontWeight: FontWeight.w600,
                                  color: colors.mobileCanvas,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
