import 'ios_glass.dart';
import '../platform/ios_platform.dart';
import 'ecjtu_ink_center.dart';
import 'dart:ui' as ui;
import 'package:liquid_glass_widgets/kyant_backdrop.dart'
    show NativeBackdropStack, BackdropSampling;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import '../theme/ecjtu_theme.dart';
import 'mobile_sheet.dart';
import 'mobile_glass_search.dart';
import 'package:flutter/material.dart' show Theme, Tooltip, TooltipTriggerMode;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'mobile_chrome_button.dart';
import 'ecjtu_mobile_shell.dart' show EcjtuMobileHeader, PaneGlassPulse;
import '../theme/ecjtu_glass.dart';

class MobileSheetHeader extends StatelessWidget {
  const MobileSheetHeader({
    required this.title,
    required this.close,
    required this.onBack,
    this.trailing,
    this.editor,
    this.editorActive = true,
    this.editorProgress,
    this.backLabel,
  });
  final String title;
  final String? backLabel;
  final Widget? trailing, editor;
  final bool close, editorActive;
  final Animation<double>? editorProgress;
  final VoidCallback onBack;

  static const searchHeight = 56.0;
  static const searchClearance = Interval(0, .80, curve: Curves.easeOutCubic);
  static const searchCurve = Cubic(.28, 0, .28, 1);

  static Widget pulse(BuildContext context, bool alternate, Widget child) =>
      IosPlatform.usesSystemGlass ? child : TweenAnimationBuilder<double>(
        duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 500),
        tween: Tween<double>(begin: alternate ? 1 : 0, end: alternate ? 1 : 0),
        builder: (_, value, child) => Transform.scale(
          scale: PaneGlassPulse.scaleAt(alternate ? value : 1 - value),
          child: child,
        ),
        child: child,
      );

  static Widget searchSymbol(BuildContext context, {
    required bool active,
    required double size,
    String? label,
    int milliseconds = 500,
  }) => IosPlatform.usesSystemGlass
      ? Icon(active ? CupertinoIcons.xmark : CupertinoIcons.search,
          semanticLabel: label, size: size, color: MobileChromeButton.ink(context))
      : AnimatedSwitcher(
    duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : milliseconds),
    transitionBuilder: symbol,
    child: Icon(
      active ? CupertinoIcons.xmark : CupertinoIcons.search,
      key: ValueKey(active),
      semanticLabel: label,
      size: size,
      color: MobileChromeButton.ink(context),
    ),
  );

  static Widget symbol(Widget child, Animation<double> animation) =>
      AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (_, icon) {
          final exiting = animation.status == AnimationStatus.reverse;
          final t = exiting ? 1 - animation.value : animation.value;
          final blur = PaneGlassPulse.blurAt(t);
          final mix = const Interval(
            .27,
            .36,
            curve: Curves.easeInOut,
          ).transform(t);
          return ChromeReveal(
            sigma: blur,
            opacity: exiting ? 1 - mix : mix,
            child: icon!,
          );
        },
      );

  Widget _leading(BuildContext context, Color color, bool reduce) {
    final label = backLabel ?? (close ? '关闭设置' : '返回设置');
    final hidden = editor != null && editorActive;
    final native = IosPlatform.usesSystemGlass;
    final motion = editorProgress ?? (hidden
        ? kAlwaysCompleteAnimation : kAlwaysDismissedAnimation);
    final removal = motion.drive(
      CurveTween(curve: const Interval(0, .96, curve: Curves.easeInOut)),
    );
    final button = native
        ? IosGlassToolbar(
            color: color,
            visible: !hidden,
            actions: [(close ? 'xmark' : 'chevron.left', label, onBack)],
          )
        : pulse(
            context,
            close,
            MobileChromeButton(
              onTap: onBack,
              icon: AnimatedBuilder(
                animation: removal,
                builder: (_, child) => ChromeReveal(
                  sigma: removal.value * 8,
                  child: Transform.scale(
                    scale: 1 - removal.value * .25,
                    child: child,
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: reduce ? 0 : 500),
                  transitionBuilder: symbol,
                  child: Icon(
                    close ? CupertinoIcons.xmark : CupertinoIcons.chevron_left,
                    key: ValueKey(close),
                    size: 21,
                    color: color,
                  ),
                ),
              ),
            ),
          );
    return IgnorePointer(
      ignoring: hidden,
      child: ExcludeSemantics(
        excluding: hidden,
        child: Tooltip(
          triggerMode: TooltipTriggerMode.manual,
          message: label,
          child: native ? button : FadeTransition(
            opacity: ReverseAnimation(removal),
            child: RepaintBoundary(child: button),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final color = EcjtuGlass.of(context).text;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: EcjtuMetrics.columnForContext(
          context,
          MediaQuery.sizeOf(context),
        ).horizontalPadding,
      ).copyWith(top: EcjtuMobileHeader.topGap + 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: EcjtuMobileHeader.toolbarExtent,
            child: Row(
              children: [
                _leading(context, color, reduce),
                Expanded(
                  child: SizedBox(
                    width: double.infinity,
                    child: EcjtuInkCenter(
                      inkCenterEm: .3795,
                      text: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          height: 1.2,
                          decoration: TextDecoration.none,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox.square(
                  key: const ValueKey("sheet-actions"),
                  dimension: 44,
                  child: IosPlatform.usesSystemGlass ? trailing : AnimatedSwitcher(
                    duration: Duration(milliseconds: reduce ? 0 : 240),
                    transitionBuilder: symbol,
                    child: trailing,
                  ),
                ),
              ],
            ),
          ),
          if (editorProgress != null && editor != null)
            _DirectoryEditor(
              animation: editorProgress!,
              active: editorActive,
              editor: editor!,
            )
          else
            _SheetSearchSlot(editor: editor, active: editorActive, reduced: reduce),
        ],
      ),
    );
  }
}

class _EditorClip extends CustomClipper<Rect> {
  const _EditorClip(this.progress) : super(reclip: progress);
  final Animation<double> progress;

  @override
  Rect getClip(Size size) {
    final clearance = MobileSheetHeader.searchClearance.transform(progress.value);
    return Rect.fromLTRB(-32, -24, size.width + 32,
        size.height * clearance + 24 * const Interval(.80, 1).transform(progress.value));
  }

  @override
  bool shouldReclip(_EditorClip oldClipper) => progress != oldClipper.progress;
}

class _DirectoryEditor extends StatusTransitionWidget {
  const _DirectoryEditor({
    required super.animation,
    required this.active,
    required this.editor,
  });

  final bool active;
  final Widget editor;

  @override
  Widget build(BuildContext context) {
    final separateIme = Theme.of(context).platform == TargetPlatform.android;
    final reveal = animation.drive(
      CurveTween(curve: const Interval(.04, .94, curve: Curves.easeInOut)),
    );
    return Offstage(
      offstage: animation.isDismissed && !active,
      child: BackdropSampling(
        paused: !animation.isCompleted || BackdropSampling.pausedOf(context),
        child: MobileSearchSlot(
          active: active && (!separateIme || animation.isCompleted),
          holdFocus: separateIme && !animation.isDismissed,
          child: ClipRect(
            clipper: _EditorClip(animation),
            child: FadeTransition(
              opacity: reveal,
              child: Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: SizedBox(
                  height: MobileSheetHeader.searchHeight - 12,
                  width: double.infinity,
                  child: RepaintBoundary(child: editor),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetSearchSlot extends StatefulWidget {
  const _SheetSearchSlot({required this.editor, required this.active, required this.reduced});

  final Widget? editor;
  final bool active, reduced;

  @override
  State<_SheetSearchSlot> createState() => _SheetSearchSlotState();
}

class _SheetSearchSlotState extends State<_SheetSearchSlot> {
  bool _ready = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active && widget.editor != null;
    // The sheet releases sampling once its entrance animation has settled.
    final moving = BackdropSampling.pausedOf(context);
    if (active || !moving) _ready = true;
    return TweenAnimationBuilder<double>(
      duration: widget.reduced
          ? Duration.zero
          : Duration(milliseconds: active ? 250 : 190),
      curve: MobileSheetHeader.searchCurve,
      tween: Tween<double>(end: active ? 1 : 0),
      builder: (_, value, child) => child == null
          ? const SizedBox.shrink()
          : Offstage(
              offstage: value == 0 && !active,
              child: BackdropSampling(
                paused: !active || value < 1 || moving,
                child: MobileSearchSlot.reveal(value, child),
              ),
            ),
      child: !_ready || widget.editor == null
          ? null
          : MobileSearchSlot(
              active: active,
              child: Padding(
                key: const ValueKey('sheet-editor'),
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: SizedBox(
                  height: MobileSheetHeader.searchHeight - 12,
                  width: double.infinity,
                  child: RepaintBoundary(child: widget.editor),
                ),
              ),
            ),
    );
  }
}

class MobileSheetViewport extends StatelessWidget {
  const MobileSheetViewport({
    super.key,
    required this.header,
    required this.content,
    this.search,
    this.glassHeader = false,
    this.headerOverContent,
    this.sourceKey,
  });
  final GlobalKey? sourceKey;
  final Widget header, content;
  final Widget? search;
  final bool glassHeader;
  final ValueListenable<bool>? headerOverContent;
  static const inset = 84.0;
  @override
  Widget build(BuildContext context) {
    final base = mobileSheetColor(context);
    return NativeBackdropStack(
      sheet: true,
      sourceKey: sourceKey,
      coveredHeader: !glassHeader,
      children: [
        content,
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: inset + 6,
          child: IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (!IosPlatform.usesSystemGlass && ui.ImageFilter.isShaderFilterSupported)
                  if (headerOverContent case final over?)
                    ValueListenableBuilder<bool>(
                      valueListenable: over,
                      child: const liquid.ProgressiveBlur(maxSigma: 3, falloff: 1.4),
                      builder: (_, visible, blur) => visible ? blur! : const SizedBox.shrink(),
                    )
                  else
                    const liquid.ProgressiveBlur(maxSigma: 3, falloff: 1.4),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, .22, .44, .58, .69, .78, .9, 1],
                      colors: [
                        for (final a
                            in glassHeader
                                ? const [1.0, .9, .73, .6, .45, .26, .08, 0.0]
                                : const [
                                    1.0,
                                    1.0,
                                    1.0,
                                    1.0,
                                    .995,
                                    .76,
                                    .2,
                                    0.0,
                                  ])
                          base.withValues(alpha: a),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Stack(
          children: [
            Positioned(top: 0, left: 0, right: 0, child: header),
            if (search != null)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, .25, .65, 1],
                      colors: [
                        for (final alpha in const [0.0, .08, .48, .9])
                          base.withValues(alpha: alpha),
                      ],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    child: search,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
