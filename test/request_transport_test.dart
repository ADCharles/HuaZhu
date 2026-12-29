import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/data/request_transport.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;

void main() {
  test('传输层保留原始目的地址，不跟随未检查的跳转', () async {
    final uri = Uri.https('example.invalid', '/sample', {'day': '1'});
    final request = RequestTransport.prepare(
      'POST',
      uri,
      abortTrigger: Completer<void>().future,
      outgoingHeaders: {'Accept': 'application/json'},
      body: 'sample',
    );
    expect(request.url, uri);
    expect(request.followRedirects, isFalse);
    expect(request.maxRedirects, 0);
    final client = MockClient((req) async {
      expect(req.url, uri);
      expect(req.method, 'POST');
      expect(req.body, 'sample');
      return http.Response('', 200);
    });
    addTearDown(client.close);
    expect((await client.send(request)).statusCode, 200);
  });
  test('直连和用户指定的代理互相独立', () {
    for (final explicit in [false, true]) {
      final io = _InspectClient();
      final client = RequestTransport.connect(
        io,
        useSystemProxy: false,
        httpProxy: explicit ? 'localhost:9000' : '',
      );
      expect(
        io.route!(Uri.https('example.invalid')),
        explicit ? 'PROXY localhost:9000' : 'DIRECT',
      );
      client.close();
    }
  });
}

class _InspectClient implements HttpClient {
  String Function(Uri)? route;
  @override
  set findProxy(String Function(Uri)? value) => route = value;
  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
