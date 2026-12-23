import 'package:buspilot_vehicle/src/onboarding/intro_pages.dart';
import 'package:buspilot_vehicle/src/onboarding/onboarding.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';
import '../helpers/ja_text.dart';

/// Permissions that are granted one by one as the intro asks for them.
class _StepPermissions extends TrackingPermissions {
  _StepPermissions({this.all = false, this.motionBlocked = false, this.switchOff = false});

  bool all;
  bool motionBlocked;
  bool switchOff;
  bool location = false;
  bool always = false;
  bool motion = false;
  bool notifications = false;
  bool background = false;
  final asked = <String>[];

  PermissionStatus _s(bool v) => all || v ? PermissionStatus.granted : PermissionStatus.denied;

  @override
  Future<PermissionState> check() async => PermissionState(
    notifications: _s(notifications),
    location: _s(location),
    locationAlways: _s(always),
    activityRecognition: motionBlocked ? PermissionStatus.permanentlyDenied : _s(motion),
    locationServiceOn: !switchOff,
    batteryOptimizationOff: all || background,
    bluetooth: PermissionStatus.denied,
  );

  @override
  Future<void> requestLocation() async {
    asked.add('location');
    location = true;
  }

  @override
  Future<void> requestLocationAlways() async {
    asked.add('always');
    always = true;
  }

  @override
  Future<void> requestActivityRecognition() async {
    asked.add('motion');
    motion = true;
  }

  @override
  Future<void> requestNotifications() async {
    asked.add('notifications');
    notifications = true;
  }

  @override
  Future<void> requestBatteryExemption() async {
    asked.add('background');
    background = true;
  }

}

void main() {
  Future<void> tapAction(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('intro-action')));
    await tester.pumpAndSettle();
  }

  testWidgets('welcome, then privacy, then done', (tester) async {
    var done = false;
    await tester.pumpWidget(localizedApp(WelcomeFlow(onDone: () => done = true), branded: true));
    expect(findText('Welcome to Buspilot Crew'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 1 of 2'), findsOneWidget);
    await tapAction(tester);
    expect(findText('Your privacy'), findsOneWidget);
    expect(findTextContaining('only during today'), findsOneWidget);
    expect(done, isFalse);
    await tapAction(tester);
    expect(done, isTrue);
  });

  testWidgets('in Japanese first', (tester) async {
    await tester.pumpWidget(localizedApp(WelcomeFlow(onDone: () {}), locale: const Locale('ja'), branded: true));
    expect(findText('Buspilot Crewへようこそ'), findsOneWidget);
    expect(findText('はじめる'), findsOneWidget);
  });

  testWidgets('after sign-in: greeting, each missing permission on its own page, a normal morning', (tester) async {
    final p = _StepPermissions();
    var done = false;
    await tester.pumpWidget(localizedApp(AfterSignInIntro(name: 'Sato', permissions: p, onDone: () => done = true), branded: true));
    await tester.pumpAndSettle();
    expect(findText('Welcome, Sato'), findsOneWidget);
    await tapAction(tester);

    // Location: first "while using", then "all the time", then on.
    expect(find.byKey(const ValueKey('intro-permission-location')), findsOneWidget);
    await tapAction(tester);
    await tapAction(tester);
    expect(p.asked, ['location', 'always']);
    expect(findText('Allowed. Thank you.'), findsOneWidget);
    await tapAction(tester);

    // Movement: left for later.
    expect(find.byKey(const ValueKey('intro-permission-motion')), findsOneWidget);
    await tester.tap(find.byKey(const Key('intro-secondary')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('intro-permission-notifications')), findsOneWidget);
    await tapAction(tester);
    await tapAction(tester);
    expect(find.byKey(const ValueKey('intro-permission-background')), findsOneWidget);
    await tapAction(tester);
    await tapAction(tester);

    expect(findText('How a drive goes'), findsOneWidget);
    expect(p.asked, ['location', 'always', 'notifications', 'background']);
    expect(done, isFalse);
    await tapAction(tester);
    expect(done, isTrue);
  });

  testWidgets('a phone that allows everything already: greeting and morning only', (tester) async {
    await tester.pumpWidget(
      localizedApp(AfterSignInIntro(name: null, permissions: _StepPermissions(all: true), onDone: () {}), branded: true),
    );
    await tester.pumpAndSettle();
    expect(findText('Welcome'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 1 of 2'), findsOneWidget);
    await tapAction(tester);
    expect(findText('How a drive goes'), findsOneWidget);
  });

  testWidgets('without the privacy page (seen just before setup): the morning only', (tester) async {
    var done = false;
    await tester.pumpWidget(
      localizedApp(
        AfterSignInIntro(name: 'Sato', showPrivacy: false, permissions: _StepPermissions(all: true), onDone: () => done = true),
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(findText('Welcome, Sato'), findsNothing);
    expect(findText('Your privacy'), findsNothing);
    expect(findText('How a drive goes'), findsOneWidget);
    // One page: no step dots.
    expect(find.byType(StepDots), findsNothing);
    // The first page has no back arrow.
    expect(find.byType(BackButton), findsNothing);
    await tapAction(tester);
    expect(done, isTrue);
  });

  testWidgets('the practice step goes between permissions and the morning', (tester) async {
    await tester.pumpWidget(
      localizedApp(
        AfterSignInIntro(
          name: null,
          permissions: _StepPermissions(all: true),
          onDone: () {},
          practice: (context, {required step, required steps, required next, required back}) =>
              Scaffold(body: TextButton(onPressed: next, child: Text('practice $step/$steps'))),
        ),
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
    await tapAction(tester);
    await tester.tap(findText('practice 1/3'));
    await tester.pumpAndSettle();
    expect(findText('How a drive goes'), findsOneWidget);
  });

  testWidgets('a practice step that comes later does not change the pages', (tester) async {
    Widget intro(PracticeStep? practice) => localizedApp(
      AfterSignInIntro(name: null, showPrivacy: false, permissions: _StepPermissions(all: true), onDone: () {}, practice: practice),
      branded: true,
    );
    await tester.pumpWidget(intro(null));
    await tester.pumpAndSettle();
    await tester.pumpWidget(intro((context, {required step, required steps, required next, required back}) => const Text('practice')));
    await tester.pumpAndSettle();
    expect(find.text('practice'), findsNothing);
    expect(findText('How a drive goes'), findsOneWidget);
  });

  testWidgets('How it works shows the pages again and closes', (tester) async {
    await tester.pumpWidget(
      localizedApp(
        Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const HowItWorksScreen())),
            child: const Text('open'),
          ),
        ),
        branded: true,
      ),
    );
    await tester.tap(findText('open'));
    await tester.pumpAndSettle();
    expect(findText('Welcome to Buspilot Crew'), findsOneWidget);
    await tapAction(tester);
    await tapAction(tester);
    expect(findText('How a drive goes'), findsOneWidget);
    await tapAction(tester);
    expect(findText('open'), findsOneWidget);
  });

  group('after sign-in, once per person', () {
    setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

    testWidgets('a new person sees the intro, then the check-in; not again; the next person does', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final api = FakeShiftApi()..displayName = 'Sato';
      Future<void> pumpHome() async {
        final c = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => DateTime(2026, 11, 30, 7));
        addTearDown(c.dispose);
        await tester.pumpWidget(localizedApp(ShiftHome(key: UniqueKey(), controller: c, permissions: const GrantedPermissions(), intro: true), branded: true));
        await tester.pumpAndSettle();
      }

      await pumpHome();
      expect(findText('Welcome, Sato'), findsOneWidget);
      await tapAction(tester);
      expect(findText('How a drive goes'), findsOneWidget);
      await tapAction(tester);
      expect(findText('Join a driver'), findsOneWidget);

      await pumpHome();
      expect(findText('Join a driver'), findsOneWidget);
      expect(findText('Welcome, Sato'), findsNothing);

      api
        ..user = 'other-user'
        ..displayName = 'Tanaka';
      await pumpHome();
      expect(findText('Welcome, Tanaka'), findsOneWidget);
    });

    testWidgets('the person who just set up the phone skips the privacy page; the next person sees it', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await SetupStore().setWelcomeSeen();
      await SetupStore().setPrivacyShownAt(DateTime(2026, 11, 30, 6, 50)); // ten minutes before the clock
      final api = FakeShiftApi()..displayName = 'Sato';
      Future<void> pumpHome() async {
        final c = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => DateTime(2026, 11, 30, 7));
        addTearDown(c.dispose);
        await tester.pumpWidget(localizedApp(ShiftHome(key: UniqueKey(), controller: c, permissions: const GrantedPermissions(), intro: true), branded: true));
        await tester.pumpAndSettle();
      }

      await pumpHome();
      expect(findText('Welcome, Sato'), findsNothing);
      expect(findText('How a drive goes'), findsOneWidget);
      await tapAction(tester);
      expect(findText('Join a driver'), findsOneWidget);

      api
        ..user = 'other-user'
        ..displayName = 'Tanaka';
      await pumpHome();
      expect(findText('Welcome, Tanaka'), findsOneWidget);
      expect(findText('Your privacy'), findsNothing);
      expect(findTextContaining('only during today'), findsOneWidget);
    });

    testWidgets('a first person who leaves the intro early: the next person still sees the privacy page', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await SetupStore().setWelcomeSeen();
      await SetupStore().setPrivacyShownAt(DateTime(2026, 11, 30, 6, 50));
      final api = FakeShiftApi()..displayName = 'Sato';
      Future<void> pumpHome() async {
        final c = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => DateTime(2026, 11, 30, 7));
        addTearDown(c.dispose);
        await tester.pumpWidget(localizedApp(ShiftHome(key: UniqueKey(), controller: c, permissions: const GrantedPermissions(), intro: true), branded: true));
        await tester.pumpAndSettle();
      }

      await pumpHome();
      expect(findText('How a drive goes'), findsOneWidget);
      // Sato closes the app without finishing; Tanaka signs in.
      api
        ..user = 'other-user'
        ..displayName = 'Tanaka';
      await pumpHome();
      expect(findText('Welcome, Tanaka'), findsOneWidget);
      // Sato again: the intro is not finished, so it shows, with the privacy page this time.
      api
        ..user = FakeShiftApi().user
        ..displayName = 'Sato';
      await pumpHome();
      expect(findText('Welcome, Sato'), findsOneWidget);
    });

    testWidgets('sign-in long after the welcome pages (a phone handed over): the privacy page shows', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await SetupStore().setWelcomeSeen();
      await SetupStore().setPrivacyShownAt(DateTime(2026, 11, 29, 16));
      final api = FakeShiftApi()..displayName = 'Sato';
      final c = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => DateTime(2026, 11, 30, 7));
      addTearDown(c.dispose);
      await tester.pumpWidget(localizedApp(ShiftHome(controller: c, permissions: const GrantedPermissions(), intro: true), branded: true));
      await tester.pumpAndSettle();
      expect(findText('Welcome, Sato'), findsOneWidget);
    });

    testWidgets('"How it works" in the menu', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final c = ShiftController(api: FakeShiftApi(), store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => DateTime(2026, 11, 30, 7));
      addTearDown(c.dispose);
      await tester.pumpWidget(localizedApp(ShiftHome(controller: c, permissions: const GrantedPermissions()), branded: true));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tester.tap(findText('How it works'));
      await tester.pumpAndSettle();
      expect(findText('Welcome to Buspilot Crew'), findsOneWidget);
    });
  });

  testWidgets('says "open settings" where Android will not ask again, and names a location switched off', (tester) async {
    final p = _StepPermissions(all: true, motionBlocked: true, switchOff: true);
    await tester.pumpWidget(localizedApp(AfterSignInIntro(name: null, permissions: p, onDone: () {}), branded: true));
    await tester.pumpAndSettle();
    await tapAction(tester);
    expect(findText('Switch location on'), findsOneWidget);
    expect(findWidgetWithText(FilledButton, 'Open settings'), findsOneWidget);
    await tester.tap(find.byKey(const Key('intro-secondary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('intro-permission-motion')), findsOneWidget);
    expect(findWidgetWithText(FilledButton, 'Open settings'), findsOneWidget);
  });

  test('store: a phone in use before the intro skips it for who is signed in', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final store = SetupStore();
    await store.startIntroList(signedIn: 'old');
    await store.startIntroList(signedIn: 'other'); // only once
    expect(await store.introSeen('old'), isTrue);
    expect(await store.introSeen('other'), isFalse);
  });

  test('store: welcome per phone, intro per account', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final store = SetupStore();
    expect(await store.welcomeSeen(), isFalse);
    await store.setWelcomeSeen();
    expect(await store.welcomeSeen(), isTrue);
    expect(await store.introSeen('a'), isFalse);
    await store.setIntroSeen('a');
    await store.setIntroSeen('a');
    expect(await store.introSeen('a'), isTrue);
    expect(await store.introSeen('b'), isFalse);
  });

  test('store: "privacy just shown" answers once, and only within 30 minutes', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final store = SetupStore();
    final at = DateTime(2026, 11, 30, 7);
    expect(await store.takePrivacyJustShown(at), isFalse);
    await store.setPrivacyShownAt(at);
    expect(await store.takePrivacyJustShown(at.add(const Duration(minutes: 29))), isTrue);
    expect(await store.takePrivacyJustShown(at.add(const Duration(minutes: 29))), isFalse); // taken
    await store.setPrivacyShownAt(at);
    expect(await store.takePrivacyJustShown(at.add(const Duration(minutes: 31))), isFalse); // too long ago
    expect(await store.takePrivacyJustShown(at), isFalse); // and gone
  });
}
