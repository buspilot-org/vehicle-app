import 'dart:async' show unawaited;
import 'dart:io' show Platform;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'car_auto/car_trip.dart';
import 'car/car_screen.dart';
import 'car/car_tracking.dart';
import 'l10n/l10n.dart' show appL10n;
import 'messages/crew_messages.dart';
import 'messages/messages_api.dart';
import 'messages/push_service.dart';
import 'device/car_shown.dart';
import 'check/system_check.dart';
import 'check/system_check_api.dart';
import 'device/device_channel.dart';
import 'recording/recording_api.dart';
import 'road/kept_trip.dart';
import 'road/road_api.dart';
import 'setup/review_setup.dart';
import 'setup/service_config.dart';
import 'setup/session_client.dart';
import 'setup/session_storage.dart';
import 'setup/setup_payload.dart';
import 'setup/setup_store.dart';
import 'shift/checklist_photos.dart';
import 'shift/bus_screen_api.dart';
import 'shift/shift_api.dart';
import 'shift/shift_controller.dart';
import 'shift/shift_stream.dart';
import 'map/map_theme.dart';
import 'shift/shift_tracking.dart';
import 'shift/staff_card.dart';
import 'tracking/shift_watch.dart';
import 'tracking/tracking_controller.dart';
import 'update/app_version.dart';
import 'shift/shift_trip.dart';
import 'test_drive/test_drives.dart';

/// How this phone is set up, who is signed in, their shift and its trip.
/// One for the app's whole run and not a widget: the car's screen needs it
/// also when the phone's was never open (vehicle-app#254).
class AppSession extends ChangeNotifier {
  AppSession({required this.trackingController, SetupStore? store, this.updateCheck}) : store = store ?? SetupStore();

  final TrackingController trackingController;
  final SetupStore store;

  /// The minimum version check for a Supabase project (vehicle-app#101);
  /// tests give a fake.
  final UpdateCheck Function(String supabaseUrl, String publishableKey)? updateCheck;

  late final ShiftTracking tracking = carScreen ? CarScreenTracking() : TrackingShiftTracking(trackingController);
  final CarShown _carShown = CarShown();

  /// The car's screen shows Crew: the phone's shows the stops then
  /// (vehicle-app#264).
  final CarShown carInFront = CarShown.inFront();

  /// The look of every map, also the one on the car's screen.
  final MapThemeController mapTheme = MapThemeController();

  /// The trip on the car's screen (Android Auto, vehicle-app#255).
  late final CarTripShow? _inCar = Platform.isAndroid && !carScreen ? (CarTripShow(shown: _carShown, theme: mapTheme)..listen()) : null;

  /// Null while loading.
  AppMode? mode;

  /// Whether the welcome and privacy pages were shown on this phone.
  bool welcomeSeen = true;
  ShiftController? shift;

  /// The trip of [shift], for every screen that shows it.
  ShiftTrip? trip;

  /// Recorded drives (vehicle-app#259): Android phones only, which alone give
  /// the app their position without a shift.
  final TestDrives? testDrives = Platform.isAndroid && !carScreen ? TestDrives() : null;

  /// The on-the-road screen's engine calls, made once per setup.
  EngineRoadApi? roadApi;

  /// The staff card sign-in at the setup's service (vehicle-app#204).
  StaffCardApi? cardApi;

  /// The bus of a phone set up with the bus's code.
  String? fixedVehicleName;

  /// A bus screen's calls and its bus's name (vehicle-app#154).
  BusScreenShiftApi? busApi;
  String busVehicleName = '';

  /// Push for notices from the office (vehicle-app#213), started once.
  /// One for the process: a setup that goes and the next one take turns.
  static final CrewPush _push = CrewPush(carScreen ? Future.value(const NoPushService()) : FcmPushService.create());

  /// The Supabase project the client was initialised for (one per process).
  static String? _supabaseFor;

  /// The app review setup of this build (server#64), or null.
  static final SetupPayload? reviewSetup = buildReviewSetup();

  /// The service of this build for "Sign in with email" (vehicle-app#82),
  /// or null: then the first screen offers only the setup code.
  static final ServiceConfig? service = buildService(allowHttp: TrackingController.allowHttp);

  /// Whether this build is still supported by the server this phone uses
  /// (vehicle-app#101): the setup's project, or before setup the service of
  /// this build. Null without one (no check).
  UpdateCheck? update;
  String? _updateFor;

  void checkVersionAt(String? url, String? key) {
    final id = url == null || key == null ? null : '$url $key';
    if (id == _updateFor) return;
    // The gate listens to the old check until the next build.
    final old = update;
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    _updateFor = id;
    update = id == null
        ? null
        : (updateCheck ?? (u, k) => UpdateCheck(policy: RestAppVersionPolicy(supabaseUrl: u, publishableKey: k)))(url!, key!);
  }

  /// Reads how the phone is set up and starts that: with shifts, up to the
  /// person's open shift and its trip. Needs no screen.
  Future<void> load() async {
    var mode = await store.mode();
    if (mode == null) {
      // Phones set up before shifts existed keep running as before.
      final config = await trackingController.store.load();
      if (config.serverUrl.isNotEmpty) {
        mode = AppMode.dedicated;
      } else {
        mode = AppMode.none;
      }
      await store.setMode(mode);
    }
    if (mode == AppMode.dedicated) {
      fixedVehicleName = await store.fixedVehicleName();
    }
    if (mode == AppMode.shifts) {
      final setup = await store.load();
      if (setup == null) {
        mode = AppMode.none;
      } else if (!_setupForThisBuild(setup)) {
        // A setup for another service, saved before vehicle-app#161: not
        // started (no sign-in there, no positions), the phone asks for a
        // code of this build's service. Its host is not contacted.
        await store.setCurrentShiftId(null);
        await store.forgetPhoneSecret();
        await store.setMode(AppMode.none);
        mode = AppMode.none;
      } else {
        await _startShifts(setup);
        // Phones in use before the guided first start (vehicle-app#28): the
        // person signed in now does not get the intro after the update.
        await store.startIntroList(signedIn: Supabase.instance.client.auth.currentUser?.id);
      }
    }
    if (mode == AppMode.busScreen) {
      final setup = await store.load();
      final bus = await store.busScreen();
      if (setup == null || bus == null) {
        // Half a bus screen: nothing of it stays, the session neither.
        await store.clearBusScreen();
        if (setup != null) {
          await supabase(setup.supabaseUrl, setup.supabaseKey, signedOut: true);
        }
        mode = AppMode.none;
      } else {
        await _startBusScreen(setup, deviceId: bus.deviceId, vehicleName: bus.vehicleName);
      }
    }
    if (mode == AppMode.none) {
      // Killed in the middle of a setup: the next one starts clean.
      await store.forgetPhoneSecret();
      welcomeSeen = await store.welcomeSeen();
      checkVersionAt(service?.supabaseUrl, service?.supabaseKey);
    }
    // The setup went without a sign-out: no push of the last person stays.
    if (mode != AppMode.shifts) unawaited(_push.forget());
    enter(mode);
  }

  /// Whether a stored setup may run in this build: any without a service;
  /// with one, only its own (or the review setup, part of the build).
  bool _setupForThisBuild(SetupPayload setup) {
    final s = service;
    return s == null ||
        setup == reviewSetup ||
        s.matches(supabaseUrl: setup.supabaseUrl, positionsUrl: setup.traccarUrl);
  }

  /// The Supabase client for [url] (one project per process: another one
  /// signs out locally and starts again).
  ///
  /// With [signedOut], nobody is signed in afterwards: a session stored on
  /// the phone is forgotten before Supabase reads it. (A sign-out after
  /// `initialize` is not enough: Supabase restores the stored session in the
  /// background and could save it again.)
  Future<SupabaseClient> supabase(String url, String publishableKey, {bool signedOut = false}) async {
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
    checkVersionAt(setup.supabaseUrl, setup.supabaseKey);
    await supabase(setup.supabaseUrl, setup.supabaseKey);
    _dropShift();
    busApi = null;
    final tokens = EngineTokens.of(Supabase.instance.client);
    final engine = trustedEngineBase(setup.traccarUrl, service);
    trackingController.eventAccess = engine.isEmpty
        ? null
        : ({required refresh}) async {
            final token = await tokens.token(refresh: refresh);
            return token == null ? null : (engineUrl: engine, token: token);
          };
    shift = ShiftController(
      api: SupabaseShiftApi(Supabase.instance.client, tokens: tokens),
      store: store,
      setup: setup,
      tracking: tracking,
      photoFiles: DiskPhotoFiles(),
      messages: CrewMessages(
        api: SupabaseMessagesApi(Supabase.instance.client, tokens: tokens),
        operatorId: setup.operatorId,
        push: _push,
      ),
      recordings: SupabaseRecordingApi(Supabase.instance.client, tokens: tokens),
      askShiftOpen: ShiftWatch(setup: store, config: trackingController.store).check,
      shiftFollowed: _shiftFollowed(setup),
      stream: _shiftStream(setup, tokens),
    );
    cardApi = HttpStaffCardApi(supabaseUrl: setup.supabaseUrl, publishableKey: setup.supabaseKey);
    roadApi = trustedEngineBase(setup.traccarUrl, service).isEmpty
        ? null
        : EngineRoadApi(Supabase.instance.client, positionsUrl: setup.traccarUrl, service: service, tokens: tokens);
    _followTrip();
  }

  /// Whether the engine takes the positions of a shift started without
  /// signal (vehicle-app#220); null without an engine.
  Future<bool?> Function(String vehicleId, String shiftId)? _shiftFollowed(SetupPayload setup) =>
      trustedEngineBase(setup.traccarUrl, service).isEmpty
      ? null
      : (vehicleId, shiftId) async => roadApi?.checkApi.shiftFollowed(vehicleId, shiftId);

  /// The engine's stream for the open shift (server#286), on the engine of
  /// this build's service only; null without one. It shares [tokens] with
  /// the road API, so that their refreshes wait for each other
  /// (vehicle-app#135).
  ShiftStream? _shiftStream(SetupPayload setup, EngineTokens tokens) {
    final engine = trustedEngineBase(setup.traccarUrl, service);
    if (engine.isEmpty) return null;
    return EngineShiftStream(engineBase: engine, accessToken: tokens.token);
  }

  /// A bus screen (vehicle-app#154): signed in as its bus; the usual shift
  /// screens run for the person picked from today's crew, with the screen's
  /// own tracking ID.
  Future<void> _startBusScreen(SetupPayload setup, {required String deviceId, required String vehicleName}) async {
    checkVersionAt(setup.supabaseUrl, setup.supabaseKey);
    await supabase(setup.supabaseUrl, setup.supabaseKey);
    _dropShift();
    final tokens = EngineTokens.of(Supabase.instance.client);
    trackingController.eventAccess = null; // a bus screen reports no phone health
    final api = BusScreenShiftApi(Supabase.instance.client, tokens: tokens);
    busApi = api;
    busVehicleName = vehicleName;
    // After a restart during a shift: its person, from the phone's store,
    // so the usual restore (also offline, with its retry) runs for them.
    final owner = await store.currentShiftUser();
    if (owner != null && await store.currentShiftId() != null) api.pick(owner);
    shift = ShiftController(
      api: api,
      store: store,
      setup: setup,
      tracking: tracking,
      photoFiles: DiskPhotoFiles(),
      busScreenDeviceId: deviceId,
      shiftFollowed: _shiftFollowed(setup),
      stream: _shiftStream(setup, tokens),
    );
    roadApi = trustedEngineBase(setup.traccarUrl, service).isEmpty
        ? null
        : EngineRoadApi(Supabase.instance.client, positionsUrl: setup.traccarUrl, service: service, busScreen: true, tokens: tokens);
    _followTrip();
  }

  /// The phone is set up for shifts now.
  Future<void> setUp(SetupPayload setup, {String? phoneSecret}) async {
    await store.save(setup, phoneSecret: phoneSecret);
    // Nobody has signed in yet: everyone gets the intro.
    await store.startIntroList();
    await _startShifts(setup);
    enter(AppMode.shifts);
  }


  /// The phone is a bus's screen now (its sign-in is there already).
  Future<void> setUpBusScreen(SetupPayload setup, {required String deviceId, required String vehicleName}) async {
    await store.saveBusScreen(setup, deviceId: deviceId, vehicleName: vehicleName);
    // Nobody gets the intro on a bus screen; the list starts empty.
    await store.startIntroList();
    await _startBusScreen(setup, deviceId: deviceId, vehicleName: vehicleName);
  }

  /// [m] is the mode now, with all it needs in place.
  void enter(AppMode m) {
    if (_disposed) return;
    mode = m;
    // Not awaited: the screen shows that the shift is loading.
    if (m == AppMode.shifts || m == AppMode.busScreen) unawaited(trip?.start());
    _inCar?.follow(trip, loaded: true, sendsOnly: m == AppMode.dedicated);
    notifyListeners();
  }

  void _followTrip() {
    // The phone's language until its screen says which one it shows.
    final l = appL10n();
    shift!.messages?.setLanguage(l.localeName, l.pushChannelName);
    trip = ShiftTrip(
      controller: shift!,
      roadApi: roadApi,
      keptTrips: KeptTrips(),
      countPositions: carScreen ? null : DeviceChannel().waitingPositions,
      unsentFixes: carScreen || !Platform.isAndroid ? null : DeviceChannel().waitingFixes,
      carShown: _carShown,
    );
  }

  void _dropShift() {
    _inCar?.follow(null, loaded: mode != null);
    trip?.dispose();
    trip = null;
    shift?.dispose();
    shift = null;
  }

  /// Back to the setup screen. Nothing may keep tracking from the old
  /// setup: the dedicated phone's vehicle ID stops, and in shift mode the
  /// shift state is dropped and the person signed out (the menu item is
  /// hidden during a shift, but a lost session or an offline start can
  /// still leave positions running).
  Future<void> forgetSetup() async {
    // The loading screen while tearing down: no screen of the old setup stays usable.
    mode = null;
    unawaited(testDrives?.endNow());
    notifyListeners();
    await store.forgetPhoneSecret();
    final c = shift;
    if (c != null) {
      c.stopPolling();
      await c.messages?.leaving();
      await c.api.signOut();
      _dropShift();
      roadApi = null;
    }
    trackingController.eventAccess = null;
    // A bus screen's own sign-in (the person was only picked).
    if (busApi != null) {
      // Also on the server (best effort): the bus's sign-in ends with it.
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.global).catchError((_) {});
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.local).catchError((_) {});
      busApi = null;
    }
    await store.clearBusScreen();
    await tracking.stop();
    await store.setCurrentShiftId(null);
    await store.forgetOwnName();
    await store.forgetKeptBookings();
    await store.clearFixedPhone();
    fixedVehicleName = null;
    await store.setMode(AppMode.none);
    checkVersionAt(service?.supabaseUrl, service?.supabaseKey);
    enter(AppMode.none);
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _dropShift();
    _inCar?.dispose();
    _carShown.dispose();
    carInFront.dispose();
    testDrives?.dispose();
    update?.dispose();
    super.dispose();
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
