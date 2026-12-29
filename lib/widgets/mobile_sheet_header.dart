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
import 'package:flutter/material.dart' show Tooltip, TooltipTriggerMode;
import 'package:flutter/cupertino.dart';
import 'mobile_chrome_button.dart';
import 'ecjtu_mobile_shell.dart' show EcjtuMobileHeader, PaneGlassPulse;
import '../theme/ecjtu_glass.dart';

class MobileSheetHeader extends StatelessWidget {
  const MobileSheetHeader({
    super.key,
    required this.title,
    required this.close,
    required this.onBack,
    this.trailing,
    this.editor,
    this.editorActive = true,
    this.backLabel,
  });
  final String title;
  final String? backLabel;
  final Widget? trailing, editor;
  final bool close, editorActive;
  final VoidCallback onBack;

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
                if (editor != null && editorActive)
                  const SizedBox.square(dimension: 44)
                else
                  Tooltip(
                    triggerMode: TooltipTriggerMode.manual,
                    message: backLabel ?? (close ? '关闭设置' : '返回设置'),
                    child: IosPlatform.usesSystemGlass
                        ? IosGlassToolbar(color: color, actions: [
                            (close ? 'xmark' : 'chevron.left',
                             backLabel ?? (close ? '关闭设置' : '返回设置'), onBack),
                          ])
                        : TweenAnimationBuilder<double>(
                      duration: Duration(milliseconds: reduce ? 0 : 500),
                      tween: Tween<double>(
                        begin: close ? 1 : 0,
                        end: close ? 1 : 0,
                      ),
                      builder: (_, value, child) => Transform.scale(
                        scale: PaneGlassPulse.scaleAt(
                          close ? value : 1 - value,
                        ),
                        child: child,
                      ),
                      child: MobileChromeButton(
                        onTap: onBack,
                        icon: AnimatedSwitcher(
                          duration: Duration(milliseconds: reduce ? 0 : 500),
                          transitionBuilder: symbol,
                          child: Icon(
                            close
                                ? CupertinoIcons.xmark
                                : CupertinoIcons.chevron_left,
                            key: ValueKey(close),
                            size: 21,
                            color: color,
                          ),
                        ),
                      ),
                    ),
                  ),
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
          _SheetSearchSlot(editor: editor, active: editorActive, reduced: reduce),
        ],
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
                paused: !active || value < .65 || moving,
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
                  height: 44,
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
    this.sourceKey,
  });
  final GlobalKey? sourceKey;
  final Widget header, content;
  final Widget? search;
  final bool glassHeader;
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
