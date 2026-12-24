import 'package:buspilot_vehicle/src/messages/crew_messages.dart';
import 'package:buspilot_vehicle/src/messages/messages_models.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart' show MyShift;
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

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

  Future<void> pump(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    messages = fakeMessages(api, push, clock: () => now);
    controller = ShiftController(
      api: shiftApi, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => now, messages: messages,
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
    push.arrivedNow.add(null);
    await tester.pumpAndSettle();
    expect(key('road-notices-dot'), findsOneWidget);
    expect(text('Road works on route A'), findsNothing);
    await drives(tester);
    expect(key('road-notices-dot'), findsNothing);
    // A tap on the notification while driving opens nothing.
    push.openedNow.add(null);
    await tester.pumpAndSettle();
    expect(text('Road works on route A'), findsNothing);
  });

  testWidgets('a tap on the notification opens the notices once', (tester) async {
    api.noticeList = [testNotice('n1')];
    await pump(tester);
    push.openedNow.add(null);
    await tester.pumpAndSettle();
    push.openedNow.add(null);
    await tester.pumpAndSettle();
    expect(text('Road works on route A'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(text('Road works on route A'), findsNothing);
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
      ..lateNow = LateMessage(id: 'l1', tripId: roadTripId, minutes: 15, at: DateTime(2026, 11, 30, 7, 35), out: true)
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
