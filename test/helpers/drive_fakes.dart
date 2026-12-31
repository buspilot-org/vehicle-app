import 'dart:io';
import 'dart:math' as math;

import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/test_drive/drive_fix.dart';
import 'package:buspilot_vehicle/src/test_drive/drive_recorder.dart';
import 'package:buspilot_vehicle/src/test_drive/drive_store.dart';
import 'package:buspilot_vehicle/src/test_drive/recorded_drive.dart';

/// A made-up place, and metres east and north of it.
GeoPoint place(double east, double north) => GeoPoint(35 + north / 111320, 135 + east / (111320 * math.cos(35 * math.pi / 180)));

/// A bus on straight ways between corners, one position a second.
class FakeBus {
  FakeBus(this.now, {int seed = 1}) : _random = math.Random(seed);

  DateTime now;
  double x = 0, y = 0;
  final math.Random _random;

  /// How far the positions are off (m), about. As with a real receiver the
  /// error drifts over some 20 seconds, with a jitter of a metre on top.
  double noise = 0;
  double _offX = 0, _offY = 0;

  double _drift(double off) => off * 0.95 + (_random.nextDouble() - 0.5) * noise * 1.1;
  double get _jitter => noise == 0 ? 0 : (_random.nextDouble() - 0.5) * 2;

  DriveFix fix(double kmh) {
    _offX = _drift(_offX);
    _offY = _drift(_offY);
    return DriveFix(point: place(x + _offX + _jitter, y + _offY + _jitter), time: now, accuracy: 5, speedKmh: kmh);
  }

  void driveTo(double toX, double toY, void Function(DriveFix) add, {double kmh = 36}) {
    final way = math.sqrt((toX - x) * (toX - x) + (toY - y) * (toY - y));
    final steps = (way / (kmh / 3.6)).ceil();
    final dx = (toX - x) / steps, dy = (toY - y) / steps;
    for (var i = 0; i < steps; i++) {
      x += dx;
      y += dy;
      now = now.add(const Duration(seconds: 1));
      add(fix(kmh));
    }
  }

  void stand(int seconds, void Function(DriveFix) add) {
    for (var i = 0; i < seconds; i++) {
      now = now.add(const Duration(seconds: 1));
      add(fix(0));
    }
  }

  /// 600 m east with a stop at 300 m, 300 m north with a stop, and the same
  /// way back to the start: past the first marked stop again.
  void outAndBack(void Function(DriveFix) add, {void Function()? atStop, void Function(int leg)? leg}) {
    stand(8, add);
    for (final (i, (toX, toY, stop)) in const [(300.0, 0.0, true), (600.0, 0.0, false), (600.0, 300.0, true), (600.0, 0.0, false), (0.0, 0.0, false)].indexed) {
      driveTo(toX, toY, add);
      if (stop) {
        stand(20, add);
        atStop?.call();
      }
      leg?.call(i);
    }
    stand(8, add);
  }
}

/// [FakeBus.outAndBack], recorded: four stops, 1.8 km.
RecordedDrive recordedOutAndBack({double noise = 3, int seed = 1}) {
  final bus = FakeBus(DateTime(2026, 12, 31, 9), seed: seed)..noise = noise;
  final r = DriveRecorder(clock: () => bus.now);
  bus.outAndBack(r.add, atStop: () => r.stopHere());
  final d = r.drive()!;
  r.dispose();
  return d;
}

/// In memory; widget tests cannot wait for files.
class FakeDriveStore implements DriveStore {
  final Map<String, RecordedDrive> kept = {};
  RecordedDrive? draft;
  bool full = false;
  int loads = 0;

  void _write() {
    if (full) throw const FileSystemException('no space');
  }

  @override
  Future<List<RecordedDrive>> load() async {
    loads++;
    if (draft case final d?) kept.putIfAbsent(d.id, () => d);
    draft = null;
    return [...kept.values];
  }

  @override
  Future<void> save(RecordedDrive d) async {
    _write();
    kept[d.id] = d;
  }

  @override
  Future<void> saveDraft(RecordedDrive d) async {
    _write();
    draft = d;
  }

  @override
  Future<void> forgetDraft() async => draft = null;
  @override
  Future<void> delete(String id) async => kept.remove(id);
}
