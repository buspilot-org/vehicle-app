import 'package:buspilot_vehicle/src/car/car_screen.dart';
import 'package:buspilot_vehicle/src/l10n/ja_phrases.dart' show wordJoiner;
import 'package:buspilot_vehicle/src/shift/shift_api.dart' show ShiftApiError, ShiftApiException;
import 'package:buspilot_vehicle/src/shift/shift_texts.dart' show apiErrorText;
import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:buspilot_vehicle/src/onboarding/onboarding.dart' show HowItWorksScreen;
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/ui/crew_menu.dart';
import 'package:buspilot_vehicle/src/ui/theme.dart';
import 'package:buspilot_vehicle/src/update/app_version.dart';
import 'package:buspilot_vehicle/src/update/update_gate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// The server's builds for the "What's new" dot: min 1, latest as set.
class _Policy implements AppVersionPolicy {
  _Policy(this.latest);

  final int latest;

  @override
  Future<PolicyBuilds?> builds({required String app, required String platform}) async => (minBuild: 1, latestBuild: latest);

  @override
  void close() {}
}

/// The ⋮ menu of the sign-in, check-in and shift screens (vehicle-app#86,
/// #80): grouped, an icon for each entry, the shared phone lined up.
void main() {
  late FakeShiftApi api;
  late ShiftController controller;
  late List<String> called;
  late List<Uri> opened;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi();
    called = [];
    opened = [];
  });

  Future<void> pumpHome(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    ThemeMode themeMode = ThemeMode.light,
    bool review = false,
    PhoneKind phone = PhoneKind.personal,
    int? latestBuild,
    bool pageOpens = true,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = ShiftController(
      api: api,
      store: SetupStore(),
      setup: testSetup.copyWith(phone: phone),
      tracking: FakeTracking(),
      clock: () => DateTime(2026, 11, 30, 7),
    );
    addTearDown(controller.dispose);
    // With a latest build: the update gate as in the app; this build is 8.
    final check = latestBuild == null ? null : UpdateCheck(policy: _Policy(latestBuild), buildNumber: () async => 8, platform: 'android');
    if (check != null) addTearDown(check.dispose);
    Widget gate(Widget home) => check == null ? home : UpdateGate(check: check, shift: controller, openStore: () async => true, child: home);
    await tester.pumpWidget(
      localizedApp(
        gate(ShiftHome(
          controller: controller,
          openPage: (uri) async {
            opened.add(uri);
            return pageOpens;
          },
          permissions: const GrantedPermissions(),
          reviewSignIn: review,
          onSettings: () => called.add('settings'),
          onDeviceStatus: () => called.add('device status'),
          onSetUpAgain: () => called.add('set up again'),
          onPhoneKind: (kind) async {
            called.add('phone ${kind.name}');
            controller.setup = controller.setup.copyWith(phone: kind);
          },
        )),
        locale: locale,
        themeMode: themeMode,
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
  }

  /// The menu as it reads from top to bottom: labels, with '—' for a divider.
  List<String> menuLines(WidgetTester tester) {
    final lines = <String>[];
    for (final w in tester.widgetList(find.byWidgetPredicate((w) => w is PopupMenuItem || w is PopupMenuDivider))) {
      if (w is PopupMenuDivider) {
        lines.add('—');
      } else {
        final row = (w as PopupMenuItem).child! as CrewMenuRow;
        lines.add(row.entry.label);
      }
    }
    return lines;
  }

  Map<String, IconData> menuIcons(WidgetTester tester) => {
    for (final row in tester.widgetList<CrewMenuRow>(find.byType(CrewMenuRow))) row.entry.label: row.entry.icon,
  };

  group('entries and groups', () {
    testWidgets('check-in: help, then settings and status, then what changes something; set up again last', (tester) async {
      await pumpHome(tester);
      await openMenu(tester);
      expect(menuLines(tester), [
        'How it works',
        "What's new",
        'Licences',
        '—',
        'Settings',
        'Device status',
        'Shared device',
        '—',
        'Your name',
        'Sign out',
        'Set up again',
      ]);
    });

    testWidgets('in Japanese', (tester) async {
      await pumpHome(tester, locale: const Locale('ja'));
      await openMenu(tester);
      expect(menuLines(tester).map((s) => s.replaceAll(wordJoiner, '')), [
        '使い方',
        '更新情報',
        'ライセンス',
        '—',
        '設定',
        '端末の状態',
        '共用の端末',
        '—',
        'あなたの名前',
        'ログアウト',
        '設定をやり直す',
      ]);
    });

    testWidgets('sign-in screen of the review setup: the review entry with the actions', (tester) async {
      api.user = null;
      await pumpHome(tester, review: true);
      await openMenu(tester);
      expect(menuLines(tester), [
        'How it works',
        "What's new",
        'Licences',
        '—',
        'Settings',
        'Device status',
        'Shared device',
        '—',
        'Sign in for app review',
        'Set up again',
      ]);
    });

    testWidgets('during a shift: no settings, no shared phone, no actions, and no divider left alone', (tester) async {
      await pumpHome(tester);
      await tester.tap(findText('Bus 2').first);
      await tester.pumpAndSettle();
      expect(controller.phase, ShiftPhase.inShift);
      await openMenu(tester);
      expect(menuLines(tester), ['How it works', 'Licences', '—', 'Device status']);
    });
  });

  testWidgets('an icon for each entry, next to its label', (tester) async {
    await pumpHome(tester);
    await openMenu(tester);
    expect(menuIcons(tester), {
      'How it works': Icons.help_outline,
      "What's new": Icons.new_releases_outlined,
      'Licences': Icons.info_outline,
      'Settings': Icons.settings,
      'Device status': Icons.battery_std,
      'Shared device': Icons.people,
      'Your name': Icons.badge_outlined,
      'Sign out': Icons.logout,
      'Set up again': Icons.restart_alt,
    });
    // The icon and the label are on one line.
    for (final label in ['How it works', 'Set up again']) {
      final row = find.ancestor(of: find.text(label), matching: find.byType(CrewMenuRow));
      expect(find.descendant(of: row, matching: find.byType(Icon)), findsOneWidget);
    }
  });

  testWidgets('entries are big enough for gloves', (tester) async {
    await pumpHome(tester);
    await openMenu(tester);
    final items = find.byWidgetPredicate((w) => w is PopupMenuItem).evaluate().toList();
    expect(items, hasLength(9));
    for (final item in items) {
      expect(item.size!.height, greaterThanOrEqualTo(tapTarget));
    }
    for (final label in ['How it works', 'Shared device', 'Set up again']) {
      final item = find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is PopupMenuItem));
      expect(tester.getSize(item).height, greaterThanOrEqualTo(tapTarget));
    }
  });

  group("what's new (vehicle-app#104)", () {
    testWidgets('opens the Crew release notes in English', (tester) async {
      await pumpHome(tester);
      await openMenu(tester);
      await tester.tap(find.text("What's new"));
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse('https://buspilot.org/en/updates/crew')]);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('and in Japanese', (tester) async {
      await pumpHome(tester, locale: const Locale('ja'));
      await openMenu(tester);
      await tester.tap(findText('更新情報'));
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse('https://buspilot.org/updates/crew')]);
    });

    testWidgets('other languages get the English page', (tester) async {
      await pumpHome(tester, locale: const Locale('fr'));
      await openMenu(tester);
      await tester.tap(find.text("What's new"));
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse('https://buspilot.org/en/updates/crew')]);
    });

    testWidgets('on the sign-in screen too, with the dot', (tester) async {
      api.user = null;
      await pumpHome(tester, latestBuild: 9);
      expect(controller.phase, ShiftPhase.signedOut);
      expect(find.byKey(const Key('menu-dot')), findsOneWidget);
      await openMenu(tester);
      expect(find.text("What's new"), findsOneWidget);
    });

    testWidgets('⋮ keeps its tooltip with the dot', (tester) async {
      await pumpHome(tester, latestBuild: 9);
      expect(find.byTooltip('Menu'), findsOneWidget);
    });

    testWidgets('says so calmly when the page did not open', (tester) async {
      await pumpHome(tester, pageOpens: false);
      await openMenu(tester);
      await tester.tap(find.text("What's new"));
      await tester.pumpAndSettle();
      expect(find.text('The page did not open. Please try again later.'), findsOneWidget);
    });

    testWidgets('no dot when this is the newest build', (tester) async {
      await pumpHome(tester, latestBuild: 8);
      expect(find.byType(MenuDot), findsNothing);
      await openMenu(tester);
      expect(find.text("What's new"), findsOneWidget);
      expect(find.byType(MenuDot), findsNothing);
    });

    testWidgets('a small dot before a shift when a newer build is in the store', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpHome(tester, latestBuild: 9);
      expect(controller.phase, ShiftPhase.checkIn);
      // On ⋮, small and silent: the entry inside says what it is.
      expect(find.byKey(const Key('menu-dot')), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('menu-dot'))), const Size(8, 8));
      await openMenu(tester);
      final row = find.ancestor(of: find.text("What's new"), matching: find.byType(CrewMenuRow));
      expect(find.descendant(of: row, matching: find.byType(MenuDot)), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('A new version is available')), findsOneWidget);
      // On ⋮ and on that entry only.
      expect(find.byType(MenuDot), findsNWidgets(2));
      semantics.dispose();
    });

    testWidgets('nothing during a shift: no entry, no dot', (tester) async {
      await pumpHome(tester, latestBuild: 9);
      await tester.tap(findText('Bus 2').first);
      await tester.pumpAndSettle();
      expect(controller.phase, ShiftPhase.inShift);
      expect(find.byType(MenuDot), findsNothing);
      await openMenu(tester);
      expect(find.text("What's new"), findsNothing);
      expect(find.byType(MenuDot), findsNothing);
    });

    testWidgets('nothing while positions still go out after a shift', (tester) async {
      await pumpHome(tester, latestBuild: 9);
      expect(find.byKey(const Key('menu-dot')), findsOneWidget);
      final tracking = controller.tracking as FakeTracking;
      tracking.running = true;
      (tracking.changes as ChangeNotifier).notifyListeners();
      await tester.pumpAndSettle();
      expect(controller.phase, ShiftPhase.checkIn);
      expect(find.byType(MenuDot), findsNothing);
      await openMenu(tester);
      expect(find.text("What's new"), findsNothing);
    });
  });

  group('car screen (vehicle-app#150)', () {
    setUp(() => carScreenOverride = true);
    tearDown(() => carScreenOverride = false);

    testWidgets('no joining by code: there is no camera', (tester) async {
      await pumpHome(tester);
      expect(controller.phase, ShiftPhase.checkIn);
      expect(findText('Bus 2'), findsWidgets);
      expect(find.byIcon(Icons.qr_code_scanner), findsNothing);
    });

    testWidgets('in a shift: the location from the car is shared; when the car sends none, said calmly, nothing to fix', (tester) async {
      await pumpHome(tester);
      await tester.tap(findText('Bus 2').first);
      await tester.pumpAndSettle();
      expect(controller.phase, ShiftPhase.inShift);
      expect(controller.tracksShift, isTrue);
      expect(findText('The bus location from the car is shared.'), findsOneWidget);
      final tracking = controller.tracking as FakeTracking;
      tracking.running = false;
      (tracking.changes as ChangeNotifier).notifyListeners();
      await tester.pumpAndSettle();
      expect(findText('The car is not sending its location right now. It is shared again as soon as the car sends it.'), findsOneWidget);
      expect(findText('Fix'), findsNothing);
    });

    test('sign-in that wants a captcha: ask the office, no update advice', () async {
      final l = await AppLocalizations.delegate.load(const Locale('en'));
      final text = apiErrorText(l, const ShiftApiException(ShiftApiError.captchaNotSetUp));
      expect(text, contains('this screen'));
      expect(text, isNot(contains('update')));
    });
  });

  group('shared phone (vehicle-app#80)', () {
    testWidgets('lined up with the other entries, a check box at the end showing its state', (tester) async {
      await pumpHome(tester);
      await openMenu(tester);
      double iconLeft(String label) => tester
          .getTopLeft(
            find
                .descendant(
                  of: find.ancestor(of: find.text(label), matching: find.byType(CrewMenuRow)),
                  matching: find.byType(Icon),
                )
                .first,
          )
          .dx;
      expect(iconLeft('Shared device'), iconLeft('Settings'));
      expect(tester.getTopLeft(find.text('Shared device')).dx, tester.getTopLeft(find.text('Settings')).dx);
      expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
      expect(find.byIcon(Icons.check_box), findsNothing);
      expect(find.byWidgetPredicate((w) => w is CheckedPopupMenuItem), findsNothing);
    });

    testWidgets('screen readers hear whether it is on', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpHome(tester, phone: PhoneKind.shelf);
      await openMenu(tester);
      expect(find.byIcon(Icons.check_box), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Shared device')),
        matchesSemantics(
          label: 'Shared device',
          isButton: true,
          hasCheckedState: true,
          isChecked: true,
          isEnabled: true,
          hasEnabledState: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('tapping it switches as before', (tester) async {
      await pumpHome(tester);
      await openMenu(tester);
      await tester.tap(find.text('Shared device'));
      await tester.pumpAndSettle();
      expect(called, ['phone shelf']);
      await openMenu(tester);
      expect(find.byIcon(Icons.check_box), findsOneWidget);
      await tester.tap(find.text('Shared device'));
      await tester.pumpAndSettle();
      expect(called, ['phone shelf', 'phone personal']);
    });
  });

  testWidgets('the entries do what they did', (tester) async {
    await pumpHome(tester);
    for (final label in ['Settings', 'Device status', 'Set up again']) {
      await openMenu(tester);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(called, ['settings', 'device status', 'set up again']);
  });

  testWidgets('how it works and the licences open their pages', (tester) async {
    await pumpHome(tester);
    await openMenu(tester);
    await tester.tap(find.text('How it works'));
    await tester.pumpAndSettle();
    expect(find.byType(HowItWorksScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openMenu(tester);
    await tester.tap(find.text('Licences'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });

  testWidgets('sign out signs out', (tester) async {
    await pumpHome(tester);
    await openMenu(tester);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('signOut'));
    expect(controller.phase, ShiftPhase.signedOut);
  });

  testWidgets('the ⋮ button keeps the colour of the app bar icons', (tester) async {
    await pumpHome(tester);
    final icon = find.byIcon(Icons.more_vert);
    final color = tester.widget<RichText>(find.descendant(of: icon, matching: find.byType(RichText))).text.style?.color;
    expect(color, BuspilotColors.light.text);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('styled from the brand tokens (${mode.name})', (tester) async {
      await pumpHome(tester, themeMode: mode);
      await openMenu(tester);
      final bp = mode == ThemeMode.dark ? BuspilotColors.dark : BuspilotColors.light;
      final material = tester.widget<Material>(
        find
            .ancestor(of: find.text('How it works'), matching: find.byWidgetPredicate((w) => w is Material && w.type == MaterialType.card))
            .first,
      );
      expect(material.color, bp.surface);
      final shape = material.shape! as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(cardRadius));
      expect(shape.side.color, bp.border);
      final icon = tester.widget<Icon>(find.byIcon(Icons.help_outline));
      expect(icon.color, bp.primary);
      // Calm: setting up again has the same colour as the rest, no warning red.
      expect(tester.widget<Icon>(find.byIcon(Icons.restart_alt)).color, bp.primary);
    });
  }
}
