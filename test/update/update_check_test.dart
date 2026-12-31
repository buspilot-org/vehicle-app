import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/app_session.dart';
import 'package:buspilot_vehicle/src/app_home.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_controller.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_screen.dart';
import 'package:buspilot_vehicle/src/onboarding/onboarding.dart';
import 'package:buspilot_vehicle/src/shift/check_in_screen.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/update/app_version.dart';
import 'package:buspilot_vehicle/src/update/update_available_notice.dart';
import 'package:buspilot_vehicle/src/update/update_gate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// Answers `min_build` and `latest_build` from fields (min null: the read
/// failed); counts reads.
class FakePolicy implements AppVersionPolicy {
  FakePolicy(this.min, {this.latest = 0});

  int? min;
  int latest;
  Completer<int?>? hold;
  final List<String> reads = [];

  @override
  Future<PolicyBuilds?> builds({required String app, required String platform}) async {
    reads.add('$app $platform');
    final m = await (hold?.future ?? Future.value(min));
    return m == null ? null : (minBuild: m, latestBuild: latest);
  }

  bool closed = false;

  @override
  void close() => closed = true;
}

/// A shift controller whose phase the test sets.
class TestShift extends ShiftController {
  TestShift(FakeTracking tracking) : super(api: FakeShiftApi(), store: SetupStore(), setup: testSetup, tracking: tracking);

  void setPhase(ShiftPhase p) {
    phase = p;
    notifyListeners();
  }
}

void main() {
  group('RestAppVersionPolicy', () {
    late http.Request last;
    RestAppVersionPolicy policy(http.Response Function() answer) => RestAppVersionPolicy(
      supabaseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test',
      client: MockClient((req) async {
        last = req;
        return answer();
      }),
    );

    test('reads min_build and latest_build for the app and platform without signing in', () async {
      final builds = await policy(
        () => http.Response(
          jsonEncode([
            {'min_build': 9, 'latest_build': 12, 'note': null},
          ]),
          200,
        ),
      ).builds(app: 'crew', platform: 'android');
      expect(builds, (minBuild: 9, latestBuild: 12));
      expect(last.url.path, '/rest/v1/app_version_policy');
      expect(last.url.queryParameters, {'select': '*', 'app': 'eq.crew', 'platform': 'eq.android', 'limit': '1'});
      expect(last.headers['apikey'], 'sb_publishable_test');
      expect(last.headers.containsKey('Authorization'), isFalse);
    });

    test('no row is no minimum and no newer build', () async {
      expect(await policy(() => http.Response('[]', 200)).builds(app: 'crew', platform: 'android'), (minBuild: 0, latestBuild: 0));
    });

    test('a server without latest_build yet still gives the minimum', () async {
      expect(await policy(() => http.Response('[{"min_build":5}]', 200)).builds(app: 'crew', platform: 'android'), (minBuild: 5, latestBuild: 0));
      expect(await policy(() => http.Response('[{"min_build":5,"latest_build":null}]', 200)).builds(app: 'crew', platform: 'android'), (
        minBuild: 5,
        latestBuild: 0,
      ));
    });

    test('no table yet, an error or a bad answer is not read', () async {
      expect(await policy(() => http.Response('{"code":"42P01"}', 404)).builds(app: 'crew', platform: 'android'), isNull);
      expect(await policy(() => http.Response('oops', 500)).builds(app: 'crew', platform: 'android'), isNull);
      expect(await policy(() => http.Response('not json', 200)).builds(app: 'crew', platform: 'android'), isNull);
      expect(await policy(() => http.Response('[{"min_build":null}]', 200)).builds(app: 'crew', platform: 'android'), isNull);
      expect(await policy(() => throw const SocketLikeException()).builds(app: 'crew', platform: 'android'), isNull);
    });

    test('a slow server counts as not read', () async {
      final p = RestAppVersionPolicy(
        supabaseUrl: 'https://example.supabase.co',
        publishableKey: 'k',
        timeout: const Duration(milliseconds: 10),
        client: MockClient((_) => Completer<http.Response>().future),
      );
      expect(await p.builds(app: 'crew', platform: 'android'), isNull);
    });
  });

  test('platform names', () {
    expect(policyPlatform(TargetPlatform.android), 'android');
    expect(policyPlatform(TargetPlatform.iOS), 'ios');
  });

  group('UpdateCheck', () {
    var now = DateTime(2026, 12, 4, 9);
    UpdateCheck make(FakePolicy policy, {int? build = 7}) =>
        UpdateCheck(policy: policy, buildNumber: () async => build, platform: 'android', clock: () => now);

    setUp(() => now = DateTime(2026, 12, 4, 9));

    test('below the minimum needs an update', () async {
      final c = make(FakePolicy(8));
      await c.check();
      expect(c.updateRequired, isTrue);
    });

    test('at or above the minimum does not', () async {
      for (final min in [7, 6, 0]) {
        final c = make(FakePolicy(min));
        await c.check();
        expect(c.updateRequired, isFalse, reason: 'min $min');
      }
    });

    test('a failed read never blocks', () async {
      final c = make(FakePolicy(null));
      await c.check();
      expect(c.updateRequired, isFalse);
    });

    test('an unknown build number never blocks', () async {
      final c = make(FakePolicy(8), build: null);
      await c.check();
      expect(c.updateRequired, isFalse);
    });

    test('after a failed read, reads again after five minutes', () async {
      final policy = FakePolicy(null);
      final c = make(policy);
      await c.check();
      now = now.add(const Duration(minutes: 4));
      await c.check();
      expect(policy.reads, hasLength(1));
      policy.min = 8;
      now = now.add(const Duration(minutes: 1));
      await c.check();
      expect(policy.reads, hasLength(2));
      expect(c.updateRequired, isTrue);
    });

    test('dispose closes the policy', () {
      final policy = FakePolicy(0);
      make(policy).dispose();
      expect(policy.closed, isTrue);
    });

    test('reads at most once an hour', () async {
      final policy = FakePolicy(0);
      final c = make(policy);
      await c.check();
      now = now.add(const Duration(minutes: 59));
      await c.check();
      expect(policy.reads, ['crew android']);
      policy.min = 8;
      now = now.add(const Duration(minutes: 1));
      await c.check();
      expect(policy.reads, hasLength(2));
      expect(c.updateRequired, isTrue);
    });

    test('below the newest build, a newer one is available', () async {
      final c = make(FakePolicy(0, latest: 8));
      var told = 0;
      c.addListener(() => told++);
      await c.check();
      expect(c.updateAvailable, isTrue);
      expect(c.updateRequired, isFalse);
      expect(told, 1);
    });

    test('at or above the newest build, nothing is available', () async {
      for (final latest in [7, 6, 0]) {
        final c = make(FakePolicy(0, latest: latest));
        await c.check();
        expect(c.updateAvailable, isFalse, reason: 'latest $latest');
      }
    });

    test('below the minimum, only the update is required', () async {
      final c = make(FakePolicy(8, latest: 9));
      await c.check();
      expect(c.updateRequired, isTrue);
      expect(c.updateAvailable, isFalse);
    });

    test('a failed read shows nothing new; a later one keeps the last answer', () async {
      final policy = FakePolicy(null, latest: 8);
      final c = make(policy);
      await c.check();
      expect(c.updateAvailable, isFalse);
      policy.min = 0;
      now = now.add(const Duration(minutes: 5));
      await c.check();
      expect(c.updateAvailable, isTrue);
      policy.min = null;
      now = now.add(const Duration(hours: 1));
      await c.check();
      expect(c.updateAvailable, isTrue);
    });

    test('a failed read later keeps the last answer; a lowered minimum clears it', () async {
      final policy = FakePolicy(8);
      final c = make(policy);
      await c.check();
      policy.min = null;
      now = now.add(const Duration(hours: 1));
      await c.check();
      expect(c.updateRequired, isTrue);
      policy.min = 0;
      now = now.add(const Duration(hours: 1));
      await c.check();
      expect(c.updateRequired, isFalse);
    });
  });

  group('UpdateGate', () {
    late FakeTracking tracking;
    late List<String> opened;
    var storeOpens = true;

    setUp(() {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      tracking = FakeTracking();
      opened = [];
      storeOpens = true;
    });

    Widget gate(UpdateCheck? check, {ShiftController? shift, VoidCallback? onShown, Widget? child}) => localizedApp(
      UpdateGate(
        check: check,
        shift: shift,
        onShown: onShown,
        openStore: () async {
          opened.add('play');
          return storeOpens;
        },
        child: child ?? const Scaffold(body: Text('app')),
      ),
      locale: const Locale('ja'),
      branded: true,
    );

    UpdateCheck check(FakePolicy policy) => UpdateCheck(policy: policy, buildNumber: () async => 7, platform: 'android');

    testWidgets('below the minimum: the update screen, in Japanese, opens the Play listing', (tester) async {
      await tester.pumpWidget(gate(check(FakePolicy(8))));
      await tester.pumpAndSettle();
      expect(findText('アプリの更新が必要です'), findsOneWidget);
      expect(findText('このバージョンは使えなくなりました。Play ストアでアプリを更新してください。'), findsOneWidget);
      expect(find.text('app'), findsNothing);
      await tester.tap(findText('Play ストアを開く'));
      await tester.pumpAndSettle();
      expect(opened, ['play']);
      expect(findTextContaining('Play ストアを開けませんでした'), findsNothing);
    });

    testWidgets('a store that does not open says what to do', (tester) async {
      storeOpens = false;
      await tester.pumpWidget(gate(check(FakePolicy(8))));
      await tester.pumpAndSettle();
      await tester.tap(findText('Play ストアを開く'));
      await tester.pumpAndSettle();
      expect(findTextContaining('Play ストアを開けませんでした'), findsOneWidget);
    });

    testWidgets('at or above the minimum, or a failed read: the app', (tester) async {
      for (final min in [7, 6, null]) {
        await tester.pumpWidget(gate(check(FakePolicy(min))));
        await tester.pumpAndSettle();
        expect(find.text('app'), findsOneWidget, reason: 'min $min');
        expect(findText('アプリの更新が必要です'), findsNothing);
      }
    });

    testWidgets('the start does not wait for the read', (tester) async {
      final policy = FakePolicy(8)..hold = Completer();
      await tester.pumpWidget(gate(check(policy)));
      expect(find.text('app'), findsOneWidget);
      policy.hold!.complete(8);
      await tester.pumpAndSettle();
      expect(findText('アプリの更新が必要です'), findsOneWidget);
    });

    testWidgets('during a running shift the app stays; the screen shows once the shift has ended', (tester) async {
      final shift = TestShift(tracking)..setPhase(ShiftPhase.inShift);
      await tester.pumpWidget(gate(check(FakePolicy(8)), shift: shift));
      await tester.pumpAndSettle();
      expect(find.text('app'), findsOneWidget);
      expect(findText('アプリの更新が必要です'), findsNothing);

      shift.setPhase(ShiftPhase.checkIn);
      await tester.pumpAndSettle();
      expect(findText('アプリの更新が必要です'), findsOneWidget);
      expect(find.text('app'), findsNothing);
    });

    testWidgets('while the shift loads or positions still go out, it waits too', (tester) async {
      final shift = TestShift(tracking); // loading
      await tester.pumpWidget(gate(check(FakePolicy(8)), shift: shift));
      await tester.pumpAndSettle();
      expect(findText('アプリの更新が必要です'), findsNothing);

      tracking.running = true;
      shift.setPhase(ShiftPhase.signedOut);
      await tester.pumpAndSettle();
      expect(findText('アプリの更新が必要です'), findsNothing);

      tracking.running = false;
      (tracking.changes as ChangeNotifier).notifyListeners();
      await tester.pumpAndSettle();
      expect(findText('アプリの更新が必要です'), findsOneWidget);
    });

    testWidgets('reads again on return to the foreground after an hour', (tester) async {
      var now = DateTime(2026, 12, 4, 9);
      final policy = FakePolicy(0);
      final c = UpdateCheck(policy: policy, buildNumber: () async => 7, platform: 'android', clock: () => now);
      await tester.pumpWidget(gate(c));
      await tester.pumpAndSettle();
      expect(policy.reads, hasLength(1));

      Future<void> backToForeground() async {
        for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        await tester.pumpAndSettle();
      }

      await backToForeground();
      expect(policy.reads, hasLength(1));

      policy.min = 8;
      now = now.add(const Duration(hours: 1));
      await backToForeground();
      expect(policy.reads, hasLength(2));
      expect(findText('アプリの更新が必要です'), findsOneWidget);
    });

    testWidgets('the app stays mounted underneath; onShown is called once', (tester) async {
      final shift = TestShift(tracking)..setPhase(ShiftPhase.inShift);
      var shown = 0;
      await tester.pumpWidget(gate(check(FakePolicy(8)), shift: shift, onShown: () => shown++, child: const _Counter()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('count 0'));
      await tester.pump();
      expect(find.text('count 1'), findsOneWidget);
      expect(shown, 0);

      shift.setPhase(ShiftPhase.checkIn);
      await tester.pumpAndSettle();
      expect(findText('アプリの更新が必要です'), findsOneWidget);
      expect(find.text('count 1', skipOffstage: false), findsOneWidget, reason: 'state kept, not loaded again');
      shift.setPhase(ShiftPhase.checkIn);
      await tester.pumpAndSettle();
      expect(shown, 1);

      // A shift starts again (an older start finished): the app shows as it was.
      shift.setPhase(ShiftPhase.inShift);
      await tester.pumpAndSettle();
      expect(find.text('count 1'), findsOneWidget);
    });

    testWidgets('screens opened on top close when the update screen shows', (tester) async {
      var now = DateTime(2026, 12, 4, 9);
      final policy = FakePolicy(0);
      final c = UpdateCheck(policy: policy, buildNumber: () async => 7, platform: 'android', clock: () => now);
      await tester.pumpWidget(gate(c, shift: TestShift(tracking)..setPhase(ShiftPhase.checkIn)));
      await tester.pumpAndSettle();
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      String? result = 'open';
      unawaited(nav.push<String>(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('checklist')))).then((r) => result = r));
      await tester.pumpAndSettle();
      expect(find.text('checklist'), findsOneWidget);

      policy.min = 8;
      now = now.add(const Duration(hours: 1));
      await c.check();
      await tester.pumpAndSettle();
      expect(find.text('checklist'), findsNothing);
      expect(result, isNull, reason: 'closed as if cancelled');
      expect(findText('アプリの更新が必要です'), findsOneWidget);
    });

    testWidgets('without a server to ask, the app', (tester) async {
      await tester.pumpWidget(gate(null));
      expect(find.text('app'), findsOneWidget);
    });

    group('new version available (vehicle-app#103)', () {
      const line = 'アプリの新しいバージョンがあります。都合のよいときに更新してください。';

      /// The screen before a shift, under the gate.
      Future<TestShift> beforeShift(WidgetTester tester, FakePolicy policy, {ShiftPhase phase = ShiftPhase.checkIn}) async {
        final shift = TestShift(tracking)..setPhase(phase);
        await tester.pumpWidget(
          gate(
            check(policy),
            shift: shift,
            child: CheckInScreen(controller: shift, menu: const []),
          ),
        );
        await tester.pumpAndSettle();
        return shift;
      }

      testWidgets('below the newest build before a shift: a calm line that opens the Play listing', (tester) async {
        await beforeShift(tester, FakePolicy(0, latest: 8));
        expect(findText(line), findsOneWidget);
        expect(find.byType(CheckInScreen), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        expect(findText('アプリの更新が必要です'), findsNothing);
        await tester.tap(findText('更新する'));
        await tester.pumpAndSettle();
        expect(opened, ['play']);
        expect(findTextContaining('Play ストアを開けませんでした'), findsNothing);
      });

      testWidgets('a store that does not open says what to do, in the same line', (tester) async {
        storeOpens = false;
        await beforeShift(tester, FakePolicy(0, latest: 8));
        await tester.tap(findText('更新する'));
        await tester.pumpAndSettle();
        expect(findTextContaining('Play ストアを開けませんでした'), findsOneWidget);
      });

      testWidgets('during a shift: nothing; it shows again after the shift', (tester) async {
        final shift = await beforeShift(tester, FakePolicy(0, latest: 8), phase: ShiftPhase.inShift);
        expect(findText(line), findsNothing);
        expect(find.byType(CheckInScreen), findsOneWidget);

        // Positions still going out count as a shift, too.
        tracking.running = true;
        shift.setPhase(ShiftPhase.checkIn);
        await tester.pumpAndSettle();
        expect(findText(line), findsNothing);

        tracking.running = false;
        (tracking.changes as ChangeNotifier).notifyListeners();
        await tester.pumpAndSettle();
        expect(findText(line), findsOneWidget);
      });

      testWidgets('at or above the newest build: nothing; a newer build in the store shows the line', (tester) async {
        for (final latest in [7, 6, 0]) {
          final policy = FakePolicy(0, latest: latest);
          await beforeShift(tester, policy);
          expect(policy.reads, isNotEmpty, reason: 'read for latest $latest');
          expect(findText(line), findsNothing, reason: 'latest $latest');
          expect(find.byType(CheckInScreen), findsOneWidget);
        }
        // The same screen, the next check reads a higher latest_build: the
        // line shows; lowered again, it goes.
        var now = DateTime(2026, 12, 4, 9);
        final policy = FakePolicy(0, latest: 7);
        final c = UpdateCheck(policy: policy, buildNumber: () async => 7, platform: 'android', clock: () => now);
        final shift = TestShift(tracking)..setPhase(ShiftPhase.checkIn);
        await tester.pumpWidget(
          gate(
            c,
            shift: shift,
            child: CheckInScreen(controller: shift, menu: const []),
          ),
        );
        await tester.pumpAndSettle();
        expect(findText(line), findsNothing);
        policy.latest = 8;
        now = now.add(const Duration(hours: 1));
        await c.check();
        await tester.pumpAndSettle();
        expect(findText(line), findsOneWidget);
        policy.latest = 7;
        now = now.add(const Duration(hours: 1));
        await c.check();
        await tester.pumpAndSettle();
        expect(findText(line), findsNothing);
      });

      testWidgets('below the minimum: only the update screen', (tester) async {
        await beforeShift(tester, FakePolicy(8, latest: 9));
        expect(findText('アプリの更新が必要です'), findsOneWidget);
        expect(find.byKey(const Key('update-available'), skipOffstage: false), findsNothing);
      });

      testWidgets('a failed read: nothing, and the screen stays usable', (tester) async {
        final policy = FakePolicy(null, latest: 8);
        await beforeShift(tester, policy);
        expect(policy.reads, isNotEmpty);
        expect(findText(line), findsNothing);
        expect(findText('アプリの更新が必要です'), findsNothing);
        expect(find.byType(CheckInScreen), findsOneWidget);
      });

      testWidgets('without a gate above: nothing', (tester) async {
        await tester.pumpWidget(localizedApp(const Scaffold(body: UpdateAvailableNotice()), locale: const Locale('ja'), branded: true));
        expect(findText(line), findsNothing);
      });

      testWidgets('in English', (tester) async {
        await tester.pumpWidget(localizedApp(const UpdateAvailable(available: true, child: Scaffold(body: UpdateAvailableNotice())), branded: true));
        expect(find.text('A new version of the app is available. You can update it when it is convenient.'), findsOneWidget);
        expect(find.text('Update'), findsOneWidget);
      });
    });
  });

  group('AppHome', () {
    Future<List<String>> run(WidgetTester tester, AppMode? mode, Type screen) async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      if (mode != null) await SetupStore().setMode(mode);
      final made = <String>[];
      final session = AppSession(
        trackingController: TrackingController(),
        updateCheck: (url, key) {
          made.add(url);
          return UpdateCheck(policy: FakePolicy(8), buildNumber: () async => 7, platform: 'android');
        },
      );
      addTearDown(session.dispose);
      unawaited(session.load());
      await tester.pumpWidget(localizedApp(AppHome(session: session), branded: true));
      for (var i = 0; i < 50 && find.byType(screen).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(find.byType(screen), findsOneWidget);
      return made;
    }

    testWidgets('a phone fixed in one bus is not checked', (tester) async {
      expect(await run(tester, AppMode.dedicated, TrackingScreen), isEmpty);
      expect(findText('Please update the app'), findsNothing);
    });

    testWidgets('before setup, a build without a service has nothing to ask', (tester) async {
      expect(await run(tester, null, WelcomeFlow), isEmpty);
    });
  });
}

class SocketLikeException implements Exception {
  const SocketLikeException();
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int n = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: TextButton(onPressed: () => setState(() => n++), child: Text('count $n')),
  );
}
