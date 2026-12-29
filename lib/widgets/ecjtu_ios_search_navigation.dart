import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/ios_platform.dart';
import 'ecjtu_mobile_workspace.dart';
import 'ecjtu_native_controls.dart';
import 'ecjtu_ios_input_reveal.dart';

class EcjtuSearchDismissed extends Notification {}

/// UIKit has reached the final material fade; release the row in that same beat.
class EcjtuSearchDismissing extends Notification {}

/// A contained UIKit search controller owns the search slot and its transition.
/// Business headings and actions remain outside its presentation context.
class EcjtuIosSearchNavigation extends StatefulWidget {
  const EcjtuIosSearchNavigation({
    super.key,
    required this.title,
    required this.query,
    required this.expanded,
    this.onToggle,
    this.onDetails,
    this.active = false,
    this.focusOnMount = false,
    this.fadeOnClose = true,
    this.contentStartInset = 0,
    this.height = 44,
    this.onSubmitted,
    this.onDismissed,
    required this.onQueryChanged,
    required this.onActiveChanged,
  });

  final String title, query;
  final bool expanded;
  final VoidCallback? onToggle, onDetails;
  final bool active;
  final bool focusOnMount;
  final bool fadeOnClose;
  final double contentStartInset;
  final double height;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onDismissed;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<bool> onActiveChanged;

  static bool get supported =>
      defaultTargetPlatform == TargetPlatform.iOS &&
      EcjtuNativeControls.useSystemSearch(
        int.tryParse(IosPlatform.info.systemVersion.split('.').first) ?? 0,
      );

  @override
  State<EcjtuIosSearchNavigation> createState() =>
      _EcjtuIosSearchNavigationState();
}

class _EcjtuIosSearchNavigationState extends State<EcjtuIosSearchNavigation> {
  MethodChannel? _channel;
  Map<String, Object>? _sent;
  int _request = 0;
  int _queryRevision = 0;
  int? _completedDismissal;
  bool _focused = false;

  Map<String, Object> get _configuration {
    final workspace = EcjtuMobileWorkspace.of(context);
    return {
      'request': _request,
      'focus': widget.active && (widget.focusOnMount || _request > 0),
      'fadeOnClose': widget.fadeOnClose,
      'queryRevision': _queryRevision,
      'paintInset': 64.0,
      'contentStartInset': widget.contentStartInset,
      'title': widget.title,
      'active': widget.active,
      'query': widget.query,
      'expanded': widget.expanded,
      'dark': Theme.of(context).brightness == Brightness.dark,
      'accent': Theme.of(context).colorScheme.primary.toARGB32(),
      'visible':
          TickerMode.valuesOf(context).enabled &&
          (ModalRoute.of(context)?.isCurrent ?? true) &&
          !(workspace?.retained == true && (workspace?.progress ?? 0) > 0),
    };
  }

  void _sync() {
    if (_channel == null) return;
    final values = _configuration;
    if (mapEquals(values, _sent)) return;
    _sent = values;
    unawaited(_channel!.invokeMethod<void>('update', values));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(EcjtuIosSearchNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _request++;
    _sync();
  }

  void _dismissed() {
    if (!mounted || widget.active || _completedDismissal == _request) return;
    _completedDismissal = _request;
    EcjtuSearchDismissed().dispatch(context);
    widget.onDismissed?.call();
  }

  @override
  void dispose() {
    unawaited(_channel?.invokeMethod<void>('dispose'));
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EcjtuIosInputReveal(
    active: widget.active && _configuration['visible'] == true && _focused,
    child: SizedBox(
      // The platform view owns only the 44pt touch slot. UIKit keeps its larger
      // drawing surface inside the native host, outside the touch interceptor.
      height: widget.height,
      child: LayoutBuilder(
        // Scale the complete system control as a unit. Its navigation container
        // still lays out at UIKit's natural size, including its native animation.
        builder: (context, bounds) => OverflowBox(
          minWidth: bounds.maxWidth * 44 / widget.height,
          maxWidth: bounds.maxWidth * 44 / widget.height,
          minHeight: 44,
          maxHeight: 44,
          child: Transform.scale(
            scale: widget.height / 44,
            child: IgnorePointer(
              ignoring: !widget.active || _configuration['visible'] != true,
              child: UiKitView(
                viewType: 'ecjtu/ios_search_navigation',
                gestureRecognizers: {
                  Factory<OneSequenceGestureRecognizer>(
                    EagerGestureRecognizer.new,
                  ),
                },
                creationParams: _configuration,
                creationParamsCodec: const StandardMessageCodec(),
                onPlatformViewCreated: (id) {
                  if (!mounted) return;
                  _channel = MethodChannel('ecjtu/ios_search_navigation/$id')
                    ..setMethodCallHandler((call) async {
                      if (!mounted) return;
                      final payload = call.arguments;
                      if (payload is Map && payload.containsKey('request')) {
                        final request = payload['request'];
                        // UIKit may complete its own Cancel before Flutter has echoed
                        // the inactive state. That completion still belongs to this
                        // close, but must never remove a newly reopened search.
                        final completingCancel =
                            (call.method == 'dismissed' ||
                                call.method == 'dismissing') &&
                            !widget.active &&
                            request == _request - 1;
                        if (request != _request && !completingCancel) return;
                      }
                      switch (call.method) {
                        case 'focus':
                          setState(() => _focused = payload == true);
                        case 'query':
                          if (payload is Map) {
                            _queryRevision = payload['revision'] as int;
                            widget.onQueryChanged(payload['query'] as String);
                          } else {
                            widget.onQueryChanged(payload as String);
                          }
                        case 'submit':
                          widget.onSubmitted?.call(call.arguments as String);
                        case 'dismissed':
                          if (!widget.active) {
                            _dismissed();
                          } else {
                            // Reduce Motion can complete cancellation before the
                            // parent has rebuilt with active == false.
                            final request = _request;
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (_request == request + 1) _dismissed();
                            });
                          }
                        case 'dismissing':
                          widget.onActiveChanged(false);
                          EcjtuSearchDismissing().dispatch(context);
                        case 'active':
                          widget.onActiveChanged(
                            payload is Map
                                ? payload['active'] == true
                                : payload == true,
                          );
                        case 'toggle':
                          widget.onToggle?.call();
                        case 'details':
                          widget.onDetails?.call();
                      }
                    });
                  _sent = null;
                  _sync();
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
