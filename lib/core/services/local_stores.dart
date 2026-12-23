import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../model/models.dart';
import '../util/json.dart';
import 'prefs.dart';

const _uuid = Uuid();

String newId() => _uuid.v4();

/// Custom transaction categories, stored on the device (not account-scoped).
class CustomCategoryService {
  CustomCategoryService._();

  static const _incomeKey = 'custom_categories_income_v1';
  static const _expenseKey = 'custom_categories_expense_v1';

  static String _keyFor(CategoryTxType t) =>
      t == CategoryTxType.income ? _incomeKey : _expenseKey;

  static List<CustomCategory> _defaultsFor(CategoryTxType t) =>
      t == CategoryTxType.income
      ? CustomCategory.defaultIncome
      : CustomCategory.defaultExpense;

  /// Defaults first, then custom categories.
  static List<CustomCategory> getCategories(CategoryTxType type) {
    try {
      return [..._defaultsFor(type), ...getCustomCategories(type)];
    } catch (e) {
      debugPrint('CustomCategoryService getCategories error: $e');
      return _defaultsFor(type);
    }
  }

  static List<CustomCategory> getCustomCategories(CategoryTxType type) {
    try {
      return (Prefs.getStringList(_keyFor(type)) ?? const [])
          .map(CustomCategory.fromJsonString)
          .toList();
    } catch (e) {
      debugPrint('CustomCategoryService getCustomCategories error: $e');
      return [];
    }
  }

  static void addCategory(String name, String emoji, CategoryTxType txType) {
    _upsertCustom(
      CustomCategory(id: newId(), name: name, emoji: emoji, txType: txType),
    );
  }

  static void updateCategory(CustomCategory category) {
    if (category.isDefault) return;
    _upsertCustom(category);
  }

  static void deleteCategory(String id, CategoryTxType type) {
    final list = getCustomCategories(
      type,
    ).where((c) => c.id != id && !c.isDefault).toList();
    Prefs.setStringList(
      _keyFor(type),
      list.map((c) => c.toJsonString()).toList(),
    );
  }

  static void _upsertCustom(CustomCategory category) {
    final list = getCustomCategories(category.txType);
    final idx = list.indexWhere((c) => c.id == category.id);
    if (idx >= 0) {
      list[idx] = category;
    } else {
      list.add(category);
    }
    Prefs.setStringList(
      _keyFor(category.txType),
      list.map((c) => c.toJsonString()).toList(),
    );
  }
}

/// Money pockets ("kantong"), stored per account on the device.
class WalletPocketService {
  WalletPocketService._();

  static String get _key => AccountScope.key('wallet_pockets_v1');

  static List<WalletPocket> getPockets() {
    if (AccountScope.user == null) return [];
    try {
      final raw = Prefs.getStringList(_key);
      if (raw == null || raw.isEmpty) {
        final defaults = WalletPocket.defaults;
        _save(defaults);
        return defaults;
      }
      return raw.map(WalletPocket.fromJsonString).toList();
    } catch (e) {
      debugPrint('WalletPocketService getPockets error: $e');
      return WalletPocket.defaults;
    }
  }

  static List<WalletPocket> upsertPocket(WalletPocket pocket) {
    final owner = AccountScope.user;
    try {
      final all = getPockets();
      final idx = all.indexWhere((p) => p.id == pocket.id);
      if (idx >= 0) {
        all[idx] = pocket;
      } else {
        all.add(pocket);
      }
      if (owner != AccountScope.user) throw StateError('Account changed');
      _save(all);
      return all;
    } catch (e) {
      debugPrint('WalletPocketService upsertPocket error: $e');
      return getPockets();
    }
  }

  static List<WalletPocket> addPocket(
    String name,
    String emoji,
    Color color,
    double initialBalance, [
    AccountType type = AccountType.cash,
  ]) => upsertPocket(
    WalletPocket(
      id: newId(),
      name: name,
      emoji: emoji,
      color: color,
      initialBalance: initialBalance,
      createdAt: DateTime.now(),
      type: type,
    ),
  );

  /// The default 'cash' pocket cannot be deleted.
  static List<WalletPocket> deletePocket(String id) {
    if (id == 'cash') return getPockets();
    try {
      final all = getPockets().where((p) => p.id != id).toList();
      _save(all);
      return all;
    } catch (e) {
      debugPrint('WalletPocketService deletePocket error: $e');
      return getPockets();
    }
  }

  static void _save(List<WalletPocket> pockets) {
    Prefs.setStringList(_key, pockets.map((p) => p.toJsonString()).toList());
  }
}

/// Optional per-pocket balance overrides.
class WalletBalanceService {
  WalletBalanceService._();

  static String get _key => AccountScope.key('wallet_balance_override_v1');

  static Map<String, double> getBalanceOverrides() {
    try {
      final raw = Prefs.getString(_key);
      if (raw == null) return {};
      final j = jsonDecode(raw);
      if (j is! Map) return {};
      return {
        for (final e in j.entries)
          e.key.toString(): asDoubleOrNull(e.value) ?? 0.0,
      };
    } catch (_) {
      return {};
    }
  }

  static void setBalanceOverride(String pocketId, double balance) {
    final current = getBalanceOverrides();
    current[pocketId] = balance;
    Prefs.setString(_key, jsonEncode(current));
  }
}
