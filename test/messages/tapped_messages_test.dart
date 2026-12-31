import 'dart:async';

import 'package:buspilot_vehicle/src/messages/push_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Which notification opened the app, also when it ran already
/// (vehicle-app#254).
void main() {
  testWidgets('the waiting one at the start, and each time the app comes to the front; each once', (tester) async {
    RemoteMessage? waiting = const RemoteMessage(messageId: 'a');
    final tapped = StreamController<RemoteMessage>.broadcast();
    addTearDown(tapped.close);
    final got = <String?>[];
    final sub = tappedMessages(
      waiting: () async {
        final m = waiting;
        waiting = null;
        return m;
      },
      tapped: tapped.stream,
    ).listen((m) => got.add(m.messageId));
    Future<void> toFront() async {
      const away = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
      for (final s in [...away, ...away.reversed.skip(1), AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump();
    }

    await tester.pump();
    expect(got, ['a']);
    await toFront();
    expect(got, ['a']);

    // A new screen on the running app: only waiting, not in the stream.
    waiting = const RemoteMessage(messageId: 'b');
    await toFront();
    expect(got, ['a', 'b']);

    // Named both ways.
    waiting = const RemoteMessage(messageId: 'c');
    tapped.add(const RemoteMessage(messageId: 'c'));
    await toFront();
    expect(got, ['a', 'b', 'c']);
    unawaited(sub.cancel());
    await tester.pump();
  });
}
