import 'dart:ui' as ui;
import 'dart:math' as math;
import 'package:liquid_glass_widgets/utils/liquidum_spring.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import '../platform/ios_platform.dart';

enum EcjtuMobileWorkspaceAspect { layout, motion, directory }

/// Window policy belongs to the shell. A pane's local size never changes it.
class EcjtuMobileWorkspace extends InheritedModel<EcjtuMobileWorkspaceAspect> {
  const EcjtuMobileWorkspace({
    super.key,
    required this.window,
    required this.split,
    bool? splitNavigation,
    this.phone = false,
    this.progress = 0,
    this.presentationGeneration = 0,
    this.retained = false,
    this.single = false,
    required super.child,
  }) : splitNavigation = splitNavigation ?? split;

  final Size window;
  final bool split, phone, retained, single;
  // Unlike local pane geometry, navigation mode survives singlePane wrappers.
  final bool splitNavigation;
  final double progress;
  final int presentationGeneration;

  static EcjtuMobileWorkspace? of(BuildContext context) =>
      InheritedModel.inheritFrom<EcjtuMobileWorkspace>(
        context,
        aspect: EcjtuMobileWorkspaceAspect.motion,
      );

  static EcjtuMobileWorkspace? layoutOf(BuildContext context) =>
      InheritedModel.inheritFrom<EcjtuMobileWorkspace>(
        context,
        aspect: EcjtuMobileWorkspaceAspect.layout,
      );

  static EcjtuMobileWorkspace? directoryOf(BuildContext context) =>
      InheritedModel.inheritFrom<EcjtuMobileWorkspace>(
        context,
        aspect: EcjtuMobileWorkspaceAspect.directory,
      );

  static bool splits(BuildContext context, double width) {
    if (!deviceAllowsSplit(context)) return false;
    final policy = layoutOf(context);
    if (policy != null) return policy.split && !policy.single && width >= 640;
    final size = MediaQuery.sizeOf(context);
    return width >= 640 && size.width > size.height;
  }

  static bool deviceAllowsSplit(BuildContext context) =>
      defaultTargetPlatform != TargetPlatform.iOS || IosPlatform.info.isPad;

  static bool usesSplitNavigation(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    final policy = layoutOf(context);
    if (policy != null) return policy.splitNavigation;
    final window = MediaQuery.sizeOf(context);
    return deviceAllowsSplit(context) &&
        window.width >= 640 &&
        window.width > window.height;
  }

  // This is an explicit left-directory scope, not a change to window policy.
  // Right business panes must keep split navigation even when they are narrow.
  static bool directoryNavigationOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<EcjtuDirectoryNavigation>()
          ?.enabled ??
      false;

  static double leadingWidth(double width) =>
      (width / 3).clamp(320.0, width - 280.0);

  static Widget singlePane(
    BuildContext context,
    Widget child, {
    bool retained = false,
  }) => _MobilePanePolicy(single: true, retained: retained, child: child);

  static Widget retainedPane(
    BuildContext context,
    Widget child, {
    bool retained = true,
    bool frozen = false,
    bool single = false,
  }) => _MobilePanePolicy(
    single: single,
    retained: retained,
    frozen: frozen,
    child: child,
  );

  bool _layoutChanged(EcjtuMobileWorkspace oldWidget) =>
      window != oldWidget.window ||
      split != oldWidget.split ||
      splitNavigation != oldWidget.splitNavigation ||
      phone != oldWidget.phone ||
      retained != oldWidget.retained ||
      single != oldWidget.single;

  @override
  bool updateShouldNotify(EcjtuMobileWorkspace oldWidget) =>
      _layoutChanged(oldWidget) ||
      presentationGeneration != oldWidget.presentationGeneration ||
      progress != oldWidget.progress;

  @override
  bool updateShouldNotifyDependent(
    EcjtuMobileWorkspace oldWidget,
    Set<EcjtuMobileWorkspaceAspect> dependencies,
  ) {
    if (_layoutChanged(oldWidget)) return true;
    final newPresentation =
        presentationGeneration != oldWidget.presentationGeneration;
    final moved = progress != oldWidget.progress;
    if (dependencies.contains(EcjtuMobileWorkspaceAspect.motion)) {
      return newPresentation || moved;
    }
    return dependencies.contains(EcjtuMobileWorkspaceAspect.directory) &&
        (newPresentation || (split && phone && !single && !retained && moved));
  }
}

// Forward motion through a small element, preserving the business subtree.
class _MobilePanePolicy extends StatefulWidget {
  const _MobilePanePolicy({
    this.single = false,
    this.retained = false,
    this.frozen = false,
    required this.child,
  });
  final bool single, retained, frozen;
  final Widget child;
  @override
  State<_MobilePanePolicy> createState() => _MobilePanePolicyState();
}

class _MobilePanePolicyState extends State<_MobilePanePolicy> {
  EcjtuMobileWorkspace? _lastPolicy;
  @override
  Widget build(BuildContext context) {
    final current = EcjtuMobileWorkspace.of(context);
    if (!widget.frozen || _lastPolicy == null) _lastPolicy = current;
    final policy = _lastPolicy;
    final single = widget.single;
    final retained = widget.retained;
    return EcjtuMobileWorkspace(
      window: policy?.window ?? MediaQuery.sizeOf(context),
      split: !single && (policy?.split ?? false),
      splitNavigation: policy?.splitNavigation ?? false,
      phone: !single && !retained && (policy?.phone ?? false),
      retained: retained,
      single: single || (policy?.single ?? false),
      progress: policy?.progress ?? 0,
      presentationGeneration: policy?.presentationGeneration ?? 0,
      child: widget.child,
    );
  }
}

enum EcjtuPaneMotionAspect { header, content, fullScreen }

/// Motion shared by the outgoing application header and incoming pane chrome.
class EcjtuPaneMotion extends InheritedModel<EcjtuPaneMotionAspect> {
  const EcjtuPaneMotion({
    super.key,
    required this.progress,
    required this.fullScreen,
    double? chromeProgress,
    this.closing = false,
    this.groupedActions = false,
    this.blurHeader = false,
    required super.child,
  }) : chromeProgress = chromeProgress ?? progress;
  final double progress, chromeProgress;
  final bool fullScreen, blurHeader, closing, groupedActions;
  double get actionProgress => closing ? headerHandoff :
      const Interval(0, .46, curve: Curves.easeOutCubic).transform(chromeProgress);
  bool get showsAiActions => closing ? headerHandoff > .45 : chromeProgress >= .16;
  double get symbolClarity {
    final phase = closing ? 1 - headerHandoff : chromeProgress;
    final peak = closing ? .55 : .16;
    final end = closing ? 1.0 : .48;
    return Curves.easeOut.transform(
      ((phase - peak).abs() / (phase < peak ? peak : end - peak)).clamp(0.0, 1.0));
  }
  static double focusRadius(double t) {
    const samples = <double>[0, 5, 9, 11, 10, 8, 6.5, 5, 3.8, 2.8, 2, 1.35, 1,
      .8, .65, .5, .35, .25, .15, .08, 0];
    final x = t * (samples.length - 1);
    return samples[x.floor()] + (samples[x.ceil()] - samples[x.floor()]) * (x - x.floor());
  }

  static double mixAt(double t, {bool closing = false}) => closing
      ? 1 - Curves.easeOutCubic.transform(1 - t)
      : const Interval(0, .78, curve: Cubic(.25, .06, .25, 1)).transform(t);

  static double elapsedAt(double t, bool closing) =>
      closing ? Curves.easeOutQuad.transform(1 - t) : t;

  double get headerHandoff => mixAt(chromeProgress, closing: closing);
  double get incomingControlOpacity => fullScreen && blurHeader
      ? headerHandoff
      : ((chromeProgress - .48) / .52).clamp(0.0, 1.0);
  static EcjtuPaneMotion? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EcjtuPaneMotion>();

  bool get _animatesHeader => fullScreen && blurHeader;
  double get _contentProgress => fullScreen && !blurHeader ? progress : 0;

  static bool? fullScreenOf(BuildContext context) =>
      InheritedModel.inheritFrom<EcjtuPaneMotion>(
        context,
        aspect: EcjtuPaneMotionAspect.fullScreen,
      )?.fullScreen;

  static EcjtuPaneMotion? headerOf(BuildContext context) {
    final pane = InheritedModel.inheritFrom<EcjtuPaneMotion>(
      context,
      aspect: EcjtuPaneMotionAspect.header,
    );
    return pane?._animatesHeader == true ? pane : null;
  }

  static double contentProgressOf(BuildContext context) =>
      InheritedModel.inheritFrom<EcjtuPaneMotion>(
        context,
        aspect: EcjtuPaneMotionAspect.content,
      )?._contentProgress ??
      0;

  @override
  bool updateShouldNotifyDependent(
    EcjtuPaneMotion oldWidget,
    Set<EcjtuPaneMotionAspect> dependencies,
  ) =>
      (dependencies.contains(EcjtuPaneMotionAspect.header) &&
          (_animatesHeader || oldWidget._animatesHeader)) ||
      (dependencies.contains(EcjtuPaneMotionAspect.content) &&
          _contentProgress != oldWidget._contentProgress) ||
      (dependencies.contains(EcjtuPaneMotionAspect.fullScreen) &&
          fullScreen != oldWidget.fullScreen);

  @override
  bool updateShouldNotify(EcjtuPaneMotion oldWidget) =>
      progress != oldWidget.progress ||
      chromeProgress != oldWidget.chromeProgress ||
      groupedActions != oldWidget.groupedActions ||
      closing != oldWidget.closing ||
      fullScreen != oldWidget.fullScreen ||
      blurHeader != oldWidget.blurHeader;
}

class PaneGlassPulse extends StatelessWidget {
  const PaneGlassPulse({super.key, required this.child, this.alignment = Alignment.center});
  final Widget child;
  final Alignment alignment;

  static double scaleAt(double t) {
    const diameters = <double>[
      66, 67, 70, 72, 75, 77, 78, 79, 80, 81, 80, 78, 76, 74, 72, 69,
      67, 66, 65, 64, 64, 63, 63, 63, 64, 64, 64, 65, 65, 66, 66,
    ];
    final x = t.clamp(0.0, 1.0) * (diameters.length - 1);
    final i = x.floor();
    final diameter = diameters[i] + (diameters[x.ceil()] - diameters[i]) * (x - i);
    return diameter / 66;
  }

  // Liquidum 1.1.0, bars/transition.dart. Fit one damped cycle in the
  // host transition so the handoff happens at unit scale in both directions.
  static double toolbarScale(double t) {
    if (t <= 0 || t >= 1) return 1;
    const omega = 12.7;
    const damping = .53;
    const delay = .035;
    final frequency = omega * math.sqrt(1 - damping * damping);
    final seconds = t * (delay + 2 * math.pi / frequency) - delay;
    final spring = GlassSpring(
      response: 2 * math.pi / omega,
      dampingRatio: damping,
    )..velocity = .25 * frequency;
    if (seconds <= 0) return 1;
    spring.step(seconds);
    final settle = const Interval(.74, 1, curve: Curves.easeInOut).transform(t);
    return 1 + spring.value * (1 - settle);
  }

  static double blurAt(double t) {
    const sigma = <double>[
      0, .7, 1.7, 2.7, 3.7, 4.7, 5.7, 6.3, 7.7, 8, 8, 8, 7.3, 7, 6, 5.3,
      4.3, 3.7, 3, 2.3, 2, 1.7, 1.3, 1, 1, .7, .7, .3, .3, .15, 0,
    ];
    final x = t.clamp(0.0, 1.0) * (sigma.length - 1);
    final i = x.floor();
    return sigma[i] + (sigma[x.ceil()] - sigma[i]) * (x - i);
  }

  @override
  Widget build(BuildContext context) {
    if (IosPlatform.usesSystemGlass) return child;
    final pane = EcjtuPaneMotion.headerOf(context);
    final t = pane != null && !MediaQuery.disableAnimationsOf(context)
        ? (pane.closing ? 1 - pane.chromeProgress : pane.chromeProgress)
        : 0.0;
    return Transform.scale(scale: toolbarScale(t), alignment: alignment, child: child);
  }
}

class PaneChromeFocus extends StatelessWidget {
  const PaneChromeFocus({super.key, required this.child, this.incoming = false});
  final bool incoming;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pane = EcjtuPaneMotion.headerOf(context);
    final active = pane != null && !MediaQuery.disableAnimationsOf(context);
    final sigma = active ? EcjtuPaneMotion.focusRadius(
        EcjtuPaneMotion.elapsedAt(pane.chromeProgress, pane.closing)) : 0.0;
    final mix = active ? pane.headerHandoff : 0.0;
    final alpha = !active ? 1.0 : incoming
        ? const Interval(.3, .72, curve: Curves.easeOut).transform(mix)
        : 1 - const Interval(.12, .54, curve: Curves.easeIn).transform(mix);
    return Opacity(opacity: alpha, child: ImageFiltered(
      enabled: sigma > .05,
      imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: child,
    ));
  }
}

class EcjtuDirectoryNavigation extends InheritedWidget {
  const EcjtuDirectoryNavigation({
    super.key,
    required this.enabled,
    required super.child,
  });
  final bool enabled;
  @override
  bool updateShouldNotify(EcjtuDirectoryNavigation oldWidget) =>
      enabled != oldWidget.enabled;
}

/// The root stack moves only the directory inside a split workspace.
/// Consume at the first directory surface; the business pane stays stationary.
class EcjtuDirectoryTransition extends InheritedWidget {
  const EcjtuDirectoryTransition({
    super.key,
    required this.offset,
    this.hideBusiness = false,
    required super.child,
  });
  final double offset;
  final bool hideBusiness;
  static EcjtuDirectoryTransition? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EcjtuDirectoryTransition>();
  @override
  bool updateShouldNotify(EcjtuDirectoryTransition oldWidget) =>
      offset != oldWidget.offset || hideBusiness != oldWidget.hideBusiness;
}
