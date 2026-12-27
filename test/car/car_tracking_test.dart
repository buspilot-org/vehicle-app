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

  void startTracking(FakeAsync async) {
    tracking.start(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-0123456789abcdef');
    async.flushMicrotasks();
  }

  test('driving: the latest position every 10 s, with the shift device ID', () {
    fakeAsync((async) {
      setUpTracking(async);
      startTracking(async);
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
    });
  });

  test('standing still: the same position again with the current time while the car still writes it', () {
    fakeAsync((async) {
      setUpTracking(async);
      startTracking(async);
      car.controller.add(_fix);
      for (var i = 0; i < 12; i++) {
        advance(async, const Duration(seconds: 10));
      }
      expect(sent, hasLength(12));
      expect(sent.map((p) => p['timestamp']).toSet(), hasLength(12));
      expect(tracking.silent, isFalse);
    });
  });

  test('the position stops being written: nothing more is sent from the next tick on, said calmly; back when it is written again', () {
    fakeAsync((async) {
      setUpTracking(async);
      var changes = 0;
      tracking.changes.addListener(() => changes++);
      startTracking(async);
      car.controller.add(_fix);
      advance(async, const Duration(seconds: 10));
      expect(sent, hasLength(1));
      car.written = false;
      advance(async, const Duration(seconds: 10));
      expect(sent, hasLength(1), reason: 'no old position sent as new');
      expect(tracking.silent, isTrue);
      final changesBefore = changes;
      car.written = true;
      advance(async, const Duration(seconds: 10));
      expect(tracking.silent, isFalse);
      expect(changes, greaterThan(changesBefore));
      expect(sent, hasLength(2));
    });
  });

  test('other signals keep coming with a frozen position: still not sent (vehicle-app#151 review)', () {
    fakeAsync((async) {
      setUpTracking(async);
      startTracking(async);
      car.written = false;
      for (var i = 0; i < 6; i++) {
        // The broker passes on the old position with each speed or door change.
        car.controller.add(_fix);
        advance(async, const Duration(seconds: 10));
      }
      expect(sent, isEmpty);
      expect(tracking.silent, isTrue);
    });
  });

  test('the stored value right after start is not sent unless the car writes it', () {
    fakeAsync((async) {
      setUpTracking(async);
      car.written = false;
      startTracking(async);
      expect(tracking.silent, isTrue, reason: 'nothing seen yet');
      car.controller.add(_fix);
      advance(async, const Duration(seconds: 10));
      expect(sent, isEmpty);
    });
  });

  test('written but no position has come (the subscription fails): silent, nothing sent', () {
    fakeAsync((async) {
      setUpTracking(async);
      startTracking(async);
      advance(async, const Duration(seconds: 30));
      expect(tracking.silent, isTrue);
      expect(sent, isEmpty);
    });
  });

  test('no broker, or the check fails: silent, nothing sent', () {
    fakeAsync((async) {
      setUpTracking(async);
      car.written = null;
      startTracking(async);
      car.controller.add(_fix);
      advance(async, const Duration(seconds: 30));
      expect(tracking.silent, isTrue);
      expect(sent, isEmpty);
    });
  });

  // The map on this screen (vehicle-app#245).
  test('the position for the map: the car\'s own, once a second, null while the car is silent', () {
    fakeAsync((async) {
      setUpTracking(async);
      final shown = <double?>[];
      tracking.position.addListener(() => shown.add(tracking.position.value?.lat));
      startTracking(async);
      car.controller.add(_fix);
      advance(async, const Duration(seconds: 5));
      expect(shown, isEmpty, reason: 'may be an old value until the car is seen writing');
      advance(async, const Duration(seconds: 5));
      expect(shown, [_fix.lat]);
      shown.clear();
      // 10 a second for 3 s.
      for (var i = 1; i <= 30; i++) {
        advance(async, const Duration(milliseconds: 100));
        car.controller.add(CarFix(lat: 35 + i / 100, lon: 139.75, headingDeg: 0, speedKmh: 40));
        async.flushMicrotasks();
      }
      expect(shown, [35.09, 35.18, 35.27]);
      // The last one before it stands still, though it came too soon.
      advance(async, const Duration(seconds: 7));
      expect(shown.last, 35.3);
      car.written = false;
      advance(async, const Duration(seconds: 10));
      expect(shown.last, isNull);
      car.controller.add(_fix);
      advance(async, const Duration(seconds: 2));
      expect(tracking.position.value, isNull, reason: 'frozen values of a silent car');
      car.written = true;
      advance(async, const Duration(seconds: 10));
      expect(tracking.position.value, isNotNull);
      tracking.stop();
      async.flushMicrotasks();
      expect(tracking.position.value, isNull);
    });
  });

  test('says when the engine has taken a position, not when it refused or could not be reached', () {
    fakeAsync((async) {
      var status = 200;
      car = FakeCarPositions();
      tracking = CarScreenTracking(
        positions: () => car,
        client: MockClient((r) async => status == 0 ? throw http.ClientException('offline') : http.Response('', status)),
      );
      var taken = 0;
      tracking.sent.addListener(() => taken++);
      startTracking(async);
      car.controller.add(_fix);
      async.elapse(const Duration(seconds: 10));
      expect(taken, 1);
      status = 503;
      async.elapse(const Duration(seconds: 10));
      status = 0;
      async.elapse(const Duration(seconds: 10));
      expect(taken, 1);
    });
  });

  test('a wrong broker address: the shift still starts, the car is silent', () {
    fakeAsync((async) {
      sent = [];
      tracking = CarScreenTracking(positions: () => throw const FormatException('host:abc'), client: MockClient((r) async => http.Response('', 200)));
      bool? ok;
      tracking.start(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-0123456789abcdef').then((v) => ok = v);
      async.flushMicrotasks();
      expect(ok, isTrue);
      async.elapse(const Duration(seconds: 20));
      expect(tracking.silent, isTrue);
      expect(tracking.running, isTrue);
    });
  });

  test('stop closes the connection to the car; start again with the same values does not restart; another device ID does', () {
    fakeAsync((async) {
      setUpTracking(async);
      var made = 0;
      tracking = CarScreenTracking(
        positions: () {
          made++;
          return car = FakeCarPositions();
        },
        client: MockClient((r) async => http.Response('', 200)),
      );
      startTracking(async);
      final first = car;
      startTracking(async);
      expect(made, 1);
      expect(first.closed, isFalse);
      tracking.start(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-fedcba9876543210');
      async.flushMicrotasks();
      expect(made, 2);
      expect(first.closed, isTrue);
      tracking.stop();
      async.flushMicrotasks();
      expect(car.closed, isTrue);
      expect(tracking.running, isFalse);
      expect(tracking.silent, isFalse);
    });
  });

  test('overlapping starts make one connection', () {
    fakeAsync((async) {
      setUpTracking(async);
      var made = 0;
      tracking = CarScreenTracking(
        positions: () {
          made++;
          return FakeCarPositions();
        },
        client: MockClient((r) async => http.Response('', 200)),
      );
      tracking.start(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-0123456789abcdef');
      tracking.resume(serverUrl: 'https://engine.example/v1/positions', deviceId: 'bpv-0123456789abcdef');
      async.flushMicrotasks();
      expect(made, 1);
    });
  });
}
