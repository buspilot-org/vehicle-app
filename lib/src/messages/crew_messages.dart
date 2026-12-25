import 'dart:async';

import 'package:flutter/foundation.dart';

import '../shift/shift_api.dart';
import '../shift/shift_outbox.dart' show newClientId;
import 'messages_api.dart';
import 'messages_models.dart';
import 'my_shifts.dart';
import 'push_service.dart';

/// Messages between the office, the crew and the riders for the signed-in
/// person: notices (vehicle-app#213), late messages (#214) and the notes of
/// the shift (#215), and their planned shifts (#219, [shifts]). The shift
/// controller tells it who is signed in.
///
/// Everything is kept in memory only and dropped when the person signs out.
class CrewMessages extends ChangeNotifier {
  CrewMessages({required this.api, required this.operatorId, required this.push, DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    shifts
      ..addListener(notifyListeners)
      ..onOtherPlan = () => unawaited(onPlanNews?.call());
    unawaited(_listen());
  }

  final MessagesApi api;
  final String operatorId;
  final CrewPush push;

  /// The person's planned shifts and what changed in them.
  late final MyShifts shifts = MyShifts(api: api, operatorId: operatorId);
  final DateTime Function() _clock;
  final List<StreamSubscription<void>> _subs = [];

  /// A push about the person's shifts came while the app is in front, they
  /// tapped one, or [shifts] read another plan than before: today's plan may be another one. Done when it is read.
  Future<void> Function()? onPlanNews;

  Future<void> _listen() async {
    final s = await push.service;
    if (_disposed || !s.available) return;
    _subs
      ..add(
        s.arrived.listen((news) {
          unawaited(refresh(startPageToo: news == PushNews.plan));
          if (news == PushNews.plan) unawaited(onPlanNews?.call());
        }),
      )
      ..add(
        s.opened.listen((news) => unawaited(_opened(news))),
      )
      ..add(s.tokenRefresh.listen((t) => unawaited(_register(target: t))));
  }

  Future<void> _opened(PushNews news) async {
    // Signed out: it was the last person's, not the next one's.
    if (_user == null && (_forgot || _left)) return;
    final turn = _turn;
    final known = _user != null;
    unawaited(refresh(startPageToo: news != PushNews.notice));
    if (news != PushNews.notice) {
      final read = onPlanNews?.call();
      // Where a reminder leads depends on whether the shift is today.
      if (news == PushNews.reminder && read != null) await read.timeout(const Duration(seconds: 2), onTimeout: () {});
    }
    if (_disposed || (known && _turn != turn)) return;
    _openAsked = news;
    notifyListeners();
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

  /// The last try to read the notices failed.
  bool notLoaded = false;

  /// The office lets the crew write to riders; until it is known, yes (the
  /// server decides).
  bool lateOn = true;

  // --- Who is signed in -----------------------------------------------------

  /// [userId] is signed in and works at the operator; called on every load.
  void signedIn(String userId) {
    final other = _user != userId;
    if (other) {
      // Until now nobody was known (the app just started, maybe without
      // signal): a tap on the notification and a note typed meanwhile are
      // this person's.
      final first = _user == null;
      final open = first ? _openAsked : null;
      final draft = first && noteDraft?.userId == userId ? noteDraft : null;
      _drop();
      _openAsked = open;
      noteDraft = draft;
      _user = userId;
      shifts.signedIn();
      notifyListeners();
    }
    // The start page is read with the sign-in.
    unawaited(refresh(startPageToo: other));
    unawaited(_register());
  }

  /// Somebody signed in just now, maybe the same person again: the server
  /// keeps the push target with the session, so it is told again.
  void newSignIn() {
    _signIns++;
    _registeredFor = null;
  }

  int _signIns = 0;

  /// Right before the sign-out, with the session still there. Never holds
  /// it up for long.
  Future<void> leaving() async {
    final uid = _user;
    _drop();
    _left = true;
    notifyListeners();
    await push
        .remove(uid == null ? null : () async => api.userId == uid ? api.removePush() : null)
        .timeout(const Duration(seconds: 5), onTimeout: () {});
  }

  /// Nobody is signed in (any more), however that came. Cheap to call often.
  void signedOut() {
    _openAsked = null;
    if (_user == null && _forgot) return;
    _forgot = true;
    if (_user != null) {
      _drop();
      notifyListeners();
    }
    unawaited(push.forget());
  }

  bool _forgot = false;

  /// [leaving] was called since the last [signedIn]: the target is to be
  /// given up, also while a session stays only to send a shift end.
  bool _left = false;

  void _drop() {
    _turn++;
    _left = false;
    _user = null;
    _forgot = false;
    _registeredFor = null;
    _refused.clear();
    _openAsked = null;
    shifts.drop();
    notices = const [];
    loaded = false;
    notLoaded = false;
    lateOn = true;
    notes = const [];
    _notesOf = null;
    noteDraft = null;
    _setLate(null);
    _lateTrip = null;
    _lateTry = null;
    lateProblem = null;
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

  /// [target]: the phone says that this is its push target now. It says so
  /// after every registration too, so one the server has is not told again.
  Future<void> _register({String? target}) async {
    final uid = _user;
    if (uid == null) return;
    final language = _language;
    final id = '$uid $language $_signIns';
    if (_registeredFor == id && target == null) return;
    _registeredFor = id;
    final turn = _turn;
    final ok = await push.register(
      (token) => api.registerPush(operatorId: operatorId, token: token, language: language),
      who: id,
      token: target,
      still: () => _turn == turn && api.userId == uid,
    );
    // Tried again at the next load or when the app comes back.
    if (!ok && _turn == turn && _registeredFor == id) _registeredFor = null;
  }

  PushNews? _openAsked;

  /// The person tapped this notification: open what it is about, once.
  PushNews? takeOpen() {
    if (_user == null) return null;
    final news = _openAsked;
    _openAsked = null;
    return news;
  }

  // --- Reading --------------------------------------------------------------

  /// The app came to the front.
  void resumed() {
    if (_user == null) {
      // Giving the push target up may have found no connection before. Not
      // while it is only not known yet who is signed in.
      if (api.userId == null || _left) unawaited(push.forget());
      return;
    }
    unawaited(refresh());
    unawaited(_register());
  }

  /// Something changed (the shift's stream, a push, the app came back):
  /// reads what is shown again. [startPageToo]: see [MyShifts.refresh].
  Future<void> refresh({bool startPageToo = false}) async {
    await Future.wait([
      _readNotices(),
      shifts.refresh(startPageToo: startPageToo),
      _read(() => api.lateMessagesOn(operatorId), (v) => lateOn = v),
      if (_lateTrip case final trip?) _readLate(trip),
      if (_notesOf case final shift?) loadNotes(shift),
    ]);
  }

  Future<void> _readNotices() async {
    final turn = _turn;
    final ok = await _read(() => api.notices(operatorId), (v) {
      notices = v;
      loaded = true;
      notLoaded = false;
    });
    if (ok || _turn != turn || _user == null || notLoaded) return;
    notLoaded = true;
    notifyListeners();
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

  bool _marking = false;

  /// What the server refused to mark while still listing it: not asked again
  /// until the page is opened anew ([markRead] with `opened`).
  final Set<String> _refused = {};

  /// The notices are on the screen: read.
  Future<void> markRead({bool opened = false}) async {
    if (opened) _refused.clear();
    // The answer notifies, and the page asks again then.
    if (_marking) return;
    _marking = true;
    try {
      // Refused as a whole when the office took one of them back meanwhile:
      // once more with the list as it is now.
      if (await _markRead()) return;
      await _readNotices();
      if (!await _markRead()) _refused.addAll([for (final n in notices) if (!n.read) n.id]);
    } finally {
      _marking = false;
    }
  }

  /// False when the server refused it.
  Future<bool> _markRead() async {
    final ids = [for (final n in notices) if (!n.read && !_refused.contains(n.id)) n.id];
    if (ids.isEmpty || _user == null) return true;
    final turn = _turn;
    try {
      await api.markRead(operatorId, ids);
    } on ShiftApiException catch (e) {
      // They stay unread; marked at the next look.
      return e.mayWait || _turn != turn;
    }
    if (_turn != turn || _disposed) return true;
    notices = [for (final n in notices) ids.contains(n.id) ? n.asRead() : n];
    notifyListeners();
    return true;
  }

  // --- Notes ----------------------------------------------------------------

  /// The notes of the shift that is open on the notes page.
  List<ShiftNote> notes = const [];
  String? _notesOf;

  /// What the person typed and did not send yet: kept when the page closes
  /// because the bus starts moving. [userId]: whose it is, never shown to
  /// another person.
  ({String userId, String shiftId, String text})? noteDraft;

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

  /// Asks again this often after that, until the server says what became of
  /// it.
  static const askAgain = Duration(seconds: 15);

  /// Why the last try to tell riders did not work, when its dialog had
  /// closed before the answer (the bus drives): said on the card at the next
  /// stop. Null: nothing to say.
  LateProblem? lateProblem;

  /// Says [p] about the message for [tripId]; nothing once another trip is
  /// shown.
  void sayLate(String tripId, LateProblem? p) {
    if (tripId != _lateTrip) return;
    // Read meanwhile: it is there.
    if (p == LateProblem.noAnswer && late != null && late?.id == _lateTry?.id) return;
    lateProblem = p;
    notifyListeners();
  }

  /// Shows [m]. That riders have it is only ever said when the server says
  /// so: while it waits, the server is asked (its stream says it too).
  void _setLate(LateMessage? m) {
    _lateTimer?.cancel();
    _lateTimer = null;
    late = m;
    if (m == null || m.state != LateState.waiting) return;
    final wait = m.at.difference(_clock());
    _lateTimer = Timer(wait > holdFor ? holdFor : (wait < Duration.zero ? Duration.zero : wait), () => _askLate(m.id));
  }

  void _askLate(String id) {
    final m = late;
    if (_disposed || m == null || m.id != id || m.state != LateState.waiting) return;
    _lateTimer = Timer(askAgain, () => _askLate(id));
    unawaited(_readLate(m.tripId));
  }

  /// The trip on the screen; its late message is read once, then with
  /// [refresh].
  void showTrip(String? tripId) {
    if (_lateTrip == tripId) return;
    _lateTrip = tripId;
    _setLate(null);
    lateProblem = null;
    if (tripId != null) unawaited(_readLate(tripId));
  }

  Future<void> _readLate(String tripId) {
    final before = late;
    return _read(() => api.lateMessage(tripId), (m) {
      // The answer was lost, the message was not.
      if (_lateTrip == tripId && m != null && m.id == _lateTry?.id && lateProblem == LateProblem.noAnswer) lateProblem = null;
      // Sent or taken back here meanwhile: that is newer.
      if (_lateTrip != tripId || !identical(late, before)) return;
      // Still waiting: the running timer asks again.
      if (m != null && before?.id == m.id && before?.state == m.state) return;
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
    lateProblem = null;
    final turn = _turn;
    final at = _clock().add(holdFor);
    final LateStatus status;
    try {
      status = await api.sendLate(id: t.id, tripId: tripId, minutes: minutes, reason: reason);
    } on ShiftApiException {
      // Only the answer may be lost: is it there?
      if (_turn == turn && _lateTrip == tripId) unawaited(_readLate(tripId));
      rethrow;
    }
    _lateTry = null;
    if (_turn != turn || _disposed) return status;
    if (status == LateStatus.sent) {
      _lateTrip = tripId;
      _setLate(LateMessage(id: t.id, tripId: tripId, minutes: minutes, at: at, state: LateState.waiting));
    }
    // It arrived with an earlier try: how far it is, the server knows.
    if (status == LateStatus.alreadySent && _lateTrip == tripId) await _readLate(tripId);
    if (_turn != turn || _disposed) return status;
    if (status == LateStatus.switchedOff) lateOn = false;
    notifyListeners();
    return status;
  }

  /// Takes [m] back; answers as [MessagesApi.withdrawLate].
  Future<String> withdrawLate(LateMessage m) async {
    final turn = _turn;
    // Sent again after this, the same choice is a new message.
    _lateTry = null;
    final String status;
    try {
      status = await api.withdrawLate(m.id);
    } on ShiftApiException {
      // Only the answer may be lost: is it still there?
      if (_turn == turn && _lateTrip == m.tripId) unawaited(_readLate(m.tripId));
      rethrow;
    }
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
    shifts.dispose();
    super.dispose();
  }
}
