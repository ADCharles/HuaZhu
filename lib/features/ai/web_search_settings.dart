import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../data/serialized_secure_storage.dart';

import 'attachment_models.dart';
import 'provider_models.dart';
import 'provider_web_search.dart';

enum WebSearchEngine {
  native('模型内置'),
  bing('Bing'),
  deepseek('DeepSeek'),
  tavily('Tavily'),
  brave('Brave Search'),
  exa('Exa'),
  serper('Serper'),
  bocha('博查'),
  searxng('SearXNG');

  const WebSearchEngine(this.label);
  final String label;
  bool get needsKey => this != native && this != bing && this != searxng;
  bool get needsEndpoint => this == searxng;

  // Bing 和 SearXNG 的实际分页由站点决定，客户端只截取当前页。
  int get maxResults => switch (this) {
    tavily || brave => 20,
    deepseek || bocha => 50,
    exa || searxng || serper => 100,
    bing => 50,
    native => 0,
  };

  bool accepts(String query) => switch (this) {
    deepseek => query.runes.length <= 10000,
    brave =>
      query.runes.length <= 600 &&
          query.trim().split(RegExp(r'\s+')).length <= 75,
    _ => true,
  };
}

class WebSearchSettings {
  const WebSearchSettings({
    this.sources = const [],
    this.automatic = false,
    this.overrides = const {},
    this.counts = const {},
    this.timeouts = const {},
    this.endpoint = '',
    this.keys = const {},
  });

  final List<WebSearchEngine> sources;
  final bool automatic;
  final Map<String, ProviderWebSearch> overrides;
  final Map<WebSearchEngine, int> counts;
  final Map<WebSearchEngine, int> timeouts;

  int limitFor(WebSearchEngine engine) => engine == WebSearchEngine.native
      ? 0
      : (counts[engine] ?? 5).clamp(1, engine.maxResults);
  // The timeout for the whole search includes all sources and a final grace
  // period. Keep their sum representable by Duration's signed microseconds.
  static final maxTimeoutSeconds =
      (0x7fffffffffffffff ~/ Duration.microsecondsPerSecond - 5) ~/
      WebSearchEngine.values.length;
  int timeoutFor(WebSearchEngine engine) =>
      (timeouts[engine] ?? (engine == WebSearchEngine.native ? 45 : 15)).clamp(
        1,
        maxTimeoutSeconds,
      );

  WebSearchSettings withLimits(
    WebSearchEngine engine, {
    int? count,
    int? seconds,
  }) => copyWith(
    counts: count == null || engine == WebSearchEngine.native
        ? counts
        : Map.unmodifiable({
            ...counts,
            engine: count.clamp(1, engine.maxResults),
          }),
    timeouts: seconds == null
        ? timeouts
        : Map.unmodifiable({
            ...timeouts,
            engine: seconds.clamp(1, maxTimeoutSeconds),
          }),
  );
  final String endpoint;
  final Map<WebSearchEngine, String> keys;

  String keyFor(WebSearchEngine engine) =>
      engine.needsKey ? keys[engine]?.trim() ?? '' : '';
  bool readyFor(WebSearchEngine engine) {
    if (engine.needsKey) return keyFor(engine).isNotEmpty;
    if (!engine.needsEndpoint) return true;
    final uri = Uri.tryParse(endpoint.trim());
    return uri != null &&
        const {'http', 'https'}.contains(uri.scheme) &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !uri.hasFragment &&
        !uri.hasQuery;
  }

  static String _scope(AiProviderConfig config) => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            config.serviceId,
            config.endpointIdentity,
            config.protocol.name,
            config.model.trim(),
          ]),
        ),
      )
      .toString();

  ProviderWebSearch? overrideFor(AiProviderConfig config) =>
      overrides[_scope(config)];

  AiSearchMode get legacyMode {
    if (sources.isEmpty) return AiSearchMode.disabled;
    final index = sources.indexOf(WebSearchEngine.native);
    if (index < 0) return AiSearchMode.externalOnly;
    return index == 0 ? AiSearchMode.modelFirst : AiSearchMode.externalFirst;
  }

  WebSearchSettings forModel(AiProviderConfig config) {
    final caps = config.modelCapabilities;
    final mode = caps.searchMode;
    if (mode == null) return this;
    if (mode == AiSearchMode.disabled) return copyWith(sources: const []);
    const native = WebSearchEngine.native;
    final adapter = adaptersFor(
      config.protocol,
    ).where((item) => item.name == caps.searchAdapter).firstOrNull;
    return withOverride(config, adapter).copyWith(
      sources: [
        if (mode == AiSearchMode.modelFirst || mode == AiSearchMode.modelOnly)
          native,
        if (mode != AiSearchMode.modelOnly)
          ...sources.where((item) => item != native),
        if (mode == AiSearchMode.externalFirst) native,
      ],
    );
  }

  static const _viaResponses = {
    ProviderWebSearch.openAI,
    ProviderWebSearch.grok,
    ProviderWebSearch.kimi,
    ProviderWebSearch.deepSeekPro,
  };

  static Iterable<ProviderWebSearch> adaptersFor(AiProviderProtocol protocol) =>
      {
        ...ProviderWebSearch.compatible(protocol),
        if (protocol == AiProviderProtocol.chatCompletions) ..._viaResponses,
      };

  AiProviderConfig? nativeConfigFor(AiProviderConfig config) {
    final override = overrideFor(config);
    final candidate = config.copyWith(
      nativeWebSearch: true,
      nativeSearchAdapter: override?.name,
    );
    final chat = candidate.protocol == AiProviderProtocol.chatCompletions;
    final manualRouting =
        chat &&
        _viaResponses.contains(override) &&
        !(override == ProviderWebSearch.openAI &&
            config.model.trim() == 'gpt-5-search-api');
    if (!manualRouting && ProviderWebSearch.match(candidate) != null) {
      return candidate;
    }
    // 只替换同一服务的协议后缀，保留原始模型别名、网关路径和鉴权范围。
    final responses = candidate.copyWith(
      protocol: AiProviderProtocol.responses,
    );
    if (chat && _viaResponses.contains(ProviderWebSearch.match(responses))) {
      return responses;
    }
    if (override != null) return null;
    for (final option in [candidate, if (chat) responses]) {
      final wire = ProviderWebSearch.match(option, forLookup: true);
      if (wire != null &&
          (option == candidate || _viaResponses.contains(wire))) {
        return option.copyWith(nativeSearchAdapter: wire.name);
      }
    }
    return null;
  }

  WebSearchSettings withOverride(
    AiProviderConfig config,
    ProviderWebSearch? provider,
  ) {
    final next = Map.of(overrides);
    if (provider == null) {
      next.remove(_scope(config));
    } else {
      next[_scope(config)] = provider;
    }
    return copyWith(overrides: Map.unmodifiable(next));
  }

  WebSearchSettings copyWith({
    List<WebSearchEngine>? sources,
    bool? automatic,
    Map<String, ProviderWebSearch>? overrides,
    Map<WebSearchEngine, int>? counts,
    Map<WebSearchEngine, int>? timeouts,
    String? endpoint,
    Map<WebSearchEngine, String>? keys,
  }) => WebSearchSettings(
    sources: sources ?? this.sources,
    automatic: automatic ?? this.automatic,
    overrides: overrides ?? this.overrides,
    counts: counts ?? this.counts,
    timeouts: timeouts ?? this.timeouts,
    endpoint: endpoint ?? this.endpoint,
    keys: keys ?? this.keys,
  );
}

class WebSearchStore {
  const WebSearchStore({
    FlutterSecureStorage storage = const SerializedSecureStorage(),
  }) : _storage = storage;

  static const _key = 'huazhu.ai.web_search.v1';
  final FlutterSecureStorage _storage;

  Future<WebSearchSettings> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return const WebSearchSettings();
    final data = jsonDecode(raw);
    if (data is! Map<String, dynamic>) {
      throw const FormatException('联网搜索设置格式无效');
    }
    final order = data['sources'];
    final overrides = data['overrides'];
    final keys = data['keys'];
    Map<WebSearchEngine, int> numbers(Object? values) => Map.unmodifiable({
      if (values is Map)
        for (final engine in WebSearchEngine.values)
          if (values[engine.name] case final int value) engine: value,
    });
    return WebSearchSettings(
      sources: List.unmodifiable(<WebSearchEngine>{
        if (order is List)
          for (final id in order)
            if (WebSearchEngine.values.where((v) => v.name == id).firstOrNull
                case final engine?)
              engine,
      }),
      automatic: data['automatic'] == true,
      counts: numbers(data['counts']),
      timeouts: numbers(data['timeouts']),
      overrides: Map.unmodifiable({
        if (overrides is Map)
          for (final entry in overrides.entries)
            if (ProviderWebSearch.values
                    .where((v) => v.name == entry.value)
                    .firstOrNull
                case final provider?)
              entry.key as String: provider,
      }),
      endpoint: data['endpoint'] is String ? data['endpoint'] as String : '',
      keys: Map.unmodifiable({
        if (keys is Map)
          for (final item in WebSearchEngine.values.where((v) => v.needsKey))
            if (keys[item.name] case final String value) item: value,
      }),
    );
  }

  Future<void> save(WebSearchSettings value) => _storage.write(
    key: _key,
    value: jsonEncode({
      'sources': value.sources.map((v) => v.name).toSet().toList(),
      'automatic': value.automatic,
      'counts': value.counts.map((k, v) => MapEntry(k.name, value.limitFor(k))),
      'timeouts': value.timeouts.map(
        (k, v) => MapEntry(k.name, value.timeoutFor(k)),
      ),
      'overrides': value.overrides.map((k, v) => MapEntry(k, v.name)),
      'endpoint': value.endpoint.trim(),
      'keys': {
        for (final entry in value.keys.entries)
          if (entry.key.needsKey && entry.value.trim().isNotEmpty)
            entry.key.name: entry.value.trim(),
      },
    }),
  );
}
