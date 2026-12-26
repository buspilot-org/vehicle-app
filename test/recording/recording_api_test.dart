import 'dart:convert';

import 'package:buspilot_vehicle/src/recording/recording_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

/// What the app asks the server for: the routes to record on a day
/// (vehicle-app#237).
void main() {
  final asked = <Uri>[];
  Object answer = const <Object>[];
  final client = SupabaseClient(
    'https://db.example.org',
    'key',
    httpClient: MockClient((req) async {
      asked.add(req.url);
      return http.Response(jsonEncode(answer), 200, headers: {'content-type': 'application/json; charset=utf-8'}, request: req);
    }),
  );
  final api = SupabaseRecordingApi(client);

  setUpAll(() async {
    // Somebody is signed in, for years.
    String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
    final token = '${part({'alg': 'none', 'typ': 'JWT'})}.${part({'exp': 4102444800, 'sub': 'u1'})}.${part('x')}';
    await client.auth.recoverSession(
      jsonEncode({
        'access_token': token, 'token_type': 'bearer', 'refresh_token': 'r', 'expires_in': 3600, 'expires_at': 4102444800,
        'user': {'id': 'u1', 'aud': 'authenticated', 'created_at': '2026-01-01T00:00:00Z', 'app_metadata': <String, Object>{}, 'user_metadata': <String, Object>{}},
      }),
    );
  });
  tearDownAll(client.dispose);
  setUp(asked.clear);

  Map<String, dynamic> row(String id, {int order = 1, String? from}) => {
    'id': id, 'name': id, 'valid_from': from, 'route': {'name': {'ja': 'r'}, 'sort_order': order}, 'route_recording': <Object>[],
    'pattern_stop': [
      for (final n in [1, 2]) {'stop_sequence': n, 'stop': {'name': {'ja': '$n'}}},
    ],
  };

  test('patterns that are over are left out, on their last day already', () async {
    await api.routesToRecord('op', today: DateTime(2027, 1, 4, 0, 10));
    await api.anyToRecord('op', today: DateTime(2027, 1, 4, 23, 50));
    expect(asked, hasLength(2));
    for (final url in asked) {
      expect(url.path, endsWith('/trip_pattern'));
      expect(url.queryParameters['or'], '(valid_until.is.null,valid_until.gt.2027-01-04)');
    }
  });

  test('within a route: those in use first, then by their first day', () async {
    answer = [
      row('later', from: '2027-04-01'),
      row('next', from: '2027-01-05'),
      row('now', from: '2027-01-04'),
      row('always'),
      row('other route', order: 0, from: '2027-04-01'),
    ];
    final list = await api.routesToRecord('op', today: DateTime(2027, 1, 4, 9));
    expect([for (final r in list) r.patternId], ['other route', 'now', 'always', 'next', 'later']);
    expect([for (final r in list) r.startsOn], [DateTime(2027, 4), null, null, DateTime(2027, 1, 5), DateTime(2027, 4)]);
  });
}
