import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../device/device_channel.dart';
import '../shift/shift_api.dart';

/// Push for the crew (vehicle-app#213): "there is a notice from the office",
/// never its text. The engine sends; the app registers its target and shows
/// the notices itself.
abstract class PushService {
  /// Whether push works in this build and on this phone.
  bool get available;

  /// This phone's push target, or null: not allowed to notify, no
  /// connection, no Play services.
  Future<String?> token();

  /// The target changed.
  Stream<String> get tokenRefresh;

  /// Gives this phone's target up; false when that did not work (no
  /// connection).
  Future<bool> unregister();

  /// Names the quiet notification channel the engine sends to.
  Future<void> nameChannel(String name);

  /// A notice came while the app is in front: Android shows nothing then.
  Stream<void> get arrived;

  /// The person tapped the notification (also the one that started the app).
  Stream<void> get opened;
}

/// No Firebase config in the build, no Android phone, or a test.
class NoPushService implements PushService {
  const NoPushService();

  @override
  bool get available => false;
  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get tokenRefresh => const Stream.empty();
  @override
  Future<bool> unregister() async => true;
  @override
  Future<void> nameChannel(String name) async {}
  @override
  Stream<void> get arrived => const Stream.empty();
  @override
  Stream<void> get opened => const Stream.empty();
}

/// Firebase Cloud Messaging, as in the rider app: the target is the Firebase
/// Installation ID (firebase_messaging 17, `register()`).
class FcmPushService implements PushService {
  FcmPushService._(this._messaging);

  final FirebaseMessaging _messaging;

  /// The type in the message's data (the engine's `alerts/crew.ts`).
  static const noticeType = 'crew_notice';

  /// Starts Firebase with the config the build has
  /// (`android/app/google-services.json`). Without one, or where it does
  /// not start, the app works as before, without push.
  static Future<PushService> create() async {
    if (kIsWeb || !Platform.isAndroid) return const NoPushService();
    try {
      await Firebase.initializeApp();
      return FcmPushService._(FirebaseMessaging.instance);
    } catch (e) {
      debugPrint('Push off: Firebase did not start (${e.runtimeType})');
      return const NoPushService();
    }
  }

  @override
  bool get available => true;

  @override
  Future<String?> token() async {
    try {
      final settings = await _messaging.getNotificationSettings();
      if (settings.authorizationStatus != AuthorizationStatus.authorized) return null;
      final id = _messaging.onRegistered.first.timeout(const Duration(seconds: 20));
      // An error of register() must not leave this one unhandled.
      unawaited(id.then<void>((_) {}, onError: (_) {}));
      await _messaging.register();
      return await id;
    } catch (e) {
      debugPrint('No push target now (${e.runtimeType})');
      return null;
    }
  }

  @override
  Stream<String> get tokenRefresh => _messaging.onRegistered.handleError((Object e) => debugPrint('Push registration failed (${e.runtimeType})'));

  @override
  Future<bool> unregister() async {
    try {
      await _messaging.unregister().timeout(const Duration(seconds: 20));
      return true;
    } catch (e) {
      debugPrint('Push target not given up (${e.runtimeType})');
      return false;
    }
  }

  @override
  Future<void> nameChannel(String name) async {
    try {
      await DeviceChannel().createNoticeChannel(name);
    } catch (e) {
      debugPrint('Notification channel not made (${e.runtimeType})');
    }
  }

  static bool _isNotice(RemoteMessage m) => m.data['type'] == noticeType;

  @override
  Stream<void> get arrived => FirebaseMessaging.onMessage.where(_isNotice);

  @override
  Stream<void> get opened async* {
    try {
      final first = await _messaging.getInitialMessage();
      if (first != null && _isNotice(first)) yield null;
    } catch (_) {
      // Started without a notification.
    }
    yield* FirebaseMessaging.onMessageOpenedApp.where(_isNotice);
  }
}

/// Whose pushes this phone gets: the signed-in person's, nobody's after
/// their sign-out, however that happens (by hand, by itself on a shared
/// phone, a cancelled card, setting up again).
///
/// The server ties a target to the sign-in. At sign-out the app takes it
/// off there and gives the target up on the phone too, so that it is gone
/// also when one of the two finds no connection; giving up is tried again
/// until it worked ([forget]).
class CrewPush {
  CrewPush(Future<PushService> service, {SharedPreferencesAsync? prefs}) : _service = service, _prefs = prefs ?? SharedPreferencesAsync();

  final Future<PushService> _service;
  final SharedPreferencesAsync _prefs;

  /// Set while this phone may hold a registered target.
  static const key = 'push.registered';

  Future<PushService> get service => _service;

  /// One change after the other, so that a sign-out and the next sign-in
  /// never overtake each other.
  Future<void> _tail = Future<void>.value();
  Future<T> _locked<T>(Future<T> Function() f) {
    final r = _tail.then((_) => f());
    _tail = r.then<void>((_) {}, onError: (Object _) {});
    return r;
  }

  /// What the server was told last: for whom, which target.
  String? _told;

  /// Registers this phone for [who] with [tell] as long as [still] holds
  /// (the same person is signed in). True once the server has it. [token]:
  /// the target the phone just named; without it, the phone is asked. The
  /// phone names it after every such question too: a target the server has
  /// for [who] is not told again, or the two would go on without end.
  Future<bool> register(Future<void> Function(String token) tell, {required String who, required bool Function() still, String? token}) => _locked(() async {
    final s = await _service;
    if (!s.available || !still()) return false;
    await _prefs.setBool(key, true);
    final target = token ?? await s.token();
    if (target == null || !still()) return false;
    if (_told == '$who $target') return true;
    try {
      await tell(target);
      _told = '$who $target';
      return true;
    } on ShiftApiException {
      return false;
    }
  });

  /// Right before a sign-out; [tell] takes the target off the server.
  Future<void> remove(Future<void> Function()? tell) => _locked(() async {
    _told = null;
    if (await _prefs.getBool(key) != true) return;
    try {
      await tell?.call();
    } on ShiftApiException {
      // The phone gives its target up below; the engine then drops it.
    }
    await _giveUp();
  });

  /// Nobody is signed in: gives up a target still held.
  Future<void> forget() => remove(null);

  Future<void> _giveUp() async {
    if (await (await _service).unregister()) await _prefs.remove(key);
  }
}
