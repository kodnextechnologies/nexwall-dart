/// Sort order for wallpaper lists (`sort` query parameter).
enum WallpaperSort {
  /// Newest first. This is the API default.
  newest('newest'),

  /// Oldest first. Not available on the keyless demo.
  oldest('oldest'),

  /// Most downloaded first.
  popular('popular'),

  /// One random sample of up to `perPage` wallpapers, drawn from the newest
  /// 200 wallpapers that match the other filters. `page` is ignored,
  /// `lastPage` is always 1 and `total` is the full number of matches.
  random('random');

  const WallpaperSort(this.value);

  /// The value sent to the API.
  final String value;
}

/// Kind of wallpaper (`type` field and query parameter).
enum WallpaperType {
  /// A static image wallpaper.
  image('image'),

  /// A live (video) wallpaper with an MP4 `videoUrl`. Live wallpapers are
  /// served to Ultra plan keys only.
  live('live');

  const WallpaperType(this.value);

  /// The value sent to and received from the API.
  final String value;

  /// Reads the API's `type` value. Anything other than `live` is [image].
  static WallpaperType fromValue(Object? value) =>
      value == live.value ? live : image;
}
