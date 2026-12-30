import 'dart:async';
import 'ai_models.dart';
import 'file_change.dart';

enum AiChatMode { chat, agent }

class AiBrowserTask {
  AiBrowserTask({this.keepDraft = false});
  final bool keepDraft;
  final retained = <String>{};
  void retain(String id) {
    retained.add(id);
    temporary.remove(id);
    read.remove(id);
  }
  bool privateAccess = false;
  Future<void> Function()? onDisconnect;
  final temporary = <String, Future<void> Function()>{};
  final read = <String>{};
  Future<void> release(String id) async {
    final close = temporary.remove(id);
    read.remove(id);
    try {
      await close?.call();
    } on Exception {
      /* The window may already be gone. */
    }
  }

  Future<void> finish() async {
    privateAccess = false;
    try {
      await onDisconnect?.call();
    } on Exception {}
    onDisconnect = null;
    for (final id in temporary.keys.toList().reversed) {
      await release(id);
    }
  }
}

class AiAgentScope {
  const AiAgentScope({
    required this.mode,
    required this.workspace,
    required this.global,
    this.onPhase,
    this.ownerId,
    this.browserTask,
    this.isCancelled,
    this.approve,
    this.onFileChanges,
  });
  final AiChatMode mode;
  final String workspace;
  final bool global;
  final void Function(String)? onPhase;
  final String? ownerId;
  final AiBrowserTask? browserTask;
  final bool Function()? isCancelled;
  final Future<bool> Function(AiSemanticAction, Map<String, Object?>)? approve;
  final void Function(List<AiFileChange>)? onFileChanges;
  static final _key = Object();
  static AiAgentScope? get current => Zone.current[_key] as AiAgentScope?;
  T run<T>(T Function() operation) =>
      runZoned(operation, zoneValues: {_key: this});
}
