import 'package:material_ui/material_ui.dart';

import '../road/road_controller.dart';
import '../shift/shift_controller.dart';
import '../shift/shift_models.dart' show CrewRole;

/// Whether the driver's bus drives now: nothing to read or type then
/// (ながら運転). An assistant's phone does not drive.
bool heldWhileDriving(ShiftController c, RoadController? road) => c.crewRole == CrewRole.driver && road?.moving == true;

/// A page or dialog of the messages. It closes by itself when the driver's
/// bus starts moving, when the person signs out or another one signs in (a
/// shared phone), and when the shift or its bus changes.
class WhileStanding extends StatefulWidget {
  const WhileStanding({super.key, required this.controller, this.road, required this.child});

  final ShiftController controller;

  /// The road of the shift's bus; null outside a shift.
  final RoadController? road;
  final Widget child;

  @override
  State<WhileStanding> createState() => _WhileStandingState();
}

class _WhileStandingState extends State<WhileStanding> {
  ShiftController get _c => widget.controller;
  late final Listenable _changes = Listenable.merge([_c, ?widget.road, ?_c.messages]);
  late final String? _user = _c.messages?.user;
  late final String? _shift = _key;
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
    _changes.addListener(_check);
  }

  @override
  void dispose() {
    _changes.removeListener(_check);
    super.dispose();
  }

  bool get _mayStay {
    if (heldWhileDriving(_c, widget.road)) return false;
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
