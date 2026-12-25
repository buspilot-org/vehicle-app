import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Data of the shift RPCs and tables (server `20261130100000_shifts.sql`).

DateTime? _time(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

/// A text in several languages (`{"ja": "…", "en": "…"}`): the [lang] text,
/// else Japanese, else English, else any.
String i18nText(Object? value, String lang) {
  if (value is String) return value;
  if (value is! Map) return '';
  for (final k in [lang, 'ja', 'en']) {
    final t = value[k];
    if (t is String && t.trim().isNotEmpty) return t;
  }
  for (final t in value.values) {
    if (t is String && t.trim().isNotEmpty) return t;
  }
  return '';
}

enum StaffRole { owner, editor, driver }

/// One of the signed-in person's operators (their staff roles), for
/// choosing the operator after sign-in on a phone without a setup code
/// (vehicle-app#82).
class StaffOperator {
  const StaffOperator({required this.id, required this.names, required this.role});

  final String id;

  /// The operator's name by language tag (`{"ja": …, "en": …}`).
  final Map<String, String> names;
  final StaffRole role;

  /// The name in [languageCode], else Japanese, else English, else any.
  String name(String languageCode) =>
      names[languageCode] ?? names['ja'] ?? names['en'] ?? (names.isEmpty ? '' : names.values.first);

  /// A row of `staff_role` with its operator (`role, operator(id, name)`);
  /// null for a row without a known role or operator.
  static StaffOperator? fromRow(Map<String, dynamic> row) {
    final role = switch (row['role']) {
      'owner' => StaffRole.owner,
      'editor' => StaffRole.editor,
      'driver' => StaffRole.driver,
      _ => null,
    };
    final op = row['operator'];
    if (role == null || op is! Map || op['id'] is! String) return null;
    final raw = op['name'];
    final names = <String, String>{
      if (raw is Map)
        for (final e in raw.entries)
          if (e.key is String && e.value is String && (e.value as String).trim().isNotEmpty) e.key as String: (e.value as String).trim(),
    };
    return StaffOperator(id: op['id'] as String, names: names, role: role);
  }
}

/// The signed-in person at the operator this phone is set up for
/// (vehicle-app#108), read from the server on every load.
class StaffSelf {
  const StaffSelf({required this.operator, this.ownName, this.givenName, this.ownNameRead = true});

  /// The operator with its current names, and the person's role there.
  final StaffOperator operator;

  /// The person's own name (`staff_profile`), or null.
  final String? ownName;

  /// False when the own name could not be read (its own short wait ran
  /// out): [ownName] is then null without meaning "no name".
  final bool ownNameRead;

  /// The name the office suggested when inviting the person (`staff_role`,
  /// server#202), or null. Only a prefill for their own name; never shown as
  /// their name.
  final String? givenName;

  /// The same, with [name] as the person's own name (just saved).
  StaffSelf withOwnName(String? name) => StaffSelf(operator: operator, ownName: name, givenName: givenName);
}

/// A trimmed name, or null for anything else or an empty one.
String? cleanName(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

class Vehicle {
  const Vehicle({required this.id, required this.name, this.signInRequired = true});

  factory Vehicle.fromJson(Map<String, dynamic> j) => Vehicle(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    signInRequired: j['sign_in_required'] as bool? ?? true,
  );

  final String id;
  final String name;

  /// False for a vehicle with an installed tracker or a dedicated phone: the
  /// person checks in without sending positions from this phone.
  final bool signInRequired;

  /// The vehicle as kept on the phone for a start without signal
  /// (vehicle-app#220); read back with [Vehicle.fromJson].
  Map<String, dynamic> toKept() => {'id': id, 'name': name, 'sign_in_required': signInRequired};
}

/// Today's plan for the person ("Bus 2, 7:40–12:00").
class PlannedShift {
  const PlannedShift({required this.id, required this.startsAt, required this.endsAt, this.vehicle, this.note});

  factory PlannedShift.fromJson(Map<String, dynamic> j) {
    final v = j['vehicle'];
    return PlannedShift(
      id: j['id'] as String,
      startsAt: _time(j['starts_at'])!,
      endsAt: _time(j['ends_at'])!,
      vehicle: v is Map<String, dynamic> && v['id'] != null ? Vehicle.fromJson(v) : null,
      note: j['note'] as String?,
    );
  }

  final String id;
  final DateTime startsAt;
  final DateTime endsAt;

  /// Null when the dispatcher left the vehicle open, or the vehicle is
  /// inactive.
  final Vehicle? vehicle;
  final String? note;

  /// The plan as kept on the phone (vehicle-app#220); read back with
  /// [PlannedShift.fromJson].
  Map<String, dynamic> toKept() => {
    'id': id,
    'starts_at': startsAt.toUtc().toIso8601String(),
    'ends_at': endsAt.toUtc().toIso8601String(),
    'vehicle': vehicle?.toKept(),
    'note': note,
  };
}

/// One of the person's vehicle bookings for today (server#156,
/// vehicle-app#114): "Bus 2, 7:30–18:00, away game Kobe". Only bookings
/// where the person is the driver; no blocks, nothing cancelled.
class VehicleBooking {
  const VehicleBooking({
    required this.id,
    required this.startsAt,
    required this.endsAt,
    required this.purpose,
    required this.vehicleId,
    required this.vehicleName,
    this.logKm,
    this.logFuelLitres,
    this.logNotes,
    this.loggedAt,
  });

  /// A `vehicle_booking` row with `vehicle(id,name)`, or one kept on the
  /// phone ([toKept]).
  static VehicleBooking? fromJson(Map<String, dynamic> j) {
    final v = j['vehicle'];
    final id = j['id'];
    final startsAt = _time(j['starts_at']);
    final endsAt = _time(j['ends_at']);
    final vehicleId = j['vehicle_id'] ?? (v is Map ? v['id'] : null);
    if (id is! String || startsAt == null || endsAt == null || vehicleId is! String) return null;
    return VehicleBooking(
      id: id,
      startsAt: startsAt,
      endsAt: endsAt,
      purpose: (j['purpose'] as String? ?? '').trim(),
      vehicleId: vehicleId,
      vehicleName: (v is Map ? v['name'] as String? : j['vehicle_name'] as String?) ?? '',
      logKm: _number(j['log_km']),
      logFuelLitres: _number(j['log_fuel_litres']),
      logNotes: j['log_notes'] as String?,
      loggedAt: _time(j['logged_at']),
    );
  }

  /// What the phone keeps for a load without a connection: the booking
  /// itself, not its trip log.
  Map<String, dynamic> toKept() => {
    'id': id,
    'starts_at': startsAt.toUtc().toIso8601String(),
    'ends_at': endsAt.toUtc().toIso8601String(),
    'purpose': purpose,
    'vehicle_id': vehicleId,
    'vehicle_name': vehicleName,
  };

  final String id;
  final DateTime startsAt;
  final DateTime endsAt;
  final String purpose;
  final String vehicleId;

  /// Empty when the vehicle cannot be read.
  final String vehicleName;

  /// The trip log (`log_vehicle_booking`); all null before one is saved.
  final double? logKm;
  final double? logFuelLitres;
  final String? logNotes;
  final DateTime? loggedAt;

  bool get logged => loggedAt != null || logKm != null || logFuelLitres != null || (logNotes?.trim().isNotEmpty ?? false);

  /// The trip log can be written once the booking has started (the server
  /// refuses it before).
  bool hasStarted(DateTime now) => !startsAt.isAfter(now);

  /// Whether the booking takes up part of [now]'s local day.
  bool isOn(DateTime now) {
    final dayStart = DateTime(now.year, now.month, now.day);
    final dayEnd = DateTime(now.year, now.month, now.day + 1);
    return startsAt.isBefore(dayEnd) && endsAt.isAfter(dayStart);
  }

  VehicleBooking withLog({double? km, double? fuelLitres, String? notes, required DateTime at}) => VehicleBooking(
    id: id,
    startsAt: startsAt,
    endsAt: endsAt,
    purpose: purpose,
    vehicleId: vehicleId,
    vehicleName: vehicleName,
    logKm: km,
    logFuelLitres: fuelLitres,
    logNotes: notes,
    loggedAt: km == null && fuelLitres == null && notes == null ? null : at,
  );
}

double? _number(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);

enum EndedHow { byHand, automatic, takeover }

EndedHow? _endedHow(Object? v) => switch (v) {
  'by_hand' => EndedHow.byHand,
  'automatic' => EndedHow.automatic,
  'takeover' => EndedHow.takeover,
  _ => null,
};

enum CrewRole { driver, assistant }

class Shift {
  const Shift({
    required this.id,
    required this.vehicleName,
    required this.startedAt,
    this.vehicleId,
    this.trackingDeviceId,
    this.endedAt,
    this.endedHow,
    this.endedBy,
  });

  factory Shift.fromJson(Map<String, dynamic> j) => Shift(
    id: j['id'] as String,
    vehicleId: j['vehicle_id'] as String?,
    vehicleName: j['vehicle_name'] as String? ?? '',
    trackingDeviceId: j['tracking_device_id'] as String?,
    startedAt: _time(j['started_at']) ?? DateTime.now(),
    endedAt: _time(j['ended_at']),
    endedHow: _endedHow(j['ended_how']),
    endedBy: j['ended_by'] as String?,
  );

  final String id;
  final String? vehicleId;
  final String vehicleName;

  /// The phone that sends positions during this shift; null when nobody
  /// tracks (no-sign-in vehicle).
  final String? trackingDeviceId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final EndedHow? endedHow;
  final String? endedBy;

  bool get open => endedAt == null;

  /// The open shift as kept on the phone (vehicle-app#187); read back with
  /// [Shift.fromJson].
  Map<String, dynamic> toKept() => {
    'id': id,
    'vehicle_id': vehicleId,
    'vehicle_name': vehicleName,
    'tracking_device_id': trackingDeviceId,
    'started_at': startedAt.toUtc().toIso8601String(),
  };
}

/// Someone else's open shift that blocks a start ("Bus 2 is in a shift with
/// Tanaka since 7:40").
class OpenShift {
  const OpenShift({required this.id, required this.vehicleName, required this.startedAt, this.driverName});

  factory OpenShift.fromJson(Map<String, dynamic> j) => OpenShift(
    id: j['id'] as String,
    vehicleName: j['vehicle_name'] as String? ?? '',
    startedAt: _time(j['started_at']) ?? DateTime.now(),
    driverName: j['driver_name'] as String?,
  );

  final String id;
  final String vehicleName;
  final DateTime startedAt;
  final String? driverName;
}

/// The answer of `start_shift` (and of `change_shift_vehicle`, which has the
/// same answers).
sealed class StartShiftResult {
  const StartShiftResult();

  factory StartShiftResult.fromJson(Map<String, dynamic> j) => switch (j['status']) {
    'started' => ShiftStarted(Shift.fromJson(j['shift'] as Map<String, dynamic>)),
    'already_started' => ShiftStarted(Shift.fromJson(j['shift'] as Map<String, dynamic>)),
    // change_shift_vehicle (vehicle-app#43): the shift on its new bus, or
    // on the same bus already (a retry).
    'changed' => ShiftStarted(Shift.fromJson(j['shift'] as Map<String, dynamic>)),
    'unchanged' => ShiftStarted(Shift.fromJson(j['shift'] as Map<String, dynamic>)),
    'conflict' => ShiftConflict(
      deviceInShift: j['reason'] == 'device_in_shift',
      openShift: j['open_shift'] is Map<String, dynamic> ? OpenShift.fromJson(j['open_shift'] as Map<String, dynamic>) : null,
    ),
    'checklists_required' => ChecklistsRequired([for (final id in j['checklists'] as List) id as String]),
    'blocked' => StartBlocked([for (final id in j['records'] as List) id as String]),
    final s => throw FormatException('unknown start_shift status $s'),
  };
}

class ShiftStarted extends StartShiftResult {
  const ShiftStarted(this.shift);
  final Shift shift;
}

/// The vehicle (or this phone) is in another open shift. [openShift] is
/// null when another start won a race just now: then just call again.
class ShiftConflict extends StartShiftResult {
  const ShiftConflict({required this.deviceInShift, this.openShift});
  final bool deviceInShift;
  final OpenShift? openShift;
}

class ChecklistsRequired extends StartShiftResult {
  const ChecklistsRequired(this.checklistIds);
  final List<String> checklistIds;
}

/// A failed blocking check (for example "alcohol detected") holds the start
/// until an owner or editor confirms it.
class StartBlocked extends StartShiftResult {
  const StartBlocked(this.recordIds);
  final List<String> recordIds;
}

/// A vehicle with trips left today (`vehicle_trips_today`, vehicle-app#43).
class VehicleTrips {
  const VehicleTrips({required this.vehicleId, required this.vehicleName, required this.trips, this.nextStart, this.inShift = false, this.canDrive = true});

  factory VehicleTrips.fromJson(Map<String, dynamic> j) => VehicleTrips(
    vehicleId: j['vehicle_id'] as String,
    vehicleName: j['vehicle_name'] as String? ?? '',
    trips: (j['trips'] as num?)?.toInt() ?? 0,
    nextStart: _time(j['next_start']),
    inShift: j['in_shift'] as bool? ?? false,
    canDrive: j['can_drive'] as bool? ?? true,
  );

  final String vehicleId;
  final String vehicleName;
  final int trips;
  final DateTime? nextStart;

  /// Another person drives it now.
  final bool inShift;

  /// The person may start a shift on it.
  final bool canDrive;
}

/// Today's trips per vehicle (`vehicle_trips_today`): the vehicles with
/// trips left (today's vehicle of a trip, else its usual vehicle), earliest
/// first, and how many trips any vehicle may run.
class TripsToday {
  const TripsToday({this.vehicles = const [], this.unassignedTrips = 0});

  factory TripsToday.fromJson(Map<String, dynamic> j) => TripsToday(
    vehicles: [
      for (final v in (j['vehicles'] as List?) ?? const [])
        if (v is Map<String, dynamic>) VehicleTrips.fromJson(v),
    ],
    unassignedTrips: (j['unassigned_trips'] as num?)?.toInt() ?? 0,
  );

  final List<VehicleTrips> vehicles;
  final int unassignedTrips;

  bool hasTrips(String vehicleId) => vehicles.any((v) => v.vehicleId == vehicleId && v.trips > 0);
}

/// Why the app suggests another bus before the checks.
enum BusSuggestionReason {
  /// The person's planned shift is on the other bus.
  plan,

  /// Today's trips are on the other bus; the chosen one has none left.
  trips,
}

class BusSuggestion {
  const BusSuggestion(this.vehicle, this.reason, {this.plannedShiftId});
  final Vehicle vehicle;
  final BusSuggestionReason reason;

  /// The plan that names [vehicle], if any.
  final String? plannedShiftId;
}

/// The bus to suggest when the person picked [chosen], or null: no question.
///
/// 1. A plan decides: the plan the person tapped ([chosenPlanId]) means no
///    question. Else the first plan that is not over yet: on [chosen], no
///    question; on another bus the person may pick, suggest that bus.
/// 2. Else today's trips: only when [chosen] has no trips left, no trip may
///    run on any vehicle, and exactly one other bus has trips left that the
///    person may pick and nobody else drives now (with several, the app
///    cannot know which one is meant: no question).
/// Unknown trips ([today] null, e.g. offline) never ask.
BusSuggestion? suggestBus({
  required Vehicle chosen,
  required List<Vehicle> pickable,
  required List<PlannedShift> plans,
  required TripsToday? today,
  required DateTime now,
  String? chosenPlanId,
}) {
  if (chosenPlanId != null) return null;
  Vehicle? pick(String id) => pickable.where((v) => v.id == id).firstOrNull;
  String? planFor(String vehicleId) =>
      plans.where((p) => p.vehicle?.id == vehicleId && p.endsAt.isAfter(now)).map((p) => p.id).firstOrNull;
  final plan = currentPlan(plans, now);
  if (plan != null) {
    if (plan.vehicle!.id == chosen.id) return null;
    final v = pick(plan.vehicle!.id);
    if (v != null) return BusSuggestion(v, BusSuggestionReason.plan, plannedShiftId: plan.id);
  }
  if (today == null || today.hasTrips(chosen.id) || today.unassignedTrips > 0) return null;
  final fits = [
    for (final t in today.vehicles)
      if (t.vehicleId != chosen.id && t.trips > 0 && !t.inShift && t.canDrive) ?pick(t.vehicleId),
  ];
  if (fits.length != 1) return null;
  return BusSuggestion(fits.single, BusSuggestionReason.trips, plannedShiftId: planFor(fits.single.id));
}

/// The first plan with a vehicle that is not over yet.
PlannedShift? currentPlan(List<PlannedShift> plans, DateTime now) =>
    plans.where((p) => p.vehicle != null && p.endsAt.isAfter(now)).firstOrNull;

enum ChecklistMoment { shiftStart, shiftEnd, beforeTrip }

String momentName(ChecklistMoment m) => switch (m) {
  ChecklistMoment.shiftStart => 'shift_start',
  ChecklistMoment.shiftEnd => 'shift_end',
  ChecklistMoment.beforeTrip => 'before_trip',
};

enum ItemKind { yesNo, number, text, choice, photo }

class ChoiceOption {
  const ChoiceOption(this.value, this.label);
  final String value;
  final Object? label;
}

class ChecklistItem {
  const ChecklistItem({
    required this.id,
    required this.label,
    required this.kind,
    this.help,
    this.required = true,
    this.expected,
    this.options = const [],
    this.blocksStart = false,
    this.key,
    this.prefill = false,
  });

  factory ChecklistItem.fromJson(Map<String, dynamic> j) => ChecklistItem(
    id: j['id'] as String,
    key: j['key'] as String?,
    prefill: j['prefill'] == 'last_answer',
    label: j['label'],
    help: j['help'],
    kind: switch (j['kind']) {
      'yes_no' => ItemKind.yesNo,
      'number' => ItemKind.number,
      'text' => ItemKind.text,
      'choice' => ItemKind.choice,
      'photo' => ItemKind.photo,
      final k => throw FormatException('unknown item kind $k'),
    },
    required: j['required'] as bool? ?? true,
    expected: j['expected'],
    options: [
      for (final o in (j['options'] as List?) ?? const [])
        if (o is Map && o['value'] is String) ChoiceOption(o['value'] as String, o['label']),
    ],
    blocksStart: j['blocks_start'] as bool? ?? false,
  );

  final String id;

  /// The item's key in its checklist (`no_alcohol`, `reading`, …): templates
  /// are rendered by key, never by item ID (IDs change when the office
  /// switches the alcohol check kind).
  final String? key;

  /// True when the app fills in the person's last answer
  /// (`prefill = 'last_answer'`, see [ShiftApi.checklistPrefill]).
  final bool prefill;
  final Object? label;
  final Object? help;
  final ItemKind kind;
  final bool required;

  /// The passing answer: a bool (yes/no), `{"min", "max"}` (number) or a list
  /// of option values (choice); null when any answer passes.
  final Object? expected;
  final List<ChoiceOption> options;
  final bool blocksStart;

  /// The item as kept on the phone with its checklist ([Checklist.toKept]);
  /// read back with [ChecklistItem.fromJson].
  Map<String, dynamic> toKept(int position) => {
    'id': id,
    'key': key,
    if (prefill) 'prefill': 'last_answer',
    'label': label,
    'help': help,
    'kind': switch (kind) {
      ItemKind.yesNo => 'yes_no',
      ItemKind.number => 'number',
      ItemKind.text => 'text',
      ItemKind.choice => 'choice',
      ItemKind.photo => 'photo',
    },
    'required': required,
    'expected': expected,
    'options': [for (final o in options) {'value': o.value, 'label': o.label}],
    'blocks_start': blocksStart,
    'position': position,
  };

  /// Whether [answer] is one the server counts as failed (only items with an
  /// expectation can fail). Shown before sending, so the driver sees it.
  bool fails(Object? answer) {
    final e = expected;
    if (e == null || answer == null) return false;
    return switch (kind) {
      ItemKind.yesNo => answer != e,
      ItemKind.number =>
        answer is num && e is Map && ((e['min'] is num && answer < (e['min'] as num)) || (e['max'] is num && answer > (e['max'] as num))),
      ItemKind.choice => e is List && !e.contains(answer),
      _ => false,
    };
  }
}

/// Which alcohol check the office chose (`checklist.template_kind`).
enum AlcoholCheckKind {
  /// Self-declaration: "I have not drunk alcohol in the last N hours".
  short,

  /// The legal record, with method and detector filled in from last time.
  full,
}

class Checklist {
  const Checklist({required this.id, required this.name, required this.moment, required this.items, this.template, this.templateKind, this.vehicleIds = const []});

  factory Checklist.fromJson(Map<String, dynamic> j) {
    final items = [for (final i in (j['checklist_item'] as List?) ?? const []) i as Map<String, dynamic>]
      ..sort((a, b) => ((a['position'] as int?) ?? 0).compareTo((b['position'] as int?) ?? 0));
    return Checklist(
      id: j['id'] as String,
      name: j['name'],
      moment: switch (j['moment']) {
        'shift_end' => ChecklistMoment.shiftEnd,
        'before_trip' => ChecklistMoment.beforeTrip,
        _ => ChecklistMoment.shiftStart,
      },
      items: [for (final i in items) ChecklistItem.fromJson(i)],
      template: j['template'] as String?,
      templateKind: j['template_kind'] as String?,
      vehicleIds: [
        for (final v in (j['checklist_vehicle'] as List?) ?? const [])
          if (v is Map && v['vehicle_id'] is String) v['vehicle_id'] as String,
      ],
    );
  }

  final String id;
  final Object? name;
  final ChecklistMoment moment;
  final List<ChecklistItem> items;

  /// `alcohol_check` for the alcohol check, else null (an own checklist).
  final String? template;

  /// `short` or `full` for the alcohol check.
  final String? templateKind;

  /// The vehicles it is for; empty: all.
  final List<String> vehicleIds;

  bool appliesTo(String vehicleId) => vehicleIds.isEmpty || vehicleIds.contains(vehicleId);

  ChecklistItem? itemByKey(String key) => items.where((i) => i.key == key).firstOrNull;

  /// The checklist as kept on the phone for a start (vehicle-app#220) or an
  /// end without signal (vehicle-app#189); read back with [Checklist.fromJson].
  Map<String, dynamic> toKept() => {
    'id': id,
    'name': name,
    'moment': momentName(moment),
    'template': template,
    'template_kind': templateKind,
    if (vehicleIds.isNotEmpty) 'checklist_vehicle': [for (final v in vehicleIds) {'vehicle_id': v}],
    'checklist_item': [for (var i = 0; i < items.length; i++) items[i].toKept(i)],
  };

  /// The alcohol check's kind, or null for any other checklist. The short
  /// screen is used only when the items are the short ones (an office
  /// switch in the middle must not hide a question).
  AlcoholCheckKind? get alcoholKind {
    if (template != 'alcohol_check') return null;
    if (templateKind == 'short' &&
        itemByKey('no_alcohol')?.kind == ItemKind.yesNo &&
        items.every((i) => i.key == 'no_alcohol' || (i.key == 'reading' && i.kind == ItemKind.number))) {
      return AlcoholCheckKind.short;
    }
    return AlcoholCheckKind.full;
  }
}

/// The answer of `submit_checklist`.
class ChecklistResult {
  const ChecklistResult({required this.id, required this.passed, required this.blockingFailed, this.failedItems = const [], this.queued = false});

  factory ChecklistResult.fromJson(Map<String, dynamic> j) => ChecklistResult(
    id: j['id'] as String,
    passed: j['passed'] as bool,
    blockingFailed: j['blocking_failed'] as bool,
    failedItems: [for (final i in (j['failed_items'] as List?) ?? const []) '$i'],
  );

  final String id;
  final bool passed;
  final bool blockingFailed;
  final List<String> failedItems;

  /// Not sent yet: kept on the phone to send when there is signal
  /// (vehicle-app#189), worked out on the phone.
  final bool queued;
}

/// What an assistant scans on the driver's phone to join the shift
/// (`{"t":"buspilot-join","v":2,"shift":"<uuid>","code":"<uuid>"}`). Only
/// staff of the shift's operator can join; the server checks the code
/// (`join_shift`, buspilot-org/server#35).
class JoinCode {
  const JoinCode(this.shiftId, this.code);

  static const type = 'buspilot-join';

  final String shiftId;

  /// The shift's secret, from the server (`shift_join_code`).
  final String code;

  String encode() => jsonEncode({'t': type, 'v': 2, 'shift': shiftId, 'code': code});

  static final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  static JoinCode? tryParse(String text) {
    try {
      final j = jsonDecode(text.trim());
      if (j case {'t': type, 'v': 2, 'shift': final String shift, 'code': final String code}) {
        final s = shift.toLowerCase(), c = code.toLowerCase();
        if (_uuid.hasMatch(s) && _uuid.hasMatch(c)) return JoinCode(s, c);
      }
    } on FormatException {
      // Not ours.
    }
    return null;
  }
}

/// A running shift an assistant can join (`shifts_to_join`): the bus and its
/// driver's display name (null: none set), nothing more.
class JoinableShift {
  const JoinableShift({required this.shiftId, required this.vehicleName, this.driverName});

  factory JoinableShift.fromJson(Map<String, dynamic> j) =>
      JoinableShift(shiftId: j['shift_id'] as String, vehicleName: j['vehicle_name'] as String, driverName: j['driver_name'] as String?);

  final String shiftId;
  final String vehicleName;
  final String? driverName;
}

/// Someone who rides along on the driver's shift (`shift_assistants`).
@immutable
class ShiftAssistant {
  const ShiftAssistant({required this.userId, this.name});

  factory ShiftAssistant.fromJson(Map<String, dynamic> j) => ShiftAssistant(userId: j['user_id'] as String, name: j['name'] as String?);

  final String userId;

  /// Null: none set, or a bus screen, which reads no names.
  final String? name;

  @override
  bool operator ==(Object other) => other is ShiftAssistant && other.userId == userId && other.name == name;

  @override
  int get hashCode => Object.hash(userId, name);
}
