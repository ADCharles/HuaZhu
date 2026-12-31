import 'dart:typed_data';
import 'package:http/http.dart' as http;

bool isChatImageUrl(Uri url) =>
    url.scheme == 'https' &&
    url.userInfo.isEmpty &&
    url.port == 443 &&
    (url.host == 'easemob.com' || url.host.endsWith('.easemob.com')) &&
    RegExp(r'^/local/sample/chatfiles/[^/]+$').hasMatch(url.path);
Future<Uint8List> downloadChatImage({
  required Uri url,
  required String token,
  required String secret,
  http.Client? client,
}) async {
  if (!isChatImageUrl(url) ||
      token.isEmpty ||
      token.contains('\r') ||
      token.contains('\n') ||
      secret.contains('\r') ||
      secret.contains('\n'))
    throw const FormatException('Invalid chat image request');
  final transport = client ?? http.Client();
  try {
    final request = http.Request('GET', url)..followRedirects = false;
    request.headers.addAll({
      'Authorization': 'Bearer $token',
      'X-Requested-With': 'XMLHttpRequest',
      if (secret.isNotEmpty) 'share-secret': secret,
    });
    final response = await transport
        .send(request)
        .timeout(const Duration(seconds: 25));
    const maximum = 20 * 1024 * 1024;
    if (response.statusCode != 200 || (response.contentLength ?? 0) > maximum) {
      await response.stream.listen(null).cancel();
      throw StateError('Chat image HTTP ${response.statusCode}');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 25),
    )) {
      if (bytes.length + chunk.length > maximum)
        throw const FormatException('Image too large');
      bytes.add(chunk);
    }
    if (bytes.length == 0) throw const FormatException('Empty image');
    return bytes.takeBytes();
  } finally {
    if (client == null) transport.close();
  }
}
