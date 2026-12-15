import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/car/car_route.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/road/road_controller.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/road_fakes.dart';

/// The driver's screen's side of KUKSA, as the test sees it.
class FakeRouteSink implements CarRouteSink {
  final routes = <String>[];

  /// While set, route writes wait for it.
  Completer<void>? hold;
  int shuttles = 0;
  bool fail = false;
  bool closed = false;

  @override
  Future<void> route(String geojson) async {
    if (fail) throw StateError('no broker');
    await hold?.future;
    routes.add(geojson);
  }

  @override
  Future<void> shuttle() async {
    if (fail) throw StateError('no broker');
    shuttles++;
  }

  @override
  Future<void> close() async => closed = true;
}

List<Map<String, dynamic>> features(String geojson) => ((jsonDecode(geojson) as Map)['features'] as List).cast<Map<String, dynamic>>();

// The trip handed to the driver's screen on a car screen (vehicle-app#152).
void main() {
  group('the route as the driver\'s screen reads it', () {
    test('the line, then the stops in order with ja and en names', () {
      final trip = RoadTrip(
        id: roadTripId,
        status: 'active',
        stops: [
          RoadStop(sequence: 1, name: const {'ja': '新神戸', 'en': 'Shin-Kobe'}, location: demoStopPlace(0)),
          RoadStop(sequence: 2, name: const {'ja': '三宮', 'en': 'Sannomiya'}, location: demoStopPlace(1)),
          RoadStop(sequence: 3, name: const {'ja': '元町'}, location: demoStopPlace(2)),
        ],
      );
      final f = features(routeGeoJson(trip, demoLine(3)));
      expect(f.first['geometry']['type'], 'LineString');
      expect((f.first['geometry']['coordinates'] as List).length, demoLine(3).length);
      final stops = f.skip(1).toList();
      expect(stops.map((s) => s['properties']['kind']), everyElement('stop'));
      expect(stops.map((s) => s['properties']['name']), ['新神戸', '三宮', '元町']);
      expect(stops.first['properties']['name_en'], 'Shin-Kobe');
      expect(stops.last['properties'].containsKey('name_en'), isFalse, reason: 'no English name: the screen uses name');
      expect(stops.first['geometry']['coordinates'], [demoStopPlace(0).lon, demoStopPlace(0).lat]);
    });

    test('no line from the engine: the stops joined; stops without a place left out', () {
      final trip = demoTrip(located: true);
      final withGap = RoadTrip(id: trip.id, status: trip.status, stops: [...trip.stops, const RoadStop(sequence: 9, name: 'nowhere')]);
      final f = features(routeGeoJson(withGap, const []));
      expect((f.first['geometry']['coordinates'] as List).length, 5);
      expect(f.skip(1), hasLength(5));
    });

    test('a stop more than 40 m from the line is left out (the screen would refuse the route)', () {
      final trip = demoTrip(located: true);
      final far = RoadTrip(
        id: trip.id,
        status: trip.status,
        stops: [...trip.stops, RoadStop(sequence: 6, name: 'far', location: GeoPoint(demoStopPlace(2).lat + 0.001, demoStopPlace(2).lon))],
      );
      final f = features(routeGeoJson(far, demoLine(5)));
      expect(f.skip(1).map((s) => s['properties']['name']), isNot(contains('far')));
      expect(f.skip(1), hasLength(5));
    });

    test('distance to the line', () {
      final line = [const GeoPoint(35, 139), const GeoPoint(35, 139.01)];
      expect(distanceToLine(const GeoPoint(35, 139.005), line), closeTo(0, 0.01));
      expect(distanceToLine(const GeoPoint(35.0001, 139.005), line), closeTo(11.1, 0.2));
      expect(distanceToLine(const GeoPoint(35, 139), const []), double.infinity);
    });
  });

  group('handover', () {
    late FakeRoadApi api;
    late RoadController road;
    late FakeRouteSink sink;

    setUp(() {
      api = FakeRoadApi(tripNow: demoTrip(located: true))..lineNow = demoLine(5);
      road = RoadController(api: api, vehicleId: 'v1');
      sink = FakeRouteSink();
    });

    tearDown(() => road.dispose());

    test('a trip runs: shuttle mode and its route, once, with the line', () async {
      final handover = CarRouteHandover(road, sink: () => sink);
      await road.refresh();
      await pumpEventQueue();
      expect(sink.shuttles, 1);
      expect(sink.routes, hasLength(1));
      expect((features(sink.routes.single).first['geometry']['coordinates'] as List).length, demoLine(5).length);
      await road.refresh();
      await pumpEventQueue();
      expect(sink.routes, hasLength(1), reason: 'unchanged: not written again');
      await handover.dispose();
    });

    test('the trip ends: the route is cleared; the shift ends: cleared and closed', () async {
      final handover = CarRouteHandover(road, sink: () => sink);
      await road.refresh();
      await pumpEventQueue();
      api.tripNow = null;
      await road.refresh();
      await pumpEventQueue();
      expect(sink.routes.last, '');
      api.tripNow = demoTrip(located: true);
      await road.refresh();
      await pumpEventQueue();
      expect(sink.routes.last, isNot(''));
      await handover.dispose();
      expect(sink.routes.last, '');
      expect(sink.closed, isTrue);
    });

    test('no trip from the start: the driver\'s screen is left alone', () async {
      api.tripNow = null;
      final handover = CarRouteHandover(road, sink: () => sink);
      await road.refresh();
      await pumpEventQueue();
      await handover.dispose();
      expect(sink.routes, isEmpty);
      expect(sink.shuttles, 0);
    });

    test('no broker: tried again with the next update, without a loop', () async {
      sink.fail = true;
      final handover = CarRouteHandover(road, sink: () => sink);
      await road.refresh();
      await pumpEventQueue();
      expect(sink.routes, isEmpty);
      sink.fail = false;
      await road.refresh();
      await pumpEventQueue();
      expect(sink.routes, hasLength(1));
      await handover.dispose();
    });

    test('offline before the line came: the stops stand in', () async {
      final handover = CarRouteHandover(road, sink: () => sink);
      api.lineNow = const [];
      await road.refresh();
      await pumpEventQueue();
      expect((features(sink.routes.single).first['geometry']['coordinates'] as List).length, 5);
      await handover.dispose();
    });

    test('a clear that failed is tried again, and the shift end clears too', () async {
      final handover = CarRouteHandover(road, sink: () => sink);
      await road.refresh();
      await pumpEventQueue();
      sink.fail = true;
      api.tripNow = null;
      await road.refresh();
      await pumpEventQueue();
      sink.fail = false;
      await road.refresh();
      await pumpEventQueue();
      expect(sink.routes.last, '');
      sink.fail = true;
      api.tripNow = demoTrip(located: true);
      await road.refresh();
      await pumpEventQueue();
      sink.fail = false;
      await handover.dispose();
      expect(sink.routes.last, '', reason: 'a route may be shown: cleared at the end');
    });

    test('the shift ends while the first route is on its way: cleared after it', () async {
      sink.hold = Completer<void>();
      final handover = CarRouteHandover(road, sink: () => sink);
      await road.refresh();
      await pumpEventQueue();
      final done = handover.dispose();
      await pumpEventQueue();
      expect(sink.routes, isEmpty);
      sink.hold!.complete();
      sink.hold = null;
      await done;
      expect(sink.routes, hasLength(2));
      expect(sink.routes.last, '');
    });

    test('the line cannot be loaded while online: the stops stand in, the line replaces them later', () async {
      final api2 = _FailingLine(api);
      final road2 = RoadController(api: api2, vehicleId: 'v1');
      final h2 = CarRouteHandover(road2, sink: () => sink);
      await road2.refresh();
      await pumpEventQueue();
      expect(road2.offline, isFalse);
      expect((features(sink.routes.last).first['geometry']['coordinates'] as List).length, 5);
      api2.failLine = false;
      await road2.refresh();
      await pumpEventQueue();
      expect((features(sink.routes.last).first['geometry']['coordinates'] as List).length, demoLine(5).length);
      await h2.dispose();
      road2.dispose();
    });

    test('no line and too few placed stops: no route sent (the old one is cleared)', () {
      expect(routeGeoJson(demoTrip(), const []), '');
    });

    test('the same route again after a while: a restarted broker gets it back', () async {
      var now = DateTime(2026, 12, 15, 9);
      final handover = CarRouteHandover(road, sink: () => sink, clock: () => now);
      await road.refresh();
      await pumpEventQueue();
      now = now.add(const Duration(minutes: 6));
      await road.refresh();
      await pumpEventQueue();
      expect(sink.routes, hasLength(2));
      expect(sink.shuttles, 2);
      await handover.dispose();
    });
  });
}

/// The engine answers the trip, but not its line, until [failLine] is off.
class _FailingLine extends FakeRoadApi {
  _FailingLine(FakeRoadApi a) : super(tripNow: a.tripNow) {
    lineNow = a.lineNow;
  }

  bool failLine = true;

  @override
  Future<List<GeoPoint>> line(String tripInstanceId) async {
    if (failLine) throw const EngineCheckException(500);
    return super.line(tripInstanceId);
  }
}
