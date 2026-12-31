import 'package:flutter/foundation.dart';

import '../map/geo_point.dart';
import 'drive_fix.dart';
import 'recorded_drive.dart';

/// What came of a tap on "Stop here".
enum StopMark { marked, alreadyMarked, notStanding }

/// Makes a [RecordedDrive] from the phone's positions while the bus drives
/// (vehicle-app#259). The first and the last stop come by themselves.
class DriveRecorder extends ChangeNotifier {
  DriveRecorder({required DateTime Function() clock}) : _clock = clock, startedAt = clock();

  final DateTime Function() _clock;
  final DateTime startedAt;

  /// Positions less accurate than this are left out (m).
  static const worstAccuracy = 30.0;

  /// The points of the line are at least this far apart (m); where Android
  /// gives no speed, farther, as a standing phone wanders.
  static const _apart = 5.0;
  static const _apartNoSpeed = 15.0;

  /// Two stops are at least this far apart along the way (m). It also keeps a
  /// tap shortly before the end from making two stops of the last one.
  static const stopsApart = 50.0;

  /// A shorter drive is no drive (m).
  static const shortest = 200.0;

  final List<GeoPoint> _points = [];
  final List<Duration> _times = [];
  final List<int> _stops = [];
  double _metres = 0;

  /// How far along the way the last stop is.
  double _stopAt = 0;
  DriveFix? _last;

  /// Since when the bus stands; null while it drives or the speed is unknown.
  DateTime? _standsSince;

  double get metres => _metres;
  int get stopCount => _stops.length;
  Duration get since => _clock().difference(startedAt);

  /// How long the bus has not moved on.
  Duration get rests => _points.isEmpty ? since : since - _times.last;

  /// Positions come now.
  bool get located => _last != null && _clock().difference(_last!.time).abs() < fixFresh;

  /// The bus drives, as far as the phone can tell.
  bool get drives => located && (_last!.speedKmh ?? 0) >= standingKmh;

  void add(DriveFix fix) {
    if ((fix.accuracy ?? 0) > worstAccuracy) return;
    _last = fix;
    final kmh = fix.speedKmh;
    _standsSince = kmh == null || kmh >= standingKmh ? null : _standsSince ?? fix.time;
    if (_points.isEmpty) {
      _addPoint(fix);
      _stops.add(0);
    } else {
      final speed = fix.speedKmh;
      final moved = metresApart(_points.last, fix.point);
      if (speed == null ? moved >= _apartNoSpeed : speed >= standingKmh / 2 && moved >= _apart) _addPoint(fix);
    }
    notifyListeners();
  }

  void _addPoint(DriveFix fix, {DateTime? at}) {
    if (_points.isNotEmpty) _metres += metresApart(_points.last, fix.point);
    _points.add(fix.point);
    final t = (at ?? fix.time).difference(startedAt);
    // The clock may be set back on the way.
    _times.add(_times.isNotEmpty && t < _times.last ? _times.last : t);
  }

  StopMark stopHere() {
    final last = _last;
    if (last == null || !located || drives) return StopMark.notStanding;
    if (_metres + metresApart(_points.last, last.point) - _stopAt < stopsApart) return StopMark.alreadyMarked;
    if (metresApart(_points.last, last.point) > 1) {
      // The time of the stop is when the bus came, not when it was tapped.
      _addPoint(last, at: _standsSince);
    }
    _stops.add(_points.length - 1);
    _stopAt = _metres;
    notifyListeners();
    return StopMark.marked;
  }

  /// The drive up to now; null while it is too short.
  RecordedDrive? drive() {
    if (_metres < shortest) return null;
    final stops = [..._stops];
    final end = _points.length - 1;
    // Marked just before the end: that is the last stop.
    if (stops.length > 1 && _metres - _stopAt < stopsApart) stops.removeLast();
    stops.add(end);
    return RecordedDrive(
      id: '${startedAt.millisecondsSinceEpoch}',
      recordedAt: startedAt,
      points: [..._points],
      times: [..._times],
      stops: [for (final i in stops) RecordedStop(index: i)],
    );
  }
}
