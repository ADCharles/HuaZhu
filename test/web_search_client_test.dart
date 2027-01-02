import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/gbk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:huazhu/features/ai/provider_models.dart';
import 'package:huazhu/features/ai/web_search_client.dart';
import 'package:huazhu/features/ai/web_search_settings.dart';

const _query = '天气 C++ & x=1#2';
const _link = 'https://example.org/news?item=1';
const _date = '2026-10-30T10:00:00+08:00';
const _page = {'title': '网页', 'url': _link};
const _result = {..._page, 'snippet': '摘要 内容', 'date': _date};
const _endpoint = 'https://search.example.org/tools/';
const _secret = 'only-for-offline-tests';

WebSearchSettings _settings(WebSearchEngine engine) => WebSearchSettings(
  sources: [engine],
  endpoint: _endpoint,
  keys: {
    for (final value in WebSearchEngine.values) value: '$_secret-${value.name}',
  },
);

MockClient _reply(
  Object body, {
  List<http.Request>? requests,
  int status = 200,
}) => MockClient((request) async {
  requests?.add(request);
  return http.Response.bytes(
    utf8.encode(body is String ? body : jsonEncode(body)),
    status,
    headers: {
      if (status == 302) 'location': 'https://other.example.org/$_secret',
    },
  );
});

Future<List<Map<String, String>>> _search(
  WebSearchEngine engine,
  http.Client client, {
  AiChatCancellation? cancellation,
  int limit = 5,
}) => WebSearchClient(client: client).search(
  settings: _settings(engine),
  query: ' $_query ',
  cancellation: cancellation ?? AiChatCancellation(),
  limit: limit,
);

Matcher _failure([String? reason]) => throwsA(
  isA<AiProviderException>()
      .having((e) => e.code, 'code', 'web_search')
      .having(
        (e) => e.message,
        'message',
        allOf([
          isNot(contains(_secret)),
          isNot(contains(_query)),
          if (reason != null) contains(reason),
        ]),
      ),
);

void main() {
  test('搜索原文按编码提取正文，跳转不带认证信息或 Cookie', () async {
    final calls = <http.Request>[];
    final client = WebSearchClient(
      client: MockClient((request) async {
        calls.add(request);
        if (calls.length == 1) {
          return http.Response(
            '',
            302,
            headers: {'location': '/news.html', 'set-cookie': 'private=1'},
          );
        }
        return http.Response.bytes(
          gbk.encode(
            '<html><head><meta charset="gb2312"><title>公告全文</title></head>'
            '<body><nav>导航菜单</nav><article><p>图书馆调整开放时间。</p>'
            '<p>周末照常开放，入馆请在一楼登记，感谢配合。</p></article>'
            '<script>无效脚本</script></body></html>',
          ),
          200,
          headers: {'content-type': 'text/html'},
        );
      }),
    );
    final article = await client.read(
      Uri.parse('$_link#abc'),
      timeLimit: const Duration(seconds: 5),
      cancellation: AiChatCancellation(),
    );
    expect(article.title, '公告全文');
    expect(article.text, contains('开放时间。\n周末照常'));
    expect(article.text, isNot(contains('导航菜单')));
    expect(article.text, isNot(contains('无效脚本')));
    expect(calls.length, 2);
    expect(calls.first.url.fragment, isEmpty);
    expect(calls.last.url.path, '/news.html');
    for (final r in calls) {
      expect(r.followRedirects, isFalse);
      expect(
        r.headers.keys.map((k) => k.toLowerCase()),
        isNot(anyOf(contains('authorization'), contains('cookie'))),
      );
    }
  });

  test('来源和每次跳转均限制为公开网页', () async {
    for (final bad in [
      'http://localhost/index',
      'http://127.0.0.1/',
      'https://[::1]/',
      'https://[::ffff:127.0.0.1]/',
      'https://192.168.1.4',
      'https://172.16.2.1/',
      'https://10.0.0.2/',
      'https://169.254.169.254/',
      'file:///a',
      'https://user@example.org/',
      'https://example.org:8443/',
    ]) {
      var count = 0;
      final client = WebSearchClient(
        client: MockClient((request) async {
          count++;
          return http.Response('', 302, headers: {'location': bad});
        }),
      );
      for (final url in [bad, _link]) {
        await expectLater(
          client.read(
            Uri.parse(url),
            timeLimit: const Duration(seconds: 2),
            cancellation: AiChatCancellation(),
          ),
          throwsA(isA<AiProviderException>()),
        );
      }
      expect(count, 1, reason: bad);
    }
  });

  test('正文读取可被取消，不保留未完成结果', () async {
    final cancel = AiChatCancellation();
    final pending = Completer<http.Response>();
    final client = WebSearchClient(client: MockClient((_) => pending.future));
    final read = client.read(
      Uri.parse(_link),
      timeLimit: const Duration(seconds: 3),
      cancellation: cancel,
    );
    cancel.cancel();
    await expectLater(
      read,
      throwsA(
        isA<AiProviderException>().having((e) => e.code, 'code', 'cancelled'),
      ),
    );
    pending.complete(http.Response('late', 200));
  });
  const postCases = [
    (
      WebSearchEngine.deepseek,
      'https://api.deepseek.com/v1/tools/search',
      {'query': _query, 'count': 3, 'need_content': false},
      {
        'type': 'text',
        'results': [
          {..._page, 'date': _date, 'summary': '摘要 内容', 'snippet': '短摘要'},
        ],
      },
    ),
    (
      WebSearchEngine.tavily,
      'https://api.tavily.com/search',
      {'query': _query, 'max_results': 3, 'include_published_date': true},
      {
        'results': [
          {..._page, 'content': '摘要\n 内容', 'published_date': _date},
        ],
      },
    ),
    (
      WebSearchEngine.exa,
      'https://api.exa.ai/search',
      {
        'query': _query,
        'numResults': 3,
        'contents': {'highlights': true},
      },
      {
        'results': [
          {
            ..._page,
            'highlights': ['摘要', '内容'],
            'publishedDate': _date,
          },
        ],
      },
    ),
    (
      WebSearchEngine.serper,
      'https://google.serper.dev/search',
      {'q': _query, 'num': 3},
      {
        'organic': [
          {'title': '网页', 'link': _link, 'snippet': '摘要 内容', 'date': _date},
        ],
      },
    ),
    (
      WebSearchEngine.bocha,
      'https://api.bocha.cn/v1/web-search',
      {'query': _query, 'count': 3, 'summary': true},
      {
        'code': 200,
        'data': {
          'webPages': {
            'value': [
              {
                'name': '网页',
                'url': _link,
                'summary': '摘要 内容',
                'snippet': '短摘要',
                'datePublished': _date,
              },
            ],
          },
        },
      },
    ),
  ];
  for (final (engine, url, payload, response) in postCases) {
    test('${engine.label} 请求使用独立密钥并保留结果摘要与时间', () async {
      final requests = <http.Request>[];
      final rows = await _search(
        engine,
        _reply(response, requests: requests),
        limit: 3,
      );
      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.toString(), url);
      expect(request.followRedirects, isFalse);
      expect(request.headers['content-type'], startsWith('application/json'));
      expect(jsonDecode(request.body), payload);
      final key = '$_secret-${engine.name}';
      if (engine == WebSearchEngine.exa || engine == WebSearchEngine.serper) {
        expect(request.headers['x-api-key'], key);
        expect(request.headers['authorization'], isNull);
      } else {
        expect(request.headers['authorization'], 'Bearer $key');
        expect(request.headers['x-api-key'], isNull);
      }
      expect(
        request.headers.values.where((value) => value.contains(_secret)),
        hasLength(1),
      );
      expect(rows, [_result]);
    });
  }

  test('Brave 只请求网页，限制条数并清理 HTML 标记', () async {
    final requests = <http.Request>[];
    final rows = await _search(
      WebSearchEngine.brave,
      _reply({
        'web': {
          'results': [
            {
              ..._page,
              'description': '<strong>摘要</strong>&nbsp;内容',
              'page_age': _date,
            },
          ],
        },
      }, requests: requests),
      limit: 100,
    );
    final request = requests.single;
    expect(request.method, 'GET');
    expect(request.url.origin, 'https://api.search.brave.com');
    expect(request.url.path, '/res/v1/web/search');
    expect(request.url.queryParameters, {
      'q': _query,
      'count': '20',
      'result_filter': 'web',
      'text_decorations': 'false',
    });
    expect(request.headers['x-subscription-token'], '$_secret-brave');
    expect(request.headers['authorization'], isNull);
    expect(request.followRedirects, isFalse);
    expect(rows, [_result]);
  });

  test('SearXNG 支持带路径的实例及完整搜索地址，使用 JSON 且不带密钥', () async {
    for (final endpoint in [
      _endpoint,
      '${_endpoint}search',
      '${_endpoint}search/',
    ]) {
      final requests = <http.Request>[];
      final client = _reply({
        'results': [
          {..._page, 'content': '摘要 内容', 'publishedDate': _date},
        ],
        'unresponsive_engines': [
          ['example', 'timeout'],
        ],
      }, requests: requests);
      final rows = await WebSearchClient(client: client).search(
        settings: _settings(
          WebSearchEngine.searxng,
        ).copyWith(endpoint: endpoint),
        query: _query,
        cancellation: AiChatCancellation(),
      );
      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.url.path, '/tools/search');
      expect(request.url.host, 'search.example.org');
      expect(request.url.queryParameters, {'q': _query, 'format': 'json'});
      expect(request.headers.toString(), isNot(contains(_secret)));
      expect(request.followRedirects, isFalse);
      expect(rows, [_result]);
    }
  });

  test('Bing 只允许一次区域跳转，保留原搜索词，不继承返回的参数', () async {
    final urls = <Uri>[];
    final rows = await _search(
      WebSearchEngine.bing,
      MockClient((request) async {
        urls.add(request.url);
        if (urls.length == 1) {
          return http.Response(
            '',
            302,
            headers: {'location': 'https://cn.bing.com/search?q=other&sid=xx'},
          );
        }
        return http.Response(
          '<rss><channel><item><title>Result</title><link>$_link</link></item></channel></rss>',
          200,
        );
      }),
    );
    expect(urls.last, urls.first.replace(host: 'cn.bing.com'));
    expect(rows.single['url'], _link);
  });

  test('搜索来源各自校验条数和搜索词长度', () async {
    final requests = <http.Request>[];
    final client = WebSearchClient(
      client: _reply({'results': []}, requests: requests),
    );
    final query = '示例' * 340;
    for (final engine in [
      WebSearchEngine.deepseek,
      WebSearchEngine.tavily,
      WebSearchEngine.exa,
    ]) {
      await client.search(
        settings: _settings(engine).withLimits(engine, count: 100),
        query: engine == WebSearchEngine.deepseek ? query : _query,
        cancellation: AiChatCancellation(),
      );
    }
    expect(jsonDecode(requests[0].body)['count'], 50);
    expect(jsonDecode(requests[1].body)['max_results'], 20);
    expect(jsonDecode(requests[2].body)['numResults'], 100);
    await expectLater(
      client.search(
        settings: _settings(WebSearchEngine.brave),
        query: query,
        cancellation: AiChatCancellation(),
      ),
      _failure('过长'),
    );
    expect(requests, hasLength(3));
  });

  test('Bing 免密 RSS 解析 XML 实体、CDATA、日期并清除脚本', () async {
    final requests = <http.Request>[];
    final rows = await _search(
      WebSearchEngine.bing,
      _reply('''
      <?xml version="1.0" encoding="utf-8"?>
      <rss version="2.0"><channel><item>
        <title>A &amp; B</title><link>$_link&amp;b=2</link>
        <description><![CDATA[<b>摘要</b> <script>bad()</script>内容]]></description>
        <pubDate>Tue, 10 Mar 2026 09:30:00 GMT</pubDate>
      </item></channel></rss>''', requests: requests),
    );
    final request = requests.single;
    expect(request.method, 'GET');
    expect(request.url.origin, 'https://www.bing.com');
    expect(request.url.path, '/search');
    expect(request.url.queryParameters, {
      'q': _query,
      'format': 'rss',
      'count': '5',
    });
    expect(request.headers.toString(), isNot(contains(_secret)));
    expect(request.followRedirects, isFalse);
    expect(rows.single, {
      'title': 'A & B',
      'url': '$_link&b=2',
      'snippet': '摘要 内容',
      'date': 'Tue, 10 Mar 2026 09:30:00 GMT',
    });
  });

  test('Bing 返回网页时本地还原目标网址，跳过广告和损坏的链接', () async {
    final encoded = base64Url.encode(utf8.encode(_link)).replaceAll('=', '');
    final requests = <http.Request>[];
    final rows = await _search(
      WebSearchEngine.bing,
      _reply('''
      <ol id="b_results">
        <li class="b_ad"><h2><a href="https://ads.example.org">广告</a></h2></li>
        <li class="b_algo"><h2><a href="/ck/a?u=a1*">失效</a></h2></li>
        <li class="b_algo"><h2><a href="https://www.bing.com/ck/a?u=a1$encoded">网页</a></h2>
          <div class="b_caption"><p>摘要 <strong>内容</strong></p></div></li>
      </ol>''', requests: requests),
    );
    expect(rows.single, {..._page, 'snippet': '摘要 内容'});
    expect(requests, hasLength(1));
  });

  test('关闭、原生、缺密钥、无效实例和空查询均在发送前拦截', () async {
    final requests = <http.Request>[];
    final client = WebSearchClient(client: _reply({}, requests: requests));
    final searx = _settings(WebSearchEngine.searxng);
    for (final settings in [
      const WebSearchSettings(),
      _settings(WebSearchEngine.native),
      _settings(WebSearchEngine.deepseek).copyWith(keys: {}),
      _settings(
        WebSearchEngine.tavily,
      ).copyWith(keys: {WebSearchEngine.tavily: '$_secret\r\nX-Invalid: 0'}),
      for (final endpoint in [
        '',
        'file:///tmp',
        'https://name:pass@example.org',
        'https://example.org/?key=$_secret',
        'https://example.org/#section',
      ])
        searx.copyWith(endpoint: endpoint),
    ]) {
      await expectLater(
        client.search(
          settings: settings,
          query: _query,
          cancellation: AiChatCancellation(),
        ),
        _failure(),
      );
    }
    await expectLater(
      client.search(
        settings: searx,
        query: '  ',
        cancellation: AiChatCancellation(),
      ),
      _failure('搜索内容'),
    );
    expect(requests, isEmpty);
  });

  test('明确的空列表和 Bing 空结果提示可返回空结果', () async {
    for (final (engine, body) in <(WebSearchEngine, Object)>[
      (
        WebSearchEngine.bing,
        '<rss><channel><title>Bing</title>'
            '<link>https://www.bing.com/search?q=${Uri.encodeQueryComponent(_query)}</link>'
            '</channel></rss>',
      ),
      (
        WebSearchEngine.bing,
        '<ol id="b_results"><li class="b_no">没有找到相关结果</li></ol>',
      ),
      (WebSearchEngine.deepseek, {'type': 'text', 'results': []}),
      (
        WebSearchEngine.brave,
        {
          'web': {'results': []},
        },
      ),
      (
        WebSearchEngine.bocha,
        {
          'code': 200,
          'data': {
            'webPages': {'value': []},
          },
        },
      ),
      (WebSearchEngine.serper, {'organic': []}),
      (WebSearchEngine.searxng, {'results': [], 'unresponsive_engines': []}),
    ]) {
      expect(await _search(engine, _reply(body)), isEmpty, reason: engine.name);
    }
  });

  test('Bing 验证和不可识别的页面只请求一次并报错', () async {
    for (final body in [
      '<div id="b_captcha">请完成验证</div><ol id="b_results"><li class="b_no">没有找到结果</li></ol>',
      '<html>One last step. Please solve the challenge below to continue.</html>',
      '<ol id="b_results"></ol>',
      '<rss><channel/></rss>',
      '<rss><channel><title>Bing</title><link>https://www.bing.com/search?q=other</link></channel></rss>',
      '<rss><channel><title>Bing</title>'
          '<link>https://www.bing.com/search?q=${Uri.encodeQueryComponent(_query)}</link>'
          '<description>captcha</description></channel></rss>',
      '<rss><channel><item></rss>',
    ]) {
      final requests = <http.Request>[];
      await expectLater(
        _search(WebSearchEngine.bing, _reply(body, requests: requests)),
        _failure(
          body.contains('captcha') || body.contains('challenge')
              ? '人机验证'
              : 'Bing',
        ),
      );
      expect(requests, hasLength(1));
    }
  });

  test('错误信封、引擎失效、错误格式和无有效网址都不会被当成无结果', () async {
    for (final (engine, body) in <(WebSearchEngine, Object)>[
      (
        WebSearchEngine.deepseek,
        {
          'error': {'message': _secret},
          'results': [],
        },
      ),
      (WebSearchEngine.tavily, '<html>$_secret</html>'),
      (
        WebSearchEngine.tavily,
        {
          'errors': [_secret],
          'results': [],
        },
      ),
      (WebSearchEngine.exa, {'status': 503, 'results': []}),
      (WebSearchEngine.exa, {'results': _secret}),
      (WebSearchEngine.brave, {'web': {}}),
      (
        WebSearchEngine.serper,
        {'message': _secret, 'statusCode': 403, 'organic': []},
      ),
      (
        WebSearchEngine.bocha,
        {
          'code': 401,
          'msg': _secret,
          'data': {
            'webPages': {'value': []},
          },
        },
      ),
      (
        WebSearchEngine.searxng,
        {
          'results': [],
          'unresponsive_engines': [
            ['example', 'timeout'],
          ],
        },
      ),
      (
        WebSearchEngine.searxng,
        {
          'results': [
            {'url': 'javascript:void(0)', 'title': '网页'},
          ],
        },
      ),
    ]) {
      await expectLater(_search(engine, _reply(body)), _failure(engine.label));
    }
  });

  test('去重后按源顺序截取，过滤非网页地址、内嵌凭据和回显密钥', () async {
    final rows = await _search(
      WebSearchEngine.exa,
      _reply({
        'results': [
          null,
          for (final url in [
            'file:///dev/null',
            '/relative',
            'https://user:pass@example.org/',
            'javascript:alert(1)',
          ])
            {'url': url, 'title': '无效'},
          {'title': '$_secret-exa', 'url': _link},
          {..._page, 'text': '摘要'},
          {
            ..._page,
            'highlights': ['重复'],
          },
          {'title': '下一条', 'url': 'https://example.org/2', 'text': '🌱' * 1200},
          {'title': '第三条', 'url': 'https://example.org/3'},
        ],
      }),
      limit: 2,
    );
    expect(rows, hasLength(2));
    expect(rows.first, {..._page, 'snippet': '摘要'});
    expect(rows.last['title'], '下一条');
    expect(rows.last['snippet'], '🌱' * 1000);
  });

  test('重定向与非成功响应仅报告状态，不带错误正文、地址、查询或凭据', () async {
    for (final status in [302, 401, 403, 408, 429, 500]) {
      final requests = <http.Request>[];
      await expectLater(
        _search(
          WebSearchEngine.deepseek,
          _reply('$_secret $_query', status: status, requests: requests),
        ),
        _failure('HTTP $status'),
      );
      expect(requests.single.followRedirects, isFalse);
      expect(requests.single.maxRedirects, 0);
    }
    for (final error in [
      http.ClientException('$_secret $_query'),
      const AiProviderException('web_search', '$_secret $_query'),
    ]) {
      final failed = MockClient((_) async => throw error);
      await expectLater(_search(WebSearchEngine.brave, failed), _failure('网络'));
    }
    final timeout = MockClient(
      (_) async => throw TimeoutException('$_secret $_query'),
    );
    await expectLater(_search(WebSearchEngine.exa, timeout), _failure('超时'));
  });

  test('根据声明长度和分块累计长度分别拒绝过大的响应', () async {
    for (final declared in [true, false]) {
      final client = MockClient.streaming(
        (request, _) async => http.StreamedResponse(
          declared
              ? Stream.value(utf8.encode('{"results":[]}'))
              : Stream.fromIterable([
                  Uint8List(1024 * 1024),
                  [0],
                ]),
          200,
          contentLength: declared ? 1024 * 1024 + 1 : null,
        ),
      );
      await expectLater(
        _search(WebSearchEngine.tavily, client),
        _failure('过大'),
      );
    }
  });

  test('取消保持聊天的停止语义，在请求前和读取中都生效', () async {
    final cancelled = throwsA(
      isA<AiProviderException>().having((e) => e.code, 'code', 'cancelled'),
    );
    final requests = <http.Request>[];
    await expectLater(
      _search(
        WebSearchEngine.bing,
        _reply('', requests: requests),
        cancellation: AiChatCancellation()..cancel(),
      ),
      cancelled,
    );
    expect(requests, isEmpty);

    final started = Completer<void>();
    final stream = StreamController<List<int>>(onListen: started.complete);
    late http.AbortableRequest sent;
    final client = MockClient.streaming((request, _) async {
      sent = request as http.AbortableRequest;
      return http.StreamedResponse(stream.stream, 200);
    });
    final token = AiChatCancellation();
    final pending = _search(
      WebSearchEngine.serper,
      client,
      cancellation: token,
    );
    await started.future;
    token.cancel();
    await expectLater(pending, cancelled);
    await sent.abortTrigger!;
    expect(stream.hasListener, isFalse);
    await stream.close();
  });

  test('总超时涵盖等待响应头和读取未结束的响应流', () async {
    for (final waitingForHeaders in [true, false]) {
      final stream = StreamController<List<int>>();
      final headers = Completer<http.StreamedResponse>();
      late http.AbortableRequest sent;
      final client = MockClient.streaming((request, _) async {
        sent = request as http.AbortableRequest;
        if (waitingForHeaders) return headers.future;
        return http.StreamedResponse(stream.stream, 200);
      });
      final check = expectLater(
        WebSearchClient(
          client: client,
          timeout: const Duration(milliseconds: 75),
        ).search(
          settings: _settings(WebSearchEngine.deepseek),
          query: _query,
          cancellation: AiChatCancellation(),
        ),
        _failure('超时'),
      );
      if (!waitingForHeaders) {
        stream.add(utf8.encode('{"results":'));
      }
      await check;
      await sent.abortTrigger!;
      if (waitingForHeaders) {
        headers.complete(http.StreamedResponse(stream.stream, 200));
      }
      await Future<void>.delayed(Duration.zero);
      expect(stream.hasListener, isFalse);
      await stream.close().timeout(const Duration(seconds: 2));
    }
  });
}
