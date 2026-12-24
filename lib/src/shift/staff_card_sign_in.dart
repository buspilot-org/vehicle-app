import 'dart:async';

import 'package:flutter/foundation.dart';

import 'shift_api.dart';
import 'staff_card.dart';

/// Where the driver is in the card sign-in.
enum CardStep {
  /// No card scanned: the start screen.
  start,

  /// Asking or signing in; with [StaffCardSignIn.noSignal], waiting for it.
  working,
  pin,
  startCode,
  newPin,
  newPinAgain,
}

/// A calm line for the driver: what happened and what to do.
enum CardNote {
  notACard,
  wrongPin,
  wait,
  locked,
  wrongStartCode,
  startCodeEnded,
  pinTooEasy,
  pinsDiffer,
  cardNotValid,
  phoneNotRegistered,
  useEmail,
  otherPersonsShift,
  busy,

  /// An answer got lost: type it once more.
  onceMore,
  failed,

  /// No signal for [StaffCardSignIn.keepFor].
  noSignal,
}

/// One card sign-in, from the scan to the session (vehicle-app#204).
///
/// The card, the PIN and the start code are only in memory here, and gone
/// after the sign-in, [cancel], or [keepFor] after the scan or the last key
/// press, also while the app rests in the background. Without signal they wait, and a PIN is sent once when the
/// connection is back: tried again only while nothing was sent
/// ([CardError.notSent]). When an answer got lost, the driver types it again,
/// so that no try counts twice.
class StaffCardSignIn extends ChangeNotifier {
  StaffCardSignIn({required this.api, required this.phoneSecret, required this.open, required this.giveUp, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final StaffCardApi api;

  /// The registered phone's secret; null when it is gone.
  final Future<String?> Function() phoneSecret;

  /// Signs the app in with the session; throws [ShiftApiException].
  final Future<void> Function(CardSession session) open;

  /// The session was not taken after all: a slow answer must not sign anyone
  /// in with it later.
  final void Function(CardSession session) giveUp;
  final DateTime Function() _clock;

  static const keepFor = Duration(minutes: 2);
  static const retryEvery = Duration(seconds: 3);
  static const pinLength = 4;
  static const startCodeLength = 6;

  CardStep step = CardStep.start;
  CardNote? note;

  /// With [CardNote.wait]: about how long, in whole minutes.
  int waitMinutes = 0;

  /// Waiting for a connection.
  bool noSignal = false;

  /// What was typed at this step (shown as dots).
  String _digits = '';
  int get typed => _digits.length;
  int get length => step == CardStep.startCode ? startCodeLength : pinLength;
  bool get typing => step != CardStep.start && step != CardStep.working;

  /// Whether the driver may leave: not while a try is on its way.
  bool get canCancel => step != CardStep.start && !_sent;

  String? _card;
  String? _pin;
  String? _startCode;
  String? _newPin;

  /// A try (or the session it opened) is on its way: finished in any case.
  bool _sent = false;

  /// Answers of an earlier sign-in no longer count.
  int _run = 0;
  DateTime? _until;
  Timer? _limit;
  Timer? _retry;
  Completer<void>? _pause;

  /// The [text] of a scanned QR code.
  Future<void> scanned(String text) async {
    if (step != CardStep.start) return;
    final card = StaffCard.tryParse(text);
    if (card == null) {
      return _end(CardNote.notACard);
    }
    _forget();
    _card = card.secret;
    _keep();
    await _ask(null);
  }

  /// A number key.
  Future<void> digit(int d) async {
    if (!typing || typed >= length) return;
    // The note stays until all is typed: without it the keys would move under
    // the driver's finger.
    _digits += '$d';
    _keep();
    if (typed < length) {
      notifyListeners();
      return;
    }
    final entered = _digits;
    _digits = '';
    switch (step) {
      case CardStep.pin:
        _pin = entered;
        await _signIn();
      case CardStep.startCode:
        _startCode = entered;
        // Only the code was wrong: the PIN is chosen already.
        if (_newPin != null) {
          await _signIn();
        } else {
          _to(CardStep.newPin);
        }
      case CardStep.newPin:
        if (pinTooEasy(entered)) {
          _to(CardStep.newPin, CardNote.pinTooEasy);
        } else {
          _newPin = entered;
          _to(CardStep.newPinAgain);
        }
      case CardStep.newPinAgain:
        if (entered == _newPin) {
          await _signIn();
        } else {
          _newPin = null;
          _to(CardStep.newPin, CardNote.pinsDiffer);
        }
      case CardStep.start || CardStep.working:
        break;
    }
  }

  /// Takes back the last digit.
  void delete() {
    if (!typing || _digits.isEmpty) return;
    _digits = _digits.substring(0, _digits.length - 1);
    _keep();
    notifyListeners();
  }

  /// Back to the start screen; nothing of the card stays.
  void cancel() {
    if (canCancel) _end(null);
  }

  /// The note was for the driver before.
  void clearNote() {
    if (step != CardStep.start || note == null) return;
    note = null;
    _stopLimit();
    notifyListeners();
  }

  /// The app came back to the front: timers may have rested meanwhile.
  void check() {
    final until = _until;
    if (until != null && !_clock().isBefore(until)) _timeUp();
  }

  void _to(CardStep s, [CardNote? n]) {
    step = s;
    note = n;
    noSignal = false;
    _digits = '';
    _keep();
    notifyListeners();
  }

  void _end(CardNote? n) {
    _forget();
    step = CardStep.start;
    note = n;
    // The note goes too: it is not for whoever takes the phone next.
    if (n != null && !_disposed) _keep();
    notifyListeners();
  }

  void _forget() {
    _run++;
    _card = _pin = _startCode = _newPin = null;
    _digits = '';
    _sent = false;
    _sentAt = null;
    noSignal = false;
    _stopLimit();
    _wake();
  }

  /// Everything typed stays for [keepFor] from now.
  void _keep() {
    _until = _clock().add(keepFor);
    _limit?.cancel();
    _limit = Timer(keepFor, _timeUp);
  }

  /// The answer to a sent PIN came only after the app had rested: the driver
  /// is long gone.
  DateTime? _sentAt;
  bool get _tooLate {
    final at = _sentAt;
    return at != null && _clock().difference(at) >= keepFor;
  }

  void _stopLimit() {
    _limit?.cancel();
    _limit = null;
    _until = null;
  }

  void _timeUp() {
    if (step == CardStep.start) return clearNote();
    // Finished in any case; if that fails, [check] is asked again.
    if (_sent) return;
    _end(step == CardStep.working ? CardNote.noSignal : null);
  }

  void _wake() {
    _retry?.cancel();
    _retry = null;
    final p = _pause;
    _pause = null;
    p?.complete();
  }

  /// Runs [f] until it got through, for [keepFor] at most: again only when
  /// [again] says that nothing was sent. Null when the sign-in ended.
  Future<T?> _withSignal<T>(int run, Future<T> Function() f, bool Function(Object error) again) async {
    while (true) {
      try {
        final r = await f();
        // The answer may come long after, when the app rested.
        check();
        return run == _run ? r : null;
      } on Exception catch (e) {
        if (run != _run) return null;
        _sent = false;
        if (!again(e)) rethrow;
      }
      // The limit goes on from the scan or the last key press: a try that
      // failed does not make it longer, nor one that took very long because
      // the app rested.
      check();
      if (run != _run) return null;
      if (!noSignal) {
        noSignal = true;
        notifyListeners();
      }
      final p = _pause = Completer<void>();
      _retry = Timer(retryEvery, _wake);
      await p.future;
      check();
      if (run != _run) return null;
    }
  }

  void _working(CardNote? n) {
    step = CardStep.working;
    note = n;
    noSignal = false;
    notifyListeners();
  }

  /// Asks the server what this card needs, then the driver. [n]: said with it.
  Future<void> _ask(CardNote? n) async {
    final run = _run;
    _pin = _startCode = _newPin = null;
    // Asked again after a try that was sent: from now.
    if (_until == null) _keep();
    _working(n);
    final phone = await phoneSecret();
    final card = _card;
    if (run != _run || card == null) return;
    if (phone == null) return _end(CardNote.phoneNotRegistered);
    try {
      final next = await _withSignal(
        run,
        () => api.next(phoneSecret: phone, cardSecret: card),
        // Counts as no try, so it may be asked again.
        (e) => e is CardException && (e.error == CardError.notSent || e.error == CardError.lost),
      );
      if (next != null) _to(next == CardNext.pin ? CardStep.pin : CardStep.startCode, n);
    } on CardException catch (e) {
      _refused(e);
    }
  }

  Future<void> _signIn() async {
    final run = _run;
    _working(null);
    final phone = await phoneSecret();
    final card = _card;
    if (run != _run || card == null) return;
    if (phone == null) return _end(CardNote.phoneNotRegistered);
    final CardSession? session;
    try {
      session = await _withSignal(
        run,
        () => api.signIn(
          phoneSecret: phone,
          cardSecret: card,
          pin: _pin,
          startCode: _startCode,
          newPin: _newPin,
          mayGo: () {
            check();
            if (run != _run) return false;
            _sent = true;
            _sentAt = _clock();
            _stopLimit();
            // It goes through: no longer waiting for signal.
            noSignal = false;
            notifyListeners();
            return true;
          },
        ),
        (e) => e is CardException && e.error == CardError.notSent,
      );
    } on CardException catch (e) {
      if (_tooLate) return _end(null);
      switch (e.error) {
        case CardError.wrongPin:
          _pin = null;
          _to(CardStep.pin, CardNote.wrongPin);
        case CardError.wrongStartCode:
          _startCode = null;
          _to(CardStep.startCode, CardNote.wrongStartCode);
        case CardError.pinTooEasy:
          _newPin = null;
          _to(CardStep.newPin, CardNote.pinTooEasy);
        case CardError.pinNeeded:
          _startCode = _newPin = null;
          _to(CardStep.pin);
        case CardError.startCodeNeeded:
          _pin = null;
          _to(CardStep.startCode);
        // After a start code the PIN may be set already: ask what is needed.
        case CardError.lost:
          await _ask(CardNote.onceMore);
        case CardError.busy:
          await _ask(CardNote.busy);
        default:
          _refused(e);
      }
      return;
    }
    if (session == null) return;
    if (_tooLate) {
      giveUp(session);
      return _end(null);
    }
    // The PIN did its work.
    _pin = _startCode = _newPin = null;
    await _open(run, session);
  }

  Future<void> _open(int run, CardSession session) async {
    var opened = false;
    _keep();
    try {
      await _withSignal<bool>(run, () async {
        _sent = true;
        await open(session);
        return opened = true;
      }, (e) => e is ShiftApiException && e.unreachable);
      if (run == _run) _end(null);
    } on ShiftApiException catch (e) {
      _end(e.error == ShiftApiError.otherPersonsShift ? CardNote.otherPersonsShift : CardNote.failed);
    } finally {
      if (!opened) giveUp(session);
    }
  }

  /// The card cannot be used now: back to the start, saying what to do.
  void _refused(CardException e) {
    waitMinutes = ((e.wait ?? Duration.zero).inSeconds / 60).ceil().clamp(1, 60);
    _end(switch (e.error) {
      CardError.waiting => CardNote.wait,
      CardError.locked => CardNote.locked,
      CardError.startCodeEnded => CardNote.startCodeEnded,
      CardError.cardNotValid => CardNote.cardNotValid,
      CardError.phoneNotRegistered => CardNote.phoneNotRegistered,
      CardError.useEmail => CardNote.useEmail,
      CardError.busy => CardNote.busy,
      _ => CardNote.failed,
    });
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _forget();
    super.dispose();
  }
}
