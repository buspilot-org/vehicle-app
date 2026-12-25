import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/config_store.dart';
import '../setup/setup_store.dart';
import '../shift/shift_outbox.dart';

/// What the background service learned about this phone's shift.
enum ShiftWatchResult {
  /// Not a shift phone, or no shift tracking here: nothing to watch.
  notWatching,

  /// The shift is still open: keep sending.
  open,

  /// The server says the shift has ended: stop sending.
  ended,

  /// Offline or no clear answer: keep the current state.
  unknown,
}

/// Lets the background service find out whether this phone's shift is still
/// open (server#33), without a user session: after a driver swipes the app
/// away, the Traccar SDK keeps sending on its own, also after the server has
/// ended the shift (automatically, by takeover or in Office). The UI checks
/// while it is in front (vehicle-app#132) and says so; this covers the time
/// it is not, every 5 min (vehicle-app#135).
///
/// Calls `public.tracking_shift_open(p_device_id)` with the publishable key
/// only (a second isolate refreshing the user's session would race the UI's
/// refresh-token rotation). It returns a boolean and reveals nothing else.
///
/// Phones that stay in one bus (dedicated mode) have no shift and are never
/// stopped here.
class ShiftWatch {
  ShiftWatch({SetupStore? setup, ConfigStore? config, ShiftOutbox? outbox, http.Client? client, DateTime Function()? clock, this.interval = const Duration(minutes: 5)})
    : _setup = setup ?? SetupStore(),
      _config = config ?? ConfigStore(),
      _outbox = outbox ?? ShiftOutbox(),
      _client = client ?? http.Client(),
      _clock = clock ?? DateTime.now;

  final SetupStore _setup;
  final ConfigStore _config;
  final ShiftOutbox _outbox;
  final http.Client _client;
  final DateTime Function() _clock;

  /// How often the server is asked (the service ticks every 15 s).
  final Duration interval;

  DateTime? _lastAsked;
  bool _asking = false;

  /// How long a shift whose start waits to be sent goes on without the app.
  static const unsentFor = Duration(hours: 20);

  /// How long the app's word counts ([appWatches]).
  static const appWordFor = Duration(minutes: 3);
  DateTime? _appSaidAt;

  /// The app is in front and has just learned that the shift is still open
  /// (vehicle-app#135): no need to ask for [appWordFor]. Without the word
  /// (the app went to the background, was closed or cannot check), the
  /// checks go on as before.
  void appWatches() => _appSaidAt = _clock();

  bool get _appWatching {
    final said = _appSaidAt;
    if (said == null) return false;
    final since = _clock().difference(said);
    // A clock set back counts as no word.
    return !since.isNegative && since < appWordFor;
  }

  /// Whether a check is due now.
  bool get due => !_appWatching && (_lastAsked == null || !_clock().isBefore(_lastAsked!.add(interval)));

  /// Asks the server if due (and not already asking); null when not due.
  Future<ShiftWatchResult?> tick() async {
    if (!due || _asking) return null;
    _asking = true;
    _lastAsked = _clock();
    try {
      return await check();
    } finally {
      _asking = false;
    }
  }

  /// One check, regardless of [interval].
  Future<ShiftWatchResult> check() async {
    if (await _setup.mode() != AppMode.shifts) return ShiftWatchResult.notWatching;
    final setup = await _setup.load();
    final shiftId = await _setup.currentShiftId();
    if (setup == null || shiftId == null) return ShiftWatchResult.notWatching;
    // Started without signal and not sent yet (vehicle-app#220): the server
    // does not know it, so its "no" would say nothing. Not without end: a
    // drive that nobody ended is over after [unsentFor].
    final start = await _outbox.waitingStart(shiftId);
    if (start != null) return _clock().difference(start.at) < unsentFor ? ShiftWatchResult.unknown : ShiftWatchResult.ended;
    final deviceId = await _setup.deviceId();
    // The SDK must be sending as this phone's shift ID (not some other ID
    // typed into the settings).
    final config = await _config.load();
    if (config.deviceId != deviceId) return ShiftWatchResult.notWatching;
    final base = setup.supabaseUrl.replaceAll(RegExp(r'/+$'), '');
    try {
      final res = await _client
          .post(
            Uri.parse('$base/rest/v1/rpc/tracking_shift_open'),
            headers: {'apikey': setup.supabaseKey, 'Content-Type': 'application/json'},
            body: jsonEncode({'p_device_id': deviceId}),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return ShiftWatchResult.unknown;
      final body = jsonDecode(res.body);
      if (body == true) return ShiftWatchResult.open;
      if (body == false) {
        // A new shift started here meanwhile: the answer was about the old one.
        if (await _setup.currentShiftId() != shiftId) return ShiftWatchResult.unknown;
        return ShiftWatchResult.ended;
      }
      return ShiftWatchResult.unknown;
    } on Exception {
      return ShiftWatchResult.unknown;
    }
  }

  void close() => _client.close();
}
