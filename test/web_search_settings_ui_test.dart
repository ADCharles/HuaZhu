import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:huazhu/features/ai/ai_chat_settings_port.dart';
import 'package:huazhu/features/ai/ai_privacy.dart';
import 'package:huazhu/features/ai/attachment_models.dart';
import 'package:huazhu/features/ai/chat_activity_row.dart';
import 'package:huazhu/features/ai/chat_models.dart';
import 'package:huazhu/features/ai/chat_settings_dialog.dart';
import 'package:huazhu/features/ai/chat_ui_widgets.dart';
import 'package:huazhu/features/ai/chat_web_search.dart';
import 'package:huazhu/features/ai/provider_client.dart';
import 'package:huazhu/features/ai/provider_models.dart';
import 'package:huazhu/features/ai/provider_web_search.dart';
import 'package:huazhu/features/ai/web_search_client.dart';
import 'package:huazhu/features/ai/web_search_settings.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_widgets.dart';
import 'package:huazhu/widgets/mobile_sheet.dart';

import 'ai_chat_settings_test_helpers.dart';

class _Port extends Fake implements AiChatSettingsPort, AiChatServicesPort {
  _Port(this.config, {this.editModel = false});

  final AiProviderConfig config;
  final bool editModel;
  AiModelProfile? saved;
  Map<String, AiModelProfile>? profiles;
  List<String> get models => editModel ? [config.model, 'other'] : const [];

  @override
  Future<AiChatSettingsSnapshot> read() async => AiChatSettingsSnapshot(
    configuration: config,
    hasApiKey: editModel,
    availableModels: models,
    configuredModels: models,
    multiAccountInteractionAvailable: false,
    supportsServices: !editModel,
  );

  @override
  Future<List<String>> loadConfiguredModels(
    AiProviderConfig configuration,
  ) async => models;
  @override
  Future<AiModelProfile> loadModelProfile(
    AiProviderConfig configuration,
  ) async => const AiModelProfile();
  @override
  Future<void> save(
    AiProviderConfig configuration, {
    String? apiKey,
    AiModelCapabilities? modelCapabilities,
    AiModelProfile? modelProfile,
    List<String>? configuredModels,
    Map<String, AiModelProfile>? modelProfiles,
  }) async {
    saved = modelProfile;
    profiles = modelProfiles;
  }
}

class _Store extends Fake implements WebSearchStore {
  _Store([this.value = const WebSearchSettings()]);

  WebSearchSettings value;
  int reads = 0, writes = 0;
  bool failRead = false, failWrite = false;

  @override
  Future<WebSearchSettings> load() async {
    reads++;
    if (failRead) throw StateError('private storage error');
    return value;
  }

  @override
  Future<void> save(WebSearchSettings settings) async {
    if (failWrite) throw StateError('private storage error');
    writes++;
    value = settings;
  }
}

const _deepSeek = AiProviderConfig(
  protocol: AiProviderProtocol.responses,
  baseUrl: 'https://api.deepseek.com',
  model: 'deepseek-flash',
);
const _saved = WebSearchSettings(
  sources: [WebSearchEngine.deepseek, WebSearchEngine.bing],
  keys: {WebSearchEngine.deepseek: 'original', WebSearchEngine.exa: 'other'},
);
const _relay = AiProviderConfig(
  serviceId: 'proxy',
  protocol: AiProviderProtocol.responses,
  baseUrl: 'https://relay.example.invalid/v1',
  model: 'custom-name',
);

http.Response _searchResult(WebSearchEngine source) {
  final link = _relay.baseUrl;
  if (source == WebSearchEngine.bing) {
    return http.Response(
      '<rss><channel><item><title>Flutter</title><link>$link</link>'
      '</item></channel></rss>',
      200,
    );
  }
  final page = {'title': 'Flutter', 'url': link};
  final results = {'results': [page]};
  final body = switch (source) {
    WebSearchEngine.brave => {'web': results},
    WebSearchEngine.serper => {
      'organic': [
        {'title': 'Flutter', 'link': link},
      ],
    },
    WebSearchEngine.bocha => {
      'code': 200,
      'data': {
        'webPages': {
          'value': [
            {'name': 'Flutter', 'url': link},
          ],
        },
      },
    },
    _ => results,
  };
  return http.Response(jsonEncode(body), 200);
}

Finder _field(String name) => find.byKey(ValueKey('ai-web-search-$name'));
Finder _source(WebSearchEngine source) => _field('source-${source.name}');
bool _enabled(WidgetTester tester, Finder field) =>
    tester.widget<EcjtuSwitch>(field).value;
String _input(WidgetTester tester, String name) =>
    tester.widget<TextFormField>(_field(name)).controller!.text;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
    await tester.pumpAndSettle();
  }
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _open(
  WidgetTester tester,
  _Store store, {
  AiProviderConfig config = _deepSeek,
  bool phone = false,
  WebSearchClient? client,
}) async {
  final dialog = AiChatSettingsDialog(
    port: _Port(config),
    webSearchStore: store,
    webSearchClient: client,
  );
  if (phone) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 780);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  await tester.pumpWidget(
    MaterialApp(
      theme: phone
          ? EcjtuTheme.dark.copyWith(platform: TargetPlatform.android)
          : EcjtuTheme.light.copyWith(platform: TargetPlatform.windows),
      home: Scaffold(body: phone ? null : dialog),
    ),
  );
  if (phone) {
    showMobileSheet<void>(
      context: tester.element(find.byType(Scaffold)),
      builder: (_) => dialog,
    );
  }
  await tester.pumpAndSettle();
  expect(find.text('联网搜索'), findsOneWidget);
  expect(store.reads, 0);
  await selectAiSettingsSection(tester, AiChatSettingsSection.webSearch);
  expect(store.reads, 1);
}

void main() {
  const native = WebSearchEngine.native;
  const bing = WebSearchEngine.bing;
  const tavily = WebSearchEngine.tavily;
  const deepseek = WebSearchEngine.deepseek;

  for (final name in ['search_images', 'fetch_url']) {
    testWidgets('$name 收起只显示标题，展开可核对来源', (tester) async {
      final entry = AiChatEntry(
        kind:AiChatEntryKind.tool, toolName:name, text:'完成',
        result:{'structuredContent':{
          'source':'DeepSeek 内置',
          'results':[{'url':'https://example.org/item','title':'来源标题',
            if(name == 'fetch_url') 'read':'completed'}],
        }},
      );
      await tester.pumpWidget(MaterialApp(home:Scaffold(
        body:AiChatActivityRow(entry:entry,onOpenLink:(_) {}))));
      expect(find.text('来源标题'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('ai-activity-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('来源标题'), findsOneWidget);
      expect(find.textContaining('已读原文'), name=='fetch_url' ? findsOneWidget : findsNothing);
      await tester.tap(find.byKey(const ValueKey('ai-activity-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('来源标题'), findsNothing);
      expect(tester.takeException(),isNull);
    });
  }

  testWidgets('搜索记录显示来源、日期和摘要，展开内容不会启动浏览器', (tester) async {
    const url = 'https://example.org/source';
    final opened = <Uri>[];
    const entry = AiChatEntry(
      kind:AiChatEntryKind.tool,toolName:'search_web',text:'已搜索网页',
      result:{'structuredContent':{
        'source':'Bing','total':1,'queries':['开放安排'],
        'results':[{'url':url,'title':'开放时间通知','snippet':'周末图书馆开放。',
          'date':'Tue, 10 Mar 2026 09:30:00 GMT'}],
      }},
    );
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SizedBox(width:320,
      child:AiChatActivityRow(entry:entry,onOpenLink:opened.add)))));
    expect(find.text('已搜索网页「开放安排」 · Bing'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-search-results')), findsNothing);
    expect(find.text('开放时间通知'), findsNothing);
    expect(find.textContaining('example.org'), findsNothing);
    expect(find.text('周末图书馆开放。'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('ai-activity-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Bing · 1 条结果'), findsOneWidget);
    expect(find.text('总计'),findsNothing);
    expect(find.text('example.org · 2026-03-10'),findsOneWidget);
    expect(find.text('周末图书馆开放。'),findsOneWidget);
    await tester.tap(find.text('周末图书馆开放。'));
    await tester.pumpAndSettle();
    expect(opened,isEmpty);
    await tester.tap(find.text('开放时间通知'));
    expect(opened,[Uri.parse(url)]);
    await tester.tap(find.byKey(const ValueKey('ai-activity-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('已搜索网页「开放安排」 · Bing'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-search-results')), findsNothing);
    expect(find.text('开放时间通知'), findsNothing);
    expect(find.text('周末图书馆开放。'), findsNothing);
    expect(find.textContaining('example.org'), findsNothing);
    expect(tester.takeException(),isNull);
  });

  testWidgets('手机模型设置搜索值靠近右箭头，标签和开关行对齐', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 990);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: EcjtuTheme.dark.copyWith(platform:TargetPlatform.android),
      home: const Scaffold(),
    ));
    final port = _Port(_relay, editModel:true);
    final store = _Store(_saved);
    showMobileSheet<void>(context:tester.element(find.byType(Scaffold)),
      builder:(_) => AiChatSettingsDialog(port:port, webSearchStore:store, onBack:(){}));
    await tester.pumpAndSettle();
    final model = find.byKey(ValueKey('ai-model-advanced-${_relay.model}'));
    await _tap(tester,model);
    final mode = find.byKey(const ValueKey('ai-model-search-mode'));
    await tester.ensureVisible(mode);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('搜索方式')).dx, closeTo(tester.getTopLeft(find.text('联网搜索').last).dx,.5));
    expect(tester.getCenter(find.text('搜索方式')).dy,closeTo(tester.getCenter(find.text('仅用外部')).dy,1));
    expect(tester.widget<Text>(find.text('仅用外部')).textAlign,TextAlign.end);
    expect(tester.getTopRight(mode).dx,closeTo(tester.getTopRight(find.byKey(const ValueKey('ai-model-web-search'))).dx,1));
    expect(tester.takeException(),isNull);
  });

  testWidgets('旧外部源默认启用仅用外部，两个模型分别保存搜索方式与禁用状态', (tester) async {
    final store = _Store(_saved);
    final port = _Port(_relay, editModel: true);
    await tester.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.windows),
        home: AiChatSettingsDialog(
          port: port,
          webSearchStore: store,
          onBack: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> choose(String name) async {
      tester
          .widget<AiChatCompactAction>(
            find.byKey(ValueKey('ai-model-advanced-$name')),
          )
          .onPressed!();
      await tester.pumpAndSettle();
    }

    final field = find.byKey(const ValueKey('ai-model-web-search'));
    final mode = find.byKey(const ValueKey('ai-model-search-mode'));
    final adapter = find.byKey(const ValueKey('ai-model-search-adapter'));
    EcjtuSelectBox<AiSearchMode> selector() =>
        tester.widget<EcjtuSelectBox<AiSearchMode>>(mode);
    Future<void> change(AiSearchMode next) async {
      selector().onChanged(next);
      await tester.pumpAndSettle();
      expect(selector().value, next);
    }

    await choose(_relay.model);
    expect(_enabled(tester, field), isTrue);
    expect(selector().value, AiSearchMode.externalOnly);
    expect(selector().items, [
      AiSearchMode.modelFirst,
      AiSearchMode.externalFirst,
      AiSearchMode.modelOnly,
      AiSearchMode.externalOnly,
    ]);
    expect(adapter, findsNothing);
    await change(AiSearchMode.modelOnly);
    tester.widget<EcjtuSelectBox<String>>(adapter).onChanged('grok');
    await tester.pumpAndSettle();
    await change(AiSearchMode.externalOnly);
    expect(adapter, findsNothing);
    await change(AiSearchMode.externalFirst);
    expect(tester.widget<EcjtuSelectBox<String>>(adapter).value, 'grok');

    await choose('other');
    expect(_enabled(tester, field), isTrue);
    expect(selector().value, AiSearchMode.externalOnly);
    expect(adapter, findsNothing);
    tester.widget<EcjtuSwitch>(field).onChanged!(false);
    await tester.pumpAndSettle();
    expect(mode, findsNothing);
    tester.widget<EcjtuSwitch>(field).onChanged!(true);
    await tester.pumpAndSettle();
    expect(selector().value, AiSearchMode.modelFirst);
    tester.widget<EcjtuSwitch>(field).onChanged!(false);
    await tester.pumpAndSettle();
    expect(_enabled(tester, field), isFalse);
    expect(adapter, findsNothing);
    await choose(_relay.model);
    expect(_enabled(tester, field), isTrue);
    expect(selector().value, AiSearchMode.externalFirst);
    await _tap(tester, find.text('保存'));
    expect(
      port.saved?.modelCapabilities.searchMode,
      AiSearchMode.externalFirst,
    );
    expect(port.saved?.modelCapabilities.searchAdapter, 'grok');
    final other = port.profiles!['other']!;
    expect(other.modelCapabilities.searchMode, AiSearchMode.disabled);
    expect(store.value.forModel(port.saved!.applyTo(_relay)).sources, [
      deepseek,
      bing,
      native,
    ]);
    final disabled = other.applyTo(_relay.copyWith(model: 'other'));
    expect(store.value.forModel(disabled).sources, isEmpty);
    expect(store.writes, 0);
    expect(store.value.sources, _saved.sources);
  });

  test('仅用外部时即使允许自动切换且外部结果为空，也不调用内置搜索', () async {
    final config = _relay.copyWith(
      apiKey: 'mock-model-key',
      modelCapabilities: const AiModelCapabilities(
        searchMode: AiSearchMode.externalOnly,
        searchAdapter: 'grok',
      ),
    );
    final saved = _saved.copyWith(sources: [native, deepseek], automatic: true);
    expect(saved.forModel(config).sources, [deepseek]);
    final noExternal = await ChatWebSearch.open(
      _Store(saved.copyWith(sources: [native])),
      config,
      enabled: true,
    );
    expect(noExternal.enabled, isFalse);
    expect(noExternal.directConfig, isNull);
    final route = await ChatWebSearch.open(_Store(saved), config, enabled: true);
    expect(route.routed, isTrue);
    expect(route.directConfig, isNull);
    final requests = <http.Request>[];
    var modelCalls = 0;
    final result = await route.run(
      query: 'Flutter',
      config: config,
      cancellation: AiChatCancellation(),
      privacy: AiPrivacyPolicy(),
      provider: AiProviderClient(
        clientFactory: () => MockClient((request) async {
          modelCalls++;
          return http.Response('', 503);
        }),
      ),
      client: WebSearchClient(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('{"results":[]}', 200);
        }),
      ),
    );
    expect(requests.single.url.host, 'api.deepseek.com');
    expect((result['structuredContent'] as Map)['total'], 0);
    expect(modelCalls, 0);
  });

  final hosts = {
    bing: 'www.bing.com',
    deepseek: 'api.deepseek.com',
    tavily: 'api.tavily.com',
    WebSearchEngine.brave: 'api.search.brave.com',
    WebSearchEngine.exa: 'api.exa.ai',
    WebSearchEngine.serper: 'google.serper.dev',
    WebSearchEngine.bocha: 'api.bocha.cn',
    WebSearchEngine.searxng: _relay.endpoint.host,
  };
  for (final source in WebSearchEngine.values.where((s) => s != native)) {
    testWidgets('${source.label} 未启用也能单独测试，返回后隐藏结果且不保存', (tester) async {
      final saved = _saved.copyWith(
        automatic: true,
        sources: [
          native,
          if (source != deepseek) deepseek,
          if (source != bing) bing,
        ],
        keys: Map.of(_saved.keys)..remove(source),
      );
      final store = _Store(saved);
      final requests = <http.Request>[];
      final mock = MockClient((request) async {
        requests.add(request);
        return _searchResult(source);
      });
      addTearDown(mock.close);
      await _open(tester, store, client: WebSearchClient(client: mock));
      final name = source.name;
      final probe = _field('test-$name');
      await _tap(tester, _field('details-$name'));
      expect(_enabled(tester, _source(source)), isFalse);
      final key = 'temporary-$name';
      if (source.needsKey || source.needsEndpoint) {
        await _tap(tester, probe);
        final error = source.needsKey
            ? '请填写 ${source.label} 的 API 密钥'
            : '请填写有效的 SearXNG 服务地址';
        expect(find.text(error), findsOneWidget);
        expect(requests, isEmpty);
        expect(store.writes, 0);
        await tester.enterText(
          _field(source.needsKey ? 'key-$name' : 'endpoint'),
          source.needsKey ? ' $key ' : _relay.baseUrl,
        );
        await tester.pumpAndSettle();
        expect(find.text(error), findsNothing);
      }
      await _tap(tester, probe);
      final request = requests.single;
      expect(request.url.host, hosts[source]);
      if (source.needsEndpoint) {
        expect(request.url.path, '${Uri.parse(_relay.baseUrl).path}/search');
      }
      final headers = request.headers;
      if (source.needsKey) {
        final header = switch (source) {
          WebSearchEngine.brave => 'X-Subscription-Token',
          WebSearchEngine.exa || WebSearchEngine.serper => 'x-api-key',
          _ => 'Authorization',
        };
        expect(
          headers[header],
          header == 'Authorization' ? 'Bearer $key' : key,
        );
        expect(headers.values.where((v) => v.contains(key)), hasLength(1));
      }
      final payload = '${request.url} ${request.body}';
      expect(payload, isNot(contains(key)));
      for (final secret in saved.keys.values) {
        expect('$headers $payload', isNot(contains(secret)));
      }
      expect(_enabled(tester, _source(source)), isFalse);
      expect(find.textContaining('搜索成功 · 1 条结果'), findsOneWidget);
      expect(store.writes, 0);
      await _tap(
        tester,
        find.byWidgetPredicate((w) => w is EcjtuBackAction && w.label == '返回AI'),
      );
      expect(_field('details-$name'), findsOneWidget);
      expect(probe, findsNothing);
      expect(find.textContaining('搜索成功'), findsNothing);
      expect(requests, hasLength(1));
      expect(store.writes, 0);
      expect(store.value, same(saved));
    });
  }

  testWidgets('服务目录顺序固定，详情启停不滚动，排序独立操作', (tester) async {
    final store = _Store(_saved);
    await _open(tester, store);
    expect(_field('details-native'), findsNothing);
    expect(find.textContaining('已识别'), findsNothing);
    expect(find.byType(EcjtuSwitch), findsOneWidget);
    final orderBefore = tester.getTopLeft(_field('details-bing'));
    await _tap(tester, _field('automatic'));
    await _tap(tester, _field('order'));
    expect(find.byType(EcjtuSwitch), findsNothing);
    expect(_field('rank-deepseek'), findsOneWidget);
    expect(_field('rank-bing'), findsOneWidget);
    final list = tester.widget<ReorderableListView>(_field('order-list'));
    list.onReorderItem!(1, 0);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(_field('rank-bing')).dy,
      lessThan(tester.getTopLeft(_field('rank-deepseek')).dy),
    );
    await _tap(tester, find.text('保存'));
    expect(store.value.sources, [bing, deepseek]);
    expect(store.value.automatic, isTrue);
    expect(tester.getTopLeft(_field('details-bing')), orderBefore);
    await _tap(tester, _field('details-bing'));
    final before = tester.getCenter(_source(bing));
    await _tap(tester, _source(bing));
    expect(tester.getCenter(_source(bing)), before);
    expect(_field('key-bing'), findsNothing);
    expect(_field('order-list'), findsNothing);
    await _tap(tester, find.text('保存'));
    expect(store.value.sources, [deepseek]);
    expect(store.value.keys, _saved.keys);
  });

  testWidgets('单独编辑服务，密钥不回显，空白保留，移除可撤销', (tester) async {
    final store = _Store(_saved);
    await _open(tester, store);
    await _tap(tester, _field('details-deepseek'));
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: _field('key-deepseek'),
              matching: find.byType(EditableText),
            ),
          )
          .obscureText,
      isTrue,
    );
    expect(find.text('original'), findsNothing);
    await tester.enterText(_field('key-deepseek'), '   ');
    await _tap(tester, find.text('保存'));
    expect(store.value.keys, _saved.keys);
    await _tap(tester, _field('details-deepseek'));
    await _tap(tester, _field('delete-deepseek'));
    expect(_enabled(tester, _source(deepseek)), isFalse);
    await _tap(tester, _field('delete-deepseek'));
    expect(_enabled(tester, _source(deepseek)), isTrue);
    await _tap(tester, _field('delete-deepseek'));
    await _tap(tester, find.text('取消'));
    expect(store.value.keys, _saved.keys);
    await _tap(tester, _field('details-deepseek'));
    await _tap(tester, _field('delete-deepseek'));
    await _tap(tester, find.text('保存'));
    expect(store.value.sources, [bing]);
    expect(store.value.keys, {WebSearchEngine.exa: 'other'});
  });

  testWidgets('SearXNG 地址校验与密钥分开', (tester) async {
    final store = _Store(_saved);
    await _open(tester, store);
    await _tap(tester, _field('details-searxng'));
    await _tap(tester, _source(WebSearchEngine.searxng));
    expect(_field('key-searxng'), findsNothing);
    await tester.enterText(_field('endpoint'), 'invalid');
    await _tap(tester, find.text('保存'));
    expect(store.writes, 0);
    expect(find.textContaining('有效的 SearXNG'), findsOneWidget);
    await tester.enterText(_field('endpoint'), _relay.baseUrl);
    await _tap(tester, find.text('保存'));
    expect(store.value.endpoint, _relay.baseUrl);
    expect(store.value.keys, _saved.keys);
  });

  testWidgets('搜索源分别校验并保存条数、超时，保留旧的内置优先级', (tester) async {
    final store = _Store(_saved.copyWith(sources: [native, deepseek, bing]));
    await _open(tester, store);
    await _tap(tester, _field('details-tavily'));
    await _tap(tester, _source(tavily));
    await _tap(tester, find.text('保存'));
    expect(find.textContaining('请填写 Tavily'), findsOneWidget);
    await tester.enterText(_field('key-tavily'), ' sample ');
    await tester.enterText(_field('timeout-tavily'), '0');
    await _tap(tester, find.text('保存'));
    expect(store.writes, 0);
    await tester.enterText(_field('timeout-tavily'), '240');
    await tester.enterText(_field('count-tavily'), '${tavily.maxResults + 1}');
    await _tap(tester, find.text('保存'));
    expect(find.textContaining('1 至 ${tavily.maxResults}'), findsOneWidget);
    await tester.enterText(_field('count-tavily'), '${tavily.maxResults}');
    await _tap(tester, find.text('保存'));
    expect(store.value.sources, [native, deepseek, bing, tavily]);
    expect(store.value.keyFor(tavily), 'sample');
    expect(store.value.timeoutFor(tavily), 240);
    expect(store.value.limitFor(tavily), tavily.maxResults);
    expect(store.value.limitFor(deepseek), 5);
    expect(store.value.timeoutFor(native), 45);
  });

  for (final protocol in AiProviderProtocol.values) {
    test('${protocol.name} 兼容配置按模型隔离，手选与还原', () {
      final config = _relay.copyWith(protocol: protocol);
      final other = config.copyWith(model: 'another');
      final compatible = WebSearchSettings.adaptersFor(protocol);
      final initial = _saved.withOverride(other, compatible.first);
      final provider = protocol == AiProviderProtocol.anthropicMessages
          ? compatible.last
          : ProviderWebSearch.grok;
      final manual = initial.withOverride(config, provider);
      final target = manual.nativeConfigFor(config)!;
      expect(target.model, config.model);
      expect(target.endpoint.host, config.endpoint.host);
      expect(ProviderWebSearch.match(target), provider);
      final restored = manual.withOverride(config, null);
      expect(restored.overrideFor(config), isNull);
      expect(restored.overrideFor(other), compatible.first);
    });
  }
  testWidgets('读取失败禁止覆盖，保存失败可带原草稿重试', (tester) async {
    final store = _Store(_saved)..failRead = true;
    await _open(tester, store);
    expect(_field('automatic'), findsNothing);
    expect(find.text('无法读取本机的联网搜索设置'), findsOneWidget);
    expect(find.textContaining('private storage error'), findsNothing);
    final save = tester.widget<AiChatAction>(
      find.byWidgetPredicate((w) => w is AiChatAction && w.label == '保存'),
    );
    expect(save.onPressed, isNull);
    expect(store.writes, 0);
    store.failRead = false;
    await _tap(tester, find.text('重试'));
    expect(store.reads, 2);
    await _tap(tester, _field('details-deepseek'));
    expect(_input(tester, 'key-deepseek'), isEmpty);
    expect(
      find.descendant(of: _field('key-deepseek'), matching: find.text('已保存')),
      findsOneWidget,
    );
    await tester.enterText(_field('key-deepseek'), 'replacement');
    store.failWrite = true;
    await _tap(tester, find.text('保存'));
    expect(find.textContaining('保存失败'), findsOneWidget);
    expect(find.textContaining('private storage error'), findsNothing);
    expect(_input(tester, 'key-deepseek'), 'replacement');
    store.failWrite = false;
    await _tap(tester, find.text('保存'));
    expect(store.value.keyFor(deepseek), 'replacement');
    expect(store.value.keyFor(WebSearchEngine.exa), 'other');
    expect(store.writes, 1);
  });

  testWidgets('手机目录重试后返回丢弃改动，启停不移动服务行', (tester) async {
    final store = _Store(_saved)..failRead = true;
    await _open(tester, store, phone: true);
    expect(find.byTooltip('保存'), findsNothing);
    store.failRead = false;
    await _tap(tester, find.text('重试'));
    await _tap(tester, _field('details-deepseek'));
    final position = tester.getTopLeft(_source(deepseek));
    await _tap(tester, _source(deepseek));
    expect(tester.getTopLeft(_source(deepseek)), position);
    await _tap(tester, find.byTooltip('返回设置'));
    expect(_field('details-deepseek'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回设置'));
    expect(store.writes, 0);
    expect(find.text('AI设置'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('联网搜索')).dy,
      lessThan(tester.getTopLeft(find.text('对话偏好')).dy),
    );
    await selectAiSettingsSection(tester, AiChatSettingsSection.webSearch);
    await _tap(tester, _field('details-deepseek'));
    expect(_enabled(tester, _source(deepseek)), isTrue);
    expect(store.value.keys, _saved.keys);
  });

  testWidgets('手机窄屏大字、键盘和保存后的返回层级', (tester) async {
    final store = _Store();
    await _open(tester, store, phone: true);
    await _tap(tester, _field('automatic'));
    await _tap(tester, _field('details-deepseek'));
    await _tap(tester, _source(deepseek));
    await tester.enterText(_field('count-deepseek'), '7');
    await tester.enterText(_field('key-deepseek'), 'mobile');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(_input(tester, 'key-deepseek'), 'mobile');
    await _tap(tester, find.byTooltip('保存'));
    expect(store.value.sources, [deepseek]);
    expect(store.value.automatic, isTrue);
    expect(store.value.keyFor(deepseek), 'mobile');
    expect(store.value.limitFor(deepseek), 7);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(_field('details-deepseek'), findsOneWidget);
    await _tap(tester, _field('details-deepseek'));
    expect(_input(tester, 'key-deepseek'), isEmpty);
    expect(store.writes, 1);
    expect(tester.takeException(), isNull);
  });
}
