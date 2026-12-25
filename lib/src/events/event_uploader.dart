import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../l10n/l10n.dart';

import 'jsonl_queue.dart';
import 'vehicle_event.dart';

/// Thrown when a batch could not be delivered to the engine.
class EventSendException implements Exception {
  EventSendException(this.message, {this.unauthorized = false});

  /// Nothing went wrong that anyone should see: the events cannot go now
  /// (nobody signed in, the app closed) and are tried again later.
  EventSendException.later() : message = '', unauthorized = false;

  /// Shown in the app's status card (see [HttpEventSender.l10n]).
  final String message;

  /// The engine answered 401 (bad vehicle token).
  final bool unauthorized;

  @override
  String toString() => message;
}

/// Sends one batch of events. Throws [EventSendException] on failure.
abstract interface class EventSender {
  Future<void> send(String deviceId, List<VehicleEvent> events);
}

/// `POST {engineUrl}/v1/vehicle-events` with a Bearer vehicle token.
class HttpEventSender implements EventSender {
  HttpEventSender({
    required this.client,
    required String engineUrl,
    required this.vehicleToken,
    this.timeout = const Duration(seconds: 20),
    AppLocalizations? l10n,
  }) : endpoint = vehicleEventsUri(engineUrl),
       l10n = l10n ?? appL10n();

  /// Language of the [EventSendException] messages. They end up in the UI,
  /// but this runs in the background service isolate (see appL10n).
  final AppLocalizations l10n;
  final http.Client client;
  final Uri endpoint;
  final String vehicleToken;
  final Duration timeout;

  @override
  Future<void> send(String deviceId, List<VehicleEvent> events) async {
    final http.Response response;
    try {
      response = await client
          .post(
            endpoint,
            headers: {
              'Content-Type': 'application/json',
              if (vehicleToken.isNotEmpty)
                'Authorization': 'Bearer $vehicleToken',
            },
            body: jsonEncode(vehicleEventBatch(deviceId, events)),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw EventSendException(l10n.errEngineTimeout);
    } on SocketException catch (e) {
      throw EventSendException(
        l10n.errNoConnection(e.osError?.message ?? e.message),
      );
    } on HandshakeException {
      throw EventSendException(l10n.errTlsHandshake);
    } on http.ClientException catch (e) {
      throw EventSendException(l10n.errConnectionFailed(e.message));
    }
    final status = response.statusCode;
    if (status == 401) {
      throw EventSendException(
        l10n.errEngineUnauthorized,
        unauthorized: true,
      );
    }
    if (status < 200 || status >= 300) {
      throw EventSendException(l10n.errEngineRejected(status));
    }
  }
}

/// `{engineUrl}/v1/vehicle-events`, keeping a path prefix of [engineUrl].
Uri vehicleEventsUri(String engineUrl) {
  final base = Uri.parse(engineUrl.trim());
  final prefix = base.path.endsWith('/')
      ? base.path.substring(0, base.path.length - 1)
      : base.path;
  return base.replace(path: '$prefix/v1/vehicle-events');
}

/// Exponential backoff: [initial], doubled after every failure up to [max].
class Backoff {
  Backoff({
    this.initial = const Duration(seconds: 5),
    this.max = const Duration(minutes: 5),
  });

  final Duration initial;
  final Duration max;
  Duration? _last;

  /// The delay before the next attempt after one more failure.
  Duration next() {
    final last = _last;
    final d = last == null ? initial : last * 2;
    return _last = d > max ? max : d;
  }

  void reset() => _last = null;
}

/// Keeps vehicle events in a [JsonlQueue] and sends them to the engine in
/// batches, oldest first.
///
/// An event is removed only after the engine confirmed its batch, so a crash
/// can at worst send a batch twice (the engine ignores duplicate IDs). After
/// a failed send, nothing is sent until the backoff delay has passed; a 401
/// pauses sending for [unauthorizedPause] (fixing the token in the settings
/// restarts the service, which retries at once).
///
/// Without a [sender] (no engine URL configured, or a bus screen) new events
/// are not kept: they would only pile up, and might later go out for another
/// vehicle (vehicle-app#186).
///
/// With [only], other events are neither kept nor sent, and with [maxAge]
/// neither are older ones (a shift phone: health only, a day; server#35).
class EventUploader {
  EventUploader({
    required this.queue,
    required this.deviceId,
    this.sender,
    this.batchSize = 100,
    this.only,
    this.maxAge,
    Backoff? backoff,
    this.unauthorizedPause = const Duration(hours: 1),
    DateTime Function()? clock,
    AppLocalizations? l10n,
  }) : backoff = backoff ?? Backoff(),
       _clock = clock ?? DateTime.now,
       _l10n = l10n ?? appL10n();

  final JsonlQueue<VehicleEvent> queue;
  final String deviceId;
  final EventSender? sender;
  final int batchSize;

  /// The one [VehicleEvent.type] taken; null: all.
  final String? only;

  /// Events older than this are dropped instead of sent; null: never.
  final Duration? maxAge;
  final Backoff backoff;
  final Duration unauthorizedPause;
  final DateTime Function() _clock;

  /// Language of [lastError], which the UI shows (see appL10n).
  final AppLocalizations _l10n;

  DateTime? _nextAttempt;
  Future<void>? _running;
  bool _stopped = false;

  /// When the engine last confirmed a batch.
  DateTime? lastSentAt;

  /// Events confirmed since start.
  int sentCount = 0;

  /// Why the last send failed, for the UI; null after a successful one.
  String? lastError;

  bool get configured => sender != null;

  /// Whether sending is allowed now (not waiting for a backoff).
  bool get isDue {
    final next = _nextAttempt;
    return next == null || !_clock().isBefore(next);
  }

  /// When the next send is allowed, if waiting for a backoff.
  DateTime? get nextAttempt => _nextAttempt;

  /// Makes a running flush stop after the current batch; later flushes do
  /// nothing. Used when the service shuts down.
  void stop() => _stopped = true;

  /// Completes when no flush is running.
  Future<void> get idle => _running ?? Future.value();

  /// Queues [event] and sends it right away unless waiting for a backoff;
  /// nothing without a [sender].
  Future<void> record(VehicleEvent event) async {
    if (!configured || !_takes(event)) return;
    await queue.add(event);
    unawaited(flushIfDue());
  }

  bool _takes(VehicleEvent e) {
    final maxAge = this.maxAge;
    return (only == null || e.type == only) && (maxAge == null || _clock().difference(e.time) <= maxAge);
  }

  /// Sends queued events unless not configured or waiting for a backoff.
  Future<void> flushIfDue() async {
    if (!configured || !isDue) return;
    await flush();
  }

  /// Sends queued events until the queue is empty or a send fails.
  /// Concurrent calls share the same run.
  Future<void> flush() =>
      _running ??= _flush().whenComplete(() => _running = null);

  Future<void> _flush() async {
    final sender = this.sender;
    if (sender == null) return;
    if (only != null || maxAge != null) {
      try {
        await queue.removeWhere((e) => !_takes(e));
      } on Exception catch (e) {
        lastError = _l10n.errQueueUpdate('$e');
        _nextAttempt = _clock().add(backoff.next());
        return;
      }
    }
    while (!_stopped) {
      final batch = queue.peek(batchSize);
      if (batch.isEmpty) return;
      try {
        await sender.send(deviceId, batch);
      } on EventSendException catch (e) {
        lastError = e.message.isEmpty ? null : e.message;
        _nextAttempt = _clock().add(
          e.unauthorized ? unauthorizedPause : backoff.next(),
        );
        return;
      } on Exception catch (e) {
        // Unexpected (a bug or a platform problem): retry like a failed send
        // instead of letting the error escape from a timer.
        lastError = _l10n.errEventsNotSent('$e');
        _nextAttempt = _clock().add(backoff.next());
        return;
      }
      backoff.reset();
      _nextAttempt = null;
      lastError = null;
      lastSentAt = _clock();
      sentCount += batch.length;
      try {
        await queue.removeSent(batch);
      } on Exception catch (e) {
        // For example a full disk while rewriting the queue file. The batch
        // stays queued and is sent again later (duplicates are ignored).
        lastError = _l10n.errQueueUpdate('$e');
        _nextAttempt = _clock().add(backoff.next());
        return;
      }
    }
  }
}
