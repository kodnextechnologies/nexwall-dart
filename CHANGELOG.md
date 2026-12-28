## 0.1.2

Documentation only. The plan table states the current Free plan: 100 requests
a day for the first 7 days, then 25 a day, and a rotating collection of up to
2,000 images.

## 0.1.1

Security and robustness fixes from an attacker's-eye review. No API changes.

- Error messages and `body` no longer contain the API key, even if a server
  or proxy echoes it back (for example a debug error page that prints the
  request headers). It is replaced with `***`.
- `NexWallClient.proxy()`: credentials in the base URL (user info, query
  parameters such as `token`) and in auth-like headers are left out of
  `toString()` and error messages. Network error messages no longer include
  the full request URL (which also held the search text).
- `NexWallClient.proxy()` rejects header names that are not HTTP tokens and
  values with control characters (CR/LF) or non-ASCII characters, with an
  `ArgumentError` that does not repeat the value.
- `NexWallClient(apiKey: ...)` refuses a plain `http://` base URL except for
  localhost, so the key is never sent unencrypted.
- An out-of-range `X-RateLimit-Reset` header (for example milliseconds instead
  of seconds) threw a `RangeError` even on successful responses; it now
  becomes `null`. Negative or absurd `Retry-After` and `retry_after_seconds`
  values also become `null` instead of an overflowed or negative `Duration`.
- A base URL whose query is not valid percent-encoded UTF-8 now fails in the
  constructor with an `ArgumentError`, instead of a `FormatException` on
  every request.
- New tests: `test/security_test.dart` and `test/io_security_test.dart` (real
  sockets: cross-origin redirects do not carry the key, a stalled body ends in
  `NexWallTimeoutException`).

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
