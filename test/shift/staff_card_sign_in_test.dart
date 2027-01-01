import 'dart:async';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_outbox.dart';
import 'package:buspilot_vehicle/src/shift/staff_card.dart';
import 'package:buspilot_vehicle/src/setup/qr_scan_screen.dart' show ScanLightButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart' show TorchState;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

final _secret = 'ab' * 32;
const _cardCode = '{"t":"buspilot-card","v":1,"c":"ABCDEFGHJKLMNPQRSTUVWXYZ23"}';

/// The staff card sign-in on a registered shared phone (vehicle-app#204).
void main() {
  late FakeShiftApi api;
  late FakeCardApi cards;
  late SetupStore store;
  late ShiftController c;
  late DateTime now;
  late String? scan;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()..user = null;
    cards = FakeCardApi();
    store = SetupStore();
    now = DateTime(2026, 11, 30, 6);
    scan = _cardCode;
  });

  Future<void> open(WidgetTester tester, {PhoneKind phone = PhoneKind.shelf, bool registered = true, Locale? locale, Size size = const Size(1080, 2400), double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    addTearDown(tester.view.reset);
    final setup = testSetup.copyWith(phone: phone);
    await store.save(setup, phoneSecret: registered ? _secret : null);
    c = ShiftController(api: api, store: store, setup: setup, tracking: FakeTracking(), clock: () => now);
    final home = ShiftHome(
      controller: c,
      permissions: const GrantedPermissions(),
      cardApi: cards,
      scanCard: (_) async => scan,
      onPhoneKind: (k) async {
        c.setup = c.setup.copyWith(phone: k);
        await store.save(c.setup);
      },
    );
    await tester.pumpWidget(locale == null ? localizedApp(home, branded: true) : localizedApp(home, branded: true, locale: locale));
    await tester.pumpAndSettle();
  }

  Future<void> scanCard(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('card-sign-in')));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String digits) async {
    for (final d in digits.split('')) {
      await tester.tap(find.byKey(Key('card-key-$d')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  /// Time for the clock and the timers.
  Future<void> wait(WidgetTester tester, Duration d) async {
    now = now.add(d);
    await tester.pump(d);
    await tester.pump();
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  }

  testWidgets('card, PIN, signed in; the email sign-in is below', (tester) async {
    await open(tester);
    expect(find.text('Sign in with your staff card'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byKey(const Key('email-sign-in')));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byKey(const Key('card-sign-in')), findsOneWidget);

    await scanCard(tester);
    expect(find.text('Type your 4-digit PIN.'), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('card-key-5'))).height, greaterThanOrEqualTo(64));
    expect(tester.getSize(find.byKey(const Key('card-key-5'))).width, greaterThanOrEqualTo(64));
    await type(tester, '40');
    // Dots, never the digits typed.
    expect(find.bySemanticsLabel('2 of 4 digits typed'), findsOneWidget);
    await tester.tap(find.byKey(const Key('card-key-delete')));
    await type(tester, '071');
    expect(cards.sent, ['4071']);
    expect(api.openedSessions, ['a r']);
    expect(api.givenUpSessions, isEmpty);
    expect(c.phase, ShiftPhase.checkIn);
    await end(tester);
  });

  testWidgets('no card button on a personal phone, on a shared phone not registered, and after a change to personal', (tester) async {
    await open(tester, registered: false);
    expect(find.byKey(const Key('card-sign-in')), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    await end(tester);
    await open(tester, phone: PhoneKind.personal, registered: false);
    expect(find.byKey(const Key('card-sign-in')), findsNothing);
    await end(tester);
    await open(tester);
    expect(find.byKey(const Key('card-sign-in')), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shared device'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('card-sign-in')), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    await end(tester);
  });

  testWidgets('first use: start code, a new PIN, the same again', (tester) async {
    cards.nextStep = CardNext.startCode;
    cards.errors.add(const CardException(CardError.wrongStartCode));
    await open(tester);
    await scanCard(tester);
    expect(find.text('Type the start code from your office.'), findsOneWidget);
    await type(tester, '123456');
    expect(find.text('Choose a 4-digit PIN to use from now on.'), findsOneWidget);
    await type(tester, '1234');
    expect(find.textContaining('Please choose another one.'), findsOneWidget);
    await type(tester, '4071');
    expect(find.text('Type the same PIN once more.'), findsOneWidget);
    await type(tester, '4072');
    expect(find.textContaining("weren't the same"), findsOneWidget);
    expect(cards.sent, isEmpty);
    await type(tester, '4071');
    await type(tester, '4071');
    // Only the code was wrong: the PIN is not asked for again.
    expect(find.textContaining("start code doesn't match"), findsOneWidget);
    await type(tester, '654321');
    expect(cards.sent, ['123456 4071', '654321 4071']);
    expect(c.phase, ShiftPhase.checkIn);
    await end(tester);
  });

  testWidgets('a wrong PIN: said calmly, typed again', (tester) async {
    cards.errors.add(const CardException(CardError.wrongPin));
    await open(tester);
    await scanCard(tester);
    await type(tester, '1111');
    expect(find.text("That PIN doesn't match. Please try again."), findsOneWidget);
    await type(tester, '4071');
    expect(cards.sent, ['1111', '4071']);
    expect(c.phase, ShiftPhase.checkIn);
    await end(tester);
  });

  final ends = {
    const CardException(CardError.waiting, Duration(seconds: 850)): 'Please try again in about 15 minutes. If you are in a hurry, call your office.',
    const CardException(CardError.locked): "This card can't be used right now. Ask your office for a start code.",
    const CardException(CardError.cardNotValid): "This card doesn't work. Please ask your office.",
    const CardException(CardError.phoneNotRegistered): "Cards don't work on this device. Please sign in with email.",
    const CardException(CardError.useEmail): "Your card can't be used right now. You can sign in with email.",
    const CardException(CardError.startCodeEnded): 'This start code no longer works. Ask your office for a new one.',
  };
  for (final MapEntry(key: error, value: text) in ends.entries) {
    testWidgets('$error: back at the start with what to do', (tester) async {
      cards.errors.add(error);
      await open(tester);
      await scanCard(tester);
      await type(tester, '4071');
      expect(find.text(text), findsOneWidget);
      expect(find.byKey(const Key('card-sign-in')), findsOneWidget);
      expect(find.byKey(const Key('email-sign-in')), findsOneWidget);
      expect(cards.sent, hasLength(1));
      await end(tester);
    });
  }

  testWidgets('another QR code is not sent anywhere', (tester) async {
    scan = '{"t":"buspilot-setup","v":1}';
    await open(tester);
    await scanCard(tester);
    expect(find.textContaining("doesn't look like a staff card"), findsOneWidget);
    expect(cards.asked, 0);
    await end(tester);
  });

  testWidgets('busy: asks what is needed, then the driver types again', (tester) async {
    cards.nextStep = CardNext.startCode;
    cards.errors.add(const CardException(CardError.busy));
    await open(tester);
    await scanCard(tester);
    await type(tester, '123456');
    await type(tester, '4071');
    // The PIN was set, only the session failed.
    cards.nextStep = CardNext.pin;
    await type(tester, '4071');
    expect(find.textContaining("It's busy right now."), findsOneWidget);
    expect(find.text('Type your 4-digit PIN.'), findsOneWidget);
    await type(tester, '4071');
    expect(cards.sent, ['123456 4071', '4071']);
    expect(c.phase, ShiftPhase.checkIn);
    await end(tester);
  });

  testWidgets('a lost answer: the PIN is not sent again by itself', (tester) async {
    cards.errors.add(const CardException(CardError.lost));
    await open(tester);
    await scanCard(tester);
    await type(tester, '4071');
    expect(find.textContaining('Please type it once more.'), findsOneWidget);
    await wait(tester, const Duration(seconds: 60));
    expect(cards.sent, ['4071']);
    expect(cards.asked, 2);
    await end(tester);
  });

  testWidgets('without signal: waits calmly and sends the PIN once when it is back', (tester) async {
    await open(tester);
    await scanCard(tester);
    cards.offline = true;
    await type(tester, '4071');
    expect(find.text('You can sign in once there is signal. Please wait a moment.'), findsOneWidget);
    for (var i = 0; i < 30; i++) {
      await wait(tester, const Duration(seconds: 3));
    }
    expect(cards.sent, isEmpty);
    cards.offline = false;
    await wait(tester, const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(cards.sent, ['4071']);
    expect(c.phase, ShiftPhase.checkIn);
    await end(tester);
  });

  testWidgets('without signal for 2 minutes: card and PIN are gone, nothing is sent later', (tester) async {
    await open(tester);
    await scanCard(tester);
    cards.offline = true;
    await type(tester, '4071');
    for (var i = 0; i < 40; i++) {
      await wait(tester, const Duration(seconds: 3));
    }
    expect(find.textContaining('There was no signal.'), findsOneWidget);
    expect(find.byKey(const Key('card-sign-in')), findsOneWidget);
    cards.offline = false;
    await wait(tester, const Duration(minutes: 5));
    expect(cards.sent, isEmpty);
    expect(c.phase, ShiftPhase.signedOut);
    await end(tester);
  });

  testWidgets('the 2 minutes also count while the app rests in the background', (tester) async {
    await open(tester);
    await scanCard(tester);
    cards.offline = true;
    await type(tester, '4071');
    // The clock went on, the timers did not.
    now = now.add(const Duration(minutes: 3));
    cards.offline = false;
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(cards.sent, isEmpty);
    expect(find.textContaining('There was no signal.'), findsOneWidget);
    await end(tester);
  });

  testWidgets('the app rests while it connects: nothing is sent when that ends late', (tester) async {
    await open(tester);
    await scanCard(tester);
    cards.connectGate = Completer();
    await type(tester, '4071');
    // The timers rested with the app.
    now = now.add(const Duration(minutes: 10));
    cards.connectGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('card-sign-in')), findsOneWidget);
    await wait(tester, const Duration(seconds: 6));
    expect(cards.sent, isEmpty);
    await end(tester);
  });

  testWidgets('a try that fails late does not make the 2 minutes longer', (tester) async {
    await open(tester);
    await scanCard(tester);
    cards
      ..offline = true
      ..connectGate = Completer();
    await type(tester, '4071');
    await wait(tester, const Duration(seconds: 90));
    cards.connectGate!.complete();
    await wait(tester, const Duration(seconds: 1));
    expect(find.byKey(const Key('card-no-signal')), findsOneWidget);
    await wait(tester, const Duration(seconds: 29));
    expect(find.byKey(const Key('card-sign-in')), findsOneWidget);
    expect(find.byKey(const Key('card-note')), findsOneWidget);
    expect(cards.sent, isEmpty);
    await end(tester);
  });

  testWidgets('back while the card is checked: it can be scanned again at once', (tester) async {
    await open(tester);
    final first = cards.nextGate = Completer();
    await scanCard(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    cards.nextGate = null;
    await scanCard(tester);
    expect(cards.asked, 2);
    expect(find.text('Type your 4-digit PIN.'), findsOneWidget);
    await type(tester, '40');
    // The first answer comes late and changes nothing.
    first.complete();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('2 of 4 digits typed'), findsOneWidget);
    await end(tester);
  });

  testWidgets('left while the session waits for signal: it is given up', (tester) async {
    await open(tester);
    await scanCard(tester);
    api.offline = true;
    await type(tester, '4071');
    expect(find.byKey(const Key('card-no-signal')), findsOneWidget);
    expect(api.givenUpSessions, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('card-sign-in')), findsOneWidget);
    expect(api.givenUpSessions, ['r']);
    api.offline = false;
    await wait(tester, const Duration(seconds: 6));
    expect(api.user, isNull);
    await end(tester);
  });

  testWidgets('the keys stay where they are while the PIN is typed again', (tester) async {
    cards.errors.add(const CardException(CardError.wrongPin));
    await open(tester);
    await scanCard(tester);
    await type(tester, '4072');
    final before = tester.getRect(find.byKey(const Key('card-key-5')));
    await type(tester, '407');
    expect(tester.getRect(find.byKey(const Key('card-key-5'))), before);
    await type(tester, '1');
    expect(cards.sent, ['4072', '4071']);
    expect(c.phase, ShiftPhase.checkIn);
    await end(tester);
  });

  testWidgets('the app rests while an answer is on its way: nobody is signed in long after', (tester) async {
    await open(tester);
    await scanCard(tester);
    cards.gate = Completer();
    await type(tester, '4071');
    now = now.add(const Duration(minutes: 10));
    cards.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('card-sign-in')), findsOneWidget);
    expect(api.openedSessions, isEmpty);
    expect(api.givenUpSessions, ['r']);

    // The same while asking what the card needs.
    cards.nextGate = Completer();
    await scanCard(tester);
    now = now.add(const Duration(minutes: 10));
    cards.nextGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('card-sign-in')), findsOneWidget);
    await end(tester);
  });

  testWidgets('a note does not wait for the next driver', (tester) async {
    cards.errors.add(const CardException(CardError.locked));
    await open(tester);
    await scanCard(tester);
    await type(tester, '4071');
    expect(find.byKey(const Key('card-note')), findsOneWidget);
    await wait(tester, const Duration(minutes: 2));
    expect(find.byKey(const Key('card-note')), findsNothing);
    await end(tester);
  });

  testWidgets('scanned without signal: asks for the PIN when it is back', (tester) async {
    cards.offline = true;
    await open(tester);
    await scanCard(tester);
    expect(find.byKey(const Key('card-no-signal')), findsOneWidget);
    cards.offline = false;
    await wait(tester, const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Type your 4-digit PIN.'), findsOneWidget);
    await end(tester);
  });

  testWidgets('left at the PIN for 2 minutes: the card is forgotten', (tester) async {
    await open(tester);
    await scanCard(tester);
    await type(tester, '40');
    await wait(tester, const Duration(minutes: 2));
    expect(find.byKey(const Key('card-sign-in')), findsOneWidget);
    expect(find.byKey(const Key('card-note')), findsNothing);
    await end(tester);
  });

  testWidgets('back leaves the PIN, but not while a try is on its way', (tester) async {
    await open(tester);
    await scanCard(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('card-sign-in')), findsOneWidget);
    await scanCard(tester);
    cards.gate = Completer();
    await type(tester, '4071');
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Checking…'), findsOneWidget);
    // As long as a request may take: the result counts.
    await wait(tester, const Duration(seconds: 30));
    cards.gate!.complete();
    await tester.pumpAndSettle();
    expect(c.phase, ShiftPhase.checkIn);
    await end(tester);
  });

  testWidgets('signed in, but the session needs signal: the PIN is not sent again', (tester) async {
    await open(tester);
    await scanCard(tester);
    api.failNext = const ShiftApiException(ShiftApiError.network);
    await type(tester, '4071');
    expect(find.byKey(const Key('card-no-signal')), findsOneWidget);
    await wait(tester, const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(cards.sent, ['4071']);
    expect(api.openedSessions, hasLength(2));
    expect(c.phase, ShiftPhase.checkIn);
    await end(tester);
  });

  testWidgets("during someone else's drive the card of another person does not take the phone over", (tester) async {
    await open(tester);
    api.user = 'u1';
    await c.retry();
    await c.requestStart(bus1);
    api.user = null;
    await c.checkShift();
    c.openSignIn();
    await tester.pumpAndSettle();
    api.cardUser = 'u2';
    await scanCard(tester);
    await type(tester, '4071');
    expect(c.shift, isNotNull);
    expect(api.user, isNull);
    expect(find.byKey(const Key('card-note')), findsOneWidget);
    expect(find.byKey(const Key('back-to-drive')), findsOneWidget);
    await end(tester);
  });

  testWidgets('a waiting shift end: said on the start screen, without a name', (tester) async {
    await ShiftOutbox(null, () => now).add(OutboxItem(kind: OutboxKind.end, userId: 'u9', shiftId: shiftId, clientId: newClientId(), at: now));
    await open(tester);
    expect(find.byKey(const Key('end-waits')), findsOneWidget);
    expect(find.textContaining('u9'), findsNothing);
    await end(tester);
  });

  testWidgets('small phone, large text, Japanese: everything can be reached', (tester) async {
    await open(tester, locale: const Locale('ja'), size: const Size(880, 1500), textScale: 2);
    await tester.ensureVisible(find.byKey(const Key('card-sign-in')));
    await scanCard(tester);
    expect(findText('暗証番号（4 けた）を入力してください。'), findsOneWidget);
    for (final d in '4071'.split('')) {
      await tester.ensureVisible(find.byKey(Key('card-key-$d')));
      await tester.tap(find.byKey(Key('card-key-$d')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(cards.sent, ['4071']);
    expect(tester.takeException(), isNull);
    await end(tester);
  });

  testWidgets('the light: on, off, and nothing where there is none', (tester) async {
    var taps = 0;
    Widget light(TorchState t) => localizedApp(Scaffold(body: ScanLightButton(torch: t, onPressed: () => taps++)), branded: true);
    await tester.pumpWidget(light(TorchState.off));
    await tester.tap(find.text('Turn the light on'));
    expect(taps, 1);
    await tester.pumpWidget(light(TorchState.on));
    expect(find.text('Turn the light off'), findsOneWidget);
    await tester.pumpWidget(light(TorchState.unavailable));
    expect(find.byKey(const Key('scan-light')), findsNothing);
  });
}
