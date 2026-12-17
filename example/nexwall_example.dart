// Console example for package:nexwall.
//
// With your API key (free at https://nexwall.kodnextech.com/developers/register):
//   NEXWALL_API_KEY=your_key dart run example/nexwall_example.dart
//
// Without a key, it uses the keyless demo endpoint:
//   dart run example/nexwall_example.dart

import 'dart:io';

import 'package:nexwall/nexwall.dart';

Future<void> main() async {
  final apiKey = Platform.environment['NEXWALL_API_KEY'] ?? '';
  final client = apiKey.trim().isEmpty
      ? NexWallClient.demo()
      : NexWallClient(apiKey: apiKey);

  try {
    if (!client.isDemo) {
      final categories = await client.categories();
      print('Categories on your plan: ${categories.length}');
      for (final category in categories.take(5)) {
        print('  #${category.id} ${category.name} '
            '(${category.wallpaperCount} wallpapers)');
      }
    }

    final page = await client.wallpapers(
      perPage: 5,
      sort: WallpaperSort.popular,
    );
    print('\n${page.items.length} of ${page.total} wallpapers'
        '${page.isDemo ? ' (keyless demo)' : ''}:');
    for (final wallpaper in page.items) {
      print('  #${wallpaper.id} ${wallpaper.resolution ?? ''} '
          '${wallpaper.imageUrl}');
    }

    final random = await client.random();
    if (random != null) {
      print('\nRandom wallpaper: ${random.imageUrl}');
    }

    final rateLimit = client.rateLimit;
    if (!client.isDemo && rateLimit?.remaining != null) {
      print('\nRequests left today: '
          '${rateLimit!.remaining} of ${rateLimit.limit}');
    }
  } on NexWallRateLimitException catch (error) {
    print('Rate limited: ${error.message}');
    print('Retry after: ${error.retryAfter?.inSeconds ?? '?'} s');
    if (error.upgradeUrl != null) {
      print('Higher limits: ${error.upgradeUrl} (${error.upgradePrice})');
    }
  } on NexWallForbiddenException catch (error) {
    print('Needs a higher plan: ${error.message}');
    if (error.upgradeUrl != null) print('Upgrade: ${error.upgradeUrl}');
  } on NexWallUnauthorizedException catch (error) {
    print('Check NEXWALL_API_KEY: ${error.message}');
  } on NexWallException catch (error) {
    print('NexWall error: $error');
  } finally {
    client.close();
  }
}
