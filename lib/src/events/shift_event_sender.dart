import 'dart:async';

import 'package:http/http.dart' as http;

import '../l10n/l10n.dart';
import 'event_uploader.dart';
import 'vehicle_event.dart';

/// Where a shift's events go and the signed-in driver's access token for it.
/// In memory only: never stored, never logged.
typedef EventAccess = ({String engineUrl, String token});

/// The background service's way to ask the app for an [EventAccess]
/// (server#35).
///
/// The driver's session belongs to the UI isolate: a second isolate
/// refreshing it would race its refresh-token rotation. So the service asks
/// each time it has something to send, and the app answers with a current
/// token, or with none (signed out, no engine it trusts). With the app
/// closed nobody answers, and the events wait on the phone.
class EventAccessRequests {
  EventAccessRequests(this._sendToApp, {this.timeout = const Duration(seconds: 25)});

  final void Function(Object message) _sendToApp;

  /// Longer than a token refresh may take (EngineTokens.refreshTimeout).
  final Duration timeout;

  static const requestType = 'companionEventAccessRequest';
  static const answerType = 'companionEventAccess';

  Completer<EventAccess?>? _waiting;
  int _id = 0;
  bool _closed = false;

  /// The access to send with now, or null. [refresh]: the engine refused
  /// the last token.
  Future<EventAccess?> ask({required bool refresh}) async {
    if (_closed) return null;
    _waiting?.complete(null);
    final waiting = _waiting = Completer<EventAccess?>();
    _sendToApp({'type': requestType, 'id': ++_id, 'refresh': refresh});
    try {
      return await waiting.future.timeout(timeout, onTimeout: () => null);
    } finally {
      if (_waiting == waiting) _waiting = null;
    }
  }

  /// Takes the app's answer; false if [data] is another message. An answer
  /// to an earlier question is left out.
  bool receive(Object data) {
    if (data is! Map || data['type'] != answerType) return false;
    final waiting = _waiting;
    if (waiting == null || data['id'] != _id) return true;
    _waiting = null;
    final engineUrl = data['engineUrl'];
    final token = data['token'];
    waiting.complete(engineUrl is String && engineUrl.isNotEmpty && token is String && token.isNotEmpty ? (engineUrl: engineUrl, token: token) : null);
    return true;
  }

  /// The service stops: nobody waits any longer.
  void close() {
    _closed = true;
    _waiting?.complete(null);
    _waiting = null;
  }

  /// The app's side: the answer to [request], or null if it is another message.
  static Future<Map<String, Object?>?> answer(Object request, Future<EventAccess?> Function({required bool refresh})? access) async {
    if (request is! Map || request['type'] != requestType) return null;
    EventAccess? a;
    try {
      a = await access?.call(refresh: request['refresh'] == true);
    } on Object {
      a = null; // Offline or signed out: the events wait.
    }
    return {'type': answerType, 'id': request['id'], 'engineUrl': ?a?.engineUrl, 'token': ?a?.token};
  }
}

/// Sends a shift phone's events with the driver's sign-in (server#35). The
/// engine finds the bus from the shift; the phone names none.
class ShiftEventSender implements EventSender {
  ShiftEventSender({required this.client, required this.access, required this.maySend, this.l10n});

  final http.Client client;
  final Future<EventAccess?> Function({required bool refresh}) access;

  /// False while the driver's start or end of a shift waits to be sent (no
  /// signal): the server does not know that shift, or its real end, yet and
  /// would leave the events out.
  final Future<bool> Function() maySend;
  final AppLocalizations? l10n;

  @override
  Future<void> send(String deviceId, List<VehicleEvent> events) async {
    if (!await maySend()) throw EventSendException.later();
    for (final refresh in [false, true]) {
      final a = await access(refresh: refresh);
      if (a == null) throw EventSendException.later();
      try {
        await HttpEventSender(client: client, engineUrl: a.engineUrl, vehicleToken: a.token, l10n: l10n).send(deviceId, events);
        return;
      } on EventSendException catch (e) {
        if (!e.unauthorized) rethrow;
      }
    }
    // Also refused with a new token: try again later, not only after the
    // long pause for a wrong vehicle token.
    throw EventSendException.later();
  }
}
