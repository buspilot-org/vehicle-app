import 'dart:math' as math;

import '../shift/shift_models.dart' show i18nText;

/// One trip as the engine's live API shows it (`GET /v1/live/trips/:id`,
/// format `v: 1`, engine/README.md "Live API"). Only what the on-the-road
/// screen needs; unknown fields are ignored.

DateTime? _time(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

enum StopState { upcoming, approaching, arrived, departed, passed }

StopState _state(Object? v) => switch (v) {
  'approaching' => StopState.approaching,
  'arrived' => StopState.arrived,
  'departed' => StopState.departed,
  'passed' => StopState.passed,
  _ => StopState.upcoming,
};

class RoadStop {
  const RoadStop({
    required this.sequence,
    this.name,
    this.state = StopState.upcoming,
    this.scheduledArrival,
    this.scheduledDeparture,
    this.eta,
    this.arrivedAt,
    this.departedAt,
    this.passedAt,
  });

  factory RoadStop.fromJson(Map<String, Object?> j) {
    final stop = j['stop'];
    return RoadStop(
      sequence: (j['sequence'] as num?)?.toInt() ?? 0,
      name: stop is Map ? stop['name'] : null,
      state: _state(j['state']),
      scheduledArrival: _time(j['scheduledArrival']),
      scheduledDeparture: _time(j['scheduledDeparture']),
      eta: _time(j['eta']),
      arrivedAt: _time(j['arrivedAt']),
      departedAt: _time(j['departedAt']),
      passedAt: _time(j['passedAt']),
    );
  }

  final int sequence;

  /// `{"ja": …, "en": …}`; null when the viewer may not see the stop.
  final Object? name;
  final StopState state;
  final DateTime? scheduledArrival;
  final DateTime? scheduledDeparture;
  final DateTime? eta;
  final DateTime? arrivedAt;
  final DateTime? departedAt;
  final DateTime? passedAt;

  /// The bus has been here (it may still stand here).
  bool get reached => state == StopState.arrived || state == StopState.departed || state == StopState.passed;

  String label(String lang) => i18nText(name, lang);
}

class RoadTrip {
  const RoadTrip({
    required this.id,
    required this.status,
    required this.stops,
    this.name,
    this.delayS,
    this.stale = false,
    this.offRoute = false,
    this.scheduledStart,
    this.startedAt,
    this.atStartStopSince,
    this.atStartStop = false,
  });

  /// Parses `{ v, generatedAt, operator, route, trip }`.
  factory RoadTrip.fromLiveJson(Map<String, Object?> body) {
    final t = body['trip'];
    if (t is! Map) throw const FormatException('no trip');
    final trip = t.cast<String, Object?>();
    final route = body['route'] is Map ? (body['route']! as Map).cast<String, Object?>() : const <String, Object?>{};
    final at = trip['atStartStop'];
    final stops = [
      for (final s in (trip['stops'] as List?) ?? const [])
        if (s is Map) RoadStop.fromJson(s.cast<String, Object?>()),
    ]..sort((a, b) => a.sequence.compareTo(b.sequence));
    final short = route['shortName'];
    return RoadTrip(
      id: trip['id'] as String,
      status: trip['status'] as String? ?? 'planned',
      stops: stops,
      // The headsign (a live trip's title), else the route.
      name: trip['headsign'] ?? (short is String && short.isNotEmpty ? short : route['name']),
      delayS: (trip['delayS'] as num?)?.toInt(),
      stale: trip['stale'] == true,
      offRoute: trip['offRoute'] == true,
      scheduledStart: _time(trip['scheduledStart']),
      startedAt: _time(trip['startedAt']),
      atStartStop: at is Map,
      atStartStopSince: at is Map ? _time(at['since']) : null,
    );
  }

  final String id;

  /// planned | active | completed | cancelled
  final String status;
  final List<RoadStop> stops;
  final Object? name;

  /// ETA − scheduled arrival at the next stop, in seconds.
  final int? delayS;

  /// Active, but no position for more than 2 minutes.
  final bool stale;
  final bool offRoute;
  final DateTime? scheduledStart;
  final DateTime? startedAt;

  /// A planned trip whose bus waits at its first stop.
  final bool atStartStop;
  final DateTime? atStartStopSince;

  bool get active => status == 'active';
  bool get over => status == 'completed' || status == 'cancelled';
}

/// How the bus is doing against the plan, in words, never as an alarm.
enum RoadTiming {
  /// Nothing to say (not started, position missing, off route).
  none,
  early,
  onTime,

  /// Shown in soft amber with "Riders are informed": never pushes to hurry.
  late,
}

/// What the ring for the next stop shows.
enum RingMode {
  /// Before the trip, the bus not at the first stop yet.
  toFirstStop,

  /// Between stops: the ring fills on the way to the next stop.
  driving,

  /// At a stop before its departure time: the ring fills while the bus
  /// waits, so that it does not leave early. Never counts down against a
  /// late bus.
  wait,

  /// At a stop at or after its departure time (or with none).
  go,

  /// At the last stop.
  lastStop,
}

/// Where the bus is and what the screen shows, from a trip and the time.
/// Pure, so that it is tested without widgets.
class RoadView {
  const RoadView({
    required this.trip,
    required this.ring,
    required this.ringStop,
    required this.fill,
    required this.busAt,
    required this.timing,
    required this.stopsLeft,
    this.leaveAt,
  });

  factory RoadView.of(RoadTrip trip, DateTime now) {
    final stops = trip.stops;
    final last = stops.length - 1;
    final timing = _timing(trip);
    if (stops.isEmpty) {
      return RoadView(trip: trip, ring: RingMode.driving, ringStop: null, fill: 0, busAt: 0, timing: timing, stopsLeft: 0);
    }
    var reached = -1;
    for (var i = 0; i < stops.length; i++) {
      if (stops[i].reached) reached = i;
    }
    int left(int from) => (last - from).clamp(0, stops.length);

    // Standing at a stop: the last one reached and not left, or the first
    // stop of a planned trip.
    final atIndex = reached >= 0 && stops[reached].state == StopState.arrived ? reached : (!trip.active && !trip.over && trip.atStartStop ? 0 : null);
    if (atIndex != null) {
      final stop = stops[atIndex];
      if (atIndex == last) {
        return RoadView(trip: trip, ring: RingMode.lastStop, ringStop: stop, fill: 1, busAt: atIndex.toDouble(), timing: timing, stopsLeft: 0);
      }
      final since = atIndex == 0 && !trip.active ? (trip.atStartStopSince ?? stop.arrivedAt) : stop.arrivedAt;
      final leaveAt = stop.scheduledDeparture ?? stop.scheduledArrival ?? (atIndex == 0 ? trip.scheduledStart : null);
      final waiting = leaveAt != null && now.isBefore(leaveAt);
      return RoadView(
        trip: trip,
        ring: waiting ? RingMode.wait : RingMode.go,
        ringStop: stop,
        fill: waiting ? _share(since, now, leaveAt) : 1,
        busAt: atIndex.toDouble(),
        // At a stop the ring says whether to wait; "early" would only repeat it.
        timing: waiting && timing == RoadTiming.early ? RoadTiming.none : timing,
        stopsLeft: left(atIndex),
        leaveAt: waiting ? leaveAt : null,
      );
    }

    // Not started and not at the first stop yet.
    if (!trip.active && !trip.over && reached < 0) {
      return RoadView(
        trip: trip,
        ring: RingMode.toFirstStop,
        ringStop: stops.first,
        fill: 0,
        busAt: 0,
        timing: RoadTiming.none,
        stopsLeft: stops.length,
        leaveAt: stops.first.scheduledDeparture ?? trip.scheduledStart,
      );
    }

    // Driving: from the last stop reached to the next one.
    final next = reached + 1;
    if (next > last) {
      return RoadView(trip: trip, ring: RingMode.lastStop, ringStop: stops[last], fill: 1, busAt: last.toDouble(), timing: timing, stopsLeft: 0);
    }
    final prev = reached >= 0 ? stops[reached] : null;
    final from = prev == null ? trip.startedAt : (prev.departedAt ?? prev.passedAt ?? prev.arrivedAt);
    final to = stops[next].eta ?? stops[next].scheduledArrival;
    var fill = to == null ? 0.0 : _share(from, now, to) * 0.95;
    if (stops[next].state == StopState.approaching && fill < 0.85) fill = 0.85;
    return RoadView(
      trip: trip,
      ring: RingMode.driving,
      ringStop: stops[next],
      fill: fill,
      // Between the two stops on the strip; before the first stop at its dot.
      busAt: reached < 0 ? 0 : reached + 0.15 + fill * 0.7,
      timing: timing,
      stopsLeft: left(reached),
    );
  }

  final RoadTrip trip;
  final RingMode ring;

  /// The stop the ring is about: the next one, or the one the bus stands at.
  final RoadStop? ringStop;

  /// How full the ring is, 0…1.
  final double fill;

  /// Where the bus is on the stop strip, in stop indexes (2.5: between the
  /// third and the fourth stop).
  final double busAt;
  final RoadTiming timing;

  /// Stops after the current or the last reached one.
  final int stopsLeft;

  /// The departure time while waiting, or the trip's start before it.
  final DateTime? leaveAt;

  /// Thresholds in seconds: a minute or two either way is "on time".
  static const earlyBelowS = -90;
  static const lateAboveS = 120;

  static RoadTiming _timing(RoadTrip t) {
    final d = t.delayS;
    if (!t.active || t.stale || t.offRoute || d == null) return RoadTiming.none;
    if (d < earlyBelowS) return RoadTiming.early;
    if (d > lateAboveS) return RoadTiming.late;
    return RoadTiming.onTime;
  }

  static double _share(DateTime? from, DateTime now, DateTime to) {
    if (from == null || !to.isAfter(from)) return 0;
    final total = to.difference(from).inMilliseconds;
    return (now.difference(from).inMilliseconds / total).clamp(0.0, 1.0);
  }
}

/// What one place on the stop strip shows.
enum StripSlotKind {
  /// The stops already done, collapsed into one filled segment ("12 done").
  done,

  /// One stop as a dot.
  stop,

  /// Stops left out between the window and the final stop ("…+6").
  gap,

  /// The trip's final stop, after a gap.
  finalStop,
}

class StripSlot {
  const StripSlot(this.kind, {this.index, this.count = 0});

  final StripSlotKind kind;

  /// The stop's index in the trip ([StripSlotKind.stop], [StripSlotKind.finalStop]).
  final int? index;

  /// How many stops a [StripSlotKind.done] or [StripSlotKind.gap] slot stands for.
  final int count;

  @override
  bool operator ==(Object other) => other is StripSlot && other.kind == kind && other.index == index && other.count == count;

  @override
  int get hashCode => Object.hash(kind, index, count);

  @override
  String toString() => 'StripSlot(${kind.name}, index: $index, count: $count)';
}

/// The stop strip as a moving window, so that it stays readable on routes
/// with 20 or 40 stops: the done stops as one segment, the next stop and
/// the [ahead] after it, a gap, and the final stop. Routes of [fullUpTo]
/// stops or fewer show every stop.
class StripLayout {
  const StripLayout({required this.slots, required this.busSlot, required this.nextSlot});

  factory StripLayout.of(RoadView view) {
    final n = view.trip.stops.length;
    final found = view.ringStop == null ? -1 : view.trip.stops.indexOf(view.ringStop!);
    // The ring's stop; else the stop the bus is at or heads to.
    final current = found >= 0 ? found : view.busAt.ceil().clamp(0, math.max(0, n - 1)).toInt();
    if (n <= fullUpTo) {
      return StripLayout(
        slots: [for (var i = 0; i < n; i++) StripSlot(StripSlotKind.stop, index: i)],
        busSlot: view.busAt,
        nextSlot: n == 0 ? -1 : current,
      );
    }
    // Every stop before the current one counts as done (a stop the engine
    // left `upcoming` because the bus skipped it included): the strip shows
    // where the bus is on the route, not a record of served stops.
    final end = math.min(current + ahead, n - 1);
    final slots = <StripSlot>[
      if (current > 0) StripSlot(StripSlotKind.done, count: current),
      for (var i = current; i <= end; i++) StripSlot(StripSlotKind.stop, index: i),
      if (end < n - 2) StripSlot(StripSlotKind.gap, count: n - 2 - end),
      if (end < n - 1) StripSlot(StripSlotKind.finalStop, index: n - 1),
    ];
    final at = current > 0 ? 1 : 0;
    // On the way to the current stop the bus sits between the done segment
    // and its dot; at the stop on the dot.
    return StripLayout(slots: slots, busSlot: math.max(0.0, at + (view.busAt - current)), nextSlot: at);
  }

  static const fullUpTo = 6;
  static const ahead = 3;

  final List<StripSlot> slots;

  /// Where the bus is, in slot positions (1.5: between the second and the
  /// third slot).
  final double busSlot;

  /// The slot of the stop the ring is about.
  final int nextSlot;

  int get doneCount => slots.firstOrNull?.kind == StripSlotKind.done ? slots.first.count : 0;
}
