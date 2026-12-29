import 'package:flutter/material.dart';

import '../../data/app_models.dart';
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_control_palette.dart';
import '../../widgets/ecjtu_widgets.dart';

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
    required this.onBack,
    this.multiAccountEnabled = false,
    this.presentation = AccountManagerPresentation.workspace,
    this.embedded = false,
  });

  final List<AccountIdentity> accounts;
  final AccountIdentity? activeAccount;
  final Future<void> Function(String studentId) onSwitch;
  final VoidCallback onBack;
  final bool multiAccountEnabled;
  final AccountManagerPresentation presentation;
  final bool embedded;

  @override
  State<AccountManagerPage> createState() => _AccountManagerPageState();
}

class _AccountManagerPageState extends State<AccountManagerPage> {
  bool _busy = false;
  bool _switchingAccount = false;

  @override
  Widget build(BuildContext context) {
    final drawer = widget.presentation == AccountManagerPresentation.drawer;
    final compact = MediaQuery.sizeOf(context).width <= 440;
    if (widget.embedded) {
      return Padding(padding: const EdgeInsets.all(16), child: _buildList());
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _busy) return;
        widget.onBack();
      },
      child: Stack(
        children: [
          if (widget.presentation == AccountManagerPresentation.workspace)
            Positioned.fill(
              child: ColoredBox(
                color: AccountManagerPage.barrierColor(context),
              ),
            ),
          SafeArea(
            child: _AccountKeyboardInset(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(compact ? 12 : 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 620,
                      maxHeight: compact ? 576 : 720,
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
                      child: _buildDialogContent(
                        Column(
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
                                          '账户管理',
                                          style: EcjtuTheme.buttonTextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w700,
                                            height: 1.4,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '管理保存在本机的账户',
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
                                            color: EcjtuColors.mutedFor(
                                              context,
                                            ),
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
                        ),
                      ),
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
              showDivider: index + 1 < visibleAccounts.length,
              active: widget.activeAccount?.studentId == account.studentId,
              allowSwitch: widget.multiAccountEnabled,
              busy: _busy,
              onSwitch: () => _switch(account.studentId),
            ),
          ],
      ],
    );
  }

  Widget _buildDialogContent(Widget header) {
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

  Future<void> _switch(String studentId) async {
    setState(() {
      _busy = true;
      _switchingAccount = true;
    });
    try {
      await widget.onSwitch(studentId);
    } catch (_) {
      if (mounted) {
        setState(() => _switchingAccount = false);
        await showDialog<void>(
          context: context,
          useRootNavigator: !EcjtuPaneDialogScope.contains(context),
          animationStyle: AnimationStyle.noAnimation,
          builder: (dialogContext) => EcjtuDialog(
            title: const Text('账号切换失败'),
            content: const Text('请稍后再试。'),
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
    required this.onSwitch,
  });

  final AccountIdentity account;
  final bool showDivider;
  final bool active;
  final bool allowSwitch;
  final bool busy;
  final VoidCallback onSwitch;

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
          [
            account.studentId,
            account.className,
          ].where((text) => text.isNotEmpty).join(' / '),
          style: EcjtuTheme.buttonTextStyle().copyWith(
            color: EcjtuColors.mutedFor(context),
            fontSize: 12,
            fontWeight: FontWeight.w400,
            height: 1.45,
          ),
        ),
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
