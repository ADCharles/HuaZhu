import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/windows_close.dart';
import '../widgets/ecjtu_dialog.dart';
import 'app_edition.dart';

/// 测试版首次启动提示。
///
/// 只在第一次打开应用时出现一次（结果写入本地偏好），与账号无关：
/// 添加账号、切换账号都不会再次触发。弹窗带 10 秒硬控，倒计时结束前
/// 既不能点确认，也不能用关闭按钮或点击遮罩关掉。
class TestEditionNotice {
  const TestEditionNotice._();

  static const String seenKey = 'ecjtu.edition.test_intro_seen';
  static const Duration holdDuration = Duration(seconds: 10);

  static Future<void> showOnceIfNeeded() async {
    if (!AppEdition.isTest) return;
    final bool seen;
    try {
      final preferences = await SharedPreferences.getInstance();
      seen = preferences.getBool(seenKey) ?? false;
      if (!seen) await preferences.setBool(seenKey, true);
    } catch (_) {
      return;
    }
    if (seen) return;
    // 首次启动时导航器可能还没挂好，稍等片刻再弹，避免提示被吞掉。
    BuildContext? context;
    for (var attempt = 0; attempt < 60; attempt++) {
      final candidate = WindowsClose.navigatorKey.currentContext;
      if (candidate != null && candidate.mounted) {
        context = candidate;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (context == null) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _TestEditionIntroDialog(),
    );
  }
}

class _TestEditionIntroDialog extends StatefulWidget {
  const _TestEditionIntroDialog();

  @override
  State<_TestEditionIntroDialog> createState() =>
      _TestEditionIntroDialogState();
}

class _TestEditionIntroDialogState extends State<_TestEditionIntroDialog> {
  int _remaining = TestEditionNotice.holdDuration.inSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        _remaining = _remaining > 0 ? _remaining - 1 : 0;
      });
      if (_remaining == 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locked = _remaining > 0;
    return PopScope(
      canPop: !locked,
      child: EcjtuDialog(
        maxWidth: 560,
        showCloseButton: !locked,
        title: const Text('测试版提示'),
        content: const Text(
          '你正在使用测试版，请不要泄露、不要外传。\n\n'
          '测试版可能存在各种 bug，功能也可能随时调整，'
          '请勿用于正式环境。\n\n'
          '使用中遇到问题欢迎随时反馈，感谢你的参与。',
        ),
        actions: [
          FilledButton(
            onPressed: locked ? null : () => Navigator.of(context).pop(),
            child: Text(locked ? '我已知晓（$_remaining）' : '我已知晓'),
          ),
        ],
      ),
    );
  }
}
