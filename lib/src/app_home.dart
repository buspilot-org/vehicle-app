import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'car/car_road_map.dart';
import 'car/car_screen.dart';
import 'car/car_tracking.dart';
import 'config/settings_screen.dart';
import 'l10n/l10n.dart';
import 'map/map_style.dart' show mapsAvailable;
import 'map/maplibre_road_map.dart';
import 'messages/crew_messages.dart';
import 'messages/messages_api.dart';
import 'messages/push_service.dart';
import 'onboarding/onboarding.dart';
import 'device/device_status_screen.dart';
import 'check/system_check.dart';
import 'check/system_check_api.dart';
import 'device/device_channel.dart';
import 'device/own_position.dart';
import 'device/sending_info.dart';
import 'recording/recording_api.dart';
import 'road/kept_trip.dart';
import 'road/road_api.dart';
import 'setup/account_sign_in_screen.dart';
import 'setup/fixed_phone_payload.dart';
import 'setup/fixed_phone_screen.dart';
import 'setup/review_setup.dart';
import 'setup/service_config.dart';
import 'setup/session_client.dart';
import 'setup/session_storage.dart';
import 'setup/setup_payload.dart';
import 'setup/setup_screen.dart';
import 'setup/setup_store.dart';
import 'setup/shared_phone.dart';
import 'shift/checklist_photos.dart';
import 'shift/bus_screen.dart';
import 'shift/bus_screen_api.dart';
import 'shift/shift_api.dart';
import 'shift/shift_controller.dart';
import 'shift/review_sign_in_screen.dart';
import 'shift/shift_home.dart';
import 'shift/shift_models.dart' show StaffOperator;
import 'shift/shift_stream.dart';
import 'shift/shift_tracking.dart';
import 'shift/staff_card.dart';
import 'tracking/shift_watch.dart';
import 'tracking/tracking_controller.dart';
import 'tracking/tracking_permissions.dart';
import 'tracking/tracking_screen.dart';
import 'ui/splash.dart';
import 'update/app_version.dart';
import 'update/update_gate.dart';

/// Picks the app's mode: setup, shifts (sign-in), or a dedicated phone.
class AppHome extends StatefulWidget {
  const AppHome({super.key, required this.trackingController, this.store, this.onLoaded, this.updateCheck, this.registerPhone = registerSharedPhone, this.scan});

  final TrackingController trackingController;
  final SetupStore? store;

  /// The minimum version check for a Supabase project (vehicle-app#101);
  /// tests give a fake.
  final UpdateCheck Function(String supabaseUrl, String publishableKey)? updateCheck;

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
  late final SetupStore _store = widget.store ?? SetupStore();
  late final ShiftTracking _tracking = carScreen ? CarScreenTracking() : TrackingShiftTracking(widget.trackingController);

  /// For the map on a tablet; asks Android only while that map wants it.
  late final OwnPosition _ownPosition = OwnPosition(sending: () => _tracking.running);
  AppMode? _mode;

  /// Whether the welcome and privacy pages were shown on this phone.
  bool _welcomeSeen = true;
  ShiftController? _shift;

  /// The on-the-road screen's engine calls, made once per setup (not per build).
  EngineRoadApi? _roadApi;

  /// The staff card sign-in at the setup's service (vehicle-app#204).
  StaffCardApi? _cardApi;

  /// The bus of a phone set up with the bus's code.
  String? _fixedVehicleName;

  /// A bus screen's calls and its bus's name (vehicle-app#154).
  BusScreenShiftApi? _busApi;
  String _busVehicleName = '';

  /// Push for notices from the office (vehicle-app#213), started once.
  /// One for the process: a setup that goes and the next one take turns.
  static final CrewPush _push = CrewPush(carScreen ? Future.value(const NoPushService()) : FcmPushService.create());

  /// The Supabase project the client was initialised for (one per process).
  static String? _supabaseFor;

  /// The app review setup of this build (server#64), or null.
  static final SetupPayload? _reviewSetup = buildReviewSetup();

  /// The service of this build for "Sign in with email" (vehicle-app#82),
  /// or null: then the first screen offers only the setup code.
  static final ServiceConfig? _service = buildService(allowHttp: TrackingController.allowHttp);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ownPosition.dispose();
    _shift?.dispose();
    _update?.dispose();
    super.dispose();
  }

  /// Whether this build is still supported by the server this phone uses
  /// (vehicle-app#101): the setup's project, or before setup the service of
  /// this build. Null without one (no check).
  UpdateCheck? _update;
  String? _updateFor;

  void _checkVersionAt(String? url, String? key) {
    final id = url == null || key == null ? null : '$url $key';
    if (id == _updateFor) return;
    // The gate listens to the old check until the next build.
    final old = _update;
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    _updateFor = id;
    _update = id == null
        ? null
        : (widget.updateCheck ?? (u, k) => UpdateCheck(policy: RestAppVersionPolicy(supabaseUrl: u, publishableKey: k)))(url!, key!);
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
    if (mode == AppMode.dedicated) {
      _fixedVehicleName = await _store.fixedVehicleName();
    }
    if (mode == AppMode.shifts) {
      final setup = await _store.load();
      if (setup == null) {
        mode = AppMode.none;
      } else if (!_setupForThisBuild(setup)) {
        // A setup for another service, saved before vehicle-app#161: not
        // started (no sign-in there, no positions), the phone asks for a
        // code of this build's service. Its host is not contacted.
        await _store.setCurrentShiftId(null);
        await _store.forgetPhoneSecret();
        await _store.setMode(AppMode.none);
        mode = AppMode.none;
      } else {
        await _startShifts(setup);
        // Phones in use before the guided first start (vehicle-app#28): the
        // person signed in now does not get the intro after the update.
        await _store.startIntroList(signedIn: Supabase.instance.client.auth.currentUser?.id);
      }
    }
    if (mode == AppMode.busScreen) {
      final setup = await _store.load();
      final bus = await _store.busScreen();
      if (setup == null || bus == null) {
        // Half a bus screen: nothing of it stays, the session neither.
        await _store.clearBusScreen();
        if (setup != null) {
          await _supabase(setup.supabaseUrl, setup.supabaseKey, signedOut: true);
        }
        mode = AppMode.none;
      } else {
        await _startBusScreen(setup, deviceId: bus.deviceId, vehicleName: bus.vehicleName);
      }
    }
    if (mode == AppMode.none) {
      // Killed in the middle of a setup: the next one starts clean.
      await _store.forgetPhoneSecret();
      _welcomeSeen = await _store.welcomeSeen();
      _checkVersionAt(_service?.supabaseUrl, _service?.supabaseKey);
    }
    // The setup went without a sign-out: no push of the last person stays.
    if (mode != AppMode.shifts) unawaited(_push.forget());
    if (!mounted) return;
    setState(() => _mode = mode);
    // With shifts, the splash goes on until the shift screen has loaded
    // (ShiftHome.onReady), so crew do not see a spinner right after it.
    if (mode != AppMode.shifts && mode != AppMode.busScreen) widget.onLoaded?.call();
  }

  /// Whether a stored setup may run in this build: any without a service;
  /// with one, only its own (or the review setup, part of the build).
  bool _setupForThisBuild(SetupPayload setup) {
    final service = _service;
    return service == null ||
        setup == _reviewSetup ||
        service.matches(supabaseUrl: setup.supabaseUrl, positionsUrl: setup.traccarUrl);
  }

  /// The Supabase client for [url] (one project per process: another one
  /// signs out locally and starts again).
  ///
  /// With [signedOut], nobody is signed in afterwards: a session stored on
  /// the phone is forgotten before Supabase reads it. (A sign-out after
  /// `initialize` is not enough: Supabase restores the stored session in the
  /// background and could save it again.)
  Future<SupabaseClient> _supabase(String url, String publishableKey, {bool signedOut = false}) async {
    final key = '$url $publishableKey';
    if (_supabaseFor != key) {
      if (_supabaseFor != null) {
        await Supabase.instance.client.auth.signOut(scope: SignOutScope.local).catchError((_) {});
        await Supabase.instance.dispose();
      }
      await Supabase.initialize(
        url: url,
        publishableKey: publishableKey,
        httpClient: SessionKeepingClient(),
        // No sign-in links to catch on a car screen (no app links there).
        authOptions: FlutterAuthClientOptions(
          localStorage: sessionInCrewStore
              ? CrewSessionStorage(url, forget: signedOut)
              : (signedOut ? _ForgetStoredSession(url) : null),
          pkceAsyncStorage: sessionInCrewStore ? CrewPkceStorage() : null,
          detectSessionInUri: !carScreen,
        ),
      );
      _supabaseFor = key;
    } else if (signedOut && Supabase.instance.client.auth.currentUser != null) {
      // Started earlier in this run: its stored session was restored long ago.
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.local).catchError((_) {});
    }
    return Supabase.instance.client;
  }

  Future<void> _startShifts(SetupPayload setup) async {
    _checkVersionAt(setup.supabaseUrl, setup.supabaseKey);
    await _supabase(setup.supabaseUrl, setup.supabaseKey);
    _shift?.dispose();
    _busApi = null;
    final tokens = EngineTokens.of(Supabase.instance.client);
    final engine = trustedEngineBase(setup.traccarUrl, _service);
    widget.trackingController.eventAccess = engine.isEmpty
        ? null
        : ({required refresh}) async {
            final token = await tokens.token(refresh: refresh);
            return token == null ? null : (engineUrl: engine, token: token);
          };
    _shift = ShiftController(
      api: SupabaseShiftApi(Supabase.instance.client, tokens: tokens),
      store: _store,
      setup: setup,
      tracking: _tracking,
      photoFiles: DiskPhotoFiles(),
      messages: CrewMessages(
        api: SupabaseMessagesApi(Supabase.instance.client, tokens: tokens),
        operatorId: setup.operatorId,
        push: _push,
      ),
      recordings: SupabaseRecordingApi(Supabase.instance.client, tokens: tokens),
      askShiftOpen: ShiftWatch(setup: _store, config: widget.trackingController.store).check,
      shiftFollowed: _shiftFollowed(setup),
      stream: _shiftStream(setup, tokens),
    );
    _cardApi = HttpStaffCardApi(supabaseUrl: setup.supabaseUrl, publishableKey: setup.supabaseKey);
    _roadApi = trustedEngineBase(setup.traccarUrl, _service).isEmpty
        ? null
        : EngineRoadApi(Supabase.instance.client, positionsUrl: setup.traccarUrl, service: _service, tokens: tokens);
  }

  /// Whether the engine takes the positions of a shift started without
  /// signal (vehicle-app#220); null without an engine.
  Future<bool?> Function(String vehicleId, String shiftId)? _shiftFollowed(SetupPayload setup) =>
      trustedEngineBase(setup.traccarUrl, _service).isEmpty
      ? null
      : (vehicleId, shiftId) async => _roadApi?.checkApi.shiftFollowed(vehicleId, shiftId);

  /// The engine's stream for the open shift (server#286), on the engine of
  /// this build's service only; null without one. It shares [tokens] with
  /// the road API, so that their refreshes wait for each other
  /// (vehicle-app#135).
  ShiftStream? _shiftStream(SetupPayload setup, EngineTokens tokens) {
    final engine = trustedEngineBase(setup.traccarUrl, _service);
    if (engine.isEmpty) return null;
    return EngineShiftStream(engineBase: engine, accessToken: tokens.token);
  }

  /// A bus screen (vehicle-app#154): signed in as its bus; the usual shift
  /// screens run for the person picked from today's crew, with the screen's
  /// own tracking ID.
  Future<void> _startBusScreen(SetupPayload setup, {required String deviceId, required String vehicleName}) async {
    _checkVersionAt(setup.supabaseUrl, setup.supabaseKey);
    await _supabase(setup.supabaseUrl, setup.supabaseKey);
    _shift?.dispose();
    final tokens = EngineTokens.of(Supabase.instance.client);
    widget.trackingController.eventAccess = null; // a bus screen reports no phone health
    final api = BusScreenShiftApi(Supabase.instance.client, tokens: tokens);
    _busApi = api;
    _busVehicleName = vehicleName;
    // After a restart during a shift: its person, from the phone's store,
    // so the usual restore (also offline, with its retry) runs for them.
    final owner = await _store.currentShiftUser();
    if (owner != null && await _store.currentShiftId() != null) api.pick(owner);
    _shift = ShiftController(
      api: api,
      store: _store,
      setup: setup,
      tracking: _tracking,
      photoFiles: DiskPhotoFiles(),
      busScreenDeviceId: deviceId,
      shiftFollowed: _shiftFollowed(setup),
      stream: _shiftStream(setup, tokens),
    );
    _roadApi = trustedEngineBase(setup.traccarUrl, _service).isEmpty
        ? null
        : EngineRoadApi(Supabase.instance.client, positionsUrl: setup.traccarUrl, service: _service, busScreen: true, tokens: tokens);
  }

  /// "Use as the bus screen": the code from Office's vehicle page signs
  /// this screen in as the bus, with the service of this build.
  Future<void> _connectBusScreen() => _once(() async {
    final service = _service;
    if (service == null) return;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BusScreenCodeScreen(
          connect: (code) async {
            final client = await _supabase(service.supabaseUrl, service.supabaseKey, signedOut: true);
            final r = await redeemBusScreenCode(supabaseUrl: service.supabaseUrl, publishableKey: service.supabaseKey, code: code);
            // The code is used up now: anything failing from here needs a
            // new code, whatever the reason.
            try {
              await client.auth.setSession(r.refreshToken);
            } on Object {
              throw const BusScreenCodeException(BusScreenCodeError.failed);
            }
            final setup = service.setupFor(operatorId: r.operatorId).copyWith(phone: PhoneKind.shelf);
            await _store.saveBusScreen(setup, deviceId: r.deviceId, vehicleName: r.vehicleName);
            // Nobody gets the intro on a bus screen; the list starts empty.
            await _store.startIntroList();
            await _startBusScreen(setup, deviceId: r.deviceId, vehicleName: r.vehicleName);
          },
        ),
      ),
    );
    if (ok == true && mounted) setState(() => _mode = AppMode.busScreen);
  });

  Future<void> _setUp(SetupPayload setup, {String? phoneSecret}) async {
    await _store.save(setup, phoneSecret: phoneSecret);
    // Nobody has signed in yet: everyone gets the intro.
    await _store.startIntroList();
    await _startShifts(setup);
    if (mounted) setState(() => _mode = AppMode.shifts);
  }

  /// "Sign in with email" (vehicle-app#82): the email code, then the
  /// operator from the person's staff roles. The phone is set up as a
  /// personal phone for that operator, with the service's addresses, as if
  /// the operator's setup code had been scanned; the person is signed in
  /// already.
  Future<void> _signInFirst() => _once(() async {
    final service = _service;
    if (service == null) return;
    final client = await _supabase(service.supabaseUrl, service.supabaseKey);
    if (!mounted) return;
    final op = await Navigator.of(context).push<StaffOperator>(
      MaterialPageRoute(builder: (_) => AccountSignInScreen(api: SupabaseShiftApi(client))),
    );
    if (op == null || !mounted) return;
    await _setUp(service.setupFor(operatorId: op.id));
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
    await _supabase(setup.supabaseUrl, setup.supabaseKey, signedOut: true);
    final code = setup.phoneCode;
    if (code == null) {
      await _setUp(setup);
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
    await _setUp(setup.withoutPhoneCode(), phoneSecret: phone.secret);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.sharedPhoneRegistered(phone.name))));
  });

  /// The review link at the bottom of the first screen (vehicle-app#81): the review account's
  /// password, then the demo operator of the review setup in one go.
  Future<void> _reviewSignIn() => _once(() async {
    final review = _reviewSetup;
    if (review == null) return;
    final client = await _supabase(review.supabaseUrl, review.supabaseKey);
    if (!mounted) return;
    final api = SupabaseShiftApi(client);
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ReviewSignInScreen(signIn: api.signInWithPassword)),
    );
    if (ok == true && mounted) await _setUp(review);
  });

  /// The bus's code from Office: the engine's address and the bus's own ID
  /// in one step, then "This phone is now the phone of 2号車". Tracking that
  /// runs takes the new settings at once.
  Future<void> _fixed(FixedPhonePayload payload) async {
    final tc = widget.trackingController;
    await _tracking.init();
    final config = tc.config;
    if (config == null) return;
    await tc.saveConfig(config.copyWith(serverUrl: payload.positionsUrl, deviceId: payload.deviceId));
    await _store.saveFixedPhone(vehicleName: payload.vehicleName);
    if (!mounted) return;
    setState(() {
      _mode = AppMode.dedicated;
      _fixedVehicleName = payload.vehicleName;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showFixedPhoneDone(context, payload, sending: tc.running);
    });
  }

  /// "Scan the code from the office" on the main screen of a bus phone: after
  /// "replace code" in Office (the old ID stops getting through), or when the
  /// settings are missing or old.
  Future<void> _scanFixedAgain() async {
    final choice = await scanFixedPhoneCode(context, allowHttp: TrackingController.allowHttp, service: _service);
    if (choice is FixedPhoneScanned) await _fixed(choice.payload);
  }

  /// "Advanced": the Buspilot team types the address and ID in the settings.
  Future<void> _dedicated() async {
    // After shifts the settings hold this phone's shift ID and address; a
    // phone fixed in one vehicle needs the vehicle's own.
    await _store.clearFixedPhone();
    _fixedVehicleName = null;
    final tc = widget.trackingController;
    await _tracking.init();
    final config = tc.config;
    if (config != null) {
      final next = dedicatedConfig(config, await _store.deviceId());
      if (next != null) await tc.saveConfig(next);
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
    // The loading screen while tearing down: no screen of the old setup stays usable.
    setState(() => _mode = null);
    await _store.forgetPhoneSecret();
    final c = _shift;
    if (c != null) {
      c.stopPolling();
      await c.messages?.leaving();
      await c.api.signOut();
      c.dispose();
      _shift = null;
      _roadApi = null;
    }
    widget.trackingController.eventAccess = null;
    // A bus screen's own sign-in (the person was only picked).
    if (_busApi != null) {
      // Also on the server (best effort): the bus's sign-in ends with it.
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.global).catchError((_) {});
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.local).catchError((_) {});
      _busApi = null;
    }
    await _store.clearBusScreen();
    await _tracking.stop();
    await _store.setCurrentShiftId(null);
    await _store.forgetOwnName();
    await _store.forgetKeptBookings();
    await _store.clearFixedPhone();
    _fixedVehicleName = null;
    await _store.setMode(AppMode.none);
    _checkVersionAt(_service?.supabaseUrl, _service?.supabaseKey);
    if (mounted) setState(() => _mode = AppMode.none);
  }

  /// Personal or shared, changed on the phone. A registered shared phone
  /// that becomes personal forgets its secret ([SetupStore.save]), so this
  /// asks first: only a new code from the office brings it back.
  Future<void> _phoneKind(PhoneKind kind) async {
    if (kind == PhoneKind.personal && await _store.phoneSecret() != null) {
      if (!mounted || !await confirmPersonalPhone(context)) return;
    }
    final c = _shift;
    if (c == null) return;
    c.setup = c.setup.copyWith(phone: kind);
    await _store.save(c.setup);
    await c.phoneKindChanged();
  }

  Future<void> _openSettings() async {
    final tc = widget.trackingController;
    await _tracking.init();
    final config = tc.config;
    if (config == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(initial: config, onSave: tc.saveConfig, allowHttp: TrackingController.allowHttp, service: _service),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    return UpdateGate(
      // A phone fixed in one bus does not use the project; while loading
      // nothing is known yet.
      check: mode == AppMode.none || mode == AppMode.shifts || mode == AppMode.busScreen ? _update : null,
      shift: mode == AppMode.shifts || mode == AppMode.busScreen ? _shift : null,
      onShown: widget.onLoaded,
      child: _screen(context),
    );
  }

  Widget _screen(BuildContext context) {
    switch (_mode) {
      case null:
        // Loading: the splash's looping symbol and wordmark (under the
        // splash at first, alone after a tap on it), also while setting up
        // again. No spinner.
        return const LoadingSymbol();
      case AppMode.none:
        // The guided first start (vehicle-app#28): welcome and privacy, then
        // connecting the phone. A phone that stays in one bus is set up by
        // the office from the setup screen and gets nothing more.
        if (!_welcomeSeen) {
          return WelcomeFlow(
            onDone: () {
              _store.setWelcomeSeen();
              _store.setPrivacyShownAt(DateTime.now());
              setState(() => _welcomeSeen = true);
            },
          );
        }
        return SetupScreen(
          allowHttp: TrackingController.allowHttp,
          service: _service,
          onSetUp: _setUpFromCode,
          busy: _starting,
          scan: widget.scan,
          // A phone that stays in one bus runs the Traccar SDK; a car
          // screen is set up as a bus screen instead (vehicle-app#154).
          onFixed: carScreen ? null : _fixed,
          onDedicated: carScreen ? null : _dedicated,
          onSignIn: _service == null ? null : _signInFirst,
          onBusScreen: _service == null ? null : _connectBusScreen,
          onReviewSignIn: _reviewSetup == null ? null : _reviewSignIn,
        );
      case AppMode.dedicated:
        return TrackingScreen(controller: widget.trackingController, onSetUpAgain: _setUpAgain, onScanCode: _scanFixedAgain, vehicleName: _fixedVehicleName);
      case AppMode.shifts:
        return _shiftHome(context);
      case AppMode.busScreen:
        return _shiftHome(context, bus: _busApi);
    }
  }
  Widget _shiftHome(BuildContext context, {BusScreenShiftApi? bus}) {
    return ShiftHome(
      key: ObjectKey(_shift),
      controller: _shift!,
      // The position settings and the phone's status are the Traccar
      // SDK's and Android's: not on a car screen.
      // Nor on a bus screen: its tracking ID comes from Office.
      onSettings: carScreen || bus != null ? null : _openSettings,
      onDeviceStatus: carScreen
          ? null
          : () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => DeviceStatusScreen(sending: TrackingSendingSource(widget.trackingController)))),
      onSetUpAgain: _setUpAgain,
      onPhoneKind: bus != null ? null : _phoneKind,
      cardApi: bus != null ? null : _cardApi,
      // The phone check needs the engine's address (the setup's position URL).
      // The same API and connection as the on-the-road screen, made once
      // per setup (vehicle-app#131).
      checkApi: _roadApi?.checkApi,
      // The phone check and the screen lock are Android's (vehicle-app#150).
      phoneChecks: carScreen ? null : DevicePhoneChecks(),
      permissions: carScreen ? const CarScreenPermissions() : const TrackingPermissions(),
      // The on-the-road screen reads the trip from the engine as well.
      roadApi: _roadApi,
      keptTrips: KeptTrips(),
      countPositions: carScreen ? null : DeviceChannel().waitingPositions,
      unsentFixes: carScreen || !Platform.isAndroid ? null : DeviceChannel().waitingFixes,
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
          ? carRoadMap(switch (_tracking) {
              CarScreenTracking(:final position) => position,
              _ => null,
            })
          : null,
      // The intro is for one's own phone.
      intro: bus == null,
      reviewSignIn: bus == null && isReviewSetup(_reviewSetup, _shift!.setup),
      onReady: widget.onLoaded,
      busCrew: bus == null
          ? null
          : (context, menu, {required notOnList}) => BusCrewScreen(
              key: ObjectKey(bus),
              api: bus,
              controller: _shift!,
              vehicleName: _busVehicleName,
              menu: menu,
              notOnList: notOnList,
              onSetUpAgain: _setUpAgain,
            ),
    );
  }
}

/// Supabase's own session storage (the same key as its default), which
/// forgets the stored session when Supabase starts, before it is read.
class _ForgetStoredSession extends SharedPreferencesLocalStorage {
  _ForgetStoredSession(String url) : super(persistSessionKey: sessionKey(url));

  @override
  Future<void> initialize() async {
    await super.initialize();
    await removePersistedSession();
  }
}
