import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'shift_api.dart';
import 'shift_outbox.dart' show ShiftOutbox;

/// The files of the photos that wait on the phone.
abstract interface class PhotoFiles {
  Future<List<String>> names();
  Future<void> write(String name, Uint8List bytes);

  /// Null when it is gone; throws when it cannot be read.
  Future<Uint8List?> read(String name);
  Future<void> delete(String name);
}

/// In the app's private storage, which no other app reads and no backup
/// copies; never in the phone's photo gallery.
class DiskPhotoFiles implements PhotoFiles {
  DiskPhotoFiles([this._root = getApplicationSupportDirectory]);

  final Future<Directory> Function() _root;

  Future<Directory> _folder() async => Directory('${(await _root()).path}/checklist_photos').create(recursive: true);

  @override
  Future<List<String>> names() async => [
    await for (final f in (await _folder()).list())
      if (f is File) f.uri.pathSegments.last,
  ];

  /// Whole or not at all: under another name until it is written.
  @override
  Future<void> write(String name, Uint8List bytes) async {
    final path = '${(await _folder()).path}/$name';
    final part = await File('$path.part').writeAsBytes(bytes, flush: true);
    await part.rename(path);
  }

  @override
  Future<Uint8List?> read(String name) async {
    final f = File('${(await _folder()).path}/$name');
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> delete(String name) async {
    final f = File('${(await _folder()).path}/$name');
    if (await f.exists()) await f.delete();
  }
}

/// A photo that waits: its file's name says whose session sends it and when
/// it was taken, so there is no second list to keep in step.
class _Waiting {
  const _Waiting(this.name, this.id, this.userId, this.at);

  final String name;
  final String id;
  final String userId;
  final DateTime at;

  static final _form = RegExp(r'^([0-9a-f-]{36})_(.+)_(\d+)\.jpg$');

  static String nameOf(String id, String userId, DateTime at) => '${id}_${userId}_${at.millisecondsSinceEpoch}.jpg';

  static _Waiting? of(String name) {
    final m = _form.firstMatch(name);
    return m == null ? null : _Waiting(name, m[1]!, m[2]!, DateTime.fromMillisecondsSinceEpoch(int.parse(m[3]!)));
  }
}

/// The photos of answered checklists (server#32). A checklist never waits
/// for them: it goes first, with the photos' IDs, and they follow by
/// themselves, one after the other, now or when there is signal. Each goes
/// with the session it was taken in. One the server does not expect (any
/// more) is deleted, and so is one older than [ShiftOutbox.maxAge].
class ChecklistPhotos {
  ChecklistPhotos({
    required this.api,
    required this.runWaits,
    required this.onChanged,
    this._files,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ShiftApi api;

  /// Whether the checklist run with this photo is still on the phone: the
  /// server would not know the photo yet.
  final Future<bool> Function(String id) runWaits;

  /// Called when [waiting] changed.
  final void Function() onChanged;

  /// Null: nothing is stored, photos live as long as the app runs (tests).
  final PhotoFiles? _files;
  final DateTime Function() _clock;

  static const firstRetry = Duration(seconds: 30);
  static const maxRetry = Duration(minutes: 5);

  /// Photos of the signed-in session wait to be sent (as of the last look).
  /// Not those whose checklist still waits itself: they go after it.
  bool waiting = false;

  /// The checklist with these photos is being sent just now. Not kept over a
  /// restart: they are tried then, and the server's answer decides.
  final Set<String> _held = {};

  /// Photos the phone could not store (it is full): sent from here, unless
  /// the app is closed first.
  final Map<String, Uint8List> _unstored = {};

  Timer? _retry;
  Duration _pause = firstRetry;
  Future<void>? _running;

  /// Asked to send while it was sending: looks once more then, as a photo
  /// already passed may be able to go now.
  bool _again = false;
  bool _disposed = false;

  /// Keeps [photos] (by ID) before their checklist is sent. They stay here
  /// until [release] or [drop].
  Future<void> hold(Map<String, Uint8List> photos) async {
    final user = api.sessionUserId;
    if (user == null) return;
    final now = _clock();
    _held.addAll(photos.keys);
    for (final MapEntry(key: id, value: bytes) in photos.entries) {
      final name = _Waiting.nameOf(id, user, now);
      final files = _files;
      if (files == null) {
        _unstored[name] = bytes;
        continue;
      }
      try {
        await files.write(name, bytes);
      } on Object catch (e) {
        debugPrint('Checklist photos: could not store one, kept in memory: $e');
        _unstored[name] = bytes;
      }
    }
  }

  /// Their checklist is with the server, or waits in the outbox: they may go.
  void release(Iterable<String> ids) {
    _held.removeAll(ids);
    unawaited(flush());
  }

  /// Their checklist was not taken: the person may send it again, with new
  /// IDs.
  Future<void> drop(Iterable<String> ids) async {
    for (final p in await _all()) {
      if (ids.contains(p.id)) await _delete(p.name);
    }
    _held.removeAll(ids);
  }

  Future<List<_Waiting>> _all() async {
    List<String> names;
    try {
      names = await _files?.names() ?? const [];
    } on Object catch (e) {
      debugPrint('Checklist photos: cannot read the folder: $e');
      names = const [];
    }
    return [for (final n in {...names, ..._unstored.keys}) ?_Waiting.of(n)]..sort((a, b) => a.at.compareTo(b.at));
  }

  Future<void> _delete(String name) async {
    _unstored.remove(name);
    try {
      await _files?.delete(name);
    } on Object catch (e) {
      debugPrint('Checklist photos: could not delete one: $e');
    }
  }

  /// Looks again whether any of the signed-in session wait.
  Future<void> refresh() async {
    final user = api.sessionUserId;
    var now = false;
    for (final p in await _all()) {
      if (p.userId != user || _held.contains(p.id) || await runWaits(p.id)) continue;
      now = true;
      break;
    }
    if (now == waiting || _disposed) return;
    waiting = now;
    onChanged();
  }

  /// Sends what can go now. One send at a time; a call meanwhile is part of
  /// it.
  Future<void> flush() {
    if (_running != null) _again = true;
    return _running ??= _flush().whenComplete(() => _running = null);
  }

  Future<void> _flush() async {
    do {
      _again = false;
      await _round();
    } while (_again && _retry == null && !_disposed);
  }

  Future<void> _round() async {
    _retry?.cancel();
    _retry = null;
    // Not now: their checklist waits itself, or the file cannot be deleted.
    final passed = <String>{};
    await refresh();
    while (!_disposed) {
      final user = api.sessionUserId;
      if (user == null) break;
      final p = (await _all()).where((p) => p.userId == user && !_held.contains(p.id) && !passed.contains(p.id)).firstOrNull;
      if (p == null) break;
      passed.add(p.id);
      if (await runWaits(p.id)) continue;
      try {
        final bytes = _unstored[p.name] ?? await _files?.read(p.name);
        // Someone else signed in meanwhile: not in their name.
        if (api.sessionUserId != user) break;
        if (bytes != null) await api.sendChecklistPhoto(p.id, bytes);
        _pause = firstRetry;
      } on ShiftApiException catch (e) {
        if (e.mayWait) {
          _retryLater();
          // Busy may be about this photo alone: the others still try.
          if (e.error == ShiftApiError.serverBusy) continue;
          break;
        }
        debugPrint('Checklist photos: the server does not take ${p.id}, deleted: $e');
      } on Object catch (e) {
        debugPrint('Checklist photos: could not read one, tried again: $e');
        _retryLater();
        continue;
      }
      await _delete(p.name);
    }
    await refresh();
  }

  void _retryLater() {
    if (_disposed || _retry != null) return;
    _retry = Timer(_pause, () {
      _retry = null;
      unawaited(flush());
    });
    _pause = _pause * 2 > maxRetry ? maxRetry : _pause * 2;
  }

  /// Deletes everyone's photos that waited too long, and what an interrupted
  /// write left. Only after an answer of the server, as the outbox does it
  /// ([ShiftOutbox.dropOld]): this trusts the phone's clock.
  Future<void> dropOld() async {
    final now = _clock();
    for (final p in await _all()) {
      if (!_held.contains(p.id) && now.difference(p.at).abs() > ShiftOutbox.maxAge) await _delete(p.name);
    }
    final files = _files;
    if (files != null && _held.isEmpty) {
      try {
        for (final n in await files.names()) {
          if (n.endsWith('.part')) await files.delete(n);
        }
      } on Object {
        // Next time.
      }
    }
    await refresh();
  }

  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _retry = null;
  }
}
