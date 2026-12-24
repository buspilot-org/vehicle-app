import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../map/road_map_data.dart';
import '../map/road_map_layer.dart';
import '../ui/theme.dart';
import 'on_road_screen.dart' show openStopNames, stopName;
import 'road_controller.dart';
import 'road_trip.dart';

/// The third view of the on-the-road screen (vehicle-app#127): the route
/// line, the bus and the next stops. The map follows the bus; nothing to
/// pan or zoom. The next stops' names stand above the map in the app's own
/// type, so that they read the same on every map.
class RoadMapView extends StatefulWidget {
  const RoadMapView({super.key, required this.view, required this.controller, required this.map});

  final RoadView view;
  final RoadController controller;
  final RoadMapBuilder map;

  /// How many stops the card names: the next one and those after it.
  static const namedStops = 3;

  @override
  State<RoadMapView> createState() => _RoadMapViewState();
}

class _RoadMapViewState extends State<RoadMapView> {
  @override
  void initState() {
    super.initState();
    // The line is loaded only once the map is shown (once per trip).
    widget.controller.wantLine();
  }

  @override
  void didUpdateWidget(RoadMapView old) {
    super.didUpdateWidget(old);
    // Another trip while the map is shown: its line.
    if (old.view.trip.id != widget.view.trip.id) widget.controller.wantLine();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final bp = context.brand;
    final theme = Theme.of(context);
    final view = widget.view;
    final data = RoadMapData.of(view, widget.controller.tripLine, offline: widget.controller.offline);
    final stops = view.trip.stops;
    final next = view.ringStop;
    // The stops in any order stand below a line that says so
    // (vehicle-app#201); a single one after the next stop needs none.
    final anyOrder = view.ring == RingMode.anyOrder;
    final openFrom = view.trip.openFrom;
    final open = openFrom != null && stops.length - openFrom >= 2 ? openFrom : stops.length;
    final from = anyOrder
        ? open
        : next == null
        ? stops.indexWhere((s) => !s.reached)
        : stops.indexOf(next);
    final named = from < 0 ? const <int>[] : [for (var i = from; i < stops.length && i < from + RoadMapView.namedStops; i++) i];
    // Little height (landscape, large text): only the next stop, so that
    // the card never fills the page; its text at most twice the size.
    // The group of open stops takes more lines: also with large text.
    final height = MediaQuery.sizeOf(context).height;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final low = height < 500 || (open < stops.length && height / scale.clamp(1.0, 2.0) < 500);
    // While any stop may be next, that is the line with all names.
    final rows = !low ? named : (anyOrder ? const <int>[] : named.take(1).toList());
    final more = !low && named.isNotEmpty && named.last >= open ? stops.length - 1 - named.last : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (named.isNotEmpty)
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 2,
            child: Container(
            key: const Key('road-map-stops'),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            color: bp.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (low && anyOrder)
                  Text(
                    '${l.roadAnyOrder}: ${openStopNames(context, view.trip)}',
                    key: const Key('road-map-any-order'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                for (final (i, first) in [for (final (n, i) in rows.indexed) (i, n == 0 && !anyOrder)]) ...[
                  if (i == open)
                    Padding(
                      key: const Key('road-map-any-order'),
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(l.roadAnyOrderAhead, style: theme.textTheme.titleMedium?.copyWith(color: bp.textMuted)),
                    ),
                  // One item each; the first says it is the next stop.
                  MergeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Icon(first ? Icons.radio_button_checked : Icons.circle_outlined, size: first ? 22 : 16, color: first ? bp.accent : bp.textMuted),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              stopName(context, stops[i], i),
                              semanticsLabel: first ? '${l.roadViewDriving}: ${stopName(context, stops[i], i)}' : null,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: (first ? theme.textTheme.titleLarge : theme.textTheme.bodyLarge)?.copyWith(
                                color: first ? bp.text : bp.textMuted,
                                fontWeight: first ? FontWeight.w700 : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (more > 0) Text(l.roadMoreStops(more), style: theme.textTheme.bodyLarge?.copyWith(color: bp.textMuted)),
              ],
            ),
          ),
          ),
        Expanded(
          child: data.drawable
              ? ExcludeSemantics(child: KeyedSubtree(key: const Key('road-map'), child: widget.map(context, data)))
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(l.roadMapNone, key: const Key('road-map-none'), textAlign: TextAlign.center, style: theme.textTheme.bodyLarge?.copyWith(color: bp.textMuted)),
                  ),
                ),
        ),
      ],
    );
  }
}
