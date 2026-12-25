import 'dart:async';

import 'package:buspilot_vehicle/src/messages/crew_messages.dart';
import 'package:buspilot_vehicle/src/messages/messages_models.dart';
import 'package:buspilot_vehicle/src/messages/my_shifts.dart';
import 'package:buspilot_vehicle/src/messages/push_service.dart' show PushNews;
import 'package:buspilot_vehicle/src/road/followed_trip.dart' show PhoneFix, drivesByFixes;
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/check/system_check.dart' show EngineCheckException;
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart' show MyShift, ShiftApiError, ShiftApiException;
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/message_fakes.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

/// The messages on the crew's screens (vehicle-app#213, #214, #215):
/// nothing to read or type for the driver while the bus drives.
void main() {
  late DateTime now;
  late FakeShiftApi shiftApi;
  late FakeRoadApi roadApi;
  late FakeMessagesApi api;
  late FakePush push;
  late CrewMessages messages;
  late ShiftController controller;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    now = DateTime(2026, 11, 30, 7, 40);
    shiftApi = FakeShiftApi();
    roadApi = FakeRoadApi()..tripNow = demoTrip(reached: 3, standing: true);
    api = FakeMessagesApi(shiftApi);
    push = FakePush();
  });

  Finder text(String s) => find.text(s, findRichText: true);
  Finder key(String k) => find.byKey(Key(k));

  Future<void> pump(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1, SetupPayload setup = testSetup}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    messages = fakeMessages(api, push, clock: () => now);
    controller = ShiftController(
      api: shiftApi, store: SetupStore(), setup: setup, tracking: FakeTracking(), clock: () => now, messages: messages,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: roadApi), branded: true, locale: locale),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    // Lists build only what is near the screen.
    if (f.evaluate().isEmpty) await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// A shift on Bus 2, on the shift screen, the bus at a stop.
  Future<void> inShift(WidgetTester tester) async {
    await pump(tester);
    await tapOn(tester, text('Bus 2'));
    await tapOn(tester, key('road-shift-details'));
  }

  /// The road screen polls; the bus has left the stop.
  Future<void> drives(WidgetTester tester) async {
    roadApi.tripNow = demoTrip(reached: 3);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
  }

  testWidgets('check-in: new notices are said, read on their page, then found in the menu', (tester) async {
    api.noticeList = [testNotice('n1', body: 'Old', read: true), testNotice('n2', body: 'Road works', forMe: true)];
    await pump(tester);
    expect(text('There is a new notice from the office.'), findsOneWidget);
    await tapOn(tester, text('Read'));
    // New ones first; still marked after they count as read.
    expect(tester.getTopLeft(text('Road works')).dy, lessThan(tester.getTopLeft(text('Old')).dy));
    expect(text('New'), findsOneWidget);
    expect(text('For you'), findsOneWidget);
    expect(api.calls, contains('read n2'));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(key('notices-new'), findsNothing);
    await tester.tap(find.byType(PopupMenuButton<dynamic>).evaluate().isEmpty ? find.byIcon(Icons.more_vert) : find.byType(PopupMenuButton<dynamic>));
    await tester.pumpAndSettle();
    expect(text('Notices from the office'), findsOneWidget);
  });

  testWidgets('on the road: a dot at stops only, and nothing pops up', (tester) async {
    await pump(tester);
    await tapOn(tester, text('Bus 2'));
    expect(key('road-notices-dot'), findsNothing);
    api.noticeList = [testNotice('n1')];
    push.arrivedNow.add(PushNews.notice);
    await tester.pumpAndSettle();
    expect(key('road-notices-dot'), findsOneWidget);
    expect(text('Road works on route A'), findsNothing);
    await drives(tester);
    expect(key('road-notices-dot'), findsNothing);
    // A tap on the notification while driving opens nothing.
    push.openedNow.add(PushNews.notice);
    await tester.pumpAndSettle();
    expect(text('Road works on route A'), findsNothing);
  });

  testWidgets('a tap on the notification opens the notices once', (tester) async {
    api.noticeList = [testNotice('n1')];
    await pump(tester);
    push.openedNow.add(PushNews.notice);
    await tester.pumpAndSettle();
    push.openedNow.add(PushNews.notice);
    await tester.pumpAndSettle();
    expect(text('Road works on route A'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(text('Road works on route A'), findsNothing);
  });

  testWidgets('my shifts: said at check-in, marked while the page is open, gone afterwards', (tester) async {
    api.shiftList = [
      testUpcoming('a', change: PlanChangeKind.changed),
      testUpcoming('b', day: 2, change: PlanChangeKind.cancelled),
      testUpcoming('c', day: 3, vehicleName: null),
    ];
    await pump(tester);
    expect(text('Your planned shifts have changed.'), findsOneWidget);
    await tapOn(tester, text('Show'));
    expect(text('Changed'), findsOneWidget);
    expect(find.textContaining('Before: 6:00'), findsOneWidget);
    expect(find.textContaining('Bus 2'), findsOneWidget);
    expect(text('Cancelled'), findsOneWidget);
    expect(text('Bus not chosen yet'), findsOneWidget);
    expect(api.calls, contains('seen c-a,c-b'));
    await tapOn(tester, key('push-reminder'));
    expect(api.kinds, (shiftReminder: false, planChanges: true));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(key('plan-changed'), findsNothing);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(text('My shifts'));
    await tester.pumpAndSettle();
    expect(text('Changed'), findsNothing);
    expect(key('my-shift-a'), findsOneWidget);
    expect(key('my-shift-b'), findsNothing);
  });

  testWidgets('a tap on the plan push opens my shifts; not while driving', (tester) async {
    api.shiftList = [testUpcoming('a', change: PlanChangeKind.added)];
    await pump(tester);
    push.openedNow.add(PushNews.plan);
    await tester.pumpAndSettle();
    expect(key('my-shift-a'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tapOn(tester, text('Bus 2'));
    await drives(tester);
    push.openedNow.add(PushNews.plan);
    await tester.pumpAndSettle();
    expect(key('my-shift-a'), findsNothing);
  });

  testWidgets('a tap on the reminder: the start page when the shift is today, else my shifts', (tester) async {
    api.shiftList = [testUpcoming('a')];
    await pump(tester);
    push.openedNow.add(PushNews.reminder);
    await tester.pumpAndSettle();
    expect(key('my-shift-a'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    shiftApi.plans = [PlannedShift(id: 'p1', startsAt: DateTime(2026, 11, 30, 8, 30), endsAt: DateTime(2026, 11, 30, 12), vehicle: bus1)];
    // The plan changed for today too: its card is there at once.
    push.arrivedNow.add(PushNews.plan);
    await tester.pumpAndSettle();
    expect(text('Start the drive on Bus 1'), findsOneWidget);
    push.openedNow.add(PushNews.reminder);
    await tester.pumpAndSettle();
    expect(key('my-shift-a'), findsNothing);
    expect(text('Start the drive on Bus 1'), findsOneWidget);
  });

  testWidgets('my shifts opened from the menu shows a shift as cancelled: gone from the start page too (vehicle-app#224)', (tester) async {
    final today = PlannedShift(id: 'a', startsAt: DateTime(2026, 11, 30, 8, 30), endsAt: DateTime(2026, 11, 30, 12), vehicle: bus1);
    shiftApi.plans = [today];
    api.shiftList = [testUpcoming('a')];
    await pump(tester);
    expect(text('Start the drive on Bus 1'), findsOneWidget);
    expect(await SetupStore().keptCheckIn('u1'), contains('"id":"a"'));
    // Cancelled while the app is open; no push yet.
    shiftApi.plans = [];
    api.shiftList = [testUpcoming('a', change: PlanChangeKind.cancelled)];
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(text('My shifts'));
    await tester.pumpAndSettle();
    expect(text('Cancelled'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(text('Start the drive on Bus 1'), findsNothing);
    // Nor in what is kept for a start without signal.
    expect(await SetupStore().keptCheckIn('u1'), allOf(isNotNull, isNot(contains('"id":"a"'))));
  });

  testWidgets('another plan while a start is on its way, which is then refused: read after it (vehicle-app#224)', (tester) async {
    shiftApi.plans = [PlannedShift(id: 'a', startsAt: DateTime(2026, 11, 30, 8, 30), endsAt: DateTime(2026, 11, 30, 12), vehicle: bus1)];
    api.shiftList = [testUpcoming('a')];
    await pump(tester);
    shiftApi.holdStarts();
    final start = controller.requestStart(bus1, plannedShiftId: 'a').then<Object?>((r) => r, onError: (Object e) => e);
    await tester.pump();
    expect(controller.busy, isTrue);
    shiftApi.plans = [];
    api.shiftList = [];
    await messages.shifts.refresh();
    expect(controller.plans, isNotEmpty);
    shiftApi.startGate!.completeError(const ShiftApiException(ShiftApiError.notAllowed));
    await start;
    await tester.pumpAndSettle();
    expect(controller.phase, ShiftPhase.checkIn);
    expect(controller.plans, isEmpty);
  });

  testWidgets('a tapped reminder reads the plan first: an old start page is brought up to date', (tester) async {
    await pump(tester);
    shiftApi.plans = [PlannedShift(id: 'p1', startsAt: DateTime(2026, 11, 30, 8, 30), endsAt: DateTime(2026, 11, 30, 12), vehicle: bus1)];
    push.openedNow.add(PushNews.reminder);
    await tester.pumpAndSettle();
    expect(text('Start the drive on Bus 1'), findsOneWidget);
    // Cancelled: a tap on that push, and back.
    shiftApi.plans = [];
    push.openedNow.add(PushNews.plan);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(text('Start the drive on Bus 1'), findsNothing);
  });

  testWidgets('a change further down is seen only once it is on the screen', (tester) async {
    api.shiftList = [for (var i = 1; i <= 12; i++) testUpcoming('$i', day: i, change: i == 12 ? PlanChangeKind.cancelled : null)];
    await pump(tester);
    push.openedNow.add(PushNews.plan);
    await tester.pumpAndSettle();
    expect(text('Changed shifts: 1. They are marked below.'), findsOneWidget);
    expect(api.calls.where((c) => c.startsWith('seen')), isEmpty);
    await tester.scrollUntilVisible(key('my-shift-12'), 300, scrollable: find.byType(Scrollable).last);
    await tester.drag(find.byType(ListView).last, const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(api.calls, contains('seen c-12'));
  });

  testWidgets('my shifts in Japanese with large text', (tester) async {
    api.shiftList = [for (final (i, k) in PlanChangeKind.values.indexed) testUpcoming('$i', day: i + 1, change: k)];
    await pump(tester, locale: const Locale('ja'), textScale: 2);
    push.openedNow.add(PushNews.plan);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(findText('変更前：6:00–12:00、Bus 2'), findsOneWidget);
  });

  testWidgets('telling riders: minutes, reason, both languages, send, then stop it', (tester) async {
    await inShift(tester);
    await tapOn(tester, key('tell-riders'));
    FilledButton send() => tester.widget(key('late-send'));
    expect(send().onPressed, isNull);
    await tapOn(tester, key('late-minutes-10'));
    await tapOn(tester, key('late-reason-traffic'));
    expect(text('道路の混雑のため、バスは約10分遅れています。ご迷惑をおかけします。'), findsOneWidget);
    expect(text('Because of heavy traffic, the bus is about 10 minutes late. We are sorry for the wait.'), findsOneWidget);
    // No signal: said in the dialog, the choice stays.
    api.offline = true;
    await tapOn(tester, key('late-send'));
    expect(key('late-send'), findsOneWidget);
    expect(api.lateIds, isEmpty);
    api.offline = false;
    await tapOn(tester, key('late-send'));
    expect(api.calls, contains('late 10 traffic'));
    expect(text('Riders will be told in a moment: about 10 min late.'), findsOneWidget);
    await tapOn(tester, text("Don't send"));
    expect(text('It was not sent to riders.'), findsOneWidget);
    expect(key('late-waits'), findsNothing);
  });

  testWidgets('one that is out can be taken back; the driver cannot while driving', (tester) async {
    api
      ..lateNow = LateMessage(id: 'l1', tripId: roadTripId, minutes: 15, at: DateTime(2026, 11, 30, 7, 35), state: LateState.out)
      ..withdrawAnswer = 'withdrawn';
    await inShift(tester);
    expect(text('Riders were told at 7:35 AM: about 15 min late.'), findsOneWidget);
    await drives(tester);
    expect(text('Take back'), findsNothing);
    await tapOn(tester, key('tell-riders'));
    expect(key('late-send'), findsNothing);
    roadApi.tripNow = demoTrip(reached: 4, standing: true);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    await tapOn(tester, text('Take back'));
    expect(text('Riders no longer see the message.'), findsOneWidget);
  });

  testWidgets('switched off in Office: not offered', (tester) async {
    api.lateOn = false;
    await inShift(tester);
    expect(key('tell-riders'), findsNothing);
  });

  testWidgets('the dialog closes when the bus starts moving', (tester) async {
    await inShift(tester);
    await tapOn(tester, key('tell-riders'));
    expect(key('late-send'), findsOneWidget);
    await drives(tester);
    expect(key('late-send'), findsNothing);
    expect(key('tell-riders'), findsOneWidget);
  });

  testWidgets('a note: closes when the bus drives, keeps its text, is sent at the next stop', (tester) async {
    await inShift(tester);
    await tapOn(tester, key('open-notes'));
    expect(text('Only the office and the crew of this drive can read it.'), findsOneWidget);
    await tester.enterText(key('note-text'), 'Picked up at school');
    await drives(tester);
    expect(key('note-text'), findsNothing);
    await tapOn(tester, key('open-notes'));
    expect(key('note-text'), findsNothing);
    roadApi.tripNow = demoTrip(reached: 4, standing: true);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    await tapOn(tester, key('open-notes'));
    expect(find.text('Picked up at school'), findsOneWidget);
    await tapOn(tester, key('note-send'));
    expect(shiftApi.notes.values.single.body, 'Picked up at school');
    expect(messages.noteDraft, isNull);
  });

  /// The dialog filled in and sent, the answer still on its way.
  Future<void> sending(WidgetTester tester) async {
    await inShift(tester);
    await tapOn(tester, key('tell-riders'));
    await tapOn(tester, key('late-minutes-10'));
    await tapOn(tester, key('late-reason-traffic'));
    api.lateGate = Completer<void>();
    await tester.tap(key('late-send'));
    await tester.pump();
  }

  testWidgets('while it is sent, a tap beside the dialog does not close it', (tester) async {
    await sending(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 20));
    api.lateGate!.complete();
    await tester.pumpAndSettle();
    expect(key('late-send'), findsNothing);
    expect(key('late-waits'), findsOneWidget);
  });

  testWidgets('the answer comes while the bus drives: nothing pops up, said at the next stop', (tester) async {
    await sending(tester);
    api.lateAnswer = LateStatus.switchedOff;
    await drives(tester);
    expect(key('late-send'), findsNothing);
    api.lateGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(key('late-problem'), findsNothing);
    roadApi.tripNow = demoTrip(reached: 4, standing: true);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(key('late-problem'), findsOneWidget);
  });

  testWidgets('without signal: closes, asks before it opens again, then stays open', (tester) async {
    await inShift(tester);
    await tapOn(tester, key('open-notes'));
    await tester.enterText(key('note-text'), 'Half');
    roadApi.fail = const EngineCheckException(null);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(key('note-text'), findsNothing);
    await tapOn(tester, key('open-notes'));
    expect(text('Is the bus stopped?'), findsOneWidget);
    await tester.tap(text('Back'));
    await tester.pumpAndSettle();
    expect(key('note-text'), findsNothing);
    await tapOn(tester, key('open-notes'));
    await tapOn(tester, key('bus-stands'));
    expect(find.text('Half'), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(key('note-text'), findsOneWidget);
    // The answer counts for 2 minutes only.
    await tester.pump(const Duration(minutes: 2));
    await tester.pumpAndSettle();
    expect(key('note-text'), findsNothing);
  });

  testWidgets('off the route, online: asks, and the answer counts for 2 minutes', (tester) async {
    roadApi.tripNow = demoTrip(reached: 3, offRoute: true);
    await inShift(tester);
    await tapOn(tester, key('open-notes'));
    await tapOn(tester, key('bus-stands'));
    await tester.enterText(key('note-text'), 'Half');
    await tester.pump(const Duration(minutes: 2, seconds: 1));
    await tester.pumpAndSettle();
    expect(key('note-text'), findsNothing);
    expect(messages.noteDraft?.text, 'Half');
  });

  testWidgets('shared phone kept only to send the end: no notice of the last person', (tester) async {
    api.noticeList = [testNotice('n1', body: 'Private', forMe: true)];
    await pump(tester, setup: testSetup.copyWith(phone: PhoneKind.shelf));
    await tapOn(tester, text('Bus 2'));
    shiftApi.offline = true;
    await controller.endShift();
    await tester.pumpAndSettle();
    expect(controller.phase, ShiftPhase.checkIn);
    expect(messages.user, isNull);
    expect(key('notices-new'), findsNothing);
    expect(push.unregistered, 1);
  });

  testWidgets('access removed: messages and push go', (tester) async {
    api.noticeList = [testNotice('n1')];
    await pump(tester);
    shiftApi.role = null;
    await controller.retry();
    await tester.pumpAndSettle();
    expect(controller.phase, ShiftPhase.notStaff);
    expect(messages.notices, isEmpty);
    expect(push.unregistered, 1);
  });

  test('the phone alone: driving, standing, too old', () {
    PhoneFix fix(int s, double north) => PhoneFix(point: GeoPoint(35 + north / 111320, 135), time: now.add(Duration(seconds: s)), accuracy: 8);
    expect(drivesByFixes([fix(-20, 0), fix(-10, 90), fix(0, 180)], now), isTrue);
    expect(drivesByFixes([fix(-20, 0), fix(-10, 6), fix(0, 3)], now), isFalse);
    expect(drivesByFixes([fix(-200, 0), fix(-190, 90)], now), isFalse);
    expect(drivesByFixes(const [], now), isFalse);
  });

  testWidgets('a note without signal is listed as not sent yet', (tester) async {
    await inShift(tester);
    await tapOn(tester, key('open-notes'));
    shiftApi.offline = true;
    await tester.enterText(key('note-text'), 'Hello');
    await tester.pump();
    await tapOn(tester, key('note-send'));
    expect(text('Not sent yet'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(key('note-waiting'), findsOneWidget);
  });

  testWidgets('an assistant may write while the bus drives', (tester) async {
    shiftApi
      ..shifts[shiftId] = testShift()
      ..crew[shiftId] = CrewRole.assistant
      ..open = MyShift(testShift(), CrewRole.assistant);
    await pump(tester);
    await drives(tester);
    if (key('road-shift-details').evaluate().isNotEmpty) await tapOn(tester, key('road-shift-details'));
    await tapOn(tester, key('tell-riders'));
    expect(key('late-send'), findsOneWidget);
  });

  testWidgets('without messages (a bus screen) none of it shows', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = ShiftController(api: shiftApi, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => now);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: roadApi), branded: true),
    );
    await tester.pumpAndSettle();
    await tapOn(tester, text('Bus 2'));
    await tapOn(tester, key('road-shift-details'));
    expect(key('open-notes'), findsNothing);
    expect(key('tell-riders'), findsNothing);
  });

  for (final locale in const [Locale('ja'), Locale('en')]) {
    testWidgets('large text fits (${locale.languageCode})', (tester) async {
      api.noticeList = [testNotice('n1', forMe: true)];
      await pump(tester, locale: locale, textScale: 2);
      await tapOn(tester, text('Bus 2'));
      await tapOn(tester, key('road-shift-details'));
      await tapOn(tester, key('tell-riders'));
      await tapOn(tester, key('late-minutes-10'));
      await tapOn(tester, key('late-reason-many_riders'));
      await tapOn(tester, key('late-send'));
      await tapOn(tester, key('open-notices'));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tapOn(tester, key('open-notes'));
      expect(tester.takeException(), isNull);
    });
  }
}
