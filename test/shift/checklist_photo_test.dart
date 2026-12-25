import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:buspilot_vehicle/src/shift/checklist_photo.dart';
import 'package:buspilot_vehicle/src/shift/checklist_photo_api.dart';
import 'package:buspilot_vehicle/src/shift/checklist_photos.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart' show StorageException;

/// A checklist photo as it leaves the phone (server#32).
void main() {
  /// A camera's picture: lying, with the place and phone in its metadata.
  Uint8List cameraJpeg({int width = 1920, int height = 1080, int orientation = 6}) {
    final p = img.Image(width: width, height: height);
    img.fillRect(p, x1: 0, y1: 0, x2: width ~/ 2, y2: height, color: img.ColorRgb8(220, 20, 20));
    p.exif.imageIfd.orientation = orientation;
    p.exif.imageIfd['Make'] = 'SecretMaker';
    p.exif.gpsIfd['GPSLatitudeRef'] = 'N';
    p.exif.gpsIfd.gpsLatitude = 34.69;
    return img.encodeJpg(p);
  }

  test('upright, at most 1600 long, and nothing but the picture', () {
    final from = cameraJpeg();
    expect(latin1.decode(from), contains('SecretMaker'), reason: 'the test picture has metadata');
    final out = shrinkPhoto(from)!;
    final p = img.decodeJpg(out)!;
    expect((p.width, p.height), (900, 1600));
    expect(p.exif.isEmpty, isTrue);
    expect(latin1.decode(out), isNot(contains('Exif')));
    expect(latin1.decode(out), isNot(contains('SecretMaker')));
    // Turned by 90 degrees: the red left half is on top now.
    expect(p.getPixel(450, 100).r, greaterThan(150));
    expect(p.getPixel(450, 1500).r, lessThan(60));
  });

  test('a small picture keeps its size', () {
    final p = img.decodeJpg(shrinkPhoto(cameraJpeg(width: 640, height: 480, orientation: 1))!)!;
    expect((p.width, p.height), (640, 480));
  });

  test('a picture full of detail still fits the server\'s limit', () {
    final r = Random(1);
    final p = img.Image(width: 1600, height: 1600);
    for (final x in p) {
      x.setRgb(r.nextInt(256), r.nextInt(256), r.nextInt(256));
    }
    expect(shrinkPhoto(img.encodeJpg(p, quality: 95))?.length ?? 0, lessThanOrEqualTo(photoMaxBytes));
  });

  test('no picture: none', () => expect(shrinkPhoto(Uint8List.fromList([1, 2, 3])), isNull));

  test('the answers of the storage service', () {
    ShiftApiError? of(String? status, {String message = '', String? error}) => photoError(StorageException(message, statusCode: status, error: error))?.error;
    expect(photoError(const StorageException('The resource already exists', statusCode: '409', error: 'Duplicate')), isNull);
    expect(of('403', message: 'new row violates row-level security policy', error: 'Unauthorized'), ShiftApiError.notAllowed);
    // The same code for a session that is over: never dropped for it.
    expect(of('403', message: '"exp" claim timestamp check failed', error: 'Unauthorized'), ShiftApiError.signedOut);
    expect(of('413'), ShiftApiError.refused);
    expect(of('415'), ShiftApiError.refused);
    expect(of('400', message: 'anything unclear'), ShiftApiError.serverBusy);
    expect(of('404', message: 'Bucket not found'), ShiftApiError.serverBusy);
    expect(of('503'), ShiftApiError.serverBusy);
    expect(of('429'), ShiftApiError.serverBusy);
    expect(of('_ClientSocketException'), ShiftApiError.network);
  });

  test('the files on the phone', () async {
    final root = await Directory.systemTemp.createTemp('photos');
    addTearDown(() => root.delete(recursive: true));
    final files = DiskPhotoFiles(() async => root);
    expect(await files.names(), isEmpty);
    await files.write('a.jpg', Uint8List.fromList([1, 2]));
    expect(await files.names(), ['a.jpg']);
    expect(await files.read('a.jpg'), [1, 2]);
    await files.delete('a.jpg');
    await files.delete('a.jpg');
    expect(await files.read('a.jpg'), isNull);
  });
}
