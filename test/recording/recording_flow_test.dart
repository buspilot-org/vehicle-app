import 'dart:async';

import 'package:buspilot_vehicle/src/recording/recording_api.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/recording_fakes.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

/// A driver records a route's line (vehicle-app#228), on the screens.
void main() {
  late FakeShiftApi shiftApi;
  late FakeRoadApi roadApi;
  late FakeRecordingApi recordings;
  late FakeTracking tracking;
  late ShiftController controller;
  var now = DateTime(2026, 11, 30, 7, 40);

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    shiftApi = FakeShiftApi();
    roadApi = FakeRoadApi(riders: 'not_visible');
    recordings = FakeRecordingApi();
    tracking = FakeTracking();
    now = DateTime(2026, 11, 30, 7, 40);
  });

  Future<void> startShift(WidgetTester tester, {String lang = 'en', int? unsent}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    controller = ShiftController(
      api: shiftApi, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => now, recordings: recordings,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: roadApi, countPositions: unsent == null ? null : () async => unsent), branded: true, locale: Locale(lang)),
    );
    await tester.pumpAndSettle();
    await tester.tap(findText('Bus 2'));
    await tester.pumpAndSettle();
    expect(controller.phase, ShiftPhase.inShift);
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  /// No trip runs, so the driver says that the bus stands.
  Future<void> openList(WidgetTester tester) async {
    await tap(tester, 'record-route');
    await tap(tester, 'bus-stands');
  }

  void behind(WidgetTester tester) {
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  }

  Future<void> inFront(WidgetTester tester) async {
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
  }

  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds ~/ 15; i++) {
      now = now.add(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 15));
    }
    await tester.pump();
  }

  testWidgets('from the list to the thanks', (tester) async {
    await startShift(tester, lang: 'ja');
    await openList(tester);
    expect(findText('坂の上線'), findsOneWidget);
    await tap(tester, 'record-p1');
    expect(findText('最初の停留所から最後の停留所まで、いつもの道を一度走ってください。'), findsOneWidget);
    expect(findText('この走行は、利用者には表示されません。'), findsOneWidget);
    expect(tracking.recording, isNull);
    // The engine knows the new trip a moment later.
    roadApi
      ..tripNow = recordingTrip(status: 'planned', reached: 0)
      ..tripStatus = 'due';
    await tap(tester, 'record-start');
    expect(tracking.recording, roadTripId);
    expect(find.byKey(const Key('recording-on')), findsOneWidget);
    expect(find.byKey(const Key('record-route')), findsNothing);
    expect(findText('今回は記録しない'), findsOneWidget);

    roadApi
      ..tripNow = recordingTrip()
      ..tripStatus = 'running';
    await wait(tester, 15);
    expect(find.byKey(const Key('on-road')), findsOneWidget);
    expect(findText('経路の記録：坂の上線'), findsOneWidget);
    // Nothing about riders, and no planned time.
    expect(find.byKey(const Key('dash-riders')), findsNothing);
    expect(find.byKey(const Key('dash-location')), findsOneWidget);
    expect(find.byKey(const Key('road-finish-recording')), findsNothing);

    roadApi.tripNow = recordingTrip(reached: 5, standing: true);
    await wait(tester, 15);
    await tap(tester, 'road-finish-recording');
    expect(findText('この便を待っている乗客に、バスが来ないことをお知らせします。'), findsNothing);
    recordings.set(roadTripId, RecordingStatus.review);
    roadApi.tripNow = null;
    await tap(tester, 'end-trip-confirm');
    expect(tracking.recording, isNull);
    expect(tracking.running, isTrue, reason: 'the shift goes on');
    expect(find.byKey(const Key('recording-done')), findsOneWidget);
    expect(findTextContaining('これから事務所が線を確認します。'), findsWidgets);
  });

  testWidgets('a way of the next timetable says from when it is used (#237)', (tester) async {
    recordings.routes = [
      hillRoute,
      RouteToRecord(patternId: 'p2', route: hillRoute.route, name: '朝便', startsOn: DateTime(2027, 1, 4)),
      RouteToRecord(patternId: 'p3', route: hillRoute.route, name: '夕便', startsOn: DateTime(2027, 1, 4), inReview: true),
    ];
    await startShift(tester, lang: 'ja');
    await openList(tester);
    expect(recordings.today, now, reason: 'the routes of this day');
    expect(findTextContaining('1月4日(月)からの新しい時刻表で使います。その前に走ってもかまいません。'), findsOneWidget);
    expect(findText('夕便\n走行済みです。事務所が線を確認しています。'), findsOneWidget, reason: 'driven already: no hint to drive it');
    await tap(tester, 'record-p2');
    expect(findTextContaining('1月4日(月)からの新しい時刻表で使います。その前に走ってもかまいません。'), findsOneWidget);
    await tap(tester, 'record-start');
    expect(recordings.calls, contains(startsWith('start p2 ')));
  });

  testWidgets('planned in Office: said with how it works; the same start', (tester) async {
    recordings.recordings[roadTripId] = RouteRecording(
      tripId: roadTripId, status: RecordingStatus.recording, patternId: 'p1', route: hillRoute.route, validFrom: DateTime(2027, 1, 4),
    );
    roadApi
      ..tripNow = recordingTrip(status: 'planned', reached: 0)
      ..tripStatus = 'due';
    await startShift(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('recording-planned')), findsOneWidget);
    await tester.tap(findText('See how it works'));
    await tester.pumpAndSettle();
    await tap(tester, 'bus-stands');
    expect(findTextContaining('For the new timetable from Mon, Jan 4. You can drive it before then.'), findsOneWidget);
    await tap(tester, 'record-start');
    expect(recordings.calls, contains('start p1 v2'));
    expect(tracking.recording, roadTripId);
    expect(find.byKey(const Key('recording-planned')), findsNothing);
  });

  testWidgets('no signal at the start, or the office took the route away: said calmly, nothing starts', (tester) async {
    await startShift(tester);
    await openList(tester);
    await tap(tester, 'record-p1');
    recordings.fail = const ShiftApiException(ShiftApiError.network);
    await tap(tester, 'record-start');
    expect(findTextContaining('needs signal'), findsOneWidget);
    recordings.fail = const ShiftApiException(ShiftApiError.refused);
    await tap(tester, 'record-start');
    expect(findTextContaining('Please ask the office'), findsOneWidget);
    expect(tracking.recordings, isEmpty);
  });

  testWidgets('no route without a line: no row', (tester) async {
    recordings.routes = [];
    await startShift(tester);
    expect(find.byKey(const Key('record-route')), findsNothing);
  });

  testWidgets('behind another app, the end of the recording is still noticed', (tester) async {
    await startShift(tester);
    await openList(tester);
    await tap(tester, 'record-p1');
    roadApi.tripNow = recordingTrip();
    await tap(tester, 'record-start');
    behind(tester);
    await wait(tester, 60);
    expect(tracking.recording, roadTripId);
    recordings.set(roadTripId, RecordingStatus.review);
    roadApi.tripNow = null;
    await wait(tester, 120);
    expect(tracking.recording, isNull);
    // Then the engine is left alone.
    roadApi.calls.clear();
    await wait(tester, 300);
    expect(roadApi.calls, isEmpty);
    await inFront(tester);
    expect(roadApi.calls, isNotEmpty);
  });

  testWidgets('during a trip the row waits', (tester) async {
    roadApi.tripNow = demoTrip(standing: true);
    await startShift(tester);
    await controller.recording!.readToRecord();
    await tester.pump();
    await tap(tester, 'road-shift-details');
    expect(tester.widget<ListTile>(find.byKey(const Key('record-route'))).enabled, isFalse);
    expect(findText('You can start when this trip is over.'), findsOneWidget);
  });

  testWidgets('planned in Office, and it starts behind another app: more often all the same', (tester) async {
    recordings.set(roadTripId, RecordingStatus.recording);
    roadApi
      ..tripNow = recordingTrip(status: 'planned', reached: 0)
      ..tripStatus = 'due';
    await startShift(tester);
    behind(tester);
    roadApi
      ..tripNow = recordingTrip()
      ..tripStatus = 'running';
    await wait(tester, 75);
    expect(tracking.recording, roadTripId);
    await inFront(tester);
  });

  testWidgets('the start is answered behind another app: its end is noticed all the same', (tester) async {
    await startShift(tester);
    await openList(tester);
    await tap(tester, 'record-p1');
    recordings.hold = Completer<void>();
    await tester.tap(find.byKey(const Key('record-start')));
    await tester.pump();
    behind(tester);
    roadApi.tripNow = recordingTrip();
    recordings.hold!.complete();
    await wait(tester, 30);
    expect(tracking.recording, roadTripId);
    recordings.set(roadTripId, RecordingStatus.review);
    roadApi.tripNow = null;
    await wait(tester, 75);
    expect(tracking.recording, isNull);
    await inFront(tester);
  });

  testWidgets('much of the way is not sent yet: the driver may wait or finish', (tester) async {
    await startShift(tester, unsent: 300);
    await openList(tester);
    await tap(tester, 'record-p1');
    roadApi.tripNow = recordingTrip(reached: 5, standing: true);
    await tap(tester, 'record-start');
    await tap(tester, 'road-finish-recording');
    await tap(tester, 'end-trip-confirm');
    await tap(tester, 'record-wait');
    expect(shiftApi.tripsEnded, isEmpty);
    await tap(tester, 'road-finish-recording');
    await tap(tester, 'end-trip-confirm');
    recordings.set(roadTripId, RecordingStatus.review);
    roadApi.tripNow = null;
    await tap(tester, 'record-end-anyway');
    expect(shiftApi.tripsEnded, hasLength(1));
    expect(find.byKey(const Key('recording-done')), findsOneWidget);
  });

  testWidgets('the shift ends: the usual pace; a new one does not take it over', (tester) async {
    await startShift(tester);
    await openList(tester);
    await tap(tester, 'record-p1');
    await tap(tester, 'record-start');
    await controller.endShift();
    await tester.pumpAndSettle();
    expect(tracking.recording, isNull);
    // Left on the phone by an app that was closed.
    tracking.recording = 'old';
    await tester.tap(findText('Bus 2'));
    await tester.pumpAndSettle();
    expect(tracking.recording, isNull);
  });
}
