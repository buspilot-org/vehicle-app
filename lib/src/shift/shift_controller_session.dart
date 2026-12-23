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
    await _enterShift(kept.$1, kept.$2, resume: true);
    shiftKept = true;
    signInNeeded = noSession;
    _changed();
    return true;
  }

  /// After a restart: someone's shift end still waits for their sign-in. Not
  /// on a shared phone, where it may be anyone's.
  Future<void> _noteEndForSignIn() async {
    if (setup.phone == PhoneKind.shelf) return;
    endWaitsForSignIn = (await outbox.items()).any((i) => i.kind == OutboxKind.end);
  }

  /// The driver wants to sign in now, during the shift ([signInNeeded]). The
  /// shift and the positions go on meanwhile.
  void openSignIn() {
    if (shift == null) return;
    phase = ShiftPhase.signedOut;
    _changed();
  }

  /// Back from [openSignIn] without signing in.
  void backToShift() {
    if (shift == null) return;
    phase = ShiftPhase.inShift;
    if (!polling) _startPolling();
    _changed();
  }
}
