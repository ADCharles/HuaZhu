part of 'chat_controller.dart';

typedef _AgentHandoff = ({
  String prompt,
  String sourceId,
  AiProviderConfig config,
  bool full,
  String? accountId,
  List<AiChatAttachment> attachments,
});

bool isDirectAgentTransfer(String text) {
  final input = text.trim();
  if (RegExp(
    r'不要|不想|不用|别发|别交|别转|禁止|取消转交|怎么发|如何发|怎么转|如何转|联系人|通讯录|收件人|[?？]$',
  ).hasMatch(input))
    return false;
  return RegExp(
    r'^(?:请|麻烦|帮我|直接|现在|你|可以|再|然后|\s)*(?:(?:把|将)?(?:这个任务|这件事|任务|这个|上面(?:的内容)?|当前(?:任务|对话)|它|这些|这条消息)?(?:发送给|发给|交给|转交给?|转给|切换到|转到)|让)\s*(?:华助\s*)?agent(?:模式)?(?:\s|[，,。！!：:、]|接手|处理|执行|继续|完成|来做|帮我|$)',
    caseSensitive: false,
  ).hasMatch(input);
}

const _agentHandoffToolName = 'handoff_to_agent';
const _agentHandoffTool = <String, Object?>{
  'name': _agentHandoffToolName,
  'description': '把当前任务交给华助 Agent 执行。可直接传空对象，用户原话自动附带。仅在需要时补充已完成步骤、网页标签和附件。',
  'inputSchema': {
    'type': 'object',
    'properties': {
      'summary': {'type': 'string', 'maxLength': 6000},
      'attachmentIds': {
        'type': 'array',
        'maxItems': 6,
        'items': {'type': 'string'},
      },
    },
    'required': <String>[],
    'additionalProperties': false,
  },
};

extension _AiChatRunners on AiChatController {
  Set<String> get runningSessionIds => {
    for (final entry in _runners.entries)
      if (entry.value.busy) entry.key,
    if (_isConversationRunner && busy && _activeSessionId != null)
      _activeSessionId!,
  };

  AiChatController _ensureRunner() {
    if (_isConversationRunner) return this;
    final id = _activeSessionId!;
    return _runners.putIfAbsent(id, () {
      // Each conversation owns its request, approval and history. The parent
      // remains the sole writer of the shared conversation index.
      final runner = AiChatController(
        bridge: bridge,
        provider: _provider,
        store: _store,
        webSearchStore: webSearchStore,
        webSearchClient: webSearchClient,
        sessionStore: _AiConversationStore(this, id, _namespace),
        agentInstructionsStore: _agentStore,
        modelCatalog: _modelCatalog,
        attachmentReader: _attachmentReader,
        attachmentPicker: _attachmentPicker,
        modelCapabilityStore: _modelCapabilityStore,
        modelRegistry: _modelRegistry,
        maxHistoryTurns: maxHistoryTurns,
        toolTimeout: toolTimeout,
        enableTitleSummaries: enableTitleSummaries,
        canUseDeveloperTools: canUseDeveloperTools,
        readDeveloperToolRejection: readDeveloperToolRejection,
        conversationRunner: true,
      );
      runner._configuration = _configuration;
      runner._namespace = _namespace;
      runner._accountId = _accountId;
      runner._startAgentHandoff = _continueInAgent;
      runner._loading = false;
      runner._memoryWritable = _memoryWritable;
      runner._sessions.add(_sessions.firstWhere((session) => session.id == id));
      _copyConversationTo(runner);
      runner._services = _services;
      runner._servicesLoaded = _servicesLoaded;
      runner._availableModels = _availableModels;
      runner._configuredModels = _configuredModels;
      runner._agentInstructions = _agentInstructions;
      runner._agentLoad = _agentLoad.then((text) {
        runner._agentInstructions = text;
        return text;
      });
      var wasBusy = runner.busy;
      runner.addListener(() {
        if (_disposed || _runners[id] != runner) return;
        if (_activeSessionId == id || wasBusy != runner.busy) _notify();
        wasBusy = runner.busy;
      });
      return runner;
    });
  }

  Future<_AgentHandoff?> _requestAgentHandoff(
    Map<String, Object?> args,
    AiChatCancellation cancellation,
    bool Function() cancelled,
  ) async {
    if (!supportsAgentMode || mode != AiChatMode.chat || _startAgentHandoff == null) return null;
    final summary = args['summary'] ?? '';
    final requested = args['attachmentIds'] ?? const [];
    final source = _activeSessionId;
    if (summary is! String ||
        summary.length > 6000 ||
        source == null ||
        requested is! List ||
        requested.length > 6 ||
        requested.any((value) => value is! String || value.length > 128) ||
        args.keys.any((key) => key != 'summary' && key != 'attachmentIds')) {
      throw const FormatException();
    }
    final userAttachments = _entries
        .expand(attachmentsForEntry)
        .map((a) => a.id)
        .toSet();
    final attachments = <AiChatAttachment>[];
    for (final id in requested.cast<String>().toSet()) {
      final attachment = userAttachments.contains(id)
          ? await _lookupDocument(id)
          : null;
      if (attachment == null) {
        throw const AiProviderException('file_unavailable', '转交附件不可用，请核对附件 ID');
      }
      attachments.add(attachment);
    }
    final messages = _entries
        .where((e) => e.kind == AiChatEntryKind.user)
        .toList();
    final handoff = _configuration.redact(
      summary.trim().isEmpty
          ? (messages.lastOrNull?.text ?? '')
          : summary.trim(),
    );
    _handoffFull = false;
    _handoffModel = null;
    _transferModels.clear();
    for (final model in {_configuration.model, ...configuredModels}) {
      if (model.trim().isNotEmpty) {
        _transferModels[model] = (
          serviceId: _configuration.serviceId,
          model: model,
        );
      }
    }
    if (_store is AiProviderServicesStore) {
      try {
        for (final choice in await loadModelChoices()) {
          if (choice.serviceId == _configuration.serviceId) continue;
          final label = '${choice.serviceName} · ${choice.model}';
          _transferModels.putIfAbsent(
            label,
            () => (serviceId: choice.serviceId, model: choice.model),
          );
        }
      } catch (_) {
        // Keep the active provider available if a secondary catalog is unreadable.
      }
    }
    if (cancelled()) return null;
    final approved = await _confirmAction(
      AiSemanticAction(
        id: _agentHandoffToolName,
        title: '交给 Agent 继续',
        description: '',
        kind: AiActionKind.button,
        invoke: (_) {},
        arguments: [AiActionArgument(name: 'summary', title: '任务交接')],
      ),
      {'summary': handoff},
      cancellation,
      alwaysAsk: true,
    );
    if (!approved || cancelled()) return null;
    final choice = _transferModels[_handoffModel];
    if (choice == null ||
        (_servicesLoaded && !_services.any((s) => s.id == choice.serviceId))) {
      return null;
    }
    final provider = choice.serviceId == _configuration.serviceId
        ? _configuration
        : await (_store as AiProviderServicesStore).loadService(
            choice.serviceId,
          );
    if (cancelled()) return null;
    final userMessages = _entries
        .where((entry) => entry.kind == AiChatEntryKind.user)
        .toList()
        .reversed
        .take(4)
        .toList()
        .reversed;
    final originals = userMessages
        .map((entry) => _configuration.redact(entry.text))
        .join('\n\n');
    return (
      prompt:
          '你已在 Agent 模式接手，请直接执行。\n'
          '${summary.trim().isEmpty ? "" : "进度：$handoff\n"}'
          '用户原话：\n$originals',
      sourceId: source,
      config: provider.copyWith(model: choice.model),
      full: _handoffFull,
      accountId: _accountId,
      attachments: attachments,
    );
  }

  Future<void> _continueInAgent(_AgentHandoff request) async {
    if (_disposed ||
        _shuttingDown ||
        !supportsAgentMode ||
        _activeSessionId != request.sourceId ||
        _readAccountId() != request.accountId) {
      return;
    }
    final config =
        request.config.serviceId == _configuration.serviceId &&
            request.config.model == _configuration.model
        ? request.config
        : (await loadModelProfile(request.config)).applyTo(request.config);
    if (_disposed ||
        _shuttingDown ||
        _activeSessionId != request.sourceId ||
        _readAccountId() != request.accountId ||
        _storedSelection(config) == null) {
      return;
    }
    await newConversation(mode: AiChatMode.agent);
    if (_disposed ||
        _shuttingDown ||
        mode != AiChatMode.agent ||
        _activeSessionId == request.sourceId ||
        _readAccountId() != request.accountId ||
        _storedSelection(config) == null) {
      return;
    }
    _setModelConfiguration(config);
    _sessionConfigurations[_activeSessionId!] = config;
    _sessionPermissionMode = request.full
        ? ChatPermissionMode.automatic
        : ChatPermissionMode.askChanges;
    _globalFiles = request.full;
    final runner = _ensureRunner();
    _reloadModelLists();
    runner._sessionPermissionMode = _sessionPermissionMode;
    runner._globalFiles = request.full;
    _notify();
    runner._stagedAttachments.addAll(request.attachments);
    unawaited(runner._send(request.prompt));
  }

  void _copyConversationTo(AiChatController target) {
    target._mode = _mode;
    target._workspace = _workspace;
    target._globalFiles = _globalFiles;
    target._activeSessionId = _activeSessionId;
    target._activeConversationTitle = _activeConversationTitle;
    target._entries
      ..clear()
      ..addAll(_entries);
    target._turns
      ..clear()
      ..addAll(_turns);
    target._turnOrigins
      ..clear()
      ..addAll(_turnOrigins);
    target._turnIds
      ..clear()
      ..addAll(_turnIds);
    target._messageVersions
      ..clear()
      ..addAll(_messageVersions);
    target._migratedNamespaces
      ..clear()
      ..addAll(_migratedNamespaces);
    target._summary = _summary;
    target._sessionPermissionMode = _sessionPermissionMode;
    target._imageSequence = _imageSequence;
    target._stagedAttachments
      ..clear()
      ..addAll(_stagedAttachments);
    target._attachmentError = _attachmentError;
    target._lastInterrupted = _lastInterrupted;
    target._estimatedContextTokens = _estimatedContextTokens;
    target._lastUsage = _lastUsage;
    target._usageRequests
      ..clear()
      ..addAll(_usageRequests);
    target._modelHistoryStart = _modelHistoryStart;
    target._modelSummaryUsable = _modelSummaryUsable;
    target._modelAccountId = _modelAccountId;
  }

  void _captureRunner() {
    final runner = _activeRunner;
    if (runner == null) {
      if (_activeSessionId case final id?)
        _sessionConfigurations[id] = _configuration;
      return;
    }
    runner._copyConversationTo(this);
    _configuration = runner._configuration;
    _sessionConfigurations[runner._activeSessionId!] = runner._configuration;
  }

  void _retireRunners() {
    final retired = _runners.values.toList();
    _runners.clear();
    _sessionConfigurations.clear();
    for (final runner in retired) runner.dispose();
  }
}

class _AiConversationStore implements AiChatSessionStore {
  _AiConversationStore(this.parent, this.id, this.namespace);
  final AiChatController parent;
  final String id, namespace;

  @override
  Future<List<AiChatSession>> load(String scope) =>
      parent._sessionStore.load(scope);

  @override
  Future<void> save(String scope, List<AiChatSession> sessions) async {
    if (scope != namespace) {
      await parent._sessionStore.save(scope, sessions);
      return;
    }
    if (!merge(scope, sessions)) return;
    await parent._sessionStore.save(scope, List.of(parent._sessions));
  }

  bool merge(String scope, List<AiChatSession> sessions) {
    if (scope != namespace || parent._namespace != namespace) return false;
    final index = parent._sessions.indexWhere((session) => session.id == id);
    if (index < 0) return false;
    final updated = sessions.where((session) => session.id == id).firstOrNull;
    if (updated == null) return false;
    parent._sessions[index] = updated.copyWith(
      titleSummaryAttempted:
          updated.titleSummaryAttempted ||
          parent._sessions[index].titleSummaryAttempted,
    );
    return true;
  }
}
