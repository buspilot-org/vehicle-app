// The Supabase session in Crew's own preference store on Linux (vehicle-app#174).
import 'dart:io' show Platform;

import 'package:buspilot_vehicle/src/setup/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _url = 'https://abcdefgh.supabase.co';

void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  test('uses Supabase\'s own key for the project', () {
    expect(sessionKey(_url), 'sb-abcdefgh-auth-token');
    expect(sessionKey('http://127.0.0.1:54321'), 'sb-127-auth-token');
  });

  test('only Linux keeps the session in Crew\'s store; phones keep Supabase\'s default', () {
    expect(sessionInCrewStore, Platform.isLinux);
  });

  // Only checks that the session and Crew's own keys share one store; the
  // clash of two caches on Linux needs the real file and is not recreated.
  test('keeps the session next to Crew\'s own settings', () async {
    final prefs = SharedPreferencesAsync();
    final storage = CrewSessionStorage(_url, prefs: prefs);
    await storage.initialize();
    expect(await storage.hasAccessToken(), isFalse);

    await storage.persistSession('{"session":1}');
    // A write of Crew's settings afterwards (as when a bus screen connects).
    await prefs.setString('setup.busScreenVehicleName', '1号車');

    final again = CrewSessionStorage(_url, prefs: SharedPreferencesAsync());
    await again.initialize();
    expect(await again.hasAccessToken(), isTrue);
    expect(await again.accessToken(), '{"session":1}');

    await again.removePersistedSession();
    expect(await again.hasAccessToken(), isFalse);
    expect(await prefs.getString('setup.busScreenVehicleName'), '1号車');
  });

  test('removes a session saved under Supabase\'s default storage', () async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString('flutter.sb-abcdefgh-auth-token', '{"old":1}');
    await CrewSessionStorage(_url, prefs: prefs).initialize();
    expect(await prefs.containsKey('flutter.sb-abcdefgh-auth-token'), isFalse);
  });

  test('forgets a stored session when Supabase starts signed out', () async {
    final prefs = SharedPreferencesAsync();
    await CrewSessionStorage(_url, prefs: prefs).persistSession('{"session":1}');

    final storage = CrewSessionStorage(_url, forget: true, prefs: prefs);
    await storage.initialize();
    expect(await storage.hasAccessToken(), isFalse);
  });

  test('keeps a pending sign-in\'s PKCE verifier', () async {
    final pkce = CrewPkceStorage(SharedPreferencesAsync());
    await pkce.setItem(key: 'supabase.auth.token-code-verifier', value: 'v');
    expect(await pkce.getItem(key: 'supabase.auth.token-code-verifier'), 'v');
    await pkce.removeItem(key: 'supabase.auth.token-code-verifier');
    expect(await pkce.getItem(key: 'supabase.auth.token-code-verifier'), isNull);
  });
}
