import 'dart:async';

import 'package:flutter/foundation.dart';

import '../shift/shift_api.dart';
import '../shift/shift_outbox.dart' show newClientId;
import 'messages_api.dart';
import 'messages_models.dart';
import 'push_service.dart';

/// Messages between the office, the crew and the riders for the signed-in
/// person: notices (vehicle-app#213), late messages (#214) and the notes of
/// the shift (#215). The shift controller tells it who is signed in.
///
/// Everything is kept in memory only and dropped when the person signs out.
class CrewMessages extends ChangeNotifier {
  CrewMessages({required this.api, required this.operatorId, required this.push, DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    unawaited(_listen());
  }

  final MessagesApi api;
  final String operatorId;
  final CrewPush push;
  final DateTime Function() _clock;
  final List<StreamSubscription<void>> _subs = [];

  Future<void> _listen() async {
    final s = await push.service;
    if (_disposed || !s.available) return;
    _subs
      ..add(s.arrived.listen((_) => unawaited(refresh())))
      ..add(
        s.opened.listen((_) {
          _openAsked = true;
          unawaited(refresh());
          notifyListeners();
        }),
      )
      ..add(s.tokenRefresh.listen((t) => unawaited(_register(again: true))));
  }

  /// The person signed in, as far as the messages go.
  String? get user => _user;
  String? _user;

  /// Counts sign-ins and sign-outs: an answer from before one is dropped.
  int _turn = 0;

  List<CrewNotice> notices = const [];
  int get unread => notices.where((n) => !n.read).length;

  /// Whether the notices were read from the server since the sign-in.
  bool loaded = false;

  /// The office lets the crew write to riders; until it is known, yes (the
  /// server decides).
  bool lateOn = true;

  // --- Who is signed in -----------------------------------------------------

  /// [userId] is signed in and works at the operator; called on every load.
  void signedIn(String userId) {
    if (_user != userId) {
      _drop();
      _user = userId;
      notifyListeners();
    }
    unawaited(refresh());
    unawaited(_register());
  }

  /// Right before the sign-out, with the session still there. Never holds
  /// it up for long.
  Future<void> leaving() async {
    final uid = _user;
    _drop();
    notifyListeners();
    await push
        .remove(uid == null ? null : () async => api.userId == uid ? api.removePush() : null)
        .timeout(const Duration(seconds: 5), onTimeout: () {});
  }

  /// Nobody is signed in (any more), however that came. Cheap to call often.
  void signedOut() {
    if (_user == null && _forgot) return;
    _forgot = true;
    if (_user != null) {
      _drop();
      notifyListeners();
    }
    unawaited(push.forget());
  }

  bool _forgot = false;

  void _drop() {
    _turn++;
    _user = null;
    _forgot = false;
    _registeredFor = null;
    _openAsked = false;
    notices = const [];
    loaded = false;
    lateOn = true;
    notes = const [];
    _notesOf = null;
    noteDraft = null;
    _setLate(null);
    _lateTrip = null;
    _lateTry = null;
  }

  // --- Push -----------------------------------------------------------------

  String _language = 'ja';
  String? _registeredFor;

  /// The app's language and the name of the notification channel in it.
  void setLanguage(String code, String channelName) {
    if (code == _language && _channelName == channelName) return;
    _language = code;
    _channelName = channelName;
    unawaited(push.service.then((s) => s.nameChannel(channelName)));
    unawaited(_register());
  }

  String? _channelName;

  Future<void> _register({bool again = false}) async {
    final uid = _user;
    if (uid == null) return;
    final language = _language;
    final id = '$uid $language';
    if (_registeredFor == id && !again) return;
    _registeredFor = id;
    final turn = _turn;
    final ok = await push.register(
      (token) => api.registerPush(operatorId: operatorId, token: token, language: language),
      still: () => _turn == turn && api.userId == uid,
    );
    // Tried again at the next load or when the app comes back.
    if (!ok && _turn == turn && _registeredFor == id) _registeredFor = null;
  }

  bool _openAsked = false;

  /// The person tapped the notification: open the notices, once.
  bool takeOpen() {
    if (!_openAsked || _user == null) return false;
    _openAsked = false;
    return true;
  }

  // --- Reading --------------------------------------------------------------

  /// The app came to the front.
  void resumed() {
    if (_user == null) {
      // Giving the push target up may have found no connection before.
      _forgot = false;
      signedOut();
      return;
    }
    unawaited(refresh());
    unawaited(_register());
  }

  /// Something changed (the shift's stream, a push, the app came back):
  /// reads what is shown again.
  Future<void> refresh() async {
    await Future.wait([
      _read(() => api.notices(operatorId), (v) {
        notices = v;
        loaded = true;
      }),
      _read(() => api.lateMessagesOn(operatorId), (v) => lateOn = v),
      if (_lateTrip case final trip?) _readLate(trip),
      if (_notesOf case final shift?) loadNotes(shift),
    ]);
  }

  /// Shows an answer only if the same person is still signed in. A read
  /// that fails keeps what is shown.
  Future<bool> _read<T>(Future<T> Function() read, void Function(T value) show) async {
    if (_user == null) return false;
    final turn = _turn;
    try {
      final v = await read();
      if (_turn != turn || _disposed) return false;
      show(v);
      notifyListeners();
      return true;
    } on ShiftApiException {
      return false;
    }
  }

  /// The notices are on the screen: read.
  Future<void> markRead() async {
    final ids = [for (final n in notices) if (!n.read) n.id];
    if (ids.isEmpty || _user == null) return;
    final turn = _turn;
    try {
      await api.markRead(operatorId, ids);
    } on ShiftApiException {
      // They stay unread; marked at the next look.
      return;
    }
    if (_turn != turn || _disposed) return;
    notices = [for (final n in notices) ids.contains(n.id) ? n.asRead() : n];
    notifyListeners();
  }

  // --- Notes ----------------------------------------------------------------

  /// The notes of the shift that is open on the notes page.
  List<ShiftNote> notes = const [];
  String? _notesOf;

  /// What the person typed and did not send yet: kept when the page closes
  /// because the bus starts moving.
  ({String shiftId, String text})? noteDraft;

  /// Reads the notes of [shiftId]; false when they cannot be read now.
  Future<bool> loadNotes(String shiftId) {
    if (_notesOf != shiftId) notes = const [];
    _notesOf = shiftId;
    return _read(() => api.notes(shiftId), (v) {
      if (_notesOf == shiftId) notes = v;
    });
  }

  /// The notes page closed: they may name children, so they do not stay.
  void closeNotes() {
    _notesOf = null;
    notes = const [];
  }

  // --- Late messages --------------------------------------------------------

  /// The late message of the shown trip, out or about to go out.
  LateMessage? late;
  String? _lateTrip;
  Timer? _lateTimer;

  /// How long a message waits before riders see it (`send_late_message`),
  /// and a moment for the way.
  static const holdFor = Duration(seconds: 21);

  void _setLate(LateMessage? m) {
    _lateTimer?.cancel();
    _lateTimer = null;
    late = m;
    if (m == null || m.out) return;
    // The stream says so too, if there is one.
    final wait = m.at.difference(_clock());
    _lateTimer = Timer(wait.isNegative ? Duration.zero : (wait > holdFor ? holdFor : wait), () {
      if (late?.id != m.id) return;
      late = m.asOut();
      notifyListeners();
    });
  }

  /// The trip on the screen; its late message is read once, then with
  /// [refresh].
  void showTrip(String? tripId) {
    if (_lateTrip == tripId) return;
    _lateTrip = tripId;
    _setLate(null);
    if (tripId != null) unawaited(_readLate(tripId));
  }

  Future<void> _readLate(String tripId) {
    final before = late;
    return _read(() => api.lateMessage(tripId), (m) {
      // Sent or taken back here meanwhile: that is newer.
      if (_lateTrip != tripId || !identical(late, before)) return;
      if (m != null && !m.out && before?.id == m.id) return;
      _setLate(m);
    });
  }

  ({String key, String id})? _lateTry;

  /// Sends the message for [tripId]. After a lost answer the same choice is
  /// sent with the same ID, so riders never get it twice.
  Future<LateStatus> sendLate(String tripId, int minutes, LateReason reason) async {
    final key = '$tripId $minutes ${reason.wire}';
    final t = _lateTry?.key == key ? _lateTry! : (key: key, id: newClientId());
    _lateTry = t;
    final turn = _turn;
    final at = _clock().add(holdFor);
    final status = await api.sendLate(id: t.id, tripId: tripId, minutes: minutes, reason: reason);
    _lateTry = null;
    if (_turn != turn || _disposed) return status;
    if (status == LateStatus.sent) {
      _lateTrip = tripId;
      _setLate(LateMessage(id: t.id, tripId: tripId, minutes: minutes, at: at, out: false));
    }
    if (status == LateStatus.switchedOff) lateOn = false;
    notifyListeners();
    return status;
  }

  /// Takes [m] back; answers as [MessagesApi.withdrawLate].
  Future<String> withdrawLate(LateMessage m) async {
    final turn = _turn;
    final status = await api.withdrawLate(m.id);
    if (_turn == turn && !_disposed && late?.id == m.id) {
      _setLate(null);
      notifyListeners();
      // One it would have replaced is still there.
      if (_lateTrip == m.tripId) unawaited(_readLate(m.tripId));
    }
    return status;
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _turn++;
    _lateTimer?.cancel();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }
}
