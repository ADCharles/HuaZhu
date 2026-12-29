import 'package:flutter/material.dart';

class EcjtuPaneSurface extends StatefulWidget {
  const EcjtuPaneSurface({
    super.key,
    required this.child,
    this.contentKey,
    this.backEnabled = true,
    this.ownsSystemBack = false,
    this.onModalBarrierChanged,
  });
  final Widget child;
  final GlobalKey? contentKey;
  final bool backEnabled;
  final bool ownsSystemBack;
  final ValueChanged<Color?>? onModalBarrierChanged;

  @override
  State<EcjtuPaneSurface> createState() => _EcjtuPaneSurfaceState();
}

class _EcjtuPaneSurfaceState extends State<EcjtuPaneSurface> {
  late final _child = ValueNotifier(widget.child);
  final _navigator = GlobalKey<NavigatorState>();
  late final _modalObserver = _PaneModalObserver(
    (color) => widget.onModalBarrierChanged?.call(color),
  );
  bool _canHandleBack = false;

  @override
  void didUpdateWidget(EcjtuPaneSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    _child.value = widget.child;
  }

  @override
  void dispose() {
    _child.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => TickerMode(
      enabled: ModalRoute.isCurrentOf(context) ?? true,
      child: ClipRect(
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(size: constraints.biggest),
          child: EcjtuPaneDialogScope(
            child: PopScope<Object?>(
              canPop: !widget.backEnabled || (!widget.ownsSystemBack && !_canHandleBack),
              onPopInvokedWithResult: (didPop, result) {
                if (!didPop && widget.backEnabled && (widget.ownsSystemBack || _canHandleBack)) {
                  _navigator.currentState?.maybePop(result);
                }
              },
              child: NotificationListener<NavigationNotification>(
                onNotification: (notification) {
                  if (_canHandleBack != notification.canHandlePop) {
                    setState(() => _canHandleBack = notification.canHandlePop);
                  }
                  return true;
                },
                child: Navigator(
                  key: _navigator,
                  observers: [_modalObserver],
                  onGenerateRoute: (_) => PageRouteBuilder<void>(
                    transitionDuration: Duration.zero,
                    reverseTransitionDuration: Duration.zero,
                    pageBuilder: (_, _, _) => Builder(
                      key: widget.contentKey,
                      builder: (_) => ValueListenableBuilder<Widget>(
                        valueListenable: _child,
                        builder: (_, child, _) => child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _PaneModalObserver extends NavigatorObserver {
  _PaneModalObserver(this.onChanged);

  final ValueChanged<Color?> onChanged;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    final barrier = topRoute is PopupRoute ? topRoute.barrierColor : null;
    onChanged(barrier?.a == 0 ? null : barrier);
  }
}

class EcjtuPaneDialogScope extends InheritedWidget {
  const EcjtuPaneDialogScope({super.key, required super.child});

  static bool contains(BuildContext context) =>
      context.getInheritedWidgetOfExactType<EcjtuPaneDialogScope>() != null;

  @override
  bool updateShouldNotify(EcjtuPaneDialogScope oldWidget) => false;
}
