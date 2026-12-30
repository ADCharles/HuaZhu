import '../../app/business_access.dart';
import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import '../../theme/ecjtu_glass.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import '../../platform/ios_platform.dart';
import '../../widgets/ecjtu_ios_navigation.dart';
import '../../widgets/ecjtu_swipe_back.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import '../../widgets/ecjtu_image_cache.dart';
import '../../widgets/ecjtu_mobile_shell.dart';
import '../../widgets/ecjtu_image_gallery.dart';
import 'package:file_selector/file_selector.dart';
import 'dart:async';
import '../settings/settings_models.dart';
import '../settings/settings_rows.dart';
import 'mobile_message_controls.dart';
import 'mobile_application_message_view.dart';

import 'package:flutter/material.dart';

import '../../data/app_models.dart';
import '../../app/ai_app_messaging.dart' show AiMessagingPageBinding;
import '../../data/demo_mode_data.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ecjtu_desktop_navigation_scope.dart';
import '../../widgets/ecjtu_desktop_shell.dart' show EcjtuDesktopLanding;
import 'mobile_messages_models.dart';
import 'mobile_chat_page.dart';
import 'mobile_contact_browser.dart';
import 'smart_work_widgets.dart';

typedef MobileMessagesLoader =
    Future<MobileMessagesResult> Function({bool force, bool offline});
typedef MobileMessageDetailLoader =
    Future<MobileMessage> Function(String id, {bool offline});
typedef MobileMessageReadHandler =
    Future<MobileMessagesResult> Function(String id, {bool offline});
typedef _BatchReadHandler =
    Future<MobileMessagesResult> Function(
      String id, {
      bool offline,
      Iterable<String> additionalIds,
    });
typedef MobileDirectoryLoader =
    Future<MobilePortalDirectory> Function(String parentId);
typedef MobileContactsSearcher =
    Future<List<MobilePortalContact>> Function(String keyword);
typedef MobileMessageSender =
    Future<MobileMessagesResult> Function(
      String title,
      String body,
      List<MobilePortalContact> recipients,
    );

class MobileMessagesPage extends StatefulWidget {
  const MobileMessagesPage({
    super.key,
    required this.visible,
    required this.authMode,
    required this.offline,
    required this.loadMessages,
    required this.loadDetail,
    required this.markRead,
    required this.loadDirectory,
    required this.loadRecipientDirectory,
    required this.searchContacts,
    required this.loadContact,
    required this.sendMessage,
    this.sendImageMessage,
    required this.loadChatIdentity,
    required this.onBack,
    this.demoMode = false,
    this.localDemo = false,
    this.demoAccountIndex = 1,
    this.settings = const AppSettings(),
    this.onSettingsChanged,
    this.onOpenApplicationLink,
    this.onMessagesChanged,
    this.onChatUnreadChanged,
    this.startChat = false,
    this.backLabel = '返回',
    this.aiBinding,
    this.aiAccountId,
    this.initialSection = 0,
    this.navigationRevision = 0,
    this.onSectionChanged,
    this.showNavigation = true,
    this.onConversationChanged,
    this.onConversationDismissed,
  });

  final bool visible;
  final AuthMode? authMode;
  final bool offline;
  final MobileMessagesLoader loadMessages;
  final MobileMessageDetailLoader loadDetail;
  final MobileMessageReadHandler markRead;
  final MobileDirectoryLoader loadDirectory;
  final MobileDirectoryLoader loadRecipientDirectory;
  final MobileContactsSearcher searchContacts;
  final Future<MobilePortalContact> Function(String) loadContact;
  final MobileMessageSender sendMessage;
  final Future<MobileMessagesResult> Function(
    String,
    String,
    List<MobilePortalContact>,
    List<MobileMessageImage>,
  )?
  sendImageMessage;
  final MobileChatIdentityLoader loadChatIdentity;
  final VoidCallback onBack;
  final bool demoMode;
  final bool localDemo;
  final int demoAccountIndex;
  final AppSettings settings;
  final ValueChanged<AppSettings>? onSettingsChanged;
  final ValueChanged<Uri>? onOpenApplicationLink;
  final ValueChanged<MobileMessagesResult>? onMessagesChanged;
  final ValueChanged<int>? onChatUnreadChanged;
  final bool startChat;
  final String backLabel;
  final AiMessagingPageBinding? aiBinding;
  final String? aiAccountId;
  final int initialSection;
  final int navigationRevision;
  final ValueChanged<int>? onSectionChanged;
  final bool showNavigation;
  final ValueChanged<MobileConversationHeader?>? onConversationChanged;
  final VoidCallback? onConversationDismissed;

  @override
  State<MobileMessagesPage> createState() => _MobileMessagesPageState();
}

class _MobileMessagesPageState extends State<MobileMessagesPage>
{
  MobileMessagesResult _result = const MobileMessagesResult();
  MobileMessage? _detail;
  bool _loading = false;
  bool _detailLoading = false;
  String? _error;
  int _generation = 0;
  int _accountGeneration = 0;
  int _mailTab = 0;
  late int _section = widget.initialSection;
  bool _compose = false;
  bool _recipientPicker = false;
  bool _sending = false;
  final List<MobileMessageImage> _composeImages = [];
  String? _composeError;
  final Set<String> _selectedRecipients = {};
  final Map<String, MobilePortalContact> _selectedContacts = {};
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  bool _chatStarted = false;
  bool _chatConversationOpen = false;
  int _detailGeneration = 0;
  Timer? _mailPollTimer;
  String? _applicationId;
  String _applicationName = '';
  bool _markingAll = false;
  int _visibleMessageCount = 45;

  @override
  void dispose() {
    widget.aiBinding?.detachMessages(this);
    _mailPollTimer?.cancel();
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _attachAiBinding();
    _chatStarted =
        (widget.startChat || _section == 1) && widget.settings.messagesEnabled;
    if (widget.settings.messagesEnabled &&
        (widget.visible || widget.startChat)) {
      unawaited(_load(force: false));
    }
    _mailPollTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (widget.visible &&
          widget.settings.messagesEnabled &&
          widget.authMode == AuthMode.mobile &&
          !widget.offline &&
          !_loading &&
          !_sending) {
        unawaited(_load(force: true));
      }
    });
  }

  @override
  void didUpdateWidget(covariant MobileMessagesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection ||
        oldWidget.navigationRevision != widget.navigationRevision) {
      _applySection(widget.initialSection);
    }
    final accountChanged = oldWidget.aiAccountId != widget.aiAccountId ||
        oldWidget.authMode != widget.authMode ||
        oldWidget.demoMode != widget.demoMode ||
        oldWidget.localDemo != widget.localDemo ||
        oldWidget.demoAccountIndex != widget.demoAccountIndex;
    final enabledChanged =
        oldWidget.settings.messagesEnabled != widget.settings.messagesEnabled;
    final offlineChanged = oldWidget.offline != widget.offline;
    if (accountChanged || enabledChanged || offlineChanged) {
      _generation++;
      _detailGeneration++;
      _loading = false;
      _detailLoading = false;
      _markingAll = false;
      _detailMemory.clear();
    }
    if (accountChanged) {
      _accountGeneration++;
      _result = const MobileMessagesResult();
      _detail = null;
      _error = null;
      _applicationId = null;
      _applicationName = '';
      _chatStarted = _section == 1 && widget.settings.messagesEnabled;
      _chatConversationOpen = false;
      _compose = _recipientPicker = _sending = false;
      _composeError = null;
      _composeImages.clear();
      _selectedContacts.clear();
      _selectedRecipients.clear();
      _titleController.clear();
      _bodyController.clear();
    }
    if (oldWidget.aiBinding != widget.aiBinding || accountChanged) {
      oldWidget.aiBinding?.detachMessages(this);
      _attachAiBinding();
    }
    if (enabledChanged) _chatStarted = widget.settings.messagesEnabled;
    if (widget.startChat && widget.settings.messagesEnabled) {
      _chatStarted = true;
    }
    if (widget.settings.messagesEnabled &&
        (enabledChanged ||
            (accountChanged && widget.startChat) ||
            (widget.visible && (accountChanged || offlineChanged || !oldWidget.visible)))) {
      unawaited(_load(force: offlineChanged && !widget.offline));
    }
  }

  void _applySection(int section) {
    ++_detailGeneration;
    _section = section;
    _detail = null;
    _detailLoading = false;
    _compose = false;
    _recipientPicker = false;
    if (section == 1) _chatStarted = true;
  }

  void _attachAiBinding() {
    final binding = widget.aiBinding;
    final accountId = widget.aiAccountId;
    if (binding == null || accountId == null || accountId.isEmpty) return;
    binding.attachMessages(
      owner: this,
      accountId: accountId,
      read: () => {
        'available':
            mounted &&
            widget.settings.messagesEnabled &&
            widget.authMode == AuthMode.mobile &&
            !widget.offline,
        'cached': true,
        'compose': _compose,
        'sending': _sending,
        'title': _titleController.text,
        'body': _bodyController.text,
        'recipientIds': _selectedContacts.keys.toList(),
        'recipients': [
          for (final contact in _selectedContacts.values)
            {'id': contact.userId, 'name': contact.name},
        ],
        'imageCount': _composeImages.length,
        'records': [
          for (final message in _result.messages.take(50))
            {
              'id': message.id,
              'title': message.title,
              'preview': message.preview,
              'sent': message.sent,
              'read': message.read,
            },
        ],
      },
      submit: _submitCompose,
      showChat: () async {
        if (!mounted ||
            !widget.settings.messagesEnabled ||
            widget.authMode != AuthMode.mobile ||
            widget.offline) {
          throw StateError('聊天功能当前不可用');
        }
        setState(() {
          _compose = false;
          _detail = null;
          _detailLoading = false;
          _section = 1;
          _chatStarted = true;
        });
        await WidgetsBinding.instance.endOfFrame;
      },
      compose: (title, body, contacts) {
        if (!mounted ||
            _sending ||
            widget.authMode != AuthMode.mobile ||
            widget.offline ||
            !widget.settings.messagesEnabled) {
          throw StateError('消息功能当前不可操作');
        }
        setState(() {
          _section = 0;
          _detail = null;
          _detailLoading = false;
          _recipientPicker = false;
          _compose = true;
          _composeError = null;
          _composeImages.clear();
          _titleController.text = title;
          _bodyController.text = body;
          _selectedContacts
            ..clear()
            ..addEntries(contacts.map((c) => MapEntry(c.userId, c)));
          _selectedRecipients
            ..clear()
            ..addAll(contacts.map((c) => c.userId));
        });
      },
    );
  }

  bool get _wideLayout => _phoneLayout && EcjtuMobileShell.splitOf(context);
  bool get _showPhoneTabs => widget.showNavigation && widget.settings.messagesEnabled &&
      (_wideLayout || !_chatConversationOpen || _section != 1);

  @override
  Widget build(BuildContext context) => EcjtuSwipeBack(
    enabled: !_chatConversationOpen,
    onBack: _back,
    child: _buildPage(context),
  );

  void _back() {
    if (_sending) return;
    if (_detail != null || _detailLoading) {
      _closeDetail();
    } else if (_recipientPicker && _compose) {
      setState(() => _recipientPicker = false);
    } else if (_compose) {
      setState(() => _compose = false);
    } else if (_applicationId != null && _section == 0) {
      setState(() => _applicationId = null);
    } else {
      widget.onBack();
    }
  }

  Widget _buildPage(BuildContext context) {
    if (_phoneLayout) {
      return Scaffold(
        backgroundColor: EcjtuGlass.of(context).mobileCanvas,
        extendBody: true,
        resizeToAvoidBottomInset: widget.showNavigation &&
            Theme.of(context).platform != TargetPlatform.iOS,
        body: EcjtuMobileInsets(
          bottom: !widget.showNavigation ? EcjtuMobileInsets.bottomOf(context) : _showPhoneTabs
              ? (IosPlatform.usesNativeTabs
                    ? EcjtuIosNavigationBar.heightFor(context)
                    : 76 + MediaQuery.viewPaddingOf(context).bottom)
              : 0,
          child: _buildContent(context),
        ),
        bottomNavigationBar: _showPhoneTabs
            ? Align(
                alignment: Alignment.bottomLeft,
                heightFactor: 1,
                child: SizedBox(
                  width: _wideLayout
                      ? EcjtuMobileShell.masterWidth(
                          MediaQuery.sizeOf(context).width,
                        )
                      : double.infinity,
                  child: _phoneTabBar(),
                ),
              )
            : null,
      );
    }
    return _buildContent(context);
  }

  bool get _phoneLayout =>
      Theme.of(context).platform == TargetPlatform.android ||
      Theme.of(context).platform == TargetPlatform.iOS;

  Widget _phoneTabBar() => EcjtuMobileNavigationBar(
    destinations: const [
      EcjtuMobileDestination('消息', 'communication_mail.svg'),
      EcjtuMobileDestination('聊天', 'desktop_messages.svg'),
    ],
    selectedIndex: _section,
    onSelected: (index) => setState(() {
      _applySection(index);
      widget.onSectionChanged?.call(index);
    }),
  );
  Widget _buildContent(BuildContext context) {
    if (!widget.settings.messagesEnabled) {
      return WorkbenchSubpageColumn(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 18),
            EcjtuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '通讯尚未开启',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    communicationBetaIntroduction,
                    style: TextStyle(fontSize: 14, height: 1.6),
                  ),
                  const SizedBox(height: 16),
                  MessageAction(
                    label: '开启通讯 (Beta)',
                    kind: MessageActionStyle.primary,
                    onPressed: _enableMessages,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final chatVisible =
        _section == 1 && !_compose && _detail == null && !_detailLoading;
    final blocked = chatVisible ? (!BusinessAccess.chat ? RemoteFeature.chatMessages : null)
        : !BusinessAccess.mail ? RemoteFeature.mail
        : _compose && !BusinessAccess.send ? RemoteFeature.sendMessages
        : _recipientPicker && !BusinessAccess.contacts ? RemoteFeature.contacts : null;
    final chatOwnsHeader = blocked == null && widget.showNavigation && Theme.of(context).platform == TargetPlatform.iOS;
    return LayoutBuilder(
      builder: (context, constraints) {
        final splitMail =
            (_wideLayout || (!_phoneLayout && constraints.maxWidth >= 760)) &&
            !chatVisible && blocked == null;
        return SizedBox(
          height: constraints.hasBoundedHeight
              ? constraints.maxHeight
              : MediaQuery.sizeOf(context).height,
          child: Padding(
            padding:
                splitMail ||
                    _wideLayout ||
                    (_phoneLayout && chatVisible)
                ? EdgeInsets.zero
                : EdgeInsets.fromLTRB(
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
                    _phoneLayout ? 0 : 16,
                  ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!splitMail) ...[
                  if (!_phoneLayout ||
                      _wideLayout ||
                      !(_section == 1 && _chatConversationOpen) ||
                      _compose ||
                      _detail != null ||
                      _detailLoading ||
                      _applicationId != null) ...[
                    if ((widget.showNavigation || _compose || _detail!=null || _detailLoading || _applicationId!=null) &&
                        !((_wideLayout || chatOwnsHeader) && chatVisible)) ...[
                      _buildHeader(),
                      SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
                    ],
                  ],
                  if ((!chatVisible || !_phoneLayout) &&
                      !_compose &&
                      ((_detail == null && !_detailLoading) ||
                          EcjtuMobileShell.splitOf(
                            context,
                            constraints.maxWidth,
                          )))
                    _buildToolbar(),
                ],
                if (!splitMail && !(_wideLayout && chatVisible) && !chatVisible)
                  const SizedBox(height: 12),
                if (blocked == null && !_chatConversationOpen)
                  FeatureAdvisory(chatVisible ? RemoteFeature.chatMessages
                      : _recipientPicker ? RemoteFeature.contacts
                      : _compose ? RemoteFeature.sendMessages : RemoteFeature.mail,
                      bounded:true),
                Expanded(
                  key: const ValueKey('communication-retained-content'),
                  child: Stack(
                    children: [
                      if (BusinessAccess.chat && _chatStarted && widget.authMode == AuthMode.mobile)
                        Positioned.fill(
                          child: Offstage(
                            key: const ValueKey('chat-session'),
                            offstage: !chatVisible,
                            child: TickerMode(
                              enabled: chatVisible && widget.visible,
                              child: MobileChatPage(
                                aiBinding: widget.aiBinding,
                                aiAccountId: widget.aiAccountId,
                                navigationHeader:
                                    (_wideLayout || chatOwnsHeader)
                                    ? _buildHeader()
                                    : null,
                                demoMode: widget.demoMode,
                                demoAccountIndex: widget.demoAccountIndex,
                                visible:
                                    widget.visible &&
                                    chatVisible &&
                                    !widget.offline,
                                enabled: !widget.offline,
                                deviceRecovery:
                                    widget.settings.mobileDeviceRecovery,
                                onEnableDeviceRecovery: () =>
                                    widget.onSettingsChanged?.call(
                                      widget.settings.copyWith(
                                        mobileDeviceRecovery: true,
                                      ),
                                    ),
                                loadIdentity: widget.loadChatIdentity,
                                searchContacts: widget.searchContacts,
                                loadContact: widget.loadContact,
                                loadDirectory: widget.loadDirectory,
                                onUnreadChanged: widget.onChatUnreadChanged,
                                onConversationDismissed: widget.onConversationDismissed,
                                onConversationChanged: (header) {
                                  widget.onConversationChanged?.call(header);
                                  final open = header != null;
                                  if (mounted && _chatConversationOpen != open)
                                    setState(
                                      () => _chatConversationOpen = open,
                                    );
                                },
                              ),
                            ),
                          ),
                        ),
                      if (blocked != null)
                        Positioned.fill(child: FeatureUnavailable(blocked,inline:true))
                      else if (!chatVisible)
                        Positioned.fill(
                          child: splitMail
                              ? _buildSplitMessages()
                              : !_compose && _detail == null && !_detailLoading
                              ? _buildList()
                              : SingleChildScrollView(
                                  padding: EdgeInsets.only(
                                    bottom: EcjtuMobileInsets.bottomOf(context),
                                  ),
                                  child: _detail != null || _detailLoading
                                      ? _buildDetail()
                                      : _buildCompose(),
                                ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSplitMessages() {
    final directory = Builder(
      builder: (context) {
        final metrics = EcjtuMetrics.columnForContext(
          context,
          MediaQuery.sizeOf(context),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            metrics.horizontalPadding,
            metrics.topPadding,
            metrics.horizontalPadding,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(directory: true),
              SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
              _buildToolbar(),
              const SizedBox(height: 12),
              Expanded(
                child: _buildList(key: const PageStorageKey('communication-message-list')),
              ),
            ],
          ),
        );
      },
    );
    final business = Builder(
      builder: (context) {
        final metrics = EcjtuMetrics.columnForContext(
          context,
          MediaQuery.sizeOf(context),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            metrics.horizontalPadding,
            metrics.topPadding,
            metrics.horizontalPadding,
            16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
              Expanded(
                child: SingleChildScrollView(
                  key: const PageStorageKey('communication-message-detail'),
                  child: _compose ? _buildCompose() : _buildDetail(),
                ),
              ),
            ],
          ),
        );
      },
    );
    final showBusiness = _detail != null || _detailLoading || _compose;
    if (_phoneLayout) {
      return EcjtuMobileDirectoryDetail(
        retainBusiness: false,
        directory: directory,
        showBusiness: showBusiness,
        business: business,
      );
    }
    return LayoutBuilder(
      builder: (context, bounds) => Row(
        key: const ValueKey('desktop-communication-master-detail'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: (bounds.maxWidth * .36).clamp(330.0, 420.0),
            child: ColoredBox(
              color: EcjtuColors.surfaceFor(context),
              child: directory,
            ),
          ),
          VerticalDivider(
            width: 1,
            thickness: 1,
            color: EcjtuColors.borderFor(context),
          ),
          Expanded(
            child: ColoredBox(
              color: EcjtuColors.surfaceFor(context),
              child: showBusiness ? business : const EcjtuDesktopLanding(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader({bool directory = false}) {
    final showingDetail = !directory && (_detail != null || _detailLoading);
    final title = directory
        ? (_applicationId != null ? _applicationName : '消息')
        : showingDetail
        ? '消息详情'
        : _recipientPicker && _compose
        ? '添加接收范围'
        : _compose
        ? '发消息'
        : _section == 1
        ? '聊天'
        : _applicationId != null
        ? _applicationName
        : '消息';
    final back = SmartWorkHeaderAction(
      label: directory
          ? widget.backLabel
          : _recipientPicker && _compose
          ? '返回发消息'
          : showingDetail || _compose
          ? (_applicationId != null ? '返回提醒列表' : '返回消息列表')
          : _applicationId != null
          ? '返回消息列表'
          : widget.backLabel,
      onPressed: directory
          ? widget.onBack
          : _sending
          ? null
          : showingDetail
          ? _closeDetail
          : _recipientPicker && _compose
          ? () => setState(() => _recipientPicker = false)
          : _compose
          ? () => setState(() => _compose = false)
          : _applicationId != null
          ? () => setState(() => _applicationId = null)
          : widget.onBack,
    );
    if (_phoneLayout) {
      return SmartWorkPageHeader(
        title: title,
        backTitle: back.label,
        onBack: () => back.onPressed?.call(),
      );
    }
    return SizedBox(
      height: EcjtuMetrics.pageHeaderHeightFor(context),
      child: LayoutBuilder(
        builder: (context, constraints) => EcjtuSectionTitle(
          title,
          lineHeight: 1.15,
          action:
              EcjtuDesktopNavigationScope.secondaryOf(context) &&
                  !showingDetail &&
                  !_compose &&
                  _applicationId == null
              ? null
              : Row(mainAxisSize: MainAxisSize.min, children: [back]),
        ),
      ),
    );
  }

  Future<void> _enableMessages() async {
    var enabled = true;
    final accepted = await showDialog<bool>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => EcjtuDialog(
          title: const Text(communicationBetaTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(communicationBetaIntroduction),
              const SizedBox(height: 16),
              SettingsRow(
                title: '启用通讯',
                showBottomBorder: false,
                trailing: SettingsSwitch(
                  value: enabled,
                  onChanged: (value) => update(() => enabled = value),
                ),
              ),
            ],
          ),
          actions: [
            MessageAction(
              label: '取消',
              kind: MessageActionStyle.quiet,
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            MessageAction(
              label: '完成',
              kind: MessageActionStyle.primary,
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
        ),
      ),
    );
    if (accepted == true && mounted) {
      widget.onSettingsChanged?.call(
        widget.settings.copyWith(messagesEnabled: enabled),
      );
    }
  }

  Future<void> _markAllRead() async {
    if (_markingAll || _loading || widget.offline) return;
    final ids = {
      for (final message in _result.messages)
        if (!message.sent && !message.read) message.id,
    };
    if (ids.isEmpty) return;
    setState(() {
      _markingAll = true;
      _error = null;
    });
    final generation = _generation;
    final mark = widget.markRead;
    var result = _result;
    String? failure;
    try {
      if (mark is _BatchReadHandler) {
        result = await mark(ids.first, additionalIds: ids.skip(1));
      } else {
        for (final id in ids) {
          if (!mounted || generation != _generation) return;
          result = await mark(id);
        }
      }
    } catch (error) {
      if (!mounted || generation != _generation) return;
      failure = _errorText(error);
      try {
        result = await widget.loadMessages(offline: true);
      } catch (_) {}
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _result = _displayResult(result);
      _error = failure;
      _markingAll = false;
    });
    widget.onMessagesChanged?.call(_result);
  }

  Widget _buildToolbar() => LayoutBuilder(
    builder: (context, constraints) {
      final selectors = Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          if (!_phoneLayout &&
              !EcjtuDesktopNavigationScope.secondaryOf(context))
            SizedBox(
              width: MessageViewTabs.preferredWidthFor(
                context,
              ).clamp(0, constraints.maxWidth),
              child: MessageViewTabs(
                labels: const ['消息', '聊天'],
                selected: _section,
                blue: true,
                onChanged: (v) => setState(() {
                  _applySection(v);
                  widget.onSectionChanged?.call(v);
                  if (v == 1) _chatStarted = true;
                }),
              ),
            ),
          if (_section == 0 && _applicationId == null) ...[
            SizedBox(
              width: MessageViewTabs.preferredWidthFor(
                context,
              ).clamp(0, constraints.maxWidth),
              child: MessageViewTabs(
                labels: const ['已收', '已发'],
                selected: _mailTab,
                onChanged: (v) => setState(() {
                  _mailTab = v;
                  _visibleMessageCount = 45;
                }),
              ),
            ),
          ],
        ],
      );
      if (_section == 1) return selectors;
      final actions = Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (_applicationId == null)
            MessageAction(
              icon: Icons.edit_outlined,
              kind: MessageActionStyle.primary,
              label: '发消息',
              onPressed: widget.offline ? null : _openCompose,
            ),
          MessageAction(
            icon: Icons.refresh,
            kind: MessageActionStyle.quiet,
            label: _loading ? '正在读取' : '重新读取',
            onPressed: _loading ? null : () => _load(force: true),
          ),
          if (_mailTab == 0)
            MessageAction(
              label: _markingAll ? '正在标记' : '全部已读',
              icon: Icons.done_all,
              kind: MessageActionStyle.quiet,
              onPressed:
                  _markingAll || widget.offline || _result.unreadCount == 0
                  ? null
                  : _markAllRead,
            ),
        ],
      );
      if (constraints.maxWidth >= 620) {
        return Row(children: [selectors, const Spacer(), actions]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [selectors, const SizedBox(height: 12), actions],
      );
    },
  );

  Widget _buildList({Key? key}) {
    final bottom = EdgeInsets.only(bottom: EcjtuMobileInsets.bottomOf(context));
    Widget single(Widget content) =>
        SingleChildScrollView(key: key, padding: bottom, child: content);
    if (widget.authMode != AuthMode.mobile) {
      return single(const _MessageStateCard(title: '当前登录系统暂不提供消息'));
    }
    if (_loading && _result.messages.isEmpty) {
      return single(const SizedBox.shrink());
    }
    if (_error != null && _result.messages.isEmpty) {
      return single(_MessageStateCard(
        title: '暂时无法读取消息',
        detail: _error,
        actionLabel: '重新读取',
        onPressed: _loading ? null : () => _load(force: true),
      ));
    }
    final messages = _applicationId != null
        ? mobileApplicationMessages(_result.messages, _applicationId!)
        : _result.messages
              .where((message) => message.sent == (_mailTab == 1))
              .toList();
    final entries = <MobileMessage>[];
    final groups = <String, List<MobileMessage>>{};
    for (final message in messages) {
      if (_applicationId == null &&
          message.messageType == 2 &&
          message.appId.isNotEmpty &&
          !message.sent) {
        groups.putIfAbsent(message.appId, () => []).add(message);
      } else {
        entries.add(message);
      }
    }
    for (final group in groups.values) {
      group.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      final latest = group.first;
      entries.add(
        latest.copyWith(
          title: latest.appName.isEmpty ? latest.title : latest.appName,
          preview: latest.title,
          read: group.every((m) => m.read),
        ),
      );
    }
    entries.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final count = entries.length.clamp(0, _visibleMessageCount);
    final decoration = EcjtuCard.decorationOf(context);
    return CustomScrollView(
      key: key,
      slivers: [
        if (_error != null)
          SliverToBoxAdapter(child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          )),
        if (messages.isEmpty)
          SliverToBoxAdapter(child: _MessageStateCard(
            title: _mailTab == 0 ? '暂无已收消息' : '暂无已发消息',
          )),
        if (count > 0)
          DecoratedSliver(
            decoration: decoration,
            sliver: SliverPadding(
              padding: decoration.padding,
              sliver: SliverList.separated(
                itemCount: count,
                separatorBuilder: (context, _) => Divider(
                  height: 1, thickness: 1, color: Theme.of(context).dividerColor,
                ),
                itemBuilder: (context, index) {
                  final message = entries[index];
                  return _MessageListItem(
                    message: message,
                    time: _messageTime(message),
                    applicationGroup:
                        _applicationId == null &&
                        groups.containsKey(message.appId),
                    onPressed: () {
                      if (_applicationId == null &&
                          groups.containsKey(message.appId)) {
                        setState(() {
                          _applicationId = message.appId;
                          _visibleMessageCount = 45;
                          _applicationName = message.title;
                        });
                      } else {
                        unawaited(_openDetail(message.id));
                      }
                    },
                  );
                },
              ),
            ),
          ),
        if (entries.length > count)
          SliverToBoxAdapter(child: MessageAction(
            label: '加载更多',
            icon: Icons.expand_more,
            kind: MessageActionStyle.quiet,
            onPressed: () => setState(() => _visibleMessageCount += 45),
          )),
        SliverToBoxAdapter(child: SizedBox(height: bottom.bottom)),
      ],
    );
  }

  Widget _buildDetail() {
    if (_detailLoading && _detail == null) {
      return const SmartWorkLoading(message: '正在读取消息详情');
    }
    final message = _detail;
    if (message == null) {
      return const _MessageStateCard(title: '消息详情暂不可用');
    }
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final time = _messageTime(message);
    return EcjtuCard(
      padding: EdgeInsets.all(EcjtuMetrics.isCompact(size) ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message.title,
            style: TextStyle(
              color: EcjtuColors.textFrom(
                context,
                dark
                    ? EcjtuColors.darkTextPrimary
                    : EcjtuColors.smartWorkStrongText,
              ),
              fontSize: EcjtuMetrics.fontBodyFor(size),
              fontWeight: FontWeight.w700,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              if (message.sender.isNotEmpty)
                Text('发件人：${message.sender}', style: _metaStyle(context)),
              if (message.recipient.isNotEmpty)
                Text('收件人：${message.recipient}', style: _metaStyle(context)),
              if (time.isNotEmpty) Text(time, style: _metaStyle(context)),
              if (message.authoritative) Text('官方', style: _metaStyle(context)),
            ],
          ),
          const SizedBox(height: 16),
          if (message.messageType == 2)
            widget.visible
                ? MobileApplicationMessageBody(
                    message: message,
                    onOpenLink: widget.onOpenApplicationLink,
                  )
                : const SizedBox(height: 320)
          else
            SelectableText(
              message.body.isEmpty ? '暂无正文' : message.body,
              style: TextStyle(
                color: EcjtuColors.mutedFor(context),
                fontSize: EcjtuMetrics.fontBodyFor(size),
                height: 1.65,
              ),

              contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
            ),
          for (var index = 0; index < message.imageUrls.length; index++)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: InkWell(
                onTap: () => openImageGallery(context, [
                  for (final url in message.imageUrls) GalleryImage(url: url),
                ], initialIndex: index),
                child: EcjtuCachedImage(url: message.imageUrls[index]),
              ),
            ),
        ],
      ),
    );
  }

  void _openCompose() {
    setState(() {
      _compose = true;
      _recipientPicker = false;
      _composeError = null;
    });
  }

  Widget _buildCompose() {
    if (!_recipientPicker) {
      return EcjtuCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('接收者', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final contact in _selectedContacts.values)
                        InputChip(
                          label: Text(contact.name),
                          onDeleted: () => setState(() {
                            _selectedContacts.remove(contact.userId);
                            _selectedRecipients.remove(contact.userId);
                          }),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                MessageAction(
                  icon: Icons.person_add_alt_1_outlined,
                  label: '选择接收者',
                  onPressed: () {
                    setState(() => _recipientPicker = true);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            EcjtuTextField(
              controller: _titleController,
              style: const TextStyle(fontSize: 14, height: 1.5),
              decoration: const InputDecoration(hintText: '标题'),

              contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
            ),
            const SizedBox(height: 12),
            EcjtuTextField(
              controller: _bodyController,
              textAlignVertical: TextAlignVertical.top,
              style: const TextStyle(fontSize: 14, height: 1.6),
              minLines: 7,
              maxLines: 10,
              decoration: const InputDecoration(
                hintText: '正文',
                alignLabelWithHint: true,
              ),

              contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
            ),
            if (_composeError != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _composeError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (widget.sendImageMessage != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MessageAction(
                    label: '添加图片',
                    onPressed: _sending ? null : _pickMailImages,
                  ),
                  for (final image in _composeImages)
                    InputChip(
                      label: Text(image.name),
                      onDeleted: _sending
                          ? null
                          : () => setState(() => _composeImages.remove(image)),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            MessageAction(
              icon: Icons.send_outlined,
              kind: MessageActionStyle.primary,
              label: _sending ? '正在发送' : '发送',
              onPressed: _sending || widget.offline || _selectedContacts.isEmpty
                  ? null
                  : _submitCompose,
            ),
          ],
        ),
      );
    }
    return EcjtuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '已选 ${_selectedContacts.length} 人',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontSize: 15),
                ),
              ),
              MessageAction(
                kind: MessageActionStyle.primary,
                label: '确定',
                onPressed: _selectedContacts.isEmpty
                    ? null
                    : () => setState(() => _recipientPicker = false),
              ),
            ],
          ),
          const SizedBox(height: 12),
          MobileContactBrowser(
            rootLabel: '消息范围',
            loadDirectory: widget.loadRecipientDirectory,
            searchContacts: widget.searchContacts,
            loadContact: widget.loadContact,
            selected: _selectedRecipients,
            onSelected: (person, selected) => setState(() {
              if (selected) {
                _selectedRecipients.add(person.userId);
                _selectedContacts[person.userId] = person;
              } else {
                _selectedRecipients.remove(person.userId);
                _selectedContacts.remove(person.userId);
              }
            }),
          ),
        ],
      ),
    );
  }

  Future<void> _pickMailImages() async {
    final account = _accountGeneration;
    final files = await openFiles(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: '图片',
          uniformTypeIdentifiers: ['public.image'],
          extensions: ['png', 'jpg', 'jpeg', 'webp'],
        ),
      ],
    );
    if (!mounted || account != _accountGeneration || files.isEmpty) return;
    try {
      if (_composeImages.length + files.length > 9) {
        throw StateError('最多添加9张图片');
      }
      final images = <MobileMessageImage>[];
      for (final file in files) {
        if (await file.length() > 20 * 1024 * 1024) {
          throw StateError('每张图片不能超过20MB');
        }
        images.add(
          MobileMessageImage(name: file.name, bytes: await file.readAsBytes()),
        );
      }
      if (mounted && account == _accountGeneration) {
        setState(() => _composeImages.addAll(images));
      }
    } catch (error) {
      if (mounted && account == _accountGeneration) {
        setState(() => _composeError = _errorText(error));
      }
    }
  }

  Future<void> _submitCompose() async {
    if (!BusinessAccess.send || !BusinessAccess.mail) return;
    if (_sending || widget.offline) return;
    final account = _accountGeneration;
    setState(() {
      _sending = true;
      _composeError = null;
    });
    try {
      final result =
          _composeImages.isNotEmpty && widget.sendImageMessage != null
          ? await widget.sendImageMessage!(
              _titleController.text,
              _bodyController.text,
              _selectedContacts.values.toList(),
              List.unmodifiable(_composeImages),
            )
          : await widget.sendMessage(
              _titleController.text,
              _bodyController.text,
              _selectedContacts.values.toList(),
            );
      if (!mounted || account != _accountGeneration) return;
      setState(() {
        _result = _displayResult(result);
        _compose = false;
        _mailTab = 1;
        _titleController.clear();
        _bodyController.clear();
        _composeImages.clear();
        _selectedContacts.clear();
        _selectedRecipients.clear();
      });
      unawaited(_load(force: true));
    } catch (error) {
      if (mounted && account == _accountGeneration) {
        setState(() => _composeError = '发送失败：${_errorText(error)}');
      }
    } finally {
      if (mounted && account == _accountGeneration) setState(() => _sending = false);
    }
  }

  MobileMessagesResult _displayResult(MobileMessagesResult result) =>
      widget.demoMode && !widget.localDemo ? DemoModeData.messages(result) : result;

  Future<void> _load({required bool force}) async {
    if (!BusinessAccess.mail) return;
    if (_loading ||
        _markingAll ||
        !widget.settings.messagesEnabled ||
        widget.authMode != AuthMode.mobile) {
      return;
    }
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_result.messages.isEmpty && !widget.offline) {
        final cached = await widget.loadMessages(offline: true);
        if (!mounted || generation != _generation) return;
        if (cached.messages.isNotEmpty || cached.updatedAt != null) {
          setState(() => _result = _displayResult(cached));
        }
      }
      final result = await widget.loadMessages(
        force: force,
        offline: widget.offline,
      );
      if (!mounted || generation != _generation) return;
      if (force || !result.cached || result.updatedAt != _result.updatedAt) {
        _detailMemory.clear();
      }
      setState(() => _result = _displayResult(result));
      widget.onMessagesChanged?.call(_result);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() => _error = _errorText(error));
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  final _detailMemory = <String, MobileMessage>{};

  Future<void> _openDetail(String id) async {
    final remembered = _detailMemory[id];
    if (remembered != null) {
      ++_detailGeneration;
      setState(() {
        _detail = remembered;
        _detailLoading = false;
        _error = null;
      });
      return;
    }
    if (_detailLoading) return;
    final generation = ++_detailGeneration;
    setState(() {
      _detail = null;
      _detailLoading = true;
      _error = null;
    });
    try {
      final detail = await widget.loadDetail(id, offline: widget.offline);
      if (!mounted || generation != _detailGeneration) return;
      final displayDetail = detail.copyWith(read: true);
      final displayed = widget.demoMode && !widget.localDemo
          ? _result.messages.firstWhere((item) => item.id == id).copyWith(read: true)
          : displayDetail;
      setState(() => _detail = displayed);
      try {
        final result = id.startsWith('in:')
            ? await widget.markRead(id, offline: widget.offline)
            : _result;
        if (mounted && generation == _detailGeneration) {
          _detailMemory[id] = displayed;
          setState(() => _result = _displayResult(result));
          widget.onMessagesChanged?.call(_result);
        }
      } catch (_) {}
    } catch (error) {
      if (!mounted || generation != _detailGeneration) return;
      setState(() => _error = _errorText(error));
    } finally {
      if (mounted && generation == _detailGeneration) {
        setState(() => _detailLoading = false);
      }
    }
  }

  void _closeDetail() {
    ++_detailGeneration;
    setState(() {
      _detail = null;
      _detailLoading = false;
      _error = null;
    });
  }

  String _errorText(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');

  TextStyle _metaStyle(BuildContext context) {
    return TextStyle(
      color: EcjtuColors.mutedFor(context),
      fontSize: EcjtuMetrics.fontCaptionFor(MediaQuery.sizeOf(context)),
      height: 1.4,
    );
  }

  String _messageTime(MobileMessage message) {
    if (message.timestamp <= 0) return message.signatureTime;
    final date = DateTime.fromMillisecondsSinceEpoch(
      message.timestamp,
    ).toLocal();
    final now = DateTime.now();
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }
}

class _MessageListItem extends StatelessWidget {
  const _MessageListItem({
    required this.message,
    required this.onPressed,
    required this.time,
    this.applicationGroup = false,
  });

  final MobileMessage message;
  final bool applicationGroup;
  final String time;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final strong = EcjtuColors.textFrom(
      context,
      dark ? EcjtuColors.darkTextPrimary : EcjtuColors.smartWorkStrongText,
    );
    final secondary = EcjtuColors.mutedFor(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        hoverColor: EcjtuColors.surfaceFrom(
          context,
          dark
              ? EcjtuColors.darkSegmentedSurface
              : EcjtuColors.segmentedSurface,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16,
            vertical: compact ? 10 : 16,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: compact ? 32 : 40,
                height: compact ? 32 : 40,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  message.sent ? Icons.outgoing_mail : Icons.mail_outline,
                  color: primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            message.title,
                            softWrap: true,
                            style: TextStyle(
                              color: strong,
                              fontSize: compact ? 14 : 16,
                              fontWeight: message.read || message.sent
                                  ? FontWeight.w600
                                  : FontWeight.w700,
                              height: 1.4,
                            ),
                          ),
                        ),
                        if (time.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: compact ? 11 : 14,
                              color: secondary,
                            ),
                          ),
                        ],
                        if (!message.sent && !message.read) ...[
                          const SizedBox(width: 10),
                          const SmartWorkUnreadBadge(count: 1),
                        ],
                      ],
                    ),
                    if (message.sender.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        message.sent && message.recipient.isNotEmpty
                            ? '收件人：${message.recipient}'
                            : message.sender,
                        softWrap: true,
                        style: TextStyle(
                          color: secondary,
                          fontSize: compact ? 12 : 15,
                          height: 1.4,
                        ),
                      ),
                    ],
                    if (message.preview.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        message.preview,
                        softWrap: true,
                        style: TextStyle(
                          color: secondary,
                          fontSize: compact ? 12 : 15,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageStateCard extends StatelessWidget {
  const _MessageStateCard({
    required this.title,
    this.detail,
    this.actionLabel,
    this.onPressed,
  });

  final String title;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return EcjtuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: EcjtuColors.textFrom(
                context,
                dark
                    ? EcjtuColors.darkTextPrimary
                    : EcjtuColors.smartWorkStrongText,
              ),
              fontSize: EcjtuMetrics.fontBodyFor(size),
              fontWeight: FontWeight.w700,
            ),
          ),
          if (detail != null && detail!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              detail!,
              style: TextStyle(
                color: EcjtuColors.mutedFor(context),
                fontSize: 15,
                height: 1.5,
              ),
            ),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: 10),
            TextButton(onPressed: onPressed, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}
