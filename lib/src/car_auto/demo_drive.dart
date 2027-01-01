import '../map/geo_point.dart';
import '../test_drive/drive_fix.dart' show metresApart;
import '../test_drive/recorded_drive.dart';

/// The demo drive of the car's screen (vehicle-app#257): the sample route of
/// Buspilot's demo operator in Kobe, part of the app so that it plays without
/// a sign-in, a shift or signal. Made up: no bus drives there.
RecordedDrive demoDrive(String language) {
  final points = <GeoPoint>[], times = <Duration>[], stops = <RecordedStop>[];
  void add(GeoPoint p, double seconds) {
    points.add(p);
    times.add((times.lastOrNull ?? Duration.zero) + Duration(milliseconds: (seconds * 1000).round()));
  }

  void drive(GeoPoint p) => add(p, metresApart(points.last, p) / _speed);

  var gone = 0.0;
  add(_line.first, 0);
  stops.add(RecordedStop(index: 0, name: _name(0, language)));
  for (var i = 1; i < _line.length; i++) {
    final a = _line[i - 1], b = _line[i];
    final metres = metresApart(a, b);
    GeoPoint at(double m) => GeoPoint(a.lat + (b.lat - a.lat) * m / metres, a.lon + (b.lon - a.lon) * m / metres);
    while (stops.length < _stops.length - 1 && _stops[stops.length].$1 < gone + metres) {
      final m = _stops[stops.length].$1 - gone;
      drive(at(m));
      stops.add(RecordedStop(index: points.length - 1, name: _name(stops.length, language)));
      // The way out of the stop, with the wait in it.
      if (m + _out < metres) add(at(m + _out), _wait);
    }
    drive(b);
    gone += metres;
  }
  stops.add(RecordedStop(index: points.length - 1, name: _name(_stops.length - 1, language)));
  return RecordedDrive(id: 'demo', recordedAt: DateTime(2027), points: points, times: times, stops: stops);
}

String _name(int stop, String language) => language == 'ja' ? _stops[stop].$3 : _stops[stop].$2;

/// 30 km/h, in m/s.
const _speed = 30 / 3.6;

/// The first metres after a stop, and how long they take with the wait (s).
const _out = 10.0;
const _wait = 10.0;

/// How far along the line each stop is (m), and its name.
const _stops = [
  (0.0, 'Shin-Kobe Station', '新神戸駅'),
  (1430.4, 'Kitano-zaka', '北野坂'),
  (2466.0, 'Sannomiya', '三宮'),
  (4235.5, 'Motomachi', '元町'),
  (5815.4, 'Kitano-zaka', '北野坂'),
  (6279.9, 'School', '学校'),
];

/// Along real roads, © OpenStreetMap contributors, ODbL: the same line as the
/// demo operator's (buspilot-org/server, `supabase/seed.sql`).
const _line = [
  GeoPoint(34.704896, 135.196651),
  GeoPoint(34.704536, 135.196872),
  GeoPoint(34.704368, 135.196999),
  GeoPoint(34.704233, 135.196615),
  GeoPoint(34.704023, 135.195900),
  GeoPoint(34.703934, 135.195740),
  GeoPoint(34.703838, 135.195617),
  GeoPoint(34.703762, 135.195546),
  GeoPoint(34.703685, 135.195506),
  GeoPoint(34.702691, 135.195162),
  GeoPoint(34.699710, 135.194047),
  GeoPoint(34.698445, 135.194006),
  GeoPoint(34.698296, 135.193984),
  GeoPoint(34.698157, 135.193849),
  GeoPoint(34.698073, 135.193749),
  GeoPoint(34.696894, 135.192031),
  GeoPoint(34.697095, 135.191885),
  GeoPoint(34.697510, 135.191658),
  GeoPoint(34.699443, 135.190653),
  GeoPoint(34.699294, 135.190285),
  GeoPoint(34.699075, 135.189755),
  GeoPoint(34.698921, 135.189883),
  GeoPoint(34.698684, 135.189976),
  GeoPoint(34.698382, 135.190146),
  GeoPoint(34.698700, 135.191028),
  GeoPoint(34.697510, 135.191658),
  GeoPoint(34.697008, 135.191942),
  GeoPoint(34.697395, 135.192487),
  GeoPoint(34.697533, 135.192725),
  GeoPoint(34.698236, 135.193766),
  GeoPoint(34.698445, 135.194006),
  GeoPoint(34.698296, 135.193984),
  GeoPoint(34.697511, 135.193956),
  GeoPoint(34.695250, 135.193925),
  GeoPoint(34.694704, 135.193923),
  GeoPoint(34.694409, 135.193952),
  GeoPoint(34.694285, 135.193997),
  GeoPoint(34.693207, 135.194597),
  GeoPoint(34.692783, 135.193536),
  GeoPoint(34.691929, 135.191938),
  GeoPoint(34.690598, 135.189725),
  GeoPoint(34.690165, 135.189043),
  GeoPoint(34.690063, 135.188922),
  GeoPoint(34.689740, 135.188382),
  GeoPoint(34.689450, 135.187800),
  GeoPoint(34.689208, 135.187068),
  GeoPoint(34.688964, 135.186088),
  GeoPoint(34.688724, 135.185399),
  GeoPoint(34.688470, 135.184836),
  GeoPoint(34.688357, 135.184625),
  GeoPoint(34.688125, 135.184239),
  GeoPoint(34.687831, 135.183818),
  GeoPoint(34.687860, 135.183758),
  GeoPoint(34.688016, 135.183593),
  GeoPoint(34.688103, 135.183583),
  GeoPoint(34.688441, 135.184083),
  GeoPoint(34.688556, 135.184284),
  GeoPoint(34.688821, 135.184808),
  GeoPoint(34.689366, 135.186039),
  GeoPoint(34.689663, 135.186628),
  GeoPoint(34.689730, 135.186757),
  GeoPoint(34.690387, 135.188290),
  GeoPoint(34.690520, 135.188541),
  GeoPoint(34.691171, 135.187985),
  GeoPoint(34.691755, 135.187529),
  GeoPoint(34.692065, 135.187258),
  GeoPoint(34.692495, 135.186929),
  GeoPoint(34.693079, 135.186718),
  GeoPoint(34.693942, 135.186357),
  GeoPoint(34.696055, 135.190265),
  GeoPoint(34.696502, 135.191149),
  GeoPoint(34.697008, 135.191942),
  GeoPoint(34.697510, 135.191658),
  GeoPoint(34.698700, 135.191028),
  GeoPoint(34.699443, 135.190653),
  GeoPoint(34.699294, 135.190285),
  GeoPoint(34.699000, 135.189568),
  GeoPoint(34.699332, 135.189389),
  GeoPoint(34.699449, 135.189374),
  GeoPoint(34.699577, 135.189393),
  GeoPoint(34.699729, 135.189337),
  GeoPoint(34.699736, 135.189281),
  GeoPoint(34.700163, 135.188895),
  GeoPoint(34.700485, 135.188722),
  GeoPoint(34.700604, 135.188623),
  GeoPoint(34.700799, 135.188691),
  GeoPoint(34.700891, 135.188784),
  GeoPoint(34.701074, 135.188692),
  GeoPoint(34.701212, 135.188687),
  GeoPoint(34.701443, 135.188832),
  GeoPoint(34.701529, 135.188806),
  GeoPoint(34.701556, 135.188770),
  GeoPoint(34.701690, 135.188445),
  GeoPoint(34.701698, 135.188257),
  GeoPoint(34.701789, 135.188072),
];
