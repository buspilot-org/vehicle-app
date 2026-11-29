import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/settings_screen.dart';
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
    if (mode == AppMode.none) {
      // Phones set up before shifts existed keep running as before.
      final config = await widget.trackingController.store.load();
      if (config.serverUrl.isNotEmpty) {
        mode = AppMode.dedicated;
        await _store.setMode(mode);
      }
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
    // A dedicated phone's tracking (the vehicle's own ID) stops here; from
    // now on positions are sent only during shifts.
    if (_mode == AppMode.dedicated && widget.trackingController.running) await widget.trackingController.stop();
    await _store.save(setup);
    await _startShifts(setup);
    if (mounted) setState(() => _mode = AppMode.shifts);
  }

  Future<void> _dedicated() async {
    await _store.setMode(AppMode.dedicated);
    if (mounted) setState(() => _mode = AppMode.dedicated);
  }

  Future<void> _setUpAgain() async {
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
