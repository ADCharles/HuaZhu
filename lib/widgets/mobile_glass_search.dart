import 'package:flutter/material.dart' show InputDecoration, InputBorder;
import 'ecjtu_native_controls.dart';
import 'ecjtu_text_field.dart';
import 'ios_glass.dart';
import '../platform/ios_platform.dart';
import 'dart:ui' as ui;
import 'package:liquid_glass_widgets/kyant_backdrop.dart'
    show BackdropLensSampler, BackdropSampling, LocalBackdropScope, NativeBackdrop;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import '../theme/ecjtu_glass.dart';
import '../theme/ecjtu_theme.dart';
import 'mobile_chrome_button.dart';

/// The editor keeps its final constraints even while the row is collapsing.
class MobileSearchSlot extends InheritedWidget {
  MobileSearchSlot({
    super.key,
    required this.active,
    bool holdFocus = false,
    required Widget child,
  }) : super(
         child: ExcludeSemantics(
           excluding: !active,
           child: ExcludeFocus(
             excluding: !active && !holdFocus,
             child: IgnorePointer(ignoring: !active, child: child),
           ),
         ),
       );

  final bool active;

  @override
  bool updateShouldNotify(MobileSearchSlot oldWidget) =>
      active != oldWidget.active;

  // Let the row make room before the ink appears. Clipping the glass to
  // the animated height would cut the shadow off until the very last frame.
  static Widget reveal(double progress, Widget child) => Align(
    alignment: Alignment.topCenter,
    heightFactor: progress,
    child: Opacity(
      opacity: Curves.easeInCubic.transform(progress),
      child: child,
    ),
  );
}

/// Only the endpoints change the editor's focus and sampling policy.
class MobileSearchTransition extends StatusTransitionWidget {
  const MobileSearchTransition({
    super.key,
    required super.animation,
    required this.visible,
    required this.holdKeyboard,
    required this.child,
  });

  final bool visible, holdKeyboard;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ready = visible && animation.isCompleted;
    return BackdropSampling(
      paused: !ready || BackdropSampling.pausedOf(context),
      child: MobileSearchSlot(
        active: holdKeyboard ? ready : visible,
        holdFocus: holdKeyboard && !animation.isDismissed,
        child: child,
      ),
    );
  }
}

class MobileGlassSearch extends StatefulWidget {
  const MobileGlassSearch({
    super.key,
    required this.placeholder,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.inScene = false,
    this.height = fieldHeight,
  });

  static bool supported(BuildContext context) =>
      EcjtuMetrics.phoneLayout(context);

  final String placeholder;
  static const fieldHeight = 36.0;
  final double height;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged, onSubmitted;
  final bool autofocus, inScene;

  @override
  State<MobileGlassSearch> createState() => _MobileGlassSearchState();
}

class _MobileGlassSearchState extends State<MobileGlassSearch> {
  final _internal = FocusNode();
  FocusNode get _focus => widget.focusNode ?? _internal;

  FocusNode? _autofocus;
  Widget? _editor;

  @override
  void didUpdateWidget(MobileGlassSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.focusNode != widget.focusNode ||
        oldWidget.placeholder != widget.placeholder ||
        oldWidget.height != widget.height ||
        oldWidget.inScene != widget.inScene ||
        oldWidget.onChanged != widget.onChanged ||
        oldWidget.onSubmitted != widget.onSubmitted) {
      _editor = null;
    }
  }

  void _focusAfterLayout(FocusNode target) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _autofocus != target ||
          ModalRoute.isCurrentOf(context) == false ||
          !target.canRequestFocus ||
          target.hasFocus) {
        return;
      }
      target.requestFocus();
    });
  }

  @override
  void dispose() {
    _internal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.autofocus &&
        (context.dependOnInheritedWidgetOfExactType<MobileSearchSlot>()?.active ??
            true);
    final target = active ? _focus : null;
    if (target != null && target != _autofocus) _focusAfterLayout(target);
    _autofocus = target;
    // Keep theme and accessibility dependencies on the editor itself. Slot
    // visibility and parent layout changes need not reconfigure the glass.
    return _editor ??= Builder(builder: _buildEditor);
  }

  Widget _buildEditor(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    final style = DefaultTextStyle.of(context).style.copyWith(
      decoration: TextDecoration.none,
      fontSize: 15,
      fontWeight: FontWeight.w400,
      height: 20 / 15,
      color: colors.text,
    );
    if (IosPlatform.usesSystemGlass) {
      return SizedBox(
        height: 44,
        child: Center(child: SizedBox(
          height: widget.height,
          child: ValueListenableBuilder<bool?>(
            valueListenable: EcjtuNativeControls.systemSearch,
            builder: (context, _, _) {
              if (EcjtuTextField.usesSystemSearch) {
                return EcjtuTextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: widget.placeholder,
                    border: InputBorder.none,
                  ),
                  style: style,
                );
              }
              return IosGlassSurface(
                child: CupertinoSearchTextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  placeholder: widget.placeholder,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  backgroundColor: CupertinoColors.transparent,
                  style: style,
                  placeholderStyle: style.copyWith(color: colors.muted),
                ),
              );
            },
          ),
        )),
      );
    }
    final androidSheet = defaultTargetPlatform == TargetPlatform.android &&
        CupertinoSheetRoute.hasParentSheet(context);
    final useLens = widget.inScene &&
        androidSheet &&
        NativeBackdrop.enabled &&
        !ui.ImageFilter.isShaderFilterSupported &&
        !MediaQuery.highContrastOf(context) &&
        !MediaQuery.disableAnimationsOf(context) &&
        BackdropLensSampler.hasSheetSource(context);
    final material = MobileChromeButton.overText(context);
    final field = liquid.GlassSearchBar(
      height: widget.height,
      controller: widget.controller,
      focusNode: _focus,
      autofocus: false,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      placeholder: widget.placeholder,
      textStyle: style,
      placeholderStyle: style.copyWith(color: colors.muted),
      searchIconColor: colors.text,
      clearIconColor: colors.muted,
      clearButtonSemanticLabel: '清除',
      useOwnLayer: true,
      quality: liquid.GlassQuality.premium,
      settings: material.copyWith(
        blur: useLens ? 0 : material.blur,
        lensModel: androidSheet
            ? liquid.GlassLensModel.paraxial
            : liquid.GlassLensModel.backdropBar,
        backdropLens: (height: 12.0, amount: 24.0),
      ),
    );
    return LocalBackdropScope(
      child: SizedBox(
        height: 44,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _focus.requestFocus(),
          child: Center(
            child: useLens
                ? BackdropLensSampler(
                    radius: widget.height / 2,
                    retainWhenPaused: false,
                    child: field,
                  )
                : field,
          ),
        ),
      ),
    );
  }
}
