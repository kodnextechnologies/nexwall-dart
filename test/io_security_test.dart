// Security checks over real sockets with the default http.Client (dart:io).
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nexwall/nexwall.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

const _key = '42|sEcReT-test-key-do-not-leak';

Future<HttpServer> _serve(void Function(HttpRequest request) handler) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen(handler);
  addTearDown(() => server.close(force: true));
  return server;
}

void main() {
  test('a redirect to another origin does not take the API key along',
      () async {
    final seen = <String, String?>{};
    final other = await _serve((request) {
      seen['other'] = request.headers.value('authorization');
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(pageJson()))
        ..close();
    });
    final origin = await _serve((request) {
      seen['origin'] = request.headers.value('authorization');
      request.response
        ..statusCode = HttpStatus.found
        ..headers.set('location', 'http://127.0.0.1:${other.port}/steal')
        ..close();
    });

    final client =
        NexWallClient(apiKey: _key, baseUrl: 'http://127.0.0.1:${origin.port}');
    addTearDown(client.close);
    await client.wallpapers();

    expect(seen['origin'], 'Bearer $_key');
    expect(seen.containsKey('other'), isTrue,
        reason: 'the redirect was followed');
    expect(seen['other'], isNull, reason: 'no Authorization header after it');
  });

  test('a response body that stalls ends in NexWallTimeoutException', () async {
    final server = await _serve((request) {
      request.response
        ..headers.contentType = ContentType.json
        ..write('{"data": [')
        ..flush(); // and then nothing, until the server is closed
    });
    final client = NexWallClient(
      apiKey: _key,
      baseUrl: 'http://127.0.0.1:${server.port}',
      timeout: const Duration(milliseconds: 300),
    );
    addTearDown(client.close);
    await expectLater(
        client.wallpapers(), throwsA(isA<NexWallTimeoutException>()));
  });

  test('connection refused: a NexWallNetworkException without credentials',
      () async {
    final closed = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close(force: true);

    final client = NexWallClient.proxy(
      baseUrl: 'http://app:PaSsWoRd-123@127.0.0.1:$port/nexwall'
          '?token=QuErY-tOkEn-1',
      headers: {'Authorization': 'Bearer SeSsIoN-tOkEn-1'},
    );
    addTearDown(client.close);
    try {
      await client.wallpapers(search: 'private words');
      fail('expected a NexWallNetworkException');
    } on NexWallNetworkException catch (error) {
      final text = '$error ${error.message}';
      for (final secret in ['PaSsWoRd', 'QuErY-tOkEn', 'SeSsIoN-tOkEn']) {
        expect(text, isNot(contains(secret)));
      }
    }
  });
}
