import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/theme.dart';
import 'on_road_screen.dart' show planTime, stopName;
import 'road_trip.dart';

/// All stops of the trip with their planned times, where the bus is, and
/// each stop's state (vehicle-app#126): the second view of the on-the-road
/// screen, to swipe to. Display only and calm, as the driving view: the
/// plan's times, never compared with the bus's; no red.
class StopListView extends StatefulWidget {
  const StopListView({super.key, required this.view, this.onDetails, this.onScroll});

  final RoadView view;

  /// Opens the shift details (ending the trip); null: no button.
  final VoidCallback? onDetails;

  /// The driver scrolls the list (keeps it shown a while longer).
  final VoidCallback? onScroll;

  @override
  State<StopListView> createState() => _StopListViewState();
}

/// Where a stop stands in the plan, as the list shows it.
enum StopRowState {
  done,
  passed,
  here,
  next,
  ahead,

  /// No stop: the line above the stops the bus takes in any order
  /// (vehicle-app#201).
  anyOrder,
}

/// The rows of the list: the stops, and while the bus drives between two of
/// them, a row for the bus in between; above the stops whose order is open, a
/// row that says so.
List<({int? stop, StopRowState state})> stopRows(RoadView view) {
  final stops = view.trip.stops;
  final standing =
      view.ring == RingMode.wait || view.ring == RingMode.go || (view.ring == RingMode.lastStop && stops.isNotEmpty && stops.last.state == StopState.arrived);
  final current = view.ringStop == null ? -1 : stops.indexOf(view.ringStop!);
  final openFrom = view.trip.openFrom;
  final open = view.ring == RingMode.anyOrder;
  // The first stop not behind the bus.
  final front = open ? openFrom! : current;
  final rows = <({int? stop, StopRowState state})>[];
  for (var i = 0; i < stops.length; i++) {
    final StopRowState state;
    if (i == current && standing) {
      state = StopRowState.here;
    } else if (stops[i].reached) {
      state = stops[i].state == StopState.passed ? StopRowState.passed : StopRowState.done;
    } else if (front >= 0 && i < front) {
      // Behind the bus but never reached: skipped (the engine leaves it
      // upcoming). Shown as passed, as the strip counts it done.
      state = StopRowState.passed;
    } else if (i == current) {
      state = StopRowState.next;
    } else {
      state = StopRowState.ahead;
    }
    // The bus on its way to the next stop: between it and the one before.
    if (state == StopRowState.next && view.ring == RingMode.driving && i > 0) {
      rows.add((stop: null, state: StopRowState.next));
    }
    if (i == openFrom) {
      if (open) rows.add((stop: null, state: StopRowState.next));
      // One stop left after the next one has its place: no line needed.
      if (stops.length - i >= 2) rows.add((stop: null, state: StopRowState.anyOrder));
    }
    rows.add((stop: i, state: state));
  }
  return rows;
}

/// Whether this row is where the bus is.
bool _hasBus(({int? stop, StopRowState state}) r) => r.state == StopRowState.here || r.state == StopRowState.next;

class _StopListViewState extends State<StopListView> {
  final GlobalKey _current = GlobalKey();

  /// When the driver last scrolled the list themself; the list does not
  /// move under their finger or right after.
  DateTime? _touched;

  /// The list moves by itself, to the bus's row: not the driver's scroll.
  bool _following = false;

  /// Brings the bus's row back after that.
  Timer? _back;

  /// How long a scroll by the driver keeps the list where they left it.
  static const _leftFor = Duration(seconds: 20);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showCurrent());
  }

  @override
  void dispose() {
    _back?.cancel();
    super.dispose();
  }

  /// The list stays on screen beside the other views on a tablet
  /// (vehicle-app#128), and on the phone while the car shows the map: it follows the bus to its next row.
  @override
  void didUpdateWidget(StopListView old) {
    super.didUpdateWidget(old);
    if (_busRowOf(old.view) == _busRowOf(widget.view)) return;
    final touched = _touched;
    if (touched != null && DateTime.now().difference(touched) < _leftFor) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _showCurrent(animate: true));
  }

  /// Which row the bus is at, as far as the list's position cares.
  static String _busRowOf(RoadView view) {
    final rows = stopRows(view);
    final i = rows.indexWhere(_hasBus);
    // By position: the bus between two stops has no stop of its own.
    return i < 0 ? 'end' : '$i ${rows[i].state}';
  }

  /// Scrolls the bus's row into view, a little below the top. Only the
  /// list itself: Scrollable.ensureVisible would also move the pages around
  /// it (a tap on the map's dot would stop on the list, vehicle-app#127).
  void _showCurrent({bool animate = false}) {
    final c = _current.currentContext;
    if (c == null || !mounted) return;
    final list = Scrollable.maybeOf(c);
    final row = c.findRenderObject();
    if (list != null && row != null) {
      _following = true;
      final shown = list.position.ensureVisible(row, alignment: 0.2, duration: animate ? const Duration(milliseconds: 400) : Duration.zero, curve: Curves.easeOut);
      unawaited(shown.whenComplete(() => _following = false));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final bp = context.brand;
    final view = widget.view;
    final rows = stopRows(view);
    // The bus's row: the bus between two stops, the stop it stands at, or
    // the next one.
    var busRow = rows.indexWhere(_hasBus);
    // After the last stop: the end of the list.
    if (busRow < 0) busRow = rows.length - 1;
    final next = view.ringStop;
    final nextName = next == null ? '' : stopName(context, next, view.trip.stops.indexOf(next));
    // Any scroll, by finger or by a screen reader, keeps the list a while.
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) {
        // The driver's finger, not the list following the bus.
        if (n.dragDetails != null) {
          _touched = DateTime.now();
          _following = false;
          _back?.cancel();
          _back = Timer(_leftFor, () => _showCurrent(animate: true));
        }
        if (!_following) widget.onScroll?.call();
        return false;
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              key: const Key('stop-list'),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < rows.length; i++)
                    KeyedSubtree(
                      key: i == busRow ? _current : null,
                      child: rows[i].state == StopRowState.anyOrder
                          ? _AnyOrderRow(label: l.roadAnyOrderAhead)
                          : rows[i].stop == null
                          ? _BusRow(label: l.roadListOnTheWay, spoken: next == null ? l.roadListOnTheWay : l.roadListOnTheWayTo(nextName))
                          : _StopRow(
                              key: Key('stop-row-${rows[i].stop}'),
                              name: stopName(context, view.trip.stops[rows[i].stop!], rows[i].stop!),
                              time: _time(view.trip, rows[i].stop!),
                              state: rows[i].state,
                              first: rows[i].stop == 0,
                              last: rows[i].stop == view.trip.stops.length - 1,
                            ),
                    ),
                ],
              ),
            ),
          ),
          if (widget.onDetails != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: OutlinedButton.icon(
                key: const Key('stop-list-details'),
                onPressed: widget.onDetails,
                icon: const Icon(Icons.badge_outlined),
                label: Text(l.roadShiftDetails, overflow: TextOverflow.ellipsis),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: bp.textMuted, textStyle: theme.textTheme.titleMedium),
              ),
            ),
        ],
      ),
    );
  }

  /// The planned time at a stop: the departure at the first stop, else the
  /// arrival; null when the plan has none, or was for another order than the
  /// bus takes (vehicle-app#201). A stop whose turn is open keeps it.
  static DateTime? _time(RoadTrip trip, int index) {
    final stop = trip.stops[index];
    if (index < (trip.openFrom ?? trip.stops.length) && !trip.asPlanned(index)) return null;
    return index == 0 ? (stop.scheduledDeparture ?? stop.scheduledArrival) : (stop.scheduledArrival ?? stop.scheduledDeparture);
  }
}

/// One stop: its planned time, a dot on the line, its name and state.
class _StopRow extends StatelessWidget {
  const _StopRow({super.key, required this.name, required this.time, required this.state, required this.first, required this.last});

  final String name;
  final DateTime? time;
  final StopRowState state;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final bp = context.brand;
    final behind = state == StopRowState.done || state == StopRowState.passed;
    final strong = state == StopRowState.here || state == StopRowState.next;
    final nameStyle = (strong ? theme.textTheme.titleLarge : theme.textTheme.titleMedium)?.copyWith(
      color: behind ? bp.textMuted : null,
      fontWeight: strong ? FontWeight.bold : null,
    );
    final String? stateText = switch (state) {
      StopRowState.done => l.roadListDone,
      StopRowState.passed => l.roadListPassed,
      StopRowState.here => l.roadListHere,
      StopRowState.next => l.roadNextStop,
      StopRowState.ahead || StopRowState.anyOrder => null,
    };
    // The dot sits at the middle of the name's first line.
    final nameLine = (TextPainter(
      text: TextSpan(text: name.isEmpty ? ' ' : name.characters.first, style: nameStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout()).height;
    const pad = 10.0;
    final timeWidth = _timeWidthOf(context);
    return Semantics(
      label: [name, if (time != null) planTime(time!), ?stateText].join(', '),
      excludeSemantics: true,
      child: Stack(
        children: [
          Positioned(
            left: timeWidth,
            width: _lineWidth,
            top: 0,
            bottom: 0,
            child: CustomPaint(
              painter: _LinePainter(
                // The line up to here is driven when this stop is behind
                // the bus, or the bus stands here.
                above: first ? null : (behind || state == StopRowState.here ? bp.primary : bp.border),
                below: last ? null : (behind ? bp.primary : bp.border),
                y: pad + nameLine / 2,
              ),
            ),
          ),
          Positioned(
            left: timeWidth,
            width: _lineWidth,
            top: pad + nameLine / 2 - 18,
            height: 36,
            child: Center(child: _Dot(state: state)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: pad),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                SizedBox(
                  width: timeWidth,
                  child: Text(
                    time == null ? '' : planTime(time!),
                    style: theme.textTheme.titleMedium?.copyWith(color: bp.textMuted, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
                const SizedBox(width: _lineWidth + 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: nameStyle),
                      if (stateText != null)
                        Text(stateText, style: theme.textTheme.bodyMedium?.copyWith(color: strong ? bp.primary : bp.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The time column: wide enough for "08:35" at the phone's text size. From
/// the size of the times (18): Android enlarges big sizes less than small ones.
double _timeWidthOf(BuildContext context) => (MediaQuery.textScalerOf(context).scale(18) * 64 / 18).clamp(64.0, 160.0);
const double _lineWidth = 40;

/// Above the stops the bus takes in any order: says so, once for all.
class _AnyOrderRow extends StatelessWidget {
  const _AnyOrderRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    return Stack(
      children: [
        Positioned(
          left: _timeWidthOf(context),
          width: _lineWidth,
          top: 0,
          bottom: 0,
          child: CustomPaint(painter: _LinePainter(above: bp.border, below: bp.border, y: 0)),
        ),
        Padding(
          key: const Key('stop-list-any-order'),
          padding: EdgeInsets.only(left: _timeWidthOf(context) + _lineWidth + 8, top: 10, bottom: 2),
          child: Text(label, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: bp.textMuted)),
        ),
      ],
    );
  }
}

/// The bus between two stops: on the line, with a word.
class _BusRow extends StatelessWidget {
  const _BusRow({required this.label, required this.spoken});

  final String label;

  /// For screen readers: where to.
  final String spoken;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    final theme = Theme.of(context);
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: SizedBox(
        height: 52,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: _timeWidthOf(context)),
            SizedBox(
              width: _lineWidth,
              child: CustomPaint(
                painter: _LinePainter(above: bp.primary, below: bp.border, y: 26),
                child: Center(
                  child: Container(
                    key: const Key('stop-list-bus'),
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: bp.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: bp.surface, width: 3),
                    ),
                    child: Icon(Icons.directions_bus, color: bp.onPrimary, size: 20),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: bp.primary), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A stop's dot: filled when behind the bus, the bus where it stands, a
/// thick ring for the next stop, an outline for those ahead.
class _Dot extends StatelessWidget {
  const _Dot({required this.state});

  final StopRowState state;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    if (state == StopRowState.here) {
      return Container(
        key: const Key('stop-list-bus'),
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: bp.primary,
          shape: BoxShape.circle,
          border: Border.all(color: bp.surface, width: 3),
        ),
        child: Icon(Icons.directions_bus, color: bp.onPrimary, size: 20),
      );
    }
    final behind = state == StopRowState.done || state == StopRowState.passed;
    final next = state == StopRowState.next;
    return Container(
      width: next ? 22 : 18,
      height: next ? 22 : 18,
      decoration: BoxDecoration(
        // Passed without stopping: a ring in the done colour, not a dot.
        color: state == StopRowState.done ? bp.primary : bp.surface,
        shape: BoxShape.circle,
        border: Border.all(color: behind || next ? bp.primary : bp.unknown, width: next ? 5 : 3),
      ),
    );
  }
}

/// The trip's line through the dots: [above] to the dot, [below] from it;
/// null where the line ends.
class _LinePainter extends CustomPainter {
  _LinePainter({this.above, this.below, required this.y});

  final Color? above;
  final Color? below;

  /// Where the dot is, from the top.
  final double y;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final paint = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.butt;
    if (above != null) canvas.drawLine(Offset(x, 0), Offset(x, y), paint..color = above!);
    if (below != null) canvas.drawLine(Offset(x, y), Offset(x, size.height), paint..color = below!);
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.above != above || old.below != below || old.y != y;
}
