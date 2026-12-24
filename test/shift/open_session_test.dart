import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A session of a staff card opened with a slow connection (vehicle-app#204):
/// answers that come late must not sign anyone in or out.
String jwt(String sub) {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  String p(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${p({'alg': 'HS256', 'typ': 'JWT'})}.${p({'sub': sub, 'iat': now, 'exp': now + 3600})}.${p('sig')}';
}

void main() {
  late List<(String, Completer<void>)> asked;
  late SupabaseShiftApi api;
  setUp(() {
    asked = [];
    final client = SupabaseClient(
      'http://localhost:1',
      'k',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((r) async {
        if (r.url.path.endsWith('/user')) {
          final tok = r.headers['Authorization'] ?? r.headers['authorization']!;
          final c = Completer<void>();
          asked.add((tok, c));
          await c.future;
          final sub = (jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(tok.split('.')[1])))) as Map)['sub'];
          return http.Response(jsonEncode({'id': sub, 'aud': 'a', 'created_at': '2026-01-01T00:00:00Z', 'app_metadata': {}, 'user_metadata': {}}), 200, headers: {'content-type': 'application/json'});
        }
        return http.Response('', 204);
      }),
    );
    api = SupabaseShiftApi(client);
  });
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 100));

  test('two hung attempts of one session, given up', () async {
    final a = jwt('A');
    unawaited(api.openSession(accessToken: a, refreshToken: 'ra').then((_) {}, onError: (_) {}));
    unawaited(api.openSession(accessToken: a, refreshToken: 'ra').then((_) {}, onError: (_) {}));
    await settle();
    expect(asked.length, 2);
    await api.giveUpSession('ra');
    asked[0].$2.complete();
    await settle();
    asked[1].$2.complete();
    await settle();
    expect(api.userId, isNull);
  });

  test('given-up session answers after B signed in', () async {
    unawaited(api.openSession(accessToken: jwt('A'), refreshToken: 'ra').then((_) {}, onError: (_) {}));
    await settle();
    await api.giveUpSession('ra');
    final b = api.openSession(accessToken: jwt('B'), refreshToken: 'rb');
    await settle();
    asked[1].$2.complete();
    await b;
    expect(api.userId, 'B');
    asked[0].$2.complete();
    await settle();
    expect(api.userId, 'B');
  });

  test('opened: signed in, and given up afterwards: signed out', () async {
    final a = api.openSession(accessToken: jwt('A'), refreshToken: 'ra');
    await settle();
    asked[0].$2.complete();
    await a;
    expect(api.userId, 'A');
    await api.giveUpSession('other');
    expect(api.userId, 'A');
    await api.giveUpSession('ra');
    expect(api.userId, isNull);
  });

  test('a new session of the same person replaces the old one', () async {
    final a = api.openSession(accessToken: jwt('A'), refreshToken: 'ra');
    await settle();
    asked[0].$2.complete();
    await a;
    final b = api.openSession(accessToken: jwt('A'), refreshToken: 'rb');
    await settle();
    asked[1].$2.complete();
    await settle();
    asked[2].$2.complete();
    await b;
    expect(api.userId, 'A');
    await api.giveUpSession('rb');
    expect(api.userId, isNull);
  });
}
