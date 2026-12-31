import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path_provider/path_provider.dart';

import 'recorded_drive.dart';

/// Keeps the recorded drives, one file each in the app's own storage, which
/// is in no backup (vehicle-app#259).
class DriveStore {
  DriveStore([this._root = getApplicationSupportDirectory]);

  final Future<Directory> Function() _root;
  static const _draft = 'draft.json';

  Future<Directory> _dir() async => Directory('${(await _root()).path}/test_drives');

  /// Newest first. A drive whose recording was cut off (the phone went out)
  /// is there up to its last kept part.
  Future<List<RecordedDrive>> load() async {
    final dir = await _dir();
    if (!await dir.exists()) return [];
    final draft = File('${dir.path}/$_draft');
    try {
      if (await draft.exists()) {
        final cutOff = await _read(draft);
        final whole = File('${dir.path}/${cutOff?.id}.json');
        // Not over the whole one, when only the draft was left to delete.
        // Renamed, as a full phone could not write it again.
        cutOff == null || await whole.exists() ? await draft.delete() : await draft.rename(whole.path);
      }
    } on Object catch (e) {
      debugPrint('Draft not taken over (${e.runtimeType})');
    }
    final drives = <RecordedDrive>[];
    await for (final f in dir.list()) {
      if (f is! File || !f.path.endsWith('.json') || f.path.endsWith('/$_draft')) continue;
      final d = await _read(f);
      if (d != null) drives.add(d);
    }
    return drives..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
  }

  Future<RecordedDrive?> _read(File f) async {
    try {
      return RecordedDrive.fromJson((jsonDecode(await f.readAsString()) as Map).cast<String, Object?>());
    } on Object catch (e) {
      debugPrint('Recorded drive not read (${e.runtimeType})');
      return null;
    }
  }

  Future<void> save(RecordedDrive d) => _write('${d.id}.json', d);

  /// What is recorded so far; [load] takes it over if the app ends before
  /// [forgetDraft].
  Future<void> saveDraft(RecordedDrive d) => _write(_draft, d);

  Future<void> forgetDraft() => _delete(_draft);
  Future<void> delete(String id) => _delete('$id.json');

  Future<void> _write(String name, RecordedDrive d) async {
    final dir = await _dir();
    await dir.create(recursive: true);
    // Whole or not at all.
    final part = File('${dir.path}/$name.part');
    await part.writeAsString(jsonEncode(d.toJson()), flush: true);
    await part.rename('${dir.path}/$name');
  }

  Future<void> _delete(String name) async {
    final f = File('${(await _dir()).path}/$name');
    if (await f.exists()) await f.delete();
  }
}
