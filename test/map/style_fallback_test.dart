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
    f.wanted();
    async.elapse(const Duration(seconds: 3));
    f.loaded(wasPlain: f.plain);
    async.elapse(const Duration(hours: 1));
    expect(changes, isEmpty);
  }));

  test('no style in time: plain, and it stays so without signal', () => run((async, f, changes) {
    f.connection(offline: true);
    f.wanted();
    async.elapse(StyleFallback.patienceOffline);
    expect(changes, [true]);
    f.loaded(wasPlain: f.plain);
    async.elapse(const Duration(hours: 1));
    expect(changes, [true]);
  }));

  test('the signal returns: the real map at once', () => run((async, f, changes) {
    f.connection(offline: true);
    f.wanted();
    async.elapse(StyleFallback.patienceOffline);
    f.loaded(wasPlain: f.plain);
    f.connection(offline: false);
    expect(changes, [true, false]);
    f.loaded(wasPlain: f.plain);
    async.elapse(const Duration(hours: 1));
    expect(changes, [true, false]);
  }));

  test('the signal returns while the real map is shown: nothing changes', () => run((async, f, changes) {
    f.wanted();
    f.loaded(wasPlain: f.plain);
    f.connection(offline: true);
    f.connection(offline: false);
    async.elapse(const Duration(hours: 1));
    expect(changes, isEmpty);
  }));

  test('a slow map host with signal: tried again now and then', () => run((async, f, changes) {
    f.wanted();
    async.elapse(StyleFallback.patience);
    f.loaded(wasPlain: f.plain);
    async.elapse(StyleFallback.retryEvery);
    expect(changes, [true, false]);
    async.elapse(StyleFallback.patience);
    expect(changes, [true, false, true]);
  }));

  test('a weak signal that comes and goes: not a try each time', () => run((async, f, changes) {
    f.connection(offline: true);
    f.wanted();
    async.elapse(StyleFallback.patienceOffline);
    f.connection(offline: false);
    async.elapse(StyleFallback.patience);
    expect(changes, [true, false, true], reason: 'tried once, did not load');
    for (var i = 0; i < 3; i++) {
      f.connection(offline: true);
      f.connection(offline: false);
    }
    expect(changes, hasLength(3));
    async.elapse(StyleFallback.retryEvery * 2);
    expect(changes, [true, false, true, false]);
  }));

  test('the retry time passes without signal: at the next one with signal', () => run((async, f, changes) {
    f.wanted();
    async.elapse(StyleFallback.patience);
    f.connection(offline: true);
    async.elapse(StyleFallback.retryEvery * 3);
    expect(changes, [true]);
    f.connection(offline: false);
    expect(changes, [true, false]);
  }));

  test('a late word from the plain style does not count for the real one', () => run((async, f, changes) {
    f.connection(offline: true);
    f.wanted();
    async.elapse(StyleFallback.patienceOffline);
    f.connection(offline: false);
    f.loaded(wasPlain: true);
    async.elapse(StyleFallback.patience);
    expect(changes, [true, false, true]);
  }));

  test('another theme without signal: stays plain', () => run((async, f, changes) {
    f.connection(offline: true);
    f.wanted();
    async.elapse(StyleFallback.patienceOffline);
    f.wanted();
    expect(f.plain, isTrue);
    expect(changes, [true]);
  }));

  test('the same after more than one failed try', () => run((async, f, changes) {
    f.wanted();
    async.elapse(StyleFallback.patience);
    async.elapse(StyleFallback.retryEvery + StyleFallback.patience);
    expect(changes, [true, false, true], reason: 'failed twice');
    f.connection(offline: true);
    async.elapse(const Duration(minutes: 30));
    expect(changes, hasLength(3));
    f.connection(offline: false);
    expect(changes, [true, false, true, false], reason: 'at once');
  }));

  test('the signal goes while the style loads: the short wait', () => run((async, f, changes) {
    f.wanted();
    async.elapse(const Duration(seconds: 1));
    f.connection(offline: true);
    async.elapse(StyleFallback.patienceOffline);
    expect(changes, [true]);
  }));
}
