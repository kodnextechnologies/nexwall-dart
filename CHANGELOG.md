## 0.1.0

- Initial release.
- `NexWallClient` with three modes: API key (`NexWallClient(apiKey: ...)`),
  keyless demo (`NexWallClient.demo()`) and your own backend proxy
  (`NexWallClient.proxy(baseUrl: ...)`).
- Methods for every Developer API v1 endpoint: `categories()`,
  `wallpapers()`, `categoryWallpapers()` and `wallpaper()`, plus `random()`.
- Filters: `page`, `perPage`, `categoryId`, `type`, `search`, `sort`,
  `resolution` and `updatedSince`.
- Typed models (`Wallpaper`, `WallpaperCategory`, `WallpaperCategoryRef`,
  `WallpaperPage`) that tolerate unknown fields and keep them in `raw`.
- `RateLimitInfo` from the `X-RateLimit-*`, `X-Developer-Api-Plan` and
  `Retry-After` headers.
- Typed errors: `NexWallUnauthorizedException`, `NexWallForbiddenException`
  and `NexWallRateLimitException` (with `upgradeUrl`, `upgradePlan` and
  `upgradePrice`), `NexWallNotFoundException`, `NexWallValidationException`,
  `NexWallServerException`, `NexWallNetworkException`,
  `NexWallTimeoutException` and `NexWallInvalidResponseException`.
