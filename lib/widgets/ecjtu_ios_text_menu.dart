import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Presents a native UIEditMenuInteraction for Flutter-rendered read-only text.
class EcjtuIosTextMenu extends StatefulWidget {
  const EcjtuIosTextMenu({
    super.key,
    required this.items,
    required this.anchors,
  });
  final List<ContextMenuButtonItem> items;
  final TextSelectionToolbarAnchors anchors;
  @override
  State<EcjtuIosTextMenu> createState() => _EcjtuIosTextMenuState();
}

class _EcjtuIosTextMenuState extends State<EcjtuIosTextMenu> {
  static const _channel = MethodChannel('ecjtu/ios_text_menu');
  static int _sequence = 0;
  late final _id = 'selection-${++_sequence}';
  bool _fallback = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  String _label(ContextMenuButtonItem item) {
    final local = MaterialLocalizations.of(context);
    return item.label ??
        switch (item.type) {
          ContextMenuButtonType.cut => local.cutButtonLabel,
          ContextMenuButtonType.copy => local.copyButtonLabel,
          ContextMenuButtonType.paste => local.pasteButtonLabel,
          ContextMenuButtonType.selectAll => local.selectAllButtonLabel,
          ContextMenuButtonType.delete => local.deleteButtonTooltip,
          ContextMenuButtonType.share => '分享',
          ContextMenuButtonType.lookUp => '查询',
          ContextMenuButtonType.searchWeb => '搜索网页',
          ContextMenuButtonType.liveTextInput => '扫描文本',
          _ => '',
        };
  }

  Future<void> _show() async {
    if (!mounted) return;
    final primary = widget.anchors.primaryAnchor;
    final secondary = widget.anchors.secondaryAnchor ?? primary;
    try {
      final index = await _channel.invokeMethod<int>('show', {
        'id': _id,
        'items': [for (final item in widget.items) _label(item)],
        'x': primary.dx,
        'y': primary.dy,
        'width': 1.0,
        'height': (secondary.dy - primary.dy).abs().clamp(1.0, 500.0),
        'dark': Theme.of(context).brightness == Brightness.dark,
      });
      if (!mounted) return;
      if (index != null && index >= 0 && index < widget.items.length) {
        widget.items[index].onPressed?.call();
      } else {
        ContextMenuController.removeAny();
      }
    } on MissingPluginException {
      if (mounted) setState(() => _fallback = true);
    } on PlatformException {
      if (mounted) setState(() => _fallback = true);
    }
  }

  @override
  void dispose() {
    _channel
        .invokeMethod<void>('dismiss', {'id': _id})
        .catchError((Object _) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _fallback
      ? AdaptiveTextSelectionToolbar.buttonItems(
          anchors: widget.anchors,
          buttonItems: widget.items,
        )
      : const SizedBox.shrink();
}
