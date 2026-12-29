import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../platform/ios_platform.dart';
import 'ecjtu_native_controls.dart';
import 'ecjtu_ios_input_reveal.dart';

/// Sent after UIKit has a measured editor and an attached Dart event handler.
class EcjtuNativeEditorReady extends Notification {}

/// UIKit editing on iOS 26; all other platforms keep the existing TextField.
/// Keeping the public TextField contract also preserves validation and AI policy.
class EcjtuTextField extends TextField {
  const EcjtuTextField({
    super.key,
    super.controller,
    super.focusNode,
    super.decoration,
    super.keyboardType,
    super.textInputAction,
    super.textCapitalization,
    super.style,
    super.strutStyle,
    super.textAlign,
    super.textAlignVertical,
    super.textDirection,
    super.autofocus,
    super.obscuringCharacter,
    super.obscureText,
    super.autocorrect,
    super.smartDashesType,
    super.smartQuotesType,
    super.enableSuggestions,
    super.maxLines,
    super.minLines,
    super.expands,
    super.readOnly,
    super.showCursor,
    super.maxLength,
    super.maxLengthEnforcement,
    super.onChanged,
    super.onEditingComplete,
    super.onSubmitted,
    super.inputFormatters,
    super.enabled,
    super.cursorWidth,
    super.cursorHeight,
    super.cursorRadius,
    super.cursorOpacityAnimates,
    super.cursorColor,
    super.keyboardAppearance,
    super.scrollPadding,
    super.enableInteractiveSelection,
    super.selectAllOnFocus,
    super.selectionControls,
    super.onTap,
    super.onTapOutside,
    super.mouseCursor,
    super.buildCounter,
    super.scrollController,
    super.scrollPhysics,
    super.autofillHints,
    super.contentInsertionConfiguration,
    super.clipBehavior,
    super.restorationId,
    super.enableIMEPersonalizedLearning,
    super.contextMenuBuilder,
    super.canRequestFocus,
    this.centerSingleLineInk = false,
  });

  final bool centerSingleLineInk;

  static bool get usesUIKit =>
      defaultTargetPlatform == TargetPlatform.iOS &&
      (int.tryParse(IosPlatform.info.systemVersion.split('.').first) ?? 0) >=
          26;

  static bool get usesSystemSearch =>
      defaultTargetPlatform == TargetPlatform.iOS &&
      EcjtuNativeControls.useSystemSearch(
        int.tryParse(IosPlatform.info.systemVersion.split('.').first) ?? 0,
      );

  bool get _requiresPlatformField {
    final search =
        maxLines == 1 &&
        !obscureText &&
        ((decoration?.hintText?.contains('搜索') ?? false) ||
            (IosPlatform.usesSystemGlass && textInputAction == TextInputAction.search));
    final adaptiveSearch =
        search &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        (int.tryParse(IosPlatform.info.systemVersion.split('.').first) ?? 0) >=
            16;
    return adaptiveSearch || usesUIKit;
  }

  @override
  State<TextField> createState() =>
      // The native field owns a platform view. Other fields keep Flutter's editing state.
      // ignore: no_logic_in_create_state
      _requiresPlatformField ? _NativeTextFieldState() : super.createState();
}

class _NativeTextFieldState extends State<TextField> {
  TextEditingController? _ownedController;
  FocusNode? _ownedFocus;
  MethodChannel? _channel;
  bool _receiving = false;
  int _focusRevision = 0;
  bool? _wasEmpty;
  (TextStyle, TextScaler, TextDirection)? _baselineKey;
  double _firstBaseline = 0;
  Map<String, Object?>? _sentConfiguration;
  double _measuredHeight = 0;
  double? _measuredBaseline;
  final _editorKey = GlobalKey();
  final _caret = ValueNotifier<Rect?>(null);
  TextEditingController get _controller =>
      widget.controller ?? (_ownedController ??= TextEditingController());
  FocusNode get _focus => widget.focusNode ?? (_ownedFocus ??= FocusNode());
  bool get _enabled => widget.enabled ?? widget.decoration?.enabled ?? true;
  bool get _multiline => widget.maxLines != 1;
  bool get _search =>
      !_multiline &&
      !widget.obscureText &&
      ((widget.decoration?.hintText?.contains('搜索') ?? false) ||
          (IosPlatform.usesSystemGlass && widget.textInputAction == TextInputAction.search));
  TextStyle get _style =>
      Theme.of(context).textTheme.bodyLarge!.merge(widget.style);

  Map<String, Object?> get _configuration => {
    'listening': _channel != null,
    'text': _controller.text,
    'start': _controller.selection.baseOffset,
    'end': _controller.selection.extentOffset,
    'enabled': _enabled,
    'readOnly': widget.readOnly,
    'secure': widget.obscureText,
    'multiline': _multiline,
    'scrollEnabled': widget.maxLines != null || widget.expands,
    'centerSingleLineInk': (widget as EcjtuTextField).centerSingleLineInk,
    'search': _search,
    'placeholder':
        widget.decoration?.labelText != null &&
            widget.decoration?.floatingLabelBehavior !=
                FloatingLabelBehavior.always &&
            !_focus.hasFocus &&
            _controller.text.isEmpty
        ? ''
        : widget.decoration?.hintText ?? '',
    'label': widget.decoration?.labelText ?? widget.decoration?.hintText ?? '',
    'dark': Theme.of(context).brightness == Brightness.dark,
    'color': (_style.color ?? Theme.of(context).colorScheme.onSurface)
        .toARGB32(),
    'accent': Theme.of(context).colorScheme.primary.toARGB32(),
    'fontSize': MediaQuery.textScalerOf(context).scale(_style.fontSize ?? 16),
    'fontFamily': _style.fontFamily,
    'fontWeight': _style.fontWeight?.value ?? 400,
    'alignment': widget.textAlign.name,
    'keyboard': widget.keyboardType.toJson(),
    'action': widget.textInputAction?.name ?? (_multiline ? 'newline' : 'done'),
    'capitalization': widget.textCapitalization.name,
    'autocorrect': widget.autocorrect ?? !widget.obscureText,
    'suggestions': widget.enableSuggestions,
    'autofill': widget.autofillHints?.toList() ?? [],
    'pasteImages': widget.contentInsertionConfiguration != null,
    'focused': _focus.hasFocus,
    'focusRevision': _focusRevision,
  };

  @override
  void initState() {
    super.initState();
    EcjtuNativeControls.systemSearch.addListener(_searchModeChanged);
    _controller.addListener(_changed);
    _focus.addListener(_focusChanged);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(TextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _ownedController)?.removeListener(_changed);
      _controller.addListener(_changed);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownedFocus)?.removeListener(_focusChanged);
      _focus.addListener(_focusChanged);
    }
    _update();
  }

  void _searchModeChanged() {
    if (!_search || !mounted) return;
    _channel?.setMethodCallHandler(null);
    _channel = null;
    _sentConfiguration = null;
    setState(() {});
  }

  void _update() {
    final channel = _channel;
    if (_receiving ||
        channel == null ||
        (_search && !EcjtuTextField.usesSystemSearch)) {
      return;
    }
    final next = _configuration;
    final previous = _sentConfiguration;
    if (previous != null &&
        next.keys.every(
          (key) => switch (key) {
            'keyboard' => mapEquals(next[key] as Map, previous[key] as Map),
            'autofill' => listEquals(next[key] as List, previous[key] as List),
            _ => next[key] == previous[key],
          },
        )) {
      return;
    }
    _sentConfiguration = next;
    unawaited(channel.invokeMethod<void>('update', next));
  }

  void _changed() {
    _update();
    final empty = _controller.text.isEmpty;
    if (_wasEmpty != empty) {
      _wasEmpty = empty;
      if (mounted) setState(() {});
    }
  }

  void _focusChanged() {
    _update();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    EcjtuNativeControls.systemSearch.removeListener(_searchModeChanged);
    _controller.removeListener(_changed);
    _focus.removeListener(_focusChanged);
    _caret.dispose();
    _ownedController?.dispose();
    _ownedFocus?.dispose();
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _handle(MethodCall call) async {
    if (!mounted) return;
    if (call.method == 'ready') {
      EcjtuNativeEditorReady().dispatch(context);
    } else if (call.method == 'caret' && call.arguments is Map) {
      final rect = call.arguments as Map;
      _caret.value = Rect.fromLTWH(
        (rect['x'] as num).toDouble(),
        (rect['y'] as num).toDouble(),
        (rect['width'] as num).toDouble(),
        (rect['height'] as num).toDouble(),
      );
    } else if (call.method == 'baseline' && call.arguments is num) {
      final baseline = (call.arguments as num).toDouble();
      if (_measuredBaseline != baseline) {
        setState(() => _measuredBaseline = baseline);
      }
    } else if (call.method == 'edit') {
      final values = Map<Object?, Object?>.from(call.arguments as Map);
      final text = values['text'] as String;
      int index(String name) =>
          (values[name] as int? ?? text.length).clamp(0, text.length);
      final composingStart = values['composingStart'] as int? ?? -1;
      final composingEnd = values['composingEnd'] as int? ?? -1;
      var next = TextEditingValue(
        text: text,
        selection: TextSelection(
          baseOffset: index('start'),
          extentOffset: index('end'),
        ),
        composing:
            composingStart >= 0 &&
                composingEnd >= composingStart &&
                composingEnd <= text.length
            ? TextRange(start: composingStart, end: composingEnd)
            : TextRange.empty,
      );
      final before = _controller.value;
      if (next.composing.isCollapsed || !next.composing.isValid) {
        for (final formatter
            in widget.inputFormatters ?? const <TextInputFormatter>[]) {
          next = formatter.formatEditUpdate(before, next);
        }
        if (widget.maxLength != null &&
            widget.maxLength! > 0 &&
            widget.maxLengthEnforcement != MaxLengthEnforcement.none) {
          next = LengthLimitingTextInputFormatter(
            widget.maxLength,
          ).formatEditUpdate(before, next);
        }
      }
      _receiving = true;
      _controller.value = next;
      _receiving = false;
      if (before.text != next.text) widget.onChanged?.call(next.text);
      // Preserve native IME marked text; send corrections only when formatting changed it.
      if (next.text != text) _update();
    } else if (call.method == 'focus') {
      final event = call.arguments;
      final focused = event is Map ? event['focused'] == true : event == true;
      if (event is Map) {
        _focusRevision = (event['revision'] as int?) ?? _focusRevision;
      }
      _receiving = true;
      if (focused) {
        _focus.requestFocus();
        widget.onTap?.call();
      } else if (_focus.hasFocus) {
        _focus.unfocus();
      }
      // Native editing begins before Flutter's deferred focus update. Apply it
      // now so a keyboard/layout rebuild cannot echo focused:false and resign
      // the editor that was just tapped.
      FocusManager.instance.applyFocusChangesIfNeeded();
      _receiving = false;
      _update();
    } else if (call.method == 'submit') {
      if (widget.onEditingComplete != null) {
        widget.onEditingComplete!();
      } else if (widget.textInputAction == TextInputAction.next) {
        _focus.nextFocus();
      } else if (widget.textInputAction == TextInputAction.previous) {
        _focus.previousFocus();
      } else {
        _focus.unfocus();
      }
      widget.onSubmitted?.call(_controller.text);
    } else if (call.method == 'height' && call.arguments is num) {
      final height = (call.arguments as num).toDouble();
      if ((height - _measuredHeight).abs() > .5) {
        setState(() => _measuredHeight = height);
      }
    } else if (call.method == 'image' && call.arguments is Uint8List) {
      widget.contentInsertionConfiguration?.onContentInserted(
        KeyboardInsertedContent(
          mimeType: 'image/png',
          uri: '',
          data: call.arguments as Uint8List,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_search && !EcjtuTextField.usesSystemSearch) {
      return TextField(
        controller: _controller,
        focusNode: _focus,
        decoration: widget.decoration,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
        textCapitalization: widget.textCapitalization,
        style: widget.style,
        strutStyle: widget.strutStyle,
        textAlign: widget.textAlign,
        textAlignVertical: widget.textAlignVertical,
        textDirection: widget.textDirection,
        autofocus: widget.autofocus,
        obscuringCharacter: widget.obscuringCharacter,
        obscureText: widget.obscureText,
        autocorrect: widget.autocorrect,
        smartDashesType: widget.smartDashesType,
        smartQuotesType: widget.smartQuotesType,
        enableSuggestions: widget.enableSuggestions,
        maxLines: widget.maxLines,
        minLines: widget.minLines,
        expands: widget.expands,
        readOnly: widget.readOnly,
        showCursor: widget.showCursor,
        maxLength: widget.maxLength,
        maxLengthEnforcement: widget.maxLengthEnforcement,
        onChanged: widget.onChanged,
        onEditingComplete: widget.onEditingComplete,
        onSubmitted: widget.onSubmitted,
        inputFormatters: widget.inputFormatters,
        enabled: widget.enabled,
        cursorWidth: widget.cursorWidth,
        cursorHeight: widget.cursorHeight,
        cursorRadius: widget.cursorRadius,
        cursorOpacityAnimates: widget.cursorOpacityAnimates,
        cursorColor: widget.cursorColor,
        keyboardAppearance: widget.keyboardAppearance,
        scrollPadding: widget.scrollPadding,
        enableInteractiveSelection: widget.enableInteractiveSelection,
        selectAllOnFocus: widget.selectAllOnFocus,
        selectionControls: widget.selectionControls,
        onTap: widget.onTap,
        onTapOutside: widget.onTapOutside,
        mouseCursor: widget.mouseCursor,
        buildCounter: widget.buildCounter,
        scrollController: widget.scrollController,
        scrollPhysics: widget.scrollPhysics,
        autofillHints: widget.autofillHints,
        contentInsertionConfiguration: widget.contentInsertionConfiguration,
        clipBehavior: widget.clipBehavior,
        restorationId: widget.restorationId,
        enableIMEPersonalizedLearning: widget.enableIMEPersonalizedLearning,
        contextMenuBuilder: widget.contextMenuBuilder,
        canRequestFocus: widget.canRequestFocus,
      );
    }
    final style = _style;
    final line =
        MediaQuery.textScalerOf(context).scale(style.fontSize ?? 16) *
        (style.height ?? 1.3);
    final baselineKey = (
      style,
      MediaQuery.textScalerOf(context),
      Directionality.of(context),
    );
    if (_baselineKey != baselineKey) {
      final painter = TextPainter(
        text: TextSpan(text: '正文', style: style),
        textDirection: baselineKey.$3,
        textScaler: baselineKey.$2,
      )..layout();
      _firstBaseline =
          painter.computeDistanceToActualBaseline(TextBaseline.alphabetic) + 4;
      painter.dispose();
      _baselineKey = baselineKey;
    }
    final firstBaseline = _firstBaseline;
    final min = line * (widget.minLines ?? 1) + 8;
    final max = widget.maxLines == null
        ? double.infinity
        : line * widget.maxLines! + 8;
    final height = _search
        ? 44.0
        : _multiline
        ? _measuredHeight.clamp(min, max)
        : line + 8;
    final nativeView = UiKitView(
      key: _editorKey,
      viewType: 'ecjtu/ios_text_field',
      // Claim long presses for UIKit's selection recognizers while leaving
      // ordinary vertical drags available to the surrounding page scroll.
      gestureRecognizers: _multiline
          ? {
              Factory<OneSequenceGestureRecognizer>(
                LongPressGestureRecognizer.new,
              ),
            }
          : const {},
      creationParams: {..._configuration, 'listening': false},
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (id) {
        if (!mounted) return;
        _channel = MethodChannel('ecjtu/ios_text_field/$id')
          ..setMethodCallHandler(_handle);
        _sentConfiguration = null;
        _update();
      },
    );
    var decoration = (widget.decoration ?? const InputDecoration())
        .applyDefaults(Theme.of(context).inputDecorationTheme);
    decoration = decoration.copyWith(
      hintText: '',
      enabled: _enabled,
      alignLabelWithHint: _multiline ? true : decoration.alignLabelWithHint,
    );
    Widget content;
    if (_search) {
      // The search editor and its trailing action share the parent's height.
      // A Column would give the editor unbounded height and force 44pt into a
      // 32/34pt search slot, even when its outer container already fits.
      final editor = LayoutBuilder(
        builder: (context, bounds) => SizedBox(
          height: bounds.hasBoundedHeight
              ? height.clamp(0.0, bounds.maxHeight)
              : height,
          child: Row(
            children: [
              Expanded(
                child: EcjtuTextField.usesUIKit
                    ? LayoutBuilder(
                        builder: (_, slot) => OverflowBox(
                          minHeight: slot.maxHeight + 12,
                          maxHeight: slot.maxHeight + 12,
                          child: nativeView,
                        ),
                      )
                    : nativeView,
              ),
              if (decoration.suffixIcon != null) decoration.suffixIcon!,
            ],
          ),
        ),
      );
      content = decoration.errorText == null
          ? editor
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                editor,
                Text(
                  decoration.errorText!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            );
    } else if (decoration.isCollapsed == true &&
        decoration.filled != true &&
        decoration.labelText == null &&
        decoration.errorText == null &&
        decoration.helperText == null &&
        decoration.prefix == null &&
        decoration.prefixText == null &&
        decoration.prefixIcon == null &&
        decoration.suffix == null &&
        decoration.suffixText == null &&
        decoration.suffixIcon == null) {
      // A genuinely undecorated native editor has no Flutter text baseline to
      // align against. Let its fixed-height slot center UIKit directly.
      content = SizedBox(
        height: widget.expands ? null : height,
        child: nativeView,
      );
    } else {
      content = InputDecorator(
        decoration: decoration,
        isFocused: _focus.hasFocus,
        isEmpty: _controller.text.isEmpty,
        textAlign: widget.textAlign,
        textAlignVertical: widget.textAlignVertical,
        child: SizedBox(
          height: widget.expands ? null : height,
          child: _NativeEditorBaseline(
            baseline: _measuredBaseline ?? firstBaseline,
            child: nativeView,
          ),
        ),
      );
    }
    return Focus(
      focusNode: _focus,
      canRequestFocus: widget.canRequestFocus && _enabled,
      skipTraversal: !_enabled || widget.readOnly,
      child: EcjtuIosInputReveal(
        active: _focus.hasFocus,
        editing: _controller,
        revealOnEdit: () => _controller.selection.isCollapsed,
        padding: widget.scrollPadding,
        caret: _caret,
        caretTarget: _editorKey,
        child: TextFieldTapRegion(child: content),
      ),
    );
  }
}

// UIKit platform views expose no first-line text baseline to InputDecorator.
class _NativeEditorBaseline extends SingleChildRenderObjectWidget {
  const _NativeEditorBaseline({required this.baseline, required super.child});
  final double baseline;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _NativeEditorBaselineBox(baseline);
  @override
  void updateRenderObject(
    BuildContext context,
    _NativeEditorBaselineBox renderObject,
  ) {
    renderObject.baseline = baseline;
  }
}

class _NativeEditorBaselineBox extends RenderProxyBox {
  _NativeEditorBaselineBox(this._baseline);
  double _baseline;
  set baseline(double value) {
    if (_baseline == value) return;
    _baseline = value;
    markNeedsLayout();
  }

  @override
  double computeDistanceToActualBaseline(TextBaseline baseline) => _baseline;
  @override
  double computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => _baseline;
}
