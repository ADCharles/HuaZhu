import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/services.dart';

import '../platform/ios_platform.dart';
import 'ecjtu_ios_icon_button.dart';

/// The same host is kept during an interactive route transition. Only the
/// shape's frame changes at gesture frequency, not the channel configuration.
class _GlassView extends StatefulWidget {
  const _GlassView(this.kind, this.values, {this.onEvent, super.key});

  final String kind;
  final Map<String, Object?> values;
  final void Function(String, int)? onEvent;

  @override
  State<_GlassView> createState() => _GlassViewState();
}

class _GlassViewState extends State<_GlassView> {
  MethodChannel? _channel;
  Map<String, Object?>? _sent, _creation;

  Map<String, Object?> get _configuration => {
    'kind': widget.kind,
    'dark': Theme.of(context).brightness == Brightness.dark,
    ...widget.values,
  };

  void _sync() {
    final channel = _channel;
    if (channel == null) return;
    final next = _configuration;
    if (_sent != null &&
        next.length == _sent!.length &&
        next.keys.every((key) {
          final a = _sent![key], b = next[key];
          return a is List && b is List ? listEquals(a, b) : a == b;
        }))
      return;
    _sent = next;
    unawaited(channel.invokeMethod<void>('update', next));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_GlassView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initial = _creation ??= _configuration;
    final menu = widget.kind == 'context';
    return UiKitView(
      viewType: 'huazhu/ios_glass',
      creationParams: initial,
      creationParamsCodec: const StandardMessageCodec(),
      hitTestBehavior: menu
          ? PlatformViewHitTestBehavior.translucent
          : PlatformViewHitTestBehavior.opaque,
      gestureRecognizers: {
        if (menu)
          Factory<OneSequenceGestureRecognizer>(LongPressGestureRecognizer.new)
        else if (widget.kind == 'slider')
          Factory<OneSequenceGestureRecognizer>(
            HorizontalDragGestureRecognizer.new,
          )
        else if (widget.kind == 'toolbar' || widget.kind == 'segment')
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
      onPlatformViewCreated: (id) {
        if (!mounted) return;
        final channel = MethodChannel('huazhu/ios_glass/$id');
        _channel?.setMethodCallHandler(null);
        _channel = channel;
        _sent = initial;
        channel.setMethodCallHandler((call) async {
          if (mounted && call.arguments is int) {
            widget.onEvent?.call(call.method, call.arguments as int);
          }
        });
        _sync();
      },
    );
  }
}

typedef IosToolbarItem = (String, String, VoidCallback?);

class IosGlassToolbar extends StatelessWidget {
  IosGlassToolbar({
    super.key,
    required this.actions,
    required this.color,
    this.visible,
    this.reservePair = false,
    this.browser = false,
    this.plain = false,
    this.progress,
  }) : assert(actions.isNotEmpty && (browser || actions.length <= 2)),
       assert(!plain || (!browser && actions.length == 1));
  final List<IosToolbarItem> actions;
  final Color color;
  final bool? visible;
  final bool reservePair, browser, plain;
  final int? progress;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: plain ? 34 : 44,
    width: browser
        ? double.infinity
        : plain
        ? 34
        : reservePair || actions.length > 1
        ? 92
        : 44,
    child: _GlassView(
      'toolbar',
      {
        if (visible != null) 'visible': visible,
        'browser': browser,
        'plain': plain,
        'progress': progress,
        'symbols': [for (final action in actions) action.$1],
        'labels': [for (final action in actions) action.$2],
        'enabled': [for (final action in actions) action.$3 != null],
        'color': color.toARGB32(),
      },
      key: ValueKey((browser, plain)),
      onEvent: (event, index) {
        if (event == 'select' && index >= 0 && index < actions.length) {
          actions[index].$3?.call();
        }
      },
    ),
  );
}

class IosGlassSurface extends StatelessWidget {
  const IosGlassSurface({
    super.key,
    required this.child,
    this.radius,
    this.interactive = false,
  });
  final Widget child;
  final double? radius;
  final bool interactive;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned.fill(
        child: ExcludeSemantics(
          child: IgnorePointer(
            ignoring: !interactive,
            child: _GlassView('surface', {
              'radius': radius,
              'interactive': interactive,
            }),
          ),
        ),
      ),
      child,
    ],
  );
}

/// A transparent menu button keeps the original label, badge and hit area.
class IosMenuTrigger extends StatelessWidget {
  const IosMenuTrigger({
    super.key,
    required this.label,
    required this.items,
    required this.onSelected,
    required this.child,
    this.selected = -1,
    this.symbols = const [],
  });
  final String label;
  final List<String> items, symbols;
  final int selected;
  final ValueChanged<int>? onSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ExcludeSemantics(child: IgnorePointer(child: child)),
      Positioned.fill(
        child: EcjtuIosIconButton(
          symbol: 'chevron.down',
          label: label,
          menuOnly: true,
          color: Theme.of(context).colorScheme.onSurface,
          menu: items,
          menuSymbols: symbols,
          selectedIndex: selected,
          onPressed: onSelected != null && items.isNotEmpty ? () {} : null,
          onSelected: onSelected,
          fallback: const SizedBox.shrink(),
        ),
      ),
    ],
  );
}

class IosRowMenu extends StatelessWidget {
  const IosRowMenu({
    super.key,
    required this.identity,
    required this.title,
    required this.items,
    required this.symbols,
    required this.onSelected,
    required this.onTap,
    required this.child,
    this.destructive = -1,
  });
  final String identity, title;
  final VoidCallback onTap;
  final List<String> items, symbols;
  final int destructive;
  final ValueChanged<int> onSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: _GlassView(
          'context',
          {
            'identity': identity,
            'label': title,
            'labels': items,
            'symbols': symbols,
            'destructive': destructive,
          },
          key: ValueKey(identity),
          onEvent: (event, index) {
            if (event == 'select' && index >= 0 && index < items.length)
              onSelected(index);
          },
        ),
      ),
      // Enter the gesture arena before the platform view, whose team wins
      // unclaimed sequences on pointer-up. Vertical drags still go to the list.
      GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTap,
        child: IgnorePointer(child: child),
      ),
    ],
  );
}

class IosGlassSegments extends StatelessWidget {
  const IosGlassSegments({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) => _GlassView(
    'segment',
    {'labels': labels, 'value': index, 'enabled': onChanged != null},
    onEvent: (event, next) {
      if (event == 'select' &&
          next >= 0 &&
          next < labels.length &&
          next != index) {
        onChanged?.call(next);
      }
    },
  );
}

class IosFontSlider extends StatelessWidget {
  const IosFontSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onStart,
    required this.onPreview,
    required this.onCommit,
  });
  final String label;
  final int value;
  final VoidCallback onStart;
  final ValueChanged<int> onPreview, onCommit;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: _GlassView(
      'slider',
      {'label': label, 'value': value},
      onEvent: (event, next) {
        final percent = next.clamp(90, 130);
        switch (event) {
          case 'start':
            onStart();
          case 'preview':
            onPreview(percent);
          case 'commit':
          case 'cancel':
            onCommit(percent);
        }
      },
    ),
  );
}

Future<bool> showIosGlassAlert(
  BuildContext context, {
  required String title,
  String? message,
  required String action,
  String? cancel,
  bool destructive = false,
}) async {
  final accepted = await IosPlatform.channel
      .invokeMethod<bool>('presentGlassAlert', {
        'title': title,
        'message': message,
        'action': action,
        'cancel': cancel,
        'destructive': destructive,
        'dark': Theme.of(context).brightness == Brightness.dark,
      });
  return context.mounted && accepted == true;
}

/// A UIKit-hosted SwiftUI popover. The anchor stays in the Flutter layout,
/// while the system owns presentation, keyboard avoidance and dismissal.
class IosListPopover extends StatelessWidget {
  const IosListPopover({
    super.key,
    required this.label,
    required this.items,
    required this.onSelected,
    required this.child,
    this.subtitles = const [],
    this.symbols = const [],
    this.details = const [],
    this.selected = -1,
    this.destructive = -1,
    this.search,
    this.onOpen,
    this.onClose,
    this.enabled = true,
  });

  final String label;
  final List<String> items, subtitles, symbols, details;
  final int selected, destructive;
  final String? search;
  final bool enabled;
  final VoidCallback? onOpen, onClose;
  final ValueChanged<int> onSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      IgnorePointer(child: ExcludeSemantics(child: child)),
      Positioned.fill(
        child: _GlassView(
          'popover',
          {
            'label': label,
            'labels': items,
            'subtitles': subtitles,
            'symbols': symbols,
            'details': details,
            'value': selected,
            'destructive': destructive,
            'search': search,
            'enabled': enabled,
          },
          onEvent: (event, index) {
            switch (event) {
              case 'open':
                onOpen?.call();
              case 'close':
                onClose?.call();
              case 'select':
                if (enabled && index >= 0 && index < items.length)
                  onSelected(index);
            }
          },
        ),
      ),
    ],
  );
}
