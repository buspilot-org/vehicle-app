import 'dart:async';

import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:buspilot_vehicle/src/test_drive/drive_fix.dart';
import 'package:buspilot_vehicle/src/test_drive/recorded_drive.dart';
import 'package:buspilot_vehicle/src/test_drive/test_drive.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/drive_fakes.dart';

/// A recorded drive, driven again or played (vehicle-app#259).
void main() {
  late RecordedDrive drive;
  late FakeBus bus;
  late StreamController<DriveFix> positions;

  setUp(() {
    drive = recordedOutAndBack();
    bus = FakeBus(DateTime(2026, 12, 31, 14))..noise = 4;
    positions = StreamController(sync: true);
  });

  TestDrive driven() {
    final t = TestDrive.driven(drive, positions.stream, clock: () => bus.now);
    addTearDown(t.dispose);
    return t;
  }

  Future<RoadTrip> tripOf(TestDrive t) async => (await t.trip(t.tripId))!;
  Future<List<StopState>> states(TestDrive t) async => [for (final s in (await tripOf(t)).stops) s.state];

  test('driven again: each stop in its turn, also where the way back passes the first one', () async {
    final t = driven();
    var trip = await tripOf(t);
    expect(trip.status, 'planned');
    expect(RoadView.of(trip, bus.now).ring, RingMode.toFirstStop);
    expect((await t.check('', 'en')).tripStatus, 'due');

    bus.stand(8, positions.add);
    trip = await tripOf(t);
    expect(trip.atStartStop, isTrue);
    expect(RoadView.of(trip, bus.now).ring, RingMode.go);

    bus.driveTo(200, 0, positions.add);
    trip = await tripOf(t);
    expect(trip.active, isTrue);
    expect(trip.bus, isNotNull);
    expect(t.drives, isTrue);
    expect(RoadView.of(trip, bus.now).ringStop!.sequence, 2);

    bus.driveTo(300, 0, positions.add);
    bus.stand(20, positions.add);
    expect(await states(t), [StopState.departed, StopState.arrived, StopState.upcoming, StopState.upcoming]);
    expect(t.drives, isFalse);

    bus.driveTo(600, 0, positions.add);
    bus.driveTo(600, 300, positions.add);
    bus.stand(5, positions.add);
    expect((await states(t))[2], StopState.arrived);

    bus.driveTo(600, 0, positions.add);
    // Past the first marked stop again: not that one's turn.
    bus.driveTo(300, 0, positions.add);
    bus.stand(5, positions.add);
    trip = await tripOf(t);
    expect(trip.stops[3].state, StopState.upcoming);
    expect(RoadView.of(trip, bus.now).ringStop!.sequence, 4);

    bus.driveTo(0, 0, positions.add);
    bus.stand(5, positions.add);
    expect(t.finished, isTrue);
    expect(RoadView.of(await tripOf(t), bus.now).ring, RingMode.lastStop);
  });

  test('with other GPS noise, too: no stop is missed or comes early', () async {
    final missed = <String>[];
    // The last two need [TripFollower]'s rule for standing at the next stop.
    for (final seed in [for (var i = 0; i < 300; i++) i, 639, 750]) {
      final bus = FakeBus(DateTime(2026, 12, 31, 14), seed: seed + 1000)..noise = 4;
      final positions = StreamController<DriveFix>(sync: true);
      final t = TestDrive.driven(recordedOutAndBack(noise: 4, seed: seed), positions.stream, clock: () => bus.now);
      final arrived = <int>[];
      final checks = <Future<void>>[];
      bus.outAndBack(positions.add, atStop: () => checks.add(states(t).then((s) => arrived.add(s.lastIndexOf(StopState.arrived)))));
      await Future.wait(checks);
      if ('$arrived' != '[1, 2]' || !t.finished) missed.add('$seed: $arrived ${t.finished}');
      t.dispose();
    }
    expect(missed, isEmpty);
  });

  test('the recorded times are the plan, and a late start moves what is expected', () async {
    final t = driven();
    bus.stand(8, positions.add);
    bus.driveTo(300, 0, positions.add, kmh: 9);
    bus.stand(5, positions.add);
    final trip = await tripOf(t);
    final started = trip.startedAt!;
    expect(trip.stops[1].scheduledArrival!.difference(started).inSeconds, inInclusiveRange(20, 35));
    expect(trip.stops[1].arrivedAt!.isAfter(trip.stops[1].scheduledArrival!), isTrue);
    expect(trip.stops[2].eta!.isAfter(trip.stops[2].scheduledArrival!), isTrue);
    expect(trip.stops.every((s) => s.scheduledDeparture == null), isTrue, reason: 'nothing to wait for');
  });

  test('forgotten after 30 minutes without moving, and only then', () {
    fakeAsync((time) {
      final start = DateTime(2026, 12, 31, 14);
      final t = TestDrive.driven(drive, positions.stream, clock: () => start.add(time.elapsed));
      void at(double x) => positions.add(DriveFix(point: place(x, 0), time: start.add(time.elapsed), accuracy: 5, speedKmh: 0));
      at(0);
      time.elapse(const Duration(minutes: 29));
      at(100);
      time.elapse(const Duration(minutes: 29));
      at(103);
      expect(t.forgotten, isFalse);
      time.elapse(const Duration(minutes: 2));
      expect(t.forgotten, isTrue);
      expect(positions.hasListener, isFalse, reason: 'the position is not used on and on');
      t.dispose();
    });
  });

  test('off the route and back', () async {
    final t = driven();
    bus.stand(3, positions.add);
    bus.driveTo(200, 0, positions.add);
    bus.driveTo(200, -200, positions.add);
    var trip = await tripOf(t);
    expect(trip.offRoute, isTrue);
    expect(trip.bus, isNull);
    bus.driveTo(200, 0, positions.add);
    bus.driveTo(300, 0, positions.add);
    trip = await tripOf(t);
    expect(trip.offRoute, isFalse);
    expect(trip.stops[2].state, StopState.upcoming);
  });

  test('no position for a while: said as on a real trip', () async {
    final t = driven();
    bus.stand(3, positions.add);
    bus.driveTo(200, 0, positions.add);
    bus.now = bus.now.add(const Duration(minutes: 3));
    expect((await tripOf(t)).stale, isTrue);
    expect(t.drives, isFalse);
  });

  test('started somewhere on the way: the first stop comes first', () async {
    final t = driven();
    bus.x = 300;
    bus.driveTo(600, 0, positions.add);
    expect((await tripOf(t)).status, 'planned');
  });

  test('played by itself: every stop, in about the time it took', () {
    fakeAsync((async) {
      final start = DateTime(2026, 12, 31, 14);
      final t = TestDrive.played(drive, clock: () => start.add(async.elapsed));
      final arrivals = <int, Duration>{};
      t.addListener(() {
        t.trip(t.tripId).then((trip) {
          for (final s in trip!.stops) {
            if (s.state == StopState.arrived) arrivals.putIfAbsent(s.sequence, () => async.elapsed);
          }
        });
        async.flushMicrotasks();
      });
      expect(t.drives, isFalse, reason: 'the phone lies on a table');
      async.elapse(drive.duration + const Duration(minutes: 1));
      expect(t.finished, isTrue);
      expect(arrivals.keys, [1, 2, 3, 4]);
      expect(arrivals[4]!, lessThan(drive.duration + const Duration(seconds: 30)));
      expect(async.periodicTimerCount, 0, reason: 'nothing goes on after the last stop');
      t.dispose();
    });
  });

  test('a long wait is short when played', () {
    final bus = FakeBus(DateTime(2026, 12, 31, 9));
    final fixes = <DriveFix>[];
    bus.driveTo(300, 0, fixes.add);
    bus.stand(600, fixes.add);
    bus.driveTo(600, 0, fixes.add);
    final long = RecordedDrive(
      id: '1',
      recordedAt: bus.now,
      points: [for (final f in fixes) if (f.speedKmh! > 0) f.point],
      times: [for (final f in fixes) if (f.speedKmh! > 0) f.time.difference(DateTime(2026, 12, 31, 9))],
      stops: const [RecordedStop(index: 0), RecordedStop(index: 59)],
    );
    fakeAsync((async) {
      final t = TestDrive.played(long, clock: () => DateTime(2026).add(async.elapsed));
      async.elapse(const Duration(minutes: 2));
      expect(t.finished, isTrue);
      t.dispose();
    });
  });
}
