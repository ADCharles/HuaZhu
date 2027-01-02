import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:huazhu/features/ai/provider_client.dart';
import 'package:huazhu/features/ai/provider_models.dart';
import 'package:huazhu/features/ai/provider_web_search.dart';

import 'ai_chat_support.dart';

const _chat = AiProviderProtocol.chatCompletions;
const _responses = AiProviderProtocol.responses;
const _messages = AiProviderProtocol.anthropicMessages;
const _deep = 'https://api.deepseek.com';
const _openAI = 'https://api.openai.com/v1';
const _claude = 'https://api.anthropic.com';
const _hub = 'https://tokenhub.tencentmaas.com/v1';
const _qwen = 'https://dashscope.aliyuncs.com/compatible-mode/v1';
const _router = 'https://openrouter.ai/api/v1';
const _ark = 'https://ark.cn-beijing.volces.com/api/v3';
const _vertex =
    'https://aiplatform.googleapis.com/v1/projects/sample/locations/global/endpoints/openapi';
const _url = 'https://example.org/report';
const _local = <Map<String, Object?>>[
  {
    'name': 'huazhu_get_status',
    'description': '状态',
    'inputSchema': {'type': 'object', 'properties': {}},
  },
];
const _question = AiProviderMessage(role: AiProviderRole.user, text: '查询');
const _result = AiProviderMessage(
  role: AiProviderRole.tool,
  toolCallId: 'fn',
  text: '{}',
);

AiProviderConfig _config(
  AiProviderProtocol protocol,
  String base,
  String model,
) => configFor(
  protocol,
).copyWith(baseUrl: base, model: model, nativeWebSearch: true);

class _Server {
  _Server([this.responses = const []]);
  final List<Object> responses;
  final requests = <Map>[];
  final destinations = <Uri>[];
  final texts = <String>[];
  final progress = <AiProviderToolProgress>[];

  Future<AiProviderReply> send(
    AiProviderConfig config, {
    List<Map<String, Object?>> tools = _local,
    bool allowToolCalls = true,
    List<AiProviderMessage> messages = const [_question],
  }) {
    final transport = MockClient((request) async {
      final index = requests.length;
      destinations.add(request.url);
      requests.add(jsonDecode(utf8.decode(request.bodyBytes)) as Map);
      final reply = index < responses.length
          ? responses[index]
          : replyFor(config.protocol, text: '完成');
      if (reply is http.Response) return reply;
      if (reply is String) {
        return http.Response.bytes(
          utf8.encode(reply),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }
      return jsonResponse(reply);
    });
    return AiProviderClient(
      clientFactory: () => transport,
      maxRetries: 0,
    ).complete(
      config: config,
      system: '查询',
      messages: messages,
      tools: tools,
      allowToolCalls: allowToolCalls,
      cancellation: AiChatCancellation(),
      onText: texts.add,
      onToolProgress: progress.add,
      stableContext: true,
    );
  }
}

AiProviderMessage _roundTrip(AiProviderReply reply) =>
    AiProviderMessage.fromJson(
      jsonDecode(jsonEncode(reply.toMessage().toJson())) as Map,
    );

String _events(List<Object> chunks) => chunks.map(sseEvent).join();

void main() {
  test(
    'capability is independent of per-request opt-in, keys and tool gating',
    () async {
      const config = AiProviderConfig(
        protocol: _responses,
        baseUrl: _openAI,
        model: 'gpt-5.4',
      );
      expect(nativeWebSearchProvider(config), 'OpenAI');
      expect(config.nativeWebSearch, isFalse);
      final server = _Server();
      final off = config.withKey(testKey);
      final on = off.copyWith(nativeWebSearch: true);
      await server.send(off);
      await server.send(on);
      await server.send(on, allowToolCalls: false);
      await server.send(off);
      expect(
        (server.requests.first['tools'] as List).single['type'],
        'function',
      );
      expect(server.requests[1]['tools'].last, {'type': 'web_search'});
      expect(server.requests[2]['tools'], server.requests.first['tools']);
      expect(server.requests[2]['tool_choice'], 'none');
      expect(server.requests.last, server.requests.first);
      expect(on.toPreferences(), isNot(contains('nativeWebSearch')));
      expect(_local, hasLength(1));
    },
  );

  test(
    'untrusted hosts, paths, wrong protocols and unsupported models stay ordinary',
    () async {
      for (final config in [
        for (final base in [
          '',
          'http://api.openai.com/v1',
          'https://api.openai.com:7443/v1',
          'https://api.openai.com.proxy.invalid/v1',
          'https://api.openai.com@proxy.invalid/v1',
          'https://api.openai.com/proxy/v1',
          '$_openAI?route=other',
          '$_openAI#other',
          'https://api.x.ai/v1',
        ])
          _config(_responses, base, 'gpt-5.4'),
        _config(_chat, _openAI, 'gpt-5.4'),
        _config(_responses, _openAI, 'gpt-5.4-fake'),
        _config(_responses, _openAI, 'text-embedding-3-large'),
        _config(_responses, _openAI, 'gpt-4.1-nano'),
        _config(_chat, _deep, 'deepseek-v4-pro'),
        _config(_responses, _deep, 'deepseek-chat'),
        _config(_chat, 'https://api.x.ai/v1', 'grok-4.7'),
        _config(_messages, _claude, 'some-claude-opus-4-6'),
        _config(_responses, _qwen, 'qwen-max'),
        _config(_chat, _qwen, 'qwen3.5-omni-flash'),
        _config(
          _chat,
          'https://not-a-region.maas.aliyuncs.com/compatible-mode/v1',
          'qwen-plus',
        ),
        _config(
          _chat,
          'https://generativelanguage.googleapis.com/v1beta/openai',
          'gemini-2.5-flash',
        ),
        _config(_chat, _vertex, 'google/gemini-2.5-flash-image'),
        _config(_responses, _hub, 'deepseek-v4-pro'),
        _config(_messages, _hub, 'hy4'),
        _config(_chat, _hub, 'deepseek/deepseek-flash'),
        _config(_messages, _router, 'openai/gpt-5.4'),
        _config(_chat, _router, 'openai/text-embedding-3-small'),
        _config(_chat, _router, 'unknown'),
      ]) {
        expect(
          nativeWebSearchProvider(config),
          isNull,
          reason: '${config.baseUrl} ${config.model}',
        );
      }
      final server = _Server();
      await server.send(
        _config(_responses, 'https://proxy.invalid/v1', 'custom'),
        tools: [],
      );
      expect(server.requests.single.containsKey('tools'), isFalse);
    },
  );

  for (final (protocol, url, model, type) in [
    (_responses, _openAI, 'gpt-4.1-mini', 'web_search'),
    (_responses, _openAI, 'gpt-6.3-astra', 'web_search'),
    (
      _responses,
      'https://api.x.ai/v1',
      'grok-4-1-fast-reasoning',
      'web_search',
    ),
    (_responses, 'https://api.grok.com/v1', 'grok-4.7', 'web_search'),
    (_chat, _deep, 'deepseek-flash', 'deepseek_web_search'),
    (
      _responses,
      '$_deep/v1/responses',
      'deepseek-v4-flash',
      'deepseek_web_search',
    ),
    (_messages, _deep, 'deepseek-flash', 'deepseek_web_search'),
    (_responses, _deep, 'deepseek-v4-pro', 'web_search'),
    (_messages, _deep, 'deepseek-v4-pro', 'web_search_20250305'),
    (_messages, _claude, 'claude-sonnet-4-6', 'web_search_20250305'),
    (_responses, _qwen, 'qwen-plus', 'web_search'),
    (
      _messages,
      'https://ws-demo.cn-beijing.maas.aliyuncs.com/apps/anthropic/v1',
      'qwen3.6-plus',
      'web_search_20250305',
    ),
    (_responses, 'https://api.moonshot.cn/v1', 'kimi-k3.1-pro', 'web_search'),
    (_responses, 'https://open.bigmodel.cn/api/v1', 'glm-5.4', 'web_search'),
    (_chat, 'https://open.bigmodel.cn/api/paas/v4', 'glm-4-air', 'web_search'),
    (_chat, 'https://api.z.ai/api/paas/v4', 'glm-4.7', 'web_search'),
    (_responses, _ark, 'doubao-seed-2-2-turbo-261215', 'web_search'),
    (_responses, _hub, 'hy4-flash', 'web_search'),
    (_messages, _hub, 'deepseek-v4-pro', 'web_search_20250305'),
    (_responses, _hub, 'deepseek/deepseek-flash', 'deepseek_web_search'),
    (_messages, _hub, 'deepseek/deepseek-v4-pro-0813', 'web_search_20250305'),
    (_responses, _router, 'google/gemini-2.5-flash', 'openrouter:web_search'),
    (_chat, _router, 'openai/gpt-5.4', 'openrouter:web_search'),
  ]) {
    test(
      '${protocol.name} $url $model keeps local functions and declares $type',
      () async {
        final config = _config(protocol, url, model);
        final server = _Server();
        await server.send(config);
        final body = server.requests.single;
        final tools = body['tools'] as List;
        expect(body['model'], model);
        expect(tools, hasLength(2));
        expect(
          protocol == _chat
              ? tools.first['function']['name']
              : tools.first['name'],
          'get_status',
        );
        expect(tools.last['type'], type);
        if (protocol == _messages) {
          expect(
            tools.last['name'],
            type == 'deepseek_web_search' ? type : 'web_search',
          );
          expect(tools.last.containsKey('input_schema'), isFalse);
        }
        if (type == 'openrouter:web_search') {
          expect(tools.last, {'type': type});
          expect(body.containsKey('plugins'), isFalse);
          expect(jsonEncode(body), isNot(contains('allow_uncapped_native')));
        }
        if (model == 'kimi-k3.1-pro') {
          expect(body['include'], ['web_search_call.action.sources']);
        }
        if (model == 'gpt-6.3-astra') {
          expect(body.containsKey('reasoning'), isFalse);
        }
        if (model.startsWith('glm-') && protocol == _chat) {
          expect(tools.last['web_search']['enable'], isTrue);
          expect(tools.last['web_search']['search_result'], isTrue);
        }
      },
    );
  }

  for (final (url, model) in [
    (_openAI, 'gpt-5-search-api'),
    (_ark, 'doubao-seed-2-2-turbo-261215'),
    (_vertex, 'google/gemini-2.5-flash'),
  ]) {
    test('$model advertises only the standalone Chat search request', () async {
      final config = _config(_chat, url, model);
      expect(nativeWebSearchProvider(config), isNotNull);
      expect(
        ProviderWebSearch.forRequest(config, _local, allowToolCalls: true),
        isNull,
      );
      expect(
        ProviderWebSearch.forRequest(config, [], allowToolCalls: true),
        isNotNull,
      );
      final server = _Server();
      await server.send(config);
      await server.send(config, tools: []);
      await server.send(config, tools: [], allowToolCalls: false);
      expect(server.requests.first.containsKey('web_search_options'), isFalse);
      expect(server.requests.first['tools'].single['type'], 'function');
      expect(server.requests[1]['web_search_options'], isEmpty);
      expect(server.requests[1].containsKey('tools'), isFalse);
      expect(server.requests[1]['model'], model);
      expect(server.requests.last.containsKey('web_search_options'), isFalse);
    });
  }

  test('Qwen Chat only sets enable_search and preserves functions', () async {
    final server = _Server();
    await server.send(_config(_chat, _qwen, 'qwen-plus'));
    final body = server.requests.single;
    expect(body['enable_search'], true);
    expect(body['tools'].single['type'], 'function');
    expect(body.containsKey('web_search_options'), false);
  });

  test(
    'mixed-tool rejection reaches the search router without dropping search',
    () async {
      final config = _config(_chat, _deep, 'deepseek-flash');
      final error = jsonResponse({
        'error': {
          'message':
              'tools: other tools cannot be used together with deepseek_web_search',
        },
      }, statusCode: 400);
      final server = _Server([error]);
      await expectLater(
        server.send(config),
        throwsA(isA<AiProviderException>()),
      );
      expect(server.requests, hasLength(1));
      await server.send(config);
      expect(server.requests.last['tools'].last['type'], 'deepseek_web_search');
      final rejected = _Server([
        jsonResponse({
          'error': {'message': 'web_search is not enabled for this org'},
        }, statusCode: 400),
      ]);
      await expectLater(
        rejected.send(config),
        throwsA(isA<AiProviderException>()),
      );
      expect(rejected.requests, hasLength(1));
    },
  );

  test(
    'relay matching is protocol-specific, manual settings win, no target is changed',
    () async {
      const relay = 'https://gateway.invalid/tenant/v1';
      for (final (model, provider) in [
        ('openai/gpt-5.4', ProviderWebSearch.openAI),
        ('OpenAI:GPT-5.4-2026-03-05-high', ProviderWebSearch.openAI),
        ('chatgpt-4o-latest', ProviderWebSearch.openAI),
        ('gpt-5-mini', ProviderWebSearch.openAI),
        ('grok-4', ProviderWebSearch.grok),
        ('x-ai/grok-4.1-fast-reasoning', ProviderWebSearch.grok),
        ('xAI/grok-4.20-0309-non-reasoning', ProviderWebSearch.grok),
        ('grok-4.7:thinking', ProviderWebSearch.grok),
      ]) {
        final config = _config(_responses, relay, model);
        expect(ProviderWebSearch.match(config), provider, reason: model);
        expect(
          ProviderWebSearch.match(config.copyWith(protocol: _chat)),
          isNull,
        );
        final server = _Server();
        await server.send(config.copyWith(nativeWebSearch: false));
        await server.send(config);
        expect(server.destinations, [config.endpoint, config.endpoint]);
        expect(server.requests.last['model'], model);
        expect(server.requests.first['tools'], hasLength(1));
        expect(server.requests.last['tools'].last, {'type': 'web_search'});
      }
      for (final model in [
        'not-gpt-5.4',
        'gpt-5.4-audio',
        'grok-4-vision',
        'gpt-4.1-nano',
        'openai/grok-4',
        'custom',
      ]) {
        expect(
          nativeWebSearchProvider(_config(_responses, relay, model)),
          isNull,
        );
      }
      for (final protocol in AiProviderProtocol.values) {
        final compatible = ProviderWebSearch.compatible(protocol);
        for (final provider in ProviderWebSearch.values) {
          final manual = _config(
            protocol,
            relay,
            'custom',
          ).copyWith(nativeSearchAdapter: provider.name);
          expect(
            ProviderWebSearch.match(manual),
            compatible.contains(provider) ? provider : null,
          );
        }
      }
      final custom = _config(
        _responses,
        relay,
        'custom',
      ).copyWith(nativeSearchAdapter: 'grok');
      final server = _Server();
      await server.send(custom);
      expect(server.destinations.single, custom.endpoint);
      expect(server.requests.single['model'], 'custom');
      expect(server.requests.single['tools'].last, {'type': 'web_search'});
      for (final adapter in ['anthropic', 'unknown', '']) {
        expect(
          nativeWebSearchProvider(
            _config(
              _responses,
              relay,
              'grok-4',
            ).copyWith(nativeSearchAdapter: adapter),
          ),
          isNull,
        );
      }
      expect(
        ProviderWebSearch.compatible(_chat),
        isNot(contains(ProviderWebSearch.grok)),
      );
    },
  );

  test('截断标记下保留完整工具调用，不将半句搜索说明当成完成', () async {
    final config = _config(_responses, _openAI, 'gpt-4.1-mini');
    expect(
      ProviderWebSearch.forRequest(config, _local, allowToolCalls: true),
      ProviderWebSearch.openAI,
    );
    final partial = {
      ...replyFor(_responses, text: '准备查看原文'),
      'status': 'incomplete',
    };
    await expectLater(
      _Server([partial]).send(config),
      throwsA(
        isA<AiProviderException>().having((e) => e.code, 'code', 'incomplete'),
      ),
    );
    final call = {
      ...replyFor(_responses, text: '正在读取', tool: 'huazhu_get_status'),
      'status': 'incomplete',
    };
    expect(
      (await _Server([call]).send(config)).toolCalls.single.name,
      'huazhu_get_status',
    );
    final dsml = replyFor(
      _chat,
      text:
          '<｜DSML｜calls><｜DSML｜invoke name="huazhu_get_status">'
          '</｜DSML｜invoke></｜DSML｜calls>',
    );
    (dsml['choices'] as List).single['finish_reason'] = 'tool_calls';
    final relay = await _Server([
      dsml,
    ]).send(_config(_chat, _deep, 'deepseek-flash'));
    expect(relay.toolCalls.single.name, 'huazhu_get_status');
  });

  test('正文只按服务端阅读结果确认，保留中转仅转发的完成事件', () async {
    final config = _config(
      _chat,
      _deep,
      'deepseek-flash',
    ).copyWith(streaming: true, nativeReadLinks: true);
    const completed = {
      'type': 'deepseek_read_url',
      'kind': 'read_link',
      'action': {'type': 'read_link', 'url': _url},
      'page': {'url': _url, 'title': '原始通知'},
      'status': 'completed',
    };
    String response({Map? event, Map? finalCall, String reason = 'stop'}) =>
        _events([
          if (event != null)
            {
              'choices': [
                {
                  'server_tool_event': {
                    'type': 'call_completed',
                    'call': event,
                  },
                },
              ],
            },
          {
            'choices': [
              {
                'delta': {'content': '我会打开结果正文核实。'},
              },
            ],
          },
          {
            'choices': [
              {
                'finish_reason': reason,
                'delta': {
                  if (finalCall != null)
                    'server_tool_calls': [
                      {
                        'calls': [finalCall],
                      },
                    ],
                },
              },
            ],
          },
          '[DONE]',
        ]);
    final confirmed = await _Server([response(event: completed)]).send(config);
    expect(confirmed.searchResults.single['read'], 'completed');
    expect(confirmed.searchResults.single['url'], _url);
    expect(confirmed.responsesOutput, isEmpty);
    for (final item in [
      (response(), 'web_search'),
      (
        response(
          event: completed,
          finalCall: {...completed, 'status': 'failed'},
        ),
        'web_search',
      ),
      (response(event: completed, reason: 'length'), 'incomplete'),
      (response(reason: 'tool_calls'), 'tool_format'),
    ]) {
      final server = _Server([item.$1]);
      await expectLater(
        server.send(config),
        throwsA(
          isA<AiProviderException>().having((e) => e.code, 'code', item.$2),
        ),
      );
      expect(server.requests, hasLength(1));
    }
    final normal = await _Server([
      response(),
    ]).send(config.copyWith(nativeReadLinks: false));
    expect(normal.text, '我会打开结果正文核实。');
    expect(normal.webSearchVerified, isFalse);
  });

  test(
    'DeepSeek Chat replays native steps and final reasoning without duplicating citations',
    () async {
      final config = _config(
        _chat,
        _deep,
        'deepseek-flash',
      ).copyWith(streaming: true);
      final steps = [
        {
          'index': 0,
          'reasoning_content': '先查',
          'calls': [
            {
              'type': 'deepseek_web_search',
              'id': 'srv',
              'status': 'completed',
              'kind': 'deep_search',
              'action': {
                'type': 'search',
                'queries': ['天气'],
              },
              'sources': [
                {'url': _url, 'snippet': 'hidden'},
              ],
            },
          ],
        },
      ];
      const annotations = [
        {
          'type': 'url_citation',
          'url_citation': {'url': _url, 'start_index': 1, 'end_index': 3},
        },
      ];
      final server = _Server([
        _events([
          {
            'choices': [
              {
                'delta': {'reasoning_content': '先查'},
              },
            ],
          },
          {
            'choices': [
              {
                'delta': {},
                'server_tool_event': {'type': 'step_reasoning_done', 'step': 0},
              },
            ],
          },
          {
            'choices': [
              {
                'server_tool_event': {
                  'type': 'call_started',
                  'call': {'type': 'deepseek_web_search'},
                },
              },
            ],
          },
          {
            'choices': [
              {
                'delta': {'reasoning_content': '再答'},
              },
            ],
          },
          {
            'choices': [
              {
                'delta': {'content': '🌸今日晴'},
              },
            ],
          },
          {
            'choices': [
              {
                'delta': {
                  'annotations': annotations,
                  'server_tool_calls': steps,
                },
                'finish_reason': 'stop',
              },
            ],
          },
          '[DONE]',
        ]),
      ]);
      final reply = await server.send(config);
      expect(reply.text, '🌸今日 [1]($_url)晴');
      expect(reply.reasoning, '先查\n再答');
      expect(reply.toolCalls, isEmpty);
      expect(server.progress, isEmpty);
      expect(server.texts.last, reply.text);
      expect(reply.webSearchVerified, true);
      expect(nativeWebSearchSources(reply), [_url]);
      final history = [_question, _roundTrip(reply), _question];
      final next = await server.send(config, messages: history);
      final assistant = server.requests.last['messages'][2];
      expect(assistant['server_tool_calls'], steps);
      expect(assistant['reasoning_content'], '再答');
      expect(assistant['content'], '🌸今日晴');
      expect(assistant['annotations'], annotations);
      expect(next.webSearchVerified, false);
      await server.send(
        config.copyWith(nativeWebSearch: false),
        messages: history,
      );
      expect(
        jsonEncode(server.requests.last),
        isNot(contains('server_tool_calls')),
      );
      await server.send(
        _config(_responses, _openAI, 'gpt-5.4'),
        messages: history,
      );
      expect(
        jsonEncode(server.requests.last),
        isNot(contains('_native_search_turn')),
      );
    },
  );

  test(
    'Responses SSE merges per-part annotations and never sends hosted calls to the client',
    () async {
      final config = _config(
        _responses,
        _openAI,
        'gpt-5.4',
      ).copyWith(streaming: true);
      const item = {
        'type': 'web_search_call',
        'id': 'ws_1',
        'status': 'completed',
        'action': {'type': 'search', 'query': '天气'},
      };
      const call = {
        'type': 'function_call',
        'id': 'fn_1',
        'call_id': 'fn',
        'name': 'get_status',
        'arguments': '{}',
      };
      const annotation = {
        'type': 'url_citation',
        'url': _url,
        'start_index': 0,
        'end_index': 3,
      };
      final server = _Server([
        _events([
          {
            'type': 'response.output_item.added',
            'output_index': 0,
            'item': item,
          },
          {
            'type': 'response.web_search_call.completed',
            'output_index': 0,
            'item_id': 'ws_1',
          },
          {
            'type': 'response.output_item.done',
            'output_index': 0,
            'item': item,
          },
          {
            'type': 'response.output_item.added',
            'output_index': 1,
            'item': {
              'id': 'msg',
              'type': 'message',
              'role': 'assistant',
              'content': [],
            },
          },
          {
            'type': 'response.output_text.delta',
            'output_index': 1,
            'content_index': 0,
            'delta': '🌸今日晴',
          },
          {
            'type': 'response.output_text.annotation.added',
            'item_id': 'msg',
            'content_index': 0,
            'annotation': annotation,
          },
          {
            'type': 'response.output_item.added',
            'output_index': 2,
            'item': call,
          },
          {
            'type': 'response.completed',
            'response': {'status': 'completed', 'output': []},
          },
        ]),
      ]);
      final reply = await server.send(config);
      expect(reply.toolCalls.single.name, 'huazhu_get_status');
      expect(server.progress.single.id, 'fn');
      expect(reply.webSearchVerified, isTrue);
      expect(reply.webSearchSources, [_url]);
      expect(reply.text, '🌸今日 [1]($_url)晴');
      expect(server.texts.last, reply.text);
      final history = [_question, _roundTrip(reply), _result];
      await server.send(config, messages: history);
      final input = server.requests.last['input'] as List;
      expect(input[1], item);
      expect(input[2]['content'].single['text'], '🌸今日晴');
      expect(input[2]['content'].single['annotations'], [annotation]);
      expect(input[3]['name'], 'get_status');
      expect(input[4]['type'], 'function_call_output');
      await server.send(
        config.copyWith(nativeWebSearch: false),
        messages: history,
      );
      expect(
        jsonEncode(server.requests.last),
        isNot(contains('web_search_call')),
      );
      expect(jsonEncode(server.requests.last), isNot(contains('url_citation')));
      expect(server.requests.last['input'].last['call_id'], 'fn');
    },
  );

  test(
    'only response metadata or completed hosted events verify a web search',
    () async {
      final config = _config(
        _responses,
        _openAI,
        'gpt-5.4',
      ).copyWith(streaming: true);
      final plain = replyFor(_responses, text: '已搜索 [新闻]($_url)');
      final server = _Server([
        plain,
        _events([
          {'type': 'response.web_search_call.searching', 'item_id': 'ws'},
          {'type': 'response.completed', 'response': plain},
        ]),
        _events([
          {'type': 'response.web_search_call.completed', 'item_id': 'ws'},
          {'type': 'response.completed', 'response': plain},
        ]),
        {
          'output': [
            {
              'type': 'web_search_call',
              'status': 'failed',
              'error': {'code': 'unavailable'},
            },
            ...(plain['output'] as List),
          ],
        },
        {
          'output': [
            {
              'type': 'function_call',
              'name': 'web_search',
              'arguments': '{}',
              'call_id': 'fn',
            },
          ],
        },
      ]);
      for (final confirmed in [false, false, true, false, false]) {
        final reply = await server.send(
          config,
          tools: [
            {..._local.first, 'name': 'web_search'},
          ],
        );
        expect(reply.webSearchVerified, confirmed);
        expect(nativeWebSearchSources(reply), isEmpty);
      }
    },
  );

  test(
    'Anthropic stream retains block order, encrypted indices and parallel client tool pairing',
    () async {
      final config = _config(
        _messages,
        _claude,
        'claude-sonnet-4-6',
      ).copyWith(streaming: true);
      Map start(int i, Map block) => {
        'type': 'content_block_start',
        'index': i,
        'content_block': block,
      };
      Map delta(int i, Map part) => {
        'type': 'content_block_delta',
        'index': i,
        'delta': part,
      };
      const citation = {
        'type': 'web_search_result_location',
        'url': _url,
        'title': '来源',
        'encrypted_index': 'opaque-index',
      };
      final server = _Server([
        _events([
          start(0, {'type': 'thinking', 'thinking': '检查', 'signature': 'sig'}),
          start(1, {
            'type': 'server_tool_use',
            'id': 'srv',
            'name': 'web_search',
            'input': {},
          }),
          delta(1, {'type': 'input_json_delta', 'partial_json': '{"query":'}),
          delta(1, {'type': 'input_json_delta', 'partial_json': '"天气"}'}),
          start(2, {
            'type': 'web_search_tool_result',
            'tool_use_id': 'srv',
            'content': [
              {
                'type': 'web_search_result',
                'url': _url,
                'encrypted_content': 'opaque-body',
              },
            ],
          }),
          start(3, {'type': 'text', 'text': ''}),
          delta(3, {'type': 'text_delta', 'text': '晴天'}),
          delta(3, {'type': 'citations_delta', 'citation': citation}),
          start(4, {'type': 'text', 'text': '。'}),
          start(5, {
            'type': 'tool_use',
            'id': 'fn',
            'name': 'get_status',
            'input': {},
          }),
          delta(5, {'type': 'input_json_delta', 'partial_json': '{"n":1}'}),
          {
            'type': 'message_delta',
            'delta': {'stop_reason': 'tool_use'},
          },
          {'type': 'message_stop'},
        ]),
      ]);
      final reply = await server.send(config);
      expect(reply.text, '晴天 [1]($_url)。');
      expect(server.texts.last, reply.text);
      expect(reply.webSearchVerified, isTrue);
      expect(reply.webSearchSources, [_url]);
      expect(reply.toolCalls.single.name, 'huazhu_get_status');
      expect(server.progress.single.id, 'fn');
      final history = [_question, _roundTrip(reply), _result];
      await server.send(config, messages: history);
      final turns = server.requests.last['messages'] as List;
      final blocks = turns[1]['content'] as List;
      expect(blocks.map((b) => b['type']), [
        'thinking',
        'server_tool_use',
        'web_search_tool_result',
        'text',
        'text',
        'tool_use',
      ]);
      expect(blocks[1]['input'], {'query': '天气'});
      expect(blocks[2]['content'].single['encrypted_content'], 'opaque-body');
      expect(blocks[3]['text'], '晴天');
      expect(blocks[3]['citations'].single, citation);
      expect(blocks[5]['input'], {'n': 1});
      expect(turns.last['content'].single['tool_use_id'], 'fn');
      await server.send(
        config.copyWith(nativeWebSearch: false),
        messages: history,
      );
      expect(jsonEncode(server.requests.last), isNot(contains('opaque-body')));
      expect(
        server.requests.last['messages'][1]['content'].first['signature'],
        'sig',
      );
    },
  );

  test(
    'pause_turn resends the same tools and the assistant content only, with bounded continuations',
    () async {
      final config = _config(_messages, _claude, 'claude-opus-4-6');
      const paused = {
        'stop_reason': 'pause_turn',
        'content': [
          {
            'type': 'server_tool_use',
            'id': 'srv',
            'name': 'web_search',
            'input': {'query': '天气'},
          },
        ],
        'usage': {'input_tokens': 10, 'output_tokens': 5},
      };
      final server = _Server([
        paused,
        {
          'stop_reason': 'end_turn',
          'usage': {'input_tokens': 5, 'output_tokens': 2},
          'content': [
            {
              'type': 'web_search_tool_result',
              'tool_use_id': 'srv',
              'content': [
                {'type': 'web_search_result', 'url': _url},
              ],
            },
            {'type': 'text', 'text': '晴天'},
          ],
        },
      ]);
      final reply = await server.send(config);
      expect(server.requests, hasLength(2));
      expect(server.requests.last['tools'], server.requests.first['tools']);
      expect(server.requests.last['messages'].last, {
        'role': 'assistant',
        'content': paused['content'],
      });
      expect(reply.usage.inputTokens, 15);
      expect(reply.usage.outputTokens, 7);
      expect(reply.text, contains(_url));
      final looping = _Server(List.filled(5, paused));
      await expectLater(
        looping.send(config),
        throwsA(
          isA<AiProviderException>().having(
            (e) => e.code,
            'code',
            'incomplete',
          ),
        ),
      );
      expect(looping.requests, hasLength(4));
    },
  );

  test(
    'TokenHub Chat, Responses and Messages convert numeric citations to clickable links',
    () async {
      const result = {'url': _url, 'index': 1, 'name': '新闻'};
      for (final protocol in AiProviderProtocol.values) {
        final config = _config(
          protocol,
          _hub,
          protocol == _messages ? 'glm-5.4' : 'hy3',
        );
        final server = _Server([
          switch (protocol) {
            _chat => {
              'choices': [
                {
                  'message': {
                    'content': '天气[1]。',
                    'search_results': [result],
                  },
                },
              ],
            },
            _responses => {
              'output': [
                {
                  'type': 'message',
                  'content': [
                    {
                      'type': 'output_text',
                      'text': '天气[1]。',
                      'annotations': [
                        {'type': 'url_citation', ...result},
                      ],
                    },
                  ],
                },
              ],
            },
            _messages => {
              'content': [
                {
                  'type': 'web_search_tool_result',
                  'content': [
                    {'type': 'web_search_result', 'url': _url},
                  ],
                },
                {'type': 'text', 'text': '天气[1]。'},
              ],
            },
          },
        ]);
        final reply = await server.send(config);
        if (protocol == _chat) {
          expect(server.requests.single['web_search_options'], {
            'enable': true,
          });
        }
        expect(reply.text, '天气[1]($_url)。');
        expect(reply.webSearchSources, [_url]);
        expect(reply.webSearchVerified, isTrue);
      }
    },
  );

  test(
    'Chat top-level GLM sources survive SSE and hosted tool records stay separate',
    () async {
      final server = _Server([
        _events([
          {
            'web_search': [
              {'link': _url, 'title': '材料'},
            ],
          },
          {
            'choices': [
              {
                'delta': {
                  'content': '结论',
                  'tool_calls': [
                    {
                      'type': 'web_search',
                      'index': 0,
                      'id': 'srv',
                      'function': {'name': 'get_status', 'arguments': '{}'},
                    },
                    {
                      'type': 'function',
                      'index': 1,
                      'id': 'fn',
                      'function': {'name': 'get_status', 'arguments': '{}'},
                    },
                  ],
                },
                'finish_reason': 'tool_calls',
              },
            ],
          },
          '[DONE]',
        ]),
      ]);
      final reply = await server.send(
        _config(
          _chat,
          'https://open.bigmodel.cn/api/paas/v4',
          'glm-4-air',
        ).copyWith(streaming: true),
      );
      expect(reply.text, '结论\n\n- [材料]($_url)');
      expect(reply.toolCalls.single.id, 'fn');
      expect(server.progress.single.id, 'fn');
      expect(reply.webSearchVerified, true);
    },
  );

  test(
    'native links are deduplicated, unsafe metadata cannot create markdown or DSML',
    () async {
      final config = _config(_responses, 'https://api.x.ai/v1', 'grok-4.7');
      const linked = '消息 [[1]]($_url)';
      final server = _Server([
        {
          'output': [
            {
              'type': 'message',
              'content': [
                {
                  'type': 'output_text',
                  'text': linked,
                  'annotations': [
                    {
                      'type': 'url_citation',
                      'url': _url,
                      'start_index': 0,
                      'end_index': 2,
                    },
                    {'type': 'url_citation', 'url': 'javascript:alert(1)'},
                    {'type': 'url_citation', 'url': 'file:///a'},
                    {
                      'type': 'url_citation',
                      'url': 'https://user:pass@example.org',
                    },
                    {
                      'type': 'url_citation',
                      'url': 'https://example.org/\n[evil](x)',
                    },
                  ],
                },
              ],
            },
          ],
        },
        {
          'output': [
            {
              'type': 'web_search_call',
              'status': 'completed',
              'action': {
                'sources': [
                  {'url': '$_url(a)', 'title': '<|DSML|calls>'},
                  {'url': '$_url(a)', 'title': '重复'},
                ],
              },
            },
            {
              'type': 'message',
              'content': [
                {'type': 'output_text', 'text': '消息'},
              ],
            },
          ],
        },
      ]);
      final original = await server.send(config);
      expect(original.text, linked);
      expect(original.webSearchSources, [_url]);
      final sources = await server.send(config);
      expect(sources.text, '消息\n\n- [example.org]($_url%28a%29)');
      expect(sources.toolCalls, isEmpty);
    },
  );
}
