import '../shift/shift_models.dart' show cleanName;

/// A notice from the office to all crew or one person (vehicle-app#213).
class CrewNotice {
  const CrewNotice({required this.id, required this.body, required this.at, this.forMe = false, this.read = false});

  /// A `crew_notice` row with the person's own `crew_notice_read` rows.
  factory CrewNotice.fromJson(Map<String, dynamic> j) => CrewNotice(
    id: j['id'] as String,
    body: j['body'] as String,
    at: DateTime.parse(j['created_at'] as String).toLocal(),
    forMe: j['user_id'] != null,
    read: ((j['crew_notice_read'] as List?) ?? const []).isNotEmpty,
  );

  final String id;
  final String body;
  final DateTime at;

  /// Written to this person alone.
  final bool forMe;
  final bool read;

  CrewNotice asRead() => CrewNotice(id: id, body: body, at: at, forMe: forMe, read: true);
}

/// A note from the crew to the office, saved with the shift
/// (vehicle-app#215). May name children: never kept on the phone once sent.
class ShiftNote {
  const ShiftNote({required this.id, required this.body, required this.at, this.userId, this.waiting = false});

  factory ShiftNote.fromJson(Map<String, dynamic> j) => ShiftNote(
    id: j['id'] as String,
    body: j['body'] as String,
    at: DateTime.parse(j['written_at'] as String).toLocal(),
    userId: j['user_id'] as String?,
  );

  final String id;
  final String body;
  final DateTime at;
  final String? userId;

  /// Still on this phone, sent once there is signal.
  final bool waiting;
}

/// Why the bus is late; the server's `late_reason`.
enum LateReason {
  traffic('traffic'),
  weather('weather'),
  roadClosed('road_closed'),
  manyRiders('many_riders'),
  other('other');

  const LateReason(this.wire);

  final String wire;
}

/// What riders read, as the server writes it (`private.late_message_text`,
/// server#426): for the preview before sending. Always both languages,
/// whatever the app's own. Keep in step with the server.
({String ja, String en}) lateMessageText(int minutes, LateReason reason) => (
  ja:
      '${switch (reason) {
        LateReason.traffic => '道路の混雑のため、',
        LateReason.weather => '天候のため、',
        LateReason.roadClosed => '通行止めのため、',
        LateReason.manyRiders => 'ご乗車のお客様が多いため、',
        LateReason.other => '',
      }}バスは約$minutes分遅れています。ご迷惑をおかけします。',
  en:
      '${switch (reason) {
        LateReason.traffic => 'Because of heavy traffic, the bus',
        LateReason.weather => 'Because of the weather, the bus',
        LateReason.roadClosed => 'Because of a closed road, the bus',
        LateReason.manyRiders => 'Because many people are getting on, the bus',
        LateReason.other => 'The bus',
      }} is about $minutes ${minutes == 1 ? 'minute' : 'minutes'} late. We are sorry for the wait.',
);

/// The server's answer to `send_late_message`.
enum LateStatus { sent, alreadySent, takenBack, notSent, switchedOff, tripOver }

LateStatus lateStatus(Object? status) => switch (status) {
  'sent' => LateStatus.sent,
  // After a lost answer: maybe out for a while.
  'already_sent' => LateStatus.alreadySent,
  'taken_back' => LateStatus.takenBack,
  'not_sent' => LateStatus.notSent,
  'switched_off' => LateStatus.switchedOff,
  'trip_over' => LateStatus.tripOver,
  _ => throw FormatException('unknown answer: $status'),
};

/// Where a late message is, as the server says.
enum LateState {
  /// Nobody has seen it, and it can be stopped.
  waiting,

  /// Riders can read it.
  out,

  /// It did not go out in time and never will.
  notSent,
}

/// What to say later about a try to tell riders ([LateStatus], or no answer).
enum LateProblem { noAnswer, notSent, switchedOff }

/// A late message to the riders of a trip (vehicle-app#214).
class LateMessage {
  const LateMessage({required this.id, required this.tripId, required this.minutes, required this.at, required this.state});

  /// A `late_message` row that has not ended, or that ended as `not_sent`.
  factory LateMessage.fromJson(Map<String, dynamic> j) {
    final sent = j['sent_at'] as String?;
    return LateMessage(
      id: j['id'] as String,
      tripId: j['trip_instance_id'] as String,
      minutes: (j['minutes'] as num).toInt(),
      at: DateTime.parse(sent ?? j['goes_out_at'] as String).toLocal(),
      state: j['ended_how'] == 'not_sent' ? LateState.notSent : (sent != null ? LateState.out : LateState.waiting),
    );
  }

  final String id;
  final String tripId;
  final int minutes;

  /// When it went out, or will.
  final DateTime at;

  final LateState state;

  /// The one to show of [rows], newest first: one riders have or will get
  /// counts more than a newer one that never went out. Null: none.
  static LateMessage? shown(List<Map<String, dynamic>> rows) {
    final all = rows.map(LateMessage.fromJson);
    return all.where((m) => m.state != LateState.notSent).firstOrNull ?? all.firstOrNull;
  }
}

/// The note as it is sent: no spaces around it; null when nothing is left.
String? cleanNote(String text) => cleanName(text) == null ? null : text.trim();
