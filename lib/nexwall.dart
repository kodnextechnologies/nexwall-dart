/// Dart and Flutter client for the NexWall Wallpaper API: wallpaper
/// categories, search, sorting, paging and random wallpapers, with typed
/// models, rate-limit info and typed errors.
///
/// Start with [NexWallClient] (API key), [NexWallClient.demo] (no key) or
/// [NexWallClient.proxy] (your own backend).
library;

export 'src/client.dart' show NexWallClient;
export 'src/enums.dart' show WallpaperSort, WallpaperType;
export 'src/exceptions.dart';
export 'src/models.dart'
    show WallpaperCategory, Wallpaper, WallpaperCategoryRef, WallpaperPage;
export 'src/rate_limit.dart' show RateLimitInfo;
