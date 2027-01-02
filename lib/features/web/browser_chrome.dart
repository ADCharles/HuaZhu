import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../theme/ecjtu_control_palette.dart';
import '../../theme/ecjtu_desktop_tokens.dart';

import '../../widgets/ecjtu_select_box.dart';
import '../../widgets/ecjtu_desktop_shell.dart';
import 'web_page_request.dart';

const _minimumTabWidth = 46.0;
const _tabMenuSlotWidth = 34.0;
const _edgeTabStripPadding = 6.0;
const _edgeTabStripTop = 4.0;
const _tabGap = 4.0;
const _pageMenuWidth = 204.0;

class WebPaneTabInfo {
  const WebPaneTabInfo({
    required this.id,
    required this.title,
    required this.initialUrl,
    this.favicon,
    this.privateStart = false,
    this.isVirtual = false,
    this.loading = false,
    this.readyForPresentation = true,
  });

  final int id;
  final String title;
  final String initialUrl;
  final Uint8List? favicon;
  final bool privateStart;
  final bool isVirtual;
  final bool loading;
  final bool readyForPresentation;
}

class BrowserChrome extends StatelessWidget {
  static const standardHeight = 80.0;
  static const windowsHeight = 89.0;
  const BrowserChrome({
    super.key,
    required this.tabs,
    required this.activeTabId,
    required this.url,
    required this.canGoBack,
    required this.canGoForward,
    required this.onBack,
    required this.onForward,
    required this.onReload,
    this.onStop,
    this.zoomPercent = 100,
    this.zoomRevision = 0,
    this.onResetZoom,
    this.onZoomIn,
    this.onZoomOut,
    this.extensionActions = const [],
    required this.onTabSelected,
    required this.onTabClosed,
    required this.menuBuilder,
    this.tabWrapper,
    this.tabRowKey,
    this.height = standardHeight,
    this.loading = false,
    this.showNavigation = true,
    this.windowControls = const <Widget>[],
    this.onWindowDrag,
    this.onWindowMaximize,
    this.tabTopInset = 0,
    this.edgeToEdgeControls = false,
    this.onTabReordered,
    this.onTabContextMenu,
    this.onTabMenuBoundsChanged,
    this.onTabMenuVisibilityChanged,
    this.tabMenuController,
    this.readTabMenuBackdrop,
    this.liveTabMenuBackdrop,
    this.onNewTab,
    this.onOpenHistory,
    this.onNavigate,
    this.nativeBrowser = false,
    this.autofocusAddress = true,
    this.addressFocusRevision = 0,
    this.onAddressAutofocused,
    this.onSiteInformation,
    this.siteInformationIcon = Icons.tune_rounded,
    this.pageMenuController,
    this.toolbarMenuChannel,
    this.addressChannel,
    this.onAddressSuggestionsBounds,
    this.sizingWindow = false,
  });

  final List<WebPaneTabInfo> tabs;
  final int? activeTabId;
  final String url;
  final bool canGoBack;
  final bool canGoForward;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onReload;
  final VoidCallback? onStop;
  final int zoomPercent;
  final int zoomRevision;
  final VoidCallback? onResetZoom;
  final VoidCallback? onZoomIn;
  final VoidCallback? onZoomOut;
  final List<Widget> extensionActions;
  final ValueChanged<int> onTabSelected;
  final ValueChanged<int> onTabClosed;
  final Widget Function(BuildContext context, Color ink) menuBuilder;
  final Widget Function(WebPaneTabInfo tab, Widget visual)? tabWrapper;
  final Key? tabRowKey;
  final double height;
  final bool loading;
  final bool showNavigation;
  final VoidCallback? onWindowDrag, onWindowMaximize;
  final double tabTopInset;
  static const standaloneTabTopInset = 4.0;
  static const standaloneTabOrigin = Offset(
    _edgeTabStripPadding + _tabMenuSlotWidth,
    _edgeTabStripTop + standaloneTabTopInset,
  );
  final bool edgeToEdgeControls;
  final void Function(int source, int target)? onTabReordered;
  final void Function(WebPaneTabInfo tab, Offset position)? onTabContextMenu;
  final FutureOr<void> Function(Rect?)? onTabMenuBoundsChanged;
  final ValueChanged<bool>? onTabMenuVisibilityChanged;
  final BrowserToolbarFlyoutController? tabMenuController;
  final Future<ui.Image?> Function(Rect)? readTabMenuBackdrop;
  final bool Function()? liveTabMenuBackdrop;
  final VoidCallback? onNewTab, onOpenHistory;
  final ValueChanged<Uri>? onNavigate;
  final bool nativeBrowser;
  final bool autofocusAddress;
  final int addressFocusRevision;
  final VoidCallback? onAddressAutofocused;
  final ValueChanged<Offset>? onSiteInformation;
  final IconData siteInformationIcon;
  final BrowserPageMenuController? pageMenuController;
  final MethodChannel? toolbarMenuChannel;
  final MethodChannel? addressChannel;
  final FutureOr<void> Function(Rect?)? onAddressSuggestionsBounds;
  final bool sizingWindow;

  /// Window controls for the surface this chrome belongs to, rendered at the
  /// end of the tab row. A docked pane is an inner region of the main window,
  /// so this is the window's single set of minimize/maximize/close buttons,
  /// sitting in the same row as the tabs at the window's top-right corner
  /// instead of forming a second title bar of its own.
  final List<Widget> windowControls;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = EcjtuControlPalette.maybeOf(context);
    final ink =
        palette?.foreground ??
        (dark ? const Color(0xFFE8ECF2) : const Color(0xFF1F2329));
    final muted =
        palette?.muted ??
        (dark ? const Color(0xFF9AA3B2) : const Color(0xFF6B7280));
    final capsule =
        palette?.surface ?? (dark ? const Color(0xFF2A2D33) : Colors.white);
    final tabStrip = Color.alphaBlend(
      (dark ? Colors.black : const Color(0xFF526279)).withValues(
        alpha: dark ? 0.32 : 0.17,
      ),
      capsule,
    );
    final addressFill = Color.alphaBlend(
      ink.withValues(alpha: dark ? 0.085 : 0.06),
      capsule,
    );
    final chromeHeight = height;
    final rowHeight = (chromeHeight - 1) / (showNavigation ? 2 : 1);
    final selectedId = activeTabId ?? tabs.firstOrNull?.id;
    final tabInset = (edgeToEdgeControls ? _edgeTabStripTop : 5.0) + tabTopInset;
    final actions = KeyedSubtree(
      key: const ValueKey('browser-actions'),
      child: menuBuilder(context, ink),
    );
    final chrome = SizedBox(
      height: height,
      child: Stack(
        children: [
          ColoredBox(
            color: capsule,
            child: Column(
              children: [
                SizedBox(
                  key: tabRowKey,
                  height: rowHeight,
                  child: ColoredBox(
                    color: tabStrip,
                    child: Builder(
                      builder: (context) {
                        final row = Padding(
                          padding: edgeToEdgeControls
                              ? const EdgeInsets.only(left: _edgeTabStripPadding)
                              : const EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final count = tabs.length;
                                    final plusWidth = onNewTab == null
                                        ? 0.0
                                        : 40.0;
                                    final available =
                                        (constraints.maxWidth - plusWidth)
                                            .clamp(0.0, double.infinity);
                                    final tabSpace =
                                        (available - _tabMenuSlotWidth).clamp(
                                          0.0,
                                          double.infinity,
                                        );
                                    final suggestedWidth = count == 0
                                        ? 0.0
                                        : ((tabSpace - (count - 1) * _tabGap) /
                                                  count)
                                              .clamp(_minimumTabWidth, 248.0)
                                              .clamp(0.0, tabSpace);
                                    return _BrowserTabWidth(
                                      suggestedWidth: suggestedWidth,
                                      sizingWindow: sizingWindow,
                                      count: count,
                                      builder: (width) {
                                        final occupied =
                                            count * width +
                                            (count == 0 ? 0 : count - 1) *
                                                _tabGap;
                                        return Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            SizedBox(
                                              width: _tabMenuSlotWidth,
                                              child: Padding(
                                                padding: EdgeInsets.only(
                                                  top: tabInset,
                                                ),
                                                child: Align(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child: _BrowserTabMenu(
                                                    controller: tabMenuController,
                                                    tabs: tabs,
                                                    activeId: selectedId,
                                                    color: ink,
                                                    onSelected: onTabSelected,
                                                    onClosed: onTabClosed,
                                                    onBounds:
                                                        onTabMenuBoundsChanged,
                                                    onVisibilityChanged:
                                                        onTabMenuVisibilityChanged,
                                                    readBackdrop:
                                                        readTabMenuBackdrop,
                                                    liveBackdrop:
                                                        liveTabMenuBackdrop,
                                                    toolbarMenuChannel:
                                                        toolbarMenuChannel,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            _BrowserTabStrip(
                                              key: const ValueKey(
                                                'browser-tab-strip',
                                              ),
                                              activeIndex: tabs.indexWhere(
                                                (tab) => tab.id == selectedId,
                                              ),
                                              tabIds: [
                                                for (final tab in tabs) tab.id,
                                              ],
                                              tabWidth: width,
                                              availableWidth: tabSpace,
                                              topInset: tabInset,
                                              onClose: onTabClosed,
                                              tabBuilder:
                                                  (
                                                    index, {
                                                    required selected,
                                                    required hovered,
                                                    required closing,
                                                    required onHover,
                                                    required onClose,
                                                  }) => _buildTab(
                                                    context,
                                                    tabs[index],
                                                    selected: selected,
                                                    hovered: hovered,
                                                    closing: closing,
                                                    onHover: onHover,
                                                    onClose: onClose,
                                                    ink: ink,
                                                    muted: muted,
                                                    capsule: capsule,
                                                  ),
                                            ),
                                            if (onNewTab != null)
                                              SizedBox(
                                                width: plusWidth,
                                                child: Padding(
                                                  padding: EdgeInsets.only(
                                                    top: tabInset,
                                                    left: 4,
                                                    right: 4,
                                                  ),
                                                  child: Center(
                                                    child: _chromeIconButton(
                                                      tooltip: '新建标签页',
                                                      titleBarTooltip: true,
                                                      icon: Icons.add_rounded,
                                                      enabled: true,
                                                      color: ink,
                                                      onPressed: onNewTab!,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            if (occupied < tabSpace)
                                              Expanded(
                                                child: GestureDetector(
                                                  behavior:
                                                      HitTestBehavior.opaque,
                                                  onPanStart:
                                                      onWindowDrag == null
                                                      ? null
                                                      : (_) => onWindowDrag!(),
                                                  onDoubleTap: onWindowMaximize,
                                                  child:
                                                      const SizedBox.expand(),
                                                ),
                                              ),
                                          ],
                                        );
                                      },
                                    );
                                  },
                                ),
                              ),
                              if (!showNavigation) ...[
                                const SizedBox(width: 4),
                                actions,
                              ],
                              if (edgeToEdgeControls && onWindowDrag != null)
                                SizedBox(
                                  width: MediaQuery.sizeOf(context).width < 440
                                      ? 18
                                      : 24,
                                  height: rowHeight,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onPanStart: (_) => onWindowDrag!(),
                                    onDoubleTap: onWindowMaximize,
                                  ),
                                ),
                              ...windowControls,
                            ],
                          ),
                        );
                        return onWindowDrag == null
                            ? EcjtuWindowDragArea(gestureOnly: true, child: row)
                            : row;
                      },
                    ),
                  ),
                ),
                if (showNavigation)
                  SizedBox(
                    height: rowHeight,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
                      child: Row(
                        children: [
                          _chromeIconButton(
                            tooltip: '后退',
                            icon: Icons.chevron_left_rounded,
                            enabled: canGoBack,
                            color: ink,
                            onPressed: onBack,
                          ),
                          _chromeIconButton(
                            tooltip: '前进',
                            icon: Icons.chevron_right_rounded,
                            enabled: canGoForward,
                            color: ink,
                            onPressed: onForward,
                          ),
                          _chromeIconButton(
                            tooltip: loading ? '停止加载' : '刷新',
                            icon: loading
                                ? Icons.close_rounded
                                : Icons.refresh_rounded,
                            enabled: true,
                            color: ink,
                            onPressed: loading
                                ? (onStop ?? onReload)
                                : onReload,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _BrowserAddressField(
                              tabId: selectedId,
                              url: url,
                              nativeBrowser: nativeBrowser,
                              autofocus:
                                  autofocusAddress &&
                                  onNavigate != null &&
                                  (WebPageRequest.isBrowserStart(url) ||
                                      WebPageRequest.isNativeNewTab(url)) &&
                                  selectedId != null,
                              focusRevision: addressFocusRevision,
                              onAutofocused: onAddressAutofocused,
                              onSiteInformation: onSiteInformation,
                              siteInformationIcon: siteInformationIcon,
                              fill: addressFill,
                              ink: ink,
                              muted: muted,
                              onNavigate: onNavigate,
                              pageMenuController: pageMenuController,
                              historyChannel: addressChannel ?? toolbarMenuChannel,
                              onSuggestionsBounds:
                                  onAddressSuggestionsBounds ??
                                  onTabMenuBoundsChanged,
                            ),
                          ),
                          const SizedBox(width: 4),
                          if (onResetZoom != null)
                            _BrowserZoomControl(
                              tabId: selectedId,
                              percent: zoomPercent,
                              revision: zoomRevision,
                              url: url,
                              loading: loading,
                              color: ink,
                              onReset: onResetZoom!,
                              onIn: onZoomIn,
                              onOut: onZoomOut,
                              onBounds: onTabMenuBoundsChanged,
                            ),
                          ...extensionActions,
                          actions,
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    void stepTab(int delta) {
      if (tabs.length < 2) return;
      final current = tabs.indexWhere((tab) => tab.id == selectedId);
      onTabSelected(tabs[(current + delta) % tabs.length].id);
    }

    return CallbackShortcuts(
      bindings: {
        if (onNewTab case final create?)
          const SingleActivator(LogicalKeyboardKey.keyT, control: true): create,
        if (onOpenHistory case final history?)
          const SingleActivator(
            LogicalKeyboardKey.keyH,
            control: true,
            includeRepeats: false,
          ): history,
        if (selectedId != null)
          const SingleActivator(LogicalKeyboardKey.keyW, control: true): () =>
              onTabClosed(selectedId),
        const SingleActivator(LogicalKeyboardKey.tab, control: true): () =>
            stepTab(1),
        const SingleActivator(
          LogicalKeyboardKey.tab,
          control: true,
          shift: true,
        ): () =>
            stepTab(-1),
      },
      child: TooltipTheme(
        data: TooltipTheme.of(
          context,
        ).copyWith(waitDuration: const Duration(milliseconds: 1200)),
        child: chrome,
      ),
    );
  }

  Widget _buildTab(
    BuildContext context,
    WebPaneTabInfo tab, {
    required bool selected,
    required bool hovered,
    required bool closing,
    required ValueChanged<bool>? onHover,
    required VoidCallback onClose,
    required Color ink,
    required Color muted,
    required Color capsule,
  }) {
    const radius = BorderRadius.only(
      topLeft: Radius.circular(9),
      topRight: Radius.circular(9),
    );
    final fallbackIcon = tab.privateStart
        ? const Icon(Icons.shield_outlined, size: 16)
        : WebPageRequest.isNativeNewTab(tab.initialUrl)
        ? SvgPicture.asset('assets/icons/huazhu_browser.svg', width: 16, height: 16)
        : Icon(
            tab.isVirtual ? Icons.auto_awesome_outlined : Icons.language_rounded,
            size: 15,
            color: selected ? Theme.of(context).colorScheme.primary : muted,
          );
    final favicon = tab.privateStart ? null : tab.favicon;
    final title = WebPageRequest.browserDisplayTitle(tab.title);
    final tabVisual = Tooltip(
      message: title,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? capsule : null,
          borderRadius: radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            hoverColor: selected ? Colors.transparent : null,
            onHover: onHover,
            onTap: () => onTabSelected(tab.id),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                if (width < 31) return const SizedBox.expand();
                final edge = 5 + 3 * ((width - 62) / 20).clamp(0.0, 1.0);
                final showClose =
                    !closing &&
                    width >= 38 &&
                    (selected || hovered || width >= 106);
                final titleSpace = width - edge * 2 - (showClose ? 22 : 0);
                final showIcon =
                    !showClose ||
                    titleSpace >= 35 ||
                    (!hovered && titleSpace >= 16);
                final showTitle = titleSpace - (showIcon ? 21 : 0) >= 13;
                final showThrobber =
                    !closing &&
                    !tab.isVirtual && !tab.privateStart &&
                    (tab.loading || (selected && loading));
                final tabIcon = showThrobber
                    ? SizedBox.square(
                        dimension: 16,
                        child: Padding(
                          padding: const EdgeInsets.all(1),
                          child: CircularProgressIndicator(
                            strokeWidth: 1.7,
                            color: ink,
                            constraints: const BoxConstraints(),
                            semanticsLabel: '正在加载',
                          ),
                        ),
                      )
                    : favicon == null
                    ? fallbackIcon
                    : Image.memory(
                        favicon,
                        width: 16,
                        height: 16,
                        cacheWidth: 32,
                        cacheHeight: 32,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => fallbackIcon,
                      );
                return Padding(
                  padding: EdgeInsets.only(
                    left: edge,
                    right: showClose ? 5 : edge,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (showIcon && !showTitle)
                        Expanded(
                          child: Center(
                            child: SizedBox.square(
                              dimension: 16,
                              child: tabIcon,
                            ),
                          ),
                        )
                      else if (showIcon) ...[
                        SizedBox.square(dimension: 16, child: tabIcon),
                        const SizedBox(width: 5),
                      ],
                      if (showTitle)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              title,
                              maxLines: 1,
                              softWrap: false,
                              textHeightBehavior: const TextHeightBehavior(
                                applyHeightToFirstAscent: false,
                                applyHeightToLastDescent: false,
                              ),
                              strutStyle: const StrutStyle(
                                fontSize: 13,
                                height: 1.45,
                                leading: .12,
                                leadingDistribution:
                                    TextLeadingDistribution.even,
                              ),
                              overflow: TextOverflow.fade,
                              style: TextStyle(
                                color: selected ? ink : muted,
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                      if (!showIcon && !showTitle) const Spacer(),
                      if (showClose)
                        SizedBox(
                          width: 22,
                          height: 26,
                          child: closing
                              ? null
                              : Semantics(
                                  button: true,
                                  label: '关闭标签页',
                                  onTap: onClose,
                                  excludeSemantics: true,
                                  child: Tooltip(
                                    message: '关闭标签页',
                                    verticalOffset: 19,
                                    preferBelow: true,
                                    child: IconButton(
                                      padding: EdgeInsets.zero,
                                      onPressed: onClose,
                                      constraints: const BoxConstraints(),
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        Icons.close_rounded,
                                        size: 14,
                                        color: muted,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    final interactiveTab = Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: GestureDetector(
        onTertiaryTapUp: tab.isVirtual ? null : (_) => onClose(),
        onSecondaryTapUp: tab.isVirtual || closing || onTabContextMenu == null
            ? null
            : (event) => onTabContextMenu!(tab, event.globalPosition),
        child: tabVisual,
      ),
    );
    final draggable = tab.isVirtual
        ? interactiveTab
        : tabWrapper?.call(tab, interactiveTab) ?? interactiveTab;
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) =>
          onTabReordered != null && details.data != tab.id && !tab.isVirtual,
      onAcceptWithDetails: (details) =>
          onTabReordered?.call(details.data, tab.id),
      builder: (_, candidates, _) {
        final sourceIndex = tabs.indexWhere(
          (item) => item.id == candidates.firstOrNull,
        );
        final targetIndex = tabs.indexWhere((item) => item.id == tab.id);
        final moveRight = sourceIndex < targetIndex;
        return Stack(
          fit: StackFit.passthrough,
          children: [
            draggable,
            if (sourceIndex >= 0)
              Positioned(
                left: moveRight ? null : 0,
                right: moveRight ? 0 : null,
                top: 3,
                bottom: 3,
                width: 2,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _chromeIconButton({
    required String tooltip,
    required IconData icon,
    required bool enabled,
    required Color color,
    required VoidCallback onPressed,
    bool titleBarTooltip = false,
  }) {
    final button = SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        tooltip: titleBarTooltip ? null : tooltip,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        onPressed: enabled ? onPressed : null,
        icon: Icon(
          icon,
          size: 18,
          color: enabled ? color : color.withValues(alpha: 0.28),
        ),
      ),
    );
    return titleBarTooltip
        ? Semantics(
            button: true,
            label: tooltip,
            enabled: enabled,
            onTap: enabled ? onPressed : null,
            excludeSemantics: true,
            child: Tooltip(
              message: tooltip,
              excludeFromSemantics: true,
              verticalOffset: 19,
              preferBelow: true,
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: button,
              ),
            ),
          )
        : button;
  }
}

_BrowserMenuState? _openBrowserMenu;

// Fluent flyouts use a modal route. Resolve toolbar targets on the underlying
// navigator without forwarding pointer events into web content.
class BrowserMenuTrigger extends StatefulWidget {
  const BrowserMenuTrigger({
    super.key,
    required this.child,
    required this.activate,
  });
  final Widget child;
  final VoidCallback activate;
  @override
  State<BrowserMenuTrigger> createState() => _BrowserMenuTriggerState();
}

class _BrowserMenuTriggerState extends State<BrowserMenuTrigger> {
  static final _targets = <_BrowserMenuTriggerState>{};
  bool _highlight = false;

  void highlight(bool value) {
    if (mounted && value != _highlight) setState(() => _highlight = value);
  }
  static _BrowserMenuTriggerState? at(BuildContext source, Offset point) {
    final navigator = Navigator.of(source);
    for (final target in _targets) {
      if (!target.mounted || Navigator.of(target.context) != navigator)
        continue;
      final box = target.context.findRenderObject();
      if (box is RenderBox &&
          box.attached &&
          box.hasSize &&
          box.size.contains(box.globalToLocal(point)))
        return target;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _targets.add(this);
  }

  @override
  void dispose() {
    _targets.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      color: _highlight ? Theme.of(context).colorScheme.onSurface.withValues(alpha: .10)
          : Colors.transparent,
    ),
    child: widget.child,
  );
}

void dismissBrowserMenu({bool immediate = false}) {
  final menu = _openBrowserMenu;
  if (menu == null) return;
  if (immediate) {
    unawaited(menu._finishClosing());
  } else {
    menu._close();
  }
}

Future<void> _selectBrowserMenuItem(VoidCallback action) async {
  final menu = _openBrowserMenu;
  if (menu?._closing == true) return;
  final closing = menu?._finishClosing();
  action();
  await closing;
}

Future<ui.Image?> readBrowserPopupBackdrop(
  MethodChannel channel,
  Rect bounds, {bool crop = false}
) async {
  try {
    final request = channel.invokeListMethod<Object?>('popupBackdrop', {
      if (crop) 'crop': true,
      'left': bounds.left,
      'top': bounds.top,
      'right': bounds.right,
      'bottom': bounds.bottom,
    });
    // Chromium allows 100 ms for CopyFromSurface. Bound a lost IPC reply
    // before decoding so a late response cannot replace an open menu's page.
    final capture = await (crop
        ? request.timeout(const Duration(milliseconds: 150), onTimeout: () => null)
        : request);
    if (capture case [int width, int height, Uint8List pixels]) {
      final image = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        pixels,
        width,
        height,
        ui.PixelFormat.bgra8888,
        image.complete,
      );
      return await image.future;
    }
  } on PlatformException {
    return null;
  }
  return null;
}

class BrowserPageMenuController {
  BrowserPageMenuController(this.readBackdrop, {this.onSecondaryTap});
  final ValueChanged<Offset>? onSecondaryTap;
  final Future<ui.Image?> Function(Rect) readBackdrop;
  _BrowserMenuState? _menu;

  // Paint static menus and the captured page in the same frame, while the
  // native viewport still covers both. Animated flyouts keep their own gate.
  void prepareCapturedMenu(Rect bounds) {
    final menu = _menu;
    if (menu == null || !menu.mounted || menu != _openBrowserMenu ||
        menu._animate || !menu._acceptPopupBounds || menu._closing ||
        menu._presentingBounds != bounds) return;
    menu._visible.value = true;
  }

  Future<void> showContextMenu(
    Offset position,
    List<ContextMenuButtonItem> items, {
    Set<String> separators = const {},
    Map<String, IconData> icons = const {},
    bool captureBackdrop = true,
    bool slideDown = false,
  }) async {
    final menu = _menu;
    if (menu == null || items.isEmpty) return;
    await menu._show(
      position: position,
      items: const [],
      pageSeparators: separators,
      pageIcons: icons,
      captureBackdrop: captureBackdrop,
      slideDown: slideDown,
      pageItems: [
        for (final item in items)
          item.copyWith(
            onPressed: item.onPressed == null
                ? null
                : () => unawaited(_selectBrowserMenuItem(() => item.onPressed?.call())),
          ),
      ],
    );
  }

  Future<void> showPageCommands(
    Offset position,
    List<dynamic> commands,
    ValueChanged<int> select, {
    bool alignEnd = false,
    BrowserToolbarFlyoutController? parent,
    MethodChannel? submenuChannel,
  }) async {
    final menu = _menu;
    if (menu == null || commands.isEmpty) return;
    final extension = alignEnd && commands.any((e) => e is Map && e['id'] == 4);
    const icons = <int, IconData>{
      0: Icons.extension_outlined,
      1: Icons.tune_rounded,
      2: Icons.push_pin_outlined,
      3: Icons.delete_outline_rounded,
      4: Icons.settings_outlined,
      5: Icons.code_rounded,
      6: Icons.lock_outline_rounded,
      7: Icons.security_rounded,
      14: Icons.admin_panel_settings_outlined,
      15: Icons.public_rounded,
    };
    if (extension) {
      final entries = commands.whereType<Map>().toList();
      commands = [
        ...entries.where((e) => e['id'] == 0),
        ...entries.where((e) => e['id'] == 4),
        if (entries.any((e) => !{0, 4, 3}.contains(e['id']))) null,
        ...entries.where((e) => !{0, 4, 3}.contains(e['id'])),
        if (entries.any((e) => e['id'] == 3)) null,
        ...entries.where((e) => e['id'] == 3),
      ];
    }
    List<fluent.MenuFlyoutItemBase> buildCommands(List<dynamic> entries) => [
      for (final entry in entries)
        if (entry == null)
          const fluent.MenuFlyoutSeparator()
        else if (entry case {'label': final String label, 'items': final List children})
          fluent.MenuFlyoutSubItem(
            text: Text(label.replaceAll('从Chromium中移除', '从华助浏览器移除')
                .replaceAll('无法读取或更改网站的数据', '当前页面无访问权限')
                .replaceAll('Chromium', '华助浏览器')),
            items: (_) => buildCommands(children),
          )
        else if (entry case {
          'label': final String label,
          'id': final int id,
          'enabled': final bool enabled,
          'checked': final bool checked,
        })
          fluent.MenuFlyoutItem(
            text: Text(extension && id == 0
                ? label
                : label.replaceAll('从Chromium中移除', '从华助浏览器移除')
                .replaceAll('无法读取或更改网站的数据', '当前页面无访问权限')
                .replaceAll('Chromium', '华助浏览器')),
            leading: checked ? const Icon(Icons.check_rounded, size: 16)
                : extension && icons.containsKey(id) ? Icon(icons[id], size: 16) : null,
            closeAfterClick: false,
            onPressed: enabled
                ? () => unawaited(_selectBrowserMenuItem(() => select(id)))
                : null,
          ),
    ];
    final items = buildCommands(commands);
    final owner = parent?._key.currentState;
    if (owner != null && owner == _openBrowserMenu && !owner._closing) {
      await owner._showExtensionOptions(position, items, submenuChannel);
      return;
    }
    await menu._show(
      position: position,
      items: items,
      captureBackdrop: true,
      pageCommands: true,
      alignEnd: alignEnd,
    );
  }

  Future<void> showTextMenu(
    Offset position,
    List<ContextMenuButtonItem> items,
  ) async {
    final menu = _menu;
    if (menu == null || items.isEmpty) return;
    if (menu.widget.toolbarMenuChannel case final channel?) {
      try {
        final index = await channel.invokeMethod<int>('showToolbarMenu', {
          'x': position.dx,
          'y': position.dy,
          'dark': Theme.of(menu.context).brightness == Brightness.dark,
          'items': [
            for (final (index, item) in items.indexed)
              [
                index,
                AdaptiveTextSelectionToolbar.getButtonLabel(menu.context, item),
                false,
              ],
          ],
        });
        if (menu.mounted &&
            index != null &&
            index >= 0 &&
            index < items.length) {
          items[index].onPressed?.call();
        }
        if (index != null || !menu.mounted) return;
      } on MissingPluginException {
        if (!menu.mounted) return;
      }
    }
    await showContextMenu(position, items);
  }
}

class _BrowserMenu extends StatefulWidget {
  const _BrowserMenu({
    super.key,
    this.triggerIcon,
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.endAligned,
    required this.width,
    required this.items,
    this.onBounds,
    this.onVisibilityChanged,
    this.readBackdrop,
    this.onOpen,
    this.pageMenuController,
    this.toolbarMenuChannel,
    this.historyMenuLabel,
    this.openRecentHistory,
    this.fixedAnchor = false,
    this.scaleFromButton = false,
    this.flutterToolbar = false,
    this.liveMenuBackdrop,
    this.slideDown = false,
    this.nativeMenuEntries,
    this.onNativeMenuSelected,
    this.triggerFill,
  });

  final Widget? triggerIcon;

  final IconData icon;
  final String tooltip;
  final Color color;
  final bool endAligned;
  final double width;
  final List<fluent.MenuFlyoutItemBase> items;
  final FutureOr<void> Function(Rect?)? onBounds;
  final ValueChanged<bool>? onVisibilityChanged;
  final Future<ui.Image?> Function(Rect)? readBackdrop;
  final VoidCallback? onOpen;
  final BrowserPageMenuController? pageMenuController;
  final MethodChannel? toolbarMenuChannel;
  final String? historyMenuLabel;
  final bool fixedAnchor;
  final bool scaleFromButton;
  final ValueChanged<Uri>? openRecentHistory;
  final bool flutterToolbar;
  final bool Function()? liveMenuBackdrop;
  final bool slideDown;
  final List<Map<String, Object?>?> Function()? nativeMenuEntries;
  final void Function(int id, Rect anchor)? onNativeMenuSelected;
  final Color? triggerFill;

  @override
  State<_BrowserMenu> createState() => _BrowserMenuState();
}

class _NativeBrowserFlyoutController extends fluent.FlyoutController {
  @override
  void didChangeMetrics() {
    // Resizing the Flutter backing view to fit a popup is not a window resize.
    // The Windows host dismisses flyouts when the actual browser window resizes.
  }
}

class _BrowserMenuState extends State<_BrowserMenu>
    with SingleTickerProviderStateMixin {
  late final fluent.FlyoutController _controller =
      widget.readBackdrop != null ||
          widget.pageMenuController != null ||
          widget.onBounds != null
      ? _NativeBrowserFlyoutController()
      : fluent.FlyoutController();
  late final AnimationController _opacity;
  late final _progress = _opacity.drive(CurveTween(curve: Curves.easeOutQuad));
  late final _scale = _progress.drive(Tween<double>(begin: .975, end: 1));
  late final _barrier = TapGestureRecognizer()..onTap = _close;
  int? _outsideSecondaryPointer;
  int? _switchPointer;
  _BrowserMenuTriggerState? _switchTarget;
  final _anchor = GlobalKey();
  final _panel = GlobalKey();
  final _menuPanel = GlobalKey();
  Rect? _presentingBounds;
  final _historyMenu = MenuController();
  final _optionsPanel = GlobalKey();
  OverlayEntry? _extensionOptions;
  Completer<void>? _optionsClosed;

  void _dismissOptions() {
    final entry = _extensionOptions;
    _extensionOptions = null;
    entry?.remove();
    entry?.dispose();
    _optionsClosed?.complete();
    _optionsClosed = null;
  }

  Future<void> _showExtensionOptions(Offset anchor,
      List<fluent.MenuFlyoutItemBase> items, MethodChannel? channel) {
    _dismissOptions();
    final overlay = Overlay.of(context);
    final box = overlay.context.findRenderObject()! as RenderBox;
    final point = box.globalToLocal(anchor);
    final width = math.min(_pageMenuWidth, math.max(1.0, box.size.width - 8));
    final left = (point.dx - width).clamp(4.0, math.max(4.0, box.size.width - width - 4));
    final closed = _optionsClosed = Completer<void>();
    final color = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF292A2D) : Colors.white;
    final theme = _menuTheme(context);
    final entry = _extensionOptions = OverlayEntry(builder: (_) => Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _ExtensionOptionsLayout(Offset(left.toDouble(), point.dy)),
        child: TapRegion(
          key: _optionsPanel,
          groupId: BrowserToolbarFlyout.tapGroup,
          child: _BrowserSubmenuRegion(
            channel: channel,
            child: fluent.FluentTheme(
              data: theme,
              child: Material(
                color: Colors.transparent,
                elevation: 0,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: _toolbarSurface(items, color, BorderRadius.circular(12),
                    math.max(1.0, box.size.height - 8), width: width),
              ),
            ),
          ),
        ),
      ),
    ));
    overlay.insert(entry);
    return closed.future;
  }
  final _historyExpanded = ValueNotifier<bool>(false);
  final _visible = ValueNotifier<bool>(false);
  _BrowserMenuTriggerState? _hoverTarget;
  static bool _keyboardNavigation = false;
  bool _trackKeys(KeyEvent event) {
    if (event is KeyDownEvent) _keyboardNavigation = true;
    return false;
  }
  void _trackToolbar(PointerEvent event) {
    if (!mounted || _openBrowserMenu != this || _closing) return;
    if (event is PointerDownEvent && _extensionOptions != null &&
        !(_paintBounds(_optionsPanel)?.contains(event.position) ?? false)) {
      _dismissOptions();
    }
    if (event is! PointerHoverEvent && event is! PointerRemovedEvent) return;
    _keyboardNavigation = false;
    final next = event is PointerRemovedEvent ? null :
        _BrowserMenuTriggerState.at(context, event.position);
    if (next == _hoverTarget) return;
    _hoverTarget?.highlight(false);
    _hoverTarget = next;
    next?.highlight(true);
  }
  late final _items = ValueNotifier(widget.items);
  Rect? _bounds;
  bool _acceptPopupBounds = false;
  Object? _nativeMenuRequest;
  bool _closing = false;
  bool _toolbarOpen = false;
  bool _animate = false;
  bool _opaqueToolbar = false;
  bool _slideDown = false;
  Future<void>? _dismissal;
  Future<ui.Image?>? _backdrop;
  final _background = ValueNotifier<ui.Image?>(null);
  int _historyRequest = 0;
  final _recentVisits = ValueNotifier<Map<Uri, (String, Uint8List?)>>(const {});

  fluent.FluentThemeData _menuTheme(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return fluent.FluentThemeData(
      fasterAnimationDuration: Duration.zero,
      fastAnimationDuration: Duration.zero,
      brightness: brightness,
      fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
      accentColor: fluent.ColorExtension(
        Theme.of(context).colorScheme.primary,
      ).toAccentColor(),
      resources: brightness == Brightness.dark
          ? const fluent.ResourceDictionary.dark(
              subtleFillColorSecondary: Color(0x22FFFFFF),
              subtleFillColorTertiary: Color(0x30FFFFFF),
            )
          : const fluent.ResourceDictionary.light(
              subtleFillColorSecondary: Color(0x18202630),
              subtleFillColorTertiary: Color(0x24202630),
            ),
    );
  }

  static Rect? _paintBounds(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
  }

  void _reportBounds({bool captureBackdrop = true}) {
    if (widget.onBounds == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_acceptPopupBounds || _openBrowserMenu != this) return;
      final panel = _paintBounds(_panel);
      if (panel == null) return;
      final dpr = View.of(context).devicePixelRatio;
      final bounds = Rect.fromLTRB(
        (panel.left * dpr).floor() / dpr,
        (panel.top * dpr).floor() / dpr,
        (panel.right * dpr).ceil() / dpr,
        (panel.bottom * dpr).ceil() / dpr,
      );
      if (_bounds == bounds) return;
      _bounds = bounds;
      final readBackdrop =
          widget.liveMenuBackdrop != null || _opaqueToolbar || !captureBackdrop
          ? null
          : widget.readBackdrop ?? widget.pageMenuController?.readBackdrop;
      if (readBackdrop != null) {
        final current = _backdrop = readBackdrop(bounds);
        final image = await current;
        if (!mounted ||
            !_acceptPopupBounds ||
            _openBrowserMenu != this ||
            _backdrop != current) {
          image?.dispose();
          return;
        }
        _replaceBackground(image);
        if (image != null) {
          if (!_animate && _opacity.value == 0) _opacity.forward();
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted ||
              !_acceptPopupBounds ||
              _openBrowserMenu != this ||
              _backdrop != current) {
            return;
          }
          await widget.onBounds?.call(bounds);
          if (mounted && _acceptPopupBounds && _backdrop == current) {
            if (_opacity.value < 1 && !_opacity.isAnimating) _opacity.forward();
          }
          return;
        }
      }
      final surface = _paintBounds(_menuPanel);
      if (surface == null) return;
      _presentingBounds = surface;
      await widget.onBounds?.call(surface);
      if (!mounted || !_acceptPopupBounds || _openBrowserMenu != this || _bounds != bounds) return;
      _visible.value = true;
      if (_animate && !_opacity.isAnimating && !_opacity.isCompleted) _opacity.forward();
    });
  }

  void _replaceBackground(ui.Image? image) {
    final previous = _background.value;
    _background.value = image;
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  void _escape() {
    if (_extensionOptions != null) {
      _dismissOptions();
    } else {
      _close();
    }
  }

  void _close() {
    if (_closing || !_controller.isAttached || !_controller.isOpen) return;
    _closing = true;
    _acceptPopupBounds = false;
    if (!_animate ||
        _opacity.value == 0 ||
        (!_slideDown && widget.liveMenuBackdrop == null &&
            _background.value == null && widget.onBounds != null)) {
      unawaited(_finishClosing());
    } else {
      _opacity.reverse().whenCompleteOrCancel(() {
        if (mounted && _closing) unawaited(_finishClosing());
      });
    }
  }

  Future<void> _finishClosing() {
    _dismissOptions();
    _closing = true;
    _acceptPopupBounds = false;
    _opacity.stop();
    return _dismissal ??= _removeFlyout();
  }

  Future<void> _removeFlyout() async {
    if (mounted && _visible.value && widget.liveMenuBackdrop != null &&
        widget.onBounds != null && _opacity.value > 0) {
      // Hide the entire flyout in one Flutter frame while the captured page
      // still fills the opening in the native viewport.
      _visible.value = false;
      await WidgetsBinding.instance.endOfFrame;
    }
    await _hidePopup();
    if (mounted && _controller.isAttached && _controller.isOpen) {
      _controller.forceClose();
    }
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<void> _hidePopup() async {
    _acceptPopupBounds = false;
    if (_bounds == null) return;
    _backdrop = null;
    _presentingBounds = null;
    // Keep painting the backdrop until the native view has withdrawn its region.
    await widget.onBounds?.call(null);
    _bounds = null;
  }

  static int _lastToggle = 0;

  Future<void> _toggle() async {
    final intent = ++_lastToggle;
    if (_openBrowserMenu == this && _toolbarOpen) {
      if (!_closing) {
        _close();
        return;
      }
      if (_dismissal == null) {
        _closing = false;
        _acceptPopupBounds = true;
        _opacity.forward();
        return;
      }
      await _dismissal;
      if (!mounted || intent != _lastToggle) return;
    }
    if (_nativeMenuRequest != null) {
      _nativeMenuRequest = null;
      await widget.toolbarMenuChannel?.invokeMethod<void>('dismissToolbarMenu');
      return;
    }
    if (widget.toolbarMenuChannel != null &&
        (!widget.flutterToolbar || widget.nativeMenuEntries != null)) {
      if (_openBrowserMenu case final previous?) {
        await previous._finishClosing();
      }
      if (!mounted || intent != _lastToggle || await _showNativeToolbarMenu()) return;
    }
    if (!mounted) return;
    await _show(items: widget.items);
  }

  Future<bool> _showNativeToolbarMenu() async {
    final channel = widget.toolbarMenuChannel;
    final bounds = _paintBounds(_anchor);
    if (channel == null || bounds == null) return false;
    final items = widget.items;
    final entries = widget.nativeMenuEntries?.call();
    widget.onOpen?.call();
    final request = _nativeMenuRequest = Object();
    try {
      final selected = await channel.invokeMethod<Object>('showToolbarMenu', {
        'x': widget.endAligned ? bounds.right : bounds.left,
        'y': bounds.bottom + 2.0,
        'rightAligned': widget.endAligned,
        'anchor': [bounds.left, bounds.top, bounds.right, bounds.bottom],
        'dark': Theme.of(context).brightness == Brightness.dark,
        if (entries != null) 'extensionMenu': jsonEncode(entries),
        if (entries == null)
          'items': [
            for (final (index, item) in items.indexed)
              if (item is fluent.MenuFlyoutItem && item.text is Text)
                [
                  index,
                  (item.text as Text).data,
                  item.selected,
                  widget.historyMenuLabel != null &&
                      (item.text as Text).data == widget.historyMenuLabel,
                  if (item.trailing case Text(data: final String shortcut))
                    shortcut,
                ]
              else if (item is fluent.MenuFlyoutSeparator)
                null,
          ],
      });
      if (!mounted || _nativeMenuRequest != request) return true;
      _nativeMenuRequest = null;
      if (selected == null) return true;
      if (entries != null && selected is int) {
        widget.onNativeMenuSelected?.call(selected, bounds);
        return true;
      }
      if (selected is String) {
        final url = Uri.tryParse(selected);
        if (url != null &&
            const {'http', 'https'}.contains(url.scheme) &&
            url.host.isNotEmpty &&
            url.userInfo.isEmpty) {
          widget.openRecentHistory?.call(url);
        }
      }
      if (mounted &&
          selected is int &&
          selected >= 0 &&
          selected < items.length) {
        final item = items[selected];
        if (item is fluent.MenuFlyoutItem) item.onPressed?.call();
      }
      return true;
    } on MissingPluginException {
      return false;
    } finally {
      if (_nativeMenuRequest == request) _nativeMenuRequest = null;
    }
  }

  Widget _menuTransition(Widget menu) {
    final hasGlass = widget.liveMenuBackdrop != null || widget.readBackdrop != null;
    final motion = _BrowserMenuMotion(
      opacity: _progress,
      scale: widget.scaleFromButton && _animate ? _scale : null,
      alignment: widget.endAligned ? Alignment.topRight : Alignment.topLeft,
      child: menu,
    );
    return hasGlass ? motion : motion.foreground(menu);
  }

  Widget _popupLayer(EdgeInsets padding, Widget menu) => TapRegion(
    groupId: BrowserToolbarFlyout.tapGroup,
    consumeOutsideTaps: true,
    onTapOutside: (event) {
      if ((event.buttons & kSecondaryMouseButton) != 0) {
        _outsideSecondaryPointer = event.pointer;
      } else if ((event.buttons & kPrimaryButton) != 0 &&
          (_switchTarget = _BrowserMenuTriggerState.at(context, event.position)) != null) {
        _switchPointer = event.pointer;
      } else {
        _close();
      }
    },
    onTapUpOutside: (event) {
      if (_switchPointer == event.pointer) {
        final target = _switchTarget;
        _switchPointer = null;
        _switchTarget = null;
        if (target != null && target.mounted &&
            target == _BrowserMenuTriggerState.at(context, event.position)) {
          target.widget.activate();
        } else {
          _close();
        }
        return;
      }
      if (_outsideSecondaryPointer != event.pointer) return;
      _outsideSecondaryPointer = null;
      final reopen = widget.pageMenuController?.onSecondaryTap;
      unawaited(_finishClosing().then((_) {
        if (mounted) reopen?.call(event.position);
      }));
    },
    child: Stack(
      key: _panel,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder(
              valueListenable: _background,
              builder: (context, image, _) {
                if (image == null) return const SizedBox.shrink();
                final bounds = _bounds;
                if (bounds == null) return const SizedBox.shrink();
                final panel = _paintBounds(_panel) ?? bounds;
                return OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: bounds.width,
                  maxWidth: bounds.width,
                  minHeight: bounds.height,
                  maxHeight: bounds.height,
                  child: Transform.translate(
                    offset: bounds.topLeft - panel.topLeft,
                    child: RawImage(
                      image: image,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.none,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Padding(
          padding: padding,
          child: SizedBox(
            key: _menuPanel,
            child: ValueListenableBuilder<bool>(
              valueListenable: _visible,
              builder: (_, visible, child) => Opacity(opacity: visible ? 1 : 0, child: child),
              child: _slideDown
                ? AnimatedBuilder(
                    animation: _opacity,
                    child: menu,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(
                        0,
                        -3 *
                            (1 -
                                const Cubic(
                                  .2,
                                  0,
                                  0,
                                  1,
                                ).transform(_opacity.value)),
                      ),
                      child: child,
                    ),
                  )
                : _menuTransition(menu),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _browserMenuSurface(Widget child) => _BrowserMenuGlass(
    liveBackdrop: widget.liveMenuBackdrop?.call() ?? false,
    child: child,
  );

  Widget _toolbarSurface(
    List<fluent.MenuFlyoutItemBase> items,
    Color surface,
    BorderRadius radius,
    double maxHeight, {
    double? width,
  }) {
    final shape = RoundedRectangleBorder(borderRadius: radius);
    final menuWidth = width ?? widget.width;
    final previewWidth = math.min(288.0, math.max(140.0,
        MediaQuery.sizeOf(context).width - menuWidth - 40));
    bool history(fluent.MenuFlyoutSubItem item) =>
        widget.historyMenuLabel != null && item.text is Text &&
        (item.text as Text).data == widget.historyMenuLabel;
    final constraints = BoxConstraints(
      minWidth: menuWidth,
      maxWidth: menuWidth,
      maxHeight: maxHeight,
    );
    if (widget.flutterToolbar || widget.pageMenuController != null) {
      final contents = SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final item in items)
              if (item is fluent.MenuFlyoutSubItem)
                ValueListenableBuilder<bool>(
                  valueListenable: _historyExpanded,
                  builder: (_, expanded, _) => SubmenuButton(
                  controller: history(item) ? _historyMenu : null,
                  onOpen: history(item) ? () => _historyExpanded.value = true : null,
                  onClose: history(item) ? () {
                    if (mounted) _historyExpanded.value = false;
                  } : null,
                  hoverOpenDelay: item.showHoverDelay,
                  alignmentOffset: history(item) ? Offset(-previewWidth - 8, 0) : null,
                  menuStyle: MenuStyle(
                    alignment: history(item) ? Alignment.topLeft : null,
                    padding: WidgetStatePropertyAll(EdgeInsets.zero),
                    elevation: WidgetStatePropertyAll(0),
                    backgroundColor: WidgetStatePropertyAll(Colors.transparent),
                  ),
                  style: BrowserMenuRow.style(context, expanded: history(item) && expanded),
                  submenuIcon: const WidgetStatePropertyAll(SizedBox.shrink()),
                  menuChildren: [
                    _BrowserSubmenuRegion(
                      channel: widget.toolbarMenuChannel,
                      child: TapRegion(
                      groupId: BrowserToolbarFlyout.tapGroup,
                      child: _toolbarSurface(
                        item.items(context), surface, radius, maxHeight,
                        width: history(item) ? previewWidth : menuWidth,
                      ),
                    ),
                    ),
                  ],
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      DefaultTextStyle.merge(
                        style: BrowserMenuRow.labelStyle(context),
                        child: item.text,
                      ),
                      const Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ))
              else if (item case fluent.MenuFlyoutItem(
                text: Text(data: final String label),
                closeAfterClick: false,
                :final onPressed,
                :final leading,
                :final trailing,
              ))
                Semantics(
                  label: label,
                  button: true,
                  enabled: onPressed != null,
                  onTap: onPressed,
                  excludeSemantics: true,
                  child: MouseRegion(
                    onEnter: width == null ? (_) {
                      if (_historyMenu.isOpen) _historyMenu.close();
                    } : null,
                    child: BrowserMenuRow(text: Text(label), leading: leading,
                        trailing: trailing, onPressed: onPressed),
                  ),
                )
              else
                item.build(context),
          ],
        ),
      );
      return ConstrainedBox(
        constraints: constraints,
        child: widget.liveMenuBackdrop != null
            ? _browserMenuSurface(contents)
            : widget.readBackdrop != null
            ? _BrowserMenuGlass(liveBackdrop: true, child: contents)
            : Material(
                color: surface,
                shape: shape,
                elevation: 8,
                clipBehavior: Clip.antiAlias,
                child: contents,
              ),
      );
    }
    return fluent.DisableAcrylic(
      child: fluent.MenuFlyout(
        items: items,
        color: surface,
        shape: shape,
        constraints: constraints,
      ),
    );
  }

  Future<void> _loadRecentHistory() async {
    final channel = widget.toolbarMenuChannel;
    if (widget.openRecentHistory == null || channel == null) return;
    final request = ++_historyRequest;
    _recentVisits.value = const {};
    List<Object?>? history;
    try {
      history = await channel.invokeListMethod<Object?>('browserHistory');
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
    if (!mounted || _openBrowserMenu != this || _closing) return;
    if (_historyRequest != request) return;
    final visits = <Uri, (String, Uint8List?)>{};
    for (final row in (history ?? const []).whereType<Map>()) {
      final value = row['url'];
      if (value is! String) continue;
      final uri = Uri.tryParse(value);
      if (uri == null ||
          !{'http', 'https'}.contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          WebPageRequest.browserLibraryAddress(value) != null) {
        continue;
      }
      final title = row['title'];
      visits.putIfAbsent(
        uri,
        () => (
          title is String && title.isNotEmpty
              ? WebPageRequest.browserDisplayTitle(title)
              : uri.host,
          row['icon'] is String ? base64Decode(row['icon'] as String) : null,
        ),
      );
      if (visits.length == 5) break;
    }
    _recentVisits.value = visits;
  }

  List<fluent.MenuFlyoutItemBase> _recentHistoryItems(VoidCallback openHistory) => [
    fluent.MenuFlyoutItem(
      leading: const Icon(Icons.history, size: 16),
      text: const Text('查看全部历史记录'),
      closeAfterClick: false,
      onPressed: () => unawaited(_selectBrowserMenuItem(openHistory)),
    ),
    fluent.MenuFlyoutItemBuilder(
      builder: (context) => ValueListenableBuilder(
        valueListenable: _recentVisits,
        builder: (context, visits, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (visits.isNotEmpty) const Divider(height: 8, thickness: 1),
            for (final visit in visits.entries)
              BrowserMenuRow(
                leading: visit.value.$2 == null
                    ? const Icon(Icons.public, size: 16)
                    : Image.memory(visit.value.$2!, width: 16, height: 16,
                        errorBuilder: (_, _, _) => const Icon(Icons.public, size: 16)),
                text: Text(visit.value.$1, maxLines: 1, overflow: TextOverflow.ellipsis),
                onPressed: () => unawaited(
                  _selectBrowserMenuItem(
                    () => widget.openRecentHistory?.call(visit.key),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  ];

  Future<void> _show({
    required List<fluent.MenuFlyoutItemBase> items,
    Offset? position,
    List<ContextMenuButtonItem>? pageItems,
    Map<String, IconData> pageIcons = const {},
    Set<String> pageSeparators = const {},
    bool captureBackdrop = true,
    bool slideDown = false,
    bool pageCommands = false,
    bool alignEnd = false,
  }) async {
    if (!mounted || (_openBrowserMenu == this && _toolbarOpen && position == null)) return;
    final intent = _lastToggle;
    final previous = _openBrowserMenu;
    if (previous != null) {
      await previous._finishClosing();
      if (!mounted || intent != _lastToggle ||
          (_openBrowserMenu != null && _openBrowserMenu != previous)) {
        return;
      }
    }
    _openBrowserMenu = this;
    _keyboardNavigation = false;
    HardwareKeyboard.instance.addHandler(_trackKeys);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_trackToolbar);
    widget.onVisibilityChanged?.call(true);
    _acceptPopupBounds = true;
    _toolbarOpen = position == null;
    _items.value = items;
    final surface = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF292A2D)
        : Colors.white;
    const radius = BorderRadius.all(Radius.circular(12));
    final theme = _menuTheme(context);
    final padding = widget.onBounds == null
        ? EdgeInsets.zero
        : pageItems == null
        ? widget.fixedAnchor
              ? EdgeInsets.zero
              : const EdgeInsets.fromLTRB(16, 3, 16, 20)
        : const EdgeInsets.fromLTRB(19, 16, 19, 24);
    final navigator = Navigator.of(context);
    final navigatorBox = navigator.context.findRenderObject() as RenderBox?;
    final globalAnchor = _paintBounds(_anchor);
    final anchor = globalAnchor == null || navigatorBox == null
        ? globalAnchor
        : Rect.fromPoints(
            navigatorBox.globalToLocal(globalAnchor.topLeft),
            navigatorBox.globalToLocal(globalAnchor.bottomRight),
          );
    final localPosition = position == null
        ? null
        : navigatorBox?.globalToLocal(position) ?? position;
    const margin = 4.0;
    final viewport = navigatorBox?.size ?? MediaQuery.sizeOf(context);
    final pageWidth = pageIcons.containsValue(Icons.language_rounded)
        ? (viewport.width - padding.horizontal - 2 * margin).clamp(160.0, 320.0)
        : _pageMenuWidth;
    final leftOfPointer =
        localPosition != null &&
        (alignEnd
            ? localPosition.dx >= pageWidth + padding.left + margin
            : localPosition.dx + pageWidth + padding.right + margin > viewport.width);
    final abovePointer =
        localPosition != null &&
        localPosition.dy +
                (pageItems?.length ?? items.length) * 34 +
                pageSeparators.length * 9 +
                10 +
                padding.bottom +
                margin >
            viewport.height;
    final popupPosition = localPosition != null
        ? localPosition +
              Offset(
                leftOfPointer ? padding.right : -padding.left,
                abovePointer ? padding.bottom : -padding.top,
              )
        : anchor == null
        ? null
        : Offset(
            widget.endAligned
                ? anchor.right + padding.right
                : anchor.left - padding.left,
            anchor.bottom + 2 - padding.top,
          );
    final animationsEnabled = !MediaQuery.disableAnimationsOf(context);
    _opaqueToolbar =
        pageItems == null &&
        widget.flutterToolbar &&
        widget.readBackdrop == null;
    _slideDown = animationsEnabled && (slideDown || widget.slideDown);
    _animate =
        _slideDown ||
        (position == null && pageItems == null && animationsEnabled);
    final pageFadeIn =
        widget.liveMenuBackdrop == null &&
        captureBackdrop &&
        pageItems != null &&
        animationsEnabled &&
        widget.onBounds != null;
    _visible.value = widget.onBounds == null || widget.liveMenuBackdrop == null;
    _opacity.value = _animate || pageFadeIn ? 0 : 1;
    if (_animate && widget.onBounds == null) {
      _opacity.forward();
    }

    if (position == null) {
      widget.onOpen?.call();
      if (widget.flutterToolbar) unawaited(_loadRecentHistory());
    }
    try {
      await _controller.showFlyout<void>(
        navigatorKey: navigator,
        position: popupPosition,
        placementMode:
            (position != null
                    ? switch ((leftOfPointer, abovePointer)) {
                        (true, true) => fluent.FlyoutPlacementMode.topRight,
                        (true, false) => fluent.FlyoutPlacementMode.bottomRight,
                        (false, true) => fluent.FlyoutPlacementMode.topLeft,
                        (false, false) => fluent.FlyoutPlacementMode.bottomLeft,
                      }
                    : widget.endAligned
                    ? fluent.FlyoutPlacementMode.bottomRight
                    : fluent.FlyoutPlacementMode.bottomLeft)
                .resolve(Directionality.of(context)),
        additionalOffset: 2,
        margin: margin,
        barrierRecognizer: _barrier,
        dismissWithEsc: false,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        transitionBuilder: (_, _, _, child) => child,
        builder: (context) {
          _reportBounds(captureBackdrop: captureBackdrop);
          if (pageItems != null) {
            final menu = _popupLayer(
              padding,
              buildEcjtuContextMenu(
                context,
                pageItems,
                const TextSelectionToolbarAnchors(primaryAnchor: Offset.zero),
                desktopWidth: pageWidth,
                desktopSurfaceBuilder: _browserMenuSurface,
                customIcons: pageIcons,
                separatorsBefore: pageSeparators,
                unanchored: true,
              ),
            );
            return CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): _escape,
              },
              child: FocusScope(autofocus: true, child: menu),
            );
          }
          return CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _escape,
            },
            child: FocusScope(
              autofocus: true,
              child: fluent.FluentTheme(
                data: theme,
                child: ValueListenableBuilder(
                  valueListenable: _items,
                  builder: (context, items, _) =>
                      NotificationListener<SizeChangedLayoutNotification>(
                        onNotification: (_) {
                          _reportBounds();
                          return false;
                        },
                        child: SizeChangedLayoutNotifier(
                          child: _popupLayer(
                            padding,
                            pageCommands
                                ? _toolbarSurface(
                                    items, surface, radius, viewport.height * .8,
                                    width: _pageMenuWidth,
                                  )
                                : _toolbarSurface(
                              items,
                              surface,
                              radius,
                              math.max(
                                0.0,
                                viewport.height - padding.vertical - margin * 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                ),
              ),
            ),
          );
        },
      );
    } finally {
      _dismissOptions();
      HardwareKeyboard.instance.removeHandler(_trackKeys);
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_trackToolbar);
      _hoverTarget?.highlight(false);
      _hoverTarget = null;
      _closing = false;
      _dismissal = null;
      if (mounted) {
        _opacity.stop();
        if (_openBrowserMenu == this) {
          await _hidePopup();
        }
        if (mounted) _replaceBackground(null);
        if (mounted) widget.onVisibilityChanged?.call(false);
      }
      if (_openBrowserMenu == this) {
        _openBrowserMenu = null;
      }
    }
  }

  @override
  void didUpdateWidget(covariant _BrowserMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_toolbarOpen || _openBrowserMenu != this || _closing ||
        !widget.fixedAnchor) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _toolbarOpen && _openBrowserMenu == this && !_closing) {
        _items.value = widget.items;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _opacity = AnimationController(
      vsync: this,
      value: 1,
      duration: Duration(milliseconds: widget.scaleFromButton ? 145 : 120),
      reverseDuration: const Duration(milliseconds: 100),
    );
    widget.pageMenuController?._menu = this;
  }

  @override
  void dispose() {
    _closing = false;
    _dismissOptions();
    widget.pageMenuController?._menu = null;
    if (_openBrowserMenu == this) {
      if (_controller.isAttached && _controller.isOpen) {
        _controller.close<void>();
      }
      _openBrowserMenu = null;
      final onBounds = widget.onBounds;
      final onVisibilityChanged = widget.onVisibilityChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_openBrowserMenu == null) {
          onBounds?.call(null);
          onVisibilityChanged?.call(false);
        }
      });
    }
    _controller.dispose();
    _barrier.dispose();
    _visible.dispose();
    _historyExpanded.dispose();
    _opacity.dispose();
    _recentVisits.dispose();
    _items.dispose();
    _background.value?.dispose();
    _background.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => fluent.FluentTheme(
    data: _menuTheme(context),
    child: BrowserMenuTrigger(
      activate: _toggle,
      child: fluent.FlyoutTarget(
      controller: _controller,
      child: SizedBox(
        key: _anchor,
        width: widget.triggerFill == null ? 32 : 28,
        height: widget.triggerFill == null ? 32 : 28,
        child: Semantics(
          label: widget.tooltip,
          button: true,
          onTap: _toggle,
          excludeSemantics: true,
          child: IconButton(
            tooltip: widget.tooltip,
            padding: EdgeInsets.zero,
            style: widget.triggerFill == null
                ? null
                : IconButton.styleFrom(
                    backgroundColor: widget.triggerFill,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                    minimumSize: const Size.square(28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
            icon: widget.triggerIcon ?? Icon(
              widget.icon,
              size: widget.triggerFill == null ? 18 : 16,
              color: widget.color,
            ),
            onPressed: _toggle,
          ),
          ),
        ),
      ),
    ),
  );
}

class _BrowserAddressField extends StatefulWidget {
  const _BrowserAddressField({
    super.key,
    required this.tabId,
    required this.url,
    required this.fill,
    required this.ink,
    required this.muted,
    required this.onNavigate,
    required this.nativeBrowser,
    this.autofocus = false,
    required this.focusRevision,
    this.onAutofocused,
    this.onSiteInformation,
    required this.siteInformationIcon,
    this.pageMenuController,
    this.historyChannel,
    this.onSuggestionsBounds,
  });

  final int? tabId;
  final String url;
  final Color fill, ink, muted;
  final ValueChanged<Uri>? onNavigate;
  final bool nativeBrowser;
  final bool autofocus;
  final int focusRevision;
  final VoidCallback? onAutofocused;
  final ValueChanged<Offset>? onSiteInformation;
  final IconData siteInformationIcon;
  final BrowserPageMenuController? pageMenuController;
  final MethodChannel? historyChannel;
  final FutureOr<void> Function(Rect?)? onSuggestionsBounds;

  @override
  State<_BrowserAddressField> createState() => _BrowserAddressFieldState();
}

final _addressFields = <_BrowserAddressFieldState>{};

bool dropBrowserAddress(Offset point, String address) {
  for (final field in _addressFields) {
    final box = field._addressKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize ||
        !(Offset.zero & box.size).contains(box.globalToLocal(point))) continue;
    field._focus.requestFocus();
    field._text.value = TextEditingValue(
      text: address, selection: TextSelection.collapsed(offset: address.length),
    );
    return true;
  }
  return false;
}

class _BrowserAddressFieldState extends State<_BrowserAddressField> {
  late final _text = TextEditingController.fromValue(_addressValue);
  final _addressScroll = ScrollController();
  final _focus = FocusNode();
  bool _menuOpening = false;
  bool _submittedSuggestion = false;
  bool _pickedWithArrows = false;
  final _addressKey = GlobalKey();
  Timer? _suggestionsTimer;
  Completer<Iterable<_VisitSuggestion>>? _pendingSuggestions;
  String _engine = 'baidu';
  String get _engineName => WebPageRequest.searchEngines[_engine]!.$1;

  Future<void> _refreshEngine() async {
    final channel = widget.historyChannel;
    if (channel == null) return;
    try {
      final engine = await channel.invokeMethod<String>('browserSearchEngine');
      if (mounted &&
          engine != _engine &&
          WebPageRequest.searchEngines.containsKey(engine)) {
        setState(() => _engine = engine!);
      }
    } on PlatformException {
      // Keep the current engine while the browser profile is unavailable.
    } on MissingPluginException {
      // Other platforms use the default engine.
    }
  }

  Future<Iterable<_VisitSuggestion>> _suggestions(TextEditingValue input) {
    final query = input.text.trim();
    _suggestionsTimer?.cancel();
    _pendingSuggestions?.complete(const []);
    _pendingSuggestions = null;
    if (query.isEmpty ||
        query == _displayUrl ||
        widget.historyChannel == null) {
      return Future.value(const []);
    }
    final target = WebPageRequest.resolveAddressBarInput(
      query,
      dark: Theme.of(context).brightness == Brightness.dark,
      engine: _engine,
      nativeBrowser: widget.nativeBrowser,
    );
    if (target == null || !{'http', 'https'}.contains(target.scheme) ||
        WebPageRequest.browserLibraryAddress(target.toString()) != null) {
      return Future.value(const []);
    }
    final search = target == WebPageRequest.searchAddress(query, _engine)
        ? _VisitSuggestion(target, query, null, searchEngine: _engineName)
        : null;
    final pending = _pendingSuggestions = Completer();
    _suggestionsTimer = Timer(const Duration(milliseconds: 90), () async {
      try {
        final rows = await widget.historyChannel!.invokeListMethod<Map>(
          'browserSuggestions',
          {'query': query},
        );
        if (!pending.isCompleted) {
          pending.complete([
            for (final row in rows ?? const <Map>[])
              if (Uri.tryParse(row['url'] as String? ?? '') case final url?
                  when {'http', 'https'}.contains(url.scheme) &&
                      url.host.isNotEmpty && url.userInfo.isEmpty &&
                      WebPageRequest.browserLibraryAddress(url.toString()) == null)
                _VisitSuggestion(
                  url,
                  WebPageRequest.browserDisplayTitle(row['title'] as String? ?? ''),
                  row['icon'] is String
                      ? base64Decode(row['icon'] as String)
                      : null,
                ),
            if (search != null) search,
          ]);
        }
      } on PlatformException {
        if (!pending.isCompleted)
          pending.complete([if (search != null) search]);
      } on MissingPluginException {
        if (!pending.isCompleted)
          pending.complete([if (search != null) search]);
      } finally {
        if (identical(_pendingSuggestions, pending)) _pendingSuggestions = null;
      }
    });
    return pending.future;
  }

  Widget _buildContextMenu(BuildContext context, EditableTextState editable) {
    final menu = widget.pageMenuController;
    if (menu == null)
      return buildEcjtuPlatformTextContextMenu(context, editable);
    if (!_menuOpening) {
      _menuOpening = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          if (!mounted || !editable.mounted) return;
          final anchor = editable.contextMenuAnchors.primaryAnchor;
          final items = editable.contextMenuButtonItems;
          editable.hideToolbar();
          await menu.showTextMenu(anchor, items);
        } finally {
          _menuOpening = false;
        }
      });
    }
    return const SizedBox.shrink();
  }

  String get _displayUrl => WebPageRequest.browserDisplayAddress(widget.url);

  TextEditingValue get _addressValue => TextEditingValue(
    text: _displayUrl,
    selection: const TextSelection.collapsed(offset: 0),
  );

  @override
  void initState() {
    super.initState();
    _addressFields.add(this);
    _focus.addListener(_restoreOnBlur);
    unawaited(_refreshEngine());
    if (widget.autofocus) _focusAddress();
  }

  @override
  void didUpdateWidget(covariant _BrowserAddressField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final tabChanged = widget.tabId != oldWidget.tabId;
    if (tabChanged) {
      _suggestionsTimer?.cancel();
      _pendingSuggestions?.complete(const []);
      _pendingSuggestions = null;
      if (!widget.autofocus) _focus.unfocus();
      _showAddress();
    } else if (widget.url != oldWidget.url) {
      _restoreOnBlur();
    }
    if (widget.focusRevision != oldWidget.focusRevision) {
      _focusAddress(selectAddress: true);
    } else if (widget.autofocus && (tabChanged || !oldWidget.autofocus)) {
      _focusAddress();
    }
  }

  void _focusAddress({bool selectAddress = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (!widget.autofocus && !selectAddress)) return;
      final channel = widget.historyChannel;
      if (channel != null && channel.name.startsWith('ecjtu/browser_chrome')) {
        unawaited(
          channel.invokeMethod<void>('focusAddress').catchError((Object _) {}),
        );
      }
      _focus.requestFocus();
      _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
      widget.onAutofocused?.call();
    });
  }

  void _restoreOnBlur() {
    if (_focus.hasFocus) {
      unawaited(_refreshEngine());
      return;
    }
    _showAddress();
  }

  void _showAddress() {
    _text.value = _addressValue;
    if (_addressScroll.hasClients && _addressScroll.offset != 0) {
      _addressScroll.jumpTo(0);
    }
  }

  void _submit(String input) {
    final url = WebPageRequest.resolveAddressBarInput(
      input,
      dark: Theme.of(context).brightness == Brightness.dark,
      engine: _engine,
      nativeBrowser: widget.nativeBrowser,
    );
    if (url == null) {
      _showAddress();
      return;
    }
    _focus.unfocus();
    widget.onNavigate?.call(url);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.historyChannel == null || widget.onNavigate == null) {
      return _addressField(null);
    }
    return RawAutocomplete<_VisitSuggestion>(
      textEditingController: _text,
      focusNode: _focus,
      displayStringForOption: (option) => option.url.toString(),
      optionsBuilder: _suggestions,
      onSelected: (option) {
        _submittedSuggestion = true;
        _submit(option.url.toString());
      },
      fieldViewBuilder: (context, controller, focus, submitOption) =>
          _addressField(() {
            final before = _text.text;
            if (!_pickedWithArrows) {
              _submit(before);
              return;
            }
            _pickedWithArrows = false;
            _submittedSuggestion = false;
            submitOption();
            if (!_submittedSuggestion) _submit(before);
          }),
      optionsViewBuilder: (context, select, options) => _BrowserSuggestionList(
        width:
            (_addressKey.currentContext?.findRenderObject() as RenderBox?)
                ?.size
                .width ??
            320,
        options: options.toList(),
        onSelected: select,
        onBounds: widget.onSuggestionsBounds,
      ),
    );
  }

  Widget _addressField(VoidCallback? submitOption) => DecoratedBox(
    key: _addressKey,
    decoration: BoxDecoration(
      color: widget.fill,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SizedBox(
        height: 32,
        child: Row(
          children: [
            if (widget.onSiteInformation case final show?)
              Builder(
                builder: (context) => IconButton(
                  tooltip: '查看网站信息',
                  constraints: const BoxConstraints.tightFor(width: 20, height: 28),
                  padding: EdgeInsets.zero,
                  icon: Icon(widget.siteInformationIcon, size: 15, color: widget.muted),
                  onPressed: () {
                    final box = context.findRenderObject() as RenderBox?;
                    if (box != null) show(box.localToGlobal(Offset(0, box.size.height)));
                  },
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(Icons.link_rounded, size: 14, color: widget.muted),
              ),
            const SizedBox(width: 7),
            Expanded(
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): () {
                    _showAddress();
                    _focus.unfocus();
                  },
                },
                child: Focus(
                  canRequestFocus: false,
                  onKeyEvent: (_, event) {
                    if (event is KeyDownEvent &&
                        (event.logicalKey == LogicalKeyboardKey.arrowDown ||
                         event.logicalKey == LogicalKeyboardKey.arrowUp)) {
                      _pickedWithArrows = true;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                  onChanged: (_) => _pickedWithArrows = false,
                  controller: _text,
                  focusNode: _focus,
                  scrollController: _addressScroll,
                  readOnly: widget.onNavigate == null,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  textAlignVertical: TextAlignVertical.center,
                  style: TextStyle(color: widget.ink, fontSize: 12),
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    hintText: '输入网址或搜索',
                    hintStyle: TextStyle(color: widget.ink),
                    hintFadeDuration: Duration.zero,
                  ),
                  onEditingComplete: () {},
                  onSubmitted: submitOption == null
                      ? _submit
                      : (_) => submitOption(),
                  contextMenuBuilder: _buildContextMenu,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _suggestionsTimer?.cancel();
    if (_pendingSuggestions case final pending?) pending.complete(const []);
    _addressFields.remove(this);
    _focus.removeListener(_restoreOnBlur);
    _addressScroll.dispose();
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }
}

class _VisitSuggestion {
  const _VisitSuggestion(
    this.url,
    this.title,
    this.favicon, {
    this.searchEngine,
  });

  final Uri url;
  final String title;
  final Uint8List? favicon;
  final String? searchEngine;
  bool get isSearch => searchEngine != null;
}

class _BrowserSuggestionList extends StatefulWidget {
  const _BrowserSuggestionList({
    required this.width,
    required this.options,
    required this.onSelected,
    this.onBounds,
  });

  final double width;
  final List<_VisitSuggestion> options;
  final ValueChanged<_VisitSuggestion> onSelected;
  final FutureOr<void> Function(Rect?)? onBounds;

  @override
  State<_BrowserSuggestionList> createState() => _BrowserSuggestionListState();
}

class _BrowserSuggestionListState extends State<_BrowserSuggestionList> {
  final _surface = GlobalKey();
  Rect? _bounds;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bounds = _BrowserMenuState._paintBounds(_surface);
      if (_bounds == bounds) return;
      _bounds = bounds;
      widget.onBounds?.call(bounds);
    });
    final selected = AutocompleteHighlightedOption.of(context);
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.topLeft,
      child: DecoratedBox(
        key: _surface,
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: Material(
            color: colors.surface,
            borderRadius: BorderRadius.circular(7),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: widget.width - 2,
              height: widget.options.length * 32 + 6,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 3),
                itemExtent: 32,
                itemCount: widget.options.length,
                itemBuilder: (context, index) {
                  final option = widget.options[index];
                  return InkWell(
                    onTap: () => widget.onSelected(option),
                    child: ColoredBox(
                      color: index == selected
                          ? colors.onSurface.withValues(alpha: .08)
                          : Colors.transparent,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            if (option.favicon case final icon?)
                              Image.memory(icon, width: 16, height: 16)
                            else
                              Icon(
                                option.isSearch ? Icons.search : Icons.history,
                                size: 16,
                                color: colors.onSurfaceVariant,
                              ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    if (option.isSearch)
                                      TextSpan(
                                        text:
                                            '${option.title}  ·  使用${option.searchEngine}搜索',
                                      )
                                    else if (option.title.isNotEmpty)
                                      TextSpan(text: '${option.title}  ·  '),
                                    if (!option.isSearch)
                                      TextSpan(
                                        text: option.url
                                            .toString()
                                            .replaceFirst(
                                              RegExp(r'^https?://'),
                                              '',
                                            ),
                                        style: TextStyle(color: colors.primary),
                                      ),
                                  ],
                                ),
                                style: const TextStyle(fontSize: 12.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    final onBounds = widget.onBounds;
    if (_bounds != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onBounds?.call(null));
    }
    super.dispose();
  }
}

class _BrowserTabMenu extends StatelessWidget {
  const _BrowserTabMenu({
    this.controller,
    required this.tabs,
    required this.activeId,
    required this.color,
    required this.onSelected,
    required this.onClosed,
    this.onBounds,
    this.onVisibilityChanged,
    this.readBackdrop,
    this.liveBackdrop,
    this.toolbarMenuChannel,
  });

  final BrowserToolbarFlyoutController? controller;
  final List<WebPaneTabInfo> tabs;
  final int? activeId;
  final Color color;
  final ValueChanged<int> onSelected;
  final ValueChanged<int> onClosed;
  final FutureOr<void> Function(Rect?)? onBounds;
  final ValueChanged<bool>? onVisibilityChanged;
  final Future<ui.Image?> Function(Rect)? readBackdrop;
  final bool Function()? liveBackdrop;
  final MethodChannel? toolbarMenuChannel;

  @override
  Widget build(BuildContext context) => _BrowserMenu(
    key: controller?._key,
    icon: Icons.keyboard_arrow_down_rounded,
    tooltip: '所有标签页',
    color: color,
    triggerFill: color.withValues(alpha: .10),
    endAligned: false,
    width: 260,
    onBounds: onBounds,
    onVisibilityChanged: onVisibilityChanged,
    readBackdrop: readBackdrop,
    liveMenuBackdrop: liveBackdrop,
    flutterToolbar: liveBackdrop != null,
    fixedAnchor: true,
    scaleFromButton: true,
    toolbarMenuChannel: toolbarMenuChannel,
    items: [
      for (final tab in tabs)
        fluent.MenuFlyoutItem(
          closeAfterClick: false,
          onPressed: () =>
              unawaited(_selectBrowserMenuItem(() => onSelected(tab.id))),
          selected: liveBackdrop == null && tab.id == activeId,
          leading: tab.privateStart
              ? const Icon(Icons.shield_outlined, size: 16)
              : tab.favicon == null
              ? const Icon(Icons.language, size: 16)
              : Image.memory(tab.favicon!, width: 16, height: 16),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (tab.id == activeId) const Icon(Icons.check, size: 16),
              if (!tab.isVirtual && liveBackdrop != null)
                IconButton(
                  tooltip: '关闭标签页',
                  constraints: const BoxConstraints.tightFor(width: 26, height: 26),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.close_rounded, size: 16),
                  onPressed: () {
                    if (tabs.length == 1) dismissBrowserMenu();
                    onClosed(tab.id);
                  },
                ),
            ],
          ),
          text: Text(
            WebPageRequest.browserDisplayTitle(tab.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
  );
}

class _BrowserTabWidth extends StatefulWidget {
  const _BrowserTabWidth({
    required this.suggestedWidth,
    required this.sizingWindow,
    required this.count,
    required this.builder,
  });

  final double suggestedWidth;
  final bool sizingWindow;
  final int count;
  final Widget Function(double width) builder;

  @override
  State<_BrowserTabWidth> createState() => _BrowserTabWidthState();
}

class _BrowserTabWidthState extends State<_BrowserTabWidth> {
  double? _width;
  int? _count;

  @override
  Widget build(BuildContext context) {
    if (_width == null || !widget.sizingWindow || _count != widget.count) {
      _width = widget.suggestedWidth;
      _count = widget.count;
    }
    return widget.builder(_width!);
  }
}

class _BrowserTabStrip extends StatefulWidget {
  const _BrowserTabStrip({
    super.key,
    required this.activeIndex,
    required this.tabIds,
    required this.tabWidth,
    required this.availableWidth,
    required this.topInset,
    required this.tabBuilder,
    required this.onClose,
  });

  final int activeIndex;
  final List<int> tabIds;
  final double tabWidth, availableWidth, topInset;
  final Widget Function(
    int index, {
    required bool selected,
    required bool hovered,
    required bool closing,
    required ValueChanged<bool>? onHover,
    required VoidCallback onClose,
  })
  tabBuilder;
  final ValueChanged<int> onClose;

  double extentAt(double width) =>
      tabIds.isEmpty ? 0 : tabIds.length * (width + _tabGap) - _tabGap;

  @override
  State<_BrowserTabStrip> createState() => _BrowserTabStripState();
}

class _BrowserTabStripState extends State<_BrowserTabStrip>
    with SingleTickerProviderStateMixin {
  late final _motion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 160),
        value: 1,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          if (_closing.isNotEmpty) setState(_closing.clear);
          _revealActive();
        }
      });
  final _scroll = ScrollController();
  final _tabKeys = <int, GlobalKey>{};
  final _closing = <int, Widget>{};
  final _closingDestinations = <int, double>{};
  final _rendered = <int, Widget>{};
  Map<int, (double, double)> _from = {};
  double _fromExtent = 0;
  double? _closingModeWidth;
  int? _pointerCloseId;
  int? _hoveredTab;
  bool _pointerInStrip = false;
  double get _tabWidth => _closingModeWidth ?? widget.tabWidth;
  double get _extent => widget.extentAt(_tabWidth);

  @override
  void initState() {
    super.initState();
    _revealActive();
  }

  (double, double) _boundsAt(int id, _BrowserTabStrip strip, double tabWidth) {
    final index = strip.tabIds.indexOf(id);
    if (index >= 0) return (index * (tabWidth + _tabGap), tabWidth);
    return (_closingDestinations[id] ?? strip.extentAt(tabWidth), 0);
  }

  double get _progress => Curves.decelerate.transform(_motion.value);

  (double, double) _currentBounds(
    int id,
    _BrowserTabStrip strip,
    double tabWidth,
  ) {
    final (left, width) = _boundsAt(id, strip, tabWidth);
    final start = _from[id];
    if (start == null || _motion.isCompleted) return (left, width);
    final t = _progress;
    return (
      start.$1 + (left - start.$1) * t,
      start.$2 + (width - start.$2) * t,
    );
  }

  @override
  void didUpdateWidget(covariant _BrowserTabStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = !listEquals(widget.tabIds, oldWidget.tabIds);
    final oldWidth = _closingModeWidth ?? oldWidget.tabWidth;
    final pointerClose = oldWidget.tabIds.indexOf(_pointerCloseId ?? -1);
    if (oldWidget.availableWidth != widget.availableWidth ||
        widget.tabIds.length >= oldWidget.tabIds.length && changed) {
      _closingModeWidth = null;
    } else if (changed &&
        pointerClose >= 0 &&
        !widget.tabIds.contains(_pointerCloseId) &&
        _pointerInStrip) {
      _closingModeWidth =
          pointerClose < oldWidget.tabIds.length - 1 && widget.tabWidth < 248.0
          ? oldWidth
          : null;
    } else if (changed) {
      _closingModeWidth = null;
    }
    if (changed) _pointerCloseId = null;
    if (changed &&
        oldWidget.tabIds.isNotEmpty &&
        !MediaQuery.disableAnimationsOf(context)) {
      final previous = {
        for (final id in {...oldWidget.tabIds, ..._closing.keys})
          id: _currentBounds(id, oldWidget, oldWidth),
      };
      _fromExtent += (oldWidget.extentAt(oldWidth) - _fromExtent) * _progress;
      for (final (index, id) in widget.tabIds.indexed) {
        if (previous.containsKey(id)) continue;
        final left = index == 0
            ? 0.0
            : previous[widget.tabIds[index - 1]]!.$1 +
                  previous[widget.tabIds[index - 1]]!.$2;
        previous[id] = (left, 0);
      }
      for (final (index, id) in oldWidget.tabIds.indexed) {
        if (!widget.tabIds.contains(id)) {
          final previousIndex = oldWidget.tabIds
              .take(index)
              .toList()
              .reversed
              .map(widget.tabIds.indexOf)
              .firstWhere((index) => index >= 0, orElse: () => -1);
          _closingDestinations[id] = previousIndex < 0
              ? 0
              : (previousIndex + 1) * (_tabWidth + _tabGap) - _tabGap;
          _closing[id] = oldWidget.tabBuilder(
            index,
            selected: false,
            hovered: false,
            closing: true,
            onHover: null,
            onClose: () {},
          );
        }
      }
      _closing.removeWhere((id, _) => widget.tabIds.contains(id));
      _closingDestinations.removeWhere((id, _) => !_closing.containsKey(id));
      _from = previous;
      _motion.forward(from: 0);
    } else if (changed) {
      _closing.clear();
      _closingDestinations.clear();
      _motion.value = 1;
    }
    _tabKeys.removeWhere((id, _) => !widget.tabIds.contains(id));
    if (!widget.tabIds.contains(_hoveredTab)) _hoveredTab = null;
    if (_motion.isCompleted &&
        (changed || oldWidget.activeIndex != widget.activeIndex)) {
      _revealActive();
    }
  }

  void _leaveStrip() {
    _pointerInStrip = false;
    if (_closingModeWidth == null) return;
    setState(() {
      _from = {
        for (final id in {...widget.tabIds, ..._closing.keys})
          id: _currentBounds(id, widget, _tabWidth),
      };
      _fromExtent += (_extent - _fromExtent) * _progress;
      _closingModeWidth = null;
      _motion.forward(from: 0);
    });
  }

  void _revealActive() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final index = widget.activeIndex;
      if (!mounted ||
          index < 0 ||
          index >= widget.tabIds.length ||
          !_scroll.hasClients)
        return;
      final position = _scroll.position;
      if (!position.hasContentDimensions) return;
      final viewport = math.min(widget.availableWidth, _extent);
      final maxScroll = math.max(0.0, _extent - viewport);
      final (left, width) = _boundsAt(widget.tabIds[index], widget, _tabWidth);
      final target = position.pixels
          .clamp(math.min(left, math.max(0, left + width - viewport)), left)
          .clamp(0.0, maxScroll);
      if ((position.pixels - target).abs() > .5) {
        if (MediaQuery.disableAnimationsOf(context)) {
          _scroll.jumpTo(target.toDouble());
        } else {
          unawaited(
            _scroll.animateTo(
              target.toDouble(),
              duration: _motion.duration!,
              curve: Curves.decelerate,
            ),
          );
        }
      }
    });
  }

  Widget _positionTab(int id, Widget child, {bool closing = false}) {
    final (left, width) = _currentBounds(id, widget, _tabWidth);
    final layoutWidth = closing ? _from[id]?.$2 ?? width : width;
    return Positioned(
      key: ValueKey(id),
      left: left,
      top: 0,
      bottom: 0,
      width: width,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          minWidth: layoutWidth,
          maxWidth: layoutWidth,
          child: closing
              ? ExcludeSemantics(child: IgnorePointer(child: child))
              : KeyedSubtree(
                  key: _tabKeys.putIfAbsent(id, GlobalKey.new),
                  child: child,
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _rendered
      ..clear()
      ..addEntries([
        for (final (index, id) in widget.tabIds.indexed)
          MapEntry(
            id,
            widget.tabBuilder(
              index,
              selected: index == widget.activeIndex,
              hovered: id == _hoveredTab,
              closing: false,
              onHover: (hovered) {
                if (hovered && _hoveredTab != id) {
                  setState(() => _hoveredTab = id);
                } else if (!hovered && _hoveredTab == id) {
                  setState(() => _hoveredTab = null);
                }
              },
              onClose: () {
                _pointerCloseId = _pointerInStrip ? id : null;
                widget.onClose(id);
              },
            ),
          ),
      ]);
    return MouseRegion(
      onEnter: (_) => _pointerInStrip = true,
      onExit: (_) => _leaveStrip(),
      child: Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent ||
              event.scrollDelta.dx != 0 ||
              event.scrollDelta.dy == 0 ||
              !_scroll.hasClients ||
              _scroll.position.maxScrollExtent == 0)
            return;
          GestureBinding.instance.pointerSignalResolver.register(event, (_) {
            if (!_scroll.hasClients) return;
            final position = _scroll.position;
            _scroll.jumpTo(
              (_scroll.offset + event.scrollDelta.dy).clamp(
                position.minScrollExtent,
                position.maxScrollExtent,
              ),
            );
          });
        },
        child: AnimatedBuilder(
          animation: _motion,
          builder: (context, _) {
            final extent = _fromExtent + (_extent - _fromExtent) * _progress;
            return SizedBox(
              width: math.min(widget.availableWidth, extent),
              child: SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                primary: false,
                child: SizedBox(
                  width: extent,
                  child: Padding(
                    padding: EdgeInsets.only(top: widget.topInset),
                    child: Stack(
                      key: const ValueKey('browser-tab-viewport'),
                      fit: StackFit.expand,
                      children: [
                        for (final entry in _closing.entries)
                          _positionTab(entry.key, entry.value, closing: true),
                        for (final entry in _rendered.entries)
                          _positionTab(entry.key, entry.value),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _motion.dispose();
    _scroll.dispose();
    super.dispose();
  }
}

class _BrowserZoomControl extends StatefulWidget {
  const _BrowserZoomControl({
    required this.revision,
    required this.url,
    required this.loading,
    required this.tabId,
    required this.percent,
    required this.color,
    required this.onReset,
    this.onIn,
    this.onOut,
    this.onBounds,
  });

  final int? tabId;
  final String url;
  final bool loading;
  final int revision;
  final int percent;
  final Color color;
  final VoidCallback onReset;
  final VoidCallback? onIn, onOut;
  final FutureOr<void> Function(Rect?)? onBounds;

  @override
  State<_BrowserZoomControl> createState() => _BrowserZoomControlState();
}

class _BrowserZoomControlState extends State<_BrowserZoomControl> {
  final _anchor = LayerLink();
  final _panel = GlobalKey();
  OverlayEntry? _popup;
  Timer? _timer;

  @override
  void didUpdateWidget(covariant _BrowserZoomControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    final tab = widget.tabId;
    final revision = widget.revision;
    if (oldWidget.tabId != tab || oldWidget.url != widget.url ||
        (widget.loading && !oldWidget.loading)) {
      _close();
    } else if (oldWidget.percent != widget.percent) {
      if (revision == oldWidget.revision || widget.loading || oldWidget.loading) {
        _popup?.markNeedsBuild();
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.tabId == tab && widget.revision == revision &&
            !widget.loading) _show(automatic: true);
      });
    }
  }

  void _show({bool automatic = false}) {
    _timer?.cancel();
    if (automatic) _timer = Timer(const Duration(milliseconds: 1500), _close);
    if (_popup case final popup?) {
      popup.markNeedsBuild();
      return;
    }
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    _popup = OverlayEntry(
      builder: (context) => Positioned(
        width: math.min(260.0, MediaQuery.sizeOf(context).width - 12),
        child: CompositedTransformFollower(
          link: _anchor,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomRight,
          followerAnchor: Alignment.topRight,
          child: TapRegion(
            onTapOutside: (_) => _close(),
            child: Material(
              key: _panel,
              color: dark ? const Color(0xFF202124) : Colors.white,
              elevation: 0,
              surfaceTintColor: Colors.transparent,
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${widget.percent}%',
                        style: TextStyle(color: widget.color),
                      ),
                    ),
                    IconButton(
                      tooltip: '缩小',
                      onPressed: widget.onOut,
                      icon: const Icon(Icons.remove, size: 18),
                    ),
                    IconButton(
                      tooltip: '放大',
                      onPressed: widget.onIn,
                      icon: const Icon(Icons.add, size: 18),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      onPressed: widget.onReset,
                      child: const Text('重置'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context).insert(_popup!);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _panel.currentContext?.findRenderObject();
      if (mounted && _popup != null && box is RenderBox && box.hasSize)
        widget.onBounds?.call(box.localToGlobal(Offset.zero) & box.size);
    });
  }

  void _close() {
    _timer?.cancel();
    final popup = _popup;
    if (popup == null) return;
    _popup = null;
    popup.remove();
    popup.dispose();
    widget.onBounds?.call(null);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _popup?.remove();
    _popup?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CompositedTransformTarget(
    link: _anchor,
    child: widget.percent != 100 || _popup != null
        ? IconButton(
            tooltip: '缩放 ${widget.percent}%',
            color: widget.color,
            onPressed: _show,
            icon: Icon(
              widget.percent < 100 ? Icons.zoom_out : Icons.zoom_in,
              size: 18,
            ),
          )
        : const SizedBox(width: 1, height: 30),
  );
}

enum BrowserMenuAction {
  newEmptyWindow,
  newIncognitoWindow,
  settings,
  newTab,
  newWindow,
  copyLink,
  openExternal,
  transfer,
  history,
  downloads,
  extensions,
}

class _ExtensionOptionsLayout extends SingleChildLayoutDelegate {
  const _ExtensionOptionsLayout(this.anchor);
  final Offset anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    anchor.dx, anchor.dy.clamp(4.0, math.max(4.0, size.height - childSize.height - 4)).toDouble(),
  );

  @override
  bool shouldRelayout(_ExtensionOptionsLayout oldDelegate) => anchor != oldDelegate.anchor;
}

class _BrowserSubmenuRegion extends StatefulWidget {
  const _BrowserSubmenuRegion({required this.channel, required this.child});
  final MethodChannel? channel;
  final Widget child;

  @override
  State<_BrowserSubmenuRegion> createState() => _BrowserSubmenuRegionState();
}

class _BrowserSubmenuRegionState extends State<_BrowserSubmenuRegion> {
  final _surface = GlobalKey();
  Rect? _last;
  static int _next = 0;
  late final int _token = ++_next;

  void _report() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.channel == null) return;
      final box = _surface.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final rect = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
      if (_last == rect) return;
      _last = rect;
      unawaited(widget.channel!.invokeMethod<void>('submenu', {
        'token': _token,
        'left': rect.left, 'top': rect.top,
        'right': rect.right, 'bottom': rect.bottom,
      }));
    });
  }

  @override
  Widget build(BuildContext context) {
    _report();
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) { _report(); return false; },
      child: SizeChangedLayoutNotifier(key: _surface, child: widget.child),
    );
  }

  @override
  void dispose() {
    if (_last != null) {
      unawaited(widget.channel?.invokeMethod<void>('submenu', {'token': _token}));
    }
    super.dispose();
  }
}

class BrowserMenuRow extends StatefulWidget {
  const BrowserMenuRow({
    super.key,
    required this.text,
    this.leading,
    this.trailing,
    required this.onPressed,
  });
  final Widget text;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onPressed;

  static ButtonStyle style(BuildContext context, {bool expanded = false}) => TextButton.styleFrom(
          minimumSize: const Size.fromHeight(30),
          alignment: Alignment.centerLeft,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          animationDuration: Duration.zero,
          splashFactory: NoSplash.splashFactory,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ).copyWith(
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          side: WidgetStateProperty.resolveWith((states) =>
              _BrowserMenuState._keyboardNavigation && states.contains(WidgetState.focused) && !states.contains(WidgetState.hovered)
                  ? BorderSide(color: Theme.of(context).colorScheme.outline.withValues(alpha: .35))
                  : BorderSide.none),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                expanded || states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.pressed)
                ? Theme.of(context).colorScheme.onSurface.withValues(alpha: .13)
                : Colors.transparent,
          ),
        );

  static TextStyle labelStyle(BuildContext context) => TextStyle(
    color: Theme.of(context).colorScheme.onSurface,
    fontSize: 14,
    fontWeight: FontWeight.w400,
  );

  @override
  State<BrowserMenuRow> createState() => _BrowserMenuRowState();
}

class _BrowserMenuRowState extends State<BrowserMenuRow> {
  bool _inside = false;

  void _highlight(bool value) {
    if (_inside != value) setState(() => _inside = value);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _highlight(true),
    onHover: (_) => _highlight(true),
    onExit: (_) => _highlight(false),
    child: TextButton(
      onPressed: widget.onPressed,
      style: BrowserMenuRow.style(context, expanded: _inside && widget.onPressed != null),
      child: Row(
        children: [
          if (widget.leading != null) ...[widget.leading!, const SizedBox(width: 10)],
          Expanded(
            child: DefaultTextStyle.merge(
              style: BrowserMenuRow.labelStyle(context).copyWith(
                color: widget.onPressed == null ? Theme.of(context).disabledColor : null,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: widget.text,
            ),
          ),
          if (widget.trailing != null) widget.trailing!,
        ],
      ),
    ),
  );
}

class _BrowserMenuMotion extends InheritedWidget {
  const _BrowserMenuMotion({
    required this.opacity,
    required this.scale,
    required this.alignment,
    required super.child,
  });
  final Animation<double> opacity;
  final Animation<double>? scale;
  final Alignment alignment;

  // Only rasterize the ink and tint. A filtered transform above BackdropFilter
  // isolates the page until scale reaches 1, while unfiltered text snaps to pixels.
  Widget transform(Widget content, {bool raster = false}) => scale == null
      ? content
      : ScaleTransition(
          scale: scale!,
          alignment: alignment,
          filterQuality: raster ? FilterQuality.low : null,
          child: raster ? RepaintBoundary(child: content) : content,
        );

  Widget foreground(Widget content) => FadeTransition(
    opacity: opacity,
    child: transform(content, raster: true),
  );

  @override
  bool updateShouldNotify(_BrowserMenuMotion oldWidget) =>
      opacity != oldWidget.opacity || scale != oldWidget.scale || alignment != oldWidget.alignment;
}

class _BrowserMenuGlass extends StatelessWidget {
  const _BrowserMenuGlass({required this.liveBackdrop, required this.child});
  final bool liveBackdrop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = EcjtuDesktopNeutral(dark);
    final translucent = liveBackdrop && !MediaQuery.highContrastOf(context);
    final motion = context.dependOnInheritedWidgetOfExactType<_BrowserMenuMotion>();
    final opacity = motion?.opacity;
    const radius = BorderRadius.all(Radius.circular(10));
    final tint = dark ? const Color(0xAE26292E) : const Color(0xDCFFFFFF);
    final panel = Material(
      color: translucent ? Colors.transparent : (dark ? palette.panel : Colors.white),
      surfaceTintColor: Colors.transparent,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: translucent
          ? ColoredBox(
              color: tint,
              child: Material(type: MaterialType.transparency, child: child),
            )
          : child,
    );
    final foreground = motion?.foreground(panel) ?? panel;
    if (!translucent) return foreground;
    final sigma = dark ? 20.0 : 10.0;
    final blur = ui.ImageFilter.blur(
      sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp,
    );
    final backdrop = ClipRRect(
      borderRadius: radius,
      child: AnimatedBuilder(
        animation: opacity ?? const AlwaysStoppedAnimation(1.0),
        builder: (_, content) {
          final t = opacity?.value ?? 1.0;
          // The tint covers t * alpha of the filtered pixels. Compensate so
          // the final glass mixes with the original page at exactly t.
          final mix = t * (1 - tint.a) / (1 - t * tint.a);
          return BackdropFilter(
            enabled: t > 0,
            filter: t == 1
                ? blur
                : ui.ImageFilter.compose(
                    outer: ui.ColorFilter.mode(
                      Colors.white.withValues(alpha: mix), BlendMode.dstIn,
                    ),
                    inner: blur,
                  ),
            child: content,
          );
        },
        child: const SizedBox.expand(),
      ),
    );
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(child: IgnorePointer(child: motion?.transform(backdrop) ?? backdrop)),
        foreground,
      ],
    );
  }
}

class BrowserToolbarFlyoutController {
  final _key = GlobalKey<_BrowserMenuState>();

  bool get isOpen => _key.currentState != null &&
      _key.currentState == _openBrowserMenu && !_key.currentState!._closing;

  void show() {
    final menu = _key.currentState;
    if (menu != null &&
        _openBrowserMenu != menu &&
        menu._nativeMenuRequest == null) {
      unawaited(menu._toggle());
    }
  }

  void toggle() {
    final menu = _key.currentState;
    if (menu != null) unawaited(menu._toggle());
  }

  void close() {
    final menu = _key.currentState;
    if (menu != null && _openBrowserMenu == menu) menu._close();
  }
}

class BrowserToolbarFlyout extends StatelessWidget {
  final Widget? triggerIcon;
  final bool scaleFromButton;
  const BrowserToolbarFlyout({
    this.scaleFromButton = true,
    super.key,
    this.triggerIcon,
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.width,
    required this.builder,
    required this.onBounds,
    required this.onOpen,
    this.liveMenuBackdrop,
    this.toolbarMenuChannel,
    this.nativeMenuEntries,
    this.onNativeMenuSelected,
    this.controller,
  });

  final BrowserToolbarFlyoutController? controller;
  final IconData icon;
  final String tooltip;
  final Color color;
  final double width;
  final WidgetBuilder builder;
  final FutureOr<void> Function(Rect?) onBounds;
  final VoidCallback onOpen;
  final bool Function()? liveMenuBackdrop;
  final MethodChannel? toolbarMenuChannel;
  final List<Map<String, Object?>?> Function()? nativeMenuEntries;
  final void Function(int id, Rect anchor)? onNativeMenuSelected;

  static const tapGroup = Object();

  static Widget menuSurface(Widget child, {required bool liveBackdrop}) =>
      _BrowserMenuGlass(liveBackdrop: liveBackdrop, child: child);

  static Future<void> select(VoidCallback action) =>
      _selectBrowserMenuItem(action);

  @override
  Widget build(BuildContext context) => _BrowserMenu(
    key: controller?._key,
    triggerIcon: triggerIcon,
    icon: icon,
    tooltip: tooltip,
    color: color,
    endAligned: true,
    width: width,
    flutterToolbar: true,
    scaleFromButton: scaleFromButton,
    onOpen: onOpen,
    onBounds: onBounds,
    liveMenuBackdrop: liveMenuBackdrop,
    toolbarMenuChannel: toolbarMenuChannel,
    nativeMenuEntries: nativeMenuEntries,
    onNativeMenuSelected: onNativeMenuSelected,
    items: [fluent.MenuFlyoutItemBuilder(builder: builder)],
  );
}

class BrowserActionMenu extends StatelessWidget {
  const BrowserActionMenu({
    super.key,
    required this.detached,
    required this.color,
    required this.onSelected,
    this.onOverlayBoundsChanged,
    this.onVisibilityChanged,
    this.transferAvailable = true,
    this.hasPage = true,
    this.canNewTab = true,
    this.canNewWindow = true,
    this.canNewIncognitoWindow = false,
    this.actions,
    this.labelBuilder,
    this.onOpen,
    this.pageMenuController,
    this.toolbarMenuChannel,
    this.openRecentHistory,
    this.flutterToolbar = false,
    this.liveMenuBackdrop,
    this.extensionManagement = false,
    this.controller,
  });

  final bool detached;
  final Color color;
  final ValueChanged<BrowserMenuAction> onSelected;
  final FutureOr<void> Function(Rect?)? onOverlayBoundsChanged;
  final ValueChanged<bool>? onVisibilityChanged;
  final bool transferAvailable,
      hasPage,
      canNewTab,
      canNewWindow;
  final bool canNewIncognitoWindow;
  final List<BrowserMenuAction>? actions;
  final String Function(BrowserMenuAction action)? labelBuilder;
  final VoidCallback? onOpen;
  final BrowserPageMenuController? pageMenuController;
  final MethodChannel? toolbarMenuChannel;
  final ValueChanged<Uri>? openRecentHistory;
  final bool flutterToolbar;
  final bool Function()? liveMenuBackdrop;
  final bool extensionManagement;
  final BrowserToolbarFlyoutController? controller;

  @override
  Widget build(BuildContext context) {
    String label(BrowserMenuAction action) =>
        labelBuilder?.call(action) ??
        switch (action) {
          BrowserMenuAction.newTab => '新建标签页',
          BrowserMenuAction.newEmptyWindow => '新建浏览器窗口',
          BrowserMenuAction.newIncognitoWindow => '新建无痕窗口',
          BrowserMenuAction.newWindow => '在新独立窗口打开',
          BrowserMenuAction.copyLink => '复制链接',
          BrowserMenuAction.openExternal => '在默认浏览器中打开',
          BrowserMenuAction.transfer => detached ? '移回侧栏' : '在独立窗口打开',
          BrowserMenuAction.history => '历史记录',
          BrowserMenuAction.downloads => '下载记录',
          BrowserMenuAction.extensions => '扩展程序',
          BrowserMenuAction.settings => '设置',
        };
    if (actions case final mobileActions?) {
      return EcjtuActionMenu<BrowserMenuAction>(
        items: mobileActions,
        iconColor: color,
        onOverlayBoundsChanged: onOverlayBoundsChanged,
        labelBuilder: label,
        onSelected: onSelected,
      );
    }
    final groups = [
      [
        if (canNewTab) BrowserMenuAction.newTab,
        if (canNewWindow && extensionManagement)
          BrowserMenuAction.newEmptyWindow,
        if (canNewIncognitoWindow) BrowserMenuAction.newIncognitoWindow,
      ],
      if (hasPage)
        [
          BrowserMenuAction.copyLink,
          BrowserMenuAction.openExternal,
          if (canNewWindow && !extensionManagement) BrowserMenuAction.newWindow,
        ],
      if (toolbarMenuChannel != null || flutterToolbar)
        [BrowserMenuAction.history, BrowserMenuAction.downloads],
      if (extensionManagement) [BrowserMenuAction.extensions],
      [BrowserMenuAction.settings],
      [
        if (transferAvailable) BrowserMenuAction.transfer,
      ],
    ];
    final visibleGroups = groups.where((group) => group.isNotEmpty).toList();
    return _BrowserMenu(
      key: controller?._key,
      icon: Icons.more_horiz_rounded,
      scaleFromButton: true,
      tooltip: '浏览器菜单',
      color: color,
      endAligned: true,
      onBounds: onOverlayBoundsChanged,
      onVisibilityChanged: onVisibilityChanged,
      onOpen: onOpen,
      pageMenuController: pageMenuController,
      toolbarMenuChannel: toolbarMenuChannel,
      flutterToolbar: flutterToolbar,
      liveMenuBackdrop: liveMenuBackdrop,
      historyMenuLabel: openRecentHistory == null
          ? null
          : label(BrowserMenuAction.history),
      openRecentHistory: openRecentHistory,
      width: 232,
      items: [
        for (var i = 0; i < visibleGroups.length; i++) ...[
          if (i > 0) const fluent.MenuFlyoutSeparator(),
          for (final action in visibleGroups[i])
            if (action == BrowserMenuAction.history &&
                flutterToolbar && openRecentHistory != null)
              fluent.MenuFlyoutSubItem(
                text: Text(label(action)),
                showHoverDelay: const Duration(milliseconds: 100),
                items: (_) => _openBrowserMenu?._recentHistoryItems(
                  () => onSelected(action),
                ) ?? const [],
              )
            else
              fluent.MenuFlyoutItem(
                closeAfterClick: false,
                onPressed: () => unawaited(
                  _selectBrowserMenuItem(() => onSelected(action)),
                ),
                trailing: switch (action) {
                  BrowserMenuAction.newTab when extensionManagement => Text(
                    'Ctrl+T',
                    style: TextStyle(
                      color: color.withValues(alpha: .64),
                      fontSize: 12,
                    ),
                  ),
                  BrowserMenuAction.newEmptyWindow => Text(
                    'Ctrl+N',
                    style: TextStyle(
                      color: color.withValues(alpha: .64),
                      fontSize: 12,
                    ),
                  ),
                  _ => null,
                },
                text: Text(label(action)),
              ),
        ],
      ],
    );
  }
}
