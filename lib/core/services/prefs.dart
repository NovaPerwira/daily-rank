import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Values from the bundled `.env` asset (public client identifiers only).
class Env {
  Env._();

  static String get(String key, [String fallback = '']) {
    try {
      final v = dotenv.env[key];
      if (v == null) return fallback;
      var s = v.trim();
      if (s.length >= 2 &&
          ((s.startsWith('"') && s.endsWith('"')) ||
              (s.startsWith("'") && s.endsWith("'")))) {
        s = s.substring(1, s.length - 1);
      } else {
        final i = s.indexOf(' #');
        if (i >= 0) s = s.substring(0, i).trim();
      }
      return s.isEmpty ? fallback : s;
    } catch (_) {
      return fallback;
    }
  }

  static String get supabaseUrl =>
      get('SUPABASE_URL', 'https://YOUR_PROJECT_ID.supabase.co');
  static String get supabaseAnonKey =>
      get('SUPABASE_ANON_KEY', 'YOUR_ANON_KEY_HERE');
  static String get aiProvider => get('AI_PROVIDER', 'gemini');
  // Release builds must never embed provider keys; AI goes through the ai-proxy Edge Function.
  static String get geminiApiKey => kReleaseMode ? '' : get('GEMINI_API_KEY');
  static String get openRouterApiKey =>
      kReleaseMode ? '' : get('OPENROUTER_API_KEY');
  static String get openRouterModel =>
      get('OPENROUTER_MODEL', 'google/gemini-2.5-flash-lite');
  static String get reownProjectId => get('REOWN_PROJECT_ID');
  static String get web3AppUrl => get('WEB3_APP_URL');
  static String get membershipProductId =>
      get('MEMBERSHIP_PRODUCT_ID', 'liferank_pendamping');
  static String get membershipMonthlyBasePlan =>
      get('MEMBERSHIP_MONTHLY_BASE_PLAN', 'monthly');
  static String get membershipYearlyBasePlan =>
      get('MEMBERSHIP_YEARLY_BASE_PLAN', 'yearly');
}

/// SharedPreferences with synchronous reads (the instance is loaded once at start-up).
class Prefs {
  Prefs._();

  static late SharedPreferences _p;

  static Future<void> init() async {
    _p = await SharedPreferences.getInstance();
  }

  /// For tests.
  static void useInstance(SharedPreferences p) => _p = p;

  static String? getString(String key) => _p.getString(key);
  static Future<bool> setString(String key, String value) =>
      _p.setString(key, value);

  static bool? getBool(String key) => _p.getBool(key);
  static Future<bool> setBool(String key, bool value) => _p.setBool(key, value);

  static int? getInt(String key) => _p.getInt(key);
  static Future<bool> setInt(String key, int value) => _p.setInt(key, value);

  static double? getDouble(String key) => _p.getDouble(key);
  static Future<bool> setDouble(String key, double value) =>
      _p.setDouble(key, value);

  static List<String>? getStringList(String key) => _p.getStringList(key);
  static Future<bool> setStringList(String key, List<String> value) =>
      _p.setStringList(key, value);

  static bool contains(String key) => _p.containsKey(key);
  static Future<bool> remove(String key) => _p.remove(key);

  /// JSON helpers.
  static Object? getJson(String key) {
    final s = _p.getString(key);
    if (s == null) return null;
    try {
      return jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> setJson(String key, Object? value) =>
      _p.setString(key, jsonEncode(value));
}

/// Local caches are namespaced per account; unowned legacy keys are never auto-imported.
class AccountScope {
  AccountScope._();

  static String? _user;
  static String? get user => _user;

  static void setUser(String? user) => _user = user;

  /// Stores with in-memory per-account caches register here (see AuthStore).
  /// [beforeSwitch] runs while the old account is still current; [afterSwitch]
  /// runs once the scope points at the new one.
  static final List<void Function()> beforeSwitch = [];
  static final List<void Function(String?)> afterSwitch = [];

  static String key(String base) {
    final u = _user;
    if (u == null) throw StateError('Authentication required');
    return '$base:$u';
  }
}
