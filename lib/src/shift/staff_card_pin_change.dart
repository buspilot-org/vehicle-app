part of 'staff_card_sign_in.dart';

/// A new PIN for a staff card (vehicle-app#205): scan the card, the PIN used
/// so far, the new one twice. All goes to the server in one request, so a
/// wrong old PIN is said only then, and counts there as at a sign-in. The
/// server ends the card's other sessions, not this phone's.
class StaffCardPinChange extends StaffCardFlow {
  StaffCardPinChange({required super.api, required super.phoneSecret, required this.sessionToken, super.clock});

  /// An access token of the person signed in that is sure to be valid, so
  /// that their session goes on; null when nobody is signed in (any more):
  /// then nothing is sent. Throws [ShiftApiException].
  final Future<String?> Function() sessionToken;

  /// The new PIN is set.
  bool changed = false;

  @override
  Future<void> _pinTyped() async {
    // Only the old PIN was wrong: the new one is chosen already.
    if (_newPin != null) return _send();
    _to(CardStep.newPin);
  }

  @override
  void _noPinYet(CardNote? n) => _end(CardNote.noPinYet);

  // Not asked for again: if the change worked, the old PIN would count as a
  // wrong try.
  @override
  Future<void> _answerLost() async => _end(CardNote.changeUnknown);

  // Also long after: the driver should know which PIN to try next.
  @override
  bool _lateStillCounts(CardError e) => e == CardError.lost;

  @override
  Future<void> _send() {
    String? token;
    // Read now: they are forgotten when the driver leaves during the renewal.
    final pin = _pin!, newPin = _newPin!;
    return _request<Object>(
      (phone, card, mayGo) async {
        // Without a token the change would sign this phone out.
        try {
          token ??= await sessionToken();
        } on ShiftApiException {
          throw const CardException(CardError.notSent);
        }
        final t = token;
        if (t == null) throw const CardException(CardError.failed);
        await api.changePin(phoneSecret: phone, cardSecret: card, pin: pin, newPin: newPin, sessionToken: t, mayGo: mayGo);
        return true;
      },
      (_, _) async {
        changed = true;
        _end(null);
      },
    );
  }
}
