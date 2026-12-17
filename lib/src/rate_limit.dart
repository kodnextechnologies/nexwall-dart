/// Rate-limit details read from the headers of an API response.
///
/// For requests made with an API key, [limit], [remaining] and [resetAt]
/// describe the **daily** quota of your plan (`X-RateLimit-*` headers) and
/// [plan] is the `X-Developer-Api-Plan` header (`free`, `premium` or `ultra`;
/// `premium` is sold as Pro). On the keyless demo they describe the demo's
/// per-IP throttle instead and [plan] is null.
///
/// Every field is null when the response did not carry that header.
class RateLimitInfo {
  /// Creates rate-limit details. Usually built by the client with
  /// [RateLimitInfo.fromHeaders].
  const RateLimitInfo({
    this.limit,
    this.remaining,
    this.resetAt,
    this.plan,
    this.retryAfter,
  });

  /// Reads `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset`
  /// (Unix seconds), `X-Developer-Api-Plan` and `Retry-After` (seconds).
  /// Header names are matched case-insensitively; unreadable values become
  /// null.
  factory RateLimitInfo.fromHeaders(Map<String, String> headers) {
    final lower = <String, String>{
      for (final entry in headers.entries)
        entry.key.toLowerCase(): entry.value.trim(),
    };
    int? intHeader(String name) {
      final value = lower[name];
      return value == null ? null : int.tryParse(value);
    }

    final reset = intHeader('x-ratelimit-reset');
    final retryAfter = intHeader('retry-after');
    final plan = lower['x-developer-api-plan'];

    return RateLimitInfo(
      limit: intHeader('x-ratelimit-limit'),
      remaining: intHeader('x-ratelimit-remaining'),
      resetAt: reset == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(reset * 1000, isUtc: true),
      plan: plan == null || plan.isEmpty ? null : plan,
      retryAfter: retryAfter == null || retryAfter < 0
          ? null
          : Duration(seconds: retryAfter),
    );
  }

  /// Request limit (daily quota for API-key requests).
  final int? limit;

  /// Requests left in the current window (today, for API-key requests).
  final int? remaining;

  /// When the daily quota resets (UTC). The quota day starts at 00:00 UTC.
  final DateTime? resetAt;

  /// Plan of the API key: `free`, `premium` (Pro) or `ultra`.
  final String? plan;

  /// How long to wait before retrying, from the `Retry-After` header. Sent
  /// with `429 Too Many Requests` responses.
  final Duration? retryAfter;

  /// True when none of the rate-limit headers were present.
  bool get isEmpty =>
      limit == null &&
      remaining == null &&
      resetAt == null &&
      plan == null &&
      retryAfter == null;

  @override
  String toString() => 'RateLimitInfo(limit: $limit, remaining: $remaining, '
      'resetAt: ${resetAt?.toIso8601String()}, plan: $plan, '
      'retryAfter: ${retryAfter?.inSeconds}s)';
}
