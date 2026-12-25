import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../road/road_controller.dart';
import '../shift/shift_controller.dart';
import '../shift/shift_models.dart' show CrewRole;

/// Whether the driver's bus drives now: nothing to read or type then
/// (ながら運転). Without signal the phone's own positions say so. An
/// assistant's phone does not drive.
bool heldWhileDriving(ShiftController c, RoadController? road) => c.crewRole == CrewRole.driver && road != null && (road.moving || road.movesByPhone);

/// The app cannot tell whether the driver's bus drives its running trip.
bool drivingUnknown(ShiftController c, RoadController? road) => c.crewRole == CrewRole.driver && road != null && road.movingUnknown;

/// Whether a message page may open now. The driver is asked where the app
/// cannot tell that the bus stands; with [askWithoutTrip] also while no trip
/// runs, when the app does not follow the bus at all.
Future<bool> standsStill(BuildContext context, ShiftController c, RoadController? road, {bool askWithoutTrip = false}) async {
  if (heldWhileDriving(c, road)) return false;
  final noTrip = askWithoutTrip && c.crewRole == CrewRole.driver && road?.trip?.active != true;
  if (!drivingUnknown(c, road) && !noTrip) return true;
  final yes = await showDialog<bool>(
    context: context,
    builder: (_) => WhileStanding(
      controller: c,
      road: road,
      child: Builder(
        builder: (d) => AlertDialog(
          title: Text(d.l10n.signInStoppedTitle),
          content: Text(d.l10n.messagesStoppedBody),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(d.l10n.endTripBack)),
            FilledButton(key: const Key('bus-stands'), onPressed: () => Navigator.pop(d, true), child: Text(d.l10n.messagesStoppedYes)),
          ],
        ),
      ),
    ),
  );
  return yes == true && context.mounted && !heldWhileDriving(c, road);
}

/// A page or dialog of the messages. It closes by itself when the driver's
/// bus starts moving, when the app can no longer tell (opened again, it
/// asks: [standsStill]), when the person signs out or another one signs in (a
/// shared phone), and when the shift or its bus changes.
class WhileStanding extends StatefulWidget {
  const WhileStanding({super.key, required this.controller, this.road, required this.child});

  final ShiftController controller;

  /// The road of the shift's bus; null outside a shift.
  final RoadController? road;
  final Widget child;

  /// How long the driver's word that the bus stands counts.
  static const saidFor = Duration(minutes: 2);

  @override
  State<WhileStanding> createState() => _WhileStandingState();
}

class _WhileStandingState extends State<WhileStanding> {
  ShiftController get _c => widget.controller;
  late final Listenable _changes = Listenable.merge([_c, ?widget.road, ?_c.messages]);
  late final String? _user = _c.messages?.user;
  late final String? _shift = _key;

  /// The driver said that the bus stands. It counts for [saidFor] while the
  /// app still cannot tell: online but off the route, not even the phone's
  /// own positions would say that the bus drives on.
  late bool _asked = drivingUnknown(_c, widget.road);
  Timer? _saidTimer;
  bool _closing = false;

  String? get _key {
    final s = _c.shift;
    return s == null ? null : '${s.id} ${s.vehicleId}';
  }

  @override
  void initState() {
    super.initState();
    // Read once now: later is too late to compare with.
    _user;
    _shift;
    if (_asked) {
      _saidTimer = Timer(WhileStanding.saidFor, () {
        _asked = false;
        _check();
      });
    }
    _changes.addListener(_check);
  }

  @override
  void dispose() {
    _saidTimer?.cancel();
    _changes.removeListener(_check);
    super.dispose();
  }

  bool get _mayStay {
    if (heldWhileDriving(_c, widget.road)) return false;
    final unknown = drivingUnknown(_c, widget.road);
    if (unknown && !_asked) return false;
    // Seen again: the next time without a view is a new question.
    if (!unknown) _asked = false;
    if (_user != null && _c.messages?.user != _user) return false;
    if (_c.phase == ShiftPhase.signedOut && _c.shift == null) return false;
    // A shift that ended may stay: a note can still be finished.
    return _key == null || _key == _shift;
  }

  void _check() {
    if (_closing || _mayStay) return;
    _closing = true;
    // Not in the middle of a build that made the change.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route == null || !route.isActive) return;
      Navigator.of(context)
        ..popUntil((r) => r == route)
        ..pop();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
