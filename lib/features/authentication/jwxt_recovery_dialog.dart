import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/material.dart';
import '../../data/app_models.dart';
import '../../widgets/ecjtu_dialog.dart';
import 'jwxt_authentication_client.dart';
import 'login_captcha_image.dart';

class JwxtRecoveryDialog extends StatefulWidget {
  const JwxtRecoveryDialog({
    super.key,
    required this.client,
    required this.studentId,
  });
  final JwxtAuthenticationClient client;
  final String studentId;
  @override
  State<JwxtRecoveryDialog> createState() => _JwxtRecoveryDialogState();
}

class _JwxtRecoveryDialogState extends State<JwxtRecoveryDialog> {
  final password = TextEditingController();
  final captcha = TextEditingController();
  CaptchaChallenge? image;
  bool busy = false;
  String error = '';
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    try {
      final value = await widget.client.prepare(widget.studentId);
      if (mounted) setState(() => image = value);
    } catch (_) {
      if (mounted) setState(() => error = '验证码加载失败，请重试');
    }
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final result = await widget.client.submitPassword(
        studentId: widget.studentId,
        password: password.text,
        captcha: captcha.text,
      );
      if (!mounted) return;
      if (result.isSuccess) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() => error = result.message);
      await refresh();
    } catch (_) {
      if (mounted) setState(() => error = '暂时无法登录，请稍后重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    password.dispose();
    captcha.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EcjtuDialog(
    maxWidth: 460,
    title: const Text('重新登录教务系统'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.studentId),
        const SizedBox(height: 12),
        EcjtuTextField(
          controller: password,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.visiblePassword,
          decoration: const InputDecoration(labelText: '教务密码'),

          contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: EcjtuTextField(
                controller: captcha,
                decoration: const InputDecoration(labelText: '验证码'),

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 110,
              height: 42,
              child: InkWell(
                onTap: busy ? null : refresh,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFCBD9E4)),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: image == null
                      ? const Center(child: Text('刷新验证码'))
                      : LoginCaptchaImage(
                          mode: AuthMode.jwxt,
                          child: Image.memory(image!.bytes, fit: BoxFit.contain),
                        ),
                ),
              ),
            ),
          ],
        ),
        if (error.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text(error)),
      ],
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.of(context).pop(false),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: busy ? null : submit,
        child: Text(busy ? '正在登录' : '登录'),
      ),
    ],
  );
}
