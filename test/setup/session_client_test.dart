import 'dart:convert';

import 'package:buspilot_vehicle/src/check/system_check_api.dart' show EngineTokens;
import 'package:buspilot_vehicle/src/setup/session_client.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// What ends a session, with Supabase's real auth client (vehicle-app#186).
void main() {
  String jwt(DateTime expires) {
    String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
    return '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'sub': 'u1', 'exp': expires.millisecondsSinceEpoch ~/ 1000})}.c2ln';
  }

  String session(String refreshToken, {required bool expired}) {
    final expires = DateTime.now().add(expired ? const Duration(hours: -1) : const Duration(hours: 1));
    return jsonEncode({
      'access_token': jwt(expires),
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': expires.millisecondsSinceEpoch ~/ 1000,
      'refresh_token': refreshToken,
      'user': {'id': 'u1', 'app_metadata': <String, Object?>{}, 'user_metadata': <String, Object?>{}, 'aud': 'authenticated', 'created_at': '2026-01-01T00:00:00Z'},
    });
  }

  http.Response json(String body, int status, http.BaseRequest r) =>
      http.Response(body, status, request: r, headers: {'content-type': 'application/json; charset=utf-8'});

  final refreshUrl = Uri.parse('https://db.example.org/auth/v1/token?grant_type=refresh_token');

  late List<String> calls;
  late http.Response Function(http.Request r) onRefresh;
  late http.Response Function(http.Request r) onData;

  Future<SupabaseClient> client({required bool expired}) async {
    calls = [];
    final c = SupabaseClient(
      'https://db.example.org',
      'key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: SessionKeepingClient(
        inner: MockClient((r) async {
          final refresh = r.url.path.endsWith('/token');
          calls.add(refresh ? 'refresh' : 'data');
          return refresh ? onRefresh(r) : onData(r);
        }),
      ),
    );
    addTearDown(c.dispose);
    await c.auth.setInitialSession(session('r1', expired: expired));
    return c;
  }

  Matcher error(ShiftApiError e) => throwsA(isA<ShiftApiException>().having((x) => x.error, 'error', e));

  for (final (name, status, body) in [
    ('too many requests', 429, '{"code":"over_request_rate_limit","message":"wait"}'),
    ('a page of something in between', 403, '<html>Please sign in to the Wi-Fi</html>'),
    ('an empty answer', 400, ''),
    ('a redirect', 302, 'moved'),
  ]) {
    test('$name is no verdict on the session: passed on as "later"', () async {
      final c = SessionKeepingClient(inner: MockClient((r) async => json(body, status, r)));
      expect((await c.post(refreshUrl)).statusCode, 503);
    });
  }

  // One case with the real library: it retries for some seconds.
  test('and the session is kept', () async {
    final c = await client(expired: true);
    onRefresh = (r) => json('<html>Please sign in to the Wi-Fi</html>', 403, r);
    await expectLater(c.auth.refreshSession(), throwsA(isA<AuthRetryableFetchException>()));
    expect(c.auth.currentUser?.id, 'u1');
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('the auth server\'s own no ends it, and the call says "signed out"', () async {
    final c = await client(expired: true);
    onRefresh = (r) => json('{"code":"refresh_token_not_found","message":"Invalid Refresh Token"}', 400, r);
    // The library repeats the read as nobody; its empty answer would read
    // like an ended shift.
    onData = (r) => json('[]', 200, r);
    await expectLater(SupabaseShiftApi(c).shift('s1'), error(ShiftApiError.signedOut));
    expect(c.auth.currentUser, isNull);
    calls.clear();
    await expectLater(SupabaseShiftApi(c).shift('s1'), error(ShiftApiError.signedOut));
    expect(calls, isEmpty);
  });

  test('a token the server calls expired (slow phone clock) is renewed and the call sent again', () async {
    final c = await client(expired: false);
    onRefresh = (r) => json(session('r2', expired: false), 200, r);
    var n = 0;
    onData = (r) => n++ == 0 ? json('{"code":"PGRST303","message":"JWT expired"}', 401, r) : json('[]', 200, r);
    expect(await SupabaseShiftApi(c).shift('s1'), isNull);
    expect(calls, ['data', 'refresh', 'data']);
    expect(c.auth.currentSession?.refreshToken, 'r2');
  });

  test('refused again: signed out, without asking for a token at every call', () async {
    final c = await client(expired: false);
    onRefresh = (r) => json(session('r2', expired: false), 200, r);
    onData = (r) => json('{"code":"PGRST301","message":"no"}', 401, r);
    final api = SupabaseShiftApi(c);
    await expectLater(api.shift('s1'), error(ShiftApiError.signedOut));
    await expectLater(api.shift('s1'), error(ShiftApiError.signedOut));
    expect(calls.where((x) => x == 'refresh'), hasLength(1));
  });

  test('refused, and no renewal just now: "no connection", the session is still there', () async {
    final c = await client(expired: false);
    onData = (r) => json('{"code":"PGRST303","message":"JWT expired"}', 401, r);
    final tokens = EngineTokens(current: () => 'old', expired: () => false, refresh: () async => null);
    await expectLater(SupabaseShiftApi(c, tokens: tokens).shift('s1'), error(ShiftApiError.network));
    expect(c.auth.currentUser?.id, 'u1');
  });

  group('renewedToken (for a PIN change)', () {
    test('asks the server, also while the token looks valid', () async {
      final c = await client(expired: false);
      onRefresh = (r) => json(session('r2', expired: false), 200, r);
      expect(await SupabaseShiftApi(c).renewedToken(), c.auth.currentSession?.accessToken);
      expect(calls, ['refresh']);
      expect(c.auth.currentSession?.refreshToken, 'r2');
    });

    test('null when the server has ended the session', () async {
      final c = await client(expired: false);
      onRefresh = (r) => json('{"code":"refresh_token_not_found","message":"Invalid Refresh Token"}', 400, r);
      expect(await SupabaseShiftApi(c).renewedToken(), isNull);
      expect(c.auth.currentUser, isNull);
    });

    test('no answer: throws, and the session is kept', () async {
      final c = await client(expired: false);
      onRefresh = (r) => json('<html>Please sign in to the Wi-Fi</html>', 403, r);
      await expectLater(SupabaseShiftApi(c).renewedToken(), throwsA(isA<ShiftApiException>()));
      expect(c.auth.currentUser?.id, 'u1');
    }, timeout: const Timeout(Duration(seconds: 40)));
  });

  test('a proxy\'s own JSON error is no verdict', () {
    expect(SessionKeepingClient.isRefusal(403, '{"error":"Forbidden"}'), isFalse);
    expect(SessionKeepingClient.isRefusal(400, '{"error":"invalid_grant"}'), isTrue);
  });

  test('a wrong code at the sign-in is still a wrong code', () async {
    final c = await client(expired: false);
    onData = (r) => json('{"code":"otp_expired","message":"Token has expired"}', 403, r);
    await expectLater(SupabaseShiftApi(c).verifyCode('a@example.org', '123456'), error(ShiftApiError.invalidCode));
  });

  test('after "too many requests" no refresh is sent for a minute', () async {
    var now = DateTime(2026, 11, 30, 8);
    var sent = 0;
    final c = SessionKeepingClient(
      clock: () => now,
      inner: MockClient((r) async {
        sent++;
        return http.Response('{"code":"over_request_rate_limit"}', 429);
      }),
    );
    expect((await c.post(refreshUrl)).statusCode, 503);
    expect((await c.post(refreshUrl)).statusCode, 503);
    expect(sent, 1);
    now = now.add(const Duration(minutes: 1));
    await c.post(refreshUrl);
    expect(sent, 2);
    // Other calls are not touched.
    expect((await c.get(Uri.parse('https://db.example.org/rest/v1/shift'))).statusCode, 429);
  });
}
