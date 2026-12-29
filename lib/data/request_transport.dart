import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

abstract final class RequestTransport {
  static http.Client connect(
    HttpClient io, {
    required bool useSystemProxy,
    required String httpProxy,
  }) {
    final proxy = _parseProxy(httpProxy);
    if (proxy != null) {
      io.findProxy = (_) => 'PROXY ${proxy.host}:${proxy.port}';
      if (proxy.userInfo.isNotEmpty) {
        final separator = proxy.userInfo.indexOf(':');
        final username = Uri.decodeComponent(
          separator < 0
              ? proxy.userInfo
              : proxy.userInfo.substring(0, separator),
        );
        final password = Uri.decodeComponent(
          separator < 0 ? '' : proxy.userInfo.substring(separator + 1),
        );
        io.authenticateProxy = (host, port, scheme, realm) {
          io.addProxyCredentials(
            host,
            port,
            realm ?? '',
            HttpClientBasicCredentials(username, password),
          );
          return Future<bool>.value(true);
        };
      }
    } else if (!useSystemProxy) {
      io.findProxy = (_) => 'DIRECT';
    }
    return IOClient(io);
  }

  static Uri? _parseProxy(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) return null;
    final uri = Uri.tryParse(
      normalized.contains('://') ? normalized : 'http://$normalized',
    );
    if (uri == null || uri.host.isEmpty || !uri.hasPort) return null;
    return uri;
  }

  static http.AbortableRequest prepare(
    String method,
    Uri uri, {
    required Future<void> abortTrigger,
    required Map<String, String> outgoingHeaders,
    List<int>? bodyBytes,
    String? body,
  }) {
    final httpRequest =
        http.AbortableRequest(method, uri, abortTrigger: abortTrigger)
          ..followRedirects = false
          ..maxRedirects = 0
          ..headers.addAll(outgoingHeaders);
    if (bodyBytes != null) {
      httpRequest.bodyBytes = bodyBytes;
    } else if (body != null) {
      httpRequest.body = body;
    }

    return httpRequest;
  }
}
