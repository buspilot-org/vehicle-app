part of 'shift_controller.dart';

/// One tap on "start" (vehicle-app#220): the shift's ID, made on the phone and
/// sent with every try, so that a lost reply never leaves a second shift.
class StartAttempt {
  final String shiftId = newClientId();

  /// The checklists answered in it without a failure that holds the start.
  final Set<String> answered = {};

  /// Checklist runs that found no connection: they go out with the start.
  final List<OutboxItem> waiting = [];

  /// Those of [waiting] that were never tried: the server cannot have them.
  final Set<OutboxItem> untried = {};

  /// The server could not be reached. The attempt goes on from what is kept
  /// on the phone and does not ask again: every try may take long where the
  /// signal is weak. The start is sent soon after.
  bool withoutSignal = false;
}

/// Starting a shift without signal (vehicle-app#220): the start and its
/// checks wait in the [ShiftController.outbox], and this phone's positions
/// stay on the phone until the server knows the shift.
extension ShiftControllerStart on ShiftController {
  /// How long a start waits for the server when it could go on without.
  static const onlineWait = Duration(seconds: 10);

  /// Where positions go while they are held: refused at once on the phone
  /// itself, so the Traccar SDK keeps them in its queue and tries again
  /// later. The engine would take positions of a shift it does not know and
  /// drop them.
  static const holdAddress = 'https://127.0.0.1:9/v1/positions';

  /// The current shift was started without signal and is not sent yet.
  bool get startWaiting => shift != null && _sender.startsWaiting.contains(shift!.id);

  /// The office needs to look at a start the server refused.
  bool get startRefused => _sender.startRefused;

  /// A start waited too long and was dropped: said until they close it.
  bool get startUndelivered => _sender.startUndelivered;

  Future<void> dismissUndeliveredStart() => _sender.dismissUndeliveredStart();

  Future<KeptCheckIn?> _keptCheckIn(String userId) =>
      KeptCheckIn.load(store, userId: userId, operatorId: setup.operatorId, now: _clock());

  /// Shows the check-in kept from this person's last load, unless one that
  /// loaded in this run is still there. False when there is none.
  Future<bool> _useKeptCheckIn(String userId) async {
    final kept = await _keptCheckIn(userId);
    final canStart = kept != null && !await _keptOnlyToSend(userId);
    if (api.userId != userId) return false;
    keptCanStart = canStart;
    if (vehicles.isNotEmpty && role != null) return checkInKept = true;
    if (kept == null) return false;
    final now = _clock();
    role ??= kept.role;
    vehicles = sortVehicles(kept.vehicles, lastVehicleId);
    plans = [
      for (final p in kept.plans)
        if (p.endsAt.isAfter(now) && (DateUtils.isSameDay(p.startsAt, now) || p.startsAt.isBefore(now))) p,
    ];
    return checkInKept = true;
  }

  /// Reads the check-in again every minute while the kept one shows, so that
  /// nobody has to. Not while a start is under way.
  void _watchKeptCheckIn() {
    if (shift != null) return;
    _poll?.cancel();
    _poll = Timer.periodic(ShiftController.pollInterval, (_) {
      if (shift == null && checkInKept && !_loading && !_busy && !startInProgress && !_inBackground) _load();
    });
  }

  /// The shift-start checklists of [vehicle] for a start without signal; null
  /// when this phone does not have what it needs (the checks are never
  /// skipped unasked). Never on a shared phone that is signed in only to
  /// send the last person's shift end.
  Future<List<Checklist>?> keptStartChecklists(Vehicle vehicle) async {
    final uid = api.userId;
    if (uid == null || await _keptOnlyToSend(uid)) return null;
    final kept = await _keptCheckIn(uid);
    if (kept == null || !kept.vehicles.any((v) => v.id == vehicle.id)) return null;
    return kept.listsFor(vehicle.id, ChecklistMoment.shiftStart);
  }

  /// Whether a failed check holds this person's start, as far as the phone
  /// knows; null: no, else whether they may answer again ([HeldStarts]).
  Future<bool?> startHeld() async {
    final uid = api.userId;
    return uid == null ? null : _heldStarts.held(uid, _clock());
  }

  /// Whether the failed check that holds this person's start still waits
  /// to be sent.
  Future<bool> _unsentHold() async {
    final uid = api.userId;
    if (uid == null || await startHeld() == null) return false;
    return (await outbox.itemsOf(uid)).any((i) => i.kind == OutboxKind.checklist && i.shiftId == null);
  }

  /// The server said that a failed check holds the start.
  Future<void> noteStartHeld({required bool again}) async {
    final uid = api.userId;
    if (uid != null) await _heldStarts.hold(uid, _clock(), again: again);
  }

  /// Sends a shift-start checklist run of [attempt]. Without signal it is
  /// kept for the start, and the result is worked out here. A failed one
  /// that holds the start goes to the office also when no shift starts.
  Future<ChecklistResult> submitStartChecklist(
    StartAttempt attempt,
    Checklist list,
    Map<String, Object?> answers, {
    required Vehicle vehicle,
    String? deviceId,
  }) async {
    final uid = api.userId ?? (throw const ShiftApiException(ShiftApiError.signedOut));
    final item = OutboxItem(
      kind: OutboxKind.checklist,
      userId: uid,
      shiftId: null,
      clientId: newClientId(),
      at: _clock(),
      checklistId: list.id,
      vehicleId: vehicle.id,
      answers: answers,
      deviceId: deviceId,
    );
    ChecklistResult? r;
    final untried = attempt.withoutSignal;
    if (!untried) {
      final mayWait = await keptStartChecklists(vehicle) != null;
      try {
        r = await _within(_sender.sendChecklist(item), mayWait);
      } on ShiftApiException catch (e) {
        if (!e.unreachable || !mayWait) rethrow;
        attempt.withoutSignal = true;
      }
    }
    if (r == null) {
      r = localChecklistResult(list, answers, item.clientId);
      if (r.blockingFailed) {
        await _sender.add(item);
      } else {
        attempt.waiting.add(item);
        if (untried) attempt.untried.add(item);
        _openAttempt = attempt;
      }
    }
    final short = list.alcoholKind == AlcoholCheckKind.short;
    if (r.blockingFailed) {
      final said = {for (final i in list.items) if (i.key == 'no_alcohol') i.id};
      await _heldStarts.hold(uid, _clock(), again: short && r.failedItems.every(said.contains));
    } else {
      attempt.answered.add(list.id);
      if (short && r.passed && await _heldStarts.held(uid, _clock()) == true) await _heldStarts.clear(uid, _clock());
    }
    return r;
  }

  /// [f], but no longer than [onlineWait] when the start can go on without
  /// the server ([bounded]).
  Future<T> _within<T>(Future<T> f, bool bounded) =>
      bounded ? f.timeout(onlineWait, onTimeout: () => throw const ShiftApiException(ShiftApiError.network)) : f;

  /// Starts the shift of [attempt] on the phone alone: it is on at once, with
  /// its positions, and goes to the server when there is signal.
  Future<void> startWithoutSignal(StartAttempt attempt, Vehicle vehicle, {String? plannedShiftId}) => _guarded(() async {
    final uid = api.userId ?? (throw const ShiftApiException(ShiftApiError.signedOut));
    final start = OutboxItem(
      kind: OutboxKind.start,
      userId: uid,
      shiftId: attempt.shiftId,
      clientId: attempt.shiftId,
      at: _clock(),
      vehicleId: vehicle.id,
      vehicleName: vehicle.name,
      deviceId: vehicle.signInRequired ? await deviceId() : null,
      plannedShiftId: plannedShiftId,
      operatorId: setup.operatorId,
    );
    await _sender.addStart(start, attempt.waiting);
    lastVehicleId = vehicle.id;
    await store.setLastVehicleId(vehicle.id);
    endedElsewhere = null;
    await _enterShift(_shiftOf(start), CrewRole.driver, resume: false);
  });

  /// The shift a waiting [start] makes, as the phone knows it.
  static Shift _shiftOf(OutboxItem start) => Shift(
    id: start.shiftId!,
    vehicleId: start.vehicleId,
    vehicleName: start.vehicleName ?? '',
    trackingDeviceId: start.deviceId,
    startedAt: start.at,
  );

  /// The shift [id] while its start waits to be sent, else null.
  Future<Shift?> _unsentShift(String id) async {
    final start = await outbox.waitingStart(id);
    return start == null ? null : _shiftOf(start);
  }

  /// A start of [userId] waits without its end, but the phone has no current
  /// shift: the app was closed between the two writes, or someone else signed
  /// in meanwhile. It is the phone's current one again.
  Future<void> _adoptStart(String userId) async {
    if (await store.currentShiftId() != null) return;
    final items = await outbox.itemsOf(userId);
    final ended = {for (final i in items) if (i.kind == OutboxKind.end) i.shiftId};
    // Not one of the operator this phone was set up for before.
    final start = items.where((i) => i.kind == OutboxKind.start && i.operatorId == setup.operatorId && !ended.contains(i.shiftId)).lastOrNull;
    if (start != null) await store.setCurrentShiftId(start.shiftId, userId: userId);
  }

  /// Sends the start of [shiftId] now if it waits. True when the server
  /// knows the shift.
  Future<bool> _startSent(String shiftId) async {
    if (await outbox.waitingStart(shiftId) == null) return true;
    await _sender.flush();
    return await outbox.waitingStart(shiftId) == null;
  }

  /// The same for the current shift, before something that needs the server:
  /// throws when it cannot be sent.
  Future<void> ensureStartSent() async {
    final s = shift;
    if (s != null && !await _startSent(s.id)) throw const ShiftApiException(ShiftApiError.startNotSent);
  }

  void _senderChanged() {
    final id = shift?.id;
    final waits = id != null && _sender.startsWaiting.contains(id);
    if (id == _unsentShown && !waits) {
      _unsentShown = null;
      unawaited(_startArrived(id));
    } else if (waits) {
      _unsentShown = id;
    }
    if (_held != null) unawaited(_releasePositions());
    // A checklist that waited may have gone: now its photos can.
    unawaited(photos.flush());
    notifyListeners();
  }

  /// The start went out: the shift is followed as any other from here.
  Future<void> _startArrived(String? id) async {
    // Not when only the session is gone.
    if (id == null || await outbox.waitingStart(id) != null || shift?.id != id) return;
    if (_poll != null) _startPolling();
    await checkShift();
  }

  // --- Positions ------------------------------------------------------------

  String get _positionsUrl => _held == null ? setup.traccarUrl : holdAddress;

  Future<void> _loadHeld() async {
    try {
      final j = jsonDecode(await store.heldPositions() ?? 'null');
      if (j is Map && j['shift'] is String && j['vehicle'] is String) {
        _held = (shiftId: j['shift'] as String, vehicleId: j['vehicle'] as String);
      }
    } on FormatException {
      // As if none.
    }
  }

  /// Before tracking for [s]: a shift the server does not know yet keeps its
  /// positions here. So does one that follows it while the engine has not
  /// read the first: all go out together, each with its own time.
  Future<void> _holdPositionsFor(Shift s) async {
    if (s.vehicleId == null || (_held == null && await outbox.waitingStart(s.id) == null)) return;
    if (_held?.shiftId == s.id) return;
    _held = (shiftId: s.id, vehicleId: s.vehicleId!);
    _releaseTries = 0;
    await store.setHeldPositions(jsonEncode({'shift': s.id, 'vehicle': s.vehicleId}));
  }

  /// Lets the held positions go once the start is with the server and the
  /// engine follows the shift; it asks every few seconds. Without a clear
  /// answer they go after about two minutes, in any case after half an hour.
  Future<void> _releasePositions() async {
    final h = _held;
    if (h == null || _releasing || _disposed) return;
    _releasing = true;
    _releaseTimer?.cancel();
    _releaseTimer = null;
    Duration? again;
    try {
      final uid = _person;
      final starts = (await outbox.items()).where((i) => i.kind == OutboxKind.start);
      if (starts.any((i) => i.shiftId == h.shiftId || (!i.refused && (uid == null || i.userId == uid)))) return;
      final ask = shiftFollowed;
      final followed = ask == null ? true : await ask(h.vehicleId, h.shiftId);
      if (_held != h) {
        again = Duration.zero;
        return;
      }
      _releaseTries++;
      if (followed != true && _releaseTries < (followed == null ? 24 : 80)) {
        again = _releaseTries < 24 ? const Duration(seconds: 5) : const Duration(seconds: 30);
        return;
      }
      await tracking.sendTo(serverUrl: setup.traccarUrl, deviceId: await deviceId());
      if (_held != h) {
        again = Duration.zero;
        return;
      }
      _held = null;
      _releaseTries = 0;
      await store.setHeldPositions(null);
    } finally {
      _releasing = false;
      if (again != null && !_disposed) _releaseTimer = Timer(again, _releasePositions);
    }
  }
}
