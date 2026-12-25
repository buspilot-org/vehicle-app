part of 'shift_controller.dart';

/// Shift ends made without signal (vehicle-app#189): sending what waits in
/// the [ShiftController.outbox], and the shift-end checklists kept on the
/// phone for them.
extension ShiftControllerOutbox on ShiftController {
  /// Sends what waits for the signed-in person: at once when asked, and on
  /// a retry timer while something waits. A shared phone kept signed in only
  /// for it signs out once it is all sent. Not while the controller is busy
  /// or loading (they send it themselves): tried again later then.
  Future<void> sendWaiting() async {
    if (_busy || _loading) {
      _sender.retryLater();
      return;
    }
    if (await _sendWaiting()) return;
    // The session was refused at the end of the drive and works again.
    if (phase == ShiftPhase.signedOut && shift == null && api.userId != null && !_sender.waiting) {
      endWaitsForSignIn = false;
      await _load();
    }
  }

  /// [sendWaiting]; true when it signed out.
  Future<bool> _sendWaiting() async {
    final uid = api.userId;
    if (uid == null) return false;
    final waited = _sender.waiting;
    if (!await _sender.flush()) return false;
    if (!await _keptOnlyToSend(uid) || shift != null || await store.currentShiftId() != null) return false;
    if (await _photosKeepSession()) {
      // The photos could only go now that the end is in: their time starts
      // here. Once, or the phone would never sign out.
      if (waited) await store.setSignedInAt(_clock());
      return false;
    }
    await signOut();
    return true;
  }

  /// Whether photos of this person's checks wait for their session. A bus
  /// screen sends them as the bus, whoever is picked. They never keep the
  /// next person from signing in, and the phone still signs out when nobody
  /// uses it: they go with their person's next sign-in then.
  Future<bool> _photosKeepSession() async {
    if (busScreen) return false;
    await photos.refresh();
    return photos.waiting;
  }

  /// Whether the checklist run with this photo is still on the phone.
  Future<bool> _photoRunWaits(String id) async =>
      (_openAttempt?.waiting.any((i) => i.hasPhoto(id)) ?? false) || (await outbox.items()).any((i) => i.hasPhoto(id));

  void _photosChanged() {
    _changed();
    final uid = api.userId;
    if (photos.waiting || uid == null) return;
    unawaited(_keptOnlyToSend(uid).then((kept) => kept ? sendWaiting() : null));
  }

  /// The start [attempt] is over, with a shift or without: photos of its
  /// checks go out with it, or are deleted when it was given up. Where a
  /// check was tried, the server may have it: its answer decides then.
  Future<void> startOver(StartAttempt attempt) async {
    if (_openAttempt != attempt) return;
    final sent = {for (final i in await outbox.items()) i.clientId};
    await photos.drop([
      for (final i in attempt.untried)
        if (!sent.contains(i.clientId)) ...i.photoIds,
    ]);
    if (_openAttempt == attempt) _openAttempt = null;
    await photos.flush();
  }

  /// Whether [uid]'s session on this shared phone stays only until their
  /// shift end is sent.
  Future<bool> _keptOnlyToSend(String uid) async =>
      setup.phone == PhoneKind.shelf && api.userId == uid && await store.sessionKeptFor() == uid;

  /// Before a start or a join: what waits goes first. A shared phone kept
  /// signed in only to send the last person's end never starts as them: it
  /// sends and signs out (the next person signs in).
  Future<void> _sendBeforeStart() async {
    final uid = api.userId;
    if (uid != null && await _keptOnlyToSend(uid)) {
      // A note alone waits for its writer's next sign-in.
      if (!await _sender.flush() && !_sender.onlyNotes) throw const ShiftApiException(ShiftApiError.network);
      await signOut();
      throw const ShiftApiException(ShiftApiError.signedOut);
    }
    await _sender.flush();
  }

  /// Whether the signed-in person's end of [shiftId] waits to be sent.
  Future<bool> _endQueued(String shiftId) async {
    final uid = api.userId;
    return uid != null && await outbox.endWaits(uid, shiftId);
  }

  /// A note to the office about [shiftId] (vehicle-app#215), with the time
  /// it was written. True: with the office; false: it waits in the [outbox]
  /// for signal. Throws [ShiftApiException] when the server refuses it.
  Future<bool> sendNote(String shiftId, String text) async {
    final item = OutboxItem(
      kind: OutboxKind.note,
      userId: _person ?? (throw const ShiftApiException(ShiftApiError.signedOut)),
      shiftId: shiftId,
      clientId: newClientId(),
      at: _clock(),
      text: text,
    );
    if (await _startSent(shiftId)) return _sender.sendNote(item);
    // The server does not know the shift yet: after its start.
    await _sender.add(item);
    return false;
  }

  /// The notes about [shiftId] that wait on this phone, newest first.
  Future<List<ShiftNote>> waitingNotes(String shiftId) async {
    final uid = _person;
    if (uid == null) return const [];
    return [
      for (final i in (await outbox.itemsOf(uid)).reversed)
        if (i.kind == OutboxKind.note && i.shiftId == shiftId) ShiftNote(id: i.clientId, body: i.text!, at: i.at, userId: uid, waiting: true),
    ];
  }

  /// The server refused a note of [userId] after its page had closed: said on
  /// the shift screen.
  Future<void> noteRefused(String? userId) async {
    if (userId == null) return;
    await outbox.tellNoteUndelivered(userId);
    await _sender.refresh();
  }

  /// Closes the note about a message to the office that did not arrive.
  Future<void> dismissUndeliveredNote() => _sender.dismissUndeliveredNote();

  /// Closes the note about an end-of-drive check the server refused.
  Future<void> dismissUndelivered() => _sender.dismissUndelivered();

  /// The shift-end checklists of [s]'s vehicle, kept on the phone for an end
  /// without signal (the driver only).
  Future<void> _keepEndChecklists(Shift s) async {
    final uid = api.userId;
    if (uid == null || crewRole != CrewRole.driver) return;
    await _endLists.keep(api, setup.operatorId, uid, s, _clock(), () => shift?.id == s.id && shift?.vehicleId == s.vehicleId && api.userId == uid);
  }

  /// The shift-end checklists kept for the current shift and its vehicle;
  /// null when none were kept. In a shift started without signal they are
  /// the ones kept with the check-in (vehicle-app#220).
  Future<List<Checklist>?> keptEndChecklists() async {
    final s = shift;
    final uid = _person;
    if (s == null || uid == null) return null;
    final lists = await _endLists.load(uid, s);
    final v = s.vehicleId;
    if (lists != null || v == null) return lists;
    return (await _keptCheckIn(uid))?.listsFor(v, ChecklistMoment.shiftEnd);
  }

  /// Sends a shift-end checklist run with an ID made on the phone and the
  /// time of the answer; without signal it waits in the [outbox], sent
  /// before the end ([OutboxSender.submitChecklist]).
  Future<ChecklistResult> submitEndChecklist(
    Checklist list,
    Map<String, Object?> answers, {
    required String shiftId,
    required String vehicleId,
    String? deviceId,
  }) async {
    final item = OutboxItem(
      kind: OutboxKind.checklist,
      userId: _person ?? (throw const ShiftApiException(ShiftApiError.signedOut)),
      shiftId: shiftId,
      clientId: newClientId(),
      at: _clock(),
      checklistId: list.id,
      vehicleId: vehicleId,
      answers: answers,
      deviceId: deviceId,
    );
    if (await _startSent(shiftId)) return _sender.submitChecklist(list, item);
    // The server does not know the shift yet: after its start.
    await _sender.add(item);
    return localChecklistResult(list, answers, item.clientId);
  }
}
