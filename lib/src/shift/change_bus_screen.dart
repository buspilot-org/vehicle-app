import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/widgets.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_flows.dart';
import 'shift_models.dart';
import 'shift_texts.dart';

/// "Change bus" during the drive (vehicle-app#43): the other buses the
/// person may drive; buses with trips left today are marked. Choosing one
/// moves the drive to it without ending it, and closes this screen.
class ChangeBusScreen extends StatefulWidget {
  const ChangeBusScreen({super.key, required this.controller, this.permissions = const TrackingPermissions()});

  final ShiftController controller;
  final TrackingPermissions permissions;

  @override
  State<ChangeBusScreen> createState() => _ChangeBusScreenState();
}

class _ChangeBusScreenState extends State<ChangeBusScreen> {
  List<Vehicle>? _vehicles;
  TripsToday? _today;
  ShiftApiException? _error;

  ShiftController get _c => widget.controller;

  String? _shiftId;

  @override
  void initState() {
    super.initState();
    _shiftId = _c.shift?.id;
    _c.addListener(_shiftChanged);
    _load();
  }

  @override
  void dispose() {
    _c.removeListener(_shiftChanged);
    super.dispose();
  }

  /// The drive ended meanwhile (the shift poll, Office): nothing to change.
  void _shiftChanged() {
    if (_c.shift?.id != _shiftId && mounted) {
      _c.removeListener(_shiftChanged);
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final vehicles = await _c.pickableVehicles();
      if (!mounted) return;
      setState(() => _vehicles = vehicles);
    } on ShiftApiException catch (e) {
      if (mounted) setState(() => _error = e);
      return;
    }
    // Only a mark on the list: without it, the list still works.
    final today = await _c.tripsToday();
    if (mounted) setState(() => _today = today);
  }

  Future<void> _choose(Vehicle v) async {
    final ok = await changeBusFlow(context, controller: _c, vehicle: v, permissions: widget.permissions);
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final current = _c.shift?.vehicleId;
    final others = [for (final v in _vehicles ?? const <Vehicle>[]) if (v.id != current) v];
    return Scaffold(
      appBar: AppBar(title: Text(l.changeBusTitle)),
      body: ListenableBuilder(
        listenable: _c,
        builder: (context, _) => ListView(
          padding: pagePadding,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(l.changeBusBody, style: theme.textTheme.bodyLarge),
            ),
            if (_error != null)
              Notice(
                text: apiErrorText(l, _error!),
                tone: NoticeTone.attention,
                icon: Icons.cloud_off,
                action: l.retryButton,
                onAction: _load,
              )
            else if (_vehicles == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (others.isEmpty)
              Notice(text: l.changeBusNoOther)
            else
              Card(
                child: Column(
                  children: [
                    for (final v in others)
                      ListTile(
                        key: Key('change-to-${v.id}'),
                        leading: VehicleAvatar(ownTracker: !v.signInRequired),
                        title: Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(v.name),
                            if (_today?.hasTrips(v.id) ?? false) Tag(l.changeBusTodayTrips, icon: Icons.route),
                          ],
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        enabled: !_c.busy,
                        onTap: () => _choose(v),
                      ),
                  ],
                ),
              ),
            if (_c.busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
          ],
        ),
      ),
    );
  }
}
