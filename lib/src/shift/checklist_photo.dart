
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// A photo's longest side as it leaves the phone, in pixels.
const photoLongSide = 1600;

/// The most a photo may weigh; the server takes 1 MiB (server#32).
const photoMaxBytes = 1000 * 1000;

/// The camera's picture [bytes] as it is sent (server#32): upright, at most
/// [photoLongSide] long, a new JPEG that carries the picture only. Place,
/// time, phone model and whatever else the camera wrote stay behind. Null
/// when it is no picture the phone can read.
Uint8List? shrinkPhoto(Uint8List bytes) {
  final img.Image? read;
  try {
    read = img.decodeImage(bytes);
  } on Object {
    // A damaged file: the decoder throws errors of several kinds.
    return null;
  }
  if (read == null) return null;
  var p = img.bakeOrientation(read);
  if (p.width > photoLongSide || p.height > photoLongSide) {
    p = img.copyResize(
      p,
      width: p.width >= p.height ? photoLongSide : null,
      height: p.width >= p.height ? null : photoLongSide,
      interpolation: img.Interpolation.average,
    );
  }
  p
    ..exif = img.ExifData()
    ..iccProfile = null
    ..textData = null;
  for (final quality in const [80, 65, 50, 35]) {
    final out = img.encodeJpg(p, quality: quality);
    if (out.length <= photoMaxBytes) return out;
  }
  return null;
}

/// [shrinkPhoto] beside the screen, which stays responsive.
Future<Uint8List?> shrinkPhotoAside(Uint8List bytes) => compute(shrinkPhoto, bytes);
