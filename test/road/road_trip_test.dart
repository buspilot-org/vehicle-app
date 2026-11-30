import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/road_fakes.dart';

void main() {
  final t0 = DateTime(2026, 11, 30, 7, 40);

  group('RoadTrip.fromLiveJson', () {
    test('reads the trip, sorts the stops and names it by the headsign', () {
      final trip = RoadTrip.fromLiveJson({
        'v': 1,
        'route': {
          'name': {'ja': '朝便A', 'en': 'Morning A'},
          'shortName': 'A',
        },
        'trip': {
          'id': 't1',
          'status': 'active',
          'headsign': {'ja': '学校', 'en': 'School'},
          'delayS': 150,
          'stale': false,
          'offRoute': true,
          'atStartStop': null,
          'scheduledStart': '2026-11-29T22:40:00.000Z',
          'stops': [
            {'sequence': 2, 'stop': null, 'state': 'approaching', 'eta': '2026-11-29T22:43:00.000Z'},
            {
              'sequence': 1,
              'stop': {
                'name': {'ja': '新神戸', 'en': 'Shin-Kobe'},
              },
              'state': 'departed',
              'unknown': 1,
            },
          ],
        },
      });
      expect(trip.id, 't1');
      expect(trip.active, isTrue);
      expect(trip.delayS, 150);
      expect(trip.offRoute, isTrue);
      expect(trip.atStartStop, isFalse);
      expect(trip.name, {'ja': '学校', 'en': 'School'});
      expect([for (final s in trip.stops) s.sequence], [1, 2]);
      expect(trip.stops.first.label('en'), 'Shin-Kobe');
      expect(trip.stops.first.reached, isTrue);
      expect(trip.stops.last.label('en'), '');
      expect(trip.stops.last.state, StopState.approaching);
      expect(trip.stops.last.eta, DateTime.utc(2026, 11, 29, 22, 43).toLocal());
    });

    test('a planned trip at its first stop, named by the route', () {
      final trip = RoadTrip.fromLiveJson({
        'route': {
          'name': {'en': 'Morning A'},
          'shortName': '',
        },
        'trip': {
          'id': 't2',
          'status': 'planned',
          'atStartStop': {'sequence': 1, 'since': '2026-11-29T22:35:00.000Z'},
          'stops': [],
        },
      });
      expect(trip.atStartStop, isTrue);
      expect(trip.atStartStopSince, DateTime.utc(2026, 11, 29, 22, 35).toLocal());
      expect(trip.name, {'en': 'Morning A'});
    });

    test('no trip object is a format error', () {
      expect(() => RoadTrip.fromLiveJson({'v': 1}), throwsFormatException);
    });
  });

  group('RoadView', () {
    test('driving: the ring fills on the way to the next stop, the bus moves on the strip', () {
      // Left stop 2 (index 1) at 7:42:30, stop 3 is due at 7:44.
      final trip = demoTrip(reached: 2);
      final early = RoadView.of(trip, t0.add(const Duration(minutes: 2, seconds: 30)));
      final later = RoadView.of(trip, t0.add(const Duration(minutes: 3, seconds: 30)));
      expect(early.ring, RingMode.driving);
      expect(early.ringStop, trip.stops[2]);
      expect(early.fill, 0);
      expect(later.fill, greaterThan(0.5));
      expect(later.fill, lessThan(1));
      expect(early.busAt, greaterThan(1));
      expect(later.busAt, greaterThan(early.busAt));
      expect(later.busAt, lessThan(2));
      expect(later.stopsLeft, 3);
      expect(later.timing, RoadTiming.onTime);
    });

    test('approaching the next stop fills most of the ring', () {
      final base = demoTrip(reached: 2);
      final trip = RoadTrip(
        id: base.id,
        status: base.status,
        startedAt: base.startedAt,
        stops: [
          for (final s in base.stops)
            s.sequence == 3 ? RoadStop(sequence: 3, name: s.name, state: StopState.approaching, scheduledArrival: s.scheduledArrival) : s,
        ],
      );
      expect(RoadView.of(trip, t0.add(const Duration(minutes: 2, seconds: 31))).fill, greaterThanOrEqualTo(0.85));
    });

    test('at a stop before its departure time: wait, with the time to leave', () {
      final trip = demoTrip(reached: 3, standing: true, delayS: -200);
      final v = RoadView.of(trip, t0.add(const Duration(minutes: 4, seconds: 15)));
      expect(v.ring, RingMode.wait);
      expect(v.ringStop, trip.stops[2]);
      expect(v.leaveAt, t0.add(const Duration(minutes: 4, seconds: 30)));
      expect(v.fill, closeTo(0.5, 0.01));
      expect(v.busAt, 2);
      // The ring already says to wait.
      expect(v.timing, RoadTiming.none);
    });

    test('at a stop after its departure time: go when ready, full ring, no countdown', () {
      final trip = demoTrip(reached: 3, standing: true, delayS: 400);
      final v = RoadView.of(trip, t0.add(const Duration(minutes: 9)));
      expect(v.ring, RingMode.go);
      expect(v.fill, 1);
      expect(v.leaveAt, isNull);
      expect(v.timing, RoadTiming.late);
    });

    test('at the last stop', () {
      final trip = demoTrip(reached: 5, standing: true);
      final v = RoadView.of(trip, t0.add(const Duration(minutes: 9)));
      expect(v.ring, RingMode.lastStop);
      expect(v.stopsLeft, 0);
      expect(v.busAt, 4);
    });

    test('a planned trip waiting at its first stop', () {
      final trip = demoTrip(reached: 0, status: 'planned', atStartStop: true, delayS: null);
      final v = RoadView.of(trip, t0.subtract(const Duration(minutes: 1)));
      expect(v.ring, RingMode.wait);
      expect(v.ringStop, trip.stops.first);
      expect(v.leaveAt, t0.add(const Duration(seconds: 30)));
      // Since 7:37, leave at 7:40:30, now 7:39.
      expect(v.fill, closeTo(2 / 3.5, 0.01));
    });

    test('a planned trip before the bus reaches its first stop', () {
      final trip = demoTrip(reached: 0, status: 'planned', delayS: null);
      final v = RoadView.of(trip, t0.subtract(const Duration(minutes: 10)));
      expect(v.ring, RingMode.toFirstStop);
      expect(v.fill, 0);
      expect(v.leaveAt, t0.add(const Duration(seconds: 30)));
      expect(v.timing, RoadTiming.none);
    });

    test('timing: a minute or two either way is on time; nothing while the position is missing', () {
      RoadTiming timing({int? delay, bool stale = false, bool offRoute = false}) =>
          RoadView.of(demoTrip(delayS: delay, stale: stale, offRoute: offRoute), t0).timing;
      expect(timing(delay: 0), RoadTiming.onTime);
      expect(timing(delay: 90), RoadTiming.onTime);
      expect(timing(delay: -60), RoadTiming.onTime);
      expect(timing(delay: 121), RoadTiming.late);
      expect(timing(delay: -91), RoadTiming.early);
      expect(timing(delay: null), RoadTiming.none);
      expect(timing(delay: 600, stale: true), RoadTiming.none);
      expect(timing(delay: 600, offRoute: true), RoadTiming.none);
    });

    test('a trip without stops (a tour) still has a view', () {
      final v = RoadView.of(demoTrip(names: const []), t0);
      expect(v.ringStop, isNull);
      expect(v.stopsLeft, 0);
    });
  });

  group('StripLayout', () {
    List<String> names(int n) => [for (var i = 0; i < n; i++) 'Stop ${i + 1}'];
    const stop = StripSlotKind.stop;

    test('six stops or fewer: every stop as a dot', () {
      final l = StripLayout.of(RoadView.of(demoTrip(names: names(6), reached: 3), t0.add(const Duration(minutes: 5))));
      expect(l.slots, [for (var i = 0; i < 6; i++) StripSlot(stop, index: i)]);
      expect(l.nextSlot, 3);
      expect(l.doneCount, 0);
    });

    test('20 stops at the first stop: no done segment, four ahead, a gap and the final stop', () {
      final trip = demoTrip(names: names(20), reached: 0, status: 'planned', delayS: null, atStartStop: true);
      final l = StripLayout.of(RoadView.of(trip, t0));
      expect(l.slots, [
        for (var i = 0; i < 4; i++) StripSlot(stop, index: i),
        const StripSlot(StripSlotKind.gap, count: 15),
        const StripSlot(StripSlotKind.finalStop, index: 19),
      ]);
      expect(l.nextSlot, 0);
      expect(l.busSlot, 0);
    });

    test('20 stops, driving in the middle: the done stops collapse, the bus between them and the next stop', () {
      final trip = demoTrip(names: names(20), reached: 12);
      final l = StripLayout.of(RoadView.of(trip, t0.add(const Duration(minutes: 23, seconds: 30))));
      expect(l.slots, [
        const StripSlot(StripSlotKind.done, count: 12),
        for (var i = 12; i < 16; i++) StripSlot(stop, index: i),
        const StripSlot(StripSlotKind.gap, count: 3),
        const StripSlot(StripSlotKind.finalStop, index: 19),
      ]);
      expect(l.doneCount, 12);
      expect(l.nextSlot, 1);
      expect(l.busSlot, greaterThan(0));
      expect(l.busSlot, lessThan(1));
    });

    test('standing at a stop: the bus on its dot', () {
      final l = StripLayout.of(RoadView.of(demoTrip(names: names(20), reached: 9, standing: true), t0.add(const Duration(minutes: 16, seconds: 10))));
      expect(l.slots.first, const StripSlot(StripSlotKind.done, count: 8));
      expect(l.slots[1], const StripSlot(stop, index: 8));
      expect(l.busSlot, 1);
    });

    test('near the end: no gap; the final stop is one of the four ahead', () {
      final l = StripLayout.of(RoadView.of(demoTrip(names: names(20), reached: 16), t0.add(const Duration(minutes: 31))));
      expect(l.slots, [const StripSlot(StripSlotKind.done, count: 16), for (var i = 16; i < 20; i++) StripSlot(stop, index: i)]);
    });

    test('one stop between the window and the final stop: no gap marker', () {
      final l = StripLayout.of(RoadView.of(demoTrip(names: names(20), reached: 15), t0.add(const Duration(minutes: 29))));
      expect(l.slots.last, const StripSlot(StripSlotKind.finalStop, index: 19));
      expect(l.slots.where((s) => s.kind == StripSlotKind.gap), isEmpty);
    });

    test('40 stops at the last stop', () {
      final l = StripLayout.of(RoadView.of(demoTrip(names: names(40), reached: 40, standing: true), t0.add(const Duration(minutes: 79))));
      expect(l.slots, [const StripSlot(StripSlotKind.done, count: 39), const StripSlot(stop, index: 39)]);
      expect(l.busSlot, 1);
    });

    test('seven stops: the first windowed size', () {
      final l = StripLayout.of(RoadView.of(demoTrip(names: names(7), reached: 1), t0.add(const Duration(minutes: 1))));
      expect(l.slots, [
        const StripSlot(StripSlotKind.done, count: 1),
        for (var i = 1; i < 5; i++) StripSlot(stop, index: i),
        const StripSlot(StripSlotKind.gap, count: 1),
        const StripSlot(StripSlotKind.finalStop, index: 6),
      ]);
    });

    test('before the first stop on a long route', () {
      final l = StripLayout.of(RoadView.of(demoTrip(names: names(20), reached: 0, status: 'planned', delayS: null), t0.subtract(const Duration(minutes: 10))));
      expect(l.slots.first, const StripSlot(stop, index: 0));
      expect(l.doneCount, 0);
      expect(l.busSlot, 0);
    });

    test('past the final stop while driving (departed, not arrived): the last stop', () {
      final trip = demoTrip(names: names(20), reached: 20);
      final v = RoadView.of(trip, t0.add(const Duration(minutes: 45)));
      expect(v.ring, RingMode.lastStop);
      final l = StripLayout.of(v);
      expect(l.slots, [const StripSlot(StripSlotKind.done, count: 19), const StripSlot(stop, index: 19)]);
      expect(l.busSlot, 1);
    });

    test('a ring stop that is not one of the trip\'s stops: placed by the bus position', () {
      final trip = demoTrip(names: names(20), reached: 12);
      final v = RoadView.of(trip, t0.add(const Duration(minutes: 23, seconds: 30)));
      final copy = RoadView(
        trip: v.trip,
        ring: v.ring,
        ringStop: const RoadStop(sequence: 99),
        fill: v.fill,
        busAt: v.busAt,
        timing: v.timing,
        stopsLeft: v.stopsLeft,
      );
      expect(StripLayout.of(copy).slots, StripLayout.of(v).slots);
    });
  });
}
