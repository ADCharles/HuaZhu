import 'package:flutter/widgets.dart';

import '../../data/app_models.dart';
import '../../data/demo_accounts.dart';
import '../../widgets/ecjtu_mobile_shell.dart' show MobileConversationHeader;
import '../settings/settings_models.dart';
import 'mobile_chat_timeline.dart';
import 'mobile_messages_models.dart';
import 'mobile_messages_page.dart';

class LocalCommunication extends StatefulWidget {
  const LocalCommunication({
    super.key,
    required this.accountIndex,
    required this.onBack,
    this.visible = true,
    this.settings = const AppSettings(),
    this.onSettingsChanged,
    this.onOpenApplicationLink,
    this.onMessagesChanged,
    this.onChatUnreadChanged,
    this.startChat = false,
    this.backLabel = '返回',
    this.initialSection = 0,
    this.navigationRevision = 0,
    this.onSectionChanged,
    this.showNavigation = true,
    this.onConversationChanged,
    this.onConversationDismissed,
  }) : assert(initialSection == 0 || initialSection == 1);

  final int accountIndex;
  final VoidCallback onBack;
  final bool visible;
  final AppSettings settings;
  final ValueChanged<AppSettings>? onSettingsChanged;
  final ValueChanged<Uri>? onOpenApplicationLink;
  final ValueChanged<MobileMessagesResult>? onMessagesChanged;
  final ValueChanged<int>? onChatUnreadChanged;
  final bool startChat;
  final String backLabel;
  final int initialSection;
  final int navigationRevision;
  final ValueChanged<int>? onSectionChanged;
  final bool showNavigation;
  final ValueChanged<MobileConversationHeader?>? onConversationChanged;
  final VoidCallback? onConversationDismissed;

  @override
  State<LocalCommunication> createState() => _LocalCommunicationState();
}

class _LocalCommunicationState extends State<LocalCommunication> {
  late AppSettings _settings = widget.settings;
  bool _conversationOpen = false;

  @override
  void didUpdateWidget(covariant LocalCommunication oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = oldWidget.accountIndex != widget.accountIndex;
    if (oldWidget.settings != widget.settings || changed) {
      _settings = widget.settings;
    }
    if (_conversationOpen && (changed || !_settings.messagesEnabled)) {
      _conversationOpen = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_conversationOpen) {
          widget.onConversationChanged?.call(null);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = LocalCommunicationData.forAccount(widget.accountIndex);
    return MobileMessagesPage(
      key: ValueKey(data.chat.owner),
      visible: widget.visible,
      authMode: AuthMode.mobile,
      offline: false,
      loadMessages: data.loadMessages,
      loadDetail: data.loadDetail,
      markRead: data.markRead,
      loadDirectory: data.loadDirectory,
      loadRecipientDirectory: data.loadDirectory,
      searchContacts: data.searchContacts,
      loadContact: data.loadContact,
      sendMessage: data.sendMessage,
      sendImageMessage: data.sendImageMessage,
      chatHistory: data.chat,
      onBack: widget.onBack,
      settings: _settings,
      onSettingsChanged: (value) {
        setState(() => _settings = value);
        widget.onSettingsChanged?.call(value);
      },
      onOpenApplicationLink: widget.onOpenApplicationLink,
      onMessagesChanged: widget.onMessagesChanged,
      onChatUnreadChanged: widget.onChatUnreadChanged,
      startChat: widget.startChat || _settings.autoConnectMessages,
      backLabel: widget.backLabel,
      initialSection: widget.initialSection,
      navigationRevision: widget.navigationRevision,
      onSectionChanged: widget.onSectionChanged,
      showNavigation: widget.showNavigation,
      onConversationChanged: (header) {
        _conversationOpen = header != null;
        widget.onConversationChanged?.call(header);
      },
      onConversationDismissed: widget.onConversationDismissed,
    );
  }
}

class LocalCommunicationData {
  factory LocalCommunicationData.forAccount(int index) {
    RangeError.checkValueInInterval(index, 1, DemoAccounts.ids.length, 'index');
    return _accounts.putIfAbsent(index, () => LocalCommunicationData._(index));
  }

  LocalCommunicationData._(this.index)
    : chat = MobileChatHistory(
        DemoAccounts.identity(index).studentId,
        DemoAccounts.contacts(index),
      ),
      _messages = DemoAccounts.messages(index) {
    _messages = _messages.copyWith(
      messages: List.unmodifiable(_messages.messages),
      updatedAt: _messages.updatedAt ?? DemoAccounts.updatedAt,
    );
    for (final peer in chat.people.keys.take(2).toList().reversed) {
      chat.add(
        peer,
        const MobileChatLine('课程资料已经整理好了。', timestamp: 1790816400000),
        read: true,
      );
      chat.add(
        peer,
        const MobileChatLine(
          '收到，谢谢。',
          mine: true,
          state: '已读',
          timestamp: 1790816460000,
        ),
      );
    }
  }

  static final _accounts = <int, LocalCommunicationData>{};
  final int index;
  final MobileChatHistory chat;
  MobileMessagesResult _messages;
  MobileMessagesResult get messages => _messages;
  int _sequence = 0;

  Future<MobileMessagesResult> loadMessages({
    bool force = false,
    bool offline = false,
  }) async => _messages.copyWith(cached: offline && !force);

  Future<MobileMessage> loadDetail(String id, {bool offline = false}) async =>
      _messages.messages.firstWhere(
        (message) => message.id == id,
        orElse: () => throw const MobileMessagesRequestException('找不到这条消息'),
      );

  Future<MobileMessagesResult> markRead(
    String id, {
    bool offline = false,
    Iterable<String> additionalIds = const [],
  }) async {
    final ids = {id, ...additionalIds};
    if (!_messages.messages.map((m) => m.id).toSet().containsAll(ids)) {
      throw const MobileMessagesRequestException('找不到这条消息');
    }
    return _messages = _messages.copyWith(
      messages: List.unmodifiable([
        for (final message in _messages.messages)
          if (!message.sent && ids.contains(message.id))
            message.copyWith(read: true)
          else
            message,
      ]),
      updatedAt: DateTime.now(),
    );
  }

  Future<MobilePortalDirectory> loadDirectory(String parentId) async =>
      DemoAccounts.directory(index, parentId);

  MobilePortalContact _contact(String id) =>
      chat.people[id] ?? (throw const MobileMessagesRequestException('找不到联系人'));

  Future<MobilePortalContact> loadContact(String id) async => _contact(id);

  Future<List<MobilePortalContact>> searchContacts(String keyword) async {
    final query = keyword.trim().toLowerCase();
    return [
      for (final person in chat.people.values)
        if ([
          person.name,
          person.userId,
          person.organization,
          person.phone,
          ...person.details.values,
        ].any((value) => value.toLowerCase().contains(query)))
          person,
    ];
  }

  Future<MobileMessagesResult> sendMessage(
    String title,
    String body,
    List<MobilePortalContact> recipients,
  ) => sendImageMessage(title, body, recipients, const []);

  Future<MobileMessagesResult> sendImageMessage(
    String title,
    String body,
    List<MobilePortalContact> recipients,
    List<MobileMessageImage> images,
  ) async {
    final ids = recipients.map((person) => person.userId).toSet();
    if (ids.isEmpty) {
      throw const MobileMessagesRequestException('请选择接收者');
    }
    final subject = title.trim();
    final text = body.trim();
    if (subject.isEmpty) {
      throw const MobileMessagesRequestException('请填写标题');
    }
    if (text.isEmpty && images.isEmpty) {
      throw const MobileMessagesRequestException('请填写正文或添加图片');
    }
    if (images.length > 9) {
      throw const MobileMessagesRequestException('最多添加9张图片');
    }
    for (final image in images) {
      if (image.bytes.isEmpty || image.bytes.length > 20 * 1024 * 1024) {
        throw const MobileMessagesRequestException('图片为空或超过20MB');
      }
    }
    final names = ids.map(_contact).map((person) => person.name).join('、');
    final now = DateTime.now();
    final sent = MobileMessage(
      id: 'out:demo-$index-local-${++_sequence}',
      title: subject,
      body: text,
      preview: text.isEmpty ? '[图片]' : text,
      sent: true,
      read: true,
      sender: DemoAccounts.identity(index).studentName,
      timestamp: now.millisecondsSinceEpoch,
      recipientIds: List.unmodifiable(ids),
      recipient: names,
      images: List.unmodifiable(images),
    );
    return _messages = _messages.copyWith(
      messages: List.unmodifiable([sent, ..._messages.messages]),
      updatedAt: now,
    );
  }
}
