import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/road/maps_link.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/road_fakes.dart';

void main() {
  group('googleMapsDirections (vehicle-app#182)', () {
    test('driving directions to the last stop, with the stops ahead as waypoints', () {
      final uri = googleMapsDirections(demoTrip(reached: 2, located: true))!;
      expect(uri.scheme, 'https');
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/dir/');
      expect(uri.queryParameters, {
        'api': '1',
        'destination': '34.693637,135.212000',
        'waypoints': '34.693366,135.196000|34.693990,135.204000',
        'travelmode': 'driving',
        'dir_action': 'navigate',
      });
    });

    test('too many stops ahead: the destination only', () {
      final uri = googleMapsDirections(demoTrip(reached: 0, located: true))!;
      expect(uri.queryParameters.containsKey('waypoints'), isFalse);
      expect(uri.queryParameters['destination'], '34.693637,135.212000');
    });

    test('at the last stop or with no stops ahead: no waypoints', () {
      final uri = googleMapsDirections(demoTrip(reached: 4, located: true))!;
      expect(uri.queryParameters.containsKey('waypoints'), isFalse);
    });

    test('a stop ahead without a place: no waypoints rather than a wrong order', () {
      final t = demoTrip(reached: 2, located: true);
      final stops = [...t.stops];
      stops[3] = RoadStop(sequence: stops[3].sequence, name: stops[3].name);
      final uri = googleMapsDirections(RoadTrip(id: t.id, status: t.status, stops: stops))!;
      expect(uri.queryParameters.containsKey('waypoints'), isFalse);
    });

    test('a stop left upcoming before a reached one is not ahead', () {
      final t = demoTrip(reached: 3, located: true);
      final stops = [...t.stops];
      // Stop 2 (index 1) never got its arrival; stop 3 did.
      final s = stops[1];
      stops[1] = RoadStop(sequence: s.sequence, name: s.name, location: s.location);
      final uri = googleMapsDirections(RoadTrip(id: t.id, status: t.status, stops: stops))!;
      expect(uri.queryParameters['waypoints'], '34.693990,135.204000');
    });

    test('no place for the destination, or no stops: no link', () {
      expect(googleMapsDirections(demoTrip()), isNull);
      expect(googleMapsDirections(const RoadTrip(id: 'x', status: 'active', stops: [])), isNull);
    });

    test('six decimals, also for negative coordinates', () {
      final uri = googleMapsDirections(
        const RoadTrip(
          id: 'x',
          status: 'active',
          stops: [RoadStop(sequence: 1, location: GeoPoint(-33.8567844, 151.213108))],
        ),
      )!;
      expect(uri.queryParameters['destination'], '-33.856784,151.213108');
    });
  });
}
