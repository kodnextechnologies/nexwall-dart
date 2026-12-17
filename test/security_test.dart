// What an attacker (or a hostile or broken server, proxy or network) could try
// against an app that uses this package.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nexwall/nexwall.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

const _key = '42|sEcReT-test-key-do-not-leak';

http.Response _json(
  Object? body, {
  int status = 200,
  Map<String, String> headers = const {},
  String? reasonPhrase,
}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      reasonPhrase: reasonPhrase,
      headers: {'content-type': 'application/json; charset=utf-8', ...headers},
    );

/// Every text an app could log from [e].
String _everything(NexWallException e) => [
      e.toString(),
      e.message,
      e.errorCode,
      '${e.body}',
      if (e is NexWallForbiddenException) ...[
        e.requiredPlan,
        e.currentPlan,
        e.upgradeUrl,
        e.upgradePlan,
        e.upgradePrice,
      ],
      if (e is NexWallRateLimitException) ...[
        e.upgradeUrl,
        e.upgradePlan,
        e.upgradePrice,
      ],
      if (e is NexWallValidationException) '${e.errors}',
    ].join('\n');

Future<NexWallException> _failure(Future<Object?> call) async {
  try {
    await call;
  } on NexWallException catch (error) {
    return error;
  }
  fail('expected a NexWallException');
}

void main() {
  group('the API key never leaks, even when a server echoes it', () {
    test('in every kind of error', () async {
      const echo = 'Your key $_key and header Authorization: Bearer $_key';
      final responses = <http.Response>[
        _json({'message': echo, 'error': echo}, status: 401),
        _json({
          'message': echo,
          'required_plan': echo,
          'current_plan': echo,
          'upgrade_url': 'https://nexwall.kodnextech.com/up?k=$_key',
          'upgrade_plan': echo,
          'upgrade_price': echo,
        }, status: 403),
        _json({'message': echo}, status: 404),
        _json({
          'message': echo,
          'errors': {
            'search': [echo],
            echo: [echo],
          },
        }, status: 422),
        _json({
          'message': echo,
          'error': 'rate_limit_exceeded',
          'upgrade_url': 'https://nexwall.kodnextech.com/up?k=$_key',
          'upgrade_plan': echo,
          'upgrade_price': echo,
          'quota': {'resets_at': echo},
        }, status: 429),
        // A debug error page that prints the request headers.
        http.Response('<pre>Authorization: Bearer $_key</pre>', 500),
        http.Response('', 418, reasonPhrase: 'Key $_key'),
        http.Response('<html>proxy page with $_key</html>', 200),
        _json(['a list', _key]),
      ];
      var index = 0;
      final client = NexWallClient(
        apiKey: _key,
        httpClient: MockClient((_) async => responses[index++]),
      );
      for (var i = 0; i < responses.length; i++) {
        final error = await _failure(client.wallpapers());
        expect(_everything(error), isNot(contains('sEcReT')),
            reason: 'response ${i + 1} (${error.runtimeType})');
      }

      final categories = NexWallClient(
        apiKey: _key,
        httpClient: MockClient((_) async => _json({'data': _key})),
      );
      expect(_everything(await _failure(categories.categories())),
          isNot(contains('sEcReT')));
      expect(_everything(await _failure(categories.wallpaper(1))),
          isNot(contains('sEcReT')));
    });

    test('in network errors', () async {
      final client = NexWallClient(
        apiKey: _key,
        httpClient: MockClient((r) =>
            throw http.ClientException('Refused, sent Bearer $_key', r.url)),
      );
      final error = await _failure(client.wallpapers());
      expect(error, isA<NexWallNetworkException>());
      expect(_everything(error), isNot(contains('sEcReT')));
    });

    test('an API key is never sent over plain http (except to localhost)', () {
      expect(
        () => NexWallClient(
            apiKey: _key,
            baseUrl: 'http://nexwall.kodnextech.com/api/developer/v1'),
        throwsA(isA<ArgumentError>().having(
            (e) => e.toString(), 'toString', isNot(contains('sEcReT')))),
      );
      expect(
          () => NexWallClient(apiKey: _key, baseUrl: 'http://192.168.1.20/api'),
          throwsArgumentError);
      for (final local in [
        'http://localhost:8080/api',
        'http://127.0.0.1:8080/api',
        'http://[::1]:8080/api',
      ]) {
        expect(
            NexWallClient(apiKey: _key, baseUrl: local).baseUrl.scheme, 'http');
      }
      // No key involved: plain http stays possible for the demo and for proxies.
      NexWallClient.demo(baseUrl: 'http://192.168.1.20/api');
      NexWallClient.proxy(baseUrl: 'http://192.168.1.20/nexwall');
    });
  });

  group('proxy() credentials stay out of logs', () {
    const base =
        'https://app:PaSsWoRd-123@proxy.example/nexwall?token=QuErY-tOkEn-1';
    const headers = {
      'Authorization': 'Bearer SeSsIoN-tOkEn-1',
      'X-App-Token': 'aPp-ToKeN-12',
    };
    final secrets = [
      'PaSsWoRd',
      'QuErY-tOkEn',
      'SeSsIoN-tOkEn',
      'aPp-ToKeN',
    ];

    test('not in toString() or errors, but still sent', () async {
      final requests = <http.Request>[];
      final client = NexWallClient.proxy(
        baseUrl: base,
        headers: headers,
        httpClient: MockClient((r) async {
          requests.add(r);
          if (requests.length == 1) {
            throw http.ClientException('Connection refused', r.url);
          }
          return _json({
            'message': 'Session SeSsIoN-tOkEn-1 / aPp-ToKeN-12 / '
                'app:PaSsWoRd-123 / QuErY-tOkEn-1 is not valid',
          }, status: 401);
        }),
      );
      for (final secret in secrets) {
        expect(client.toString(), isNot(contains(secret)));
      }
      for (var i = 0; i < 2; i++) {
        final text = _everything(await _failure(client.wallpapers()));
        for (final secret in secrets) {
          expect(text, isNot(contains(secret)), reason: 'error ${i + 1}');
        }
      }
      expect(requests.first.url.userInfo, 'app:PaSsWoRd-123');
      expect(requests.first.url.queryParameters['token'], 'QuErY-tOkEn-1');
      expect(requests.first.headers['Authorization'], headers['Authorization']);
    });

    test('header values with CR/LF are rejected without echoing them', () {
      for (final bad in [
        {'Authorization': 'Bearer SeSsIoN-tOkEn-1\r\nX-Evil: 1'},
        {'X-App-Token': 'aPp-ToKeN-12\n'},
        {'Bad Header SeSsIoN-tOkEn-1': 'x'},
      ]) {
        expect(
          () => NexWallClient.proxy(
              baseUrl: 'https://proxy.example', headers: bad),
          throwsA(isA<ArgumentError>().having(
              (e) => e.toString(), 'toString', isNot(contains('tOkEn')))),
        );
      }
    });
  });

  group('injection', () {
    test('search text cannot change the host, path or other parameters',
        () async {
      final c = <http.Request>[];
      final client = NexWallClient(
        apiKey: _key,
        httpClient: MockClient((r) async {
          c.add(r);
          return _json(pageJson());
        }),
      );
      const terms = [
        '../../admin?per_page=999&type=live#frag',
        'a/../../../categories',
        '%2e%2e%2fadmin%3Fx%3D1',
        'ab\r\nHost: evil.example\r\nX-Evil: 1',
        'https://evil.example/@x',
        'ab&category_id=1&api_key=x',
        '\uD800ab',
      ];
      for (final term in terms) {
        await client.wallpapers(search: term, perPage: 5);
      }
      for (var i = 0; i < terms.length; i++) {
        final url = c[i].url;
        expect(url.host, 'nexwall.kodnextech.com');
        expect(url.path, '/api/developer/v1/wallpapers');
        expect(
            url.queryParameters.keys, unorderedEquals(['search', 'per_page']));
        expect(url.queryParameters['per_page'], '5');
        expect(c[i].headers.keys.map((h) => h.toLowerCase()),
            isNot(contains('x-evil')));
        if (i < terms.length - 1) {
          expect(url.queryParameters['search'], terms[i].trim());
        }
      }
    });

    test('ids only ever become numeric path segments', () async {
      final c = <http.Request>[];
      final client = NexWallClient(
        apiKey: _key,
        httpClient: MockClient((r) async {
          c.add(r);
          return _json(r.url.path.endsWith('wallpapers')
              ? pageJson()
              : {'data': <String, Object?>{}});
        }),
      );
      await client.categoryWallpapers(9007199254740991);
      await client.wallpaper(1);
      expect(c.map((r) => r.url.path), [
        '/api/developer/v1/categories/9007199254740991/wallpapers',
        '/api/developer/v1/wallpapers/1',
      ]);
    });
  });

  group('no retries', () {
    test('one request per call, whatever the failure', () async {
      final failures = <http.Response Function(http.Request)>[
        (_) => http.Response('down', 503),
        (_) => _json({'message': 'slow down'},
            status: 429, headers: {'retry-after': '1'}),
        (r) => throw http.ClientException('reset', r.url),
      ];
      for (final failure in failures) {
        var calls = 0;
        final client = NexWallClient(
          apiKey: _key,
          httpClient: MockClient((r) async {
            calls++;
            return failure(r);
          }),
        );
        await _failure(client.wallpapers());
        expect(calls, 1);
      }
    });
  });

  group('only documented results', () {
    const hostileHeaders = [
      {'x-ratelimit-reset': '99999999999999'},
      {'x-ratelimit-reset': '-99999999999999'},
      {'x-ratelimit-reset': '9223372036854775807'},
      {'retry-after': '9223372036854775807'},
      {'retry-after': '99999999999999999999', 'x-ratelimit-limit': '-1'},
    ];

    test('out-of-range rate-limit headers become null instead of throwing',
        () async {
      for (final headers in hostileHeaders) {
        final info = RateLimitInfo.fromHeaders(headers);
        expect(info.resetAt, isNull, reason: '$headers');
        expect(info.retryAfter, isNull, reason: '$headers');

        final client = NexWallClient(
          apiKey: _key,
          httpClient:
              MockClient((_) async => _json(pageJson(), headers: headers)),
        );
        final page = await client.wallpapers();
        expect(page.items, isNotEmpty, reason: '$headers');
      }
    });

    test('a base URL with a broken query fails in the constructor', () async {
      expect(
        () => NexWallClient.proxy(
          baseUrl: 'https://app:PaSsWoRd-123@proxy.example/nexwall?a=%E2%82',
          httpClient: MockClient((_) async => _json(pageJson())),
        ),
        throwsA(isA<ArgumentError>().having(
            (e) => e.toString(), 'toString', isNot(contains('PaSsWoRd')))),
      );
    });

    test('a 429 with absurd retry values has no negative retryAfter', () async {
      for (final seconds in [-5, 9223372036854775807]) {
        final client = NexWallClient(
          apiKey: _key,
          httpClient: MockClient((_) async => _json({
                'error': 'rate_limit_exceeded',
                'quota': {
                  'retry_after_seconds': seconds,
                  'resets_at': '+999999-01-01T00:00:00Z',
                },
              }, status: 429, headers: hostileHeaders.first)),
        );
        final error = await _failure(client.wallpapers());
        expect(error, isA<NexWallRateLimitException>());
        final retry = (error as NexWallRateLimitException).retryAfter;
        expect(retry == null || retry >= Duration.zero, isTrue,
            reason: 'retryAfter $retry for $seconds');
      }
    });

    test('any status, body and headers: a result or a NexWallException',
        () async {
      const statuses = [
        200, 201, 204, 301, 302, 304, 400, 401, 403, 404, 418, 422, 429, //
        500, 503, 599,
      ];
      final bodies = <List<int>>[
        [],
        utf8.encode('null'),
        utf8.encode('[]'),
        utf8.encode('{}'),
        utf8.encode('"text"'),
        utf8.encode('{"data": "x", "current_page": "a", "total": []}'),
        utf8.encode('{"data": [1, "a", null, {"id": 1e400, "width": -1e308, '
            '"category": "x", "categories": {"a": 1}, "tags": 5}]}'),
        utf8.encode('{"data": {"id": []}, "message": 123, "errors": "x", '
            '"quota": "y", "upgrade_url": {"a": 1}}'),
        utf8.encode('{"errors": {"a": "not a list", "b": [1, null, {}]}, '
            '"quota": {"retry_after_seconds": "x", "resets_at": 5}}'),
        utf8.encode('${'[' * 5000}${']' * 5000}'),
        [0xff, 0xfe, 0x00, 0x7b, 0xc3],
      ];
      final headerSets = [
        const <String, String>{},
        ...hostileHeaders,
        {'retry-after': '-5', 'x-ratelimit-remaining': 'abc'},
      ];

      var checked = 0;
      for (final status in statuses) {
        for (final body in bodies) {
          for (final headers in headerSets) {
            final client = NexWallClient(
              apiKey: _key,
              httpClient: MockClient((_) async =>
                  http.Response.bytes(body, status, headers: headers)),
            );
            for (final call in <Future<Object?> Function()>[
              client.wallpapers,
              client.categories,
              () => client.wallpaper(1),
              client.random,
            ]) {
              try {
                await call();
              } on NexWallException {
                // documented
              } catch (error) {
                fail(
                    'status $status, body ${utf8.decode(body, allowMalformed: true)}, '
                    'headers $headers: ${error.runtimeType}: $error');
              }
              checked++;
            }
          }
        }
      }
      expect(checked, statuses.length * bodies.length * headerSets.length * 4);
    });
  });
}
