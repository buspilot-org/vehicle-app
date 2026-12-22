import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../map/geo_point.dart';
import 'road_trip.dart';

/// The trip of the on-the-road screen as the engine last sent it, with its
/// route line: shown when the app starts again without connection
/// (vehicle-app#187), until the engine answers. Only for the shift and
/// vehicle it was kept for.
class KeptTrip {
  const KeptTrip({required this.shiftId, required this.vehicleId, required this.keptAt, required this.trip, this.line});

  final String shiftId;
  final String vehicleId;

  /// When the engine sent [trip].
  final DateTime keptAt;
  final RoadTrip trip;

  /// The trip's route line, if it was loaded.
  final List<GeoPoint>? line;
}

/// Keeps one [KeptTrip] in app-private storage (key `road.keptTrip`).
class KeptTrips {
  KeptTrips([SharedPreferencesAsync? prefs]) : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;
  static const _key = 'road.keptTrip';

  /// The kept trip; null when there is none or it cannot be read.
  Future<KeptTrip?> load() async {
    final json = await _prefs.getString(_key);
    if (json == null) return null;
    try {
      final j = jsonDecode(json);
      if (j is! Map) return null;
      final at = DateTime.tryParse(j['at'] as String? ?? '');
      final trip = j['trip'];
      if (at == null || trip is! Map || j['shift'] is! String || j['vehicle'] is! String) return null;
      final line = j['line'];
      return KeptTrip(
        shiftId: j['shift'] as String,
        vehicleId: j['vehicle'] as String,
        keptAt: at.toLocal(),
        trip: RoadTrip.fromLiveJson(trip.cast<String, Object?>()),
        line: line is List ? [for (final p in line) ?GeoPoint.fromLonLat(p)] : null,
      );
    } on Object {
      // An older or broken copy: as if none.
      return null;
    }
  }

  /// Keeps [trip] in place of any kept one; nothing when the trip did not
  /// come from the engine ([RoadTrip.source] is null).
  Future<void> save(String shiftId, String vehicleId, DateTime keptAt, RoadTrip trip, List<GeoPoint>? line) async {
    final source = trip.source;
    if (source == null) return;
    await _prefs.setString(
      _key,
      jsonEncode({
        'shift': shiftId,
        'vehicle': vehicleId,
        'at': keptAt.toUtc().toIso8601String(),
        'trip': source,
        if (line != null) 'line': [for (final p in line) [p.lon, p.lat]],
      }),
    );
  }

  Future<void> forget() => _prefs.remove(_key);
}
