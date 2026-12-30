import 'dart:convert';
import 'dart:io';

void writeMobileChatDocument(HttpResponse response, String html) {
  final bytes = utf8.encode(html);
  response.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
  response.contentLength = bytes.length;
  response.add(bytes);
}
