import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

  for (final protocol in AiProviderProtocol.values) {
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
