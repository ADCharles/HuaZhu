import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:enough_convert/gbk.dart';
import 'package:html/dom.dart' show Text;
import 'package:html_readability/html_readability.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../../data/request_transport.dart';
import 'provider_models.dart';

typedef SearchArticle = ({String title, String text, String? published});

Never _unreadable(String message) =>
    throw AiProviderException('page_unavailable', message);

bool _publicAddress(InternetAddress address) {
  final ip = address.rawAddress;
  if (ip.length == 16) {
    // Only ordinary global unicast. Excludes mapped IPv4, NAT64 and link-local.
    return ip[0] & 0xe0 == 0x20 &&
        !(ip[0] == 0x20 &&
            ip[1] == 0x01 &&
            (ip[2] < 2 || (ip[2] == 0xd && ip[3] == 0xb8))) &&
        !(ip[0] == 0x20 && ip[1] == 0x02) &&
        !(ip[0] == 0x3f && ip[1] == 0xff && ip[2] < 0x10);
  }
  if (ip.length != 4) return false;
  final a = ip[0], b = ip[1], c = ip[2];
  return !(a == 0 ||
      a == 10 ||
      a == 127 ||
      a >= 224 ||
      (a == 100 && b >= 64 && b < 128) ||
      (a == 169 && b == 254) ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 192 &&
          (b == 168 ||
              (b == 0 && (c == 0 || c == 2)) ||
              (b == 88 && c == 99))) ||
      (a == 198 && (b == 18 || b == 19 || (b == 51 && c == 100))) ||
      (a == 203 && b == 0 && c == 113));
}

bool _publicUrl(Uri uri) {
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  if (uri.toString().length > 8192 ||
      host.isEmpty ||
      host.contains('%') ||
      uri.userInfo.isNotEmpty ||
      !(uri.scheme == 'https' && uri.port == 443 ||
          uri.scheme == 'http' && uri.port == 80))
    return false;
  final ip = InternetAddress.tryParse(host);
  if (ip != null) return _publicAddress(ip);
  return host.contains('.') &&
      !RegExp(
        r'(^|\.)(localhost|local|internal|lan|home\.arpa)$',
      ).hasMatch(host);
}

http.Client _publicClient(Completer<void> abort) {
  final io = HttpClient()..findProxy = (_) => 'DIRECT';
  io.connectionFactory = (uri, _, _) async {
    final addresses = await InternetAddress.lookup(uri.host);
    if (abort.isCompleted ||
        addresses.isEmpty ||
        !addresses.every(_publicAddress)) {
      _unreadable('无法连接该公开网页');
    }
    // Connect to the address we verified. lookup preserves the host name for TLS.
    final target =
        addresses
            .where((ip) => ip.type == InternetAddressType.IPv4)
            .firstOrNull ??
        addresses.first;
    return uri.scheme == 'https'
        ? SecureSocket.startConnect(target, uri.port)
        : Socket.startConnect(target, uri.port);
  };
  return IOClient(io);
}

Future<SearchArticle> readSearchArticle(
  Uri url, {
  required AiChatCancellation cancellation,
  required Duration timeout,
  http.Client? client,
}) => _downloadPublic(
  url,
  cancellation: cancellation,
  timeout: timeout,
  client: client,
  types: const {
    'text/html',
    'application/xhtml+xml',
    'text/plain',
    'text/markdown',
  },
  maxBytes: 2 * 1024 * 1024,
  decode: _parsePage,
);

Future<Uint8List> readSearchImage(
  Uri url, {
  required AiChatCancellation cancellation,
  http.Client? client,
}) => _downloadPublic(
  url,
  cancellation: cancellation,
  timeout: const Duration(seconds: 20),
  client: client,
  types: const {
    'image/jpeg',
    'image/png',
    'image/gif',
    'image/webp',
    'application/octet-stream',
  },
  maxBytes: 32 * 1024 * 1024,
  decode: (bytes, _, _) => bytes,
);

Future<T> _downloadPublic<T>(
  Uri url, {
  required AiChatCancellation cancellation,
  required Duration timeout,
  required Set<String> types,
  required int maxBytes,
  required FutureOr<T> Function(Uint8List, String, Uri) decode,
  http.Client? client,
}) async {
  cancellation.check();
  final abort = Completer<void>();
  final transport = client ?? _publicClient(abort);
  try {
    return await cancellation.race(
      _load(transport, url.removeFragment(), abort, types, maxBytes, decode),
      timeout: timeout,
    );
  } on AiProviderException {
    rethrow;
  } catch (_) {
    cancellation.check();
    _unreadable('暂时无法读取网页正文');
  } finally {
    abort.complete();
    if (client == null) transport.close();
  }
}

Future<T> _load<T>(
  http.Client transport,
  Uri uri,
  Completer<void> abort,
  Set<String> types,
  int maxBytes,
  FutureOr<T> Function(Uint8List, String, Uri) decode,
) async {
  final visited = <Uri>{};
  while (true) {
    if (abort.isCompleted ||
        !_publicUrl(uri) ||
        !visited.add(uri) ||
        visited.length > 5) {
      _unreadable('该地址无法作为公开网页读取');
    }
    final response = await transport.send(
      RequestTransport.prepare(
        'GET',
        uri,
        abortTrigger: abort.future,
        outgoingHeaders: {'Accept': types.join(', ')},
      ),
    );
    StreamIterator<List<int>>? reader;
    try {
      final status = response.statusCode;
      if (const {301, 302, 303, 307, 308}.contains(status)) {
        final location = response.headers['location'];
        if (location == null) _unreadable('网页跳转地址无效');
        final next = uri.resolve(location).removeFragment();
        if (uri.scheme == 'https' && next.scheme != 'https') {
          _unreadable('网页跳转地址无效');
        }
        uri = next;
        continue;
      }
      if (status != 200) _unreadable('网页无法直接读取（HTTP $status）');
      final type = (response.headers['content-type'] ?? 'text/html')
          .toLowerCase();
      final mime = type.split(';').first.trim();
      if (!types.contains(mime)) {
        _unreadable('该链接没有可读取的网页正文');
      }
      if ((response.contentLength ?? 0) > maxBytes) _unreadable('网页过大');
      final stream = reader = StreamIterator(response.stream);
      abort.future.then((_) => stream.cancel()).ignore();
      final bytes = BytesBuilder(copy: false);
      while (await stream.moveNext()) {
        if (bytes.length + stream.current.length > maxBytes)
          _unreadable('网页过大');
        bytes.add(stream.current);
      }
      if (abort.isCompleted) _unreadable('已停止读取');
      return decode(bytes.takeBytes(), type, uri);
    } finally {
      if (reader == null) {
        await response.stream.listen(null).cancel();
      } else {
        await reader.cancel();
      }
    }
  }
}

Future<SearchArticle> _parsePage(
  Uint8List bytes,
  String type,
  Uri uri,
) => Isolate.run(() {
  final head = latin1.decode(bytes.take(4096).toList());
  final charset = RegExp(
    r'''charset\s*=\s*["']?\s*([-\w]+)''',
    caseSensitive: false,
  );
  final encoding = (charset.firstMatch(type) ?? charset.firstMatch(head))?[1]
      ?.toLowerCase();
  final source = switch (encoding) {
    'gb2312' ||
    'gbk' ||
    'gb18030' => const GbkCodec(allowInvalid: true).decode(bytes),
    _ => utf8.decode(bytes, allowMalformed: true),
  };
  if (type.startsWith('text/plain') || type.startsWith('text/markdown')) {
    return (title: '', text: source.trim(), published: null);
  }
  final article =
      Readability(
        source,
        documentUri: uri,
        options: const ReadabilityOptions(maxElemsToParse: 30000),
      ).parseWith(
        serializer: (root) {
          for (final node in root.querySelectorAll(
            'nav, footer, [role="navigation"], [role="contentinfo"], [hidden], [aria-hidden="true"]',
          )) {
            node.remove();
          }
          for (final el in root.querySelectorAll(
            'p,li,br,h1,h2,h3,h4,h5,h6,tr,td,th',
          )) {
            el.append(
              Text(el.localName == 'td' || el.localName == 'th' ? '\t' : '\n'),
            );
          }
          return root.text
              .replaceAll(RegExp(r'[ \r\t]+'), ' ')
              .replaceAll(RegExp(r' *\n(?: *\n)* *'), '\n')
              .trim();
        },
      );
  final text = article?.content ?? '';
  final footer =
      text.length < 512 &&
      RegExp(r'版权所有|copyright|©', caseSensitive: false).hasMatch(text) &&
      RegExp(
        r'ICP备|公安.*备案|网站标识码|公网安备|all rights reserved',
        caseSensitive: false,
      ).hasMatch(text) &&
      text
          .split('\n')
          .every(
            (line) =>
                line.length < 160 &&
                RegExp(
                  r'主办|运行维护|承办|版权所有|copyright|©|域名|ICP备|公网安备|网站标识码|公安.*备案|all rights reserved',
                  caseSensitive: false,
                ).hasMatch(line),
          );
  return (
    title: article?.title ?? '',
    text: footer ? '' : text,
    published: article?.publishedTime,
  );
});
