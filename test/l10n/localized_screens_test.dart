import 'package:buspilot_vehicle/src/config/config_store.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/l10n/l10n.dart';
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

/// No Traccar SDK or foreground service: settings that are not complete yet.
class _FakeController extends TrackingController {
  _FakeController() : super(store: ConfigStore());

  @override
  Future<void> init() async {
    config = const TrackingConfig(serverUrl: '', deviceId: '12345678');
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

  Future<void> pumpMain(WidgetTester tester, Locale locale) async {
    await tester.pumpWidget(
      localizedApp(
        TrackingScreen(
          controller: _FakeController(),
          permissions: const _FakePermissions(PermissionStatus.granted),
        ),
        locale: locale,
      ),
    );
    await tester.pump();
  }

  testWidgets('main screen in English', (tester) async {
    await pumpMain(tester, const Locale('en'));
    expect(find.text('Tracking is off'), findsOneWidget);
    expect(find.text('Start tracking'), findsOneWidget);
    expect(find.text('Settings incomplete'), findsOneWidget);
    expect(find.text('Tags and device health'), findsOneWidget);
    await tester.pumpWidget(const SizedBox()); // Cancels the log timer.
  });

  testWidgets('main screen in Japanese', (tester) async {
    await pumpMain(tester, const Locale('ja'));
    expect(find.text('位置情報を送信していません'), findsOneWidget);
    expect(find.text('送信を開始'), findsOneWidget);
    expect(find.text('設定が完了していません'), findsOneWidget);
    expect(find.text('タグと端末の状態'), findsOneWidget);
    expect(find.text('Start tracking'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('main screen in German', (tester) async {
    await pumpMain(tester, const Locale('de'));
    expect(find.text('Übertragung ist aus'), findsOneWidget);
    expect(find.text('Übertragung starten'), findsOneWidget);
    expect(find.text('Einstellungen unvollständig'), findsOneWidget);
    expect(find.text('Prüfen Sie die Server-URL und die IDs.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('permission screen in Japanese', (tester) async {
    await tester.pumpWidget(
      localizedApp(
        const PermissionScreen(
          permissions: _FakePermissions(PermissionStatus.denied),
        ),
        locale: const Locale('ja'),
      ),
    );
    await tester.pump();
    expect(find.text('許可'), findsOneWidget);
    expect(find.text('通知'), findsOneWidget);
    expect(find.text('許可する'), findsWidgets);
    await tester.scrollUntilVisible(find.text('手順1〜6が必要です'), 300);
    expect(find.text('手順1〜6が必要です'), findsOneWidget);
  });

  test('the phone language decides texts made without a BuildContext', () {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    final dispatcher = binding.platformDispatcher;
    addTearDown(dispatcher.clearLocalesTestValue);

    dispatcher.localesTestValue = const [Locale('ja', 'JP')];
    expect(appL10n(dispatcher).notificationText, '位置情報を送信中です');
    dispatcher.localesTestValue = const [Locale('fr'), Locale('de')];
    expect(appL10n(dispatcher).notificationText, 'Standortübertragung ist an');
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
    final de = lookupAppLocalizations(const Locale('de'));
    expect(tagScanText(de, 'scanning'), 'sucht');
    expect(tagScanText(de, 'busy: Another scan is running'), 'eine andere Suche läuft');
    expect(tagScanText(de, 'error: boom'), 'Suche unterbrochen, neuer Versuch folgt (boom)');
    expect(tagScanText(de, 'somethingNew'), 'somethingNew');
    expect(warningCodeText(de, 'batteryHot'), 'Akku heiß');
  });
}
