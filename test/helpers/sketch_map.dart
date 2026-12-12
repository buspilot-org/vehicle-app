import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/map/road_map_data.dart';
import 'package:buspilot_vehicle/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A stand-in for the map in screenshots (MapLibre does not draw in
/// tests): the line, the stops and the bus as the real map draws them, on
/// a plain background.
Widget sketchMap(BuildContext context, RoadMapData data) => CustomPaint(painter: _Sketch(data, context.brand), child: const SizedBox.expand());

class _Sketch extends CustomPainter {
  _Sketch(this.data, this.bp);

  final RoadMapData data;
  final BuspilotColors bp;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFEFEDE6));
    final points = [...data.line, for (final s in data.stops) s.point, ?data.bus];
    if (points.isEmpty) return;
    var south = 90.0, west = 180.0, north = -90.0, east = -180.0;
    for (final p in points) {
      if (p.lat < south) south = p.lat;
      if (p.lat > north) north = p.lat;
      if (p.lon < west) west = p.lon;
      if (p.lon > east) east = p.lon;
    }
    const pad = 40.0;
    final sx = (size.width - 2 * pad) / ((east - west).abs() < 1e-9 ? 1 : east - west);
    final sy = (size.height - 2 * pad) / ((north - south).abs() < 1e-9 ? 1 : north - south);
    final s = sx < sy ? sx : sy;
    Offset at(GeoPoint p) => Offset(pad + (p.lon - west) * s, size.height / 2 + ((north + south) / 2 - p.lat) * s);
    final path = Path();
    for (final (i, p) in data.line.indexed) {
      if (i == 0) {
        path.moveTo(at(p).dx, at(p).dy);
      } else {
        path.lineTo(at(p).dx, at(p).dy);
      }
    }
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..strokeWidth = w
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, stroke(bp.surface, 10));
    canvas.drawPath(path, stroke(bp.primary, 6));
    for (final stop in data.stops) {
      final (r, fill, edge) = switch (stop.kind) {
        MapStopKind.next => (11.0, bp.accent, bp.primary),
        MapStopKind.passed => (5.0, bp.unknown, bp.unknown),
        MapStopKind.ahead => (7.0, bp.surface, bp.primary),
      };
      canvas.drawCircle(at(stop.point), r, Paint()..color = fill);
      canvas.drawCircle(at(stop.point), r, stroke(edge, 3));
    }
    final bus = data.bus;
    if (bus != null) {
      canvas.drawCircle(at(bus), 12, Paint()..color = bp.primary);
      canvas.drawCircle(at(bus), 12, stroke(bp.onPrimary, 4));
    }
  }

  @override
  bool shouldRepaint(_Sketch old) => old.data != data;
}
