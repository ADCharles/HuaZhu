import 'package:huazhu/widgets/ecjtu_feedback.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/app_models.dart';
import '../../features/authentication/authentication_page.dart';
import '../authentication/authentication_models.dart';
import '../authentication/login_captcha_image.dart';
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_control_palette.dart';
import '../../widgets/ecjtu_widgets.dart';
import 'account_refresh_models.dart';

enum AccountManagerPresentation { workspace, drawer, dialog }

class AccountManagerPage extends StatefulWidget {
  static Color barrierColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0x99040C18)
          : const Color(0x7A081828);

  const AccountManagerPage({
    super.key,
    required this.accounts,
    required this.activeAccount,
    required this.onSwitch,
    required this.onLogin,
    required this.onPrepareCaptcha,
    this.onRefreshMobileCaptcha,
    required this.onDelete,
    required this.onRefreshAll,
    required this.readRefreshStatus,
    required this.readPasswordStatus,
    required this.onBack,
    this.multiAccountEnabled = false,
    this.startEditor = false,
    this.presentation = AccountManagerPresentation.workspace,
    this.startExisting = false,
    this.captchaOnly = false,
    this.embedded = false,
    this.showAddAction = true,
    this.initialPasswordStatus,
  });

  final List<AccountIdentity> accounts;
  final AccountIdentity? activeAccount;
  final Future<void> Function(String studentId) onSwitch;
  final AuthenticationLoginCallback onLogin;
  final AuthenticationCaptchaCallback onPrepareCaptcha;
  final AuthenticationCaptchaCallback? onRefreshMobileCaptcha;
  final Future<void> Function(String studentId) onDelete;
  final Future<List<AccountRefreshSummary>> Function() onRefreshAll;
  final Future<AccountRefreshState> Function() readRefreshStatus;
  final Future<String> Function(String studentId) readPasswordStatus;
  final VoidCallback onBack;
  final bool multiAccountEnabled;
  final bool startEditor;
  final AccountManagerPresentation presentation;
  bool get returnFromInitialEditor =>
      presentation != AccountManagerPresentation.workspace;
  final bool startExisting;
  final bool captchaOnly;
  final bool embedded;
  final bool showAddAction;
  final String? initialPasswordStatus;

  @override
  State<AccountManagerPage> createState() => _AccountManagerPageState();
}

class _AccountManagerPageState extends State<AccountManagerPage> {
  AccountIdentity? _editing;
  bool _editorOpen = false;
  bool _captchaOnly = false;
  bool _busy = false;
  bool _switchingAccount = false;
  List<AccountRefreshSummary>? _refreshResults;
  String? _refreshSummaryText;
  AccountRefreshState _refreshStatus = const AccountRefreshState();
  Timer? _refreshStatusTimer;
  String? _passwordStatus;
  int _editorRequest = 0;

  @override
  void initState() {
    super.initState();
    _editorOpen = widget.startEditor;
    _captchaOnly = widget.captchaOnly;
    _passwordStatus = widget.initialPasswordStatus;
    if (_editorOpen &&
        (widget.startExisting || !widget.multiAccountEnabled || _captchaOnly)) {
      _editing = widget.activeAccount;
    }
    if (!_editorOpen || !widget.returnFromInitialEditor) _readRefreshStatus();
  }

  @override
  void dispose() {
    _refreshStatusTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drawer = widget.presentation == AccountManagerPresentation.drawer;
    final compact = MediaQuery.sizeOf(context).width <= 440;
    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: _editorOpen ? _buildEditor() : _buildList(),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _busy) return;
        if (_editorOpen && !_captchaOnly && !widget.startEditor) {
          _closeEditor();
        } else {
          widget.onBack();
        }
      },
      child: Stack(
        children: [
          if (widget.presentation == AccountManagerPresentation.workspace)
            Positioned.fill(
              child: ColoredBox(color: AccountManagerPage.barrierColor(context)),
            ),
          SafeArea(
            child: _AccountKeyboardInset(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(compact ? 12 : 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 620,
                      maxHeight: _editorOpen
                          ? double.infinity
                          : (compact ? 576 : 720),
                    ),
                    child: Material(
                      color: EcjtuColors.surfaceFor(context),
                      elevation: 18,
                      shadowColor: const Color(0x3D11344E),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(drawer ? 26 : 8),
                        side: drawer
                            ? BorderSide.none
                            : BorderSide(color: EcjtuColors.borderFor(context)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _buildDialogContent(Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 20,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _captchaOnly ? '验证${AuthMode.jwxt.displayName}' : '账户管理',
                                        style: EcjtuTheme.buttonTextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                          height: 1.4,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _editorOpen
                                            ? (_captchaOnly
                                                  ? '输入验证码后获取最新数据'
                                                  : _editing == null
                                                  ? '添加新账户'
                                                  : '修改密码或删除账户')
                                            : (_refreshSummaryText ??
                                                  '管理保存在本机的账户'),
                                        style:
                                            EcjtuTheme.buttonTextStyle(
                                              fontSize: 13,
                                              height: 1.5,
                                            ).copyWith(
                                              color: EcjtuColors.mutedFor(
                                                context,
                                              ),
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: widget.onBack,
                                  tooltip: '关闭',
                                  icon: Text(
                                    '×',
                                    style:
                                        EcjtuTheme.buttonTextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w400,
                                        ).copyWith(
                                          color: EcjtuColors.mutedFor(context),
                                        ),
                                  ),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 34,
                                    height: 34,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                          ),
                          Divider(
                            height: 1,
                            color: EcjtuColors.borderFor(context),
                          ),
                        ],
                      )),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_switchingAccount)
            Positioned.fill(
              child: ColoredBox(
                color: EcjtuColors.surfaceFor(context).withValues(alpha: .96),
                child: Material(
                  type: MaterialType.transparency,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '正在切换账号',
                          style:
                              EcjtuTheme.buttonTextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ).copyWith(
                                color: EcjtuColors.textFor(context),
                                decoration: TextDecoration.none,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '正在读取该账号保存在本机的数据',
                          style: EcjtuTheme.buttonTextStyle(fontSize: 12)
                              .copyWith(
                                color: EcjtuColors.mutedFor(context),
                                decoration: TextDecoration.none,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildList() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final compact = MediaQuery.sizeOf(context).width <= 440;
    final addButton = TextButton(
      onPressed: _busy
          ? null
          : () => setState(() {
              _editorRequest++;
              _editing = null;
              _passwordStatus = null;
              _editorOpen = true;
            }),
      style: _toolbarButtonStyle(dark),
      child: const Text('添加账户'),
    );
    final refreshButton = TextButton(
      onPressed: _busy ? null : _refreshAll,
      style: _toolbarButtonStyle(dark, primary: !widget.embedded),
      child: Text(_busy ? '正在逐个更新…' : '更新所有账户信息'),
    );
    final visibleAccounts = widget.multiAccountEnabled
        ? widget.accounts
        : widget.accounts
              .where(
                (account) =>
                    account.studentId == widget.activeAccount?.studentId,
              )
              .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.multiAccountEnabled && widget.showAddAction) ...[
          if (compact)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [addButton, const SizedBox(height: 10), refreshButton],
            )
          else
            Row(
              children: [
                Expanded(flex: 2, child: addButton),
                const SizedBox(width: 10),
                Expanded(flex: 3, child: refreshButton),
              ],
            ),
          const SizedBox(height: 18),
        ],
        if (visibleAccounts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(
              '尚未添加账号',
              style: EcjtuTheme.buttonTextStyle(
                fontSize: 14,
              ).copyWith(color: EcjtuColors.mutedFor(context)),
            ),
          )
        else
          for (final (index, account) in visibleAccounts.indexed) ...[
            _AccountEntry(
              account: account,
              showDivider: index + 1 < visibleAccounts.length ||
                  (widget.multiAccountEnabled && !widget.showAddAction),
              active: widget.activeAccount?.studentId == account.studentId,
              allowSwitch: widget.multiAccountEnabled,
              busy: _busy,
              refreshState:
                  _refreshStatus.accounts[account.studentId] ??
                  _refreshResults
                      ?.where((item) => item.studentId == account.studentId)
                      .firstOrNull,
              onSwitch: () => _switch(account.studentId),
              onEdit: () => unawaited(_openEditor(account)),
            ),
          ],
        if (widget.multiAccountEnabled && !widget.showAddAction) ...[
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerRight, child: refreshButton),
        ],
      ],
    );
  }

  ButtonStyle _toolbarButtonStyle(bool dark, {bool primary = false}) {
    return TextButton.styleFrom(
      textStyle: EcjtuTheme.buttonTextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: primary
          ? Theme.of(context).colorScheme.onPrimary
          : (EcjtuColors.textFrom(
              context,
              dark ? const Color(0xFFE1EDFF) : EcjtuColors.textPrimary,
            )),
      backgroundColor: primary
          ? Theme.of(context).colorScheme.primary
          : (EcjtuColors.surfaceFrom(
              context,
              dark ? const Color(0xFF14243C) : EcjtuColors.controlSurface,
            )),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(
          color: primary
              ? Theme.of(context).colorScheme.primary
              : (EcjtuColors.borderFrom(
                  context,
                  dark ? const Color(0xFF31546B) : EcjtuColors.border,
                )),
        ),
      ),
    );
  }

  Future<void> _openEditor(AccountIdentity account) async {
    final revision = ++_editorRequest;
    String status;
    try {
      status = await widget.readPasswordStatus(account.studentId);
    } catch (_) {
      status = '暂时无法读取本机密码保存状态';
    }
    if (!mounted || revision != _editorRequest) return;
    setState(() {
      _editing = account;
      _passwordStatus = status;
      _editorOpen = true;
    });
  }

  Widget _buildDialogContent(Widget header) {
    if (_editorOpen) return _buildEditor(dialogHeader: header);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
            child: RepaintBoundary(child: _buildList()),
          ),
        ),
      ],
    );
  }

  Widget _buildEditor({Widget? dialogHeader}) => _AccountEditor(
    key: ValueKey(_editing?.studentId ?? 'new-account'),
    dialogHeader: dialogHeader,
    initial: _editing,
    initialPasswordStatus: _passwordStatus,
    captchaOnly: _captchaOnly,
    busy: _busy,
    onLogin: _login,
    readPasswordStatus: widget.readPasswordStatus,
    onPrepareCaptcha: widget.onPrepareCaptcha,
    onRefreshMobileCaptcha: widget.onRefreshMobileCaptcha,
    onBack: widget.startEditor && widget.returnFromInitialEditor ? widget.onBack : _closeEditor,
    onDelete: _editing == null ? null : () => _delete(_editing!),
  );

  void _closeEditor() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _editorOpen = false;
      _captchaOnly = false;
    });
  }

  Future<void> _switch(String studentId) async {
    setState(() {
      _busy = true;
      _switchingAccount = true;
    });
    try {
      await widget.onSwitch(studentId);
    } catch (error) {
      if (mounted) {
        setState(() => _switchingAccount = false);
        await showDialog<void>(
          context: context,
          useRootNavigator: !EcjtuPaneDialogScope.contains(context),
          animationStyle: AnimationStyle.noAnimation,
          builder: (dialogContext) => EcjtuDialog(
            title: const Text('账号切换失败'),
            content: Text(_errorText(error)),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('确定'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _switchingAccount = false;
        });
      }
    }
  }

  Future<void> _login({
    required String studentId,
    required AuthMode authMode,
    required String password,
    required String captcha,
    required bool remember,
    bool preserveSavedCredentials = false,
  }) async {
    setState(() => _busy = true);
    try {
      await widget.onLogin(
        studentId: studentId,
        authMode: authMode,
        password: password,
        captcha: captcha,
        remember: remember,
        preserveSavedCredentials: preserveSavedCredentials,
      );
      if (mounted) setState(() => _editorOpen = false);
    } catch (_) {
      rethrow;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(AccountIdentity account) async {
    final accepted = await showDialog<bool>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      builder: (context) => EcjtuDialog(
        title: const Text('删除账户'),
        content: Text('确认删除账户“${account.studentId}”及其全部本机数据？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.onDelete(account.studentId);
      if (mounted) setState(() => _editorOpen = false);
    } catch (error) {
      if (mounted) _showMessage(_errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshAll() async {
    setState(() {
      _busy = true;
      _refreshResults = null;
      _refreshSummaryText = null;
    });
    _startRefreshStatusPolling();
    try {
      final results = await widget.onRefreshAll();
      final status = await widget.readRefreshStatus();
      if (mounted) {
        setState(() {
          _refreshStatus = status;
          _refreshResults = results;
          final successes = results
              .where((item) => item.status == AccountRefreshStatus.success)
              .length;
          final skipped = results
              .where((item) => item.status == AccountRefreshStatus.skipped)
              .length;
          final failures = results
              .where(
                (item) =>
                    item.status == AccountRefreshStatus.failed ||
                    item.status == AccountRefreshStatus.needsLogin,
              )
              .length;
          _refreshSummaryText =
              '已更新 $successes 个账号'
              '${skipped > 0 ? '，跳过 $skipped 个${AuthMode.jwxt.displayName}账号' : ''}'
              '${failures > 0 ? '，$failures 个未完成' : ''}';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _refreshSummaryText = '更新失败：${_errorText(error)}');
      }
    } finally {
      _stopRefreshStatusPolling();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startRefreshStatusPolling() {
    _refreshStatusTimer?.cancel();
    _refreshStatusTimer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _readRefreshStatus(),
    );
  }

  void _stopRefreshStatusPolling() {
    _refreshStatusTimer?.cancel();
    _refreshStatusTimer = null;
  }

  Future<void> _readRefreshStatus() async {
    try {
      final status = await widget.readRefreshStatus();
      if (!mounted) return;
      final previous = _refreshStatus.accounts;
      final next = status.accounts;
      if (previous.length == next.length &&
          next.entries.every((entry) {
            final old = previous[entry.key];
            return old != null &&
                old.status == entry.value.status &&
                old.message == entry.value.message;
          })) {
        return;
      }
      setState(() => _refreshStatus = status);
    } catch (_) {
      // A missing transient status must not interrupt account updating.
    }
  }

  void _showMessage(String message) {
    showEcjtuFeedback(context, message);
  }

  String _errorText(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');
}

class _AccountKeyboardInset extends StatelessWidget {
  const _AccountKeyboardInset({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: child,
  );
}

class _AccountEntry extends StatelessWidget {
  const _AccountEntry({
    required this.account,
    required this.showDivider,
    required this.active,
    required this.allowSwitch,
    required this.busy,
    required this.refreshState,
    required this.onSwitch,
    required this.onEdit,
  });

  final AccountIdentity account;
  final bool showDivider;
  final bool active;
  final bool allowSwitch;
  final bool busy;
  final AccountRefreshSummary? refreshState;
  final VoidCallback onSwitch;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = EcjtuControlPalette.maybeOf(context);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          account.studentName.isEmpty ? account.studentId : account.studentName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: EcjtuTheme.buttonTextStyle().copyWith(
            color: EcjtuColors.textFor(context),
            fontSize: 15,
            fontWeight: FontWeight.w700,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${account.studentName.isEmpty ? '姓名将在更新后识别' : account.studentId} / ${account.authMode.displayName}',
          style: EcjtuTheme.buttonTextStyle().copyWith(
            color: EcjtuColors.mutedFor(context),
            fontSize: 12,
            fontWeight: FontWeight.w400,
            height: 1.45,
          ),
        ),
        if (refreshState != null) ...[
          const SizedBox(height: 3),
          Text(
            refreshState!.message,
            style: EcjtuTheme.buttonTextStyle(fontSize: 10, height: 1.35)
                .copyWith(
                  color: switch (refreshState!.status) {
                    AccountRefreshStatus.login ||
                    AccountRefreshStatus.syncing =>
                      dark ? const Color(0xFF8CC5FF) : const Color(0xFF126AA8),
                    AccountRefreshStatus.success =>
                      dark ? const Color(0xFF79D6A3) : const Color(0xFF24734C),
                    AccountRefreshStatus.needsLogin ||
                    AccountRefreshStatus.failed =>
                      dark ? const Color(0xFFFF9B91) : const Color(0xFFB42318),
                    _ => EcjtuColors.mutedFor(context),
                  },
                ),
          ),
        ],
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (active)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Container(
              constraints: const BoxConstraints(minWidth: 52, minHeight: 32),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color:
                    palette?.subtle ??
                    (EcjtuColors.surfaceFrom(
                      context,
                      dark ? const Color(0xFF173553) : const Color(0xFFEDF7FD),
                    )),
                border: Border.all(
                  color: palette?.border ?? EcjtuColors.borderFor(context),
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '当前',
                style: EcjtuTheme.buttonTextStyle().copyWith(
                  color:
                      palette?.focus ?? Theme.of(context).colorScheme.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          )
        else if (allowSwitch)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: busy ? null : onSwitch,
              style: _accountActionStyle(context, dark),
              child: const Text('切换'),
            ),
          ),
        TextButton(
          onPressed: busy ? null : onEdit,
          style: _accountActionStyle(context, dark),
          child: const Text('管理'),
        ),
      ],
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            style: showDivider ? BorderStyle.solid : BorderStyle.none,
            color: palette?.border ?? EcjtuColors.borderFor(context),
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (_, constraints) => constraints.maxWidth < 260
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  info,
                  const SizedBox(height: 12),
                  Align(alignment: Alignment.centerRight, child: actions),
                ],
              )
            : Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: 20),
                  actions,
                ],
              ),
      ),
    );
  }

  ButtonStyle _accountActionStyle(BuildContext context, bool dark) =>
      TextButton.styleFrom(
        minimumSize: const Size(52, 32),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: EcjtuColors.textFor(context),
        backgroundColor: EcjtuColors.surfaceFor(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(color: EcjtuColors.borderFor(context)),
        ),
        textStyle: EcjtuTheme.buttonTextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      );
}

class _AccountEditor extends StatefulWidget {
  const _AccountEditor({
    super.key,
    this.dialogHeader,
    required this.initial,
    required this.captchaOnly,
    required this.busy,
    required this.onLogin,
    required this.readPasswordStatus,
    this.initialPasswordStatus,
    required this.onPrepareCaptcha,
    this.onRefreshMobileCaptcha,
    required this.onBack,
    required this.onDelete,
  });

  final Widget? dialogHeader;
  final AccountIdentity? initial;
  final bool captchaOnly;
  final bool busy;
  final Future<void> Function({
    required String studentId,
    required AuthMode authMode,
    required String password,
    required String captcha,
    required bool remember,
    bool preserveSavedCredentials,
  })
  onLogin;
  final Future<String> Function(String studentId) readPasswordStatus;
  final String? initialPasswordStatus;
  final AuthenticationCaptchaCallback onPrepareCaptcha;
  final AuthenticationCaptchaCallback? onRefreshMobileCaptcha;
  final VoidCallback onBack;
  final VoidCallback? onDelete;

  @override
  State<_AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<_AccountEditor> {
  late final TextEditingController _studentId;
  late final TextEditingController _password;
  late final TextEditingController _captcha;
  late AuthMode _mode;
  Uint8List? _captchaBytes;
  bool _remember = true;
  bool _passwordVisible = false;
  bool _captchaLoading = false;
  bool _mobileCaptchaRequired = false;
  bool get _requiresCaptcha =>
      _mode == AuthMode.jwxt ||
      (_mode == AuthMode.mobile && _mobileCaptchaRequired);
  int _captchaRequestRevision = 0;
  String _error = '';
  String? _passwordStatus;

  @override
  void initState() {
    super.initState();
    _studentId = TextEditingController(text: widget.initial?.studentId ?? '');
    _password = TextEditingController();
    _captcha = TextEditingController();
    _mode = widget.initial?.authMode ?? AuthMode.mobile;
    _passwordStatus = widget.initialPasswordStatus;
    if (widget.initial != null && _passwordStatus == null) {
      widget.readPasswordStatus(widget.initial!.studentId).then((value) {
        if (mounted) setState(() => _passwordStatus = value);
      });
    }
    if (_mode == AuthMode.jwxt) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refreshCaptcha());
    }
  }

  @override
  void dispose() {
    _studentId.dispose();
    _password.dispose();
    _captcha.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.captchaOnly) ...[
          EcjtuSlidingSegments(
            items: [for (final mode in AuthMode.values) mode.displayName],
            selectedIndex: AuthMode.values.indexOf(_mode),
            onChanged: (index) => _selectMode(AuthMode.values[index]),
          ),
          const SizedBox(height: 7),
          Text(
            widget.initial != null
                ? _mode == AuthMode.jwxt
                      ? '${AuthMode.jwxt.displayName}使用独立密码；此处修改只会更新${AuthMode.jwxt.displayName}密码，不会自动修改${AuthMode.mobile.displayName}与${AuthMode.cas.displayName}的共用密码。如需让两套系统密码保持一致，请一起手动修改。'
                      : '${AuthMode.mobile.displayName}与${AuthMode.cas.displayName}共用同一套密码；此处修改只会更新这套共用密码，不会自动修改${AuthMode.jwxt.displayName}密码。如需让两套系统密码保持一致，请一起手动修改。'
                : '请输入两套系统所需的密码；如需保持一致，请分别使用相同密码。',
            style: EcjtuTheme.buttonTextStyle().copyWith(
              color: EcjtuColors.mutedFor(context),
              fontSize: 14,
            ),
          ),
          if (_passwordStatus?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(left: 2, right: 2, top: 10),
              child: Text(
                _passwordStatus!,
                style:
                    EcjtuTheme.buttonTextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ).copyWith(
                      color: dark
                          ? (_passwordStatus!.contains('尚未') ||
                                    _passwordStatus!.contains('不相同')
                                ? const Color(0xFFF4B77F)
                                : const Color(0xFF7AD9A8))
                          : (_passwordStatus!.contains('尚未') ||
                                    _passwordStatus!.contains('不相同')
                                ? const Color(0xFFA14618)
                                : const Color(0xFF087A4B)),
                      height: 1.45,
                    ),
              ),
            ),
          const SizedBox(height: 7),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _showAuthModeInfo,
              style:
                  TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: EcjtuColors.mutedFrom(
                      context,
                      dark ? const Color(0xFF9BB3CD) : const Color(0xFF536B7E),
                    ),
                    textStyle: EcjtuTheme.buttonTextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ).copyWith(
                    overlayColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                  ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 15,
                    height: 15,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: EcjtuColors.mutedFrom(
                          context,
                          dark
                              ? const Color(0xFF9BB3CD)
                              : const Color(0xFF536B7E),
                        ),
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      'i',
                      style: EcjtuTheme.buttonTextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text('登录方式说明'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 15),
          _label('学号', size),
          const SizedBox(height: 7),
          if (widget.initial != null && EcjtuMetrics.phoneLayout(context))
            Align(
              alignment: Alignment.centerLeft,
              child: SelectableText(_studentId.text, style: _inputStyle),
            )
          else EcjtuTextField(
            controller: _studentId,
            style: _inputStyle,
            enabled: !widget.busy,
            readOnly: widget.initial != null,
            keyboardType: TextInputType.number,
            onChanged: (_) {
              if (_mobileCaptchaRequired) {
                setState(() {
                  _mobileCaptchaRequired = false;
                  _captchaBytes = null;
                  _captcha.clear();
                  _captchaLoading = false;
                  ++_captchaRequestRevision;
                });
              }
              _clearError();
            },
            decoration: const InputDecoration(
              constraints: BoxConstraints(minHeight: 42, maxHeight: 42),
            ),

            contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          ),
          const SizedBox(height: 15),
          _label('密码', size),
          const SizedBox(height: 7),
          EcjtuTextField(
            controller: _password,
            style: _inputStyle,
            enabled: !widget.busy,
            obscureText: !_passwordVisible,
            onChanged: (_) => _clearError(),
            decoration: InputDecoration(
              constraints: const BoxConstraints(minHeight: 42, maxHeight: 42),
              hintStyle: _inputStyle.copyWith(
                fontWeight: FontWeight.w400,
                color: EcjtuColors.mutedFrom(
                  context,
                  dark ? const Color(0xFF7F8DA3) : const Color(0xFF98A2B3),
                ),
              ),
              hintText: widget.initial == null
                  ? '请输入密码'
                  : _mode == AuthMode.jwxt
                  ? '留空使用已保存的${AuthMode.jwxt.displayName}密码'
                  : '留空使用已保存的${AuthMode.mobile.displayName}与${AuthMode.cas.displayName}共用密码',
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _passwordVisible = !_passwordVisible),
                icon: Icon(
                  _passwordVisible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),

            contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: Checkbox(
                  value: _remember,
                  fillColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) {
                      return Theme.of(context).colorScheme.primary;
                    }
                    return dark
                        ? EcjtuColors.surfaceFor(context)
                        : Colors.white;
                  }),
                  checkColor: Theme.of(context).colorScheme.onPrimary,
                  side: BorderSide(
                    color: EcjtuColors.mutedFrom(
                      context,
                      dark ? const Color(0xFF9BB3CD) : const Color(0xFF667085),
                    ),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(2),
                  ),
                  onChanged: widget.busy
                      ? null
                      : (value) => setState(() => _remember = value ?? true),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '保存密码在本机',
                style: EcjtuTheme.buttonTextStyle(fontSize: 14).copyWith(
                  color: EcjtuColors.mutedFrom(
                    context,
                    dark ? const Color(0xFFC5D2E5) : const Color(0xFF475467),
                  ),
                ),
              ),
            ],
          ),
        ],
        if (_requiresCaptcha) ...[
          const SizedBox(height: 15),
          _label('验证码', size),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: EcjtuTextField(
                  controller: _captcha,
                  style: _inputStyle,
                  enabled: !widget.busy,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    constraints: BoxConstraints(minHeight: 42, maxHeight: 42),
                  ),

                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: _mode == AuthMode.mobile ? 140 : 120,
                height: _mode == AuthMode.mobile ? 56 : 42,
                child: TextButton(
                  onPressed: _captchaLoading || widget.busy
                      ? null
                      : _refreshCaptcha,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: EcjtuColors.mutedFrom(
                      context,
                      dark
                          ? const Color(0xFFA9B8D0)
                          : EcjtuColors.textSecondary,
                    ),
                    backgroundColor: EcjtuColors.surfaceFrom(
                      context,
                      dark ? const Color(0xFF101B2C) : const Color(0xFFF7FAFC),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                      side: BorderSide(
                        color: EcjtuColors.borderFrom(
                          context,
                          dark
                              ? const Color(0xFF344A63)
                              : const Color(0xFFCBD9E4),
                        ),
                      ),
                    ),
                  ),
                  child: _captchaBytes == null
                      ? const Text('刷新验证码')
                      : LoginCaptchaImage(
                          mode: _mode,
                          child: Image.memory(
                            _captchaBytes!,
                            width: _mode == AuthMode.mobile ? 140 : 120,
                            height: _mode == AuthMode.mobile ? 56 : 35,
                            fit: BoxFit.contain,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 15),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 18),
          child: Text(
            _error,
            style: EcjtuTheme.buttonTextStyle().copyWith(
              color: dark ? const Color(0xFFFFB7B7) : const Color(0xFF9C3D3D),
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(height: 15),
        if (widget.dialogHeader == null) _buildActions(dark),
      ],
    );
    final header = widget.dialogHeader;
    if (header == null) return content;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final scrollHeader = constraints.maxHeight < 260 * scale;
        final pinActions =
            !scrollHeader && Theme.of(context).platform == TargetPlatform.iOS;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!scrollHeader) header,
            Flexible(
              key: const ValueKey('account-editor-scroll'),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (scrollHeader) header,
                    Padding(
                      key: const ValueKey('account-editor-fields'),
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
                      child: RepaintBoundary(child: content),
                    ),
                    if (!pinActions) _actionFooter(dark),
                  ],
                ),
              ),
            ),
            if (pinActions) _actionFooter(dark),
          ],
        );
      },
    );
  }

  Widget _actionFooter(bool dark) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
    child: _buildActions(dark),
  );

  Widget _buildActions(bool dark) {
    final canDelete = widget.onDelete != null && !widget.captchaOnly;
    return OverflowBar(
      alignment: canDelete
          ? MainAxisAlignment.spaceBetween
          : MainAxisAlignment.end,
      spacing: 8,
      overflowSpacing: 8,
      overflowAlignment: OverflowBarAlignment.end,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(
              onPressed: widget.busy ? null : widget.onBack,
              style: _editorActionStyle(dark),
              child: const Text('返回'),
            ),
            if (canDelete)
              TextButton(
                onPressed: widget.busy ? null : widget.onDelete,
                style: TextButton.styleFrom(
                  foregroundColor: dark
                      ? const Color(0xFFFF9B91)
                      : const Color(0xFFB42318),
                  minimumSize: const Size(0, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                    side: BorderSide(
                      color: dark
                          ? const Color(0xFF704541)
                          : const Color(0xFFF0B8B2),
                    ),
                  ),
                ),
                child: const Text('删除账户'),
              ),
          ],
        ),
        FilledButton(
          onPressed: widget.busy ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
            textStyle: EcjtuTheme.buttonTextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Text(
            widget.busy
                ? '正在登录…'
                : widget.captchaOnly
                ? '验证并刷新'
                : '登录并更新',
          ),
        ),
      ],
    );
  }

  ButtonStyle _editorActionStyle(bool dark) => TextButton.styleFrom(
    foregroundColor: EcjtuColors.textFor(context),
    backgroundColor: EcjtuColors.surfaceFor(context),
    minimumSize: const Size(0, 40),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
      side: BorderSide(color: EcjtuColors.borderFor(context)),
    ),
    textStyle: EcjtuTheme.buttonTextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
  );

  Text _label(String value, Size size) => Text(
    value,
    style: EcjtuTheme.buttonTextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
    ).copyWith(color: EcjtuColors.mutedFor(context)),
  );

  TextStyle get _inputStyle {
    final themeText = Theme.of(context).textTheme.bodyLarge;
    return TextStyle(
      fontFamily: themeText?.fontFamily,
      fontFamilyFallback: themeText?.fontFamilyFallback,
      color: EcjtuColors.textFrom(
        context,
        Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFFEAF1FF)
            : const Color(0xFF1F2937),
      ),
      fontSize: 15,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    );
  }

  void _selectMode(AuthMode mode) {
    setState(() {
      _mobileCaptchaRequired = false;
      ++_captchaRequestRevision;
      _captchaLoading = false;
      _mode = mode;
      _captchaBytes = null;
      _captcha.clear();
      _error = '';
    });
    if (mode == AuthMode.jwxt) {
      _refreshCaptcha();
    }
  }

  Future<void> _showAuthModeInfo() async {
    await showDialog<void>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      animationStyle: AnimationStyle.noAnimation,
      builder: (context) => Center(
        child: SizedBox(
          width: 760,
          child: EcjtuDialog(
            maxWidth: 760,
            title: const Text('登录方式说明'),
            content: Text(
              '${AuthMode.mobile.displayName}：使用官方手机端 App 接口登录，功能范围最广，适合以本软件为主使用；与${AuthMode.cas.displayName}共用同一套密码。官方手机端同一账号通常仅允许一台设备登录；保存密码后可自动维护会话。\n\n'
              '${AuthMode.cas.displayName}：使用官方网页版接口登录。除官方手机端里的应用外，支持本软件提供的全部功能；与${AuthMode.mobile.displayName}共用同一套密码。登录通常约 15 秒，极端情况下可达 90 秒；可与官方手机 App 同时使用。\n\n'
              '${AuthMode.jwxt.displayName}：仅使用${AuthMode.jwxt.displayName}独有接口，使用独立密码，不与${AuthMode.mobile.displayName}和${AuthMode.cas.displayName}共享，适合查看成绩、课程、课表、考试、培养方案和日历等教务信息。',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('确定'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refreshCaptcha() async {
    if (!_requiresCaptcha) return;
    final mode = _mode;
    final callback = mode == AuthMode.mobile
        ? widget.onRefreshMobileCaptcha
        : widget.onPrepareCaptcha;
    if (callback == null) return;
    final revision = ++_captchaRequestRevision;
    setState(() {
      _captchaLoading = true;
      _captcha.clear();
      _error = '';
    });
    try {
      final challenge = await callback(_studentId.text.trim());
      if (!mounted || revision != _captchaRequestRevision || _mode != mode)
        return;
      setState(() {
        _captchaBytes = challenge.bytes;
        _captchaLoading = false;
        _captcha.clear();
      });
    } catch (error) {
      if (!mounted || revision != _captchaRequestRevision || _mode != mode)
        return;
      setState(() {
        _captchaLoading = false;
        _error = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _submit() async {
    final studentId = _studentId.text.trim();
    if (studentId.isEmpty) {
      setState(() => _error = '请输入学号');
      return;
    }
    if (widget.initial == null && _password.text.isEmpty) {
      setState(() => _error = '请输入密码');
      return;
    }
    if (_requiresCaptcha && _captcha.text.trim().isEmpty) {
      setState(() => _error = '请输入验证码');
      return;
    }
    if (_requiresCaptcha && (_captchaLoading || _captchaBytes == null)) {
      return;
    }
    if (_mode == AuthMode.mobile &&
        _mobileCaptchaRequired &&
        _captcha.text.trim().length != 4) {
      setState(() => _error = '请输入四位验证码');
      return;
    }
    try {
      await widget.onLogin(
        studentId: studentId,
        authMode: _mode,
        password: _password.text,
        captcha: _captcha.text.trim(),
        remember: _remember,
        preserveSavedCredentials: widget.initial != null && !_remember,
      );
    } catch (error) {
      if (!mounted) return;
      if (_mode == AuthMode.mobile &&
          error is AuthenticationException &&
          error.code == 'MOBILE_CAPTCHA_REQUIRED') {
        setState(() {
          _mobileCaptchaRequired = true;
          _captchaBytes = error.captcha?.bytes;
          _captcha.clear();
          _error = error.message;
        });
        if (_captchaBytes == null) unawaited(_refreshCaptcha());
        return;
      }
      setState(() => _error = error.toString().replaceFirst('Bad state: ', ''));
      if (_mode == AuthMode.jwxt) unawaited(_refreshCaptcha());
    }
  }

  void _clearError() {
    if (_error.isNotEmpty) setState(() => _error = '');
  }
}
