import 'dart:async';

import 'package:buspilot_vehicle/src/car/car_positions.dart';
import 'package:buspilot_vehicle/src/car/car_tracking.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The car's side of the broker, driven by the test.
class FakeCarPositions implements CarPositions {
  final controller = StreamController<CarFix>.broadcast();
  bool? written = true;
  int checks = 0;
  bool closed = false;

  @override
  Stream<CarFix> get fixes => controller.stream;

  @override
  Future<bool?> isWritten() async {
    checks++;
    return written;
  }

  @override
  Future<void> close() async {
    closed = true;
    await controller.close();
  }
}

const _fix = CarFix(lat: 35.6852, lon: 139.7528, headingDeg: 90, speedKmh: 36);

// The car's own position on a car screen (vehicle-app#151).
void main() {
  late FakeCarPositions car;
  late List<Map<String, String>> sent;
  late DateTime now;
  late CarScreenTracking tracking;

  void setUpTracking(FakeAsync async) {
    car = FakeCarPositions();
    sent = [];
    now = DateTime.utc(2026, 12, 15, 1);
    tracking = CarScreenTracking(
      positions: () => car,
      client: MockClient((r) async {
        expect(r.method, 'POST');
        expect(r.url.toString(), 'https://engine.example/v1/positions');
        sent.add(Uri.splitQueryString(r.body));
        return http.Response('{"result":"ok"}', 200);
      }),
      clock: () => now,
    );
  }

  void advance(FakeAsync async, Duration d) {
    now = now.add(d);
    async.elapse(d);
  }

  test('OsmAnd form as the engine takes it: speed in knots, time in seconds', () {
    final body = Uri.splitQueryString(osmAndBody('bpv-0123456789abcdef', _fix, DateTime.utc(2026, 12, 15, 1)));
    expect(body['id'], 'bpv-0123456789abcdef');
    expect(double.parse(body['lat']!), closeTo(35.6852, 1e-7));
    expect(double.parse(body['lon']!), closeTo(139.7528, 1e-7));
    expect(body['timestamp'], '${DateTime.utc(2026, 12, 15, 1).millisecondsSinceEpoch ~/ 1000}');
    expect(double.parse(body['speed']!), closeTo(36 / 1.852, 0.01));
    expect(body['bearing'], '90.0');
  });

  test('driving: the latest position every 10 s, with the shift device ID', () {
    fakeAsync((async) {
      setUpTracking(async);
      tracking.start(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-0123456789abcdef');
      async.flushMicrotasks();
      expect(tracking.running, isTrue);
      car.controller.add(_fix);
      advance(async, const Duration(seconds: 10));
      expect(sent, hasLength(1));
      expect(sent.single['id'], 'bpv-0123456789abcdef');
      car.controller.add(const CarFix(lat: 35.686, lon: 139.753, headingDeg: 45, speedKmh: 20));
      advance(async, const Duration(seconds: 10));
      expect(sent, hasLength(2));
      expect(sent.last['bearing'], '45.0');
      expect(tracking.silent, isFalse);
      // Only while the car drives does the broker stay unasked.
      expect(car.checks, 0);
    });
  });

  test('standing still: the same position again with the current time while the car still writes it', () {
    fakeAsync((async) {
      setUpTracking(async);
      tracking.start(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-0123456789abcdef');
      async.flushMicrotasks();
      car.controller.add(_fix);
      for (var i = 0; i < 12; i++) {
        advance(async, const Duration(seconds: 10));
      }
      expect(sent, hasLength(12));
      expect(sent.map((p) => p['timestamp']).toSet(), hasLength(12));
      expect(tracking.silent, isFalse);
      // Asked now and then, not every time.
      expect(car.checks, inInclusiveRange(2, 5));
    });
  });

  test('the car sends nothing: nothing is sent, said calmly; back as soon as it sends', () {
    fakeAsync((async) {
      setUpTracking(async);
      var changes = 0;
      tracking.changes.addListener(() => changes++);
      tracking.start(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-0123456789abcdef');
      async.flushMicrotasks();
      car.controller.add(_fix);
      advance(async, const Duration(seconds: 10));
      expect(sent, hasLength(1));
      // The feeder stops: the broker keeps the old value, nothing writes it.
      car.written = false;
      for (var i = 0; i < 10; i++) {
        advance(async, const Duration(seconds: 10));
      }
      expect(tracking.silent, isTrue);
      final before = sent.length;
      advance(async, const Duration(seconds: 60));
      expect(sent.length, before, reason: 'no old position sent as new');
      final changesBefore = changes;
      car.written = true;
      car.controller.add(_fix);
      advance(async, const Duration(seconds: 10));
      expect(tracking.silent, isFalse);
      expect(changes, greaterThan(changesBefore));
      expect(sent.length, before + 1);
    });
  });

  test('no broker at all: silent, nothing sent', () {
    fakeAsync((async) {
      setUpTracking(async);
      car.written = null;
      tracking.start(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-0123456789abcdef');
      advance(async, const Duration(seconds: 30));
      expect(tracking.silent, isTrue);
      expect(sent, isEmpty);
    });
  });

  test('stop closes the connection to the car; start again with the same values does not restart', () {
    fakeAsync((async) {
      setUpTracking(async);
      tracking.start(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-0123456789abcdef');
      async.flushMicrotasks();
      final first = car;
      tracking.start(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-0123456789abcdef');
      async.flushMicrotasks();
      expect(first.closed, isFalse);
      tracking.stop();
      async.flushMicrotasks();
      expect(first.closed, isTrue);
      expect(tracking.running, isFalse);
      expect(tracking.silent, isFalse);
    });
  });
}
