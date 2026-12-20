import 'dart:math' as math;

import 'road_trip.dart';

/// Directions to the trip's destination in Google Maps (vehicle-app#182),
/// for a trip where only the destination matters, such as a one-off tour.
///
/// A Maps URL (https://developers.google.com/maps/documentation/urls):
/// opening it needs no API key. It opens the Google Maps app with driving
/// directions, or the phone's map app or browser without it. Crew keeps
/// sending positions in the background meanwhile.
///
/// The destination is the trip's last stop. The stops after the last one
/// reached go along as waypoints (as the on-the-road screen counts: a stop
/// left `upcoming` before a reached one was skipped, not ahead), when there
/// are at most [maxWaypoints]; with more, Google Maps would drop them or
/// plan an odd order, so it gets the destination only. Null when the last
/// stop has no place on the map.
Uri? googleMapsDirections(RoadTrip trip) {
  final stops = trip.stops;
  if (stops.isEmpty) return null;
  final destination = stops.last.location;
  if (destination == null) return null;
  final reached = stops.lastIndexWhere((s) => s.reached);
  final last = stops.length - 1;
  final ahead = stops.sublist(math.min(reached + 1, last), last);
  final waypoints = ahead.length <= maxWaypoints && ahead.every((s) => s.location != null)
      ? [for (final s in ahead) _point(s.location!.lat, s.location!.lon)]
      : const <String>[];
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': _point(destination.lat, destination.lon),
    if (waypoints.isNotEmpty) 'waypoints': waypoints.join('|'),
    'travelmode': 'driving',
    'dir_action': 'navigate',
  });
}

/// Stops ahead that go along as waypoints, at most.
const maxWaypoints = 3;

/// Six decimals: about 10 cm, enough for a stop.
String _point(double lat, double lon) => '${lat.toStringAsFixed(6)},${lon.toStringAsFixed(6)}';
