import 'dart:math' as math;

import '../map/geo_point.dart';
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
    this.location,
    this.anyOrder = false,
  });

  factory RoadStop.fromJson(Map<String, Object?> j) {
    final stop = j['stop'];
    return RoadStop(
      sequence: (j['sequence'] as num?)?.toInt() ?? 0,
      name: stop is Map ? stop['name'] : null,
      location: stop is Map ? GeoPoint.fromLonLat(stop['location']) : null,
      state: _state(j['state']),
      scheduledArrival: _time(j['scheduledArrival']),
      scheduledDeparture: _time(j['scheduledDeparture']),
      eta: _time(j['eta']),
      arrivedAt: _time(j['arrivedAt']),
      departedAt: _time(j['departedAt']),
      passedAt: _time(j['passedAt']),
      anyOrder: j['anyOrder'] == true,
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

  /// Where the stop is; null when the viewer may not see it on a map.
  final GeoPoint? location;

  /// One of a live trip's last stops, which the bus serves in any order
  /// (vehicle-app#201). [scheduledArrival] is then only where the stop
  /// stands in the plan, and [eta] is null until the bus is on its way to it.
  final bool anyOrder;

  /// The bus has been here (it may still stand here).
  bool get reached => state == StopState.arrived || state == StopState.departed || state == StopState.passed;

  String label(String lang) => i18nText(name, lang);

  /// This stop with no sign that the bus is on its way to it.
  RoadStop get _open => RoadStop(
    sequence: sequence,
    name: name,
    scheduledArrival: scheduledArrival,
    scheduledDeparture: scheduledDeparture,
    location: location,
    anyOrder: anyOrder,
  );

  /// This stop in [state] since [time], as the phone's own positions say.
  RoadStop at(StopState state, DateTime time) => RoadStop(
    sequence: sequence,
    name: name,
    state: state,
    scheduledArrival: scheduledArrival,
    scheduledDeparture: scheduledDeparture,
    eta: eta,
    arrivedAt: state == StopState.arrived ? time : arrivedAt,
    departedAt: state == StopState.departed ? time : departedAt,
    passedAt: state == StopState.passed ? time : passedAt,
    location: location,
    anyOrder: anyOrder,
  );
}

/// Where the stops in any order begin in [stops] (in plan order), as the
/// engine counts them: the marked ones at the end, two or more, never the
/// first stop. Null: all in order.
int? _anyOrderFrom(List<RoadStop> stops) {
  var from = stops.length;
  while (from > 1 && stops[from - 1].anyOrder) {
    from--;
  }
  return stops.length - from >= 2 ? from : null;
}

/// [stops] in the order the bus takes them: the plan's, but the stops in any
/// order (vehicle-app#201) as the bus came to them, then the one it is on
/// its way to, then the open ones as planned. So "the next one" and "the
/// ones after it" are the same for every trip. Without such stops: the plan.
List<RoadStop> _asDriven(List<RoadStop> stops) {
  final plan = [...stops]..sort((a, b) => a.sequence.compareTo(b.sequence));
  final from = _anyOrderFrom(plan);
  if (from == null) return plan;
  final last = plan.sublist(from);
  final open = [for (final s in last) if (!s.reached) s];
  final heading = _headingTo(plan);
  // The one the bus stands at comes last of those reached. The sort by
  // sequence keeps two with the same times (served together) in plan order.
  int byTime(RoadStop a, RoadStop b) {
    final here = (a.state == StopState.arrived ? 1 : 0) - (b.state == StopState.arrived ? 1 : 0);
    if (here != 0) return here;
    final x = a.arrivedAt ?? a.passedAt ?? a.departedAt, y = b.arrivedAt ?? b.passedAt ?? b.departedAt;
    final time = x == null || y == null ? 0 : x.compareTo(y);
    return time != 0 ? time : a.sequence.compareTo(b.sequence);
  }

  return [
    ...plan.take(from),
    ...[for (final s in last) if (s.reached) s]..sort(byTime),
    ?heading,
    for (final s in open)
      if (s != heading) s,
  ];
}

/// The open one of [stops] in any order the bus is on its way to: the engine
/// gives only that one an expected time. Null: not clear yet. While the bus
/// stands at a stop it is on its way to none (others at the same place can
/// have a time then).
RoadStop? _headingTo(List<RoadStop> stops) {
  if (stops.any((s) => s.state == StopState.arrived)) return null;
  final timed = [for (final s in stops) if (s.anyOrder && !s.reached && s.eta != null) s];
  return timed.length == 1 ? timed.single : null;
}

class RoadTrip {
  const RoadTrip({
    required this.id,
    required this.status,
    required this.stops,
    this.name,
    this.stale = false,
    this.offRoute = false,
    this.scheduledStart,
    this.startedAt,
    this.atStartStopSince,
    this.atStartStop = false,
    this.bus,
    this.heading,
    this.source,
  });

  /// Parses `{ v, generatedAt, operator, route, trip }`.
  factory RoadTrip.fromLiveJson(Map<String, Object?> body) {
    final t = body['trip'];
    if (t is! Map) throw const FormatException('no trip');
    final trip = t.cast<String, Object?>();
    final route = body['route'] is Map ? (body['route']! as Map).cast<String, Object?>() : const <String, Object?>{};
    final at = trip['atStartStop'];
    final stops = _asDriven([
      for (final s in (trip['stops'] as List?) ?? const [])
        if (s is Map) RoadStop.fromJson(s.cast<String, Object?>()),
    ]);
    final short = route['shortName'];
    final vehicle = trip['vehicle'];
    final lon = vehicle is Map ? vehicle['lon'] : null;
    final lat = vehicle is Map ? vehicle['lat'] : null;
    final heading = vehicle is Map ? vehicle['heading'] : null;
    return RoadTrip(
      id: trip['id'] as String,
      status: trip['status'] as String? ?? 'planned',
      stops: stops,
      // The headsign (a live trip's title), else the route.
      name: trip['headsign'] ?? (short is String && short.isNotEmpty ? short : route['name']),
      stale: trip['stale'] == true,
      offRoute: trip['offRoute'] == true,
      scheduledStart: _time(trip['scheduledStart']),
      startedAt: _time(trip['startedAt']),
      atStartStop: at is Map,
      atStartStopSince: at is Map ? _time(at['since']) : null,
      bus: lon is num && lat is num ? GeoPoint(lat.toDouble(), lon.toDouble()) : null,
      heading: heading is num ? heading.toDouble() : null,
      source: body,
    );
  }

  /// The engine's answer this trip was read from, kept on the phone
  /// (vehicle-app#187); null for a trip made in the app.
  final Map<String, Object?>? source;

  final String id;

  /// planned | active | completed | cancelled
  final String status;

  /// In the order the bus takes them ([_asDriven]).
  final List<RoadStop> stops;
  final Object? name;

  /// Active, but no position for more than 2 minutes.
  final bool stale;
  final bool offRoute;
  final DateTime? scheduledStart;
  final DateTime? startedAt;

  /// A planned trip whose bus waits at its first stop.
  final bool atStartStop;
  final DateTime? atStartStopSince;

  /// Where the bus is: only while the trip runs on its route with a fresh
  /// position (the engine leaves it out otherwise).
  final GeoPoint? bus;

  /// Degrees from north, clockwise.
  final double? heading;

  /// This trip moved on with the phone's own positions (`TripFollower`).
  RoadTrip followed({required List<RoadStop> stops, GeoPoint? bus, double? heading, required bool stale}) => RoadTrip(
    id: id,
    status: status,
    stops: stops,
    name: name,
    stale: stale,
    offRoute: offRoute,
    scheduledStart: scheduledStart,
    startedAt: startedAt,
    atStartStop: atStartStop,
    atStartStopSince: atStartStopSince,
    bus: bus,
    heading: heading,
    source: source,
  );

  /// The index of the first stop whose turn is open (vehicle-app#201): from
  /// there to the end, the bus takes the stops in any order. The stop it is
  /// on its way to comes before. Null: the order of all stops is clear, also
  /// once only one of them is left.
  int? get openFrom {
    final first = stops.indexWhere((s) => s.anyOrder && !s.reached);
    if (first < 0 || stops.length - first < 2 || stops.skip(first).any((s) => !s.anyOrder)) return null;
    return _headingTo(stops) == null ? first : first + 1;
  }

  /// This trip without the stop the bus was last seen on its way to, for when
  /// that can no longer be known (no signal): the bus may have turned to
  /// another of the open stops since.
  RoadTrip get withoutHeading {
    final from = openFrom;
    if (from == null || _headingTo(stops) == null) return this;
    return followed(
      stops: _asDriven([for (final s in stops) s.anyOrder && !s.reached ? s._open : s]),
      bus: bus,
      heading: heading,
      stale: stale,
    );
  }

  /// The stops whose order is clear: all, or those before [openFrom].
  List<RoadStop> get settledStops => stops.sublist(0, openFrom ?? stops.length);

  /// Whether the stop at [index] comes when the plan says. For a stop taken
  /// earlier or later than planned, its planned times say nothing.
  bool asPlanned(int index) =>
      !stops[index].anyOrder || stops.where((s) => s.sequence < stops[index].sequence).length == index;

  /// When the plan has the trip at its last stop. Of stops in any order the
  /// latest time counts: which of them comes last is open.
  DateTime? get plannedEnd {
    final last = stops.lastOrNull;
    if (last == null || !last.anyOrder) return last?.scheduledArrival ?? last?.scheduledDeparture;
    DateTime? end;
    for (final s in stops.where((s) => s.anyOrder)) {
      final at = s.scheduledArrival ?? s.scheduledDeparture;
      if (at != null && (end == null || at.isAfter(end))) end = at;
    }
    return end;
  }

  bool get active => status == 'active';
  bool get over => status == 'completed' || status == 'cancelled';
}

/// What the ring for the next stop shows.
enum RingMode {
  /// Before the trip, the bus not at the first stop yet.
  toFirstStop,

  /// Between stops: the ring fills on the way to the next stop.
  driving,

  /// On the way, with the order of the stops left open and no sign yet which
  /// one comes next (vehicle-app#201): the ring names none and stays empty.
  anyOrder,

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
    required this.stopsLeft,
    this.departsAt,
  });

  factory RoadView.of(RoadTrip trip, DateTime now) {
    final stops = trip.stops;
    final last = stops.length - 1;
    if (stops.isEmpty) {
      return RoadView(trip: trip, ring: RingMode.driving, ringStop: null, fill: 0, busAt: 0, stopsLeft: 0);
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
        return RoadView(trip: trip, ring: RingMode.lastStop, ringStop: stop, fill: 1, busAt: atIndex.toDouble(), stopsLeft: 0);
      }
      final since = atIndex == 0 && !trip.active ? (trip.atStartStopSince ?? stop.arrivedAt) : stop.arrivedAt;
      // The plan only: shown as a time, never compared with the bus's own.
      // Nor is there one to wait for at a stop taken out of the plan's order.
      final departsAt = (trip.asPlanned(atIndex) ? stop.scheduledDeparture : null) ?? (atIndex == 0 ? trip.scheduledStart : null);
      // No planned departure: nothing to wait for ("Go when ready").
      final leaveAt = departsAt;
      final waiting = leaveAt != null && now.isBefore(leaveAt);
      return RoadView(
        trip: trip,
        ring: waiting ? RingMode.wait : RingMode.go,
        ringStop: stop,
        fill: waiting ? _share(since, now, leaveAt) : 1,
        busAt: atIndex.toDouble(),
        stopsLeft: left(atIndex),
        departsAt: departsAt,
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
        stopsLeft: stops.length,
        departsAt: stops.first.scheduledDeparture ?? trip.scheduledStart,
      );
    }

    // Driving: from the last stop reached to the next one.
    final next = reached + 1;
    if (next > last) {
      return RoadView(trip: trip, ring: RingMode.lastStop, ringStop: stops[last], fill: 1, busAt: last.toDouble(), stopsLeft: 0);
    }
    if (next == trip.openFrom) {
      return RoadView(trip: trip, ring: RingMode.anyOrder, ringStop: null, fill: 0, busAt: reached + 0.5, stopsLeft: left(reached));
    }
    final prev = reached >= 0 ? stops[reached] : null;
    final from = prev == null ? trip.startedAt : (prev.departedAt ?? prev.passedAt ?? prev.arrivedAt);
    final to = stops[next].eta ?? (trip.asPlanned(next) ? stops[next].scheduledArrival : null);
    var fill = to == null ? 0.0 : _share(from, now, to) * 0.95;
    if (stops[next].state == StopState.approaching && fill < 0.85) fill = 0.85;
    return RoadView(
      trip: trip,
      ring: RingMode.driving,
      ringStop: stops[next],
      fill: fill,
      // Between the two stops on the strip; before the first stop at its dot.
      busAt: reached < 0 ? 0 : reached + 0.15 + fill * 0.7,
      stopsLeft: left(reached),
    );
  }

  final RoadTrip trip;
  final RingMode ring;

  /// The stop the ring is about: the next one, or the one the bus stands at.
  /// Null while it is open which one is next ([RingMode.anyOrder]).
  final RoadStop? ringStop;

  /// The bus is between two stops of its trip.
  bool get onTheWay => ring == RingMode.driving || ring == RingMode.anyOrder;

  /// How full the ring is, 0…1.
  final double fill;

  /// Where the bus is on the stop strip, in stop indexes (2.5: between the
  /// third and the fourth stop).
  final double busAt;

  /// Stops after the current or the last reached one.
  final int stopsLeft;

  /// The planned departure at the stop the bus stands at (or the trip's
  /// start before it); null when the plan has none.
  final DateTime? departsAt;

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
    final open = view.ring == RingMode.anyOrder;
    final current = found >= 0 ? found : view.busAt.ceil().clamp(0, math.max(0, n - 1)).toInt();
    if (n <= fullUpTo) {
      return StripLayout(
        slots: [for (var i = 0; i < n; i++) StripSlot(StripSlotKind.stop, index: i)],
        busSlot: view.busAt,
        nextSlot: n == 0 || open ? -1 : current,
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
    return StripLayout(slots: slots, busSlot: math.max(0.0, at + (view.busAt - current)), nextSlot: open ? -1 : at);
  }

  static const fullUpTo = 6;
  static const ahead = 3;

  final List<StripSlot> slots;

  /// Where the bus is, in slot positions (1.5: between the second and the
  /// third slot).
  final double busSlot;

  /// The slot of the stop the ring is about; -1: none.
  final int nextSlot;

  int get doneCount => slots.firstOrNull?.kind == StripSlotKind.done ? slots.first.count : 0;
}
