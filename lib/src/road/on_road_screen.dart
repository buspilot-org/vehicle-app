import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../shift/shift_models.dart' show i18nText;
import '../shift/shift_texts.dart' show clockTime;
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'road_controller.dart';
import 'road_trip.dart';

/// What the driver sees while a trip runs (vehicle-app#19): a ring for the
/// next stop and a strip of the trip's stops with the bus on it. Display
/// only, readable at a glance, and calm: no red, no blinking, no countdown
/// against a late bus, no push to hurry.
class OnRoadScreen extends StatefulWidget {
  const OnRoadScreen({super.key, required this.controller, this.onShiftDetails, this.keepScreenOn});

  final RoadController controller;

  /// Opens the shift screen (checklists, join code, end of shift).
  final VoidCallback? onShiftDetails;

  /// Keeps the screen on while this screen is shown; null in tests.
  final Future<void> Function(bool on)? keepScreenOn;

  @override
  State<OnRoadScreen> createState() => _OnRoadScreenState();
}

class _OnRoadScreenState extends State<OnRoadScreen> {
  /// Redraws every few seconds so that the ring moves with the time; only
  /// while this screen is shown.
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    widget.keepScreenOn?.call(true).catchError((_) {});
    _tick = Timer.periodic(const Duration(seconds: 5), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    widget.keepScreenOn?.call(false).catchError((_) {});
    super.dispose();
  }

  /// No buttons while the bus moves (ながら運転): the shift details are
  /// offered at stops, and whenever the screen cannot tell (position
  /// missing, off route, no connection).
  bool get _detailsOffered {
    final c = widget.controller;
    final v = c.view;
    if (widget.onShiftDetails == null) return false;
    if (v == null || c.offline || v.trip.stale || v.trip.offRoute) return true;
    return !(v.ring == RingMode.driving && v.trip.active);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: BrandTitle(l.roadTitle),
          actions: [
            if (_detailsOffered)
              IconButton(
                key: const Key('road-shift-details'),
                tooltip: l.roadShiftDetails,
                icon: const Icon(Icons.badge_outlined),
                onPressed: widget.onShiftDetails,
              ),
          ],
        ),
        body: SafeArea(
          child: Builder(
            builder: (context) {
              final view = widget.controller.view;
              if (view == null) return const Center(child: CircularProgressIndicator());
              return _RoadBody(view: view, controller: widget.controller);
            },
          ),
        ),
      ),
    );
  }
}

class _RoadBody extends StatelessWidget {
  const _RoadBody({required this.view, required this.controller});

  final RoadView view;
  final RoadController controller;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lang = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final bp = context.brand;
    final trip = view.trip;
    final lastName = trip.stops.isEmpty ? '' : stopName(context, trip.stops.last, trip.stops.length - 1);
    final heading = lastName.isNotEmpty ? l.roadTo(lastName) : i18nText(trip.name, lang);

    // One calm notice at a time, the most useful first.
    final String? notice = trip.stale
        ? l.roadPositionMissing
        : trip.offRoute
        ? l.roadOffRoute
        : controller.offline
        ? l.roadOffline
        : null;
    // Only what the engine said just now: not while the position is missing or
    // the last call failed.
    final riders = controller.check?.ridersStatus == 'visible' && !trip.stale && !controller.offline;

    final top = <Widget>[
      if (heading.isNotEmpty)
        Text(
          heading,
          style: theme.textTheme.titleMedium?.copyWith(color: bp.textMuted),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      if (view.timing != RoadTiming.none) ...[const SizedBox(height: 8), TimingPill(timing: view.timing)],
    ];
    final bottom = <Widget>[
      StopStrip(view: view),
      const SizedBox(height: 4),
      Text(
        l.roadStopsLeft(view.stopsLeft),
        style: theme.textTheme.titleMedium?.copyWith(color: bp.textMuted),
        textAlign: TextAlign.center,
      ),
      if (riders) ...[
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline, size: 20, color: bp.onTimeText),
            const SizedBox(width: 6),
            Flexible(
              child: Text(l.roadRiders, style: theme.textTheme.bodyMedium?.copyWith(color: bp.onTimeText)),
            ),
          ],
        ),
      ],
      if (notice != null) Notice(text: notice, tone: NoticeTone.attention, margin: const EdgeInsets.only(top: 12)),
    ];

    return LayoutBuilder(
      builder: (context, box) {
        final landscape = box.maxWidth > box.maxHeight;
        if (landscape) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: Center(child: NextStopRing(view: view)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...top, const SizedBox(height: 12), ...bottom]),
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...top,
              Expanded(
                child: Center(child: NextStopRing(view: view)),
              ),
              ...bottom,
            ],
          ),
        );
      },
    );
  }
}

/// The stop's name, or "Stop 3" when the viewer may not see it.
String stopName(BuildContext context, RoadStop stop, int index) {
  final name = stop.label(Localizations.localeOf(context).languageCode);
  return name.isNotEmpty ? name : context.l10n.roadStopNumber(index + 1);
}

/// On time, a little early or a little late: a word with an icon on a soft
/// tint. Late is soft amber and says that riders are informed.
class TimingPill extends StatelessWidget {
  const TimingPill({super.key, required this.timing});

  final RoadTiming timing;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final bp = context.brand;
    final (bg, fg, icon, text) = switch (timing) {
      RoadTiming.onTime => (bp.onTimeTint, bp.onTimeText, Icons.check_circle_outline, l.roadOnTime),
      RoadTiming.early => (bp.primaryTint, bp.onPrimaryTint, Icons.schedule, l.roadEarly),
      RoadTiming.late => (bp.arrivingTint, bp.arrivingText, Icons.info_outline, l.roadLate),
      // Not shown (the screen leaves the pill out); neutral just in case.
      RoadTiming.none => (bp.unknownTint, bp.unknownText, Icons.schedule, ''),
    };
    return DecoratedBox(
      key: Key('timing-${timing.name}'),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(cardRadius)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: fg, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(color: fg, fontSize: timing == RoadTiming.late ? 20 : 26),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The ring for the next stop: it fills on the way there, and while the bus
/// waits at a stop until its departure time. Full means "go when ready";
/// it never counts down against the driver.
class NextStopRing extends StatelessWidget {
  const NextStopRing({super.key, required this.view, this.maxSize = 300});

  final RoadView view;
  final double maxSize;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final bp = context.brand;
    final theme = Theme.of(context);
    final stop = view.ringStop;
    final index = stop == null ? 0 : view.trip.stops.indexOf(stop);
    final name = stop == null ? '' : stopName(context, stop, index);
    final leave = view.leaveAt == null ? null : clockTime(context, view.leaveAt!);
    final (String small, String big, String? below, Color color) = switch (view.ring) {
      RingMode.driving => (l.roadNextStop, name, null, bp.primary),
      RingMode.toFirstStop => (l.roadToFirstStop, name, leave == null ? null : l.roadStartsAt(leave), bp.unknown),
      RingMode.wait => (name, l.roadWait, leave == null ? null : l.roadLeaveAt(leave), bp.primary),
      RingMode.go => (name, l.roadGo, null, bp.onTime),
      RingMode.lastStop => (name, l.roadLastStop, null, bp.onTime),
    };
    return LayoutBuilder(
      builder: (context, box) {
        final size = math.min(maxSize, math.min(box.maxWidth, box.maxHeight.isFinite ? box.maxHeight : maxSize));
        final stroke = (size * 0.07).clamp(10.0, 22.0);
        final bigSize = (size * 0.11).clamp(20.0, 34.0);
        return Semantics(
          key: Key('ring-${view.ring.name}'),
          label: [small, big, ?below].where((t) => t.isNotEmpty).join(', '),
          excludeSemantics: true,
          child: SizedBox.square(
            dimension: size,
            child: CustomPaint(
              painter: _RingPainter(fill: view.fill, color: color, track: bp.border, stroke: stroke),
              child: Padding(
                padding: EdgeInsets.all(stroke + size * 0.08),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (small.isNotEmpty)
                      Text(
                        small,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(color: bp.textMuted),
                      ),
                    Text(
                      big,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.displaySmall?.copyWith(fontSize: bigSize, height: 1.25, color: bp.text),
                    ),
                    if (below != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          below,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(color: bp.textMuted),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fill, required this.color, required this.track, required this.stroke});

  final double fill;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, 2 * math.pi, false, base);
    if (fill <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = fill >= 1 ? StrokeCap.butt : StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fill.clamp(0.0, 1.0), false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fill != fill || old.color != color || old.track != track || old.stroke != stroke;
}

/// The trip's stops as dots on a line, the part behind the bus filled, the
/// next stop marked, and the bus between the stops where it is.
class StopStrip extends StatelessWidget {
  const StopStrip({super.key, required this.view});

  final RoadView view;

  static const double height = 64;
  static const double _bus = 40;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    final stops = view.trip.stops;
    final passed = stops.where((s) => s.reached).length;
    final next = view.ringStop == null ? -1 : stops.indexOf(view.ringStop!);
    final theme = Theme.of(context);
    final first = stops.isEmpty ? '' : stopName(context, stops.first, 0);
    final last = stops.isEmpty ? '' : stopName(context, stops.last, stops.length - 1);
    final labelStyle = theme.textTheme.bodyMedium?.copyWith(color: bp.textMuted);
    return Semantics(
      label: context.l10n.roadStripLabel(passed, stops.length),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: height,
            child: LayoutBuilder(
              builder: (context, box) {
                const pad = _bus / 2;
                final w = box.maxWidth - 2 * pad;
                final step = stops.length > 1 ? w / (stops.length - 1) : 0.0;
                final busX = pad + (stops.length > 1 ? view.busAt.clamp(0.0, stops.length - 1.0) * step : w / 2);
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _StripPainter(
                          count: stops.length,
                          reached: [for (final s in stops) s.reached],
                          next: next,
                          busAt: view.busAt,
                          pad: pad,
                          done: bp.primary,
                          ahead: bp.border,
                          dotAhead: bp.unknown,
                          surface: bp.surface,
                        ),
                      ),
                    ),
                    Positioned(
                      key: const Key('strip-bus'),
                      left: busX - _bus / 2,
                      top: 0,
                      width: _bus,
                      height: _bus,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: bp.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: bp.surface, width: 3),
                        ),
                        child: Icon(Icons.directions_bus, color: bp.onPrimary, size: 22),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(first, style: labelStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(last, style: labelStyle, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter({
    required this.count,
    required this.reached,
    required this.next,
    required this.busAt,
    required this.pad,
    required this.done,
    required this.ahead,
    required this.dotAhead,
    required this.surface,
  });

  final int count;
  final List<bool> reached;
  final int next;
  final double busAt;
  final double pad;
  final Color done;
  final Color ahead;
  final Color dotAhead;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    if (count == 0) return;
    // The line runs below the bus, so the bus never hides a stop's dot.
    final y = size.height - 14;
    final w = size.width - 2 * pad;
    final step = count > 1 ? w / (count - 1) : 0.0;
    double x(double i) => pad + (count > 1 ? i * step : w / 2);
    final line = Paint()
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x(0), y), Offset(x(count - 1.0), y), line..color = ahead);
    final busX = x(busAt.clamp(0.0, math.max(0, count - 1.0)));
    if (busX > x(0)) canvas.drawLine(Offset(x(0), y), Offset(busX, y), line..color = done);
    // A small pointer from the bus down to the line.
    canvas.drawCircle(Offset(busX, y), 7, Paint()..color = done);
    final r = count > 16 ? 6.0 : 9.0;
    for (var i = 0; i < count; i++) {
      final c = Offset(x(i.toDouble()), y);
      if (reached[i]) {
        canvas.drawCircle(c, r, Paint()..color = done);
      } else {
        canvas.drawCircle(c, r, Paint()..color = surface);
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = i == next ? 4 : 2.5
            ..color = i == next ? done : dotAhead,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.count != count ||
      old.next != next ||
      old.busAt != busAt ||
      old.done != done ||
      old.ahead != ahead ||
      old.dotAhead != dotAhead ||
      old.surface != surface ||
      !listEquals(old.reached, reached);
}
