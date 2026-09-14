import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/wallet_pocket_model.dart';

class WalletPocketService {
  static const _key = 'wallet_pockets_v1';
  static const _uuid = Uuid();

  /// Ambil semua kantong (termasuk defaults jika belum ada data tersimpan)
  static Future<List<WalletPocket>> getPockets() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_key);
      if (raw == null || raw.isEmpty) {
        // Pertama kali: simpan defaults
        final defaults = WalletPocket.defaults;
        await _save(defaults);
        return defaults;
      }
      return raw.map((s) => WalletPocket.fromJsonString(s)).toList();
    } catch (e) {
      debugPrint('WalletPocketService.getPockets error: $e');
      return WalletPocket.defaults;
    }
  }

  /// Tambah atau update kantong (upsert by id)
  static Future<List<WalletPocket>> upsertPocket(WalletPocket pocket) async {
    try {
      final all = await getPockets();
      final idx = all.indexWhere((p) => p.id == pocket.id);
      if (idx >= 0) {
        all[idx] = pocket;
      } else {
        all.add(pocket);
      }
      await _save(all);
      return all;
    } catch (e) {
      debugPrint('WalletPocketService.upsertPocket error: $e');
      return getPockets();
    }
  }

  /// Buat kantong baru dengan ID otomatis
  static Future<List<WalletPocket>> addPocket({
    required String name,
    required String emoji,
    required int colorValue,
    required double initialBalance,
  }) async {
    final p = WalletPocket.fromJson({
      'id': _uuid.v4(),
      'name': name,
      'emoji': emoji,
      'color': colorValue,
      'initialBalance': initialBalance,
      'createdAt': DateTime.now().toIso8601String(),
    });
    return upsertPocket(p);
  }

  /// Hapus kantong berdasarkan id (tidak bisa hapus 'cash')
  static Future<List<WalletPocket>> deletePocket(String id) async {
    if (id == 'cash') return getPockets(); // protect default
    try {
      final all = await getPockets();
      all.removeWhere((p) => p.id == id);
      await _save(all);
      return all;
    } catch (e) {
      debugPrint('WalletPocketService.deletePocket error: $e');
      return getPockets();
    }
  }

  static Future<void> _save(List<WalletPocket> pockets) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      pockets.map((p) => p.toJsonString()).toList(),
    );
  }
}

/// Service untuk menyimpan saldo override per kantong
/// (saldo actual = initialBalance + income transactions - expense transactions untuk kantong tsb)
class WalletBalanceService {
  static const _key = 'wallet_balance_override_v1';

  static Future<Map<String, double>> getBalanceOverrides() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return {};
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, (v as num).toDouble()));
    } catch (e) {
      return {};
    }
  }

  static Future<void> setBalanceOverride(String pocketId, double balance) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getBalanceOverrides();
    current[pocketId] = balance;
    await prefs.setString(_key, jsonEncode(current));
  }
}
