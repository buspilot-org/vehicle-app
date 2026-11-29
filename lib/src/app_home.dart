import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/settings_screen.dart';
import 'config/tracking_config.dart' show generateDeviceId;
import 'l10n/l10n.dart';
import 'device/device_status_screen.dart';
import 'setup/setup_payload.dart';
import 'setup/setup_screen.dart';
import 'setup/setup_store.dart';
import 'shift/shift_api.dart';
import 'shift/shift_controller.dart';
import 'shift/shift_home.dart';
import 'shift/shift_tracking.dart';
import 'tracking/tracking_controller.dart';
import 'tracking/tracking_screen.dart';

/// Picks the app's mode: setup, shifts (sign-in), or a dedicated phone.
class AppHome extends StatefulWidget {
  const AppHome({super.key, required this.trackingController, this.store});

  final TrackingController trackingController;
  final SetupStore? store;

  @override
  State<AppHome> createState() => _AppHomeState();
}

class _AppHomeState extends State<AppHome> {
  late final SetupStore _store = widget.store ?? SetupStore();
  late final ShiftTracking _tracking = TrackingShiftTracking(widget.trackingController);
  AppMode? _mode;
  ShiftController? _shift;

  /// The Supabase project the client was initialised for (one per process).
  static String? _supabaseFor;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _shift?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    var mode = await _store.mode();
    if (mode == null) {
      // Phones set up before shifts existed keep running as before.
      final config = await widget.trackingController.store.load();
      if (config.serverUrl.isNotEmpty) {
        mode = AppMode.dedicated;
      } else {
        mode = AppMode.none;
      }
      await _store.setMode(mode);
    }
    if (mode == AppMode.shifts) {
      final setup = await _store.load();
      if (setup == null) {
        mode = AppMode.none;
      } else {
        await _startShifts(setup);
      }
    }
    if (mounted) setState(() => _mode = mode);
  }

  Future<void> _startShifts(SetupPayload setup) async {
    final key = '${setup.supabaseUrl} ${setup.supabaseKey}';
    if (_supabaseFor != key) {
      if (_supabaseFor != null) {
        await Supabase.instance.client.auth.signOut(scope: SignOutScope.local).catchError((_) {});
        await Supabase.instance.dispose();
      }
      await Supabase.initialize(url: setup.supabaseUrl, publishableKey: setup.supabaseKey);
      _supabaseFor = key;
    }
    _shift?.dispose();
    _shift = ShiftController(api: SupabaseShiftApi(Supabase.instance.client), store: _store, setup: setup, tracking: _tracking);
  }

  Future<void> _setUp(SetupPayload setup) async {
    await _store.save(setup);
    await _startShifts(setup);
    if (mounted) setState(() => _mode = AppMode.shifts);
  }

  Future<void> _dedicated() async {
    // After shifts the settings hold this phone's shift ID and address; a
    // phone fixed in one vehicle needs the vehicle's own, entered by the
    // office in the settings.
    final tc = widget.trackingController;
    await _tracking.init();
    final config = tc.config;
    // Dedicated IDs have the same format as the shift ID, so compare with
    // this phone's own shift ID: a dedicated phone set up again keeps its ID
    // (it is entered in Office for the vehicle).
    if (config != null && config.deviceId == await _store.deviceId()) {
      await tc.saveConfig(config.copyWith(serverUrl: '', deviceId: generateDeviceId()));
    }
    await _store.setMode(AppMode.dedicated);
    if (mounted) setState(() => _mode = AppMode.dedicated);
  }

  /// Back to the setup screen. Nothing may keep tracking from the old
  /// setup: the dedicated phone's vehicle ID stops, and in shift mode the
  /// shift state is dropped and the person signed out (the menu item is
  /// hidden during a shift, but a lost session or an offline start can
  /// still leave positions running).
  Future<void> _setUpAgain() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.l10n.setUpAgainConfirmTitle),
        content: Text(c.l10n.setUpAgainConfirmBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.setUpAgainMenu)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // The spinner while tearing down: no screen of the old setup stays usable.
    setState(() => _mode = null);
    final c = _shift;
    if (c != null) {
      c.stopPolling();
      await c.api.signOut();
      c.dispose();
      _shift = null;
    }
    await _tracking.stop();
    await _store.setCurrentShiftId(null);
    await _store.setMode(AppMode.none);
    if (mounted) setState(() => _mode = AppMode.none);
  }

  Future<void> _phoneKind(PhoneKind kind) async {
    final c = _shift;
    if (c == null) return;
    c.setup = c.setup.copyWith(phone: kind);
    await _store.save(c.setup);
  }

  Future<void> _openSettings() async {
    final tc = widget.trackingController;
    await _tracking.init();
    final config = tc.config;
    if (config == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(initial: config, onSave: tc.saveConfig, allowHttp: TrackingController.allowHttp),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    switch (_mode) {
      case null:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      case AppMode.none:
        return SetupScreen(allowHttp: TrackingController.allowHttp, onSetUp: _setUp, onDedicated: _dedicated);
      case AppMode.dedicated:
        return TrackingScreen(controller: widget.trackingController, onSetUpAgain: _setUpAgain);
      case AppMode.shifts:
        return ShiftHome(
          key: ObjectKey(_shift),
          controller: _shift!,
          onSettings: _openSettings,
          onDeviceStatus: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DeviceStatusScreen())),
          onSetUpAgain: _setUpAgain,
          onPhoneKind: _phoneKind,
        );
    }
  }
}
