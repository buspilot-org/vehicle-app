import 'dart:convert';

import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/map/map_view_mode.dart';
import 'package:buspilot_vehicle/src/map/road_map_data.dart';
import 'package:buspilot_vehicle/src/road/on_road_screen.dart';
import 'package:buspilot_vehicle/src/road/road_api.dart';
import 'package:buspilot_vehicle/src/road/road_controller.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/localized_app.dart';
import '../helpers/road_fakes.dart';

/// The map view of the on-the-road screen (vehicle-app#127).
final t0 = DateTime(2026, 11, 30, 7, 40);

/// A live trip answer with stop locations and the bus, as a driver gets it.
Map<String, Object?> liveBody({bool bus = true, bool locations = true}) {
  String at(int m) => t0.add(Duration(minutes: m)).toUtc().toIso8601String();
  final names = ['Shin-Kobe', 'Kitano-zaka', 'Sannomiya', 'Motomachi', 'School'];
  return {
    'v': 1,
    'route': {'name': {'en': 'Loop'}},
    'trip': {
      'id': roadTripId,
      'status': 'active',
      'startedAt': at(0),
      'vehicle': bus ? {'lon': 135.19, 'lat': 34.69, 'heading': 90, 'recordedAt': at(3)} : null,
      'stops': [
        for (var i = 0; i < names.length; i++)
          {
            'sequence': i + 1,
            'stop': {
              'name': {'en': names[i]},
              'location': locations ? [135.18 + i * 0.01, 34.69] : null,
            },
            'state': i < 2 ? 'departed' : 'upcoming',
            'scheduledArrival': at(i * 2),
            'scheduledDeparture': at(i * 2),
            if (i < 2) 'departedAt': at(i * 2),
          },
      ],
    },
  };
}

RoadTrip liveTrip({bool bus = true, bool locations = true}) => RoadTrip.fromLiveJson(liveBody(bus: bus, locations: locations));

const line = [GeoPoint(34.69, 135.18), GeoPoint(34.70, 135.20), GeoPoint(34.69, 135.22)];

void main() {
  group('the trip', () {
    test('stop locations and the bus from the live answer', () {
      final t = liveTrip();
      expect(t.stops.first.location, const GeoPoint(34.69, 135.18));
      expect(t.bus, const GeoPoint(34.69, 135.19));
      expect(t.heading, 90);
      final none = liveTrip(bus: false, locations: false);
      expect(none.bus, isNull);
      expect(none.stops.first.location, isNull);
    });
  });

  group('what the map draws', () {
    test("the engine's line; stops passed, next, ahead; the bus", () {
      final d = RoadMapData.of(RoadView.of(liveTrip(), t0.add(const Duration(minutes: 3))), line);
      expect(d.line, line);
      expect(d.lineFromStops, isFalse);
      expect(d.stops.map((s) => s.kind), [MapStopKind.passed, MapStopKind.passed, MapStopKind.next, MapStopKind.ahead, MapStopKind.ahead]);
      expect(d.bus, isNotNull);
      expect(d.drawable, isTrue);
    });

    test('no line (yet): the stops joined', () {
      final d = RoadMapData.of(RoadView.of(liveTrip(), t0.add(const Duration(minutes: 3))), const []);
      expect(d.lineFromStops, isTrue);
      expect(d.line, hasLength(5));
      expect(RoadMapData.of(RoadView.of(liveTrip(), t0), null).lineFromStops, isTrue);
    });

    test('a stop behind the bus never reached (skipped): passed, as in the stop list', () {
      final body = liveBody();
      final stops = ((body['trip']! as Map)['stops']! as List).cast<Map<String, Object?>>();
      // Stop 3 skipped: the bus left stop 4 and drives to stop 5.
      stops[3]
        ..['state'] = 'departed'
        ..['departedAt'] = t0.add(const Duration(minutes: 6)).toUtc().toIso8601String();
      final d = RoadMapData.of(RoadView.of(RoadTrip.fromLiveJson(body), t0.add(const Duration(minutes: 7))), null);
      expect(d.stops.map((s) => s.kind), [MapStopKind.passed, MapStopKind.passed, MapStopKind.passed, MapStopKind.passed, MapStopKind.next]);
    });

    test('no places at all: nothing to draw', () {
      final d = RoadMapData.of(RoadView.of(liveTrip(bus: false, locations: false), t0), null);
      expect(d.drawable, isFalse);
    });
  });

  group('the line from the engine', () {
    EngineRoadApi api(http.Client http) => EngineRoadApi(
      service: null,
      SupabaseClient('https://db.example.org', 'key'),
      positionsUrl: 'https://engine.example.org/v1/positions',
      httpClient: http,
      accessToken: ({required bool refresh}) async => 'token',
    );

    test('reads the coordinates of /shape', () async {
      final paths = <String>[];
      final a = api(MockClient((req) async {
        paths.add(req.url.path);
        return http.Response(jsonEncode({'v': 1, 'tripInstanceId': roadTripId, 'patternId': 'p', 'coordinates': [[135.18, 34.69], [135.2, 34.7]]}), 200);
      }));
      expect(await a.line(roadTripId), const [GeoPoint(34.69, 135.18), GeoPoint(34.7, 135.2)]);
      expect(paths, ['/v1/live/trips/$roadTripId/shape']);
    });

    test('404: no line; 503 and nonsense: try again later', () async {
      expect(await api(MockClient((req) async => http.Response('{"error":"not found"}', 404))).line(roadTripId), isEmpty);
      await expectLater(api(MockClient((req) async => http.Response('', 503))).line(roadTripId), throwsA(isA<EngineCheckException>()));
      await expectLater(api(MockClient((req) async => http.Response('<html>', 200))).line(roadTripId), throwsA(isA<EngineCheckException>()));
    });
  });

  group('the controller', () {
    test('loads the line only once the map is shown, once per trip, again after a failure', () async {
      final now = t0.add(const Duration(minutes: 3));
      final api = FakeRoadApi(tripNow: liveTrip())..lineNow = line;
      final road = RoadController(api: api, vehicleId: 'v2', clock: () => now);
      addTearDown(road.dispose);
      await road.refresh();
      expect(api.calls.where((c) => c.startsWith('line')), isEmpty, reason: 'the map was never shown');
      api.fail = const EngineCheckException(null);
      road.wantLine();
      await pumpEventQueue();
      expect(road.tripLine, isNull);
      api.fail = null;
      await road.refresh();
      await pumpEventQueue();
      expect(road.tripLine, line);
      await road.refresh();
      await pumpEventQueue();
      expect(api.calls.where((c) => c.startsWith('line')), hasLength(2), reason: 'not again for the same trip');
      // The next trip: its line only once its map is shown.
      final next = RoadTrip.fromLiveJson(liveBody()..['trip'] = {...(liveBody()['trip']! as Map), 'id': 'next-trip'});
      api.tripNow = next;
      road.trip = next;
      await road.refresh();
      await pumpEventQueue();
      expect(api.calls.where((c) => c == 'line next-trip'), isEmpty);
      expect(road.tripLine, isNull, reason: "not the last trip's line");
      road.wantLine();
      await pumpEventQueue();
      expect(road.tripLine, line);
    });
  });

  group('the screen', () {
    late DateTime now;
    late FakeRoadApi api;
    late RoadController road;
    final drawn = <RoadMapData>[];

    Future<void> pumpRoad(WidgetTester tester, RoadTrip trip, {bool withMap = true, List<GeoPoint> lineNow = line}) async {
      now = t0.add(const Duration(minutes: 3));
      api = FakeRoadApi(tripNow: trip)..lineNow = lineNow;
      road = RoadController(api: api, vehicleId: 'v2', clock: () => now);
      addTearDown(road.dispose);
      await road.refresh();
      drawn.clear();
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        localizedApp(
          OnRoadScreen(
            controller: road,
            onShiftDetails: () {},
            map: withMap
                ? (context, data) {
                    drawn.add(data);
                    return const ColoredBox(key: Key('fake-map'), color: Color(0xFFDDEEDD));
                  }
                : null,
          ),
          branded: true,
        ),
      );
      await tester.pump();
    }

    Future<void> swipe(WidgetTester tester) async {
      await tester.fling(find.byKey(const Key('road-pages')), const Offset(-600, 0), 2000);
      await tester.pumpAndSettle();
    }

    testWidgets('a third swipe shows the map with the next stops; the line loads then', (tester) async {
      await pumpRoad(tester, liveTrip());
      expect(find.bySemanticsLabel('Map'), findsOneWidget, reason: 'a third dot');
      expect(api.calls.where((c) => c.startsWith('line')), isEmpty);
      await swipe(tester);
      await swipe(tester);
      expect(find.byKey(const Key('fake-map')), findsOneWidget);
      final card = find.byKey(const Key('road-map-stops'));
      for (final name in ['Sannomiya', 'Motomachi', 'School']) {
        expect(find.descendant(of: card, matching: find.text(name)), findsOneWidget, reason: name);
      }
      expect(find.descendant(of: card, matching: find.text('Kitano-zaka')), findsNothing, reason: 'passed');
      expect(api.calls.where((c) => c.startsWith('line')), hasLength(1));
      expect(drawn.last.line, line, reason: "the engine's line once loaded");
      expect(drawn.last.bus, isNotNull);
      expect(drawn.last.offline, isFalse);
      // No signal: the map is told, the stops and the line stay.
      api.fail = const EngineCheckException(null);
      await road.refresh();
      await tester.pump();
      expect(drawn.last.offline, isTrue);
      expect(drawn.last.line, line);
      expect(drawn.last.stops, hasLength(5));
    });

    testWidgets('a tap on the third dot shows the map', (tester) async {
      await pumpRoad(tester, liveTrip());
      await tester.tap(find.byKey(const Key('road-page-dot-2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fake-map')), findsOneWidget);
    });

    testWidgets('a large screen: a button changes how the map follows; none on phones', (tester) async {
      final button = find.byKey(const Key('road-map-view-button'));
      await pumpRoad(tester, liveTrip());
      await tester.tap(find.byKey(const Key('road-page-dot-2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fake-map')), findsOneWidget);
      expect(button, findsNothing);
      expect(drawn.last.mode, isNull);
      for (final size in const [Size(1280, 800), Size(800, 1280)]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      }
      expect(drawn.last.mode, MapViewMode.headingUp);
      expect(find.text('Direction of travel up'), findsOneWidget);
      for (final (mode, label) in [(MapViewMode.northUp, 'North up'), (MapViewMode.overview, '3D, wide'), (MapViewMode.close, '3D, close'), (MapViewMode.headingUp, 'Direction of travel up')]) {
        await tester.tap(button);
        await tester.pump();
        expect(drawn.last.mode, mode);
        expect(find.text(label), findsOneWidget);
        expect(find.bySemanticsLabel('Map view: $label. Tap for the next one.'), findsOneWidget);
      }
      // No bus to follow: the whole line, nothing to choose.
      api.tripNow = liveTrip(bus: false);
      await road.refresh();
      await tester.pump();
      expect(find.byKey(const Key('fake-map')), findsOneWidget);
      expect(button, findsNothing);
    });

    testWidgets('the driving view comes back by itself, as from the stop list', (tester) async {
      await pumpRoad(tester, liveTrip());
      await swipe(tester);
      await swipe(tester);
      expect(find.byKey(const Key('fake-map')), findsOneWidget);
      await tester.pump(OnRoadScreen.listShownFor);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fake-map')), findsNothing);
      expect(find.text('Next stop'), findsWidgets);
    });

    testWidgets('no places: a calm line instead of an empty map', (tester) async {
      await pumpRoad(tester, liveTrip(bus: false, locations: false), lineNow: const []);
      await swipe(tester);
      await swipe(tester);
      expect(find.byKey(const Key('road-map-none')), findsOneWidget);
      expect(find.byKey(const Key('fake-map')), findsNothing);
    });

    for (final landscape in [false, true]) {
      testWidgets('the map at three times the text size${landscape ? ', landscape' : ''}: nothing overflows', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpRoad(tester, liveTrip());
        if (landscape) {
          tester.view.physicalSize = const Size(2400, 1080);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const Key('road-page-dot-2')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('fake-map')), findsOneWidget);
        expect(find.descendant(of: find.byKey(const Key('road-map-stops')), matching: find.text('Sannomiya')), findsOneWidget);
      });
    }

    testWidgets('the next stop is read as the next stop', (tester) async {
      await pumpRoad(tester, liveTrip());
      await tester.tap(find.byKey(const Key('road-page-dot-2')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Next stop: Sannomiya'), findsOneWidget);
      expect(find.bySemanticsLabel('Motomachi'), findsOneWidget);
    });

    testWidgets('a build without maps: two views as before', (tester) async {
      await pumpRoad(tester, liveTrip(), withMap: false);
      expect(find.bySemanticsLabel('Map'), findsNothing);
      await swipe(tester);
      await swipe(tester);
      expect(find.byKey(const Key('stop-list')), findsOneWidget);
    });
  });
}
