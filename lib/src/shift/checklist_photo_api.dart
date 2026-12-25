import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../check/system_check_api.dart' show EngineTokens;
import 'shift_api.dart';

/// Where the server keeps checklist photos (server#32): a private bucket.
const checklistPhotoBucket = 'checklist-photos';

/// How long one photo may take on a weak signal.
const photoSendTimeout = Duration(minutes: 2);

/// Sends the photo [id] of a checklist run the server has. Sent again after
/// a lost reply, it is there already: fine. [ShiftApiError.notAllowed]: the
/// server does not expect it (any more).
Future<void> uploadChecklistPhoto(SupabaseClient client, EngineTokens tokens, String id, Uint8List jpeg) => SupabaseShiftApi.guard(
  tokens,
  () async {
    try {
      await client.storage.from(checklistPhotoBucket).uploadBinary(
        '$id.jpg',
        jpeg,
        fileOptions: const FileOptions(contentType: 'image/jpeg'),
      );
    } on StorageException catch (e) {
      final error = photoError(e);
      if (error != null) throw error;
    }
  },
  user: () => client.auth.currentUser?.id,
  timeout: photoSendTimeout,
);

/// Maps an answer of the storage service; null: the photo is there already.
/// It answers 403 both to a photo it does not expect and to a session it
/// does not take, and only the text tells them apart. Anything unclear is
/// read as the session: tried again, never dropped.
@visibleForTesting
ShiftApiException? photoError(StorageException e) {
  final status = int.tryParse(e.statusCode ?? '');
  if (status == 409 || e.error == 'Duplicate') return null;
  if (e.message.contains('row-level security')) return ShiftApiException(ShiftApiError.notAllowed, e.message);
  return switch (status) {
    // The library gives the kind of a connection error in its place.
    null => ShiftApiException(ShiftApiError.network, e.message),
    401 || 403 => ShiftApiException(ShiftApiError.signedOut, e.message),
    408 || 429 || 544 => ShiftApiException(ShiftApiError.serverBusy, e.message),
    >= 500 => ShiftApiException(ShiftApiError.serverBusy, e.message),
    _ => ShiftApiException(ShiftApiError.refused, e.message),
  };
}
