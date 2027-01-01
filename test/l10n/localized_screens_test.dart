import 'package:buspilot_vehicle/src/config/config_store.dart';
import 'package:buspilot_vehicle/src/config/settings_screen.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:buspilot_vehicle/src/setup/setup_screen.dart';
import 'package:buspilot_vehicle/src/tracking/permission_screen.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_controller.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/ja_text.dart';

/// No Traccar SDK or foreground service: settings that are not complete yet.
class _FakeController extends TrackingController {
  _FakeController([this._initial = const TrackingConfig(serverUrl: '', deviceId: '12345678')])
    : super(store: ConfigStore());

  final TrackingConfig _initial;

  @override
  Future<void> init() async {
    config = _initial;
    notifyListeners();
  }

  @override
  Future<void> resumeIfEnabled() async {}

  @override
  Future<void> refreshLogs() async {}
}

class _FakePermissions extends TrackingPermissions {
  const _FakePermissions(this.status);

  final PermissionStatus status;

  @override
  Future<PermissionState> check() async => PermissionState(
    notifications: status,
    location: status,
    locationAlways: status,
    activityRecognition: status,
    locationServiceOn: status.isGranted,
    batteryOptimizationOff: status.isGranted,
    bluetooth: status,
  );
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  Future<void> pumpMain(WidgetTester tester, Locale locale, [TrackingConfig? config]) async {
    await tester.pumpWidget(
      localizedApp(
        TrackingScreen(
          controller: config == null ? _FakeController() : _FakeController(config),
          permissions: const _FakePermissions(PermissionStatus.granted),
        ),
        locale: locale,
      ),
    );
    await tester.pump();
  }

  testWidgets('main screen in English', (tester) async {
    await pumpMain(tester, const Locale('en'));
    expect(findText('Tracking is off'), findsOneWidget);
    expect(findText('Start tracking'), findsOneWidget);
    expect(findText('Settings incomplete'), findsOneWidget);
    expect(findText('Tags and device health'), findsOneWidget);
    await tester.pumpWidget(const SizedBox()); // Cancels the log timer.
  });

  testWidgets('main screen in Japanese', (tester) async {
    await pumpMain(tester, const Locale('ja'));
    expect(findText('位置情報を送信していません'), findsOneWidget);
    expect(findText('送信を開始'), findsOneWidget);
    expect(findText('設定が完了していません'), findsOneWidget);
    expect(findText('タグと端末の状態'), findsOneWidget);
    expect(findText('Start tracking'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dedicated phone set up for the old Traccar server: calm card', (tester) async {
    await pumpMain(tester, const Locale('ja'), const TrackingConfig(serverUrl: 'https://traccar.example.org:5055', deviceId: '12345678'));
    expect(findText('設定の更新が必要です'), findsOneWidget);
    expect(findText('設定が完了していません'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dedicated phone set up for the engine: no card', (tester) async {
    await pumpMain(
      tester,
      const Locale('en'),
      TrackingConfig(serverUrl: 'https://engine.example.org/v1/positions', deviceId: generateDeviceId()),
    );
    expect(findText('Settings need an update'), findsNothing);
    expect(findText('Settings incomplete'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('engine address with a short ID: incomplete, not silently lost', (tester) async {
    await pumpMain(tester, const Locale('en'), const TrackingConfig(serverUrl: 'https://engine.example.org/v1/positions', deviceId: '12345678'));
    expect(findText('Settings incomplete'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('settings: old address is a hint, a short ID with the engine address an error', (tester) async {
    TrackingConfig? saved;
    await tester.pumpWidget(
      localizedApp(
        SettingsScreen(
          initial: const TrackingConfig(serverUrl: 'https://traccar.example.org:5055', deviceId: '12345678'),
          onSave: (c) async => saved = c,
          allowHttp: false,
        ),
        locale: const Locale('en'),
      ),
    );
    expect(findText('This looks like the previous address. Buspilot addresses end in /v1/positions.'), findsOneWidget);
    const short = 'This ID is too short for Buspilot. Make a new ID and enter it in Buspilot Office for this bus.';
    expect(findText(short), findsOneWidget); // hint while the old address works
    // The address and the ID are locked until a press and hold (vehicle-app#163).
    await tester.longPress(find.byKey(const Key('settings-unlock')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Show'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'https://engine.example.org/v1/positions');
    await tester.pump();
    expect(findText('Where this device sends the bus position'), findsOneWidget);
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(findText('Save'), 300, scrollable: list);
    await tester.tap(findText('Save'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    await tester.scrollUntilVisible(findText(short), -300, scrollable: list);
    expect(findText(short), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('New random ID'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('New random ID'));
    await tester.pump();
    await tester.scrollUntilVisible(findText('Save'), 300, scrollable: list);
    await tester.tap(findText('Save'));
    await tester.pumpAndSettle();
    expect(saved?.deviceId, matches(RegExp(r'^bpv-[0-9a-f]{32}$')));
  });

  testWidgets('permission screen in Japanese', (tester) async {
    await tester.pumpWidget(
      localizedApp(
        const PermissionScreen(
          permissions: _FakePermissions(PermissionStatus.denied),
        ),
        locale: const Locale('ja'),
        branded: true,
      ),
    );
    await tester.pump();
    expect(findText('許可'), findsOneWidget);
    // Says what is sent, not "no personal data" (vehicle-app#42).
    expect(findTextContaining('送るのは、バスの場所・速度・向きと、端末の電池の残りです。'), findsOneWidget);
    expect(findTextContaining('個人情報'), findsNothing);
    expect(findText('通知'), findsOneWidget);
    expect(findText('許可する'), findsWidgets);
    await tester.scrollUntilVisible(findText('手順1〜6が必要です'), 300);
    expect(findText('手順1〜6が必要です'), findsOneWidget);
  });

  for (final (locale, signIn, position) in const [
    (Locale('ja'), 'ログイン用のアドレス', 'バスの位置の送り先アドレス'),
    (Locale('en'), 'Address for sign-in', 'Address for the bus location'),
  ]) {
    testWidgets('setting up by hand: the two addresses say what they are for (${locale.languageCode})', (tester) async {
      await tester.pumpWidget(localizedApp(ManualSetupScreen(service: null, allowHttp: false, onSetUp: (_) async {}), locale: locale, branded: true));
      await tester.pump();
      expect(findText(signIn), findsOneWidget);
      expect(findText(position), findsOneWidget);
    });
  }

  test('the phone language decides texts made without a BuildContext', () {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    final dispatcher = binding.platformDispatcher;
    addTearDown(dispatcher.clearLocalesTestValue);

    dispatcher.localesTestValue = const [Locale('ja', 'JP')];
    expect(appL10n(dispatcher).notificationText, '位置情報を送信中です');
    dispatcher.localesTestValue = const [Locale('fr'), Locale('ja')];
    expect(appL10n(dispatcher).notificationText, '位置情報を送信中です');
    // German is not shipped in the first release: English.
    dispatcher.localesTestValue = const [Locale('de')];
    expect(appL10n(dispatcher).notificationText, 'Tracking is on');
    dispatcher.localesTestValue = const [Locale('fr')];
    expect(appL10n(dispatcher).notificationText, 'Tracking is on');
  });

  test('the UI and the background texts pick the same language', () {
    // MaterialApp gets all preferred locales (localeListResolutionCallback),
    // as appL10n() does: a phone set to [fr, ja] shows Japanese in both.
    expect(resolveAppLocales(const [Locale('fr'), Locale('ja')]), const Locale('ja'));
    expect(resolveAppLocales(const [Locale('fr')]), const Locale('en'));
    expect(resolveAppLocales(null), const Locale('en'));
  });

  test('validators use the form language', () {
    final ja = lookupAppLocalizations(const Locale('ja'));
    expect(validateDeviceId('', l10n: ja), 'デバイスIDを入力してください。');
    expect(validateInterval(0), 'Enter 1 to 3600 seconds.');
  });

  test('scanner states and warning codes are shown in the UI language', () {
    final ja = lookupAppLocalizations(const Locale('ja'));
    expect(tagScanText(ja, 'scanning'), '検出中');
    expect(tagScanText(ja, 'busy: Another scan is running'), '別の検出が動作中です');
    expect(tagScanText(ja, 'error: boom'), '検出を再試行しています (boom)');
    expect(tagScanText(ja, 'somethingNew'), 'somethingNew');
    expect(warningCodeText(ja, 'batteryHot'), 'バッテリー高温');
  });
}
