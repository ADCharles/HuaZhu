import 'package:flutter/material.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;

import '../theme/ecjtu_theme.dart';
import 'ecjtu_ios_text_menu.dart';
import '../theme/ecjtu_control_palette.dart';

bool _desktop(BuildContext context) => const {
  TargetPlatform.windows,
  TargetPlatform.linux,
  TargetPlatform.macOS,
}.contains(Theme.of(context).platform);

Widget buildEcjtuPlatformTextContextMenu(
  BuildContext context,
  EditableTextState state,
) => buildEcjtuTextContextMenu(context, state);

Widget buildEcjtuPlatformSelectionContextMenu(
  BuildContext context,
  SelectableRegionState state,
) => buildEcjtuSelectionContextMenu(context, state);

Widget buildEcjtuTextContextMenu(
  BuildContext context,
  EditableTextState editableTextState,
) {
  if (Theme.of(context).platform == TargetPlatform.iOS &&
      SystemContextMenu.isSupportedByField(editableTextState)) {
    return SystemContextMenu.editableText(editableTextState: editableTextState);
  }
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return buildEcjtuContextMenu(
      context,
      editableTextState.contextMenuButtonItems,
      editableTextState.contextMenuAnchors,
    );
  }
  if (!_desktop(context)) {
    return AdaptiveTextSelectionToolbar.editableText(
      editableTextState: editableTextState,
    );
  }
  final items = editableTextState.contextMenuButtonItems;
  if (items.isEmpty) return const SizedBox.shrink();
  final anchors = editableTextState.contextMenuAnchors;
  return buildEcjtuContextMenu(context, items, anchors);
}

Widget buildEcjtuSelectionContextMenu(
  BuildContext context,
  SelectableRegionState state,
) {
  if (!_desktop(context) && Theme.of(context).platform != TargetPlatform.iOS) {
    return AdaptiveTextSelectionToolbar.selectableRegion(
      selectableRegionState: state,
    );
  }
  final items = [...state.contextMenuButtonItems];
  if (!items.any((item) => item.type == ContextMenuButtonType.selectAll)) {
    items.add(
      ContextMenuButtonItem(
        type: ContextMenuButtonType.selectAll,
        onPressed: () {
          state.selectAll();
          state.hideToolbar();
        },
      ),
    );
  }
  return buildEcjtuContextMenu(context, items, state.contextMenuAnchors);
}

Widget buildEcjtuContextMenu(
  BuildContext context,
  List<ContextMenuButtonItem> items,
  TextSelectionToolbarAnchors anchors, {
  Map<String, IconData> customIcons = const {},
  Set<String> separatorsBefore = const {},
  double desktopWidth = 148,
  bool unanchored = false,
  Widget Function(Widget child)? desktopSurfaceBuilder,
}) {
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return EcjtuIosTextMenu(items: items, anchors: anchors);
  }
  final dark = Theme.of(context).brightness == Brightness.dark;
  final palette = EcjtuControlPalette.maybeOf(context);
  final surface = Color.alphaBlend(
    Colors.white.withValues(alpha: dark ? .10 : .60),
    palette?.surface ??
        (EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF232C38) : Colors.white,
        )),
  );
  final border =
      palette?.border ??
      (EcjtuColors.borderFrom(
        context,
        dark ? const Color(0xFF426B83) : const Color(0xFFB9CFDD),
      ));
  final desktop = unanchored || _desktop(context);
  const labels = <ContextMenuButtonType, String>{
    ContextMenuButtonType.cut: '剪切',
    ContextMenuButtonType.copy: '复制',
    ContextMenuButtonType.paste: '粘贴',
    ContextMenuButtonType.selectAll: '全选',
    ContextMenuButtonType.delete: '删除',
    ContextMenuButtonType.lookUp: '查找',
    ContextMenuButtonType.searchWeb: '网页搜索',
    ContextMenuButtonType.share: '分享',
    ContextMenuButtonType.liveTextInput: '文字识别',
  };
  final toolbar = TextSelectionToolbar(
    anchorAbove: anchors.primaryAnchor,
    anchorBelow: anchors.secondaryAnchor ?? anchors.primaryAnchor,
    toolbarBuilder: (context, child) => desktop
        ? SizedBox(
            width: desktopWidth,
            child: (desktopSurfaceBuilder ?? _defaultDesktopContextMenuSurface)(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                child: child,
              ),
            ),
          )
        : Material(
            color: Colors.transparent,
            child: Container(
              width: 148,
              decoration: BoxDecoration(
                color: surface,
                border: Border.all(color: border),
                borderRadius: BorderRadius.circular(palette == null ? 1 : 6),
                boxShadow: const [
                  BoxShadow(
                    color: Color.fromRGBO(28, 31, 37, 0.12),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: child,
            ),
          ),
    children: [
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items) ...[
            if (separatorsBefore.contains(item.label))
              Divider(
                height: 9,
                thickness: 1,
                indent: 8,
                endIndent: 8,
                color: (dark ? Colors.white : Colors.black).withValues(
                  alpha: dark ? .14 : .10,
                ),
              ),
            SizedBox(
              width: desktop ? desktopWidth - 8 : 146,
              height: desktop ? 34 : EcjtuMetrics.pickerItemHeight,
              child: InkWell(
                onTap: item.onPressed,
                borderRadius: BorderRadius.circular(desktop ? 6 : 0),
                hoverColor: desktop
                    ? (dark ? Colors.white : Colors.black).withValues(
                        alpha: .10,
                      )
                    : null,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (desktop) ...[
                          Icon(
                            customIcons[item.label] ??
                                switch (item.type) {
                                  ContextMenuButtonType.copy =>
                                    Icons.copy_outlined,
                                  ContextMenuButtonType.cut =>
                                    Icons.content_cut_outlined,
                                  ContextMenuButtonType.paste =>
                                    Icons.content_paste_outlined,
                                  ContextMenuButtonType.selectAll =>
                                    Icons.select_all_outlined,
                                  ContextMenuButtonType.delete =>
                                    Icons.delete_outline,
                                  ContextMenuButtonType.share =>
                                    Icons.ios_share_outlined,
                                  _ => Icons.search_outlined,
                                },
                            size: 16,
                            color:
                                palette?.foreground ??
                                (EcjtuColors.textFrom(
                                  context,
                                  dark
                                      ? EcjtuColors.darkTextPrimary
                                      : EcjtuColors.smartWorkStrongText,
                                )),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Flexible(
                          child: Text(
                            labels[item.type] ?? item.label ?? '',
                            maxLines: desktop ? 1 : null,
                            overflow: desktop ? TextOverflow.ellipsis : null,
                            style: TextStyle(
                              color:
                                  palette?.foreground ??
                                  (EcjtuColors.textFrom(
                                    context,
                                    dark
                                        ? EcjtuColors.darkTextPrimary
                                        : EcjtuColors.smartWorkStrongText,
                                  )),
                              fontSize: desktop
                                  ? 14
                                  : EcjtuMetrics.fontSmallFor(
                                      MediaQuery.sizeOf(context),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ],
  );
  if (desktop) {
    const padding = 8.0;
    final above = MediaQuery.paddingOf(context).top + padding;
    final content = toolbar.toolbarBuilder(
      context,
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: (MediaQuery.sizeOf(context).height - above - padding - 12)
              .clamp(0, double.infinity),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: toolbar.children,
          ),
        ),
      ),
    );
    if (unanchored) return content;
    final menu = Padding(
      padding: EdgeInsets.fromLTRB(padding, above, padding, padding),
      child: CustomSingleChildLayout(
        delegate: DesktopTextSelectionToolbarLayoutDelegate(
          anchor: anchors.primaryAnchor - Offset(padding, above),
        ),
        child: content,
      ),
    );
    return _InstantDesktopContextMenu(child: menu);
  }
  return toolbar;
}

Widget _defaultDesktopContextMenuSurface(Widget child) =>
    EcjtuDesktopContextMenuSurface(child: child);

class EcjtuDesktopContextMenuSurface extends StatelessWidget {
  const EcjtuDesktopContextMenuSurface({
    super.key,
    required this.child,
    this.tint,
  });

  final Widget child;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final dark = brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final surface =
        tint ??
        Color.alphaBlend(
          Colors.white.withValues(alpha: dark ? .10 : .60),
          EcjtuControlPalette.maybeOf(context)?.surface ??
              EcjtuColors.surfaceFrom(
                context,
                dark ? const Color(0xFF232C38) : Colors.white,
              ),
        );
    return fluent.FluentTheme(
      data: fluent.FluentThemeData(brightness: brightness),
      child: Material(
        color: Colors.transparent,
        shadowColor: Colors.black54,
        elevation: 8,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
        ),
        child: fluent.Acrylic(
          tint: highContrast
              ? surface
              : surface.withValues(alpha: dark ? .68 : .62),
          tintAlpha: highContrast ? 1 : .72,
          luminosityAlpha: .55,
          blurAmount: highContrast ? 0 : 20,
          child: child,
        ),
      ),
    );
  }
}

class _InstantDesktopContextMenu extends StatefulWidget {
  const _InstantDesktopContextMenu({required this.child});
  final Widget child;

  @override
  State<_InstantDesktopContextMenu> createState() =>
      _InstantDesktopContextMenuState();
}

class _InstantDesktopContextMenuState
    extends State<_InstantDesktopContextMenu> {
  final _portal = OverlayPortalController()..show();

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal,
    // The selection toolbar adds a fade above the builder. A portal retains
    // its lifetime and theme while painting outside that animated ancestor.
    overlayChildBuilder: (_) => TapRegion(
      groupId: SelectableRegion,
      child: TextFieldTapRegion(child: widget.child),
    ),
  );
}
