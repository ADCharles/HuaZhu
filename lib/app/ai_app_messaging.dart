import 'dart:async';

import '../features/ai/ai_models.dart';
import '../features/workbench/mobile_messages_models.dart';

typedef AiMessagingCheck = void Function();

class AiMessagingPageBinding {
  Object? _chatOwner, _messagesOwner;
  String? _chatAccount, _messagesAccount;
  Future<void> Function(MobilePortalContact, String?, AiMessagingCheck)?
  _openChat;
  List<MobilePortalContact> Function()? _chatContacts;
  Map<String, Object?> Function(String?, int, int)? _readChat;
  Future<void> Function()? _submitChat;
  Future<void> Function()? _showChat;
  void Function(String, String, List<MobilePortalContact>)? _compose;
  Map<String, Object?> Function()? _readMessages;
  Future<void> Function()? _submitMessages;

  void attachChat({
    required Object owner,
    required String accountId,
    required Future<void> Function(
      MobilePortalContact,
      String?,
      AiMessagingCheck,
    )
    open,
    required List<MobilePortalContact> Function() contacts,
    required Map<String, Object?> Function(String?, int, int) read,
    required Future<void> Function() submit,
  }) {
    _chatOwner = owner;
    _chatAccount = accountId;
    _openChat = open;
    _chatContacts = contacts;
    _readChat = read;
    _submitChat = submit;
  }

  void detachChat(Object owner) {
    if (!identical(owner, _chatOwner)) return;
    _chatOwner = null;
    _chatAccount = null;
    _openChat = null;
    _chatContacts = null;
    _readChat = null;
    _submitChat = null;
  }

  void attachMessages({
    required Object owner,
    required String accountId,
    required Future<void> Function() showChat,
    required void Function(String, String, List<MobilePortalContact>) compose,
    required Map<String, Object?> Function() read,
    required Future<void> Function() submit,
  }) {
    _messagesOwner = owner;
    _messagesAccount = accountId;
    _showChat = showChat;
    _compose = compose;
    _readMessages = read;
    _submitMessages = submit;
  }

  void detachMessages(Object owner) {
    if (!identical(owner, _messagesOwner)) return;
    _messagesOwner = null;
    _messagesAccount = null;
    _showChat = null;
    _compose = null;
    _readMessages = null;
    _submitMessages = null;
  }

  List<MobilePortalContact> contacts(String accountId) =>
      _chatAccount == accountId ? _chatContacts?.call() ?? [] : [];

  Map<String, Object?> readChat(
    String accountId, {
    String? contactId,
    int offset = 0,
    int limit = 20,
  }) => _chatAccount == accountId
      ? _readChat?.call(contactId, offset, limit) ?? _unavailable
      : _unavailable;

  Map<String, Object?> readMessages(String accountId) =>
      _messagesAccount == accountId
      ? _readMessages?.call() ?? _unavailable
      : _unavailable;

  Future<void> openChat(
    String accountId,
    MobilePortalContact contact, {
    String? text,
    required AiMessagingCheck check,
  }) async {
    check();
    if (_chatAccount != accountId || _openChat == null) {
      if (_messagesAccount != accountId || _showChat == null)
        throw _pageUnavailable;
      await _showChat!();
      check();
    }
    if (_chatAccount != accountId || _openChat == null) throw _pageUnavailable;
    await _openChat!(contact, text, check);
    check();
  }

  void compose(
    String accountId,
    String title,
    String body,
    List<MobilePortalContact> recipients,
  ) {
    if (_messagesAccount != accountId || _compose == null)
      throw _pageUnavailable;
    _compose!(title, body, recipients);
  }

  Future<bool> submitChat(
    String accountId, {
    required Future<bool> Function() approve,
    required AiMessagingCheck check,
  }) async {
    check();
    final before = readChat(accountId);
    if (before['available'] != true ||
        before['sending'] == true ||
        before['connected'] != true ||
        (before['draft'] as String? ?? '').trim().isEmpty) {
      throw _pageUnavailable;
    }
    final owner = _chatOwner;
    if (!await approve()) return false;
    check();
    final after = readChat(accountId);
    if (!identical(owner, _chatOwner) ||
        before['contactId'] != after['contactId'] ||
        before['draft'] != after['draft'] ||
        after['sending'] == true ||
        _submitChat == null) {
      throw const AiToolException('draft_changed', '聊天草稿已更改，请重新确认');
    }
    await _submitChat!();
    check();
    return true;
  }

  Future<bool> submitMessages(
    String accountId, {
    required Future<bool> Function() approve,
    required AiMessagingCheck check,
  }) async {
    check();
    final before = readMessages(accountId);
    if (before['available'] != true ||
        before['compose'] != true ||
        before['sending'] == true) {
      throw _pageUnavailable;
    }
    final owner = _messagesOwner;
    if (!await approve()) return false;
    check();
    final after = readMessages(accountId);
    if (!identical(owner, _messagesOwner) ||
        before['title'] != after['title'] ||
        before['body'] != after['body'] ||
        before['recipientIds'].toString() != after['recipientIds'].toString() ||
        before['imageCount'] != after['imageCount'] ||
        after['sending'] == true ||
        _submitMessages == null) {
      throw const AiToolException('draft_changed', '消息草稿已更改，请重新确认');
    }
    await _submitMessages!();
    check();
    return true;
  }

  static const _unavailable = <String, Object?>{
    'state':'page_not_connected',
    'hint':'消息页面尚未连接，暂时无法确认内容。',
    'available': false,
    'cached': true,
  };
  static const _pageUnavailable = AiToolException(
    'data_unavailable',
    '消息页面尚未准备好',
  );
}

class AiAppMessaging {
  AiAppMessaging({
    required this.readAccountId,
    required this.readAuthSystem,
    required this.enabled,
    required this.loadDirectory,
    required this.searchContacts,
    required this.loadContact,
    required this.showMessages,
    required this.binding,
    this.loadRecipientDirectory,
    this.isCancelled,
  });

  final String? Function() readAccountId;
  final String? Function() readAuthSystem;
  final bool Function() enabled;
  final Future<MobilePortalDirectory> Function(String) loadDirectory;
  final Future<MobilePortalDirectory> Function(String)? loadRecipientDirectory;
  final Future<List<MobilePortalContact>> Function(String) searchContacts;
  final Future<MobilePortalContact> Function(String) loadContact;
  final FutureOr<void> Function() showMessages;
  final AiMessagingPageBinding binding;
  final bool Function()? isCancelled;
  String? _account;
  int _generation = 0;
  final _contacts = <String, MobilePortalContact>{};
  final _organizations = <String, MobilePortalOrganization>{};
  String _lastAction = '';

  bool get available =>
      readAccountId()?.isNotEmpty == true &&
      readAuthSystem() == 'mobile' &&
      enabled();

  void _syncAccount() {
    final account = readAccountId();
    if (_account == account) return;
    _account = account;
    _generation++;
    _contacts.clear();
    _organizations.clear();
    _lastAction = '';
  }

  ({String account, int generation}) _start() {
    _syncAccount();
    if (readAuthSystem() != 'mobile') {
      throw const AiToolException(
        'auth_system_required',
        '此功能属于移动华交。是否要切换到移动华交？它的速度更快、功能更全。',
      );
    }
    if (!available)
      throw const AiToolException('data_unavailable', '消息功能当前不可用');
    final run = (account: _account!, generation: _generation);
    _check(run);
    return run;
  }

  void _check(({String account, int generation}) run) {
    _syncAccount();
    if (isCancelled?.call() == true ||
        run.account != _account ||
        run.generation != _generation) {
      throw const AiToolException('cancelled', '操作已停止');
    }
    if (!available)
      throw const AiToolException('data_unavailable', '消息功能当前不可用');
  }

  void _remember(Iterable<MobilePortalContact> contacts) {
    for (final contact in contacts) {
      if (contact.userId.trim().isNotEmpty) _contacts[contact.userId] = contact;
    }
  }

  MobilePortalContact _contact(String id) {
    _remember(binding.contacts(_account!));
    final contact = _contacts[id];
    if (contact == null)
      throw const AiToolException('invalid_contact', '请先从通讯录或会话目录选择真实联系人');
    return contact;
  }

  Future<void> search(String query) async {
    if (query.trim().isEmpty || query.length > 128)
      throw const AiToolException('invalid_arguments', '请填写联系人搜索词');
    final run = _start();
    final result = await searchContacts(query.trim());
    _check(run);
    _remember(result);
    _lastAction = 'contacts.search';
  }

  Future<void> directory({
    String parentId = '-1',
    bool recipientScope = false,
  }) async {
    final run = _start();
    if (parentId != '-1' && !_organizations.containsKey(parentId)) {
      throw const AiToolException('invalid_directory', '请使用通讯录返回的真实组织编号');
    }
    final loader = recipientScope ? loadRecipientDirectory : loadDirectory;
    if (loader == null)
      throw const AiToolException('data_unavailable', '收件人目录当前不可用');
    final result = await loader(parentId);
    _check(run);
    _remember(result.contacts);
    for (final org in result.organizations) _organizations[org.id] = org;
    _lastAction = 'contacts.directory';
  }

  Future<void> readContact(String id) async {
    final run = _start();
    _contact(id);
    final result = await loadContact(id);
    _check(run);
    if (result.userId != id)
      throw const AiToolException('invalid_contact', '联系人返回结果不匹配');
    _remember([result]);
    _lastAction = 'contacts.read';
  }

  Future<void> openChat(String id, {String? text}) async {
    if (text != null && (text.trim().isEmpty || text.length > 8000)) {
      throw const AiToolException('invalid_arguments', '请填写有效的聊天内容');
    }
    final run = _start();
    final contact = _contact(id);
    await showMessages();
    _check(run);
    await binding.openChat(
      run.account,
      contact,
      text: text,
      check: () => _check(run),
    );
    _lastAction = text == null ? 'chat.open' : 'chat.prepare';
  }

  Future<void> compose(
    String title,
    String body,
    List<String> recipientIds,
  ) async {
    if (title.trim().isEmpty ||
        title.length > 200 ||
        body.trim().isEmpty ||
        body.length > 16000 ||
        recipientIds.isEmpty ||
        recipientIds.length > 50 ||
        recipientIds.toSet().length != recipientIds.length) {
      throw const AiToolException('invalid_arguments', '请填写标题、正文和真实收件人');
    }
    final run = _start();
    final recipients = recipientIds.map(_contact).toList();
    await showMessages();
    _check(run);
    binding.compose(run.account, title, body, recipients);
    _lastAction = 'messages.compose';
  }

  Map<String, Object?> _status() => {
    'available': available,
    'authSystem': readAuthSystem(),
    'requiredAuthSystem': 'mobile',
    'state':_account==null?'no_account':readAuthSystem()!='mobile'?'requires_mobile':!enabled()?'disabled':'ready',
    'cached': true,
    'lastAction': _lastAction,
  };

  Map<String, Object?> readContacts(Map<String, Object?> args) {
    _syncAccount();
    if (!available) return _status();
    _remember(binding.contacts(_account!));
    final query = (args['query'] as String? ?? '').trim().toLowerCase();
    final offset = _offset(args);
    final limit = _limit(args);
    final contacts = _contacts.values
        .where(
          (c) => '${c.name} ${c.organization}'.toLowerCase().contains(query),
        )
        .toList();
    return {
      ..._status(),
      'source': 'contacts',
      'state': contacts.isNotEmpty?'ready':_contacts.isEmpty && _organizations.isEmpty && !_lastAction.startsWith('contacts.')?'not_loaded':'empty',
      if(contacts.isEmpty) 'nextAction':query.isEmpty?'contacts.directory':'contacts.search',
      'total': contacts.length,
      'offset': offset,
      'nextOffset': offset + limit < contacts.length ? offset + limit : null,
      'contacts': [
        for (final c in contacts.skip(offset).take(limit)) _contactJson(c),
      ],
      'organizations': [
        for (final o
            in _organizations.values
                .where((o) => o.name.toLowerCase().contains(query))
                .take(limit))
          {'id': o.id, 'name': o.name},
      ],
    };
  }

  Map<String, Object?> readChat(Map<String, Object?> args) {
    _syncAccount();
    if (!available) return _status();
    final id = args['id'] as String? ?? args['contactId'] as String?;
    if (id != null) _contact(id);
    return {
      ..._status(),
      'source': 'chat',
      ...binding.readChat(
        _account!,
        contactId: id,
        offset: _offset(args),
        limit: _limit(args),
      ),
    };
  }

  Map<String, Object?> readMessages(Map<String, Object?> args) {
    _syncAccount();
    if (!available) return _status();
    return {
      ..._status(),
      'source': 'messages',
      ...binding.readMessages(_account!),
    };
  }

  List<AiSemanticAction> get actions {
    AiActionArgument text(
      String name,
      String title, {
      bool required = true,
      int maxLength = 160,
    }) => AiActionArgument(
      name: name,
      title: title,
      required: required,
      maxLength: maxLength,
    );
    final contactId = text('contactId', '通讯录或会话目录中的联系人编号');
    AiSemanticAction action(
      String id,
      String title,
      String description,
      List<AiActionArgument> arguments,
      FutureOr<void> Function(Map<String, Object?>) invoke,
    ) => AiSemanticAction(
      id: id,
      title: title,
      description: description,
      featureId: 'messages',
      kind: id == 'chat.open' ? AiActionKind.openFeature : AiActionKind.button,
      isAvailable: () => available,
      arguments: arguments,
      invoke: invoke,
    );
    return [
      action(
        'contacts.search',
        '搜索通讯录',
        '按真实姓名关键词搜索移动华交联系人，结果读取contacts；不可猜联系人编号。',
        [text('query', '姓名关键词', maxLength: 128)],
        (a) => search(a['query'] as String),
      ),
      action(
        'contacts.directory',
        '读取通讯录目录',
        '不填parentId从真实根目录开始，后续只用返回的组织id；recipientScope读取学校消息收件人目录。',
        [
          text('parentId', '组织编号', required: false),
          AiActionArgument(
            name: 'recipientScope',
            title: '学校消息收件人目录',
            type: AiArgumentType.boolean,
          ),
        ],
        (a) => directory(
          parentId: a['parentId'] as String? ?? '-1',
          recipientScope: a['recipientScope'] == true,
        ),
      ),
      action(
        'contacts.read',
        '读取已发现联系人',
        '按真实目录contactId复用联系人详情加载器。',
        [contactId],
        (a) => readContact(a['contactId'] as String),
      ),
      action('contacts.read_cache', '读取通讯录缓存', '只读已发现联系人和组织，不额外请求学校。', [], (_) {
        _start();
        readContacts({});
        _lastAction = 'contacts.read_cache';
      }),
      action(
        'chat.open',
        '打开即时聊天',
        '使用通讯录真实contactId打开应用已有会话，不发送消息。',
        [contactId],
        (a) => openChat(a['contactId'] as String),
      ),
      action(
        'chat.prepare',
        '准备即时聊天消息',
        '给某人发条消息说你好属于即时聊天；打开真实会话并填text草稿，由用户确认发送。',
        [contactId, text('text', '聊天内容', maxLength: 8000)],
        (a) => openChat(a['contactId'] as String, text: a['text'] as String),
      ),
      action(
        'chat.read',
        '读取聊天缓存',
        '读取应用已收到的会话列表和聊天内容，不自动拉取或发送。',
        [text('contactId', '联系人编号', required: false)],
        (a) {
          _start();
          readChat(a);
          _lastAction = 'chat.read';
        },
      ),
      action(
        'messages.compose',
        '准备学校消息',
        '明确标题和正文时使用；真实recipientIds以逗号分隔，填入原消息草稿，由用户确认发送。',
        [
          text('title', '标题', maxLength: 200),
          text('body', '正文', maxLength: 16000),
          text('recipientIds', '通讯录中的收件人编号，逗号分隔', maxLength: 8192),
        ],
        (a) => compose(
          a['title'] as String,
          a['body'] as String,
          (a['recipientIds'] as String)
              .split(',')
              .map((id) => id.trim())
              .toList(),
        ),
      ),
    ];
  }

  static Map<String, Object?> _contactJson(MobilePortalContact c) => {
    'id': c.userId,
    'name': c.name,
    'organization': c.organization,
  };
  static int _offset(Map<String, Object?> args) {
    final value = args['offset'] ?? 0;
    if (value is! int || value < 0)
      throw const AiToolException('invalid_arguments', '分页参数不正确');
    return value;
  }

  static int _limit(Map<String, Object?> args) {
    final value = args['limit'] ?? 20;
    if (value is! int || value < 1 || value > 50)
      throw const AiToolException('invalid_arguments', '分页参数不正确');
    return value;
  }
}
