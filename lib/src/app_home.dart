import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import 'car/car_road_map.dart';
import 'car/car_screen.dart';
import 'car/car_tracking.dart';
import 'config/settings_screen.dart';
import 'l10n/l10n.dart';
import 'map/map_style.dart' show mapsAvailable;
import 'map/maplibre_road_map.dart';
import 'onboarding/onboarding.dart';
import 'app_session.dart';
import 'device/device_status_screen.dart';
import 'check/system_check_api.dart';
import 'device/device_channel.dart';
import 'device/own_position.dart';
import 'device/sending_info.dart';
import 'setup/account_sign_in_screen.dart';
import 'setup/fixed_phone_payload.dart';
import 'setup/fixed_phone_screen.dart';
import 'setup/review_setup.dart';
import 'setup/setup_payload.dart';
import 'setup/setup_screen.dart';
import 'setup/setup_store.dart';
import 'setup/shared_phone.dart';
import 'shift/bus_screen.dart';
import 'shift/bus_screen_api.dart';
import 'shift/shift_api.dart';
import 'shift/shift_controller.dart';
import 'shift/review_sign_in_screen.dart';
import 'shift/shift_home.dart';
import 'shift/shift_models.dart' show StaffOperator;
import 'tracking/tracking_controller.dart';
import 'tracking/tracking_permissions.dart';
import 'tracking/tracking_screen.dart';
import 'ui/splash.dart';
import 'update/update_gate.dart';

/// Picks the app's mode: setup, shifts (sign-in), or a dedicated phone.
class AppHome extends StatefulWidget {
  const AppHome({super.key, required this.session, this.onLoaded, this.registerPhone = registerSharedPhone, this.scan});

  /// The setup, shift and trip this shows; made and loaded by the caller, as
  /// the car may need it without this screen (vehicle-app#254).
  final AppSession session;

  /// Registers a shared phone with its one-time code; tests give a fake.
  final RegisterSharedPhone registerPhone;

  /// Opens the scanner; replaced in tests.
  final ScanCode? scan;

  /// Called when the first screen after loading shows (the splash may end);
  /// with shifts, once the shift screen has loaded. Again after setting up
  /// again: only the first call counts.
  final VoidCallback? onLoaded;

  @override
  State<AppHome> createState() => _AppHomeState();
}

class _AppHomeState extends State<AppHome> {
  AppSession get _session => widget.session;
  SetupStore get _store => _session.store;
  TrackingController get _trackingController => _session.trackingController;

  /// For the map on a tablet; asks Android only while that map wants it.
  late final OwnPosition _ownPosition = OwnPosition(sending: () => _session.tracking.running);

  @override
  void initState() {
    super.initState();
    _session.addListener(_changed);
    // Loaded before this was there.
    if (_session.mode != null) WidgetsBinding.instance.addPostFrameCallback((_) => _tellLoaded());
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _tellLoaded();
  }

  /// With shifts, the splash goes on until the shift screen has loaded
  /// (ShiftHome.onReady), so crew do not see a spinner right after it.
  void _tellLoaded() {
    final mode = _session.mode;
    if (mounted && mode != null && mode != AppMode.shifts && mode != AppMode.busScreen) widget.onLoaded?.call();
  }

  @override
  void dispose() {
    _ownPosition.dispose();
    _session.removeListener(_changed);
    super.dispose();
  }

  /// "Use as the bus screen": the code from Office's vehicle page signs
  /// this screen in as the bus, with the service of this build.
  Future<void> _connectBusScreen() => _once(() async {
    final service = AppSession.service;
    if (service == null) return;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BusScreenCodeScreen(
          connect: (code) async {
            final client = await _session.supabase(service.supabaseUrl, service.supabaseKey, signedOut: true);
            final r = await redeemBusScreenCode(supabaseUrl: service.supabaseUrl, publishableKey: service.supabaseKey, code: code);
            // The code is used up now: anything failing from here needs a
            // new code, whatever the reason.
            try {
              await client.auth.setSession(r.refreshToken);
            } on Object {
              throw const BusScreenCodeException(BusScreenCodeError.failed);
            }
            final setup = service.setupFor(operatorId: r.operatorId).copyWith(phone: PhoneKind.shelf);
            await _session.setUpBusScreen(setup, deviceId: r.deviceId, vehicleName: r.vehicleName);
          },
        ),
      ),
    );
    if (ok == true) _session.enter(AppMode.busScreen);
  });

  /// "Sign in with email" (vehicle-app#82): the email code, then the
  /// operator from the person's staff roles. The phone is set up as a
  /// personal phone for that operator, with the service's addresses, as if
  /// the operator's setup code had been scanned; the person is signed in
  /// already.
  Future<void> _signInFirst() => _once(() async {
    final service = AppSession.service;
    if (service == null) return;
    final client = await _session.supabase(service.supabaseUrl, service.supabaseKey);
    if (!mounted) return;
    final op = await Navigator.of(context).push<StaffOperator>(
      MaterialPageRoute(builder: (_) => AccountSignInScreen(api: SupabaseShiftApi(client))),
    );
    if (op == null || !mounted) return;
    await _session.setUp(service.setupFor(operatorId: op.id));
  });

  /// A sign-in or setup from the first screen is running: its buttons are
  /// off, so a second tap (while Supabase starts) opens nothing twice.
  bool _starting = false;

  Future<void> _once(Future<void> Function() f) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await f();
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  /// The setup code (or the same values by hand): as before sign-in first.
  /// Nobody is signed in afterwards, even if a person left the email
  /// sign-in before choosing an operator (their session stays stored).
  ///
  /// A shared phone's code also registers this phone with the operator
  /// (vehicle-app#203). When that does not work, nothing is set up: the
  /// office shows a new code, or the same one is tried again with signal.
  Future<void> _setUpFromCode(SetupPayload setup) => _once(() async {
    await _session.supabase(setup.supabaseUrl, setup.supabaseKey, signedOut: true);
    final code = setup.phoneCode;
    if (code == null) {
      await _session.setUp(setup);
      return;
    }
    if (!mounted) return;
    final phone = await showPhoneRegistration(
      context,
      register: () => widget.registerPhone(
        supabaseUrl: setup.supabaseUrl,
        publishableKey: setup.supabaseKey,
        code: code,
        operatorId: setup.operatorId,
      ),
    );
    if (phone == null) return;
    // Without the code: it is used up.
    await _session.setUp(setup.withoutPhoneCode(), phoneSecret: phone.secret);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.sharedPhoneRegistered(phone.name))));
  });

  /// The review link at the bottom of the first screen (vehicle-app#81): the review account's
  /// password, then the demo operator of the review setup in one go.
  Future<void> _reviewSignIn() => _once(() async {
    final review = AppSession.reviewSetup;
    if (review == null) return;
    final client = await _session.supabase(review.supabaseUrl, review.supabaseKey);
    if (!mounted) return;
    final api = SupabaseShiftApi(client);
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ReviewSignInScreen(signIn: api.signInWithPassword)),
    );
    if (ok == true && mounted) await _session.setUp(review);
  });

  /// The bus's code from Office: the engine's address and the bus's own ID
  /// in one step, then "This phone is now the phone of 2号車". Tracking that
  /// runs takes the new settings at once.
  Future<void> _fixed(FixedPhonePayload payload) async {
    final tc = _trackingController;
    await _session.tracking.init();
    final config = tc.config;
    if (config == null) return;
    await tc.saveConfig(config.copyWith(serverUrl: payload.positionsUrl, deviceId: payload.deviceId));
    await _store.saveFixedPhone(vehicleName: payload.vehicleName);
    if (!mounted) return;
    _session.fixedVehicleName = payload.vehicleName;
    _session.enter(AppMode.dedicated);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showFixedPhoneDone(context, payload, sending: tc.running);
    });
  }

  /// "Scan the code from the office" on the main screen of a bus phone: after
  /// "replace code" in Office (the old ID stops getting through), or when the
  /// settings are missing or old.
  Future<void> _scanFixedAgain() async {
    final choice = await scanFixedPhoneCode(context, allowHttp: TrackingController.allowHttp, service: AppSession.service);
    if (choice is FixedPhoneScanned) await _fixed(choice.payload);
  }

  /// "Advanced": the Buspilot team types the address and ID in the settings.
  Future<void> _dedicated() async {
    // After shifts the settings hold this phone's shift ID and address; a
    // phone fixed in one vehicle needs the vehicle's own.
    await _store.clearFixedPhone();
    _session.fixedVehicleName = null;
    final tc = _trackingController;
    await _session.tracking.init();
    final config = tc.config;
    if (config != null) {
      final next = dedicatedConfig(config, await _store.deviceId());
      if (next != null) await tc.saveConfig(next);
    }
    await _store.setMode(AppMode.dedicated);
    _session.enter(AppMode.dedicated);
  }

  /// Back to the setup screen, after asking ([AppSession.forgetSetup]).
  Future<void> _setUpAgain() async {
    final registered = await _store.phoneSecret() != null;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.l10n.setUpAgainConfirmTitle),
        content: Text([c.l10n.setUpAgainConfirmBody, if (registered) c.l10n.sharedPhoneNewCodeNeeded].join('\n\n')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.setUpAgainMenu)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _session.forgetSetup();
  }

  /// Personal or shared, changed on the phone. A registered shared phone
  /// that becomes personal forgets its secret ([SetupStore.save]), so this
  /// asks first: only a new code from the office brings it back.
  Future<void> _phoneKind(PhoneKind kind) async {
    if (kind == PhoneKind.personal && await _store.phoneSecret() != null) {
      if (!mounted || !await confirmPersonalPhone(context)) return;
    }
    final c = _session.shift;
    if (c == null) return;
    c.setup = c.setup.copyWith(phone: kind);
    await _store.save(c.setup);
    await c.phoneKindChanged();
  }

  Future<void> _openSettings() async {
    final tc = _trackingController;
    await _session.tracking.init();
    final config = tc.config;
    if (config == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(initial: config, onSave: tc.saveConfig, allowHttp: TrackingController.allowHttp, service: AppSession.service),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mode = _session.mode;
    return UpdateGate(
      // A phone fixed in one bus does not use the project; while loading
      // nothing is known yet.
      check: mode == AppMode.none || mode == AppMode.shifts || mode == AppMode.busScreen ? _session.update : null,
      shift: mode == AppMode.shifts || mode == AppMode.busScreen ? _session.shift : null,
      waits: () => _session.testDrives?.recorder != null || _session.trip?.test != null,
      waitsFor: [?_session.testDrives, ?_session.trip],
      onShown: widget.onLoaded,
      child: _screen(context),
    );
  }

  Widget _screen(BuildContext context) {
    switch (_session.mode) {
      case null:
        // Loading: the splash's looping symbol and wordmark (under the
        // splash at first, alone after a tap on it), also while setting up
        // again. No spinner.
        return const LoadingSymbol();
      case AppMode.none:
        // The guided first start (vehicle-app#28): welcome and privacy, then
        // connecting the phone. A phone that stays in one bus is set up by
        // the office from the setup screen and gets nothing more.
        if (!_session.welcomeSeen) {
          return WelcomeFlow(
            onDone: () {
              _store.setWelcomeSeen();
              _store.setPrivacyShownAt(DateTime.now());
              setState(() => _session.welcomeSeen = true);
            },
          );
        }
        return SetupScreen(
          allowHttp: TrackingController.allowHttp,
          service: AppSession.service,
          onSetUp: _setUpFromCode,
          busy: _starting,
          scan: widget.scan,
          // A phone that stays in one bus runs the Traccar SDK; a car
          // screen is set up as a bus screen instead (vehicle-app#154).
          onFixed: carScreen ? null : _fixed,
          onDedicated: carScreen ? null : _dedicated,
          onSignIn: AppSession.service == null ? null : _signInFirst,
          onBusScreen: AppSession.service == null ? null : _connectBusScreen,
          onReviewSignIn: AppSession.reviewSetup == null ? null : _reviewSignIn,
        );
      case AppMode.dedicated:
        return TrackingScreen(controller: _trackingController, onSetUpAgain: _setUpAgain, onScanCode: _scanFixedAgain, vehicleName: _session.fixedVehicleName);
      case AppMode.shifts:
        return _shiftHome(context);
      case AppMode.busScreen:
        return _shiftHome(context, bus: _session.busApi);
    }
  }
  Widget _shiftHome(BuildContext context, {BusScreenShiftApi? bus}) {
    return ShiftHome(
      key: ObjectKey(_session.shift),
      controller: _session.shift!,
      // The position settings and the phone's status are the Traccar
      // SDK's and Android's: not on a car screen.
      // Nor on a bus screen: its tracking ID comes from Office.
      onSettings: carScreen || bus != null ? null : _openSettings,
      onDeviceStatus: carScreen
          ? null
          : () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => DeviceStatusScreen(sending: TrackingSendingSource(_trackingController)))),
      onSetUpAgain: _setUpAgain,
      onPhoneKind: bus != null ? null : _phoneKind,
      cardApi: bus != null ? null : _session.cardApi,
      // The phone check needs the engine's address (the setup's position URL).
      // The same API and connection as the on-the-road screen, made once
      // per setup (vehicle-app#131).
      checkApi: _session.roadApi?.checkApi,
      // The phone check and the screen lock are Android's (vehicle-app#150).
      phoneChecks: carScreen ? null : DevicePhoneChecks(),
      permissions: carScreen ? const CarScreenPermissions() : const TrackingPermissions(),
      // The on-the-road screen reads the trip from the engine as well.
      trip: _session.trip,
      carInFront: _session.carInFront,
      testDrives: bus != null ? null : _session.testDrives,
      keepScreenOn: carScreen ? null : DeviceChannel().keepScreenOn,
      dimScreen: carScreen ? null : DeviceChannel().dimScreen,
      charging: carScreen ? null : () async => (await DeviceChannel().readBattery())?.isPlugged ?? false,
      // MapLibre on phones and tablets; the car screen brings its own
      // map later (vehicle-app#137).
      roadMap: !mapsAvailable
          ? null
          : (Platform.isAndroid || Platform.isIOS)
          ? maplibreRoadMap(_ownPosition)
          : carScreen && carMapAvailable
          ? carRoadMap(switch (_session.tracking) {
              CarScreenTracking(:final position) => position,
              _ => null,
            })
          : null,
      // The intro is for one's own phone.
      intro: bus == null,
      reviewSignIn: bus == null && isReviewSetup(AppSession.reviewSetup, _session.shift!.setup),
      onReady: widget.onLoaded,
      busCrew: bus == null
          ? null
          : (context, menu, {required notOnList}) => BusCrewScreen(
              key: ObjectKey(bus),
              api: bus,
              controller: _session.shift!,
              vehicleName: _session.busVehicleName,
              menu: menu,
              notOnList: notOnList,
              onSetUpAgain: _setUpAgain,
            ),
    );
  }
}
