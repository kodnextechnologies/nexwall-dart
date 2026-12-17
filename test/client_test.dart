import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nexwall/nexwall.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

const _key = '42|sEcReT-test-key-do-not-leak';

/// JSON response encoded as UTF-8 bytes. [charset] false mimics a server
/// that sends `application/json` without a charset.
http.Response _json(
  Object? body, {
  int status = 200,
  Map<String, String> headers = const {},
  bool charset = true,
}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {
        'content-type':
            charset ? 'application/json; charset=UTF-8' : 'application/json',
        ...headers,
      },
    );

const _quotaHeaders = {
  'x-ratelimit-limit': '100',
  'x-ratelimit-remaining': '99',
  'x-ratelimit-reset': '1798761600',
  'x-developer-api-plan': 'free',
};

/// A client whose every request is recorded in [requests].
({NexWallClient client, List<http.Request> requests}) _client(
  FutureOr<http.Response> Function(http.Request request) handler, {
  bool demo = false,
  String? baseUrl,
}) {
  final requests = <http.Request>[];
  final mock = MockClient((request) async {
    requests.add(request);
    return handler(request);
  });
  final client = demo
      ? NexWallClient.demo(httpClient: mock)
      : NexWallClient(
          apiKey: _key,
          httpClient: mock,
          baseUrl: baseUrl ?? NexWallClient.defaultBaseUrl,
        );
  return (client: client, requests: requests);
}

void main() {
  group('requests', () {
    test('sends the API key as a Bearer token, JSON Accept and a User-Agent',
        () async {
      final c = _client((_) => _json(categoriesJson(), headers: _quotaHeaders));
      await c.client.categories();

      final request = c.requests.single;
      expect(request.method, 'GET');
      expect(request.url.toString(),
          'https://nexwall.kodnextech.com/api/developer/v1/categories');
      expect(request.headers['Authorization'], 'Bearer $_key');
      expect(request.headers['Accept'], 'application/json');
      expect(request.headers['User-Agent'], startsWith('nexwall-dart/'));
    });

    test('trims the key before sending it', () async {
      final requests = <http.Request>[];
      final client = NexWallClient(
        apiKey: '  $_key\n',
        httpClient: MockClient((r) async {
          requests.add(r);
          return _json(categoriesJson());
        }),
      );
      await client.categories();
      expect(requests.single.headers['Authorization'], 'Bearer $_key');
    });

    test('wallpapers() maps every filter to the documented query', () async {
      final c = _client((_) => _json(pageJson()));
      await c.client.wallpapers(
        page: 3,
        perPage: 100,
        categoryId: 32,
        type: WallpaperType.image,
        search: '  dark car ',
        sort: WallpaperSort.popular,
        resolution: '4k',
        updatedSince: DateTime.utc(2026, 1, 1, 10, 5, 7, 999),
      );

      final url = c.requests.single.url;
      expect(url.path, '/api/developer/v1/wallpapers');
      expect(url.queryParameters, {
        'page': '3',
        'per_page': '100',
        'category_id': '32',
        'type': 'image',
        'search': 'dark car',
        'sort': 'popular',
        'resolution': '4k',
        'updated_since': '2026-01-01T10:05:07Z',
      });
    });

    test('updatedSince in local time is sent as UTC', () async {
      final c = _client((_) => _json(pageJson()));
      final local = DateTime(2026, 3, 4, 5, 6, 7);
      await c.client.wallpapers(updatedSince: local);
      final sent = c.requests.single.url.queryParameters['updated_since']!;
      expect(sent, endsWith('Z'));
      expect(DateTime.parse(sent), local.toUtc());
    });

    test('sends no query string when no filters are given', () async {
      final c = _client((_) => _json(pageJson()));
      await c.client.wallpapers();
      expect(c.requests.single.url.toString(),
          'https://nexwall.kodnextech.com/api/developer/v1/wallpapers');
    });

    test('categoryWallpapers() uses the category path', () async {
      final c = _client((_) => _json(pageJson()));
      await c.client.categoryWallpapers(7,
          page: 2, perPage: 20, sort: WallpaperSort.oldest);
      final url = c.requests.single.url;
      expect(url.path, '/api/developer/v1/categories/7/wallpapers');
      expect(url.queryParameters,
          {'page': '2', 'per_page': '20', 'sort': 'oldest'});
    });

    test('random() asks for one random wallpaper', () async {
      final c = _client((_) => _json(pageJson(lastPage: 1)));
      final wallpaper = await c.client.random(categoryId: 5);
      expect(wallpaper?.id, 12227);
      expect(c.requests.single.url.queryParameters,
          {'per_page': '1', 'category_id': '5', 'sort': 'random'});
    });

    test('random() returns null when nothing matches', () async {
      final c = _client((_) => _json(pageJson(data: [], total: 0)));
      expect(await c.client.random(search: 'nothing-matches'), isNull);
    });

    test('a custom base URL keeps its path and query, without double slashes',
        () async {
      final c = _client(
        (_) => _json(pageJson()),
        baseUrl: 'https://proxy.example.com:8443/api/nexwall/?region=in',
      );
      await c.client.wallpapers(perPage: 5);
      expect(c.requests.single.url.toString(),
          'https://proxy.example.com:8443/api/nexwall/wallpapers?region=in&per_page=5');
    });

    test('proxy() sends no Authorization header unless given one', () async {
      final requests = <http.Request>[];
      final mock = MockClient((r) async {
        requests.add(r);
        return _json(pageJson());
      });
      await NexWallClient.proxy(
        baseUrl: 'https://api.example.com/nexwall',
        httpClient: mock,
      ).wallpapers();
      await NexWallClient.proxy(
        baseUrl: 'https://api.example.com/nexwall',
        headers: {'Authorization': 'Bearer my-app-session'},
        httpClient: mock,
      ).categories();

      expect(requests[0].url.toString(),
          'https://api.example.com/nexwall/wallpapers');
      expect(requests[0].headers.containsKey('Authorization'), isFalse);
      expect(requests[1].headers['Authorization'], 'Bearer my-app-session');
    });
  });

  group('responses', () {
    test('categories() returns typed categories', () async {
      final c = _client((_) => _json(categoriesJson()));
      final categories = await c.client.categories();
      expect(categories, hasLength(2));
      expect(categories.first.name, 'AMOLED Dark');
      expect(categories.last.isPremium, isTrue);
    });

    test('wallpapers() returns a page with rate-limit info', () async {
      final c = _client((_) => _json(pageJson(currentPage: 1, lastPage: 15),
          headers: _quotaHeaders));
      final page = await c.client.wallpapers();
      expect(page.items.single.id, 12227);
      expect(page.hasMore, isTrue);
      expect(page.nextPage, 2);
      expect(page.rateLimit?.limit, 100);
      expect(page.rateLimit?.remaining, 99);
      expect(page.rateLimit?.plan, 'free');
      expect(c.client.rateLimit?.resetAt, DateTime.utc(2027, 1, 1));
    });

    test('wallpaper(id) unwraps data', () async {
      final c =
          _client((_) => _json({'data': liveWallpaperJson(), 'plan': 'ultra'}));
      final wallpaper = await c.client.wallpaper(9001);
      expect(c.requests.single.url.path, '/api/developer/v1/wallpapers/9001');
      expect(wallpaper.isLive, isTrue);
    });

    test('decodes UTF-8 even when the charset is missing', () async {
      final c = _client((_) => _json({
            'data': [
              {'id': 1, 'name': 'Festivals & Culture ₹', 'slug': 'x'},
            ],
          }, charset: false));
      final categories = await c.client.categories();
      expect(categories.single.name, 'Festivals & Culture ₹');
    });

    test('a 200 that is not JSON throws NexWallInvalidResponseException',
        () async {
      final c = _client((_) => http.Response('<html>maintenance</html>', 200,
          headers: {'content-type': 'text/html'}));
      await expectLater(
        c.client.wallpapers(),
        throwsA(isA<NexWallInvalidResponseException>()
            .having((e) => e.body, 'body', contains('maintenance'))),
      );
    });

    test('a 200 without data throws NexWallInvalidResponseException', () async {
      final c = _client((_) => _json({'plan': 'free'}));
      await expectLater(c.client.categories(),
          throwsA(isA<NexWallInvalidResponseException>()));
      await expectLater(c.client.wallpaper(1),
          throwsA(isA<NexWallInvalidResponseException>()));
    });
  });

  group('errors', () {
    test('401 throws NexWallUnauthorizedException', () async {
      final c = _client((_) => _json({
            'success': false,
            'status': 401,
            'message':
                'Developer API key is missing or invalid. Send it as: Authorization: Bearer YOUR_API_KEY',
            'data': <Object?>[],
          }, status: 401));
      await expectLater(
        c.client.categories(),
        throwsA(isA<NexWallUnauthorizedException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having(
                (e) => e.message, 'message', contains('missing or invalid'))),
      );
    });

    test('403 for a plan carries the upgrade fields', () async {
      final c = _client((_) => _json({
            'success': false,
            'status': 403,
            'error': 'Forbidden',
            'message':
                'Live video wallpapers require the Ultra developer plan.',
            'required_plan': 'ultra',
            'current_plan': 'free',
            'upgrade_url':
                'https://nexwall.kodnextech.com/developers/upgrade?plan=ultra&src=403',
            'upgrade_plan': 'ultra',
            'upgrade_price': '₹949/mo · \$11.49/mo',
            'data': <Object?>[],
          }, status: 403, charset: false, headers: _quotaHeaders));

      await expectLater(
        c.client.wallpapers(type: WallpaperType.live),
        throwsA(isA<NexWallForbiddenException>()
            .having((e) => e.isPlanRequired, 'isPlanRequired', isTrue)
            .having((e) => e.requiredPlan, 'requiredPlan', 'ultra')
            .having((e) => e.currentPlan, 'currentPlan', 'free')
            .having((e) => e.upgradeUrl, 'upgradeUrl',
                contains('/developers/upgrade?plan=ultra'))
            .having((e) => e.upgradePlan, 'upgradePlan', 'ultra')
            .having(
                (e) => e.upgradePrice, 'upgradePrice', '₹949/mo · \$11.49/mo')
            .having((e) => e.errorCode, 'errorCode', 'Forbidden')
            .having((e) => e.rateLimit?.remaining, 'remaining', 99)),
      );
    });

    test('a 403 HTML page (not from the API) has no upgrade fields', () async {
      final c = _client((_) => http.Response('<html>blocked</html>', 403,
          reasonPhrase: 'Forbidden'));
      await expectLater(
        c.client.categories(),
        throwsA(isA<NexWallForbiddenException>()
            .having((e) => e.isPlanRequired, 'isPlanRequired', isFalse)
            .having((e) => e.upgradeUrl, 'upgradeUrl', isNull)
            .having((e) => e.message, 'message', 'HTTP 403 Forbidden')),
      );
    });

    test('404 throws NexWallNotFoundException', () async {
      final c = _client((_) => _json({
            'success': false,
            'status': 404,
            'message': 'Wallpaper not found or not available on your plan.',
            'data': <Object?>[],
          }, status: 404));
      await expectLater(
          c.client.wallpaper(123), throwsA(isA<NexWallNotFoundException>()));
    });

    test('422 carries the per-field errors', () async {
      final c = _client((_) => _json({
            'message': 'The search field must be at least 2 characters.',
            'errors': {
              'search': ['The search field must be at least 2 characters.'],
            },
          }, status: 422));
      await expectLater(
        c.client.wallpapers(search: 'ab'),
        throwsA(isA<NexWallValidationException>()
            .having((e) => e.errors['search'], 'errors[search]', hasLength(1))),
      );
    });

    test('429 daily quota: retryAfter, resetsAt and upgrade fields', () async {
      final c = _client((_) => _json(
          {
            'success': false,
            'status': 429,
            'error': 'rate_limit_exceeded',
            'message':
                'Daily API request limit reached for your Free plan (100/100 calls used).',
            'data': <Object?>[],
            'remaining_requests_today': 0,
            'quota': {
              'plan': 'free',
              'limit': 100,
              'used': 100,
              'remaining': 0,
              'resets_at': '2027-01-01T00:00:00+00:00',
              'retry_after_seconds': 3600,
              'upgrade_url':
                  'https://nexwall.kodnextech.com/developers/upgrade?plan=premium&src=429',
            },
            'upgrade_url':
                'https://nexwall.kodnextech.com/developers/upgrade?plan=premium&src=429',
            'upgrade_plan': 'premium',
            'upgrade_price': '₹449/mo · \$5.49/mo',
          },
          status: 429,
          headers: {
            'retry-after': '3600',
            'x-ratelimit-limit': '100',
            'x-ratelimit-remaining': '0',
            'x-ratelimit-reset': '1798761600',
            'x-developer-api-plan': 'free',
          }));

      await expectLater(
        c.client.wallpapers(),
        throwsA(isA<NexWallRateLimitException>()
            .having((e) => e.isDailyLimit, 'isDailyLimit', isTrue)
            .having((e) => e.isPerMinuteLimit, 'isPerMinuteLimit', isFalse)
            .having((e) => e.retryAfter, 'retryAfter', const Duration(hours: 1))
            .having((e) => e.resetsAt, 'resetsAt', DateTime.utc(2027, 1, 1))
            .having((e) => e.upgradePlan, 'upgradePlan', 'premium')
            .having(
                (e) => e.upgradePrice, 'upgradePrice', '₹449/mo · \$5.49/mo')
            .having((e) => e.upgradeUrl, 'upgradeUrl', contains('plan=premium'))
            .having((e) => e.rateLimit?.remaining, 'remaining', 0)),
      );
      expect(c.client.rateLimit?.remaining, 0);
    });

    test('429 per minute', () async {
      final c = _client((_) => _json(
          {
            'success': false,
            'status': 429,
            'error': 'per_minute_limit_exceeded',
            'message': 'Too many requests per minute. Please slow down.',
            'data': <Object?>[],
            'upgrade_url':
                'https://nexwall.kodnextech.com/developers/upgrade?plan=premium&src=429_minute',
            'upgrade_plan': 'premium',
            'upgrade_price': '₹449/mo · \$5.49/mo',
          },
          status: 429,
          headers: {
            'retry-after': '17',
            'x-ratelimit-reset': '1798700000',
          }));
      await expectLater(
        c.client.categories(),
        throwsA(isA<NexWallRateLimitException>()
            .having((e) => e.isPerMinuteLimit, 'isPerMinuteLimit', isTrue)
            .having(
                (e) => e.retryAfter, 'retryAfter', const Duration(seconds: 17))
            // The reset header of a per-minute 429 is not the daily reset.
            .having((e) => e.resetsAt, 'resetsAt', isNull)),
      );
    });

    test('5xx throws NexWallServerException', () async {
      for (final status in [500, 502, 503]) {
        final c = _client((_) => http.Response('Service Unavailable', status));
        await expectLater(
          c.client.wallpapers(),
          throwsA(isA<NexWallServerException>()
              .having((e) => e.statusCode, 'statusCode', status)
              .having((e) => e.body, 'body', 'Service Unavailable')),
        );
      }
    });

    test('other statuses throw the base NexWallException', () async {
      final c = _client((_) => http.Response('', 405));
      await expectLater(
        c.client.wallpapers(),
        throwsA(isA<NexWallException>()
            .having((e) => e.runtimeType, 'type', NexWallException)
            .having((e) => e.statusCode, 'statusCode', 405)
            .having((e) => e.body, 'body', isNull)),
      );
    });

    test('connection failures throw NexWallNetworkException', () async {
      final c = _client(
          (r) => throw http.ClientException('Connection refused', r.url));
      await expectLater(
        c.client.wallpapers(),
        throwsA(isA<NexWallNetworkException>()
            .having((e) => e.statusCode, 'statusCode', isNull)
            .having((e) => e.cause, 'cause', isA<http.ClientException>())),
      );
    });

    test('slow responses throw NexWallTimeoutException', () async {
      final mock = MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return _json(pageJson());
      });
      final client = NexWallClient(
        apiKey: _key,
        httpClient: mock,
        timeout: const Duration(milliseconds: 20),
      );
      await expectLater(
        client.wallpapers(),
        throwsA(isA<NexWallTimeoutException>().having(
            (e) => e.timeout, 'timeout', const Duration(milliseconds: 20))),
      );
    });
  });

  group('the API key never leaks', () {
    test('not in toString() of the client or of any error', () async {
      final responses = <http.Response>[
        _json({'message': 'invalid'}, status: 401),
        _json({'message': 'upgrade', 'upgrade_url': 'https://x'}, status: 403),
        _json({'message': 'missing'}, status: 404),
        _json({'message': 'bad', 'errors': <String, Object?>{}}, status: 422),
        _json({'message': 'slow down'}, status: 429),
        http.Response('oops', 500),
        http.Response('<html></html>', 200),
      ];
      var index = 0;
      final client = NexWallClient(
        apiKey: _key,
        httpClient: MockClient((_) async => responses[index++]),
      );
      expect(client.toString(), isNot(contains('sEcReT')));

      for (var i = 0; i < responses.length; i++) {
        try {
          await client.wallpapers();
          fail('expected an error');
        } on NexWallException catch (error) {
          expect(error.toString(), isNot(contains('sEcReT')));
          expect(error.message, isNot(contains('sEcReT')));
          expect('${error.body}', isNot(contains('sEcReT')));
        }
      }

      final network = NexWallClient(
        apiKey: _key,
        httpClient: MockClient(
            (r) => throw http.ClientException('Failed host lookup', r.url)),
      );
      await expectLater(
        network.wallpapers(),
        throwsA(predicate<Object>((e) => !e.toString().contains('sEcReT'))),
      );
    });

    test('not in ArgumentError for a malformed key', () {
      expect(
        () => NexWallClient(apiKey: 'sEcReT key with spaces'),
        throwsA(isA<ArgumentError>().having(
            (e) => e.toString(), 'toString', isNot(contains('sEcReT')))),
      );
    });
  });

  group('argument checks (no request is sent)', () {
    test('rejects bad values before calling the API', () async {
      final c = _client((_) => fail('no request expected'));
      final client = c.client;
      await expectLater(client.wallpapers(perPage: 0), throwsRangeError);
      await expectLater(client.wallpapers(perPage: 101), throwsRangeError);
      await expectLater(client.wallpapers(page: 0), throwsRangeError);
      await expectLater(client.wallpapers(page: 1001), throwsRangeError);
      await expectLater(client.wallpapers(search: 'a'), throwsArgumentError);
      await expectLater(
          client.wallpapers(search: 'x' * 101), throwsArgumentError);
      await expectLater(
          client.wallpapers(resolution: '4k; drop'), throwsArgumentError);
      await expectLater(client.wallpapers(categoryId: 0), throwsArgumentError);
      await expectLater(client.categoryWallpapers(-1), throwsArgumentError);
      await expectLater(client.wallpaper(0), throwsArgumentError);
      expect(c.requests, isEmpty);
    });

    test('a blank search is simply left out', () async {
      final c = _client((_) => _json(pageJson()));
      await c.client.wallpapers(search: '   ');
      expect(c.requests.single.url.hasQuery, isFalse);
    });

    test('constructor checks', () {
      expect(() => NexWallClient(apiKey: ''), throwsArgumentError);
      expect(() => NexWallClient(apiKey: '   '), throwsArgumentError);
      expect(
          () => NexWallClient(apiKey: 'a\r\nX-Evil: 1'), throwsArgumentError);
      expect(() => NexWallClient(apiKey: _key, baseUrl: 'nexwall.example'),
          throwsArgumentError);
      expect(() => NexWallClient(apiKey: _key, baseUrl: 'ftp://x.example'),
          throwsArgumentError);
      expect(() => NexWallClient(apiKey: _key, timeout: Duration.zero),
          throwsArgumentError);
    });
  });

  group('demo mode', () {
    test('calls /demo/wallpapers without an Authorization header', () async {
      final c = _client(
        (_) => _json(demoJson(),
            headers: {'x-ratelimit-limit': '10', 'x-ratelimit-remaining': '9'}),
        demo: true,
      );
      expect(c.client.isDemo, isTrue);

      final page =
          await c.client.wallpapers(perPage: 2, sort: WallpaperSort.random);
      final request = c.requests.single;
      expect(request.url.toString(),
          'https://nexwall.kodnextech.com/api/developer/v1/demo/wallpapers?per_page=2&sort=random');
      expect(request.headers.containsKey('Authorization'), isFalse);
      expect(page.isDemo, isTrue);
      expect(page.items, hasLength(2));
      expect(page.hasMore, isFalse);
      expect(page.rateLimit?.limit, 10);
      expect(page.rateLimit?.plan, isNull);
    });

    test('categoryWallpapers() and random() use the demo filters', () async {
      final c = _client((_) => _json(demoJson()), demo: true);
      await c.client.categoryWallpapers(22, search: 'diwali');
      await c.client.random();
      expect(c.requests[0].url.path, '/api/developer/v1/demo/wallpapers');
      expect(c.requests[0].url.queryParameters,
          {'category_id': '22', 'search': 'diwali'});
      expect(c.requests[1].url.queryParameters,
          {'per_page': '1', 'sort': 'random'});
    });

    test('page 1 and type image are accepted and not sent', () async {
      final c = _client((_) => _json(demoJson()), demo: true);
      await c.client.wallpapers(page: 1, type: WallpaperType.image);
      expect(c.requests.single.url.hasQuery, isFalse);
    });

    test('rejects what the demo cannot do, without a request', () async {
      final c = _client((_) => fail('no request expected'), demo: true);
      final client = c.client;
      await expectLater(client.categories(), throwsUnsupportedError);
      await expectLater(client.wallpaper(1), throwsUnsupportedError);
      await expectLater(client.wallpapers(perPage: 11), throwsRangeError);
      await expectLater(client.wallpapers(page: 2), throwsArgumentError);
      await expectLater(
          client.wallpapers(type: WallpaperType.live), throwsArgumentError);
      await expectLater(
          client.wallpapers(sort: WallpaperSort.oldest), throwsArgumentError);
      await expectLater(
          client.wallpapers(resolution: '4k'), throwsArgumentError);
      await expectLater(
          client.wallpapers(updatedSince: DateTime(2026)), throwsArgumentError);
      expect(c.requests, isEmpty);
    });

    test('the demo 429 has no upgrade fields', () async {
      final c = _client(
        (_) => _json(
            {
              'success': false,
              'status': 429,
              'error': 'rate_limit_exceeded',
              'message': 'Too many requests. Please retry after 50000 seconds.',
              'data': <Object?>[],
            },
            status: 429,
            headers: {'retry-after': '50000'}),
        demo: true,
      );
      await expectLater(
        c.client.wallpapers(),
        throwsA(isA<NexWallRateLimitException>()
            .having((e) => e.isDailyLimit, 'isDailyLimit', isTrue)
            .having((e) => e.retryAfter, 'retryAfter',
                const Duration(seconds: 50000))
            .having((e) => e.upgradeUrl, 'upgradeUrl', isNull)),
      );
    });
  });

  group('close()', () {
    test('leaves a client passed in open', () async {
      final inner = _TrackingClient();
      NexWallClient(apiKey: _key, httpClient: inner).close();
      expect(inner.closed, isFalse);
    });
  });
}

class _TrackingClient extends http.BaseClient {
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      throw UnimplementedError();

  @override
  void close() => closed = true;
}
