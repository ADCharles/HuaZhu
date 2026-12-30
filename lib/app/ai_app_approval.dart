import 'dart:async';

import 'package:flutter/material.dart';

import '../features/ai/ai_models.dart';
import '../features/ai/chat_permission_store.dart';
import '../widgets/ecjtu_widgets.dart';

class AppAiApproval with WidgetsBindingObserver {
  AppAiApproval({required this.context, ChatPermissionStore? store})
    : _store = store ?? ChatPermissionStore() {
    WidgetsBinding.instance.addObserver(this);
  }
  final BuildContext? Function() context;
  final ChatPermissionStore _store;
  final _foregroundWaiters = <Completer<void>>{};
  bool _disposed = false;

  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      for (final waiter in _foregroundWaiters.toList()) {
        if (!waiter.isCompleted) waiter.complete();
      }
    }
  }

  Future<bool> approve(
    AiSemanticAction action,
    Map<String, Object?> args,
  ) async {
    final mode = await _store.readMode();
    if (_disposed) return false;
    if (mode == ChatPermissionMode.automatic ||
        (mode == ChatPermissionMode.askChanges &&
            action.kind == AiActionKind.openFeature))
      return true;
    if (!_foreground) {
      final waiter = Completer<void>();
      _foregroundWaiters.add(waiter);
      try {
        await waiter.future.timeout(const Duration(seconds: 35));
      } on TimeoutException {
        return false;
      } finally {
        _foregroundWaiters.remove(waiter);
      }
    }
    final target = context();
    if (_disposed || target == null || !target.mounted) return false;
    return await showEcjtuDialog<bool>(
          context: target,
          builder: (dialogContext) => EcjtuDialog(
            title: const Text('确认 AI 操作'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  action.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                for (final arg in action.arguments)
                  if (args.containsKey(arg.name))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('${arg.title}：${args[arg.name]}'),
                    ),
              ],
            ),
            actions: [
              EcjtuDialogAction(
                label: '取消',
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
              EcjtuDialogAction(
                label: '允许',
                onPressed: () => Navigator.pop(dialogContext, true),
              ),
            ],
          ),
        ) ??
        false;
  }

  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    for (final waiter in _foregroundWaiters) {
      if (!waiter.isCompleted) waiter.complete();
    }
    _foregroundWaiters.clear();
  }
}
