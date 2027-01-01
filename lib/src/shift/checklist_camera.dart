import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../device/ios_window.dart';
import '../device/iphone.dart';
import '../l10n/l10n.dart';
import '../ui/theme.dart';
import 'checklist_photo.dart';

/// Takes one photo for a checklist and returns it ready to send
/// ([shrinkPhoto]); null when the person went back without one.
typedef TakePhoto = Future<Uint8List?> Function(BuildContext context);

/// The app's own camera screen (server#32). Not the phone's camera app: that
/// may put the picture in the gallery, is not there on a dedicated phone,
/// and Android may close Crew behind it, with the answers given so far.
Future<Uint8List?> openChecklistCamera(BuildContext context) =>
    Navigator.of(context).push<Uint8List>(MaterialPageRoute(builder: (_) => const ChecklistCameraScreen()));

class ChecklistCameraScreen extends StatefulWidget {
  const ChecklistCameraScreen({super.key});

  @override
  State<ChecklistCameraScreen> createState() => _ChecklistCameraScreenState();
}

enum _Problem { denied, unavailable }

class _ChecklistCameraScreenState extends State<ChecklistCameraScreen> with WidgetsBindingObserver {
  CameraController? _camera;
  _Problem? _problem;
  bool _opening = false;
  bool _taking = false;
  Uint8List? _photo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_clearLeftovers());
    unawaited(_open());
  }

  /// Pictures with the camera's metadata, left in the cache when the app was
  /// closed in the middle of taking one.
  Future<void> _clearLeftovers() async {
    try {
      await for (final f in (await getTemporaryDirectory()).list()) {
        final name = f.uri.pathSegments.last;
        if (f is File && name.startsWith('CAP') && name.endsWith('.jpg')) await f.delete();
      }
    } on Object {
      // Next time; the phone also clears its cache.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _turnAgain?.cancel();
    unawaited(_camera?.dispose());
    super.dispose();
  }

  /// The camera is let go in the background and opened again after it, also
  /// when it was allowed in the settings meanwhile.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The permission question itself pauses the app: not then.
    if (_opening) return;
    if (state == AppLifecycleState.resumed) {
      unawaited(_resumed());
    } else if (state != AppLifecycleState.detached && !_taking) {
      unawaited(_close());
    }
  }

  Future<void> _resumed() async {
    if (_camera != null || _photo != null || _taking) return;
    // Opening asks for the permission, and that question itself pauses the
    // app: after a "no" only when it was allowed in the settings.
    if (_problem == _Problem.denied && !await Permission.camera.isGranted) return;
    if (mounted) await _open();
  }

  Future<void> _close() async {
    final c = _camera;
    if (c == null) return;
    setState(() => _camera = null);
    await c.dispose();
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    CameraController? c;
    try {
      final all = await availableCameras();
      final back = all.where((d) => d.lensDirection == CameraLensDirection.back).firstOrNull ?? all.firstOrNull;
      if (back == null) throw CameraException('none', null);
      c = CameraController(back, ResolutionPreset.veryHigh, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await c.initialize();
      await _turnWithApp(c);
      if (!mounted) return unawaited(c.dispose());
      _followTurns(c);
      setState(() {
        _camera = c;
        _problem = null;
      });
    } on Object catch (e) {
      debugPrint('Checklist camera: not opened: $e');
      unawaited(c?.dispose().catchError((_) {}));
      if (mounted) {
        final denied = e is CameraException && e.code.startsWith('CameraAccess');
        setState(() => _problem = denied ? _Problem.denied : _Problem.unavailable);
      }
    } finally {
      _opening = false;
    }
  }

  /// On an iPhone or iPad the picture follows the app, not the way the device
  /// is held: lying flat or with rotation locked, these differ
  /// (vehicle-app#303).
  Future<void> _turnWithApp(CameraController c) async {
    final shown = await IosWindow.orientation();
    if (shown == null || c.value.lockedCaptureOrientation == shown) return;
    try {
      await c.lockCaptureOrientation(shown);
    } on Object catch (e) {
      // Also when the camera was let go meanwhile.
      debugPrint('Checklist camera: not turned: $e');
    }
  }

  /// From one landscape to the other the screen keeps its size, so
  /// [didChangeMetrics] may not come; the camera tells that the device turned.
  void _followTurns(CameraController c) {
    var held = c.value.deviceOrientation;
    c.addListener(() {
      if (c.value.deviceOrientation == held) return;
      held = c.value.deviceOrientation;
      didChangeMetrics();
    });
  }

  @override
  void didChangeMetrics() {
    if (!onIphone || !mounted) return;
    _turnNow();
    // Once more when the turn is over.
    _turnAgain?.cancel();
    _turnAgain = Timer(const Duration(milliseconds: 600), _turnNow);
  }

  Timer? _turnAgain;

  void _turnNow() {
    final c = _camera;
    if (c != null && !_taking) unawaited(_turnWithApp(c));
  }

  Future<void> _take() async {
    final c = _camera;
    // Taken away by iOS: the screen says why, and no picture would come.
    if (c == null || _taking || IosWindow.cameraBlocked.value) return;
    setState(() => _taking = true);
    Uint8List? photo;
    try {
      final file = File((await c.takePicture()).path);
      try {
        photo = await shrinkPhotoAside(await file.readAsBytes());
      } finally {
        // The original has the camera's metadata: it never stays.
        await file.delete();
      }
    } on Object catch (e) {
      debugPrint('Checklist camera: no photo: $e');
    }
    if (!mounted) return;
    setState(() {
      _taking = false;
      _photo = photo;
      if (photo == null) _problem = _Problem.unavailable;
    });
    await _close();
  }

  void _again() {
    setState(() {
      _photo = null;
      _problem = null;
    });
    unawaited(_open());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final photo = _photo;
    return Scaffold(
      appBar: AppBar(title: Text(l.checklistPhotoTake)),
      body: SafeArea(
        child: photo != null
            ? _review(context, photo)
            : _problem != null
            ? _message(context, _problem!)
            : _live(context),
      ),
    );
  }

  Widget _live(BuildContext context) {
    final l = context.l10n;
    final c = _camera;
    return Column(
      children: [
        Expanded(
          child: ColoredBox(
            color: Colors.black,
            child: CameraBlockedNotice(
              child: Center(child: c == null || _taking ? const CircularProgressIndicator() : CameraPreview(c)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Text(_taking ? l.photoPreparing : l.photoHint, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: FilledButton.icon(
            key: const Key('photo-shutter'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(72)),
            onPressed: c == null || _taking ? null : _take,
            icon: const Icon(Icons.photo_camera),
            label: Text(l.photoShutter),
          ),
        ),
      ],
    );
  }

  Widget _review(BuildContext context, Uint8List photo) {
    final l = context.l10n;
    return Column(
      children: [
        Expanded(
          child: ColoredBox(
            color: Colors.black,
            child: Center(child: Image.memory(photo, fit: BoxFit.contain, semanticLabel: l.photoNumber(1))),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: FilledButton(
            key: const Key('photo-use'),
            onPressed: () => Navigator.of(context).pop(photo),
            child: Text(l.photoUse),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: TextButton(
            key: const Key('photo-again'),
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(tapTarget)),
            onPressed: _again,
            child: Text(l.photoAgain),
          ),
        ),
      ],
    );
  }

  Widget _message(BuildContext context, _Problem problem) {
    final l = context.l10n;
    final denied = problem == _Problem.denied;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(denied ? l.photoDenied : l.photoUnavailable, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 24),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.photoBack)),
        const SizedBox(height: 8),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(tapTarget)),
          onPressed: denied ? openAppSettings : _again,
          child: Text(denied ? l.photoSettings : l.retryButton),
        ),
      ],
    );
  }
}
