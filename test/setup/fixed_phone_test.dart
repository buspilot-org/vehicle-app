import 'dart:convert';

import 'package:buspilot_vehicle/src/config/settings_screen.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/setup/fixed_phone_payload.dart';
import 'package:buspilot_vehicle/src/setup/fixed_phone_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/ja_text.dart';

const _id = 'bpv-0123456789abcdef0123456789abcdef';
const _op = '6f1c2d3e-4a5b-4c6d-8e7f-001122334455';

Map<String, Object?> _fixed([Map<String, Object?> extra = const {}]) => {
  't': 'buspilot-fixed',
  'v': 1,
  'positionsUrl': 'https://engine.example.org/v1/positions',
  'deviceId': _id,
  'vehicleName': '2号車',
  'operatorName': 'さくら幼稚園',
  ...extra,
};

final _shiftCode = jsonEncode({
  't': 'buspilot-setup',
  'v': 1,
  'supabaseUrl': 'https://abc.supabase.co',
  'supabaseKey': 'sb_publishable_abc123',
  'traccarUrl': 'https://engine.example.org/v1/positions',
  'operatorId': _op,
  'operatorName': 'さくら幼稚園',
});

SetupError? _errorOf(Object code, {bool allowHttp = false}) {
  try {
    FixedPhonePayload.parse(code is String ? code : jsonEncode(code), allowHttp: allowHttp);
    return null;
  } on SetupException catch (e) {
    return e.error;
  }
}

void main() {
  group('FixedPhonePayload', () {
    test('parses a v1 code', () {
      final p = FixedPhonePayload.parse(jsonEncode(_fixed({'vehicleName': ' 2号車 ', 'future': true})), allowHttp: false);
      expect(p.positionsUrl, 'https://engine.example.org/v1/positions');
      expect(p.deviceId, _id);
      expect(p.vehicleName, '2号車');
      expect(p.operatorName, 'さくら幼稚園');
      expect(FixedPhonePayload.parse(p.encode(), allowHttp: false).deviceId, _id);
    });

    test('names are optional and capped', () {
      final p = FixedPhonePayload.parse(jsonEncode(_fixed({'vehicleName': '', 'operatorName': 'あ' * 120})), allowHttp: false);
      expect(p.vehicleName, isNull);
      expect(p.operatorName!.runes.length, 100);
    });

    test('tells the operator\'s setup code apart', () {
      expect(_errorOf(_shiftCode), SetupError.shiftCode);
      expect(FixedPhonePayload.isFixedCode(jsonEncode(_fixed())), isTrue);
      expect(FixedPhonePayload.isFixedCode(_shiftCode), isFalse);
      expect(FixedPhonePayload.isFixedCode('not json'), isFalse);
    });

    test('refuses other codes, newer versions and bad values', () {
      expect(_errorOf('https://example.org'), SetupError.notSetupCode);
      expect(_errorOf({'t': 'other'}), SetupError.notSetupCode);
      expect(_errorOf(_fixed({'v': 2})), SetupError.newerVersion);
      expect(_errorOf(_fixed({'v': '1'})), SetupError.invalidValue);
      expect(_errorOf(_fixed({'positionsUrl': 'engine'})), SetupError.invalidValue);
      expect(_errorOf(_fixed({'positionsUrl': 'http://engine.example.org/v1/positions'})), SetupError.insecureUrl);
      expect(_errorOf(_fixed({'positionsUrl': 'http://10.0.2.2:8787/v1/positions'}), allowHttp: true), isNull);
      // The engine ignores IDs under 16 characters.
      expect(_errorOf(_fixed({'deviceId': '23273424'})), SetupError.invalidValue);
      expect(_errorOf(_fixed({'deviceId': 'bpv-0123 456789abcdef0123456789'})), SetupError.invalidValue);
      expect(_errorOf(_fixed({'deviceId': null})), SetupError.invalidValue);
      // Only what the settings accept, so a scanned code never asks to be scanned again.
      expect(_errorOf(_fixed({'deviceId': 'veh:0123456789abcdef'})), SetupError.invalidValue);
      expect(_errorOf(_fixed({'positionsUrl': 'https://engine.example.org/'})), SetupError.invalidValue);
    });
  });

  group('SetupStore: a phone that stays in one bus', () {
    setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

    test('keeps the bus name, sets the mode, forgets on clear', () async {
      final store = SetupStore();
      await store.saveFixedPhone(vehicleName: '2号車');
      expect(await store.mode(), AppMode.dedicated);
      expect(await store.fixedVehicleName(), '2号車');
      await store.saveFixedPhone(vehicleName: '3号車');
      expect(await store.fixedVehicleName(), '3号車');
      await store.clearFixedPhone();
      expect(await store.fixedVehicleName(), isNull);
      await store.saveFixedPhone(vehicleName: '2号車');
      await store.clear();
      expect(await store.fixedVehicleName(), isNull);
    });

    test('no operator name kept from the code (vehicle-app#108): an old one goes', () async {
      final prefs = SharedPreferencesAsync();
      await prefs.setString('setup.fixedOperatorName', 'Old school name');
      await SetupStore().saveFixedPhone(vehicleName: '2号車');
      expect(await prefs.getString('setup.fixedOperatorName'), isNull);
    });
  });

  group('setup screen: phone that stays in one bus', () {
    Future<({List<FixedPhonePayload> fixed, List<SetupPayload> shifts, List<int> manual})> pump(
      WidgetTester tester,
      List<String?> scans, {
      Locale locale = const Locale('en'),
    }) async {
      final fixed = <FixedPhonePayload>[];
      final shifts = <SetupPayload>[];
      final manual = <int>[];
      var i = 0;
      // Tall enough for the whole setup screen ("Use without sign-in" is last).
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        localizedApp(
          SetupScreen(
            service: null,
            allowHttp: false,
            onSetUp: (p) async => shifts.add(p),
            onFixed: (p) async => fixed.add(p),
            onDedicated: () async => manual.add(1),
            scan: (_) async => scans[i++],
          ),
          locale: locale,
          branded: true,
        ),
      );
      return (fixed: fixed, shifts: shifts, manual: manual);
    }

    testWidgets('"Use without sign-in" → scan the bus\'s code: set up in one step', (tester) async {
      final r = await pump(tester, [jsonEncode(_fixed())]);
      await tester.tap(find.byKey(const Key('setup-dedicated')));
      await tester.pumpAndSettle();
      expect(findText('Scan the code from the office'), findsOneWidget);
      await tester.tap(find.byKey(const Key('fixed-scan')));
      await tester.pumpAndSettle();
      expect(r.fixed.single.deviceId, _id);
      expect(r.fixed.single.vehicleName, '2号車');
      expect(find.byType(FixedPhoneSetupScreen), findsNothing, reason: 'back on the first screen; the app switches modes');
    });

    testWidgets('the operator\'s setup code there: a friendly hint, and sign-in on request', (tester) async {
      final r = await pump(tester, [_shiftCode, _shiftCode]);
      await tester.tap(find.byKey(const Key('setup-dedicated')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fixed-scan')));
      await tester.pumpAndSettle();
      expect(findText('This code is for phones where staff sign in'), findsOneWidget);
      await tester.tap(findText('Close'));
      await tester.pumpAndSettle();
      expect(r.fixed, isEmpty);
      expect(find.byType(FixedPhoneSetupScreen), findsOneWidget, reason: 'stays, to scan the right code');

      await tester.tap(find.byKey(const Key('fixed-scan')));
      await tester.pumpAndSettle();
      await tester.tap(findText('Use with sign-in instead'));
      await tester.pumpAndSettle();
      // The usual confirmation of the sign-in setup.
      await tester.tap(findWidgetWithText(FilledButton, 'Set up'));
      await tester.pumpAndSettle();
      expect(r.shifts.single.operatorId, _op);
      expect(r.fixed, isEmpty);
    });

    testWidgets('a wrong code there says why and changes nothing', (tester) async {
      final r = await pump(tester, ['hello']);
      await tester.tap(find.byKey(const Key('setup-dedicated')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fixed-scan')));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(r.fixed, isEmpty);
    });

    testWidgets('Advanced → enter by hand', (tester) async {
      final r = await pump(tester, []);
      await tester.tap(find.byKey(const Key('setup-dedicated')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fixed-advanced')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fixed-manual')));
      await tester.pumpAndSettle();
      expect(r.manual, [1]);
    });

    testWidgets('the bus\'s code also works with the main scan button', (tester) async {
      final r = await pump(tester, [jsonEncode(_fixed())]);
      await tester.tap(find.byIcon(Icons.qr_code_scanner));
      await tester.pumpAndSettle();
      expect(r.fixed.single.deviceId, _id);
      expect(r.shifts, isEmpty);
    });

    testWidgets('Japanese first: the done message names the bus', (tester) async {
      await tester.pumpWidget(
        localizedApp(
          Builder(
            builder: (c) =>
                TextButton(onPressed: () => showFixedPhoneDone(c, FixedPhonePayload.parse(jsonEncode(_fixed()), allowHttp: false)), child: const Text('go')),
          ),
          locale: const Locale('ja'),
          branded: true,
        ),
      );
      await tester.tap(findText('go'));
      await tester.pumpAndSettle();
      expect(findTextContaining('このスマートフォンは 2号車 のスマートフォンになりました。'), findsOneWidget);
    });
  });

  group('settings screen: nothing typed gets lost', () {
    const config = TrackingConfig(serverUrl: 'https://engine.example.org/v1/positions', deviceId: _id);

    Future<List<TrackingConfig>> pump(WidgetTester tester, TrackingConfig initial, {bool scanHint = false, Future<void> Function(TrackingConfig)? onSave}) async {
      final saved = <TrackingConfig>[];
      await tester.pumpWidget(
        localizedApp(
          Builder(
            builder: (c) => TextButton(
              onPressed: () => Navigator.of(c).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsScreen(initial: initial, onSave: onSave ?? (v) async => saved.add(v), allowHttp: false, scanHint: scanHint),
                ),
              ),
              child: const Text('open'),
            ),
          ),
          branded: true,
        ),
      );
      await tester.tap(findText('open'));
      await tester.pumpAndSettle();
      return saved;
    }

    testWidgets('Save is visible without scrolling', (tester) async {
      await pump(tester, config);
      final save = find.byKey(const Key('settings-save'));
      expect(save, findsOneWidget);
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(tester.view.physicalSize.height / tester.view.devicePixelRatio));
      expect(save.hitTestable(), findsOneWidget);
    });

    testWidgets('leaving with a change asks; Save keeps it', (tester) async {
      final saved = await pump(tester, config);
      await tester.enterText(findWidgetWithText(TextFormField, 'Interval (seconds)').first, '15');
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(findText('Save the changes?'), findsOneWidget);
      await tester.tap(findWidgetWithText(FilledButton, 'Save').last);
      await tester.pumpAndSettle();
      expect(saved.single.intervalSeconds, 15);
      expect(find.byType(SettingsScreen), findsNothing);
    });

    testWidgets('leaving with a change: "Don\'t save" leaves', (tester) async {
      final saved = await pump(tester, config);
      await tester.enterText(findWidgetWithText(TextFormField, 'Interval (seconds)').first, '15');
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(findText("Don't save"));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);
      expect(find.byType(SettingsScreen), findsNothing);
    });

    testWidgets('leaving without a change does not ask', (tester) async {
      await pump(tester, config);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsNothing);
    });

    testWidgets('missing address and ID: "scan the code from the office again"', (tester) async {
      final saved = await pump(tester, const TrackingConfig(serverUrl: '', deviceId: ''), scanHint: true);
      await tester.tap(find.byKey(const Key('settings-save')));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);
      expect(findText('Missing. Scan the code from the office again.'), findsNWidgets(2));
      expect(findText('Some entries are missing or not right. They are marked in red.'), findsOneWidget);
    });

    testWidgets('missing values outside a bus phone just ask to enter them', (tester) async {
      await pump(tester, const TrackingConfig(serverUrl: '', deviceId: ''));
      await tester.tap(find.byKey(const Key('settings-save')));
      await tester.pumpAndSettle();
      expect(findText('Missing. Scan the code from the office again.'), findsNothing);
      expect(findText('Enter the Buspilot address.'), findsOneWidget);
    });

    testWidgets('a failed save says so and keeps the screen', (tester) async {
      await pump(tester, config, onSave: (_) async => throw Exception('disk full'));
      await tester.tap(find.byKey(const Key('settings-save')));
      await tester.pumpAndSettle();
      expect(findText('The settings could not be saved. Please try again.'), findsOneWidget);
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('the GPS pause switch counts as a change', (tester) async {
      await pump(tester, config);
      await tester.ensureVisible(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(findText('Save the changes?'), findsOneWidget);
    });
  });
}
