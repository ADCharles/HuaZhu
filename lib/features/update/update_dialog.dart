import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:io';
import '../../app/app_edition.dart';
import '../../app/remote_features.dart';
import 'android_update_service.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../widgets/ecjtu_widgets.dart';
import 'github_update_auth.dart';
import 'update_models.dart';
import 'windows_update_service.dart';

Future<void> showUpdateDialog(BuildContext context) =>
    AppEdition.hasUpdateSettings && (Platform.isWindows || Platform.isAndroid)
    ? showEcjtuDialog<void>(
        context: context,
        builder: (_) => const _UpdateDialog(),
      )
    : Future<void>.value();

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog();
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  final WindowsUpdateService service = Platform.isAndroid
      ? AndroidUpdateService.instance
      : WindowsUpdateService.instance;
  @override
  void initState() {
    super.initState();
    service.addListener(_changed);
    unawaited(service.check());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    service.removeListener(_changed);
    super.dispose();
  }

  Future<void> _authorize() async {
    await showDialog<void>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      builder: (_) => _GitHubAuthorizationDialog(auth: service.auth),
    );
    await service.authorizationChanged();
  }

  @override
  Widget build(BuildContext context) => EcjtuDialog(
    title: const Text('软件更新'),
    maxWidth: 580,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        Text(
          '华助${service.source.test ? ' · 测试版' : ''}',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
        ),
        Text('当前版本 ${AppEdition.displayVersionLabel}'),
        if (service.supportsAutomatic) ...[
          Row(
            children: [
              const Expanded(child: Text('自动更新')),
              EcjtuSwitch(
                value: service.automatic,
                onChanged: (value) {
                  unawaited(service.setAutomatic(value));
                },
              ),
            ],
          ),
          Text(
            Platform.isAndroid ? '自动下载更新，安装时由系统确认。' : '自动下载更新，在下次启动时安装。',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
        if (service.source.test) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  service.login == null
                      ? 'GitHub 尚未授权'
                      : 'GitHub · ${service.login}',
                ),
              ),
              TextButton(
                onPressed: service.busy ? null : _authorize,
                child: Text(service.login == null ? '授权 GitHub' : '更换账号'),
              ),
              if (service.login != null)
                TextButton(
                  onPressed: service.busy
                      ? null
                      : () async {
                          await service.auth.signOut();
                          await service.authorizationChanged();
                        },
                  child: const Text('退出授权'),
                ),
            ],
          ),
        ],
        Text(
          service.status,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (service.phase == UpdatePhase.downloading)
          LinearProgressIndicator(value: service.progress),
        if (service.phase == UpdatePhase.checking)
          const LinearProgressIndicator(),
        ListenableBuilder(
          listenable: RemoteFeatures.current,
          builder: (context, _) {
            final notes = RemoteFeatures.current.bulletins.plainText(
              service.offeredVersion ?? '', Platform.operatingSystem,
            );
            if (notes != null) return SelectableText(notes);
            return service.releaseNotes.isNotEmpty
                ? UpdateReleaseNotes(data: service.releaseNotes)
                : const SizedBox.shrink();
          },
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: service.busy ? null : () => service.check(),
        child: const Text('检查更新'),
      ),
      if (service.release != null && !service.hasPending)
        OutlinedButton(
          onPressed: service.busy ? null : () => service.download(),
          child: const Text('下载更新'),
        ),
      if (service.hasPending)
        OutlinedButton(
          onPressed: service.busy
              ? null
              : () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    useRootNavigator: !EcjtuPaneDialogScope.contains(context),
                    builder: (context) => EcjtuDialog(
                      title: Text(Platform.isAndroid ? '安装更新' : '重启并更新'),
                      content: Text(
                        Platform.isAndroid
                            ? '将打开系统安装界面。'
                            : '应用将关闭并安装更新，请先保存正在编辑的内容。',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('取消'),
                        ),
                        OutlinedButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(Platform.isAndroid ? '安装更新' : '重启并更新'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) await service.install();
                },
          child: Text(Platform.isAndroid ? '安装更新' : '重启并更新'),
        ),
    ],
  );
}

class UpdateReleaseNotes extends StatelessWidget {
  const UpdateReleaseNotes({super.key, required this.data});
  final String data;
  @override
  Widget build(BuildContext context) => MarkdownBody(
    data: data,
    selectable: true,
    styleSheet: MarkdownStyleSheet.fromTheme(
      Theme.of(context),
    ).copyWith(code: Theme.of(context).textTheme.bodyMedium),
    onTapLink: (text, href, title) {
      final uri = Uri.tryParse(href ?? '');
      if (uri != null && const {'https', 'http'}.contains(uri.scheme)) {
        unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
      }
    },
  );
}

class _GitHubAuthorizationDialog extends StatefulWidget {
  const _GitHubAuthorizationDialog({required this.auth});
  final GitHubUpdateAuth auth;
  @override
  State<_GitHubAuthorizationDialog> createState() =>
      _GitHubAuthorizationState();
}

class _GitHubAuthorizationState extends State<_GitHubAuthorizationDialog> {
  GitHubDeviceCode? code;
  String? error;
  bool waiting = false;
  bool useToken = false;
  final token = TextEditingController();
  @override
  void dispose() {
    widget.auth.cancel();
    token.clear();
    token.dispose();
    super.dispose();
  }

  Future<void> _begin() async {
    setState(() {
      error = null;
      waiting = true;
      code = null;
    });
    try {
      final value = await widget.auth.begin();
      if (!mounted) return;
      setState(() => code = value);
      final login = await widget.auth.complete(value);
      if (mounted && login != null) Navigator.pop(context);
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = failure is UpdateFailure
              ? failure.message
              : '无法连接 GitHub，请稍后重试',
        );
      }
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  Future<void> _saveToken() async {
    setState(() {
      waiting = true;
      error = null;
    });
    try {
      await widget.auth.savePersonalToken(token.text);
      token.clear();
      if (mounted) Navigator.pop(context);
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = failure is UpdateFailure
              ? failure.message
              : '无法验证访问令牌，请稍后重试',
        );
      }
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) => EcjtuDialog(
    title: const Text('GitHub 授权'),
    maxWidth: 560,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 14,
      children: [
        const Text('请先接受测试仓库邀请，再使用获邀的 GitHub 账号授权。'),
        if (!useToken) ...[
          const Text('GitHub 的 repo 授权包含你有权访问的私有仓库读写权限。本应用仅读取版本和下载更新。'),
          if (code != null) ...[
            const Text('在 GitHub 授权页面输入以下验证码：'),
            SelectableText(
              code!.user,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),

              contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
            ),
            Wrap(
              spacing: 12,
              children: [
                TextButton(
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: code!.user)),
                  child: const Text('复制验证码'),
                ),
                OutlinedButton(
                  onPressed: () => launchUrl(
                    Uri.parse('https://github.com/login/device'),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: const Text('打开授权页面'),
                ),
              ],
            ),
            const Text('正在等待 GitHub 授权'),
          ],
        ] else ...[
          const Text('填写当前 GitHub 账号拥有测试仓库访问权限的访问令牌。'),
          EcjtuTextField(
            controller: token,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'GitHub 访问令牌'),

            contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          ),
        ],
        if (waiting) const LinearProgressIndicator(),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: waiting ? null : () => setState(() => useToken = !useToken),
        child: Text(useToken ? '使用网页授权' : '使用访问令牌'),
      ),
      OutlinedButton(
        onPressed: waiting
            ? null
            : useToken
            ? _saveToken
            : _begin,
        child: Text(useToken ? '验证并保存' : '开始授权'),
      ),
    ],
  );
}
