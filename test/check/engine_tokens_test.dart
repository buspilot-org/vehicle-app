import 'dart:async';

import 'package:buspilot_vehicle/src/check/system_check_api.dart';
import 'package:flutter_test/flutter_test.dart';

/// Token refreshes for the engine wait for each other (vehicle-app#135).
void main() {
  late DateTime now;
  late int refreshes;
  late String? Function() answer;
  late EngineTokens tokens;

  setUp(() {
    now = DateTime(2026, 11, 30, 7);
    refreshes = 0;
    answer = () => null;
    tokens = EngineTokens(
      current: () => 'old',
      expired: () => false,
      refresh: () async {
        refreshes++;
        return answer();
      },
      clock: () => now,
    );
  });

  testWidgets('a refresh without an answer counts as failed after a while', (tester) async {
    final stuck = EngineTokens(current: () => 'old', expired: () => false, refresh: () => Completer<String?>().future);
    var done = false;
    unawaited(stuck.token(refresh: true).then((t) => done = t == null));
    await tester.pump(EngineTokens.refreshTimeout + const Duration(seconds: 1));
    expect(done, isTrue);
  });

  test('a valid token: no refresh', () async {
    expect(await tokens.token(refresh: false), 'old');
    expect(refreshes, 0);
  });

  test('a broken session: one refresh, then waits 1, 2, 4, 8, 15 min; no request with the refused token meanwhile', () async {
    expect(await tokens.token(refresh: true), isNull);
    expect(refreshes, 1);
    // The next polls (15 s apart) within the minute: no refresh.
    for (var i = 0; i < 3; i++) {
      now = now.add(const Duration(seconds: 15));
      expect(await tokens.token(refresh: true), isNull);
    }
    expect(refreshes, 1);
    final waited = <Duration>[];
    for (var i = 0; i < 5; i++) {
      final gap = tokens.gap;
      waited.add(gap);
      now = now.add(gap);
      await tokens.token(refresh: true);
    }
    expect(waited, const [Duration(minutes: 2), Duration(minutes: 4), Duration(minutes: 8), Duration(minutes: 15), Duration(minutes: 15)]);
    expect(refreshes, 6);
  });

  test('a refresh that works resets the wait', () async {
    await tokens.token(refresh: true);
    now = now.add(tokens.gap);
    answer = () => 'new';
    expect(await tokens.token(refresh: true), 'new');
    expect(tokens.gap, EngineTokens.minGap);
  });

  test('right after a refresh that worked: the new token, no second refresh', () async {
    var current = 'old';
    tokens = EngineTokens(
      current: () => current,
      expired: () => false,
      refresh: () async {
        refreshes++;
        return current = 'new';
      },
      clock: () => now,
    );
    expect(await tokens.token(refresh: true), 'new');
    now = now.add(const Duration(seconds: 5));
    // The check had sent the old token and got a 401 meanwhile.
    expect(await tokens.token(refresh: true), 'new');
    expect(refreshes, 1);
  });

  test('an expired token while waiting: sent as it is (the engine says 401 then)', () async {
    tokens = EngineTokens(current: () => 'old', expired: () => true, refresh: () async => null, clock: () => now);
    expect(await tokens.token(refresh: false), 'old');
    now = now.add(const Duration(seconds: 15));
    expect(await tokens.token(refresh: false), 'old');
  });

  test('a throw counts as a failed refresh', () async {
    tokens = EngineTokens(current: () => 'old', expired: () => false, refresh: () async => throw Exception('offline'), clock: () => now);
    expect(await tokens.token(refresh: true), isNull);
    expect(tokens.gap, const Duration(minutes: 2));
  });

  test('the check and the trip at the same time: one refresh', () async {
    final gate = Completer<String?>();
    tokens = EngineTokens(
      current: () => 'old',
      expired: () => false,
      refresh: () {
        refreshes++;
        return gate.future;
      },
      clock: () => now,
    );
    final a = tokens.token(refresh: true);
    final b = tokens.token(refresh: true);
    gate.complete('new');
    expect(await a, 'new');
    expect(await b, 'new');
    expect(refreshes, 1);
  });

  test('signed out: null, no refresh', () async {
    tokens = EngineTokens(current: () => null, expired: () => true, refresh: () async => 'x', clock: () => now);
    expect(await tokens.token(refresh: true), isNull);
  });
}
