// The trip kept on the phone for a start without connection
// (vehicle-app#187).
import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/road/kept_trip.dart';
import 'package:buspilot_vehicle/src/road/on_road_screen.dart';
import 'package:buspilot_vehicle/src/road/road_controller.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/road_fakes.dart';

/// A trip as the engine sends it, so that it can be kept. Times without an
/// offset: local, like the test clock, in any time zone (CI runs in UTC).
RoadTrip liveTrip({String status = 'active'}) => RoadTrip.fromLiveJson({
  'route': {'shortName': 'A'},
  'trip': {
    'id': roadTripId,
    'status': status,
    'headsign': 'School',
    'scheduledStart': '2026-11-30T07:40:00',
    'stops': [
      for (var i = 0; i < 3; i++)
        {
          'sequence': i + 1,
          'state': i == 0 ? 'departed' : 'upcoming',
          'stop': {
            'name': {'ja': 'Stop $i'},
            'location': [135.19 + i / 100, 34.69],
          },
          'scheduledArrival': '2026-11-30T07:4${i * 2}:00',
        },
    ],
  },
});

void main() {
  late DateTime now;
  late KeptTrips kept;
  const line = [GeoPoint(34.69, 135.19), GeoPoint(34.69, 135.21)];

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    now = DateTime(2026, 11, 30, 7, 43);
    kept = KeptTrips();
  });

  RoadController make(FakeRoadApi api, {String vehicleId = 'v2', String shiftId = 's1'}) {
    final c = RoadController(api: api, vehicleId: vehicleId, clock: () => now, kept: kept, shiftId: shiftId);
    addTearDown(c.dispose);
    return c;
  }

  /// A controller that saw the trip and its line; the app is then killed.
  Future<void> seen() async {
    final api = FakeRoadApi(tripNow: liveTrip())..lineNow = line;
    final c = RoadController(api: api, vehicleId: 'v2', clock: () => now, kept: kept, shiftId: 's1');
    await c.refresh();
    c.wantLine();
    await pumpEventQueue();
    expect(c.tripLine, line);
    c.dispose();
  }

  /// Starts a controller without connection.
  Future<RoadController> startOffline({String vehicleId = 'v2', String shiftId = 's1'}) async {
    final api = FakeRoadApi(tripNow: liveTrip())..fail = const EngineCheckException(null);
    final c = make(api, vehicleId: vehicleId, shiftId: shiftId)..start();
    await pumpEventQueue();
    return c;
  }

  test('offline at start: the kept trip and line, as of when they came', () async {
    await seen();
    now = now.add(const Duration(minutes: 20));
    final c = await startOffline();
    expect(c.trip?.id, roadTripId);
    expect(c.trip?.stops, hasLength(3));
    expect(c.tripLine, line);
    expect(c.offline, isTrue);
    expect(c.keptAt, DateTime(2026, 11, 30, 7, 43));
    expect(c.autoShow, isTrue);
  });

  test('the engine answers: its trip, no longer the kept copy', () async {
    await seen();
    final api = FakeRoadApi(tripNow: liveTrip())..fail = const EngineCheckException(null);
    final c = make(api)..start();
    await pumpEventQueue();
    expect(c.keptAt, isNotNull);
    api.fail = null;
    await c.refresh();
    expect(c.keptAt, isNull);
    expect(c.offline, isFalse);
  });

  test('not for another shift or vehicle, nor when too old or over', () async {
    await seen();
    expect((await startOffline(shiftId: 's2')).trip, isNull);
    expect((await startOffline(vehicleId: 'v1')).trip, isNull);
    now = now.add(RoadController.keptFor + const Duration(minutes: 1));
    expect((await startOffline()).trip, isNull);
  });

  test('not an hour after its planned end', () async {
    await seen();
    // The last stop is planned at 07:44.
    now = DateTime(2026, 11, 30, 8, 45);
    expect((await startOffline()).trip, isNull);
  });

  test('a line added later keeps the time the trip came', () async {
    final api = FakeRoadApi(tripNow: liveTrip())..lineNow = line;
    final first = RoadController(api: api, vehicleId: 'v2', clock: () => now, kept: kept, shiftId: 's1');
    await first.refresh();
    await pumpEventQueue();
    first.dispose();
    now = now.add(const Duration(minutes: 5));
    final c = await startOffline();
    expect(c.tripLine, isNull);
    // Only the line answers (the trip and check still fail).
    (c.api as FakeRoadApi).fail = null;
    (c.api as FakeRoadApi).lineNow = line;
    c.wantLine();
    await pumpEventQueue();
    expect(c.tripLine, line);
    final k = await kept.load();
    expect(k!.line, line);
    expect(k.keptAt, DateTime(2026, 11, 30, 7, 43));
  });

  test('a trip that is over is not kept for later', () async {
    await seen();
    final api = FakeRoadApi(tripNow: liveTrip(status: 'completed'));
    final c = make(api);
    await c.refresh();
    expect(c.trip, isNull);
    expect(await kept.load(), isNull);
  });

  test('no trip, or the engine refuses: the kept one is forgotten', () async {
    await seen();
    final api = FakeRoadApi();
    await make(api).refresh();
    expect(await kept.load(), isNull);
    await seen();
    final refused = FakeRoadApi(tripNow: liveTrip())..fail = const EngineCheckException(403);
    await make(refused).refresh();
    expect(await kept.load(), isNull);
  });

  test('a trip ended from this phone is forgotten', () async {
    final api = FakeRoadApi(tripNow: liveTrip());
    final c = make(api);
    await c.refresh();
    await pumpEventQueue();
    expect(await kept.load(), isNotNull);
    c.tripEnded(roadTripId);
    await pumpEventQueue();
    expect(await kept.load(), isNull);
  });

  testWidgets('the screen says the trip is as of when it came', (tester) async {
    final c = (await tester.runAsync(() async {
      await seen();
      now = now.add(const Duration(minutes: 20));
      return startOffline();
    }))!;
    c.pause();
    await tester.pumpWidget(localizedApp(OnRoadScreen(controller: c), branded: true));
    await tester.pump();
    expect(find.textContaining('Shown as of 07:43'), findsOneWidget);
  });

  test('a trip that keeps changing is written at most once a minute', () async {
    final api = FakeRoadApi(tripNow: liveTrip());
    final c = make(api);
    await c.refresh();
    await pumpEventQueue();
    now = now.add(const Duration(seconds: 15));
    api.tripNow = liveTrip();
    await c.refresh();
    await pumpEventQueue();
    expect((await kept.load())!.keptAt, DateTime(2026, 11, 30, 7, 43));
    now = now.add(const Duration(minutes: 1));
    api.tripNow = liveTrip();
    await c.refresh();
    await pumpEventQueue();
    expect((await kept.load())!.keptAt, DateTime(2026, 11, 30, 7, 44, 15));
  });

  test('a broken copy counts as none', () async {
    await SharedPreferencesAsync().setString('road.keptTrip', '{"trip": 1');
    expect(await kept.load(), isNull);
  });
}
