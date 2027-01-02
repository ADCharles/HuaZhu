import '../../widgets/ios_glass.dart';
import '../../platform/ios_platform.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import 'package:liquid_glass_widgets/utils/liquidum_spring.dart' show GlassSpring;
import 'dart:math' as math;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show NativeBackdrop;
import 'composer_popover.dart';
import 'service_preset.dart';
import '../../widgets/mobile_chrome_button.dart';
import '../../widgets/mobile_glass_search.dart';
import '../../widgets/mobile_sheet_header.dart';
import 'package:flutter/cupertino.dart'
    show
        CupertinoButton,
        CupertinoIcons,
        CupertinoSheetRoute;
import '../../widgets/mobile_sheet.dart'
    show SheetActivityIndicator, createMobileSheetScrollController;
import '../../widgets/ecjtu_navigation_motion.dart';
import '../../theme/ecjtu_glass.dart';
import '../../widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../widgets/ecjtu_widgets.dart';
import '../settings/settings_rows.dart';
import 'ai_chat_settings_port.dart';
import 'ai_playwright_browser.dart';
import 'agent_instructions_dialog.dart';
import 'agent_resource_settings.dart';
import 'browser_node_runtime.dart';
import 'chat_controller.dart';
import 'chat_inline_page.dart';
import 'chat_settings_local_adapter.dart';
import 'chat_ui_widgets.dart';
import 'provider_models.dart';
import 'provider_web_search.dart';
import 'web_search_client.dart';
import 'web_search_settings.dart';

part 'web_search_settings_page.dart';

enum AiChatSettingsSection {
  configuration('连接与模型'),
  model('模型'),
  context('上下文'),
  credentials('密钥'),
  advanced('高级'),
  permissions('隐私与通用'),
  instructions('长期指令'),
  skills('技能'),
  webSearch('联网搜索');

  const AiChatSettingsSection(this.label);
  final String label;
}

AiChatSettingsSection _canonical(AiChatSettingsSection value) =>
    switch (value) {
      AiChatSettingsSection.credentials ||
      AiChatSettingsSection.model ||
      AiChatSettingsSection.context => AiChatSettingsSection.configuration,
      AiChatSettingsSection.advanced => AiChatSettingsSection.permissions,
      _ => value,
    };

class AiChatSettingsDialog extends StatefulWidget {
  const AiChatSettingsDialog({
    super.key,
    this.controller,
    this.port,
    this.webSearchStore = const WebSearchStore(),
    this.webSearchClient,
    this.initialSection = AiChatSettingsSection.configuration,
    this.onBack,
    this.running = false,
    this.onStop,
  }) : assert(controller != null || port != null);
  final AiChatController? controller;
  final AiChatSettingsPort? port;
  final WebSearchStore webSearchStore;
  final WebSearchClient? webSearchClient;
  final AiChatSettingsSection initialSection;
  final VoidCallback? onBack;
  final bool running;
  final VoidCallback? onStop;
  @override
  State<AiChatSettingsDialog> createState() => _AiChatSettingsDialogState();
}

class _ModelCardKey extends ValueKey<String> {
  const _ModelCardKey(super.value);
}

typedef _ModelBuilder = Widget Function(
  String model, {
  bool split,
  BuildContext? itemContext,
});
typedef _FormRow = ({Key? key, WidgetBuilder build});

class _ModelChoices {
  _ModelChoices(this.configured, this.available);

  final List<String> configured;
  final List<String> available;
  late final collapsedCards = <String, ({Record inputs, Widget child})>{};

  // The same index excludes configured models and relocates mounted cards
  // when a registry read inserts models before a local draft.
  late final Map<String, int> indices = {
    for (var i = 0; i < configured.length; i++) configured[i]: i,
  };
  // Checking whether to show search and building its list share one scan.
  late final _remaining = available
      .where((name) => !indices.containsKey(name))
      .iterator;
  late final bool hasCandidates = configured.isEmpty
      ? available.isNotEmpty
      : _remaining.moveNext();
  late final List<String> candidates = available.isEmpty || configured.isEmpty
      ? available
      : [
          if (hasCandidates) _remaining.current,
          for (; _remaining.moveNext();) _remaining.current,
        ];
  late final _lowercase = [for (final name in candidates) name.toLowerCase()];

  String? _lastQuery;
  List<String> _matches = const [];

  List<String> matching(String query) {
    if (query.isEmpty) return candidates;
    if (query != _lastQuery) {
      _matches = [
        for (var i = 0; i < candidates.length; i++)
          if (_lowercase[i].contains(query)) candidates[i],
      ];
      _lastQuery = query;
    }
    return _matches;
  }
}

class _AiChatSettingsDialogState extends State<AiChatSettingsDialog> {
  final _form = GlobalKey<FormState>();
  final _contextAnchor = GlobalKey();
  final _customModelAnchor = GlobalKey();
  final _addedModelAnchor = GlobalKey();
  ScrollController? _ownedScroll;
  ScrollController get _scroll =>
      _ownedScroll ??= createMobileSheetScrollController(context);
  final _baseUrl = TextEditingController();
  final _model = TextEditingController();
  final _customModel = TextEditingController();
  final _contextLimit = TextEditingController();
  final _compactThreshold = TextEditingController();
  final _key = TextEditingController();
  final _serviceName = TextEditingController();
  AiProviderConfig? _draftBase;
  String _serviceId = '';
  AiChatSettingsSection? _editorEntry;
  bool get _editingService => _editorEntry != null;
  int _serviceLevel = 0;
  String get _suggestion {
    final names = _snapshot!.services.map((s) => s.name).toSet();
    var i = 1;
    while (names.contains('服务 $i')) {
      i++;
    }
    return '服务 $i';
  }

  final _directoryModels = <String, ValueNotifier<List<String>>>{};
  final _agentDraft = TextEditingController();
  bool _agentDraftLoaded = false;
  Future<String>? _instructionRead;

  void _prepareInstructions() {
    if (_agentDraftLoaded || _instructionRead != null ||
        _port is! AiChatLocalSettingsAdapter) return;
    final read = _instructionRead = _port.loadAgentInstructions();
    read.then<void>((value) {
      if (!mounted || _agentDraftLoaded || _section == AiChatSettingsSection.instructions) return;
      _agentDraft.text = value;
      _agentDraftLoaded = true;
    }, onError: (Object _) {
      _instructionRead = null;
    });
  }
  late final AiChatSettingsPort _port =
      widget.port ?? AiChatLocalSettingsAdapter(widget.controller!);
  AiChatSettingsSnapshot? _snapshot;
  _WebSearchDraft? _webSearch;
  Future<WebSearchSettings>? _legacySearch;
  AiProviderProtocol _protocol = AiProviderProtocol.chatCompletions;
  AiReasoningEffort _reasoningEffort = AiReasoningEffort.off;
  List<AiReasoningEffort> _supportedEfforts = AiReasoningEffort.values;
  bool _streaming = true, _autoCompact = true, _privacyProtection = true;
  bool _multiAccountInteraction = false, _clearKey = false;
  bool _planAndExecute = false, _reflection = false, _longTermMemory = false;
  bool _loading = true,
      _savingForm = false,
      _fetchingModels = false,
      _testingConnection = false,
      _testingConversation = false;
  String? _fetchError;
  String? _error, _connectionStatus, _connectionError, _testModel;
  final _savingPreferences = ValueNotifier(false);
  bool get _saving => _savingForm || _savingPreferences.value;
  final _capabilities = ValueNotifier(const AiModelCapabilities());
  bool _loadingModelProfile = false;
  Timer? _profileDebounce;
  int _profileGeneration = 0;
  Future<void>? _pendingProfile;
  String? _displayedProfileKey;
  final _profileDrafts = <String, AiModelProfile>{};
  final _modelSearch = ValueNotifier<String>('');
  String? _expandedModel;
  String? _addedModel;
  var _choices = _ModelChoices(const [], const []);
  List<String> get _models => _choices.available;
  List<String> get _configuredModels => _choices.configured;
  String? _registryService;
  final _registryDrafts = <String, List<String>>{};
  final _candidateDrafts = <String, List<String>>{};
  int _registryGeneration = 0;
  AiChatCancellation? _modelCancellation,
      _testCancellation,
      _conversationCancellation;
  late AiChatSettingsSection _section = _canonical(widget.initialSection);
  bool get _working =>
      _loading ||
      _saving ||
      _fetchingModels ||
      _testingConnection ||
      _testingConversation;
  bool get _committing =>
      _loading ||
      _saving ||
      _loadingModelProfile ||
      _testingConversation ||
      (_section == AiChatSettingsSection.webSearch && _webSearch?.value == null);
  String? get _draftKey => _clearKey
      ? ''
      : _key.text.trim().isEmpty
      ? null
      : _key.text.trim();
  static const _preferenceSections = [
    AiChatSettingsSection.permissions,
    AiChatSettingsSection.instructions,
  ];
  static const _mobileSections = [
    AiChatSettingsSection.configuration,
    AiChatSettingsSection.webSearch,
    ..._preferenceSections,
  ];
  static const _sections = [..._mobileSections, AiChatSettingsSection.skills];

  AiChatSettingsSection? get _initialEditor => switch (widget.initialSection) {
    AiChatSettingsSection.model ||
    AiChatSettingsSection.context => widget.initialSection,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    _editorEntry = _initialEditor;
    if (_section == AiChatSettingsSection.webSearch) _loadWebSearch();
    final port = _port;
    if (port is AiChatLocalSettingsAdapter) {
      final snapshot = port.snapshot;
      _applySnapshot(snapshot);
      _loading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _directory && CupertinoSheetRoute.hasParentSheet(context)) {
          _prepareInstructions();
        }
      });
      if (_editingService) {
        _revealModel(
          contextSection:
              widget.initialSection == AiChatSettingsSection.context,
        );
      }
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snapshot = await _port.read();
      if (!mounted) return;
      setState(() => _applySnapshot(snapshot));
    } on AiProviderException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '设置暂时无法读取，请重试');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        if (widget.initialSection == AiChatSettingsSection.model ||
            widget.initialSection == AiChatSettingsSection.context) {
          _revealModel(
            contextSection:
                widget.initialSection == AiChatSettingsSection.context,
          );
        }
      }
    }
  }

  void _applySnapshot(
    AiChatSettingsSnapshot snapshot, {
    bool leavingEditor = false,
  }) {
    final config = snapshot.configuration;
    _snapshot = snapshot;
    _privacyProtection = config.privacyProtection;
    _multiAccountInteraction = config.multiAccountInteraction;
    _planAndExecute = config.planAndExecute;
    _reflection = config.reflection;
    _longTermMemory = config.longTermMemory;
    // Local snapshots keep their model and service lists when the controller
    // replaces its data. Direct preference entry can use that same snapshot later.
    if (_draftBase == null &&
        _port is AiChatLocalSettingsAdapter &&
        (_section == AiChatSettingsSection.instructions ||
            _section == AiChatSettingsSection.webSearch ||
            _section == AiChatSettingsSection.permissions)) {
      return;
    }
    _applyServiceSnapshot(snapshot, leavingEditor: leavingEditor);
  }

  void _applyServiceSnapshot(
    AiChatSettingsSnapshot snapshot, {
    bool leavingEditor = false,
  }) {
    final config = snapshot.configuration;
    _draftBase = config;
    _serviceId = config.serviceId;
    _choices = _ModelChoices(
      {
        ...snapshot.configuredModels,
        if (config.model.isNotEmpty) config.model,
      }.toList(),
      snapshot.availableModels,
    );
    _registryService = _serviceKey(config);
    _candidateDrafts[_registryService!] = _models;
    _protocol = config.protocol;
    _streaming = config.streaming;
    _autoCompact = config.autoCompact;
    _reasoningEffort = config.reasoningEffort;
    _supportedEfforts = config.supportedReasoningEfforts;
    _key.clear();
    _clearKey = false;
    // The outgoing route still paints the fields and capability switches.
    if (leavingEditor) return;
    _capabilities.value = config.modelCapabilities;
    _serviceName.text =
        snapshot.services
            .where((s) => s.id == config.serviceId)
            .firstOrNull
            ?.name ??
        '';
    _baseUrl.text = config.baseUrl;
    _model.text = config.model;
    _expandedModel = null;
    _contextLimit.text = '${config.contextTokenLimit}';
    _compactThreshold.text = '${config.autoCompactThreshold}';
    _displayedProfileKey = _profileKey(_registryService!, config.model);
    _customModel.clear();
    _modelSearch.value = '';
  }

  GlobalKey? _pendingModelAnchor;

  void _revealModel({bool contextSection = false, bool added = false}) {
    final model = _model.text;
    if (contextSection && _expandedModel != model &&
        _choices.indices.containsKey(model)) {
      setState(() => _expandedModel = model);
    }
    final scheduled = _pendingModelAnchor != null;
    _pendingModelAnchor = contextSection
        ? _contextAnchor
        : added
        ? _addedModelAnchor
        : _customModelAnchor;
    if (scheduled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final key = _pendingModelAnchor;
      _pendingModelAnchor = null;
      if (!mounted || _section != AiChatSettingsSection.configuration) return;
      final anchor = key?.currentContext;
      if (anchor != null) {
        final target = anchor.findRenderObject();
        if (target == null || !target.attached) return;
        final position = _scroll.positions.length == 1
            ? _scroll.position
            : Scrollable.maybeOf(anchor)?.position;
        if (position == null || !position.hasContentDimensions) return;
        position.ensureVisible(
          target,
          alignment: .18,
          duration:
              _addedModel != null && !MediaQuery.disableAnimationsOf(context)
              ? const Duration(milliseconds: 220)
              : Duration.zero,
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _clearDirectoryModels() {
    for (final models in _directoryModels.values) {
      models.dispose();
    }
    _directoryModels.clear();
  }

  ValueNotifier<List<String>> _modelsForCard(AiProviderService service) =>
      _directoryModels.putIfAbsent(service.id, () {
        final model = service.configuration.model;
        final models = ValueNotifier([if (model.isNotEmpty) model]);
        unawaited(_readCardModels(service, models));
        return models;
      });

  Future<void> _readCardModels(
    AiProviderService service,
    ValueNotifier<List<String>> models,
  ) async {
    try {
      final configured = await _port.loadConfiguredModels(service.configuration);
      if (mounted &&
          identical(_directoryModels[service.id], models) &&
          !listEquals(models.value, configured)) {
        models.value = configured;
      }
    } catch (_) {
      // The service's active model remains available on a failed registry read.
    }
  }

  void _setSection(AiChatSettingsSection value) {
    _section = _canonical(value);
    if (_section != AiChatSettingsSection.webSearch) _webSearch?.stopTest();
    if (_section == AiChatSettingsSection.webSearch && _webSearch == null) {
      _loadWebSearch();
    }
    final snapshot = _snapshot;
    if (_section == AiChatSettingsSection.configuration &&
        _draftBase == null &&
        snapshot != null) {
      _applyServiceSnapshot(snapshot);
    }
  }

  @override
  void didUpdateWidget(AiChatSettingsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection) {
      _setSection(widget.initialSection);
      _editorEntry = _initialEditor;
      if (_editingService) {
        _revealModel(
          contextSection:
              widget.initialSection == AiChatSettingsSection.context,
        );
      } else if (_scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    }
  }

  AiProviderConfig _draft() =>
      (_draftBase ?? _snapshot!.configuration).copyWith(
        serviceId: _serviceId,
        protocol: _protocol,
        baseUrl: _baseUrl.text.trim(),
        model: _model.text.trim(),
        streaming: _streaming,
        contextTokenLimit: int.tryParse(_contextLimit.text.trim()),
        autoCompact: _autoCompact,
        autoCompactThreshold: int.tryParse(_compactThreshold.text.trim()),
        reasoningEffort: _reasoningEffort,
        supportedReasoningEfforts: List.unmodifiable(_supportedEfforts),
        privacyProtection: _privacyProtection,
        multiAccountInteraction: _multiAccountInteraction,
        planAndExecute: _planAndExecute,
        reflection: _reflection,
        longTermMemory: _longTermMemory,
      );

  AiProviderConfig get _preferences => _snapshot!.configuration.copyWith(
    privacyProtection: _privacyProtection,
    multiAccountInteraction: _multiAccountInteraction,
    planAndExecute: _planAndExecute,
    reflection: _reflection,
    longTermMemory: _longTermMemory,
  );

  Future<void> _savePreferences() async {
    final previous = _snapshot!.configuration;
    final next = _preferences;
    _savingPreferences.value = true;
    if (_error != null) setState(() => _error = null);
    try {
      await _port.save(next);
      if (!mounted) return;
      final source = _snapshot!;
      _snapshot = AiChatSettingsSnapshot(
        configuration: next,
        hasApiKey: source.hasApiKey,
        availableModels: source.availableModels,
        configuredModels: source.configuredModels,
        services: source.services,
        supportsServices: source.supportsServices,
        multiAccountInteractionAvailable:
            source.multiAccountInteractionAvailable,
      );
    } catch (error) {
      if (!mounted) return;
      _privacyProtection = previous.privacyProtection;
      _multiAccountInteraction = previous.multiAccountInteraction;
      _planAndExecute = previous.planAndExecute;
      _reflection = previous.reflection;
      _longTermMemory = previous.longTermMemory;
      setState(() {
        _error = error is AiProviderException ? error.message : '设置保存失败，请重试';
      });
    } finally {
      if (mounted) {
        _savingPreferences.value = false;
        // A different section may now own the save and navigation actions.
        if (_section != AiChatSettingsSection.permissions ||
            !_snapshot!.supportsServices) {
          setState(() {});
        }
      }
    }
  }

  Future<void> _loadWebSearch() async {
    if (_webSearch != null && _webSearch!.error == null) return;
    final draft = _webSearch ??= _WebSearchDraft();
    if (draft.error != null) setState(() => draft.error = null);
    try {
      final value = await widget.webSearchStore.load();
      if (mounted) setState(() => draft.reset(value));
    } catch (_) {
      if (mounted) setState(() => draft.error = '无法读取本机的联网搜索设置');
    }
  }

  void _editWebSearch(VoidCallback edit) {
    if (_saving) return;
    _unfocus();
    setState(() {
      _webSearch!.clearFeedback();
      edit();
    });
  }

  void _onWebSearchInput(String _) {
    final draft = _webSearch!;
    if (draft.error != null || draft.test != null || draft.report != null) {
      setState(draft.clearFeedback);
    }
  }

  Future<void> _testSearchSource() async {
    final draft = _webSearch!;
    final source = draft.current;
    if (_saving || source == null) return;
    _unfocus();
    if (draft.test != null) {
      setState(draft.stopTest);
      return;
    }
    draft.clearFeedback();
    final settings = draft.buildSettings(only: source);
    if (settings == null) {
      setState(() {});
      return;
    }
    final request = AiChatCancellation();
    setState(() => draft.test = request);
    final timer = Stopwatch()..start();
    String? report;
    String? failure;
    try {
      final rows = await (widget.webSearchClient ?? WebSearchClient()).search(
        settings: settings,
        query: 'Flutter',
        cancellation: request,
      );
      report = rows.isEmpty
          ? '服务已响应，未返回搜索结果'
          : '搜索成功 · ${rows.length} 条结果 · ${timer.elapsedMilliseconds} ms';
    } on AiProviderException catch (error) {
      failure = error.message;
    } catch (_) {
      failure = '搜索测试失败，请重试';
    }
    if (!mounted || draft.test != request) return;
    setState(() {
      draft.test = null;
      draft.report = report;
      draft.error = failure;
    });
  }

  Future<void> _saveWebSearch() async {
    _unfocus();
    final draft = _webSearch!;
    draft.stopTest();
    final next = draft.buildSettings();
    if (next == null) {
      setState(() => draft.open(draft.invalid));
      return;
    }
    setState(() {
      _savingForm = true;
      draft.clearFeedback();
    });
    try {
      await widget.webSearchStore.save(next);
    } catch (_) {
      if (mounted) {
        setState(() {
          draft.error = '联网搜索设置保存失败，请重试';
          _savingForm = false;
        });
      }
      return;
    }
    if (!mounted) return;
    final fromDetail = draft.hasDetail;
    setState(() {
      draft.reset(next);
      _legacySearch = null;
      _savingForm = false;
    });
    if (_section != AiChatSettingsSection.webSearch || fromDetail) return;
    if (CupertinoSheetRoute.hasParentSheet(context) &&
        _snapshot?.supportsServices == true) {
      _up();
    } else {
      widget.onBack?.call();
    }
  }

  Future<void> _save() async {
    if (_committing) return;
    if (_section == AiChatSettingsSection.webSearch) return _saveWebSearch();
    if (!(_form.currentState?.validate() ?? false)) return;
    if (_section == AiChatSettingsSection.permissions) {
      setState(() {
        _savingForm = true;
        _error = null;
      });
      try {
        await _port.save(_preferences);
        if (mounted) widget.onBack?.call();
      } on AiProviderException catch (error) {
        if (mounted) setState(() => _error = error.message);
      } catch (_) {
        if (mounted) setState(() => _error = 'AI 设置保存失败，请稍后重试');
      } finally {
        if (mounted) setState(() => _savingForm = false);
      }
      return;
    }
    if (_editingService &&
        CupertinoSheetRoute.hasParentSheet(context) &&
        _customModel.text.trim().isNotEmpty) {
      _submitCustomModel();
      if (_loadingModelProfile) {
        final generation = _profileGeneration;
        await _pendingProfile;
        if (!mounted ||
            generation != _profileGeneration ||
            _committing ||
            _error != null)
          return;
      }
    }
    final limit = int.tryParse(_contextLimit.text.trim());
    final threshold = int.tryParse(_compactThreshold.text.trim());
    if (limit == null ||
        limit < AiProviderConfig.minContextTokenLimit ||
        limit > AiProviderConfig.maxContextTokenLimit ||
        threshold == null ||
        threshold < 50 ||
        threshold > 95) {
      setState(() {
        _section = AiChatSettingsSection.configuration;
        _error = '请检查上下文上限和压缩阈值';
      });
      _revealModel(contextSection: true);
      return;
    }
    try {
      _draft().endpoint;
    } on AiProviderException catch (error) {
      setState(() {
        _section = AiChatSettingsSection.configuration;
        _error = error.message;
      });
      return;
    }
    setState(() {
      _savingForm = true;
      _error = null;
    });
    try {
      final profile = AiModelProfile(
        contextTokenLimit: int.parse(_contextLimit.text.trim()),
        reasoningEffort: _reasoningEffort,
        supportedReasoningEfforts: List.unmodifiable(_supportedEfforts),
        modelCapabilities: _capabilities.value,
      );
      if (_snapshot!.supportsServices && _port is AiChatServicesPort) {
        await (_port as AiChatServicesPort).saveService(
          _serviceName.text,
          _draft(),
          apiKey: _draftKey,
          modelProfile: profile,
          configuredModels: _configuredModels,
          modelProfiles: _serviceProfiles(profile),
        );
      } else {
        await _port.save(
          _draft(),
          apiKey: _draftKey,
          modelProfile: profile,
          configuredModels: _configuredModels,
          modelProfiles: _serviceProfiles(profile),
        );
      }
      if (mounted) {
        if (_snapshot!.supportsServices && _editingService) {
          await _returnToServices();
        } else {
          widget.onBack?.call();
        }
      }
    } on AiProviderException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'AI 设置保存失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _savingForm = false);
    }
  }

  Map<String, AiModelProfile> _serviceProfiles(AiModelProfile current) {
    final prefix = '${_serviceKey(_draft())}|';
    return {
      for (final e in _profileDrafts.entries)
        if (e.key.startsWith(prefix) &&
            _choices.indices.containsKey(e.key.substring(prefix.length)))
          e.key.substring(prefix.length): e.value,
      if (_model.text.trim().isNotEmpty) _model.text.trim(): current,
    };
  }

  void _changed() {
    if (_connectionStatus != null) setState(() => _connectionStatus = null);
  }

  String _profileKey(String service, String model) =>
      '$service|${model.trim()}';
  String _serviceKey(AiProviderConfig config) {
    try {
      return '${config.serviceId}|${config.serviceEndpoint}';
    } on AiProviderException {
      return '${config.serviceId}|draft|${config.baseUrl.trim()}';
    }
  }

  // Listening here would invalidate the connection fields when the route
  // transfers focus to or from the editor.
  void _unfocus() => FocusScope.of(context, createDependency: false).unfocus();

  void _chooseService(String id, [ServicePreset? preset]) {
    if (_loading || _saving) return;
    dismissEcjtuPopup();
    _unfocus();
    final service = _snapshot!.services.where((s) => s.id == id).firstOrNull;
    final config =
        service?.configuration ??
        AiProviderConfig(
          baseUrl: preset?.address ?? '',
          protocol: preset?.protocol ?? AiProviderProtocol.chatCompletions,
        );
    setState(() {
      _editorEntry = AiChatSettingsSection.configuration;
      _customModel.clear();
      _modelSearch.value = '';
      _clearProbes();
      _fetchError = null;
      _connectionStatus = null;
      _connectionError = null;
      _draftBase = config;
      _serviceId = id;
      if (id.isEmpty) {
        _registryGeneration++;
        _registryService = null;
        _choices = _ModelChoices(const [], const []);
      }
      _serviceName.text = service?.name ?? preset?.name ?? '';
      _protocol = config.protocol;
      _baseUrl.text = config.baseUrl;
      _model.text = config.model;
      _expandedModel = null;
      _addedModel = null;
      _contextLimit.text = '${config.contextTokenLimit}';
      _compactThreshold.text = '${config.autoCompactThreshold}';
      _streaming = config.streaming;
      _autoCompact = config.autoCompact;
      _reasoningEffort = config.reasoningEffort;
      _supportedEfforts = config.supportedReasoningEfforts;
      final preferences = _snapshot!.configuration;
      _privacyProtection = preferences.privacyProtection;
      _multiAccountInteraction = preferences.multiAccountInteraction;
      _planAndExecute = preferences.planAndExecute;
      _reflection = preferences.reflection;
      _longTermMemory = preferences.longTermMemory;
      _capabilities.value = config.modelCapabilities;
      _key.clear();
      _clearKey = false;
      _error = null;
      _connectionStatus = null;
      _displayedProfileKey = null;
    });
    // A new service has no model or remote registry to load. Its identity
    // already comes from the preset, before any fields have been edited.
    _modelChanged(
      newService: id.isEmpty && service == null && _snapshot!.supportsServices
          ? config
          : null,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients && _scroll.offset != 0)
        _scroll.jumpTo(0);
    });
  }

  Future<void> _returnToServices() async {
    if (_directContext && CupertinoSheetRoute.hasParentSheet(context)) {
      widget.onBack!();
      return;
    }
    try {
      final snapshot = await _port.read();
      if (!mounted) return;
      final sheet = CupertinoSheetRoute.hasParentSheet(context);
      _clearServiceDrafts();
      _clearDirectoryModels();
      setState(() {
        _editorEntry = null;
        if (_serviceLevel > 0) {
          _serviceLevel = 1;
          _directories.remove(1);
        }
        _applySnapshot(snapshot, leavingEditor: sheet);
      });
    } catch (_) {
      if (mounted) setState(() => _error = '服务列表刷新失败，请重新打开设置');
    }
  }

  final _sheetSource = GlobalKey();
  bool _confirmingDeletion = false;

  Future<void> _deleteService() async {
    if (_confirmingDeletion ||
        _committing ||
        _serviceId.isEmpty ||
        _port is! AiChatServicesPort)
      return;
    final id = _serviceId;
    final name = _snapshot!.services.where((s) => s.id == id).firstOrNull?.name;
    if (name == null) return;
    _unfocus();
    final navigator = Navigator.of(context, rootNavigator: true);
    _confirmingDeletion = true;
    var answered = false;
    void answer(bool value) {
      if (answered || !mounted || !navigator.mounted) return;
      answered = true;
      navigator.pop(value);
    }

    final title = '删除“$name”？';
    final media = MediaQuery.of(context);
    final useCatalog = Platform.isAndroid && NativeBackdrop.enabled &&
        !media.highContrast && media.textScaler.scale(24) <= 32 &&
        title.runes.length <= 15;
    final bool? confirmed;
    try {
      if (IosPlatform.usesSystemGlass) {
        confirmed = await showIosGlassAlert(context,
            title: title, action: '删除', cancel: '取消', destructive: true);
      } else if (useCatalog) {
        final dark = EcjtuGlass.of(context).dark;
        // Liquidum 1.1.0, glass_alert.dart. Keep the texture at its resting
        // size while the route animates, including when dismissed early.
        final duration = media.disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 300);
        final entrance = AnimationController(vsync: navigator, duration: duration);
        late final RawDialogRoute<bool> route;
        void reveal() {
          if (!route.isCurrent || entrance.isAnimating || entrance.isCompleted) return;
          entrance.forward();
        }
        route = RawDialogRoute<bool>(
          barrierDismissible: false,
          barrierColor: Colors.transparent,
          transitionDuration: duration,
          transitionBuilder: (ctx, animation, _, child) {
            final exiting = animation.status == AnimationStatus.reverse;
            if (exiting && entrance.isAnimating) entrance.stop();
            return AnimatedBuilder(
              animation: entrance,
              child: child,
              builder: (_, panel) {
                double progress(double t) {
                  if (t >= 1) return 1;
                  return (GlassSpring(response: 2 * math.pi / 22.9, dampingRatio: 1)
                        ..target = 1
                        ..step(.3 * t))
                      .value.clamp(0.0, 1.0);
                }
                final shown = progress(entrance.value);
                final alpha = shown * (exiting ? 1 - progress(1 - animation.value) : 1.0);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: Colors.black.withValues(alpha: (dark ? .48 : .2) * alpha)),
                    IgnorePointer(
                      ignoring: exiting || alpha < .01,
                      child: Opacity(
                        opacity: math.max(1 / 255, alpha),
                        child: Transform.scale(
                          scale: 1 + .2 * (1 - shown),
                          child: panel,
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
          pageBuilder: (ctx, _, _) => SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320, maxHeight: 226),
                  child: NativeBackdrop.confirmation(
                    source: _sheetSource,
                    onPainted: reveal,
                    title: '确认',
                    message: '确定删除“$name”吗？',
                    cancel: '取消',
                    confirm: '删除',
                    onResult: (result) {
                      if (ctx.mounted && ModalRoute.isCurrentOf(ctx) == true) answer(result);
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        navigator.push(route);
        // Some embedders cannot supply a readback when the sheet is moving.
        final fallback = Timer(const Duration(milliseconds: 180), reveal);
        try {
          confirmed = await route.completed;
        } finally {
          fallback.cancel();
          entrance.dispose();
        }
      } else {
        confirmed = await liquid.GlassDialog.show<bool>(
          waitForRemoval: true,
          context: context,
          title: title,
          maxWidth: 286,
          actions: [
            liquid.GlassDialogAction(label: '取消', onPressed: () => answer(false)),
            liquid.GlassDialogAction(
              label: '删除',
              isDestructive: true,
              onPressed: () => answer(true),
            ),
          ],
        );
      }
    } finally {
      _confirmingDeletion = false;
    }
    if (confirmed != true ||
        !mounted ||
        _committing ||
        !_editingService ||
        id != _serviceId)
      return;
    setState(() {
      _savingForm = true;
      _error = null;
    });
    try {
      await (_port as AiChatServicesPort).deleteService(id);
      if (mounted) await _returnToServices();
    } on AiProviderException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '服务删除失败，请重试');
    } finally {
      if (mounted) setState(() => _savingForm = false);
    }
  }

  ({Record inputs, bool present})? _draftKeyStatus;

  bool get _hasDraftKey {
    final inputs = (_snapshot, _serviceId, _protocol, _baseUrl.text);
    final cached = _draftKeyStatus;
    if (cached != null && cached.inputs == inputs) return cached.present;
    final present = _checkDraftKey();
    _draftKeyStatus = (inputs: inputs, present: present);
    return present;
  }

  bool _checkDraftKey() {
    final saved = _snapshot!.services
        .where((s) => s.id == _serviceId)
        .firstOrNull;
    if (saved == null) {
      return !_snapshot!.supportsServices && _snapshot!.hasApiKey;
    }
    if (!saved.hasApiKey) return false;
    try {
      return saved.configuration.sameServiceAddress(_draft());
    } on AiProviderException {
      return false;
    }
  }

  Future<void> _readRegistry(AiProviderConfig config, String service) async {
    if (_registryService == service) return;
    _clearProbes();
    _modelCancellation?.cancel();
    if (_editingService && _snapshot!.supportsServices && _serviceId.isEmpty) {
      _registryService = service;
      if (_models.isNotEmpty) {
        _choices = _ModelChoices(_configuredModels, const []);
      }
      _modelSearch.value = '';
      return;
    }
    if (_registryService != null) {
      _registryDrafts[_registryService!] = _configuredModels;
      _candidateDrafts[_registryService!] = _models;
    }
    _registryService = service;
    final generation = ++_registryGeneration;
    setState(() {
      _choices = _ModelChoices(
        _registryDrafts[service] ?? const [],
        _candidateDrafts[service] ?? const [],
      );
    });
    if (_registryDrafts.containsKey(service)) return;
    try {
      final models = await _port.loadConfiguredModels(config);
      if (mounted && generation == _registryGeneration) {
        final configured = {...models, ..._configuredModels}.toList();
        final available = _candidateDrafts[service] ?? const <String>[];
        if (listEquals(configured, _configuredModels) &&
            listEquals(available, _models)) {
          return;
        }
        setState(() => _choices = _ModelChoices(configured, available));
      }
    } on AiProviderException catch (error) {
      if (mounted && generation == _registryGeneration) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted && generation == _registryGeneration) {
        setState(() => _error = '模型列表暂时无法读取，请重试');
      }
    }
  }

  AiModelProfile _profileDraft() => AiModelProfile(
    contextTokenLimit:
        int.tryParse(_contextLimit.text.trim()) ??
        _snapshot!.configuration.contextTokenLimit,
    reasoningEffort: _reasoningEffort,
    supportedReasoningEfforts: List.unmodifiable(_supportedEfforts),
    modelCapabilities: _capabilities.value,
  );

  void _modelChanged({bool debounce = false, AiProviderConfig? newService}) {
    _changed();
    if (!_loadingModelProfile && _displayedProfileKey != null) {
      _profileDrafts[_displayedProfileKey!] = _profileDraft();
    }
    _profileDebounce?.cancel();
    final generation = ++_profileGeneration;
    final config = newService ?? _draft();
    final String service;
    try {
      service = _serviceKey(config);
    } on AiProviderException {
      setState(() => _loadingModelProfile = false);
      return;
    }
    final key = _profileKey(service, config.model);
    _readRegistry(config, service);
    if (config.model.trim().isEmpty) {
      _applyProfile(key, const AiModelProfile());
      return;
    }
    if (key == _displayedProfileKey) {
      setState(() => _loadingModelProfile = false);
      return;
    }
    final port = _port;
    final cached =
        _profileDrafts[key] ??
        (port is AiChatLocalSettingsAdapter && !debounce
            ? port.controller.currentProfileFor(config)
            : null);
    if (cached != null) {
      _applyProfile(key, cached);
      return;
    }
    setState(() => _loadingModelProfile = true);
    if (debounce) {
      _profileDebounce = Timer(
        const Duration(milliseconds: 220),
        () => _readProfile(config, key, generation),
      );
    } else {
      _pendingProfile = _readProfile(config, key, generation);
    }
  }

  Future<void> _readProfile(
    AiProviderConfig config,
    String key,
    int generation,
  ) async {
    try {
      final profile = await _port.loadModelProfile(config);
      if (!mounted || generation != _profileGeneration) return;
      _applyProfile(key, profile);
    } on AiProviderException catch (error) {
      if (mounted && generation == _profileGeneration) {
        setState(() {
          _loadingModelProfile = false;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted && generation == _profileGeneration) {
        setState(() {
          _loadingModelProfile = false;
          _error = '模型设置暂时无法读取，请重试';
        });
      }
    }
  }

  void _applyProfile(String key, AiModelProfile profile) {
    _profileDrafts[key] = profile;
    setState(() {
      _displayedProfileKey = key;
      _capabilities.value = profile.modelCapabilities;
      _reasoningEffort = profile.reasoningEffort;
      _supportedEfforts = profile.supportedReasoningEfforts;
      _contextLimit.text = '${profile.contextTokenLimit}';
      _loadingModelProfile = false;
    });
  }

  Future<void> _testConnection() async {
    if (_working) return;
    final cancellation = AiChatCancellation();
    _testCancellation = cancellation;
    setState(() {
      _clearProbes();
      _testingConnection = true;
      _connectionError = null;
      _connectionStatus = null;
    });
    try {
      final result = await _port.testConnection(
        _draft(),
        apiKey: _draftKey,
        cancellation: cancellation,
      );
      cancellation.check();
      if (mounted) {
        setState(
          () =>
              _connectionStatus = '连接成功 · ${result.latency.inMilliseconds} ms',
        );
      }
    } on AiProviderException catch (error) {
      if (mounted) {
        setState(() {
          if (error.code == 'cancelled') {
            _connectionStatus = '已取消连接测试';
          } else {
            _connectionError = error.message;
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _connectionError = '连接测试失败，请稍后重试');
    } finally {
      if (identical(_testCancellation, cancellation)) {
        _testCancellation = null;
        if (mounted) setState(() => _testingConnection = false);
      }
    }
  }

  Future<void> _refreshModels() async {
    if (_working) return;
    void failed(String message) {
      setState(() {
        if (CupertinoSheetRoute.hasParentSheet(context)) {
          _fetchError = message;
        } else {
          _error = message;
        }
      });
    }

    final cancellation = AiChatCancellation();
    _modelCancellation = cancellation;
    setState(() {
      _fetchingModels = true;
      _fetchError = null;
      _error = null;
    });
    try {
      final models = await _port.fetchModels(
        _draft(),
        apiKey: _draftKey,
        cancellation: cancellation,
      );
      cancellation.check();
      if (mounted) {
        setState(() {
          _modelSearch.value = '';
          _choices = _ModelChoices(_configuredModels, models);
          if (_registryService != null) {
            _candidateDrafts[_registryService!] = models;
          }
        });
      }
    } on AiProviderException catch (error) {
      if (mounted && error.code != 'cancelled') {
        failed(error.message);
      }
    } catch (_) {
      if (mounted) failed('模型列表获取失败，请稍后重试');
    } finally {
      if (identical(_modelCancellation, cancellation)) {
        _modelCancellation = null;
        if (mounted) setState(() => _fetchingModels = false);
      }
    }
  }

  final _probeResults = ValueNotifier<Map<AiConversationProbe, String>>(const {});

  void _reportProbe(AiConversationProbe probe, String status) {
    _probeResults.value = {..._probeResults.value, probe: status};
  }

  String? _testedKey;

  void _clearProbes() {
    _conversationCancellation?.cancel();
    _conversationCancellation = null;
    _testingConversation = false;
    _testModel = null;
    _testedKey = null;
    _probeResults.value = const {};
  }

  AiModelProfile? get _testedProfile {
    final key = _testedKey;
    if (key == null) return null;
    if (key == _displayedProfileKey && !_loadingModelProfile) {
      return _profileDraft();
    }
    return _profileDrafts[key];
  }

  void _setTestCapability(AiConversationProbe probe, bool enabled) {
    final profile = _testedProfile;
    if (profile == null || probe == AiConversationProbe.text) return;
    final caps = profile.modelCapabilities.copyWith(
      visionEnabled: probe == AiConversationProbe.image ? enabled : null,
      toolsEnabled: probe == AiConversationProbe.tool ? enabled : null,
    );
    _profileDrafts[_testedKey!] = profile.copyWith(modelCapabilities: caps);
    if (_testedKey == _displayedProfileKey) _capabilities.value = caps;
  }

  Future<void> _testConversation(String model) async {
    if (!mounted ||
        _working ||
        _loadingModelProfile ||
        (model != _model.text.trim() && !_choices.indices.containsKey(model)))
      return;
    final config = _draft().copyWith(model: model);
    final key = _profileKey(_serviceKey(config), model);
    final apiKey = _draftKey;
    final cancellation = AiChatCancellation();
    _conversationCancellation = cancellation;
    setState(() {
      _testingConversation = true;
      _testModel = model;
      _testedKey = key;
      _probeResults.value = const {};
      _connectionError = null;
      _connectionStatus = null;
    });
    bool active() =>
        mounted && identical(_conversationCancellation, cancellation);
    try {
      final profile = _testedProfile ?? await _port.loadModelProfile(config);
      if (!active()) return;
      cancellation.check();
      _profileDrafts[key] = profile;
      final updates = <AiConversationProbe, bool>{};
      for (final probe in AiConversationProbe.values) {
        if (!active()) return;
        cancellation.check();
        _reportProbe(probe, '测试中…');
        try {
          final result = await _port.testConversation(
            profile.applyTo(config),
            apiKey: apiKey,
            cancellation: cancellation,
            probe: probe,
          );
          cancellation.check();
          if (!active()) return;
          updates[probe] = true;
          _reportProbe(probe, '通过 · ${result.latency.inMilliseconds} ms');
        } on AiProviderException catch (error) {
          if (!active()) return;
          if (error.code == 'cancelled') rethrow;
          final message = config.withKey(apiKey ?? '').redact(error.message);
          final unsupported =
              error.code == 'http' &&
              RegExp(
                r'not support|unsupported|不支持',
                caseSensitive: false,
              ).hasMatch(message) &&
              (probe == AiConversationProbe.image
                      ? RegExp(r'image|vision|图片|图像', caseSensitive: false)
                      : RegExp(
                          r'tools?|function.call|工具',
                          caseSensitive: false,
                        ))
                  .hasMatch(message);
          if (unsupported ||
              error.code == 'tool_format' ||
              error.code == 'response') {
            updates[probe] = false;
          }
          final detail = unsupported ? '不支持' : message;
          _reportProbe(probe, '未通过 · $detail');
        } catch (_) {
          if (!active()) return;
          cancellation.check();
          _reportProbe(probe, '测试失败');
        }
      }
      if (active()) setState(() => updates.forEach(_setTestCapability));
    } catch (_) {
      if (active()) {
        setState(() {
          _probeResults.value = Map.of(_probeResults.value)
            ..removeWhere((_, value) => value == '测试中…');
          if (cancellation.isCancelled) {
            _connectionStatus = '已取消对话测试';
          } else {
            _connectionError = '无法读取模型设置，请重试';
          }
        });
      }
    } finally {
      if (active()) {
        _conversationCancellation = null;
        setState(() => _testingConversation = false);
      }
    }
  }

  @override
  void dispose() {
    _modelCancellation?.cancel();
    _testCancellation?.cancel();
    _clearProbes();
    _profileDebounce?.cancel();
    _profileGeneration++;
    _registryGeneration++;
    _clearDirectoryModels();
    for (final logo in _presetLogos.values) {
      logo.dispose();
    }
    _presetLogos.clear();
    _ownedScroll?.dispose();
    _baseUrl.dispose();
    _modelSearch.dispose();
    _savingPreferences.dispose();
    _capabilities.dispose();
    _probeResults.dispose();
    _model.dispose();
    _customModel.dispose();
    _contextLimit.dispose();
    _compactThreshold.dispose();
    _key.clear();
    _key.dispose();
    _webSearch?.dispose();
    _serviceName.dispose();
    _agentDraft.dispose();
    super.dispose();
  }

  void _select(AiChatSettingsSection value) {
    dismissEcjtuPopup();
    _unfocus();
    setState(() {
      _setSection(value);
      if (value == AiChatSettingsSection.model ||
          value == AiChatSettingsSection.context) {
        _editorEntry = AiChatSettingsSection.configuration;
      }
      _error = null;
    });
    if (value == AiChatSettingsSection.model ||
        value == AiChatSettingsSection.context) {
      _revealModel(contextSection: value == AiChatSettingsSection.context);
    } else if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  void _clearServiceDrafts() {
    _addedModel = null;
    _dialogue = null;
    _draftKeyStatus = null;
    _connectionFields = null;
    _modelCatalog = null;
    _modelCancellation?.cancel();
    _testCancellation?.cancel();
    _clearProbes();
    _profileDebounce?.cancel();
    _profileGeneration++;
    _registryGeneration++;
    _profileDrafts.clear();
    _registryDrafts.clear();
    _candidateDrafts.clear();
  }

  void _cancelServiceEdit() {
    dismissEcjtuPopup();
    _unfocus();
    _clearServiceDrafts();
    setState(() {
      _editorEntry = null;
      _loadingModelProfile = false;
      if (_snapshot case final snapshot?) {
        _applySnapshot(
          snapshot,
          leavingEditor: CupertinoSheetRoute.hasParentSheet(context),
        );
      }
      _connectionStatus = null;
      _connectionError = null;
      _testModel = null;
      _fetchError = null;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) => AiChatTheme(
    child: Builder(builder: (context) => _buildSettings(context)),
  );

  bool get _directory =>
      !_editingService &&
      _section == AiChatSettingsSection.configuration &&
      _snapshot?.supportsServices == true;

  bool get _directContext =>
      _editorEntry == AiChatSettingsSection.context &&
      _serviceLevel == 0 &&
      widget.onBack != null;

  void _up() {
    if (_searchDetailOpen) {
      _editWebSearch(() => _webSearch!.open(null));
      return;
    }
    if (_directContext) {
      widget.onBack!();
      return;
    }
    if (_editingService) {
      _cancelServiceEdit();
    } else if (_serviceLevel > 0) {
      setState(() => _serviceLevel--);
    } else {
      if (_section == AiChatSettingsSection.webSearch) _webSearch?.discard();
      _select(AiChatSettingsSection.configuration);
    }
  }

  Widget _buildSettings(BuildContext context) {
    if (!_editingService) {
      _connectionFields = null;
      _modelCatalog = null;
    }
    if (!CupertinoSheetRoute.hasParentSheet(context)) return _page(context);
    final root = _directory || _loading && !_editingService;
    final nested =
        (!root || _serviceLevel > 0) && _snapshot?.supportsServices == true;
    return ComposerMenuHost(
      canPop: !nested || _directContext,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && nested && !_directContext) _up();
      },
      child: MobileSheetViewport(
        sourceKey: _sheetSource,
        header: ComposerMenuHost.header(_sheetHeader(context, nested: nested)),
        content: EcjtuPageEntrance(
          identity: _editingService
              ? 'edit-service'
              : _serviceLevel > 0
              ? 'services-$_serviceLevel'
              : _searchDetailOpen
              ? _webSearch!.pageTitle
              : nested
              ? _section.name
              : 'directory',
          depth: _serviceLevel + (!root ? 1 : 0) + (_searchDetailOpen ? 1 : 0),
          enabled: true,
          onBack: _up,
          child: root || nested
              ? _sheetPage(context, root: root)
              : _page(context),
        ),
      ),
    );
  }

  ({Record inputs, Widget child})? _header;

  Widget _sheetHeader(BuildContext context, {required bool nested}) {
    final title = _editingService
        ? (_serviceId.isEmpty ? '添加服务' : _serviceName.text)
        : _serviceLevel == 2
        ? '选择服务'
        : _serviceLevel == 1
        ? '模型服务'
        : _searchDetailOpen
        ? _webSearch!.pageTitle
        : nested
        ? _section.label
        : 'AI设置';
    final save =
        nested &&
        (_editingService ||
            _section == AiChatSettingsSection.webSearch &&
                _webSearch?.value != null);
    final inputs = (
      title,
      nested,
      _directContext,
      save,
      save && _committing,
      save && _saving,
      save && EcjtuGlass.of(context).dark,
    );
    final cached = _header;
    if (cached != null && cached.inputs == inputs) return cached.child;
    final child = RepaintBoundary(
      child: MobileSheetHeader(
        title: title,
        close: !nested || _directContext,
        trailing: save
            ? Tooltip(
                triggerMode: TooltipTriggerMode.manual,
                message: '保存',
                child: IgnorePointer(
                  ignoring: _committing,
                  child: MobileChromeButton(
                    inScene: true,
                    settings: MobileChromeButton.aiToolbar(context),
                    icon: _saving
                        ? const SheetActivityIndicator()
                        : Icon(
                            CupertinoIcons.check_mark,
                            size: 22,
                            color: MobileChromeButton.ink(context),
                          ),
                    onTap: () {
                      if (!_committing) _save();
                    },
                  ),
                ),
              )
            : null,
        onBack: nested ? _up : () => widget.onBack?.call(),
      ),
    );
    _header = (inputs: inputs, child: child);
    return child;
  }

  Widget _sheetPage(BuildContext context, {required bool root}) {
    final content = root
        ? _loading
              ? const Center(child: SheetActivityIndicator())
              : _mobileDirectory(context)
        : _sectionContent(context);
    final VoidCallback back = root ? () => widget.onBack?.call() : _up;
    final key = root ? null : const ValueKey('ai-settings-inline');
    // The sheet already provides the AI theme, route material and header.
    return CallbackShortcuts(
      key: key,
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): back},
      child: Focus(
        autofocus: true,
        child: EcjtuGlass.of(context).mobile
            ? content
            : Material(
                color: Theme.of(context).colorScheme.surface,
                child: content,
              ),
      ),
    );
  }

  Widget _group(
    BuildContext context,
    List<Widget> rows, {
    double indent = 16,
    ThemeData? rowTheme,
    Key? key,
    bool first = true,
    bool last = true,
  }) {
    final colors = EcjtuGlass.of(context);
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0 || !first)
            Divider(
              height: .5,
              thickness: .5,
              indent: indent,
              color: colors.text.withValues(alpha: .1),
            ),
          rows[i],
        ],
      ],
    );
    return RepaintBoundary(
      key: key,
      child: Material(
        color: colors.dark ? const Color(0xff29292b) : Colors.white,
        borderRadius: BorderRadius.vertical(
          top: first ? const Radius.circular(20) : Radius.zero,
          bottom: last ? const Radius.circular(20) : Radius.zero,
        ),
        clipBehavior: first || last ? Clip.antiAlias : Clip.none,
        child: rowTheme == null ? column : Theme(data: rowTheme, child: column),
      ),
    );
  }

  ({Record inputs, List<_FormRow> children})? _dialogue;

  List<_FormRow> _dialogueRows(BuildContext context) {
    final separate = _editingService && _serviceLevel > 0;
    final inputs = (
      Theme.of(context),
      separate,
      _saving,
      _loadingModelProfile || _testingConversation,
      _streaming,
      _autoCompact,
    );
    final cached = _dialogue;
    if (cached != null && cached.inputs == inputs) return cached.children;

    final rows = <Widget Function()>[
      () => _switch(
        '流式输出',
        'ai-streaming',
        () => _streaming,
        (value) => _streaming = value,
        detail: '开启时边生成边显示，关闭时整段显示。',
        allowDuringTest: true,
      ),
      _compressionSwitch,
      _compressionThreshold,
    ];
    // The sliver needs the key before layout, but only a visible row needs
    // its controls. Retain the built group across unrelated profile reads.
    _FormRow group(int index) {
      final key = separate
          ? ValueKey('ai-dialogue-row-$index')
          : const ValueKey('ai-dialogue');
      Widget? child;
      return (
        key: key,
        build: (context) => child ??= _group(
          context,
          separate ? [rows[index]()] : [for (final row in rows) row()],
          key: key,
          first: index == 0,
          last: !separate || index == rows.length - 1,
        ),
      );
    }

    final children = [
      for (var i = 0; i < (separate ? rows.length : 1); i++) group(i),
    ];
    _dialogue = (inputs: inputs, children: children);
    return children;
  }

  Widget _heading(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 19, 16, 9),
    child: Text(
      label,
      style: TextStyle(
        color: EcjtuGlass.of(context).muted,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
    ),
  );

  // The nested navigator keeps parent routes mounted during a push. Reuse
  // their scroll views on pop so the sliver delegates keep their children.
  // The fixed-size preset logos are used for this sheet only.
  final _presetLogos = <String, ui.Image>{};
  final _directories = <int, ({Record inputs, Widget child})>{};

  Widget _mobileDirectory(BuildContext context) {
    final inputs = (
      Theme.of(context),
      _error,
      _serviceLevel == 1 ? _snapshot!.services : null,
      _serviceLevel == 0 ? null : _editorCacheExtent(context),
    );
    final cached = _directories[_serviceLevel];
    if (cached != null && cached.inputs == inputs) return cached.child;
    if (_serviceLevel == 0) {
      unawaited(ServiceMark.prepare(
        () => mounted && _directory && _serviceLevel < 2,
        pixels: Platform.isAndroid
            ? (MediaQuery.devicePixelRatioOf(context) * 24).ceil()
            : 0,
        logos: _presetLogos,
        configured: _snapshot!.services.take(12).map((s) => s.configuration.baseUrl),
      ));
    }
    final child = _buildMobileDirectory(context);
    _directories[_serviceLevel] = (inputs: inputs, child: child);
    return child;
  }

  Widget _buildMobileDirectory(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    Widget row(
      String key,
      IconData icon,
      String title,
      VoidCallback tap, {
      Widget? mark,
      bool add = false,
    }) => InkWell(
      key: ValueKey(key),
      onTap: tap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 16),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child:
                  mark ??
                  Icon(
                    icon,
                    size: 22,
                    color: add ? colors.accent : colors.text,
                  ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: add ? colors.accent : colors.text,
                  fontSize: 17,
                  height: 1.3,
                ),
              ),
            ),
            if (!add)
              Icon(CupertinoIcons.chevron_right, size: 16, color: colors.muted),
          ],
        ),
      ),
    );
    const padding = EdgeInsets.fromLTRB(
      16,
      MobileSheetViewport.inset - 12,
      16,
      32,
    );
    final error = _error == null
        ? null
        : Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          );
    if (_serviceLevel == 0) {
      return ListView(
        padding: padding,
        addRepaintBoundaries: false,
        children: [
          const SizedBox(height: 22),
          _group(context, [
            row('ai-service-directory', CupertinoIcons.cube, '模型服务', () {
              setState(() => _serviceLevel = 1);
            }),
            row(
              'ai-settings-nav-webSearch',
              CupertinoIcons.globe,
              AiChatSettingsSection.webSearch.label,
              () => _select(AiChatSettingsSection.webSearch),
            ),
          ], indent: 55),
          _heading(context, '对话偏好'),
          _group(context, [
            for (final section in _preferenceSections)
              row(
                'ai-settings-nav-${section.name}',
                switch (section) {
                  AiChatSettingsSection.permissions =>
                    CupertinoIcons.lock_shield,
                  AiChatSettingsSection.instructions =>
                    CupertinoIcons.text_quote,
                  _ => CupertinoIcons.slider_horizontal_3,
                },
                section.label,
                () => _select(section),
              ),
          ], indent: 55),
          ?error,
        ],
      );
    }

    // The directory can still scroll while another page is sliding over it.
    final presets = _serviceLevel == 2;
    final services = presets
        ? const <AiProviderService>[]
        : _snapshot!.services;
    final count = presets ? ServicePreset.values.length : services.length + 1;
    Widget item(int index) {
      if (presets) {
        final p = ServicePreset.values[index];
        return row(
          p.icon,
          CupertinoIcons.cube,
          p.name,
          () => _chooseService('', p),
          mark: ServiceMark.preset(p, raster: _presetLogos[p.icon]),
        );
      }
      if (index == services.length) {
        return row(
          'ai-add-service',
          CupertinoIcons.add_circled,
          '添加服务',
          () => setState(() => _serviceLevel = 2),
          add: true,
        );
      }
      final service = services[index];
      final preset = ServicePreset.lookup(service.configuration.baseUrl);
      return row(
        'ai-edit-service-${service.id}',
        CupertinoIcons.cube,
        service.name,
        () => _chooseService(service.id),
        mark: preset == null
            ? ServiceMark(service.name, service.configuration.baseUrl)
            : ServiceMark.preset(preset, raster: _presetLogos[preset.icon]),
      );
    }

    if (!presets && count <= 4) {
      return ListView(
        padding: padding,
        addRepaintBoundaries: false,
        children: [
          const SizedBox(height: 22),
          _group(context, List.generate(count, item), indent: 55),
          ?error,
        ],
      );
    }

    // Share ink and clipping within short runs, keeping long lists lazy.
    const batchSize = 4;
    const radius = Radius.circular(20);
    final divider = Divider(
      height: .5,
      thickness: .5,
      indent: 55,
      color: colors.text.withValues(alpha: .1),
    );
    return CustomScrollView(
      scrollCacheExtent: _editorCacheExtent(context),
      slivers: [
        SliverPadding(
          padding: padding,
          sliver: SliverMainAxisGroup(
            slivers: [
              if (presets)
                SliverList.list(
                  addRepaintBoundaries: false,
                  children: [
                    _heading(context, '自定义'),
                    _group(context, [
                      row(
                        'ai-custom-service',
                        CupertinoIcons.slider_horizontal_3,
                        '自定义服务',
                        () => _chooseService(''),
                      ),
                    ]),
                    _heading(context, '模型提供商'),
                  ],
                )
              else
                const SliverToBoxAdapter(child: SizedBox(height: 22)),
              DecoratedSliver(
                decoration: BoxDecoration(
                  color: colors.dark ? const Color(0xff29292b) : Colors.white,
                  borderRadius: const BorderRadius.all(radius),
                ),
                sliver: SliverList.builder(
                  itemCount: (count + batchSize - 1) ~/ batchSize,
                  addSemanticIndexes: false,
                  itemBuilder: (context, index) {
                    final start = index * batchSize;
                    final end = (start + batchSize).clamp(0, count);
                    final first = start == 0;
                    final last = end == count;
                    return Material(
                      type: MaterialType.transparency,
                      borderRadius: BorderRadius.vertical(
                        top: first ? radius : Radius.zero,
                        bottom: last ? radius : Radius.zero,
                      ),
                      clipBehavior: first || last ? Clip.antiAlias : Clip.none,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = start; i < end; i++) ...[
                            if (i != 0) divider,
                            IndexedSemantics(index: i, child: item(i)),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
              if (error != null) SliverToBoxAdapter(child: error),
            ],
          ),
        ),
      ],
    );
  }

  Widget _page(BuildContext context) => AiChatInlinePage(
    key: const ValueKey('ai-settings-inline'),
    title: _editingService && _section == AiChatSettingsSection.configuration
        ? (_serviceId.isEmpty ? '添加服务' : _serviceName.text)
        : _serviceLevel == 2
        ? '选择服务'
        : _serviceLevel == 1
        ? '模型服务'
        : _searchDetailOpen ? _webSearch!.pageTitle : 'AI设置',
    close: !_searchDetailOpen && (!_editingService || _directContext),
    settingsHeader: true,
    onBack: _editingService || _searchDetailOpen ? _up : () => widget.onBack?.call(),
    actions:
        _section == AiChatSettingsSection.instructions ||
            _section == AiChatSettingsSection.skills ||
            (_section == AiChatSettingsSection.configuration &&
                !_editingService &&
                _snapshot?.supportsServices == true)
        ? const []
        : [
            AiChatAction(
              label: '取消',
              onPressed: () {
                if (_editingService && _snapshot?.supportsServices == true) {
                  _cancelServiceEdit();
                } else {
                  if (_section == AiChatSettingsSection.webSearch &&
                      _webSearch?.value != null) {
                    setState(_webSearch!.discard);
                  }
                  widget.onBack?.call();
                }
              },
            ),
            AiChatAction(
              label: _saving ? '正在保存' : '保存',
              emphasized: true,
              onPressed: _committing || _snapshot == null ? null : _save,
            ),
          ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_editingService)
          EcjtuNavigationBar(
            items: [
              for (final section in _visibleSections(context)) section.label,
            ],
            itemKeys: [
              for (final section in _visibleSections(context))
                ValueKey('ai-settings-nav-${section.name}'),
            ],
            selectedIndex: _visibleSections(context).indexOf(_section),
            onChanged: (index) => _select(_visibleSections(context)[index]),
            animateSelection: false,
          ),
        Expanded(child: _sectionContent(context)),
      ],
    ),
  );

  Widget _sectionContent(BuildContext context) =>
      _section == AiChatSettingsSection.instructions
      ? AiAgentInstructionsDialog(
          port: _port,
          embedded: true,
          onBack: widget.onBack,
          pendingRead: _instructionRead,
          draftController: _agentDraft,
          draftLoaded: _agentDraftLoaded,
          onDraftLoaded: () => _agentDraftLoaded = true,
        )
      : _section == AiChatSettingsSection.skills
      ? const AiAgentResourceSettings()
      : _content(context);

  List<AiChatSettingsSection> _visibleSections(BuildContext context) =>
      switch (Theme.of(context).platform) {
        TargetPlatform.android || TargetPlatform.iOS => _mobileSections,
        _ => _sections,
      };

  ({ThemeData parent, ThemeData data})? _sheetTheme;

  ThemeData _sheetFormTheme(ThemeData theme) {
    final cached = _sheetTheme;
    if (cached != null && identical(cached.parent, theme)) return cached.data;
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide.none,
    );
    final data = theme.copyWith(
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: theme.colorScheme.onSurface.withValues(alpha: .055),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(
            color: theme.colorScheme.onSurface.withValues(alpha: .25),
          ),
        ),
      ),
    );
    _sheetTheme = (parent: theme, data: data);
    return data;
  }

  Widget _content(BuildContext context) {
    final nested = CupertinoSheetRoute.hasParentSheet(context);
    if (_loading) {
      return const Center(
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_snapshot == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error ?? '设置暂时无法读取'),
            const SizedBox(height: 10),
            AiChatAction(label: '重试', onPressed: _load),
          ],
        ),
      );
    }
    if (_section == AiChatSettingsSection.webSearch) {
      final page = _webSearchPage(context, nested: nested);
      return nested
          ? Theme(data: _sheetFormTheme(Theme.of(context)), child: page)
          : page;
    }
    if (_section == AiChatSettingsSection.configuration &&
        !_editingService &&
        _snapshot!.supportsServices) {
      return _serviceDirectory(context);
    }
    final sheetModels =
        nested &&
        (_section == AiChatSettingsSection.configuration ||
            _section == AiChatSettingsSection.model);
    late final workspace = _modelWorkspace(context);
    final theme = Theme.of(context);
    const testsKey = ValueKey('ai-connection-tests');
    const deleteKey = ValueKey('ai-delete-service-row');
    final showDelete = _snapshot!.supportsServices && _serviceId.isNotEmpty;
    Widget tests(BuildContext context) => _group(context, [
      _testConnectionPanel(),
    ], key: testsKey);
    Widget deleteRow(BuildContext _) => Padding(
      key: deleteKey,
      padding: const EdgeInsets.only(top: 20, bottom: 12),
      child: _serviceAction(
        'ai-delete-service',
        CupertinoIcons.trash,
        '删除服务',
        _committing ? null : _deleteService,
        destructive: true,
      ),
    );

    Widget wrap(Widget body) {
      // Sheet preferences save each toggle directly. Only the Windows
      // browser controls in that section need the field decoration theme.
      if (nested &&
          _section == AiChatSettingsSection.permissions &&
          _snapshot!.supportsServices) {
        return Platform.isWindows
            ? Theme(data: _sheetFormTheme(theme), child: body)
            : body;
      }
      return Theme(
        data: nested ? _sheetFormTheme(theme) : theme,
        child: Form(key: _form, child: body),
      );
    }

    return wrap(
      _settingsScroll(
        nested: nested,
        beforeModels: sheetModels
            ? [
                _heading(context, '连接'),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                _mobileConnection(context),
                _heading(context, '模型'),
                ...workspace.catalog,
              ]
            : const [],
        buildModel: sheetModels ? workspace.buildModel : null,
        footer: sheetModels
            ? [
                (key: null, build: (context) => _heading(context, '对话')),
                ..._dialogueRows(context),
                (key: null, build: (context) => _heading(context, '连接测试')),
                (key: testsKey, build: tests),
                if (showDelete) (key: deleteKey, build: deleteRow),
              ]
            : const [],
        children: [
          ...switch (_section) {
            AiChatSettingsSection.configuration ||
            AiChatSettingsSection.model => [
              if (!nested) ...[
                EcjtuCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (title, control) in _serviceFields(_hasDraftKey))
                        _modelField(title, control),
                      _testConnectionPanel(),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ...workspace.catalog,
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text('对话', style: theme.textTheme.titleSmall),
                ),
                _row(
                  '生成方式',
                  StatefulBuilder(
                    builder: (_, update) => EcjtuSelectBox<bool>(
                      value: _streaming,
                      items: const [true, false],
                      labelBuilder: (value) => value ? '流式' : '非流式',
                      enabled: !_saving,
                      onChanged: (value) => update(() => _streaming = value),
                    ),
                  ),
                ),
                _compressionSwitch(),
                _compressionThreshold(),
                if (showDelete) deleteRow(context),
              ],
            ],
            _ =>
              nested
                  ? [
                      _heading(context, '通用'),
                      _group(context, _generalSettings()),
                      _heading(context, '隐私'),
                      _group(context, _privacySettings()),
                    ]
                  : [
                      EcjtuCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            ..._generalSettings(),
                            ..._privacySettings(),
                          ],
                        ),
                      ),
                    ],
          },
          if (_error != null && !(nested && _editingService))
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }

  ScrollCacheExtent _editorCacheExtent(BuildContext context) {
    final prefetch =
        MediaQuery.accessibleNavigationOf(context) ||
        MediaQuery.navigationModeOf(context) == NavigationMode.directional ||
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return prefetch
        ? const ScrollCacheExtent.pixels(72)
        : const ScrollCacheExtent.pixels(0);
  }

  Widget _settingsScroll({
    required bool nested,
    required List<Widget> beforeModels,
    required _ModelBuilder? buildModel,
    required List<_FormRow> footer,
    required List<Widget> children,
    Key? pageKey,
  }) {
    final padding = nested
        ? const EdgeInsets.fromLTRB(16, MobileSheetViewport.inset - 12, 16, 16)
        : const EdgeInsets.fromLTRB(12, 8, 12, 16);
    final choices = _choices;
    final models = buildModel == null ? const <String>[] : choices.configured;
    const gapHeight = 10.0;
    const modelGap = SizedBox(height: gapHeight);
    final directEntry =
        buildModel != null &&
        _serviceLevel == 0 &&
        (_editorEntry == AiChatSettingsSection.model ||
            _editorEntry == AiChatSettingsSection.context);
    if (buildModel != null &&
        _editingService &&
        (_serviceLevel > 0 || directEntry)) {
      assert(children.isEmpty);
      final expanded = _expandedModel;
      final addedIndex = choices.indices[_addedModel];
      // Keep the original order through the scroll target without mounting
      // the remaining cards for direct model and context entry.
      final contextEntry =
          directEntry && _editorEntry == AiChatSettingsSection.context;
      final anchor = contextEntry && addedIndex == null
          ? choices.indices[_snapshot!.configuration.model]
          : null;
      final prefix = directEntry && anchor != null ? anchor + 1 : 0;
      final promoted = addedIndex;
      final split = expanded == _addedModel ? addedIndex : null;
      final leading = [
        if (directEntry)
          Column(
            key: const ValueKey('ai-model-entry'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...beforeModels,
              if (models.isNotEmpty) modelGap,
              for (var i = 0; i < prefix; i++)
                buildModel(models[i]),
            ],
          )
        else
          ...beforeModels,
        if (promoted != null)
          Padding(
            key: _ModelCardKey(models[promoted]),
            padding: EdgeInsets.only(top: directEntry ? 0 : gapHeight),
            child: KeyedSubtree(
              key: _addedModelAnchor,
              child: buildModel(models[promoted], split: split != null),
            ),
          )
        else if (!directEntry && models.isNotEmpty)
          modelGap,
        if (split != null) _modelOptionRow(models[split]),
      ];
      final firstModel = leading.length;
      final afterModels =
          firstModel + models.length - prefix - (promoted == null ? 0 : 1);
      final fits = MediaQuery.sizeOf(context).width <= 900 + padding.horizontal;
      int? indexFor(Key key) {
        if (key is _ModelCardKey) {
          final index = choices.indices[key.value];
          if (index == null || index < prefix) {
            return null;
          }
          if (index == promoted) return directEntry ? 1 : beforeModels.length;
          final skip = promoted != null && index > promoted ? 1 : 0;
          return firstModel + index - prefix - skip;
        }
        final before = leading.indexWhere((child) => child.key == key);
        if (before >= 0) return before;
        final after = footer.indexWhere((row) => row.key == key);
        return after < 0 ? null : afterModels + after;
      }

      return ListView.builder(
        controller: _scroll,
        padding: padding,
        scrollCacheExtent: _editorCacheExtent(context),
        addAutomaticKeepAlives: false,
        // KeepAlive must write parent data directly to the sliver child.
        addRepaintBoundaries: false,
        addSemanticIndexes: false,
        itemCount: afterModels + footer.length,
        findChildIndexCallback: indexFor,
        itemBuilder: (context, index) {
          final i = index - firstModel + prefix;
          final row = promoted != null && i >= promoted ? i + 1 : i;
          final child = index < firstModel
              ? leading[index]
              : index < afterModels
              ? buildModel(models[row], itemContext: context)
              : footer[index - afterModels].build(context);
          return KeepAlive(
            key: child.key,
            keepAlive: switch (child.key) {
              _ModelCardKey(:final value) => value == expanded || value == _addedModel,
              _ => child.key != null,
            },
            child: fits
                ? child
                : Align(
                    alignment: Alignment.topCenter,
                    child: SizedBox(width: 900, child: child),
                  ),
          );
        },
      );
    }
    return SingleChildScrollView(
      key: pageKey,
      controller: _scroll,
      padding: padding,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: buildModel == null
                ? children
                : [
                    ...beforeModels,
                    if (models.isNotEmpty) modelGap,
                    for (final model in models) buildModel(model),
                    for (final row in footer) row.build(context),
                    ...children,
                  ],
          ),
        ),
      ),
    );
  }

  Widget _serviceDirectory(BuildContext context) {
    final services = _snapshot!.services;
    final error = _error;
    final theme = Theme.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '服务与模型',
                style: theme.textTheme.titleSmall,
              ),
            ),
            AiChatAction(
              key: const ValueKey('ai-add-service'),
              label: '添加服务',
              onPressed: _committing ? null : () => _chooseService(''),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (services.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('添加服务以开始对话'),
          ),
      ],
    );
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 1 + services.length + (error == null ? 0 : 1),
      itemBuilder: (context, index) => Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 900,
          child: index == 0
              ? heading
              : index <= services.length
              ? _serviceCard(services[index - 1], theme)
              : Text(error!, style: TextStyle(color: theme.colorScheme.error)),
        ),
      ),
    );
  }

  Widget _serviceCard(AiProviderService service, ThemeData theme) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: EcjtuCard(
      key: ValueKey('ai-service-card-${service.id}'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  service.name,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              AiChatAction(
                key: ValueKey('ai-edit-service-${service.id}'),
                label: '编辑',
                onPressed: _committing
                    ? null
                    : () => _chooseService(service.id),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            service.configuration.baseUrl,
            style: theme.textTheme.bodySmall,
            maxLines: 2,
          ),
          const SizedBox(height: 4),
          Text(
            service.configuration.protocol.label,
            style: theme.textTheme.bodySmall,
          ),
          ValueListenableBuilder<List<String>>(
            valueListenable: _modelsForCard(service),
            builder: (context, models, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (models.any((model) => model.isNotEmpty))
                  const SizedBox(height: 8),
                for (final model in models)
                  if (model.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(model),
                    ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _sheetRow(String title, Widget control, String? detail) {
    final colors = EcjtuGlass.of(context);
    final row = Row(
      children: [
        Expanded(
          child: Text(title, style: TextStyle(fontSize: 16, color: colors.text)),
        ),
        const SizedBox(width: 12),
        if (control is TextFormField)
          SizedBox(width: 96, child: control)
        else
          control,
      ],
    );
    if (detail == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        const SizedBox(height: 4),
        Text(
          detail,
          style: TextStyle(fontSize: 14, height: 1.35, color: colors.muted),
        ),
      ],
    );
  }

  Widget _row(
    String title,
    Widget control, {
    String? detail,
    double minWidth = 200,
    bool showBottomBorder = true,
  }) => CupertinoSheetRoute.hasParentSheet(context)
      ? Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: _sheetRow(title, control, detail),
        )
      : SettingsRow(
          title: title,
          detail: detail,
          nested: true,
          showBottomBorder: showBottomBorder,
          trailingMinWidth: minWidth,
          trailing: control,
        );

  Widget _switchControl(
    String key,
    bool Function() read,
    ValueChanged<bool> write, {
    Listenable? changes,
    bool allowDuringTest = false,
  }) {
    Widget control([StateSetter? update]) => EcjtuSwitch(
      key: ValueKey(key),
      value: read(),
      onChanged: _saving ||
              (!allowDuringTest && (_loadingModelProfile || _testingConversation))
          ? null
          : (value) {
              if (_saving) return;
              if (update == null) {
                write(value);
              } else {
                update(() => write(value));
              }
            },
    );
    return changes == null
        ? StatefulBuilder(builder: (_, update) => control(update))
        : ListenableBuilder(listenable: changes, builder: (_, _) => control());
  }

  Widget _switch(
    String title,
    String key,
    bool Function() read,
    ValueChanged<bool> write, {
    String? detail,
    bool showBottomBorder = true,
    bool allowDuringTest = false,
    Listenable? changes,
  }) {
    final sheet = CupertinoSheetRoute.hasParentSheet(context);
    final persist = sheet && _section == AiChatSettingsSection.permissions;
    final control = _switchControl(
      key,
      read,
      (value) {
        write(value);
        if (persist) unawaited(_savePreferences());
      },
      changes: persist ? _savingPreferences : changes,
      allowDuringTest: allowDuringTest,
    );
    return _row(
      title,
      sheet ? RepaintBoundary(child: control) : control,
      detail: detail,
      minWidth: 44,
      showBottomBorder: showBottomBorder,
    );
  }

  Widget _modelField(String title, Widget control) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: CupertinoSheetRoute.hasParentSheet(context)
              ? Theme.of(context).textTheme.bodyMedium
              : Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: 6),
        control,
      ],
    ),
  );

  Widget _testConnectionPanel() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
    child: _connectionControls(),
  );

  Widget _serviceAction(
    String key,
    IconData icon,
    String title,
    VoidCallback? tap, {
    bool destructive = false,
  }) {
    final colors = EcjtuGlass.of(context);
    final ink = destructive ? Theme.of(context).colorScheme.error : colors.text;
    return CupertinoButton(
      key: ValueKey(key),
      color: ink.withValues(alpha: destructive ? .10 : .075),
      disabledColor: ink.withValues(alpha: .045),
      borderRadius: BorderRadius.circular(15),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      onPressed: tap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 19, color: ink),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ink,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _conversationButton() {
    final current = _model.text.trim();
    final configured = _configuredModels;
    final models = current.isEmpty || configured.firstOrNull == current
        ? configured
        : [current, ...configured.where((name) => name != current)];
    final ink = EcjtuGlass.of(context).text;
    final extent =
        MediaQuery.textScalerOf(context).scale(16).clamp(16.0, 64.0) + 32;
    Widget trigger(VoidCallback toggle) => _serviceAction(
        'ai-test-conversation',
        CupertinoIcons.chat_bubble,
        _testingConversation ? '正在对话测试' : '对话测试',
        _working || _loadingModelProfile
            ? null
            : () {
                if (models.isEmpty) {
                  setState(() => _connectionError = '请先添加模型');
                  _revealModel();
                  return;
                }
                toggle();
              },
      );
    if (IosPlatform.usesSystemGlass) {
      if (models.isEmpty) return trigger(() {});
      return IosListPopover(
        key: const ValueKey('ai-test-model'),
        label: '对话测试',
        items: models,
        search: models.length > 8 ? '搜索模型' : null,
        enabled: !_working && !_loadingModelProfile,
        onSelected: (index) => _testConversation(models[index]),
        child: trigger(() {}),
      );
    }
    return ComposerPopover(
      key: models.isEmpty ? null : const ValueKey('ai-test-model'),
      sourceHasBackground: true,
      width: 284,
      height: 16 + models.length.clamp(1, 5) * extent,
      trigger: (_, toggle) => trigger(toggle),
      content: (_, close) => ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemExtent: extent,
        itemCount: models.length,
        itemBuilder: (_, i) => liquid.GlassMenuItem(
          key: ValueKey('ai-probe-model-${models[i]}'),
          title: models[i],
          titleStyle: TextStyle(fontSize: 15, color: ink),
          height: extent,
          enablePressScale: false,
          onTap: () {
            close();
            _testConversation(models[i]);
          },
        ),
      ),
    );
  }

  Widget _testReport(String model, Map<AiConversationProbe, String> results) {
    final caps = _testedProfile?.modelCapabilities;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          Text(model, maxLines: 2, overflow: TextOverflow.ellipsis),
          for (final entry in results.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${switch (entry.key) {
                        AiConversationProbe.text => "文字",
                        AiConversationProbe.image => "图片",
                        AiConversationProbe.tool => "工具调用",
                      }}  ${entry.value}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!_testingConversation &&
                      caps != null &&
                      entry.key != AiConversationProbe.text)
                    _switchControl(
                      'ai-test-${entry.key.name}',
                      () {
                        final current = _testedProfile?.modelCapabilities ?? caps;
                        return entry.key == AiConversationProbe.image
                            ? current.visionEnabled
                            : current.toolsEnabled;
                      },
                      (value) => _setTestCapability(entry.key, value),
                      changes: _testedKey == _displayedProfileKey
                          ? _capabilities
                          : null,
                      allowDuringTest: true,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _connectionControls() => LayoutBuilder(
    builder: (context, bounds) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Builder(
            builder: (context) {
              final connect = _serviceAction(
                'ai-test-connection',
                CupertinoIcons.link,
                _testingConnection ? '正在测试连接' : '测试连接',
                _working ? null : _testConnection,
              );
              final chat = _conversationButton();
              if (bounds.maxWidth < 250 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.3)
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [connect, const SizedBox(height: 8), chat],
                );
              return Row(
                children: [
                  Expanded(child: connect),
                  const SizedBox(width: 10),
                  Expanded(child: chat),
                ],
              );
            },
          ),
          if (_testingConnection || _testingConversation)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  ),
                  const SizedBox(width: 8),
                  AiChatAction(
                    key: const ValueKey('ai-cancel-connection-test'),
                    label: '取消测试',
                    onPressed: () {
                      _testCancellation?.cancel();
                      _conversationCancellation?.cancel();
                    },
                  ),
                ],
              ),
            ),
          if (_testModel case final model?)
            ValueListenableBuilder(
              valueListenable: _probeResults,
              builder: (_, results, _) => _testReport(model, results),
            ),
          if (_connectionStatus case final status?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(status, key: const ValueKey('ai-connection-status')),
            ),
          if (_connectionError case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error,
                key: const ValueKey('ai-connection-error'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
        ],
      );
    },
  );
  Widget _selectField<T extends Object>({
    required Key key,
    required T value,
    required List<T> items,
    required String Function(T) labelBuilder,
    required bool enabled,
    required ValueChanged<T> onChanged,
    bool alignEnd = false,
  }) {
    if (!CupertinoSheetRoute.hasParentSheet(context))
      return EcjtuSelectBox<T>(
        key: key,
        value: value,
        items: items,
        labelBuilder: labelBuilder,
        enabled: enabled,
        onChanged: onChanged,
      );
    final colors = EcjtuGlass.of(context);
    final extent =
        MediaQuery.textScalerOf(context).scale(16).clamp(16.0, 64.0) + 32;
    Widget trigger(VoidCallback toggle) => CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: enabled && items.isNotEmpty ? toggle : null,
        child: Row(
          children: [
            Expanded(
              child: Text(
                labelBuilder(value),
                textAlign: alignEnd ? TextAlign.end : TextAlign.start,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  color: colors.text,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              CupertinoIcons.chevron_up_chevron_down,
              size: 16,
              color: colors.muted,
            ),
          ],
        ),
      );
    if (IosPlatform.usesSystemGlass) {
      return IosMenuTrigger(
        key: key,
        label: labelBuilder(value),
        items: items.map(labelBuilder).toList(),
        selected: items.indexOf(value),
        onSelected: enabled ? (index) {
          if (items[index] != value) onChanged(items[index]);
        } : null,
        child: trigger(() {}),
      );
    }
    return ComposerPopover(
      key: key,
      width: 284,
      height: 16 + items.length.clamp(1, 5) * extent,
      downward: true,
      trigger: (_, toggle) => trigger(toggle),
      content: (_, close) => ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemExtent: extent,
        itemCount: items.length,
        itemBuilder: (_, index) {
          final item = items[index];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: liquid.GlassMenuItem(
              title: labelBuilder(item),
              titleStyle: TextStyle(fontSize: 15, color: colors.text),
              height: extent,
              semanticsChecked: value == item,
              isSelected: value == item,
              enablePressScale: false,
              trailing: item == value
                  ? Icon(
                      CupertinoIcons.check_mark,
                      size: 18,
                      color: MobileChromeButton.ink(context),
                    )
                  : const SizedBox.square(dimension: 18),
              onTap: () {
                close();
                if (value != item) onChanged(item);
              },
            ),
          );
        },
      ),
    );
  }

  void _chooseProtocol(AiProviderProtocol protocol) {
    if (_protocol == protocol) return;
    final address = ServicePreset.addressFor(_baseUrl.text, protocol);
    _modelCancellation?.cancel();
    _clearProbes();
    setState(() {
      _choices = _ModelChoices(_configuredModels, const []);
      _candidateDrafts.remove(_registryService);
      _modelSearch.value = '';
      _fetchError = null;
      _protocol = protocol;
      if (address != _baseUrl.text) _baseUrl.text = address;
      _connectionStatus = null;
      _connectionError = null;
    });
    _modelChanged();
  }

  // Catalog and profile reads can complete separately during the push. The
  // connection controllers already deliver text edits to the mounted fields.
  ({Record inputs, Widget child})? _connectionFields;
  ({Record inputs, List<Widget> rows})? _modelCatalog;
  ThemeData? _connectionTheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _connectionFields = null;
    _connectionTheme = null;
  }

  Widget _mobileConnection(BuildContext context) {
    final hasDraftKey = _hasDraftKey;
    final inputs = (
      _snapshot,
      _serviceId,
      _protocol,
      hasDraftKey,
      _clearKey,
      (hasDraftKey || _clearKey) && _working,
      _saving,
    );
    final fields = _connectionFields;
    if (fields != null && fields.inputs == inputs) return fields.child;
    final child = _buildMobileConnection(context, hasDraftKey);
    _connectionFields = (inputs: inputs, child: child);
    return child;
  }

  Widget _buildMobileConnection(BuildContext context, bool hasDraftKey) {
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 3);
    final fields = _serviceFields(hasDraftKey);
    final style = TextStyle(fontSize: 16, color: EcjtuGlass.of(context).text);
    final fieldTheme = _connectionTheme ??= Theme.of(this.context).copyWith(
      inputDecorationTheme: const InputDecorationThemeData(
        filled: false,
        border: InputBorder.none,
        contentPadding: EdgeInsets.symmetric(vertical: 12),
        hintMaxLines: 1,
        errorMaxLines: 3,
      ),
    );
    return LayoutBuilder(
      key: const ValueKey('ai-connection-fields'),
      builder: (context, bounds) {
        final stacked =
            bounds.maxWidth - padding.horizontal < 280 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.15;
        return _group(context, [
          for (final (title, control) in fields)
            Padding(
              padding: padding,
              child: stacked
                  ? Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: style),
                          control,
                        ],
                      ),
                    )
                  : Row(
                      children: [
                        SizedBox(width: 88, child: Text(title, style: style)),
                        Expanded(child: control),
                      ],
                    ),
            ),
        ], rowTheme: fieldTheme);
      },
    );
  }

  List<(String, Widget)> _serviceFields(bool hasDraftKey) {
    final mobile = CupertinoSheetRoute.hasParentSheet(context);
    return [
      if (_snapshot!.supportsServices) ...[
        (
          '服务名称',
          TextFormField(
            key: const ValueKey('ai-service-name'),
            controller: _serviceName,
            decoration: InputDecoration(
              hintText: '必填',
              suffixIcon: _serviceId.isNotEmpty
                  ? null
                  : ValueListenableBuilder(
                      valueListenable: _serviceName,
                      builder: (context, value, _) =>
                          value.text.trim().isNotEmpty
                          ? const SizedBox.shrink()
                          : IconButton(
                              tooltip: '使用建议名称 $_suggestion',
                              icon: const Icon(
                                CupertinoIcons.wand_stars,
                                size: 20,
                              ),
                              onPressed: _saving
                                  ? null
                                  : () => _serviceName.text = _suggestion,
                            ),
                    ),
            ),

            enabled: !_saving,
            validator: (value) =>
                value == null || value.trim().isEmpty || value.length > 80
                ? '请输入服务名称'
                : null,

            contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          ),
        ),
      ],
      (
        '接口协议',
        _selectField<AiProviderProtocol>(
          key: const ValueKey('ai-service-protocol'),
          value: _protocol,
          items: AiProviderProtocol.values,
          labelBuilder: (v) => v.label,
          enabled: !_saving,
          onChanged: _chooseProtocol,
        ),
      ),
      (
        mobile ? '接口地址' : 'API 基础地址',
        TextFormField(
          key: const ValueKey('ai-base-url'),
          controller: _baseUrl,
          enabled: !_saving,
          onChanged: (_) => _modelChanged(debounce: true),
          autocorrect: false,
          decoration: InputDecoration(
            hintText: mobile
                ? 'https://api.example.com/v1'
                : 'https://api.example.com/v1${_protocol.path}',
          ),
          validator: (value) {
            try {
              AiProviderConfig(
                protocol: _protocol,
                baseUrl: value ?? '',
              ).endpoint;
              return null;
            } on AiProviderException catch (error) {
              return error.message;
            }
          },

          contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
        ),
      ),
      (
        'API 密钥',
        Row(
          children: [
            Expanded(
              child: TextFormField(
                key: const ValueKey('ai-api-key'),
                controller: _key,
                enabled: !_saving && !_clearKey,
                onChanged: (_) {
                  if (_testModel != null) setState(_clearProbes);
                  _changed();
                },
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  hintText: hasDraftKey && !_clearKey
                      ? '已保存 · 留空保留'
                      : '输入 API 密钥',
                ),

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ),
            if (hasDraftKey || _clearKey) ...[
              const SizedBox(width: 8),
              AiChatAction(
                label: _clearKey ? '保留密钥' : '清除密钥',
                onPressed: _working
                    ? null
                    : () => setState(() {
                        _clearProbes();
                        _clearKey = !_clearKey;
                        _key.clear();
                        _connectionStatus = null;
                      }),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  void _chooseModel(String model, {bool expand = true, bool add = false}) {
    setState(() {
      if (add) {
        _addedModel = model;
        if (!_choices.indices.containsKey(model)) {
          _choices = _ModelChoices([..._configuredModels, model], _models);
        }
      }
      if (_testingConversation) _clearProbes();
      if (_addedModel != model) _addedModel = null;
      if (_model.text != model) _model.text = model;
      _expandedModel = expand ? model : null;
    });
    _modelChanged();
    if (expand &&
        _addedModel == model &&
        CupertinoSheetRoute.hasParentSheet(context)) {
      _revealModel(contextSection: true);
    }
  }

  void _submitCustomModel() {
    if (!_saving) _addConfiguredModel(_customModel.text, manual: true);
  }

  void _addConfiguredModel(String input, {bool manual = false}) {
    final model = input.trim();
    if (model.isEmpty) return;
    _chooseModel(model, add: true, expand: false);
    final sheet = CupertinoSheetRoute.hasParentSheet(context);
    if (manual || sheet) _unfocus();
    if (manual) _customModel.clear();
    _revealModel(added: true);
  }

  void _removeConfiguredModel(String model) {
    if (_testModel == model) _clearProbes();
    if (_addedModel == model) _addedModel = null;
    final configured = List.of(_configuredModels)..remove(model);
    _choices = _ModelChoices(configured, _models);
  }

  ({List<Widget> catalog, _ModelBuilder buildModel}) _modelWorkspace(
    BuildContext context,
  ) {
    final mobile = CupertinoSheetRoute.hasParentSheet(context);
    final choices = _choices;
    final showSearch = choices.hasCandidates || _modelSearch.value.isNotEmpty;
    void search(String value) {
      _modelSearch.value = value;
      if (value.isEmpty && !choices.hasCandidates) setState(() {});
    }

    late final catalog = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '模型列表',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            AiChatAction(
              key: const ValueKey('ai-fetch-models'),
              label: _fetchingModels ? '取消获取' : '获取模型列表',
              onPressed: _fetchingModels
                  ? () => _modelCancellation?.cancel()
                  : _working
                  ? null
                  : _refreshModels,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (showSearch)
          MobileGlassSearch.supported(context)
              ? MobileGlassSearch(
                  key: const ValueKey('ai-model-search'),
                  placeholder: '搜索模型',
                  onChanged: search,
                )
              : EcjtuTextField(
                  key: const ValueKey('ai-model-search'),
                  decoration: const InputDecoration(hintText: '搜索模型'),
                  onChanged: search,

                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
        const SizedBox(height: 8),
        if (showSearch)
          ValueListenableBuilder<String>(
            valueListenable: _modelSearch,
            builder: (context, value, _) {
              final candidates = choices.matching(value.trim().toLowerCase());
              if (candidates.isEmpty) return const SizedBox.shrink();
              return SizedBox(
                height: (candidates.length * 40.0).clamp(40, 240),
                child: ListView.builder(
                  primary: false,
                  itemCount: candidates.length,
                  itemBuilder: (context, index) {
                    final model = candidates[index];
                    final added = _choices.indices.containsKey(model);
                    return Row(
                      children: [
                        Expanded(child: Text(model, maxLines: 2)),
                        AiChatCompactAction(
                          outlined: true,
                          key: ValueKey('ai-add-model-$model'),
                          tooltip: added ? '已添加' : '添加模型',
                          showTooltip: false,
                          label: added ? '已添加' : '添加',
                          onPressed: added || _saving
                              ? null
                              : () => _addConfiguredModel(model),
                        ),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        const SizedBox(height: 8),
        KeyedSubtree(
          key: _customModelAnchor,
          child: Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const ValueKey('ai-model'),
                  controller: _customModel,
                  enabled: !_saving,
                  autocorrect: false,
                  decoration: const InputDecoration(hintText: '模型名称'),

                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
              ),
              const SizedBox(width: 8),
              AiChatAction(
                key: const ValueKey('ai-add-custom-model'),
                label: '添加',
                onPressed: _saving
                    ? null
                    : () {
                        _addConfiguredModel(_customModel.text);
                        _customModel.clear();
                      },
              ),
            ],
          ),
        ),
      ],
    );
    Widget card(BuildContext context, String model, {bool split = false}) {
      final collapsed = !split && _expandedModel != model;
      final inputs = (mobile, _saving, mobile ? Theme.of(context) : null);
      if (collapsed) {
        final cached = choices.collapsedCards[model];
        if (cached != null && cached.inputs == inputs) return cached.child;
      }
      final key = ValueKey('ai-model-card-$model');
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: mobile ? const EdgeInsets.only(left: 16, right: 6)
                : const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                if (mobile) ...[
                  Expanded(
                    child: TextButton(
                      key: ValueKey('ai-model-advanced-$model'),
                      style: TextButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(44, 52),
                        foregroundColor: EcjtuGlass.of(context).text,
                      ),
                      onPressed: _saving
                          ? null
                          : () {
                              if (_expandedModel == model) {
                                setState(() => _expandedModel = null);
                              } else {
                                _chooseModel(model);
                              }
                            },
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              model,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                          ),
                          AnimatedRotation(
                            turns: _expandedModel == model ? .25 : 0,
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            child: Icon(CupertinoIcons.chevron_right, size: 16,
                              color: EcjtuGlass.of(context).muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey('ai-remove-model-$model'),
                    tooltip: '移除模型',
                    icon: Icon(
                      CupertinoIcons.minus_circle,
                      size: 21,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    onPressed: _saving
                        ? null
                        : () {
                            setState(() {
                              _removeConfiguredModel(model);
                              _fetchError = null;
                            });
                            if (_model.text == model)
                              _chooseModel(
                                _configuredModels.firstOrNull ?? '',
                                expand: false,
                              );
                          },
                  ),
                ] else ...[
                  Expanded(child: Text(model, maxLines: 2)),
                  AiChatCompactAction(
                    outlined: true,
                    key: ValueKey('ai-model-advanced-$model'),
                    tooltip: '模型设置',
                    showTooltip: false,
                    label: '设置',
                    trailingIcon: _expandedModel == model
                        ? Icons.expand_less
                        : Icons.expand_more,
                    onPressed: _saving
                        ? null
                        : () {
                            if (_expandedModel == model) {
                              setState(() => _expandedModel = null);
                            } else {
                              _chooseModel(model);
                            }
                          },
                  ),
                  const SizedBox(width: 6),
                  AiChatCompactAction(
                    outlined: true,
                    key: ValueKey('ai-remove-model-$model'),
                    tooltip: '移除模型',
                    showTooltip: false,
                    label: '移除',
                    onPressed: _saving
                        ? null
                        : () {
                            setState(() {
                              _removeConfiguredModel(model);
                            });
                            if (_model.text == model)
                              _chooseModel(
                                _configuredModels.firstOrNull ?? '',
                                expand: false,
                              );
                          },
                  ),
                ],
              ],
            ),
          ),
          if (_expandedModel == model) ...[
            if (mobile) Divider(height: .5, thickness: .5, indent: 16,
                color: EcjtuGlass.of(context).text.withValues(alpha: .1)),
            _contextField(),
            if (!split) ..._modelOptions(),
          ],
        ],
      );
      if (split) {
        return _modelPart(context, body, key: key, first: true);
      }
      final child = Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: mobile ? _group(context, [body], key: key)
            : EcjtuCard(key: key, padding: EdgeInsets.zero, child: body),
      );
      if (collapsed) {
        choices.collapsedCards[model] = (inputs: inputs, child: child);
      }
      return child;
    }

    Widget buildModel(
      String model, {
      bool split = false,
      BuildContext? itemContext,
    }) {
      final key = _ModelCardKey(model);
      // A sliver item already builds inside the form theme. Entry anchors
      // assembled above the form still need a descendant context.
      if (itemContext != null) {
        return RepaintBoundary(
          key: key,
          child: card(itemContext, model, split: split),
        );
      }
      return Builder(
        key: key,
        builder: (context) =>
            RepaintBoundary(child: card(context, model, split: split)),
      );
    }
    if (!mobile) {
      final configured = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('已添加模型', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final model in _configuredModels)
            if (model == _addedModel)
              KeyedSubtree(key: _addedModelAnchor, child: card(context, model))
            else
              card(context, model),
        ],
      );
      Widget panel(Widget child) =>
          Padding(padding: const EdgeInsets.all(12), child: child);
      return (
        catalog: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [panel(configured), panel(catalog)],
          ),
        ],
        buildModel: buildModel,
      );
    }
    final colors = EcjtuGlass.of(context);
    final errorColor = _fetchError == null
        ? null
        : Theme.of(context).colorScheme.error;
    // Direct entry needs the manual input anchor in the first layout.
    final separate = _editingService && _serviceLevel > 0;
    final inputs = (
      separate,
      choices.configured.isNotEmpty,
      showSearch ? choices : null,
      showSearch,
      _working,
      _saving,
      _fetchingModels,
      _fetchError,
      colors.dark,
      colors.text,
      colors.accent,
      errorColor,
    );
    final cached = _modelCatalog;
    if (cached != null && cached.inputs == inputs) {
      return (catalog: cached.rows, buildModel: buildModel);
    }
    void fetchModels() {
          if (_fetchingModels) {
            _modelCancellation?.cancel();
          } else {
            _refreshModels();
          }
        }
    final header = _group(context, [
      if (IosPlatform.usesSystemGlass)
        _serviceAction(
          'ai-fetch-models',
          _fetchingModels ? CupertinoIcons.xmark : CupertinoIcons.arrow_down_circle,
          _fetchingModels ? '取消获取' : '从服务获取模型',
          !_working || _fetchingModels ? fetchModels : null,
        )
      else
        liquid.GlassMenuItem(
        key: const ValueKey('ai-fetch-models'),
        height: 52,
        title: _fetchingModels ? '取消获取' : '从服务获取模型',
        titleStyle: TextStyle(
          fontSize: 16,
          height: 1,
          fontWeight: FontWeight.w500,
          color: colors.accent,
        ),
        icon: _fetchingModels
            ? const SheetActivityIndicator()
            : Icon(
                CupertinoIcons.arrow_down_circle,
                size: 20,
                color: colors.accent,
              ),
        enabled: !_working || _fetchingModels,
        enablePressScale: false,
        onTap: fetchModels,
      ),
      if (_fetchError != null)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(_fetchError!, style: TextStyle(color: errorColor)),
          ),
        ),
      if (!separate) ...[
        if (showSearch) _mobileCandidates(choices, search),
        _customModelRow(),
      ],
    ], key: const ValueKey('ai-model-catalog'), last: !separate);
    final mobileCatalog = [
      header,
      if (separate) ...[
        if (showSearch)
          Builder(
            key: const ValueKey('ai-model-candidates'),
            builder: (context) => _group(
              context,
              [_mobileCandidates(choices, search)],
              first: false,
              last: false,
            ),
          ),
        Builder(
          key: const ValueKey('ai-model-input'),
          builder: (context) => _group(
            context,
            [_customModelRow()],
            first: false,
          ),
        ),
      ],
    ];
    if (choices.configured.isNotEmpty) {
      mobileCatalog.add(_heading(context, '已添加模型'));
    }
    _modelCatalog = (inputs: inputs, rows: mobileCatalog);
    return (catalog: mobileCatalog, buildModel: buildModel);
  }

  ({bool saving, Widget child})? _modelInput;

  Widget _customModelRow() {
    final input = _modelInput;
    if (input != null && input.saving == _saving) return input.child;
    final child = Padding(
      key: _customModelAnchor,
      padding: const EdgeInsets.only(left: 16, right: 6),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('ai-model'),
              controller: _customModel,
              onSubmitted: (_) => _submitCustomModel(),
              enabled: !_saving,
              autocorrect: false,
              style: const TextStyle(fontSize: 16),
              decoration: const InputDecoration(
                hintText: '手动输入模型 ID',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
              contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
            ),
          ),
          ValueListenableBuilder(
            valueListenable: _customModel,
            builder: (context, value, _) => IconButton(
              key: const ValueKey('ai-add-custom-model'),
              tooltip: '添加模型',
              icon: const Icon(CupertinoIcons.add_circled, size: 21),
              color: EcjtuGlass.of(context).accent,
              onPressed: _saving || value.text.trim().isEmpty
                  ? null
                  : _submitCustomModel,
            ),
          ),
        ],
      ),
    );
    _modelInput = (saving: _saving, child: child);
    return child;
  }

  Widget _mobileCandidates(_ModelChoices choices, ValueChanged<String> search) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: MobileGlassSearch(
            key: const ValueKey('ai-model-search'),
            placeholder: '搜索模型',
            onChanged: search,
          )),
          ValueListenableBuilder<String>(
            valueListenable: _modelSearch,
            builder: (context, value, _) {
              final query = value.trim().toLowerCase();
              final candidates = choices.matching(query);
              if (candidates.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('未找到模型'),
                );
              }
              return SizedBox(
                height: (candidates.length * 48.0).clamp(48, 192),
                child: ListView.builder(
                  primary: false,
                  scrollCacheExtent: _editorCacheExtent(context),
                  itemCount: candidates.length,
                  itemBuilder: (context, i) {
                    final model = candidates[i];
                    return ListTile(
                      key: ValueKey('ai-add-model-$model'),
                      dense: true,
                      minTileHeight: 48,
                      contentPadding: const EdgeInsets.only(left: 16, right: 6),
                      title: Text(
                        model,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16),
                      ),
                      trailing: SizedBox.square(dimension: 48, child: Icon(
                        CupertinoIcons.add_circled, size: 21, color: EcjtuGlass.of(context).accent,
                      )),
                      onTap: _saving ? null : () => _addConfiguredModel(model),
                    );
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _modelPart(
    BuildContext context,
    Widget child, {
    Key? key,
    required bool first,
  }) {
    return Padding(
      key: key,
      padding: EdgeInsets.only(bottom: first ? 0 : 8),
      child: _group(context, [child], first: first, last: !first),
    );
  }

  // SliverList rebuilds vacated indices when keyed rows move. Wait for
  // layout so an offscreen replacement does not mount the controls.
  Widget _modelOptionRow(String model) => RepaintBoundary(
    key: ValueKey(('ai-model-options', model)),
    child: LayoutBuilder(
      builder: (context, _) => _modelPart(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _modelOptions(),
        ),
        first: false,
      ),
    ),
  );

  List<Widget> _modelOptions() => [
    _modelField(
      '默认思考强度',
      _selectField<AiReasoningEffort>(
        key: const ValueKey('ai-reasoning-effort'),
        value: _reasoningEffort,
        items: _supportedEfforts,
        labelBuilder: (value) => value.label,
        enabled: !_saving && !_loadingModelProfile,
        onChanged: (value) => setState(() => _reasoningEffort = value),
      ),
    ),
    _modelField(
      '支持的思考强度',
      _effortButtons(),
    ),
    _switch(
      '工具调用',
      'ai-model-tools',
      () => _capabilities.value.toolsEnabled,
      (value) => _capabilities.value =
          _capabilities.value.copyWith(toolsEnabled: value),
      changes: _capabilities,
    ),
    _modelSearchOptions(),
    _switch(
      '视觉输入',
      'ai-model-vision',
      () => _capabilities.value.visionEnabled,
      (value) => _capabilities.value =
          _capabilities.value.copyWith(visionEnabled: value),
      changes: _capabilities,
      showBottomBorder: false,
    ),
  ];

  ({bool enabled, List<AiReasoningEffort> efforts, Widget child})? _effortInput;

  Widget _effortButtons() {
    final enabled = !_saving && !_loadingModelProfile;
    final efforts = _supportedEfforts;
    final cached = _effortInput;
    if (cached != null &&
        cached.enabled == enabled &&
        listEquals(cached.efforts, efforts)) {
      return cached.child;
    }
    final child = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final effort in AiReasoningEffort.values)
          AiChatCompactAction(
            key: ValueKey('ai-supported-effort-${effort.name}'),
            tooltip: effort.name,
            showTooltip: false,
            label: effort.name,
            outlined: true,
            selected: efforts.contains(effort),
            onPressed: !enabled || (efforts.length == 1 && efforts.first == effort)
                ? null
                : () => setState(() {
                    final selected = _supportedEfforts.toSet();
                    if (!selected.remove(effort)) selected.add(effort);
                    _supportedEfforts = AiReasoningEffort.values
                        .where(selected.contains)
                        .toList();
                    if (!_supportedEfforts.contains(_reasoningEffort)) {
                      _reasoningEffort = _supportedEfforts.first;
                    }
                  }),
          ),
      ],
    );
    _effortInput = (enabled: enabled, efforts: efforts, child: child);
    return child;
  }

  Widget _contextField() => KeyedSubtree(
    key: _contextAnchor,
    child: _modelField('上下文上限', _contextControls()),
  );

  ({bool enabled, Widget child})? _contextInput;

  Widget _contextControls() {
    final enabled = !_saving && !_loadingModelProfile;
    final cached = _contextInput;
    if (cached != null && cached.enabled == enabled) return cached.child;
    int? lastLimit;
    Widget? presets;
    final child = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _contextLimit,
          builder: (context, value, _) {
            final limit = int.tryParse(value.text);
            if (presets != null && limit == lastLimit) return presets!;
            lastLimit = limit;
            return presets = Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final preset in const [
                  (
                    label: '64K',
                    tokens: AiProviderConfig.defaultContextTokenLimit,
                  ),
                  (label: '128k', tokens: 128000),
                  (label: '256k', tokens: 256000),
                  (label: '312k', tokens: 312000),
                  (label: '500k', tokens: 500000),
                  (label: '1M', tokens: 1000000),
                ])
                  AiChatCompactAction(
                    key: ValueKey('ai-context-preset-${preset.tokens}'),
                    tooltip: preset.label,
                    showTooltip: false,
                    label: preset.label,
                    outlined: true,
                    selected: limit == preset.tokens,
                    onPressed: !enabled
                        ? null
                        : () {
                            _contextLimit.text = '${preset.tokens}';
                          },
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 6),
        TextFormField(
          key: const ValueKey('ai-context-limit'),
          controller: _contextLimit,
          enabled: enabled,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'tokens'),
          validator: (value) {
            final limit = int.tryParse(value?.trim() ?? '');
            return limit == null ||
                    limit < AiProviderConfig.minContextTokenLimit ||
                    limit > AiProviderConfig.maxContextTokenLimit
                ? '请填写 ${AiProviderConfig.minContextTokenLimit} 至 ${AiProviderConfig.maxContextTokenLimit}'
                : null;
          },
          contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
        ),
      ],
    );
    _contextInput = (enabled: enabled, child: child);
    return child;
  }

  Widget _compressionSwitch() => _switch(
    '自动压缩上下文',
    'ai-auto-compact',
    () => _autoCompact,
    (value) => _autoCompact = value,
  );

  Widget _compressionThreshold() => _row(
    '压缩阈值',
    TextFormField(
      key: const ValueKey('ai-auto-compact-threshold'),
      controller: _compactThreshold,
      enabled: !_saving,
      keyboardType: TextInputType.number,
      textAlign: CupertinoSheetRoute.hasParentSheet(context)
          ? TextAlign.end
          : TextAlign.start,
      decoration: CupertinoSheetRoute.hasParentSheet(context)
          ? const InputDecoration(
              suffixText: ' %',
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 6),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            )
          : const InputDecoration(suffixText: '%'),
      validator: (value) {
        final threshold = int.tryParse(value?.trim() ?? '');
        return threshold == null || threshold < 50 || threshold > 95
            ? '请填写 50 至 95'
            : null;
      },

      contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
    ),
  );

  List<Widget> _generalSettings() => [
    _switch(
      '分步执行',
      'ai-plan-execute',
      () => _planAndExecute,
      (value) => _planAndExecute = value,
    ),
    _switch(
      '结果复核',
      'ai-reflection',
      () => _reflection,
      (value) => _reflection = value,
    ),
    _switch(
      '长期记忆',
      'ai-long-term-memory',
      () => _longTermMemory,
      (value) => _longTermMemory = value,
    ),
  ];
  List<Widget> _privacySettings() => [
    _switch(
      '隐私保护',
      'ai-privacy-protection',
      () => _privacyProtection,
      (value) => _privacyProtection = value,
    ),
    if (_snapshot!.multiAccountInteractionAvailable)
      _switch(
        '多账户数据交互',
        'ai-multi-account-interaction',
        () => _multiAccountInteraction,
        (value) => _multiAccountInteraction = value,
      ),
    if (Platform.isWindows) const _BrowserComponentSettings(),
  ];
}

class _BrowserComponentSettings extends StatefulWidget {
  const _BrowserComponentSettings();

  @override
  State<_BrowserComponentSettings> createState() =>
      _BrowserComponentSettingsState();
}

class _BrowserComponentSettingsState extends State<_BrowserComponentSettings> {
  final _customAddress = TextEditingController();
  final _nodePath = TextEditingController();
  bool _saving = false;
  String? _source;
  String? _status;

  static const _custom = 'custom';
  static const _sources = {
    BrowserNodeRuntime.mirrorSource: 'npmmirror',
    'https://mirrors.huaweicloud.com/nodejs/': '华为云',
    BrowserNodeRuntime.officialSource: 'Node.js 官方',
    _custom: '自定义',
  };

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final saved = await BrowserNodeRuntime.source();
    final executable = await BrowserNodeRuntime.configuredPath();
    if (!mounted) return;
    setState(() {
      _source = _sources.containsKey(saved) ? saved : _custom;
      if (_source == _custom) _customAddress.text = saved;
      _nodePath.text = executable;
    });
  }

  Future<void> _savePath(String path) async {
    try {
      await BrowserNodeRuntime.saveExecutablePath(path);
      if (mounted) setState(() => _status = null);
    } on FormatException catch (error) {
      if (mounted) setState(() => _status = error.message);
    }
  }

  Future<void> _save(String address) async {
    try {
      await BrowserNodeRuntime.saveSource(address);
      if (mounted) setState(() => _status = null);
    } on FormatException catch (error) {
      if (mounted) setState(() => _status = error.message);
    }
  }

  Future<void> _uninstall() async {
    setState(() => _saving = true);
    try {
      await AiPlaywrightBrowser.uninstallDevTools();
      if (mounted) setState(() => _status = null);
    } on FileSystemException {
      if (mounted) setState(() => _status = '暂时无法卸载 Chrome DevTools MCP。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _customAddress.dispose();
    _nodePath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final source = _source;
    if (source == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ListTile(title: Text('Playwright 专用版')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nodePath,
                  decoration: const InputDecoration(
                    labelText: 'Node.js 路径',
                    hintText: '自动查找',
                  ),
                  onSubmitted: _savePath,
                ),
              ),
              TextButton(
                onPressed: () => _savePath(_nodePath.text),
                child: const Text('保存'),
              ),
            ],
          ),
        ),
        ListTile(
          title: const Text('Node.js 下载源'),
          trailing: SizedBox(
            width: 150,
            child: EcjtuSelectBox<String>(
              value: source,
              items: _sources.keys.toList(),
              labelBuilder: (value) => _sources[value]!,
              onChanged: (value) {
                setState(() => _source = value);
                if (value != _custom) unawaited(_save(value));
              },
            ),
          ),
        ),
        if (source == _custom)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _customAddress,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: '下载源地址'),
                    onSubmitted: _save,
                  ),
                ),
                TextButton(
                  onPressed: () => _save(_customAddress.text),
                  child: const Text('保存'),
                ),
              ],
            ),
          ),
        ListTile(
          title: const Text('Chrome DevTools MCP'),
          trailing: AiPlaywrightBrowser.devToolsInstalled
              ? TextButton(
                  onPressed: _saving ? null : _uninstall,
                  child: const Text('卸载'),
                )
              : const Text('已卸载'),
        ),
        if (_status case final status?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(status),
          ),
      ],
    );
  }
}
