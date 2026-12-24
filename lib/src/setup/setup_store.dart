import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../config/tracking_config.dart' show TrackingConfig, generateDeviceId;
import 'setup_payload.dart';

/// How the phone runs.
enum AppMode {
  /// Not set up yet: the setup screen.
  none,

  /// Person-based: staff sign in and start shifts (set up by QR code).
  shifts,

  /// A phone that stays in one bus, without sign-in: it sends as the
  /// vehicle's own device ID (from the code in Office, or typed in the
  /// settings by the Buspilot team).
  dedicated,

  /// A bus screen (vehicle-app#154): a tablet or car screen signed in as
  /// its bus with the code from Office; the crew tap their name to start.
  busScreen,
}

/// The setup and the shift state that must survive an app restart, in
/// app-private storage (keys `setup.*` and `shift.*`).
class SetupStore {
  SetupStore([SharedPreferencesAsync? prefs]) : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  static const _kMode = 'setup.mode';
  static const _kSupabaseUrl = 'setup.supabaseUrl';
  static const _kSupabaseKey = 'setup.supabaseKey';
  static const _kTraccarUrl = 'setup.traccarUrl';
  static const _kOperatorId = 'setup.operatorId';
  // Names once kept from the setup code (before vehicle-app#108): removed
  // when read, so no name frozen at setup time is shown.
  static const _kOperatorName = 'setup.operatorName';
  static const _kPhone = 'setup.phone';
  static const _kPhoneSecret = 'setup.phoneSecret';
  static const _kFixedVehicleName = 'setup.fixedVehicleName';
  static const _kFixedOperatorName = 'setup.fixedOperatorName';
  static const _kBusDeviceId = 'setup.busScreenDeviceId';
  static const _kBusVehicleName = 'setup.busScreenVehicleName';
  static const _kDeviceId = 'shift.deviceId';
  static const _kCurrentShift = 'shift.currentId';
  static const _kCurrentShiftUser = 'shift.currentUserId';
  static const _kLastVehicle = 'shift.lastVehicleId';
  static const _kOwnName = 'shift.ownName';
  static const _kOwnNameUser = 'shift.ownNameUserId';
  static const _kBookings = 'shift.bookings';
  static const _kBookingsUser = 'shift.bookingsUserId';
  static const _kKeptShift = 'shift.kept';
  static const _kEndChecklists = 'shift.endChecklists';
  static const _kSessionKeptFor = 'shift.sessionKeptForOutbox';
  static const _kSignedInAt = 'shift.signedInAt';

  /// [KeptTrips]' key: forgotten with the shift.
  static const _kKeptTrip = 'road.keptTrip';
  static const _kCheckIn = 'shift.keptCheckIn';
  static const _kHeldStarts = 'shift.heldStarts';
  static const _kHeldPositions = 'shift.heldPositions';
  static const _kWelcomeSeen = 'intro.welcomeSeen';
  static const _kPrivacyShownAt = 'intro.privacyShownAt';
  static const _kIntroUsers = 'intro.userIds';

  /// The stored mode; null when none was ever stored (a phone from before
  /// shifts, or a new install).
  Future<AppMode?> mode() async {
    final m = await _prefs.getString(_kMode);
    if (m == null) return null;
    return AppMode.values.firstWhere((v) => v.name == m, orElse: () => AppMode.none);
  }

  Future<void> setMode(AppMode mode) => _prefs.setString(_kMode, mode.name);

  /// The stored setup, or null before the phone was set up for shifts.
  Future<SetupPayload?> load() async {
    final url = await _prefs.getString(_kSupabaseUrl);
    final key = await _prefs.getString(_kSupabaseKey);
    final traccar = await _prefs.getString(_kTraccarUrl);
    final op = await _prefs.getString(_kOperatorId);
    if (url == null || key == null || traccar == null || op == null) return null;
    await _prefs.remove(_kOperatorName);
    return SetupPayload(
      supabaseUrl: url,
      supabaseKey: key,
      traccarUrl: traccar,
      operatorId: op,
      phone: await _prefs.getString(_kPhone) == PhoneKind.shelf.name ? PhoneKind.shelf : PhoneKind.personal,
    );
  }

  /// Saves the setup. [phoneSecret]: the shared phone's own secret when it
  /// was just registered (vehicle-app#203). Any earlier one is forgotten: it
  /// belongs to one registration, so a personal phone, or one set up again
  /// without registering, never keeps it.
  Future<void> save(SetupPayload p, {String? phoneSecret}) async {
    await forgetPhoneSecret();
    await _prefs.setString(_kSupabaseUrl, p.supabaseUrl);
    await _prefs.setString(_kSupabaseKey, p.supabaseKey);
    await _prefs.setString(_kTraccarUrl, p.traccarUrl);
    await _prefs.setString(_kOperatorId, p.operatorId);
    // Not the operator's name: it is read from the server after sign-in
    // (vehicle-app#108).
    await _prefs.remove(_kOperatorName);
    await _prefs.setString(_kPhone, p.phone.name);
    if (phoneSecret != null && p.phone == PhoneKind.shelf) await _prefs.setString(_kPhoneSecret, phoneSecret);
    await setMode(AppMode.shifts);
  }

  /// The secret of a phone registered as shared (vehicle-app#203), or null:
  /// a personal phone, or a shared one that no code from Office registered
  /// yet (it keeps the sign-in by email). Never shown or logged.
  Future<String?> phoneSecret() => _prefs.getString(_kPhoneSecret);

  /// Forgets it, on this phone only: Office still lists the phone until
  /// someone removes it there.
  Future<void> forgetPhoneSecret() => _prefs.remove(_kPhoneSecret);

  /// Forgets the setup and the shift state (the phone ID stays: the server
  /// has bound it to the operator, and a new one would only add a binding).
  /// Not the shift ends still waiting to be sent (`shift.outbox`,
  /// vehicle-app#189): they are each person's and go out with their session.
  Future<void> clear() async {
    for (final k in [_kMode, _kSupabaseUrl, _kSupabaseKey, _kTraccarUrl, _kOperatorId, _kOperatorName, _kPhone, _kPhoneSecret, _kFixedVehicleName, _kFixedOperatorName, _kBusDeviceId, _kBusVehicleName, _kCurrentShift, _kCurrentShiftUser, _kLastVehicle, _kOwnName, _kOwnNameUser, _kBookings, _kBookingsUser, _kKeptShift, _kEndChecklists, _kSessionKeptFor, _kSignedInAt, _kKeptTrip, _kCheckIn, _kHeldStarts, _kHeldPositions]) {
      await _prefs.remove(k);
    }
  }

  /// A phone that stays in one bus, set up with the code from Office: the
  /// bus name for display ("This phone is the phone of 2号車"; a new code
  /// brings a new name). The address and the ID are in the tracking
  /// settings. Not the operator's name: this phone cannot read the current
  /// one (vehicle-app#108).
  Future<void> saveFixedPhone({String? vehicleName}) async {
    if (vehicleName == null) {
      await _prefs.remove(_kFixedVehicleName);
    } else {
      await _prefs.setString(_kFixedVehicleName, vehicleName);
    }
    await _prefs.remove(_kFixedOperatorName);
    await setMode(AppMode.dedicated);
  }

  /// A bus screen: the setup of its service (a shelf phone, so the name
  /// is cleared after every shift), the screen's own tracking ID and its
  /// bus's name. The session is in Supabase's own storage.
  Future<void> saveBusScreen(SetupPayload p, {required String deviceId, required String vehicleName}) async {
    await save(p.copyWith(phone: PhoneKind.shelf));
    await _prefs.setString(_kBusDeviceId, deviceId);
    await _prefs.setString(_kBusVehicleName, vehicleName);
    await setMode(AppMode.busScreen);
  }

  /// The bus screen's tracking ID and bus name, or null when not one.
  Future<({String deviceId, String vehicleName})?> busScreen() async {
    final id = await _prefs.getString(_kBusDeviceId);
    if (id == null) return null;
    return (deviceId: id, vehicleName: await _prefs.getString(_kBusVehicleName) ?? '');
  }

  Future<void> clearBusScreen() async {
    await _prefs.remove(_kBusDeviceId);
    await _prefs.remove(_kBusVehicleName);
  }

  /// Forgets the names of the code (set up by hand, or set up again).
  Future<void> clearFixedPhone() async {
    await _prefs.remove(_kFixedVehicleName);
    await _prefs.remove(_kFixedOperatorName);
  }

  /// The bus name from the code, or null (set up by hand, or before codes).
  Future<String?> fixedVehicleName() async {
    // Kept by versions before vehicle-app#108.
    await _prefs.remove(_kFixedOperatorName);
    return _prefs.getString(_kFixedVehicleName);
  }

  /// This phone's tracking ID for shifts (the `id` sent with positions). Made on
  /// first use and kept; the server binds it to the operator at the first
  /// `start_shift`.
  Future<String> deviceId() async {
    var id = await _prefs.getString(_kDeviceId);
    if (id == null || !isShiftDeviceId(id)) {
      id = generateShiftDeviceId();
      await _prefs.setString(_kDeviceId, id);
    }
    return id;
  }

  /// The signed-in person's own name from their last load, kept for a load
  /// that fails (vehicle-app#111). Only the name of the one person it was
  /// loaded for, and only given back to that person ([userId]): a shared
  /// phone never shows it to the next one.
  Future<String?> ownName(String userId) async {
    if (await _prefs.getString(_kOwnNameUser) != userId) return null;
    return _prefs.getString(_kOwnName);
  }

  /// Keeps [name] as [userId]'s own name, in place of any kept name; null
  /// forgets it.
  Future<void> setOwnName(String userId, String? name) async {
    // The user ID is removed first and written last: a write cut short
    // never leaves one person's name under another person's ID.
    await forgetOwnName();
    if (name == null) return;
    await _prefs.setString(_kOwnName, name);
    await _prefs.setString(_kOwnNameUser, userId);
  }

  /// Forgets the kept own name (sign-out, lost session, not staff, set up
  /// again).
  Future<void> forgetOwnName() async {
    await _prefs.remove(_kOwnNameUser);
    await _prefs.remove(_kOwnName);
  }

  /// The signed-in person's bookings for the day of their last load (JSON),
  /// kept for a load that fails (vehicle-app#114). Like [ownName]: only
  /// given back to the person they were loaded for.
  Future<String?> keptBookings(String userId) async {
    if (await _prefs.getString(_kBookingsUser) != userId) return null;
    return _prefs.getString(_kBookings);
  }

  /// Keeps [json] as [userId]'s bookings, in place of any kept ones; null
  /// forgets them.
  Future<void> setKeptBookings(String userId, String? json) async {
    // As setOwnName: the user ID goes first and comes back last.
    await forgetKeptBookings();
    if (json == null) return;
    await _prefs.setString(_kBookings, json);
    await _prefs.setString(_kBookingsUser, userId);
  }

  /// Forgets the kept bookings (with the kept own name).
  Future<void> forgetKeptBookings() async {
    await _prefs.remove(_kBookingsUser);
    await _prefs.remove(_kBookings);
  }

  /// The open shift as last read (JSON with its crew role), kept for a
  /// start without connection (vehicle-app#187). Like [ownName]: only given
  /// back to the person it was read for.
  Future<String?> keptShift(String userId) async {
    final json = await _prefs.getString(_kKeptShift);
    if (json == null) return null;
    try {
      final kept = jsonDecode(json);
      return kept is Map && kept['user'] == userId ? json : null;
    } on FormatException {
      return null;
    }
  }

  /// Keeps [json] (which names its user) as the open shift; null forgets it.
  Future<void> setKeptShift(String? json) => json == null ? _prefs.remove(_kKeptShift) : _prefs.setString(_kKeptShift, json);

  /// The shift-end checklists of the shift's vehicle as last read (JSON
  /// naming its user, shift and vehicle), kept for an end without signal
  /// (vehicle-app#189). Like [keptShift]: only given back to its person.
  Future<String?> keptEndChecklists(String userId) async {
    final json = await _prefs.getString(_kEndChecklists);
    if (json == null) return null;
    try {
      final kept = jsonDecode(json);
      return kept is Map && kept['user'] == userId ? json : null;
    } on FormatException {
      return null;
    }
  }

  /// Keeps [json] (which names its user) as the shift-end checklists; null
  /// forgets them. Forgotten with the shift.
  Future<void> setKeptEndChecklists(String? json) =>
      json == null ? _prefs.remove(_kEndChecklists) : _prefs.setString(_kEndChecklists, json);

  /// The vehicles, plans and checklists of the last check-in that loaded
  /// (JSON naming its user), for a start without signal (vehicle-app#220).
  /// Like [keptShift]: only given back to its person.
  Future<String?> keptCheckIn(String userId) async {
    final json = await _prefs.getString(_kCheckIn);
    if (json == null) return null;
    try {
      final kept = jsonDecode(json);
      return kept is Map && kept['user'] == userId ? json : null;
    } on FormatException {
      return null;
    }
  }

  /// Keeps [json] (which names its user) as the check-in; null forgets it.
  Future<void> setKeptCheckIn(String? json) => json == null ? _prefs.remove(_kCheckIn) : _prefs.setString(_kCheckIn, json);

  /// Failed checks that hold a start, by person ([HeldStarts]). Stays over a
  /// sign-out: signing in again does not lift the hold.
  Future<String?> heldStarts() => _prefs.getString(_kHeldStarts);

  Future<void> setHeldStarts(String? json) => json == null ? _prefs.remove(_kHeldStarts) : _prefs.setString(_kHeldStarts, json);

  /// The shift whose positions stay on the phone until the server knows it
  /// (JSON, vehicle-app#220); null when they go out as usual.
  Future<String?> heldPositions() => _prefs.getString(_kHeldPositions);

  Future<void> setHeldPositions(String? json) =>
      json == null ? _prefs.remove(_kHeldPositions) : _prefs.setString(_kHeldPositions, json);

  /// On a shared phone: the person whose session stays only until their
  /// shift end, made without signal, is sent (vehicle-app#189); then the
  /// phone signs out. Null when none.
  Future<String?> sessionKeptFor() => _prefs.getString(_kSessionKeptFor);

  Future<void> setSessionKeptFor(String? userId) =>
      userId == null ? _prefs.remove(_kSessionKeptFor) : _prefs.setString(_kSessionKeptFor, userId);

  /// When the person signed in: a shared phone signs out when no shift
  /// starts for a while after it (vehicle-app#204). Null when signed out.
  Future<DateTime?> signedInAt() async {
    final ms = await _prefs.getInt(_kSignedInAt);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setSignedInAt(DateTime? at) => at == null ? _prefs.remove(_kSignedInAt) : _prefs.setInt(_kSignedInAt, at.millisecondsSinceEpoch);

  /// Forgets the trip kept by [KeptTrips] (sign-out).
  Future<void> forgetKeptTrip() => _prefs.remove(_kKeptTrip);

  Future<String?> currentShiftId() => _prefs.getString(_kCurrentShift);

  /// Who the current shift belongs to (a shared phone changes hands).
  Future<String?> currentShiftUser() => _prefs.getString(_kCurrentShiftUser);

  Future<void> setCurrentShiftId(String? id, {String? userId}) async {
    if (id == null) {
      await _prefs.remove(_kCurrentShift);
      await _prefs.remove(_kCurrentShiftUser);
      await _prefs.remove(_kKeptShift);
      await _prefs.remove(_kEndChecklists);
      await _prefs.remove(_kKeptTrip);
    } else {
      await _prefs.setString(_kCurrentShift, id);
      if (userId != null) await _prefs.setString(_kCurrentShiftUser, userId);
    }
  }

  Future<String?> lastVehicleId() => _prefs.getString(_kLastVehicle);

  Future<void> setLastVehicleId(String id) => _prefs.setString(_kLastVehicle, id);

  /// Whether this phone showed the welcome and privacy pages (the guided
  /// first start, before the phone is connected). Kept when set up again.
  Future<bool> welcomeSeen() async => await _prefs.getBool(_kWelcomeSeen) ?? false;

  Future<void> setWelcomeSeen() => _prefs.setBool(_kWelcomeSeen, true);

  /// Whether the person with [userId] saw the intro after their first
  /// sign-in on this phone (a shared phone shows it to each new person).
  /// Only account IDs are kept, no names or addresses.
  Future<bool> introSeen(String userId) async => (await _prefs.getStringList(_kIntroUsers) ?? const []).contains(userId);

  /// Starts the list of people who saw the intro, unless it exists. A phone
  /// that was already in use before the intro existed passes the person
  /// signed in now: they know the app and do not get the intro after the
  /// update; everyone new on the phone does.
  Future<void> startIntroList({String? signedIn}) async {
    if (await _prefs.getStringList(_kIntroUsers) != null) return;
    await _prefs.setStringList(_kIntroUsers, [?signedIn]);
  }

  /// Notes that the privacy page was just shown before setup, for
  /// [takePrivacyJustShown].
  Future<void> setPrivacyShownAt(DateTime at) => _prefs.setInt(_kPrivacyShownAt, at.millisecondsSinceEpoch);

  /// Whether the privacy page was shown before setup less than [within]
  /// before [now]. Answers once: the note is removed, so only the first
  /// sign-in after setup can skip the page (vehicle-app#42), even if that
  /// person does not finish the intro.
  Future<bool> takePrivacyJustShown(DateTime now, {Duration within = const Duration(minutes: 30)}) async {
    final ms = await _prefs.getInt(_kPrivacyShownAt);
    if (ms == null) return false;
    await _prefs.remove(_kPrivacyShownAt);
    final age = now.difference(DateTime.fromMillisecondsSinceEpoch(ms));
    return !age.isNegative && age < within;
  }

  Future<void> setIntroSeen(String userId) async {
    final ids = await _prefs.getStringList(_kIntroUsers) ?? const [];
    if (ids.contains(userId)) return;
    // A shelf phone sees many people over the years; the newest are enough.
    final next = [...ids, userId];
    await _prefs.setStringList(_kIntroUsers, next.length > 200 ? next.sublist(next.length - 200) : next);
  }
}

/// The settings for "use without sign-in", or null to keep [config].
///
/// After shifts the settings hold this phone's shift ID and the setup's
/// address; a phone fixed in one vehicle needs the vehicle's own, entered by
/// the office. Dedicated IDs have the same format as shift IDs, so this
/// compares with this phone's own [shiftDeviceId]: a dedicated phone that is
/// set up again keeps its ID (it is entered in Office for the vehicle).
TrackingConfig? dedicatedConfig(TrackingConfig config, String shiftDeviceId) =>
    config.deviceId == shiftDeviceId
        ? config.copyWith(serverUrl: '', deviceId: generateDeviceId())
        : null;

final _shiftDeviceId = RegExp(r'^bpv-[0-9a-f]{32}$');

bool isShiftDeviceId(String id) => _shiftDeviceId.hasMatch(id);

/// A phone tracking ID: "bpv-" and 128 random bits in hex (36 characters).
/// The server wants 16 to 64 characters so that nobody can guess another
/// phone's ID. Dedicated phones get the same format ([generateDeviceId]).
String generateShiftDeviceId([Random? random]) => generateDeviceId(random);
