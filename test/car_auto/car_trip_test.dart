import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/car_auto/car_trip.dart';
import 'package:buspilot_vehicle/src/check/system_check.dart' show EngineCheckException;
import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_trip.dart';
import 'package:buspilot_vehicle/src/test_drive/recorded_drive.dart';
import 'package:buspilot_vehicle/src/test_drive/test_drive.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

/// What the car's screen is told (Android Auto, vehicle-app#255).
void main() {
  late FakeShiftApi shiftApi;
  late FakeRoadApi roadApi;
  late ValueNotifier<bool> car;
  late DateTime now;
  late StreamController<Object?> gps;
  late List<Map<String, Object?>> sent;
  late String language;
  late ShiftTrip shiftTrip;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    shiftApi = FakeShiftApi();
    roadApi = FakeRoadApi(tripNow: demoTrip(located: true))..lineNow = demoLine(5);
    car = ValueNotifier(true);
    now = DateTime(2026, 11, 30, 7, 43);
    gps = StreamController<Object?>.broadcast();
    sent = [];
    language = 'en';
  });

  Map<String, Object?> last() => sent.last;

  /// A car shows Crew; with [shift], one is open on this phone.
  Future<CarTripShow> show(WidgetTester tester, {bool shift = true}) async {
    final tracking = FakeTracking();
    final c = ShiftController(api: shiftApi, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => now);
    await c.init();
    if (shift) await c.requestStart(bus2);
    final t = ShiftTrip(controller: c, roadApi: roadApi, carShown: car);
    shiftTrip = t;
    final s = CarTripShow(shown: car, send: (v) async => sent.add(v), positions: () => gps.stream, texts: () => lookupAppLocalizations(Locale(language)));
    addTearDown(() {
      s.dispose();
      t.dispose();
      c.dispose();
    });
    await t.start();
    s.follow(t, loaded: true);
    await tester.pump();
    await tester.pump();
    return s;
  }

  Future<void> trip(WidgetTester tester, RoadTrip? t) async {
    roadApi.tripNow = t;
    now = now.add(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
  }

  Future<void> fix(WidgetTester tester, GeoPoint p, {double speed = 30, double bearing = 80}) async {
    gps.add({'lat': p.lat, 'lon': p.lon, 'accuracy': 5.0, 'bearing': bearing, 'speedKmh': speed});
    await tester.pump();
  }

  testWidgets("the map's view: one after the other, sent with its camera (vehicle-app#266)", (tester) async {
    final s = await show(tester, shift: false);
    expect(last()['view'], {'name': 'headingUp', 'zoom': 16.0, 'pitch': 0.0, 'ahead': 0.21, 'turns': true});
    expect([for (var i = 0; i < 4; i++) (s.nextView(), (last()['view']! as Map)['name'])], [
      ('North up', 'northUp'),
      ('3D, wide', 'overview'),
      ('3D, close', 'close'),
      ('Direction of travel up', 'headingUp'),
    ]);
  });

  testWidgets("the map's view: the one chosen last is back, and the car's button goes on from it", (tester) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData({'ui.car-map-view': 'overview'});
    final s = await show(tester, shift: false);
    s.listen();
    await tester.pumpAndSettle();
    expect((last()['view']! as Map)['name'], 'overview');
    Object? answer;
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'org.buspilot.vehicle/carTrip',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('nextView')),
      (data) => answer = const StandardMethodCodec().decodeEnvelope(data!),
    );
    await tester.pump();
    expect((answer, (last()['view']! as Map)['name']), ('3D, close', 'close'));
  });

  testWidgets('no shift: to be started on the phone; nothing is asked of the GPS', (tester) async {
    await show(tester, shift: false);
    expect((last()['title'], last()['text']), ('No shift yet', 'Once stopped, start it on the phone.'));
    expect(last()['guiding'], isNull);
    expect(gps.hasListener, isFalse);
  });

  testWidgets('a phone that is not set up says the same, one still reading says so', (tester) async {
    final s = CarTripShow(shown: car, send: (v) async => sent.add(v), positions: () => gps.stream, texts: () => lookupAppLocalizations(const Locale('en')));
    addTearDown(s.dispose);
    expect(last()['title'], 'Getting ready');
    s.follow(null, loaded: true);
    expect(last()['text'], 'Once stopped, start it on the phone.');
  });

  testWidgets('a shift without a trip', (tester) async {
    roadApi.tripNow = null;
    await show(tester);
    expect(last()['title'], 'No trip right now');
    expect(last()['text'], 'Your trip appears here when it is due.');
    await fix(tester, demoStopPlace(1));
    expect(last()['lat'], demoStopPlace(1).lat, reason: 'the map shows where the bus is');
    expect(last()['heading'], 80.0, reason: 'and which way it goes');
  });

  testWidgets('on the way: the next stop, its departure time, the way along the line, the map', (tester) async {
    await show(tester);
    final v = last();
    expect(v['title'], 'Sannomiya');
    expect(v['stop'], 'Sannomiya · departs 07:44');
    expect(v['guiding'], isTrue);
    expect(v['metres'], closeTo(380, 25), reason: 'half of a leg of about 760 m');
    expect(v['lat'], demoStopPlace(1.5).lat);
    expect(v['bounds'], hasLength(4));
    expect((jsonDecode(v['line']! as String) as Map)['features'], isNotEmpty);
    expect((jsonDecode(v['stops']! as String) as Map)['features'], hasLength(5));
    expect(v['styleLight'], isNot(v['styleDark']));
  });

  testWidgets('the bus moves with the phone\'s own place, between two answers of the engine', (tester) async {
    await show(tester);
    final calls = roadApi.calls.length;
    await fix(tester, demoStopPlace(1.7));
    expect(last()['lat'], demoStopPlace(1.7).lat);
    expect(last()['metres'], closeTo(228, 20));
    expect(last()['heading'], isNotNull);
    expect(roadApi.calls.length, calls);
    // Gone for a while: the engine's place counts again.
    await tester.pump(const Duration(seconds: 11));
    expect(last()['lat'], isNot(demoStopPlace(1.7).lat));
  });

  group('turns (vehicle-app#256)', () {
    /// On the way to the second stop, round two corners before it.
    List<GeoPoint> withCorners(double apart) {
      final a = demoStopPlace(1), b = demoStopPlace(2);
      final step = apart / 111320;
      // Dense enough for a line that follows a road.
      List<GeoPoint> go(GeoPoint p, GeoPoint q) => [for (var i = 0; i < 10; i++) GeoPoint(p.lat + (q.lat - p.lat) * i / 10, p.lon + (q.lon - p.lon) * i / 10)];
      final c = GeoPoint(a.lat, (a.lon + b.lon) / 2), d = GeoPoint(a.lat - step, c.lon), e = GeoPoint(d.lat, b.lon);
      return [demoStopPlace(0), ...go(a, c), ...go(c, d), ...go(d, e), ...go(e, b), b, demoStopPlace(3), demoStopPlace(4)];
    }

    testWidgets('the next one, and the one after it where it follows at once', (tester) async {
      roadApi.lineNow = withCorners(80);
      await show(tester);
      final a = demoStopPlace(1), c = withCorners(80)[11];
      await fix(tester, GeoPoint(a.lat, a.lon + (c.lon - a.lon) / 2));
      final turns = (last()['turns']! as List).cast<Map<String, Object?>>();
      expect([for (final t in turns) t['text']], ['Turn right', 'Turn left']);
      expect([for (final t in turns) t['kind']], ['right', 'left']);
      expect(turns.first['metres'], closeTo(183, 15));
      expect(turns.first['soon'], '200 m · Turn right');
      expect(last()['stopUnderTurn'], 'departs 07:44 · Sannomiya', reason: 'the stop stays in view; a long name may be cut, the time not');
    });

    testWidgets('a bus that stops after a corner has turned, though its phone still gives the old direction (#289)', (tester) async {
      roadApi.lineNow = withCorners(80);
      await show(tester);
      final c = withCorners(80)[11];
      await fix(tester, GeoPoint(c.lat, c.lon - 3 / 91500), speed: 15);
      expect(((last()['turns']! as List).first as Map)['kind'], 'right');
      await fix(tester, GeoPoint(c.lat - 30 / 111320, c.lon), speed: 0);
      final next = (last()['turns']! as List).first as Map;
      expect(next['kind'], 'left');
      expect(next['metres'], closeTo(50, 3));
    });

    testWidgets('a trip opened at a standstill before a corner, with a wrong direction (#288)', (tester) async {
      roadApi.lineNow = withCorners(80);
      await show(tester);
      final c = withCorners(80)[11];
      await fix(tester, GeoPoint(c.lat, c.lon - 45 / 91500), speed: 0, bearing: 180);
      final next = (last()['turns']! as List).first as Map;
      expect(next['kind'], 'right');
      expect(next['metres'], closeTo(45, 3));
    });

    testWidgets('one that comes later waits', (tester) async {
      roadApi.lineNow = withCorners(300);
      language = 'ja';
      await show(tester);
      final a = demoStopPlace(1), c = withCorners(300)[11];
      await fix(tester, GeoPoint(a.lat, a.lon + (c.lon - a.lon) / 2));
      expect([for (final t in last()['turns']! as List) (t as Map)['text']], ['右折']);
    });

    testWidgets('none on a straight way, nor off the line', (tester) async {
      await show(tester);
      expect(last()['turns'], isEmpty);
      await fix(tester, const GeoPoint(34.70, 135.19));
      expect(last()['turns'], isNull);
    });
  });

  testWidgets('off the line there is no number', (tester) async {
    await show(tester);
    await fix(tester, const GeoPoint(34.70, 135.19));
    expect(last()['metres'], isNull);
    expect(last()['title'], 'Sannomiya');
    expect(last()['text'], 'departs 07:44');
  });

  testWidgets('waiting at a stop, then the time comes without any other change', (tester) async {
    now = DateTime(2026, 11, 30, 7, 42, 20);
    roadApi.tripNow = demoTrip(located: true, reached: 2, standing: true);
    await show(tester);
    expect(last()['title'], 'Kitano-zaka');
    expect(last()['text'], 'departs 07:42');
    expect(last()['metres'], isNull);
    now = DateTime(2026, 11, 30, 7, 42, 31);
    await tester.pump(const Duration(seconds: 5));
    expect(last()['text'], 'Go when ready');
  });

  testWidgets('the last stop, then the end', (tester) async {
    roadApi.tripNow = demoTrip(located: true, reached: 5, standing: true);
    await show(tester);
    expect((last()['title'], last()['text']), ('School', 'Last stop'));
    expect(last()['guiding'], isFalse);
    await trip(tester, null);
    expect(last()['title'], 'No trip right now');
    expect(last()['line'], isNull);
  });

  testWidgets('before the trip: the first stop and when it leaves', (tester) async {
    now = DateTime(2026, 11, 30, 7, 35);
    roadApi.tripNow = demoTrip(located: true, reached: 0, status: 'planned');
    await show(tester);
    expect((last()['title'], last()['text']), ('Shin-Kobe', 'First stop · departs 07:40'));
    expect(last()['guiding'], isFalse);
  });

  testWidgets('no signal: the trip stays', (tester) async {
    await show(tester);

    shiftApi.offline = true;
    roadApi.fail = const EngineCheckException(null);
    now = now.add(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(last()['trip'], roadTripId);
    expect(last()['line'], isNotNull);
  });

  testWidgets('Japanese', (tester) async {
    language = 'ja';
    await show(tester);
    expect(last()['stop'], 'Sannomiya · 07:44 発');
    expect((last()['labels']! as Map)['goOn'], '続ける');
  });

  testWidgets('no car: nothing is sent, and the GPS is left alone', (tester) async {
    car.value = false;
    await show(tester);
    expect(sent, isEmpty);
    expect(gps.hasListener, isFalse);
    car.value = true;
    await tester.pump();
    expect(last()['trip'], roadTripId);
    expect(gps.hasListener, isTrue);
    car.value = false;
    final n = sent.length;
    await tester.pump(const Duration(seconds: 30));
    expect(sent.length, n);
    expect(gps.hasListener, isFalse);
  });

  testWidgets('with the phone\'s screen off, the place still comes', (tester) async {
    await show(tester);
    const states = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
    states.forEach(tester.binding.handleAppLifecycleStateChanged);
    addTearDown(() => [...states.reversed.skip(1), AppLifecycleState.resumed].forEach(tester.binding.handleAppLifecycleStateChanged));
    expect(gps.hasListener, isTrue);
    await fix(tester, demoStopPlace(1.8));
    expect(last()['lat'], demoStopPlace(1.8).lat);
  });

  testWidgets('off the usual route: said calmly, no number, no guidance', (tester) async {
    roadApi.tripNow = demoTrip(located: true, offRoute: true);
    await show(tester);
    expect((last()['title'], last()['text']), ('Off the usual route', 'Sannomiya'));
    expect(last()['metres'], isNull);
    expect(last()['guiding'], isFalse);
    // The way back leads to the stop the bus goes to next (vehicle-app#257).
    final stop = demoStopPlace(2);
    expect(last()['wayBack'], '${stop.lat.toStringAsFixed(6)},${stop.lon.toStringAsFixed(6)}');
    expect(last()['offRoute'], isTrue);
    await trip(tester, demoTrip(located: true));
    expect(last()['wayBack'], isNull);
    expect(last()['offRoute'], isFalse);
  });

  testWidgets('a trip that ended off the route: no way back', (tester) async {
    roadApi.tripNow = demoTrip(located: true, offRoute: true, status: 'completed');
    await show(tester);
    expect(last()['wayBack'], isNull);
    expect(last()['offRoute'], isNot(true));
  });

  testWidgets('off the route towards a stop without a place: no way back', (tester) async {
    roadApi.tripNow = demoTrip(offRoute: true);
    await show(tester);
    expect(last()['title'], 'Off the usual route');
    expect(last()['wayBack'], isNull);
  });

  testWidgets('a trip without stops does not stop the screen', (tester) async {
    roadApi.tripNow = demoTrip(names: const [], reached: 0);
    await show(tester);
    await fix(tester, demoStopPlace(1));
    expect(last()['trip'], roadTripId);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last stops in any order: none is named, no number', (tester) async {
    final t = demoTrip(located: true);
    roadApi.tripNow = t.followed(
      stale: false,
      stops: [
        for (final s in t.stops)
          s.sequence < 3
              ? s
              : RoadStop(sequence: s.sequence, name: s.name, location: s.location, scheduledArrival: s.scheduledArrival, anyOrder: true),
      ],
    );
    await show(tester);
    expect((last()['title'], last()['text']), ('Next stops', 'In any order'));
    expect(last()['metres'], isNull);
  });

  testWidgets('the shift ends while the car shows Crew: the trip and the GPS go', (tester) async {
    final s = await show(tester);
    expect(gps.hasListener, isTrue);
    s.follow(null, loaded: true);
    expect(last()['title'], 'No shift yet');
    expect(last()['trip'], isNull);
    expect(gps.hasListener, isFalse);
  });

  testWidgets('a phone that stays in one bus is not told to start a shift', (tester) async {
    final s = CarTripShow(shown: car, send: (v) async => sent.add(v), positions: () => gps.stream, texts: () => lookupAppLocalizations(const Locale('en')));
    addTearDown(s.dispose);
    s.follow(null, loaded: true, sendsOnly: true);
    expect((last()['title'], last()['text']), ('No trips here', "This phone only sends the bus's location."));
  });

  testWidgets('a test drive is marked as one and leaves this GPS alone', (tester) async {
    await show(tester, shift: false);
    final line = demoLine(3);
    shiftTrip.startTest(
      TestDrive.played(
        RecordedDrive(
          id: '1',
          recordedAt: now,
          points: line,
          times: [for (var i = 0; i < line.length; i++) Duration(seconds: 20 * i)],
          stops: [const RecordedStop(index: 0), RecordedStop(index: line.length - 1)],
        ),
        clock: () => now,
      ),
    );
    for (var i = 0; i < 40; i++) {
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(last()['trip'], 'test-1');
    expect('${last()['stop']} ${last()['text']}', contains('Test drive'));
    expect(last()['lat'], isNotNull);
    expect(gps.hasListener, isFalse);
    shiftTrip.endTest();
    await tester.pump();
    expect(last()['title'], 'No shift yet');
  });

  group('demo drive (vehicle-app#257)', () {
    Future<void> seconds(WidgetTester tester, int n) async {
      for (var i = 0; i < n; i++) {
        now = now.add(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }
    }

    CarTripShow alone(WidgetTester tester, {bool loaded = true}) {
      final s = CarTripShow(shown: car, send: (v) async => sent.add(v), positions: () => gps.stream, texts: () => lookupAppLocalizations(Locale(language)), clock: () => now);
      addTearDown(s.dispose);
      if (loaded) s.follow(null, loaded: true);
      return s;
    }

    testWidgets('without a sign-in: moves and guides within 3 seconds, marked as a demo, asks nothing of the GPS', (tester) async {
      final s = alone(tester);
      expect(last()['demo'], 'start');
      expect(s.startDemo(), isNull);
      await seconds(tester, 1);
      final first = last();
      expect(first['demo'], 'end');
      expect(first['guiding'], isTrue);
      expect(first['title'], 'Kitano-zaka');
      expect(first['stop'], contains('Demo drive'));
      expect(first['metres'], isNotNull);
      await seconds(tester, 2);
      expect((last()['lat'], last()['lon']), isNot((first['lat'], first['lon'])));
      expect(last()['metres'], lessThan(first['metres']! as double));
      expect(gps.hasListener, isFalse);
      s.endDemo();
      expect(last()['title'], 'No shift yet');
      expect(last()['demo'], 'start');
    });

    testWidgets('drives past every stop to the last one, never off the route, and ends by itself', (tester) async {
      language = 'ja';
      final s = alone(tester);
      s.startDemo();
      final titles = <Object?>[];
      var ended = false;
      for (var i = 0; i < 1200 && !ended; i++) {
        await seconds(tester, 1);
        final v = last();
        ended = v['demo'] == 'start';
        if (ended) break;
        expect(v['offRoute'], isFalse);
        if (titles.lastOrNull != v['title']) titles.add(v['title']);
      }
      expect(titles, ['北野坂', '三宮', '元町', '北野坂', '学校']);
      expect(ended, isTrue);
    });

    testWidgets('asked for too early: starts as soon as it can', (tester) async {
      final s = alone(tester, loaded: false);
      expect(s.startDemo(), 'Buspilot is getting ready. The demo drive starts right after.');
      s.follow(null, loaded: true);
      await seconds(tester, 1);
      expect(last()['demo'], 'end', reason: 'as promised');
    });

    testWidgets('says why it cannot start during a shift', (tester) async {
      final inShift = await show(tester);
      expect(last()['demo'], isNull);
      expect(inShift.startDemo(), 'The demo drive works only while no shift or test drive is on.');
      expect(last()['title'], 'Sannomiya');
    });

    testWidgets('a shift ends it, and so does unplugging the car', (tester) async {
      final s = await show(tester, shift: false);
      s.startDemo();
      await seconds(tester, 2);
      expect(last()['trip'], 'test-demo');
      await shiftTrip.controller.requestStart(bus2);
      await tester.pump();
      await tester.pump();
      expect(last()['trip'], roadTripId);
      expect(last()['demo'], isNull);
      s.follow(null, loaded: true);
      s.startDemo();
      await seconds(tester, 2);
      expect(last()['demo'], 'end');
      car.value = false;
      car.value = true;
      expect(last()['demo'], 'start');
    });
  });
}
