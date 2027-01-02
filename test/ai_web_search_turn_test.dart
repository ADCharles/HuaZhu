import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:huazhu/features/ai/agent_instructions_store.dart';
import 'package:huazhu/features/ai/ai_bridge.dart';
import 'package:huazhu/features/ai/ai_chat_settings_port.dart';
import 'package:huazhu/features/ai/ai_privacy.dart';
import 'package:huazhu/features/ai/chat_controller.dart';
import 'package:huazhu/features/ai/chat_session_store.dart';
import 'package:huazhu/features/ai/chat_web_search.dart';
import 'package:huazhu/features/ai/provider_client.dart';
import 'package:huazhu/features/ai/provider_models.dart';
import 'package:huazhu/features/ai/provider_web_search.dart';
import 'package:huazhu/features/ai/web_search_client.dart';
import 'package:huazhu/features/ai/web_search_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ai_chat_support.dart';

const _store = WebSearchStore();
const _key = 'fixture-web-key';
const _tavily = WebSearchSettings(
  sources: [WebSearchEngine.tavily],
  keys: {WebSearchEngine.tavily: _key},
);
const _result = {
  'results': [
    {'title': '公开资料', 'url': 'https://fixture.invalid/doc', 'content': '假期日期'},
  ],
};
const _chat = AiProviderProtocol.chatCompletions;
const _responses = AiProviderProtocol.responses;

Future<AiChatController> _start(
  AiProviderConfig config,
  Future<http.Response> Function(http.Request) model, {
  Future<http.Response> Function(http.Request)? search,
}) async {
  final bridge = AiBridge(readCurrentAccount: () => null);
  final c = AiChatController(
    bridge: bridge,
    enableTitleSummaries: false,
    sessionStore: AiMemoryChatSessionStore(),
    agentInstructionsStore: AiMemoryAgentInstructionsStore(),
    store: MemoryProviderStore(config),
    provider: AiProviderClient(
      maxRetries: 0,
      clientFactory: () => MockClient(model),
    ),
    webSearchClient: WebSearchClient(
      client: MockClient(
        search ?? (request) async => fail('unexpected network'),
      ),
    ),
  );
  addTearDown(() async {
    c.dispose();
    await bridge.close();
  });
  while (c.loading) {
    await Future<void>.delayed(Duration.zero);
  }
  return c;
}

Future<ChatWebSearch> _open(
  WebSearchSettings settings,
  AiProviderConfig config,
) async {
  await _store.save(settings);
  return ChatWebSearch.open(_store, config, enabled: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final another in [false, true]) {
    test('DeepSeek 仅用外部改为仅用内置后重试，旧搜索继续使用新来源（切回会话 $another）', () async {
      await _store.save(
        const WebSearchSettings(
          automatic: true,
          sources: [WebSearchEngine.bing],
        ),
      );
      final config = configFor(_chat).copyWith(
        baseUrl: 'https://api.deepseek.com',
        model: 'deepseek-flash',
        modelCapabilities: const AiModelCapabilities(
          searchMode: AiSearchMode.externalOnly,
        ),
      );
      final requests = <Map>[];
      var bing = 0;
      var hosted = 0;
      var switched = false;
      final c = await _start(
        config,
        (request) async {
          final body = jsonDecode(request.body) as Map;
          final tools = body['tools'] as List? ?? [];
          if (tools.any((t) => t['type'] == 'deepseek_web_search')) {
            if (tools.any((t) => t['type'] == 'function')) {
              return jsonResponse({
                'error': {
                  'message':
                      'tools: other tools cannot be used together with deepseek_web_search',
                },
              }, statusCode: 400);
            }
            hosted++;
            return jsonResponse({
              'choices': [
                {
                  'finish_reason': 'stop',
                  'message': {
                    'content': '内置检索完成',
                    'server_tool_calls': [
                      {
                        'calls': [
                          {
                            'id': 'server-1',
                            'type': 'deepseek_web_search',
                            'status': 'completed',
                            'sources': [
                              {'url': 'https://fixture.invalid/new'},
                            ],
                          },
                        ],
                      },
                    ],
                  },
                },
              ],
            });
          }
          requests.add(body);
          if (!switched && requests.length == 1 || switched && hosted == 0) {
            return jsonResponse(
              replyFor(
                _chat,
                tool: 'search_web',
                id: 'c${requests.length}',
                args: {'query': '元旦安排'},
              ),
            );
          }
          return jsonResponse(
            replyFor(_chat, text: switched ? '本次已核实' : '第一次已核实'),
          );
        },
        search: (request) async {
          bing++;
          return http.Response(
            '<rss><channel><item><title>news</title><link>https://fixture.invalid/old</link></item></channel></rss>',
            200,
            headers: {'content-type': 'application/rss+xml'},
          );
        },
      );
      await c.send('搜索元旦安排');
      expect(bing, 1);
      final id = c.activeSessionId!;
      if (another) await c.newConversation();
      final profile = c.modelProfile.copyWith(
        modelCapabilities: c.modelProfile.modelCapabilities.copyWith(
          searchMode: AiSearchMode.modelOnly,
        ),
      );
      await c.saveConfiguration(c.configuration, modelProfile: profile);
      switched = true;
      if (another) await c.switchConversation(id);
      expect(
        c.configuration.modelCapabilities.searchMode,
        AiSearchMode.modelOnly,
      );
      await c.send('再次测试');
      expect(bing, 1);
      expect(hosted, 1);
      expect(requests, hasLength(4));
      expect(jsonEncode(requests.last['messages']), contains('内置检索完成'));
      expect(
        jsonEncode(requests.last['tools']),
        contains('"name":"fetch_url"'),
      );
      expect(c.entries.last.text, contains('本次已核实'));
    });
  }

  for (final conflict in [true, false]) {
    test('仅用内置遇到${conflict ? '工具冲突' : '上轮搜索工具名'}时仅将查询交给同一服务', () async {
      await _store.save(
        const WebSearchSettings(
          sources: [WebSearchEngine.bing],
          automatic: true,
        ),
      );
      final requests = <Map>[];
      final c = await _start(
        configFor(_chat).copyWith(
          baseUrl: 'https://api.deepseek.com',
          model: 'deepseek-flash',
          modelCapabilities: const AiModelCapabilities(
            searchMode: AiSearchMode.modelOnly,
          ),
        ),
        (r) async {
          final body = jsonDecode(r.body) as Map;
          requests.add(body);
          if (requests.length == 1 && conflict) {
            return jsonResponse({
              'error': {
                'message':
                    'Other tools cannot be used together with deepseek_web_search',
              },
            }, statusCode: 400);
          }
          if (requests.length <= 2) {
            return jsonResponse(
              replyFor(_chat, tool: 'search_web', args: {'query': '公开关键词'}),
            );
          }
          if (requests.length == 3) {
            return jsonResponse({
              'choices': [
                {
                  'finish_reason': 'stop',
                  'message': {'content': '核实完毕'},
                },
              ],
              'usage': {
                'server_tool_use': {'tool_search': 1},
              },
            });
          }
          return jsonResponse(replyFor(_chat, text: '完成查询'));
        },
      );
      await c.send('再次测试');
      expect(requests, hasLength(4));
      expect(jsonEncode(requests[0]['tools']), contains('deepseek_web_search'));
      expect(jsonEncode(requests[1]['tools']), contains('"name":"search_web"'));
      expect(requests[2]['tools'], [
        {'type': 'deepseek_web_search'},
      ]);
      expect(jsonEncode(requests[2]['messages']), isNot(contains('再次测试')));
      expect(jsonEncode(requests[3]['messages']), contains('核实完毕'));
      expect(c.entries.last.text, contains('完成查询'));
    });
  }

  test('仅用内置的服务端搜索失败保留来源，不用空回复掩盖失败', () async {
    var requests = 0;
    final c = await _start(
      configFor(_chat).copyWith(
        baseUrl: 'https://api.deepseek.com',
        model: 'deepseek-flash',
        modelCapabilities: const AiModelCapabilities(
          searchMode: AiSearchMode.modelOnly,
        ),
      ),
      (r) async {
        requests++;
        return jsonResponse({
          'choices': [
            {
              'finish_reason': 'stop',
              'message': {
                'content': '',
                'reasoning_content': '正在查询',
                'server_tool_calls': [
                  {
                    'calls': [
                      {'type': 'deepseek_web_search', 'status': 'failed'},
                    ],
                  },
                ],
              },
            },
          ],
        });
      },
    );
    await c.send('再次测试');
    expect(requests, 1);
    expect(c.entries.last.text, contains('DeepSeek 内置搜索失败'));
  });

  const picture = 'https://img.example.org/a.jpg';
  const thumb = 'https://img.example.org/image/thumb?sig=A%2Bb%2Fc';
  const photoSource = 'https://example.org/gallery';
  final bytes = img.encodePng(img.Image(width: 24, height: 24));
  const photo = {
    'url': photoSource,
    'title': '图片来源',
    'snippet': '简短描述',
    'published_at': '2026-07-03T12:00:00+08:00',
    'image_url': picture,
  };
  test('内置搜索后追问正文，传入引用的真实地址，流式阅读完成才显示已读', () async {
    const url = 'https://example.org/notice';
    const second = 'https://other.example.org/another';
    final body = <Map>[];
    final c = await _start(
      configFor(_chat, streaming: true).copyWith(
        model: 'deepseek-flash',
        baseUrl: 'https://api.deepseek.com',
        reasoningEffort: AiReasoningEffort.high,
        modelCapabilities: const AiModelCapabilities(
          searchMode: AiSearchMode.modelOnly,
        ),
      ),
      (r) async {
        body.add(jsonDecode(r.body) as Map);
        final search = body.length == 1;
        final target = body.length == 3 ? second : url;
        final call = {
          'id': search ? 's' : 'r${body.length}',
          'index': 0,
          'type': search ? 'deepseek_web_search' : 'deepseek_read_url',
          'kind': search ? 'deep_search' : 'read_link',
          'action': search
              ? {
                  'type': 'search',
                  'queries': ['假期'],
                }
              : {'type': 'read_link', 'url': target},
          'status': 'completed',
          if (search)
            'sources': [
              {'url': 'Search_Results/01', 'title': '检索页'},
              {'url': url, 'title': '假期通知'},
              {'url': second, 'title': '另一篇'},
            ]
          else
            'page': {'url': target, 'title': '假期通知'},
        };
        return http.Response(
          '${sseEvent({
            'choices': [
              {
                'delta': {'content': search ? '放假安排' : '按原文核实'},
              },
            ],
          })}'
          '${sseEvent({
            'choices': [
              {
                'delta': {
                  'server_tool_calls': [
                    {
                      'index': 0,
                      'calls': [call],
                    },
                  ],
                  if (search) 'annotations': [
                      {
                        'type': 'url_citation',
                        'url_citation': {'url': url, 'start_index': 0, 'end_index': 4},
                      },
                    ],
                },
                'finish_reason': 'stop',
              },
            ],
          })}data: [DONE]\n\n',
          200,
          headers: {'content-type': 'text/event-stream; charset=utf-8'},
        );
      },
    );
    await c.send('搜索假期');
    expect(c.entries.last.text, contains(url));
    await c.send('调用的是不是内置搜索，同时进入正文查看');
    expect(body, hasLength(2));
    final tools = (body.last['tools'] as List).map((e) => e['type']);
    expect(tools, contains('deepseek_read_url'));
    expect(tools, isNot(contains('deepseek_web_search')));
    final user = (body.last['messages'] as List).lastWhere(
      (e) => e['role'] == 'user',
    );
    expect(user['content'], contains(url));
    expect(user['content'], isNot(contains('Search_Results/')));
    expect(user['content'], isNot(contains(second)));
    expect(c.entries.where((e) => e.toolName == 'fetch_url'), hasLength(1));
    expect(c.entries.last.text, contains('按原文核实'));
    await c.send('不要打开浏览器，查看第二条原文');
    final secondUser = (body.last['messages'] as List).lastWhere(
      (e) => e['role'] == 'user',
    );
    expect(secondUser['content'], contains(second));
    expect(secondUser['content'], isNot(contains(url)));
    expect(
      c.entries.where((e) => e.text.startsWith('不要打开浏览器')).single.text,
      '不要打开浏览器，查看第二条原文',
    );
  });

  test('追问搜索原文时复用本会话的外部来源，不重复搜索，不信任回复中的其他链接', () async {
    await _store.save(_tavily);
    const url = 'https://fixture.invalid/doc';
    final model = <Map>[];
    final urls = <Uri>[];
    final c = await _start(
      configFor(_chat),
      (request) async {
        model.add(jsonDecode(request.body) as Map);
        return jsonResponse(switch (model.length) {
          1 => replyFor(_chat, tool: 'search_web', args: {'query': '假期'}),
          2 => replyFor(
            _chat,
            text: '[来源]($url) [无关](https://other.invalid/skip)',
          ),
          3 => replyFor(
            _chat,
            text: '我会打开结果正文核实。',
            tool: 'fetch_url',
            id: 'r',
            args: {'url': url},
          ),
          _ => replyFor(_chat, text: '已核实假期。'),
        });
      },
      search: (request) async {
        urls.add(request.url);
        if (request.url.host == 'api.tavily.com') return jsonResponse(_result);
        expect(request.url.toString(), url);
        return http.Response.bytes(
          utf8.encode('这是一段用于核对假期安排的原文。'),
          200,
          headers: {'content-type': 'text/plain'},
        );
      },
    );
    await c.send('查假期');
    await c.send('进入正文查看');
    expect(urls.map((u) => u.host), ['api.tavily.com', 'fixture.invalid']);
    expect(jsonEncode(model[2]['tools']), contains('fetch_url'));
    expect(jsonEncode(model.last), contains('核对假期安排的原文'));
    expect(c.entries.last.text, '已核实假期。');
    expect(
      c.entries.where(
        (e) => e.isFinalReply == true && e.text.startsWith('我会打开'),
      ),
      isEmpty,
    );
  });

  test('普通看图不能直接向独立搜索服务转发附件，图片地址须完整匹配', () async {
    await _store.save(
      const WebSearchSettings(
        sources: [WebSearchEngine.deepseek],
        keys: {WebSearchEngine.deepseek: _key},
      ),
    );
    final session = await ChatWebSearch.open(
      _store,
      configFor(_chat),
      enabled: true,
    );
    const upload = {'image_index': 1};
    expect(session.needsImageConsent('比较这两张图片', upload), isTrue);
    expect(session.needsImageConsent('请查看图片', upload), isTrue);
    expect(session.needsImageConsent('不要搜图，只描述画面', upload), isTrue);
    expect(session.needsImageConsent('请以图搜图，找图片出处', upload), isFalse);
    expect(session.needsImageConsent('找猫的图片', {'query': '猫'}), isFalse);
    expect(ChatWebSearch.suppliedImageUrl('看一下 [原图]($thumb)', thumb), isTrue);
    expect(
      ChatWebSearch.suppliedImageUrl(thumb, thumb.split('?').first),
      isFalse,
    );
    expect(
      ChatWebSearch.suppliedImageUrl('https://example.org/?next=$thumb', thumb),
      isFalse,
    );
  });
  for (final external in [true, false]) {
    test(
      'DeepSeek 以图搜图在${external ? "外部 Search API" : "内置工具"}保留图片和原始网页',
      () async {
        await _store.save(
          const WebSearchSettings(
            sources: [WebSearchEngine.deepseek, WebSearchEngine.bing],
            keys: {WebSearchEngine.deepseek: _key},
            automatic: true,
          ),
        );
        final model = <Map>[];
        final api = <http.Request>[];
        final c = await _start(
          configFor(_chat).copyWith(
            model: 'deepseek-flash',
            baseUrl: 'https://api.deepseek.com',
            modelCapabilities: AiModelCapabilities(
              visionEnabled: true,
              searchMode: external
                  ? AiSearchMode.externalOnly
                  : AiSearchMode.modelOnly,
            ),
          ),
          (r) async {
            final body = jsonDecode(r.body) as Map;
            model.add(body);
            if (external) {
              return jsonResponse(
                model.length == 1
                    ? replyFor(
                        _chat,
                        tool: 'search_images',
                        args: {'image_index': 1},
                      )
                    : replyFor(_chat, text: '找到图片来源'),
              );
            }
            return jsonResponse({
              'choices': [
                {
                  'finish_reason': 'stop',
                  'message': {
                    'content': '找到图片来源',
                    'server_tool_calls': [
                      {
                        'calls': [
                          {
                            'type': 'deepseek_web_search',
                            'kind': 'deep_image_search',
                            'status': 'completed',
                            'action': {'type': 'search', 'queries': []},
                            'sources': [photo],
                          },
                        ],
                      },
                    ],
                  },
                },
              ],
              'usage': {
                'server_tool_use': {'tool_search': 0, 'tool_image_search': 1},
              },
            });
          },
          search: (r) async {
            api.add(r);
            return jsonResponse({
              'type': 'image_to_image',
              'results': [
                {
                  'title': '图片来源',
                  'url': photoSource,
                  'snippet': '摘要',
                  'image': {
                    'originurl': picture,
                    'thumbnail_url': thumb,
                    'url': picture,
                    'image_alt': '图示',
                  },
                },
              ],
            });
          },
        );
        await c.stageAttachments([
          AiAttachmentInput(name: 'test.png', bytes: bytes),
        ]);
        await c.send('请以图搜图，找图片出处');
        expect(jsonEncode(model), isNot(contains(_key)));
        expect(api, hasLength(external ? 1 : 0));
        if (external) {
          expect(
            api.single.url.toString(),
            'https://api.deepseek.com/v1/tools/search',
          );
          expect(api.single.headers['authorization'], 'Bearer $_key');
          final body = jsonDecode(api.single.body) as Map;
          expect(body['type'], 'image_to_image');
          expect(body['image'], {'base64': base64Encode(bytes)});
          expect(body.containsKey('query'), isFalse);
          expect(
            jsonEncode(model.first['tools']),
            isNot(contains('deepseek_web_search')),
          );
        } else {
          expect(
            jsonEncode(model.first['tools']),
            contains('deepseek_web_search'),
          );
          expect(
            jsonEncode(model.first['messages']),
            contains('data:image/png;base64,'),
          );
        }
        final entry = c.entries.firstWhere(
          (e) => e.toolName == 'search_images',
        );
        final data = entry.result!['structuredContent'] as Map;
        expect(data['source'], external ? 'DeepSeek' : 'DeepSeek 内置');
        final item = (data['results'] as List).single;
        expect(item['url'], photoSource);
        expect(item['imageUrl'], picture);
        expect(jsonEncode(entry.result), isNot(contains(base64Encode(bytes))));
        expect(c.entries.last.text, contains('找到图片来源'));
      },
    );
  }

  test('文字、图片与带辅助词的图片搜索使用不同的缓存项和正确的请求体', () async {
    final calls = <Map>[];
    const saved = WebSearchSettings(
      sources: [WebSearchEngine.deepseek],
      keys: {WebSearchEngine.deepseek: _key},
    );
    final model = configFor(_chat);
    final routing = await _open(saved, model);
    final httpClient = WebSearchClient(
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map;
        calls.add(body);
        final type = body['type'] ?? 'text';
        return jsonResponse({
          'type': type,
          'results': [
            {
              'url': photoSource,
              'title': '来源地址',
              'summary': '长摘要',
              if (type != 'text')
                'image': {
                  'url': picture,
                  'thumbnail_url': thumb,
                  'image_alt': '配图',
                },
            },
          ],
        });
      }),
    );
    Future<Map<String, Object?>> run({bool images = false, String? imageUrl}) =>
        routing.run(
          query: '西湖',
          images: images,
          imageUrl: imageUrl,
          config: model,
          cancellation: AiChatCancellation(),
          privacy: AiPrivacyPolicy(),
          client: httpClient,
          provider: AiProviderClient(),
        );
    await run();
    final answer = await run(images: true);
    await run(images: true);
    await run(images: true, imageUrl: picture);
    expect(calls, hasLength(3));
    expect(calls.first.containsKey('image'), isFalse);
    expect(calls[1]['type'], 'text_to_image');
    expect(calls[1].containsKey('image'), isFalse);
    expect(calls[2]['type'], 'image_to_image');
    expect(calls[2]['image'], {'url': picture});
    expect(calls[2]['query'], '西湖');
    final data = answer['structuredContent'] as Map;
    expect((data['results'] as List).first['thumbnailUrl'], thumb);
  });

  test('模型搜索经过配置序列化，优先级与外部来源独立', () {
    final original = configFor(_responses);
    const external = WebSearchEngine.tavily;
    const native = WebSearchEngine.native;
    const cases = {
      AiSearchMode.disabled: <WebSearchEngine>[],
      AiSearchMode.modelFirst: [native, external],
      AiSearchMode.externalFirst: [external, native],
      AiSearchMode.modelOnly: [native],
      AiSearchMode.externalOnly: [external],
    };
    for (final e in cases.entries) {
      final profile = AiModelProfile(
        modelCapabilities: original.modelCapabilities.copyWith(
          searchMode: e.key,
          searchAdapter: 'grok',
        ),
      );
      final restored = aiSettingsProfileFromMap(
        profile.toJson(),
      ).applyTo(original);
      final settings = _tavily.forModel(restored);
      expect(settings.sources, e.value);
      if (e.key != AiSearchMode.disabled) {
        expect(settings.overrideFor(restored), ProviderWebSearch.grok);
      }
      expect(_tavily.forModel(original).sources, [external]);
      expect(_tavily.overrideFor(original), isNull);
    }
  });

  test('未收录的新型号按服务协议发起独立检索，保留用户配置的地址和名称', () async {
    for (final (host, model, adapter) in [
      ('api.openai.com', 'gpt-future', ProviderWebSearch.openAI),
      ('api.x.ai', 'grok-future', ProviderWebSearch.grok),
      ('custom.invalid', 'my-deployment', ProviderWebSearch.openAI),
    ]) {
      final config = configFor(_chat).copyWith(
        model: model,
        baseUrl: Uri.https(host, '/v1').toString(),
        modelCapabilities: configFor(
          _chat,
        ).modelCapabilities.copyWith(searchMode: AiSearchMode.modelOnly),
      );
      final target = _tavily.forModel(config).nativeConfigFor(config)!;
      expect(target.model, model);
      expect(target.endpoint.host, host);
      expect(target.endpoint.path, '/v1/responses');
      expect(ProviderWebSearch.match(target), adapter);
      final route = await _open(_tavily, config);
      expect(route.routed, isTrue);
      expect(route.directConfig, isNull);
    }
  });

  test('中转明确拒绝 Chat 搜索后只向同一前缀发送 Responses，末包引用可用', () async {
    final model = configFor(_chat, streaming: true).copyWith(
      baseUrl: 'https://relay.invalid/tenant/A/v1/chat/completions',
      model: 'deepseek/deepseek-flash',
      modelCapabilities: const AiModelCapabilities(
        searchMode: AiSearchMode.modelOnly,
      ),
    );
    final route = await _open(_tavily.copyWith(automatic: true), model);
    final calls = <http.Request>[];
    final provider = AiProviderClient(
      clientFactory: () => MockClient((r) async {
        calls.add(r);
        if (calls.length == 1)
          return jsonResponse({
            'error': {'message': 'unsupported tool type deepseek_web_search'},
          }, statusCode: 400);
        final done = {
          'type': 'response.completed',
          'response': {
            'status': 'completed',
            'output': [
              {
                'type': 'web_search_call',
                'id': 'w1',
                'status': 'completed',
                'kind': 'search',
                'action': {
                  'type': 'search',
                  'queries': ['真实检索词'],
                  'sources': [photo],
                },
              },
              {
                'type': 'message',
                'id': 'm1',
                'role': 'assistant',
                'content': [
                  {'type': 'output_text', 'text': '检索有效'},
                ],
              },
            ],
          },
        };
        return http.Response.bytes(
          utf8.encode('data: ${jsonEncode(done)}\n\ndata: [DONE]\n\n'),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }),
    );
    for (final term in ['问题 A', '问题 B']) {
      final result = await route.run(
        query: term,
        config: model,
        cancellation: AiChatCancellation(),
        privacy: AiPrivacyPolicy(),
        provider: provider,
      );
      final data = result['structuredContent'] as Map;
      expect(data['source'], '模型内置');
      expect(data['queries'], ['真实检索词']);
      expect(data['results'].first['url'], photoSource);
    }
    expect(calls.map((r) => r.url.path), [
      '/tenant/A/v1/chat/completions',
      '/tenant/A/v1/responses',
      '/tenant/A/v1/responses',
    ]);
    for (final r in calls) {
      expect(r.url.host, 'relay.invalid');
      expect(jsonDecode(r.body)['model'], model.model);
      expect(jsonDecode(r.body)['tools'], [
        {'type': 'deepseek_web_search'},
      ]);
    }
  });

  for (final status in [200, 401, 429]) {
    test('自部署 DeepSeek 仅用内置收到 $status 且没有搜索事件时不会改用外部', () async {
      final config = configFor(_chat).copyWith(
        model: 'deepseek-flash',
        modelCapabilities: const AiModelCapabilities(
          searchMode: AiSearchMode.modelOnly,
        ),
      );
      final route = await _open(_tavily.copyWith(automatic: true), config);
      final calls = <http.Request>[];
      final provider = AiProviderClient(
        clientFactory: () => MockClient((r) async {
          calls.add(r);
          return jsonResponse(
            replyFor(_chat, text: 'https://example.org 这是普通文字'),
            statusCode: status,
          );
        }),
      );
      await expectLater(
        route.run(
          query: '节日日期',
          config: config,
          provider: provider,
          client: WebSearchClient(
            client: MockClient(
              (_) async => fail('unexpected external request'),
            ),
          ),
          cancellation: AiChatCancellation(),
          privacy: AiPrivacyPolicy(),
        ),
        throwsA(isA<AiProviderException>()),
      );
      expect(calls, hasLength(1));
      expect(calls.single.url, config.endpoint);
    });
  }

  test('中转别名在实际调用时检索，只生成文本时依照开关换源', () async {
    final base = configFor(_responses);
    final config = base.copyWith(
      model: 'search-alias',
      modelCapabilities: base.modelCapabilities.copyWith(
        searchMode: AiSearchMode.modelFirst,
      ),
    );
    final route = await _open(_tavily.copyWith(automatic: true), config);
    final order = <String>[];
    final result = await route.run(
      query: '节日日期',
      cancellation: AiChatCancellation(),
      privacy: AiPrivacyPolicy(),
      config: config,
      provider: AiProviderClient(
        clientFactory: () => MockClient((r) async {
          order.add(r.url.host);
          final body = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
          expect(body['model'], config.model);
          expect(body['tools'].last['type'], 'web_search');
          return jsonResponse(replyFor(_responses, text: '没有搜索事件'));
        }),
      ),
      client: WebSearchClient(
        client: MockClient((r) async {
          order.add(r.url.host);
          return jsonResponse(_result);
        }),
      ),
    );
    expect(order, ['custom.invalid', 'api.tavily.com']);
    expect(jsonEncode(result), contains('fixture.invalid/doc'));
  });

  test('仅将本轮搜索来源的普通阅读转给正文工具，显式打开和标签操作保持原样', () async {
    final config = configFor(_chat);
    final route = await _open(_tavily, config);
    const url = 'https://fixture.invalid/doc';
    final calls = [
      AiProviderToolCall(
        id: 'm',
        name: 'huazhu_invoke_action',
        arguments: jsonEncode({
          'actionId': 'browser.open',
          'arguments': {'url': url},
        }),
      ),
      AiProviderToolCall(
        id: 'w',
        name: 'huazhu_playwright_browser',
        arguments: jsonEncode({'action': 'open', 'url': url}),
      ),
      AiProviderToolCall(
        id: 'n',
        name: 'browser_navigate',
        arguments: jsonEncode({'url': url}),
      ),
    ];
    expect(route.canRead, isFalse);
    final cancellation = AiChatCancellation();
    var reads = 0;
    final client = WebSearchClient(
      client: MockClient((request) async {
        if (request.url.host == 'api.tavily.com') return jsonResponse(_result);
        expect(request.url.toString(), url);
        expect(request.headers.containsKey('Authorization'), isFalse);
        reads++;
        return http.Response.bytes(
          utf8.encode('${'甲' * 11999}🌱核对末尾'),
          200,
          headers: {'content-type': 'text/plain'},
        );
      }),
    );
    await route.run(
      query: '日期',
      cancellation: cancellation,
      privacy: AiPrivacyPolicy(),
      config: config,
      client: client,
      provider: AiProviderClient(),
    );
    expect(route.canRead, isTrue);
    expect(reads, 0);
    for (final call in calls) {
      expect(route.routeReading(call, '查资料核对日期').name, 'fetch_url');
      expect(route.routeReading(call, '不要打开浏览器，查资料').name, 'fetch_url');
      expect(route.routeReading(call, '查资料并打开原文'), same(call));
      expect(route.routeReading(call, '用浏览器看'), same(call));
    }
    for (final args in [
      {'url': url, 'tabId': 'tab'},
      {'url': 'https://example.org'},
    ]) {
      final call = AiProviderToolCall(
        id: 'keep',
        name: 'browser_navigate',
        arguments: jsonEncode(args),
      );
      expect(route.routeReading(call, '查资料'), same(call));
    }
    Future<Map> read(Map<String, Object?> args) async =>
        (await route.read(
              args,
              cancellation: cancellation,
              client: client,
            ))['structuredContent']
            as Map;
    await expectLater(
      read({'url': 'https://example.org'}),
      throwsA(isA<AiProviderException>()),
    );
    final first = await read({'url': url});
    expect(first['nextOffset'], 11999);
    final last = await read({'url': url, 'offset': first['nextOffset']});
    expect(last['text'], '🌱核对末尾');
    expect(last, isNot(contains('nextOffset')));
    final found = await read({'url': url, 'find': '核对末尾'});
    expect(found['text'], endsWith('🌱核对末尾'));
    expect(reads, 1);
    expect((await _open(_tavily, config)).canRead, isFalse);
  });

  for (final protocol in AiProviderProtocol.values) {
    test('$protocol Bing 摘要后按需获取正文并送回模型，不打开网页', () async {
      await _store.save(
        const WebSearchSettings(sources: [WebSearchEngine.bing]),
      );
      const url = 'https://fixture.invalid/article';
      final requests = <http.Request>[];
      final turns = <Map>[];
      final c = await _start(
        configFor(protocol),
        (request) async {
          turns.add(jsonDecode(request.body) as Map);
          return jsonResponse(switch (turns.length) {
            1 => replyFor(
              protocol,
              tool: 'search_web',
              args: {'query': '假期通知'},
            ),
            2 => replyFor(
              protocol,
              text: '我会打开结果正文核实。',
              tool: 'fetch_url',
              id: 'call-2',
              args: {'url': url},
            ),
            _ => replyFor(protocol, text: '日期已核实'),
          });
        },
        search: (request) async {
          requests.add(request);
          final search = request.url.host == 'www.bing.com';
          final body = search
              ? '<rss><channel><item><title>假期</title><link>$url</link><description>通知摘要</description></item></channel></rss>'
              : '<html><title>放假安排</title><body><nav>无关导航</nav><article><p>正文核对日期。共放假七天，假期结束后正常上课。请同学们提前安排好时间。</p><script>不可执行</script></article></body></html>';
          return http.Response.bytes(
            utf8.encode(body),
            200,
            headers: {
              'content-type': search
                  ? 'application/rss+xml'
                  : 'text/html; charset=utf-8',
            },
          );
        },
      );
      await c.send('请查假期通知并核实原文');
      expect(requests.map((r) => r.url.host), [
        'www.bing.com',
        'fixture.invalid',
      ]);
      expect(
        requests.last.headers.keys.map((key) => key.toLowerCase()),
        isNot(contains('cookie')),
      );
      expect(turns, hasLength(3));
      expect(
        jsonEncode(turns.first['tools']),
        isNot(contains('"name":"fetch_url"')),
      );
      expect(jsonEncode(turns[1]['tools']), contains('"name":"fetch_url"'));
      expect(jsonEncode(turns.last), contains('正文核对日期'));
      expect(jsonEncode(turns.last), isNot(contains('不可执行')));
      expect(
        c.entries.where((entry) => entry.toolName == 'fetch_url'),
        hasLength(1),
      );
      expect(c.entries.last.text, '日期已核实');
    });
    test('$protocol 从模型工具调用到搜索结果回填，不向模型传搜索密钥', () async {
      await _store.save(_tavily);
      final model = <Map>[];
      final searches = <http.Request>[];
      final c = await _start(
        configFor(protocol),
        (request) async {
          model.add(jsonDecode(request.body) as Map);
          return jsonResponse(
            model.length == 1
                ? replyFor(
                    protocol,
                    tool: 'search_web',
                    args: {'query': '节日日期'},
                  )
                : replyFor(protocol, text: '查到了公开资料'),
          );
        },
        search: (request) async {
          searches.add(request);
          return jsonResponse(_result);
        },
      );
      await c.send('查询节日日期');
      expect(model, hasLength(2));
      expect(jsonEncode(model.first['tools']), contains('search_web'));
      expect(searches.single.url.host, 'api.tavily.com');
      expect(searches.single.headers['authorization'], 'Bearer $_key');
      expect(jsonEncode(model.last), contains('fixture.invalid/doc'));
      expect(jsonEncode(model), isNot(contains(_key)));
      expect(c.entries.last.text, '查到了公开资料');
      await _store.save(const WebSearchSettings());
      await c.send('继续');
      expect(jsonEncode(model.last['tools']), isNot(contains('search_web')));
      expect(searches, hasLength(1));
    });

    test('$protocol 切换仅写下一轮系统消息，不插入聊天记录或带到新会话', () async {
      final prompts = <String>[];
      final c = await _start(configFor(protocol), (request) async {
        prompts.add(
          providerSystemText(jsonDecode(request.body) as Map, protocol),
        );
        return jsonResponse(replyFor(protocol, text: '完成'));
      });
      await c.send('第一轮');
      await c.changeModel('second-model');
      await c.send('接着做');
      await c.send('还有一项');
      expect(prompts, hasLength(3));
      expect(prompts.first, startsWith('你的底层模型使用的是「custom-model」。'));
      expect(prompts.first, isNot(contains('模型从')));
      expect(
        prompts[1],
        startsWith(
          '你的底层模型使用的是「second-model」。模型从「custom-model」更换到「second-model」。',
        ),
      );
      expect(prompts[1], isNot(contains('custom.invalid')));
      expect(prompts.last, isNot(contains('模型从')));
      expect(c.entries.map((e) => e.text).join(), isNot(contains('模型从')));
      await c.newConversation();
      await c.changeModel('third-model');
      await c.send('新任务');
      expect(prompts.last, startsWith('你的底层模型使用的是「third-model」。'));
      expect(prompts.last, isNot(contains('模型从')));
    });
  }
  test('完整压缩后切换模型从当前会话归档找回来源', () async {
    final prompts = <String>[];
    final c = await _start(configFor(_chat), (r) async {
      prompts.add(providerSystemText(jsonDecode(r.body) as Map, _chat));
      return jsonResponse(replyFor(_chat, text: '已确认当前课程，继续核对下一项'));
    });
    await c.send('核对课程');
    await c.compressConversation();
    expect(c.sessions.single.turns, isEmpty);
    await c.changeModel('second-model');
    await c.send('接着做');
    expect(prompts.last, contains('模型从「custom-model」更换到「second-model」'));
  });

  test('官方 Responses 只开启模型搜索时与本地工具共用一次请求', () async {
    await _store.save(
      const WebSearchSettings(sources: [WebSearchEngine.native]),
    );
    final model = <Map>[];
    final c = await _start(
      configFor(
        _responses,
      ).copyWith(baseUrl: 'https://api.openai.com/v1', model: 'gpt-4.1'),
      (r) async {
        model.add(jsonDecode(r.body) as Map);
        return jsonResponse(replyFor(_responses, text: '完成'));
      },
    );
    await c.send('了解今天的公开消息');
    final tools = model.single['tools'] as List;
    expect(tools.where((v) => v['type'] == 'web_search'), hasLength(1));
    expect(tools.any((v) => v['type'] == 'function'), isTrue);
    expect(tools.any((v) => v['name'] == 'search_web'), isFalse);
  });

  for (final alias in ['openai/gpt-5.4', 'xai/grok-4', 'custom-deployment']) {
    test('中转站 $alias 只发关键词到同一前缀的 Responses，保留 Chat 主请求', () async {
      final config = configFor(_chat).copyWith(
        model: alias,
        baseUrl: 'https://relay.invalid/vendor/v1/chat/completions',
      );
      await _store.save(
        _tavily.copyWith(
          sources: [WebSearchEngine.native, WebSearchEngine.tavily],
          automatic: true,
        ),
      );
      final calls = <http.Request>[];
      final c = await _start(config, (request) async {
        calls.add(request);
        if (request.url.path.endsWith('responses')) {
          final data = replyFor(_responses, text: '已核实');
          (data['output'] as List).insert(0, {
            'type': 'web_search_call',
            'id': 'ws_1',
            'status': 'completed',
            'action': {
              'type': 'search',
              'sources': [
                {'type': 'url', 'url': 'https://example.org/fresh'},
              ],
            },
          });
          return jsonResponse(data);
        }
        return jsonResponse(
          calls.length == 1
              ? replyFor(_chat, tool: 'search_web', args: {'query': '天气'})
              : replyFor(_chat, text: '完成'),
        );
      });
      await c.send('内部内容仅供对话，查一下天气');
      expect(calls.map((c) => c.url.path), [
        '/vendor/v1/chat/completions',
        '/vendor/v1/responses',
        '/vendor/v1/chat/completions',
      ]);
      expect(calls.every((c) => c.url.host == 'relay.invalid'), isTrue);
      expect(calls[1].body, contains('天气'));
      expect(calls[1].body, isNot(contains('内部内容仅供对话')));
      expect(calls[1].body, contains(alias));
      expect(calls[1].body, contains('web_search'));
      expect(calls[1].body, isNot(contains('search_web')));
      expect(calls.last.body, contains('example.org/fresh'));
      expect(c.usageRequests, hasLength(3));
    });
  }

  test('无搜索证据时进入下一来源，回退关键词单次去重', () async {
    final config = configFor(_responses).copyWith(model: 'gpt-4.1');
    final route = await _open(
      _tavily.copyWith(
        sources: [
          WebSearchEngine.native,
          WebSearchEngine.deepseek,
          WebSearchEngine.tavily,
        ],
        keys: {
          WebSearchEngine.tavily: _key,
          WebSearchEngine.deepseek: 'different-key',
        },
        automatic: true,
      ),
      config,
    );
    final order = <String>[];
    final ai = AiProviderClient(
      clientFactory: () => MockClient((r) async {
        order.add(r.url.host);
        return jsonResponse(
          replyFor(_responses, text: '未检索，仅生成文本 https://made-up.invalid'),
        );
      }),
    );
    final client = WebSearchClient(
      client: MockClient((r) async {
        order.add(r.url.host);
        if (r.url.host == 'api.deepseek.com')
          return jsonResponse({}, statusCode: 429);
        return jsonResponse(_result);
      }),
    );
    for (var i = 0; i < 2; i++) {
      final result = await route.run(
        query: '节日日期',
        cancellation: AiChatCancellation(),
        privacy: AiPrivacyPolicy(),
        config: config,
        client: client,
        provider: ai,
      );
      expect(jsonEncode(result), contains('fixture.invalid/doc'));
      expect(jsonEncode(result), isNot(contains('made-up.invalid')));
    }
    expect(order, ['custom.invalid', 'api.deepseek.com', 'api.tavily.com']);
  });

  test('排序影响优先级，禁用自动切换后首选失败不触达其他来源', () async {
    final config = configFor(_responses).copyWith(model: 'gpt-4.1');
    for (final automatic in [true, false]) {
      final route = await _open(
        _tavily.copyWith(
          sources: [WebSearchEngine.tavily, WebSearchEngine.native],
          automatic: automatic,
        ),
        config,
      );
      var native = 0;
      final ai = AiProviderClient(
        clientFactory: () => MockClient((r) async {
          native++;
          return jsonResponse(replyFor(_responses, text: '意外请求'));
        }),
      );
      final client = WebSearchClient(
        client: MockClient((r) async => jsonResponse(_result)),
      );
      final result = await route.run(
        query: '节日日期',
        cancellation: AiChatCancellation(),
        privacy: AiPrivacyPolicy(),
        config: config,
        client: client,
        provider: ai,
      );
      expect(jsonEncode(result), contains('Tavily'));
      expect(native, 0);
      if (!automatic) {
        await expectLater(
          route.run(
            query: '另一个问题',
            cancellation: AiChatCancellation(),
            privacy: AiPrivacyPolicy(),
            config: config,
            provider: ai,
            client: WebSearchClient(
              client: MockClient(
                (r) async => jsonResponse({}, statusCode: 503),
              ),
            ),
          ),
          throwsA(isA<AiProviderException>()),
        );
        expect(native, 0);
      }
    }
  });

  test('未开启、工具不可用、手工覆盖隔离、密钥和次数保存在安全存储', () async {
    final config = configFor(_responses);
    final settings = _tavily
        .withOverride(config, ProviderWebSearch.grok)
        .withLimits(WebSearchEngine.tavily, count: 88, seconds: 23)
        .withLimits(WebSearchEngine.deepseek, count: 48, seconds: 31);
    await _store.save(settings);
    final saved = await _store.load();
    expect(saved.limitFor(WebSearchEngine.tavily), 20);
    expect(saved.limitFor(WebSearchEngine.deepseek), 48);
    expect(saved.timeoutFor(WebSearchEngine.deepseek), 31);
    expect(saved.overrideFor(config), ProviderWebSearch.grok);
    expect(saved.overrideFor(config.copyWith(model: 'other')), isNull);
    expect(
      saved.overrideFor(config.copyWith(baseUrl: 'https://other.invalid/v1')),
      isNull,
    );
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    expect(
      (await ChatWebSearch.open(_store, config, enabled: false)).enabled,
      isFalse,
    );
    expect(
      (await _open(
        const WebSearchSettings(
          sources: [WebSearchEngine.native, WebSearchEngine.bing],
        ),
        config,
      )).routed,
      isTrue,
    );
    expect(
      (await _open(
        const WebSearchSettings(
          sources: [WebSearchEngine.native, WebSearchEngine.bing],
          automatic: true,
        ),
        config,
      )).routed,
      isTrue,
    );
  });
  test('包含凭据和隐私时不会尝试主源或备用源，停止也不切换', () async {
    final config = configFor(_chat);
    final route = await _open(
      _tavily.copyWith(
        sources: [WebSearchEngine.tavily, WebSearchEngine.bing],
        automatic: true,
      ),
      config,
    );
    final token = AiChatCancellation();
    var calls = 0;
    final client = WebSearchClient(
      client: MockClient((r) async {
        calls++;
        token.cancel();
        return jsonResponse({}, statusCode: 503);
      }),
    );
    for (final query in [testKey, _key, '号码 13900000000', '公开检索']) {
      await expectLater(
        route.run(
          query: query,
          cancellation: token,
          provider: AiProviderClient(
            clientFactory: () => fail('unexpected provider'),
          ),
          privacy: AiPrivacyPolicy(),
          config: config,
          client: client,
        ),
        throwsA(
          isA<AiProviderException>().having(
            (e) => e.code,
            'code',
            query == '公开检索' ? 'cancelled' : 'private_query',
          ),
        ),
      );
    }
    expect(calls, 1);
  });
}
