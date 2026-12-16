import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

/// What the engine's stream says about the shift (buspilot-org/server#286).
enum ShiftStreamEvent {
  /// Connected: the shift's state is the same as before the connection
  /// (or the first one known).
  connected,

  /// The shift changed (its bus, tracking phone, crew or planned end), also
  /// while there was no connection (or the engine restarted: its hashes
  /// change then).
  changed,

  /// The shift is no longer open, or no longer this person's.
  gone,

  /// The connection dropped; the stream tries again by itself.
  down,
}

/// Follows one open shift on the engine's topic stream
/// (`GET /v1/live/stream?topics=shift:<id>`), so that the app reads the
/// shift when it changes, not only on its poll: ended in Office, another
/// person joined, moved to another phone. The events carry only a hash of
/// the shift's state; the app reads the shift itself, as before.
abstract class ShiftStream {
  /// Follows [shiftId] until [stop]; [on] gets what the stream says.
  void follow(String shiftId, void Function(ShiftStreamEvent event) on);

  /// Stops following; no more events.
  void stop();

  /// Connected and the shift's state received.
  bool get live;
}

/// [ShiftStream] on the engine of the build's service, with the signed-in
/// person's (or bus screen's) access token. Reconnects like the rider app:
/// back off from 5 s to 3 min, a new token after a 401, and stop for good
/// when the engine does not know the topic (an engine before server#286).
class EngineShiftStream implements ShiftStream {
  EngineShiftStream({
    required String engineBase,
    required Future<String?> Function({required bool refresh}) accessToken,
    http.Client Function()? client,
    Random? random,
  }) : _engine = engineBase,
       _token = accessToken,
       _client = client ?? http.Client.new,
       _random = random ?? Random();

  final String _engine;
  final Future<String?> Function({required bool refresh}) _token;
  final http.Client Function() _client;
  final Random _random;

  /// The engine pings every 20 s: this long without a byte is a dead
  /// connection.
  static const idle = Duration(seconds: 45);
  static const minBackoff = Duration(seconds: 5);
  static const maxBackoff = Duration(minutes: 3);

  /// A connection open this long worked: its drop resets the back-off. One
  /// that drops sooner (a network cutting long connections) backs off.
  static const lasted = Duration(minutes: 1);

  int _run = 0;
  http.Client? _open;
  Completer<void>? _wait;
  Completer<void>? _reading;
  bool _live = false;

  @override
  bool get live => _live;

  @override
  void follow(String shiftId, void Function(ShiftStreamEvent event) on) {
    stop();
    if (_engine.isEmpty) return;
    unawaited(_loop(++_run, shiftId, on));
  }

  @override
  void stop() {
    _run++;
    _live = false;
    _open?.close();
    _open = null;
    for (final w in [_wait, _reading]) {
      if (w != null && !w.isCompleted) w.complete();
    }
    _wait = null;
    _reading = null;
  }

  Future<void> _sleep(Duration d) {
    final w = Completer<void>();
    _wait = w;
    final t = Timer(d, () {
      if (!w.isCompleted) w.complete();
    });
    return w.future.whenComplete(t.cancel);
  }

  Duration _jitter(Duration d) => d * (0.8 + _random.nextDouble() * 0.4);

  Future<void> _loop(int run, String shiftId, void Function(ShiftStreamEvent) on) async {
    bool current() => run == _run;
    var backoff = minBackoff;
    var refresh = false;
    // The shift's last state on this follow, across connections.
    String? lastState;
    Future<void> retry([Duration? at]) async {
      final wait = at ?? _jitter(backoff);
      backoff = backoff * 2 > maxBackoff ? maxBackoff : backoff * 2;
      await _sleep(wait);
    }

    while (current()) {
      final token = await _token(refresh: refresh).catchError((Object _) => null);
      refresh = false;
      if (!current()) return;
      if (token == null) {
        await retry();
        continue;
      }
      final client = _client();
      _open = client;
      // Set once the connection has been open for [lasted].
      var lastedLong = false;
      final lastedTimer = Timer(lasted, () => lastedLong = true);
      var delivered = false;
      String? end;
      try {
        final req = http.Request('GET', Uri.parse('$_engine/v1/live/stream').replace(queryParameters: {'topics': 'shift:$shiftId'}))
          ..headers['Authorization'] = 'Bearer $token'
          ..headers['Accept'] = 'text/event-stream';
        final res = await client.send(req).timeout(idle);
        if (!current()) return;
        if (res.statusCode == 400 || res.statusCode == 404) {
          // 400: an engine without the topic; 404: an engine before the
          // topic stream (a newer one sends nothing for a shift it does not
          // show). The poll covers both.
          unawaited(res.stream.drain<void>().catchError((Object _) {}));
          return;
        }
        if (res.statusCode == 401) {
          unawaited(res.stream.drain<void>().catchError((Object _) {}));
          refresh = true;
          await retry();
          continue;
        }
        if (res.statusCode != 200) {
          unawaited(res.stream.drain<void>().catchError((Object _) {}));
          final after = int.tryParse(res.headers['retry-after'] ?? '');
          await retry(after != null && after > 0 ? Duration(seconds: max(after, minBackoff.inSeconds)) : null);
          continue;
        }
        var pending = '';
        // Read with a subscription of its own, cancelled without waiting:
        // leaving it (an error, an end) must not wait for the connection to
        // close.
        final done = Completer<void>();
        _reading = done;
        void finish() {
          if (!done.isCompleted) done.complete();
        }

        final sub = res.stream.transform(utf8.decoder).timeout(idle).listen(
          (chunk) {
            if (!current() || end != null) return finish();
            final parsed = parseSse(pending + chunk);
            pending = parsed.rest;
            for (final e in parsed.events) {
              if (e.name == 'shift') {
                final first = !delivered;
                final state = e.data?['state'] is String ? e.data!['state'] as String : null;
                // The first state of a connection: the same as before the
                // gap (or the first ever) is no change.
                final changed = !first || (lastState != null && state != lastState);
                lastState = state ?? lastState;
                delivered = true;
                _live = true;
                on(changed ? ShiftStreamEvent.changed : ShiftStreamEvent.connected);
              } else if (e.name == 'gone') {
                end = 'gone';
              } else if (e.name == 'end') {
                final reason = e.data?['reason'];
                end = reason is String ? reason : 'unknown';
              }
            }
            if (end != null) finish();
          },
          onError: (Object _) => finish(),
          onDone: finish,
        );
        await done.future;
        unawaited(sub.cancel().catchError((Object _) {}));
        if (!current()) return;
      } on Object {
        // Dropped, refused, or quiet for too long.
      } finally {
        lastedTimer.cancel();
        unawaited(Future(client.close));
        if (identical(_open, client)) _open = null;
      }
      if (!current()) return;
      final wasLive = _live;
      _live = false;
      if (end == 'gone' || end == 'not_found') {
        on(ShiftStreamEvent.gone);
        return;
      }
      if (wasLive) on(ShiftStreamEvent.down);
      if (end == 'token_expired') {
        // The session has usually been refreshed by now; [EngineTokens]
        // refreshes a token that is still expired.
        await _sleep(const Duration(seconds: 1));
      } else if (delivered && end == null && lastedLong) {
        // A connection that worked: back after the engine's retry time.
        backoff = minBackoff;
        await _sleep(minBackoff);
      } else {
        await retry(end == null ? null : _jitter(const Duration(seconds: 15)));
      }
    }
  }
}

/// One Server-Sent Event: its name and its JSON data (null when not an
/// object).
class SseEvent {
  const SseEvent(this.name, this.data);
  final String name;
  final Map<String, dynamic>? data;
}

/// Splits a stream's text into complete events with data; returns them and
/// the rest, which waits for the next chunk.
({List<SseEvent> events, String rest}) parseSse(String text) {
  final events = <SseEvent>[];
  var rest = text.replaceAll('\r\n', '\n');
  for (var end = rest.indexOf('\n\n'); end >= 0; end = rest.indexOf('\n\n')) {
    final block = rest.substring(0, end);
    rest = rest.substring(end + 2);
    var name = 'message';
    final data = <String>[];
    for (final line in block.split('\n')) {
      if (line.startsWith(':')) continue;
      final colon = line.indexOf(':');
      final field = colon < 0 ? line : line.substring(0, colon);
      var value = colon < 0 ? '' : line.substring(colon + 1);
      if (value.startsWith(' ')) value = value.substring(1);
      if (field == 'event') name = value;
      if (field == 'data') data.add(value);
    }
    if (data.isEmpty) continue;
    Map<String, dynamic>? json;
    try {
      final v = jsonDecode(data.join('\n'));
      if (v is Map<String, dynamic>) json = v;
    } on FormatException {
      json = null;
    }
    events.add(SseEvent(name, json));
  }
  return (events: events, rest: rest);
}
