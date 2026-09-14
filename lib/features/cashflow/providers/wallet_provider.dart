import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:life_rank/core/models/wallet_pocket_model.dart';
import 'package:life_rank/core/models/custom_category_model.dart';
import 'package:life_rank/core/models/category_models.dart';
import 'package:life_rank/core/services/wallet_pocket_service.dart';
import 'package:life_rank/core/services/custom_category_service.dart';

class WalletProvider extends ChangeNotifier {
  static const _uuid = Uuid();

  List<WalletPocket> _pockets = [];
  List<CustomCategory> _incomeCategories = [];
  List<CustomCategory> _expenseCategories = [];
  bool _isLoaded = false;

  List<WalletPocket> get pockets => List.unmodifiable(_pockets);
  List<CustomCategory> get incomeCategories => List.unmodifiable(_incomeCategories);
  List<CustomCategory> get expenseCategories => List.unmodifiable(_expenseCategories);
  bool get isLoaded => _isLoaded;

  // ── Load ─────────────────────────────────────────────────────────────────────

  Future<void> load() async {
    if (_isLoaded) return;
    await Future.wait([
      _loadPockets(),
      _loadCategories(),
    ]);
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> reload() async {
    _isLoaded = false;
    await Future.wait([
      _loadPockets(),
      _loadCategories(),
    ]);
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> _loadPockets() async {
    _pockets = await WalletPocketService.getPockets();
  }

  Future<void> _loadCategories() async {
    _incomeCategories = await CustomCategoryService.getCategories(CategoryTxType.income);
    _expenseCategories = await CustomCategoryService.getCategories(CategoryTxType.expense);
  }

  // ── Wallet Pocket CRUD ───────────────────────────────────────────────────────

  /// Hitung saldo kantong dari initialBalance + transaksi bertag wallet ini
  double getPocketBalance(String pocketId, List<TransactionModel> transactions) {
    final pocket = _pockets.firstWhere(
      (p) => p.id == pocketId,
      orElse: () => WalletPocket(
        id: pocketId,
        name: '',
        emoji: '',
        color: const Color(0xFF000000),
        initialBalance: 0,
        createdAt: DateTime.now(),
      ),
    );

    double balance = pocket.initialBalance;
    for (final tx in transactions) {
      final walletId = extractWalletId(tx.note);
      if (walletId != pocketId) continue;
      if (tx.type == 'income') {
        balance += tx.amount;
      } else if (tx.type == 'expense') {
        balance -= tx.amount;
      }
    }
    return balance;
  }

  Future<void> addPocket({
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
    _pockets = await WalletPocketService.upsertPocket(p);
    notifyListeners();
  }

  Future<void> updatePocket(WalletPocket pocket) async {
    _pockets = await WalletPocketService.upsertPocket(pocket);
    notifyListeners();
  }

  Future<void> deletePocket(String id) async {
    _pockets = await WalletPocketService.deletePocket(id);
    notifyListeners();
  }

  // ── Category CRUD ────────────────────────────────────────────────────────────

  List<CustomCategory> getCategories(String txType) {
    return txType == 'income' ? _incomeCategories : _expenseCategories;
  }

  Future<void> addCategory({
    required String name,
    required String emoji,
    required String txType,
  }) async {
    final type = txType == 'income' ? CategoryTxType.income : CategoryTxType.expense;
    await CustomCategoryService.addCategory(name: name, emoji: emoji, txType: type);
    await _loadCategories();
    notifyListeners();
  }

  Future<void> updateCategory(CustomCategory category) async {
    await CustomCategoryService.updateCategory(category);
    await _loadCategories();
    notifyListeners();
  }

  Future<void> deleteCategory(String id, String txType) async {
    final type = txType == 'income' ? CategoryTxType.income : CategoryTxType.expense;
    await CustomCategoryService.deleteCategory(id, type);
    await _loadCategories();
    notifyListeners();
  }

  // ── Note Encoding/Decoding for walletId ──────────────────────────────────────
  // Format: "[[wallet:pocketId]]actual_note"

  static String encodeNote(String? originalNote, String? walletId) {
    if (walletId == null || walletId.isEmpty) return originalNote ?? '';
    final prefix = '[[wallet:$walletId]]';
    return '$prefix${originalNote ?? ''}';
  }

  static String extractWalletId(String? note) {
    if (note == null) return '';
    final regex = RegExp(r'^\[\[wallet:([^\]]+)\]\]');
    final match = regex.firstMatch(note);
    return match?.group(1) ?? '';
  }

  static String decodeNote(String? note) {
    if (note == null) return '';
    return note.replaceFirst(RegExp(r'^\[\[wallet:[^\]]+\]\]'), '');
  }
}
