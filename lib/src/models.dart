import 'enums.dart';
import 'json.dart';
import 'rate_limit.dart';

/// A wallpaper category from `GET /categories`.
class WallpaperCategory {
  /// Creates a category.
  const WallpaperCategory({
    required this.id,
    required this.name,
    required this.slug,
    this.coverImageUrl,
    this.wallpaperCount = 0,
    this.isPremium = false,
    this.raw = const {},
  });

  /// Reads a category object from the API. Unknown fields are kept in [raw]
  /// and missing or mistyped fields fall back to defaults.
  factory WallpaperCategory.fromJson(Map<String, Object?> json) =>
      WallpaperCategory(
        id: readInt(json['id']) ?? 0,
        name: readString(json['name']) ?? '',
        slug: readString(json['slug']) ?? '',
        coverImageUrl: readNonEmptyString(json['cover_image_url']),
        wallpaperCount: readInt(json['wallpaper_count']) ?? 0,
        isPremium: readBool(json['is_premium']),
        raw: Map.unmodifiable(json),
      );

  /// Numeric category ID (use it as `categoryId`).
  final int id;

  /// Display name, e.g. `AMOLED Dark`.
  final String name;

  /// URL slug, e.g. `amoled-dark`.
  final String slug;

  /// Cover image URL.
  final String? coverImageUrl;

  /// Number of wallpapers in this category that your plan can receive.
  final int wallpaperCount;

  /// True for premium categories (Pro and Ultra plans).
  final bool isPremium;

  /// The JSON object as received, including fields this version of the
  /// package does not model yet.
  final Map<String, Object?> raw;

  /// The category as API-shaped JSON (unknown fields from [raw] included).
  Map<String, Object?> toJson() => {
        ...raw,
        'id': id,
        'name': name,
        'slug': slug,
        'cover_image_url': coverImageUrl,
        'wallpaper_count': wallpaperCount,
        'is_premium': isPremium,
      };

  @override
  String toString() => 'WallpaperCategory(id: $id, name: $name, '
      'wallpaperCount: $wallpaperCount, isPremium: $isPremium)';
}

/// The short category object embedded in a [Wallpaper].
class WallpaperCategoryRef {
  /// Creates a wallpaper category reference.
  const WallpaperCategoryRef({
    required this.id,
    required this.name,
    required this.slug,
    this.isPremium = false,
  });

  /// Reads the embedded category object. Unknown fields are ignored.
  factory WallpaperCategoryRef.fromJson(Map<String, Object?> json) =>
      WallpaperCategoryRef(
        id: readInt(json['id']) ?? 0,
        name: readString(json['name']) ?? '',
        slug: readString(json['slug']) ?? '',
        isPremium: readBool(json['is_premium']),
      );

  /// Numeric category ID.
  final int id;

  /// Display name.
  final String name;

  /// URL slug.
  final String slug;

  /// True for premium categories.
  final bool isPremium;

  /// The category as API-shaped JSON.
  Map<String, Object?> toJson() =>
      {'id': id, 'name': name, 'slug': slug, 'is_premium': isPremium};

  @override
  String toString() => 'WallpaperCategoryRef(id: $id, name: $name)';
}

/// One wallpaper from the API.
class Wallpaper {
  /// Creates a wallpaper.
  const Wallpaper({
    required this.id,
    this.categoryId,
    this.imageUrl,
    this.thumbnailUrl,
    this.isPremium = false,
    this.type = WallpaperType.image,
    this.videoUrl,
    this.videoThumbnailUrl,
    this.durationSeconds,
    this.tags,
    this.resolution,
    this.width,
    this.height,
    this.aspectRatio,
    this.fileSizeKb,
    this.category,
    this.categories = const [],
    this.raw = const {},
  });

  /// Reads a wallpaper object from the API. Unknown fields are kept in [raw]
  /// and missing or mistyped fields fall back to null or defaults.
  factory Wallpaper.fromJson(Map<String, Object?> json) {
    final category = readMap(json['category']);
    return Wallpaper(
      id: readInt(json['id']) ?? 0,
      categoryId: readInt(json['category_id']),
      imageUrl: readNonEmptyString(json['image_url']),
      thumbnailUrl: readNonEmptyString(json['thumbnail_url']),
      isPremium: readBool(json['is_premium']),
      type: WallpaperType.fromValue(json['type']),
      videoUrl: readNonEmptyString(json['video_url']),
      videoThumbnailUrl: readNonEmptyString(json['video_thumbnail_url']),
      durationSeconds: readInt(json['duration_seconds']),
      tags: readNonEmptyString(json['tags']),
      resolution: readNonEmptyString(json['resolution']),
      width: readInt(json['width']),
      height: readInt(json['height']),
      aspectRatio: readNonEmptyString(json['aspect_ratio']),
      fileSizeKb: readInt(json['file_size']),
      category:
          category == null ? null : WallpaperCategoryRef.fromJson(category),
      categories: List.unmodifiable(
        readObjects(json['categories']).map(WallpaperCategoryRef.fromJson),
      ),
      raw: Map.unmodifiable(json),
    );
  }

  /// Numeric wallpaper ID.
  final int id;

  /// ID of the primary category.
  final int? categoryId;

  /// Full-size image URL (for live wallpapers, a still preview image).
  final String? imageUrl;

  /// Small preview image URL for grids and lists.
  final String? thumbnailUrl;

  /// True for premium wallpapers (Pro and Ultra plans).
  final bool isPremium;

  /// [WallpaperType.image] or [WallpaperType.live].
  final WallpaperType type;

  /// MP4 URL of a live wallpaper; null for images.
  final String? videoUrl;

  /// Preview image of a live wallpaper; null for images.
  final String? videoThumbnailUrl;

  /// Length of a live wallpaper in seconds, when known.
  final int? durationSeconds;

  /// Comma-separated tags as sent by the API. See [tagList].
  final String? tags;

  /// Resolution such as `1440x2560`.
  final String? resolution;

  /// Width in pixels, when known.
  final int? width;

  /// Height in pixels, when known.
  final int? height;

  /// Aspect ratio such as `9:16`.
  final String? aspectRatio;

  /// File size in kilobytes (the API's `file_size` field).
  final int? fileSizeKb;

  /// The primary category.
  final WallpaperCategoryRef? category;

  /// Every category the wallpaper belongs to.
  final List<WallpaperCategoryRef> categories;

  /// The JSON object as received, including fields this version of the
  /// package does not model yet.
  final Map<String, Object?> raw;

  /// True for live (video) wallpapers.
  bool get isLive => type == WallpaperType.live;

  /// [tags] split on commas, trimmed, without empty entries.
  List<String> get tagList => tags == null
      ? const []
      : tags!
          .split(',')
          .map((tag) => tag.trim())
          .where((tag) => tag.isNotEmpty)
          .toList(growable: false);

  /// The small image to show in a grid: [thumbnailUrl], then
  /// [videoThumbnailUrl], then [imageUrl].
  String? get previewUrl => thumbnailUrl ?? videoThumbnailUrl ?? imageUrl;

  /// Width divided by height (e.g. 0.5625 for 9:16), when both are known.
  double? get aspectRatioValue {
    final w = width, h = height;
    return w != null && h != null && w > 0 && h > 0 ? w / h : null;
  }

  /// The wallpaper as API-shaped JSON (unknown fields from [raw] included).
  Map<String, Object?> toJson() => {
        ...raw,
        'id': id,
        'category_id': categoryId,
        'image_url': imageUrl,
        'thumbnail_url': thumbnailUrl,
        'is_premium': isPremium,
        'type': type.value,
        'video_url': videoUrl,
        'video_thumbnail_url': videoThumbnailUrl,
        'duration_seconds': durationSeconds,
        'tags': tags,
        'resolution': resolution,
        'width': width,
        'height': height,
        'aspect_ratio': aspectRatio,
        'file_size': fileSizeKb,
        'category': category?.toJson(),
        'categories': [for (final c in categories) c.toJson()],
      };

  @override
  String toString() =>
      'Wallpaper(id: $id, type: ${type.value}, resolution: $resolution)';
}

/// One page of wallpapers, from `GET /wallpapers`,
/// `GET /categories/{id}/wallpapers` or the keyless demo.
class WallpaperPage {
  /// Creates a page of wallpapers.
  const WallpaperPage({
    required this.items,
    this.currentPage = 1,
    this.lastPage = 1,
    this.perPage = 0,
    this.total = 0,
    this.plan,
    this.remainingRequestsToday,
    this.isDemo = false,
    this.rateLimit,
  });

  /// Reads a paginated response body. [rateLimit] is attached as is.
  factory WallpaperPage.fromJson(
    Map<String, Object?> json, {
    RateLimitInfo? rateLimit,
  }) {
    final items = List<Wallpaper>.unmodifiable(
      readObjects(json['data']).map(Wallpaper.fromJson),
    );
    final currentPage = readInt(json['current_page']) ?? 1;
    return WallpaperPage(
      items: items,
      currentPage: currentPage,
      lastPage: readInt(json['last_page']) ?? currentPage,
      perPage: readInt(json['per_page']) ?? items.length,
      total: readInt(json['total']) ?? items.length,
      plan: readNonEmptyString(json['plan']),
      remainingRequestsToday: readInt(json['remaining_requests_today']),
      isDemo: readBool(json['demo']),
      rateLimit: rateLimit,
    );
  }

  /// The wallpapers on this page.
  final List<Wallpaper> items;

  /// This page's number (1-based).
  final int currentPage;

  /// Number of the last page. Always 1 for `WallpaperSort.random` and for
  /// the keyless demo.
  final int lastPage;

  /// Page size used by the API.
  final int perPage;

  /// Total number of matching wallpapers.
  final int total;

  /// Plan of the API key: `free`, `premium` (Pro) or `ultra`.
  final String? plan;

  /// Requests left today on your API key (null on the keyless demo).
  final int? remainingRequestsToday;

  /// True when the page came from the keyless demo endpoint.
  final bool isDemo;

  /// Rate-limit headers of the response that carried this page.
  final RateLimitInfo? rateLimit;

  /// True when another page can be requested.
  bool get hasMore => currentPage < lastPage;

  /// The next page number, or null on the last page.
  int? get nextPage => hasMore ? currentPage + 1 : null;

  /// True when the page has no wallpapers.
  bool get isEmpty => items.isEmpty;

  @override
  String toString() => 'WallpaperPage(page $currentPage/$lastPage, '
      '${items.length} of $total wallpapers${isDemo ? ', demo' : ''})';
}
