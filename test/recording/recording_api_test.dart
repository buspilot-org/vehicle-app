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

  Map<String, dynamic> row(String id, {String route = 'r', int order = 1, String? from, String last = 'b', bool driven = false}) => {
    'id': id, 'name': id, 'valid_from': from, 'route_id': route, 'route': {'name': {'ja': 'r'}, 'sort_order': order}, 
    'route_recording': [if (driven) {'status': 'review'}],
    'pattern_stop': [
      for (final (n, s) in ['a', last].indexed) {'stop_sequence': n, 'stop_id': s, 'stop': {'name': {'ja': s}}},
    ],
  };

  test('patterns that are over are left out, on their last day already', () async {
    await api.routesToRecord('op', today: DateTime(2027, 1, 4, 0, 10));
    await api.anyToRecord('op', today: DateTime(2027, 1, 4, 23, 50));
    expect(asked, hasLength(2));
    expect(asked.first.queryParameters['select'], contains('valid_from'));
    for (final url in asked) {
      expect(url.path, endsWith('/trip_pattern'));
      expect(url.queryParameters['route.active'], 'eq.true');
      expect(url.queryParameters['or'], '(valid_until.is.null,valid_until.gt.2027-01-04)');
    }
  });

  test('within a route: those in use first, then by their first day', () async {
    answer = [
      row('later', from: '2027-04-01'),
      row('next', from: '2027-01-05'),
      row('now', from: '2027-01-04'),
      row('always'),
      row('first in the office', route: 'q', order: 0, from: '2027-04-01'),
      row('no order', route: 's'),
    ];
    final list = await api.routesToRecord('op', today: DateTime(2027, 1, 4, 9));
    expect([for (final r in list) r.patternId], ['first in the office', 'now', 'always', 'next', 'later', 'no order']);
    expect([for (final r in list) r.startsOn], [DateTime(2027, 4), null, null, DateTime(2027, 1, 5), DateTime(2027, 4), null]);
  });

  test('one drive is enough for all ways of a route with the same stops', () async {
    answer = [
      row('old', driven: true),
      row('new', from: '2027-04-01'),
      row('new, another way', from: '2027-04-01', last: 'c'),
      row('another route', route: 's'),
    ];
    final list = await api.routesToRecord('op', today: DateTime(2027, 1, 4, 9));
    expect({for (final r in list) r.patternId: r.inReview}, {'old': true, 'new': true, 'new, another way': false, 'another route': false});
  });

  test('a planned recording knows the first day of its way', () async {
    answer = [
      {'trip_instance_id': 't', 'status': 'recording', 'pattern_id': 'p', 'trip_pattern': {'valid_from': '2027-01-04', 'route': {'name': {'ja': 'r'}}}},
    ];
    final r = await api.ofTrip('t');
    expect(asked.single.queryParameters['select'], contains('trip_pattern(valid_from'));
    expect(firstDayAhead(r!.validFrom, DateTime(2027, 1, 3, 23)), DateTime(2027, 1, 4));
    expect(firstDayAhead(r.validFrom, DateTime(2027, 1, 4)), isNull);
  });
}
