import 'dart:async';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/staff_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

const _cardCode = '{"t":"buspilot-card","v":1,"c":"ABCDEFGHJKLMNPQRSTUVWXYZ23"}';

/// "Change your PIN" in the menu of a registered shared phone
/// (vehicle-app#205).
void main() {
  late FakeShiftApi api;
  late FakeCardApi cards;
  late SetupStore store;
  late ShiftController c;
  late DateTime now;
  late String? scan;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi();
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
    await store.save(setup, phoneSecret: registered ? 'ab' * 32 : null);
    c = ShiftController(api: api, store: store, setup: setup, tracking: FakeTracking(), clock: () => now);
    final home = ShiftHome(controller: c, permissions: const GrantedPermissions(), cardApi: cards, scanCard: (_) async => scan);
    await tester.pumpWidget(locale == null ? localizedApp(home, branded: true) : localizedApp(home, branded: true, locale: locale));
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert).last);
    await tester.pumpAndSettle();
  }

  final entry = find.byIcon(Icons.password);
  final scanButton = find.byKey(const Key('pin-scan'));

  Future<void> openPage(WidgetTester tester) async {
    await openMenu(tester);
    await tester.ensureVisible(entry);
    await tester.pump();
    await tester.tap(entry);
    await tester.pumpAndSettle();
  }

  Future<void> scanCard(WidgetTester tester) async {
    await tester.ensureVisible(scanButton);
    await tester.pump();
    await tester.tap(scanButton);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String digits) async {
    for (final d in digits.split('')) {
      final key = find.byKey(Key('card-key-$d'));
      await tester.ensureVisible(key);
      await tester.pump();
      await tester.tap(key);
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> wait(WidgetTester tester, Duration d) async {
    now = now.add(d);
    await tester.pump(d);
    await tester.pump();
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  }

  testWidgets('card, old PIN, new PIN twice: changed, and this phone stays signed in', (tester) async {
    await open(tester);
    await openPage(tester);
    expect(tester.getSize(scanButton).height, greaterThanOrEqualTo(64));
    await scanCard(tester);
    expect(find.text('Type the 4-digit PIN you use now.'), findsOneWidget);
    await type(tester, '4071');
    expect(cards.sent, isEmpty);
    expect(find.text('Choose a 4-digit PIN to use from now on.'), findsOneWidget);
    await type(tester, '1234');
    expect(find.textContaining('Please choose another one.'), findsOneWidget);
    await type(tester, '8260');
    await type(tester, '8261');
    expect(find.textContaining("weren't the same"), findsOneWidget);
    await type(tester, '8260');
    await type(tester, '8260');
    // One request, with a token that keeps this phone's session.
    expect(cards.sent, ['4071 > 8260 (token 1)']);
    expect(find.textContaining('Your PIN is changed. From now on, sign in with the new one.'), findsOneWidget);
    expect(api.user, 'u1');
    await tester.tap(find.byKey(const Key('pin-close')));
    await tester.pumpAndSettle();
    expect(c.phase, ShiftPhase.checkIn);
    expect(find.byKey(const Key('pin-changed')), findsNothing);
    await end(tester);
  });

  testWidgets('a wrong old PIN: only that is typed again, each try sent once', (tester) async {
    cards.errors.add(const CardException(CardError.wrongPin));
    await open(tester);
    await openPage(tester);
    await scanCard(tester);
    await type(tester, '4072');
    await type(tester, '8260');
    await type(tester, '8260');
    expect(find.text("That PIN doesn't match. Please try again."), findsOneWidget);
    expect(find.text('Type the 4-digit PIN you use now.'), findsOneWidget);
    await type(tester, '4071');
    expect(cards.sent, ['4072 > 8260 (token 1)', '4071 > 8260 (token 2)']);
    expect(find.byKey(const Key('pin-changed')), findsOneWidget);
    await end(tester);
  });

  final ends = {
    const CardException(CardError.waiting, Duration(seconds: 850)): 'Please try again in about 15 minutes. If you are in a hurry, call your office.',
    const CardException(CardError.locked): "This card can't be used right now. Ask your office for a start code.",
    const CardException(CardError.cardNotValid): "This card doesn't work. Please ask your office.",
    const CardException(CardError.phoneNotRegistered): "Cards don't work on this device. Please ask your office.",
    const CardException(CardError.startCodeNeeded): 'This card has no PIN yet. Sign in with the card and the start code from your office first; you choose a PIN then.',
    // It may have worked: not sent again, nor the old PIN asked for again.
    const CardException(CardError.lost): "We can't tell whether your PIN was changed. Next time, type the new PIN first. If it doesn't match, type the old one.",
  };
  for (final MapEntry(key: error, value: text) in ends.entries) {
    testWidgets('$error: back at the start with what to do', (tester) async {
      cards.errors.add(error);
      await open(tester);
      await openPage(tester);
      await scanCard(tester);
      await type(tester, '4071');
      await type(tester, '8260');
      await type(tester, '8260');
      expect(find.text(text), findsOneWidget);
      expect(scanButton, findsOneWidget);
      await wait(tester, const Duration(seconds: 30));
      expect(cards.sent, hasLength(1));
      expect(api.user, 'u1');
      await end(tester);
    });
  }

  testWidgets('a card without a PIN: sign in with it first', (tester) async {
    cards.nextStep = CardNext.startCode;
    await open(tester);
    await openPage(tester);
    await scanCard(tester);
    expect(find.textContaining('This card has no PIN yet.'), findsOneWidget);
    expect(find.byKey(const Key('card-key-1')), findsNothing);
    await end(tester);
  });

  testWidgets('without signal: nothing is sent, also not without a valid session token; once when it is back', (tester) async {
    await open(tester);
    await openPage(tester);
    await scanCard(tester);
    await type(tester, '4071');
    await type(tester, '8260');
    // Only the session cannot be renewed: sent without it, the change would
    // sign this phone out.
    api.offline = true;
    await type(tester, '8260');
    expect(find.text('Your PIN can be changed once there is signal. Please wait a moment.'), findsOneWidget);
    await wait(tester, const Duration(seconds: 9));
    expect(cards.sent, isEmpty);
    api.offline = false;
    cards.offline = true;
    for (var i = 0; i < 3; i++) {
      await wait(tester, const Duration(seconds: 3));
    }
    cards.offline = false;
    await wait(tester, const Duration(seconds: 3));
    await tester.pumpAndSettle();
    // Renewed once, not at every try.
    expect(cards.sent, ['4071 > 8260 (token 1)']);
    expect(find.byKey(const Key('pin-changed')), findsOneWidget);
    await end(tester);
  });

  testWidgets('without signal for 2 minutes: forgotten, nothing is sent later', (tester) async {
    await open(tester);
    await openPage(tester);
    await scanCard(tester);
    await type(tester, '4071');
    await type(tester, '8260');
    cards.offline = true;
    await type(tester, '8260');
    for (var i = 0; i < 40; i++) {
      await wait(tester, const Duration(seconds: 3));
    }
    expect(find.textContaining('There was no signal.'), findsOneWidget);
    cards.offline = false;
    await wait(tester, const Duration(minutes: 1));
    expect(cards.sent, isEmpty);
    await end(tester);
  });

  testWidgets('back: first from the keys, then from the page; not while the change is on its way', (tester) async {
    await open(tester);
    await openPage(tester);
    await scanCard(tester);
    await type(tester, '40');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(scanButton, findsOneWidget);
    await scanCard(tester);
    await type(tester, '4071');
    await type(tester, '8260');
    cards.gate = Completer();
    await type(tester, '8260');
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Checking…'), findsOneWidget);
    // The app rested meanwhile: the answer still counts.
    now = now.add(const Duration(minutes: 5));
    cards.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pin-changed')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pin-changed')), findsNothing);
    expect(c.phase, ShiftPhase.checkIn);
    await end(tester);
  });

  Future<void> typeAll(WidgetTester tester) async {
    await open(tester);
    await openPage(tester);
    await scanCard(tester);
    await type(tester, '4071');
    await type(tester, '8260');
  }

  testWidgets('left while the session is being renewed: nothing is sent', (tester) async {
    await typeAll(tester);
    api.renewGate = Completer();
    await type(tester, '8260');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(scanButton, findsOneWidget);
    api.renewGate!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(cards.sent, isEmpty);
    await end(tester);
  });

  testWidgets('the session has ended: nothing is sent', (tester) async {
    await typeAll(tester);
    api.user = null;
    await type(tester, '8260');
    expect(cards.sent, isEmpty);
    expect(find.byKey(const Key('pin-changed')), findsNothing);
    await end(tester);
  });

  for (final (error, says) in [(CardError.wrongPin, false), (CardError.lost, true)]) {
    testWidgets('$error long after the driver has gone: the card and the PINs are forgotten', (tester) async {
      cards.errors.add(CardException(error));
      await typeAll(tester);
      cards.gate = Completer();
      await type(tester, '8260');
      now = now.add(const Duration(minutes: 10));
      cards.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('card-key-1')), findsNothing);
      expect(scanButton, findsOneWidget);
      expect(find.textContaining("We can't tell whether"), says ? findsOneWidget : findsNothing);
      await end(tester);
    });
  }

  testWidgets('a shift starts meanwhile: the page closes', (tester) async {
    await typeAll(tester);
    await c.requestStart(bus1);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('card-key-1')), findsNothing);
    expect(scanButton, findsNothing);
    expect(c.phase, ShiftPhase.inShift);
    await end(tester);
  });

  testWidgets('a shift starts while the change is on its way: the driver still reads what became of it', (tester) async {
    await typeAll(tester);
    cards.gate = Completer();
    await type(tester, '8260');
    await c.requestStart(bus1);
    await tester.pump();
    await tester.pump();
    expect(find.text('Checking…'), findsOneWidget);
    cards.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pin-changed')), findsOneWidget);
    await end(tester);
  });

  testWidgets('in the menu only where cards work, for someone signed in, before a drive', (tester) async {
    await open(tester);
    await openMenu(tester);
    expect(entry, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await c.requestStart(bus1);
    await tester.pumpAndSettle();
    expect(c.phase, ShiftPhase.inShift);
    await openMenu(tester);
    expect(entry, findsNothing);
    await end(tester);

    await open(tester, registered: false);
    await openMenu(tester);
    expect(entry, findsNothing);
    await end(tester);

    await open(tester, phone: PhoneKind.personal, registered: false);
    await openMenu(tester);
    expect(entry, findsNothing);
    await end(tester);

    api.user = null;
    await open(tester);
    await openMenu(tester);
    expect(entry, findsNothing);
    await end(tester);
  });

  testWidgets('small phone, large text, Japanese: everything can be reached', (tester) async {
    await open(tester, locale: const Locale('ja'), size: const Size(880, 1500), textScale: 2);
    await openPage(tester);
    await scanCard(tester);
    expect(findText('今の暗証番号（4 けた）を入力してください。'), findsOneWidget);
    await type(tester, '4071');
    await type(tester, '8260');
    await type(tester, '8260');
    expect(cards.sent, ['4071 > 8260 (token 1)']);
    expect(findText('暗証番号を変えました。これからは新しい番号でログインしてください。ほかの端末にカードでログインしていた場合、そちらはログアウトされます。'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await end(tester);
  });
}
