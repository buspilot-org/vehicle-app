part of 'shift_controller.dart';

/// A session lost during a shift (vehicle-app#186): the token expired or was
/// revoked and cannot be renewed, or the person's access was removed. The
/// driver keeps the shift and the positions (they are sent with the phone's
/// ID, not the session); the sign-in comes when the shift has ended, or
/// when the driver asks for it.
extension ShiftControllerSession on ShiftController {
  /// The shift poll found no session the server takes. The shift stays; only
  /// when the server says that it has ended (the office, or automatically)
  /// it ends here too.
  Future<void> _sessionLost(Shift s) async {
    if (shift?.id != s.id) return;
    signInNeeded = true;
    final ask = askShiftOpen;
    if (ask == null || !tracksShift) return;
    final answer = await ask();
    if (answer != ShiftWatchResult.ended || shift?.id != s.id || _busy || !signInNeeded) return;
    await _ended(s, byMe: false);
  }

  /// Shows the shift kept on the phone, when [userId]'s is still the phone's
  /// current one; false when there is none. [noSession]: because their
  /// session is gone, not just the connection.
  Future<bool> _enterKeptShift(String? userId, {bool noSession = false}) async {
    final kept = userId == null ? null : await _keptOpenShift(userId);
    if (kept == null) return false;
    // For the record of an end-of-drive check.
    if (staff == null) _keptOwnName = await store.ownName(userId!);
    await _enterShift(kept.$1, kept.$2, resume: true);
    shiftKept = true;
    signInNeeded = noSession;
    _changed();
    return true;
  }

  /// Tells the server that the person opened this operator themself
  /// (vehicle-app#203), so that the office can make them a staff card: once
  /// after each sign-in, and once per app start for people who stay signed
  /// in. Never in the way: without signal it is tried at the next load or
  /// refresh, any other answer is the server's last word.
  Future<void> _markOwnSignIn(String userId) async {
    if (busScreen || _ownSignInMarkedFor == userId) return;
    _ownSignInMarkedFor = userId;
    try {
      await api.markOwnSignIn(setup.operatorId);
    } on ShiftApiException catch (e) {
      if (e.unreachable && _ownSignInMarkedFor == userId) _ownSignInMarkedFor = null;
    }
  }

  /// [_markOwnSignIn] after a later read that worked; nothing when it was
  /// told already.
  void _markAgain() {
    final uid = api.userId;
    if (uid != null && staff != null) unawaited(_markOwnSignIn(uid));
  }

  /// Nobody is signed in: whether someone's shift end or note still waits for
  /// their sign-in. Also on a shared phone (vehicle-app#204): the note names nobody.
  Future<void> _noteEndForSignIn() async {
    if (busScreen) return;
    endWaitsForSignIn = await outbox.anyEndWaits();
    noteWaitsForSignIn = await outbox.anyNoteWaits();
  }

  /// The driver wants to sign in now, during the shift ([signInNeeded]). The
  /// shift and the positions go on meanwhile.
  void openSignIn() {
    if (shift == null) return;
    phase = ShiftPhase.signedOut;
    _changed();
  }

  /// A sign-in during the shift is for its person only: another one's would
  /// stop the positions of a drive that goes on. They end the drive first.
  Future<void> _onlyShiftPerson() async {
    final owner = _shiftUser;
    if (shift == null || owner == null || api.userId == owner) return;
    await api.signOut();
    throw const ShiftApiException(ShiftApiError.otherPersonsShift);
  }

  /// Back from [openSignIn] without signing in.
  void backToShift() {
    if (shift == null) return;
    phase = ShiftPhase.inShift;
    if (!polling) _startPolling();
    _changed();
  }
}
