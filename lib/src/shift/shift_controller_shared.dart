part of 'shift_controller.dart';

/// A shared phone someone signed in to and left (vehicle-app#204): it signs
/// out when no shift starts within [ShiftController.startWithin] after the
/// sign-in, also when the app comes back later than that. Never during a
/// shift, nor while a shift end waits to be sent with this session.
extension ShiftControllerShared on ShiftController {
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
    if (!_signsOutIdle || shift != null || _sender.waiting || await store.currentShiftId() != null) return false;
    return await _signedInFor() >= (startInProgress ? ShiftController.startWithinCheckIn : ShiftController.startWithin);
  }

  /// Signs out if it is time, else looks again when it will be.
  Future<void> _watchIdle() async {
    _stopIdleWatch();
    if (!_signsOutIdle || shift != null || _disposed) return;
    var next = const Duration(seconds: 30);
    if (!_busy && !_loading) {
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
    signedOutIdle = true;
    idleSignOuts++;
    endedElsewhere = null;
    // Nothing of theirs is open or can be tapped meanwhile.
    phase = ShiftPhase.loading;
    _changed();
    await signOut();
  }

  /// The phone was changed to shared or personal in the menu.
  Future<void> phoneKindChanged() => _watchIdle();
}
