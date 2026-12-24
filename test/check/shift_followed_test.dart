import 'package:buspilot_vehicle/src/check/system_check_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

/// Whether the engine takes the positions of a shift started without signal
/// (vehicle-app#220).
void main() {
  late List<Uri> asked;

  SupabaseSystemCheckApi make(http.Response Function() answer) {
    asked = [];
    return SupabaseSystemCheckApi(
      SupabaseClient('https://abc.supabase.co', 'sb_publishable_abc'),
      positionsUrl: 'https://engine.example.org/v1/positions',
      service: null,
      tokens: EngineTokens(current: () => 't', expired: () => false, refresh: () async => 't2'),
      httpClient: MockClient((r) async {
        asked.add(r.url);
        return answer();
      }),
    );
  }

  test('asks for the shift; yes, no, and an engine that does not say', () async {
    expect(await make(() => http.Response('{"v":1,"shiftFollowed":true}', 200)).shiftFollowed('v1', 's1'), isTrue);
    expect(asked.single.toString(), 'https://engine.example.org/v1/staff/vehicles/v1/check?shift=s1');
    expect(await make(() => http.Response('{"v":1,"shiftFollowed":false}', 200)).shiftFollowed('v1', 's1'), isFalse);
    expect(await make(() => http.Response('{"v":1}', 200)).shiftFollowed('v1', 's1'), isTrue);
  });

  test('no clear answer: null', () async {
    expect(await make(() => http.Response('{"error":"not found"}', 404)).shiftFollowed('v1', 's1'), isNull);
    expect(await make(() => http.Response('<html>', 200)).shiftFollowed('v1', 's1'), isNull);
    expect(await make(() => throw http.ClientException('offline')).shiftFollowed('v1', 's1'), isNull);
    expect(await make(() => http.Response('', 401)).shiftFollowed('v1', 's1'), isNull);
    expect(asked, hasLength(2), reason: 'once more with a new token');
  });
}
