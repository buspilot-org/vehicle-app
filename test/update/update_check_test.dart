import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/update/app_version.dart';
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

/// Answers `min_build` from a field (null: the read failed); counts reads.
class FakePolicy implements AppVersionPolicy {
  FakePolicy(this.min);

  int? min;
  Completer<int?>? hold;
  final List<String> reads = [];

  @override
  Future<int?> minBuild({required String app, required String platform}) {
    reads.add('$app $platform');
    return hold?.future ?? Future.value(min);
  }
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

    test('reads min_build for the app and platform without signing in', () async {
      final min = await policy(
        () => http.Response(
          jsonEncode([
            {'min_build': 9},
          ]),
          200,
        ),
      ).minBuild(app: 'crew', platform: 'android');
      expect(min, 9);
      expect(last.url.path, '/rest/v1/app_version_policy');
      expect(last.url.queryParameters, {'select': 'min_build', 'app': 'eq.crew', 'platform': 'eq.android', 'limit': '1'});
      expect(last.headers['apikey'], 'sb_publishable_test');
      expect(last.headers.containsKey('Authorization'), isFalse);
    });

    test('no row is no minimum', () async {
      expect(await policy(() => http.Response('[]', 200)).minBuild(app: 'crew', platform: 'android'), 0);
    });

    test('no table yet, an error or a bad answer is not read', () async {
      expect(await policy(() => http.Response('{"code":"42P01"}', 404)).minBuild(app: 'crew', platform: 'android'), isNull);
      expect(await policy(() => http.Response('oops', 500)).minBuild(app: 'crew', platform: 'android'), isNull);
      expect(await policy(() => http.Response('not json', 200)).minBuild(app: 'crew', platform: 'android'), isNull);
      expect(await policy(() => http.Response('[{"min_build":null}]', 200)).minBuild(app: 'crew', platform: 'android'), isNull);
      expect(await policy(() => throw const SocketLikeException()).minBuild(app: 'crew', platform: 'android'), isNull);
    });

    test('a slow server counts as not read', () async {
      final p = RestAppVersionPolicy(
        supabaseUrl: 'https://example.supabase.co',
        publishableKey: 'k',
        timeout: const Duration(milliseconds: 10),
        client: MockClient((_) => Completer<http.Response>().future),
      );
      expect(await p.minBuild(app: 'crew', platform: 'android'), isNull);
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

    Widget gate(UpdateCheck? check, {ShiftController? shift}) => localizedApp(
      UpdateGate(
        check: check,
        shift: shift,
        openStore: () async {
          opened.add('play');
          return storeOpens;
        },
        child: const Scaffold(body: Text('app')),
      ),
      locale: const Locale('ja'),
      branded: true,
    );

    UpdateCheck check(FakePolicy policy) => UpdateCheck(policy: policy, buildNumber: () async => 7, platform: 'android');

    testWidgets('below the minimum: the update screen, in Japanese, opens the Play listing', (tester) async {
      await tester.pumpWidget(gate(check(FakePolicy(8))));
      await tester.pumpAndSettle();
      expect(findText('アプリの更新が必要です'), findsOneWidget);
      expect(findText('このバージョンは使えなくなりました。Playストアでアプリを更新してください。'), findsOneWidget);
      expect(find.text('app'), findsNothing);
      await tester.tap(findText('Playストアを開く'));
      await tester.pumpAndSettle();
      expect(opened, ['play']);
      expect(findTextContaining('Playストアを開けませんでした'), findsNothing);
    });

    testWidgets('a store that does not open says what to do', (tester) async {
      storeOpens = false;
      await tester.pumpWidget(gate(check(FakePolicy(8))));
      await tester.pumpAndSettle();
      await tester.tap(findText('Playストアを開く'));
      await tester.pumpAndSettle();
      expect(findTextContaining('Playストアを開けませんでした'), findsOneWidget);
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

    testWidgets('without a server to ask, the app', (tester) async {
      await tester.pumpWidget(gate(null));
      expect(find.text('app'), findsOneWidget);
    });
  });
}

class SocketLikeException implements Exception {
  const SocketLikeException();
}
