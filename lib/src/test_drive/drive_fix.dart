import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../map/geo_point.dart';
import '../road/followed_trip.dart' show PhoneFix;

/// One position of this phone while it records a drive or drives one again
/// (vehicle-app#259).
class DriveFix {
  const DriveFix({required this.point, required this.time, this.accuracy, this.bearing, this.speedKmh});

  final GeoPoint point;

  /// When it came, by the phone's clock.
  final DateTime time;

  /// Metres; null when unknown.
  final double? accuracy;

  /// Degrees from north, clockwise.
  final double? bearing;
  final double? speedKmh;

  PhoneFix get asPhoneFix => PhoneFix(point: point, time: time, accuracy: accuracy, bearing: bearing, speed: speedKmh == null ? null : speedKmh! / 3.6);

  /// From `DrivePosition.kt`; null when it cannot be read.
  static DriveFix? fromEvent(Object? e, DateTime now) {
    if (e is! Map) return null;
    final lat = e['lat'], lon = e['lon'];
    if (lat is! num || lon is! num) return null;
    double? number(String key) => (e[key] as num?)?.toDouble();
    return DriveFix(
      point: GeoPoint(lat.toDouble(), lon.toDouble()),
      time: now,
      accuracy: number('accuracy'),
      bearing: number('bearing'),
      speedKmh: number('speedKmh'),
    );
  }
}

/// This phone's positions, about one a second for as long as someone listens,
/// also with the screen off or another app in front: Android shows a
/// notification with [title] and [text] meanwhile. They stay in the app.
/// Ends when Android gives none (no permission).
Stream<Object?> drivePositionEvents({required String title, required String text}) => Platform.isAndroid
    ? const EventChannel('org.buspilot.vehicle/drivePosition').receiveBroadcastStream({'title': title, 'text': text})
    : const Stream.empty();

/// Slower than this is standing.
const standingKmh = 5.0;

/// Without a position for this long, nobody knows where the bus is.
const fixFresh = Duration(seconds: 10);

const _metresPerDegree = 111320.0;

double metresApart(GeoPoint a, GeoPoint b) {
  final (x, y) = _flat(a, b);
  return math.sqrt(x * x + y * y);
}

double bearingTo(GeoPoint a, GeoPoint b) {
  final (x, y) = _flat(a, b);
  return (math.atan2(x, y) * 180 / math.pi + 360) % 360;
}

/// How far [p] is from [line] (m).
double metresFromLine(GeoPoint p, List<GeoPoint> line) {
  var best = double.infinity;
  for (var i = 1; i < line.length; i++) {
    final (ax, ay) = _flat(p, line[i - 1]);
    final (bx, by) = _flat(p, line[i]);
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : (-(ax * dx + ay * dy) / len2).clamp(0.0, 1.0);
    final x = ax + t * dx, y = ay + t * dy;
    best = math.min(best, x * x + y * y);
  }
  return math.sqrt(best);
}

/// [p] in metres east and north of [o].
(double, double) _flat(GeoPoint o, GeoPoint p) =>
    ((p.lon - o.lon) * _metresPerDegree * math.cos(o.lat * math.pi / 180), (p.lat - o.lat) * _metresPerDegree);
