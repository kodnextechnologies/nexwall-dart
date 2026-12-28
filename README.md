# nexwall

Dart and Flutter client for the [NexWall Wallpaper API](https://nexwall.kodnextech.com/wallpaper-api), a REST API that serves wallpaper content: phone-portrait wallpapers in HD up to 4K, sorted into categories, plus live (MP4) wallpapers on the Ultra plan. Use it to fill a Flutter wallpaper app with content without hosting your own image catalog.

- Pure Dart: works in Flutter (Android, iOS, web, desktop), command-line tools and servers. The only dependency is `package:http`.
- Typed models, paging, rate-limit info and typed errors, including the upgrade details the API sends with `403` and `429` responses.
- A keyless demo mode, so you can try it before you sign up.

This package fetches wallpaper data. It does not change the device wallpaper; for that, pair it with a wallpaper-setter plugin.

## Install

```sh
flutter pub add nexwall
# or, in a pure Dart project
dart pub add nexwall
```

## Get a free API key

Create a developer account at **https://nexwall.kodnextech.com/developers/register**. Your API key is shown in the developer dashboard. The Free plan needs no credit card.

## Quick start

```dart
import 'package:nexwall/nexwall.dart';

Future<void> main() async {
  final client = NexWallClient(apiKey: 'YOUR_API_KEY');

  final categories = await client.categories();
  final page = await client.wallpapers(
    categoryId: categories.first.id,
    sort: WallpaperSort.popular,
    perPage: 20,
  );

  for (final wallpaper in page.items) {
    print('${wallpaper.id}: ${wallpaper.imageUrl}');
  }

  if (page.hasMore) {
    final next = await client.wallpapers(
      categoryId: categories.first.id,
      sort: WallpaperSort.popular,
      perPage: 20,
      page: page.nextPage,
    );
    print('Page ${next.currentPage} of ${next.lastPage}');
  }

  client.close();
}
```

| Method | Endpoint |
|---|---|
| `categories()` | `GET /categories` |
| `wallpapers({page, perPage, categoryId, type, search, sort, resolution, updatedSince})` | `GET /wallpapers` |
| `categoryWallpapers(categoryId, {page, perPage, type, search, sort, resolution, updatedSince})` | `GET /categories/{categoryId}/wallpapers` |
| `wallpaper(id)` | `GET /wallpapers/{id}` |
| `random({categoryId, type, search, resolution})` | `GET /wallpapers?sort=random&per_page=1` |

Filters:

- `perPage`: 1 to 100 (the API default is 50; Free keys get at most 20 per page). `page`: 1 to 1000.
- `sort`: `WallpaperSort.newest` (default), `oldest`, `popular` or `random`. `random` returns one random sample drawn from the newest 200 matches, so it has no further pages.
- `search`: 2 to 100 characters, matched against wallpaper tags.
- `type`: `WallpaperType.image` or `WallpaperType.live` (live needs the Ultra plan).
- `resolution`: for example `'4k'` or `'2160x3840'`.
- `updatedSince`: catalog sync; only wallpapers updated at or after this time. The API rounds it down to the hour, so de-duplicate by `id`.

A `Wallpaper` has `id`, `imageUrl`, `thumbnailUrl`, `previewUrl` (the image to show in a grid), `width`, `height`, `resolution`, `aspectRatio`, `fileSizeKb`, `tags`/`tagList`, `isPremium`, `type`/`isLive`, `videoUrl`, `videoThumbnailUrl`, `durationSeconds`, `category` and `categories`. Fields the package does not model yet are in `raw`.

## Flutter: a wallpaper grid

```dart
import 'package:flutter/material.dart';
import 'package:nexwall/nexwall.dart';

class WallpaperGrid extends StatefulWidget {
  const WallpaperGrid({super.key, required this.client});

  final NexWallClient client;

  @override
  State<WallpaperGrid> createState() => _WallpaperGridState();
}

class _WallpaperGridState extends State<WallpaperGrid> {
  late final Future<WallpaperPage> _page =
      widget.client.wallpapers(perPage: 30, sort: WallpaperSort.popular);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<WallpaperPage>(
      future: _page,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final wallpapers = snapshot.data!.items;
        return GridView.builder(
          padding: const EdgeInsets.all(8),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            childAspectRatio: 9 / 16,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: wallpapers.length,
          itemBuilder: (context, index) {
            final url = wallpapers[index].previewUrl;
            return ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: url == null
                  ? const ColoredBox(color: Colors.black12)
                  : Image.network(url, fit: BoxFit.cover),
            );
          },
        );
      },
    );
  }
}
```

Create the client once (for example in `main()` or your state management) and pass it in: `WallpaperGrid(client: NexWallClient.demo())` works without a key while you build the UI. For infinite scroll, request `page.nextPage` while `page.hasMore` is true.

## Try it without a key (demo mode)

```dart
final client = NexWallClient.demo();
final page = await client.wallpapers(perPage: 10, sort: WallpaperSort.random);
print(page.items.map((w) => w.imageUrl));
```

The demo calls `GET /demo/wallpapers`: Free-plan wallpapers only, up to 10 per request, no pagination, and 10 requests per minute and 30 per day per IP address. `wallpapers()`, `categoryWallpapers()` and `random()` work in demo mode; `categories()` and `wallpaper(id)` need a key. The demo is for trying the API, not for shipping an app.

## Errors, rate limits and upgrades

Every failed request throws a subclass of `NexWallException`:

| Exception | When |
|---|---|
| `NexWallUnauthorizedException` | `401`: the API key is missing, invalid or revoked. |
| `NexWallForbiddenException` | `403`: the request needs a higher plan (`type: live` needs Ultra, a premium category needs Pro or Ultra). Has `requiredPlan`, `upgradeUrl`, `upgradePlan` and `upgradePrice`. |
| `NexWallNotFoundException` | `404`: the wallpaper does not exist or is not on your plan. |
| `NexWallValidationException` | `422`: a parameter was rejected; see `errors`. |
| `NexWallRateLimitException` | `429`: per-minute limit (`isPerMinuteLimit`) or daily quota (`isDailyLimit`). Has `retryAfter`, `resetsAt`, and on Free and Pro keys `upgradeUrl`, `upgradePlan` and `upgradePrice` for the next plan. |
| `NexWallServerException` | `5xx`: a problem on the API side; retry later. |
| `NexWallNetworkException`, `NexWallTimeoutException` | No response (offline, DNS, TLS, CORS, timeout). |
| `NexWallInvalidResponseException` | A success status with a body that is not the expected JSON. |

```dart
try {
  final page = await client.wallpapers(type: WallpaperType.live);
  print(page.items.length);
} on NexWallForbiddenException catch (e) {
  // e.upgradePlan is 'ultra'; 'premium' is the plan sold as Pro.
  print('${e.message}\nUpgrade: ${e.upgradeUrl} (${e.upgradePrice})');
} on NexWallRateLimitException catch (e) {
  print('Slow down, retry in ${e.retryAfter?.inSeconds} s');
  if (e.upgradeUrl != null) print('More requests: ${e.upgradeUrl}');
} on NexWallException catch (e) {
  print('Request failed: $e');
}
```

After each response, `client.rateLimit` (and `page.rateLimit`) holds the `X-RateLimit-*` headers: `limit` and `remaining` for your daily quota, `resetAt` (the quota resets at 00:00 UTC) and `plan`. Header values that cannot be valid (for example a reset time far outside the `DateTime` range) become `null`.

The client never retries on its own and gives up after `timeout` (30 seconds by default). Error messages and `body` never contain your API key, or the credentials of a `proxy()` client: if a server echoes them back, they are replaced with `***`. Messages for network errors leave out the URL's user info and query.

## Plans

| Plan | Requests per day | Requests per minute | API keys | Content |
|---|---|---|---|---|
| Free | 100 for the first 7 days, then 25 | 60 | 1 | A rotating collection of up to 2,000 non-premium images, each added at least 30 days ago, up to 20 per page |
| Pro (`premium` in the API) | 10,000 | 180 | 3 | Every image, including the premium categories |
| Ultra (`ultra`) | 50,000 | 300 | 5 | Adds live (video) wallpapers |

Current prices are on the [pricing page](https://nexwall.kodnextech.com/wallpaper-api/pricing).

## Keep your API key out of apps you ship

Anything inside an APK, IPA or web build can be extracted, including an API key. (The client also refuses to send a key over plain `http://`, except to `localhost`.) A hard-coded key is fine for local development, but for a public app run a small backend proxy that holds the key and forwards requests, and point the app at it:

```dart
final client = NexWallClient.proxy(
  baseUrl: 'https://api.your-app.example/nexwall',
  // Optional: your own auth for the proxy, never the NexWall key.
  headers: {'Authorization': 'Bearer USER_SESSION_TOKEN'},
);
```

The proxy only needs to forward the four GET paths with their query string and add the key on the server. A minimal Dart version (`dart:io` + `package:http`):

```dart
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:nexwall/nexwall.dart';

final _allowed = RegExp(r'^/(categories(/\d+/wallpapers)?|wallpapers(/\d+)?)$');

Future<void> main() async {
  final apiKey = Platform.environment['NEXWALL_API_KEY']!;
  final upstream = http.Client();
  final server = await HttpServer.bind(InternetAddress.anyIPv4, 8080);

  await for (final request in server) {
    final path = request.uri.path.replaceFirst('/nexwall', '');
    if (request.method != 'GET' || !_allowed.hasMatch(path)) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      continue;
    }
    final query = request.uri.queryParameters;
    final response = await upstream.get(
      Uri.parse('${NexWallClient.defaultBaseUrl}$path')
          .replace(queryParameters: query.isEmpty ? null : query),
      headers: {'Authorization': 'Bearer $apiKey', 'Accept': 'application/json'},
    );
    request.response
      ..statusCode = response.statusCode
      ..headers.contentType = ContentType.json
      ..add(response.bodyBytes);
    await request.response.close();
  }
}
```

In production, also check your own users' auth (or add a per-user limit) and cache responses, so the proxy is not an open door to your quota. Proxy examples for Next.js, Laravel and Node are in [nexwall-web-starter](https://github.com/kodnextechnologies/nexwall-web-starter).

## Links

- [API documentation](https://nexwall.kodnextech.com/wallpaper-api/docs) and [OpenAPI spec](https://nexwall.kodnextech.com/openapi.json)
- [Flutter wallpaper app tutorial](https://nexwall.kodnextech.com/wallpaper-api/guides/flutter-wallpaper-app-tutorial) and [Flutter starter app](https://github.com/kodnextechnologies/nexwall-flutter-wallpaper-app)
- Other clients: [JavaScript](https://github.com/kodnextechnologies/nexwall-js), [Python](https://github.com/kodnextechnologies/nexwall-python)
- Questions: support@kodnextech.com

## License

The MIT license in this repository covers the code of this client package only.
