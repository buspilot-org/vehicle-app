// Where Supabase keeps the signed-in session (vehicle-app#174).
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Whether the session goes through [SharedPreferencesAsync], as Crew's own
/// stores do. On Linux, [SharedPreferences] (Supabase's default) and
/// [SharedPreferencesAsync] write the same file, each from its own copy in
/// memory, so a write of one drops what the other wrote since: a sign-in was
/// lost at the next write of Crew's settings. Phones store each key on its
/// own and keep Supabase's default (their stored sessions stay).
bool get sessionInCrewStore => !kIsWeb && Platform.isLinux;

/// Supabase's own key for the session of the project at [url].
String sessionKey(String url) => 'sb-${Uri.parse(url).host.split('.').first}-auth-token';

/// The session in [SharedPreferencesAsync]. With [forget], a stored session
/// is removed when Supabase starts, before it is read. A session saved
/// before, under Supabase's default storage (`flutter.` + key), is removed
/// too: it is no longer read, and would keep its refresh token in the file.
class CrewSessionStorage extends LocalStorage {
  CrewSessionStorage(String url, {this.forget = false, SharedPreferencesAsync? prefs})
    : key = sessionKey(url),
      _prefs = prefs ?? SharedPreferencesAsync();

  final String key;
  final bool forget;
  final SharedPreferencesAsync _prefs;

  @override
  Future<void> initialize() async {
    await _prefs.remove('flutter.$key');
    if (forget) await removePersistedSession();
  }

  @override
  Future<bool> hasAccessToken() => _prefs.containsKey(key);

  @override
  Future<String?> accessToken() => _prefs.getString(key);

  @override
  Future<void> removePersistedSession() => _prefs.remove(key);

  @override
  Future<void> persistSession(String persistSessionString) => _prefs.setString(key, persistSessionString);
}

/// The PKCE code verifier of a pending sign-in, in [SharedPreferencesAsync]
/// for the same reason.
class CrewPkceStorage extends GotrueAsyncStorage {
  CrewPkceStorage([SharedPreferencesAsync? prefs]) : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  @override
  Future<String?> getItem({required String key}) => _prefs.getString(key);

  @override
  Future<void> setItem({required String key, required String value}) => _prefs.setString(key, value);

  @override
  Future<void> removeItem({required String key}) => _prefs.remove(key);
}
