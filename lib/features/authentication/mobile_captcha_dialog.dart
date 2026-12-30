import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/material.dart';
import '../../widgets/ecjtu_dialog.dart';
import 'jwxt_authentication_client.dart';

class MobileCaptchaDialog extends StatefulWidget {
  const MobileCaptchaDialog({
    super.key,
    this.challenge,
    required this.refresh,
    this.message = '',
  });
  final CaptchaChallenge? challenge;
  final Future<CaptchaChallenge> Function() refresh;
  final String message;
  @override
  State<MobileCaptchaDialog> createState() => _MobileCaptchaDialogState();
}

class _MobileCaptchaDialogState extends State<MobileCaptchaDialog> {
  final input = TextEditingController();
  CaptchaChallenge? image;
  bool busy = false;
  String error = '';
  @override
  void initState() {
    super.initState();
    image = widget.challenge;
    error = widget.message;
    if (image == null)
      WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
  }

  Future<void> refresh() async {
    setState(() {
      busy = true;
      error = '';
      input.clear();
    });
    try {
      final next = await widget.refresh();
      if (mounted) setState(() => image = next);
    } catch (_) {
      if (mounted) setState(() => error = '验证码刷新失败，请稍后重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void submit() {
    if (busy || image == null) return;
    if (input.text.trim().length != 4) {
      setState(() => error = '请输入四位验证码');
      return;
    }
    Navigator.of(context).pop(input.text.trim());
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EcjtuDialog(
    title: const Text('登录验证'),
    maxWidth: 420,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 56,
          child: image == null
              ? const Center(child: Text('正在加载验证码'))
              : Image.memory(image!.bytes, fit: BoxFit.contain),
        ),
        const SizedBox(height: 12),
        EcjtuTextField(
          controller: input,
          autofocus: true,
          maxLength: 4,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => submit(),
          decoration: const InputDecoration(labelText: '验证码'),

          contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
        ),
        if (error.isNotEmpty) Text(error),
      ],
    ),
    actions: [
      OutlinedButton(
        onPressed: busy ? null : refresh,
        child: const Text('刷新验证码'),
      ),
      OutlinedButton(
        onPressed: busy || image == null ? null : submit,
        child: const Text('继续登录'),
      ),
    ],
  );
}
