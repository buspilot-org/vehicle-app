// The last stops of a live trip in any order (vehicle-app#201).
import 'dart:convert';

import 'package:buspilot_vehicle/src/car/car_route.dart';
import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/map/road_map_data.dart';
import 'package:buspilot_vehicle/src/road/followed_trip.dart';
import 'package:buspilot_vehicle/src/road/kept_trip.dart';
import 'package:buspilot_vehicle/src/road/maps_link.dart';
import 'package:buspilot_vehicle/src/road/on_road_screen.dart';
import 'package:buspilot_vehicle/src/road/road_controller.dart';
import 'package:buspilot_vehicle/src/road/road_map_view.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:buspilot_vehicle/src/road/stop_list_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/road_fakes.dart';
import '../helpers/sketch_map.dart';

final t0 = DateTime(2026, 11, 30, 16);
DateTime min(int m) => t0.add(Duration(minutes: m));

/// Metres east and north of a base point, in degrees.
GeoPoint at(double east, [double north = 0]) => GeoPoint(34.69 + north / 111320, 135.18 + east / 91530);

const names = ['Venue', 'Station', 'Ground', 'School'];
const namesJa = ['会場', '駅', 'グラウンド', '学校'];
final places = [at(0), at(1000), at(1000, 900), at(2000)];

/// The issue's trip: the venue, then [open] stops in any order, planned 30
/// minutes apart. [done]: the stops reached (plan index), with the minute;
/// [standing]: the bus is still at that one. [eta]: the stop the engine
/// gives a time for. [marked] false: a server without the field.
Map<String, Object?> json({Map<int, int> done = const {0: 0}, int? standing, int? eta, int open = 2, bool marked = true, bool located = true}) => {
  'v': 1,
  'trip': {
    'id': roadTripId,
    'status': 'active',
    'headsign': {'ja': '遠征の帰り', 'en': 'Way back'},
    'startedAt': t0.toUtc().toIso8601String(),
    'stops': [
      for (var i = 0; i <= open; i++)
        {
          'sequence': (i + 1) * 10,
          'stop': {
            'name': {'ja': namesJa[i], 'en': names[i]},
            if (located) 'location': [places[i].lon, places[i].lat],
          },
          'state': standing == i ? 'arrived' : (done.containsKey(i) ? 'departed' : (eta == i ? 'approaching' : 'upcoming')),
          'scheduledArrival': min(30 * i).toUtc().toIso8601String(),
          'scheduledDeparture': min(30 * i + 5).toUtc().toIso8601String(),
          'eta': eta == i ? min(20).toUtc().toIso8601String() : null,
          if (done[i] case final m?) 'arrivedAt': min(m).toUtc().toIso8601String(),
          if (done[i] case final m? when standing != i) 'departedAt': min(m + 1).toUtc().toIso8601String(),
          if (marked && i > 0) 'anyOrder': true,
        },
    ],
  },
};

RoadTrip trip({Map<int, int> done = const {0: 0}, int? standing, int? eta, int open = 2, bool marked = true, bool located = true}) =>
    RoadTrip.fromLiveJson(json(done: done, standing: standing, eta: eta, open: open, marked: marked, located: located));

List<String> order(RoadTrip t) => [for (final s in t.stops) s.label('en')];
List<(int?, StopRowState)> rows(RoadTrip t, [int minute = 10]) => [for (final r in stopRows(RoadView.of(t, min(minute)))) (r.stop, r.state)];

void main() {
  group('RoadView', () {
    test('on the way with the order open: no next stop is named', () {
      final t = trip();
      final v = RoadView.of(t, min(10));
      expect(v.ring, RingMode.anyOrder);
      expect(v.ringStop, isNull);
      expect(v.fill, 0);
      expect(v.stopsLeft, 2);
      expect(v.onTheWay, isTrue);
      expect(StripLayout.of(v).nextSlot, -1);
      expect(t.openFrom, 1);
    });

    test('the stop the engine gives a time for is the next one, and no longer when the bus turns away', () {
      final t = trip(eta: 2);
      final v = RoadView.of(t, min(10));
      expect(v.ring, RingMode.driving);
      expect(v.ringStop!.label('en'), 'Ground');
      expect(v.stopsLeft, 2);
      expect(order(t), ['Venue', 'Ground', 'Station']);
      expect(t.openFrom, 2);
      expect(RoadView.of(trip(), min(11)).ring, RingMode.anyOrder);
    });

    test('at the stop served first: not the last stop, nothing to wait for', () {
      final v = RoadView.of(trip(done: {0: 0, 2: 20}, standing: 2), min(21));
      expect(v.ring, RingMode.go);
      expect(v.ringStop!.label('en'), 'Ground');
      expect(v.departsAt, isNull, reason: 'its planned departure was for another order');
      expect(v.stopsLeft, 1);
    });

    test('served in the order planned: waits as at any stop', () {
      final v = RoadView.of(trip(done: {0: 0, 1: 30}, standing: 1), min(31));
      expect(v.ring, RingMode.wait);
      expect(v.departsAt, min(35));
    });

    test('one left: a next stop like any other, then the last stop', () {
      final t = trip(done: {0: 0, 2: 20}, eta: 1);
      final v = RoadView.of(t, min(25));
      expect(v.ring, RingMode.driving);
      expect(v.ringStop!.label('en'), 'Station');
      expect(v.stopsLeft, 1);
      expect(t.openFrom, isNull);
      final end = RoadView.of(trip(done: {0: 0, 2: 20, 1: 40}, standing: 1), min(41));
      expect(end.ring, RingMode.lastStop);
      expect(end.ringStop!.label('en'), 'Station');
      expect(end.stopsLeft, 0);
    });

    test('three open, one served: the other two are open', () {
      final t = trip(open: 3, done: {0: 0, 2: 20});
      expect(order(t), ['Venue', 'Ground', 'Station', 'School']);
      expect(RoadView.of(t, min(25)).ring, RingMode.anyOrder);
      expect(RoadView.of(t, min(25)).stopsLeft, 2);
      expect(t.openFrom, 2);
    });

    test('the stop the bus stands at comes after one served at the same time', () {
      final t = trip(open: 3, done: {0: 0, 1: 20, 2: 20}, standing: 1);
      expect(order(t), ['Venue', 'Ground', 'Station', 'School']);
      expect(RoadView.of(t, min(21)).ringStop!.label('en'), 'Station');
    });

    test('without the field, or with one marked stop: as before', () {
      for (final t in [trip(marked: false), trip(open: 1)]) {
        expect(t.openFrom, isNull);
        final v = RoadView.of(t, min(10));
        expect(v.ring, RingMode.driving);
        expect(v.ringStop!.label('en'), 'Station');
        expect(t.settledStops, t.stops);
      }
      // A later stop reached first: the one before counts as passed.
      final t = trip(marked: false, done: {0: 0, 2: 20}, standing: 2);
      expect(order(t), ['Venue', 'Station', 'Ground']);
      expect(RoadView.of(t, min(21)).ring, RingMode.lastStop);
    });

    test('planned end: the latest time of the open stops', () {
      expect(trip().plannedEnd, min(60));
      expect(trip(eta: 2).plannedEnd, min(60), reason: 'the station is listed last now');
      expect(trip(marked: false).plannedEnd, min(60));
    });
  });

  group('several expected times', () {
    test('at a stop, with another one at the same place: on the way to none', () {
      final j = json(open: 3, done: {0: 0, 1: 20}, standing: 1, eta: 2);
      final t = RoadTrip.fromLiveJson(j);
      expect(t.openFrom, 2);
      expect(order(t), ['Venue', 'Station', 'Ground', 'School']);
      expect(mapsDestination(t), isNull);
    });
  });

  group('stop list', () {
    test('the open stops below a line that says so', () {
      expect(rows(trip()), [
        (0, StopRowState.done),
        (null, StopRowState.next),
        (null, StopRowState.anyOrder),
        (1, StopRowState.ahead),
        (2, StopRowState.ahead),
      ]);
    });

    test('while the bus still stands at the stop before', () {
      expect(rows(trip(standing: 0), 1), [(0, StopRowState.here), (null, StopRowState.anyOrder), (1, StopRowState.ahead), (2, StopRowState.ahead)]);
    });

    test('on the way to one of three: the other two stay open', () {
      expect(rows(trip(open: 3, eta: 2)), [
        (0, StopRowState.done),
        (null, StopRowState.next),
        (1, StopRowState.next),
        (null, StopRowState.anyOrder),
        (2, StopRowState.ahead),
        (3, StopRowState.ahead),
      ]);
    });

    test('an open stop never counts as passed', () {
      expect(rows(trip(done: {0: 0, 2: 20}, standing: 2), 21), [(0, StopRowState.done), (1, StopRowState.here), (2, StopRowState.ahead)]);
    });
  });

  group('map', () {
    RoadMapData data(RoadTrip t) => RoadMapData.of(RoadView.of(t, min(10)), null);

    test('open stops are not joined and none is marked as next', () {
      final d = data(trip());
      expect(d.line, isEmpty);
      expect([for (final s in d.stops) s.kind], [MapStopKind.passed, MapStopKind.ahead, MapStopKind.ahead]);
      expect(d.framed, hasLength(3), reason: 'without a bus the map shows them all');
    });

    test('joined to the stop the bus is on its way to', () {
      final d = data(trip(eta: 2));
      expect(d.line, [places[0], places[2]]);
      expect([for (final s in d.stops) s.kind], [MapStopKind.passed, MapStopKind.next, MapStopKind.ahead]);
    });

    test('the car screen gets no order either', () {
      expect(routeGeoJson(trip(), const []), '');
      final f = (jsonDecode(routeGeoJson(trip(eta: 2), const [])) as Map)['features'] as List;
      expect([for (final s in f.skip(1)) (s as Map)['properties']['name']], ['会場', 'グラウンド']);
    });
  });

  group('Google Maps', () {
    test('no destination among open stops; the one the bus is on its way to', () {
      expect(googleMapsDirections(trip()), isNull);
      expect(googleMapsDirections(trip(standing: 0)), isNull);
      final uri = googleMapsDirections(trip(eta: 2))!;
      expect(uri.queryParameters['destination'], '${places[2].lat.toStringAsFixed(6)},${places[2].lon.toStringAsFixed(6)}');
      expect(uri.queryParameters.containsKey('waypoints'), isFalse);
    });

    test('before the open stops: to the last stop in order', () {
      final t = trip(done: const {});
      expect(mapsDestination(t)!.label('en'), 'Venue');
    });

    test('one left: to it', () {
      expect(mapsDestination(trip(done: {0: 0, 2: 20}))!.label('en'), 'Station');
    });
  });

  group('without signal', () {
    /// Stands at each of [points] in turn, one position every 10 s.
    List<PhoneFix> drive(List<GeoPoint> points) => [
      for (final (i, p) in points.indexed) PhoneFix(point: p, time: min(1).add(Duration(seconds: 10 * (i + 1))), accuracy: 8),
    ];

    test('the phone never says an open stop was reached or passed', () {
      final line = [at(0), at(1000), at(1000, 900)];
      final fixes = drive([for (var x = 90.0; x < 1000; x += 90) at(x), at(1000), at(1001), at(1000), for (var y = 90.0; y < 900; y += 90) at(1000, y), at(1000, 900), at(1000, 900), at(1000, 900)]);
      final f = TripFollower.of(trip(), line)!.follow(fixes, fixes.last.time);
      expect([for (final s in f.trip.stops) s.state], [StopState.departed, StopState.upcoming, StopState.upcoming]);
      expect(f.current, isFalse, reason: 'it does not tell the next stop');
      expect(f.trip.openFrom, 1);
      // The same drive without the mark moves on.
      final plain = TripFollower.of(trip(marked: false), line)!.follow(fixes, fixes.last.time);
      expect([for (final s in plain.trip.stops) s.state], [StopState.departed, StopState.departed, StopState.arrived]);
    });

    test('it does leave the last stop in order', () {
      final fixes = drive([for (var x = 0.0; x < 600; x += 90) at(x)]);
      final f = TripFollower.of(trip(standing: 0), [at(0), at(1000), at(1000, 900)])!.follow(fixes, fixes.last.time);
      expect(f.trip.stops.first.state, StopState.departed);
      expect(RoadView.of(f.trip, fixes.last.time).ring, RingMode.anyOrder);
    });

    test('the kept copy keeps the marks; one without them still loads', () async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      final kept = KeptTrips();
      await kept.save('s1', 'v2', t0, trip(), null);
      expect((await kept.load())!.trip.openFrom, 1);
      await kept.save('s1', 'v2', t0, trip(marked: false), null);
      expect((await kept.load())!.trip.openFrom, isNull);
    });

    test('the bus counts as moving while the order is open', () async {
      final api = FakeRoadApi(tripNow: trip());
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => min(10));
      addTearDown(c.dispose);
      await c.refresh();
      expect(c.moving, isTrue);
      api.fail = const EngineCheckException(null);
      await c.refresh();
      expect(c.view!.ring, RingMode.anyOrder);
    });
  });

  group('a lost signal on the way to one of them', () {
    test('one failed call changes nothing, more open the order again; an answer brings it back', () async {
      final api = FakeRoadApi(tripNow: trip(eta: 2));
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => min(10));
      addTearDown(c.dispose);
      await c.refresh();
      expect(c.view!.ringStop!.label('en'), 'Ground');
      api.fail = const EngineCheckException(null);
      await c.refresh();
      expect(c.view!.ringStop!.label('en'), 'Ground');
      await c.refresh();
      expect(c.view!.ring, RingMode.anyOrder);
      expect(order(c.trip!), ['Venue', 'Station', 'Ground']);
      api.fail = null;
      await c.refresh();
      expect(c.view!.ringStop!.label('en'), 'Ground');
    });

    test('stays open when the app comes back to the front without signal', () async {
      final api = FakeRoadApi(tripNow: trip(eta: 2));
      final c = RoadController(
        api: api,
        vehicleId: 'v2',
        clock: () => min(10),
        unsentFixes: (_) async => [PhoneFix(point: at(100), time: min(9), accuracy: 8)],
      );
      addTearDown(c.dispose);
      await c.refresh();
      api.fail = const EngineCheckException(null);
      await c.refresh();
      await c.refresh();
      await pumpEventQueue();
      expect(c.view!.ring, RingMode.anyOrder);
      c.pause();
      c.start();
      await pumpEventQueue();
      expect(c.view!.ring, RingMode.anyOrder);
    });

    test('the only one left stays the next stop', () async {
      final api = FakeRoadApi(tripNow: trip(done: {0: 0, 2: 20}, eta: 1));
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => min(25));
      addTearDown(c.dispose);
      await c.refresh();
      api.fail = const EngineCheckException(null);
      await c.refresh();
      await c.refresh();
      expect(c.view!.ringStop!.label('en'), 'Station');
      expect(c.trip!.stops.last.eta, isNotNull);
    });

    test('the kept copy after a restart: open', () async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      final kept = KeptTrips();
      await kept.save('s1', 'v2', min(9), trip(eta: 2), null);
      final c = RoadController(
        api: FakeRoadApi()..fail = const EngineCheckException(null),
        vehicleId: 'v2',
        shiftId: 's1',
        kept: kept,
        clock: () => min(10),
      );
      addTearDown(c.dispose);
      c.start();
      await pumpEventQueue();
      expect(c.view!.ring, RingMode.anyOrder);
    });
  });

  test('the driver\'s screen: our route goes off while the order is open, another one stays', () async {
    final api = FakeRoadApi(tripNow: trip());
    final c = RoadController(api: api, vehicleId: 'v2', clock: () => min(10));
    addTearDown(c.dispose);
    final sink = _Sink();
    final handover = CarRouteHandover(c, sink: () => sink, clock: () => min(10));
    Future<void> poll(RoadTrip t) async {
      api.tripNow = t;
      await c.refresh();
      await pumpEventQueue();
    }

    await poll(trip());
    expect(sink.routes, isEmpty);
    await poll(trip(eta: 2));
    expect(sink.routes.single, contains('グラウンド'));
    await poll(trip());
    expect(sink.routes.last, '');
    await handover.dispose();
  });

  group('screen', () {
    Future<RoadController> show(WidgetTester tester, RoadTrip t, {Locale locale = const Locale('en'), Size size = const Size(390, 844), bool maps = false}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = RoadController(api: FakeRoadApi(tripNow: t), vehicleId: 'v2', clock: () => min(10));
      addTearDown(c.dispose);
      await c.refresh();
      await tester.pumpWidget(
        localizedApp(OnRoadScreen(controller: c, map: sketchMap, openMaps: maps ? (_) async => true : null), locale: locale, branded: true),
      );
      await tester.pump();
      return c;
    }

    testWidgets('the ring says the order is open and names all of them', (tester) async {
      await show(tester, trip(), maps: true);
      expect(find.byKey(const Key('ring-anyOrder')), findsOneWidget);
      expect(find.text('Next stops'), findsOneWidget);
      expect(find.text('Station, Ground'), findsOneWidget);
      expect(find.text('2 more stops'), findsOneWidget);
      expect(find.text('Last stop'), findsNothing);
      expect(find.textContaining('planned'), findsNothing);
      expect(find.text('To Ground'), findsNothing);
      expect(find.byKey(const Key('road-open-maps')), findsNothing);
      expect(tester.widget<Text>(find.byKey(const Key('strip-right'))).data, 'In any order');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Japanese, on a small phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await show(tester, trip(open: 3), locale: const Locale('ja'), size: const Size(320, 568));
      expect(findText('この先の停留所'), findsOneWidget);
      expect(findText('順番は自由'), findsWidgets);
      expect(findText('駅・グラウンド・学校'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on the way to one of them: the next stop, without a time planned for another order', (tester) async {
      await show(tester, trip(eta: 2), maps: true);
      expect(find.byKey(const Key('ring-driving')), findsOneWidget);
      expect(find.text('Ground'), findsOneWidget);
      expect(find.textContaining('planned'), findsNothing);
      expect(find.byKey(const Key('road-open-maps')), findsOneWidget);
    });

    testWidgets('the list and the map say it above the open stops', (tester) async {
      await show(tester, trip());
      await tester.tap(find.byKey(const Key('road-page-dot-1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stop-list-any-order')), findsOneWidget);
      expect(find.text('Passed without stopping'), findsNothing);
      expect(find.text('Next stop'), findsNothing);
      await tester.tap(find.byKey(const Key('road-page-dot-2')));
      await tester.pumpAndSettle();
      final card = find.byKey(const Key('road-map-stops'));
      expect(find.descendant(of: card, matching: find.text('In any order')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.byIcon(Icons.radio_button_checked)), findsNothing);
      expect(find.descendant(of: card, matching: find.byIcon(Icons.circle_outlined)), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the list: no time that was planned for another order', (tester) async {
      Future<void> list(RoadTrip t) => tester.pumpWidget(
        localizedApp(Scaffold(body: StopListView(view: RoadView.of(t, min(25)))), branded: true),
      );
      await list(trip());
      expect(find.text('16:30'), findsOneWidget);
      expect(find.text('17:00'), findsOneWidget);
      await list(trip(done: {0: 0, 2: 20}, eta: 1));
      expect(find.text('16:05'), findsOneWidget);
      expect(find.text('16:30'), findsNothing);
      expect(find.text('17:00'), findsNothing);
    });

    testWidgets('on the way to one of two: the strip ends with the other', (tester) async {
      await show(tester, trip(eta: 2));
      expect(tester.widget<Text>(find.byKey(const Key('strip-right'))).data, 'Station');
    });

    testWidgets('large text on a small phone: the map keeps its room', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      for (final t in [trip(open: 3), trip(open: 3, eta: 2)]) {
        for (final size in const [Size(320, 568), Size(320, 500)]) {
          final c = await show(tester, t, locale: const Locale('ja'), size: size);
          await tester.pumpWidget(
            localizedApp(Scaffold(body: RoadMapView(view: c.view!, controller: c, map: sketchMap)), locale: const Locale('ja'), branded: true),
          );
          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byKey(const Key('road-map-stops'))).height, lessThan(size.height / 3));
        }
      }
    });

    testWidgets('the map in landscape: one line with all of them', (tester) async {
      final c = await show(tester, trip(), size: const Size(844, 390));
      await tester.pumpWidget(localizedApp(Scaffold(body: RoadMapView(view: c.view!, controller: c, map: sketchMap)), branded: true));
      expect(find.text('In any order: Station, Ground'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _Sink implements CarRouteSink {
  final List<String> routes = [];

  @override
  Future<void> route(String geojson) async => routes.add(geojson);

  @override
  Future<void> shuttle() async {}

  @override
  Future<void> close() async {}
}
