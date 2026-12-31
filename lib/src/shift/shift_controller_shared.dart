part of 'shift_controller.dart';

/// A shared phone someone signed in to and left (vehicle-app#204): it signs
/// out when no shift starts within [ShiftController.startWithin] after the
/// sign-in, also when the app comes back later than that. Never during a
/// shift, nor while a shift end waits to be sent with this session.
extension ShiftControllerShared on ShiftController {
  /// Nobody's session is there any more (the office cancelled the card, or it
  /// reached its end), but their check-in still shows.
  bool get _sessionGone =>
      setup.phone == PhoneKind.shelf && !busScreen && api.userId == null && shift == null && (phase == ShiftPhase.checkIn || phase == ShiftPhase.notStaff);

  bool get _signsOutIdle => setup.phone == PhoneKind.shelf && !busScreen && api.userId != null && phase != ShiftPhase.signedOut;

  /// How long ago the sign-in was. A phone signed in before this version, or
  /// whose clock was set back, counts from now.
  Future<Duration> _signedInFor() async {
    final now = _clock();
    final at = await store.signedInAt();
    if (at != null && !at.isAfter(now)) return now.difference(at);
    await store.setSignedInAt(now);
    return Duration.zero;
  }

  Future<bool> _idleTooLong() async {
    if (!_signsOutIdle || shift != null || (inUse?.call() ?? false) || (_sender.waiting && !_sender.onlyNotes) || await store.currentShiftId() != null) return false;
    return await _signedInFor() >= (startInProgress ? ShiftController.startWithinCheckIn : ShiftController.startWithin);
  }

  /// Signs out if it is time, else looks again when it will be.
  Future<void> _watchIdle() async {
    _stopIdleWatch();
    if (_disposed || shift != null || !(_signsOutIdle || _sessionGone)) return;
    var next = const Duration(seconds: 30);
    if (!_busy && !_loading) {
      if (_sessionGone) return signOut();
      final since = await _signedInFor();
      if (await _idleTooLong()) {
        // A tap may have come meanwhile.
        if (!_busy && !_loading && shift == null) return _signOutIdle();
      } else if (since < ShiftController.startWithin) {
        next = ShiftController.startWithin - since;
      }
    }
    _stopIdleWatch();
    if (!_disposed && shift == null) _idleTimer = Timer(next, _watchIdle);
  }

  void _stopIdleWatch() {
    _idleTimer?.cancel();
    _idleTimer = null;
  }

  Future<void> _signOutIdle() async {
    if (signedOutIdle) return;
    // The drive is over and only photos were on their way (server#32): they
    // go with their person's next sign-in. Nothing to say to anyone.
    if (await _keptOnlyToSend(api.userId ?? '')) return signOut();
    signedOutIdle = true;
    idleSignOuts++;
    endedElsewhere = null;
    // Nothing of theirs is open or can be tapped meanwhile.
    phase = ShiftPhase.loading;
    _changed();
    await signOut();
  }

  /// The phone was changed to shared or personal in the menu. Shared counts
  /// from now, not from a sign-in long ago.
  Future<void> phoneKindChanged() async {
    if (_signsOutIdle) await store.setSignedInAt(_clock());
    await _watchIdle();
  }
}
