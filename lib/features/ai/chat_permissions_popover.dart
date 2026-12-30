import 'package:flutter/material.dart';

import '../../theme/source_han_fonts.dart';
import 'chat_ui_widgets.dart';
import 'provider_models.dart';

class AiChatPermissionsPopover extends StatefulWidget {
  const AiChatPermissionsPopover({
    super.key,
    required this.mode,
    required this.onSelect,
    this.menuController,
    this.compact = true,
    this.enabled = true,
  });

  final ChatPermissionMode mode;
  final Future<void> Function(ChatPermissionMode) onSelect;
  final MenuController? menuController;
  final bool compact, enabled;

  @override
  State<AiChatPermissionsPopover> createState() =>
      _AiChatPermissionsPopoverState();
}

class _AiChatPermissionsPopoverState extends State<AiChatPermissionsPopover> {
  final _ownedMenu = MenuController();
  bool _saving = false;
  String? _error;
  MenuController get _menu => widget.menuController ?? _ownedMenu;

  Future<void> _select(ChatPermissionMode mode) async {
    if (_saving || !widget.enabled) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    _menu.close();
    try {
      if (mode != widget.mode) await widget.onSelect(mode);
      if (mounted) _menu.close();
    } on AiProviderException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
        _menu.open();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = '操作确认方式未保存，请重试');
        _menu.open();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return MenuAnchor(
      controller: _menu,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        side: WidgetStatePropertyAll(BorderSide(color: colors.outlineVariant)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
      ),
      menuChildren: [
        SizedBox(
          key: const ValueKey('ai-permissions-popover'),
          width: 260,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final mode in ChatPermissionMode.values)
                MenuItemButton(
                  key: ValueKey('ai-permission-mode-${mode.name}'),
                  closeOnActivate: false,
                  onPressed: widget.enabled && !_saving
                      ? () => _select(mode)
                      : null,
                  leadingIcon: AiChatIcon(
                    widget.mode == mode ? Icons.check : Icons.remove,
                    size: 16,
                    color: widget.mode == mode
                        ? colors.onSurface
                        : Colors.transparent,
                  ),
                  style: ButtonStyle(
                    textStyle: const WidgetStatePropertyAll(
                      TextStyle(fontFamily: sourceHanFamily, fontSize: 13),
                    ),
                    foregroundColor: WidgetStatePropertyAll(colors.onSurface),
                    minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  child: Text(mode.label),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    _error!,
                    style: TextStyle(fontSize: 12, color: colors.error),
                  ),
                ),
            ],
          ),
        ),
      ],
      builder: (context, menu, _) => AiChatCompactAction(
        tooltip: '操作确认：${widget.mode.label}',
        icon: Icons.shield_outlined,
        label: widget.compact ? null : widget.mode.label,
        trailingIcon: Icons.expand_more,
        onPressed: widget.enabled
            ? () => menu.isOpen ? menu.close() : menu.open()
            : null,
      ),
    );
  }
}
