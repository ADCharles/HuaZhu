import '../../app/business_access.dart';
import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import '../../widgets/ecjtu_swipe_back.dart';
import 'chat_image_download.dart';
import 'notices_content_cache.dart' show ChatImageCache;
import '../../widgets/ecjtu_mobile_insets.dart';
import '../../widgets/ecjtu_desktop_navigation_scope.dart';
import '../../widgets/ecjtu_mobile_shell.dart';
import 'mobile_chat_surface.dart';
import '../../widgets/ecjtu_image_gallery.dart';
import '../../data/demo_accounts.dart';
import '../../data/ai_native_network.dart';
import '../../app/ai_app_messaging.dart' show AiMessagingPageBinding;
import 'package:shared_preferences/shared_preferences.dart';
import 'message_scroll_boundary.dart';
import 'dart:async';
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_glass.dart';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding, Priority;
import 'package:flutter/gestures.dart' show GestureBinding, PointerSignalEvent;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../web/web_view_runtime.dart';
import 'mobile_chat_content.dart';
import 'mobile_chat_document.dart';
import 'mobile_chat_timeline.dart';
import 'mobile_chat_conversation.dart';
import 'mobile_messages_client.dart' show MobileMessagesClient;
import 'mobile_messages_models.dart';
import 'smart_work_widgets.dart';
import 'mobile_message_controls.dart';
import '../../widgets/ecjtu_widgets.dart';
import 'mobile_contact_browser.dart';
import 'mobile_directory_navigation.dart';

typedef MobileChatIdentityLoader =
    Future<({String jid, String password})> Function({bool force});

String mobileChatUserId(String value) {
  final input = value.trim();
  if (RegExp(r'^\d+$').hasMatch(input)) return input;
  return RegExp(
        r'(?:^|_)(\d+)_ecjtu(?:@easemob\.com)?$',
      ).firstMatch(input)?.group(1) ??
      '';
}

String mobileChatJid(String value) {
  final id = mobileChatUserId(value);
  return id.isEmpty ? '' : '${id}_ecjtu';
}

Future<T> runMobileChatMediaRequest<T>(
  String mediaId,
  FutureOr<T> Function(String source) dispatch, {
  int? timestamp,
  String? peer,
}) {
  final args = [mediaId, if (timestamp != null) ...[timestamp, peer]];
  final encoded = args.map(jsonEncode).join(',');
  return AiNativeNetwork.dispatchChat(
    () => dispatch('window.ecjtuChat.media($encoded)'),
  );
}

// The reversed timeline mounts newest rows first. Keep the displayed bytes
// alive until the row leaves the viewport, even if the shared cache evicts it.
class _ChatPicture extends StatefulWidget {
  const _ChatPicture({
    required super.key,
    required this.bytes,
    required this.error,
    required this.online,
    required this.request,
    required this.render,
  });

  final Uint8List? bytes;
  final String? error;
  final bool online;
  final Future<void> Function()? request;
  final Widget Function(Uint8List) render;

  @override
  State<_ChatPicture> createState() => _ChatPictureState();
}

class _ChatPictureState extends State<_ChatPicture> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(_ChatPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.bytes != null || oldWidget.request == null ||
        (widget.online && !oldWidget.online)) {
      _update();
    }
  }

  void _update() {
    _bytes = widget.bytes ?? _bytes;
    if (_bytes != null || widget.request == null || widget.error != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _bytes == null && widget.error == null) {
        unawaited(widget.request?.call());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null) return widget.render(bytes);
    return SmartWorkHeaderAction(
      label: widget.error ?? '正在读取图片',
      onPressed: widget.request,
    );
  }
}

class MobileChatPage extends StatefulWidget {
  const MobileChatPage({
    super.key,
    required this.loadIdentity,
    this.visible = true,
    this.demoMode = false,
    this.demoAccountIndex = 1,
    this.enabled = true,
    this.onUnreadChanged,
    this.onConversationChanged,
    this.conversationProgress,
    this.navigationHeader,
    required this.searchContacts,
    required this.loadDirectory,
    required this.loadContact,
    this.aiBinding,
    this.aiAccountId,
    this.deviceRecovery = true,
    this.onEnableDeviceRecovery,
  });

  final bool visible;
  final bool demoMode;
  final int demoAccountIndex;
  final bool enabled;
  final ValueChanged<int>? onUnreadChanged;
  final ValueChanged<MobileConversationHeader?>? onConversationChanged;
  final ValueNotifier<double>? conversationProgress;
  final Widget? navigationHeader;
  final MobileChatIdentityLoader loadIdentity;
  final Future<List<MobilePortalContact>> Function(String) searchContacts;
  final Future<MobilePortalDirectory> Function(String) loadDirectory;
  final Future<MobilePortalContact> Function(String) loadContact;
  final AiMessagingPageBinding? aiBinding;
  final String? aiAccountId;
  final bool deviceRecovery;
  final VoidCallback? onEnableDeviceRecovery;

  @override
  State<MobileChatPage> createState() => _MobileChatPageState();
}

typedef _ChatLine = MobileChatLine;

class _MobileChatPageState extends State<MobileChatPage>
    with WidgetsBindingObserver {
  late final Future<String> _sdkSource = rootBundle.loadString(
    'assets/chat/Easemob-chat.js',
  );
  late final Future<Uri> _chatPageUrl = _serveChatPage();
  HttpServer? _chatServer;
  InAppWebViewController? _controller;
  HeadlessInAppWebView? _headless;
  Future<void> _transportCleanup = Future<void>.value();
  bool _ready = false;
  bool _connecting = true;
  bool _connected = false;
  bool _sending = false;
  String _connectionPhase = '正在准备聊天';
  Timer? _connectionTimer;
  int _webViewGeneration = 0;
  String? _error;
  String? _peer;
  String? _peerName;
  String? _ownJid;
  MobilePortalContact? _profile;
  final _historyFetchedAt = <String, DateTime>{};
  final _historyRequests = <String, Timer>{};
  final _retiredHistory = <String, bool>{};
  final _unsentAtClear = <String>{};
  bool _acceptConversations = false;
  int _cacheRevision = 0;
  late final StreamSubscription<({String? account, Set<String> jids})> _chatClears;
  bool get _historyLoading =>
      _historyRequests.containsKey(_peer) && _retiredHistory[_peer] != false;

  void _clearHistoryRequests() {
    for (final timer in _historyRequests.values) {
      timer.cancel();
    }
    _historyRequests.clear();
    _retiredHistory.clear();
    _historyFetchedAt.clear();
    _imageClient?.close();
    _imageClient = null;
  }

  final _scroll = ScrollController(keepScrollOffset: false);
  final _recentScroll = ScrollController();
  Timer? _cacheTimer;
  final _drafts = <String, String>{};
  final _directoryNavigation = MobileDirectoryNavigation();
  final _receipts = <String, String>{};
  bool _foreground = true;
  bool get _visible =>
      widget.visible &&
      _foreground &&
      (ModalRoute.of(context)?.isCurrent ?? true);
  bool get _atBottom =>
      !_scroll.hasClients ||
      _scroll.offset - _scroll.position.minScrollExtent < 48;
  final Map<String, MobilePortalContact> _people = {};
  final Map<String, List<_ChatLine>> _messages = {};
  List<_ChatLine> get _lines => _messages[_peer] ?? const [];
  set _lines(List<_ChatLine> value) {
    if (_peer != null) _messages[_peer!] = value;
  }

  final Map<String, Uint8List> _media = {};
  final _imageReads = <(int, String, String), Future<void>>{};
  http.Client? _imageClient;
  final Map<String, String> _mediaErrors = {};
  String? _pendingDraft;
  String? _pendingPeer;

  List<String> _conversationIds = [];
  final Map<String, String> _lastPreview = {};
  final Map<String, int> _unread = {};
  bool _showContacts = false;
  final TextEditingController _draft = TextEditingController();
  Timer? _sendTimer;
  String? _pendingSendId;
  bool _forceNextLogin = false;
  bool _authenticationFailed = false;
  bool _deviceLoggedOut = false;
  int _deviceConflictAttempts = 0;
  Timer? _deviceRecoveryTimer;
  Timer? _deviceStableTimer;

  @override
  void initState() {
    super.initState();
    _chatClears = MobileMessagesClient.chatClears.listen((event) {
      if (!mounted || (event.account != null &&
          event.account != widget.aiAccountId && !event.jids.contains(_ownJid))) return;
      setState(_discardChatCache);
      _notifyUnread();
    });
    _connecting = widget.enabled;
    if (!widget.enabled) _error = '当前处于离线模式';
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_confirmRead);
    if (widget.demoMode) {
      _connecting = false;
      _connected = true;
      _ownJid = '${DemoAccounts.ids[widget.demoAccountIndex - 1]}_ecjtu';
      final contacts = DemoAccounts.contacts(widget.demoAccountIndex);
      for (final contact in contacts.take(2)) {
        final jid = mobileChatJid(contact.userId);
        _people[jid] = contact;
        _conversationIds.add(jid);
        _messages[jid] = [
          const MobileChatLine('课程资料已经整理好了。', timestamp: 1790816400000),
          const MobileChatLine(
            '收到，谢谢。',
            mine: true,
            state: '已读',
            timestamp: 1790816460000,
          ),
        ];
      }
    } else if (widget.enabled) {
      _armConnectionTimer();
      unawaited(_startTransport());
    }
    _attachAiBinding();
  }

  @override
  void didUpdateWidget(covariant MobileChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible || !widget.enabled) _resumeTransport();
    if (oldWidget.aiBinding != widget.aiBinding ||
        oldWidget.aiAccountId != widget.aiAccountId) {
      oldWidget.aiBinding?.detachChat(this);
      if (oldWidget.aiAccountId != null &&
          oldWidget.aiAccountId != widget.aiAccountId) {
        _cacheRevision++;
        _unsentAtClear.clear();
        _acceptConversations = false;
        _receipts.clear();
        _mediaErrors.clear();
        _sendTimer?.cancel();
        _cacheTimer?.cancel();
        _pendingSendId = null;
        _pendingDraft = null;
        _pendingPeer = null;
        _peer = null;
        _peerName = null;
        _profile = null;
        _ownJid = null;
        _messages.clear();
        _historyFetchedAt.clear();
        _clearHistoryRequests();
        _people.clear();
        _drafts.clear();
        _conversationIds.clear();
        _lastPreview.clear();
        _unread.clear();
        _media.clear();
        _draft.clear();
        _sending = false;
        if (!widget.demoMode && widget.enabled) _retryConnection();
      }
      _attachAiBinding();
    }
    _syncVisibility();
    if (!widget.deviceRecovery && oldWidget.deviceRecovery) {
      _deviceRecoveryTimer?.cancel();
    } else if (widget.deviceRecovery &&
        !oldWidget.deviceRecovery &&
        _deviceLoggedOut) {
      _scheduleDeviceRecovery();
    }
    if (!widget.enabled && oldWidget.enabled) {
      _deviceRecoveryTimer?.cancel();
      _webViewGeneration++;
      _transportCleanup = _closeTransport(_headless, _controller);
      unawaited(_transportCleanup);
      _headless = null;
      _controller = null;
      _markUnconfirmed();
      _clearHistoryRequests();
      _connected = false;
      _connecting = false;
      _error = '当前处于离线模式';
    } else if (widget.enabled && !oldWidget.enabled) {
      _retryConnection();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final next = state == AppLifecycleState.resumed;
    if (next == _foreground) return;
    _foreground = next;
    _syncVisibility();
    if (_peer != null) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncVisibility();
  }

  bool? _lastSyncedVisibility;
  InAppWebViewController? _visibilityController;
  void _syncVisibility() {
    if (_controller == null || !_ready) return;
    final visible = _visible;
    if (_lastSyncedVisibility == visible &&
        identical(_visibilityController, _controller))
      return;
    _lastSyncedVisibility = visible;
    _visibilityController = _controller;
    unawaited(
      _controller
          ?.evaluateJavascript(
            source:
                'window.ecjtuChat?.visibility(${_visible ? 'true' : 'false'})',
          )
          .catchError((_) => null),
    );
    if (_visible) _afterMessages(scroll: _atBottom);
  }

  void _notifyUnread() {
    widget.onUnreadChanged?.call(_unread.values.fold(0, (a, b) => a + b));
  }

  void _confirmRead() {
    if (!_visible || !_connected || _peer == null || !_atBottom) return;
    final incoming = _lines.where(
      (line) => !line.mine && line.serverId.isNotEmpty,
    );
    if (incoming.isEmpty) return;
    if ((_unread[_peer] ?? 0) > 0) {
      _unread[_peer!] = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {});
          _notifyUnread();
        }
      });
    }
    unawaited(
      _controller
          ?.evaluateJavascript(
            source:
                'window.ecjtuChat?.read(${jsonEncode(_peer)},${jsonEncode(incoming.last.serverId)})',
          )
          .catchError((_) => null),
    );
  }

  int _bottomScrollGeneration = 0;

  void _afterMessages({bool scroll = true}) {
    _scheduleChatCache();
    final peer = _peer;
    final generation = ++_bottomScrollGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_visible ||
          peer != _peer ||
          generation != _bottomScrollGeneration)
        return;
      if (scroll && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.minScrollExtent);
      }
      _confirmRead();
    });
  }

  void _markUnconfirmed() {
    _sendTimer?.cancel();
    _pendingSendId = null;
    _sending = false;
    for (final peer in _messages.keys.toList()) {
      _messages[peer] = [
        for (final line in _messages[peer]!)
          line.state == '发送中' ? line.withState('未确认') : line,
      ];
    }
  }

  void _armConnectionTimer() {
    _connectionTimer?.cancel();
    _connectionTimer = Timer(const Duration(minutes: 2), () {
      if (mounted && _connecting) {
        setState(() {
          _connecting = false;
          _error = '聊天连接超时，请重试';
        });
      }
    });
  }

  Future<Uri> _serveChatPage() async {
    final sdk = await _sdkSource;
    final bridge = await rootBundle.loadString(
      'assets/chat/ecjtu-chat-bridge.js',
    );
    if (!mounted) throw StateError('聊天页面已关闭');
    final html =
        '<!doctype html><meta charset="utf-8">'
        '<script>window.addEventListener("error",function(e){window.__ecjtuChatInitError||=e.message||"JavaScript error"})</script>'
        '<script>$sdk</script><script>$bridge</script>';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    if (!mounted) {
      await server.close(force: true);
      throw StateError('聊天页面已关闭');
    }
    _chatServer = server;
    server.listen((request) async {
      if (request.method != 'GET' || request.uri.path != '/') {
        request.response.statusCode = HttpStatus.notFound;
      } else {
        writeMobileChatDocument(request.response, html);
      }
      await request.response.close();
    });
    return Uri.parse('http://127.0.0.1:${server.port}/');
  }

  void _retryConnection() {
    if (!widget.enabled) return;
    _deviceRecoveryTimer?.cancel();
    final previous = _headless;
    final previousController = _controller;
    _headless = null;
    _markUnconfirmed();
    _clearHistoryRequests();
    _forceNextLogin =
        _authenticationFailed ||
        RegExp(
          r'auth|token|password|unauthorized|401|403|密码|认证',
          caseSensitive: false,
        ).hasMatch(_error ?? '');
    setState(() {
      _error = null;
      _connecting = true;
      _connectionPhase = '正在准备聊天';
      _ready = false;
      _connected = false;
      _controller = null;
      _webViewGeneration++;
    });
    final generation = _webViewGeneration;
    final cleanup = _transportCleanup;
    _transportCleanup = () async {
      await cleanup;
      await _closeTransport(previous, previousController);
    }();
    unawaited(() async {
      await _transportCleanup;
      if (mounted && generation == _webViewGeneration && widget.enabled) {
        await _startTransport();
      }
    }());
    _armConnectionTimer();
    _authenticationFailed = false;
  }

  @override
  void dispose() {
    unawaited(_chatClears.cancel());
    _deviceRecoveryTimer?.cancel();
    _deviceStableTimer?.cancel();
    widget.aiBinding?.detachChat(this);
    _connectionTimer?.cancel();
    _sendTimer?.cancel();
    _clearHistoryRequests();
    _webViewGeneration++;
    _resumeTransport();
    unawaited(_closeTransport(_headless, _controller));
    _chatServer?.close(force: true);
    WidgetsBinding.instance.removeObserver(this);
    _cacheTimer?.cancel();
    unawaited(_saveChatCache());
    _recentScroll.dispose();
    _scroll.dispose();
    _draft.dispose();
    super.dispose();
  }

  void _attachAiBinding() {
    final binding = widget.aiBinding;
    final accountId = widget.aiAccountId;
    if (binding == null || accountId == null || accountId.isEmpty) return;
    binding.attachChat(
      owner: this,
      accountId: accountId,
      contacts: () => [..._people.values, if (_profile != null) _profile!],
      read: _readAiChat,
      submit: () => _send(),
      open: (contact, text, check) async {
        check();
        if (!mounted || !widget.enabled || _sending)
          throw StateError('聊天当前不可操作');
        final jid = mobileChatJid(
          contact.jid.isNotEmpty ? contact.jid : contact.userId,
        );
        if (jid.isEmpty || jid == _ownJid) throw StateError('请选择有效的聊天联系人');
        if (_peer != jid) await _openContact(contact);
        check();
        if (!mounted || widget.aiAccountId != accountId || _peer != jid)
          throw StateError('聊天会话已更改');
        if (text != null) {
          _draft.text = text;
          _draft.selection = TextSelection.collapsed(offset: text.length);
          _drafts[jid] = text;
        }
      },
    );
  }

  Map<String, Object?> _readAiChat(String? contactId, int offset, int limit) {
    final jid = contactId == null ? _peer : mobileChatJid(contactId);
    final lines = _messages[jid] ?? const <MobileChatLine>[];
    return {
      'available': mounted && widget.enabled,
      'cached': true,
      'connected': _connected,
      'sending': _sending,
      'historyLoading': _historyLoading,
      'contactId': jid == null ? null : mobileChatUserId(jid),
      'name': jid == _peer ? _peerName : _people[jid]?.name,
      'draft': jid == _peer ? _draft.text : _drafts[jid] ?? '',
      'conversations': [
        for (final peer in _conversationIds)
          {
            'contactId': mobileChatUserId(peer),
            'name': _people[peer]?.name ?? '',
            'preview': _lastPreview[peer] ?? '',
            'unread': _unread[peer] ?? 0,
          },
      ],
      'total': lines.length,
      'offset': offset,
      'nextOffset': offset + limit < lines.length ? offset + limit : null,
      'records': [
        for (final line
            in lines.reversed.skip(offset).take(limit).toList().reversed)
          {
            'id': line.serverId.isEmpty ? line.id : line.serverId,
            'text': line.text,
            'type': line.type,
            'mine': line.mine,
            'state': line.state,
            'timestamp': line.timestamp,
          },
      ],
    };
  }

  int? _loginGeneration;
  Future<void> _login() async {
    if (_controller == null || !_ready || !widget.enabled) return;
    final generation = _webViewGeneration;
    if (_loginGeneration == generation || _connected) return;
    _loginGeneration = generation;
    setState(() {
      _connecting = true;
      _connectionPhase = '正在获取聊天凭据';
      _error = null;
    });
    try {
      final force = _forceNextLogin;
      _forceNextLogin = false;
      final identity = await AiNativeNetwork.runChat(
        () => widget.loadIdentity(force: force),
      ).timeout(const Duration(minutes: 2));
      if (!mounted || generation != _webViewGeneration) return;
      final jid = mobileChatJid(identity.jid);
      if (jid.isEmpty || (_ownJid != null && _ownJid != jid)) {
        throw StateError('聊天凭据不完整，请重新登录');
      }
      _ownJid = jid;
      await _restoreChatCache();
      if (!mounted || generation != _webViewGeneration) return;
      await _controller!.evaluateJavascript(
        source:
            'window.ecjtuChat.profile(${jsonEncode({'jid': _ownJid, 'user_id': mobileChatUserId(_ownJid!)})})',
      );
      if (!mounted || generation != _webViewGeneration) return;
      setState(() => _connectionPhase = '正在登录聊天');
      final args = jsonEncode({
        'jid': _ownJid,
        'password': identity.password,
        'nativeMedia': Platform.isWindows || Platform.isAndroid,
      });
      await AiNativeNetwork.dispatchChat(
        () => _controller!.evaluateJavascript(
          source: 'window.ecjtuChat.login($args)',
        ),
      );
    } catch (error) {
      if (mounted && generation == _webViewGeneration) {
        _connectionTimer?.cancel();
        setState(() {
          _connecting = false;
          _error = error.toString().replaceFirst('Bad state: ', '');
        });
      }
    } finally {
      if (_loginGeneration == generation) _loginGeneration = null;
    }
  }

  void _event(List<dynamic> args) {
    if (!mounted || args.isEmpty || args.first is! Map) return;
    final data = Map<String, dynamic>.from(args.first as Map);
    final type = data['type']?.toString() ?? '';
    if (type == 'reconnecting') {
      setState(() {
        _clearHistoryRequests();
        _connected = false;
        _connecting = true;
        _connectionPhase = '正在重新连接聊天';
      });
      _armConnectionTimer();
      return;
    }
    if (type == 'connected') {
      _acceptConversations = true;
      _deviceLoggedOut = false;
      _deviceRecoveryTimer?.cancel();
      _deviceStableTimer?.cancel();
      _deviceStableTimer = Timer(
        const Duration(minutes: 1),
        () => _deviceConflictAttempts = 0,
      );
      _connectionTimer?.cancel();
      setState(() {
        _connecting = false;
        _connected = true;
        _authenticationFailed = false;
        _error = null;
      });
      _syncVisibility();
      unawaited(_loadOwnProfile());
      if (_peer case final peer?) unawaited(_syncHistory(peer));
      return;
    }
    if (type == 'error') {
      final deviceConflict = data['deviceConflict'] == true;
      if (deviceConflict) {
        _deviceLoggedOut = true;
        _deviceStableTimer?.cancel();
      }
      _authenticationFailed =
          _authenticationFailed || data['authentication'] == true;
      _connectionTimer?.cancel();
      setState(() {
        _markUnconfirmed();
        _clearHistoryRequests();
        _connecting = false;
        _connected = false;
        _error = deviceConflict && !widget.deviceRecovery
            ? '账号已在另一设备登录，当前设备已退出聊天。可在账户管理中开启移动华交恢复以使用多设备登录。'
            : data['message']?.toString() ?? '聊天连接失败';
      });
      if (deviceConflict) _scheduleDeviceRecovery();
      return;
    }
    if (type == 'operationError') {
      setState(() => _error = data['message']?.toString() ?? '聊天操作失败，请重试');
      return;
    }
    if ((type == 'conversations' || type == 'conversationError') &&
        !_acceptConversations) return;
    if (type == 'history' || type == 'historyError') {
      final peer = mobileChatJid(data['peer']?.toString() ?? '');
      if (!_historyRequests.containsKey(peer)) return;
      if (_retiredHistory.containsKey(peer)) {
        _finishRetiredHistory(peer);
        return;
      }
    }
    if (type == 'historyError' || type == 'conversationError') {
      final peer = mobileChatJid(data['peer']?.toString() ?? '');
      if (type == 'historyError') _historyRequests.remove(peer)?.cancel();
      if (type == 'historyError' && peer != _peer) return;
      setState(() {
        _error = data['message']?.toString() ?? '聊天记录暂时无法读取';
      });
      return;
    }
    if (type == 'history') {
      final peer = mobileChatJid(data['peer']?.toString() ?? '');
      if (peer.isEmpty) return;
      _historyRequests.remove(peer)?.cancel();
      _historyFetchedAt[peer] = DateTime.now();
      final items = data['messages'] is List
          ? data['messages'] as List
          : const [];
      setState(() {
        if (peer == _peer) {
          if (_connected) _error = null;
        }
        for (final item in items.whereType<Map>()) {
          if (item['contentType'] == 'img') _mediaErrors.remove(item['id']?.toString());
        }
        final lines = mergeMobileChatLines(_messages[peer] ?? [], [
          for (final raw in items)
            if (raw is Map)
              _ChatLine(
                raw['msg']?.toString() ?? '',
                id: raw['id']?.toString() ?? '',
                timestamp: int.tryParse(raw['time']?.toString() ?? '') ?? 0,
                mine: mobileChatJid(raw['from']?.toString() ?? '') == _ownJid,
                type: raw['contentType']?.toString() ?? 'txt',
                serverId: raw['id']?.toString() ?? '',
                state: mobileChatJid(raw['from']?.toString() ?? '') == _ownJid
                    ? raw['isRead'] == true
                          ? '已读'
                          : raw['isDelivered'] == true
                          ? '已送达'
                          : '已发送'
                    : '',
              ),
        ]);
        _messages[peer] = [
          for (final line in lines)
            _receipts.containsKey(line.serverId)
                ? line.withState(
                    mobileChatDeliveryState(
                      line.state,
                      _receipts[line.serverId]!,
                    ),
                  )
                : line,
        ];
      });
      if (peer == _peer)
        _afterMessages(scroll: _atBottom);
      else
        _scheduleChatCache();
      return;
    }
    if (type == 'conversations') {
      final values = data['ids'] is List ? data['ids'] as List : const [];
      setState(
        () => _conversationIds = [..._conversationIds, ...values]
            .map((value) => mobileChatJid(value.toString()))
            .where((value) => value.isNotEmpty && value != _ownJid)
            .toSet()
            .toList(),
      );
      _scheduleChatCache();
      for (final jid in _conversationIds) {
        unawaited(_loadPerson(jid));
      }
      return;
    }
    if (type == 'received') {
      final from = mobileChatJid(data['from']?.toString() ?? '');
      final id = data['id']?.toString() ?? '';
      if (from.isEmpty || from == _ownJid) return;
      if (id.isEmpty ||
          (_messages[from] ?? const <_ChatLine>[]).any(
            (line) => line.id == id || line.serverId == id,
          )) {
        return;
      }
      final pinned = _atBottom;
      setState(() {
        final contentType = data['contentType']?.toString() ?? 'txt';
        if (!(_visible && _peer == from && pinned)) {
          _unread[from] = (_unread[from] ?? 0) + 1;
        }
        _lastPreview[from] = contentType == 'img'
            ? '[图片]'
            : data['msg']?.toString() ?? '';
        final messages = _messages[from] ?? [];
        _messages[from] = mergeMobileChatLines(messages, [
          _ChatLine(
            data['msg']?.toString() ?? '',
            id: id,
            serverId: id,
            timestamp:
                int.tryParse(data['time']?.toString() ?? '') ??
                DateTime.now().millisecondsSinceEpoch,
            type: contentType,
          ),
        ]);
        _conversationIds.remove(from);
        _conversationIds.insert(0, from);
      });
      _notifyUnread();
      unawaited(_loadPerson(from));
      if (from == _peer) _afterMessages(scroll: pinned);
      return;
    }
    if (type == 'recalled') {
      final id = data['serverId']?.toString() ?? '';
      final jid = _ownJid;
      if (jid != null) unawaited(ChatImageCache.instance.remove(jid, id));
      setState(() {
        _media.remove(id);
        _mediaErrors.remove(id);
        for (final peer in _messages.keys.toList()) {
          _messages[peer] = [
            for (final line in _messages[peer]!)
              line.serverId == id || line.id == id
                  ? _ChatLine(
                      '[消息已撤回]',
                      id: line.id,
                      serverId: line.serverId,
                      mine: line.mine,
                      timestamp: line.timestamp,
                    )
                  : line,
          ];
        }
      });
      return;
    }
    if (type == 'media' || type == 'mediaError') {
      final id = data['id']?.toString() ?? '';
      if (!_hasImage(id) || _media.containsKey(id)) return;
      setState(() {
        if (type == 'media') {
          try {
            _cacheMedia(id, base64Decode(data['base64']?.toString() ?? ''));
          } catch (_) {
            _mediaErrors[id] = '图片读取失败';
          }
        } else {
          if (_mediaErrors.length >= 200) {
            _mediaErrors.remove(_mediaErrors.keys.first);
          }
          _mediaErrors[id] = data['reason'] == 'missing'
              ? '原图暂不可用，点击重试'
              : '图片读取失败，点击重试';
        }
      });
      return;
    }
    if (type == 'sent' || type == 'sendFailed' || type == 'receipt') {
      final requestId = data['requestId']?.toString() ?? '';
      final serverId = data['serverId']?.toString() ?? '';
      if (type == 'sent' && requestId.isNotEmpty && serverId.isNotEmpty) {
        final image = _media.remove(requestId);
        if (image != null) _cacheMedia(serverId, image);
      }
      final nextState = type == 'receipt'
          ? (data['read'] == true ? '已读' : '已送达')
          : type == 'sent'
          ? '已发送'
          : '发送失败';
      if (type == 'receipt' && serverId.isNotEmpty) {
        _receipts[serverId] = mobileChatDeliveryState(
          _receipts[serverId] ?? '',
          nextState,
        );
        if (_receipts.length > 500) _receipts.remove(_receipts.keys.first);
      }
      setState(() {
        for (final peer in _messages.keys.toList()) {
          _messages[peer] = [
            for (final line in _messages[peer]!)
              if (line.mine &&
                  ((requestId.isNotEmpty && line.id == requestId) ||
                      (serverId.isNotEmpty && line.serverId == serverId)))
                line.withState(
                  mobileChatDeliveryState(
                    mobileChatDeliveryState(line.state, nextState),
                    _receipts[serverId] ?? '',
                  ),
                  serverId: serverId.isEmpty ? null : serverId,
                  errorReason: type == 'sendFailed'
                      ? data['message']?.toString() ?? '发送失败，请稍后重试'
                      : null,
                )
              else
                line,
          ];
          _messages[peer] = mergeMobileChatLines(_messages[peer]!, const []);
        }
        if (requestId == _pendingSendId && type != 'receipt') {
          _sendTimer?.cancel();
          _pendingSendId = null;
          _sending = false;
          if (type == 'sent') {
            if (_drafts[_pendingPeer]?.trim() == _pendingDraft) {
              _drafts.remove(_pendingPeer);
            }
            if (_pendingPeer == _peer && _draft.text.trim() == _pendingDraft) {
              _draft.clear();
            }
            if (_pendingPeer != null &&
                !_conversationIds.contains(_pendingPeer)) {
              _conversationIds.insert(0, _pendingPeer!);
            }
          }
        }
      });
    }
  }

  void _scheduleDeviceRecovery() {
    _deviceRecoveryTimer?.cancel();
    if (!widget.deviceRecovery || !widget.enabled || !_deviceLoggedOut) return;
    final generation = _webViewGeneration;
    final delay = Duration(
      seconds: (2 << _deviceConflictAttempts.clamp(0, 5)).clamp(2, 60),
    );
    _deviceConflictAttempts++;
    _deviceRecoveryTimer = Timer(delay, () {
      if (mounted &&
          generation == _webViewGeneration &&
          widget.deviceRecovery &&
          widget.enabled &&
          _deviceLoggedOut) {
        _retryConnection();
      }
    });
  }

  bool _hasImage(String id) => id.isNotEmpty && _messages.values.any(
    (lines) => lines.any((line) => line.type == 'img' &&
        (line.id == id || line.serverId == id)),
  );

  void _cacheMedia(String id, Uint8List bytes, {bool persist = true}) {
    if (bytes.isEmpty) throw const FormatException('Empty image');
    final jid = _ownJid;
    if (persist && jid != null) ChatImageCache.instance.save(jid, id, bytes);
    _mediaErrors.remove(id);
    _media[id] = bytes;
    while (_media.length > 60 ||
        _media.values.fold<int>(0, (sum, item) => sum + item.length) >
            64 * 1024 * 1024) {
      _media.remove(_media.keys.first);
    }
  }

  void _discardChatCache() {
    _cacheRevision++;
    _cacheTimer?.cancel();
    _historyFetchedAt.clear();
    _acceptConversations = false;
    // The bridge coalesces history by peer. Drain the old reply before retrying.
    for (final peer in _historyRequests.keys) {
      _retiredHistory[peer] = false;
    }
    _people.clear();
    _conversationIds.clear();
    _lastPreview.clear();
    _unread.clear();
    _receipts.clear();
    _mediaErrors.clear();
    _messages.updateAll((_, lines) => [
      for (final line in lines)
        if (line.mine && line.serverId.isEmpty &&
            const {'发送中', '未确认', '发送失败'}.contains(line.state))
          line,
    ]);
    _messages.removeWhere((_, lines) => lines.isEmpty);
    _unsentAtClear.clear();
    for (final lines in _messages.values) {
      _unsentAtClear.addAll(lines.map((line) => line.id));
    }
    _media.removeWhere((id, _) => !_unsentAtClear.contains(id));
  }

  void _finishRetiredHistory(String peer) {
    _historyRequests.remove(peer)?.cancel();
    final retry = _retiredHistory.remove(peer) == true;
    if (retry && _peer == peer && _connected) {
      unawaited(_syncHistory(peer, force: true));
    } else if (_peer == peer) {
      setState(() {});
    }
  }

  void _scheduleChatCache() {
    _cacheTimer?.cancel();
    _cacheTimer = Timer(
      const Duration(milliseconds: 400),
      () => unawaited(_saveChatCache()),
    );
  }

  Future<void> _saveChatCache() async {
    final jid = _ownJid;
    if (jid == null || jid.isEmpty) return;
    final account = widget.aiAccountId;
    final revision = _cacheRevision;
    final diskRevision = MobileMessagesClient.chatRevision(jid);
    if (_conversationIds.isEmpty && _lastPreview.isEmpty && _people.isEmpty &&
        _historyFetchedAt.isEmpty && (revision != 0 || _messages.isEmpty)) return;
    final data = jsonEncode({
      'conversations': _conversationIds.take(100).toList(),
      'people': {
        for (final entry in _people.entries)
          entry.key: {
            'id': entry.value.userId,
            'name': entry.value.name,
            'organization': entry.value.organization,
            'avatar': entry.value.avatarUrl,
          },
      },
      'previews': _lastPreview,
      'historyFetchedAt': {
        for (final entry in _historyFetchedAt.entries)
          if (_messages.containsKey(entry.key))
            entry.key: entry.value.millisecondsSinceEpoch,
      },
      'messages': {
        for (final entry in _messages.entries)
          entry.key: entry.value.reversed
              .where((line) => line.serverId.isNotEmpty || !_unsentAtClear.contains(line.id))
              .take(100)
              .toList()
              .reversed
              .map(
                (line) => {
                  'id': line.id,
                  'text': line.text,
                  'type': line.type,
                  'mine': line.mine,
                  'state': line.state == '发送中' ? '未确认' : line.state,
                  'serverId': line.serverId,
                  'timestamp': line.timestamp,
                },
              )
              .toList(),
      },
    });
    if (data.length > 2 * 1024 * 1024) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (revision != _cacheRevision || jid != _ownJid) return;
      await MobileMessagesClient.saveChatCache(
        preferences, account, jid, data, diskRevision,
      );
    } catch (_) {}
  }

  Future<void> _restoreChatCache() async {
    final jid = _ownJid;
    final revision = _cacheRevision;
    try {
      final preferences = await SharedPreferences.getInstance();
      await MobileMessagesClient.chatStorageReady;
      if (revision != _cacheRevision) return;
      final raw = preferences.getString('ecjtu.chat.cache.$jid');
      if (raw == null || !mounted || jid != _ownJid) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      setState(() {
        _conversationIds = {
          ...(data['conversations'] as List).cast<String>(),
          ..._conversationIds,
        }.toList();
        for (final entry in (data['people'] as Map).entries) {
          final value = entry.value as Map;
          _people.putIfAbsent(
            entry.key as String,
            () => MobilePortalContact(
              userId: value['id'] as String,
              name: value['name'] as String,
              organization: value['organization'] as String,
              avatarUrl: value['avatar'] as String,
              jid: entry.key as String,
            ),
          );
        }
        _lastPreview.addAll((data['previews'] as Map).cast<String, String>());
        final stamps = data['historyFetchedAt'];
        if (stamps is Map) {
          final now = DateTime.now();
          for (final entry in stamps.entries) {
            if (entry.key is! String || entry.value is! int) continue;
            final value = entry.value as int;
            final age = now.millisecondsSinceEpoch - value;
            if (age >= 0 && age < const Duration(minutes: 1).inMilliseconds) {
              _historyFetchedAt[entry.key as String] =
                  DateTime.fromMillisecondsSinceEpoch(value);
            }
          }
        }
        for (final entry in (data['messages'] as Map).entries) {
          _messages[entry.key as String] = mergeMobileChatLines(
            (entry.value as List).map(
              (row) => MobileChatLine(
                row['text'] as String,
                id: row['id'] as String,
                mine: row['mine'] == true,
                type: row['type'] as String,
                state: row['state'] as String,
                serverId: row['serverId'] as String,
                timestamp: row['timestamp'] as int,
              ),
            ),
            _messages[entry.key] ?? [],
          );
        }
      });
    } catch (_) {}
  }

  Future<void> _loadOwnProfile() async {
    final jid = _ownJid;
    final generation = _webViewGeneration;
    try {
      final profile = await _loadContact(mobileChatUserId(jid!));
      if (!mounted ||
          _controller == null ||
          generation != _webViewGeneration ||
          jid != _ownJid) {
        return;
      }
      await _controller!.evaluateJavascript(
        source:
            'window.ecjtuChat.profile(${jsonEncode({'user_id': profile.userId, 'jid': _ownJid, 'name': profile.name, 'head': profile.avatarUrl})})',
      );
    } catch (_) {}
  }

  Future<void> _loadPerson(String jid) async {
    final revision = _cacheRevision;
    final id = mobileChatUserId(jid);
    if (id.isEmpty || _people.containsKey(jid)) return;
    try {
      final contact = await _loadContact(id);
      if (mounted && revision == _cacheRevision) {
        setState(() => _people[jid] = contact);
        _scheduleChatCache();
      }
    } catch (_) {}
  }

  Future<void> _openContact(MobilePortalContact contact) async {
    final jid = mobileChatJid(
      contact.jid.isNotEmpty ? contact.jid : contact.userId,
    );
    if (jid.isEmpty || jid == _ownJid) return;
    if (_peer != null) _drafts[_peer!] = _draft.text;
    _draft.text = _drafts[jid] ?? '';
    setState(() {
      _peer = jid;
      _showContacts = false;
      _peerName = contact.name;
      _profile = contact;
      _error = null;
    });
    _afterMessages();
    _publishHeader();
    if (widget.demoMode) return;
    unawaited(_loadProfile(jid));
    await _syncHistory(jid);
  }

  Future<void> _syncHistory(String jid, {bool force = false}) async {
    if (_retiredHistory.containsKey(jid)) _retiredHistory[jid] = true;
    final fetchedAt = _historyFetchedAt[jid];
    final fresh =
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < const Duration(minutes: 1);
    final fetch =
        _connected &&
        (force || !fresh) &&
        !_historyRequests.containsKey(jid) &&
        _controller != null;
    final generation = _webViewGeneration;
    if (fetch) {
      _historyRequests[jid] = Timer(const Duration(minutes: 2), () {
        if (!mounted || generation != _webViewGeneration) return;
        if (_retiredHistory.containsKey(jid)) {
          _finishRetiredHistory(jid);
          return;
        }
        _historyRequests.remove(jid);
        if (_peer == jid) {
          setState(() {
            _error = '聊天记录读取超时，请重新打开会话重试';
          });
        }
      });
      if (_peer == jid) setState(() => _error = null);
    }
    try {
      final controller = _controller;
      if (controller != null) {
        await AiNativeNetwork.dispatchChat(
          () => controller.evaluateJavascript(
            source:
                'window.ecjtuChat.${fetch ? 'history' : 'select'}(${jsonEncode(jid)})',
          ),
        );
      }
    } catch (error) {
      if (!mounted || generation != _webViewGeneration) return;
      if (fetch && _retiredHistory.containsKey(jid)) {
        _finishRetiredHistory(jid);
        return;
      }
      if (fetch) _historyRequests.remove(jid)?.cancel();
      if (_peer == jid) {
        setState(() {
          _error = '聊天记录暂时无法读取：$error';
        });
      }
    }
  }

  Future<MobilePortalContact> _loadContact(String userId) =>
      AiNativeNetwork.runChat(() => widget.loadContact(userId));

  void _publishHeader() {
    widget.onConversationChanged?.call((
      owner: widget.aiAccountId,
      title: _peerName ?? '',
      back: _leaveConversation,
      profile: () {
        final person = _profile;
        if (mounted && person != null) showMobileContact(context, person, _loadContact);
      },
    ));
  }

  Future<void> _loadProfile(String jid) async {
    final revision = _cacheRevision;
    try {
      final profile = await _loadContact(mobileChatUserId(jid));
      if (mounted && _peer == jid && revision == _cacheRevision) {
        setState(() {
          _profile = profile;
          _peerName = profile.name;
          _people[jid] = profile;
        });
        _publishHeader();
      }
    } catch (_) {}
  }

  Future<void> _send({Uint8List? imageBytes, String? filename}) async {
    if (!BusinessAccess.send || !BusinessAccess.chat) {
      if (mounted) setState(() => _error = RemoteFeatures.current.description(RemoteFeature.sendMessages));
      return;
    }
    if (widget.demoMode) {
      if (_peer == null || (_draft.text.trim().isEmpty && imageBytes == null))
        return;
      setState(() {
        _lines = [
          ..._lines,
          MobileChatLine(
            imageBytes == null ? _draft.text.trim() : '[图片]',
            mine: true,
            state: '已发送',
            type: imageBytes == null ? 'txt' : 'img',
            imageBytes: imageBytes,
            timestamp: DateTime.now().millisecondsSinceEpoch,
          ),
        ];
        if (!_conversationIds.contains(_peer))
          _conversationIds.insert(0, _peer!);
        _draft.clear();
      });
      _afterMessages();
      return;
    }
    final peer = _peer;
    final text = _draft.text.trim();
    if (peer == null ||
        (text.isEmpty && imageBytes == null) ||
        _sending ||
        _connecting ||
        !_connected ||
        peer == _ownJid ||
        _controller == null) {
      return;
    }
    final requestId = DateTime.now().microsecondsSinceEpoch.toString();
    if (imageBytes != null) _cacheMedia(requestId, imageBytes, persist: false);
    setState(() {
      _lastPreview[peer] = imageBytes == null ? text : '[图片]';
      _sending = true;
      _error = null;
      _pendingSendId = requestId;
      _pendingDraft = imageBytes == null ? text : null;
      _pendingPeer = peer;
      _lines = [
        ..._lines,
        _ChatLine(
          imageBytes == null ? text : '[图片]',
          id: requestId,
          timestamp: DateTime.now().millisecondsSinceEpoch,
          mine: true,
          type: imageBytes == null ? 'txt' : 'img',
          state: '发送中',
        ),
      ];
    });
    _afterMessages();
    _sendTimer?.cancel();
    _sendTimer = Timer(Duration(seconds: imageBytes == null ? 25 : 90), () {
      if (mounted && _pendingSendId == requestId) {
        setState(() {
          _pendingSendId = null;
          _sending = false;

          _messages[peer] = [
            for (final line in _messages[peer] ?? <_ChatLine>[])
              line.id == requestId
                  ? line.withState('未确认', errorReason: '尚未收到发送确认，请检查聊天记录后重试')
                  : line,
          ];
        });
      }
    });
    try {
      final command = imageBytes == null
          ? 'window.ecjtuChat.send(${jsonEncode(peer)},${jsonEncode(text)},${jsonEncode(requestId)})'
          : 'window.ecjtuChat.sendImage(${jsonEncode(peer)},${jsonEncode(base64Encode(imageBytes))},${jsonEncode(filename)},${jsonEncode(requestId)})';
      await AiNativeNetwork.dispatchChat(
        () => _controller!.evaluateJavascript(source: command),
      );
    } catch (_) {
      if (mounted) {
        _event([
          {'type': 'sendFailed', 'requestId': requestId},
        ]);
      }
    }
  }

  Future<void> _selectImage() async {
    final peer = _peer;
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: '图片',
          uniformTypeIdentifiers: ['public.image'],
          extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'],
        ),
      ],
    );
    if (file == null || !mounted || _peer != peer) return;
    if (await file.length() > 20 * 1024 * 1024) {
      if (mounted) setState(() => _error = '图片大小不能超过20MB');
      return;
    }
    final bytes = await file.readAsBytes();
    if (!mounted || _peer != peer) return;
    final send = await showDialog<bool>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      animationStyle: AnimationStyle.noAnimation,
      builder: (context) => EcjtuDialog(
        title: const Text('发送图片'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360, maxHeight: 360),
          child: Image.memory(bytes, fit: BoxFit.contain),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('发送'),
          ),
        ],
      ),
    );
    if (send == true && mounted && _peer == peer) {
      await _send(imageBytes: bytes, filename: file.name);
    }
  }

  void _insertEmoji(String code) {
    final text = '[\\$code]';
    final selection = _draft.selection;
    final start = selection.isValid ? selection.start : _draft.text.length;
    final end = selection.isValid ? selection.end : start;
    _draft.value = TextEditingValue(
      text: _draft.text.replaceRange(start, end, text),
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  Widget _lineContent(_ChatLine line) {
    if (line.type != 'img') return MobileChatText(line.text);
    final mediaId = line.serverId.isEmpty ? line.id : line.serverId;
    final bytes = line.imageBytes ?? _media[mediaId] ?? _media[line.id];
    final size = (240 * MediaQuery.devicePixelRatioOf(context)).ceil();
    return _ChatPicture(
      key: ValueKey((_cacheRevision, mediaId)),
      bytes: bytes,
      error: _mediaErrors[mediaId],
      online: _connected && !_historyRequests.containsKey(_peer),
      request: _visible ? () => _requestImage(mediaId, line.timestamp) : null,
      render: (bytes) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240, maxHeight: 240),
        child: InkWell(
          onTap: () {
            final items = <GalleryImage>[];
            var initial = 0;
            for (final candidate in _lines.where(
              (item) => item.type == 'img',
            )) {
              final data =
                  candidate.imageBytes ??
                  _media[candidate.serverId.isEmpty
                      ? candidate.id
                      : candidate.serverId] ??
                  _media[candidate.id];
              if (data == null) continue;
              if (identical(candidate, line)) initial = items.length;
              items.add(GalleryImage(bytes: data));
            }
            if (items.isEmpty) items.add(GalleryImage(bytes: bytes));
            openImageGallery(context, items, initialIndex: initial);
          },
          child: Image(
            image: ResizeImage(
              MemoryImage(bytes),
              width: size,
              height: size,
              policy: ResizeImagePolicy.fit,
            ),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Text('图片无法显示'),
          ),
        ),
      ),
    );
  }

  Future<void> _requestImage(String id, int timestamp) {
    final jid = _ownJid;
    final peer = _peer;
    if (jid == null || peer == null || id.isEmpty) return Future.value();
    final key = (_cacheRevision, peer, id);
    return _imageReads.putIfAbsent(key, () {
      return _readImage(jid, peer, id, timestamp).whenComplete(() {
        _imageReads.remove(key);
      });
    });
  }

  Future<void> _readImage(String jid, String peer, String id, int timestamp) async {
    final revision = _cacheRevision;
    bool current() => mounted && _visible && jid == _ownJid && peer == _peer &&
        revision == _cacheRevision && !_media.containsKey(id) &&
        _lines.any((line) => line.type == 'img' &&
            (line.serverId == id || line.id == id));
    if (!current()) return;
    if (_mediaErrors.containsKey(id)) setState(() => _mediaErrors.remove(id));
    final saved = await ChatImageCache.instance.read(jid, id);
    if (!current()) return;
    if (saved != null) {
      setState(() => _cacheMedia(id, saved, persist: false));
      return;
    }
    final controller = _controller;
    if (controller == null || !_connected || _historyRequests.containsKey(peer)) return;
    try {
      await runMobileChatMediaRequest(
        id,
        (source) => controller.evaluateJavascript(source: source),
        timestamp: timestamp,
        peer: peer,
      );
    } catch (_) {
      if (mounted && controller == _controller && revision == _cacheRevision &&
          _hasImage(id)) {
        setState(() => _mediaErrors[id] = '图片读取失败，点击重试');
      }
    }
  }

  Future<void> _closeTransport(
    HeadlessInAppWebView? view,
    InAppWebViewController? controller,
  ) async {
    try {
      await controller
          ?.evaluateJavascript(source: 'window.ecjtuChat?.close()')
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      await view?.dispose();
    } catch (_) {}
  }

  Completer<void>? _transportWake;

  void _resumeTransport() {
    final wake = _transportWake;
    if (wake != null && !wake.isCompleted) wake.complete();
  }

  // The first headless WebView starts Chromium on the platform thread. An
  // idle task alone can run between two taps or during a route handoff.
  Future<void> _waitForBackgroundTransport() async {
    _resumeTransport();
    final wake = _transportWake = Completer<void>();
    final router = GestureBinding.instance.pointerRouter;
    final idle = Stopwatch()..start();
    const quiet = Duration(milliseconds: 700);
    void onPointer(PointerEvent event) {
      if (event.down || event is PointerUpEvent || event is PointerSignalEvent) {
        idle.reset();
      }
    }
    router.addGlobalRoute(onPointer);
    final limit = Timer(const Duration(seconds: 6), () {
      if (!wake.isCompleted) wake.complete();
    });
    try {
      while (!wake.isCompleted) {
        final remaining = quiet - idle.elapsed;
        if (remaining > Duration.zero) {
          await wake.future.timeout(remaining, onTimeout: () {});
          continue;
        }
        await Future.any([
          wake.future,
          SchedulerBinding.instance.scheduleTask<void>(() {}, Priority.idle),
        ]);
        if (idle.elapsed >= quiet) break;
      }
    } finally {
      router.removeGlobalRoute(onPointer);
      limit.cancel();
      if (identical(_transportWake, wake)) _transportWake = null;
    }
  }

  Future<void> _startTransport() async {
    if (widget.demoMode) return;
    final viewGeneration = _webViewGeneration;
    try {
      final url = await _chatPageUrl;
      await WebViewRuntime.ensureInitialized();
      if (!mounted || viewGeneration != _webViewGeneration || !widget.enabled) {
        return;
      }
      if (Platform.isAndroid && !widget.visible) {
        await _waitForBackgroundTransport();
        if (!mounted || viewGeneration != _webViewGeneration || !widget.enabled) return;
      }
      final view = HeadlessInAppWebView(
        initialSize: const Size(1, 1),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          domStorageEnabled: true,
          thirdPartyCookiesEnabled: true,
        ),
        webViewEnvironment: WebViewRuntime.environment,
        initialUrlRequest: URLRequest(url: WebUri.uri(url)),
        onWebViewCreated: (controller) {
          final generation = viewGeneration;
          if (!mounted || generation != _webViewGeneration) return;
          _controller = controller;
          if (mounted) setState(() => _connectionPhase = '正在启动聊天组件');
          if (Platform.isWindows || Platform.isAndroid) {
            controller.addJavaScriptHandler(
              handlerName: 'ecjtuChatDownload',
              callback: (args) async {
                if (generation != _webViewGeneration ||
                    args.length != 1 ||
                    args.first is! Map)
                  return null;
                final request = Map<String, dynamic>.from(args.first as Map);
                final id = request['id']?.toString() ?? '';
                final url = Uri.tryParse(request['url']?.toString() ?? '');
                if (url == null || !_hasImage(id)) return null;
                if (_media.containsKey(id)) return {'ok': true};
                final revision = _cacheRevision;
                final client = _imageClient ??= http.Client();
                try {
                  final bytes = await downloadChatImage(
                    client: client,
                    url: url,
                    token: request['token']?.toString() ?? '',
                    secret: request['secret']?.toString() ?? '',
                  );
                  if (!mounted || generation != _webViewGeneration ||
                      revision != _cacheRevision || _imageClient != client ||
                      !_hasImage(id)) return null;
                  setState(() => _cacheMedia(id, bytes));
                  return {'ok': true};
                } catch (_) {
                  if (Platform.isAndroid && mounted && _imageClient == client &&
                      revision == _cacheRevision && _hasImage(id)) {
                    return {'retryWithSdk': true};
                  }
                  return null;
                }
              },
            );
          }
          controller.addJavaScriptHandler(
            handlerName: 'ecjtuChatEvent',
            callback: (args) {
              if (generation == _webViewGeneration) _event(args);
              return null;
            },
          );
        },
        onLoadStop: (controller, _) async {
          final generation = viewGeneration;
          try {
            final state = await controller.evaluateJavascript(
              source:
                  'JSON.stringify({ready:!!(window.ecjtuChat&&window.ecjtuChat.login),sdk:typeof window.websdk,bridge:typeof window.flutter_inappwebview,scripts:document.scripts.length,sdkLength:document.scripts[1]?.text.length||0,error:window.__ecjtuChatInitError||""})',
            );
            final text = state?.toString() ?? '';
            if (!mounted || generation != _webViewGeneration) return;
            if (!text.contains('"ready":true')) {
              debugPrint('聊天组件初始化状态：$text');
              throw StateError('聊天组件未能启动，请重试');
            }
            _ready = true;
            if (widget.enabled) unawaited(_login());
          } catch (error) {
            if (mounted && generation == _webViewGeneration) {
              _connectionTimer?.cancel();
              setState(() {
                _connecting = false;
                _error = error.toString().replaceFirst('Bad state: ', '');
              });
            }
          }
        },
        onReceivedError: (_, request, error) {
          if (request.isForMainFrame != true ||
              viewGeneration != _webViewGeneration) {
            return;
          }
          if (mounted) {
            _connectionTimer?.cancel();
            setState(() {
              _connecting = false;
              _error = '聊天组件打开失败：${error.description}';
            });
          }
        },
      );
      _headless = view;
      await view.run();
      if (!mounted || viewGeneration != _webViewGeneration) {
        await view.dispose();
      }
    } catch (_) {
      if (mounted && viewGeneration == _webViewGeneration) {
        setState(() {
          _connecting = false;
          _error = '聊天组件启动失败，请重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => EcjtuSwipeBack(
    enabled: _peer != null,
    onBack: _leaveConversation,
    child: LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: constraints.hasBoundedHeight ? constraints.maxHeight : 600,
        child: _buildBody(context),
      ),
    ),
  );

  void _leaveConversation() {
    final peer = _peer;
    if (peer == null) return;
    _drafts[peer] = _draft.text;
    _controller?.evaluateJavascript(source: 'window.ecjtuChat.leave()');
    setState(() => _peer = null);
    widget.onConversationChanged?.call(null);
  }

  Widget _buildBody(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                MessageAction(
                  icon: Icons.refresh,
                  kind: MessageActionStyle.quiet,
                  label: _connected ? '重新读取' : '重试连接',
                  onPressed: _connected
                      ? () {
                          if (_peer case final peer?) {
                            unawaited(_syncHistory(peer, force: true));
                          }
                        }
                      : widget.enabled
                      ? _retryConnection
                      : null,
                ),
                if (_deviceLoggedOut &&
                    !widget.deviceRecovery &&
                    widget.onEnableDeviceRecovery != null)
                  MessageAction(
                    label: '开启多设备登录',
                    kind: MessageActionStyle.secondary,
                    onPressed: widget.onEnableDeviceRecovery,
                  ),
              ],
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final mobile = EcjtuMetrics.phoneLayout(context);
              final wide = mobile
                  ? EcjtuMobileShell.splitOf(context, constraints.maxWidth)
                  : constraints.maxWidth >= 640;
              final navigation = _buildNavigation();
              final conversation = _buildConversation(sharedHeader: mobile && !wide && EcjtuMobileRootFrame.hasToolbar(context));
              if (mobile)
                return EcjtuMobileDirectoryDetail(
                  directory: navigation,
                  progress: widget.conversationProgress,
                  business: conversation,
                  showBusiness: _peer != null,
                  retainBusiness: false,
                  onBusinessBack: _leaveConversation,
                );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: constraints.maxWidth >= 800
                          ? EcjtuMobileShell.masterWidth(constraints.maxWidth)
                          : 250,
                      child: navigation,
                    ),
                    if (mobile)
                      ColoredBox(
                        key: const ValueKey('chat-list-detail-divider'),
                        color: EcjtuGlass.of(context).contentOutline,
                        child: const SizedBox(width: 1),
                      )
                    else
                      const SizedBox(width: 16),
                    Expanded(
                      child: EcjtuVisibleDirectoryScope(
                        visible: mobile,
                        child: conversation,
                      ),
                    ),
                  ],
                );
              }
              return _peer == null ? navigation : conversation;
            },
          ),
        ),
      ],
    );
  }

  Widget _buildNavigation() => MobileChatSurface(
    padding: const EdgeInsets.all(12),
    child: Padding(
      padding:
          EcjtuMetrics.phoneLayout(context)
          ? EdgeInsets.fromLTRB(
              EcjtuMetrics.columnForContext(
                context,
                MediaQuery.sizeOf(context),
              ).horizontalPadding,
              EcjtuMetrics.columnForContext(
                context,
                MediaQuery.sizeOf(context),
              ).topPadding,
              EcjtuMetrics.columnForContext(
                context,
                MediaQuery.sizeOf(context),
              ).horizontalPadding,
              0,
            )
          : EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.navigationHeader != null) ...[
            widget.navigationHeader!,
            SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
          ],
          Row(
            children: [
              Flexible(
                flex: 2,
                child: MessageViewTabs(
                  labels: const ['最近聊天', '通讯录'],
                  selected: _showContacts ? 1 : 0,
                  onChanged: (v) => setState(() => _showContacts = v == 1),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _connecting
                    ? SmartWorkLoadingText(
                        message: _connectionPhase,
                        maxLines: 1,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_showContacts && !BusinessAccess.contacts)
            const Expanded(child:FeatureUnavailable(RemoteFeature.contacts,inline:true))
          else if (_showContacts)
            Expanded(
              child: MobileContactBrowser(
                navigation: _directoryNavigation,
                fillHeight: true,
                loadDirectory: (id) =>
                    AiNativeNetwork.runChat(() => widget.loadDirectory(id)),
                searchContacts: (keyword) => AiNativeNetwork.runChat(
                  () => widget.searchContacts(keyword),
                ),
                loadContact: _loadContact,
                ownUserId: mobileChatUserId(_ownJid ?? ''),
                onChat: _ownJid == null ? null : _openContact,
              ),
            )
          else if (_conversationIds.isEmpty && !_connecting)
            const Padding(padding: EdgeInsets.all(16), child: Text('暂无聊天'))
          else
            Expanded(
              child: MessageScrollBoundary(
                controller: _recentScroll,
                child: Material(
                  color: Colors.transparent,
                  child: ListView.builder(
                    controller: _recentScroll,
                    padding: EdgeInsets.only(
                      bottom: EcjtuMobileInsets.bottomOf(context),
                    ),
                    primary: false,
                    itemCount: _conversationIds.length,
                    itemBuilder: (context, index) {
                      final jid = _conversationIds[index];
                      final person =
                          _people[jid] ??
                          MobilePortalContact(
                            userId: mobileChatUserId(jid),
                            name: '正在读取联系人',
                            jid: jid,
                          );
                      return ListTile(
                        minTileHeight: EcjtuMetrics.phoneLayout(context) ? 72 : null,
                        contentPadding: EcjtuMetrics.phoneLayout(context)
                            ? EdgeInsets.zero
                            : null,
                        selected: _peer == jid,
                        leading: MobileContactAvatar(contact: person),
                        title: Text(
                          person.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: _lastPreview[jid] == null
                            ? null
                            : Text(
                                _lastPreview[jid]!,
                                style: const TextStyle(fontSize: 15),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                        trailing: (_unread[jid] ?? 0) > 0
                            ? SmartWorkUnreadBadge(count: _unread[jid]!)
                            : null,
                        onTap: () => _openContact(person),
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _buildConversation({bool sharedHeader = false}) => MobileChatConversation(
    sharedHeader: sharedHeader,
    peer: _peer,
    peerName: _peerName,
    profile: _profile,
    historyLoading: _historyLoading,
    lines: _lines,
    scroll: _scroll,
    connected: _connected,
    sending: _sending,
    draft: _draft,
    lineContent: _lineContent,
    onEmoji: () {},
    onEmojiSelected: _insertEmoji,
    onImage: _selectImage,
    onSend: () => _send(),
    onProfile: (person) => showMobileContact(context, person, _loadContact),
    onBack: _leaveConversation,
  );
}
