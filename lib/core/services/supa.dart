import 'package:supabase_flutter/supabase_flutter.dart';

import 'prefs.dart';

/// Equivalent of the old SupabaseService.
class Supa {
  Supa._();

  /// Deep link used by Google sign-in and email links: kavushion://login-callback.
  static const String scheme = 'kavushion';
  static const String host = 'login-callback';
  static const String oauthRedirect = '$scheme://$host';

  static String get url => Env.supabaseUrl;
  static String get anonKey => Env.supabaseAnonKey;

  static bool _ready = false;
  static bool get isConfigured =>
      !url.contains('YOUR_PROJECT_ID') && !anonKey.contains('YOUR_ANON_KEY');

  static Future<void> init() async {
    if (_ready) return;
    await Supabase.initialize(url: url, anonKey: anonKey);
    _ready = true;
  }

  static SupabaseClient get client => Supabase.instance.client;
}
