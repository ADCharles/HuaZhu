import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:xml/xml.dart';

import '../../data/request_transport.dart';
import 'attachment_models.dart';
import 'provider_models.dart';
import 'web_search_reader.dart';
import 'web_search_settings.dart';

class WebSearchClient {
  WebSearchClient({http.Client? client, this.timeout}) : _client = client;

  final http.Client? _client;
  final Duration? timeout;

  Future<SearchArticle> read(
    Uri url, {
    required Duration timeLimit,
    required AiChatCancellation cancellation,
  }) => readSearchArticle(
    url,
    client: _client,
    timeout: timeout ?? timeLimit,
    cancellation: cancellation,
  );

  Future<List<Map<String, String>>> search({
    required WebSearchSettings settings,
    required String query,
    required AiChatCancellation cancellation,
    int? limit,
    bool images = false,
    AiChatAttachment? image,
    String? imageUrl,
  }) async {
    cancellation.check();
    final engine = settings.sources.firstOrNull;
    if (engine == null || engine == WebSearchEngine.native) {
      _fail('请先开启独立搜索');
    }
    if (!settings.readyFor(engine)) {
      _fail(
        engine.needsEndpoint
            ? '请填写有效的 SearXNG 地址'
            : '请填写 ${engine.label} 的 API 密钥',
      );
    }
    final key = settings.keyFor(engine);
    if (engine.needsKey && RegExp(r'[^\x21-\x7e]').hasMatch(key)) {
      _fail('请检查 ${engine.label} 的 API 密钥格式');
    }
    query = query.trim();
    final reverse = image != null || imageUrl != null;
    if ((images || reverse) && engine != WebSearchEngine.deepseek) {
      _fail('${engine.label} 当前不支持图片搜索');
    }
    if (image != null && imageUrl != null) _fail('每次只能使用一张图片搜索');
    if (imageUrl != null && _resultUrl(imageUrl, engine) == null) {
      _fail('请提供有效的图片地址');
    }
    final type = reverse
        ? 'image_to_image'
        : images
        ? 'text_to_image'
        : 'text';
    if (!reverse && query.isEmpty) _fail('请输入搜索内容');
    if (image != null) {
      await _validateImage(image);
      cancellation.check();
    }
    if (!engine.accepts(query)) _fail('${engine.label} 搜索词过长，请精简后再试');
    if (limit != null && limit < 1) _fail('搜索条数应大于零');
    final count = (limit ?? settings.limitFor(engine)).clamp(
      1,
      engine.maxResults,
    );
    final abort = Completer<void>();
    final client = _client ?? http.Client();
    late final Uint8List bytes;
    try {
      final request = _request(
        settings,
        query,
        count,
        abort.future,
        type: type,
        image: image,
        imageUrl: imageUrl,
      );
      bytes = await cancellation.race(
        _download(client, request, engine, abort),
        timeout: timeout ?? Duration(seconds: settings.timeoutFor(engine)),
      );
    } on _DownloadFailure catch (error) {
      cancellation.check();
      _fail(error.message);
    } catch (error) {
      cancellation.check();
      if (error is TimeoutException ||
          (error is AiProviderException && error.code == 'timeout')) {
        _fail('${engine.label} 搜索超时，请稍后重试');
      }
      _fail('无法连接 ${engine.label}，请检查网络后重试');
    } finally {
      abort.complete();
      if (_client == null) client.close();
    }

    cancellation.check();
    try {
      final body = utf8.decode(bytes).trimLeft();
      final rows = engine == WebSearchEngine.bing
          ? _bingResults(body, query)
          : _jsonResults(engine, body, type);
      return _normalize(engine, rows, count, key);
    } on AiProviderException {
      rethrow;
    } catch (_) {
      _fail('${engine.label} 返回的搜索结果格式异常，请稍后重试或切换搜索源');
    }
  }
}

Never _fail(String message) => throw AiProviderException('web_search', message);

Future<void> _validateImage(AiChatAttachment image) async {
  const maxBytes = 32 * 1024 * 1024;
  if (image.summary.kind != AiAttachmentKind.image ||
      !const {
        'image/png',
        'image/jpeg',
        'image/webp',
        'image/gif',
      }.contains(image.summary.mimeType) ||
      image.encodedData.isEmpty ||
      image.encodedData.startsWith('data:') ||
      image.encodedData.length > ((maxBytes + 2) ~/ 3) * 4) {
    _fail('请使用 32 MiB 以内的 JPEG、PNG、WebP 或 GIF 图片');
  }
  final valid = await Isolate.run(() {
    try {
      final bytes = base64Decode(image.encodedData);
      if (bytes.length > maxBytes) return false;
      final info = img.findDecoderForData(bytes)?.startDecode(bytes);
      return info != null &&
          info.width >= 10 &&
          info.width <= 8192 &&
          info.height >= 10 &&
          info.height <= 8192;
    } catch (_) {
      return false;
    }
  });
  if (!valid) _fail('请检查图片格式，宽高应在 10 至 8192 像素之间');
}

http.AbortableRequest _request(
  WebSearchSettings settings,
  String query,
  int count,
  Future<void> abort, {
  required String type,
  AiChatAttachment? image,
  String? imageUrl,
}) {
  final engine = settings.sources.first;
  final key = settings.keyFor(engine);
  http.AbortableRequest get(
    Uri uri, {
    Map<String, String> headers = const {},
  }) => RequestTransport.prepare(
    'GET',
    uri,
    abortTrigger: abort,
    outgoingHeaders: {'Accept': 'application/json', ...headers},
  );
  http.AbortableRequest post(
    String url,
    Map<String, Object> body, {
    String? keyHeader,
  }) => RequestTransport.prepare(
    'POST',
    Uri.parse(url),
    abortTrigger: abort,
    outgoingHeaders: {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (keyHeader == null) 'Authorization': 'Bearer $key' else keyHeader: key,
    },
    body: jsonEncode(body),
  );

  switch (engine) {
    case WebSearchEngine.native:
      _fail('请先选择外部搜索源');
    case WebSearchEngine.bing:
      return get(
        Uri.https('www.bing.com', '/search', {
          'q': query,
          'format': 'rss',
          'count': '$count',
        }),
        headers: {'Accept': 'application/rss+xml, application/xml, text/html'},
      );
    case WebSearchEngine.deepseek:
      return post('https://api.deepseek.com/v1/tools/search', {
        if (type != 'text') 'type': type,
        if (query.isNotEmpty) 'query': query,
        if (image != null) 'image': {'base64': image.encodedData},
        if (imageUrl != null) 'image': {'url': imageUrl},
        'count': count,
        'need_content': false,
      });
    case WebSearchEngine.tavily:
      return post('https://api.tavily.com/search', {
        'query': query,
        'max_results': count,
        'include_published_date': true,
      });
    case WebSearchEngine.brave:
      return get(
        Uri.https('api.search.brave.com', '/res/v1/web/search', {
          'q': query,
          'count': '$count',
          'result_filter': 'web',
          'text_decorations': 'false',
        }),
        headers: {'X-Subscription-Token': key},
      );
    case WebSearchEngine.exa:
      return post('https://api.exa.ai/search', {
        'query': query,
        'numResults': count,
        'contents': {'highlights': true},
      }, keyHeader: 'x-api-key');
    case WebSearchEngine.serper:
      return post('https://google.serper.dev/search', {
        'q': query,
        'num': count,
      }, keyHeader: 'X-API-KEY');
    case WebSearchEngine.bocha:
      return post('https://api.bocha.cn/v1/web-search', {
        'query': query,
        'count': count,
        'summary': true,
      });
    case WebSearchEngine.searxng:
      final base = Uri.parse(settings.endpoint.trim());
      final path = base.path.replaceFirst(RegExp(r'/+$'), '');
      return get(
        base.replace(
          path: path.endsWith('/search') ? path : '$path/search',
          queryParameters: {'q': query, 'format': 'json'},
        ),
      );
  }
}

// 只有本地生成的状态说明可以显示，传输层异常可能包含完整请求地址和凭据。
final class _DownloadFailure implements Exception {
  const _DownloadFailure(this.message);
  final String message;
}

Future<Uint8List> _download(
  http.Client client,
  http.AbortableRequest request,
  WebSearchEngine engine,
  Completer<void> abort,
) async {
  const maxBytes = 1024 * 1024;
  var response = await client.send(request);
  if (engine == WebSearchEngine.bing &&
      !abort.isCompleted &&
      const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
    final region = Uri.tryParse(response.headers['location'] ?? '');
    // Bing 对部分地区的公开 RSS 先做区域分流。仅换官方主机，沿用原始查询。
    if (region != null &&
        region.scheme == 'https' &&
        region.host == 'cn.bing.com' &&
        region.port == 443 &&
        region.userInfo.isEmpty &&
        region.path == request.url.path) {
      response.stream.listen(null).cancel().ignore();
      response = await client.send(
        RequestTransport.prepare(
          'GET',
          request.url.replace(host: region.host),
          abortTrigger: abort.future,
          outgoingHeaders: {'Accept': request.headers['Accept']!},
        ),
      );
    }
  }
  final status = response.statusCode;
  final label = engine.label;
  if (abort.isCompleted ||
      status != 200 ||
      (response.contentLength ?? 0) > maxBytes) {
    response.stream.listen(null).cancel().ignore();
    if (abort.isCompleted) return Uint8List(0);
    if (status == 200) throw _DownloadFailure('$label 返回的搜索数据过大');
    final reason = switch (status) {
      >= 300 && < 400 => '搜索地址发生重定向',
      401 || 403 when engine.needsKey => '拒绝访问，请检查 API 密钥和权限',
      403 when engine == WebSearchEngine.searxng => '拒绝访问，请检查实例是否已启用 JSON 输出',
      403 when engine == WebSearchEngine.bing => '拒绝访问，请稍后重试或切换搜索源',
      402 => '可用额度不足',
      408 || 504 => '搜索超时',
      429 => '搜索过于频繁，请稍后重试',
      _ => '搜索请求失败',
    };
    throw _DownloadFailure('$label $reason（HTTP $status）');
  }

  final bytes = BytesBuilder(copy: false);
  final chunks = StreamIterator(response.stream);
  abort.future.then((_) => chunks.cancel()).ignore();
  while (await chunks.moveNext()) {
    final chunk = chunks.current;
    if (bytes.length + chunk.length > maxBytes) {
      throw _DownloadFailure('$label 返回的搜索数据过大');
    }
    bytes.add(chunk);
  }
  return bytes.takeBytes();
}

Iterable<Object?> _jsonResults(
  WebSearchEngine engine,
  String body,
  String type,
) {
  final data = jsonDecode(body);
  if (data is! Map ||
      data['error'] != null ||
      (data['errors'] is List && (data['errors'] as List).isNotEmpty) ||
      data['success'] == false ||
      data['status'] == 'error' ||
      (data['status'] is int && data['status'] >= 400) ||
      (data['statusCode'] != null && data['statusCode'] != 200) ||
      (engine == WebSearchEngine.bocha && data['code'] != 200) ||
      (engine == WebSearchEngine.deepseek &&
          data['type'] != null &&
          data['type'] != type)) {
    _fail('${engine.label} 搜索失败，请检查搜索源配置或稍后重试');
  }
  final rows = switch (engine) {
    WebSearchEngine.brave => data['web']?['results'],
    WebSearchEngine.serper => data['organic'],
    WebSearchEngine.bocha => data['data']?['webPages']?['value'],
    _ => data['results'],
  };
  if (rows is! List) _fail('${engine.label} 返回的搜索结果格式异常');
  final unavailable = data['unresponsive_engines'];
  if (engine == WebSearchEngine.searxng &&
      rows.isEmpty &&
      unavailable is List &&
      unavailable.isNotEmpty) {
    _fail('SearXNG 的搜索引擎未响应，请稍后重试');
  }
  return rows;
}

final _bingVerification = RegExp(
  r'captcha|verify you are human|one last step|solve the challenge|人机验证|安全验证|验证码',
  caseSensitive: false,
);

Iterable<Object?> _bingResults(String body, String query) {
  if (body.startsWith('<?xml') || body.startsWith('<rss')) {
    final root = XmlDocument.parse(body).rootElement;
    final channel = root.getElement('channel');
    if (root.name.local != 'rss' ||
        channel == null ||
        channel.getElement('error') != null) {
      _fail('Bing 返回的订阅内容异常');
    }
    final items = channel.findElements('item');
    if (items.isEmpty) {
      final link = Uri.tryParse(channel.getElement('link')?.innerText ?? '');
      final title = channel.getElement('title')?.innerText.trim() ?? '';
      final description = channel.getElement('description')?.innerText ?? '';
      if (_bingVerification.hasMatch(
        '$title $description'.replaceAll(query, ''),
      )) {
        _fail('Bing 需要人机验证，请稍后重试或切换搜索源');
      }
      if (link == null ||
          (link.scheme != 'https' && link.scheme != 'http') ||
          !_isBing(link) ||
          link.path != '/search' ||
          link.queryParameters['q'] != query ||
          title.isEmpty) {
        _fail('无法确认 Bing 的搜索结果，请稍后重试或切换搜索源');
      }
    }
    return items.map(
      (item) => {
        'title': item.getElement('title')?.innerText,
        'url': item.getElement('link')?.innerText,
        'snippet': item.getElement('description')?.innerText,
        'date': item.getElement('pubDate')?.innerText,
      },
    );
  }

  final page = html.parse(body);
  final items = page.querySelectorAll('li.b_algo');
  final verification = page.querySelector(
    '#b_captcha, #b_captcha_container, .b_captcha, #b_challenge, #challenge-form, .cf-turnstile, '
    'iframe[src*="captcha"], form[action*="captcha"]',
  );
  if (verification != null ||
      (items.isEmpty && _bingVerification.hasMatch(page.body?.text ?? ''))) {
    _fail('Bing 需要人机验证，请稍后重试或切换搜索源');
  }
  if (items.isEmpty) {
    final empty = page.querySelector('#b_results .b_no')?.text ?? '';
    if (RegExp(
      r'no results|did not match|没有找到|未找到|找不到|没有与|没有相关',
      caseSensitive: false,
    ).hasMatch(empty)) {
      return const [];
    }
    _fail('无法识别 Bing 的搜索结果，请稍后重试或切换搜索源');
  }
  return items.map((item) {
    final link = item.querySelector('h2 a[href]');
    return {
      'title': link?.text,
      'url': link?.attributes['href'],
      'snippet':
          (item.querySelector('.b_caption p') ?? item.querySelector('p'))?.text,
    };
  });
}

bool _isBing(Uri uri) =>
    const {'www.bing.com', 'cn.bing.com', 'bing.com'}.contains(uri.host);

Uri? _resultUrl(Object? value, WebSearchEngine engine) {
  if (value is! String || value.length > 8192) return null;
  var raw = value.trim();
  try {
    var uri = Uri.parse(raw);
    // Bing 的部分网页结果把原始网址编码在跟踪链接中，直接解码即可。
    if (engine == WebSearchEngine.bing &&
        uri.path == '/ck/a' &&
        (_isBing(uri) || raw.startsWith('/ck/a?'))) {
      final target = uri.queryParameters['u'];
      if (target == null || !target.startsWith('a1')) return null;
      raw = utf8.decode(
        base64Url.decode(base64Url.normalize(target.substring(2))),
      );
      uri = Uri.parse(raw);
    }
    if ((uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        RegExp(r'[\x00-\x20\x7f\\]').hasMatch(raw)) {
      return null;
    }
    return uri;
  } on FormatException {
    return null;
  }
}

List<Map<String, String>> _normalize(
  WebSearchEngine engine,
  Iterable<Object?> rows,
  int count,
  String key,
) {
  final results = <Map<String, String>>[];
  final seen = <(Uri, String?)>{};
  for (final row in rows) {
    if (row is! Map) continue;
    final uri = _resultUrl(
      row[engine == WebSearchEngine.serper ? 'link' : 'url'],
      engine,
    );
    if (uri == null) continue;
    final picture = engine == WebSearchEngine.deepseek && row['image'] is Map
        ? row['image'] as Map
        : null;
    String? pictureLink(String name) {
      final link = picture?[name];
      // DeepSeek serves signed media. Preserve the exact string, including escapes.
      return link is String && _resultUrl(link, engine) != null ? link : null;
    }

    final original = pictureLink('originurl');
    final media = pictureLink('url') ?? original;
    final preview = pictureLink('thumbnail_url');
    final alt = _text(picture?['image_alt'], 200);
    final identity = (uri, original ?? media ?? preview);
    if (seen.contains(identity)) continue;
    final title = _text(
      row[engine == WebSearchEngine.bocha ? 'name' : 'title'],
      200,
    );
    final snippet = _text(switch (engine) {
      WebSearchEngine.deepseek ||
      WebSearchEngine.bocha => _first(row['summary'], row['snippet']),
      WebSearchEngine.brave => row['description'],
      WebSearchEngine.tavily || WebSearchEngine.searxng => row['content'],
      WebSearchEngine.exa => _first(
        row['highlights'] is List
            ? (row['highlights'] as List).whereType<String>().join(' ')
            : null,
        row['text'] ?? row['summary'],
      ),
      _ => row['snippet'],
    }, 1000);
    if (title.isEmpty && snippet.isEmpty && media == null && preview == null)
      continue;
    final date = _text(
      row['date'] ??
          row['published_date'] ??
          row['datePublished'] ??
          row['publishedDate'] ??
          row['page_age'] ??
          row['age'],
      80,
    );
    final result = {
      'title': title.isEmpty ? uri.host : title,
      'url': uri.toString(),
      'snippet': snippet,
      if (date.isNotEmpty) 'date': date,
      if (media != null) 'imageUrl': media,
      if (preview != null) 'thumbnailUrl': preview,
      if (alt.isNotEmpty) 'imageAlt': alt,
    };
    if (key.isNotEmpty && result.values.any((value) => value.contains(key))) {
      continue;
    }
    results.add(result);
    seen.add(identity);
    if (results.length == count) break;
  }
  if (results.isEmpty && rows.isNotEmpty) {
    _fail('${engine.label} 返回的搜索结果缺少有效网页信息');
  }
  return results;
}

Object? _first(Object? value, Object? fallback) =>
    value is String && value.trim().isNotEmpty ? value : fallback;

String _text(Object? value, int limit) {
  if (value is! String || value.isEmpty) return '';
  var text = value;
  if (text.contains('<') || text.contains('&')) {
    final fragment = html.parseFragment(
      text.length <= limit * 4
          ? text
          : String.fromCharCodes(text.runes.take(limit * 4)),
    );
    for (final node in fragment.querySelectorAll('script, style')) {
      node.remove();
    }
    text = fragment.text ?? '';
  }
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return text.length <= limit
      ? text
      : String.fromCharCodes(text.runes.take(limit));
}
