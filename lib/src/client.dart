import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'enums.dart';
import 'exceptions.dart';
import 'json.dart';
import 'models.dart';
import 'rate_limit.dart';
import 'version.dart';

/// Browsers refuse a script-set User-Agent, so it is only sent where dart:io
/// exists (Flutter mobile/desktop, CLI, server).
const bool _canSetUserAgent = bool.fromEnvironment('dart.library.io');

const String _userAgent =
    'nexwall-dart/$packageVersion (+https://pub.dev/packages/nexwall)';

enum _Mode { apiKey, demo, proxy }

/// Client for the NexWall Wallpaper API
/// (`https://nexwall.kodnextech.com/api/developer/v1`).
///
/// ```dart
/// final client = NexWallClient(apiKey: 'YOUR_API_KEY');
/// final page = await client.wallpapers(perPage: 20, sort: WallpaperSort.popular);
/// for (final wallpaper in page.items) {
///   print(wallpaper.imageUrl);
/// }
/// client.close();
/// ```
///
/// Three ways to create one:
///
/// * [NexWallClient.new] with your API key (free at
///   https://nexwall.kodnextech.com/developers/register).
/// * [NexWallClient.demo] without a key: the keyless demo endpoint, up to 10
///   free wallpapers per request, 10 requests/minute and 30/day per IP.
/// * [NexWallClient.proxy] for your own backend that adds the key, so the
///   key never ships inside a public app.
///
/// Failed requests throw a [NexWallException] subclass. The API key is sent
/// only in the `Authorization` header and is never part of `toString()`,
/// exception messages or URLs.
class NexWallClient {
  /// A client that authenticates with your NexWall API key
  /// (`Authorization: Bearer <apiKey>`).
  ///
  /// [baseUrl] defaults to [defaultBaseUrl]. Pass [httpClient] to reuse or
  /// mock an `http.Client`; a client passed in is not closed by [close].
  /// [timeout] applies to each request.
  ///
  /// Throws an [ArgumentError] when [apiKey] is empty or contains whitespace
  /// or non-ASCII characters (the key itself is never included in the error),
  /// or when [baseUrl] is plain `http://` on a host other than localhost, so
  /// the key is never sent unencrypted.
  NexWallClient({
    required String apiKey,
    String baseUrl = defaultBaseUrl,
    http.Client? httpClient,
    Duration timeout = defaultTimeout,
  }) : this._(
          mode: _Mode.apiKey,
          apiKey: _checkApiKey(apiKey),
          baseUrl: baseUrl,
          httpClient: httpClient,
          timeout: timeout,
        );

  /// A keyless client for the demo endpoint `GET /demo/wallpapers`.
  ///
  /// The demo serves Free-plan wallpapers only, at most 10 per request, with
  /// no pagination, and is limited to 10 requests/minute and 30/day per IP.
  /// [wallpapers], [categoryWallpapers] and [random] work (with `perPage`
  /// 1 to 10, `sort` newest, popular or random, and no `page` beyond 1);
  /// [categories] and [wallpaper] need an API key and throw an
  /// [UnsupportedError].
  NexWallClient.demo({
    String baseUrl = defaultBaseUrl,
    http.Client? httpClient,
    Duration timeout = defaultTimeout,
  }) : this._(
          mode: _Mode.demo,
          baseUrl: baseUrl,
          httpClient: httpClient,
          timeout: timeout,
        );

  /// A client for your own backend proxy, which forwards the same paths
  /// (`/categories`, `/wallpapers`, ...) to [defaultBaseUrl] and adds your
  /// API key on the server. No `Authorization` header is sent unless you put
  /// one in [headers] (for example your own app's session token).
  ///
  /// Credentials in [headers] (names containing auth, token, key, secret,
  /// session or cookie) and in [baseUrl] (user info, and query parameters
  /// with such names) are left out of `toString()` and of error messages.
  /// Throws an [ArgumentError] for a header name that is not a valid HTTP
  /// token or a value with control characters such as CR or LF (the value is
  /// never included in the error).
  NexWallClient.proxy({
    required String baseUrl,
    Map<String, String> headers = const {},
    http.Client? httpClient,
    Duration timeout = defaultTimeout,
  }) : this._(
          mode: _Mode.proxy,
          baseUrl: baseUrl,
          headers: _checkHeaders(headers),
          httpClient: httpClient,
          timeout: timeout,
        );

  NexWallClient._({
    required _Mode mode,
    String? apiKey,
    required String baseUrl,
    Map<String, String> headers = const {},
    http.Client? httpClient,
    required this.timeout,
  })  : _mode = mode,
        _apiKey = apiKey,
        _baseUri = _parseBaseUrl(baseUrl),
        _headers = Map.unmodifiable(headers),
        _http = httpClient ?? http.Client(),
        _ownsHttpClient = httpClient == null {
    if (timeout <= Duration.zero) {
      throw ArgumentError.value(timeout, 'timeout', 'must be positive');
    }
    if (_apiKey != null &&
        _baseUri.scheme != 'https' &&
        !_isLoopback(_baseUri.host)) {
      throw ArgumentError.value(
          _safeUrl(_baseUri),
          'baseUrl',
          'must use https when an API key is set (plain http only for '
              'localhost), so the key is never sent unencrypted');
    }
  }

  /// The production API base URL.
  static const String defaultBaseUrl =
      'https://nexwall.kodnextech.com/api/developer/v1';

  /// Where to create a free API key.
  static const String registerUrl =
      'https://nexwall.kodnextech.com/developers/register';

  /// Default per-request timeout.
  static const Duration defaultTimeout = Duration(seconds: 30);

  /// Largest `perPage` the API accepts.
  static const int maxPerPage = 100;

  /// Largest `perPage` the keyless demo accepts.
  static const int maxDemoPerPage = 10;

  /// Highest `page` number the API accepts.
  static const int maxPage = 1000;

  final _Mode _mode;
  final String? _apiKey;
  final Uri _baseUri;
  final Map<String, String> _headers;
  final http.Client _http;
  final bool _ownsHttpClient;
  RateLimitInfo? _rateLimit;

  /// Values replaced with `***` in error messages and bodies, longest first:
  /// the API key, and credentials of a proxy (user info, auth headers, query
  /// tokens). A server or proxy could echo any of them back, for example on a
  /// debug error page that prints the request headers.
  late final List<String> _secrets = _findSecrets();

  /// Per-request timeout.
  final Duration timeout;

  /// Base URL every path is appended to.
  Uri get baseUrl => _baseUri;

  /// True for clients made with [NexWallClient.demo].
  bool get isDemo => _mode == _Mode.demo;

  /// Rate-limit headers of the most recent response (successful or not), or
  /// null before the first response. With requests running in parallel this
  /// is whichever finished last.
  RateLimitInfo? get rateLimit => _rateLimit;

  /// `GET /categories`: the active categories your plan can access.
  ///
  /// Free keys get non-premium categories; Pro and Ultra keys get premium
  /// categories too.
  Future<List<WallpaperCategory>> categories() async {
    _requireKey('categories()');
    final (json, _) = await _get('/categories');
    final data = json['data'];
    if (data is! List) {
      throw NexWallInvalidResponseException(
        'Expected a "data" list in the categories response.',
        statusCode: 200,
        body: _redactBody(json),
      );
    }
    return List.unmodifiable(readObjects(data).map(WallpaperCategory.fromJson));
  }

  /// `GET /wallpapers`: one page of wallpapers your plan can access.
  ///
  /// * [page]: 1 to 1000 (default 1).
  /// * [perPage]: 1 to 100 (API default 50).
  /// * [categoryId]: only this category (premium categories need Pro or
  ///   Ultra, otherwise a [NexWallForbiddenException]).
  /// * [type]: only images or only live wallpapers (live needs Ultra).
  /// * [search]: 2 to 100 characters, matched against tags.
  /// * [sort]: see [WallpaperSort] (default newest).
  /// * [resolution]: e.g. `4k` or `2160x3840`.
  /// * [updatedSince]: catalog sync; only wallpapers updated at or after
  ///   this time. The API rounds it down to the hour, so de-duplicate by id.
  ///
  /// On a [NexWallClient.demo] client this calls the keyless demo instead
  /// (see its documentation for the limits).
  Future<WallpaperPage> wallpapers({
    int? page,
    int? perPage,
    int? categoryId,
    WallpaperType? type,
    String? search,
    WallpaperSort? sort,
    String? resolution,
    DateTime? updatedSince,
  }) async {
    if (isDemo) {
      return _demo(
        page: page,
        perPage: perPage,
        categoryId: categoryId,
        type: type,
        search: search,
        sort: sort,
        resolution: resolution,
        updatedSince: updatedSince,
      );
    }
    final query = _listQuery(
      page: page,
      perPage: perPage,
      type: type,
      search: search,
      sort: sort,
      resolution: resolution,
      updatedSince: updatedSince,
    );
    if (categoryId != null) {
      query['category_id'] = '${_checkId(categoryId, 'categoryId')}';
    }
    final (json, rateLimit) = await _get('/wallpapers', query);
    return WallpaperPage.fromJson(json, rateLimit: rateLimit);
  }

  /// `GET /categories/{categoryId}/wallpapers`: one page of wallpapers in a
  /// category. Takes the same filters as [wallpapers].
  Future<WallpaperPage> categoryWallpapers(
    int categoryId, {
    int? page,
    int? perPage,
    WallpaperType? type,
    String? search,
    WallpaperSort? sort,
    String? resolution,
    DateTime? updatedSince,
  }) async {
    _checkId(categoryId, 'categoryId');
    if (isDemo) {
      return _demo(
        page: page,
        perPage: perPage,
        categoryId: categoryId,
        type: type,
        search: search,
        sort: sort,
        resolution: resolution,
        updatedSince: updatedSince,
      );
    }
    final query = _listQuery(
      page: page,
      perPage: perPage,
      type: type,
      search: search,
      sort: sort,
      resolution: resolution,
      updatedSince: updatedSince,
    );
    final (json, rateLimit) =
        await _get('/categories/$categoryId/wallpapers', query);
    return WallpaperPage.fromJson(json, rateLimit: rateLimit);
  }

  /// `GET /wallpapers/{id}`: one wallpaper.
  ///
  /// Throws a [NexWallNotFoundException] when it does not exist or is not
  /// available on your plan.
  Future<Wallpaper> wallpaper(int id) async {
    _requireKey('wallpaper()');
    _checkId(id, 'id');
    final (json, _) = await _get('/wallpapers/$id');
    final data = readMap(json['data']);
    if (data == null) {
      throw NexWallInvalidResponseException(
        'Expected a "data" object in the wallpaper response.',
        statusCode: 200,
        body: _redactBody(json),
      );
    }
    return Wallpaper.fromJson(data);
  }

  /// One random wallpaper matching the filters, or null when nothing
  /// matches. Costs one request (`sort=random&per_page=1`).
  Future<Wallpaper?> random({
    int? categoryId,
    WallpaperType? type,
    String? search,
    String? resolution,
  }) async {
    final page = await wallpapers(
      perPage: 1,
      categoryId: categoryId,
      type: type,
      search: search,
      sort: WallpaperSort.random,
      resolution: resolution,
    );
    return page.items.isEmpty ? null : page.items.first;
  }

  /// Closes the underlying `http.Client` if this client created it. A client
  /// passed as `httpClient` is left open for you to close.
  void close() {
    if (_ownsHttpClient) _http.close();
  }

  @override
  String toString() =>
      'NexWallClient(baseUrl: ${_safeUrl(_baseUri)}, mode: ${_mode.name})';

  // ---------------------------------------------------------------------------

  Future<WallpaperPage> _demo({
    int? page,
    int? perPage,
    int? categoryId,
    WallpaperType? type,
    String? search,
    WallpaperSort? sort,
    String? resolution,
    DateTime? updatedSince,
  }) async {
    if (page != null && page != 1) {
      throw ArgumentError.value(page, 'page',
          'The keyless demo has no pagination. Use an API key for more pages');
    }
    if (type == WallpaperType.live) {
      throw ArgumentError.value(type, 'type',
          'Live wallpapers need an Ultra API key, not the keyless demo');
    }
    if (sort == WallpaperSort.oldest) {
      throw ArgumentError.value(
          sort, 'sort', 'The keyless demo supports newest, popular and random');
    }
    if (resolution != null) {
      throw ArgumentError.value(resolution, 'resolution',
          'The keyless demo has no resolution filter. Use an API key');
    }
    if (updatedSince != null) {
      throw ArgumentError.value(updatedSince, 'updatedSince',
          'The keyless demo has no updatedSince filter. Use an API key');
    }
    final query = <String, String>{};
    if (perPage != null) {
      query['per_page'] =
          '${RangeError.checkValueInInterval(perPage, 1, maxDemoPerPage, 'perPage')}';
    }
    if (categoryId != null) {
      query['category_id'] = '${_checkId(categoryId, 'categoryId')}';
    }
    final term = _checkSearch(search);
    if (term != null) query['search'] = term;
    if (sort != null) query['sort'] = sort.value;

    final (json, rateLimit) = await _get('/demo/wallpapers', query);
    return WallpaperPage.fromJson(json, rateLimit: rateLimit);
  }

  Map<String, String> _listQuery({
    int? page,
    int? perPage,
    WallpaperType? type,
    String? search,
    WallpaperSort? sort,
    String? resolution,
    DateTime? updatedSince,
  }) {
    final query = <String, String>{};
    if (page != null) {
      query['page'] =
          '${RangeError.checkValueInInterval(page, 1, maxPage, 'page')}';
    }
    if (perPage != null) {
      query['per_page'] =
          '${RangeError.checkValueInInterval(perPage, 1, maxPerPage, 'perPage')}';
    }
    if (type != null) query['type'] = type.value;
    final term = _checkSearch(search);
    if (term != null) query['search'] = term;
    if (sort != null) query['sort'] = sort.value;
    if (resolution != null) {
      final value = resolution.trim();
      if (value.isEmpty ||
          value.length > 20 ||
          !RegExp(r'^[A-Za-z0-9]+$').hasMatch(value)) {
        throw ArgumentError.value(resolution, 'resolution',
            'Use letters and digits only, up to 20 characters (e.g. 4k or 2160x3840)');
      }
      query['resolution'] = value;
    }
    if (updatedSince != null) {
      query['updated_since'] = _formatUtc(updatedSince);
    }
    return query;
  }

  void _requireKey(String method) {
    if (isDemo) {
      throw UnsupportedError(
        '$method needs an API key: the keyless demo only lists wallpapers. '
        'Get a free key at $registerUrl',
      );
    }
  }

  Future<(Map<String, Object?>, RateLimitInfo)> _get(
    String path, [
    Map<String, String> query = const {},
  ]) async {
    final uri = _buildUri(path, query);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (_canSetUserAgent) 'User-Agent': _userAgent,
      ..._headers,
      if (_apiKey != null) 'Authorization': 'Bearer $_apiKey',
    };

    final http.Response response;
    try {
      response = await _http.get(uri, headers: headers).timeout(timeout);
    } on TimeoutException catch (error) {
      throw NexWallTimeoutException(
        'No response from the NexWall API within ${timeout.inMilliseconds} ms.',
        timeout: timeout,
        cause: error,
      );
    } on Exception catch (error) {
      // ClientException.toString() appends the full URL (user info, query and
      // search text included), so only its message is used.
      final reason = error is http.ClientException ? error.message : '$error';
      throw NexWallNetworkException(
        'Could not reach the NexWall API at ${_safeUrl(uri)}: '
        '${_redactText(reason)}',
        cause: error,
      );
    }

    final rateLimit = RateLimitInfo.fromHeaders(response.headers);
    _rateLimit = rateLimit;
    final body = _decodeBody(response.bodyBytes);
    final status = response.statusCode;

    if (status >= 200 && status < 300) {
      final json = readMap(body);
      if (json == null) {
        throw NexWallInvalidResponseException(
          'Expected a JSON object from the NexWall API (HTTP $status).',
          statusCode: status,
          body: _redactBody(body),
          rateLimit: rateLimit,
        );
      }
      return (json, rateLimit);
    }
    final reason = response.reasonPhrase;
    throw _errorFor(status, reason == null ? null : _redactText(reason),
        _redactBody(body), rateLimit);
  }

  Uri _buildUri(String path, Map<String, String> query) {
    final merged = {..._baseUri.queryParameters, ...query};
    return Uri(
      scheme: _baseUri.scheme,
      userInfo: _baseUri.userInfo.isEmpty ? null : _baseUri.userInfo,
      host: _baseUri.host,
      port: _baseUri.hasPort ? _baseUri.port : null,
      path: '${_baseUri.path}$path',
      queryParameters: merged.isEmpty ? null : merged,
    );
  }

  static String _checkApiKey(String apiKey) {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw ArgumentError(
        'apiKey must not be empty. Get a free key at $registerUrl, '
            'or use NexWallClient.demo() to try the API without one.',
        'apiKey',
      );
    }
    // Visible ASCII only: anything else would break or inject HTTP headers.
    if (key.codeUnits.any((unit) => unit < 0x21 || unit > 0x7e)) {
      throw ArgumentError(
        'apiKey contains whitespace or non-ASCII characters.',
        'apiKey',
      );
    }
    return key;
  }

  static final RegExp _headerName = RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$");

  static final RegExp _sensitiveName = RegExp(
      'auth|token|key|secret|session|cookie|passw',
      caseSensitive: false);

  /// Proxy headers must be valid: a CR or LF in a value could inject headers,
  /// and dart:io would put the whole value in its exception message.
  static Map<String, String> _checkHeaders(Map<String, String> headers) {
    for (final MapEntry(:key, :value) in headers.entries) {
      if (!_headerName.hasMatch(key)) {
        throw ArgumentError(
            'A header name is not a valid HTTP header name '
                '(letters, digits and !#\$%&\'*+-.^_`|~ only).',
            'headers');
      }
      if (value.codeUnits.any((u) => (u < 0x20 && u != 0x09) || u > 0x7e)) {
        throw ArgumentError(
            'The value of header "$key" contains control characters (such as '
                'CR or LF) or non-ASCII characters.',
            'headers');
      }
    }
    return headers;
  }

  static bool _isLoopback(String host) =>
      host == 'localhost' ||
      host.endsWith('.localhost') ||
      host == '::1' ||
      RegExp(r'^127\.\d{1,3}\.\d{1,3}\.\d{1,3}$').hasMatch(host);

  /// [uri] without user info and query: safe to show in logs.
  static String _safeUrl(Uri uri) => Uri(
        scheme: uri.scheme,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
        path: uri.path,
      ).toString();

  List<String> _findSecrets() {
    final secrets = <String>{};
    void add(String? value) {
      final text = value?.trim();
      if (text != null && text.length >= 6) secrets.add(text);
    }

    final key = _apiKey;
    if (key != null) {
      add(key);
      add(key.substring(key.lastIndexOf('|') + 1)); // the secret of "42|secret"
    }
    final userInfo = _baseUri.userInfo;
    if (userInfo.isNotEmpty) {
      add(userInfo);
      add(userInfo.substring(userInfo.indexOf(':') + 1));
      try {
        final decoded = Uri.decodeComponent(userInfo);
        add(decoded);
        add(decoded.substring(decoded.indexOf(':') + 1));
      } on ArgumentError {
        // not valid percent-encoding: the raw form above is enough
      }
    }
    _baseUri.queryParameters.forEach((name, value) {
      if (_sensitiveName.hasMatch(name)) add(value);
    });
    _headers.forEach((name, value) {
      if (_sensitiveName.hasMatch(name)) {
        add(value);
        add(value.trim().split(' ').last); // the token of "Bearer token"
      }
    });
    return List.unmodifiable(
        secrets.toList()..sort((a, b) => b.length.compareTo(a.length)));
  }

  String _redactText(String text) {
    var result = text;
    for (final secret in _secrets) {
      if (result.contains(secret)) result = result.replaceAll(secret, '***');
    }
    return result;
  }

  /// [value] (decoded JSON or text) with every secret replaced.
  Object? _redactBody(Object? value) {
    if (_secrets.isEmpty) return value;
    if (value is String) return _redactText(value);
    if (value is Map) {
      return <String, Object?>{
        for (final entry in value.entries)
          _redactText(entry.key.toString()): _redactBody(entry.value),
      };
    }
    if (value is List) return [for (final item in value) _redactBody(item)];
    return value;
  }

  static Uri _parseBaseUrl(String baseUrl) {
    final uri = Uri.tryParse(baseUrl.trim());
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      throw ArgumentError.value(
          baseUrl, 'baseUrl', 'must be an absolute http(s) URL');
    }
    try {
      // Decoded on every request: a broken query must fail here, once.
      Uri.splitQueryString(uri.query);
    } on FormatException {
      throw ArgumentError(
          'baseUrl has a query that is not valid percent-encoded UTF-8.',
          'baseUrl');
    }
    var path = uri.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return uri.replace(path: path);
  }

  static int _checkId(int id, String name) {
    if (id < 1) throw ArgumentError.value(id, name, 'must be 1 or more');
    return id;
  }

  static String? _checkSearch(String? search) {
    if (search == null) return null;
    final term = search.trim();
    if (term.isEmpty) return null;
    if (term.length < 2 || term.length > 100) {
      throw ArgumentError.value(
          search, 'search', 'must be 2 to 100 characters long');
    }
    return term;
  }

  /// ISO 8601 in UTC without fractional seconds, e.g. `2026-01-01T10:05:00Z`.
  static String _formatUtc(DateTime time) {
    final utc = time.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${utc.year.toString().padLeft(4, '0')}-${two(utc.month)}-'
        '${two(utc.day)}T${two(utc.hour)}:${two(utc.minute)}:'
        '${two(utc.second)}Z';
  }

  static Object? _decodeBody(List<int> bytes) {
    if (bytes.isEmpty) return null;
    // Always UTF-8: package:http falls back to Latin-1 when the
    // Content-Type has no charset, which garbles prices such as "₹449".
    final text = utf8.decode(bytes, allowMalformed: true);
    if (text.trim().isEmpty) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return text;
    }
  }

  static NexWallException _errorFor(
    int status,
    String? reasonPhrase,
    Object? body,
    RateLimitInfo rateLimit,
  ) {
    final json = readMap(body);
    final reason =
        reasonPhrase == null || reasonPhrase.isEmpty ? '' : ' $reasonPhrase';
    final message =
        readNonEmptyString(json?['message']) ?? 'HTTP $status$reason';
    final errorCode = readNonEmptyString(json?['error']);

    switch (status) {
      case 401:
        return NexWallUnauthorizedException(message,
            errorCode: errorCode, body: body, rateLimit: rateLimit);
      case 403:
        return NexWallForbiddenException(
          message,
          errorCode: errorCode,
          body: body,
          rateLimit: rateLimit,
          requiredPlan: readNonEmptyString(json?['required_plan']),
          currentPlan: readNonEmptyString(json?['current_plan']),
          upgradeUrl: readNonEmptyString(json?['upgrade_url']),
          upgradePlan: readNonEmptyString(json?['upgrade_plan']),
          upgradePrice: readNonEmptyString(json?['upgrade_price']),
        );
      case 404:
        return NexWallNotFoundException(message,
            errorCode: errorCode, body: body, rateLimit: rateLimit);
      case 422:
        final errors = <String, List<String>>{};
        readMap(json?['errors'])?.forEach((field, messages) {
          errors[field] = List.unmodifiable(
            readList(messages).map(readString).whereType<String>(),
          );
        });
        return NexWallValidationException(message,
            errorCode: errorCode,
            body: body,
            rateLimit: rateLimit,
            errors: Map.unmodifiable(errors));
      case 429:
        final quota = readMap(json?['quota']);
        final quotaRetry = readInt(quota?['retry_after_seconds']);
        final resetsAt = readString(quota?['resets_at']);
        return NexWallRateLimitException(
          message,
          errorCode: errorCode,
          body: body,
          rateLimit: rateLimit,
          retryAfter: rateLimit.retryAfter ?? retryDuration(quotaRetry),
          resetsAt: (resetsAt == null ? null : DateTime.tryParse(resetsAt))
                  ?.toUtc() ??
              (errorCode == 'rate_limit_exceeded' ? rateLimit.resetAt : null),
          upgradeUrl: readNonEmptyString(json?['upgrade_url']),
          upgradePlan: readNonEmptyString(json?['upgrade_plan']),
          upgradePrice: readNonEmptyString(json?['upgrade_price']),
        );
    }
    if (status >= 500) {
      return NexWallServerException(message,
          statusCode: status,
          errorCode: errorCode,
          body: body,
          rateLimit: rateLimit);
    }
    return NexWallException(message,
        statusCode: status,
        errorCode: errorCode,
        body: body,
        rateLimit: rateLimit);
  }
}
