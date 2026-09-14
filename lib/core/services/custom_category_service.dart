import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/custom_category_model.dart';

class CustomCategoryService {
  static const _incomeKey = 'custom_categories_income_v1';
  static const _expenseKey = 'custom_categories_expense_v1';
  static const _uuid = Uuid();

  /// Ambil semua kategori (default + custom) untuk tipe tertentu
  static Future<List<CustomCategory>> getCategories(CategoryTxType type) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = type == CategoryTxType.income ? _incomeKey : _expenseKey;
      final customRaw = prefs.getStringList(key) ?? [];
      final customs = customRaw.map((s) => CustomCategory.fromJsonString(s)).toList();

      // Gabung: defaults dulu, lalu custom categories
      final defaults = type == CategoryTxType.income
          ? CustomCategory.defaultIncome
          : CustomCategory.defaultExpense;

      return [...defaults, ...customs];
    } catch (e) {
      debugPrint('CustomCategoryService.getCategories error: $e');
      return type == CategoryTxType.income
          ? CustomCategory.defaultIncome
          : CustomCategory.defaultExpense;
    }
  }

  /// Hanya ambil custom categories (yang bisa dihapus/edit)
  static Future<List<CustomCategory>> getCustomCategories(CategoryTxType type) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = type == CategoryTxType.income ? _incomeKey : _expenseKey;
      final raw = prefs.getStringList(key) ?? [];
      return raw.map((s) => CustomCategory.fromJsonString(s)).toList();
    } catch (e) {
      debugPrint('CustomCategoryService.getCustomCategories error: $e');
      return [];
    }
  }

  /// Tambah kategori custom baru
  static Future<void> addCategory({
    required String name,
    required String emoji,
    required CategoryTxType txType,
  }) async {
    final cat = CustomCategory(
      id: _uuid.v4(),
      name: name,
      emoji: emoji,
      txType: txType,
      isDefault: false,
    );
    await _upsertCustom(cat);
  }

  /// Update kategori custom (hanya non-default)
  static Future<void> updateCategory(CustomCategory category) async {
    if (category.isDefault) return; // tidak bisa edit default
    await _upsertCustom(category);
  }

  /// Hapus kategori custom (hanya non-default)
  static Future<void> deleteCategory(String id, CategoryTxType type) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = type == CategoryTxType.income ? _incomeKey : _expenseKey;
      final raw = prefs.getStringList(key) ?? [];
      final list = raw
          .map((s) => CustomCategory.fromJsonString(s))
          .where((c) => c.id != id && !c.isDefault)
          .toList();
      await prefs.setStringList(key, list.map((c) => c.toJsonString()).toList());
    } catch (e) {
      debugPrint('CustomCategoryService.deleteCategory error: $e');
    }
  }

  static Future<void> _upsertCustom(CustomCategory category) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = category.txType == CategoryTxType.income ? _incomeKey : _expenseKey;
      final raw = prefs.getStringList(key) ?? [];
      final list = raw.map((s) => CustomCategory.fromJsonString(s)).toList();
      final idx = list.indexWhere((c) => c.id == category.id);
      if (idx >= 0) {
        list[idx] = category;
      } else {
        list.add(category);
      }
      await prefs.setStringList(key, list.map((c) => c.toJsonString()).toList());
    } catch (e) {
      debugPrint('CustomCategoryService._upsertCustom error: $e');
    }
  }
}
