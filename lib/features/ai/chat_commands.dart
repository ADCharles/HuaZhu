enum AiChatCommandTarget { model, permissions, agent }

class AiChatCommandResult {
  const AiChatCommandResult({
    this.openSettings,
    this.message,
    this.clearInput = true,
  });
  final AiChatCommandTarget? openSettings;
  final String? message;
  final bool clearInput;
}
