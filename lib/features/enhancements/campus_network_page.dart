import '../../data/campus_data.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/ai_local_controls.dart';
import '../../data/ai_native_network.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../workbench/smart_work_widgets.dart';
import 'campus_network_client.dart';
import 'enhancement_widgets.dart';

/// 校园网登录。
///
/// 支持两种场景：实验室/图书馆免费 WiFi（无运营商后缀）与
/// 宿舍校园宽带（需要选择运营商）。凭据存放在安全存储，
/// 可在页面内单独修改，不影响账号设置中的智慧交大密码。
class CampusNetworkPage extends StatefulWidget {
  const CampusNetworkPage({
    super.key,
    required this.onBack,
    required this.client,
    this.onOpenPortal,
    this.loadIdentity,
    this.defaultAccount = '',
    this.defaultPassword = '',
  });
  final VoidCallback onBack;
  final CampusNetworkClient client;

  /// 在应用内置浏览器中打开校园网登录页（附带自动填表脚本）。
  final Future<void> Function(Map<String, String> payload)? onOpenPortal;

  /// 回退身份：当前登录的智慧交大账号与密码（用于租用账号等场景）。
  final Future<({String account, String password})?> Function()? loadIdentity;

  /// 首次使用时预填的智慧交大账号与密码。
  final String defaultAccount;
  final String defaultPassword;

  @override
  State<CampusNetworkPage> createState() => _CampusNetworkPageState();
}

class _CampusNetworkPageState extends State<CampusNetworkPage> {
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();

  String _statusLabel = '未检测';
  bool _isCampusNetwork = false;
  String _statusDetail = '';
  bool _needsIsp = false;
  bool _autoLogin = false;
  String _isp = CampusNetworkClient.ispSuffixes.keys.first;
  bool _detecting = false;
  bool _loggingIn = false;
  bool _loaded = false;
  bool _editingCredentials = false;
  bool _needsIspManuallySet = false;
  String _editingSnapshotAccount = '';
  String _editingSnapshotPassword = '';

  bool _usingLocalIdentity = false;
  String _resolvedDefaultAccount = '';
  int _restoreRevision = 0;
  bool get _showRestoreAccount =>
      _resolvedDefaultAccount.isNotEmpty && !_usingLocalIdentity;
  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void didUpdateWidget(covariant CampusNetworkPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.defaultAccount != widget.defaultAccount) {
      _restore();
    }
  }

  @override
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final revision = ++_restoreRevision;
    final config = await widget.client.readConfig();
    final credentials = await widget.client.readCredentials();
    final identity = await widget.loadIdentity?.call();
    final defaultAccount = identity?.account ?? widget.defaultAccount;
    final defaultPassword = identity?.password ?? widget.defaultPassword;
    final account = credentials?.account ?? defaultAccount;
    final password = credentials?.password ?? defaultPassword;
    final usingLocalIdentity =
        credentials == null ||
        (account.trim() == defaultAccount.trim() &&
            password == defaultPassword);
    if (!mounted || revision != _restoreRevision) return;
    setState(() {
      _resolvedDefaultAccount = defaultAccount.trim();
      _accountController.text = account.trim();
      _passwordController.text = usingLocalIdentity ? '' : password;
      _usingLocalIdentity = usingLocalIdentity;
      _needsIspManuallySet = false;
      _needsIsp = widget.client.sessionNeedsIsp ?? (config['needsIsp'] == '1');
      _autoLogin = config['autoLogin'] == '1';
      final savedIsp = widget.client.sessionIspLabel ?? config['isp'] ?? '';
      if (CampusNetworkClient.ispSuffixes.containsKey(savedIsp)) {
        _isp = savedIsp;
      }
      _loaded = true;
    });
    // 进入页面自动检测一次网络（保留手动"检测网络"按钮）。
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _refreshStatus();
      if (mounted && _autoLogin) await _login(silent: true);
    });
  }

  Future<void> _persistConfig() async {
    await widget.client.writeConfig({
      'needsIsp': _needsIsp ? '1' : '0',
      'autoLogin': _autoLogin ? '1' : '0',
      'isp': _isp,
    });
  }

  Future<CampusNetworkStatus> _detect() => widget.client.detect();
  bool get _busy => _detecting || _loggingIn;

  Future<void> _refreshStatus({bool userInitiated = false}) async {
    setState(() {
      _detecting = true;
      _statusDetail = '正在检测网络…';
    });
    try {
      final status = await _detect();
      if (!mounted) return;
      setState(() {
        _statusLabel = status.label;
        _isCampusNetwork = status.isCampusNetwork;
        _statusDetail =
            (status.shape == CampusNetworkShape.online ||
                status.shape == CampusNetworkShape.campusOnline)
            ? '当前网络可直接访问互联网'
            : '';
      });
      if (status.shape == CampusNetworkShape.broadbandUnauthenticated) {
        widget.client.clearSession();
      }
      if (userInitiated && _needsIspManuallySet) {
        setState(() => _needsIspManuallySet = false);
      }
      if (status.shape == CampusNetworkShape.campusOnline &&
          widget.client.sessionNeedsIsp != null) {
        setState(() {
          _needsIsp = widget.client.sessionNeedsIsp!;
          _isp = widget.client.sessionIspLabel ?? _isp;
          _statusDetail = '当前接入：${widget.client.sessionDescription}';
        });
      }
      if (!_needsIspManuallySet &&
          status.isCampusNetwork &&
          widget.client.sessionNeedsIsp == null) {
        try {
          final needsIsp = await widget.client.detectNeedsIsp(
            wlanUserIp: status.wlanUserIp,
          );
          if (mounted &&
              !_needsIspManuallySet &&
              needsIsp != null &&
              needsIsp != _needsIsp) {
            setState(() => _needsIsp = needsIsp);
            unawaited(_persistConfig());
          }
        } catch (_) {}
      }
      // Unknown/off-campus detection must not rewrite broadband as free Wi-Fi.
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusLabel = '检测失败';
        _statusDetail = '$error';
      });
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  Future<void> _logout() async {
    setState(() {
      _loggingIn = true;
      _statusDetail = '正在下线…';
    });
    try {
      final outcome = await widget.client.logout();
      if (mounted) {
        setState(() {
          _statusLabel = outcome.success ? '已发送下线请求' : '下线失败';
          _statusDetail = outcome.message;
        });
      }
    } finally {
      if (mounted) setState(() => _loggingIn = false);
    }
  }

  Future<void> _openPortalManually({bool autoSubmit = false}) async {
    final opener = widget.onOpenPortal;
    if (opener == null) {
      await _showResult('当前平台不支持内置浏览器，请在系统浏览器打开 ${CampusData.networkHost}');
      return;
    }
    await AiNativeNetwork.run('campus_network', () async {
      if (!autoSubmit) {
        await opener(const <String, String>{});
        return;
      }
      var password = _passwordController.text;
      if (password.isEmpty) {
        if (_usingLocalIdentity) {
          final identity = await widget.loadIdentity?.call();
          password = identity?.password ?? widget.defaultPassword;
        } else {
          password = (await widget.client.readCredentials())?.password ?? '';
        }
      }
      if (!mounted) return;
      await opener({
        'account': _accountController.text.trim(),
        'password': password,
        'ispSuffix': _needsIsp
            ? (CampusNetworkClient.ispSuffixes[_isp] ?? '')
            : '',
      });
    });
  }

  Future<void> _showResult(String message) {
    return _showMessage('校园网登录', message);
  }

  Future<void> _showMessage(String title, String message) {
    if (!mounted) return Future<void>.value();
    return showDialog<void>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      builder: (dialogContext) => EcjtuDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  /// 自动登录失败弹窗：确认 + 打开登录界面。
  Future<void> _showFailureDialog(String message) {
    if (!mounted) return Future<void>.value();
    return showDialog<void>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      builder: (dialogContext) => EcjtuDialog(
        title: const Text('校园网登录失败'),
        content: Text('$message\n\n可以打开登录界面核对账号和运营商。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('确认'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await _openPortalManually();
            },
            child: const Text('打开登录界面'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    final sectionGap = compact ? 14.0 : 18.0;
    return WorkbenchSubpageColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SmartWorkPageHeader(
            title: '校园网登录',
            backTitle: '返回增强插件',
            onBack: widget.onBack,
          ),
          SizedBox(height: sectionGap),
          _statusCard(dark),
          SizedBox(height: sectionGap),
          AiProtectedControls(child: _credentialCard(dark)),
          SizedBox(height: sectionGap),
          _actionCard(dark),
        ],
      ),
    );
  }

  Widget _statusCard(bool dark) {
    final size = MediaQuery.sizeOf(context);
    final fontFamily = Theme.of(context).textTheme.bodyMedium?.fontFamily;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 86),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
          ),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前状态：$_statusLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: fontFamily,
                    color: EcjtuColors.textFrom(
                      context,
                      dark
                          ? const Color(0xFFE1EDFF)
                          : EcjtuColors.smartWorkStrongText,
                    ),
                    fontSize: EcjtuMetrics.fontBodyFor(size),
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                ...[
                  const SizedBox(height: 4),
                  Text(
                    _statusDetail.isEmpty ? ' ' : _statusDetail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: fontFamily,
                      color: EcjtuColors.mutedFrom(
                        context,
                        dark
                            ? EcjtuColors.darkTextSecondary
                            : const Color(0xFF667B8E),
                      ),
                      fontSize: EcjtuMetrics.fontCaptionFor(size),
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 112,
            child: OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _refreshStatus(userInitiated: true),
              style: _secondaryButtonStyle(dark),
              child: const Text('检测网络'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _credentialCard(bool dark) {
    final size = MediaQuery.sizeOf(context);
    final fontFamily = Theme.of(context).textTheme.bodyMedium?.fontFamily;
    if (!_loaded) {
      return Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 78),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: EcjtuColors.surfaceFrom(
            context,
            dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
          ),
          border: Border.all(
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
            ),
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const SizedBox(height: 34),
      );
    }
    if (!_editingCredentials) {
      return Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 78),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: EcjtuColors.surfaceFrom(
            context,
            dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
          ),
          border: Border.all(
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
            ),
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '当前校园网账户：${_accountController.text.isEmpty ? '未检测到登录账号' : _accountController.text}',
                    style: TextStyle(
                      fontFamily: fontFamily,
                      color: EcjtuColors.textFrom(
                        context,
                        dark
                            ? const Color(0xFFE1EDFF)
                            : EcjtuColors.smartWorkStrongText,
                      ),
                      fontSize: EcjtuMetrics.fontSmallFor(size),
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _showRestoreAccount ? '使用单独设置的校园网账户' : '正在使用当前账户智慧交大密码',
                    style: TextStyle(
                      fontFamily: fontFamily,
                      color: EcjtuColors.mutedFrom(
                        context,
                        dark
                            ? EcjtuColors.darkTextSecondary
                            : const Color(0xFF667B8E),
                      ),
                      fontSize: EcjtuMetrics.fontCaptionFor(size),
                    ),
                  ),
                ],
              ),
            ),
            if (_showRestoreAccount) ...[
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () async {
                  await widget.client.clearCredentials();
                  final identity = await widget.loadIdentity?.call();
                  if (!mounted) return;
                  setState(() {
                    _editingCredentials = false;
                    _usingLocalIdentity = true;
                    _accountController.text =
                        identity?.account ?? widget.defaultAccount;
                    _passwordController.text = '';
                  });
                },
                style: _secondaryButtonStyle(dark),
                child: const Text('恢复原账户'),
              ),
              const SizedBox(width: 16),
            ],
            OutlinedButton(
              onPressed: () {
                _editingSnapshotAccount = _accountController.text;
                _editingSnapshotPassword = _passwordController.text;
                setState(() => _editingCredentials = true);
              },
              style: _secondaryButtonStyle(dark),
              child: const Text('修改'),
            ),
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
          ),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 520 ? 1 : 2;
              return _grid(constraints.maxWidth, columns, [
                EnhancementFieldLabel(
                  label: '校园网账号',
                  child: EnhancementInput(
                    value: _accountController.text,
                    hintText: '请输入学号',
                    keyboardType: TextInputType.number,
                    onChanged: (value) =>
                        setState(() => _accountController.text = value),
                  ),
                ),
                EnhancementFieldLabel(
                  label: '校园网密码',
                  child: EnhancementInput(
                    value: _passwordController.text,
                    hintText:
                        _usingLocalIdentity &&
                            _accountController.text.trim() ==
                                _resolvedDefaultAccount
                        ? '正在使用当前账户智慧交大密码'
                        : '请输入密码',
                    obscureText: true,
                    onChanged: (value) =>
                        setState(() => _passwordController.text = value),
                  ),
                ),
              ]);
            },
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final hint = Text(
                '请用智慧交大账号密码登录，若确认不同，请在此手动修改',
                style: TextStyle(
                  fontFamily: fontFamily,
                  color: EcjtuColors.mutedFrom(
                    context,
                    dark
                        ? EcjtuColors.darkTextSecondary
                        : const Color(0xFF667B8E),
                  ),
                  fontSize: EcjtuMetrics.fontCaptionFor(size),
                ),
              );
              final actions = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    onPressed: () {
                      _accountController.text = _editingSnapshotAccount;
                      _passwordController.text = _editingSnapshotPassword;
                      setState(() => _editingCredentials = false);
                    },
                    style: _secondaryButtonStyle(dark),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () async {
                      final identity = await widget.loadIdentity?.call();
                      if (!mounted) return;
                      final account = _accountController.text.trim();
                      final enteredPassword = _passwordController.text;
                      final saved = await widget.client.readCredentials();
                      if (!mounted) return;
                      final password = enteredPassword.isNotEmpty
                          ? enteredPassword
                          : saved?.account.trim() == account
                          ? saved?.password ?? ''
                          : identity?.account.trim() == account
                          ? identity?.password ?? widget.defaultPassword
                          : '';
                      if (account.isEmpty || password.isEmpty) {
                        await _showResult('请填写校园网账号和密码');
                        return;
                      }
                      final isDefault =
                          identity != null &&
                          account == identity.account.trim() &&
                          password == identity.password;
                      if (isDefault) {
                        await widget.client.clearCredentials();
                      } else {
                        await widget.client.writeCredentials(account, password);
                      }
                      if (!mounted) return;
                      setState(() {
                        _editingCredentials = false;
                        _usingLocalIdentity = isDefault;
                        _passwordController.text = isDefault ? '' : password;
                      });
                    },
                    style: _primaryButtonStyle(dark),
                    child: const Text('确认'),
                  ),
                ],
              );
              if (constraints.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    hint,
                    const SizedBox(height: 8),
                    Align(alignment: Alignment.centerRight, child: actions),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: hint),
                  const SizedBox(width: 12),
                  actions,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // 重试语义（用户确认）：网速慢（TimeoutException）与 RetCode=512 都
  // 只重试 3 次，不是无限重发；重试耗尽后弹窗告知用户具体错误内容。
  Future<void> _login({bool silent = false}) async {
    final account = _accountController.text.trim();
    if (account.isEmpty) {
      if (!silent) await _showResult('请先填写校园网账号');
      return;
    }
    // 默认态密码框为空：实际用本机智慧交大密码或上次保存的密码登录。
    var password = _passwordController.text;
    if (password.isEmpty) {
      if (_usingLocalIdentity) {
        final identity = await widget.loadIdentity?.call();
        password = identity?.password ?? widget.defaultPassword;
      } else {
        password = (await widget.client.readCredentials())?.password ?? '';
      }
    }
    if (password.isEmpty && !silent) {
      await _showResult('请先填写校园网密码');
      return;
    }
    if (!silent) {
      setState(() {
        _loggingIn = true;
        _statusDetail = '正在登录…';
      });
    } else {
      _loggingIn = true;
    }
    try {
      CampusNetworkStatus status;
      try {
        status = await _detect();
      } on TimeoutException {
        if (!silent) await _showResult('网络响应缓慢（探测超时），请稍后重试');
        if (mounted) {
          setState(() {
            _statusLabel = '网络缓慢';
            _statusDetail = '探测请求超时，未发起登录。';
          });
        }
        return;
      }
      if (status.shape == CampusNetworkShape.online ||
          status.shape == CampusNetworkShape.campusOnline) {
        if (mounted) {
          setState(() {
            _statusLabel = status.label;
            _isCampusNetwork = status.isCampusNetwork;
            _statusDetail =
                status.isCampusNetwork &&
                    widget.client.sessionDescription != null
                ? '当前接入：${widget.client.sessionDescription}'
                : '当前已可上网，无需登录';
            if (status.isCampusNetwork &&
                widget.client.sessionNeedsIsp != null) {
              _needsIsp = widget.client.sessionNeedsIsp!;
              _isp = widget.client.sessionIspLabel ?? _isp;
            }
          });
        }
        return;
      }
      if (!status.isCampusNetwork) {
        if (!silent) await _showResult('当前不在校园网内，无法登录');
        if (mounted) {
          setState(() {
            _statusLabel = status.label;
            _isCampusNetwork = status.isCampusNetwork;
            _statusDetail = '';
          });
        }
        return;
      }
      final wlanUserIp = status.wlanUserIp;
      if (wlanUserIp.isEmpty) {
        if (!silent) await _showResult('无法获取本机网络信息，请手动登录');
        return;
      }
      if (!_needsIspManuallySet) {
        final detected = await widget.client.detectNeedsIsp(
          wlanUserIp: wlanUserIp,
        );
        if (mounted && !_needsIspManuallySet && detected != null) {
          setState(() => _needsIsp = detected);
        }
      }
      const maxAttempts = 3;
      Object? lastError;
      CampusLoginOutcome outcome = CampusLoginOutcome(
        success: false,
        message: '未发起登录',
      );
      Future<void> attemptScenario(bool needsIsp) async {
        for (var attempted = 1; attempted <= maxAttempts; attempted++) {
          try {
            outcome = await widget.client.login(
              account: account,
              password: password,
              ispLabel: needsIsp ? _isp : null,
              wlanUserIp: wlanUserIp,
            );
            lastError = null;
            if (outcome.success || !outcome.retryable) return;
          } on TimeoutException {
            lastError = TimeoutException('登录请求超时（第 $attempted 次）');
          }
          if (attempted < maxAttempts) {
            await Future<void>.delayed(const Duration(seconds: 2));
          }
        }
      }

      await attemptScenario(_needsIsp);
      if (silent && !outcome.success) {
        lastError = null;
        await attemptScenario(!_needsIsp);
        if (outcome.success && mounted) {
          setState(() => _needsIsp = !_needsIsp);
          unawaited(_persistConfig());
        }
      }

      if (lastError is TimeoutException) {
        final detail =
            '网络响应缓慢，登录请求连续 $maxAttempts 次超时，'
            '请检查校园网连接后手动重试。';
        if (!silent) {
          await _showResult(detail);
        } else if (mounted) {
          await _showFailureDialog(detail);
        }
        if (mounted) {
          setState(() {
            _statusLabel = '网络缓慢';
            _statusDetail = detail;
          });
        }
        return;
      }
      if (!outcome.success) {
        final detail = outcome.code.isEmpty
            ? outcome.message
            : '${outcome.message}（错误码：${outcome.code}）';
        if (!silent) {
          await _showResult(detail);
        } else if (mounted) {
          await _showFailureDialog(detail);
        }
        if (mounted) {
          setState(() {
            _statusLabel = '登录失败';
            _statusDetail = detail;
          });
        }
        return;
      }
      // Use the scenario actually accepted by the portal, including fallback.
      if (mounted) {
        setState(() {
          _needsIsp = widget.client.sessionNeedsIsp!;
          _isp = widget.client.sessionIspLabel ?? _isp;
        });
        unawaited(_persistConfig());
      }
      // 登录成功后复测，确认真的可以上网。
      bool online;
      try {
        final verify = await _detect();
        online =
            verify.shape == CampusNetworkShape.online ||
            verify.shape == CampusNetworkShape.campusOnline;
      } on TimeoutException {
        online = false;
      }
      if (mounted) {
        setState(() {
          _statusLabel = online ? '校园网·已联网' : '登录成功但暂未连通外网';
          _statusDetail = online
              ? '当前接入：${widget.client.sessionDescription}'
              : '${widget.client.sessionDescription}登录成功，但外网探测超时';
        });
      }
      if (silent && !online && mounted) {
        await _showFailureDialog('校园网登录请求已成功，但当前仍无法访问互联网，请手动登录后重试。');
      }
    } catch (error) {
      final detail = '登录请求异常：$error';
      if (!silent) await _showResult(detail);
      if (mounted) {
        setState(() {
          _statusLabel = '登录失败';
          _statusDetail = detail;
        });
      }
    } finally {
      _loggingIn = false;
      if (mounted) setState(() {});
    }
  }

  Widget _actionCard(bool dark) {
    final size = MediaQuery.sizeOf(context);
    final fontFamily = Theme.of(context).textTheme.bodyMedium?.fontFamily;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
          ),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 520 ? 1 : 2;
              return _grid(constraints.maxWidth, columns, [
                EnhancementFieldLabel(
                  label: '接入场景',
                  child: _compactSelect(
                    value: _needsIsp ? '校园宽带（需选运营商）' : '实验室/图书馆免费WiFi',
                    items: const ['校园宽带（需选运营商）', '实验室/图书馆免费WiFi'],
                    onChanged: (value) {
                      setState(() {
                        _needsIsp = value.startsWith('校园宽带');
                        _needsIspManuallySet = true;
                      });
                      unawaited(_persistConfig());
                    },
                  ),
                ),
                if (_needsIsp)
                  EnhancementFieldLabel(
                    label: '运营商',
                    child: _compactSelect(
                      value: _isp,
                      items: CampusNetworkClient.ispSuffixes.keys.toList(
                        growable: false,
                      ),
                      onChanged: (value) {
                        setState(() => _isp = value);
                        unawaited(_persistConfig());
                      },
                    ),
                  ),
              ]);
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '启动软件后在后台自动登录校园网',
                  style: TextStyle(
                    fontFamily: fontFamily,
                    color: dark
                        ? const Color(0xFFE1EDFF)
                        : EcjtuColors.smartWorkStrongText,
                    fontSize: EcjtuMetrics.fontSmallFor(size),
                    height: 1.3,
                  ),
                ),
              ),
              EcjtuSwitch(
                value: _autoLogin,
                onChanged: _busy
                    ? null
                    : (value) {
                        setState(() => _autoLogin = value);
                        unawaited(_persistConfig());
                        if (value) unawaited(_login(silent: true));
                      },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton(
                onPressed: _loggingIn ? null : () => unawaited(_login()),
                style: _primaryButtonStyle(dark),
                child: const Text('立即登录'),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => unawaited(_logout()),
                style: _secondaryButtonStyle(dark).copyWith(
                  foregroundColor: WidgetStatePropertyAll(
                    dark ? const Color(0xFFE8A59C) : const Color(0xFFAD4135),
                  ),
                  side: WidgetStatePropertyAll(
                    BorderSide(
                      color: dark
                          ? const Color(0xFF8D5757)
                          : const Color(0xFFD9A9A3),
                    ),
                  ),
                  backgroundColor: WidgetStatePropertyAll(
                    dark ? const Color(0xFF302229) : const Color(0xFFFFF5F3),
                  ),
                ),
                child: const Text('断开'),
              ),
              OutlinedButton(
                onPressed: _busy || !_isCampusNetwork
                    ? null
                    : () => _openPortalManually(),
                style: _secondaryButtonStyle(dark),
                child: const Text('打开登录界面'),
              ),
              OutlinedButton(
                onPressed: _busy || !_isCampusNetwork
                    ? null
                    : () => _openPortalManually(autoSubmit: true),
                style: _secondaryButtonStyle(dark),
                child: const Text('打开并登录'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _grid(double width, int columns, List<Widget> children) {
    if (columns == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < children.length; index++) ...[
            children[index],
            if (index < children.length - 1) const SizedBox(height: 10),
          ],
        ],
      );
    }
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final child in children)
          SizedBox(width: (width - 10 * (columns - 1)) / columns, child: child),
      ],
    );
  }

  Widget _compactSelect({
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) => Align(
    alignment: Alignment.centerLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: EcjtuSelectBox<String>(
        value: items.contains(value) ? value : items.first,
        items: items,
        labelBuilder: (item) => item,
        onChanged: onChanged,
        fontSize: EcjtuMetrics.fontSmallFor(MediaQuery.sizeOf(context)),
        textAlign: TextAlign.center,
        height: 34,
        animateOpen: true,
      ),
    ),
  );

  ButtonStyle _primaryButtonStyle(bool dark) {
    final size = MediaQuery.sizeOf(context);
    return FilledButton.styleFrom(
      foregroundColor: Colors.white,
      backgroundColor: dark ? const Color(0xFF2875AA) : const Color(0xFF0867AF),
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontSize: EcjtuMetrics.fontSmallFor(size),
        fontWeight: FontWeight.w700,
      ),
    );
  }

  /// 与设置页紧凑按钮（_SettingsCompactButton）完全一致的次要样式。
  ButtonStyle _secondaryButtonStyle(bool dark) {
    final size = MediaQuery.sizeOf(context);
    return OutlinedButton.styleFrom(
      foregroundColor: EcjtuColors.textFor(context),
      backgroundColor: EcjtuColors.surfaceFrom(
        context,
        dark ? EcjtuColors.darkControlSurface : Colors.white,
      ),
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      side: BorderSide(color: EcjtuColors.borderFor(context)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      textStyle: EcjtuTheme.buttonTextStyle(
        fontSize: EcjtuMetrics.fontCaptionFor(size),
        fontWeight: FontWeight.w400,
      ),
    );
  }
}
