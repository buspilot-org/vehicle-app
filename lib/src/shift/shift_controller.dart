import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show DateUtils;

import '../messages/crew_messages.dart';
import '../messages/messages_models.dart' show ShiftNote;
import '../recording/recording_api.dart';
import '../recording/recording_drive.dart';
import '../setup/setup_payload.dart';
import '../setup/setup_store.dart';
import '../tracking/shift_watch.dart' show ShiftWatchResult;
import 'checklist_photos.dart';
import 'end_checklists.dart';
import 'kept_check_in.dart';
import 'shift_api.dart';
import 'shift_models.dart';
import 'shift_outbox.dart';
import 'shift_stream.dart';
import 'shift_tracking.dart';
import 'staff_card.dart' show CardSession;

part 'shift_controller_assistants.dart';
part 'shift_controller_outbox.dart';
part 'shift_controller_session.dart';
part 'shift_controller_shared.dart';
part 'shift_controller_start.dart';

enum ShiftPhase {
  loading,
  signedOut,

  /// Signed in, but not staff of the operator this phone is set up for.
  notStaff,

  /// Signed in, no shift: pick a vehicle or join a shift.
  checkIn,
  inShift,
}

/// The person-based flow: sign-in, check-in, the shift and its end.
///
/// Positions are sent only while the user drives a shift with this phone as
/// its tracking phone; the controller stops them whenever the shift ends,
/// whoever ended it.
class ShiftController extends ChangeNotifier {
  ShiftController({
    required this.api,
    required this.store,
    required this.setup,
    required this.tracking,
    DateTime Function()? clock,
    String? busScreenDeviceId,
    this.stream,
    this.askShiftOpen,
    this.shiftFollowed,
    this.messages,
    RecordingApi? recordings,
    ShiftOutbox? outbox,
    this._photoFiles,
  }) : _clock = clock ?? DateTime.now,
       _deviceId = busScreenDeviceId,
       busScreen = busScreenDeviceId != null,
       outbox = outbox ?? ShiftOutbox(null, clock) {
    messages?.onPlanNews = _planNews;
    if (recordings != null) {
      recording = RecordingDrive(api: recordings, tracking: tracking, clock: _clock, shift: _recordingShift)..addListener(_changed);
    }
  }

  /// Drives that record a route's line (vehicle-app#228); null on a bus
  /// screen, which cannot start one.
  RecordingDrive? recording;

  RecordingShift? _recordingShift() {
    final s = shift;
    return s == null || phase != ShiftPhase.inShift
        ? null
        : (shiftId: s.id, operatorId: setup.operatorId, vehicleId: s.vehicleId, tracks: tracksShift, drives: crewRole == CrewRole.driver);
  }

  /// News of the plan came while [busy]: read when that is over
  /// (vehicle-app#224).
  bool _planNewsWaits = false;

  Future<void> _planNews() async {
    _planNewsWaits = busy;
    if (!_disposed && phase == ShiftPhase.checkIn && !busy) await _readAgain();
  }

  final ShiftApi api;
  final SetupStore store;
  SetupPayload setup;
  final ShiftTracking tracking;
  final DateTime Function() _clock;

  /// Shift ends made without signal, sent later (vehicle-app#189).
  final ShiftOutbox outbox;
  late final OutboxSender _sender = OutboxSender(outbox: outbox, api: api, onChanged: _senderChanged, onRetry: () => sendWaiting());
  late final _endLists = KeptEndChecklists(store);

  /// Photos of answered checklists on their way to the office (server#32).
  late final ChecklistPhotos photos = ChecklistPhotos(
    api: api,
    runWaits: _photoRunWaits,
    onChanged: _photosChanged,
    files: _photoFiles,
    clock: _clock,
  );
  final PhotoFiles? _photoFiles;

  /// The start under way whose checklists wait in it ([StartAttempt.waiting]).
  StartAttempt? _openAttempt;

  /// A shift end (or an assistant leaving) of the signed-in person was made
  /// without signal and waits to be sent; nothing for them to do.
  bool get endWaiting => _sender.endWaiting;

  /// A note to the office waits to be sent; nothing to do.
  bool get noteWaiting => _sender.noteWaiting;

  /// A note to the office never arrived: said until they close it.
  bool get noteUndelivered => _sender.noteUndelivered;

  /// Notices, late messages and notes (vehicle-app#21); null on a bus
  /// screen, which has none. This controller says who is signed in.
  final CrewMessages? messages;

  /// What waits is an assistant leaving (for the note).
  bool get leaveWaiting => _sender.waitingLeave;

  /// An end-of-drive check of the signed-in person, made without signal,
  /// was refused by the server for good: a calm note until they close it.
  bool get endCheckUndelivered => _sender.undelivered;

  /// The engine's stream for the open shift (buspilot-org/server#286): the
  /// shift is read as soon as it changes (ended in Office, someone joined),
  /// and while the stream is live, the poll reads only every [checkEvery].
  /// Null without an engine: the poll alone, as before.
  final ShiftStream? stream;

  /// Whether this phone's shift is still open on the server, asked with the
  /// phone's ID alone (`ShiftWatch.check`): the only answer to be had while
  /// nobody is signed in ([signInNeeded]). Null: not asked.
  final Future<ShiftWatchResult> Function()? askShiftOpen;

  /// Whether the engine takes the positions of a shift (its vehicle and
  /// ID); null when it cannot say. Held positions wait for it
  /// ([ShiftControllerStart]). Null without an engine.
  final Future<bool?> Function(String vehicleId, String shiftId)? shiftFollowed;

  late final _heldStarts = HeldStarts(store);

  /// The shift whose positions stay on the phone, null when they go out.
  ({String shiftId, String vehicleId})? _held;
  Timer? _releaseTimer;
  int _releaseTries = 0;
  bool _releasing = false;

  /// The current shift as long as its start waits, to see it go.
  String? _unsentShown;

  /// A bus screen (vehicle-app#154): signed in as its bus, working for the
  /// person picked from today's crew list; it sends with its own ID and
  /// stays with its bus (no change of bus, no joining, no bookings).
  final bool busScreen;

  /// The current time (fixed in tests).
  DateTime get now => _clock();

  ShiftPhase phase = ShiftPhase.loading;
  StaffRole? role;

  /// The signed-in person at this phone's operator, from the server on each
  /// load (vehicle-app#108): the shown names come from here, never from the
  /// setup. Null while signed out, loading or not staff there.
  StaffSelf? staff;

  /// The operator's current name in [languageCode], or null.
  String? operatorName(String languageCode) => cleanName(staff?.operator.name(languageCode));

  /// The person's own name kept on the phone from their last load
  /// (vehicle-app#111): stands in while the server cannot be read. Only ever
  /// this person's (kept per user ID); none after sign-out or when not staff.
  String? _keptOwnName;

  /// The signed-in person's name for greetings: their own (server#202: each
  /// person sets their own name); null without one.
  String? get staffName => ownName;

  String? _nameAskedFor;

  /// Before a check-in: the person has no name of their own yet (read from
  /// the server, not just unreadable) and was not asked since the app
  /// started. "Later" is always fine; the next app start asks again. Per
  /// person: on a shared phone the next one is asked too.
  bool get shouldAskName => _nameAskedFor != api.userId && staff != null && staff!.ownNameRead && staff!.ownName == null;

  /// The name question was shown to the signed-in person (answered or put off).
  void nameAsked() => _nameAskedFor = api.userId;

  /// Saves the person's own name (null clears it) and keeps it on the phone
  /// for loads that fail. Throws [ShiftApiException].
  Future<void> saveOwnName(String? name) async {
    final saved = await api.setOwnName(name);
    staff = staff?.withOwnName(saved);
    _keptOwnName = saved;
    final uid = api.userId;
    if (uid != null) await store.setOwnName(uid, saved);
    notifyListeners();
  }

  /// The person's own name, as the server copies it into checklist records;
  /// the one kept from the last load while it cannot be read.
  String? get ownName {
    final s = staff;
    return s != null && s.ownNameRead ? s.ownName : _keptOwnName;
  }

  List<Vehicle> vehicles = const [];
  List<PlannedShift> plans = const [];

  /// The person's vehicle bookings for today (vehicle-app#114), earliest
  /// first.
  List<VehicleBooking> bookings = const [];

  /// [bookings] are the ones kept on the phone from this person's last load
  /// (no connection): shown, but nothing can be started or logged from them.
  bool bookingsKept = false;

  /// [vehicles] and [plans] are from an earlier load (no connection now,
  /// vehicle-app#220): a drive can start from them.
  bool checkInKept = false;

  /// With [checkInKept]: this phone has what a start without signal needs.
  bool keptCanStart = false;

  /// The trip log to offer once after this phone ended a drive on a booked
  /// vehicle; see [takeLogPending].
  VehicleBooking? _logPending;
  String? lastVehicleId;

  Shift? shift;
  CrewRole? crewRole;

  /// [shift] is the copy kept on the phone (the app started without
  /// connection, vehicle-app#187) until the server answers again.
  bool shiftKept = false;

  /// The server refuses this person's sign-in, or it is gone, during their
  /// shift (vehicle-app#186): the shift and the positions go on, and the
  /// sign-in comes after the shift ([ShiftControllerSession]).
  bool signInNeeded = false;

  /// Whose shift [shift] is, also without a session.
  String? _shiftUser;

  /// The signed-in person, or during a shift without a session its person.
  String? get _person => api.userId ?? (shift == null ? null : _shiftUser);

  /// Whose a note typed now is.
  String? get person => _person;

  /// A shift was ended here without a session: its end goes out with this
  /// person's next sign-in (a note on the sign-in screen).
  bool endWaitsForSignIn = false;

  /// The same for a note to the office.
  bool noteWaitsForSignIn = false;

  /// A shared phone signed out because no shift had started
  /// ([ShiftControllerShared]); a note until the next sign-in.
  bool signedOutIdle = false;

  /// How often that happened: the screens opened by that person close then.
  int idleSignOuts = 0;

  /// The phone is in use without a shift (a test drive): a shared one does
  /// not sign out meanwhile.
  bool Function()? inUse;

  /// A shared phone signs out when no shift starts this long after the
  /// sign-in (vehicle-app#204).
  static const startWithin = Duration(minutes: 15);

  /// While a check-in is open (the checks before the drive), it may take
  /// this long: nobody loses answers half way.
  static const startWithinCheckIn = Duration(minutes: 30);
  Timer? _idleTimer;

  /// A shift that ended without this phone ending it (automatically, taken
  /// over, or in Office). Shown once on the check-in screen.
  Shift? endedElsewhere;

  /// The last load error (shown with a retry button); null when loaded.
  ShiftApiException? loadError;

  /// Tracking should run but did not start (permissions, settings).
  String? trackingError;

  /// The phone check (vehicle-app#18) should open once: set when a shift
  /// starts or is joined on this phone, cleared by the screen that opens it.
  bool checkPending = false;

  /// The last phone check of the current shift on this phone: true all set,
  /// false something to fix, null not run yet.
  bool? lastCheckOk;

  bool _busy = false;

  /// A check-in flow (permissions, dialogs, checklists) is open; a second
  /// tap is ignored.
  bool startInProgress = false;
  bool get busy => _busy;

  Timer? _poll;
  static const pollInterval = Duration(seconds: 60);

  /// Light on the database (vehicle-app#132): while the engine's check says
  /// the bus's open shift is still this one ([engineSawShift]), the shift
  /// is read from Buspilot only every [checkEvery]; without the engine's
  /// word, every [pollInterval] as before. Never in the background:
  /// [ShiftWatch] covers a phone that sends positions there.
  static const checkEvery = Duration(minutes: 5);

  /// How long the engine's word counts (its check runs at least every
  /// 3 min while the on-the-road screen shows).
  static const engineWordFor = Duration(minutes: 4);

  /// After this, coming back to the app reads the shift again.
  static const checkOnResumeAfter = Duration(seconds: 30);

  /// The last read of the shift, and the last time the engine said its
  /// open shift is this one.
  DateTime? _checkedAt;
  DateTime? _engineSaidAt;

  String? _deviceId;

  /// This phone's tracking ID for shifts (the bus screen's own on a bus
  /// screen).
  Future<String> deviceId() async => _deviceId ??= await store.deviceId();

  /// Whether this phone sends the positions of the current shift.
  bool get tracksShift => shift?.trackingDeviceId != null && shift?.trackingDeviceId == _deviceId && crewRole == CrewRole.driver;

  /// Whether positions are really being sent for the current shift.
  bool get trackingRunning => tracksShift && tracking.running;

  /// Restores the state after an app start.
  Future<void> init() async {
    // Reads whether the SDK tracks (it may run since a reboot).
    await tracking.init();
    await deviceId();
    await _loadHeld();
    lastVehicleId = await store.lastVehicleId();
    await _load();
    unawaited(_releasePositions());
  }

  Future<void> retry() => _load();

  /// Whose own sign-in the server was told about ([ShiftControllerSession]).
  String? _ownSignInMarkedFor;

  bool _loading = false;

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    final userId = api.userId;
    try {
      await _loadInner();
    } finally {
      _loading = false;
      await _watchIdle();
    }
    // Someone else signed in meanwhile: their own load did not start.
    if (!_disposed && api.userId != null && api.userId != userId) await _load();
  }

  Future<void> _loadInner() async {
    loadError = null;
    unawaited(photos.flush());
    // A shift end of this person that waits (since before a restart, or a
    // sign-out): the note, and tries until sent, also when this load fails.
    await _sender.refresh();
    if (_sender.waiting) _sender.retryLater();
    final userId = api.userId;
    if (userId == null) {
      staff = null;
      // The session was lost during the shift: back to the shift, never to
      // the sign-in (vehicle-app#186). None after a sign-out.
      if (await _enterKeptShift(await store.currentShiftUser(), noSession: true)) return;
      await _forgetKept();
      await _noteEndForSignIn();
      phase = ShiftPhase.signedOut;
      notifyListeners();
      return;
    }
    await _adoptStart(userId);
    // Back after a while on a shared phone, no shift started: not shown to
    // whoever holds the phone now.
    if (await _idleTooLong()) return _signOutIdle();
    try {
      staff = await api.staffSelf(setup.operatorId);
      role = staff?.operator.role;
      if (role == null) {
        // Their access was removed: no notice stays on the screen, no push.
        unawaited(messages?.leaving());
        await _forgetKept();
        // Nor does the phone record on for a drive whose start still waits:
        // there is no screen to end it on.
        if (tracking.running) await tracking.stop();
        unawaited(outbox.dropOld());
        unawaited(photos.dropOld());
        phase = ShiftPhase.notStaff;
        notifyListeners();
        return;
      }
      // A sign-out while this load waited: nothing kept for them.
      if (api.userId == userId) await _keepOwnName(userId, staff!);
      unawaited(_markOwnSignIn(userId));
      if (api.userId == userId && !await _keptOnlyToSend(userId)) messages?.signedIn(userId);
      // The server is there: what waited too long goes, whoever wrote it.
      unawaited(outbox.dropOld());
      unawaited(photos.dropOld());
      // A shift end that waits goes first (a shared phone signs out then).
      if (await _sendWaiting()) return;
      if (!await _restoreShift()) {
        stopPolling();
        await _loadCheckIn();
      }
    } on ShiftApiException catch (e) {
      final refused = e.error == ShiftApiError.signedOut;
      // Refused at the start, during this person's shift: the shift stays
      // (vehicle-app#186).
      if (refused && phase == ShiftPhase.loading && await _enterKeptShift(userId, noSession: true)) return;
      if (refused) {
        staff = null;
        await _forgetKept();
      } else if (staff == null && api.userId == userId) {
        // Not loaded (offline): the name and bookings from this person's
        // last load.
        _keptOwnName = await store.ownName(userId);
        _useKeptBookings(await _keptBookings(userId));
      }
      // Not while an older shift may still be open: it is read first.
      if (e.unreachable && shift == null && api.userId == userId && await store.currentShiftId() == null && await _useKeptCheckIn(userId)) {
        _watchKeptCheckIn();
      }
      _onError(e);
      // Offline at start in this person's shift (the app was closed or the
      // phone restarted on the road, vehicle-app#187): the shift as last
      // read, so that the crew keep their screen; the shift poll reads it
      // again and ends it here if it ended meanwhile.
      if (phase == ShiftPhase.loading && api.userId == userId && await _enterKeptShift(userId)) {
        loadError = null;
      } else if (phase == ShiftPhase.loading) {
        // Offline at start with a stored tracking shift: keep it tracking
        // and try again every minute, so that it stops soon after the shift
        // ended.
        if (await store.currentShiftId() != null) {
          await tracking.resume(serverUrl: _positionsUrl, deviceId: await deviceId());
          _poll?.cancel();
          _poll = Timer.periodic(pollInterval, (_) {
            if (shift == null && !_loading) _load();
          });
        }
        // The check-in screen shows the error with a retry button.
        phase = ShiftPhase.checkIn;
      }
    }
    notifyListeners();
  }

  /// Keeps the own name just read for the next load that fails; when it
  /// could not be read, the one kept before stands in.
  Future<void> _keepOwnName(String userId, StaffSelf s) async {
    if (s.ownNameRead) {
      _keptOwnName = s.ownName;
      await store.setOwnName(userId, s.ownName);
    } else {
      _keptOwnName = await store.ownName(userId);
    }
  }

  /// Forgets the name, bookings and shift kept for this person.
  Future<void> _forgetKept() async {
    _keptOwnName = null;
    _dropBookings();
    _keptShiftJson = null;
    await store.forgetOwnName();
    await store.forgetKeptBookings();
    await store.setKeptShift(null);
    await store.setKeptCheckIn(null);
    checkInKept = false;
    await store.setKeptEndChecklists(null);
    await store.forgetKeptTrip();
  }

  /// Keeps [s] on the phone as this person's open shift, for a start
  /// without connection (vehicle-app#187); written only when it changed.
  Future<void> _keepShift(Shift s, CrewRole r) async {
    final uid = api.userId;
    if (uid == null) return;
    final json = jsonEncode({'user': uid, 'operator': setup.operatorId, 'role': r.name, 'shift': s.toKept()});
    if (json == _keptShiftJson) return;
    _keptShiftJson = json;
    await store.setKeptShift(json);
  }

  String? _keptShiftJson;

  /// A kept shift that started longer ago is not shown: it has surely
  /// ended (the phone was off overnight), and the server will say so.
  static const keptShiftFor = Duration(hours: 20);

  /// Reads the signed-in person's details (staff row, own name) without
  /// touching the shift: after a start from the kept shift. False when they
  /// could not be read.
  Future<bool> _loadStaff() async {
    final uid = api.userId;
    if (uid == null) return false;
    try {
      final s = await api.staffSelf(setup.operatorId);
      if (api.userId != uid) return false;
      staff = s;
      role = s?.operator.role;
      if (s != null) await _keepOwnName(uid, s);
      if (s != null && api.userId == uid && !await _keptOnlyToSend(uid)) messages?.signedIn(uid);
      return s != null;
    } on ShiftApiException {
      return false;
    }
  }

  /// The shift kept for [userId] at this phone's operator, when it is still
  /// the phone's current shift and theirs.
  Future<(Shift, CrewRole)?> _keptOpenShift(String userId) async {
    final id = await store.currentShiftId();
    if (id == null || await store.currentShiftUser() != userId) return null;
    // Started without signal and not sent yet: it stays until it is.
    final unsent = await _unsentShift(id);
    if (unsent != null) return await _endQueued(id) ? null : (unsent, CrewRole.driver);
    final json = await store.keptShift(userId);
    if (json == null) return null;
    try {
      final kept = jsonDecode(json);
      if (kept is! Map || kept['operator'] != setup.operatorId || kept['shift'] is! Map) return null;
      final s = Shift.fromJson(Map<String, dynamic>.from(kept['shift'] as Map));
      final r = CrewRole.values.where((r) => r.name == kept['role']).firstOrNull;
      final age = _clock().difference(s.startedAt);
      return s.id == id && r != null && age < keptShiftFor ? (s, r) : null;
    } on Object {
      // Not readable (an older or broken copy): as if none.
      return null;
    }
  }

  void _dropBookings() {
    bookings = const [];
    bookingsKept = false;
    _logPending = null;
  }

  /// The bookings kept from this person's last load at this phone's
  /// operator that are still today.
  Future<List<VehicleBooking>> _keptBookings(String userId) async {
    final json = await store.keptBookings(userId);
    if (json == null) return const [];
    try {
      final kept = jsonDecode(json);
      if (kept is! Map || kept['operator'] != setup.operatorId || kept['bookings'] is! List) return const [];
      final now = _clock();
      return [
        for (final j in kept['bookings'] as List)
          if (j is Map<String, dynamic>) ?VehicleBooking.fromJson(j),
      ].where((b) => b.isOn(now)).toList();
    } on FormatException {
      return const [];
    }
  }

  /// Counts the shifts entered: a load that was reading meanwhile (the kept
  /// check-in is read again every minute) leaves the new one alone.
  int _entered = 0;

  /// True when a shift is open (and shown).
  Future<bool> _restoreShift() async {
    final entered = _entered;
    final id = await store.currentShiftId();
    final owner = await store.currentShiftUser();
    if (id != null && owner != null && owner != api.userId) {
      // Someone else's shift on a shared phone (their session was lost):
      // not this person's to end or to be told about. Only make sure this
      // phone no longer sends positions for it.
      await store.setCurrentShiftId(null);
      _dropShift();
      if (tracking.running) await tracking.stop();
    } else if (id != null && await _endQueued(id)) {
      // Ended on this phone, the end still waits to be sent (a kill between
      // the two writes): not entered again.
      await store.setCurrentShiftId(null);
    } else if (id != null) {
      // The server does not know it yet: nothing to read.
      final unsent = await _unsentShift(id);
      if (unsent != null) {
        await _enterShift(unsent, CrewRole.driver, resume: true);
        return true;
      }
      final s = await api.shift(id);
      final r = s == null ? null : await api.crewRole(id);
      if (_entered != entered) return true;
      if (s != null && s.open && r != null) {
        await _enterShift(s, r, resume: true);
        return true;
      }
      // Ended while the app was closed (or this person left its crew);
      // _ended also loads the check-in.
      // Taken off the shift by its driver (server#35), an assistant no longer
      // reads it: then the copy on the phone says which bus it was.
      final user = api.userId;
      final kept = s == null && user != null ? await _keptOpenShift(user) : null;
      if (_entered != entered) return true;
      await _ended(s ?? kept?.$1, byMe: false);
      return true;
    }
    final mine = await api.openShift(setup.operatorId);
    if (_entered != entered) return true;
    // Its end waits to be sent (vehicle-app#189): ended here, not entered
    // again, and no positions for it.
    if (mine != null && !await _endQueued(mine.shift.id)) {
      if (_entered == entered) await _enterShift(mine.shift, mine.role, resume: true);
      return true;
    }
    if (_entered != entered) return true;
    // Nothing open: make sure nothing tracks (for example a shift that ended
    // while the phone had no state).
    if (tracking.running) await tracking.stop();
    return false;
  }

  /// Counts the reads of the check-in: only the newest one is shown and kept.
  int _checkInReads = 0;

  /// [refresh]: the start page is open and read again. False when the answer
  /// came too late: a shift began or a newer read meanwhile, or the person
  /// signed out.
  Future<bool> _loadCheckIn({bool refresh = false}) async {
    final r = role;
    if (r == null) return false;
    final today = _clock();
    final userId = api.userId;
    final read = ++_checkInReads;
    bool late() => api.userId != userId || read != _checkInReads || (refresh && (phase != ShiftPhase.checkIn || shift != null));
    final List<Object?> results;
    try {
      results = await Future.wait([
        api.vehicles(setup.operatorId, r),
        api.plannedShifts(setup.operatorId, today),
        _loadBookings(today),
        _loadShiftChecklists(),
      ]);
    } on ShiftApiException catch (e) {
      // No connection: the bookings from this person's last load.
      if (late()) return false;
      if (e.error != ShiftApiError.signedOut && userId != null) {
        _useKeptBookings(await _keptBookings(userId));
        if (e.unreachable && await _useKeptCheckIn(userId)) _watchKeptCheckIn();
        if (late()) return false;
      }
      rethrow;
    }
    // Nothing shown or kept for someone who signed out meanwhile.
    if (late()) return false;
    vehicles = sortVehicles(results[0] as List<Vehicle>, lastVehicleId);
    plans = results[1] as List<PlannedShift>;
    checkInKept = false;
    loadError = null;
    final loaded = results[2] as List<VehicleBooking>?;
    final lists = results[3] as List<Checklist>?;
    if (userId != null) {
      // Without the checklists the earlier copy stays, all of one time.
      if (lists != null) {
        await KeptCheckIn(at: today, role: r, vehicles: vehicles, plans: plans, checklists: lists).save(store, userId: userId, operatorId: setup.operatorId);
        if (late()) return false;
      }
      if (loaded != null) {
        bookings = loaded;
        bookingsKept = false;
        await store.setKeptBookings(
          userId,
          jsonEncode({
            'operator': setup.operatorId,
            'bookings': [for (final b in loaded) b.toKept()],
          }),
        );
      } else {
        _useKeptBookings(await _keptBookings(userId));
      }
    }
    // Not after a sign-out meanwhile (a shared phone that sent its waiting
    // shift end, vehicle-app#189).
    // Nor when a drive started meanwhile.
    if (late() || shift != null) return false;
    phase = ShiftPhase.checkIn;
    return true;
  }

  /// The checklists to keep for a start without signal, or null when they
  /// cannot be read: never in the way of the check-in.
  Future<List<Checklist>?> _loadShiftChecklists() async {
    try {
      return await api.shiftChecklists(setup.operatorId);
    } on ShiftApiException {
      return null;
    }
  }

  /// Today's bookings, or null when they cannot be read: they are a help
  /// and never hold up the check-in (the kept ones stand in).
  Future<List<VehicleBooking>?> _loadBookings(DateTime today) async {
    try {
      return await api.bookings(setup.operatorId, today);
    } on ShiftApiException {
      return null;
    }
  }

  /// Shows the kept bookings; ones loaded before that are still today stay
  /// (a refresh that failed).
  void _useKeptBookings(List<VehicleBooking> kept) {
    final now = _clock();
    final loaded = bookingsKept ? const <VehicleBooking>[] : bookings.where((b) => b.isOn(now)).toList();
    if (loaded.isNotEmpty) {
      bookings = loaded;
      return;
    }
    bookings = kept;
    bookingsKept = kept.isNotEmpty;
  }

  /// When the start page was last read again.
  DateTime? _checkInAt;

  /// Reloads vehicles and plans.
  Future<void> refreshCheckIn() async {
    loadError = null;
    _checkInAt = _clock();
    try {
      if (!await _loadCheckIn(refresh: true)) return;
      _markAgain();
      if (await _sendWaiting()) return;
    } on ShiftApiException catch (e) {
      if (e.error == ShiftApiError.signedOut) {
        staff = null;
        await _forgetKept();
      }
      _onError(e);
    }
    notifyListeners();
  }

  void _onError(ShiftApiException e) {
    if (e.error == ShiftApiError.signedOut) {
      if (_sender.waiting && !_sender.onlyNotes) endWaitsForSignIn = true;
      phase = ShiftPhase.signedOut;
      unawaited(_noteEndForSignIn().then((_) => notifyListeners()));
    } else {
      loadError = e;
    }
  }

  /// Forgets the shift in memory and stops its poll (not the tracking).
  void _dropShift() {
    stopPolling();
    _endLists.reset();
    checkPending = false;
    lastCheckOk = null;
    shift = null;
    crewRole = null;
    assistants = const [];
    shiftKept = false;
    signInNeeded = false;
    trackingError = null;
  }

  // --- Sign-in --------------------------------------------------------------

  Future<void> sendCode(String email, {String? captchaToken}) => api.sendCode(email, captchaToken: captchaToken);

  Future<void> verifyCode(String email, String code) async {
    await api.verifyCode(email, code);
    await _onlyShiftPerson();
    await _signedIn();
  }

  /// The session a staff card opened (vehicle-app#204); as after the code
  /// from the email.
  Future<void> signInWithCard(CardSession session) async {
    await api.openSession(accessToken: session.accessToken, refreshToken: session.refreshToken);
    await _onlyShiftPerson();
    await _signedIn();
  }

  /// The app review sign-in (server#64); see [ShiftApi.signInWithPassword].
  Future<void> signInWithPassword(String email, String password, {String? captchaToken}) async {
    await api.signInWithPassword(email, password, captchaToken: captchaToken);
    await _onlyShiftPerson();
    await _signedIn();
  }

  /// A name was picked on a bus screen: loads that person's check-in or
  /// their open shift, as after a sign-in.
  Future<void> personPicked() => _signedIn();

  Future<void> _signedIn() async {
    _ownSignInMarkedFor = null;
    messages?.newSignIn();
    // A new sign-in is never signed out for an earlier shift end.
    await store.setSessionKeptFor(null);
    await store.setSignedInAt(_clock());
    endWaitsForSignIn = false;
    noteWaitsForSignIn = false;
    signedOutIdle = false;
    // A shared phone may still show the previous person's notice, and hold
    // their shift in memory (their session was lost mid-shift).
    endedElsewhere = null;
    _dropShift();
    // Nor show the previous person's names while this one's load fails.
    staff = null;
    role = null;
    _keptOwnName = null;
    _dropBookings();
    vehicles = const [];
    plans = const [];
    checkInKept = false;
    phase = ShiftPhase.loading;
    notifyListeners();
    await _load();
  }

  /// Once at a time: a second one would end after the next person's sign-in.
  Future<void> signOut() => _signingOut ??= _signOutNow().whenComplete(() => _signingOut = null);
  Future<void>? _signingOut;

  Future<void> _signOutNow() async {
    // A shift end that waits is sent first when it can be at once; else it
    // waits for this person's next sign-in on the phone.
    if (_sender.waiting) await _sender.flush().timeout(const Duration(seconds: 5), onTimeout: () => false);
    await store.setSessionKeptFor(null);
    await _forgetKept();
    await messages?.leaving();
    await api.signOut();
    // Again: a load that was under way may have kept them meanwhile.
    await _forgetKept();
    role = null;
    staff = null;
    vehicles = const [];
    plans = const [];
    _stopIdleWatch();
    await store.setSignedInAt(null);
    // What could not be sent just now waits for its person.
    await _noteEndForSignIn();
    phase = ShiftPhase.signedOut;
    notifyListeners();
  }

  // --- Start ----------------------------------------------------------------

  /// One `start_shift` call. On [ShiftStarted], the shift is shown and
  /// tracking starts. A lost race (`concurrent_start`) is retried once.
  /// [attempt]: the tap this call belongs to. When the drive can also start
  /// without signal, the server gets [ShiftControllerStart.onlineWait] to
  /// answer.
  Future<StartShiftResult> requestStart(Vehicle vehicle, {String? plannedShiftId, bool takeover = false, StartAttempt? attempt}) =>
      _guarded(() async {
        final id = (attempt ?? StartAttempt()).shiftId;
        final bounded = attempt != null && await keptStartChecklists(vehicle) != null;
        // A shift end that waits goes first; the start does not wait for it.
        await _within(_sendBeforeStart(), bounded);
        // A failed check that holds the start is not with the server yet: it
        // would let the start through. The hold on the phone counts.
        if (await _unsentHold()) throw const ShiftApiException(ShiftApiError.network);
        final device = vehicle.signInRequired ? await deviceId() : null;
        Future<StartShiftResult> ask() => _within(
          api.startShift(vehicleId: vehicle.id, deviceId: device, plannedShiftId: plannedShiftId, takeover: takeover, clientId: id),
          bounded,
        );
        var r = await ask();
        if (r is ShiftConflict && r.openShift == null) r = await ask();
        // In the way: this person's own shift, ended on this phone and still
        // waiting to be sent. Sent now, the start is tried again.
        final inTheWay = r is ShiftConflict ? r.openShift?.id : null;
        if (inTheWay != null && await _endQueued(inTheWay) && await _sender.flush()) r = await ask();
        final uid = api.userId;
        if (uid != null && (r is ShiftStarted || r is ChecklistsRequired)) await _heldStarts.clear(uid, _clock());
        if (r is ShiftStarted) {
          lastVehicleId = vehicle.id;
          await store.setLastVehicleId(vehicle.id);
          endedElsewhere = null;
          await _enterShift(r.shift, CrewRole.driver, resume: false);
        }
        return r;
      });

  /// Today's trips per vehicle for the question before the checks
  /// (vehicle-app#43); null when they cannot be loaded quickly (the question
  /// is a help and never holds up the start).
  /// Shows as busy meanwhile (a spinner on the check-in screen).
  Future<TripsToday?> tripsToday({Duration timeout = const Duration(seconds: 5)}) => _guarded(() async {
    if (checkInKept) return null;
    try {
      return await api.tripsToday(setup.operatorId).timeout(timeout);
    } on Exception {
      return null;
    }
  });

  /// The vehicles the person may drive, for "Change bus" (also after an app
  /// restart during a shift, when the check-in list was never loaded).
  Future<List<Vehicle>> pickableVehicles() async {
    final r = role;
    if (vehicles.isNotEmpty || r == null) return vehicles;
    return vehicles = sortVehicles(await api.vehicles(setup.operatorId, r), lastVehicleId);
  }

  /// One `change_shift_vehicle` call ("Change bus", vehicle-app#43). On
  /// [ShiftStarted] the shift is shown on its new bus; this phone keeps or
  /// starts sending positions when it tracks there, and stops when the new
  /// bus has its own tracker. The phone check is not opened again. A lost
  /// race (`concurrent_start`) is retried once.
  Future<StartShiftResult> requestChange(Vehicle vehicle, {bool takeover = false}) => _guarded(() async {
    final s = shift;
    final r0 = crewRole;
    if (s == null || r0 == null) throw const ShiftApiException(ShiftApiError.refused);
    await ensureStartSent();
    // This phone tracks on the new bus when it tracks now, or when nobody
    // does (the old bus had its own tracker); otherwise the shift keeps the
    // other phone.
    final device = vehicle.signInRequired && (tracksShift || s.trackingDeviceId == null) ? await deviceId() : null;
    var r = await api.changeShiftVehicle(shiftId: s.id, vehicleId: vehicle.id, deviceId: device, takeover: takeover);
    if (r is ShiftConflict && r.openShift == null) {
      r = await api.changeShiftVehicle(shiftId: s.id, vehicleId: vehicle.id, deviceId: device, takeover: takeover);
    }
    if (r is ShiftStarted) {
      // The drive ended meanwhile (the shift poll, Office): nothing to show.
      if (shift?.id != r.shift.id) throw const ShiftApiException(ShiftApiError.refused);
      lastVehicleId = vehicle.id;
      await store.setLastVehicleId(vehicle.id);
      await _enterShift(r.shift, r0, resume: true);
    }
    return r;
  });

  /// Who rides along on the driver's shift, as last read (server#35).
  List<ShiftAssistant> assistants = const [];

  /// Counts the reads of [assistants]: only the newest one is shown.
  int _assistantReads = 0;

  /// Joins a shift as an assistant: picked from [shiftsToJoin], or with the
  /// [code] scanned from the driver's phone.
  Future<void> join(String shiftId, {String? code}) => _guarded(() async {
    // A leave that waits goes first, so it never takes out this new join.
    await _sendBeforeStart();
    final s = await api.joinShift(shiftId, code: code);
    endedElsewhere = null;
    // The driver who scans their own code stays the driver.
    CrewRole role;
    try {
      role = await api.crewRole(s.id) ?? CrewRole.assistant;
    } on ShiftApiException {
      role = CrewRole.assistant;
    }
    await _enterShift(s, role, resume: role == CrewRole.driver);
  });

  Future<void> _enterShift(Shift s, CrewRole r, {required bool resume}) async {
    _entered++;
    if (shift?.id != s.id) {
      lastCheckOk = null;
      assistants = const [];
    }
    final unsent = await outbox.waitingStart(s.id) != null;
    // A shift started or joined here, not one restored after an app restart.
    // Without signal there is nothing to check yet.
    if (!resume && !unsent) checkPending = true;
    shift = s;
    crewRole = r;
    shiftKept = false;
    signInNeeded = false;
    _shiftUser = api.userId ?? await store.currentShiftUser();
    phase = ShiftPhase.inShift;
    await store.setCurrentShiftId(s.id, userId: api.userId);
    await _keepShift(s, r);
    await deviceId();
    trackingError = null;
    // Left from an earlier shift (the app was closed).
    if (!resume && tracking.recording != null) await tracking.setRecording(null);
    if (tracksShift) {
      await _holdPositionsFor(s);
      if (resume) await tracking.resume(serverUrl: _positionsUrl, deviceId: _deviceId!);
      // A resume does nothing if tracking was never switched on (for example
      // the first start failed); then start it, and say so if that fails.
      if (!tracking.running && !await tracking.start(serverUrl: _positionsUrl, deviceId: _deviceId!)) {
        trackingError = tracking.error ?? '';
      }
    } else if (tracking.running) {
      // Another phone tracks this shift, or nobody (installed tracker).
      await tracking.stop();
    }
    // The engine's word was about the shift before.
    _engineSaidAt = null;
    _checkedAt = null;
    _unsentShown = unsent ? s.id : null;
    _startPolling();
    if (_held != null) unawaited(_releasePositions());
    unawaited(_keepEndChecklists(s));
    if (!unsent) unawaited(readAssistants());
    notifyListeners();
  }

  /// Tries tracking again (after the permissions were fixed).
  Future<void> retryTracking() => _guarded(() async {
    if (!tracksShift) return;
    trackingError = null;
    if (!await tracking.start(serverUrl: _positionsUrl, deviceId: await deviceId())) {
      trackingError = tracking.error ?? '';
    }
  });

  // --- During the shift -----------------------------------------------------

  void _startPolling() {
    _poll?.cancel();
    _poll = null;
    // A shift entered in the background (an offline start that came back,
    // a start still running when the driver switched away): the poll starts
    // with [resume].
    if (_inBackground) return;
    _poll = Timer.periodic(pollInterval, (_) => pollTick());
    final s = shift;
    // The engine does not know a shift whose start waits.
    if (s != null && !startWaiting) stream?.follow(s.id, (e) => _onStream(s.id, e));
  }

  /// What the engine's stream says about the shift [id].
  void _onStream(String id, ShiftStreamEvent e) {
    if (shift?.id != id || _inBackground) return;
    switch (e) {
      case ShiftStreamEvent.changed:
        // A read or an action is on its way: read again after it, so that
        // the second of two quick changes is not missed.
        _changedMeanwhile = _busy || _checking;
        checkShift();
        unawaited(messages?.refresh());
      case ShiftStreamEvent.gone:
        // Ended, or no longer this person's: read it. Still open (a moment
        // the engine had not caught up): follow it again.
        unawaited(_readAfterGone(id));
      case ShiftStreamEvent.connected:
        _tellServiceAppWatches();
      case ShiftStreamEvent.down:
        break;
    }
  }

  bool _changedMeanwhile = false;

  void _readMissedChange() {
    // In the background: with [resume].
    if (!_changedMeanwhile || _busy || _checking || _inBackground || _disposed) return;
    _changedMeanwhile = false;
    if (shift != null) unawaited(checkShift());
  }

  Future<void> _readAfterGone(String id) async {
    // A check already running answers for this one; wait for it.
    while (_checking) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await checkShift();
    if (shift?.id == id && !_inBackground && _poll != null) stream?.follow(id, (e) => _onStream(id, e));
  }

  /// One tick of the poll: reads the shift unless the engine vouched for it
  /// and it was read within [checkEvery].
  @visibleForTesting
  void pollTick() {
    final now = _clock();
    final streamLive = stream?.live ?? false;
    final engineSays = (_engineSaidAt != null && now.difference(_engineSaidAt!) < engineWordFor) || streamLive;
    final recent = _checkedAt != null && now.difference(_checkedAt!) < checkEvery;
    if (engineSays && recent) {
      // The stream would say if the shift changed: the background service
      // may rest its own checks too.
      if (streamLive) _tellServiceAppWatches();
      return;
    }
    checkShift();
    // Without the stream nobody says that a notice came.
    if (!streamLive) unawaited(messages?.refresh());
  }

  /// The engine's check names the bus's open shift ([openShiftId], null:
  /// none). The same as this one: no need to read it for a while. Another
  /// one or none: read it now (at most once a [pollInterval]).
  void engineSawShift(String? openShiftId) {
    final s = shift;
    if (s == null) return;
    if (openShiftId == s.id) {
      _engineSaidAt = _clock();
      _tellServiceAppWatches();
      return;
    }
    engineCannotVouch();
  }

  /// The engine refused its check (the bus is no longer this shift's, for
  /// example): its earlier word no longer counts; read now (at most once a
  /// [pollInterval]).
  void engineCannotVouch() {
    if (shift == null) return;
    _engineSaidAt = null;
    if (_checkedAt == null || _clock().difference(_checkedAt!) >= pollInterval) checkShift();
  }

  /// The app is in the background: no shift poll starts or runs there.
  bool _inBackground = false;

  /// The app has just learned that this phone's shift is still open (a
  /// read, or the engine's word): the background service may skip its own
  /// check for a while (vehicle-app#135). Only after a real answer, so that
  /// an app stuck in front (signed out, failing) never holds it off.
  void _tellServiceAppWatches() {
    if (phase == ShiftPhase.inShift && tracksShift && !_inBackground && !signInNeeded) tracking.appWatchesShift();
  }

  /// The app went to the background: no shift reads there.
  void pause() {
    _inBackground = true;
    if (shift != null) stopPolling();
  }

  /// The app came back: the shift again, unless it was read just now.
  void resume() {
    _inBackground = false;
    messages?.resumed();
    if (_sender.waiting) unawaited(sendWaiting());
    unawaited(photos.flush());
    if (shift == null) unawaited(_watchIdle().then((_) => _checkInAgain()));
    if (shift == null || phase != ShiftPhase.inShift) return;
    if (_changedMeanwhile || _checkedAt == null || _clock().difference(_checkedAt!) >= checkOnResumeAfter) {
      _changedMeanwhile = _busy || _checking;
      checkShift();
    }
    if (_poll == null) _startPolling();
  }

  /// The app came back to the start page: the plan may be another one by
  /// now, or another day's.
  Future<void> _checkInAgain() async {
    if (_disposed || phase != ShiftPhase.checkIn || busy || startInProgress) return;
    if (_checkInAt == null || _clock().difference(_checkInAt!) >= checkOnResumeAfter) await _readAgain();
  }

  /// Reads the start page again unasked. After a load that failed (or shows
  /// the kept check-in, vehicle-app#220) everything is read, as a shift may
  /// be open and the role another one; never in the middle of a start.
  Future<void> _readAgain() async {
    if (!checkInKept && loadError == null && role != null) return refreshCheckIn();
    if (startInProgress) return;
    _checkInAt = _clock();
    await _load();
  }

  /// Whether the shift poll runs (not in the background).
  bool get polling => _poll != null;

  void stopPolling() {
    _poll?.cancel();
    _poll = null;
    stream?.stop();
  }

  /// Whether the shift is still open; called periodically and when the app
  /// comes back. Ends it here when the server ended it.
  bool _checking = false;

  Future<void> checkShift() async {
    final s = shift;
    if (s == null || _busy || _checking) return;
    _checking = true;
    _checkedAt = _clock();
    try {
      // Started without signal: sent first, there is nothing to read before.
      if (!await _startSent(s.id)) {
        if (api.userId == null) await _sessionLost(s);
        return;
      }
      final answer = await api.shiftAndRole(s.id);
      final now = answer?.$1;
      final r = answer?.$2;
      // The shift may have changed meanwhile (ended and a new one started,
      // or another person signed in).
      if (shift?.id != s.id || _busy || await store.currentShiftId() != s.id) return;
      if (now == null || !now.open || r == null) {
        await _ended(now ?? s, byMe: false);
      } else {
        shift = now;
        await _keepShift(now, crewRole ?? r);
        shiftKept = false;
        signInNeeded = false;
        // Started from the kept copy: the person's details too, now that
        // the server answers (again at the next read if that fails).
        if (staff == null) await _loadStaff();
        unawaited(_keepEndChecklists(now));
        unawaited(readAssistants());
        _tellServiceAppWatches();
        if (tracksShift && !tracking.running && trackingError == null) {
          if (!await tracking.start(serverUrl: _positionsUrl, deviceId: await deviceId())) {
            trackingError = tracking.error ?? '';
          }
        } else if (!tracksShift && tracking.running) {
          await tracking.stop();
        }
      }
    } on ShiftApiException catch (e) {
      // Offline: try again on the next tick. Without a session the shift
      // goes on (vehicle-app#186).
      if (e.error == ShiftApiError.signedOut) await _sessionLost(s);
    } finally {
      _checking = false;
    }
    notifyListeners();
    _readMissedChange();
  }

  /// Ends the shift (the driver) or leaves it (an assistant). Run the
  /// shift-end checklists first.
  ///
  /// Without signal (vehicle-app#189) the end waits in the [outbox] with the
  /// time of the tap, after any checklist of this end that waits there, and
  /// the shift ends here at once: tracking stops and the check-in shows
  /// ([endWaiting]). The same without a session (vehicle-app#186): the end
  /// goes out with this person's next sign-in, which shows then.
  Future<void> endShift() => _guarded(() async {
    final s = shift;
    if (s == null) return;
    final driver = crewRole == CrewRole.driver;
    final at = _clock();
    if (driver) await recording?.finishBeforeShiftEnd(api.endTripEarly);
    final uid = _person;
    // Checklist runs that wait go first, so the end never overtakes them. A
    // note does not hold it up.
    // Nor does the end overtake the start.
    var queue =
        uid != null && (api.userId == null || (!await _sender.flush() && !_sender.onlyNotes) || await outbox.waitingStart(s.id) != null);
    if (!queue) {
      try {
        await api.endShift(s.id, endedAt: at);
      } on ShiftApiException catch (e) {
        // No answer: maybe ended, maybe not; sent again, an ended shift
        // answers `already_ended`.
        if (!e.mayWait || uid == null) rethrow;
        queue = true;
      }
    }
    if (queue) {
      // Forgotten first: a kill before the end is kept restores the shift
      // from the server, never as ended-but-tracking.
      await store.setCurrentShiftId(null);
      await _sender.add(OutboxItem(kind: OutboxKind.end, userId: uid!, shiftId: s.id, clientId: newClientId(), at: at, leave: !driver));
      await _ended(s, byMe: true);
      return;
    }
    final ended = await _tryFetch(s.id);
    await _ended(ended ?? s, byMe: true);
    // The driver of a booked vehicle: offer the trip log once.
    if (driver && phase == ShiftPhase.checkIn) _logPending = bookingToLog(s.vehicleId);
  });

  /// Ends the vehicle's trip early (server#237); returns the server's status.
  Future<String> endTripEarly(String tripInstanceId, {String? reason}) =>
      _guarded(() => api.endTripEarly(tripInstanceId, reason: reason));

  /// The latest of today's bookings of [vehicleId] that has started, when it
  /// has no trip log yet; null for kept bookings (no connection).
  VehicleBooking? bookingToLog(String? vehicleId) {
    if (vehicleId == null || bookingsKept) return null;
    final now = _clock();
    final b = bookings.where((b) => b.vehicleId == vehicleId && b.hasStarted(now)).lastOrNull;
    return b == null || b.logged ? null : b;
  }

  /// The trip log to offer now (once, after this phone ended the drive).
  VehicleBooking? takeLogPending() {
    final b = _logPending;
    _logPending = null;
    return b;
  }

  /// Whether a trip log waits to be offered.
  bool get logPending => _logPending != null;

  /// Saves the trip log of [booking] (`log_vehicle_booking`); null clears a
  /// value.
  Future<void> logBooking(VehicleBooking booking, {double? km, double? fuelLitres, String? notes}) async {
    final n = notes?.trim();
    final text = n == null || n.isEmpty ? null : n;
    await api.logBooking(bookingId: booking.id, km: km, fuelLitres: fuelLitres, notes: text);
    final logged = booking.withLog(km: km, fuelLitres: fuelLitres, notes: text, at: _clock());
    bookings = [for (final b in bookings) b.id == booking.id ? logged : b];
    notifyListeners();
  }

  Future<Shift?> _tryFetch(String id) async {
    try {
      return await api.shift(id);
    } on ShiftApiException {
      return null;
    }
  }

  Future<void> _ended(Shift? s, {required bool byMe}) async {
    stopPolling();
    if (tracking.running || tracksShift) await tracking.stop();
    shift = null;
    crewRole = null;
    assistants = const [];
    shiftKept = false;
    signInNeeded = false;
    trackingError = null;
    checkPending = false;
    lastCheckOk = null;
    await store.setCurrentShiftId(null);
    _keptShiftJson = null;
    endedElsewhere = byMe ? null : s;
    // Without a session: now the sign-in (vehicle-app#186).
    if (api.userId == null) {
      await _forgetKept();
      endWaitsForSignIn = byMe;
      if (!byMe) await _noteEndForSignIn();
      staff = null;
      role = null;
      phase = ShiftPhase.signedOut;
      notifyListeners();
      return;
    }
    // A shared phone signs out, but keeps the session while this person's
    // end waits to be sent (vehicle-app#189), or a photo of their checks
    // (server#32): [sendWaiting] signs out then.
    if (setup.phone == PhoneKind.shelf) {
      if ((!_sender.waiting || _sender.onlyNotes) && !await _photosKeepSession()) {
        await signOut();
        return;
      }
      await store.setSessionKeptFor(api.userId);
      // Photos may take as long as a start may: from now, not from the
      // sign-in before the drive.
      await store.setSignedInAt(_clock());
      // Only the session stays: the next person may hold the phone now.
      unawaited(messages?.leaving());
    }
    phase = ShiftPhase.checkIn;
    // Started from the kept shift: the person's role was never read.
    if (role == null && !await _loadStaff() && await _useKeptCheckIn(api.userId!)) _watchKeptCheckIn();
    // Ended without signal: the check-in as last loaded at once, not only
    // after the read below gave up.
    if (_sender.waiting && !checkInKept && await _useKeptCheckIn(api.userId!)) _watchKeptCheckIn();
    if (checkInKept) notifyListeners();
    try {
      await _loadCheckIn();
      _markAgain();
      // Connected again: what waits goes out now.
      if (_sender.waiting && await _sendWaiting()) return;
    } on ShiftApiException catch (e) {
      _onError(e);
    }
    await _watchIdle();
    notifyListeners();
  }

  /// Whether the phone check should open now; true only once per shift start.
  bool takeCheckPending() {
    final pending = checkPending;
    checkPending = false;
    return pending;
  }

  /// The phone check finished (true: all set).
  void checkFinished(bool ok) {
    lastCheckOk = ok;
    notifyListeners();
  }

  void dismissEndedNotice() {
    endedElsewhere = null;
    notifyListeners();
  }

  Future<T> _guarded<T>(Future<T> Function() f) async {
    _busy = true;
    notifyListeners();
    try {
      return await f();
    } finally {
      _busy = false;
      notifyListeners();
      _readMissedChange();
      if (_planNewsWaits) unawaited(_planNews());
    }
  }

  /// [notifyListeners] for the extensions.
  void _changed() => notifyListeners();

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    // However it came to that (a sign-out, a session that ended).
    if (phase == ShiftPhase.signedOut && shift == null) messages?.signedOut();
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    _stopIdleWatch();
    _releaseTimer?.cancel();
    _sender.dispose();
    photos.dispose();
    messages?.dispose();
    recording?.dispose();
    super.dispose();
  }
}

/// The vehicle driven last first, the others by name.
List<Vehicle> sortVehicles(List<Vehicle> vehicles, String? lastId) {
  final list = [...vehicles]..sort((a, b) => a.name.compareTo(b.name));
  final i = list.indexWhere((v) => v.id == lastId);
  if (i > 0) list.insert(0, list.removeAt(i));
  return list;
}
