import '../../widgets/browser_avatar_name.dart';
export '../../widgets/browser_avatar_name.dart';
import 'dart:ui' as ui;
import '../../app/browser_account_session.dart';
import '../../app/runtime_services.dart';
import '../../data/app_models.dart';
import '../../data/service_contract.dart';
import '../settings/settings_storage.dart';
import 'package:html/parser.dart' as html;
import '../settings/settings_models.dart';
import '../../theme/display_font.dart';
import '../../theme/ecjtu_glass.dart';
import '../../theme/ecjtu_desktop_theme.dart';
import 'dart:async';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_window_caption.dart';
import '../../widgets/ecjtu_desktop_shell.dart';
import '../../widgets/ecjtu_scroll_behavior.dart';
import '../../platform/windows_web_pane.dart';
import 'browser_chrome.dart';
import 'web_tab_drag_geometry.dart';
import 'web_page_request.dart';

const _chromeChannel = MethodChannel('ecjtu/browser_chrome');



void runDetachedBrowserChrome() {
  WidgetsFlutterBinding.ensureInitialized();
  runWidget(const _DetachedBrowserViews());
}

class _DetachedBrowserViews extends StatefulWidget {
  const _DetachedBrowserViews();

  @override
  State<_DetachedBrowserViews> createState() => _DetachedBrowserViewsState();
}

class _DetachedBrowserViewsState extends State<_DetachedBrowserViews>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() => setState(() {});

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    return ViewCollection(
      views: [
        for (final view in dispatcher.views)
          if (view != dispatcher.implicitView)
            View(
              key: ValueKey(view.viewId),
              view: view,
              child: DetachedBrowserChrome(
                channel: MethodChannel('ecjtu/browser_chrome/${view.viewId}'),
              ),
            ),
      ],
    );
  }
}

class DetachedBrowserChrome extends StatefulWidget {
  const DetachedBrowserChrome({
    super.key,
    this.channel = _chromeChannel,
    this.composited = false,
    this.standalone = false,
    this.managedByWorkbench = false,
    this.sizingWindow = false,
  });
  final MethodChannel channel;
  final bool composited;
  final bool standalone;
  final bool managedByWorkbench;
  final bool sizingWindow;
  @override
  State<DetachedBrowserChrome> createState() => _DetachedBrowserChromeState();
}

class _DetachedBrowserChromeState extends State<DetachedBrowserChrome> {
  MethodChannel get _channel => widget.channel;
  Map<String, dynamic> _state = const {};
  final _tabRowKey = GlobalKey();
  final _pageArea = GlobalKey();
  final _detachedDragTabKey = GlobalKey();
  int? _reportedDetachedDragTab;
  late final _pageMenu = BrowserPageMenuController(
    (bounds) => _state['wholeFrame'] == true
        ? Future.value(null)
        : readBrowserPopupBackdrop(_channel, bounds),
    onSecondaryTap: _reopenPageMenuAt,
  );
  double? _height;
  bool? _reportedDocked;
  bool _dragSent = false;
  Offset? _dragGrip;
  bool _disposed = false;
  bool _receivedState = false;
  final _tabFavicons = <int, Uint8List>{};
  Rect? _extensionMenuAnchor;
  bool _requestedFromList = false;
  final _extensionsMenu = BrowserToolbarFlyoutController();
  final _tabMenu = BrowserToolbarFlyoutController();
  final _appMenu = BrowserToolbarFlyoutController();
  final _pageFrame = ValueNotifier<(int?, List?)>((null, null));
  ThemeData? _theme;
  ThemeData? _desktopTheme;
  DesktopColorStyle? _desktopColorStyle;
  DesktopColorStyle? _accountStyle;
  bool? _publishedGreen;
  void _publishSchoolAccent(DesktopColorStyle style) {
    if (!widget.composited || _state['active'] == null) return;
    final green = style == DesktopColorStyle.green;
    if (_publishedGreen == green) return;
    _publishedGreen = green;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && _publishedGreen == green) {
        _action(green ? 'schoolAccentGreen' : 'schoolAccentBlue');
      }
    });
  }
  bool? _themeDark;
  final _windowFont = WindowDisplayFont();
  String? _themeFont;

  void _updateWindowFont(Map<String, dynamic> state) {
    _windowFont.update(state['font'] as String?, () {
      if (mounted) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (!mounted) return null;
      if (call.method == 'addressDrop') {
        final values = call.arguments as List;
        final at = Offset(values[0] as double, values[1] as double);
        final markup = values[2] as String;
        final image = html.parseFragment(markup).querySelector('img');
        final src = image?.attributes['src'];
        final source = RegExp(r'^SourceURL:([^\r\n]+)', multiLine: true)
            .firstMatch(markup)?.group(1)?.trim();
        final base = Uri.tryParse(source ?? _state['url'] as String? ?? '');
        final strip = _tabRowKey.currentContext?.findRenderObject();
        final onTabs = strip is RenderBox && strip.attached && strip.hasSize &&
            (Offset.zero & strip.size).contains(strip.globalToLocal(at));
        for (final value in [src, values[3], values[4]]) {
          if (value is! String || value.length > 32768) continue;
          if (value.trim().isEmpty) continue;
          var uri = Uri.tryParse(value.trim());
          if (uri != null && !uri.hasScheme && value == src && base != null) {
            uri = base.resolveUri(uri);
          }
          if (uri == null || !{'https', 'http'}.contains(uri.scheme) ||
              uri.host.isEmpty || uri.userInfo.isNotEmpty) continue;
          if (onTabs || image != null) {
            await _channel.invokeMethod<void>('action', {
              'name': 'openDroppedUrl', 'url': uri.toString(), 'tab': _state['active'],
            });
            return true;
          }
          return dropBrowserAddress(at, uri.toString());
        }
        return false;
      }
      if (call.method == 'viewport') {
        final viewport = Map<String, dynamic>.from(call.arguments as Map);
        if (_state['viewportWidth'] != viewport['viewportWidth'] ||
            _state['viewportHeight'] != viewport['viewportHeight']) {
          setState(() => _state = {..._state, ...viewport});
        }
      } else if (call.method == 'state') {
        _receivedState = true;
        final update = Map<String, dynamic>.from(call.arguments as Map);
        if (_state['active'] != null && update['active'] != _state['active']) {
          ++_menuEpoch;
          _captureRect = null;
          _replaceMenuBackground(null);
          if (_pageArea.currentContext != null) dismissBrowserMenu(immediate: true);
        }
        _pageFrame.value = (
          update['pageTexture'] as int?,
          update['pageTexturePixels'] as List?,
        );
        _updateWindowFont(update);
        setState(() => _state = update);
        _notifyStandaloneReady();
        _updateAccountOwner();
        if (update['presentWithChrome'] == true) {
          await WidgetsBinding.instance.endOfFrame;
        }
      } else if (call.method == 'pageFrame') {
        final frame = call.arguments as List;
        if (frame.length == 2 || frame[2] == _state['active']) {
          _pageFrame.value = (frame[0] as int, frame[1] as List);
        }
      } else if (call.method == 'pageContextMenu') {
        final data = call.arguments as Map;
        final extensionAnchor = data['inHost'] == true ? _extensionMenuAnchor : null;
        _extensionMenuAnchor = null;
        final origin = data['inHost'] == true
            ? Offset(WindowsWebPane.clientInset.value, 0)
            : (_pageArea.currentContext?.findRenderObject() as RenderBox?)
                      ?.localToGlobal(Offset.zero) ??
                  Offset.zero;
        final point =
            origin +
            Offset(
              (data['x'] as num).toDouble(),
              (data['y'] as num).toDouble(),
            );
        final extension = data['inHost'] == true;
        if (extension && _requestedFromList && !_extensionsMenu.isOpen) {
          _requestedFromList = false;
          await _channel.invokeMethod<void>('action', {
            'name': 'pageContextDismissed', 'menu': data['id'],
          });
          return null;
        }
        _requestedFromList = false;
        unawaited(_showPageCommands(
          extensionAnchor?.bottomRight.translate(0, 4) ?? point,
          data,
          alignEnd: extension,
        ));
      } else if (call.method == 'toolbarMenu') {
        final data = call.arguments as Map;
        if (data['target'] == 'all' && data['action'] == 'close') {
          dismissBrowserMenu();
          return null;
        }
        final menu = switch (data['target']) {
          'app' => _appMenu,
          'tabs' => _tabMenu,
          'extensions' => _extensionsMenu,
          _ => null,
        };
        switch (data['action']) {
          case 'show':
            menu?.show();
          case 'toggle':
            menu?.toggle();
          case 'close':
            menu?.close();
        }
      } else if (call.method == 'dismissMenu') {
        dismissBrowserMenu();
      }
      return null;
    });
    unawaited(_initialize());
  }

  Future<void> _showPageCommands(
    Offset point,
    Map<dynamic, dynamic> data, {
    bool alignEnd = false,
  }) async {
    final menuId = data['id'];
    var selected = false;
    try {
      await _pageMenu.showPageCommands(point, data['items'] as List, (command) {
        selected = true;
        unawaited(
          _channel.invokeMethod<void>('action', {
            'name': 'pageContextCommand',
            'menu': menuId,
            'command': command,
          }),
        );
      }, alignEnd: alignEnd,
        parent: alignEnd ? _extensionsMenu : null,
        submenuChannel: _state['directViewport'] == true ? _channel : null,
      );
    } finally {
      if (!selected && mounted) {
        await _channel.invokeMethod<void>('action', {
          'name': 'pageContextDismissed',
          'menu': menuId,
        });
      }
    }
  }

  bool _standaloneReady = false;

  void _notifyStandaloneReady() {
    if (!widget.standalone || _standaloneReady ||
        (_state['tabs'] as List?)?.isNotEmpty != true) return;
    _standaloneReady = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_channel.invokeMethod<void>('standaloneReady'));
    });
  }

  Future<void> _initialize() async {
    try {
      final state = await _channel.invokeMapMethod<String, dynamic>('ready');
      // The first WebView update can arrive before the ready reply. Do not
      // overwrite that newer state with the initial loading snapshot.
      if (mounted && state != null && !_receivedState) {
        _pageFrame.value = (
          state['pageTexture'] as int?,
          state['pageTexturePixels'] as List?,
        );
        _updateWindowFont(state);
        setState(() => _state = state);
        _notifyStandaloneReady();
        _updateAccountOwner();
      }
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) await _channel.invokeMethod<void>('firstFrame');
    } on MissingPluginException {
      // A detached window can close before its first frame reaches the host.
    }
  }

  void _action(String name, [int? tab, Offset? grip]) {
    if (_disposed) return;
    unawaited(
      _channel.invokeMethod<void>('action', {
        'name': name,
        'tab': tab,
        if (grip != null) ...{'gripX': grip.dx, 'gripY': grip.dy},
      }),
    );
  }

  void _reopenPageMenuAt(Offset point) {
    if (_disposed || !widget.composited) return;
    final page = _pageArea.currentContext?.findRenderObject();
    if (page is! RenderBox || !page.hasSize) return;
    final local = page.globalToLocal(point);
    if (!(Offset.zero & page.size).contains(local)) return;
    for (final (phase, buttons) in [
      ('down', kSecondaryMouseButton),
      ('up', 0),
    ]) {
      unawaited(
        _channel.invokeMethod<void>('action', {
          'name': 'pagePointer',
          'phase': phase,
          'x': local.dx,
          'y': local.dy,
          'buttons': buttons,
          'changed': kSecondaryMouseButton,
        }),
      );
    }
  }

  void _showSiteInformation(Offset anchor) {
    final host = Uri.tryParse(_state['url'] as String? ?? '')?.authority;
    if (host == null || host.isEmpty) return;
    final tab = _state['active'] as int?;
    unawaited(
      _pageMenu.showContextMenu(anchor, [
        ContextMenuButtonItem(label: host, onPressed: null),
        ContextMenuButtonItem(
          label: _state['siteSecure'] == true ? '连接安全' : '连接不安全',
          onPressed: null,
        ),
        if (_state['siteCertificate'] == true)
          ContextMenuButtonItem(
            label: '查看证书',
            onPressed: () => _action('siteCertificate', tab),
          ),
      ], icons: {
        host: Icons.language_rounded,
        '连接安全': Icons.lock_outline_rounded,
        '连接不安全': Icons.warning_amber_rounded,
        '查看证书': Icons.badge_outlined,
      }, separators: const {'查看证书'}, captureBackdrop: false),
    );
  }

  bool _hasLiveMenuBackdrop() =>
      widget.composited ||
      (_state['nativePage'] != true &&
          (_state['wholeFrame'] == true || _pageFrame.value.$1 != null));

  AppRuntimeServices? _owner;
  StreamSubscription<dynamic>? _loginEvents;
  String? _claim;

  void _releaseAccount() {
    _loginEvents?.cancel();
    _loginEvents = null;
    _owner?.dispose();
    _owner = null;
    _claim = null;
  }

  void _updateAccountOwner() {
    final visible = _state['incognito'] == false ? _state['accountProfile'] as String? : null;
    if (_accountClaim != visible) {
      _accountClaim = visible;
      _accountStyle = null;
      _publishedGreen = null;
      _identity.value = null;
      if (visible != null) unawaited(_refreshIdentity());
    }
    // A managed window can receive a final frame without a workbench during shutdown.
    if (!widget.standalone || widget.managedByWorkbench) return;
    final claim = _state['accountProfile'] as String?;
    if (_state['incognito'] == true || _state['hasWorkbench'] != false ||
        claim == null || !RegExp(r'^EcjtuBrowserProfile\.[a-f0-9]{64}$').hasMatch(claim)) {
      _releaseAccount();
      return;
    }
    if (claim == _claim) return;
    _releaseAccount();
    _claim = claim;
    unawaited(_restoreAccount(claim));
  }

  Future<void> _restoreAccount(String claim) async {
    try {
      final account = await browserAccount();
      if (account == null || claim != 'EcjtuBrowserProfile.${browserProfile(account)}') return;
      final settings = await SettingsStorage().read(account.studentId);
      if (!mounted || claim != _claim || settings.offlineMode) return;
      final runtime = _owner = AppRuntimeServices()..configureNetwork(settings);
      bool current() => mounted && runtime == _owner && claim == _claim &&
          runtime.activeAccount?.studentId == account.studentId &&
          runtime.activeAccount?.authMode == account.authMode;
      final snapshot = await runtime.restoreAuthentication();
      if (!current() || !snapshot.isAuthenticated || runtime.isDemoAccount) return;
      if (settings.browserAutoSignIn) {
        _loginEvents = WindowsWebPane.developmentBrowserEvents.listen((message) async {
          final event = message['event'];
          if (event is! Map || event['method'] != 'ecjtu.browserSignIn' || !current()) return;
          final active = await browserAccount();
          if (active == null || browserProfile(active) != browserProfile(account) || !current()) return;
          await handleBrowserSignIn(runtime, event, current, (user) async {
            await runtime.authentication.recoverJwxtSession(user.studentId, force: true);
            return WebPageRequest.browserNavigation(EcjtuEndpoints.jwxtIndex(), user.studentId);
          });
        });
      }
      final ready = <SessionPartition>{};
      try {
        await runtime.establishSecondarySessions(ready: ready);
      } finally {
        if (current()) await runtime.sessions.flush();
        final active = await browserAccount();
        if (active != null && browserProfile(active) == browserProfile(account) && current()) {
          await syncCampusSession(runtime, account, ready, current);
        }
      }
    } on Exception {
      debugPrint('Browser session restore unavailable');
    }
  }

  String? _accountClaim;
  int _identityRequest = 0;
  final _identity = ValueNotifier<({AccountIdentity user, bool original})?>(null);

  Future<void> _refreshIdentity() async {
    final claim = _accountClaim;
    if (claim == null || claim == 'EcjtuBrowserProfile.default') return;
    final request = ++_identityRequest;
    try {
      final user = await browserAccount();
      final matches = user != null && claim == 'EcjtuBrowserProfile.${browserProfile(user)}';
      final settings = matches ? await SettingsStorage().read(user.studentId) : null;
      final original = matches && user.authMode != AuthMode.mobile &&
          settings?.originalLoginSystem == true;
      if (mounted && request == _identityRequest && claim == _accountClaim) {
        if (_accountStyle != settings?.desktopColorStyle) {
          setState(() => _accountStyle = settings?.desktopColorStyle);
        }
        _identity.value = matches ? (user: user, original: original) : null;
      }
    } on Exception {
      if (mounted && request == _identityRequest) _identity.value = null;
    }
  }

  Widget _avatar(AccountIdentity? account, double size, {Color? toolbarColor}) {
    final name = browserAvatarName(account?.studentName ?? '');
    final pair = name.characters.length > 1;
    final dark = _themeDark == true;
    final ink = dark ? Colors.white : const Color(0xff324c61);
    if (name.isEmpty && size <= 24) {
      return Icon(Icons.person_outline, size: 18, color: toolbarColor);
    }
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: dark ? const Color(0xff416476) : const Color(0xffdbe7f0),
      foregroundColor: ink,
      child: name.isEmpty
          ? Icon(Icons.person_outline_rounded, size: size * .74)
          : SizedBox(width: size * .84, child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(name, maxLines: 1,
                  textHeightBehavior: const TextHeightBehavior(
                    leadingDistribution: TextLeadingDistribution.even,
                  ),
                  style: TextStyle(
                fontSize: size * (pair ? .40 : .54), height: 1.1,
                fontWeight: FontWeight.w500, color: ink,
              )),
            )),
    );
  }

  Widget _accountPanel(BuildContext context) => ValueListenableBuilder(
    valueListenable: _identity,
    builder: (context, identity, _) {
      final user = identity?.user;
      final scheme = Theme.of(context).colorScheme;
      final name = user?.studentName.trim() ?? '';
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: ColoredBox(
                color: _themeDark == true ? const Color(0xff416476) : const Color(0xffdbe7f0),
                child: _avatar(user, 40),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(user == null ? '未登录' : name.isEmpty ? user.studentId : name,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: scheme.onSurface)),
            if (user != null) ...[
              for (final line in [
                if (name.isNotEmpty) user.studentId,
                if (user.className.trim().isNotEmpty) user.className.trim(),
                if (identity!.original) user.authMode == AuthMode.cas ? '智慧交大' : '教务系统',
              ])
                Padding(padding: const EdgeInsets.only(top: 3),
                    child: Text(line, textAlign: TextAlign.start,
                        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant))),
            ],
            ])),
          ]),
        ),
        const Divider(height: 12),
        BrowserMenuRow(leading: const Icon(Icons.settings_outlined, size: 17),
            text: const Text('浏览器设置'),
            onPressed: () => BrowserToolbarFlyout.select(() => _action('settings'))),
        if (_state['canNewIncognitoWindow'] == true)
          BrowserMenuRow(leading: const Icon(Icons.shield_outlined, size: 17),
              text: const Text('新建无痕窗口'),
              onPressed: () => BrowserToolbarFlyout.select(() => _action('newIncognitoWindow'))),
      ]);
    },
  );

  List<Widget> _extensionControls(Color color) {
    if ((_state['cefBrowser'] != true &&
            _state['supportsExtensions'] != true) ||
        _state['extensionAuth'] == true) {
      return const [];
    }
    final rows =
        (_state['extensions'] as List?)
            ?.whereType<Map>()
            .where((row) => row['id'] is String && row['name'] is String)
            .toList() ??
        const <Map>[];
    return [
      if (_state['extensionStoreItem'] == true)
        IconButton(
          tooltip: '安装扩展程序',
          onPressed: () => _action('installStoreExtension'),
          icon: Icon(Icons.add_circle_outline, size: 18, color: color),
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          padding: EdgeInsets.zero,
        ),
      _ExtensionsToolbar(
        controller: _extensionsMenu,
        rows: rows,
        color: color,
        menuWidth: (((_state['viewportWidth'] as num?)?.toDouble() ?? 360) - 40)
            .clamp(220.0, 320.0)
            .toDouble(),
        onBounds: (rect) => _updateMenuBounds(rect, extensionList: true),
        liveMenuBackdrop: _hasLiveMenuBackdrop,
        toolbarMenuChannel: widget.composited ? null : _channel,
        pageMenu: _pageMenu,
        onOpen: () => _action('extensionToolbar'),
        onAction: (name, id, anchor) {
          if (name == 'extensionContextMenu') {
            _extensionMenuAnchor = anchor;
            _requestedFromList = _extensionsMenu.isOpen;
          }
          if (widget.composited && !widget.standalone) {
            anchor = anchor?.translate(-WindowsWebPane.clientInset.value, 0);
          }
          unawaited(
            _channel.invokeMethod<void>('action', {
              'name': name,
              if (id != null) 'extension': id,
              if (name == 'pinExtension')
                'pinned': !rows.any(
                  (r) => r['id'] == id && r['pinned'] == true,
                ),
              if (anchor != null) ...{
                'x': anchor.right,
                'y': anchor.bottom,
                'anchorLeft': anchor.left,
                'anchorTop': anchor.top,
                'anchorInHost': widget.composited,
              },
            }),
          );
        },
      ),
      if (_state['incognito'] == false)
        BrowserToolbarFlyout(
          icon: Icons.person_outline_rounded,
          triggerIcon: ValueListenableBuilder(valueListenable: _identity,
              builder: (_, identity, _) => _avatar(identity?.user, 24, toolbarColor: color)),
          tooltip: '华助账户',
          color: color,
          width: 252,
          builder: _accountPanel,
          onOpen: () {
            if (_identity.value == null) unawaited(_refreshIdentity());
          },
          onBounds: _updateMenuBounds,
          liveMenuBackdrop: _hasLiveMenuBackdrop,
        ),
    ];
  }

  void _reorder(int source, int target) {
    unawaited(
      _channel.invokeMethod<void>('action', {
        'name': 'reorderTab',
        'tab': source,
        'target': target,
      }),
    );
  }

  Future<void> _showTabContextMenu(WebPaneTabInfo tab, Offset position) async {
    if (_disposed) return;
    final rows =
        (_state['tabs'] as List?)?.whereType<Map>().toList() ?? const [];
    final index = rows.indexWhere((row) => row['id'] == tab.id);
    if (index < 0) return;
    final actions = <(String, String, IconData)>[
      ('newTab', '新建标签页', Icons.add_rounded),
      (
        widget.composited ? 'reloadTab' : 'reload',
        '重新加载',
        Icons.refresh_rounded,
      ),
      ('duplicateTab', '复制标签页', Icons.copy_outlined),
      if (_state['docked'] == true || rows.length > 1)
        ('dragTab', '将标签页移至新窗口', Icons.open_in_new_rounded),
      ('closeTab', '关闭标签页', Icons.close_rounded),
      if (rows.length > 1)
        ('closeOtherTabs', '关闭其他标签页', Icons.tab_unselected_rounded),
      if (index + 1 < rows.length)
        ('closeTabsToRight', '关闭右侧标签页', Icons.arrow_right_alt_rounded),
    ];
    await _pageMenu.showContextMenu(
      position,
      [
        for (final (action, label, _) in actions)
          ContextMenuButtonItem(
            label: label,
            onPressed: () => _action(action, tab.id),
          ),
      ],
      separators: const {'重新加载', '关闭标签页'},
      icons: {for (final (_, label, icon) in actions) label: icon},
      captureBackdrop: false,
    );
  }

  void _reportDetachedDragBounds() {
    final tab = _state['detachedDragTab'] as int?;
    if (tab == null) {
      _reportedDetachedDragTab = null;
      return;
    }
    if (_reportedDetachedDragTab == tab) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _state['detachedDragTab'] != tab ||
          _reportedDetachedDragTab == tab)
        return;
      final box = _detachedDragTabKey.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final bounds = box.localToGlobal(Offset.zero) & box.size;
      _reportedDetachedDragTab = tab;
      unawaited(
        _channel.invokeMethod<void>('action', {
          'name': 'detachedDragBounds',
          'tab': tab,
          'left': bounds.left,
          'top': bounds.top,
          'right': bounds.right,
          'bottom': bounds.bottom,
        }),
      );
    });
  }

  final _menuBackground = ValueNotifier<ui.Image?>(null);
  int _menuEpoch = 0;
  bool _menuPrimed = false;

  void _primePopupAfterPaint() {
    if (_menuPrimed || _menuEpoch != 0 || _state['directViewport'] != true ||
        _state['active'] == null || _state['loading'] == true) return;
    _menuPrimed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || _menuEpoch != 0) return;
      unawaited(SchedulerBinding.instance.scheduleTask<void>(() async {
        if (_disposed || _menuEpoch != 0 || _state['directViewport'] != true) return;
        // Exercise the same surface copy and texture upload as the first popup.
        const sample = Rect.fromLTWH(0, 0, 24, 24);
        final image = await readBrowserPopupBackdrop(_channel, sample, crop: true);
        if (image == null) return;
        try {
          if (_disposed || _menuEpoch != 0) return;
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          final sigma = _themeDark == true ? 20.0 : 10.0;
          canvas.clipRRect(RRect.fromRectAndRadius(sample, const Radius.circular(10)));
          canvas.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
              sample, Paint()..imageFilter = ui.ImageFilter.blur(
                sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp));
          final picture = recorder.endRecording();
          try {
            (await picture.toImage(24, 24)).dispose();
          } finally {
            picture.dispose();
          }
        } finally {
          image.dispose();
        }
      }, Priority.idle, debugLabel: 'Browser popup surface'));
    });
  }
  Rect? _captureRect;

  void _replaceMenuBackground(ui.Image? image) {
    final previous = _menuBackground.value;
    _menuBackground.value = image;
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  Future<void> _readMenuBackground(int epoch, Object? tab, Rect bounds) async {
    final box = _pageArea.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final local = Rect.fromPoints(box.globalToLocal(bounds.topLeft), box.globalToLocal(bounds.bottomRight));
    final region = local.inflate(_themeDark == true ? 60 : 32).intersect(Offset.zero & box.size);
    if (region.isEmpty) return;
    final crop = Rect.fromLTRB(region.left.floorToDouble(), region.top.floorToDouble(),
        region.right.ceilToDouble(), region.bottom.ceilToDouble());
    var image = await readBrowserPopupBackdrop(_channel, crop, crop: true);
    if (image == null && !_disposed && epoch == _menuEpoch && tab == _state['active']) {
      await WidgetsBinding.instance.endOfFrame;
      if (_disposed || epoch != _menuEpoch || tab != _state['active']) return;
      image = await readBrowserPopupBackdrop(_channel, crop, crop: true);
    }
    if (_disposed || epoch != _menuEpoch || tab != _state['active']) {
      image?.dispose();
      return;
    }
    if (image == null) return;
    _captureRect = crop;
    _replaceMenuBackground(image);
  }

  Future<void> _updateMenuBounds(Rect? bounds, {bool capture = true, bool historyPreview = false, bool extensionList = false}) async {
    if (_disposed || (widget.composited && _state['directViewport'] != true)) {
      return;
    }
    if (_state['directViewport'] == true) {
      final epoch = ++_menuEpoch;
      if (bounds == null) {
        await _channel.invokeMethod<void>('popup', null);
        // Let the restored native viewport cover the last backdrop before releasing it.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_disposed && epoch == _menuEpoch) _replaceMenuBackground(null);
        });
        WidgetsBinding.instance.scheduleFrame();
        return;
      } else if (capture) {
        final background = historyPreview
            ? Rect.fromLTRB(bounds.left - 300, bounds.top, bounds.right, bounds.bottom + 144)
            : extensionList
                ? Rect.fromLTRB(bounds.left, bounds.top, bounds.right, bounds.bottom + 300)
                : bounds;
        // A late capture may still populate this popup, but must never hold
        // its input or overwrite the backdrop of a newer tab or menu.
        await _readMenuBackground(epoch, _state['active'], background)
            .timeout(const Duration(milliseconds: 40), onTimeout: () {});
        if (_disposed || epoch != _menuEpoch) return;
        _pageMenu.prepareCapturedMenu(bounds);
        await WidgetsBinding.instance.endOfFrame;
        if (_disposed || epoch != _menuEpoch) return;
      }
    }
    await _channel.invokeMethod<void>(
      'popup',
      bounds == null
          ? null
          : {
              'left': bounds.left,
              'top': bounds.top,
              'right': bounds.right,
              'bottom': bounds.bottom,
              'capture': capture,
            },
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _releaseAccount();
    _identity.dispose();
    _channel.setMethodCallHandler(null);
    _menuBackground.value?.dispose();
    _menuBackground.dispose();
    _pageFrame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _reportDetachedDragBounds();
    final hostGlass = EcjtuGlass.of(context);
    final docked =
        !widget.standalone && (widget.composited || _state['docked'] == true);
    final dark = switch (_state['colorScheme']) {
      1 => false,
      2 => true,
      0 => MediaQuery.platformBrightnessOf(context) == Brightness.dark,
      _ => widget.composited && docked ? hostGlass.dark :
          _state['dark'] as bool? ?? MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };
    final colorStyle = widget.composited && docked
        ? hostGlass.style
        : DesktopColorStyleDetails.fromStorage(_state['colorStyle'] as String?);
    if (docked || _accountStyle != null || _state['colorStyle'] != null) {
      _publishSchoolAccent(docked ? hostGlass.style : _accountStyle ?? colorStyle);
    }
    _primePopupAfterPaint();
    final font = _windowFont.value?.family ?? 'SourceHanSansCN';
    if (_theme == null || _themeDark != dark || _themeFont != font) {
      _themeDark = dark;
      _themeFont = font;
      _theme = dark
          ? EcjtuTheme.darkFor(fontFamily: font)
          : EcjtuTheme.lightFor(fontFamily: font);
      _desktopTheme = null;
    }
    if (_desktopTheme == null || _desktopColorStyle != colorStyle) {
      _desktopColorStyle = colorStyle;
      _desktopTheme = EcjtuDesktopTheme.apply(_theme!, style: colorStyle);
    }
    final theme = _desktopTheme!;
    final glass = EcjtuGlass.forBrightness(theme.brightness, colorStyle);
    if (widget.composited && docked && (_state['tabs'] as List?)?.isNotEmpty != true) {
      return ColoredBox(color: theme.scaffoldBackgroundColor);
    }
    final tabs = <WebPaneTabInfo>[];
    final visibleIds = <int>{};
    for (final value in (_state['tabs'] as List? ?? const [])) {
      final id = value['id'] as int;
      final privateStart = WebPageRequest.isPrivateStart(value['url'] as String,
          incognito: _state['incognito'] == true);
      final icon = privateStart ? null : value['icon'] as Uint8List?;
      if (privateStart) _tabFavicons.remove(id);
      final title = value['title'] as String;
      final url = value['url'] as String;
      final host = Uri.tryParse(url)?.host ?? '';
      visibleIds.add(id);
      if (icon == null &&
          (id != _state['active'] ||
              _state['loading'] != true ||
              (_state['error'] as String? ?? '').isNotEmpty)) {
        _tabFavicons.remove(id);
      } else if (icon != null && !listEquals(_tabFavicons[id], icon)) {
        _tabFavicons[id] = icon;
      }
      tabs.add(
        WebPaneTabInfo(
          id: id,
          privateStart: privateStart,
          title: privateStart ? '无痕浏览' : title.isNotEmpty
              ? title
              : (host.isEmpty ||
                        WebPageRequest.isBrowserStart(url) ||
                        WebPageRequest.isNativeNewTab(url)
                    ? '新标签页'
                    : host),
          initialUrl: url,
          favicon: _tabFavicons[id],
          loading: value['loading'] == true,
        ),
      );
    }
    _tabFavicons.removeWhere((id, _) => !visibleIds.contains(id));
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      scrollBehavior: const EcjtuScrollBehavior(),
      theme: theme,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) {
        if (widget.composited) return child!;
        final size = Size(
          (_state['viewportWidth'] as num?)?.toDouble() ??
              MediaQuery.sizeOf(context).width,
          (_state['viewportHeight'] as num?)?.toDouble() ??
              MediaQuery.sizeOf(context).height,
        );
        return Align(
          alignment: Alignment.topLeft,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: size.width,
            maxWidth: size.width,
            minHeight: size.height,
            maxHeight: size.height,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(size: size),
              child: child!,
            ),
          ),
        );
      },
      home: LayoutBuilder(
        builder: (context, constraints) {
          const height = BrowserChrome.windowsHeight;
          const titleHeight = EcjtuDesktopMetrics.titleBarHeight;
          if (_reportedDocked != docked) {
            _reportedDocked = docked;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _reportedDocked == docked) {
                unawaited(_channel.invokeMethod<void>('dockedFrame', docked));
              }
            });
          }
          const viewHeight = height;
          if (_height != viewHeight) {
            _height = viewHeight;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                unawaited(_channel.invokeMethod<void>('height', viewHeight));
                if (widget.composited && widget.standalone) {
                  const origin = BrowserChrome.standaloneTabOrigin;
                  unawaited(
                    _channel.invokeMethod<void>('standaloneTabOrigin', [
                      origin.dx,
                      origin.dy,
                    ]),
                  );
                }
              }
            });
          }
          final captionWidth = constraints.maxWidth < 440 ? 34.0 : 43.0;
          final captionControls = <Widget>[
            if (!docked)
              EcjtuWindowCaptionButton(
                height: titleHeight,
                width: captionWidth,
                glyphTopInset: docked ? 0 : 8,
                color: glass.chromeText,
                glyph: WindowCaptionGlyph.pin,
                pressed: _state['topmost'] == true,
                onPressed: () => _action('toggleTopmost'),
              ),
            EcjtuWindowCaptionButton(
              height: titleHeight,
              width: captionWidth,
              glyphTopInset: docked ? 0 : 8,
              color: glass.chromeText,
              glyph: WindowCaptionGlyph.minimize,
              centerMinimizeGlyph: true,
              onPressed: () => _action('minimize'),
            ),
            EcjtuWindowCaptionButton(
              height: titleHeight,
              width: captionWidth,
              glyphTopInset: docked ? 0 : 8,
              color: glass.chromeText,
              glyph: _state['maximized'] == true
                  ? WindowCaptionGlyph.restore
                  : WindowCaptionGlyph.maximize,
              onPressed: () => _action('maximize'),
            ),
            EcjtuWindowCaptionButton(
              height: titleHeight,
              width: captionWidth,
              glyphTopInset: docked ? 0 : 8,
              color: glass.chromeText,
              glyph: WindowCaptionGlyph.close,
              closeButton: true,
              onPressed: () => _action('closeWindow'),
            ),
          ];
          return CallbackShortcuts(
            bindings: {
              if (_state['textureFullscreen'] == true)
                const SingleActivator(LogicalKeyboardKey.escape): () =>
                    _action('exitFullscreen'),
              if (_state['directViewport'] == true ||
                  _state['cefBrowser'] == true) ...{
                const SingleActivator(
                  LogicalKeyboardKey.keyN,
                  control: true,
                ): () =>
                    _action('newEmptyWindow'),
                if (_state['canNewIncognitoWindow'] == true)
                  const SingleActivator(
                    LogicalKeyboardKey.keyN,
                    control: true,
                    shift: true,
                  ): () =>
                      _action('newIncognitoWindow'),
                const SingleActivator(
                  LogicalKeyboardKey.keyP,
                  control: true,
                ): () =>
                    _action('print'),
                const SingleActivator(
                  LogicalKeyboardKey.equal,
                  control: true,
                ): () =>
                    _action('zoomIn'),
                const SingleActivator(
                  LogicalKeyboardKey.equal,
                  control: true,
                  shift: true,
                ): () =>
                    _action('zoomIn'),
                const SingleActivator(
                  LogicalKeyboardKey.minus,
                  control: true,
                ): () =>
                    _action('zoomOut'),
                const SingleActivator(
                  LogicalKeyboardKey.digit0,
                  control: true,
                ): () =>
                    _action('resetZoom'),
              },
              const SingleActivator(LogicalKeyboardKey.f11): () =>
                  _action('fullscreen'),
              const SingleActivator(LogicalKeyboardKey.f12): () =>
                  _action('inspect'),
              const SingleActivator(
                LogicalKeyboardKey.keyI,
                control: true,
                shift: true,
              ): () =>
                  _action('inspect'),
            },
            child: Material(
              color: docked
                  ? glass.backdrop.first
                  : theme.brightness == Brightness.dark
                  ? const Color(0xFF202226)
                  : Colors.white,
              child: Column(
                children: [
                  if (_state['textureFullscreen'] != true)
                    Padding(
                      padding: EdgeInsets.only(
                        left:
                            docked &&
                                !widget.composited &&
                                _state['dockInsetsInHost'] != true
                            ? (_state['cefBrowser'] == true ? 5 : 4)
                            : 0,
                        right:
                            docked &&
                                !widget.composited &&
                                _state['dockInsetsInHost'] != true
                            ? (_state['cefBrowser'] == true ? 4 : 8)
                            : 0,
                      ),
                      child: ClipRRect(
                        borderRadius: docked && !widget.composited
                            ? const BorderRadius.vertical(
                                top: Radius.circular(12),
                              )
                            : BorderRadius.zero,
                        child: MediaQuery(
                          data: MediaQuery.of(context).copyWith(
                            textScaler: TextScaler.linear(
                              (_state['textScale'] as num?)?.toDouble() ?? 1,
                            ),
                          ),
                          child: BrowserChrome(
                            sizingWindow:
                                widget.sizingWindow ||
                                _state['sizingWindow'] == true,
                            edgeToEdgeControls: !docked,
                            tabTopInset: docked
                                ? 3
                                : BrowserChrome.standaloneTabTopInset,
                            tabs: tabs,
                            activeTabId: _state['active'] as int?,
                            url: _state['url'] as String? ?? '',
                            nativeBrowser: _state['cefBrowser'] != true,
                            onSiteInformation: _state.containsKey('siteSecure')
                                ? _showSiteInformation
                                : null,
                            siteInformationIcon: _state['siteDangerous'] != true &&
                                (_state['siteSecure'] == true ||
                                 WebPageRequest.isCampusOrLoopbackHttp(_state['url'] as String?))
                                ? Icons.tune_rounded
                                : Icons.warning_amber_rounded,
                            autofocusAddress:
                                !docked && _state['autofocusAddress'] != false,
                            addressFocusRevision:
                                _state['addressFocusRevision'] as int? ?? 0,
                            loading: _state['loading'] == true,
                            canGoBack: _state['back'] == true,
                            canGoForward: _state['forward'] == true,
                            onBack: () => _action('back'),
                            onForward: () => _action('forward'),
                            onReload: () => _action('reload'),
                            onStop: () => _action('stop'),
                            zoomPercent: _state['zoomPercent'] as int? ?? 100,
                            zoomRevision: _state['zoomRevision'] as int? ?? 0,
                            onResetZoom: () => _action('resetZoom'),
                            onZoomIn: () => _action('zoomIn'),
                            onZoomOut: () => _action('zoomOut'),
                            extensionActions: [
                              if (_state['downloadLabel'] case final String label
                                  when label.isNotEmpty && _state['extensionAuth'] != true)
                                TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(0, 30),
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () => _action('downloads'),
                                  child: Text(label, maxLines: 1),
                                ),
                              ..._extensionControls(glass.chromeText),
                            ],
                            onTabSelected: (id) => _action('selectTab', id),
                            onTabClosed: (id) => _action('closeTab', id),
                            onOpenHistory: () => _action('history'),
                            onNewTab: _state['extensionAuth'] == true
                                ? null
                                : () => _action('newTab'),
                            onNavigate: _state['extensionAuth'] == true
                                ? null
                                : (url) => unawaited(
                                    _channel.invokeMethod<void>('action', {
                                      'name': 'navigateAddress',
                                      'tab': _state['active'],
                                      'url': url.toString(),
                                    }),
                                  ),
                            onTabReordered: _reorder,
                            onTabContextMenu:
                                (_state['cefBrowser'] == true ||
                                        _state['supportsExtensions'] == true) &&
                                    _state['extensionAuth'] != true
                                ? (tab, point) =>
                                      unawaited(_showTabContextMenu(tab, point))
                                : null,
                            tabMenuController: _tabMenu,
                            onTabMenuBoundsChanged: _updateMenuBounds,
                            onAddressSuggestionsBounds: (bounds) =>
                                _updateMenuBounds(bounds, capture: false),
                            readTabMenuBackdrop: _pageMenu.readBackdrop,
                            liveTabMenuBackdrop: widget.composited
                                ? _hasLiveMenuBackdrop
                                : null,
                            pageMenuController: _pageMenu,
                            toolbarMenuChannel: widget.composited
                                ? null
                                : _channel,
                            addressChannel: _channel,
                            height: height,
                            onWindowDrag: () => _action('dragWindow'),
                            onWindowMaximize: () => _action('maximize'),
                            windowControls: docked ? const [] : captionControls,
                            tabRowKey: _tabRowKey,
                            menuBuilder: (context, ink) =>
                                _state['extensionAuth'] == true
                                ? const SizedBox.shrink()
                                : BrowserActionMenu(
                                    controller: _appMenu,
                                    pageMenuController: _pageMenu,
                                    toolbarMenuChannel:
                                        widget.composited ||
                                            _state['cefBrowser'] == true
                                        ? _channel
                                        : null,
                                    flutterToolbar: widget.composited,
                                    liveMenuBackdrop: _hasLiveMenuBackdrop,
                                    extensionManagement:
                                        _state['cefBrowser'] == true ||
                                        _state['supportsExtensions'] == true,
                                    canNewIncognitoWindow:
                                        _state['canNewIncognitoWindow'] == true,
                                    openRecentHistory: (url) => unawaited(
                                      _channel.invokeMethod<void>('action', {
                                        'name': 'openHistoryVisit',
                                        'tab': _state['active'],
                                        'url': url.toString(),
                                      }),
                                    ),
                                    detached: !docked,
                                    transferAvailable:
                                        _state['dockAvailable'] == true,
                                    onOpen: () => _action('menuOpened'),
                                    hasPage:
                                        (_state['url'] as String? ?? '')
                                            .startsWith(RegExp(r'https?://')) &&
                                        !WebPageRequest.isBrowserStart(
                                          _state['url'] as String?,
                                        ) &&
                                        WebPageRequest.browserLibraryTitle(
                                              _state['url'] as String?,
                                            ) ==
                                            null,
                                    color: ink,
                                    onOverlayBoundsChanged: (rect) => _updateMenuBounds(rect, historyPreview: true),
                                    onSelected: (action) {
                                      if (widget.composited) {
                                        final url = _state['url'] as String?;
                                        if (action ==
                                                BrowserMenuAction.copyLink &&
                                            url != null) {
                                          unawaited(
                                            Clipboard.setData(
                                              ClipboardData(
                                                text: WebPageRequest.browserDisplayAddress(url),
                                              ),
                                            ),
                                          );
                                          return;
                                        }
                                        if (action ==
                                                BrowserMenuAction
                                                    .openExternal &&
                                            url != null) {
                                          unawaited(
                                            launchUrl(
                                              Uri.parse(url),
                                              mode: LaunchMode
                                                  .externalApplication,
                                            ),
                                          );
                                          return;
                                        }
                                      }
                                      _action(action.name);
                                    },
                                  ),
                            tabWrapper: !docked && tabs.length == 1
                                ? (tab, visual) => GestureDetector(
                                    key: tab.id == _state['detachedDragTab']
                                        ? _detachedDragTabKey
                                        : null,
                                    onPanStart: (_) =>
                                        _action('dragTabStrip', tab.id),
                                    onDoubleTap: () => _action('maximize'),
                                    child: visual,
                                  )
                                : (tab, visual) => Listener(
                                    onPointerDown: (event) {
                                      _dragSent = false;
                                      _dragGrip = event.localPosition;
                                    },
                                    child: Draggable<int>(
                                      data: tab.id,
                                      allowedButtonsFilter: (buttons) =>
                                          buttons == kPrimaryMouseButton,
                                      dragAnchorStrategy:
                                          childDragAnchorStrategy,
                                      onDragUpdate: (details) {
                                        if (_dragSent) return;
                                        final box =
                                            _tabRowKey.currentContext
                                                    ?.findRenderObject()
                                                as RenderBox?;
                                        if (box == null ||
                                            !tabHasLeftTitleRow(
                                              details.globalPosition,
                                              box.localToGlobal(Offset.zero) &
                                                  box.size,
                                            )) {
                                          return;
                                        }
                                        _dragSent = true;
                                        _action('dragTab', tab.id, _dragGrip);
                                      },
                                      maxSimultaneousDrags: 1,
                                      feedback: const SizedBox.shrink(),
                                      child: visual,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(
                          color: theme.brightness == Brightness.dark
                              ? const Color(0xFF202226)
                              : Colors.white,
                          child: switch (_state['error']) {
                            _ when _state['directViewport'] == true =>
                              SizedBox.expand(
                                key: _pageArea,
                                child: ValueListenableBuilder<ui.Image?>(
                                  valueListenable: _menuBackground,
                                  builder: (_, image, _) => Stack(
                                    children: [
                                      if (image != null && _captureRect != null)
                                        Positioned.fromRect(
                                          rect: _captureRect!,
                                          child: RawImage(image: image, fit: BoxFit.fill),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            final String error when error.isNotEmpty =>
                              _BrowserFailurePage(
                                key: ValueKey((
                                  _state['active'],
                                  _state['url'],
                                  error,
                                )),
                                address: WebPageRequest.browserDisplayAddress(
                                  _state['url'] as String? ?? '',
                                ),
                                error: error,
                                retryLabel:
                                    _state['learningAuthorizationError'] == true
                                    ? '重新连接学习通'
                                    : '重试',
                                onLeave: () => _action('leaveError'),
                                onRetry: () => _action('reload'),
                                onContinue:
                                    _state['canContinueCertificate'] == true
                                    ? () => _action('continueCertificate')
                                    : null,
                              ),
                            _ => ValueListenableBuilder<(int?, List?)>(
                              valueListenable: _pageFrame,
                              builder: (context, frame, _) {
                                final (id, pixels) = frame;
                                final pageChannel =
                                    widget.composited &&
                                        (id != null ||
                                            _state['pageInputReady'] == true)
                                    ? _channel
                                    : null;
                                if (id == null && pageChannel == null) {
                                  return const SizedBox.expand();
                                }
                                final size = _state['pageTextureSize'] as List?;
                                final page = _BrowserPageTexture(
                                  key: _pageArea,
                                  id: id,
                                  popup: _state['pagePopup'] as Map?,
                                  inspectedContent:
                                      _state['inspectedContent'] as List?,
                                  panCursor: _state['panCursor'] as int? ?? -1,
                                  channel: pageChannel,
                                  presentationChannel: _channel,
                                  size: size,
                                  framePixels: pixels,
                                );
                                return size != null && size.length > 2
                                    ? Padding(
                                        padding: EdgeInsets.only(
                                          left: (size[2] as num).toDouble(),
                                        ),
                                        child: page,
                                      )
                                    : page;
                              },
                            ),
                          },
                        ),
                        if (_state['textureFullscreen'] == true &&
                            _state['engineFullscreenHint'] != true)
                          const _BrowserFullscreenHint(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ExtensionsToolbar extends StatefulWidget {
  const _ExtensionsToolbar({
    required this.controller,
    required this.rows,
    required this.color,
    required this.menuWidth,
    required this.onBounds,
    required this.liveMenuBackdrop,
    required this.toolbarMenuChannel,
    required this.onOpen,
    required this.onAction,
    required this.pageMenu,
  });

  final BrowserToolbarFlyoutController controller;
  final List<Map> rows;
  final Color color;
  final double menuWidth;
  final Future<void> Function(Rect?) onBounds;
  final bool Function() liveMenuBackdrop;
  final MethodChannel? toolbarMenuChannel;
  final VoidCallback onOpen;
  final void Function(String, String?, Rect?) onAction;
  final BrowserPageMenuController pageMenu;

  @override
  State<_ExtensionsToolbar> createState() => _ExtensionsToolbarState();
}

class _ExtensionsToolbarState extends State<_ExtensionsToolbar> {
  final _trigger = GlobalKey();
  final _buttons = <String, GlobalKey>{};
  final _icons = <String, Uint8List>{};

  Rect? _actionBounds(String? id) =>
      _bounds(_buttons[id]?.currentContext) ?? _bounds(_trigger.currentContext);
  late final _menuRows = ValueNotifier(widget.rows);

  Widget _icon(Map row, double size) {
    final id = row['id'] as String;
    final bytes = row['icon'];
    if (bytes is Uint8List &&
        bytes.isNotEmpty &&
        !listEquals(_icons[id], bytes)) {
      _icons[id] = bytes;
    }
    final icon = _icons[id];
    final fallback = Icon(
      Icons.extension_outlined,
      size: size,
      color: widget.color,
    );
    return icon is Uint8List
        ? Image.memory(
            icon,
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => fallback,
          )
        : fallback;
  }

  Rect? _bounds(BuildContext? context) {
    final box = context?.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }

  @override
  void didUpdateWidget(covariant _ExtensionsToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.rows;
    final after = widget.rows;
    final changed =
        before.length != after.length ||
        after.indexed.any((entry) {
          final (index, row) = entry;
          final previous = before[index];
          return previous['id'] != row['id'] ||
              previous['name'] != row['name'] ||
              previous['pinned'] != row['pinned'] ||
              previous['hasOptions'] != row['hasOptions'] ||
              !listEquals(
                previous['icon'] as Uint8List?,
                row['icon'] as Uint8List?,
              );
        });
    if (changed) {
      final ids = after.map((row) => row['id']).toSet();
      _icons.removeWhere((id, _) => !ids.contains(id));
    }
    if (changed || oldWidget.color != widget.color) {
      // The flyout lives in a separate overlay outside this build subtree.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _menuRows.value = widget.rows;
      });
    }
  }

  void _select(String action, String? id, [Rect? anchor]) {
    unawaited(
      BrowserToolbarFlyout.select(() {
        if (!mounted) return;
        widget.onAction(
          action,
          id,
          action == 'extensionAction' ? _actionBounds(id) : anchor,
        );
      }),
    );
  }

  Future<void> _showOptions(Map row, Rect? anchor) async {
    if (anchor == null) return;
    final id = row['id'] as String;
    await BrowserToolbarFlyout.select(() {});
    if (!mounted) return;
    final pinned = row['pinned'] == true;
    final pinLabel = pinned ? '取消固定' : '固定到工具栏';
    const details = '管理扩展程序';
    await widget.pageMenu.showContextMenu(
      anchor.bottomRight,
      [
        ContextMenuButtonItem(
          label: details,
          onPressed: () => widget.onAction('extensions', id, null),
        ),
        ContextMenuButtonItem(
          label: pinLabel,
          onPressed: () => widget.onAction('pinExtension', id, null),
        ),
      ],
      icons: {
        pinLabel: pinned ? Icons.push_pin : Icons.push_pin_outlined,
        details: Icons.info_outline,
      },
    );
  }

  Widget _optionsButton(Map row) {
    final id = row['id'] as String;
    if (widget.toolbarMenuChannel != null) {
      return Builder(
        builder: (context) => IconButton(
          tooltip: '扩展程序选项',
          onPressed: () => unawaited(_showOptions(row, _bounds(context))),
          icon: const Icon(Icons.more_vert, size: 18),
        ),
      );
    }
    return Builder(
      builder: (context) => IconButton(
        tooltip: '扩展程序选项',
        onPressed: () => widget.onAction('extensionContextMenu', id, _bounds(context)),
        icon: const Icon(Icons.more_vert, size: 18),
      ),
    );
  }

  final _nativeActions = <int, (String, String?)>{};

  List<Map<String, Object?>?> _nativeEntries() {
    _nativeActions.clear();
    int action(String name, String? id) {
      final index = _nativeActions.length;
      _nativeActions[index] = (name, id);
      return index;
    }

    return [
      for (final row in _menuRows.value)
        {
          'id': action('extensionAction', row['id'] as String),
          'label': row['name'],
          'extensionId': row['id'],
          'enabled': true,
          'controls': [
            {
              'id': action('pinExtension', row['id'] as String),
              'label': row['pinned'] == true ? '取消固定' : '固定到工具栏',
              'kind': 'pin',
              'pressed': row['pinned'] == true,
            },
            {
              'label': '扩展程序选项',
              'kind': 'options',
              'children': [
                {
                  'id': action('extensions', row['id'] as String),
                  'label': '管理扩展程序',
                  'enabled': true,
                },
                {
                  'id': action('pinExtension', row['id'] as String),
                  'label': row['pinned'] == true ? '取消固定' : '固定到工具栏',
                  'enabled': true,
                },
              ],
            },
          ],
        },
      if (_menuRows.value.isNotEmpty) null,
      {'id': action('extensions', null), 'label': '管理扩展程序', 'enabled': true},
    ];
  }

  void _onNativeSelection(int index, Rect anchor) {
    if (_nativeActions[index] case (final action, final id)) {
      widget.onAction(action, id, action == 'extensionAction' ? anchor : null);
    }
  }

  Widget _menu(BuildContext context) => ValueListenableBuilder<List<Map>>(
    valueListenable: _menuRows,
    builder: (context, rows, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Text(
            '扩展程序',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        for (final row in rows)
          BrowserMenuRow(
            leading: _icon(row, 20),
            text: Text(
              row['name'] as String,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onPressed: () => _select('extensionAction', row['id'] as String),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: row['pinned'] == true ? '取消固定' : '固定到工具栏',
                  onPressed: () => widget.onAction(
                    'pinExtension',
                    row['id'] as String,
                    null,
                  ),
                  color: row['pinned'] == true
                      ? Theme.of(context).colorScheme.primary
                      : null,
                  icon: Icon(
                    row['pinned'] == true
                        ? Icons.push_pin
                        : Icons.push_pin_outlined,
                    size: 17,
                  ),
                ),
                _optionsButton(row),
              ],
            ),
          ),
        const fluent.MenuFlyoutSeparator().build(context),
        BrowserMenuRow(
          leading: const Icon(Icons.settings_outlined, size: 18),
          text: const Text('管理扩展程序'),
          onPressed: () => _select('extensions', null),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _menuRows.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final pinned = rows.where((row) => row['pinned'] == true).take(5).toList();
    _buttons.removeWhere((id, _) => !pinned.any((row) => row['id'] == id));
    final style = IconButton.styleFrom(
      minimumSize: const Size(32, 32),
      maximumSize: const Size(32, 32),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in pinned)
          Builder(
            key: _buttons.putIfAbsent(row['id'] as String, () => GlobalKey()),
            builder: (context) {
              void activate() {
                dismissBrowserMenu();
                widget.onAction(
                  'extensionAction',
                  row['id'] as String,
                  _bounds(context),
                );
              }

              return BrowserMenuTrigger(
                activate: activate,
                child: GestureDetector(
                  onSecondaryTapUp: (_) {
                    final anchor = _bounds(context);
                    if (widget.toolbarMenuChannel == null) {
                      _select(
                        'extensionContextMenu',
                        row['id'] as String,
                        anchor,
                      );
                    } else {
                      unawaited(_showOptions(row, anchor));
                    }
                  },
                  child: IconButton(
                    tooltip: row['name'] as String,
                    onPressed: activate,
                    style: style,
                    icon: _icon(row, 16),
                  ),
                ),
              );
            },
          ),
        BrowserToolbarFlyout(
          key: _trigger,
          controller: widget.controller,
          icon: Icons.extension_outlined,
          triggerIcon: Transform.translate(
            offset: const Offset(0, -.5),
            child: Icon(Icons.extension_outlined, size: 18, color: widget.color),
          ),
          tooltip: '扩展程序',
          color: widget.color,
          width: widget.menuWidth,
          builder: _menu,
          onBounds: widget.onBounds,
          liveMenuBackdrop: widget.liveMenuBackdrop,
          toolbarMenuChannel: widget.toolbarMenuChannel,
          nativeMenuEntries: widget.toolbarMenuChannel == null
              ? null
              : _nativeEntries,
          onNativeMenuSelected: _onNativeSelection,
          onOpen: widget.onOpen,
        ),
      ],
    );
  }
}

class _BrowserFullscreenHint extends StatefulWidget {
  const _BrowserFullscreenHint();

  @override
  State<_BrowserFullscreenHint> createState() => _BrowserFullscreenHintState();
}

class _BrowserFullscreenHintState extends State<_BrowserFullscreenHint> {
  late final Timer _timer;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Align(
      alignment: Alignment.topCenter,
      child: AnimatedOpacity(
        opacity: _visible ? 1 : 0,
        duration: const Duration(milliseconds: 350),
        child: const Padding(
          padding: EdgeInsets.only(top: 45),
          child: Material(
            color: Color(0xF2202124),
            elevation: 8,
            borderRadius: BorderRadius.all(Radius.circular(24)),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('要退出全屏模式，请按', style: TextStyle(color: Colors.white)),
                  SizedBox(width: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.fromBorderSide(
                        BorderSide(color: Color(0xFF9AA0A6)),
                      ),
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text('Esc', style: TextStyle(color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _BrowserPageTexture extends StatefulWidget {
  const _BrowserPageTexture({
    super.key,
    required this.id,
    required this.popup,
    required this.inspectedContent,
    required this.panCursor,
    required this.channel,
    required this.presentationChannel,
    required this.size,
    required this.framePixels,
  });

  final int? id;
  final Map? popup;
  final List? inspectedContent;
  final int panCursor;
  final MethodChannel? channel;
  final MethodChannel? presentationChannel;
  final List? size;
  final List? framePixels;

  @override
  State<_BrowserPageTexture> createState() => _BrowserPageTextureState();
}

class _BrowserPageTextureState extends State<_BrowserPageTexture> {
  final _focus = FocusNode();
  int _buttons = 0;
  int? _reportedFrame;

  void _pointer(String phase, PointerEvent event) {
    final channel = widget.channel;
    if (channel == null) return;
    final changed = _buttons ^ event.buttons;
    _buttons = event.buttons;
    unawaited(
      channel.invokeMethod<void>('action', {
        'name': 'pagePointer',
        'phase': phase,
        'x': event.localPosition.dx,
        'y': event.localPosition.dy,
        'buttons': event.buttons,
        'changed': changed,
        if (event case PointerScrollEvent(:final scrollDelta)) ...{
          'dx': -scrollDelta.dx,
          'dy': -scrollDelta.dy,
        },
      }),
    );
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frame = widget.framePixels;
    final frameId = widget.id;
    final channel = widget.channel;
    final presentation = widget.presentationChannel;
    if (frameId != null &&
        frame != null &&
        presentation != null &&
        _reportedFrame != frameId) {
      _reportedFrame = frameId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _reportedFrame == frameId) {
          unawaited(
            presentation.invokeMethod<void>('pageFramePresented', frameId),
          );
        }
      });
    }
    final popup = widget.popup;
    final inspected = widget.inspectedContent;
    final texture = _BrowserPixelAlignment(
      devicePixelRatio: View.of(context).devicePixelRatio,
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (frameId != null)
              Texture(
                textureId: frameId,
                filterQuality: frame == null
                    ? FilterQuality.low
                    : FilterQuality.none,
              ),
            if (popup != null && inspected == null)
              Positioned(
                left: (popup['x'] as num).toDouble(),
                top: (popup['y'] as num).toDouble(),
                width: (popup['width'] as num).toDouble(),
                height: (popup['height'] as num).toDouble(),
                child: Texture(textureId: popup['texture'] as int),
              ),
          ],
        ),
      ),
    );
    final size = widget.size;
    final page = inspected != null
        ? ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (popup != null) Texture(textureId: popup['texture'] as int),
                Positioned(
                  left: (inspected[0] as num).toDouble(),
                  top: (inspected[1] as num).toDouble(),
                  width: (inspected[2] as num).toDouble(),
                  height: (inspected[3] as num).toDouble(),
                  child: ColoredBox(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: texture,
                  ),
                ),
              ],
            ),
          )
        : frame != null
        ? ClipRect(child: texture)
        : size == null
        ? texture
        : Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: (size[0] as num).toDouble(),
              height: (size[1] as num).toDouble(),
              child: texture,
            ),
          );
    final displayedPage = frame != null && size != null
        ? Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: (size[0] as num).toDouble(),
              height: (size[1] as num).toDouble(),
              child: page,
            ),
          )
        : page;
    if (channel == null) return displayedPage;
    return Focus(
      focusNode: _focus,
      onFocusChange: (focused) =>
          unawaited(channel.invokeMethod<void>('pageFocus', focused)),
      child: MouseRegion(
        cursor: switch (widget.panCursor) {
          0 => SystemMouseCursors.move,
          1 || 8 => SystemMouseCursors.resizeLeftRight,
          2 || 5 => SystemMouseCursors.resizeUpDown,
          3 || 7 => SystemMouseCursors.resizeUpRightDownLeft,
          4 || 6 => SystemMouseCursors.resizeUpLeftDownRight,
          _ => MouseCursor.defer,
        },
        onExit: (event) => _pointer('leave', event),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            _focus.requestFocus();
            _pointer('down', event);
          },
          onPointerUp: (event) => _pointer('up', event),
          onPointerCancel: (event) => _pointer('leave', event),
          onPointerHover: (event) => _pointer('move', event),
          onPointerMove: (event) => _pointer('move', event),
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) _pointer('scroll', event);
          },
          child: displayedPage,
        ),
      ),
    );
  }
}

class _BrowserPixelAlignment extends SingleChildRenderObjectWidget {
  const _BrowserPixelAlignment({
    required this.devicePixelRatio,
    required super.child,
  });

  final double devicePixelRatio;

  @override
  _BrowserPixelRenderBox createRenderObject(BuildContext context) =>
      _BrowserPixelRenderBox(devicePixelRatio);

  @override
  void updateRenderObject(
    BuildContext context,
    _BrowserPixelRenderBox renderObject,
  ) {
    if (renderObject.devicePixelRatio == devicePixelRatio) return;
    renderObject
      ..devicePixelRatio = devicePixelRatio
      ..markNeedsPaint();
  }
}

class _BrowserPixelRenderBox extends RenderProxyBox {
  _BrowserPixelRenderBox(this.devicePixelRatio);

  double devicePixelRatio;

  @override
  void paint(PaintingContext context, Offset offset) {
    final origin = localToGlobal(Offset.zero);
    if (!origin.isFinite) {
      super.paint(context, offset);
      return;
    }
    final x = (origin.dx * devicePixelRatio).round() / devicePixelRatio;
    final y = (origin.dy * devicePixelRatio).round() / devicePixelRatio;
    super.paint(context, offset + Offset(x - origin.dx, y - origin.dy));
  }
}

class _BrowserFailurePage extends StatefulWidget {
  const _BrowserFailurePage({
    super.key,
    required this.address,
    required this.error,
    required this.retryLabel,
    required this.onLeave,
    required this.onRetry,
    this.onContinue,
  });

  final String address;
  final String error;
  final String retryLabel;
  final VoidCallback onLeave;
  final VoidCallback onRetry;
  final VoidCallback? onContinue;

  @override
  State<_BrowserFailurePage> createState() => _BrowserFailurePageState();
}

class _BrowserFailurePageState extends State<_BrowserFailurePage> {
  bool _advanced = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final host = Uri.tryParse(widget.address)?.host ?? '';
    final site = host.isEmpty ? '此网站' : host;
    final certificate = widget.error.startsWith('ERR_CERT_');
    final (title, description) = switch (widget.error) {
      'ERR_CERT_DATE_INVALID' => ('连接安全性无法验证', '$site 的安全证书已过期或尚未生效。'),
      'ERR_CERT_COMMON_NAME_INVALID' => ('连接安全性无法验证', '安全证书与 $site 的域名不匹配。'),
      'ERR_CERT_AUTHORITY_INVALID' => ('连接安全性无法验证', '无法验证 $site 的证书签发机构。'),
      'ERR_CERT_REVOKED' => ('连接安全性无法验证', '$site 的安全证书已被吊销。'),
      'ERR_NAME_NOT_RESOLVED' => ('找不到网站', '无法解析 $site 的地址。请检查网址后重试。'),
      'ERR_CONNECTION_REFUSED' => ('网站拒绝了连接', '$site 拒绝了连接请求。'),
      'ERR_CONNECTION_TIMED_OUT' ||
      'ERR_TIMED_OUT' => ('连接超时', '$site 响应时间过长。'),
      'ERR_INTERNET_DISCONNECTED' => ('网络未连接', '请检查网络连接后重试。'),
      'ERR_MEDIA_UNSUPPORTED' => ('无法播放此文件', '浏览器无法解码此文件的视频或音频。'),
      _ when certificate => ('连接安全性无法验证', '无法验证 $site 的安全证书。'),
      _ => ('无法打开网页', '连接 $site 时发生错误。'),
    };

    return Align(
      alignment: const Alignment(0, -.36),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                certificate
                    ? Icons.gpp_maybe_outlined
                    : Icons.cloud_off_outlined,
                size: 34,
                color: certificate
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text(description, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 10),
              Text(
                widget.error,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (certificate)
                    OutlinedButton(
                      onPressed: widget.onLeave,
                      child: const Text('返回安全页面'),
                    ),
                  if (!certificate || widget.onContinue == null)
                    OutlinedButton(
                      onPressed: widget.onRetry,
                      child: Text(widget.retryLabel),
                    ),
                  if (widget.onContinue != null)
                    OutlinedButton(
                      onPressed: () => setState(() => _advanced = !_advanced),
                      child: Text(_advanced ? '收起高级选项' : '高级'),
                    ),
                ],
              ),
              if (_advanced && widget.onContinue != null) ...[
                const SizedBox(height: 16),
                Text(
                  '继续访问时，浏览器无法确认网站身份。请勿在此连接中输入密码或付款信息。',
                  style: theme.textTheme.bodyMedium,
                ),
                TextButton(
                  onPressed: widget.onContinue,
                  child: Text('继续访问 $site（不安全）'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
