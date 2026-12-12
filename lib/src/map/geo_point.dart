/// A place on the map, in WGS 84 degrees. The app's own type, so that the
/// screens do not depend on one map package (vehicle-app#127, #137).
class GeoPoint {
  const GeoPoint(this.lat, this.lon);

  /// `[lon, lat]` as GeoJSON and the engine send it; null when it is not
  /// two numbers.
  static GeoPoint? fromLonLat(Object? v) {
    if (v is! List || v.length < 2) return null;
    final lon = v[0];
    final lat = v[1];
    if (lon is! num || lat is! num) return null;
    return GeoPoint(lat.toDouble(), lon.toDouble());
  }

  final double lat;
  final double lon;

  @override
  bool operator ==(Object other) => other is GeoPoint && other.lat == lat && other.lon == lon;

  @override
  int get hashCode => Object.hash(lat, lon);

  @override
  String toString() => 'GeoPoint($lat, $lon)';
}
