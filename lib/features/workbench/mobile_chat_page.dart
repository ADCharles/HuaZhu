import 'dart:async';
import 'dart:typed_data';
import '../../app/business_access.dart';
import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import '../../widgets/ecjtu_swipe_back.dart';
import '../../widgets/ecjtu_desktop_navigation_scope.dart';
import '../../widgets/ecjtu_mobile_shell.dart';
import 'mobile_chat_surface.dart';
import '../../widgets/ecjtu_image_gallery.dart';
import 'message_scroll_boundary.dart';
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_glass.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'mobile_chat_content.dart';
import 'mobile_chat_timeline.dart';
import 'mobile_chat_conversation.dart';
import 'mobile_messages_models.dart';
import 'smart_work_widgets.dart';
import 'mobile_message_controls.dart';
import '../../widgets/ecjtu_widgets.dart';
import 'mobile_contact_browser.dart';
import 'mobile_directory_navigation.dart';

class MobileChatPage extends StatefulWidget {
  const MobileChatPage({
    super.key,
    required this.history,
    this.visible = true,
    this.enabled = true,
    this.onUnreadChanged,
    this.onConversationChanged,
    this.onConversationDismissed,
    this.navigationHeader,
    required this.searchContacts,
    required this.loadDirectory,
    required this.loadContact,
  });

  final bool visible;
  final MobileChatHistory history;
  final bool enabled;
  final ValueChanged<int>? onUnreadChanged;
  final ValueChanged<MobileConversationHeader?>? onConversationChanged;
  final VoidCallback? onConversationDismissed;
  final Widget? navigationHeader;
  final Future<List<MobilePortalContact>> Function(String) searchContacts;
  final Future<MobilePortalDirectory> Function(String) loadDirectory;
  final Future<MobilePortalContact> Function(String) loadContact;

  @override
  State<MobileChatPage> createState() => _MobileChatPageState();
}

typedef _ChatLine = MobileChatLine;

class _MobileChatPageState extends State<MobileChatPage>
    with WidgetsBindingObserver {
  MobileChatHistory get _history => widget.history;
  List<_ChatLine> get _lines => _history.lines(_peer);
  String? _peer;
  MobilePortalContact? _profile;
  String? _error;
  bool _sending = false;
  final _scroll = ScrollController(keepScrollOffset: false);
  final _recentScroll = ScrollController();
  final _directoryNavigation = MobileDirectoryNavigation();
  bool _foreground = true;
  bool get _visible =>
      widget.visible &&
      _foreground &&
      (ModalRoute.of(context)?.isCurrent ?? true);
  bool get _atBottom =>
      !_scroll.hasClients ||
      _scroll.offset - _scroll.position.minScrollExtent < 48;
  bool _showContacts = false;
  final TextEditingController _draft = TextEditingController();
  int? _reportedUnread;
  late StreamSubscription<String> _changes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_confirmRead);
    _changes = _history.changes.listen(_historyChanged);
    _scheduleUnread();
  }

  @override
  void didUpdateWidget(covariant MobileChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.history != _history) {
      unawaited(_changes.cancel());
      _changes = _history.changes.listen(_historyChanged);
      _reportedUnread = null;
      _peer = null;
      _profile = null;
      _error = null;
      _draft.clear();
      _directoryNavigation.path.clear();
      _directoryNavigation.scrollOffset = 0;
      _scheduleUnread();
    }
    if (widget.visible != oldWidget.visible && _peer != null) {
      final peer = _peer;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || peer != _peer) return;
        if (widget.visible) {
          _publishHeader();
        } else {
          widget.onConversationChanged?.call(null);
        }
      });
      if (widget.visible) _afterMessages(scroll: _atBottom);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _afterMessages(scroll: _atBottom);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _afterMessages(scroll: _atBottom);
  }

  void _historyChanged(String peer) {
    if (!mounted) return;
    setState(() {});
    if (_peer == peer && _atBottom) _afterMessages();
    _scheduleUnread();
  }

  void _scheduleUnread() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _reportedUnread == _history.unreadCount) return;
      _reportedUnread = _history.unreadCount;
      widget.onUnreadChanged?.call(_history.unreadCount);
    });
  }

  void _confirmRead() {
    final peer = _peer;
    if (peer == null || !_visible || !_atBottom) return;
    _history.markRead(peer);
  }

  int _bottomScrollGeneration = 0;

  void _afterMessages({bool scroll = true}) {
    final peer = _peer;
    final generation = ++_bottomScrollGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_visible ||
          peer != _peer ||
          generation != _bottomScrollGeneration) {
        return;
      }
      if (scroll && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.minScrollExtent);
      }
      _confirmRead();
    });
  }

  @override
  void dispose() {
    if (_peer case final peer?) _history.drafts[peer] = _draft.text;
    unawaited(_changes.cancel());
    WidgetsBinding.instance.removeObserver(this);
    _recentScroll.dispose();
    _scroll.dispose();
    _draft.dispose();
    super.dispose();
  }

  void _openContact(MobilePortalContact contact) {
    final id = contact.userId;
    if (!mounted || !_history.people.containsKey(id)) return;
    if (_peer case final peer?) _history.drafts[peer] = _draft.text;
    _draft.text = _history.drafts[id] ?? '';
    setState(() {
      _peer = id;
      _showContacts = false;
      _profile = contact;
      _error = null;
    });
    _afterMessages();
    _publishHeader();
  }

  void _publishHeader() {
    widget.onConversationChanged?.call((
      owner: _history.owner,
      title: _profile?.name ?? '',
      back: _leaveConversation,
      profile: () {
        final person = _profile;
        if (mounted && person != null) {
          showMobileContact(context, person, widget.loadContact);
        }
      },
    ));
  }

  void _send({Uint8List? imageBytes}) {
    final peer = _peer;
    final text = _draft.text.trim();
    if (!widget.enabled || peer == null || (text.isEmpty && imageBytes == null)) {
      return;
    }
    if (!BusinessAccess.send || !BusinessAccess.chat) {
      setState(() {
        _error = RemoteFeatures.current.description(RemoteFeature.sendMessages);
      });
      return;
    }
    _history.add(
      peer,
      MobileChatLine(
        imageBytes == null ? text : '[图片]',
        mine: true,
        state: '已发送',
        type: imageBytes == null ? 'txt' : 'img',
        imageBytes: imageBytes,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    if (imageBytes == null) {
      _draft.clear();
      _history.drafts.remove(peer);
    }
    _error = null;
    _afterMessages();
  }

  Future<void> _selectImage() async {
    final peer = _peer;
    if (_sending || peer == null || !widget.enabled) return;
    final history = _history;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: '图片',
            uniformTypeIdentifiers: ['public.image'],
            extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'],
          ),
        ],
      );
      if (file == null || !mounted || history != _history || _peer != peer) {
        return;
      }
      if (await file.length() > 20 * 1024 * 1024) {
        throw const MobileMessagesRequestException('图片大小不能超过20MB');
      }
      final bytes = await file.readAsBytes();
      if (!mounted || history != _history || _peer != peer) return;
      if (bytes.isEmpty) throw const MobileMessagesRequestException('图片为空');
      final send = await showDialog<bool>(
        context: context,
        useRootNavigator: !EcjtuPaneDialogScope.contains(context),
        animationStyle: AnimationStyle.noAnimation,
        builder: (context) => EcjtuDialog(
          title: const Text('发送图片'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360, maxHeight: 360),
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Text('图片无法显示'),
            ),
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
      if (send == true && mounted && history == _history && _peer == peer) {
        _send(imageBytes: bytes);
      }
    } on MobileMessagesRequestException catch (error) {
      if (mounted && history == _history && _peer == peer) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted && history == _history && _peer == peer) {
        setState(() => _error = '图片读取失败，请重新选择');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _insertEmoji(String code) {
    final text = mobileChatEmojiGlyph(code);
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
    final bytes = line.imageBytes;
    if (bytes != null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240, maxHeight: 240),
        child: InkWell(
          onTap: () {
            final items = <GalleryImage>[];
            var initial = 0;
            for (final candidate in _lines.where(
              (item) => item.type == 'img',
            )) {
              final data = candidate.imageBytes;
              if (data == null) continue;
              if (identical(candidate, line)) initial = items.length;
              items.add(GalleryImage(bytes: data));
            }
            if (items.isEmpty) items.add(GalleryImage(bytes: bytes));
            openImageGallery(context, items, initialIndex: initial);
          },
          child: Image.memory(
            bytes,
            cacheWidth: (240 * MediaQuery.devicePixelRatioOf(context)).ceil(),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Text('图片无法显示'),
          ),
        ),
      );
    }
    return const Text('图片无法显示');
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
    if (!mounted) return;
    final peer = _peer;
    if (peer == null) return;
    _history.drafts[peer] = _draft.text;
    setState(() {
      _peer = null;
      _error = null;
    });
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
                  kind: MessageActionStyle.quiet,
                  label: '关闭',
                  onPressed: () => setState(() => _error = null),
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
              if (mobile) {
                return EcjtuMobileDirectoryDetail(
                  directory: navigation,
                  onDismissed: widget.onConversationDismissed,
                  business: conversation,
                  showBusiness: _peer != null,
                  retainBusiness: false,
                  onBusinessBack: _leaveConversation,
                );
              }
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

  Widget _buildNavigation() {
    final conversationIds = _history.recent;
    return MobileChatSurface(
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
                const Spacer(),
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
                  loadDirectory: widget.loadDirectory,
                  searchContacts: widget.searchContacts,
                  loadContact: widget.loadContact,
                  ownUserId: _history.owner,
                  onChat: _openContact,
                ),
              )
            else if (conversationIds.isEmpty)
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
                      itemCount: conversationIds.length,
                      itemBuilder: (context, index) {
                        final id = conversationIds[index];
                        final person = _history.people[id]!;
                        final preview = _history.lines(id).last.text;
                        return ListTile(
                          minTileHeight: EcjtuMetrics.phoneLayout(context) ? 72 : null,
                          contentPadding: EcjtuMetrics.phoneLayout(context)
                              ? EdgeInsets.zero
                              : null,
                          selected: _peer == id,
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
                          subtitle: Text(
                            preview,
                            style: const TextStyle(fontSize: 15),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: _history.unread(id) > 0
                              ? SmartWorkUnreadBadge(count: _history.unread(id))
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
  }

  Widget _buildConversation({bool sharedHeader = false}) => MobileChatConversation(
    sharedHeader: sharedHeader,
    peer: _peer,
    peerName: _profile?.name,
    profile: _profile,
    historyLoading: false,
    lines: _lines,
    scroll: _scroll,
    connected: widget.enabled,
    sending: _sending,
    draft: _draft,
    lineContent: _lineContent,
    onEmojiSelected: _insertEmoji,
    onImage: _selectImage,
    onSend: _send,
    onProfile: (person) => showMobileContact(context, person, widget.loadContact),
    onBack: _leaveConversation,
  );
}
