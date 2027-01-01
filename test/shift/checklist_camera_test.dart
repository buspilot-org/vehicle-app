import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:buspilot_vehicle/src/shift/checklist_camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../helpers/localized_app.dart';

/// A camera that needs no phone.
class _FakeCamera extends CameraPlatform {
  _FakeCamera({this.error, this.file});

  PlatformException? error;
  File? file;
  int asked = 0;
  int opened = 0;
  int closed = 0;
  bool? audio;
  String? name;

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
    CameraDescription(name: 'front', lensDirection: CameraLensDirection.front, sensorOrientation: 0),
    CameraDescription(name: 'back', lensDirection: CameraLensDirection.back, sensorOrientation: 90),
  ];

  @override
  Future<int> createCameraWithSettings(CameraDescription description, MediaSettings settings) async {
    asked++;
    if (error != null) throw CameraException(error!.code, null);
    name = description.name;
    audio = settings.enableAudio;
    return ++opened;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(CameraInitializedEvent(cameraId, 1920, 1080, ExposureMode.auto, false, FocusMode.auto, false));

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => Stream.fromFuture(Completer<CameraErrorEvent>().future);

  @override
  Stream<CameraClosingEvent> onCameraClosing(int cameraId) => const Stream.empty();

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() => held.stream;

  final held = StreamController<DeviceOrientationChangedEvent>.broadcast();

  @override
  Future<void> initializeCamera(int cameraId, {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {}

  final turned = <DeviceOrientation>[];

  @override
  Future<void> lockCaptureOrientation(int cameraId, DeviceOrientation orientation) async => turned.add(orientation);

  @override
  Widget buildPreview(int cameraId) => const SizedBox.expand();

  @override
  Future<XFile> takePicture(int cameraId) async => XFile(file!.path);

  @override
  Future<void> dispose(int cameraId) async => cameraId > 0 ? closed++ : null;
}

void main() {
  Uint8List? result;
  var back = false;

  Future<void> open(WidgetTester tester, _FakeCamera camera) async {
    CameraPlatform.instance = camera;
    result = null;
    back = false;
    await tester.pumpWidget(
      localizedApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await openChecklistCamera(context);
              back = true;
            },
            child: const Text('open'),
          ),
        ),
        branded: true,
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final (code, text, button) in [
    ('CameraAccessDenied', 'may not use the camera', 'Open the device\'s settings'),
    ('cameraNotFound', 'cannot be used right now', 'Try again'),
  ]) {
    testWidgets('$code: the check can be sent all the same', (tester) async {
      await open(tester, _FakeCamera(error: PlatformException(code: code)));
      expect(find.textContaining(text), findsOneWidget);
      expect(find.text(button), findsOneWidget);
      await tester.tap(find.text('Back to the check'));
      await tester.pumpAndSettle();
      expect((back, result), (true, null));
    });
  }

  testWidgets('after a "no" it asks again only once it was allowed in the settings', (tester) async {
    var granted = 0;
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => granted);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final camera = _FakeCamera(error: PlatformException(code: 'CameraAccessDenied'));
    await open(tester, camera);
    Future<void> leaveAndReturn() async {
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }
    }

    for (var i = 0; i < 3; i++) {
      await leaveAndReturn();
    }
    expect(camera.asked, 1);
    granted = 1;
    camera.error = null;
    await leaveAndReturn();
    expect(camera.asked, 2);
    expect(find.byKey(const Key('photo-shutter')), findsOneWidget);

    // Away: the camera is let go, and opened again after it.
    await leaveAndReturn();
    expect((camera.opened, camera.closed), (2, 1));
  });

  testWidgets('on an iPad the picture is turned as the app is, and a camera taken away is explained', (tester) async {
    const window = MethodChannel('org.buspilot.vehicle/window');
    final messenger = tester.binding.defaultBinaryMessenger;
    var shown = 'landscapeRight';
    messenger.setMockMethodCallHandler(window, (call) async => call.method == 'orientation' ? shown : 0.0);
    addTearDown(() => messenger.setMockMethodCallHandler(window, null));
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final camera = _FakeCamera();
    await open(tester, camera);
    expect(camera.turned, [DeviceOrientation.landscapeRight]);

    shown = 'portraitUp';
    tester.view.physicalSize = const Size(1600, 2400);
    addTearDown(tester.view.reset);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(camera.turned, [DeviceOrientation.landscapeRight, DeviceOrientation.portraitUp]);

    // Half a turn: the screen keeps its size.
    shown = 'landscapeLeft';
    camera.held.add(const DeviceOrientationChangedEvent(DeviceOrientation.landscapeLeft));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(camera.turned.last, DeviceOrientation.landscapeLeft);

    Future<void> blocked(bool on) async {
      await messenger.handlePlatformMessage(window.name, window.codec.encodeMethodCall(MethodCall('cameraBlocked', on)), (_) {});
      await tester.pump();
    }

    expect(find.byKey(const Key('camera-blocked')), findsNothing);
    await blocked(true);
    expect(find.byKey(const Key('camera-blocked')), findsOneWidget);
    await tester.tap(find.byKey(const Key('photo-shutter')));
    await tester.pump();
    expect(find.byKey(const Key('camera-blocked')), findsOneWidget, reason: 'no photo is tried');
    await blocked(false);
    expect(find.byKey(const Key('camera-blocked')), findsNothing);

    // Behind another app the camera is closed: iOS never takes that one back.
    await blocked(true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(camera.opened, 2);
    expect(find.byKey(const Key('camera-blocked')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('elsewhere the camera turns by itself, as before', (tester) async {
    final camera = _FakeCamera();
    await open(tester, camera);
    expect(camera.opened, 1);
    expect(camera.turned, isEmpty);
  });

  testWidgets('take, take again, use: a small photo comes back, the camera\'s file does not stay', (tester) async {
    late File file;
    void shoot() => file = File('${Directory.systemTemp.path}/crew-camera-${Random().nextInt(1 << 32)}.jpg')
      ..writeAsBytesSync(img.encodeJpg(img.Image(width: 1920, height: 1080)));
    shoot();
    final camera = _FakeCamera(file: file);
    await open(tester, camera);
    expect((camera.name, camera.audio), ('back', false));

    Future<void> take() async {
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('photo-shutter')));
        for (var i = 0; i < 100 && find.byKey(const Key('photo-use')).evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
    }

    await take();
    expect(file.existsSync(), isFalse);
    expect(camera.closed, 1);
    shoot();
    camera.file = file;
    await tester.tap(find.byKey(const Key('photo-again')));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(camera.opened, 2);
    await take();
    await tester.tap(find.byKey(const Key('photo-use')));
    await tester.pumpAndSettle();
    expect(back, isTrue);
    expect(img.decodeJpg(result!)!.width, 1600);
    expect(file.existsSync(), isFalse);
  });
}
