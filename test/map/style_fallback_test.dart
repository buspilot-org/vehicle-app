// The map view without signal: line and stops on a plain background
// (vehicle-app#186).
import 'dart:convert';

import 'package:buspilot_vehicle/src/map/style_fallback.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void run(void Function(FakeAsync async, StyleFallback f, List<bool> changes) body) => fakeAsync((async) {
    final changes = <bool>[];
    late final StyleFallback f;
    f = StyleFallback(() => changes.add(f.plain));
    body(async, f, changes);
    f.dispose();
    expect(async.pendingTimers, isEmpty);
  });

  test('the plain style needs nothing from the network', () {
    final style = jsonDecode(plainMapStyle('#fafafa')) as Map;
    expect(style['version'], 8);
    expect(style['sources'], isEmpty);
    expect(style, isNot(contains('glyphs')));
    expect(style, isNot(contains('sprite')));
    expect(((style['layers'] as List).single as Map)['paint'], {'background-color': '#fafafa'});
  });

  test('a style that loads: never plain', () => run((async, f, changes) {
    f.loading();
    async.elapse(const Duration(seconds: 3));
    f.loaded();
    async.elapse(const Duration(hours: 1));
    expect(changes, isEmpty);
  }));

  test('no style in time: plain, and it stays so without signal', () => run((async, f, changes) {
    f.connection(offline: true);
    f.loading();
    async.elapse(StyleFallback.patience);
    expect(changes, [true]);
    f.loaded();
    async.elapse(const Duration(hours: 1));
    expect(changes, [true]);
  }));

  test('the signal returns: the real map at once', () => run((async, f, changes) {
    f.connection(offline: true);
    f.loading();
    async.elapse(StyleFallback.patience);
    f.loaded();
    f.connection(offline: false);
    expect(changes, [true, false]);
    f.loaded();
    async.elapse(const Duration(hours: 1));
    expect(changes, [true, false]);
  }));

  test('the signal returns while the real map is shown: nothing changes', () => run((async, f, changes) {
    f.loading();
    f.loaded();
    f.connection(offline: true);
    f.connection(offline: false);
    async.elapse(const Duration(hours: 1));
    expect(changes, isEmpty);
  }));

  test('a slow map host with signal: tried again now and then', () => run((async, f, changes) {
    f.loading();
    async.elapse(StyleFallback.patience);
    f.loaded();
    async.elapse(StyleFallback.retryEvery);
    expect(changes, [true, false]);
    async.elapse(StyleFallback.patience);
    expect(changes, [true, false, true]);
  }));
}
