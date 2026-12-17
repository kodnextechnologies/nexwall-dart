// Response bodies shaped like the real API (taken from the controllers in
// admin/app/Http/Controllers/DeveloperApi and a live demo response).

Map<String, Object?> imageWallpaperJson({int id = 12227}) => {
      'id': id,
      'category_id': 7,
      'image_url':
          'https://img.kodnextech.com/wallpapers/0-180-mobile-wallpaper-dd4a774c.jpg',
      'thumbnail_url':
          'https://img.kodnextech.com/thumbnails/0-180-mobile-wallpaper-dd4a774c-thumb.webp',
      'is_premium': false,
      'type': 'image',
      'video_url': null,
      'video_thumbnail_url': null,
      'duration_seconds': null,
      'tags': 'diwali celebration, indian traditional, , festive glow',
      'resolution': '1440x2578',
      'width': 1440,
      'height': 2578,
      'aspect_ratio': '720:1289',
      'file_size': 420,
      'license': 'example',
      'category': {
        'id': 7,
        'name': 'Art & Illustrations',
        'slug': 'art-illustrations',
        'is_premium': true,
      },
      'categories': [
        {
          'id': 7,
          'name': 'Art & Illustrations',
          'slug': 'art-illustrations',
          'is_premium': true,
        },
        {
          'id': 22,
          'name': 'Festivals & Culture',
          'slug': 'festivals-culture',
          'is_premium': false,
        },
      ],
    };

Map<String, Object?> liveWallpaperJson() => {
      'id': 9001,
      'category_id': 40,
      'image_url': 'https://img.kodnextech.com/live/poster.jpg',
      'thumbnail_url': null,
      'is_premium': true,
      'type': 'live',
      'video_url': 'https://img.kodnextech.com/live/loop.mp4',
      'video_thumbnail_url':
          'https://img.kodnextech.com/live/poster-thumb.webp',
      'duration_seconds': 12,
      'tags': 'neon, loop',
      'resolution': '1080x1920',
      'width': 1080,
      'height': 1920,
      'aspect_ratio': '9:16',
      'file_size': 5120,
      'category': null,
      'categories': <Object?>[],
    };

Map<String, Object?> pageJson({
  List<Map<String, Object?>>? data,
  int currentPage = 1,
  int lastPage = 15,
  int perPage = 50,
  int total = 714,
  String plan = 'free',
  int? remaining = 99,
}) =>
    {
      'data': data ?? [imageWallpaperJson()],
      'current_page': currentPage,
      'last_page': lastPage,
      'per_page': perPage,
      'total': total,
      'plan': plan,
      'remaining_requests_today': remaining,
    };

Map<String, Object?> demoJson() => {
      'demo': true,
      'note': 'Keyless demo: up to 10 free wallpapers per request.',
      'get_api_key': 'https://nexwall.kodnextech.com/developers/register',
      'documentation': 'https://nexwall.kodnextech.com/wallpaper-api/docs',
      'data': [imageWallpaperJson(), imageWallpaperJson(id: 12226)],
      'current_page': 1,
      'last_page': 1,
      'per_page': 2,
      'total': 7000,
      'plan': 'free',
    };

Map<String, Object?> categoriesJson() => {
      'data': [
        {
          'id': 1,
          'name': 'AMOLED Dark',
          'slug': 'amoled-dark',
          'cover_image_url':
              'https://nexwall.kodnextech.com/storage/categories/amoled.webp',
          'wallpaper_count': 24,
          'is_premium': false,
          'sort_hint': 'new field the package does not know',
        },
        {
          'id': '32',
          'name': 'Cars',
          'slug': 'cars',
          'cover_image_url': '',
          'wallpaper_count': '80',
          'is_premium': 1,
        },
      ],
      'plan': 'premium',
      'remaining_requests_today': 9876,
    };
