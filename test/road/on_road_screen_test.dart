import 'dart:async';

import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/check/system_check_screen.dart';
import 'package:buspilot_vehicle/src/map/road_map_layer.dart';
import 'package:buspilot_vehicle/src/road/road_map_view.dart';
import 'package:buspilot_vehicle/src/road/on_road_screen.dart';
import 'package:buspilot_vehicle/src/road/road_controller.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:buspilot_vehicle/src/road/stop_list_view.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/ui/theme.dart';
import 'package:buspilot_vehicle/src/ui/widgets.dart' show BrandMark, Notice;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../check/system_check_test.dart' show FakeCheckApi, FakePhone;
import '../helpers/localized_app.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';
import '../helpers/sketch_map.dart';
import '../helpers/ja_text.dart';

void main() {
  final t0 = DateTime(2026, 11, 30, 7, 40);

  group('RoadController', () {
    test('finds the running trip through the check', () async {
      final api = FakeRoadApi(tripNow: demoTrip());
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
      addTearDown(c.dispose);
      await c.refresh();
      expect(api.calls, ['check v2', 'trip $roadTripId']);
      expect(c.tripId, roadTripId);
      expect(c.autoShow, isTrue);
      expect(c.view?.ring, RingMode.driving);
    });

    test('a later trip, or none, shows nothing', () async {
      final api = FakeRoadApi(tripNow: demoTrip(), tripStatus: 'later');
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
      addTearDown(c.dispose);
      await c.refresh();
      expect(api.calls, ['check v2']);
      expect(c.trip, isNull);
      expect(c.view, isNull);
    });

    test('a due trip is offered but not shown by itself until the bus is at its first stop', () async {
      final api = FakeRoadApi(
        tripNow: demoTrip(reached: 0, status: 'planned'),
        tripStatus: 'due',
      );
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
      addTearDown(c.dispose);
      await c.refresh();
      expect(c.trip, isNotNull);
      expect(c.autoShow, isFalse);
      api.tripNow = demoTrip(reached: 0, status: 'planned', atStartStop: true);
      await c.refresh();
      expect(c.autoShow, isTrue);
    });

    test('a completed trip is not shown', () async {
      final c = RoadController(
        api: FakeRoadApi(tripNow: demoTrip(status: 'completed')),
        vehicleId: 'v2',
        clock: () => t0,
      );
      addTearDown(c.dispose);
      await c.refresh();
      expect(c.trip, isNull);
    });

    test('offline keeps the last trip; a refused answer clears it', () async {
      final api = FakeRoadApi(tripNow: demoTrip());
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
      addTearDown(c.dispose);
      await c.refresh();
      api.fail = const EngineCheckException(null);
      await c.refresh();
      expect(c.offline, isTrue);
      expect(c.trip, isNotNull);
      api.fail = const EngineCheckException(503);
      await c.refresh();
      expect(c.offline, isTrue);
      expect(c.trip, isNotNull);
      // The engine restarting behind the tunnel: keep the screen.
      for (final status in [500, 502, 504, 530]) {
        api.fail = EngineCheckException(status);
        await c.refresh();
        expect(c.offline, isTrue, reason: '$status');
        expect(c.trip, isNotNull, reason: '$status');
      }
      api.fail = const EngineCheckException(404);
      await c.refresh();
      expect(c.offline, isFalse);
      expect(c.trip, isNull);
    });

    test('a refused session keeps the trip and its copy (vehicle-app#186)', () async {
      final api = FakeRoadApi(tripNow: demoTrip());
      var lost = false;
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0, signInNeeded: () => lost);
      addTearDown(c.dispose);
      await c.refresh();
      api.fail = const EngineCheckException(401);
      await c.refresh();
      expect(c.trip, isNotNull);
      expect(c.checkRefusals, 1);
      expect(c.signedOut, isFalse, reason: 'maybe only not renewed just now');
      lost = true;
      expect(c.signedOut, isTrue);
      api.fail = const EngineCheckException(null);
      await c.refresh();
      expect(c.signedOut, isFalse, reason: 'now simply offline');
    });

    test('counts the positions on the phone while offline only', () async {
      final api = FakeRoadApi(tripNow: demoTrip());
      var counts = 0;
      final c = RoadController(
        api: api,
        vehicleId: 'v2',
        clock: () => t0,
        countPositions: () async => ++counts * 100,
      );
      addTearDown(c.dispose);
      await c.refresh();
      expect(counts, 0);
      api.fail = const EngineCheckException(null);
      await c.refresh();
      await pumpEventQueue();
      expect(c.keptPositions, 100);
      await c.refresh();
      await pumpEventQueue();
      expect(c.keptPositions, 200);
      api.fail = null;
      await c.refresh();
      expect(c.keptPositions, isNull);
    });

    test('start polls once at a time; pause stops it', () async {
      final api = FakeRoadApi(tripNow: demoTrip());
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
      addTearDown(c.dispose);
      c.start();
      c.start();
      await Future<void>.delayed(Duration.zero);
      expect(api.calls.where((x) => x.startsWith('check')), hasLength(1));
      expect(c.polling, isTrue);
      c.pause();
      expect(c.polling, isFalse);
    });
  });

  group('OnRoadScreen', () {
    late FakeRoadApi api;
    late RoadController road;
    var now = t0;

    Future<void> pumpRoad(
      WidgetTester tester,
      RoadTrip trip, {
      DateTime? at,
      List<bool>? awake,
      List<bool>? dim,
      Future<bool> Function()? charging,
      VoidCallback? onDetails,
      Future<void> Function()? onCheck,
      String position = 'received',
      String riders = 'visible',
      bool holdWhileMoving = true,
      bool landscape = false,
      Size? size,
      RoadMapBuilder? map,
      Future<bool> Function(Uri uri)? openMaps,
      Future<int?> Function()? countPositions,
      ValueNotifier<bool>? car,
      Locale locale = const Locale('en'),
    }) async {
      now = at ?? t0.add(const Duration(minutes: 3));
      api = FakeRoadApi(tripNow: trip, position: position, riders: riders);
      road = RoadController(api: api, vehicleId: 'v2', clock: () => now, countPositions: countPositions, signInNeeded: () => true);
      addTearDown(road.dispose);
      await road.refresh();
      tester.view.physicalSize = size != null ? size * 2.75 : (landscape ? const Size(2400, 1080) : const Size(1080, 2400));
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        localizedApp(
          OnRoadScreen(
            controller: road,
            map: map,
            onShiftDetails: onDetails,
            onPhoneCheck: onCheck,
            keepScreenOn: awake == null ? null : (on) async => awake.add(on),
            dimScreen: dim == null ? null : (on) async => dim.add(on),
            charging: charging,
            holdWhileMoving: holdWhileMoving,
            openMaps: openMaps,
            carInFront: car,
          ),
          locale: locale,
          branded: true,
        ),
      );
      await tester.pump();
    }

    group('without signal or session (vehicle-app#186)', () {
      testWidgets('says how many positions the phone keeps', (tester) async {
        await pumpRoad(tester, demoTrip(), countPositions: () async => 124);
        expect(find.textContaining('124', findRichText: true), findsNothing);
        api.fail = const EngineCheckException(null);
        await road.refresh();
        await tester.pump();
        expect(find.textContaining('No connection.', findRichText: true), findsOneWidget);
        expect(find.textContaining('124 positions kept, sent when there is signal.', findRichText: true), findsOneWidget);
        api.fail = null;
        await road.refresh();
        await tester.pump();
        expect(find.textContaining('124', findRichText: true), findsNothing);
      });

      testWidgets('nothing kept: only the connection', (tester) async {
        await pumpRoad(tester, demoTrip(), countPositions: () async => 0);
        api.fail = const EngineCheckException(null);
        await road.refresh();
        await tester.pump();
        expect(find.textContaining('No connection.', findRichText: true), findsOneWidget);
        expect(find.textContaining('kept', findRichText: true), findsNothing);
      });

      testWidgets('lost session: says so, not "no connection"', (tester) async {
        await pumpRoad(tester, demoTrip(), countPositions: () async => 3);
        api.fail = const EngineCheckException(401);
        await road.refresh();
        await tester.pump();
        expect(find.textContaining('This screen is not updating', findRichText: true), findsOneWidget);
        expect(find.textContaining('No connection.', findRichText: true), findsNothing);
        expect(find.textContaining('kept', findRichText: true), findsNothing);
      });
    });

    group('Google Maps (vehicle-app#182)', () {
      testWidgets('no button without a place for the destination, or without a way to open links', (tester) async {
        await pumpRoad(tester, demoTrip(), openMaps: (_) async => true);
        expect(find.byKey(const Key('road-open-maps')), findsNothing);
        await pumpRoad(tester, demoTrip(located: true));
        expect(find.byKey(const Key('road-open-maps')), findsNothing);
      });

      testWidgets('at a stop: a short note, then the directions open', (tester) async {
        final opened = <Uri>[];
        await pumpRoad(
          tester,
          demoTrip(reached: 3, standing: true, located: true),
          at: t0.add(const Duration(minutes: 4, seconds: 10)),
          openMaps: (uri) async {
            opened.add(uri);
            return true;
          },
        );
        await tester.tap(find.byKey(const Key('road-open-maps')));
        await tester.pumpAndSettle();
        expect(findText('Open Google Maps?'), findsOneWidget);
        expect(find.textContaining('Google Maps shows the way to School.', findRichText: true), findsOneWidget);
        await tester.tap(find.byKey(const Key('road-maps-open')));
        await tester.pumpAndSettle();
        expect(opened, hasLength(1));
        expect(opened.single.queryParameters['destination'], '34.693637,135.212000');
        expect(opened.single.queryParameters['travelmode'], 'driving');
      });

      testWidgets('cancel opens nothing; a failure says so', (tester) async {
        var calls = 0;
        await pumpRoad(
          tester,
          demoTrip(reached: 3, standing: true, located: true),
          at: t0.add(const Duration(minutes: 4, seconds: 10)),
          openMaps: (_) async {
            calls++;
            return false;
          },
        );
        await tester.tap(find.byKey(const Key('road-open-maps')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(calls, 0);
        await tester.tap(find.byKey(const Key('road-open-maps')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('road-maps-open')));
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(findText('Google Maps could not be opened.'), findsOneWidget);
      });

      testWidgets('while the bus moves: only "when stopped", no dialog', (tester) async {
        var calls = 0;
        await pumpRoad(tester, demoTrip(located: true), openMaps: (_) async {
          calls++;
          return true;
        });
        expect(road.moving, isTrue);
        await tester.tap(find.byKey(const Key('road-open-maps')));
        await tester.pump();
        expect(find.byKey(const Key('road-when-stopped')), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
        expect(calls, 0);
      });

      testWidgets("on an assistant's phone the note opens while the bus moves", (tester) async {
        var calls = 0;
        await pumpRoad(tester, demoTrip(located: true), holdWhileMoving: false, openMaps: (_) async {
          calls++;
          return true;
        });
        expect(road.moving, isTrue);
        await tester.tap(find.byKey(const Key('road-open-maps')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('road-maps-open')));
        await tester.pumpAndSettle();
        expect(calls, 1);
      });

      testWidgets('the note closes when the bus starts moving, and nothing opens', (tester) async {
        var calls = 0;
        await pumpRoad(
          tester,
          demoTrip(reached: 3, standing: true, located: true),
          at: t0.add(const Duration(minutes: 4, seconds: 10)),
          openMaps: (_) async {
            calls++;
            return true;
          },
        );
        await tester.tap(find.byKey(const Key('road-open-maps')));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        api.tripNow = demoTrip(reached: 3, located: true);
        await road.refresh();
        await tester.pumpAndSettle();
        expect(road.moving, isTrue);
        expect(find.byType(AlertDialog), findsNothing);
        expect(calls, 0);
      });

      testWidgets('a last stop without a name: "the last stop"', (tester) async {
        final t = demoTrip(reached: 3, standing: true, located: true);
        final stops = [...t.stops];
        stops[4] = RoadStop(sequence: stops[4].sequence, location: stops[4].location);
        await pumpRoad(
          tester,
          RoadTrip(id: t.id, status: t.status, stops: stops, startedAt: t.startedAt, scheduledStart: t.scheduledStart),
          at: t0.add(const Duration(minutes: 4, seconds: 10)),
          openMaps: (_) async => true,
        );
        await tester.tap(find.byKey(const Key('road-open-maps')));
        await tester.pumpAndSettle();
        expect(find.textContaining('the way to the last stop.', findRichText: true), findsOneWidget);
      });

      testWidgets('three times the text size: the app bar still fits', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpRoad(tester, demoTrip(located: true), onDetails: () {}, onCheck: () async {}, openMaps: (_) async => true);
        tester.view.physicalSize = const Size(880, 1562);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('road-open-maps')), findsOneWidget);
        expect(find.byKey(const Key('road-shift-details')), findsOneWidget);
      });
    });

    testWidgets('driving: next stop and its planned arrival in the ring, the bus on the strip', (tester) async {
      await pumpRoad(tester, demoTrip());
      expect(findText('Next stop'), findsOneWidget);
      // In the ring and under the strip? Only the ring names the next stop.
      expect(findText('Sannomiya'), findsOneWidget);
      expect(findText('planned 07:44'), findsOneWidget);
      expect(findText('07:43'), findsOneWidget); // the clock
      expect(findText('To School'), findsOneWidget);
      expect(findText('2 more stops'), findsNothing);
      expect(findText('3 more stops'), findsOneWidget);
      expect(find.bySemanticsLabel('Riders can see your bus'), findsOneWidget);
      expect(findText('Riders can see your bus'), findsNothing);
      expect(find.byKey(const Key('strip-bus')), findsOneWidget);
      expect(find.bySemanticsLabel('2 of 5 stops done'), findsOneWidget);
    });

    double page(WidgetTester tester) => tester.widget<PageView>(find.byKey(const Key('road-pages'))).controller!.page!;

    Future<void> swipeToList(WidgetTester tester) async {
      await tester.fling(find.byKey(const Key('road-pages')), const Offset(-600, 0), 2000);
      await tester.pumpAndSettle();
    }

    testWidgets('a swipe shows all stops with planned times; the bus between the last stop and the next', (tester) async {
      await pumpRoad(tester, demoTrip());
      await swipeToList(tester);
      expect(page(tester), 1);
      final list = find.byKey(const Key('stop-list'));
      for (final name in ['Shin-Kobe', 'Kitano-zaka', 'Sannomiya', 'Motomachi', 'School']) {
        expect(
          find.descendant(of: list, matching: findText(name)),
          findsOneWidget,
          reason: name,
        );
      }
      expect(find.descendant(of: list, matching: findText('07:40')), findsOneWidget);
      expect(find.descendant(of: list, matching: findText('07:48')), findsOneWidget);
      expect(find.descendant(of: list, matching: findText('Left')), findsNWidgets(2));
      expect(find.descendant(of: list, matching: findText('On the way')), findsOneWidget);
      expect(find.descendant(of: list, matching: findText('Next stop')), findsOneWidget);
      expect(find.byKey(const Key('stop-list-bus')), findsOneWidget);
      expect(find.bySemanticsLabel('On the way to Sannomiya'), findsOneWidget);
    });

    for (final landscape in [false, true]) {
      testWidgets('the stop list at twice the text size${landscape ? ', landscape' : ''}: nothing overflows', (tester) async {
        final trip = demoTrip(names: const ['Shin-Kobe Station North Exit', 'Kitano-zaka', 'Sannomiya', 'Motomachi', 'Kitano Gakuen School Main Gate']);
        tester.view.physicalSize = landscape ? const Size(2400, 1080) : const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.75;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          localizedApp(Scaffold(body: StopListView(view: RoadView.of(trip, t0.add(const Duration(minutes: 3))), onDetails: () {})), branded: true),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(findText('Kitano Gakuen School Main Gate'), findsOneWidget);
      });
    }

    for (final landscape in [false, true]) {
      for (final scale in [2.0, 3.0]) {
      for (final (name, trip, at) in [
        ('driving', demoTrip(), null),
        ('waiting at a stop', demoTrip(reached: 3, standing: true), t0.add(const Duration(minutes: 4, seconds: 10))),
        ('a notice', demoTrip(stale: true), null),
      ]) {
        testWidgets('the driving view at ${scale == 2 ? 'twice' : 'three times'} the text size, $name${landscape ? ', landscape' : ''}: nothing overflows', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pumpRoad(tester, trip, at: at, onDetails: () {}, onCheck: () async {}, landscape: landscape);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // On screen: the ring, the strip and the dash; with a notice, the
          // notice (it moves up when the room runs out) and at twice the ring. (The test
          // font is wider than the app's, so this is the harder case.)
          final screen = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
          final notice = find.byType(Notice);
          // At three times, the notice alone may fill the screen.
          final shown = notice.evaluate().isEmpty
              ? [find.byType(NextStopRing), find.byType(StopStrip), find.byType(StatusDash)]
              : [if (scale == 2) find.byType(NextStopRing), notice];
          for (final f in shown) {
            final r = tester.getRect(f);
            // A long notice may go on below; it starts on screen.
            final whole = f != notice;
            expect(screen.contains(r.topLeft) && (!whole || screen.contains(r.bottomRight - const Offset(0.01, 0.01))), isTrue, reason: '$f $r');
          }
        });
      }
    }
      }

    for (final landscape in [false, true]) {
      testWidgets('a small phone at twice the text size${landscape ? ', landscape' : ''}: the notice moves up into view, the view scrolls', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpRoad(tester, demoTrip(stale: true), onDetails: () {}, onCheck: () async {});
        // 320 × 568 dp, an older small phone.
        tester.view.physicalSize = landscape ? const Size(1562, 880) : const Size(880, 1562);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final notice = find.text('Your position is not arriving. Please tell the office when you stop.', findRichText: true).first;
        final screen = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
        // Without scrolling: its top is on screen, above the strip.
        expect(screen.contains(tester.getRect(notice).topLeft), isTrue);
        expect(tester.getRect(notice).top, lessThan(tester.getRect(find.byType(StopStrip)).top));
        if (!landscape) {
          expect(tester.getSize(find.byType(NextStopRing)).height, NextStopRing.minSize);
          // The dash is further down; the view scrolls to it.
          final scroll = find.byKey(const Key('road-driving-scroll'));
          await tester.drag(scroll, const Offset(0, -2000));
          await tester.pumpAndSettle();
          expect(tester.getRect(find.byType(StatusDash)).bottom, lessThanOrEqualTo(tester.getRect(scroll).bottom));
        }
      });
    }

    for (final (w, h) in [(1080.0, 2400.0), (880.0, 1562.0)]) {
      testWidgets('three times the text size on a ${(w / 2.75).round()} dp phone (iOS accessibility sizes): nothing overflows', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpRoad(tester, demoTrip(), onDetails: () {}, onCheck: () async {});
        tester.view.physicalSize = Size(w, h);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // The brand mark, the clock and the shift details button stay whole,
        // side by side; the clock grows at most twice.
        final clockText = find.byKey(const Key('road-clock'));
        final clock = tester.getRect(clockText);
        final details = tester.getRect(find.byKey(const Key('road-shift-details')));
        final mark = tester.getRect(find.byType(BrandMark));
        expect(mark.left, greaterThanOrEqualTo(0));
        expect(mark.right, lessThan(clock.left));
        expect(clock.right, lessThanOrEqualTo(details.left));
        expect(MediaQuery.textScalerOf(tester.element(clockText)).scale(16), lessThanOrEqualTo(32));
      });
    }

    testWidgets('normal text on a common phone: the notice stays under the dash', (tester) async {
      await pumpRoad(tester, demoTrip(stale: true));
      final notice = find.text('Your position is not arriving. Please tell the office when you stop.', findRichText: true).first;
      expect(tester.getRect(notice).top, greaterThan(tester.getRect(find.byType(StatusDash)).bottom));
    });

    testWidgets('the page dots work with a screen reader', (tester) async {
      await pumpRoad(tester, demoTrip());
      final handle = tester.ensureSemantics();
      final node = tester.getSemantics(find.byKey(const Key('road-page-dot-1')));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      tester.semantics.tap(find.semantics.byLabel('All stops'));
      await tester.pumpAndSettle();
      expect(page(tester), 1);
      handle.dispose();
    });

    testWidgets('near the next stop: the driving view comes back, and the list stays only briefly', (tester) async {
      await pumpRoad(tester, demoTrip());
      await swipeToList(tester);
      final near = demoTrip();
      final stops = [...near.stops];
      final s = stops[2];
      stops[2] = RoadStop(sequence: s.sequence, name: s.name, state: StopState.approaching, scheduledArrival: s.scheduledArrival, scheduledDeparture: s.scheduledDeparture);
      api.tripNow = RoadTrip(id: near.id, status: near.status, name: near.name, scheduledStart: near.scheduledStart, startedAt: near.startedAt, stops: stops);
      await road.refresh();
      await tester.pumpAndSettle();
      expect(page(tester), 0, reason: 'the bus nears Sannomiya');
      await swipeToList(tester);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(page(tester), 0, reason: 'near a stop the list stays 5 s');
    });

    testWidgets('at a stop, the departure time passing keeps the list', (tester) async {
      await pumpRoad(tester, demoTrip(reached: 3, standing: true), at: t0.add(const Duration(minutes: 4, seconds: 25)));
      expect(findText('Wait here'), findsOneWidget);
      await swipeToList(tester);
      now = t0.add(const Duration(minutes: 4, seconds: 35));
      await tester.pump(OnRoadScreen.redrawEvery);
      await tester.pumpAndSettle();
      expect(page(tester), 1, reason: 'wait turned into go; same stop');
    });

    testWidgets('a new controller (another bus) still brings the driving view back', (tester) async {
      await pumpRoad(tester, demoTrip());
      final otherApi = FakeRoadApi(tripNow: demoTrip());
      final other = RoadController(api: otherApi, vehicleId: 'v3', clock: () => now);
      addTearDown(other.dispose);
      await other.refresh();
      await tester.pumpWidget(localizedApp(OnRoadScreen(controller: other), branded: true));
      await swipeToList(tester);
      otherApi.tripNow = demoTrip(reached: 3, standing: true);
      await other.refresh();
      await tester.pumpAndSettle();
      expect(page(tester), 0);
    });

    testWidgets('the driving view comes back by itself after a while; scrolling keeps the list', (tester) async {
      await pumpRoad(tester, demoTrip(names: [for (var i = 0; i < 14; i++) 'Stop $i'], reached: 6));
      await swipeToList(tester);
      await tester.pump(const Duration(seconds: 15));
      await tester.drag(find.byKey(const Key('stop-list')), const Offset(0, -200));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 15));
      expect(page(tester), 1, reason: 'scrolled 15 s ago');
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(page(tester), 0);
    });

    testWidgets('a fling through the list: the driving view is back after the same while', (tester) async {
      await pumpRoad(tester, demoTrip(names: [for (var i = 0; i < 25; i++) 'Stop $i'], reached: 6));
      await swipeToList(tester);
      await tester.fling(find.byKey(const Key('stop-list')), const Offset(0, -300), 3000);
      await tester.pumpAndSettle();
      for (var i = 0; i < 220; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(page(tester), 0, reason: 'the list going back to the bus is no scroll by the driver');
    });

    group('while the car shows the trip on its map (vehicle-app#264)', () {
      testWidgets('the car changes back before the page has: the page of the last change', (tester) async {
        for (final last in [false, true]) {
          final car = ValueNotifier(last);
          addTearDown(car.dispose);
          await pumpRoad(tester, demoTrip(), car: car);
          car.value = !last;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 20));
          car.value = last;
          await tester.pumpAndSettle();
          expect(page(tester), last ? 1 : 0);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('the car comes while there is no trip: the next one starts with the list', (tester) async {
        final car = ValueNotifier(false);
        addTearDown(car.dispose);
        await pumpRoad(tester, demoTrip(), car: car);
        api.tripNow = null;
        await road.refresh();
        await tester.pump();
        expect(find.byKey(const Key('road-pages')), findsNothing);
        car.value = true;
        await tester.pump();
        api.tripNow = demoTrip();
        await road.refresh();
        await tester.pumpAndSettle();
        expect(page(tester), 1);
      });

      List<String> names(int n) => [for (var i = 0; i < n; i++) 'Stop $i'];

      testWidgets('the stop list comes by itself and stays; the driving view is back after the car', (tester) async {
        final car = ValueNotifier(false);
        addTearDown(car.dispose);
        await pumpRoad(tester, demoTrip(), car: car);
        expect(page(tester), 0);
        car.value = true;
        await tester.pumpAndSettle();
        expect(page(tester), 1);
        await tester.pump(OnRoadScreen.listShownFor * 2);
        await tester.pumpAndSettle();
        expect(page(tester), 1, reason: 'no time limit');
        api.tripNow = demoTrip(reached: 3, standing: true);
        await road.refresh();
        await tester.pumpAndSettle();
        expect(page(tester), 1, reason: 'the car tells about the stop');
        car.value = false;
        await tester.pumpAndSettle();
        expect(page(tester), 0);
      });

      testWidgets('opened while the car is there: starts with the list, also from side by side', (tester) async {
        final car = ValueNotifier(true);
        addTearDown(car.dispose);
        await pumpRoad(tester, demoTrip(), car: car);
        expect(page(tester), 1);
        tester.view.physicalSize = const Size(800, 1280) * 2.75;
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('road-side')), findsOneWidget);
        tester.view.physicalSize = const Size(1080, 2400);
        await tester.pumpAndSettle();
        expect(page(tester), 1);
        // The car goes while the pages are not on the screen.
        tester.view.physicalSize = const Size(800, 1280) * 2.75;
        await tester.pumpAndSettle();
        car.value = false;
        tester.view.physicalSize = const Size(1080, 2400);
        await tester.pumpAndSettle();
        expect(page(tester), 0);
        expect(tester.takeException(), isNull);
      });

      testWidgets('other pages by a swipe, for a while; a stop does not pull them away', (tester) async {
        final car = ValueNotifier(true);
        addTearDown(car.dispose);
        await pumpRoad(tester, demoTrip(), car: car, map: sketchMap);
        for (final other in [0, 2]) {
          await tester.tap(find.byKey(Key('road-page-dot-$other')));
          await tester.pumpAndSettle();
          expect(page(tester), other);
          api.tripNow = demoTrip(reached: 3, standing: other == 0);
          await road.refresh();
          await tester.pump(const Duration(seconds: 15));
          expect(page(tester), other);
          await tester.pump(const Duration(seconds: 6));
          await tester.pumpAndSettle();
          expect(page(tester), 1);
        }
        // A touch keeps it a while longer.
        await tester.tap(find.byKey(const Key('road-page-dot-0')));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 15));
        await tester.tap(find.byType(NextStopRing));
        await tester.pump(const Duration(seconds: 15));
        expect(page(tester), 0);
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
        expect(page(tester), 1);
      });

      for (final language in ['en', 'ja']) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('the next stop stays in view, also some time after a scroll ($language, text $scale)', (tester) async {
            final car = ValueNotifier(true);
            addTearDown(car.dispose);
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            await pumpRoad(tester, demoTrip(names: names(25), reached: 2), car: car, locale: Locale(language));
            await tester.pumpAndSettle();
            final list = tester.getRect(find.byKey(const Key('stop-list')));
            bool seen(int i) => list.contains(tester.getTopLeft(find.byKey(Key('stop-row-$i'))) + const Offset(1, 1));
            for (final reached in [9, 16]) {
              api.tripNow = demoTrip(names: names(25), reached: reached);
              await road.refresh();
              await tester.pumpAndSettle();
              expect(seen(reached), isTrue, reason: 'after $reached stops');
            }
            await tester.drag(find.byKey(const Key('stop-list')), const Offset(0, 5000));
            await tester.pumpAndSettle();
            expect(seen(0), isTrue);
            expect(seen(16), isFalse);
            await tester.pump(const Duration(seconds: 21));
            await tester.pumpAndSettle();
            expect(seen(16), isTrue);
            expect(tester.takeException(), isNull);
          });
        }
      }
    });

    testWidgets('large text as Android scales it (big sizes less): the times stay on one line', (tester) async {
      await pumpRoad(tester, demoTrip());
      await tester.pumpWidget(
        localizedApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const _AndroidScaler()),
              child: Scaffold(body: StopListView(view: road.view!)),
            ),
          ),
          branded: true,
        ),
      );
      // Room for "08:35" at twice the size (128), then the line.
      final name = find.descendant(of: find.byKey(const Key('stop-row-0')), matching: find.text(road.trip!.stops[0].label('en')));
      expect(tester.getTopLeft(name).dx, greaterThan(128 + 40));
    });

    testWidgets('arriving at a stop brings the driving view back at once', (tester) async {
      await pumpRoad(tester, demoTrip());
      await tester.tap(find.byKey(const Key('road-page-dot-1')));
      await tester.pumpAndSettle();
      expect(page(tester), 1);
      api.tripNow = demoTrip(reached: 3, standing: true);
      await road.refresh();
      await tester.pumpAndSettle();
      expect(page(tester), 0);
      expect(findText('Wait here'), findsOneWidget);
    });

    testWidgets('at a stop, the list says where the bus is and offers the shift details', (tester) async {
      var opened = 0;
      await pumpRoad(tester, demoTrip(reached: 3, standing: true), at: t0.add(const Duration(minutes: 4, seconds: 10)), onDetails: () => opened++);
      await swipeToList(tester);
      final list = find.byKey(const Key('stop-list'));
      expect(find.descendant(of: list, matching: findText('The bus is here')), findsOneWidget);
      expect(find.descendant(of: list, matching: findText('On the way')), findsNothing);
      await tester.tap(find.byKey(const Key('stop-list-details')));
      expect(opened, 1);
    });

    test('rows: done, passed, here, next, ahead; the bus row only while driving', () {
      List<String> rows(RoadTrip t) => [
        for (final r in stopRows(RoadView.of(t, t0.add(const Duration(minutes: 3))))) r.stop == null ? 'bus' : '${r.stop}:${r.state.name}',
      ];
      expect(rows(demoTrip()), ['0:done', '1:done', 'bus', '2:next', '3:ahead', '4:ahead']);
      expect(rows(demoTrip(reached: 3, standing: true)), ['0:done', '1:done', '2:here', '3:ahead', '4:ahead']);
      final passed = demoTrip(reached: 3);
      final stops = [...passed.stops];
      stops[1] = RoadStop(sequence: 2, name: stops[1].name, state: StopState.passed);
      expect(rows(RoadTrip(id: passed.id, status: passed.status, stops: stops, startedAt: passed.startedAt)), [
        '0:done',
        '1:passed',
        '2:done',
        'bus',
        '3:next',
        '4:ahead',
      ]);
      // Skipped: behind the bus, never reached (the engine leaves it upcoming).
      final skipped = [...passed.stops];
      skipped[1] = RoadStop(sequence: 2, name: skipped[1].name, state: StopState.upcoming);
      expect(rows(RoadTrip(id: passed.id, status: passed.status, stops: skipped, startedAt: passed.startedAt)), ['0:done', '1:passed', '2:done', 'bus', '3:next', '4:ahead']);
    });

    testWidgets('only the plan and the clock: no delay, no early or late, no minutes counted', (tester) async {
      // Even a very late bus shows the same words and colours as an on-time one.
      final late = demoTrip(reached: 1);
      await pumpRoad(tester, late, at: t0.add(const Duration(minutes: 20)));
      expect(findText('planned 07:42'), findsOneWidget);
      expect(findText('08:00'), findsOneWidget);
      expect(findTextContaining(RegExp(r'late|early|on time|hurry|catch up|[+−-]\s?\d+\s?min', caseSensitive: false)), findsNothing);
      expect(findTextContaining(RegExp('遅|早|分')), findsNothing);
    });

    testWidgets('at a stop before its time: wait, and the time to leave', (tester) async {
      await pumpRoad(tester, demoTrip(reached: 3, standing: true), at: t0.add(const Duration(minutes: 4, seconds: 10)));
      expect(find.byKey(const Key('ring-wait')), findsOneWidget);
      expect(findText('Wait here'), findsOneWidget);
      expect(findText('departs 07:44'), findsOneWidget);
      // The ring fills with the time, without a countdown.
      now = t0.add(const Duration(minutes: 4, seconds: 31));
      await road.refresh();
      await tester.pump();
      expect(findText('Go when ready'), findsOneWidget);
      // The planned departure stays: the timetable's time, not a count.
      expect(findText('departs 07:44'), findsOneWidget);
    });

    testWidgets('after the planned departure: go when ready with the planned time, no countdown', (tester) async {
      await pumpRoad(tester, demoTrip(reached: 3, standing: true), at: t0.add(const Duration(minutes: 10)));
      expect(find.byKey(const Key('ring-go')), findsOneWidget);
      expect(findText('Go when ready'), findsOneWidget);
      expect(findText('departs 07:44'), findsOneWidget);
      expect(findText('Kitano-zaka'), findsNothing);
      expect(findText('Sannomiya'), findsOneWidget);
    });

    testWidgets('position missing: one calm notice', (tester) async {
      await pumpRoad(tester, demoTrip(stale: true));
      expect(findText('Your position is not arriving. Please tell the office when you stop.'), findsOneWidget);
      expect(findText('Riders can see your bus'), findsNothing);
    });

    testWidgets('no connection: keeps the screen and says it updates by itself', (tester) async {
      await pumpRoad(tester, demoTrip());
      api.fail = const EngineCheckException(null);
      await road.refresh();
      await tester.pump();
      expect(findText('Sannomiya'), findsOneWidget);
      expect(findText('No connection. The screen updates by itself.'), findsOneWidget);
    });

    testWidgets('a long route: done count, the stops ahead, a gap and the final stop', (tester) async {
      await pumpRoad(
        tester,
        demoTrip(names: [for (var i = 0; i < 20; i++) i == 19 ? 'School' : 'Stop ${i + 1}'], reached: 12),
        at: t0.add(const Duration(minutes: 23, seconds: 30)),
      );
      expect(findText('12 done'), findsOneWidget);
      expect(findText('…+3'), findsOneWidget);
      expect(findText('School'), findsOneWidget);
      expect(findText('Stop 13'), findsOneWidget); // the ring's next stop
      expect(findText('8 more stops'), findsOneWidget);
      expect(find.bySemanticsLabel('12 of 20 stops done'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a narrow phone with large text: the gap chip stays between its dots', (tester) async {
      await pumpRoad(
        tester,
        demoTrip(names: [for (var i = 0; i < 40; i++) 'Stop ${i + 1}'], reached: 0, status: 'planned', atStartStop: true),
        at: t0,
      );
      await tester.pumpWidget(
        localizedApp(
          MediaQuery(
            data: const MediaQueryData(size: Size(320, 873), textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Center(
                child: SizedBox(width: 288, child: StopStrip(view: road.view!)),
              ),
            ),
          ),
          branded: true,
        ),
      );
      expect(tester.takeException(), isNull);
      final chip = tester.getRect(find.byKey(const Key('strip-gap')));
      final strip = tester.getRect(find.byType(StopStrip));
      // Six slots from the left edge (+20) to the right edge (−20): 4 stops, gap, final.
      final step = (strip.width - 40) / 5;
      final gapX = strip.left + 20 + 4 * step;
      expect(chip.center.dx, closeTo(gapX, 0.5));
      expect(chip.left, greaterThan(gapX - step + StopStrip.dotRadius));
      expect(chip.right, lessThan(gapX + step - StopStrip.dotRadius));
      expect(findText('…+35'), findsOneWidget);
    });

    testWidgets('a short route keeps the first stop name, no gap', (tester) async {
      await pumpRoad(tester, demoTrip());
      expect(find.byKey(const Key('strip-gap')), findsNothing);
      expect(tester.widget<Text>(find.byKey(const Key('strip-left'))).data, 'Shin-Kobe');
    });

    testWidgets('Japanese: planned arrival and departure in timetable style', (tester) async {
      now = t0.add(const Duration(minutes: 3));
      api = FakeRoadApi(tripNow: demoTrip());
      road = RoadController(api: api, vehicleId: 'v2', clock: () => now);
      addTearDown(road.dispose);
      await road.refresh();
      await tester.pumpWidget(localizedApp(OnRoadScreen(controller: road), locale: const Locale('ja'), branded: true));
      await tester.pump();
      expect(findText('07:44 着予定'), findsOneWidget);
      expect(findText('07:43'), findsOneWidget);
      api.tripNow = demoTrip(reached: 3, standing: true);
      now = t0.add(const Duration(minutes: 4, seconds: 10));
      await road.refresh();
      await tester.pump();
      expect(findText('07:44 発'), findsOneWidget);
    });

    testWidgets('the clock moves on by itself', (tester) async {
      await pumpRoad(tester, demoTrip(), at: t0.add(const Duration(minutes: 3, seconds: 58)));
      expect(findText('07:43'), findsOneWidget);
      now = t0.add(const Duration(minutes: 4, seconds: 3));
      await tester.pump(OnRoadScreen.redrawEvery);
      expect(findText('07:44'), findsWidgets);
    });

    testWidgets('a stop without a planned departure: only "Go when ready", no "wait"', (tester) async {
      final base = demoTrip(reached: 3, standing: true);
      final trip = RoadTrip(
        id: base.id,
        status: base.status,
        startedAt: base.startedAt,
        stops: [
          for (final s in base.stops)
            s.sequence == 3 ? RoadStop(sequence: 3, name: s.name, state: s.state, scheduledArrival: s.scheduledArrival, arrivedAt: s.arrivedAt) : s,
        ],
      );
      // Before the planned arrival: still nothing to wait for.
      await pumpRoad(tester, trip, at: t0.add(const Duration(minutes: 3, seconds: 50)));
      expect(findText('Go when ready'), findsOneWidget);
      expect(findText('Wait here'), findsNothing);
      expect(findTextContaining('departs'), findsNothing);
    });

    testWidgets('unnamed stops are numbered', (tester) async {
      await pumpRoad(tester, demoTrip(names: const ['', '', '', '', '']));
      expect(findText('Stop 3'), findsOneWidget);
    });

    testWidgets('the menu button is always there; while the bus moves it only says when it is available', (tester) async {
      var opened = 0;
      await pumpRoad(tester, demoTrip(), onDetails: () => opened++);
      await tester.tap(find.byKey(const Key('road-shift-details')));
      await tester.pump();
      expect(opened, 0, reason: 'nothing to read or choose while driving (vehicle-app#125)');
      expect(findText('Available when the bus has stopped.'), findsOneWidget);
      await pumpRoad(tester, demoTrip(reached: 3, standing: true), onDetails: () => opened++);
      await tester.tap(find.byKey(const Key('road-shift-details')));
      expect(opened, 1, reason: 'at a stop: the shift details');
      // Whenever the screen cannot tell where the bus is.
      await pumpRoad(tester, demoTrip(stale: true), onDetails: () => opened++);
      await tester.tap(find.byKey(const Key('road-shift-details')));
      expect(opened, 2);
      // An assistant's phone does not drive: the menu opens while moving.
      await pumpRoad(tester, demoTrip(), onDetails: () => opened++, holdWhileMoving: false);
      await tester.tap(find.byKey(const Key('road-shift-details')));
      expect(opened, 3);
    });

    group('status dash', () {
      Finder mark(String item) => find.descendant(of: find.byKey(Key('dash-$item')), matching: find.byKey(const Key('dash-waiting-mark')));

      testWidgets('all fine: three filled icons, the words only for screen readers', (tester) async {
        await pumpRoad(tester, demoTrip());
        for (final item in ['location', 'connection', 'riders']) {
          expect(find.byKey(Key('dash-$item')), findsOneWidget);
          expect(mark(item), findsNothing, reason: item);
        }
        expect(find.bySemanticsLabel('Location: OK'), findsOneWidget);
        expect(find.bySemanticsLabel('Connection: OK'), findsOneWidget);
        expect(find.bySemanticsLabel('Riders can see your bus'), findsOneWidget);
        expect(findText('Location: OK'), findsNothing);
        // One screen-reader node per icon.
        expect(tester.getSemantics(find.byKey(const Key('dash-riders'))), matchesSemantics(label: 'Riders can see your bus'));
      });

      testWidgets('waiting: outlined with a pause mark, calm grey, never red', (tester) async {
        await pumpRoad(tester, demoTrip(), position: 'old', riders: 'not_visible');
        expect(mark('location'), findsOneWidget);
        expect(mark('riders'), findsOneWidget);
        expect(mark('connection'), findsNothing);
        expect(find.bySemanticsLabel('Location: waiting'), findsOneWidget);
        expect(find.bySemanticsLabel("Riders can't see the bus yet"), findsOneWidget);
        for (final icon in tester.widgetList<Icon>(find.descendant(of: find.byType(StatusDash), matching: find.byType(Icon)))) {
          expect(icon.color, isNot(BuspilotColors.light.error));
          expect(icon.color, isNot(BuspilotColors.light.delayed));
        }
      });

      testWidgets('no connection: everything waits (nothing fresh to show)', (tester) async {
        await pumpRoad(tester, demoTrip());
        api.fail = const EngineCheckException(null);
        await road.refresh();
        await tester.pump();
        for (final item in ['location', 'connection', 'riders']) {
          expect(mark(item), findsOneWidget, reason: item);
        }
        expect(find.bySemanticsLabel('Connection: waiting'), findsOneWidget);
      });

      testWidgets('opens the phone check only while the bus is stopped', (tester) async {
        var opened = 0;
        await pumpRoad(tester, demoTrip(), onCheck: () async => opened++);
        expect(find.byKey(const Key('dash-open-check')), findsNothing);
        await tester.tap(find.byKey(const Key('dash-location')));
        expect(opened, 0);

        await pumpRoad(tester, demoTrip(reached: 3, standing: true), onCheck: () async => opened++);
        await tester.tap(find.byKey(const Key('dash-open-check')));
        expect(opened, 1);
      });

      testWidgets('a quick double tap opens the check once', (tester) async {
        var opened = 0;
        final done = Completer<void>();
        await pumpRoad(
          tester,
          demoTrip(reached: 3, standing: true),
          onCheck: () {
            opened++;
            return done.future;
          },
        );
        await tester.tap(find.byKey(const Key('dash-open-check')));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.byKey(const Key('dash-open-check')));
        expect(opened, 1);
        done.complete();
        await tester.pump();
        await tester.tap(find.byKey(const Key('dash-open-check')));
        expect(opened, 2);
      });

      testWidgets('riders not known yet: "checking", not "can\'t see"', (tester) async {
        await pumpRoad(tester, demoTrip(), riders: 'unknown');
        expect(find.bySemanticsLabel('Riders: checking'), findsOneWidget);
        expect(find.bySemanticsLabel("Riders can't see the bus yet"), findsNothing);
      });
    });

    group('screen on (vehicle-app#133)', () {
      // Waiting at the first stop; planned departure 07:40:30.
      RoadTrip waiting() => demoTrip(reached: 0, status: 'planned', atStartStop: true);

      final early = DateTime(2026, 11, 30, 7, 20);

      /// Time passes, and the screen redraws.
      Future<void> later(WidgetTester tester, Duration d) async {
        now = now.add(d);
        await tester.pump(OnRoadScreen.redrawEvery);
        await tester.pump();
      }

      testWidgets('waiting: on but dim, bright from 5 minutes before the departure', (tester) async {
        final awake = <bool>[], dim = <bool>[];
        await pumpRoad(tester, waiting(), at: early, awake: awake, dim: dim);
        expect(awake, [true]);
        expect(dim, isEmpty, reason: 'just opened');
        await later(tester, const Duration(seconds: 30));
        expect(dim, [true]);
        await later(tester, const Duration(minutes: 15));
        expect(dim, [true, false]);
        expect(awake, [true]);
      });

      testWidgets('a touch brightens it for a while and presses nothing', (tester) async {
        final dim = <bool>[];
        var opened = 0;
        await pumpRoad(tester, waiting(), at: early, dim: dim, onDetails: () => opened++);
        await later(tester, const Duration(seconds: 30));
        final details = tester.getCenter(find.byKey(const Key('road-shift-details')));
        await tester.tapAt(details);
        await tester.pump();
        expect(dim, [true, false]);
        expect(opened, 0);
        await tester.tapAt(details);
        expect(opened, 1, reason: 'bright: the button works');
        await later(tester, const Duration(seconds: 15));
        expect(dim, [true, false]);
        await later(tester, const Duration(seconds: 15));
        expect(dim, [true, false, true]);
      });

      testWidgets('bright under another page, a while after it, and after leaving', (tester) async {
        final dim = <bool>[];
        await pumpRoad(tester, waiting(), at: early, dim: dim);
        await later(tester, const Duration(seconds: 30));
        final nav = Navigator.of(tester.element(find.byType(OnRoadScreen)));
        nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
        await tester.pumpAndSettle();
        await later(tester, const Duration(minutes: 1));
        expect(dim, [true, false]);
        nav.pop();
        await tester.pumpAndSettle();
        await later(tester, const Duration(seconds: 15));
        expect(dim, [true, false], reason: 'just came back');
        await later(tester, const Duration(seconds: 15));
        expect(dim, [true, false, true]);
        await tester.pumpWidget(const SizedBox());
        expect(dim, [true, false, true, false]);
      });

      testWidgets('back from another app or the lock screen: bright', (tester) async {
        final dim = <bool>[];
        await pumpRoad(tester, waiting(), at: early, dim: dim);
        await later(tester, const Duration(seconds: 30));
        for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        expect(dim, [true, false]);
      });

      testWidgets('without connection: bright (the bus may have left)', (tester) async {
        final dim = <bool>[];
        await pumpRoad(tester, waiting(), at: early, dim: dim);
        await later(tester, const Duration(seconds: 30));
        api.fail = const EngineCheckException(null);
        await road.refresh();
        await tester.pump();
        expect(road.offline, isTrue);
        expect(dim, [true, false]);
      });

      testWidgets('on external power: bright, and dim when unplugged', (tester) async {
        final awake = <bool>[], dim = <bool>[];
        var plugged = true;
        await pumpRoad(tester, waiting(), at: early, awake: awake, dim: dim, charging: () async => plugged);
        await later(tester, const Duration(minutes: 1));
        expect(dim, isEmpty);
        plugged = false;
        await later(tester, const Duration(seconds: 15));
        expect(dim, [true]);
        expect(awake, [true]);
      });

      testWidgets('driving: on and bright, also when the battery cannot be read', (tester) async {
        final awake = <bool>[], dim = <bool>[];
        await pumpRoad(tester, demoTrip(), awake: awake, dim: dim, charging: () async => throw Exception('no battery'));
        await tester.pump(OnRoadScreen.redrawEvery);
        expect(awake, [true]);
        expect(dim, isEmpty);
      });

      test('on the way to the first stop: bright, however early', () {
        final view = RoadView.of(demoTrip(reached: 0, status: 'planned'), early);
        expect(view.ring, RingMode.toFirstStop);
        expect(OnRoadScreen.dims(view, charging: false, now: early), isFalse);
      });

      test('no trip or an ended one: on only with external power', () {
        expect(OnRoadScreen.keepsAwake(null, charging: false), isFalse);
        expect(OnRoadScreen.keepsAwake(null, charging: true), isTrue);
        expect(OnRoadScreen.keepsAwake(RoadView.of(demoTrip(status: 'completed'), t0), charging: false), isFalse);
      });
    });

    testWidgets('keeps the screen on while shown', (tester) async {
      final awake = <bool>[];
      await pumpRoad(tester, demoTrip(), awake: awake);
      expect(awake, [true]);
      await tester.pumpWidget(const SizedBox());
      expect(awake, [true, false]);
    });

    testWidgets('landscape: ring and strip side by side, nothing overflows', (tester) async {
      await pumpRoad(tester, demoTrip());
      tester.view.physicalSize = const Size(2400, 1080);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(findText('Sannomiya'), findsOneWidget);
    });

    group('tablets (vehicle-app#128)', () {
      test('columns by screen size', () {
        // Phones swipe, also in landscape.
        expect(roadColumns(const Size(393, 873), map: true), 1);
        expect(roadColumns(const Size(873, 393), map: true), 1);
        // A small tablet in portrait is still too narrow.
        expect(roadColumns(const Size(600, 960), map: true), 1);
        // A 10-inch tablet: two in portrait, three in landscape with a map.
        expect(roadColumns(const Size(800, 1280), map: true), 2);
        expect(roadColumns(const Size(1280, 800), map: true), 3);
        expect(roadColumns(const Size(1280, 800), map: false), 2);
        // A wide, low car centre screen.
        expect(roadColumns(const Size(1280, 480), map: true), 3);
        expect(roadColumns(const Size(1440, 540), map: false), 2);
      });

      testWidgets('portrait: the driving view and the map side by side, nothing to swipe', (tester) async {
        await pumpRoad(tester, demoTrip(located: true), size: const Size(800, 1280), map: sketchMap);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('road-side')), findsOneWidget);
        expect(find.byKey(const Key('road-pages')), findsNothing);
        expect(find.byType(PageDots), findsNothing);
        expect(find.byType(NextStopRing), findsOneWidget);
        expect(find.byType(RoadMapView), findsOneWidget);
        expect(find.byType(StopListView), findsNothing);
        expect(tester.getCenter(find.byType(NextStopRing)).dx, lessThan(tester.getCenter(find.byType(RoadMapView)).dx));
      });

      testWidgets('landscape: the stop list as a third column', (tester) async {
        await pumpRoad(tester, demoTrip(located: true), size: const Size(1280, 800), map: sketchMap);
        expect(tester.takeException(), isNull);
        expect(find.byType(NextStopRing), findsOneWidget);
        expect(find.byType(RoadMapView), findsOneWidget);
        expect(find.byType(StopListView), findsOneWidget);
        expect(tester.getCenter(find.byType(RoadMapView)).dx, lessThan(tester.getCenter(find.byType(StopListView)).dx));
      });

      testWidgets('without a map: the driving view and the stop list', (tester) async {
        await pumpRoad(tester, demoTrip(), size: const Size(800, 1280));
        expect(tester.takeException(), isNull);
        expect(find.byType(NextStopRing), findsOneWidget);
        expect(find.byType(StopListView), findsOneWidget);
        expect(find.byType(PageDots), findsNothing);
      });

      testWidgets('arriving at a stop keeps all views, nothing is pulled away', (tester) async {
        await pumpRoad(tester, demoTrip(located: true), size: const Size(1280, 800), map: sketchMap);
        api.tripNow = demoTrip(located: true, reached: 3, standing: true);
        await road.refresh();
        await tester.pump(OnRoadScreen.listShownFor);
        expect(tester.takeException(), isNull);
        expect(find.byType(StopListView), findsOneWidget);
        expect(find.byType(RoadMapView), findsOneWidget);
      });

      testWidgets('the stop list follows the bus, unless the driver just scrolled it', (tester) async {
        List<String> names(int n) => [for (var i = 0; i < n; i++) 'Stop $i'];
        double rowY(int i) => tester.getTopLeft(find.byKey(Key('stop-row-$i'))).dy;
        await pumpRoad(tester, demoTrip(names: names(25), reached: 2), size: const Size(1280, 800), map: sketchMap);
        await tester.pumpAndSettle();
        final list = tester.getRect(find.byKey(const Key('stop-list')));
        for (final reached in [12, 20]) {
          api.tripNow = demoTrip(names: names(25), reached: reached);
          await road.refresh();
          await tester.pumpAndSettle();
          expect(list.contains(Offset(list.center.dx, rowY(reached) + 1)), isTrue, reason: 'after $reached stops');
        }
        // The driver scrolls back to the start: the list stays there a while.
        await tester.drag(find.byKey(const Key('stop-list')), const Offset(0, 3000));
        await tester.pumpAndSettle();
        final top = rowY(0);
        api.tripNow = demoTrip(names: names(25), reached: 21);
        await road.refresh();
        await tester.pumpAndSettle();
        expect(rowY(0), top);
      });

      testWidgets('a window made narrow again opens on the driving view', (tester) async {
        await pumpRoad(tester, demoTrip(), onDetails: () {});
        await tester.tap(find.byKey(const Key('road-page-dot-1')));
        await tester.pumpAndSettle();
        expect(find.byType(StopListView), findsOneWidget);
        tester.view.physicalSize = const Size(800, 1280) * 2.75;
        await tester.pump();
        expect(find.byKey(const Key('road-side')), findsOneWidget);
        tester.view.physicalSize = const Size(1080, 2400);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('road-pages')), findsOneWidget);
        expect(find.byType(NextStopRing), findsOneWidget);
        expect(tester.takeException(), isNull);
        // No timer left over from the list.
        await tester.pump(OnRoadScreen.listShownFor);
      });
    });
  });

  group('in the shift', () {
    late FakeShiftApi shiftApi;
    late FakeRoadApi roadApi;
    late ShiftController controller;

    setUp(() {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      shiftApi = FakeShiftApi();
      roadApi = FakeRoadApi();
    });

    Future<void> startShift(WidgetTester tester, {ValueNotifier<bool>? car, SystemCheckApi? checkApi, PhoneChecks? phone, DateTime Function()? clock, Future<void> Function(bool dim)? dimScreen}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      controller = ShiftController(api: shiftApi, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: clock ?? () => t0);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        localizedApp(
          ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: roadApi, checkApi: checkApi, phoneChecks: phone, dimScreen: dimScreen, carInFront: car),
          branded: true,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(findText('Bus 2'));
      await tester.pumpAndSettle();
    }

    testWidgets('no trip: the shift screen, without the on-the-road row', (tester) async {
      await startShift(tester);
      expect(findText('This device shares the bus location.'), findsOneWidget);
      expect(find.byKey(const Key('open-road')), findsNothing);
      expect(roadApi.calls, contains('check v2'));
    });

    testWidgets('a long wait at the first stop dims the phone; leaving gives it back', (tester) async {
      final dim = <bool>[];
      final early = t0.subtract(const Duration(minutes: 20));
      roadApi.tripNow = demoTrip(reached: 0, status: 'planned', atStartStop: true);
      var at = early;
      await startShift(tester, clock: () => at, dimScreen: (on) async => dim.add(on));
      expect(find.byKey(const Key('on-road')), findsOneWidget);
      at = early.add(const Duration(seconds: 30));
      await tester.pump(OnRoadScreen.redrawEvery);
      await tester.pump();
      expect(dim, [true]);
      await tester.pumpWidget(const SizedBox());
      expect(dim, [true, false]);
    });

    testWidgets('a running trip shows the on-the-road screen; shift details and back', (tester) async {
      roadApi.tripNow = demoTrip(reached: 3, standing: true);
      await startShift(tester);
      expect(find.byKey(const Key('on-road')), findsOneWidget);
      expect(findText('Wait here'), findsOneWidget);

      await tester.tap(find.byKey(const Key('road-shift-details')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('on-road')), findsNothing);
      expect(findText('This device shares the bus location.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('open-road')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('on-road')), findsOneWidget);
    });

    testWidgets('with the trip on the car\'s screen it shows the stops (vehicle-app#264)', (tester) async {
      final car = ValueNotifier(true);
      addTearDown(car.dispose);
      roadApi.tripNow = demoTrip();
      await startShift(tester, car: car);
      expect(find.byType(StopListView), findsOneWidget);
      car.value = false;
      await tester.pumpAndSettle();
      expect(find.byType(NextStopRing), findsOneWidget);
    });

    testWidgets('shift details for one trip; the next trip shows the road screen again', (tester) async {
      roadApi.tripNow = demoTrip(reached: 5, standing: true);
      await startShift(tester);
      await tester.tap(find.byKey(const Key('road-shift-details')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('on-road')), findsNothing);
      // Still the same trip on the next poll: the details stay.
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('on-road')), findsNothing);
      final next = demoTrip();
      roadApi.tripNow = RoadTrip(id: 'next-trip', status: next.status, stops: next.stops, startedAt: next.startedAt);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('on-road')), findsOneWidget);
    });

    testWidgets('at a stop, the status dash opens the phone check, which runs although the trip runs', (tester) async {
      roadApi.tripNow = demoTrip(reached: 3, standing: true);
      final check = FakeCheckApi([
        const EngineCheck(followed: true, tripStatus: 'running', positionStatus: 'received', positionFrom: 'this_shift', ridersStatus: 'visible'),
      ]);
      await startShift(tester, checkApi: check, phone: FakePhone());
      // Right after the start the check opens once by itself on the shift
      // screen; here the road screen is shown instead, so it waits.
      expect(find.byKey(const Key('on-road')), findsOneWidget);
      expect(controller.checkPending, isTrue);
      await tester.tap(find.byKey(const Key('dash-open-check')));
      await tester.pumpAndSettle();
      expect(find.byType(SystemCheckScreen), findsOneWidget);
      expect(findText('The bus is on a trip. Check again when it has stopped.'), findsNothing);
      expect(findText('Riders can see your bus'), findsWidgets);
      // The automatic check after the start does not come again.
      expect(controller.checkPending, isFalse);
    });

    testWidgets('the check right after the start runs although the engine still counts a trip as running (vehicle-app#122)', (tester) async {
      // The previous trip of the bus still runs in the engine (parked at its
      // last stop), but the road shows no trip of this shift.
      final check = FakeCheckApi([
        const EngineCheck(followed: true, tripStatus: 'running', positionStatus: 'received', positionFrom: 'this_shift', ridersStatus: 'visible'),
      ]);
      await startShift(tester, checkApi: check, phone: FakePhone());
      await tester.pumpAndSettle();
      expect(find.byType(SystemCheckScreen), findsOneWidget);
      expect(findText('The bus is on a trip. Check again when it has stopped.'), findsNothing);
      expect(findText('Riders can see your bus'), findsWidgets);
    });

    testWidgets('a check postponed by the road screen keeps the "on a trip" guard when it opens later (vehicle-app#122)', (tester) async {
      var now = t0;
      roadApi.tripNow = demoTrip(reached: 2);
      final check = FakeCheckApi([
        const EngineCheck(followed: true, tripStatus: 'running', positionStatus: 'received', positionFrom: 'this_shift', ridersStatus: 'visible'),
      ]);
      await startShift(tester, checkApi: check, phone: FakePhone(), clock: () => now);
      expect(find.byKey(const Key('on-road')), findsOneWidget);
      expect(controller.checkPending, isTrue, reason: 'the road screen postpones the check');
      // Driving on; later the road drops the trip while the engine still runs it.
      now = t0.add(const Duration(minutes: 5));
      roadApi.tripNow = null;
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.byType(SystemCheckScreen), findsOneWidget);
      expect(findText('The bus is on a trip. Check again when it has stopped.'), findsOneWidget);
    });

    testWidgets('after the trip ends, the shift screen comes back by itself', (tester) async {
      roadApi.tripNow = demoTrip();
      await startShift(tester);
      expect(find.byKey(const Key('on-road')), findsOneWidget);
      roadApi.tripNow = null;
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('on-road')), findsNothing);
      expect(findText('This device shares the bus location.'), findsOneWidget);
    });

    testWidgets('a due trip is only offered as a row', (tester) async {
      roadApi
        ..tripNow = demoTrip(reached: 0, status: 'planned')
        ..tripStatus = 'due';
      await startShift(tester);
      expect(find.byKey(const Key('on-road')), findsNothing);
      await tester.tap(find.byKey(const Key('open-road')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ring-toFirstStop')), findsOneWidget);
      expect(findText('First stop'), findsOneWidget);
      expect(findText('departs 07:40'), findsOneWidget);
    });
  });
}

/// Twice the size up to 20, less above, as on Android 14.
class _AndroidScaler extends TextScaler {
  const _AndroidScaler();

  @override
  double scale(double fontSize) => fontSize <= 20 ? fontSize * 2 : fontSize + 20;

  @override
  double get textScaleFactor => 2;
}
