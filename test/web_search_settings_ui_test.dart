import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/ai/ai_chat_settings_port.dart';
import 'package:huazhu/features/ai/chat_settings_dialog.dart';
import 'package:huazhu/features/ai/provider_models.dart';
import 'package:huazhu/features/ai/provider_web_search.dart';
import 'package:huazhu/features/ai/web_search_settings.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_widgets.dart';
import 'package:huazhu/widgets/mobile_sheet.dart';

import 'ai_chat_settings_test_helpers.dart';

class _Port extends Fake implements AiChatSettingsPort, AiChatServicesPort {
  _Port(this.config);

  final AiProviderConfig config;

  @override
  Future<AiChatSettingsSnapshot> read() async => AiChatSettingsSnapshot(
    configuration: config,
    hasApiKey: false,
    availableModels: const [],
    multiAccountInteractionAvailable: false,
    supportsServices: true,
  );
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

Future<void> _chooseAdapter(
  WidgetTester tester,
  ProviderWebSearch? provider,
) async {
  final select = tester.widget<EcjtuSelectBox<String>>(_field('adapter'));
  final name = provider?.name ?? '';
  expect(select.items, contains(name));
  select.onChanged(name);
  await tester.pumpAndSettle();
}

Future<void> _open(
  WidgetTester tester,
  _Store store, {
  AiProviderConfig config = _deepSeek,
  bool phone = false,
}) async {
  final dialog = AiChatSettingsDialog(
    port: _Port(config),
    webSearchStore: store,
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

  testWidgets('默认全部关闭，内置和外部可同时启用，关闭自动切换时保留顺序', (tester) async {
    final store = _Store();
    await _open(tester, store);
    expect(find.text('自动切换搜索源'), findsOneWidget);
    expect(_enabled(tester, _field('automatic')), isFalse);
    for (final source in WebSearchEngine.values) {
      expect(_enabled(tester, _source(source)), isFalse);
    }
    expect(find.byType(TextFormField), findsNothing);
    await _tap(tester, _source(native));
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('高级设置'), findsNothing);
    await _tap(tester, _field('details-native'));
    expect(find.textContaining('已识别为 DeepSeek'), findsOneWidget);
    expect(_field('adapter'), findsNothing);
    expect(_field('timeout-native'), findsNothing);
    await _tap(tester, _source(bing));
    expect(find.byType(TextFormField), findsNothing);
    await _tap(tester, _field('details-bing'));
    expect(find.textContaining('无需密钥'), findsOneWidget);
    await _tap(tester, _field('up-bing'));
    expect(
      tester.getTopLeft(_source(bing)).dy,
      lessThan(tester.getTopLeft(_source(native)).dy),
    );
    await _tap(tester, _field('automatic'));
    expect(find.textContaining('按顺序尝试'), findsOneWidget);
    await _tap(tester, _field('automatic'));
    expect(find.textContaining('只使用排在第一位'), findsOneWidget);
    expect(store.writes, 0);
    await _tap(tester, find.text('保存'));
    expect(store.value.sources, [bing, native]);
    expect(store.value.automatic, isFalse);
    expect(store.value.keys, isEmpty);
    await _tap(tester, _source(bing));
    await _tap(tester, _source(native));
    await _tap(tester, find.text('保存'));
    expect(store.value.sources, isEmpty);
  });

  testWidgets('来源依次验证，折叠和排序保留各自密码，空白保留已存密钥', (tester) async {
    final store = _Store(_saved);
    await _open(tester, store);
    await _tap(tester, _field('details-deepseek'));
    final password = tester.widget<EditableText>(
      find.descendant(
        of: _field('key-deepseek'),
        matching: find.byType(EditableText),
      ),
    );
    expect(password.obscureText, isTrue);
    expect(password.controller.text, isEmpty);
    expect(find.text('original'), findsNothing);
    await tester.enterText(_field('key-deepseek'), '   ');
    await _tap(tester, _source(tavily));
    expect(_input(tester, 'key-tavily'), isEmpty);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(_field('count-tavily'), findsNothing);
    expect(_field('timeout-tavily'), findsNothing);
    await _tap(tester, _source(WebSearchEngine.brave));
    expect(_field('key-tavily'), findsNothing);
    await tester.enterText(_field('key-brave'), 'second');
    await _tap(tester, find.text('保存'));
    expect(store.writes, 0);
    expect(find.textContaining('请填写 Tavily'), findsOneWidget);
    await tester.enterText(_field('key-tavily'), '  first  ');
    await _tap(tester, _field('down-tavily'));
    expect(_input(tester, 'key-tavily'), '  first  ');
    await _tap(tester, _field('details-brave'));
    expect(_input(tester, 'key-brave'), 'second');
    await _tap(tester, find.text('保存'));
    expect(store.value.sources, [
      deepseek,
      bing,
      WebSearchEngine.brave,
      tavily,
    ]);
    expect(store.value.keys, {
      ..._saved.keys,
      tavily: 'first',
      WebSearchEngine.brave: 'second',
    });
    await _tap(tester, _field('details-brave'));
    expect(_input(tester, 'key-brave'), isEmpty);
  });

  testWidgets('删除可撤销，取消还原优先级，保存仅移除对应来源和密钥', (tester) async {
    final store = _Store(_saved);
    await _open(tester, store);
    await _tap(tester, _field('details-deepseek'));
    await _tap(tester, _field('delete-deepseek'));
    expect(_enabled(tester, _source(deepseek)), isFalse);
    await _tap(tester, _field('delete-deepseek'));
    expect(_enabled(tester, _source(deepseek)), isTrue);
    await _tap(tester, _field('up-bing'));
    await _tap(tester, _field('delete-deepseek'));
    await _tap(tester, find.text('取消'));
    expect(store.writes, 0);
    expect(_enabled(tester, _source(deepseek)), isTrue);
    expect(
      tester.getTopLeft(_source(deepseek)).dy,
      lessThan(tester.getTopLeft(_source(bing)).dy),
    );
    await _tap(tester, _field('details-deepseek'));
    await _tap(tester, _field('delete-deepseek'));
    await _tap(tester, find.text('保存'));
    expect(store.value.sources, [bing]);
    expect(store.value.keys, {WebSearchEngine.exa: 'other'});
  });

  testWidgets('SearXNG 验证服务地址并保留其他来源密钥', (tester) async {
    final store = _Store(_saved);
    await _open(tester, store);
    await _tap(tester, _source(WebSearchEngine.searxng));
    expect(_field('key-searxng'), findsNothing);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(_field('timeout-searxng'), findsNothing);
    expect(find.textContaining('JSON'), findsOneWidget);
    await tester.enterText(
      _field('endpoint'),
      'https://example.invalid/?q=demo',
    );
    await _tap(tester, find.text('保存'));
    expect(store.writes, 0);
    expect(find.textContaining('有效的 SearXNG'), findsOneWidget);
    const address = 'https://example.invalid/searxng';
    await tester.enterText(_field('endpoint'), address);
    await _tap(tester, _field('details-bing'));
    expect(_field('endpoint'), findsNothing);
    await _tap(tester, find.text('保存'));
    expect(store.value.endpoint, address);
    expect(store.value.keys, _saved.keys);
  });

  testWidgets('等待秒数和结果条数按来源校验和保存，内置只设置等待秒数', (tester) async {
    final store = _Store(
      _saved.copyWith(keys: {..._saved.keys, tavily: 'sample'}),
    );
    await _open(tester, store);
    await _tap(tester, _source(native));
    await _tap(tester, _field('details-native'));
    await _tap(tester, _field('advanced-native'));
    expect(_input(tester, 'timeout-native'), '45');
    expect(_field('count-native'), findsNothing);
    await tester.enterText(_field('timeout-native'), '181');
    await _tap(tester, find.text('保存'));
    expect(find.textContaining('1 至 180'), findsOneWidget);
    await tester.enterText(_field('timeout-native'), '180');
    await _tap(tester, _source(tavily));
    expect(_field('key-tavily'), findsNothing);
    await _tap(tester, _field('details-tavily'));
    expect(_field('timeout-tavily'), findsNothing);
    await _tap(tester, _field('advanced-tavily'));
    expect(_input(tester, 'count-tavily'), '5');
    expect(_input(tester, 'timeout-tavily'), '15');
    await tester.enterText(_field('timeout-tavily'), '1');
    await tester.enterText(_field('count-tavily'), '${tavily.maxResults + 1}');
    await _tap(tester, _field('advanced-tavily'));
    expect(_field('count-tavily'), findsNothing);
    await _tap(tester, _field('details-deepseek'));
    expect(_field('count-deepseek'), findsNothing);
    await _tap(tester, _field('advanced-deepseek'));
    await tester.enterText(_field('count-deepseek'), '${deepseek.maxResults}');
    await _tap(tester, find.text('保存'));
    expect(find.textContaining('1 至 ${tavily.maxResults}'), findsOneWidget);
    expect(store.writes, 0);
    await tester.enterText(_field('count-tavily'), '${tavily.maxResults}');
    await _tap(tester, find.text('保存'));
    expect(store.value.timeoutFor(native), 180);
    expect(store.value.timeoutFor(tavily), 1);
    expect(store.value.limitFor(tavily), tavily.maxResults);
    expect(store.value.limitFor(deepseek), deepseek.maxResults);
    expect(store.value.limitFor(bing), 5);
  });

  for (final (model, brand) in [
    ('openai/gpt-4o', 'OpenAI'),
    ('xai/grok-4.7', 'Grok'),
  ]) {
    testWidgets('Chat 中转站自动识别 $model，手选适配收在高级中', (tester) async {
      final config = _relay.copyWith(
        protocol: AiProviderProtocol.chatCompletions,
        model: model,
      );
      final store = _Store();
      await _open(tester, store, config: config);
      await _tap(tester, _source(native));
      expect(find.text('高级设置'), findsNothing);
      await _tap(tester, _field('details-native'));
      expect(find.textContaining('已识别为 $brand'), findsOneWidget);
      expect(_field('adapter'), findsNothing);
      await _tap(tester, _field('advanced-native'));
      expect(find.text('自动识别'), findsOneWidget);
      await _tap(tester, find.text('保存'));
      expect(store.value.overrideFor(config), isNull);
      expect(
        store.value.nativeConfigFor(config)?.protocol,
        AiProviderProtocol.responses,
      );
    });
  }

  for (final protocol in AiProviderProtocol.values) {
    testWidgets('未识别的 ${protocol.name} 只列兼容适配，手选和还原按模型隔离', (tester) async {
      final config = _relay.copyWith(protocol: protocol);
      final other = config.copyWith(model: 'another');
      final compatible = WebSearchSettings.adaptersFor(protocol);
      final initial = _saved.withOverride(other, compatible.first);
      final store = _Store(initial);
      await _open(tester, store, config: config);
      await _tap(tester, _source(native));
      await _tap(tester, _field('details-native'));
      expect(find.textContaining('未识别当前模型'), findsOneWidget);
      expect(_field('adapter'), findsNothing);
      await _tap(tester, _field('advanced-native'));
      final select = tester.widget<EcjtuSelectBox<String>>(_field('adapter'));
      expect(select.items, ['', ...compatible.map((p) => p.name)]);
      expect(
        select.items.map(select.labelBuilder).toSet(),
        hasLength(select.items.length),
      );
      final provider = protocol != AiProviderProtocol.anthropicMessages
          ? ProviderWebSearch.grok
          : compatible.last;
      await _chooseAdapter(tester, provider);
      expect(store.value.overrideFor(config), isNull);
      await _tap(tester, find.text('保存'));
      expect(store.value.overrideFor(config), provider);
      if (provider == ProviderWebSearch.grok) {
        final target = store.value.nativeConfigFor(config)!;
        expect(target.protocol, AiProviderProtocol.responses);
        expect(target.model, config.model);
        expect(target.endpoint.host, config.endpoint.host);
        expect(ProviderWebSearch.match(target), provider);
      }
      expect(store.value.overrideFor(other), compatible.first);
      await _tap(tester, _field('details-native'));
      expect(_field('adapter'), findsNothing);
      await _tap(tester, _field('advanced-native'));
      await _chooseAdapter(tester, null);
      await _tap(tester, find.text('保存'));
      expect(store.value.overrideFor(config), isNull);
      expect(store.value.overrideFor(other), compatible.first);
    });
  }

  testWidgets('读取失败禁止覆盖，保存失败可带原草稿重试', (tester) async {
    final store = _Store(_saved)..failRead = true;
    await _open(tester, store);
    expect(_field('automatic'), findsNothing);
    expect(find.text('无法读取本机的联网搜索设置'), findsOneWidget);
    expect(find.textContaining('private storage error'), findsNothing);
    final save = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '保存'),
    );
    expect(save.onPressed, isNull);
    expect(store.writes, 0);
    store.failRead = false;
    await _tap(tester, find.text('重试'));
    expect(store.reads, 2);
    await _tap(tester, _field('details-deepseek'));
    expect(_input(tester, 'key-deepseek'), isEmpty);
    expect(find.text('已保存 · 留空保留'), findsOneWidget);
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

  testWidgets('手机读取失败后重试，返回目录丢弃改动', (tester) async {
    final store = _Store(_saved)..failRead = true;
    await _open(tester, store, phone: true, config: const AiProviderConfig());
    expect(find.byTooltip('保存'), findsNothing);
    store.failRead = false;
    await _tap(tester, find.text('重试'));
    expect(find.byTooltip('保存'), findsOneWidget);
    await _tap(tester, _source(native));
    await _tap(tester, _field('details-native'));
    expect(find.textContaining('「模型服务」'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回设置'));
    expect(store.writes, 0);
    await selectAiSettingsSection(tester, AiChatSettingsSection.webSearch);
    expect(_enabled(tester, _source(native)), isFalse);
    expect(store.value.keys, _saved.keys);
  });

  testWidgets('手机窄屏大字可排序、自动切换并在键盘上方保存', (tester) async {
    final store = _Store();
    await _open(tester, store, phone: true);
    await _tap(tester, _field('automatic'));
    await _tap(tester, _source(bing));
    await _tap(tester, _source(deepseek));
    await _tap(tester, _field('up-deepseek'));
    expect(_field('count-deepseek'), findsNothing);
    await _tap(tester, _field('advanced-deepseek'));
    await tester.enterText(_field('count-deepseek'), '7');
    await _tap(tester, _field('advanced-deepseek'));
    expect(_field('count-deepseek'), findsNothing);
    await tester.enterText(_field('key-deepseek'), 'mobile');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(_input(tester, 'key-deepseek'), 'mobile');
    await _tap(tester, find.byTooltip('保存'));
    expect(store.value.sources, [deepseek, bing]);
    expect(store.value.automatic, isTrue);
    expect(store.value.keyFor(deepseek), 'mobile');
    expect(store.value.limitFor(deepseek), 7);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('ai-settings-nav-webSearch')),
      findsOneWidget,
    );
    await selectAiSettingsSection(tester, AiChatSettingsSection.webSearch);
    await _tap(tester, _field('details-deepseek'));
    expect(_input(tester, 'key-deepseek'), isEmpty);
    expect(store.writes, 1);
    expect(tester.takeException(), isNull);
  });
}
