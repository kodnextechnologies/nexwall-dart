import 'rate_limit.dart';

/// Base class of every error thrown by `NexWallClient` for a failed request.
///
/// Catch a subclass for a specific case, or this class for all of them. It is
/// also thrown as is for HTTP statuses without a dedicated subclass (such as
/// 400 or 405). Errors never contain your API key: they hold only the
/// response's status, headers-derived [rateLimit] and body.
class NexWallException implements Exception {
  /// Creates an exception for a failed request.
  NexWallException(
    this.message, {
    this.statusCode,
    this.errorCode,
    this.body,
    this.rateLimit,
  });

  /// Human-readable message (the API's `message` when it sent one).
  final String message;

  /// HTTP status code, or null when no response was received.
  final int? statusCode;

  /// The API's machine-readable `error` value, such as
  /// `rate_limit_exceeded`, when the body had one.
  final String? errorCode;

  /// The decoded JSON body (usually a `Map`), or the raw text when the body
  /// was not JSON. Null when there was no body.
  final Object? body;

  /// Rate-limit headers of the error response, if any.
  final RateLimitInfo? rateLimit;

  String get _typeName => 'NexWallException';

  @override
  String toString() =>
      '$_typeName${statusCode == null ? '' : ' ($statusCode)'}: $message';
}

/// `401 Unauthorized`: the API key is missing, invalid or revoked.
class NexWallUnauthorizedException extends NexWallException {
  /// Creates a 401 error.
  NexWallUnauthorizedException(
    super.message, {
    super.statusCode = 401,
    super.errorCode,
    super.body,
    super.rateLimit,
  });

  @override
  String get _typeName => 'NexWallUnauthorizedException';
}

/// `403 Forbidden`: the request needs a higher plan.
///
/// `type: WallpaperType.live` needs Ultra, and a premium `categoryId` needs
/// Pro or Ultra. The upgrade fields come straight from the API response, so
/// you can show them to the developer as is. A 403 that did not come from
/// the API (for example from a firewall in between) has [isPlanRequired]
/// false and null upgrade fields.
class NexWallForbiddenException extends NexWallException {
  /// Creates a 403 error.
  NexWallForbiddenException(
    super.message, {
    super.statusCode = 403,
    super.errorCode,
    super.body,
    super.rateLimit,
    this.requiredPlan,
    this.currentPlan,
    this.upgradeUrl,
    this.upgradePlan,
    this.upgradePrice,
  });

  /// Plan the request needs: `premium` (Pro) or `ultra`.
  final String? requiredPlan;

  /// Plan of the API key that made the request.
  final String? currentPlan;

  /// Link to upgrade to [upgradePlan] (sign in if needed, then that plan's
  /// card on the pricing page).
  final String? upgradeUrl;

  /// Plan to upgrade to: `premium` (sold as Pro) or `ultra`.
  final String? upgradePlan;

  /// Monthly price of [upgradePlan] in INR and USD, e.g. `₹949/mo · $11.49/mo`.
  final String? upgradePrice;

  /// True when the API said which plan the request needs.
  bool get isPlanRequired =>
      requiredPlan != null || upgradePlan != null || upgradeUrl != null;

  @override
  String get _typeName => 'NexWallForbiddenException';
}

/// `404 Not Found`: the wallpaper does not exist or is not available on
/// your plan.
class NexWallNotFoundException extends NexWallException {
  /// Creates a 404 error.
  NexWallNotFoundException(
    super.message, {
    super.statusCode = 404,
    super.errorCode,
    super.body,
    super.rateLimit,
  });

  @override
  String get _typeName => 'NexWallNotFoundException';
}

/// `422 Unprocessable Content`: a query parameter was rejected.
class NexWallValidationException extends NexWallException {
  /// Creates a 422 error.
  NexWallValidationException(
    super.message, {
    super.statusCode = 422,
    super.errorCode,
    super.body,
    super.rateLimit,
    this.errors = const {},
  });

  /// Messages per parameter, e.g. `{'per_page': ['The per page field must
  /// not be greater than 100.']}`.
  final Map<String, List<String>> errors;

  @override
  String get _typeName => 'NexWallValidationException';
}

/// `429 Too Many Requests`: the per-minute limit or the daily quota is used
/// up. Wait [retryAfter] before trying again.
///
/// On Free and Pro keys the API also suggests the next plan up through
/// [upgradeUrl], [upgradePlan] and [upgradePrice]. They are null on Ultra
/// and on the keyless demo.
class NexWallRateLimitException extends NexWallException {
  /// Creates a 429 error.
  NexWallRateLimitException(
    super.message, {
    super.statusCode = 429,
    super.errorCode,
    super.body,
    super.rateLimit,
    this.retryAfter,
    this.resetsAt,
    this.upgradeUrl,
    this.upgradePlan,
    this.upgradePrice,
  });

  /// How long to wait before retrying (`Retry-After`).
  final Duration? retryAfter;

  /// When the daily quota resets (UTC), for daily-quota errors.
  final DateTime? resetsAt;

  /// Link to upgrade to [upgradePlan].
  final String? upgradeUrl;

  /// The next plan up: `premium` (sold as Pro) or `ultra`.
  final String? upgradePlan;

  /// Monthly price of [upgradePlan] in INR and USD.
  final String? upgradePrice;

  /// True when the daily quota is used up (`rate_limit_exceeded`). The
  /// keyless demo also uses this code for its per-day IP cap.
  bool get isDailyLimit => errorCode == 'rate_limit_exceeded';

  /// True when the per-minute limit was hit (`per_minute_limit_exceeded`).
  bool get isPerMinuteLimit => errorCode == 'per_minute_limit_exceeded';

  @override
  String get _typeName => 'NexWallRateLimitException';
}

/// `5xx`: the API had a problem. Retrying later usually helps.
class NexWallServerException extends NexWallException {
  /// Creates a server error.
  NexWallServerException(
    super.message, {
    required int super.statusCode,
    super.errorCode,
    super.body,
    super.rateLimit,
  });

  @override
  String get _typeName => 'NexWallServerException';
}

/// No response was received: no connection, DNS or TLS failure, a blocked
/// request (for example by CORS in a browser) or a timeout.
class NexWallNetworkException extends NexWallException {
  /// Creates a network error.
  NexWallNetworkException(super.message, {this.cause});

  /// The underlying error, such as an `http.ClientException`.
  final Object? cause;

  @override
  String get _typeName => 'NexWallNetworkException';
}

/// The request took longer than the client's `timeout`.
class NexWallTimeoutException extends NexWallNetworkException {
  /// Creates a timeout error.
  NexWallTimeoutException(super.message, {required this.timeout, super.cause});

  /// The timeout that was exceeded.
  final Duration timeout;

  @override
  String get _typeName => 'NexWallTimeoutException';
}

/// The API answered with a success status but the body was not the
/// expected JSON (for example an HTML page from a proxy).
class NexWallInvalidResponseException extends NexWallException {
  /// Creates an invalid-response error.
  NexWallInvalidResponseException(
    super.message, {
    super.statusCode,
    super.body,
    super.rateLimit,
  });

  @override
  String get _typeName => 'NexWallInvalidResponseException';
}
