import 'dart:io';

import 'package:nexwall/nexwall.dart';
import 'package:nexwall/src/version.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  group('Wallpaper.fromJson', () {
    test('reads every documented field', () {
      final w = Wallpaper.fromJson(imageWallpaperJson());

      expect(w.id, 12227);
      expect(w.categoryId, 7);
      expect(w.imageUrl, endsWith('dd4a774c.jpg'));
      expect(w.thumbnailUrl, endsWith('-thumb.webp'));
      expect(w.isPremium, isFalse);
      expect(w.type, WallpaperType.image);
      expect(w.isLive, isFalse);
      expect(w.videoUrl, isNull);
      expect(w.videoThumbnailUrl, isNull);
      expect(w.durationSeconds, isNull);
      expect(w.resolution, '1440x2578');
      expect(w.width, 1440);
      expect(w.height, 2578);
      expect(w.aspectRatio, '720:1289');
      expect(w.aspectRatioValue, closeTo(1440 / 2578, 1e-9));
      expect(w.fileSizeKb, 420);
      expect(w.category?.id, 7);
      expect(w.category?.name, 'Art & Illustrations');
      expect(w.category?.isPremium, isTrue);
      expect(w.categories.map((c) => c.slug),
          ['art-illustrations', 'festivals-culture']);
      expect(w.previewUrl, w.thumbnailUrl);
    });

    test('splits tags and drops empty entries', () {
      final w = Wallpaper.fromJson(imageWallpaperJson());
      expect(w.tagList,
          ['diwali celebration', 'indian traditional', 'festive glow']);
      expect(const Wallpaper(id: 1).tagList, isEmpty);
    });

    test('reads live wallpapers', () {
      final w = Wallpaper.fromJson(liveWallpaperJson());
      expect(w.type, WallpaperType.live);
      expect(w.isLive, isTrue);
      expect(w.videoUrl, endsWith('.mp4'));
      expect(w.durationSeconds, 12);
      expect(w.category, isNull);
      expect(w.categories, isEmpty);
      // No thumbnail_url: the grid preview falls back to the video poster.
      expect(w.previewUrl, endsWith('poster-thumb.webp'));
    });

    test('keeps unknown fields in raw and tolerates odd types', () {
      final w = Wallpaper.fromJson({
        'id': '55',
        'width': 1080.0,
        'height': '1920',
        'is_premium': 'true',
        'type': 'something-new',
        'image_url': '',
        'categories': [
          'not an object',
          {'id': 3, 'name': 'Nature', 'slug': 'nature', 'is_premium': 0},
        ],
        'brand_new_field': {'nested': true},
      });
      expect(w.id, 55);
      expect(w.width, 1080);
      expect(w.height, 1920);
      expect(w.isPremium, isTrue);
      expect(w.type, WallpaperType.image);
      expect(w.imageUrl, isNull);
      expect(w.previewUrl, isNull);
      expect(w.categories.single.name, 'Nature');
      expect(w.raw['brand_new_field'], {'nested': true});
      expect(() => w.raw['x'] = 1, throwsUnsupportedError);
    });

    test('survives an empty object', () {
      final w = Wallpaper.fromJson(const {});
      expect(w.id, 0);
      expect(w.type, WallpaperType.image);
      expect(w.aspectRatioValue, isNull);
    });

    test('toJson round-trips', () {
      final original = Wallpaper.fromJson(imageWallpaperJson());
      final copy = Wallpaper.fromJson(original.toJson());
      expect(copy.toJson(), original.toJson());
      expect(copy.raw['license'], 'example');
    });
  });

  group('WallpaperCategory.fromJson', () {
    test('reads categories, including numbers sent as strings', () {
      final list = (categoriesJson()['data'] as List)
          .cast<Map<String, Object?>>()
          .map(WallpaperCategory.fromJson)
          .toList();

      expect(list[0].id, 1);
      expect(list[0].name, 'AMOLED Dark');
      expect(list[0].slug, 'amoled-dark');
      expect(list[0].coverImageUrl, endsWith('amoled.webp'));
      expect(list[0].wallpaperCount, 24);
      expect(list[0].isPremium, isFalse);
      expect(list[0].raw['sort_hint'], isNotNull);

      expect(list[1].id, 32);
      expect(list[1].wallpaperCount, 80);
      expect(list[1].isPremium, isTrue);
      expect(list[1].coverImageUrl, isNull);
    });

    test('toJson round-trips', () {
      final c = WallpaperCategory.fromJson(
          (categoriesJson()['data'] as List).first as Map<String, Object?>);
      expect(WallpaperCategory.fromJson(c.toJson()).toJson(), c.toJson());
    });
  });

  group('WallpaperPage.fromJson', () {
    test('reads paging fields', () {
      final page = WallpaperPage.fromJson(
          pageJson(currentPage: 2, lastPage: 15, perPage: 50, total: 714));
      expect(page.items, hasLength(1));
      expect(page.currentPage, 2);
      expect(page.lastPage, 15);
      expect(page.perPage, 50);
      expect(page.total, 714);
      expect(page.plan, 'free');
      expect(page.remainingRequestsToday, 99);
      expect(page.isDemo, isFalse);
      expect(page.hasMore, isTrue);
      expect(page.nextPage, 3);
    });

    test('last page has no next page', () {
      final page = WallpaperPage.fromJson(pageJson(currentPage: 15));
      expect(page.hasMore, isFalse);
      expect(page.nextPage, isNull);
    });

    test('reads the demo shape', () {
      final page = WallpaperPage.fromJson(demoJson());
      expect(page.isDemo, isTrue);
      expect(page.items, hasLength(2));
      expect(page.remainingRequestsToday, isNull);
      expect(page.hasMore, isFalse);
    });

    test('falls back when paging fields are missing', () {
      final page = WallpaperPage.fromJson({
        'data': [imageWallpaperJson()],
      });
      expect(page.currentPage, 1);
      expect(page.lastPage, 1);
      expect(page.perPage, 1);
      expect(page.total, 1);
      expect(WallpaperPage.fromJson(const {}).isEmpty, isTrue);
    });
  });

  group('RateLimitInfo.fromHeaders', () {
    test('reads the quota headers case-insensitively', () {
      final info = RateLimitInfo.fromHeaders({
        'X-RateLimit-Limit': '100',
        'x-ratelimit-remaining': ' 42 ',
        'X-RATELIMIT-RESET': '1798761600',
        'X-Developer-Api-Plan': 'free',
        'Retry-After': '30',
      });
      expect(info.limit, 100);
      expect(info.remaining, 42);
      expect(info.resetAt, DateTime.utc(2027, 1, 1));
      expect(info.resetAt!.isUtc, isTrue);
      expect(info.plan, 'free');
      expect(info.retryAfter, const Duration(seconds: 30));
      expect(info.isEmpty, isFalse);
    });

    test('missing or unreadable headers become null', () {
      final info = RateLimitInfo.fromHeaders({
        'x-ratelimit-limit': 'lots',
        'retry-after': 'Wed, 21 Oct 2015 07:28:00 GMT',
        'content-type': 'application/json',
      });
      expect(info.limit, isNull);
      expect(info.retryAfter, isNull);
      expect(info.isEmpty, isTrue);
    });
  });

  test('packageVersion matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match =
        RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec);
    expect(match?.group(1), packageVersion);
  });
}
