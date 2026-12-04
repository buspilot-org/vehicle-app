import 'package:material_ui/material_ui.dart';

import '../shift/shift_controller.dart';
import 'app_version.dart';
import 'update_required_screen.dart';

/// Whether a shift may be running on this phone: then the "please update"
/// screen waits. While the shift state is still loading it may be one, too.
/// Positions that still go out (a lost session, offline at start) count as a
/// running shift.
bool shiftMayBeRunning(ShiftController c) => c.phase == ShiftPhase.loading || c.phase == ShiftPhase.inShift || c.shift != null || c.tracking.running;

/// Shows [UpdateRequiredScreen] instead of [child] when this build is below
/// the server's minimum (vehicle-app#101), but never during a running shift:
/// then it shows once the shift has ended, before the next one can start.
/// When it shows, screens opened on top of the app (a check-in flow, help)
/// close, so that no shift starts from them.
///
/// Reads the minimum when it starts and when the app comes back to the
/// foreground ([UpdateCheck] reads at most once an hour). Without a [check]
/// (no server known yet, a phone fixed in one bus) it shows [child].
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.check, this.shift, this.onShown, this.openStore = openPlayListing, required this.child});

  final UpdateCheck? check;

  /// The shift state, in shift mode.
  final ShiftController? shift;

  /// Called after the update screen showed (the splash may end).
  final VoidCallback? onShown;

  final Future<bool> Function() openStore;
  final Widget child;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> {
  /// Whether the update screen showed at the last build.
  bool _shown = false;

  /// [UpdateGate.onShown] was called.
  bool _told = false;

  late final AppLifecycleListener _lifecycle = AppLifecycleListener(onResume: () => widget.check?.check());

  @override
  void initState() {
    super.initState();
    _lifecycle;
    // Not awaited: the start does not wait for the read.
    widget.check?.check();
  }

  @override
  void didUpdateWidget(UpdateGate old) {
    super.didUpdateWidget(old);
    if (old.check != widget.check) widget.check?.check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final check = widget.check;
    final shift = widget.shift;
    return ListenableBuilder(
      listenable: Listenable.merge([?check, ?shift, ?shift?.tracking.changes]),
      builder: (context, child) {
        final show = check != null && check.updateRequired && (shift == null || !shiftMayBeRunning(shift));
        if (show && !_shown) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            // No shift runs here (else the screen would wait): what is open
            // on top is a check-in flow, help or settings. It closes as if
            // cancelled.
            Navigator.maybeOf(context)?.popUntil((r) => r.isFirst);
            if (!_told) {
              _told = true;
              widget.onShown?.call();
            }
          });
        }
        _shown = show;
        // The app stays in place underneath (its state is kept: the shift
        // screen does not load again), hidden and without animations.
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: show,
              child: TickerMode(enabled: !show, child: child!),
            ),
            if (show) UpdateRequiredScreen(openStore: widget.openStore),
          ],
        );
      },
      child: widget.child,
    );
  }
}
