import 'dart:convert';

import 'package:buspilot_vehicle/src/config/config_store.dart';
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_outbox.dart';
import 'package:buspilot_vehicle/src/tracking/shift_watch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _setup = SetupPayload(
  supabaseUrl: 'https://example.supabase.co/',
  supabaseKey: 'sb_publishable_test',
  traccarUrl: 'https://engine.example.org/v1/positions',
  operatorId: '11111111-1111-4111-8111-111111111111',
);

void main() {
  late List<http.Request> requests;
  late Object? answer;
  late int status;

  MockClient client() => MockClient((req) async {
    requests.add(req);
    if (answer is Exception) throw answer! as Exception;
    return http.Response(jsonEncode(answer), status);
  });

  /// A shift phone with a tracking shift, the SDK sending as its shift ID.
  Future<void> trackingShiftPhone() async {
    final setup = SetupStore();
    await setup.save(_setup);
    await setup.setCurrentShiftId('s1', userId: 'u1');
    final config = ConfigStore();
    await config.save((await config.load()).copyWith(deviceId: await setup.deviceId(), serverUrl: _setup.traccarUrl));
  }

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    requests = [];
    answer = true;
    status = 200;
  });

  test('asks with the phone ID and the publishable key only; open keeps sending', () async {
    await trackingShiftPhone();
    final watch = ShiftWatch(client: client());
    expect(await watch.check(), ShiftWatchResult.open);
    final req = requests.single;
    expect(req.url.toString(), 'https://example.supabase.co/rest/v1/rpc/tracking_shift_open');
    expect(req.headers['apikey'], 'sb_publishable_test');
    expect(req.headers.containsKey('Authorization'), isFalse, reason: 'no user session in the background');
    expect(jsonDecode(req.body), {'p_device_id': await SetupStore().deviceId()});
  });

  test('the server says the shift ended: stop', () async {
    await trackingShiftPhone();
    answer = false;
    expect(await ShiftWatch(client: client()).check(), ShiftWatchResult.ended);
  });

  test('a shift started without signal and not sent yet: keeps sending, the server is not asked', () async {
    await trackingShiftPhone();
    answer = false;
    final id = (await SetupStore().currentShiftId())!;
    await ShiftOutbox().addStart(
      OutboxItem(kind: OutboxKind.start, userId: 'u1', shiftId: id, clientId: id, at: DateTime.now(), vehicleId: 'v1'),
      const [],
    );
    expect(await ShiftWatch(client: client()).check(), ShiftWatchResult.unknown);
    expect(await ShiftWatch(client: client(), clock: () => DateTime.now().add(const Duration(hours: 21))).check(), ShiftWatchResult.ended);
    expect(requests, isEmpty);
  });

  test('a new shift started while asking: the old "ended" is ignored', () async {
    await trackingShiftPhone();
    final watch = ShiftWatch(client: MockClient((req) async {
      await SetupStore().setCurrentShiftId('s2', userId: 'u1');
      return http.Response('false', 200);
    }));
    expect(await watch.check(), ShiftWatchResult.unknown);
  });

  test('offline or an unclear answer keeps the current state', () async {
    await trackingShiftPhone();
    answer = Exception('offline');
    expect(await ShiftWatch(client: client()).check(), ShiftWatchResult.unknown);
    answer = {'message': 'oops'};
    status = 500;
    expect(await ShiftWatch(client: client()).check(), ShiftWatchResult.unknown);
    status = 200;
    answer = null;
    expect(await ShiftWatch(client: client()).check(), ShiftWatchResult.unknown);
  });

  test('nothing to watch: no shift here, a phone that stays in one bus, or another ID in the settings', () async {
    await SetupStore().save(_setup);
    expect(await ShiftWatch(client: client()).check(), ShiftWatchResult.notWatching, reason: 'no current shift');

    await trackingShiftPhone();
    final config = ConfigStore();
    await config.save((await config.load()).copyWith(deviceId: 'bpv-0123456789abcdef0123456789abcdef'));
    expect(await ShiftWatch(client: client()).check(), ShiftWatchResult.notWatching, reason: 'the SDK sends as another ID');

    await trackingShiftPhone();
    await SetupStore().saveFixedPhone(vehicleName: '2号車');
    expect(await ShiftWatch(client: client()).check(), ShiftWatchResult.notWatching, reason: 'dedicated mode');
    expect(requests, isEmpty);
  });

  test("the app's word: no asking for 3 min; then (app gone or stuck) asking again", () async {
    await trackingShiftPhone();
    var now = DateTime(2026, 12, 1, 8);
    final watch = ShiftWatch(client: client(), clock: () => now);
    watch.appWatches();
    expect(await watch.tick(), isNull, reason: 'the app has just checked');
    now = now.add(const Duration(minutes: 2, seconds: 45));
    expect(await watch.tick(), isNull);
    now = now.add(const Duration(seconds: 15));
    expect(await watch.tick(), ShiftWatchResult.open);
    expect(requests, hasLength(1));
    // A clock set back does not make the word last longer.
    final fresh = ShiftWatch(client: client(), clock: () => now)..appWatches();
    now = now.subtract(const Duration(hours: 1));
    expect(fresh.due, isTrue);
  });

  test('asks every few minutes, not on every 15 s tick', () async {
    await trackingShiftPhone();
    var now = DateTime(2026, 12, 1, 8);
    final watch = ShiftWatch(client: client(), clock: () => now);
    expect(await watch.tick(), ShiftWatchResult.open);
    now = now.add(const Duration(seconds: 15));
    expect(await watch.tick(), isNull);
    // Every 5 min (vehicle-app#135).
    now = now.add(const Duration(minutes: 4));
    expect(await watch.tick(), isNull);
    now = now.add(const Duration(seconds: 45));
    expect(await watch.tick(), ShiftWatchResult.open);
    expect(requests, hasLength(2));
  });
}
