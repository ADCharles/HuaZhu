import 'package:flutter/widgets.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling;

import '../../theme/ecjtu_theme.dart' show EcjtuColors;
import '../../widgets/ecjtu_mobile_workspace.dart' show EcjtuPaneMotion;

class MobileWebViewHost extends StatefulWidget {
  const MobileWebViewHost({
    super.key,
    required this.identity,
    required this.create,
    required this.deferOnExit,
  });

  final Object identity;
  final Widget Function() create;
  final bool deferOnExit;

  @override
  State<MobileWebViewHost> createState() => _MobileWebViewHostState();
}

class _MobileWebViewHostState extends State<MobileWebViewHost> {
  Widget? _view;
  bool _leaving = false;

  @override
  void didUpdateWidget(MobileWebViewHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.identity != widget.identity) {
      _view = null;
      _leaving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Constructing InAppWebView also creates its platform adapter and scripts.
    if (_view case final view?) return view;
    if (widget.deferOnExit) {
      final pane = context.getInheritedWidgetOfExactType<EcjtuPaneMotion>();
      if (pane != null && pane.fullScreen && !pane.blurHeader) {
        if (pane.closing) _leaving = true;
        // Preparation can finish during a reverse transition. Only an
        // interrupted exit should still need a new platform view afterwards.
        if (_leaving &&
            (BackdropSampling.pausedOf(context) ||
                pane.closing ||
                pane.chromeProgress == 0)) {
          return ColoredBox(color: EcjtuColors.pageFor(context));
        }
      }
    }
    return _view = widget.create();
  }
}
