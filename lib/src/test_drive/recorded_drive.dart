import '../map/geo_point.dart';
import 'drive_fix.dart';

/// A stop of a [RecordedDrive].
class RecordedStop {
  const RecordedStop({required this.index, this.name});

  /// Which point of the drive it is at.
  final int index;

  /// As the person named it; null: "Stop 2".
  final String? name;
}

/// A drive as this phone recorded it, with the stops the driver marked
/// (vehicle-app#259). It stays on the phone.
class RecordedDrive {
  RecordedDrive({required this.id, required this.recordedAt, required this.points, required this.times, required this.stops, this.name})
    : assert(points.length == times.length);

  final String id;
  final DateTime recordedAt;

  /// As the person named it; null: by its date.
  final String? name;
  final List<GeoPoint> points;

  /// When the bus was at each of [points], since the start.
  final List<Duration> times;

  /// In the order driven: the first at the start, the last at the end.
  final List<RecordedStop> stops;

  Duration get duration => times.last;
  late final double metres = _length();

  double _length() {
    var m = 0.0;
    for (var i = 1; i < points.length; i++) {
      m += metresApart(points[i - 1], points[i]);
    }
    return m;
  }

  RecordedDrive renamed(String? name) => _with(name: _clean(name), stops: stops);

  RecordedDrive stopRenamed(int stop, String? name) => _with(
    name: this.name,
    stops: [for (final (i, s) in stops.indexed) i == stop ? RecordedStop(index: s.index, name: _clean(name)) : s],
  );

  RecordedDrive _with({required String? name, required List<RecordedStop> stops}) =>
      RecordedDrive(id: id, recordedAt: recordedAt, name: name, points: points, times: times, stops: stops);

  static String? _clean(String? s) => s == null || s.trim().isEmpty ? null : s.trim();

  Map<String, Object?> toJson() => {
    'v': 1,
    'id': id,
    'recordedAt': recordedAt.toUtc().toIso8601String(),
    'name': ?name,
    'line': [for (final p in points) [p.lon, p.lat]],
    'ms': [for (final t in times) t.inMilliseconds],
    'stops': [for (final s in stops) {'index': s.index, 'name': ?s.name}],
  };

  /// Throws when [j] is not a whole drive.
  factory RecordedDrive.fromJson(Map<String, Object?> j) {
    final points = [for (final p in j['line']! as List) GeoPoint.fromLonLat(p)!];
    final times = [for (final t in j['ms']! as List) Duration(milliseconds: t as int)];
    final stops = [for (final s in j['stops']! as List) RecordedStop(index: (s as Map)['index'] as int, name: s['name'] as String?)];
    if (points.length < 2 || times.length != points.length || stops.length < 2) throw const FormatException('not a whole drive');
    for (final (i, s) in stops.indexed) {
      if (s.index < 0 || s.index >= points.length || (i > 0 && s.index <= stops[i - 1].index)) throw const FormatException('stops out of order');
    }
    return RecordedDrive(
      id: j['id']! as String,
      recordedAt: DateTime.parse(j['recordedAt']! as String).toLocal(),
      name: j['name'] as String?,
      points: points,
      times: times,
      stops: stops,
    );
  }
}
