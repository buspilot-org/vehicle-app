import 'dart:convert';
import 'dart:io';

import 'package:buspilot_vehicle/src/test_drive/drive_fix.dart';
import 'package:buspilot_vehicle/src/test_drive/drive_recorder.dart';
import 'package:buspilot_vehicle/src/test_drive/drive_store.dart';
import 'package:buspilot_vehicle/src/test_drive/recorded_drive.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/drive_fakes.dart';

/// Recording a drive with its stops, and keeping it (vehicle-app#259).
/// A full phone: nothing new can be written.
class _FullStore extends DriveStore {
  _FullStore(super.root);
  @override
  Future<void> save(RecordedDrive d) async => throw const FileSystemException('no space');
}

void main() {
  test('a stop has the time the bus came to it, not that of the tap', () {
    final d = recordedOutAndBack();
    // 8 s at the first stop, 30 s of driving, then 20 s standing before the tap.
    expect(d.times[d.stops[1].index].inSeconds, inInclusiveRange(37, 41));
  });

  test('the first and the last stop come by themselves, the marked ones between', () {
    final d = recordedOutAndBack();
    expect(d.stops, hasLength(4));
    expect(d.stops.first.index, 0);
    expect(d.stops.last.index, d.points.length - 1);
    expect(metresApart(d.points[d.stops[1].index], place(300, 0)), lessThan(12));
    expect(metresApart(d.points[d.stops[2].index], place(600, 300)), lessThan(12));
    expect(d.metres, closeTo(1800, 120));
  });

  test('a standing phone draws no line', () {
    final bus = FakeBus(DateTime(2026, 12, 31, 9))..noise = 12;
    final r = DriveRecorder(clock: () => bus.now);
    bus.stand(300, r.add);
    expect(r.metres, 0);
    expect(r.drive(), isNull, reason: 'too short');
  });

  test('no stop while driving, none twice, and none without a position', () {
    final bus = FakeBus(DateTime(2026, 12, 31, 9));
    final r = DriveRecorder(clock: () => bus.now);
    expect(r.stopHere(), StopMark.notStanding);
    bus.stand(3, r.add);
    expect(r.stopHere(), StopMark.alreadyMarked, reason: 'the first stop');
    bus.driveTo(300, 0, r.add);
    expect(r.drives, isTrue);
    expect(r.stopHere(), StopMark.notStanding);
    bus.stand(3, r.add);
    expect(r.stopHere(), StopMark.marked);
    expect(r.stopHere(), StopMark.alreadyMarked);
    bus.driveTo(600, 0, r.add);
    bus.stand(1, r.add);
    bus.now = bus.now.add(const Duration(seconds: 30));
    expect(r.located, isFalse);
    expect(r.stopHere(), StopMark.notStanding);
  });

  test('a stop marked right at the end is the last one', () {
    final bus = FakeBus(DateTime(2026, 12, 31, 9));
    final r = DriveRecorder(clock: () => bus.now);
    bus.driveTo(400, 0, r.add);
    bus.stand(3, r.add);
    expect(r.stopHere(), StopMark.marked);
    bus.driveTo(420, 0, r.add, kmh: 10);
    expect(r.drive()!.stops, hasLength(2));
  });

  test('vague positions are left out', () {
    final bus = FakeBus(DateTime(2026, 12, 31, 9));
    final r = DriveRecorder(clock: () => bus.now);
    r.add(DriveFix(point: place(0, 0), time: bus.now, accuracy: 200));
    expect(r.located, isFalse);
  });

  test('written and read again, with names', () {
    final d = recordedOutAndBack().renamed(' Round trip ').stopRenamed(1, 'Bakery').stopRenamed(2, '  ');
    final j = jsonDecode(jsonEncode(d.toJson())) as Map<String, Object?>;
    final r = RecordedDrive.fromJson(j);
    expect(r.name, 'Round trip');
    expect([for (final s in r.stops) s.name], [null, 'Bakery', null, null]);
    expect(r.points, d.points);
    expect(r.duration, d.duration);
    expect(r.recordedAt, d.recordedAt);
    expect(() => RecordedDrive.fromJson({...j, 'ms': [0]}), throwsFormatException);
  });

  group('on the phone', () {
    late Directory root;
    late DriveStore store;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('drives');
      store = DriveStore(() async => root);
    });
    tearDown(() => root.delete(recursive: true));

    test('kept, there after a restart, and deleted', () async {
      expect(await store.load(), isEmpty);
      final d = recordedOutAndBack();
      await store.save(d);
      expect((await DriveStore(() async => root).load()).single.points, d.points);
      await store.delete(d.id);
      expect(await store.load(), isEmpty);
    });

    test('a recording that was cut off is kept up to there', () async {
      final d = recordedOutAndBack();
      await store.saveDraft(d);
      expect((await store.load()).single.id, d.id);
      expect((await store.load()).single.id, d.id);
    });

    test('a draft left over does not replace the whole drive', () async {
      final d = recordedOutAndBack().renamed('Whole');
      await store.save(d);
      await store.saveDraft(d.renamed(null));
      expect((await store.load()).single.name, 'Whole');
    });

    test('a full phone: the drive cut off and the others are still there', () async {
      final d = recordedOutAndBack();
      final j = d.toJson();
      await store.save(RecordedDrive.fromJson({...j, 'id': 'other'}));
      await store.saveDraft(d);
      final full = _FullStore(() async => root);
      expect([for (final o in await full.load()) o.id], unorderedEquals([d.id, 'other']));
      expect(File('${root.path}/test_drives/draft.json').existsSync(), isFalse, reason: 'the next recording does not replace it');
    });

    test('a file that cannot be read hides no others', () async {
      await store.save(recordedOutAndBack());
      File('${root.path}/test_drives/broken.json').writeAsStringSync('{');
      expect(await store.load(), hasLength(1));
    });
  });
}
