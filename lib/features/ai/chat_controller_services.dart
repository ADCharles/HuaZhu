part of 'chat_controller.dart';

extension AiChatServicesApi on AiChatController {
  bool get supportsServices => _store is AiProviderServicesStore;
  List<AiProviderService> get services => _services;

  Future<List<AiModelChoice>> loadModelChoices() async {
    final source = services;
    final choices = await loadServiceModelChoices(source, loadConfiguredModels);
    if (identical(source, services)) return choices;
    final live = services.map((service) => service.id).toSet();
    return choices.where((choice) => live.contains(choice.serviceId)).toList();
  }

  Future<void> selectServiceModel(String id, String model) async {
    if (id == configuration.serviceId) return changeModel(model);
    if (_store is! AiProviderServicesStore ||
        loading ||
        saving ||
        busy ||
        _disposed) {
      throw const AiProviderException('busy', '请等待当前操作结束后切换模型');
    }
    final session = _activeSessionId;
    final generation = _configGeneration;
    final selected = await (_store as AiProviderServicesStore).loadService(id);
    final target = selected.copyWith(model: model.trim());
    final profile = await loadModelProfile(target);
    if (_activeSessionId != session ||
        _configGeneration != generation ||
        !_matchesService(target)) {
      throw const AiProviderException('configuration', '服务已更新，请重新选择');
    }
    await saveConfiguration(profile.applyTo(target), modelProfile: profile);
  }

  Future<List<String>> loadCachedModels(AiProviderConfig configuration) =>
      _modelCatalog.load(configuration);

  Future<void> _refreshServices() async {
    if (_store case AiProviderServicesStore repository) {
      final value = await repository.listServices();
      if (!_disposed) _setServices(value);
    }
  }

  void _setServices(Iterable<AiProviderService> services) {
    _services = List.unmodifiable(services);
    _servicesLoaded = supportsServices;
    for (final runner in _runners.values) {
      runner._services = _services;
      runner._servicesLoaded = _servicesLoaded;
    }
  }

  bool _matchesService(AiProviderConfig config) =>
      !supportsServices ||
      _services.any((s) => _sameModelService(s.configuration, config));

  void _setModelConfiguration(AiProviderConfig config) {
    if (!_sameModelService(_configuration, config)) {
      ++_registryGeneration;
      ++_catalogGeneration;
      _configuredModels = const [];
      _availableModels = const [];
    }
    _configuration = config;
  }

  AiProviderConfig? _storedSelection(AiProviderConfig config) {
    if (!_servicesLoaded) return config;
    if (config.serviceId.isEmpty) {
      if (config.baseUrl.isEmpty && config.model.isEmpty && _services.isEmpty) {
        return config;
      }
      config = config.copyWith(serviceId: 'legacy');
    }
    return _matchesService(config) ? config : null;
  }

  Future<AiProviderConfig> _resolveSessionModel(
    Map<String, Object?> saved,
  ) async {
    final draft = _storedSelection(AiProviderConfig.fromPreferences(saved));
    if (draft == null) return _configuration;
    final restored = _sameModelService(draft, _configuration)
        ? draft.withKey(_configuration.apiKey)
        : await resolveServiceDraft(draft);
    final current = _sameProfileTarget(restored, _configuration)
        ? _configuration.modelCapabilities
        : (await _modelCapabilityStore.loadProfile(
            restored,
            fallback: AiModelProfile.fromConfiguration(restored),
          )).modelCapabilities;
    return _withSearchSettings(restored, current);
  }

  // A session owns its selected model and reasoning level. Search preferences
  // belong to the service/model pair, including for already open sessions.
  AiProviderConfig _withSearchSettings(
    AiProviderConfig config,
    AiModelCapabilities? current,
  ) {
    final old = config.modelCapabilities;
    if (current == null || current.searchMode == null ||
        (old.searchMode == current.searchMode &&
            old.searchAdapter == current.searchAdapter)) {
      return config;
    }
    return config.copyWith(
      modelCapabilities: old.copyWith(
        searchMode: current.searchMode,
        searchAdapter: current.searchAdapter,
      ),
    );
  }

  void _syncModelSearch(
    AiProviderConfig service,
    Map<String, AiModelProfile> profiles,
  ) {
    AiProviderConfig update(AiProviderConfig config) =>
        _sameModelService(config, service)
        ? _withSearchSettings(config, profiles[config.model.trim()]?.modelCapabilities)
        : config;
    _sessionConfigurations.updateAll((_, config) => update(config));
    for (final runner in _runners.values) {
      runner._configuration = update(runner._configuration);
    }
  }

  // Session preferences select the next model. Past turns keep their origins.
  bool _repairServiceSelections(AiProviderConfig fallback) {
    if (!_servicesLoaded) return false;
    AiProviderConfig repair(AiProviderConfig config) =>
        _storedSelection(config) ?? fallback;

    AiProviderConfig live(AiProviderConfig config) {
      final next = repair(config);
      if (next.serviceId.isNotEmpty &&
          _sameModelService(next, fallback) &&
          next.apiKey != fallback.apiKey) {
        return next.withKey(fallback.apiKey);
      }
      return next;
    }

    final byId = {
      for (final service in _services) service.id: service.configuration,
    };
    var changed = false;
    _sessionConfigurations.updateAll((_, config) => live(config));
    for (final owner in [this, ..._runners.values]) {
      final next = live(owner._configuration);
      if (!identical(next, owner._configuration)) {
        owner._cancelTitle();
        owner._setModelConfiguration(next);
        owner._configurationError = null;
        owner._refreshContextEstimate();
        changed = true;
      }
      for (var i = 0; i < owner._sessions.length; i++) {
        final session = owner._sessions[i];
        final saved = session.modelConfiguration;
        if (saved == null) continue;
        final current = byId[saved['serviceId']];
        if (current != null &&
            saved['protocol'] == current.protocol.name &&
            saved['baseUrl'] == current.baseUrl.trim()) {
          continue;
        }
        final AiProviderConfig selection;
        if (current == null && saved['serviceId'] != null) {
          selection = fallback;
        } else {
          // A malformed optional preference must not break unrelated history.
          try {
            final config = AiProviderConfig.fromPreferences(saved);
            selection = repair(config);
            if (identical(config, selection)) continue;
          } on TypeError {
            continue;
          }
        }
        owner._sessions[i] = session.copyWith(
          modelConfiguration: selection.toPreferences(),
        );
        changed = true;
      }
    }
    return changed;
  }

  Future<void> saveService(
    String name,
    AiProviderConfig draft, {
    String? apiKey,
    AiModelProfile? modelProfile,
    List<String>? configuredModels,
    Map<String, AiModelProfile>? modelProfiles,
  }) async {
    if (!supportsServices)
      throw const AiProviderException('configuration', '服务暂时无法保存');
    final id = draft.serviceId.isEmpty
        ? 's_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}'
        : draft.serviceId;
    await _saveConfiguration(
      draft.copyWith(serviceId: id),
      apiKey: apiKey,
      modelProfile: modelProfile,
      configuredModels: configuredModels,
      serviceName: name,
      creatingService: draft.serviceId.isEmpty,
      modelProfiles: modelProfiles,
    );
  }

  Future<AiProviderConfig> resolveServiceDraft(
    AiProviderConfig draft, {
    String? apiKey,
  }) async {
    var key = '';
    if (apiKey != null) {
      key = apiKey;
    } else if (draft.sameServiceAddress(configuration)) {
      key = configuration.apiKey;
    } else if (draft.serviceId.isNotEmpty &&
        _store is AiProviderServicesStore &&
        _services.any((s) => s.id == draft.serviceId)) {
      final saved = await (_store as AiProviderServicesStore).loadService(
        draft.serviceId,
      );
      if (draft.sameServiceAddress(saved)) key = saved.apiKey;
    }
    return draft.withKey(key);
  }

  Future<void> selectService(String id) async {
    if (_store is! AiProviderServicesStore ||
        busy ||
        saving ||
        loading ||
        _disposed) {
      throw const AiProviderException('busy', '请等待当前操作结束后切换服务');
    }
    final session = _activeSessionId;
    final generation = _configGeneration;
    final selected = await (_store as AiProviderServicesStore).loadService(id);
    if (_activeSessionId != session ||
        _configGeneration != generation ||
        !_matchesService(selected)) {
      throw const AiProviderException('configuration', '服务已更新，请重新选择');
    }
    await saveConfiguration(selected);
  }

  Future<void> deleteService(String id) async {
    if (_store is! AiProviderServicesStore ||
        busy ||
        saving ||
        loading ||
        _disposed) {
      throw const AiProviderException('busy', '请等待当前操作结束后删除服务');
    }
    _saving = true;
    _notify();
    try {
      await (_store as AiProviderServicesStore).deleteService(id);
      if (_disposed) return;
      ++_configGeneration;
      final replaceActive = configuration.serviceId == id;
      var next = replaceActive ? const AiProviderConfig() : configuration;
      try {
        if (replaceActive) {
          final saved = await _store.load();
          if (saved.serviceId.isEmpty) {
            next = AiProviderConfig(permissionMode: saved.permissionMode);
          } else if (saved.serviceId != id && _matchesService(saved)) {
            next = saved;
            final profile = await _modelCapabilityStore.loadProfile(
              saved,
              fallback: AiModelProfile.fromConfiguration(saved),
            );
            next = profile.applyTo(saved);
          }
        }
      } finally {
        if (!_disposed) {
          _setServices(_services.where((service) => service.id != id));
          if (_repairServiceSelections(next)) {
            await _persistCurrentSession(touch: false);
          }
        }
      }
      if (_disposed) return;
      if (replaceActive && next.serviceId.isNotEmpty) {
        await (_loadModelCatalog(next), _loadConfiguredModels(next)).wait;
      }
    } finally {
      _saving = false;
      _notify();
    }
  }
}
