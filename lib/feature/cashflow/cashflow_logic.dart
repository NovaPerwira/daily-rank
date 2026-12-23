import 'package:flutter/material.dart';

import '../../core/model/models.dart';
import '../../core/services/local_stores.dart';
import '../../core/services/prefs.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/util/format.dart';

class WalletState {
  final List<WalletPocket> pockets;
  final List<CustomCategory> incomeCategories;
  final List<CustomCategory> expenseCategories;
  final bool isLoaded;
  const WalletState({
    this.pockets = const [],
    this.incomeCategories = const [],
    this.expenseCategories = const [],
    this.isLoaded = false,
  });

  List<CustomCategory> categories(String txType) =>
      txType == 'income' ? incomeCategories : expenseCategories;

  WalletState copyWith({
    List<WalletPocket>? pockets,
    List<CustomCategory>? incomeCategories,
    List<CustomCategory>? expenseCategories,
  }) => WalletState(
    pockets: pockets ?? this.pockets,
    incomeCategories: incomeCategories ?? this.incomeCategories,
    expenseCategories: expenseCategories ?? this.expenseCategories,
    isLoaded: isLoaded,
  );
}

/// Pockets + custom categories, with note-encoded wallet ids.
class WalletStore extends ChangeNotifier {
  WalletStore._() {
    AccountScope.beforeSwitch.add(reset);
  }
  static final WalletStore instance = WalletStore._();

  WalletState _state = const WalletState();
  WalletState get state => _state;

  void _set(WalletState s) {
    _state = s;
    notifyListeners();
  }

  void load() {
    if (_state.isLoaded) return;
    reload();
  }

  void reload() {
    _set(
      WalletState(
        pockets: WalletPocketService.getPockets(),
        incomeCategories: CustomCategoryService.getCategories(
          CategoryTxType.income,
        ),
        expenseCategories: CustomCategoryService.getCategories(
          CategoryTxType.expense,
        ),
        isLoaded: true,
      ),
    );
  }

  /// Pocket balance = initial balance + income − expense of transactions tagged to it.
  double getPocketBalance(
    String pocketId,
    List<TransactionModel> transactions,
  ) {
    var balance = 0.0;
    for (final p in _state.pockets) {
      if (p.id == pocketId) balance = p.initialBalance;
    }
    for (final tx in transactions) {
      if (extractWalletId(tx.note) != pocketId) continue;
      if (tx.type == 'income') {
        balance += tx.amount;
      } else if (tx.type == 'expense') {
        balance -= tx.amount;
      }
    }
    return balance;
  }

  void addPocket(
    String name,
    String emoji,
    Color color,
    double initialBalance, [
    AccountType type = AccountType.cash,
  ]) {
    _set(
      _state.copyWith(
        pockets: WalletPocketService.addPocket(
          name,
          emoji,
          color,
          initialBalance,
          type,
        ),
      ),
    );
  }

  void updatePocket(WalletPocket pocket) =>
      _set(_state.copyWith(pockets: WalletPocketService.upsertPocket(pocket)));

  void deletePocket(String id) =>
      _set(_state.copyWith(pockets: WalletPocketService.deletePocket(id)));

  void _reloadCategories() {
    _set(
      _state.copyWith(
        incomeCategories: CustomCategoryService.getCategories(
          CategoryTxType.income,
        ),
        expenseCategories: CustomCategoryService.getCategories(
          CategoryTxType.expense,
        ),
      ),
    );
  }

  void addCategory(String name, String emoji, String txType) {
    CustomCategoryService.addCategory(
      name,
      emoji,
      txType == 'income' ? CategoryTxType.income : CategoryTxType.expense,
    );
    _reloadCategories();
  }

  void updateCategory(CustomCategory category) {
    CustomCategoryService.updateCategory(category);
    _reloadCategories();
  }

  void deleteCategory(String id, String txType) {
    CustomCategoryService.deleteCategory(
      id,
      txType == 'income' ? CategoryTxType.income : CategoryTxType.expense,
    );
    _reloadCategories();
  }

  /// Clears cached pockets on sign-out / account switch.
  void reset() => _set(const WalletState());

  // Note format: "[[wallet:pocketId]]actual_note"
  static final RegExp _walletPrefix = RegExp(r'^\[\[wallet:([^\]]+)\]\]');

  static String encodeNote(String? originalNote, String? walletId) {
    if (walletId == null || walletId.isEmpty) return originalNote ?? '';
    return '[[wallet:$walletId]]${originalNote ?? ''}';
  }

  static String extractWalletId(String? note) {
    if (note == null) return '';
    return _walletPrefix.firstMatch(note)?.group(1) ?? '';
  }

  static String decodeNote(String? note) =>
      note?.replaceFirst(_walletPrefix, '') ?? '';
}

class QuickTransactionSuggestion {
  final String type;
  final String category;
  final double? amount;
  final DateTime date;
  final String description;
  const QuickTransactionSuggestion(
    this.type,
    this.category,
    this.amount,
    this.date,
    this.description,
  );
}

/// Fast local interpretation of conversational Quick Record input ("makan siang 25rb").
class QuickTransactionParser {
  QuickTransactionParser._();

  static QuickTransactionSuggestion parse(String input, [DateTime? now]) {
    final n = now ?? DateTime.now();
    final text = input.trim();
    final lower = text.toLowerCase();
    final type = _detectType(lower);
    return QuickTransactionSuggestion(
      type,
      _detectCategory(lower, type),
      _detectAmount(lower),
      _detectDate(lower, n),
      _extractDescription(text),
    );
  }

  /// Short keywords ("tol", "air", "bus") must be whole words, or "tolong" and "airpods" would match.
  static bool _containsAny(String text, List<String> terms) =>
      terms.any((term) {
        if (term.length <= 3) {
          return RegExp(
            '(^|[^a-z])${RegExp.escape(term)}([^a-z]|\$)',
          ).hasMatch(text);
        }
        return text.contains(term);
      });

  static String _detectType(String text) {
    if (_containsAny(text, [
      'menabung',
      'nabung',
      'masuk tabungan',
      'simpan ke tabungan',
    ]))
      return 'saving';
    if (_containsAny(text, [
      'investasi',
      'beli saham',
      'reksadana',
      'crypto',
      'deposito',
    ]))
      return 'investment';
    if (_containsAny(text, [
      'gajian',
      'gaji',
      'dapat bonus',
      'terima bonus',
      'dibayar',
      'pemasukan',
      'pendapatan',
      'uang masuk',
      'fee freelance',
    ])) {
      return 'income';
    }
    return 'expense';
  }

  static String _detectCategory(String text, String type) {
    if (type == 'income') {
      if (text.contains('bonus')) return 'Bonus';
      if (_containsAny(text, ['freelance', 'proyek', 'project', 'fee']))
        return 'Freelance';
      return 'Gaji';
    }
    if (type == 'saving') return 'Tabungan';
    if (type == 'investment') return 'Investasi';
    // Meals all land in the built-in "Makanan" category so budgets and quests count them.
    if (_containsAny(text, [
      'sarapan',
      'breakfast',
      'makan',
      'lunch',
      'dinner',
      'nasi goreng',
      'nasi padang',
      'warteg',
      'minum',
      'kopi',
      'restoran',
      'restaurant',
      'cafe',
      'jajan',
    ])) {
      return 'Makanan';
    }
    if (_containsAny(text, [
      'grab',
      'gojek',
      'bensin',
      'parkir',
      'tol',
      'bus',
      'kereta',
      'taksi',
    ]))
      return 'Transport';
    if (_containsAny(text, [
      'dokter',
      'obat',
      'apotek',
      'rumah sakit',
      'vitamin',
    ]))
      return 'Kesehatan';
    if (_containsAny(text, [
      'listrik',
      'internet',
      'wifi',
      'pdam',
      'tagihan air',
      'pulsa',
      'tagihan',
      'sewa',
    ]))
      return 'Tagihan';
    if (_containsAny(text, ['film', 'bioskop', 'game', 'konser']))
      return 'Hiburan';
    return 'Lainnya';
  }

  static final RegExp _compactAmount = RegExp(
    r'(?:rp\s*)?(\d+(?:[.,]\d+)?)\s*(rb|ribu|k|jt|juta)\b',
    caseSensitive: false,
  );
  static final RegExp _rupiahAmount = RegExp(
    r'\brp\s*([0-9][0-9.,]*)',
    caseSensitive: false,
  );

  /// A bare amount: "25000" or "25.000" (small numbers like "2 porsi" are quantities, not money).
  static final RegExp _plainAmount = RegExp(
    r'(?<![\d.,])(\d{1,3}(?:\.\d{3})+|\d{4,})(?![\d.,])',
  );

  static double? _detectAmount(String text) {
    final c = _compactAmount.firstMatch(text);
    if (c != null) {
      final value = double.tryParse(c.group(1)!.replaceAll(',', '.'));
      if (value == null) return null;
      final unit = c.group(2)!.toLowerCase();
      return value * ((unit == 'jt' || unit == 'juta') ? 1000000 : 1000);
    }
    final r = _rupiahAmount.firstMatch(text);
    if (r != null) {
      final raw = r.group(1)!;
      final head = raw.contains(',') ? raw.substring(0, raw.indexOf(',')) : raw;
      return double.tryParse(head.replaceAll(RegExp(r'[^0-9]'), ''));
    }
    final p = _plainAmount.firstMatch(text);
    if (p != null) return double.tryParse(p.group(1)!.replaceAll('.', ''));
    return null;
  }

  static DateTime _detectDate(String text, DateTime now) {
    final today = Dates.dateOnly(now);
    return text.contains('kemarin') ? Dates.addDays(today, -1) : today;
  }

  static String _extractDescription(String input) {
    var result = input.trim();
    result = result.replaceFirst(
      RegExp(
        r'^(?:aku|saya|gue|gua|gw)?\s*(?:habis|baru saja|baru)?\s*(?:makan|beli|bayar|belanja|ngopi|minum|naik|pesan|order|dapat|terima|menabung|nabung)\s+',
        caseSensitive: false,
      ),
      '',
    );
    result = result.replaceAll(
      RegExp(
        r'(?:\s+(?:seharga|harga|sebesar))?\s*(?:rp\s*)?\d+(?:[.,]\d+)?\s*(?:rb|ribu|k|jt|juta)?\b',
        caseSensitive: false,
      ),
      ' ',
    );
    result = result.replaceAll(
      RegExp(
        r'\b(?:tadi\s+(?:pagi|siang|sore|malam)|hari ini|kemarin)\b',
        caseSensitive: false,
      ),
      ' ',
    );
    result = result.replaceAll(RegExp(r'\s+'), ' ').trim();
    return result.isEmpty ? input.trim() : result;
  }
}

class TransactionRecordingResult {
  final int xpEarned;
  final String? reachedTier;
  final UserStats? updatedStats;
  const TransactionRecordingResult({
    required this.xpEarned,
    this.reachedTier,
    this.updatedStats,
  });
}

/// Canonical construction and persistence path for every recorded transaction.
/// Quick entry, receipt OCR and advanced entry only prepare values.
class TransactionComposer {
  TransactionComposer._();

  static TransactionModel compose({
    required String userId,
    required String type,
    required double amount,
    required DateTime date,
    required String category,
    String? incomeType,
    String? note,
  }) {
    if (!amount.isFinite || amount <= 0 || amount != amount.roundToDouble()) {
      throw ArgumentError('Must be greater than zero: $amount');
    }
    final trimmedNote = note?.trim();
    final cat = category.trim();
    return TransactionModel(
      id: '',
      userId: userId,
      type: type,
      amount: amount,
      category: cat.isEmpty ? defaultCategory(type) : cat,
      date: date,
      incomeType: type == 'income' ? (incomeType ?? 'fixed') : null,
      note: (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote,
    );
  }

  /// Money movements are not reward evidence: only server-validated review/learning awards XP.
  static Future<TransactionRecordingResult> record(
    TransactionModel transaction,
    int currentFinancialXp,
  ) async {
    await persist(transaction);
    return const TransactionRecordingResult(xpEarned: 0);
  }

  /// The single database gateway for newly-created transactions.
  static Future<void> persist(TransactionModel transaction) =>
      UserStatsService.addTransaction(transaction);

  static String defaultCategory(String type) => switch (type) {
    'income' => 'Pemasukan',
    'expense' => 'Pengeluaran',
    'saving' => 'Tabungan',
    'investment' => 'Investasi',
    _ => 'Lain-lain',
  };
}
