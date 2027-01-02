import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import '../../widgets/mobile_chrome_button.dart';

import 'package:liquid_glass_widgets/kyant_backdrop.dart'
    show BackdropLensSampler, BackdropSampling, LocalBackdropScope, NativeBackdrop;

class ComposerScene extends InheritedWidget {
  const ComposerScene({super.key, required this.source, required super.child});
  final GlobalKey source;
  @override
  bool updateShouldNotify(ComposerScene oldWidget) =>
      oldWidget.source != source;
}

class ComposerMenuHost extends StatefulWidget {
  const ComposerMenuHost({super.key, required this.canPop,
    required this.onPopInvokedWithResult, required this.child});
  final bool canPop;
  final PopInvokedWithResultCallback<void> onPopInvokedWithResult;
  final Widget child;

  // A modal menu repaints its trigger in the sheet's content layer. Only
  // retain the header lenses, never the menu's own sample or its animation.
  static Widget header(Widget child) => Builder(
    builder: (context) => BackdropSampling(
      paused: context.dependOnInheritedWidgetOfExactType<_MenuCover>()?.active == true ||
          BackdropSampling.pausedOf(context),
      child: child,
    ),
  );

  @override
  State<ComposerMenuHost> createState() => _ComposerMenuHostState();
}

class _ComposerMenuHostState extends State<ComposerMenuHost> {
  liquid.GlassPopoverController? _active, _closing;

  void opened(liquid.GlassPopoverController menu) {
    if (identical(_active, menu)) return;
    _active?.dismissImmediately();
    setState(() {
      _closing = null;
      _active = menu;
    });
  }

  void closed(liquid.GlassPopoverController menu) {
    if (!mounted || !identical(_active, menu)) return;
    setState(() {
      _active = null;
      _closing = menu.isOpen ? menu : null;
    });
    if (_closing != null) {
      menu.dismissed.then((_) {
        if (mounted && identical(_closing, menu)) setState(() => _closing = null);
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: _active == null && widget.canPop,
    onPopInvokedWithResult: (popped, result) {
      final menu = _active;
      if (!popped && menu != null && menu.isOpen) {
        menu.close();
        return;
      }
      widget.onPopInvokedWithResult(popped, result);
    },
    child: _MenuCover(active: _active != null || _closing != null, child: widget.child),
  );
}

class _MenuCover extends InheritedWidget {
  const _MenuCover({required this.active, required super.child});
  final bool active;

  @override
  bool updateShouldNotify(_MenuCover oldWidget) => active != oldWidget.active;
}

class ComposerPopover extends StatefulWidget {
  const ComposerPopover({
    super.key,
    required this.width,
    required this.height,
    required this.trigger,
    required this.content,
    this.controller,
    this.onClose,
    this.opensSheet = false,
    this.sourceHasBackground = false,
    this.left = false,
    this.downward = false,
  });
  final double width;
  final double? height;
  final bool left, downward, opensSheet, sourceHasBackground;
  final liquid.GlassPopoverController? controller;
  final VoidCallback? onClose;
  final Widget Function(BuildContext, VoidCallback) trigger, content;
  @override
  State<ComposerPopover> createState() => _ComposerPopoverState();
}

class _ComposerPopoverState extends State<ComposerPopover> {
  late final _local = liquid.GlassPopoverController();
  final _source = GlobalKey();
  _ComposerMenuHostState? _host;
  liquid.GlassPopoverController? _opened;

  void _release() {
    final menu = _opened;
    final host = _host;
    _opened = null;
    _host = null;
    if (menu == null || host == null) return;
    if (WidgetsBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!menu.isOpen) host.closed(menu);
      });
    } else {
      host.closed(menu);
    }
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller ?? _local;
    final width = widget.width, height = widget.height;
    final media = MediaQuery.of(context);
    final gap =
        MediaQueryData.fromView(View.of(context)).viewInsets.bottom + 12;
    final maxHeight = math.max(58.0, media.size.height - media.padding.top - gap - 76);
    final scene = context.dependOnInheritedWidgetOfExactType<ComposerScene>();
    final sheet = scene == null &&
        NativeBackdrop.enabled &&
        !ui.ImageFilter.isShaderFilterSupported &&
        BackdropLensSampler.hasSheetSource(context);
    final inScene = sheet ||
        (scene != null && Theme.of(context).platform == TargetPlatform.android);
    final panel = MobileChromeButton.aiPanel(context);
    final sampled = sheet ||
        (inScene && NativeBackdrop.enabled &&
            !ui.ImageFilter.isShaderFilterSupported && scene != null);
    final popover = LayoutBuilder(
      builder: (_, bounds) => liquid.GlassPopover(
        controller: controller,
        onOpen: () {
          _opened = controller;
          _host = context.findAncestorStateOfType<_ComposerMenuHostState>();
          _host?.opened(controller);
        },
        alignment: widget.downward
            ? liquid.GlassMenuAlignment.topRight
            : widget.left
            ? liquid.GlassMenuAlignment.bottomLeft
            : liquid.GlassMenuAlignment.bottomRight,
        anchorGap: 9,
        useRootOverlay: true,
        screenPadding: EdgeInsets.fromLTRB(16, 12, 16, gap),
        showTriggerGhost: false,
        sourceBoundsKey: _source,
        sourceHasBackground: widget.sourceHasBackground,
        inScene: inScene,
        enableInteractionGlow: false,
        interactionScale: 1,
        stretch: 0,
        settings: sampled
            ? panel.copyWith(blur: .55, glassColor: panel.glassColor.withValues(alpha: .49))
            : panel,
        popoverWidth: math.min(width, media.size.width - 36),
        popoverHeight: height == null ? null : math.min(height, maxHeight),
        popoverBorderRadius: scene == null ? 26 : height == null ? 23 : math.min(23, height / 3),
        blurRampDuration: inScene ? Duration.zero : const Duration(milliseconds: 135),
        triggerBuilder: (ctx, toggle) => ConstrainedBox(
          key: _source,
          constraints: BoxConstraints(minWidth: bounds.minWidth),
          child: widget.trigger(ctx, toggle),
        ),
        onClose: () {
          _release();
          widget.onClose?.call();
        },
        // A new modal may stop this route's tickers immediately. Its root
        // overlay must be clear before the destination takes over.
        contentBuilder: (context, close) {
          final child = widget.content(context, widget.opensSheet ? controller.dismissImmediately : close);
          return height != null ? child : ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: child,
          );
        },
      ),
    );
    // The root overlay paints above the composer, which itself samples only the timeline.
    return scene == null
        ? popover
        : LocalBackdropScope(source: scene.source, child: popover);
  }
}
