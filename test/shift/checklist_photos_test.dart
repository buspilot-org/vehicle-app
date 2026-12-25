import 'dart:async';
import 'dart:typed_data';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/checklist_photos.dart';
import 'package:buspilot_vehicle/src/shift/checklist_screen.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/shift/shift_outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

class _FullDisk extends FakePhotoFiles {
  @override
  Future<void> write(String name, Uint8List bytes) async => throw Exception('disk full');
}

/// Photos in checklist answers (server#32): the check never waits for them.
void main() {
  const damage = ChecklistItem(id: 'p1', label: {'ja': '車体の写真', 'en': 'Photo of the bus'}, kind: ItemKind.photo, required: true, blocksStart: true);
  const extra = ChecklistItem(id: 'p2', label: {'en': 'More'}, kind: ItemKind.photo, required: false);
  Checklist list(ChecklistMoment m, {String id = 'c5'}) => Checklist(id: id, name: const {'en': 'Bus check'}, moment: m, items: const [damage, extra]);
  final jpeg = img.encodeJpg(img.Image(width: 8, height: 8));

  late FakeShiftApi api;
  late FakePhotoFiles files;
  late SetupStore store;
  late DateTime now;
  final made = <ShiftController>[];

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()..checklists = [list(ChecklistMoment.shiftEnd)];
    files = FakePhotoFiles();
    store = SetupStore();
    now = DateTime(2026, 11, 30, 7);
  });
  tearDown(() {
    for (final c in made) {
      c.dispose();
    }
    made.clear();
  });

  ShiftController make({SetupPayload setup = testSetup, PhotoFiles? disk}) {
    final c = ShiftController(api: api, store: store, setup: setup, tracking: FakeTracking(), clock: () => now, photoFiles: disk ?? files);
    made.add(c);
    return c;
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  Future<ShiftController> inShift({SetupPayload setup = testSetup, PhotoFiles? disk}) async {
    final c = make(setup: setup, disk: disk);
    await c.init();
    await c.requestStart(bus2);
    await settle();
    return c;
  }

  /// The end check with one photo, as the screen sends it.
  Future<String> endCheck(ShiftController c) async {
    final id = newClientId();
    await c.photos.hold({id: jpeg});
    await c.submitEndChecklist(api.checklists.first, {
      'p1': [id],
      'p2': <String>[],
    }, shiftId: shiftId, vehicleId: 'v2');
    c.photos.release([id]);
    await settle();
    return id;
  }

  group('sending', () {
    test('with signal: after the check, and gone from the phone', () async {
      final c = await inShift();
      final id = await endCheck(c);
      expect(api.photos, [id]);
      expect(files.files, isEmpty);
      expect(c.photos.waiting, isFalse);
    });

    test('without signal: the check waits, the photo waits for the check', () async {
      final c = await inShift();
      api.offline = true;
      final id = await endCheck(c);
      expect(api.photoTries, 0, reason: 'the server does not know the check yet');
      await c.endShift();
      expect(c.phase, ShiftPhase.checkIn, reason: 'the end does not wait');
      expect(c.endWaiting, isTrue);
      api.offline = false;
      await c.sendWaiting();
      await settle();
      expect(api.ended, [shiftId]);
      expect(api.photos, [id]);
      expect(files.files, isEmpty);
    });

    test('no signal for the photo alone: kept, over a restart too', () async {
      final c = await inShift();
      api.photoError = const ShiftApiException(ShiftApiError.network);
      final id = await endCheck(c);
      expect(c.photos.waiting, isTrue);
      expect(files.files, hasLength(1));
      c.dispose();
      made.remove(c);
      api.photoError = null;
      await make().init();
      await settle();
      expect(api.photos, [id]);
      expect(files.files, isEmpty);
    });

    test('one the server does not expect is deleted', () async {
      final c = await inShift();
      final id = newClientId();
      await c.photos.hold({id: jpeg});
      await c.photos.flush();
      expect(api.photoTries, 0, reason: 'its check is being sent');
      c.photos.release([id]);
      await settle();
      expect(api.photoTries, 1);
      expect(files.files, isEmpty);
    });

    test('someone else\'s photo waits for their session, at most 7 days', () async {
      final c = await inShift();
      api.photoError = const ShiftApiException(ShiftApiError.network);
      await endCheck(c);
      api
        ..photoError = null
        ..user = 'u2';
      api.photoTries = 0;
      await c.photos.flush();
      expect(api.photoTries, 0);
      expect(c.photos.waiting, isFalse, reason: 'nothing said to the other person');
      expect(files.files, hasLength(1));
      now = now.add(const Duration(days: 6, hours: 23));
      await c.photos.dropOld();
      expect(files.files, hasLength(1));
      now = now.add(const Duration(hours: 2));
      await c.photos.dropOld();
      expect(files.files, isEmpty);
    });

    test('a full phone: sent from memory', () async {
      final c = await inShift(disk: _FullDisk());
      expect(api.photos, isEmpty);
      final id = await endCheck(c);
      expect(api.photos, [id]);
    });

    test('a shared phone signs out once the photos are sent', () async {
      final c = await inShift(setup: testSetup.copyWith(phone: PhoneKind.shelf));
      api.photoError = const ShiftApiException(ShiftApiError.network);
      await endCheck(c);
      await c.endShift();
      expect(api.ended, [shiftId]);
      expect(api.user, 'u1', reason: 'the session stays for the photos');
      api.photoError = null;
      await c.photos.flush();
      await settle();
      expect(api.photos, hasLength(1));
      expect(api.user, isNull);
      expect(c.phase, ShiftPhase.signedOut);
    });

    test('a shared phone with nothing waiting signs out at once', () async {
      final c = await inShift(setup: testSetup.copyWith(phone: PhoneKind.shelf));
      await endCheck(c);
      await c.endShift();
      expect(api.user, isNull);
    });

    test('a start without signal: the photo goes out after it', () async {
      api.checklists = [list(ChecklistMoment.shiftStart)];
      final c = make();
      await c.init();
      api.offline = true;
      final attempt = StartAttempt()..withoutSignal = true;
      final id = newClientId();
      await c.photos.hold({id: jpeg});
      await c.submitStartChecklist(attempt, api.checklists.first, {
        'p1': [id],
        'p2': <String>[],
      }, vehicle: bus2);
      c.photos.release([id]);
      await settle();
      expect(files.files, hasLength(1));
      expect(api.photoTries, 0, reason: 'the check waits in the start');
      await c.startWithoutSignal(attempt, bus2);
      c.startOver(attempt);
      await settle();
      expect(c.shift, isNotNull);
      api.offline = false;
      await c.sendWaiting();
      await settle();
      expect(api.photos, [id]);
    });

    test('a start given up: its photo is deleted', () async {
      api.checklists = [list(ChecklistMoment.shiftStart)];
      final c = make();
      await c.init();
      final attempt = StartAttempt()..withoutSignal = true;
      final id = newClientId();
      await c.photos.hold({id: jpeg});
      await c.submitStartChecklist(attempt, api.checklists.first, {
        'p1': [id],
      }, vehicle: bus2);
      c.photos.release([id]);
      await settle();
      api
        ..offline = true
        ..photoTries = 0;
      unawaited(c.startOver(attempt));
      await settle();
      expect(files.files, isEmpty, reason: 'the server never saw the check: nothing to ask it');
      expect(c.photos.waiting, isFalse);
      expect(api.photoTries, 0);
    });

    test('a check that arrives while another photo is on its way', () async {
      final c = await inShift();
      api.offline = true;
      final late = await endCheck(c);
      api.offline = false;
      // The photo of a check the server has, slow.
      final id = newClientId();
      api.submitted.add(('c9', {'p1': [id]}, null));
      await c.photos.hold({id: jpeg});
      api.photoGate = Completer();
      c.photos.release([id]);
      await settle();
      expect(api.photoTries, 1);
      await c.sendWaiting();
      await settle();
      api.photoGate!.complete();
      await settle();
      expect(api.photos, unorderedEquals([id, late]));
      expect(files.files, isEmpty);
    });

    test('a shared phone after a long drive: 15 minutes for the photos, then signed out without a word', () async {
      final c = await inShift(setup: testSetup.copyWith(phone: PhoneKind.shelf));
      now = now.add(const Duration(hours: 5));
      api.photoError = const ShiftApiException(ShiftApiError.network);
      await endCheck(c);
      await c.endShift();
      Future<void> look() async {
        c
          ..pause()
          ..resume();
        await settle();
      }

      now = now.add(const Duration(minutes: 14));
      await look();
      expect(api.user, 'u1');
      now = now.add(const Duration(minutes: 1));
      await look();
      expect(api.user, isNull);
      expect(c.phase, ShiftPhase.signedOut);
      expect(c.signedOutIdle, isFalse, reason: 'a drive did start');
      expect(files.files, hasLength(1), reason: 'goes with the next sign-in');
    });

    test('a shared phone whose end was sent late: the 15 minutes start then, once', () async {
      final c = await inShift(setup: testSetup.copyWith(phone: PhoneKind.shelf));
      api
        ..offline = true
        ..photoError = const ShiftApiException(ShiftApiError.network);
      await endCheck(c);
      await c.endShift();
      expect(api.ended, isEmpty);
      Future<void> look() async {
        c
          ..pause()
          ..resume();
        await settle();
      }

      now = now.add(const Duration(hours: 2));
      api.offline = false;
      await c.sendWaiting();
      await settle();
      expect(api.ended, [shiftId]);
      await look();
      expect(api.user, 'u1', reason: 'the photos could not go before');
      now = now.add(const Duration(minutes: 14));
      await c.sendWaiting();
      await look();
      expect(api.user, 'u1');
      now = now.add(const Duration(minutes: 1));
      await look();
      expect(api.user, isNull);
      expect(files.files, hasLength(1));
    });

    test('a bus screen sends as the bus, whoever is picked', () async {
      api.session = 'bus';
      final c = await inShift();
      await endCheck(c);
      expect(api.photos, hasLength(1));
      api.photoError = const ShiftApiException(ShiftApiError.network);
      await endCheck(c);
      expect(files.files.keys.single, contains('_bus_'));
    });

    test('a photo that cannot be read now is not lost', () async {
      final c = await inShift();
      files.broken = true;
      await endCheck(c);
      expect(files.files, hasLength(1));
      files.broken = false;
      await c.photos.flush();
      expect(api.photos, hasLength(1));
    });
  });

  test('a missing photo never fails a check worked out on the phone', () {
    final r = localChecklistResult(list(ChecklistMoment.shiftStart), const {}, 'x');
    expect((r.passed, r.blockingFailed), (true, false));
  });

  group('screen', () {
    late ShiftController c;
    late int taken;
    ChecklistResult? result;

    Future<void> pump(WidgetTester tester, {Locale locale = const Locale('en'), Uint8List? photo, bool camera = true}) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      taken = 0;
      result = null;
      c = make();
      await tester.pumpWidget(
        localizedApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await Navigator.of(context).push<ChecklistResult>(
                MaterialPageRoute(
                  builder: (_) => ChecklistScreen(
                    api: api,
                    checklist: list(ChecklistMoment.beforeTrip),
                    vehicleId: 'v2',
                    photos: camera ? c.photos : null,
                    takePhoto: (_) async {
                      taken++;
                      return photo;
                    },
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
          locale: locale,
          branded: true,
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    FilledButton send(WidgetTester tester) => tester.widget(find.widgetWithText(FilledButton, 'Send'));

    testWidgets('up to 3 photos, one removed again, each with an ID', (tester) async {
      await pump(tester, photo: jpeg);
      expect(send(tester).onPressed, isNull);
      final take = find.byKey(const Key('photo-take')).first;
      for (var i = 0; i < 3; i++) {
        await tester.tap(take);
        await tester.pumpAndSettle();
      }
      expect(find.byType(Image), findsNWidgets(3));
      expect(find.byKey(const Key('photo-take')), findsOneWidget, reason: 'only the other question takes more');
      await tester.tap(find.byTooltip('Remove this photo').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(result?.passed, isTrue);
      final answers = api.submitted.single.$2;
      expect(answers['p1'], hasLength(2));
      expect(answers['p2'], isEmpty);
      expect(api.photos, answers['p1']);
    });

    testWidgets('"No photo this time" is enough, also for a required one', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('photo-none')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(result?.passed, isTrue);
      expect(api.submitted.single.$2, {'p1': isEmpty, 'p2': isEmpty});
      expect(files.files, isEmpty);
    });

    testWidgets('back from the camera without a photo: nothing changes', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('photo-take')).first);
      await tester.pumpAndSettle();
      expect(taken, 1);
      expect(find.byKey(const Key('photo-none')), findsOneWidget);
    });

    testWidgets('while it is being sent nothing can be changed, no camera opens', (tester) async {
      await pump(tester, photo: jpeg);
      final take = find.byKey(const Key('photo-take')).first;
      await tester.tap(take);
      await tester.pumpAndSettle();
      api.submitGate = Completer();
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pump();
      await tester.tap(take, warnIfMissed: false);
      await tester.tap(find.byTooltip('Remove this photo'), warnIfMissed: false);
      await tester.pump();
      expect(taken, 1);
      api.submitGate!.complete();
      await tester.pumpAndSettle();
      expect(result?.passed, isTrue);
      expect(api.photos, hasLength(1));
    });

    testWidgets('no camera: the check can be sent all the same', (tester) async {
      await pump(tester, camera: false);
      expect(find.byKey(const Key('photo-take')), findsNothing);
      expect(send(tester).onPressed, isNotNull);
    });

    testWidgets('a check that did not go keeps no photo behind, and the next try has new IDs', (tester) async {
      await pump(tester, photo: jpeg);
      await tester.tap(find.byKey(const Key('photo-take')).first);
      await tester.pumpAndSettle();
      api.submitError = const ShiftApiException(ShiftApiError.network);
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(files.files, isEmpty);
      expect(find.byType(Image), findsOneWidget, reason: 'the photo is still on the screen');
      api.submitError = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(api.photos, hasLength(1));
    });

    testWidgets('in Japanese', (tester) async {
      await pump(tester, locale: const Locale('ja'), photo: jpeg);
      expect(findText('写真を撮る'), findsNWidgets(2));
      expect(findText('今回は写真なし'), findsOneWidget);
    });
  });
}
