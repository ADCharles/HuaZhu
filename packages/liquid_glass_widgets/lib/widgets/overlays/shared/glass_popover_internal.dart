part of '../glass_popover.dart';

class _GlassPopoverState extends State<GlassPopover>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  // A sheet's nested navigator is part of its backdrop capture. Its own
  // overlay cannot sample the sheet without recursively sampling the menu.
  bool get _useRootOverlay => widget.useRootOverlay;

  final OverlayPortalController _overlayController = OverlayPortalController();

  late final GlassMorphController _morphController;

  /// Drives the live-calibrated iOS 27 `UIPopoverPresentationController`
  /// scale/opacity spring when [GlassPopover.showArrow] is `true`.
  late final AnimationController _arrowController;
  bool _arrowClosing = false;
  bool _reanchorScheduled = false;
  ArrowedPopoverLayout? _arrowLayout;
  final ArrowedPathCache _arrowedPathCache = ArrowedPathCache();

  /// Ramps the backdrop blur from `0` → [GlassPopover.settings]'s blur over the
  /// opening morph, so the expensive full-strength [BackdropFilter] is not paid
  /// on the cheap early frames (see [GlassPopover.blurRampDuration]).
  ///
  /// Driven independently of [_morphController] so the blur follows a clean,
  /// monotonic ease to full strength instead of wobbling with the morph
  /// spring's underdamped overshoot. Held at `1.0` (full blur, no animation)
  /// when the ramp is disabled or reduced-motion is active.
  late final AnimationController _blurRamp;
  late final Listenable _overlayListenable;

  Size? _triggerSize;
  double? _triggerBorderRadius;
  Offset _triggerGlobalPosition = Offset.zero;
  Offset _triggerOverlayPosition = Offset.zero;
  late final _menuMorph = LiquidumMenuMorph();

  Rect? _visibleSource;
  Widget? _sharedTrigger;

  bool get _sourceMenu =>
      !widget.showTriggerGhost && widget.sourceBoundsKey != null;

  bool get _liquidMenu =>
      _sourceMenu &&
      _visibleSource?.isEmpty == false &&
      !_morphController.disableAnimations &&
      widget.morphSpeed != MorphSpeed.instant;

  // The lens recovers its shape before the keyed child leaves the overlay.
  double get _recoilWeight => _liquidMenu && _morphController.isClosing
      ? const Interval(.06, .38, curve: Curves.easeInOut)
          .transform(_morphController.value.clamp(0.0, 1.0))
      : 1.0;

  // At normal speed the lens resolves from ~225 to ~280 ms. Use spring
  // position so the material stays continuous when a gesture reverses.
  double get _glyphGlassMix {
    if (!_liquidMenu) return 1.0;
    final interval = _morphController.isClosing
        ? const Interval(.0015, .018, curve: Curves.easeInOutSine)
        : const Interval(.005, .10, curve: Curves.easeInOutSine);
    return interval.transform(_morphController.value.clamp(0.0, 1.0));
  }

  // The menu material gives way to bare controls as their foreground resolves.
  double _sourcePhase(double progress, bool empty) {
    if (!_liquidMenu) return progress;
    if (empty && !_bareSource) return 1;
    if (!_morphController.isClosing) {
      return const Interval(0, .215, curve: Curves.easeInOutSine).transform(progress);
    }
    final t = _morphController.phaseElapsedSeconds;
    return 1 - const Interval(.132, .284, curve: Curves.easeOut)
        .transform(t.clamp(0.0, 1.0));
  }

  bool get _glyphSource => widget.sourceForeground != null && _liquidMenu;
  bool get _wholeSource => widget.sourceForeground == null && _liquidMenu;
  bool get _bareSource =>
      _sourceMenu && _visibleSource != null && !widget.sourceHasBackground;

  // The overlay is released at the first spring crossing. Keep only the
  // original button moving after that point, without retaining the barrier.
  late final _returnClock = AnimationController(vsync: this, value: 1);
  Offset _returnTravel = Offset.zero;
  Offset _paintedShift = Offset.zero;
  Offset _openingShift = Offset.zero;
  double _returnStrength = 0;

  ({Offset shift, double scale}) get _sourceMotion {
    if (!_liquidMenu) return (shift: Offset.zero, scale: 1.0);
    final source = _menuSource;
    if (_returnClock.isAnimating) {
      return LiquidumMenuMorph.buttonReturn(
        travel: _returnTravel,
        source: source.size,
        hasBackground: widget.sourceHasBackground,
        seconds: _returnClock.value * LiquidumMenuMorph.returnDuration,
        start: _returnStrength,
        distanceFactor: widget.sourceReturnDistanceFactor,
      );
    }
    final p = _morphController.value.clamp(0.0, 1.0);
    final travel = LiquidumMenuMorph.buttonTravel(
      _restingMenu.center - source.center,
      source.size,
    );
    // A quick reopen starts at the last painted offset.
    final lift = _morphController.isClosing
        ? 0.0
        : p * (1 - p) * widget.sourceReturnDistanceFactor;
    return (
      shift: _openingShift * math.exp(-28 * _morphController.phaseElapsedSeconds)
          + travel * lift,
      scale: 1.0,
    );
  }

  Rect get _menuSource =>
      (_visibleSource ?? (Offset.zero & _triggerSize!)).shift(_triggerOverlayPosition);

  Rect get _restingMenu {
    final size = _triggerSize!;
    final height = _effectivePopoverHeight();
    return Rect.fromLTWH(
      _triggerOverlayPosition.dx +
          (1 + _morphAlignment.x) * (size.width - widget.popoverWidth) / 2 +
          _horizontalOffset,
      _triggerOverlayPosition.dy +
          (1 + _morphAlignment.y) * (size.height - height) / 2 +
          _verticalOffset,
      widget.popoverWidth,
      height,
    );
  }

  double _horizontalOffset = 0.0;
  double _verticalOffset = 0.0;

  Alignment _morphAlignment = Alignment.topLeft;

  // Mid-flight interruption C0 continuity state (zero when starting from rest).
  Rect? _lastPlatterRect;
  double? _lastPlatterRadius;
  Offset _platterInterruptCenterDelta = Offset.zero;
  Offset _platterInterruptSizeDelta = Offset.zero;
  double _platterInterruptRadiusDelta = 0.0;

  double _menuOpacity = 0.0;
  double _menuBlur = 0.0;
  double? _interruptOpacity;
  double? _interruptBlur;

  void _resetInterruptState() {
    _menuOpacity = _menuBlur = 0.0;
    _interruptOpacity = _interruptBlur = null;
    _lastPlatterRect = null;
    _lastPlatterRadius = null;
    _platterInterruptCenterDelta = Offset.zero;
    _platterInterruptSizeDelta = Offset.zero;
    _platterInterruptRadiusDelta = 0.0;
  }

  /// Measured intrinsic height of the popover content.
  /// Only used when [widget.popoverHeight] is null.
  double? _measuredContentHeight;

  /// True once the first measurement pass has fired for the current open cycle,
  /// so we never queue a second [postFrameCallback] while the first is still
  /// pending or after measurement has settled.
  bool _contentMeasured = false;

  /// Cached widget subtree from [widget.contentBuilder].
  ///
  /// Set exactly once in [_openPopover] and again in [didUpdateWidget] when the
  /// widget configuration changes while the popover is showing. It is NEVER
  /// mutated inside [build] — that would violate Flutter's purity contract.
  Widget? _cachedContent;

  /// Key used to measure the intrinsic height of the content subtree.
  final GlobalKey _contentKey = GlobalKey();

  /// Guards against stacking multiple post-frame re-measure callbacks when the
  /// live content reports several size changes within one frame.
  bool _remeasureScheduled = false;

  /// Re-measures the live content after it changed size while the popover is
  /// open (e.g. a row growing taller after a state toggle) and grows/shrinks
  /// the popover to match, instead of overflowing the frozen initial height.
  void _scheduleRemeasure() {
    if (_remeasureScheduled || !_contentMeasured) return;
    _remeasureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _remeasureScheduled = false;
      if (!mounted || !_contentMeasured) return;
      final renderBox =
          _contentKey.currentContext?.findRenderObject() as RenderBox?;
      if (renderBox == null || !renderBox.hasSize) return;
      final newHeight = renderBox.size.height;
      if (_measuredContentHeight != newHeight) {
        setState(() {
          _measuredContentHeight = newHeight;
          _updatePositionAndClamping();
        });
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Alignment helper
  // ---------------------------------------------------------------------------

  Alignment? _getAlignment(GlassMenuAlignment align) {
    switch (align) {
      case GlassMenuAlignment.none:
        return null;
      case GlassMenuAlignment.topLeft:
        return Alignment.topLeft;
      case GlassMenuAlignment.topCenter:
        return Alignment.topCenter;
      case GlassMenuAlignment.topRight:
        return Alignment.topRight;
      case GlassMenuAlignment.centerLeft:
        return Alignment.centerLeft;
      case GlassMenuAlignment.center:
        return Alignment.center;
      case GlassMenuAlignment.centerRight:
        return Alignment.centerRight;
      case GlassMenuAlignment.bottomLeft:
        return Alignment.bottomLeft;
      case GlassMenuAlignment.bottomCenter:
        return Alignment.bottomCenter;
      case GlassMenuAlignment.bottomRight:
        return Alignment.bottomRight;
    }
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller?._attach(this);
    _blurRamp = AnimationController(
      vsync: this,
      // A valid non-zero duration for the controller even when the ramp is
      // disabled (Duration.zero) — in that case it is never driven, just held
      // at full. The real duration is (re)applied in [_startMorphOpen].
      duration: widget.blurRampDuration > Duration.zero
          ? widget.blurRampDuration
          : const Duration(milliseconds: 260),
      // Start full so any paint before the first open (or a disabled ramp) is
      // never under-blurred; [_startMorphOpen] forces it back to 0 on open.
      value: 1.0,
    );
    _morphController = GlassMorphController(
      vsync: this,
      speed: widget.morphSpeed,
    )
      ..anchoredMenu = !widget.showTriggerGhost
      ..sourceMenu = _sourceMenu
      ..verticalOnlyRecoil = true;
    _arrowController = AnimationController.unbounded(
      vsync: this,
      value: 0.0,
    );
    _arrowController.addStatusListener(_handleArrowAnimationStatus);
    _overlayListenable = Listenable.merge([
      _morphController.animation,
      _returnClock,
      _arrowController,
      _blurRamp,
    ]);
    _morphController.addListener(_finishMorphClose);
  }

  void _finishMorphClose() {
    if (!mounted || widget.showArrow || !_overlayController.isShowing ||
        !_contentMeasured || _morphController.isShowing ||
        _morphController.status == AnimationStatus.forward) {
      return;
    }
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _finishMorphClose());
      return;
    }
    _hideOverlay();
    _morphController.reset();
    _blurRamp.value = 0.0;
    _resetInterruptState();
    setState(() {
      _horizontalOffset = 0.0;
      _verticalOffset = 0.0;
      _measuredContentHeight = null;
      _contentMeasured = false;
      _cachedContent = null;
    });
  }

  List<ModalRoute<dynamic>> _routes = const <ModalRoute<dynamic>>[];

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller?._detach(this);
    _removeRouteListeners();
    _routes = const [];
    _arrowController
      ..removeStatusListener(_handleArrowAnimationStatus)
      ..dispose();
    _blurRamp.dispose();
    _returnClock.dispose();
    _morphController.dispose();
    super.dispose();
  }

  SpringDescription _arrowSpring({required bool closing}) =>
      arrowedPopoverSpring(closing: closing, speed: widget.morphSpeed);

  void _handleArrowAnimationStatus(AnimationStatus status) {
    if (!widget.showArrow || !_arrowClosing || !_overlayController.isShowing) {
      return;
    }
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _finishArrowClose();
    }
  }

  void _finishArrowClose() {
    if (!mounted || !_overlayController.isShowing) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && _arrowClosing && _overlayController.isShowing) {
          _finishArrowClose();
        }
      });
      return;
    }
    _hideOverlay();
    _arrowController.stop();
    _arrowController.value = 0.0;
    _arrowClosing = false;
    _arrowLayout = null;
    _blurRamp.value = 0.0;
    _resetInterruptState();
    setState(() {
      _horizontalOffset = 0.0;
      _verticalOffset = 0.0;
      _measuredContentHeight = null;
      _contentMeasured = false;
      _cachedContent = null;
    });
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (!widget.showArrow ||
        !_overlayController.isShowing ||
        !_contentMeasured ||
        _arrowClosing ||
        _reanchorScheduled) {
      return;
    }
    _reanchorScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reanchorScheduled = false;
      if (!mounted ||
          !widget.showArrow ||
          !_overlayController.isShowing ||
          !_contentMeasured ||
          _arrowClosing) {
        return;
      }
      final renderBox = context.findRenderObject() as RenderBox?;
      if (renderBox == null || !renderBox.hasSize) return;
      final newSize = renderBox.size;
      final newGlobal = renderBox.localToGlobal(Offset.zero);
      final overlay = Overlay.maybeOf(context, rootOverlay: _useRootOverlay);
      final overlayBox = overlay?.context.findRenderObject() as RenderBox?;
      final newOverlay = overlayBox != null
          ? renderBox.localToGlobal(Offset.zero, ancestor: overlayBox)
          : newGlobal;
      final prevLayout = _arrowLayout;
      final prevGlobal = _triggerGlobalPosition;
      final prevOverlay = _triggerOverlayPosition;
      _triggerSize = newSize;
      _triggerBorderRadius = newSize.shortestSide / 2.0;
      _triggerGlobalPosition = newGlobal;
      _triggerOverlayPosition = newOverlay;
      _updatePositionAndClamping();
      if (_arrowLayout != prevLayout ||
          _triggerGlobalPosition != prevGlobal ||
          _triggerOverlayPosition != prevOverlay) {
        setState(() {});
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Sync the reduced-motion accessibility flag to the morph controller.
    _morphController.setDisableAnimations(
      GlassAccessibilityData.of(context).reduceMotion,
    );
    _updateRouteListener();
  }

  List<ModalRoute<dynamic>> _findAncestorRoutes() {
    final routes = <ModalRoute<dynamic>>[];
    final visited = <ModalRoute<dynamic>>{};
    ModalRoute<dynamic>? route = ModalRoute.of(context);
    while (route != null && visited.add(route)) {
      routes.add(route);
      final nav = route.navigator;
      if (nav == null || !nav.mounted) break;
      route = ModalRoute.of(nav.context);
    }
    return routes;
  }

  void _updateRouteListener() {
    final currentRoutes = _findAncestorRoutes();
    if (!_routesEqual(_routes, currentRoutes)) {
      _removeRouteListeners();
      _routes = currentRoutes;
      _addRouteListeners();
    }
  }

  static bool _routesEqual(
    List<ModalRoute<dynamic>> a,
    List<ModalRoute<dynamic>> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _addRouteListeners() {
    for (final route in _routes) {
      route.secondaryAnimation
          ?.addStatusListener(_handleSecondaryAnimationStatus);
      route.animation?.addStatusListener(_handlePrimaryAnimationStatus);
    }
  }

  void _removeRouteListeners() {
    for (final route in _routes) {
      route.secondaryAnimation
          ?.removeStatusListener(_handleSecondaryAnimationStatus);
      route.animation?.removeStatusListener(_handlePrimaryAnimationStatus);
    }
  }

  void _handleSecondaryAnimationStatus(AnimationStatus status) {
    if (!_overlayController.isShowing) return;
    if (status == AnimationStatus.forward) {
      _dismissImmediately();
    }
  }

  void _handlePrimaryAnimationStatus(AnimationStatus status) {
    if (!_overlayController.isShowing) return;
    if (status == AnimationStatus.reverse) {
      _dismissImmediately();
    }
  }

  void _dismissImmediately() {
    if (!_overlayController.isShowing &&
        _morphController.value == 0.0 &&
        _arrowController.value == 0.0) {
      return;
    }
    // Never call hide(), reset(), or setState() synchronously during
    // persistent callbacks (e.g. declarative Navigator.pages / go_router updates).
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _dismissImmediately();
        }
      });
      return;
    }
    final wasClosing =
        widget.showArrow ? _arrowClosing : _morphController.isClosing;
    if (_overlayController.isShowing) {
      _hideOverlay();
    }
    _morphController.reset();
    _arrowController.stop();
    _arrowController.value = 0.0;
    _arrowClosing = false;
    _arrowLayout = null;
    _blurRamp.stop();
    _blurRamp.value = 0.0;
    _resetInterruptState();
    _horizontalOffset = 0.0;
    _verticalOffset = 0.0;
    _measuredContentHeight = null;
    _contentMeasured = false;
    _cachedContent = null;
    if (!wasClosing) {
      widget.onClose?.call();
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(GlassPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    _morphController
      ..anchoredMenu = !widget.showTriggerGhost
      ..sourceMenu = _sourceMenu;
    if (!identical(widget.controller, oldWidget.controller)) {
      oldWidget.controller?._detach(this);
      widget.controller?._attach(this);
    }
    // If the popover is showing and the widget configuration changed, refresh
    // the cached content tree so the user sees up-to-date data. This is the
    // correct lifecycle hook — never do this inside build().
    if (_overlayController.isShowing &&
        (oldWidget.contentBuilder != widget.contentBuilder ||
            oldWidget.popoverWidth != widget.popoverWidth ||
            oldWidget.popoverHeight != widget.popoverHeight)) {
      setState(() {
        _cachedContent = widget.contentBuilder(context, _closePopover);
        if (_contentMeasured) {
          _updatePositionAndClamping();
        }
      });
    } else if (_overlayController.isShowing &&
        _contentMeasured &&
        (oldWidget.showArrow != widget.showArrow ||
            oldWidget.arrowEdge != widget.arrowEdge ||
            oldWidget.popoverBorderRadius != widget.popoverBorderRadius ||
            oldWidget.screenPadding != widget.screenPadding ||
            oldWidget.anchorGap != widget.anchorGap ||
            oldWidget.autoAdjustToScreen != widget.autoAdjustToScreen)) {
      if (oldWidget.showArrow != widget.showArrow) {
        if (widget.showArrow) {
          _arrowClosing = _morphController.isClosing;
          _arrowController.value = _morphController.value.clamp(0.0, 1.0);
        } else {
          _arrowController.stop();
          _arrowClosing = false;
        }
      }
      setState(() {
        _updatePositionAndClamping();
      });
    }
    if (oldWidget.morphSpeed != widget.morphSpeed) {
      _morphController.speed = widget.morphSpeed;
    }
    // If the blur ramp params changed while a ramp is actively running, apply
    // the new duration immediately so the current cycle uses it. The new curve
    // is picked up automatically on the next _blurFactor read (it reads
    // widget.blurRampCurve directly). No restart needed — the controller
    // continues from its current value with the updated duration.
    if (oldWidget.blurRampDuration != widget.blurRampDuration ||
        oldWidget.blurRampCurve != widget.blurRampCurve) {
      if (_blurRamp.isAnimating) {
        _blurRamp.duration = widget.blurRampDuration > Duration.zero
            ? widget.blurRampDuration
            : const Duration(milliseconds: 260);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    // Mirror the GlassMenu structure exactly:
    //   AnimatedBuilder (top-level, no render object) →
    //     builder returns Stack([trigger, OverlayPortal])
    //
    // This matters for _openPopover(): context.findRenderObject() traverses
    // down from the GlassPopover element. Because AnimatedBuilder has NO render
    // object, it keeps descending into the builder's returned Stack. That Stack
    // is always sized to the trigger button, so localToGlobal(Offset.zero) gives
    // the correct global position of the trigger on screen.
    //
    // If we return an outer Stack from build() instead, findRenderObject() stops
    // at the outer Stack, whose origin can be corrupted by the OverlayPortal
    // sibling when the overlay is visible.
    //
    // The trigger is passed as AnimatedBuilder's `child` (not rebuilt inside
    // the builder closure) so it is stable across animation ticks.
    final Widget triggerContent = widget.triggerBuilder != null
        ? widget.triggerBuilder!(context, _togglePopover)
        // A plain trigger (an icon, a text) gets the button role here; its
        // text, if any, merges into this node as the name.
        : Semantics(
            container: true,
            button: true,
            label: widget.semanticLabel,
            child: GestureDetector(
              onTap: _togglePopover,
              child: widget.trigger,
            ),
          );

    return AnimatedBuilder(
      animation: widget.showArrow ? _arrowController :
          _sourceMenu ? _overlayListenable : _morphController.animation,
      builder: (context, child) {
        if (widget.showArrow) {
          // Live iOS 27 UIPopoverPresentationController keeps the anchor
          // trigger visible and stationary while the arrowed popover springs
          // out of its arrow tip.
          final isPopoverBlocking = _overlayController.isShowing &&
              !_arrowClosing &&
              _arrowController.value > 0.8;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              isPopoverBlocking
                  ? IgnorePointer(
                      ignoring: true,
                      child: child,
                    )
                  : child ?? const SizedBox.shrink(),
              OverlayPortal(
                controller: _overlayController,
                overlayLocation: _useRootOverlay
                    ? OverlayChildLocation.rootOverlay
                    : OverlayChildLocation.nearestOverlay,
                overlayChildBuilder: _buildMorphingOverlay,
              ),
            ],
          );
        }

        final rawValue = _morphController.value;
        final clampedValue = rawValue.clamp(0.0, 1.0);

        // Block trigger taps while the popover is meaningfully open (not closing).
        final isPopoverBlocking = _overlayController.isShowing &&
            !_morphController.isClosing &&
            rawValue > 0.8;

        final effectiveQuality = GlassThemeHelpers.resolveQuality(
          context,
          widgetQuality: widget.quality,
          fallback: GlassThemeHelpers.nativeStyleQuality(context),
        );
        final isPremiumQuality = effectiveQuality == GlassQuality.premium &&
            !widget.platformViewBackdrop;

        final tw = _triggerSize?.width ?? 44.0;
        final th = _triggerSize?.height ?? 44.0;
        final compactCore = math.min(tw, th);

        final LiquidMorphState? liveState = (widget.showTriggerGhost &&
                _overlayController.isShowing &&
                _contentMeasured)
            ? _computeCurrentMorphState(tw: tw, th: th)
            : null;

        // Strictly binary trigger opacity (0.0 or 1.0) — never fractional, so
        // no offscreen saveLayer is ever pushed above a live BackdropFilter.
        // On premium close, Blob A carries the full 0..~283ms SDF capsule merge
        // until !isPlatterActive; on non-premium close (where Blob A is
        // suppressed), the real trigger swaps back in once clampedValue <= 0.14
        // (when triggerWidthProgress >= 0.88 and platterOpacity dissolves).
        final bool hideTrigger = widget.showTriggerGhost &&
            liveState != null &&
            liveState.isPlatterActive &&
            (_morphController.isClosing
                ? (isPremiumQuality || clampedValue > 0.14)
                : (isPremiumQuality || clampedValue > 0.12));
        final double triggerOpacity = hideTrigger ? 0.0 : 1.0;

        // Parallel close recoil (~183ms peak) and tactile impact compression,
        // plus centered horizontal width splash (~398ms peak) on wide triggers.
        final double pushDx = (widget.showTriggerGhost &&
                liveState != null &&
                _morphController.isClosing)
            ? liveState.triggerPushDx
            : 0.0;
        final double pushDy = (widget.showTriggerGhost &&
                liveState != null &&
                _morphController.isClosing)
            ? liveState.triggerPushDy
            : 0.0;
        final double impactScale = (widget.showTriggerGhost &&
                liveState != null &&
                _morphController.isClosing)
            ? liveState.triggerImpactScale
            : 1.0;
        final double widthRatio = (widget.showTriggerGhost &&
                liveState != null &&
                _morphController.isClosing &&
                !hideTrigger &&
                tw > th * 1.15)
            ? ((compactCore +
                        (tw - compactCore) * liveState.triggerWidthProgress) /
                    tw)
                .clamp(0.90, 1.04)
            : 1.0;
        final double scaleX = tw > th * 1.15
            ? (impactScale * widthRatio).clamp(0.90, 1.04)
            : impactScale * widthRatio;
        final double scaleY = impactScale;

        final outer = GlassMaterializeScope.maybeOf(context);

        final bool hasTransform =
            pushDx != 0.0 || pushDy != 0.0 || scaleX != 1.0 || scaleY != 1.0;

        if (widget.sourceBoundsKey != null) {
          final travelling = _overlayController.isShowing && _contentMeasured &&
              _visibleSource != null && rawValue > 0 && !_morphController.hasHandedOff;
          _sharedTrigger = child;
          _paintedShift = _sourceMotion.shift;
          return Stack(clipBehavior: Clip.none, children: [
            if (widget.sourceForeground != null)
              IgnorePointer(
                ignoring: travelling,
                child: Transform.translate(
                  offset: _paintedShift,
                  child: Opacity(
                    opacity: travelling ? 1 - _glyphGlassMix : 1,
                    child: child,
                  ),
                ),
              )
            else if (travelling)
              SizedBox.fromSize(size: _triggerSize)
            else if (_sourceMenu)
              Transform.translate(offset: _paintedShift, child: child)
            else
              child!,
            OverlayPortal(
              controller: _overlayController,
              overlayLocation: _useRootOverlay
                  ? OverlayChildLocation.rootOverlay
                  : OverlayChildLocation.nearestOverlay,
              overlayChildBuilder: _buildMorphingOverlay,
            ),
          ]);
        }
        Widget triggerWidget = Opacity(
          opacity: triggerOpacity,
          child: GlassMaterializeScope(
            glassProgress: triggerOpacity * (outer?.glassProgress ?? 1.0),
            contentOpacity: outer?.contentOpacity ?? 1.0,
            contentSigma: outer?.contentSigma ?? 0.0,
            child: IgnorePointer(
              ignoring: isPopoverBlocking,
              child: child, // triggerContent
            ),
          ),
        );

        if (scaleX != 1.0 || scaleY != 1.0) {
          triggerWidget = Transform.scale(
            scaleX: scaleX,
            scaleY: scaleY,
            alignment: Alignment.center,
            child: triggerWidget,
          );
        }

        if (pushDx != 0.0 || pushDy != 0.0) {
          triggerWidget = Transform.translate(
            offset: Offset(pushDx, pushDy),
            child: triggerWidget,
          );
        }

        return Stack(
          clipBehavior: Clip.none,
          children: [
            // ── Trigger ────────────────────────────────────────────────────
            // Only apply Transform/Opacity/IgnorePointer layers when actually needed
            // to prevent unnecessary compositing layers that cause BackdropFilter
            // flickering (Premium quality) during scroll.
            hasTransform
                ? triggerWidget
                : triggerOpacity < 1.0
                    ? triggerWidget
                    : isPopoverBlocking
                        ? IgnorePointer(
                            ignoring: true,
                            child: child,
                          )
                        : child ??
                            const SizedBox
                                .shrink(), // Raw trigger when completely idle

            // ── Overlay portal ─────────────────────────────────────────────
            OverlayPortal(
              controller: _overlayController,
              overlayLocation: _useRootOverlay
                  ? OverlayChildLocation.rootOverlay
                  : OverlayChildLocation.nearestOverlay,
              overlayChildBuilder: _buildMorphingOverlay,
            ),
          ],
        );
      },
      child: triggerContent,
    );
  }

  // ---------------------------------------------------------------------------
  // Popover open / close
  // ---------------------------------------------------------------------------

  void _togglePopover() {
    if (widget.showArrow) {
      if (_overlayController.isShowing &&
          !_arrowClosing &&
          _arrowController.value > 0.1) {
        _closePopover();
      } else {
        _openPopover();
      }
      return;
    }
    if (_overlayController.isShowing &&
        !_morphController.isClosing &&
        _morphController.value > 0.1) {
      _closePopover();
    } else {
      _openPopover();
    }
  }

  // ---------------------------------------------------------------------------
  // Blur ramp (see GlassPopover.blurRampDuration)
  // ---------------------------------------------------------------------------

  /// Whether the backdrop-blur ramp should run for this open cycle. Disabled
  /// when the caller opts out ([GlassPopover.blurRampDuration] == zero) or when
  /// reduced-motion is active — in both cases the blur is shown at full
  /// strength immediately.
  bool get _blurRampEnabled =>
      !_morphController.anchoredMenu &&
      widget.blurRampDuration > Duration.zero &&
      !_morphController.disableAnimations;

  /// The current fraction (`0` → `1`) of [GlassPopover.settings]'s blur to
  /// apply this frame. `1.0` means full strength.
  double get _blurFactor {
    if (!_blurRampEnabled) return 1.0;
    return widget.blurRampCurve.transform(_blurRamp.value.clamp(0.0, 1.0));
  }

  /// Launches the morph and, in lock-step, the blur ramp. Called at every point
  /// the morph actually starts opening (immediately for fixed-height popovers,
  /// or after the intrinsic-height measurement pass).
  void _startMorphOpen() {
    final bool hasPrev = _overlayController.isShowing &&
        _morphController.isShowing &&
        _lastPlatterRect != null &&
        _morphController.value > 0.005 &&
        (_morphController.value < 0.995 || !widget.showTriggerGhost);
    final Rect? prevRect = hasPrev ? _lastPlatterRect : null;
    final double? prevRadius = hasPrev ? _lastPlatterRadius : null;
    _interruptOpacity = hasPrev ? _menuOpacity : null;
    _interruptBlur = hasPrev ? _menuBlur : null;

    if (_morphController.anchoredMenu && !_liquidMenu) {
      _menuMorph.start(
        source: _menuSource,
        menu: _restingMenu,
        closing: false,
        reversing: hasPrev && _morphController.animation.isAnimating,
      );
    }
    _openingShift = _sourceMotion.shift;
    _returnClock.stop();
    _morphController.open();
    if (prevRect != null) {
      final nextBase = _computeBasePopoverGeometry();
      if (nextBase != null) {
        _platterInterruptCenterDelta = prevRect.center - nextBase.rect.center;
        _platterInterruptSizeDelta = Offset(
          prevRect.width - nextBase.rect.width,
          prevRect.height - nextBase.rect.height,
        );
        _platterInterruptRadiusDelta =
            (prevRadius ?? nextBase.radius) - nextBase.radius;
      }
    } else {
      _platterInterruptCenterDelta = Offset.zero;
      _platterInterruptSizeDelta = Offset.zero;
      _platterInterruptRadiusDelta = 0.0;
    }

    if (_blurRampEnabled) {
      _blurRamp.duration = widget.blurRampDuration;
      if (hasPrev) {
        // Mid-close reversal: continue ramping from the frozen blur value
        // instead of snapping back to 0.0 while the platter is still large.
        _blurRamp.forward();
      } else {
        _blurRamp.forward(from: 0.0);
      }
    } else {
      // No ramp — show the blur at full strength from the first painted frame.
      _blurRamp.value = 1.0;
    }
  }

  void _startArrowOpen() {
    final bool wasMidFlight =
        _overlayController.isShowing && _arrowController.value > 0.005;
    _arrowClosing = false;
    if (_morphController.disableAnimations ||
        widget.morphSpeed == MorphSpeed.instant) {
      _arrowController.stop();
      _arrowController.value = 1.0;
    } else {
      final simulation = SpringSimulation(
        _arrowSpring(closing: false),
        _arrowController.value,
        1.0,
        _arrowController.velocity,
      );
      _arrowController.animateWith(simulation);
    }

    if (_blurRampEnabled) {
      _blurRamp.duration = widget.blurRampDuration;
      if (wasMidFlight) {
        _blurRamp.forward();
      } else {
        _blurRamp.forward(from: 0.0);
      }
    } else {
      _blurRamp.value = 1.0;
    }
  }

  void _hideOverlay() {
    _overlayController.hide();
    widget.controller?._didHide(this);
  }

  // During a route transition the host keeps moving after the tap. The keyed
  // content is in the overlay by now, so measure its original layout slot.
  void _trackReturnSlot() {
    if (!mounted || !_overlayController.isShowing || !_liquidMenu ||
        !_morphController.isClosing) return;
    final box = context.findRenderObject();
    final overlay = Overlay.maybeOf(context, rootOverlay: _useRootOverlay);
    final root = overlay?.context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize ||
        root is! RenderBox || !root.attached) return;
    final slot = box.localToGlobal(Offset.zero, ancestor: root);
    final delta = slot - _triggerOverlayPosition;
    if (!slot.isFinite || delta.distanceSquared < .0001) return;
    setState(() {
      _triggerGlobalPosition = box.localToGlobal(Offset.zero);
      _triggerOverlayPosition = slot;
      // Keep the presented menu fixed while updating its return destination.
      _horizontalOffset -= delta.dx;
      _verticalOffset -= delta.dy;
    });
    SchedulerBinding.instance.addPostFrameCallback((_) => _trackReturnSlot());
  }

  void _closePopover() {
    if (widget.showArrow) {
      if (!mounted || !_overlayController.isShowing || _arrowClosing) {
        return;
      }
      if (!_contentMeasured) {
        _hideOverlay();
        _arrowController.stop();
        _arrowController.value = 0.0;
        _arrowClosing = false;
        _arrowLayout = null;
        _blurRamp.stop();
        _blurRamp.value = 0.0;
        _resetInterruptState();
        _horizontalOffset = 0.0;
        _verticalOffset = 0.0;
        _measuredContentHeight = null;
        _cachedContent = null;
        widget.onClose?.call();
        setState(() {});
        return;
      }
      _arrowClosing = true;
      _blurRamp.stop();
      widget.onClose?.call();
      if (_morphController.disableAnimations ||
          widget.morphSpeed == MorphSpeed.instant) {
        _finishArrowClose();
      } else {
        final simulation = SpringSimulation(
          _arrowSpring(closing: true),
          _arrowController.value,
          0.0,
          _arrowController.velocity,
        );
        _arrowController.animateWith(simulation);
      }
      return;
    }
    if (!mounted ||
        !_overlayController.isShowing ||
        _morphController.isClosing) {
      return;
    }
    // If close() is called before the intrinsic-height Offstage measurement
    // pass finishes (e.g. open() followed immediately by close() in the same
    // frame), cancel the pending open cleanly instead of entering a close
    // morph that cannot settle to hide().
    if (!_contentMeasured) {
      _hideOverlay();
      _blurRamp.stop();
      _blurRamp.value = 0.0;
      _resetInterruptState();
      _horizontalOffset = 0.0;
      _verticalOffset = 0.0;
      _measuredContentHeight = null;
      _cachedContent = null;
      widget.onClose?.call();
      setState(() {});
      return;
    }
    final bool hasPrev = _morphController.isShowing &&
        _lastPlatterRect != null &&
        _morphController.value > 0.005 &&
        (_morphController.value < 0.995 || !widget.showTriggerGhost);
    final Rect? prevRect = hasPrev ? _lastPlatterRect : null;
    final double? prevRadius = hasPrev ? _lastPlatterRadius : null;

    // Freeze the blur where it is for the collapse. Ramping it back down here
    // would race the morph and read as the blur "popping off" while the blob is
    // still visibly shrinking; holding it keeps the close visually coherent.
    // It is reset to 0 when the overlay finally hides (see the initState
    // listener), so the next open still ramps from sharp.
    _interruptOpacity = hasPrev ? _menuOpacity : null;
    _interruptBlur = hasPrev ? _menuBlur : null;
    _blurRamp.stop();
    if (_morphController.anchoredMenu && !_liquidMenu) {
      _menuMorph.start(
        source: _menuSource,
        menu: _restingMenu,
        closing: true,
        reversing: hasPrev && _morphController.animation.isAnimating,
      );
    }
    if (_liquidMenu) {
      _returnTravel = _restingMenu.center - _menuSource.center;
      _returnStrength = _morphController.value.clamp(0.0, 1.0);
      _openingShift = Offset.zero;
      _returnClock.duration = Duration(microseconds:
          (LiquidumMenuMorph.returnDuration * Duration.microsecondsPerSecond /
              _morphController.speedMultiplier).round());
      _returnClock.forward(from: 0);
    }
    _morphController.close();
    if (_liquidMenu) {
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        SchedulerBinding.instance.addPostFrameCallback((_) => _trackReturnSlot());
      } else {
        _trackReturnSlot();
      }
    }
    if (prevRect != null) {
      final nextBase = _computeBasePopoverGeometry();
      if (nextBase != null) {
        _platterInterruptCenterDelta = prevRect.center - nextBase.rect.center;
        _platterInterruptSizeDelta = Offset(
          prevRect.width - nextBase.rect.width,
          prevRect.height - nextBase.rect.height,
        );
        _platterInterruptRadiusDelta =
            (prevRadius ?? nextBase.radius) - nextBase.radius;
      }
    } else {
      _platterInterruptCenterDelta = Offset.zero;
      _platterInterruptSizeDelta = Offset.zero;
      _platterInterruptRadiusDelta = 0.0;
    }
    widget.onClose?.call();
  }

  void _openPopover() {
    final bool isClosing =
        widget.showArrow ? _arrowClosing : _morphController.isClosing;
    if (!mounted || (_overlayController.isShowing && !isClosing)) {
      return;
    }
    _updateRouteListener();
    // context.findRenderObject() works correctly here because build() returns
    // AnimatedBuilder at the top level. AnimatedBuilder has no render object of
    // its own, so the traversal descends into the builder's returned Stack,
    // which is always sized to the trigger button. localToGlobal therefore gives
    // the trigger's actual screen position.
    final renderBox = context.findRenderObject() as RenderBox?;

    if (renderBox == null || !renderBox.hasSize) return;

    if (!_overlayController.isShowing) {
      final source = widget.sourceBoundsKey?.currentContext?.findRenderObject();
      // Press feedback scales around the center. Using its painted corner
      // with the unscaled size would move the return point by half the growth.
      _visibleSource = source is RenderBox && source.hasSize
          ? Rect.fromCenter(
              center: source.localToGlobal(
                source.size.center(Offset.zero),
                ancestor: renderBox,
              ) - _paintedShift,
              width: source.size.width,
              height: source.size.height,
            )
          : null;
    }
    _triggerSize = renderBox.size;
    _triggerBorderRadius = _triggerSize!.shortestSide / 2.0;
    _triggerGlobalPosition = renderBox.localToGlobal(Offset.zero);
    final overlay = Overlay.maybeOf(context, rootOverlay: _useRootOverlay);
    final overlayBox = overlay?.context.findRenderObject() as RenderBox?;
    _triggerOverlayPosition = overlayBox != null
        ? renderBox.localToGlobal(Offset.zero, ancestor: overlayBox)
        : _triggerGlobalPosition;

    // Build the content widget exactly once for this open cycle. All
    // subsequent frames read _cachedContent; didUpdateWidget refreshes it
    // if the parent rebuilds with changed props while the popover is open.
    _cachedContent = widget.contentBuilder(context, _closePopover);

    // If popoverHeight is explicitly provided (or we are reversing a live
    // mid-close morph whose intrinsic height was already measured), skip the
    // Offstage pass so mid-morph reopen stays C0-continuous.
    _contentMeasured = widget.popoverHeight != null ||
        (_overlayController.isShowing && _measuredContentHeight != null);

    setState(() {
      if (_contentMeasured) {
        _updatePositionAndClamping();
      }
      if (!_overlayController.isShowing) {
        _overlayController.show();
      }
    });

    if (_contentMeasured) {
      if (widget.showArrow) {
        _startArrowOpen();
      } else {
        _startMorphOpen();
      }
    }
    widget.onOpen?.call();
  }

  // ---------------------------------------------------------------------------
  // Layout helpers
  // ---------------------------------------------------------------------------

  /// Returns the maximum height the popover may occupy, bounded by the
  /// safe-area-inset screen height.
  ///
  /// Falls back to a finite sentinel (800 dp) instead of [double.infinity]
  /// so downstream lerp / arithmetic never yields NaN or Infinity when
  /// [MediaQuery] is unavailable (e.g. in some test environments).
  Size? get _viewportSize {
    if (widget.anchorGap == null) return MediaQuery.maybeSizeOf(context);
    // localToGlobal reports view coordinates, even under a scaled MediaQuery.
    final view = View.of(context);
    return view.physicalSize / view.devicePixelRatio;
  }

  double _getMaxPopoverHeight([EdgeInsets? precomputedPadding]) {
    final screenSize = _viewportSize;
    if (screenSize == null) return 800.0;

    final screenHeight = screenSize.height;
    final insets = precomputedPadding ?? _viewInsets();
    final double safeTop = widget.screenPadding.top + insets.top;
    final double safeBottom = widget.screenPadding.bottom + insets.bottom;
    final double arrowReserve = widget.showArrow
        ? LiquidArrowedRoundedSuperellipse.defaultArrowHeight
        : 0.0;
    return math.max(0.0, screenHeight - safeTop - safeBottom - arrowReserve);
  }

  /// Computes [EdgeInsets] from the platform view padding once so callers
  /// that need both max-height and edge clamping share the same values.
  EdgeInsets _viewInsets() {
    final flutterView = View.of(context);
    return EdgeInsets.fromViewPadding(
        flutterView.padding, flutterView.devicePixelRatio);
  }

  double _effectivePopoverHeight([EdgeInsets? precomputedPadding]) {
    if (widget.popoverHeight != null) return widget.popoverHeight!;
    final maxH = _getMaxPopoverHeight(precomputedPadding);
    // By the time the morph animation uses this value, _measuredContentHeight
    // is guaranteed to be populated via the Offstage measurement pass.
    return math.min(_measuredContentHeight ?? 0.0, maxH);
  }

  /// Recomputes [_morphAlignment], [_horizontalOffset], and [_verticalOffset]
  /// from the current trigger geometry and screen metrics.
  ///
  /// Must only be called when [_triggerSize] is non-null.
  /// Safe to call inside a [setState] callback; it only mutates fields and
  /// never calls [setState] itself.
  LiquidMorphState _computeCurrentMorphState({
    required double tw,
    required double th,
    double? precomputedPopoverHeight,
  }) {
    final compactCore = math.min(tw, th);
    final popoverWidth = widget.popoverWidth;
    final popoverHeight = precomputedPopoverHeight ?? _effectivePopoverHeight();
    final travelDx =
        -_morphAlignment.x * (popoverWidth - tw) * 0.5 + _horizontalOffset;
    final travelDy =
        -_morphAlignment.y * (popoverHeight - th) * 0.5 + _verticalOffset;
    final scaleDelta = LiquidMorphPhysics.computeScaleDelta(
      sourceSize: Size(compactCore, compactCore),
      targetSize: Size(popoverWidth, math.max(1.0, popoverHeight)),
    );
    return _morphController.computeState(
      finalDx: travelDx,
      finalDy: travelDy,
      scaleDelta: scaleDelta,
      adaptiveDamping: true,
    );
  }

  void _updatePositionAndClamping() {
    if (_triggerSize == null) return;

    final position = _triggerGlobalPosition;
    final tw = _triggerSize!.width;
    final th = _triggerSize!.height;
    final triggerCenterX = position.dx + tw * 0.5;
    final screenSize = _viewportSize;
    final screenWidth = screenSize?.width ?? double.infinity;
    final screenHeight = screenSize?.height ?? double.infinity;

    // Compute view insets once and share between max-height and clamping.
    final insets = _viewInsets();
    final popoverHeight = _effectivePopoverHeight(insets);

    if (widget.showArrow) {
      final textDirection =
          Directionality.maybeOf(context) ?? TextDirection.ltr;
      _arrowLayout = computeArrowedPopoverLayout(
        anchorRect: position & _triggerSize!,
        bodySize: Size(widget.popoverWidth, math.max(1.0, popoverHeight)),
        screenSize: Size(screenWidth, screenHeight),
        safeAreaInsets: insets + widget.screenPadding,
        textDirection: textDirection,
        preferredEdge: widget.arrowEdge,
        autoAdjustToScreen: widget.autoAdjustToScreen,
        cornerRadius: widget.popoverBorderRadius,
      );
      _horizontalOffset = 0.0;
      _verticalOffset = 0.0;
      return;
    }

    // 1. Determine alignment (auto vs. manual)
    final stripAlignment = verticalBarPresentationAlignment(
      context,
      position & _triggerSize!,
    );
    if ((widget.alignment == null ||
            widget.alignment == GlassMenuAlignment.none) &&
        stripAlignment != null) {
      // From iPhone Duo's vertical bar strip: towards the content.
      _morphAlignment = stripAlignment;
    } else if (widget.alignment == null ||
        widget.alignment == GlassMenuAlignment.none) {
      final spaceBelow = screenHeight.isFinite
          ? screenHeight - (position.dy + th)
          : double.infinity;
      final spaceAbove = screenHeight.isFinite ? position.dy : double.infinity;

      final shouldFlipVertical =
          spaceBelow < popoverHeight && spaceAbove > popoverHeight;

      final isHorizontallyCentered = screenWidth.isFinite &&
          (triggerCenterX - screenWidth * 0.5).abs() <=
              math.max(24.0, screenWidth * 0.08);
      final isRightHalf =
          screenWidth.isFinite && triggerCenterX > screenWidth * 0.5;

      if (isHorizontallyCentered) {
        _morphAlignment =
            shouldFlipVertical ? Alignment.bottomCenter : Alignment.topCenter;
      } else {
        _morphAlignment = shouldFlipVertical
            ? (isRightHalf ? Alignment.bottomRight : Alignment.bottomLeft)
            : (isRightHalf ? Alignment.topRight : Alignment.topLeft);
      }
    } else {
      _morphAlignment = _getAlignment(widget.alignment!) ?? Alignment.center;
    }

    // 2. Edge clamping: compute offsets to keep the popover within the safe area
    double hOffset = 0.0;
    double vOffset = 0.0;

    if (widget.autoAdjustToScreen) {
      final double safeTop = widget.screenPadding.top + insets.top;
      final double safeBottom = widget.screenPadding.bottom + insets.bottom;
      // The strip's inset is no bar to a popover opened out of the strip,
      // which natively lies over the item it came from.
      final double safeLeft = widget.screenPadding.left +
          (stripAlignment == null ? insets.left : 0.0);
      final double safeRight = widget.screenPadding.right +
          (stripAlignment == null ? insets.right : 0.0);

      final double targetX = position.dx + (1 + _morphAlignment.x) * tw / 2;
      final double targetY = position.dy + (1 + _morphAlignment.y) * th / 2;
      final double popoverLeft =
          targetX - (1 + _morphAlignment.x) * widget.popoverWidth / 2;
      final double popoverTop =
          targetY - (1 + _morphAlignment.y) * popoverHeight / 2;

      final visible = _visibleSource;
      if (visible != null && widget.anchorGap == null) {
        final origin = visible.shift(position);
        final rtl = Directionality.of(context) == TextDirection.rtl;
        final right = widget.alignment == null ? rtl : _morphAlignment.x > 0;
        final x = right ? origin.right - widget.popoverWidth : origin.left;
        final y = _morphAlignment.y > 0 ? origin.bottom - popoverHeight : origin.top;
        final maxLeft =
            math.max(safeLeft, screenWidth - safeRight - widget.popoverWidth);
        final maxTop =
            math.max(safeTop, screenHeight - safeBottom - popoverHeight);
        _horizontalOffset = x.clamp(safeLeft, maxLeft) - popoverLeft;
        _verticalOffset = y.clamp(safeTop, maxTop) - popoverTop;
        return;
      }

      if (widget.anchorGap case final gap?) {
        final above = position.dy - gap - popoverHeight;
        final below = position.dy + th + gap;
        final maxTop =
            math.max(safeTop, screenHeight - safeBottom - popoverHeight);
        final preferAbove = _morphAlignment.y > 0;
        final goAbove = preferAbove
            ? above >= safeTop || below > maxTop
            : below > maxTop && above >= safeTop;
        vOffset = (goAbove ? above : below).clamp(safeTop, maxTop) - popoverTop;
      }

      // Horizontal
      if (popoverLeft < safeLeft) {
        hOffset = safeLeft - popoverLeft;
      } else if (screenWidth.isFinite &&
          popoverLeft + widget.popoverWidth > screenWidth - safeRight) {
        hOffset =
            (screenWidth - safeRight) - (popoverLeft + widget.popoverWidth);
      }

      // Vertical
      if (widget.anchorGap == null && popoverTop < safeTop) {
        vOffset = safeTop - popoverTop;
      } else if (widget.anchorGap == null &&
          screenHeight.isFinite &&
          popoverTop + popoverHeight > screenHeight - safeBottom) {
        vOffset = (screenHeight - safeBottom) - (popoverTop + popoverHeight);
      }
    }

    _horizontalOffset = hOffset;
    _verticalOffset = vOffset;
  }

  ({
    Rect rect,
    double radius,
    double blobADriftX,
    double blobADriftY,
  })? _computeBasePopoverGeometry([LiquidMorphState? currentState]) {
    if (_triggerSize == null || !_contentMeasured) return null;
    final rawValue = _morphController.value;
    final trigger = _menuSource;
    final tw = trigger.width;
    final th = trigger.height;
    final compactCore = math.min(tw, th);
    final restingRect = _restingMenu;
    final popoverWidth = restingRect.width;
    final popoverHeight = restingRect.height;
    final triggerCenter = trigger.center;
    final triggerCenterX = triggerCenter.dx;
    final triggerCenterY = triggerCenter.dy;
    if (_morphController.anchoredMenu && !_liquidMenu) {
      final frame = _menuMorph.frame(
        source: _menuSource,
        menu: restingRect,
        corner: widget.popoverBorderRadius,
        progress: rawValue,
        seconds: _morphController.phaseElapsedSeconds,
        reduced: _morphController.disableAnimations ||
            widget.morphSpeed == MorphSpeed.instant,
      );
      final source = _menuSource;
      final progress = rawValue.clamp(0.0, 1.0);
      final axis = lerpDouble(source.center.dy, restingRect.center.dy, rawValue)!;
      // Bound the launch spring's lead while the pane still hugs its source.
      final lead = frame.rect.center.dy - axis;
      final allowance = 2 + progress * math.min(32.0, restingRect.height * .15);
      final correction = lead.clamp(-allowance, allowance) - lead;
      return (
        rect: frame.rect.translate(0, correction),
        radius: frame.radius,
        blobADriftX: 0.0,
        blobADriftY: 0.0,
      );
    }
    final travelDx = restingRect.center.dx - triggerCenterX;
    final travelDy = restingRect.center.dy - triggerCenterY;
    final scaleDelta = LiquidMorphPhysics.computeScaleDelta(
      sourceSize: Size(compactCore, compactCore),
      targetSize: Size(popoverWidth, math.max(1.0, popoverHeight)),
    );
    final state = currentState ?? _morphController.computeState(
      finalDx: travelDx,
      finalDy: travelDy,
      scaleDelta: scaleDelta,
      adaptiveDamping: true,
    );
    final effectiveQuality = GlassThemeHelpers.resolveQuality(
      context,
      widgetQuality: widget.quality,
      fallback: GlassThemeHelpers.nativeStyleQuality(context),
    );
    final bool isPremium = !widget.platformViewBackdrop &&
        effectiveQuality == GlassQuality.premium &&
        ImageFilter.isShaderFilterSupported;

    if (_liquidMenu && !_morphController.isClosing) {
      final seconds = _morphController.phaseElapsedSeconds;
      final start = _morphController.openStartProgress;
      final geo = LiquidMorphPhysics.computeOpeningPlatterGeometry(
        originRect: _wholeSource
            ? trigger
            : Rect.fromCenter(
                center: triggerCenter, width: compactCore, height: compactCore,
              ),
        restingRect: restingRect,
        targetRadius: widget.popoverBorderRadius,
        elapsedSeconds: seconds,
        openStartProgress: start,
      );
      final lead = LiquidumMenuMorph.openingLead(seconds, travelDy) * (1 - start);
      final radius = LiquidMorphPhysics.computeOpenCornerRadius(
        currentSize: geo.rect.size,
        restingSize: restingRect.size,
        targetRadius: widget.popoverBorderRadius,
        elapsedSeconds: seconds * 1.18,
        openStartProgress: start,
      );
      final drift = (state.pathT - geo.progress.clamp(0.0, 1.0)) *
          (1.0 - state.anchorScale * 0.65);
      return (
        rect: geo.rect.translate(0, lead),
        radius: radius,
        blobADriftX: (travelDx * drift).clamp(-14.0, 14.0),
        blobADriftY: (travelDy * drift).clamp(-14.0, 14.0),
      );
    }

    if (_morphController.isClosing && (isPremium || _liquidMenu)) {
      final push = _liquidMenu
          ? _sourceMotion.shift
          : Offset(state.triggerPushDx, state.triggerPushDy) * _recoilWeight;
      final closedGeo = LiquidMorphPhysics.computeClosingTeardropGeometry(
        rawValue: rawValue,
        pathT: state.pathT,
        triggerCenter: triggerCenter,
        triggerSize: Size(tw, th),
        restingRect: restingRect,
        targetRadius: widget.popoverBorderRadius,
        effectivePush: push,
        elapsedSeconds: _morphController.phaseElapsedSeconds,
        closeStartProgress: _morphController.closeStartProgress,
        alignX: _morphAlignment.x,
        disableAnimations: _morphController.disableAnimations,
      );
      // The teardrop retains a small core below the pivot. Merge that last
      // lobe into the source before releasing the overlay.
      final progress = rawValue.clamp(0.0, 1.0);
      final landing = _liquidMenu
          ? const Interval(.002, .011, curve: Curves.easeInOutSine)
              .transform(progress)
          : 1.0;
      // The source lens owns the width of a row. Stretching the other lobe
      // to the same width leaves a second capsule beneath the label.
      final body = closedGeo.rect;
      final core = Rect.fromCenter(
        center: trigger.center + push,
        width: compactCore,
        height: compactCore,
      );
      final contour = _liquidMenu
          ? LiquidumMenuMorph.closingContour(
              body: body,
              lens: trigger.shift(push),
              travel: Offset(travelDx, travelDy),
              seconds: _morphController.phaseElapsedSeconds,
              start: _morphController.closeStartProgress,
            )
          : body;
      final radius = contour.height > body.height
          ? math.min(contour.shortestSide * .5,
              closedGeo.borderRadius + (contour.height - body.height) * .5)
          : closedGeo.borderRadius;
      return (
        rect: landing == 1
            ? contour
            : Rect.lerp(_liquidMenu ? core : trigger.shift(push), contour, landing)!,
        radius: lerpDouble(compactCore * .5, radius, landing)!,
        blobADriftX: 0.0,
        blobADriftY: 0.0,
      );
    }

    final double triggerRadius = _triggerBorderRadius ?? (compactCore * 0.5);
    if (_morphController.isClosing) {
      final sizeProgress = ((state.pathT + state.sizeT) * 0.5).clamp(0.0, 1.0);
      final w =
          math.max(1.0, lerpDouble(compactCore, popoverWidth, sizeProgress)!);
      final h =
          math.max(1.0, lerpDouble(compactCore, popoverHeight, sizeProgress)!);
      final closePathT = state.pathT.clamp(0.0, 1.0);
      final recoilCatch = 1.0 - rawValue.clamp(0.0, 1.0);
      final cx = triggerCenterX +
          travelDx * closePathT +
          state.triggerPushDx * recoilCatch;
      final cy = triggerCenterY +
          travelDy * closePathT +
          state.triggerPushDy * recoilCatch;
      final r = LiquidMorphPhysics.computeCornerRadius(
        currentSize: Size(w, h),
        triggerRadius: triggerRadius,
        targetRadius: widget.popoverBorderRadius,
        progress: sizeProgress,
      );
      return (
        rect: Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
        radius: r,
        blobADriftX: 0.0,
        blobADriftY: 0.0,
      );
    }

    final sizeProgress = state.sizeT.clamp(0.0, 1.25);
    final w =
        math.max(1.0, lerpDouble(compactCore, popoverWidth, sizeProgress)!);
    final h =
        math.max(1.0, lerpDouble(compactCore, popoverHeight, sizeProgress)!);
    final detachRelease = 1.0 - state.anchorScale * 0.55;
    final effectivePathT =
        state.sizeT + (state.pathT - state.sizeT) * detachRelease;
    double blobLeft = triggerCenterX + travelDx * effectivePathT - w * 0.5;
    double blobTop = triggerCenterY + travelDy * effectivePathT - h * 0.5;
    final blobADriftX = travelDx *
        (state.pathT - state.sizeT) *
        (1.0 - state.anchorScale) *
        0.35;
    final blobADriftY = travelDy *
        (state.pathT - state.sizeT) *
        (1.0 - state.anchorScale) *
        0.35;

    if (widget.autoAdjustToScreen && state.pathT > 1.0) {
      final screenSize = _viewportSize;
      final screenWidth = screenSize?.width ?? double.infinity;
      final screenHeight = screenSize?.height ?? double.infinity;
      final insets = _viewInsets();
      final overlayOrigin = _triggerGlobalPosition - _triggerOverlayPosition;
      final minOverlayX =
          widget.screenPadding.left + insets.left - overlayOrigin.dx;
      final maxOverlayX = screenWidth.isFinite
          ? screenWidth -
              widget.screenPadding.right -
              insets.right -
              overlayOrigin.dx
          : double.infinity;
      final minOverlayY =
          widget.screenPadding.top + insets.top - overlayOrigin.dy;
      final maxOverlayY = screenHeight.isFinite
          ? screenHeight -
              widget.screenPadding.bottom -
              insets.bottom -
              overlayOrigin.dy
          : double.infinity;
      if (maxOverlayX.isFinite && maxOverlayX - minOverlayX >= w) {
        blobLeft = blobLeft.clamp(minOverlayX, maxOverlayX - w);
      }
      if (maxOverlayY.isFinite && maxOverlayY - minOverlayY >= h) {
        blobTop = blobTop.clamp(minOverlayY, maxOverlayY - h);
      }
    }
    final r = LiquidMorphPhysics.computeCornerRadius(
      currentSize: Size(w, h),
      triggerRadius: triggerRadius,
      targetRadius: widget.popoverBorderRadius,
      progress: sizeProgress.clamp(0.0, 1.0),
    );
    return (
      rect: Rect.fromLTWH(blobLeft, blobTop, w, h),
      radius: r,
      blobADriftX: blobADriftX,
      blobADriftY: blobADriftY,
    );
  }

  // ---------------------------------------------------------------------------
  // Overlay rendering
  // ---------------------------------------------------------------------------

  Widget _buildMorphingOverlay(BuildContext context) {
    if (_triggerSize == null) return const SizedBox.shrink();

    if (!_contentMeasured) {
      // Invisible measurement pass.
      // Renders the content offstage to allow Flutter's layout engine to
      // synchronously calculate its exact intrinsic height before we launch
      // the morph animation on the very next frame.
      return GlassBackdropGroup(
        enabled: false,
        child: Offstage(
          child: OverflowBox(
            alignment: Alignment.center,
            minWidth: widget.popoverWidth,
            maxWidth: widget.popoverWidth,
            minHeight: 0,
            maxHeight: double.infinity,
            child: Builder(builder: (context) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted ||
                    !_overlayController.isShowing ||
                    _contentMeasured ||
                    (widget.showArrow
                        ? _arrowClosing
                        : _morphController.isClosing)) {
                  return;
                }
                final renderBox = _contentKey.currentContext?.findRenderObject()
                    as RenderBox?;
                if (renderBox != null && renderBox.hasSize) {
                  setState(() {
                    _measuredContentHeight = renderBox.size.height;
                    _contentMeasured = true;
                    _updatePositionAndClamping();
                  });
                  if (widget.showArrow) {
                    _startArrowOpen();
                  } else {
                    _startMorphOpen();
                  }
                }
              });
              return SizedBox(
                key: _contentKey,
                width: widget.popoverWidth,
                child: _cachedContent ?? const SizedBox.shrink(),
              );
            }),
          ),
        ),
      );
    }

    if (widget.showArrow) {
      return _buildArrowedOverlay(context);
    }

    // ── Values computed ONCE per overlay build ──────────────────────────────
    // Hoisted outside AnimatedBuilder so they are never recomputed on every
    // animation tick (60 fps).

    final trigger = _menuSource;
    final tw = trigger.width;
    final th = trigger.height;
    final compactCore = math.min(tw, th);
    final destination = _restingMenu;
    final popoverWidth = destination.width;
    final popoverHeight = destination.height;
    final triggerCenterX = trigger.center.dx;
    final triggerCenterY = trigger.center.dy;
    final restingLeft = destination.left;
    final restingTop = destination.top;

    final double travelDx = (restingLeft + popoverWidth * 0.5) - triggerCenterX;
    final double travelDy = (restingTop + popoverHeight * 0.5) - triggerCenterY;

    final double scaleDelta = LiquidMorphPhysics.computeScaleDelta(
      sourceSize: Size(compactCore, compactCore),
      targetSize: Size(popoverWidth, math.max(1.0, popoverHeight)),
    );

    final double contentAlignX = popoverWidth > 0.0
        ? (((triggerCenterX - restingLeft) / popoverWidth) * 2.0 - 1.0)
            .clamp(-1.0, 1.0)
        : _morphAlignment.x;
    final double contentAlignY = popoverHeight > 0.0
        ? (((triggerCenterY - restingTop) / popoverHeight) * 2.0 - 1.0)
            .clamp(-1.0, 1.0)
        : _morphAlignment.y;
    final Alignment contentAnchor = Alignment(contentAlignX, contentAlignY);

    // InheritedWidget lookups — traverses the element tree; must NOT be inside
    // the AnimatedBuilder's builder closure.
    final effectiveQuality = GlassThemeHelpers.resolveQuality(
      context,
      widgetQuality: widget.quality,
      fallback: GlassThemeHelpers.nativeStyleQuality(context),
    );

    final effectiveSettings = GlassThemeHelpers.resolveSettings(
      context,
      explicit: widget.settings,
      fallback: kDefaultArrowPopoverSettings,
      isOverlayPlatter: true,
      quality: effectiveQuality,
    );

    final bool isPremium = !widget.platformViewBackdrop &&
        effectiveQuality == GlassQuality.premium &&
        ImageFilter.isShaderFilterSupported;

    // LiquidGlassBlendGroup requires a LiquidGlassLayer ancestor, which
    // AdaptiveLiquidGlassLayer only mounts for GlassQuality.premium.
    final bool useBlendGroup = effectiveQuality == GlassQuality.premium &&
        !widget.platformViewBackdrop;

    final isDark = GlassTheme.brightnessOf(context) == Brightness.dark;

    // ── Per-frame AnimatedBuilder ────────────────────────────────────────────
    // Listens to BOTH the morph spring and the blur ramp so the backdrop blur
    // repaints as it eases in, independently of where the morph spring is.
    final overlay = AnimatedBuilder(
      animation: _overlayListenable,
      builder: (context, child) {
        final rawValue = _morphController.value;
        final clampedValue = rawValue.clamp(0.0, 1.0);

        final blurFactor = _blurFactor;
        final blurredSettings = blurFactor >= 1.0
            ? effectiveSettings
            : effectiveSettings.copyWith(
                blur: effectiveSettings.blur * blurFactor,
                frost: effectiveSettings.frost * blurFactor,
              );
        final shadowedSettings = widget.sourceShadow == null || clampedValue >= 1
            ? blurredSettings
            : blurredSettings.copyWith(shadow: BoxShadow.lerpList(
                widget.sourceShadow, effectiveSettings.effectiveShadow, clampedValue));
        // A light page can sit below a dark toolbar or vice versa. Follow the
        // same spring position on reversal, before the original button takes over.
        final sourceTint = widget.sourceGlassColor;
        final rampedSettings = sourceTint == null || !_glyphSource || clampedValue >= .30
            ? shadowedSettings
            : shadowedSettings.copyWith(
                glassColor: Color.lerp(
                  sourceTint,
                  shadowedSettings.effectiveGlassColor,
                  const Interval(.02, .30, curve: Curves.easeInOutSine).transform(clampedValue),
                ),
              );

        final state = _morphController.computeState(
          finalDx: travelDx,
          finalDy: travelDy,
          scaleDelta: scaleDelta,
          adaptiveDamping: true,
        );

        final bool showOverlayLayer = !_morphController.isClosing ||
            (_morphController.anchoredMenu
                ? rawValue > 0
                : state.isPlatterActive);

        if (!showOverlayLayer) {
          _lastPlatterRect = null;
          _lastPlatterRadius = null;
          return const SizedBox.shrink();
        }

        final baseGeo = _computeBasePopoverGeometry(state);
        if (baseGeo == null) return const SizedBox.shrink();

        final double interruptDecay =
            (_platterInterruptCenterDelta != Offset.zero ||
                    _platterInterruptSizeDelta != Offset.zero ||
                    _platterInterruptRadiusDelta != 0.0)
                ? math.exp(-22.0 * _morphController.phaseElapsedSeconds) *
                    (_morphController.isClosing ? _glyphGlassMix : 1.0)
                : 0.0;

        final double currentWidth = math.max(
            1.0,
            baseGeo.rect.width +
                _platterInterruptSizeDelta.dx * interruptDecay);
        final double currentHeight = math.max(
            1.0,
            baseGeo.rect.height +
                _platterInterruptSizeDelta.dy * interruptDecay);
        if (!widget.showTriggerGhost &&
            rawValue <= 0 &&
            (_morphController.isClosing || _visibleSource != null)) {
          _lastPlatterRect = null;
          _lastPlatterRadius = null;
          return const SizedBox.shrink();
        }
        final double shortestHalfNow =
            math.max(0.0, math.min(currentWidth, currentHeight) * 0.5);
        final double currentRadius =
            (baseGeo.radius + _platterInterruptRadiusDelta * interruptDecay)
                .clamp(0.0, shortestHalfNow);
        final Offset effectiveCenter =
            baseGeo.rect.center + _platterInterruptCenterDelta * interruptDecay;
        final double blobLeft = effectiveCenter.dx - currentWidth * 0.5;
        final double blobTop = effectiveCenter.dy - currentHeight * 0.5;
        final double blobADriftX = baseGeo.blobADriftX;
        final double blobADriftY = baseGeo.blobADriftY;

        _lastPlatterRect =
            Rect.fromLTWH(blobLeft, blobTop, currentWidth, currentHeight);
        _lastPlatterRadius = currentRadius;

        final bool isWideTrigger = tw > th * 1.15;
        final weight = _recoilWeight;
        final anchored = _liquidMenu;
        final push = anchored
            ? _sourceMotion.shift
            : Offset(state.triggerPushDx, state.triggerPushDy) * weight;
        final widthProgress = lerpDouble(1.0, state.triggerWidthProgress, weight)!;
        final impactScale = lerpDouble(1.0, state.triggerImpactScale, weight)!;
        final double blobAWidth = math.max(
          1.0,
          compactCore + (tw - compactCore) * widthProgress,
        );
        final double blobAHeight = isWideTrigger
            ? math.max(1.0, th)
            : math.max(
                1.0,
                compactCore + (th - compactCore) * widthProgress,
              );
        final double triggerCapRadius =
            _triggerBorderRadius ?? (compactCore * 0.5);
        final double blobARadius = math.min(
          triggerCapRadius,
          math.min(blobAWidth, blobAHeight) * 0.5,
        );

        final bool showBlobA;
        final double blobAScale;
        if (_bareSource || (_wholeSource && !_morphController.isClosing)) {
          showBlobA = false;
          blobAScale = impactScale;
        } else if (_morphController.isClosing) {
          if (anchored) {
            blobAScale = _sourceMotion.scale;
            showBlobA = blobAScale > .001;
          } else if ((!isPremium && !_liquidMenu) || !state.isPlatterActive) {
            showBlobA = false;
            blobAScale = 0.0;
          } else if (isWideTrigger && !_liquidMenu) {
            showBlobA = true;
            blobAScale = state.triggerImpactScale;
          } else {
            final closeBlobAGrow =
                LiquidMorphPhysics.computeCloseBlobAEmergence(
              platterRect: _lastPlatterRect!,
              platterRadius: currentRadius,
              triggerCenter: trigger.center + push,
              rawValue: rawValue,
            );
            showBlobA = closeBlobAGrow > 0.001;
            blobAScale = closeBlobAGrow * impactScale;
          }
        } else {
          final double openAnchorScale = isWideTrigger
              ? (1.0 - ((clampedValue - 0.25) / 0.35).clamp(0.0, 1.0))
              : state.anchorScale;
          showBlobA = openAnchorScale > (_liquidMenu ? .001 : .20);
          blobAScale = openAnchorScale * state.triggerImpactScale;
        }

        final double blend = (_morphController.isClosing && showBlobA)
            ? LiquidMorphPhysics.computeCloseBlend(
                rawValue: anchored && rawValue < .16
                    ? math.min(.16, rawValue * 3.5) : rawValue)
            : state.blend;

        final sourceCenter = anchored ? trigger.center + push : Offset(
                triggerCenterX + blobADriftX + push.dx,
                triggerCenterY + blobADriftY + push.dy,
              );
        final joint = anchored && showBlobA
            ? LiquidumMenuMorph.connectedLens(
                body: _lastPlatterRect!,
                corner: currentRadius,
                center: sourceCenter,
                radius: blobARadius * blobAScale,
                diameter: compactCore,
                blend: blend,
              )
            : (center: sourceCenter, blend: blend);
        final layerBlend = joint.blend;
        final span = _wholeSource && showBlobA && _morphController.isClosing
            ? (blobAWidth - compactCore) * (1 - blobAScale)
            : 0.0;
        // The opening foreground still scales with the source bounds even
        // when there is no lens to paint.
        final sourceBounds = showBlobA || (_wholeSource && !_morphController.isClosing)
            ? Rect.fromCenter(
                center: joint.center,
                width: (blobAWidth + span) * blobAScale,
                height: blobAHeight * blobAScale,
              )
            : Rect.zero;
        final sourceLens = showBlobA ? sourceBounds : Rect.zero;
        final sourceRadius = showBlobA ? blobARadius * blobAScale : 0.0;

        final bool showBarrier =
            !_morphController.isClosing && clampedValue > 0.3;

        Widget surface(Widget child) {
          if (_bareSource) {
            // The shared glass layer paints its rim above its descendants.
            // Fade that entire layer independently of the travelling trigger.
            return _withSource(child, sourceBounds, Offset.zero, clampedValue);
          }
          return _glyphSource ? Opacity(opacity: _glyphGlassMix, child: child) : child;
        }

        return Stack(
          children: [
            // ── Tap-to-close barrier ─────────────────────────────────────────
            if (showBarrier && widget.barrierDismissible)
              Positioned.fill(
                child: BlockSemantics(
                  child: Semantics(
                    container: true,
                    label: glassCupertinoLocalizationsOf(context)
                        .modalBarrierDismissLabel,
                    onDismiss: _closePopover,
                    onTap: _closePopover,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      excludeFromSemantics: true,
                      onTap: _closePopover,
                      child: const ColoredBox(color: Color(0x00000000)),
                    ),
                  ),
                ),
              ),

            // ── Non-dismissible barrier (absorbs taps without closing) ───────
            if (showBarrier && !widget.barrierDismissible)
              const Positioned.fill(
                child: BlockSemantics(
                  child: AbsorbPointer(),
                ),
              ),

            // ── Two-blob metaball morphing ───────────────────────────────────
            if (showOverlayLayer)
              Positioned.fill(
                key: const ValueKey("popover-surface"),
                child: surface(AdaptiveLiquidGlassLayer(
                  settings: rampedSettings,
                  quality: effectiveQuality,
                  blendAmount: layerBlend,
                  platformViewBackdrop: widget.platformViewBackdrop,
                  child: Builder(
                    builder: (context) {
                      final blobStack = Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // ── Blob A: Trigger ghost ──────────────────────────
                          if (anchored && isPremium && showBlobA)
                            Positioned.fromRect(
                              rect: sourceLens,
                              child: IgnorePointer(
                                child: AdaptiveGlass(
                                  settings: rampedSettings,
                                  quality: effectiveQuality,
                                  shape: LiquidRoundedSuperellipse(
                                    borderRadius: sourceRadius,
                                  ),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            )
                          else if (widget.showTriggerGhost && showBlobA)
                            Positioned(
                              left: triggerCenterX -
                                  blobAWidth * 0.5 +
                                  blobADriftX +
                                  state.triggerPushDx,
                              top: triggerCenterY -
                                  blobAHeight * 0.5 +
                                  blobADriftY +
                                  state.triggerPushDy,
                              child: Transform.scale(
                                scale: blobAScale,
                                alignment: Alignment.center,
                                child: GlassContainer(
                                  useOwnLayer: false,
                                  settings: rampedSettings,
                                  quality: effectiveQuality,
                                  platformViewBackdrop:
                                      widget.platformViewBackdrop,
                                  width: blobAWidth,
                                  height: blobAHeight,
                                  shape: LiquidRoundedSuperellipse(
                                    borderRadius: blobARadius,
                                  ),
                                ),
                              ),
                            ),

                          // ── Blob B: Popover body ───────────────────────────
                          Positioned(
                            key: const ValueKey("popover-body"),
                            left: blobLeft,
                            top: blobTop,
                            child: Semantics(
                              container: true,
                              explicitChildNodes: true,
                              child: IgnorePointer(
                                ignoring: clampedValue < 0.8 ||
                                    _morphController.isClosing,
                                child: _buildPopoverContainer(
                                  sourceBounds: sourceBounds,
                                  sourceLens: sourceLens,
                                  sourceRadius: sourceRadius,
                                  layerBlend: layerBlend,
                                  restingSize:
                                      Size(popoverWidth, popoverHeight),
                                  restingOffset: Offset(restingLeft - blobLeft,
                                      restingTop - blobTop),
                                  state: state,
                                  currentRadius: currentRadius,
                                  currentWidth: currentWidth,
                                  currentHeight: currentHeight,
                                  effectiveSettings: rampedSettings,
                                  effectiveQuality: effectiveQuality,
                                  isDark: isDark,
                                  contentAnchor: contentAnchor,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );

                      final bool needsInnerBlendGroup = useBlendGroup &&
                          LiquidGlassBlendGroup.maybeOf(context) == null;
                      return needsInnerBlendGroup
                          ? LiquidGlassBlendGroup(
                              blend: layerBlend,
                              child: blobStack,
                            )
                          : blobStack;
                    },
                  ),
                )),
              ),
          ],
        );
      },
    );

    // Floating popup overlays sit above the bars they morph out of and must
    // never join or hoist into an enclosing GlassBackdropGroup (even when
    // OverlayPortal reparents them inside a nested Navigator under an outer
    // GlassScaffold).
    // Escape does what a barrier tap does (see OverlayEscapeScope).
    return OverlayEscapeScope(
      active: !_morphController.isClosing,
      onDismiss: widget.barrierDismissible ? _closePopover : null,
      child: OverlaySemanticsHost(
        enabled: !widget.inScene,
        child: Semantics(
          container: widget.inScene,
          explicitChildNodes: widget.inScene,
          textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
          child: GlassBackdropGroup(
            enabled: false,
            child: overlay,
          ),
        ),
      ),
    );
  }

  Widget _withSource(
    Widget surface,
    Rect sourceBounds,
    Offset origin,
    double shown,
  ) {
    final visible = _visibleSource;
    if (visible == null || _sharedTrigger == null) return surface;
    final source = _menuSource;
    final closing = _morphController.isClosing;
    final center = closing || sourceBounds.isEmpty
        ? source.center + _sourceMotion.shift
        : sourceBounds.center;
    final local = center - origin - visible.center;
    final phase = _sourcePhase(shown, sourceBounds.isEmpty);
    final glyph = widget.sourceForeground;
    final zoom = _liquidMenu && !closing && !sourceBounds.isEmpty
        ? math.min(
            sourceBounds.width / visible.width,
            sourceBounds.height / visible.height,
          )
        : 1.0;
    final double shell;
    if (_bareSource) {
      // Use spring position for both directions so a reversal cannot flash
      // the small, rounded core that normally merges into a glass button.
      shell = const Interval(.10, .215, curve: Curves.easeInOutSine).transform(shown);
    } else if (_glyphSource) {
      shell = 1.0;
    } else if (_liquidMenu) {
      shell = closing ? _glyphGlassMix : phase;
    } else {
      shell = const Interval(0, .045, curve: Curves.easeInOut).transform(shown);
    }
    return Stack(fit: StackFit.passthrough, clipBehavior: Clip.none, children: [
      Opacity(opacity: shell, child: surface),
      Positioned(
        left: local.dx,
        top: local.dy,
        width: _triggerSize!.width,
        height: _triggerSize!.height,
        child: IgnorePointer(child: ExcludeSemantics(child: Opacity(
          opacity: 1 - phase,
          child: Transform.scale(
            alignment: Alignment.topLeft,
            origin: visible.center,
            scale: zoom,
            child: ImageFiltered(
              enabled: phase > .01 && phase < 1,
              imageFilter: ImageFilter.blur(sigmaX: 4 * phase, sigmaY: 4 * phase),
              child: glyph == null
                  ? _sharedTrigger
                  : Stack(children: [
                      Positioned.fromRect(rect: visible, child: Center(child: glyph)),
                    ]),
            ),
          ),
        ))),
      ),
    ]);
  }

  Widget _buildPopoverContainer({
    required Rect sourceBounds,
    required Rect sourceLens,
    required double sourceRadius,
    required double layerBlend,
    required Size restingSize,
    required Offset restingOffset,
    required LiquidMorphState state,
    required double currentRadius,
    required double currentWidth,
    required double currentHeight,
    required LiquidGlassSettings effectiveSettings,
    required GlassQuality effectiveQuality,
    required bool isDark,
    required Alignment contentAnchor,
  }) {
    if (!widget.showTriggerGhost) {
      final progress = _morphController.value;
      final shown = progress.clamp(0.0, 1.0);
      final closing = _morphController.isClosing;
      final collapse = 1 - shown;
      final phaseT = _morphController.phaseElapsedSeconds;
      if (_liquidMenu) {
        if (closing) {
          final ink = 1 - const Interval(.016, .118, curve: Curves.easeInOutSine)
              .transform(phaseT.clamp(0.0, 1.0));
          _menuOpacity = math.min(state.contentOpacity, ink) * (_interruptOpacity ?? 1.0);
          _menuBlur = math.max(state.contentBlurSigma, _interruptBlur ?? 0.0);
        } else {
          final opacity = LiquidMorphPhysics.computeOpenContentOpacity(
            elapsedSeconds: phaseT + .048,
            openStartProgress: _morphController.openStartProgress,
          );
          final blur = LiquidMorphPhysics.computeOpenContentBlur(
            elapsedSeconds: phaseT + .022,
            openStartProgress: _morphController.openStartProgress,
          );
          final decay = _interruptOpacity == null ? 0.0 : math.exp(-22.0 * phaseT);
          _menuOpacity = lerpDouble(
            math.min(state.contentOpacity, opacity), _interruptOpacity, decay,
          )!.clamp(0.0, 1.0);
          _menuBlur = lerpDouble(blur, _interruptBlur, decay)!;
        }
      } else {
        _menuOpacity = _visibleSource == null
            ? shown
            : const Interval(.06, .56, curve: Curves.easeInOut).transform(shown);
        _menuBlur = LiquidumMenuMorph.contentBlur(shown, closing);
      }
      Widget menuContents() {
        final compact = restingSize.height < restingSize.width &&
            (widget.anchorGap != null || _glyphSource);
        final child = _buildContentWithMeasurement(
          contentOpacity: _menuOpacity,
          contentBlurSigma: !_liquidMenu && compact ? _menuBlur * .38 : _menuBlur,
          currentWidth: currentWidth,
          contentAnchor: compact ? Alignment.center : Alignment.topCenter,
        );
        final warp = _morphController.disableAnimations ||
                MediaQuery.disableAnimationsOf(context) ||
                MediaQuery.highContrastOf(context)
            ? (displacement: 0.0, bevel: 1.0)
            : LiquidMorphPhysics.computeOpenContentWarp(
                elapsedSeconds: closing
                    ? collapse * .18
                    : _morphController.phaseElapsedSeconds,
                restingSize: restingSize,
                currentSize: Size(currentWidth, currentHeight),
                openStartProgress:
                    closing ? 0 : _morphController.openStartProgress,
              );
        // The fitted warp already limits displacement and bevel to the live short side.
        final shortSide = math.min(currentHeight, currentWidth);
        // Single-row menus have no spare rows for the rim to refract.
        // Keep the optical band wide enough to reach the first line of ink.
        final singleRow = compact && restingSize.height <= 88;
        final displacement = singleRow
            ? math.max(-.35 * shortSide, warp.displacement * 1.24)
            : warp.displacement;
        final active = displacement.abs() > .001 && (!closing || collapse < 1);
        return LensContentWarp(
          sampleOnSkia: NativeBackdrop.enabled,
          optics: active
              ? IndicatorLensOptics(
                  contentDisplacement: displacement * (closing ? .65 : 1),
                  contentBevel: singleRow
                      ? math.min(.48 * shortSide, warp.bevel * 1.45)
                      : warp.bevel,
                  ovalization: .5,
                  aberration: 0,
                )
              : IndicatorLensOptics.disabled,
          lift: active ? 1 : 0,
          lensGeometry: (size) => (
            rrect: RRect.fromRectAndRadius(
                Offset.zero & size, Radius.circular(currentRadius)),
            transform: Matrix4.identity(),
          ),
          clipBehavior: Clip.none,
          child: child,
        );
      }

      Widget withSource(Widget surface) => _bareSource
          ? surface
          : _withSource(
              surface,
              sourceBounds,
              _restingMenu.topLeft - restingOffset,
              shown,
            );

      if (widget.inScene && NativeBackdrop.enabled) {
        // Keep the sampled scene in screen coordinates while its lens deforms.
        final destination = _restingMenu;
        final capture = destination.expandToInclude(_menuSource).inflate(widget.sourceShadow == null ? 32 : 40);
        final sampleOffset = restingOffset + (capture.topLeft - destination.topLeft);
        if (_sourceMenu && NativeBackdrop.menuReady) {
          return withSource(SizedBox(
            key: const ValueKey('anchored-menu'),
            width: currentWidth,
            height: currentHeight,
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                Positioned.fromRect(
                  rect: sampleOffset & capture.size,
                  child: RepaintBoundary(
                    child: BackdropLensSampler(
                      radius: currentRadius,
                      aperture: -sampleOffset & Size(currentWidth, currentHeight),
                      stationary: true,
                      menu: (
                        source: sourceLens.isEmpty
                            ? Rect.zero
                            : sourceLens.shift(-capture.topLeft),
                        radius: sourceRadius,
                        blend: layerBlend,
                        settings: effectiveSettings,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(currentRadius),
                  child: menuContents(),
                ),
              ],
            ),
          ));
        }
        final glass = AdaptiveGlass(
          settings: effectiveSettings,
          quality: effectiveQuality,
          shape: LiquidRoundedSuperellipse(borderRadius: currentRadius),
          child: menuContents(),
        );
        return withSource(SizedBox(
          key: const ValueKey('anchored-menu'),
          width: currentWidth,
          height: currentHeight,
          child: ImageFilter.isShaderFilterSupported
              ? glass
              : Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    // Only the aperture moves. Resizing the sampled picture
                    // would rescale text underneath the opening menu.
                    ClipRRect(
                      borderRadius: BorderRadius.circular(currentRadius),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fromRect(
                            rect: sampleOffset & capture.size,
                            child: RepaintBoundary(
                              child: BackdropLensSampler(
                                radius: currentRadius,
                                aperture: -sampleOffset & Size(currentWidth, currentHeight),
                                stationary: true,
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    glass,
                  ],
                ),
        ));
      }
      return withSource(GlassContainer(
        key: const ValueKey('anchored-menu'),
        useOwnLayer: false,
        settings: effectiveSettings,
        quality: effectiveQuality,
        platformViewBackdrop: widget.platformViewBackdrop,
        allowElevation: false,
        nativeSurfaceSize:
            widget.sourceBoundsKey == null ? restingSize : null,
        width: currentWidth,
        height: currentHeight,
        shape: LiquidRoundedSuperellipse(borderRadius: currentRadius),
        clipBehavior: Clip.antiAlias,
        child: menuContents(),
      ));
    }
    final teardropShape = LiquidRoundedSuperellipse(
      borderRadius: currentRadius,
    );

    final double platterGlassOpacity =
        _morphController.isClosing ? state.platterOpacity.clamp(0.0, 1.0) : 1.0;

    final double rawContentOpacity = _morphController.isClosing
        ? state.contentOpacity
        : ((state.sizeT - 0.22) / 0.63).clamp(0.0, 1.0);

    // Compensate LightweightLiquidGlass child visibility scaling on Skia/Web/
    // Standard quality so content fades linearly instead of t^2.
    final bool usesLightweightGlass =
        effectiveQuality != GlassQuality.minimal &&
            !widget.platformViewBackdrop &&
            !GlassAccessibilityData.of(context).reduceTransparency &&
            !(effectiveQuality == GlassQuality.premium &&
                ImageFilter.isShaderFilterSupported);
    final double effectiveContentOpacity = usesLightweightGlass
        ? (platterGlassOpacity > 1e-4
            ? (rawContentOpacity / platterGlassOpacity).clamp(0.0, 1.0)
            : 0.0)
        : rawContentOpacity;

    final outerScope = GlassMaterializeScope.maybeOf(context);

    return GlassMaterializeScope(
      glassProgress: platterGlassOpacity * (outerScope?.glassProgress ?? 1.0),
      contentOpacity: outerScope?.contentOpacity ?? 1.0,
      contentSigma: outerScope?.contentSigma ?? 0.0,
      child: LiquidStretch(
        stretch: widget.stretch,
        interactionScale: widget.interactionScale,
        resistance: widget.stretchResistance,
        axis: widget.stretchAxis,
        suppressInteractionOnChildren: false,
        anchorStretch: false,
        allowPositiveX: widget.allowPositiveX ?? (_morphAlignment.x < 0),
        allowNegativeX: widget.allowNegativeX ?? (_morphAlignment.x > 0),
        allowPositiveY: widget.allowPositiveY ?? (_morphAlignment.y < 0),
        allowNegativeY: widget.allowNegativeY ?? (_morphAlignment.y > 0),
        child: GlassContainer(
          useOwnLayer: false,
          settings: effectiveSettings,
          quality: effectiveQuality,
          platformViewBackdrop: widget.platformViewBackdrop,
          allowElevation: false,
          nativeSurfaceSize: restingSize,
          width: currentWidth,
          height: currentHeight,
          shape: teardropShape,
          clipBehavior: Clip.antiAlias,
          glowIntensity: widget.glowIntensity,
          child: GlassGlow(
            enabled: widget.enableInteractionGlow,
            glowOnTapOnly: widget.glowOnTapOnly,
            glowColor: widget.glowColor ??
                (isDark
                    ? CupertinoColors.white
                        .withValues(alpha: GlassDefaults.specularLightAlpha)
                    : CupertinoColors.black
                        .withValues(alpha: GlassDefaults.specularDarkAlpha)),
            glowRadius: widget.glowRadius,
            glowBlurRadius: 40,
            clipper: ShapeBorderClipper(shape: teardropShape),
            child: Transform.scale(
              scale: state.containerScale,
              alignment: Alignment.center,
              child: Stack(
                alignment: contentAnchor,
                clipBehavior: Clip.none,
                children: [
                  if (rawContentOpacity > 0.01)
                    _buildContentWithMeasurement(
                      contentOpacity: effectiveContentOpacity,
                      contentBlurSigma: state.contentBlurSigma,
                      currentWidth: currentWidth,
                      contentAnchor: contentAnchor,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContentWithMeasurement({
    required double contentOpacity,
    required double contentBlurSigma,
    required double currentWidth,
    required Alignment contentAnchor,
  }) {
    final double contentScale = widget.popoverWidth > 0.0
        ? (currentWidth / widget.popoverWidth)
            .clamp(_morphController.anchoredMenu ? 0.0 : 0.20, 1.2)
        : 1.0;

    final content =
        _cachedContent ?? widget.contentBuilder(context, _closePopover);

    Widget measuredContent;
    if (widget.popoverHeight == null) {
      measuredContent = NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _scheduleRemeasure();
          return true;
        },
        child: SizeChangedLayoutNotifier(
          child: SizedBox(
            key: _contentKey,
            width: widget.popoverWidth,
            child: content,
          ),
        ),
      );
    } else {
      measuredContent = SizedBox(
        width: widget.popoverWidth,
        height: widget.popoverHeight,
        child: content,
      );
    }

    if (_morphController.anchoredMenu) {
      measuredContent = RepaintBoundary(child: measuredContent);
    }
    if (contentBlurSigma >= 0.05 || _morphController.anchoredMenu) {
      measuredContent = ImageFiltered(
        enabled: contentBlurSigma >= 0.05,
        imageFilter: ImageFilter.blur(
          sigmaX: contentBlurSigma,
          sigmaY: contentBlurSigma,
          tileMode: TileMode.decal,
        ),
        child: measuredContent,
      );
    }

    return OverflowBox(
      alignment: contentAnchor,
      minWidth: widget.popoverWidth,
      maxWidth: widget.popoverWidth,
      minHeight: 0,
      maxHeight: widget.popoverHeight ?? _getMaxPopoverHeight(),
      child: Opacity(
        opacity: contentOpacity,
        child: Transform.scale(
          scale: contentScale,
          alignment: contentAnchor,
          child: measuredContent,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Arrowed popover overlay (iOS 27 UIPopoverPresentationController parity)
  // ---------------------------------------------------------------------------

  Widget _buildArrowedOverlay(BuildContext context) {
    final layout = _arrowLayout;
    if (layout == null) return const SizedBox.shrink();

    final effectiveQuality = GlassThemeHelpers.resolveQuality(
      context,
      widgetQuality: widget.quality,
      fallback: GlassThemeHelpers.nativeStyleQuality(context),
    );

    final isDark = GlassTheme.brightnessOf(context) == Brightness.dark;
    final optics = resolveArrowedPopoverOptics(
      context,
      explicitSettings: widget.settings,
      effectiveQuality: effectiveQuality,
      platformViewBackdrop: widget.platformViewBackdrop,
    );
    final effectiveSettings = optics.settings;
    final bool usesLightweightGlass = optics.usesLightweightGlass;

    final overlayOrigin = _triggerGlobalPosition - _triggerOverlayPosition;
    final double overlayLeft = layout.outerRect.left - overlayOrigin.dx;
    final double overlayTop = layout.outerRect.top - overlayOrigin.dy;

    final arrowedShape = LiquidArrowedRoundedSuperellipse(
      borderRadius: widget.popoverBorderRadius,
      arrowDirection: layout.arrowDirection,
      arrowCenter: layout.arrowCenter,
    );
    final arrowedClipper = ShapeBorderClipper(shape: arrowedShape);

    final content =
        _cachedContent ?? widget.contentBuilder(context, _closePopover);
    final Widget bodyContent = widget.popoverHeight == null
        ? NotificationListener<SizeChangedLayoutNotification>(
            onNotification: (_) {
              _scheduleRemeasure();
              return true;
            },
            child: SizeChangedLayoutNotifier(
              child: SizedBox(
                key: _contentKey,
                width: layout.bodyRect.width,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: layout.bodyRect.height,
                  ),
                  child: content,
                ),
              ),
            ),
          )
        : SizedBox(
            width: layout.bodyRect.width,
            height: layout.bodyRect.height,
            child: content,
          );

    // Hoisted outside AnimatedBuilder so GlassGlow + content subtree never
    // rebuild across ticks of the open/dismiss spring.
    final Widget glowContent = GlassGlow(
      enabled: widget.enableInteractionGlow,
      glowOnTapOnly: widget.glowOnTapOnly,
      glowColor: widget.glowColor ??
          (isDark
              ? CupertinoColors.white
                  .withValues(alpha: GlassDefaults.specularLightAlpha)
              : CupertinoColors.black
                  .withValues(alpha: GlassDefaults.specularDarkAlpha)),
      glowRadius: widget.glowRadius,
      glowBlurRadius: 40,
      clipper: arrowedClipper,
      child: Padding(
        padding: layout.contentPadding,
        child: bodyContent,
      ),
    );

    final outerScope = GlassMaterializeScope.maybeOf(context);
    final dir = layout.arrowDirection;

    final overlay = AnimatedBuilder(
      animation: _overlayListenable,
      builder: (context, child) {
        final rawT = _arrowController.value;
        final visibility = rawT.clamp(0.0, 1.0);
        final scale = lerpDouble(0.01, 1.0, rawT)!.clamp(0.01, 1.15);

        final blurFactor = _blurFactor;
        final rampedSettings = blurFactor >= 1.0
            ? effectiveSettings
            : effectiveSettings.copyWith(
                blur: effectiveSettings.blur * blurFactor,
                frost: effectiveSettings.frost * blurFactor,
              );

        final bool showBarrier = !_arrowClosing && visibility > 0.3;

        Widget glassBody = GlassContainer(
          useOwnLayer: true,
          settings: rampedSettings,
          quality: effectiveQuality,
          platformViewBackdrop: widget.platformViewBackdrop,
          allowElevation: false,
          width: layout.outerRect.width,
          height: layout.outerRect.height,
          shape: arrowedShape,
          clipBehavior: Clip.antiAlias,
          clipExpansion: kArrowPopoverClipExpansion,
          glowIntensity: widget.glowIntensity,
          child: child,
        );

        // On Standard quality (LightweightLiquidGlass), the shader draws its
        // rim along the outer bounding rect rather than the recessed arrow edge
        // and diagonal arrow flanks; add a subtle clipped contour hairline so
        // the arrowed outline stays continuous across all quality tiers.
        if (usesLightweightGlass && visibility > 0.01) {
          glassBody = Stack(
            fit: StackFit.passthrough,
            children: [
              glassBody,
              Positioned.fill(
                child: IgnorePointer(
                  child: ClipPath(
                    clipper: arrowedClipper,
                    child: CustomPaint(
                      painter: ArrowedContourRimPainter(
                        shape: arrowedShape,
                        pathCache: _arrowedPathCache,
                        isDark: isDark,
                        opacity: visibility,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        return Stack(
          children: [
            if (showBarrier && widget.barrierDismissible)
              Positioned.fill(
                child: BlockSemantics(
                  child: Semantics(
                    container: true,
                    label: glassCupertinoLocalizationsOf(context)
                        .modalBarrierDismissLabel,
                    onDismiss: _closePopover,
                    onTap: _closePopover,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      excludeFromSemantics: true,
                      onTap: _closePopover,
                      child: const ColoredBox(color: Color(0x00000000)),
                    ),
                  ),
                ),
              ),
            if (showBarrier && !widget.barrierDismissible)
              const Positioned.fill(
                child: BlockSemantics(
                  child: AbsorbPointer(),
                ),
              ),
            Positioned(
              left: overlayLeft,
              top: overlayTop,
              width: layout.outerRect.width,
              height: layout.outerRect.height,
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: IgnorePointer(
                  ignoring: visibility < 0.8 || _arrowClosing,
                  child: LiquidGlassSelfScaleScope(
                    // The backdrop holds still while the popover scales out of
                    // and back into its arrow tip, so exempt this scale-down
                    // from RenderLiquidGlassLayer's push-back UV freeze.
                    selfScaled: LiquidGlassSelfScaleScope.of(context) ||
                        scale < LiquidGlassSelfScaleScope.freezeScaleThreshold,
                    child: Transform.scale(
                      scale: scale,
                      alignment: layout.arrowTipAlignment,
                      child: GlassMaterializeScope(
                        glassProgress:
                            visibility * (outerScope?.glassProgress ?? 1.0),
                        contentOpacity:
                            visibility * (outerScope?.contentOpacity ?? 1.0),
                        contentSigma: outerScope?.contentSigma ?? 0.0,
                        child: LiquidStretch(
                          stretch: widget.stretch,
                          interactionScale: widget.interactionScale,
                          resistance: widget.stretchResistance,
                          axis: widget.stretchAxis,
                          suppressInteractionOnChildren: false,
                          anchorStretch: false,
                          allowPositiveX: widget.allowPositiveX ??
                              (dir != AxisDirection.right),
                          allowNegativeX: widget.allowNegativeX ??
                              (dir != AxisDirection.left),
                          allowPositiveY: widget.allowPositiveY ??
                              (dir != AxisDirection.down),
                          allowNegativeY: widget.allowNegativeY ??
                              (dir != AxisDirection.up),
                          child: glassBody,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      child: glowContent,
    );

    return OverlayEscapeScope(
      active: !_arrowClosing,
      onDismiss: widget.barrierDismissible ? _closePopover : null,
      child: OverlaySemanticsHost(
        child: Semantics(
          textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
          child: GlassBackdropGroup(
            enabled: false,
            child: overlay,
          ),
        ),
      ),
    );
  }
}
