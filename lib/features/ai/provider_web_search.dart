import 'provider_models.dart';
import 'tool_names.dart';

String? nativeWebSearchProvider(AiProviderConfig config) =>
    switch (ProviderWebSearch.match(config)) {
      ProviderWebSearch.deepSeekFlash ||
      ProviderWebSearch.deepSeekPro => 'DeepSeek',
      final provider => provider?.label,
    };

enum ProviderWebSearch {
  openAI('OpenAI'),
  grok('xAI'),
  deepSeekFlash('DeepSeek Flash'),
  deepSeekPro('DeepSeek V4 Pro'),
  anthropic('Anthropic'),
  qwen('通义千问'),
  kimi('Kimi'),
  glm('智谱 GLM'),
  zai('Z.ai'),
  doubao('豆包'),
  openRouter('OpenRouter'),
  tokenHub('腾讯 TokenHub'),
  gemini('Gemini');

  const ProviderWebSearch(this.label);
  final String label;

  static bool isRelay(String host) =>
      !_officialHosts.contains(host) &&
      !_dashScopeHosts.contains(host) &&
      !host.endsWith('.maas.aliyuncs.com') &&
      !host.endsWith('aiplatform.googleapis.com');

  static List<ProviderWebSearch> compatible(AiProviderProtocol protocol) =>
      switch (protocol) {
        AiProviderProtocol.chatCompletions => const [
          openAI,
          deepSeekFlash,
          qwen,
          glm,
          zai,
          doubao,
          gemini,
          tokenHub,
          openRouter,
        ],
        AiProviderProtocol.responses => const [
          openAI,
          grok,
          deepSeekFlash,
          deepSeekPro,
          qwen,
          kimi,
          glm,
          doubao,
          tokenHub,
          openRouter,
        ],
        AiProviderProtocol.anthropicMessages => const [
          anthropic,
          deepSeekFlash,
          deepSeekPro,
          qwen,
          doubao,
          tokenHub,
        ],
      };

  static ProviderWebSearch? match(
    AiProviderConfig config, {
    bool forLookup = false,
  }) {
    final Uri endpoint;
    try {
      endpoint = config.endpoint;
    } on AiProviderException {
      return null;
    } on FormatException {
      return null;
    }
    final host = endpoint.host;
    final protocol = config.protocol;
    final path = endpoint.path;
    final model = config.model.trim();
    if (model.isEmpty ||
        (forLookup && _nonChatModel.hasMatch(model.toLowerCase()))) {
      return null;
    }
    final adapter = config.nativeSearchAdapter;
    if (adapter != null) {
      return compatible(
        protocol,
      ).where((value) => value.name == adapter).firstOrNull;
    }
    if (isRelay(host)) {
      if ((endpoint.scheme != 'https' &&
              !const {'localhost', '127.0.0.1', '::1'}.contains(host)) ||
          _officialHosts.any((name) => host.startsWith('$name.'))) {
        return null;
      }
      final known = _relaySearch(protocol, model);
      if (known != null || !forLookup) return known;
      // A relay can give the deployment an arbitrary name. Use its configured
      // wire format for a keyword-only lookup; never rewrite the deployment ID.
      final id = model.toLowerCase().split('/').last;
      if (id.startsWith('deepseek-') && id.contains('flash')) {
        return deepSeekFlash;
      }
      if (protocol == AiProviderProtocol.anthropicMessages) return anthropic;
      if (protocol != AiProviderProtocol.responses) return null;
      if (id.startsWith('grok-')) return grok;
      if (id.startsWith('kimi-')) return kimi;
      return openAI;
    }
    if (endpoint.scheme != 'https' || endpoint.port != 443) return null;
    final chat = protocol == AiProviderProtocol.chatCompletions;
    final responses = protocol == AiProviderProtocol.responses;
    final messages = protocol == AiProviderProtocol.anthropicMessages;
    if (host == 'api.deepseek.com' &&
        (messages
            ? path == '/anthropic/v1/messages'
            : path == protocol.path || path == '/v1${protocol.path}')) {
      if (const {
        'deepseek-flash',
        'deepseek-v4-flash',
        'deepseek-v4-flash-vision-exp',
      }.contains(model)) {
        return deepSeekFlash;
      }
      if (!chat && model == 'deepseek-v4-pro') return deepSeekPro;
      if (forLookup && model.contains('flash')) return deepSeekFlash;
      if (forLookup && !chat) return deepSeekPro;
    }
    if (path == '/v1${protocol.path}') {
      switch (host) {
        case 'api.openai.com':
          if (chat && model == 'gpt-5-search-api') return openAI;
          if (responses && (forLookup || _openAIModels.contains(model)))
            return openAI;
        case 'api.x.ai':
        case 'api.grok.com':
          if (responses &&
              (forLookup ||
                  _grokModels.contains(model) ||
                  host == 'api.grok.com' && model == 'grok-5-beta')) {
            return grok;
          }
        case 'us.api.grok.com':
          if (responses &&
              (forLookup || const {'grok-4.6', 'grok-4.7'}.contains(model))) {
            return grok;
          }
        case 'api.anthropic.com':
          if (messages && (forLookup || _claudeModels.contains(model)))
            return anthropic;
        case 'tokenhub.tencentmaas.com':
          if (!chat && model == 'deepseek/deepseek-flash') return deepSeekFlash;
          if (!chat &&
              const {
                'deepseek-v4-pro-202606',
                'deepseek/deepseek-v4-pro-0813',
                'deepseek/deepseek-v4-pro',
              }.contains(model)) {
            return deepSeekPro;
          }
          if (forLookup ||
              (!messages &&
                  const {'hy3', 'hy4', 'hy4-flash'}.contains(model)) ||
              (!responses &&
                  const {
                    'deepseek-v4-pro',
                    'deepseek-v4-pro-0813',
                  }.contains(model)) ||
              const {
                'deepseek-v4.1-flash-1214',
                'deepseek-v4.1-flash-1017',
                'deepseek-v4.1-flash',
                'glm-5.4',
                'glm-5.3',
                'glm-5.3-flash',
                'kimi-k3.1-pro',
              }.contains(model)) {
            return tokenHub;
          }
        case 'api.moonshot.cn':
        case 'api.moonshot.ai':
          if (responses && (forLookup || _kimiModels.contains(model)))
            return kimi;
      }
    }
    if ((_dashScopeHosts.contains(host) || _maasHost.hasMatch(host)) &&
        path ==
            (messages
                ? '/apps/anthropic/v1/messages'
                : '/compatible-mode/v1${protocol.path}')) {
      if (forLookup ||
          _qwenModels.hasMatch(model) ||
          responses && model == 'qwen3.8-omni-flash' ||
          _dashScopeDeepSeek.contains(model) ||
          !chat && _dashScopeExternal.contains(model) ||
          (!messages &&
              _qwenLegacy.hasMatch(model) &&
              (chat ||
                  !model.startsWith('qwen-max') &&
                      model != 'qwen-plus-2025-01-25'))) {
        return qwen;
      }
    }
    if (host == 'openrouter.ai' &&
        !messages &&
        path == '/api/v1${protocol.path}' &&
        _routerModel.hasMatch(model) &&
        !_nonChatModel.hasMatch(model)) {
      return openRouter;
    }
    if (forLookup || _glmModels.contains(model)) {
      if (chat && path == '/api/paas/v4/chat/completions') {
        if (host == 'open.bigmodel.cn') return glm;
        if (host == 'api.z.ai') return zai;
      }
      if (responses &&
          host == 'open.bigmodel.cn' &&
          path == '/api/v1/responses' &&
          (forLookup || model.startsWith('glm-5.'))) {
        return glm;
      }
    }
    if (host == 'ark.cn-beijing.volces.com' &&
        path ==
            (messages
                ? '/api/compatible/v1/messages'
                : '/api/v3${protocol.path}') &&
        (forLookup || _doubaoModels.contains(model))) {
      return doubao;
    }
    if (chat && (forLookup || _geminiModels.contains(model))) {
      final location = _vertexPath.firstMatch(path)?[1];
      if (location != null &&
          host ==
              (location == 'global'
                  ? 'aiplatform.googleapis.com'
                  : '$location-aiplatform.googleapis.com')) {
        return gemini;
      }
    }
    return null;
  }

  static ProviderWebSearch? forRequest(
    AiProviderConfig config,
    List<Map<String, Object?>> tools, {
    required bool allowToolCalls,
  }) {
    if (!config.nativeWebSearch || !allowToolCalls) return null;
    final search = match(config);
    if (search == null || tools.isEmpty) return search;
    if (config.protocol == AiProviderProtocol.chatCompletions &&
        const {openAI, doubao, gemini}.contains(search)) {
      return null;
    }
    final reserved = search == deepSeekFlash
        ? 'deepseek_web_search'
        : 'web_search';
    if ((config.protocol == AiProviderProtocol.anthropicMessages ||
            search == deepSeekFlash ||
            search == doubao) &&
        tools.any(
          (t) =>
              t['name'] is String &&
              aiCanonicalToolName(t['name'] as String) == reserved,
        )) {
      return null;
    }
    return search;
  }

  void configure(AiProviderConfig config, Map<String, Object?> body) {
    final protocol = config.protocol;
    // DeepSeek prioritises deep search over link reading in thinking mode.
    if (this == deepSeekFlash && config.nativeReadLinks) {
      body['tools'] = [
        ...?body['tools'] as List?,
        {
          'type': 'deepseek_read_url',
          if (protocol == AiProviderProtocol.anthropicMessages) 'name': 'deepseek_read_url',
        },
      ];
      return;
    }
    if (protocol == AiProviderProtocol.chatCompletions) {
      if (this == tokenHub) {
        body['web_search_options'] = {'enable': true};
        return;
      }
      if (this == qwen) {
        body['enable_search'] = true;
        return;
      }
      if (this == openAI || this == gemini || this == doubao) {
        body['web_search_options'] = <String, Object?>{};
        return;
      }
    }
    if (protocol == AiProviderProtocol.responses) {
      if (this == openAI && config.endpoint.host == 'api.openai.com') {
        body['include'] = [
          ...?body['include'] as List?,
          'web_search_call.action.sources',
        ];
      } else if (this == kimi) {
        body['include'] = ['web_search_call.action.sources'];
      } else if (this != openAI && this != grok && this != openRouter) {
        body.remove('include');
      }
      // Several reasoning-only models reject an explicit "none".
      final model = config.model.trim().toLowerCase().split('/').last;
      if (this == openAI &&
          config.reasoningEffort == AiReasoningEffort.off &&
          (model.contains('-pro') ||
              model.endsWith('-astra') ||
              model == 'gpt-6.2-sol' ||
              model == 'gpt-5.3-codex')) {
        body.remove('reasoning');
      }
    }
    final tool = switch (protocol) {
      AiProviderProtocol.anthropicMessages when this == deepSeekFlash => {
        'type': 'deepseek_web_search',
        'name': 'deepseek_web_search',
      },
      AiProviderProtocol.anthropicMessages => {
        'type': 'web_search_20250305',
        'name': 'web_search',
      },
      AiProviderProtocol.chatCompletions when this == glm || this == zai => {
        'type': 'web_search',
        'web_search': {
          'enable': true,
          'search_engine': this == glm ? 'search_std' : 'search_pro_jina',
          'search_result': true,
        },
      },
      _ when this == deepSeekFlash => {'type': 'deepseek_web_search'},
      _ when this == openRouter => {'type': 'openrouter:web_search'},
      _ => {'type': 'web_search'},
    };
    body['tools'] = [...?body['tools'] as List?, tool];
  }
}

// Match the routing name only. The wire model and target stay unchanged.
ProviderWebSearch? _relaySearch(AiProviderProtocol protocol, String model) {
  var id = model.toLowerCase();
  if (id.length > 256) return null;
  id = id.replaceFirstMapped(_bracketBrand, (m) => '${m[1]}/');
  final brand = _brandPrefix.firstMatch(id);
  id = id.substring(brand?.end ?? 0).trimLeft();
  id = id.replaceFirst(_routingSuffix, '').trimRight();
  final vendor = brand?[1]?.replaceAll(RegExp(r'[-_.]'), '');
  if (protocol == AiProviderProtocol.responses) {
    if (vendor == null || vendor == 'openai' || vendor == 'chatgpt') {
      final gpt = id.replaceFirst(RegExp(r'^chatgpt-'), 'gpt-');
      if (_openAIModels.contains(gpt) || _gptRelay.hasMatch(gpt)) {
        return ProviderWebSearch.openAI;
      }
    }
    if ((vendor == null || vendor == 'kimi' || vendor == 'moonshot') &&
        _kimiModels.contains(id)) {
      return ProviderWebSearch.kimi;
    }
    if (vendor == null || vendor == 'xai' || vendor == 'grok') {
      if (_grokModels.contains(id) || _grokRelay.hasMatch(id)) {
        return ProviderWebSearch.grok;
      }
    }
  }
  if (protocol == AiProviderProtocol.anthropicMessages &&
      (vendor == null || vendor == 'anthropic') &&
      _claudeModels.contains(id)) {
    return ProviderWebSearch.anthropic;
  }
  if (vendor == null || vendor == 'deepseek') {
    if (const {
      'deepseek-flash',
      'deepseek-v4-flash',
      'deepseek-v4-flash-vision-exp',
      'deepseek-v4.1-flash',
      'deepseek-v4.1-flash-1017',
      'deepseek-v4.1-flash-1214',
    }.contains(id)) {
      return ProviderWebSearch.deepSeekFlash;
    }
    if (const {'deepseek-v4-pro', 'deepseek-v4-pro-0813'}.contains(id) &&
        protocol != AiProviderProtocol.chatCompletions) {
      return ProviderWebSearch.deepSeekPro;
    }
  }
  return null;
}

const _brand =
    r'(open[-_.]?ai|chatgpt|x[-_.]?ai|grok|anthropic|deepseek|kimi|moonshot)';
final _bracketBrand = RegExp(r'^[\[【]' + _brand + r'[\]】]');
final _brandPrefix = RegExp(
  '^$_brand'
  r'(?:[/:：\s|]+|[-_](?=gpt-|chatgpt-|grok-|claude-|deepseek-|kimi-))',
);
final _routingSuffix = RegExp(
  r'(?:[-_:](?:latest|nitro|floor|free|thinking|online|high|xhigh|low|medium|max|fast-mode|fast|minimal|none|extended)'
  r'|[-_]\d{4}-?\d{2}-?\d{2}|\((?:low|medium|high|xhigh|max|fast|thinking|none)\))+$',
);
final _gptRelay = RegExp(
  r'^gpt-(?:5(?:\.[1-6])?(?:-mini|-nano|-pro|-codex)?|6(?:\.[1-3])?|4o(?:-mini)?|4\.1(?:-mini)?)$',
);
final _grokRelay = RegExp(
  r'^grok-(?:4(?:[.-](?:1|2|20|3|6|7))?(?:-beta)?(?:-fast)?(?:-non-reasoning|-reasoning)?|5-beta)$',
);

const _officialHosts = {
  'api.openai.com',
  'api.deepseek.com',
  'api.grok.com',
  'us.api.grok.com',
  'api.x.ai',
  'api.anthropic.com',
  'tokenhub.tencentmaas.com',
  'api.hunyuan.cloud.tencent.com',
  'api.moonshot.cn',
  'api.moonshot.ai',
  'openrouter.ai',
  'open.bigmodel.cn',
  'api.z.ai',
  'ark.cn-beijing.volces.com',
  'generativelanguage.googleapis.com',
  'api.minimax.cn',
  'api.minimaxi.com',
  'api.mistral.ai',
};

final _routerModel = RegExp(
  r'^[a-z0-9][a-z0-9._-]*/[a-z0-9][a-z0-9._-]*(?::(?:free|exacto|nitro|floor|thinking))?$',
);
final _nonChatModel = RegExp(
  r'(?:^|[-/])(?:embedding[s]?|embed|rerank(?:er)?|image|tts|audio|video|moderation|transcribe|whisper)(?:[-.:]|$)',
);

const _openAIModels = {
  'gpt-4o',
  'gpt-4o-2024-08-06',
  'gpt-4o-2024-11-20',
  'gpt-4o-mini',
  'gpt-4o-mini-2024-07-18',
  'gpt-4.1',
  'gpt-4.1-2025-04-14',
  'gpt-4.1-mini',
  'gpt-4.1-mini-2025-04-14',
  'gpt-5.1',
  'gpt-5.1-2025-11-13',
  'gpt-5.2',
  'gpt-5.2-2025-12-11',
  'gpt-5.2-pro',
  'gpt-5.2-pro-2025-12-11',
  'gpt-5.3-codex',
  'gpt-5.4',
  'gpt-5.4-2026-03-05',
  'gpt-5.4-pro',
  'gpt-5.4-pro-2026-03-05',
  'gpt-5.4-mini',
  'gpt-5.4-mini-2026-03-17',
  'gpt-5.4-nano',
  'gpt-5.4-nano-2026-03-17',
  'gpt-5.5',
  'gpt-5.5-pro',
  'gpt-5.6',
  'gpt-5.6-sol',
  'gpt-5.6-terra',
  'gpt-5.6-luna',
  'gpt-6-luna',
  'gpt-6-sol',
  'gpt-6-astra',
  'gpt-6.1-terra',
  'gpt-6.1-sol',
  'gpt-6.2-sol',
  'gpt-6.2-astra',
  'gpt-6.3-astra',
};

const _grokModels = {
  'grok-4.7',
  'grok-4.6',
  'grok-4.3',
  'grok-4.7-latest',
  'grok-4.6-latest',
  'grok-4.3-latest',
  'grok-4.20',
  'grok-4.20-0309',
  'grok-4.20-0309-reasoning',
  'grok-4.20-0309-non-reasoning',
  'grok-4.20-reasoning',
  'grok-4.20-non-reasoning',
  'grok-4-1-fast-reasoning',
  'grok-4-1-fast-non-reasoning',
  'grok-4-fast-reasoning',
  'grok-4-fast-non-reasoning',
  'grok-4-0709',
};

const _claudeModels = {
  'claude-opus-4-5',
  'claude-opus-4-5-20251101',
  'claude-opus-4-6',
  'claude-opus-4-7',
  'claude-opus-4-8',
  'claude-sonnet-4-6',
  'claude-haiku-4-5',
  'claude-haiku-4-5-20251001',
  'claude-haiku-5-5',
  'claude-opus-5',
  'claude-opus-5-5',
  'claude-opus-5-6',
  'claude-sonnet-5',
  'claude-sonnet-5-5',
  'claude-sonnet-5-6',
  'claude-fable-5',
  'claude-fable-5-1',
  'claude-fable-5-2',
  'claude-mythos-5',
  'claude-mythos-5-1',
  'claude-mythos-5-2',
};

const _dashScopeHosts = {
  'dashscope.aliyuncs.com',
  'dashscope-intl.aliyuncs.com',
  'dashscope-us.aliyuncs.com',
  'cn-hongkong.dashscope.aliyuncs.com',
};
final _maasHost = RegExp(
  r'^(?:(?:ws|llm)-[a-z0-9-]+|trial)\.(?:cn-beijing|cn-hongkong|ap-southeast-1|us-east-1|eu-central-1|ap-northeast-1)\.maas\.aliyuncs\.com$',
);
const _kimiModels = {
  'kimi-k3',
  'kimi-k3.1-pro',
  'kimi-k3.1-pro-highspeed',
  'kimi-k3.2-flash',
};
const _dashScopeDeepSeek = {
  'deepseek-v4-pro',
  'deepseek-v4-pro-0813',
  'deepseek-v4-flash',
  'deepseek-v4.1-flash-1017',
  'deepseek-v4.1-flash-1214',
};
const _dashScopeExternal = {'glm-5.2', 'glm-5.3', 'kimi-k3', 'kimi-k3.1-pro'};
final _qwenModels = RegExp(
  r'^qwen(?:3\.5-(?:plus|flash|397b-a17b|122b-a10b|35b-a3b|27b)'
  r'|3\.6-(?:plus|flash|35b-a3b|27b|max-preview)|3\.7-(?:plus|flash|max)'
  r'|3\.8-(?:flash|27b)|4-max)(?:-\d{4}-\d{2}-\d{2})?$',
);
final _qwenLegacy = RegExp(
  r'^qwen-(?:plus|flash|max)(?:-latest|-\d{4}-\d{2}-\d{2})?$',
);
const _glmModels = {
  'glm-4-air',
  'glm-4.5',
  'glm-4.5-air',
  'glm-4.6',
  'glm-4.7',
  'glm-5',
  'glm-5.1',
  'glm-5.2',
  'glm-5.3',
  'glm-5.4',
};
const _doubaoModels = {
  'doubao-seed-1-6-250615',
  'doubao-seed-1-8-251228',
  'doubao-seed-2-0-pro-260215',
  'doubao-seed-2-0-lite-260215',
  'doubao-seed-2-0-mini-260215',
  'doubao-seed-2-2-turbo-261215',
};
final _vertexPath = RegExp(
  r'^/v1(?:beta1)?/projects/[a-z0-9-]+/locations/([a-z0-9-]+)/endpoints/openapi/chat/completions$',
);
const _geminiModels = {
  'google/gemini-2.5-pro',
  'google/gemini-2.5-flash',
  'google/gemini-3-flash-preview',
  'google/gemini-3.1-pro-preview',
  'google/gemini-3.1-flash-lite',
  'google/gemini-3.5-flash',
  'google/gemini-3.5-flash-lite',
  'google/gemini-3.6-flash',
  'google/gemini-3.7-flash',
  'google/gemini-3.8-flash',
  'google/gemini-argon',
  'google/gemini-carbon',
  'google/gemini-helium',
  'google/gemini-hydrogen',
  'google/gemini-neon',
};

bool isWebSearchToolConflict(AiProviderException error) {
  if (error.code != 'http' ||
      !RegExp(r'^HTTP (400|422)\b').hasMatch(error.message)) {
    return false;
  }
  final reason = error.message.toLowerCase();
  return RegExp(
        r'web[_ ]search|enable_search|google[_ ]search|联网搜索',
      ).hasMatch(reason) &&
      RegExp(
        r'function|other tools|custom tools|client tools|自定义工具|函数调用',
      ).hasMatch(reason) &&
      RegExp(
        r'cannot|can.t|not supported|incompatible|together|combination|simultaneous|不支持|不兼容|不能同时',
      ).hasMatch(reason);
}

// The history model has one JSON output list. Keep non-Responses payloads
// tagged so that an endpoint change cannot turn them into input items.
const _searchTurn = '_native_search_turn';

Map<String, Object?> webSearchTurn(AiProviderConfig config, Map message) => {
  'type': _searchTurn,
  'endpoint': config.endpointIdentity,
  'model': config.model.trim(),
  'content': message['content'],
  if (config.protocol == AiProviderProtocol.chatCompletions) ...{
    'server_tool_calls': ?message['server_tool_calls'],
    'annotations': ?message['annotations'],
    'reasoning_content': ?message['reasoning_content'],
  },
};

bool isWebSearchTurn(AiProviderMessage message) =>
    message.responsesOutput.firstOrNull?['type'] == _searchTurn;

Map<String, Object?>? webSearchHistory(
  AiProviderConfig config,
  AiProviderMessage message,
) {
  if (message.role != AiProviderRole.assistant || !isWebSearchTurn(message)) {
    return null;
  }
  final turn = message.responsesOutput.first;
  return turn['endpoint'] == config.endpointIdentity &&
          turn['model'] == config.model.trim()
      ? turn
      : null;
}

bool hasWebSearchBlocks(List blocks) => blocks.whereType<Map>().any(
  (block) =>
      const {
        'server_tool_use',
        'web_search_tool_result',
        'web_fetch_tool_result',
      }.contains(block['type']) ||
      block['type'] == 'text' &&
          block['citations'] is List &&
          (block['citations'] as List).isNotEmpty,
);

/// URLs supplied in citation or search-result metadata for this completion.
/// Plain model-authored links alone cannot confirm that a search occurred.
List<String> nativeWebSearchSources(AiProviderReply reply) =>
    reply.webSearchSources;

class ProviderWebCitations {
  final _urls = <String>{};
  final _queries = <String>{};
  List<String> get queries => List.unmodifiable(_queries);

  void action(Object? input) {
    if (input is! Map) return;
    final values = input['queries'];
    for (final query in values is List ? values : [input['query']]) {
      if (query is String && query.trim().isNotEmpty && _queries.length < 20) {
        _queries.add(String.fromCharCodes(query.trim().runes.take(512)));
      }
    }
    sources(input['sources']);
    if (input['page'] case final Map page) sources([page]);
  }
  final _details = <String,Map<String,String>>{};
  bool imageSearchVerified = false;
  List<Map<String,String>> get results => [
    for (final url in _urls) {'url':url, ...?_details[url]},
  ];

  void observeKind(Object? kind) {
    if (kind == 'image_search' || kind == 'deep_image_search') {
      imageSearchVerified = true;
      observed = true;
    }
  }
  bool _completed = false;
  bool failed = false;
  bool observed = false;
  bool get verified => _completed || _urls.isNotEmpty || observed && !failed;
  List<String> get urls => List.unmodifiable(_urls);
  final _numbers = <String, int>{};
  final _sources = <String, String>{};
  final _indexed = <int, String>{};
  int _sourceIndex = 0;
  bool _inline = false;

  void call(Map call) {
    if (call['status'] == 'failed' || call['error'] != null) {
      failed = true;
      return;
    }
    if (call['status'] == 'completed') {
      _completed = true;
      observeKind(call['kind']);
    }
    action(call['action']);
    sources(call['sources']);
    if (call['page'] case final Map page) sources([page]);
    final operation = call['action'];
    if (call['status'] == 'completed' && operation is Map &&
        const {'open_page','read_link','find_in_page'}.contains(operation['type'])) {
      final page = call['page'] ?? operation['page'];
      pageRead((page is Map ? page['url'] : null) ?? operation['url']);
    }
  }

  void pageRead(Object? link) {
    final url = _url(link);
    if (url == null || !_urls.contains(url)) return;
    _details.putIfAbsent(url, () => {})['read'] = 'completed';
  }

  bool get hasReadPage => _details.values.any((row) => row['read'] == 'completed');

  // Count actual executions only. Qwen's x_tools.*.count tracks intent.
  void usage(ProviderWebSearch provider, Map data) {
    final usage = data['usage'];
    final tools = usage is Map ? usage['tool_usage'] : null;
    final server = usage is Map ? usage['server_tool_use'] : null;
    if (provider == ProviderWebSearch.deepSeekFlash && server is Map &&
        server['tool_image_search'] is int && server['tool_image_search'] > 0) {
      observeKind('image_search');
    }
    final top = data['tool_usage'];
    final search = top is Map ? top['web_search'] : null;
    final count = switch (provider) {
      ProviderWebSearch.tokenHub when tools is Map => tools['web_search_call'],
      ProviderWebSearch.doubao when tools is Map => tools['web_search'],
      ProviderWebSearch.deepSeekFlash when server is Map =>
        server['tool_search'],
      ProviderWebSearch.qwen when search is Map => search['num_requests'],
      _ => null,
    };
    if (count is int && count > 0) observed = true;
  }

  String? _url(Object? value) {
    if (value is! String ||
        value.length > 8192 ||
        RegExp(r'[\x00-\x20\\<>\x7f]').hasMatch(value)) {
      return null;
    }
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !const {'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    final url = uri.toString().replaceAll('(', '%28').replaceAll(')', '%29');
    if (_urls.length < 256) _urls.add(url);
    return url;
  }

  void sources(Object? items, {bool numbered = false}) {
    if (items is! List) return;
    for (final item in items) {
      if (_sourceIndex >= 256) break;
      _sourceIndex++;
      final url = _url(item is Map ? item['url'] ?? item['link'] : item);
      if (url == null) continue;
      if (item is Map && _urls.contains(url)) {
        final data = _details.putIfAbsent(url, () => {});
        void copy(String key, Object? raw, int max) {
          if (raw is String && raw.trim().isNotEmpty) {
            data[key] = String.fromCharCodes(raw.runes.take(max)).trim();
          }
        }
        copy('title', item['title'] ?? item['name'], 200);
        copy('date', item['published_at'] ?? item['date'], 80);
        copy('snippet', item['snippet'], 1000);
        final image = item['image_url'];
        if (image is String && image.length <= 8192) {
          final uri = Uri.tryParse(image);
          if (uri != null && {'https','http'}.contains(uri.scheme) &&
              uri.host.isNotEmpty && uri.userInfo.isEmpty) {
            data['imageUrl'] = image;
          }
        }
      }
      if (numbered) {
        final index = item is Map && item['index'] is int
            ? item['index'] as int
            : _sourceIndex;
        _indexed[index] = url;
      }
      if (_sources.length >= 10) continue;
      final host = Uri.parse(url).host;
      final title = item is Map ? item['title'] ?? item['name'] : null;
      final label =
          title is String &&
              title.trim().isNotEmpty &&
              title.length <= 120 &&
              !RegExp(r'[\x00-\x1f<>\[\]\\\x60*_~|]').hasMatch(title)
          ? title.trim()
          : host;
      _sources.putIfAbsent(url, () => label);
    }
  }

  String annotate(String text, Object? annotations) {
    if (text.isEmpty || annotations is! List || annotations.isEmpty) {
      return text;
    }
    final links = <int, Set<String>>{};
    final replaceFrom = <int, int>{};
    // DeepSeek uses Unicode code points, while Dart string offsets use UTF-16.
    final runes = text.runes.toList();
    for (final annotation in annotations.whereType<Map>()) {
      final type = annotation['type'];
      if (type != 'url_citation' && type != 'web_search_result_location') {
        continue;
      }
      final citation = annotation['url_citation'] is Map
          ? annotation['url_citation'] as Map
          : annotation;
      final url = _url(citation['url']);
      if (url == null) continue;
      if (text.contains(']($url)') || text.contains('](${citation['url']})')) {
        _inline = true;
        continue;
      }
      if (citation['index'] case final int index
          when citation['end_index'] == null) {
        _indexed[index] = url;
        sources([citation]);
        continue;
      }
      final start = citation['start_index'];
      final end = citation['end_index'];
      final offset = type == 'web_search_result_location' ? runes.length : end;
      if (offset is! int ||
          offset <= 0 ||
          offset > runes.length ||
          start is int && (start < 0 || start > offset)) {
        sources([citation]);
        continue;
      }
      if (start is int && start < offset && offset - start <= 150) {
        final marker = String.fromCharCodes(runes, start, offset);
        if (RegExp(
          r'^(?:\uE200cite[^\uE201]*\uE201|【\d+†[^】]+】|\[\d+\])$',
        ).hasMatch(marker)) {
          replaceFrom[offset] = start;
        }
      }
      (links[offset] ??= {}).add(url);
    }
    if (links.isEmpty) return text;
    _inline = true;
    final result = StringBuffer();
    var cursor = 0;
    for (final offset in links.keys.toList()..sort()) {
      final start = replaceFrom[offset] ?? offset;
      result.write(
        String.fromCharCodes(runes, cursor, start < cursor ? offset : start),
      );
      for (final url in links[offset]!) {
        final index = _numbers.putIfAbsent(url, () => _numbers.length + 1);
        result.write(' [$index]($url)');
      }
      cursor = offset;
    }
    result.write(String.fromCharCodes(runes, cursor));
    return result.toString();
  }

  String finish(String text) {
    if (_indexed.isNotEmpty) {
      text = text.replaceAllMapped(RegExp(r'(?<![!\[])\[(\d+)\](?![\[(])'), (
        match,
      ) {
        final url = _indexed[int.tryParse(match[1]!)];
        if (url == null) return match[0]!;
        _inline = true;
        return '${match[0]}($url)';
      });
    }
    if (_inline || _sources.isEmpty || text.trim().isEmpty) return text;
    final links = [
      for (final entry in _sources.entries)
        if (!text.contains('](${entry.key})'))
          '- [${entry.value}](${entry.key})',
    ];
    return links.isEmpty ? text : '$text\n\n${links.join('\n')}';
  }
}

Map<String, Object?> chatWebSearchHistory(
  AiProviderConfig config,
  AiProviderMessage message,
) {
  final turn = webSearchHistory(config, message);
  if (turn == null) return const {};
  return {
    'content': turn['content'],
    'reasoning_content': ?turn['reasoning_content'],
    'server_tool_calls': ?turn['server_tool_calls'],
    'annotations': ?turn['annotations'],
  };
}

List<Map<String, Object?>>? messagesWebSearchHistory(
  AiProviderConfig config,
  AiProviderMessage message,
) {
  final content = webSearchHistory(config, message)?['content'];
  if (content is! List) return null;
  final calls = {for (final call in message.toolCalls) call.id: call};
  final blocks = <Map<String, Object?>>[];
  for (final block in content.whereType<Map>()) {
    final copy = Map<String, Object?>.from(block);
    if (copy['type'] == 'tool_use') {
      final call = calls.remove(copy['id']);
      if (call == null) return null;
      copy['name'] = aiCanonicalToolName(call.name);
    }
    blocks.add(copy);
  }
  return calls.isEmpty && blocks.isNotEmpty ? blocks : null;
}

Iterable<Map<String, Object?>> responseWebSearchHistory(
  AiProviderMessage message,
  bool searchEnabled,
) sync* {
  for (final item in message.responsesOutput) {
    if (!searchEnabled && item['type'] == 'web_search_call') continue;
    if (!searchEnabled &&
        item['type'] == 'message' &&
        item['content'] is List) {
      yield {
        ...item,
        'content': [
          for (final part in item['content'] as List)
            if (part is Map && part['annotations'] is List)
              {
                ...part,
                'annotations': [
                  for (final annotation in part['annotations'] as List)
                    if (annotation is! Map ||
                        annotation['type'] != 'url_citation')
                      annotation,
                ],
              }
            else
              part,
        ],
      };
    } else {
      yield item;
    }
  }
}
