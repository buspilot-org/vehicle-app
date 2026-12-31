import 'dart:async';

import 'package:flutter/foundation.dart';

import 'drive_fix.dart';
import 'drive_recorder.dart';
import 'drive_store.dart';
import 'recorded_drive.dart';
import 'test_drive.dart';

/// The recorded drives of this phone and the recording that is on
/// (vehicle-app#259). Not a widget: a recording goes on when its page closes.
class TestDrives extends ChangeNotifier {
  TestDrives({DriveStore? store, this.events = drivePositionEvents, DateTime Function()? clock}) : _store = store ?? DriveStore(), _clock = clock ?? DateTime.now;

  final DriveStore _store;
  final DateTime Function() _clock;

  /// The phone's positions; tests give their own.
  final Stream<Object?> Function({required String title, required String text}) events;

  /// Newest first; null until read.
  List<RecordedDrive>? drives;

  /// The recording that is on.
  DriveRecorder? get recorder => _recorder;
  DriveRecorder? _recorder;
  StreamSubscription<DriveFix>? _sub;
  Timer? _keep;

  /// What is recorded is kept at least this often, should the phone go out.
  static const keepEvery = Duration(seconds: 30);

  /// File work, one after the other.
  Future<void> _work = Future.value();

  Future<T> _then<T>(Future<T> Function() f) {
    final done = _work.then((_) => f());
    _work = done.then<void>((_) {}, onError: (Object _) {});
    return done;
  }

  Future<void> load() async {
    // The draft on the phone is this recording's: not a drive cut off.
    if (_recorder != null || drives != null) return;
    try {
      drives = await _then(_store.load);
    } on Object catch (e) {
      debugPrint('Recorded drives not read (${e.runtimeType})');
      drives ??= [];
    }
    _notify();
  }

  Stream<DriveFix> _positions(String title, String text) => events(title: title, text: text)
      .map((e) => DriveFix.fromEvent(e, _clock()))
      .where((f) => f != null)
      .cast<DriveFix>();

  /// Starts recording; [title] and [text] are for Android's notification.
  Future<void> record({required String title, required String text}) async {
    if (_recorder != null) return;
    await load();
    if (_recorder != null || _disposed) return;
    final r = _recorder = DriveRecorder(clock: _clock);
    _sub = _positions(title, text).listen(r.add, onError: (Object e) => debugPrint('recording: $e'));
    _keep = Timer.periodic(keepEvery, (_) => unawaited(_keepDraft()));
    _notify();
  }

  StopMark stopHere() {
    final mark = _recorder?.stopHere() ?? StopMark.notStanding;
    if (mark == StopMark.marked) unawaited(_keepDraft());
    return mark;
  }

  Future<void> _keepDraft() async {
    final d = _recorder?.drive();
    if (d == null) return;
    try {
      await _then(() => _store.saveDraft(d));
    } on Object catch (e) {
      debugPrint('Recording not kept (${e.runtimeType})');
    }
  }

  /// Ends the recording and keeps it; null when it is too short to keep.
  /// Throws when the phone cannot store it: the recording is still on then.
  Future<RecordedDrive?> finish() async {
    final r = _recorder;
    if (r == null) return null;
    final d = r.drive();
    if (d != null) await _then(() => _store.save(d));
    if (!identical(_recorder, r)) return d;
    _recorder = null;
    _stopRecording();
    if (d != null) drives = [d, ...?drives];
    _notify();
    r.dispose();
    try {
      await _then(_store.forgetDraft);
    } on Object catch (e) {
      debugPrint('Draft not deleted (${e.runtimeType})');
    }
    return d;
  }

  void _stopRecording() {
    unawaited(_sub?.cancel());
    _sub = null;
    _keep?.cancel();
    _keep = null;
  }

  /// [d] with other names.
  Future<void> update(RecordedDrive d) async {
    await _then(() => _store.save(d));
    drives = [for (final o in drives ?? <RecordedDrive>[]) o.id == d.id ? d : o];
    _notify();
  }

  Future<void> delete(RecordedDrive d) async {
    await _then(() => _store.delete(d.id));
    drives = [for (final o in drives ?? <RecordedDrive>[]) if (o.id != d.id) o];
    _notify();
  }

  TestDrive drive(RecordedDrive d, {required String title, required String text}) => TestDrive.driven(d, _positions(title, text), clock: _clock);

  TestDrive play(RecordedDrive d) => TestDrive.played(d, clock: _clock);

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_keepDraft());
    _stopRecording();
    _recorder?.dispose();
    _recorder = null;
    super.dispose();
  }
}
