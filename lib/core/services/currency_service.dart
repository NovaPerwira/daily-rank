import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../util/format.dart';
import '../util/json.dart';
import 'prefs.dart';

/// Real-time USD → IDR exchange rate with an offline cache. Listeners are notified
/// whenever the rate or loading state changes.
class CurrencyService extends ChangeNotifier {
  CurrencyService._();
  static final CurrencyService instance = CurrencyService._();

  static const double fallbackRate = 16000.0;
  static const _prefRateKey = 'cached_usd_to_idr_rate';
  static const _prefTimeKey = 'cached_usd_to_idr_time';
  static const _primaryApiUrl = 'https://open.er-api.com/v6/latest/USD';
  static const _backupApiUrl = 'https://api.exchangerate-api.com/v4/latest/USD';

  static double usdToIdr_ = fallbackRate;
  static DateTime? lastUpdated;
  static bool isLoading = false;
  static bool isLive = false;

  /// Live 1 USD → IDR rate (fallback 16,000).
  static double get usdToIdr => usdToIdr_;

  /// "16.250"
  static String get formattedRate => idrGroup(usdToIdr_);

  /// "1 USD = Rp 16.250"
  static String get formattedFullRate => '1 USD = Rp $formattedRate';

  static void init() {
    try {
      final cached = Prefs.getDouble(_prefRateKey);
      if (cached != null && cached > 0) {
        usdToIdr_ = cached;
        isLive = true;
      }
      final t = Prefs.getString(_prefTimeKey);
      if (t != null) lastUpdated = DateTime.tryParse(t);
    } catch (e) {
      debugPrint('CurrencyService: gagal memuat cache kurs: $e');
    }
    // Refresh without blocking app start-up.
    unawaited(fetchRate());
  }

  /// Fetches the latest rate; skips the network when data is younger than 30 minutes unless [force].
  static Future<double> fetchRate({bool force = false}) async {
    final last = lastUpdated;
    if (!force &&
        last != null &&
        DateTime.now().difference(last).inMinutes < 30)
      return usdToIdr_;
    if (isLoading) return usdToIdr_;
    isLoading = true;
    instance.notifyListeners();
    try {
      final fetched =
          await _fetchFrom(_primaryApiUrl) ?? await _fetchFrom(_backupApiUrl);
      if (fetched != null && fetched > 5000 && fetched < 50000) {
        usdToIdr_ = fetched;
        lastUpdated = DateTime.now();
        isLive = true;
        await Prefs.setDouble(_prefRateKey, usdToIdr_);
        await Prefs.setString(_prefTimeKey, lastUpdated!.toIso8601String());
      }
    } catch (e) {
      debugPrint('CurrencyService: terjadi kesalahan saat fetch kurs: $e');
    } finally {
      isLoading = false;
      instance.notifyListeners();
    }
    return usdToIdr_;
  }

  static Future<double?> _fetchFrom(String url) async {
    try {
      final r = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 7));
      if (r.statusCode != 200) return null;
      final data = jsonDecode(r.body);
      if (data is! Map) return null;
      final rates = data['rates'];
      if (rates is! Map) return null;
      final idr = asDoubleOrNull(rates['IDR']);
      return (idr != null && idr > 0) ? idr : null;
    } catch (e) {
      debugPrint('CurrencyService: API $url gagal: $e');
      return null;
    }
  }

  static double idrToUsd(double idr) => idr / usdToIdr_;
  static double usdToIdrAmount(double usd) => usd * usdToIdr_;
}
