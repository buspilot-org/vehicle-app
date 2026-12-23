// The HTTP client of Supabase, with one rule of Crew's own: only the auth
// server itself ends a session (vehicle-app#186).
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Supabase's auth library signs the person out on every answer below 500 to
/// a token refresh, also on "too many requests" or a page of a proxy or a
/// Wi-Fi login in between. On the road that must not cost the driver their
/// session: such an answer is passed on as a 503, which the library tries
/// again later with the session kept. A clear no of the auth server (a
/// revoked or unknown session, a blocked or deleted account) goes through.
class SessionKeepingClient extends http.BaseClient {
  SessionKeepingClient({http.Client? inner, DateTime Function()? clock}) : _inner = inner ?? http.Client(), _clock = clock ?? DateTime.now;

  final http.Client _inner;
  final DateTime Function() _clock;

  /// After "too many requests" no refresh is sent for this long (the
  /// library would ask again within a second).
  static const pauseFor = Duration(minutes: 1);
  DateTime? _pausedAt;

  bool get _paused {
    final at = _pausedAt;
    if (at == null) return false;
    final since = _clock().difference(at);
    return !since.isNegative && since < pauseFor;
  }

  static bool _isRefresh(http.BaseRequest r) =>
      r.url.path.endsWith('/auth/v1/token') && r.url.queryParameters['grant_type'] == 'refresh_token';

  /// Whether [status] and [body] are the auth server's own no: a client
  /// error with its error code (`error_code`, or `code` as text;
  /// `error: invalid_grant` in older versions).
  static bool isRefusal(int status, String body) {
    if (!const {400, 401, 403, 404, 422}.contains(status)) return false;
    try {
      final j = jsonDecode(body);
      if (j is! Map) return false;
      final code = j['error_code'] ?? j['code'];
      return (code is String && code.isNotEmpty) || j['error'] == 'invalid_grant';
    } on FormatException {
      return false;
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!_isRefresh(request)) return _inner.send(request);
    if (_paused) return _later(request);
    final res = await _inner.send(request);
    if (res.statusCode >= 500 || (res.statusCode >= 200 && res.statusCode < 300)) return res;
    final bytes = await res.stream.toBytes();
    if (isRefusal(res.statusCode, utf8.decode(bytes, allowMalformed: true))) {
      return http.StreamedResponse(
        Stream.value(bytes),
        res.statusCode,
        contentLength: bytes.length,
        request: res.request,
        headers: res.headers,
        reasonPhrase: res.reasonPhrase,
      );
    }
    if (res.statusCode == 429) _pausedAt = _clock();
    return _later(request);
  }

  static http.StreamedResponse _later(http.BaseRequest request) =>
      http.StreamedResponse(Stream.value(utf8.encode('no answer from the auth server')), 503, request: request);

  @override
  void close() => _inner.close();
}
