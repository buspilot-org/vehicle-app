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

  final PlatformException? error;
  File? file;
  int opened = 0;
  int closed = 0;
  bool? audio;

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
    CameraDescription(name: 'front', lensDirection: CameraLensDirection.front, sensorOrientation: 0),
    CameraDescription(name: 'back', lensDirection: CameraLensDirection.back, sensorOrientation: 90),
  ];

  @override
  Future<int> createCameraWithSettings(CameraDescription description, MediaSettings settings) async {
    if (error != null) throw CameraException(error!.code, null);
    expect(description.name, 'back');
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
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() => const Stream.empty();

  @override
  Future<void> initializeCamera(int cameraId, {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {}

  @override
  Widget buildPreview(int cameraId) => const SizedBox.expand();

  @override
  Future<XFile> takePicture(int cameraId) async => XFile(file!.path);

  @override
  Future<void> dispose(int cameraId) async => closed++;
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
    ('CameraAccessDenied', 'may not use the camera', 'Open the phone\'s settings'),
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

  testWidgets('take, take again, use: a small photo comes back, the camera\'s file does not stay', (tester) async {
    late File file;
    void shoot() => file = File('${Directory.systemTemp.path}/crew-camera-${Random().nextInt(1 << 32)}.jpg')
      ..writeAsBytesSync(img.encodeJpg(img.Image(width: 1920, height: 1080)));
    shoot();
    final camera = _FakeCamera(file: file);
    await open(tester, camera);
    expect(camera.audio, isFalse);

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
