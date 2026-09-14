import 'dart:convert';

/// Tipe transaksi yang relevan untuk kategori
enum CategoryTxType { income, expense, both }

class CustomCategory {
  final String id;
  final String name;
  final String emoji;
  final CategoryTxType txType;
  final bool isDefault; // kategori bawaan tidak bisa dihapus

  const CustomCategory({
    required this.id,
    required this.name,
    required this.emoji,
    required this.txType,
    this.isDefault = false,
  });

  CustomCategory copyWith({
    String? id,
    String? name,
    String? emoji,
    CategoryTxType? txType,
    bool? isDefault,
  }) {
    return CustomCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      emoji: emoji ?? this.emoji,
      txType: txType ?? this.txType,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'emoji': emoji,
      'txType': txType.name,
      'isDefault': isDefault,
    };
  }

  factory CustomCategory.fromJson(Map<String, dynamic> json) {
    return CustomCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      emoji: json['emoji'] as String? ?? '🏷️',
      txType: CategoryTxType.values.firstWhere(
        (e) => e.name == (json['txType'] as String? ?? 'both'),
        orElse: () => CategoryTxType.both,
      ),
      isDefault: json['isDefault'] as bool? ?? false,
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory CustomCategory.fromJsonString(String str) =>
      CustomCategory.fromJson(jsonDecode(str) as Map<String, dynamic>);

  /// Kategori default untuk Pemasukan
  static List<CustomCategory> get defaultIncome => [
        const CustomCategory(id: 'cat_gaji', name: 'Gaji', emoji: '💼', txType: CategoryTxType.income, isDefault: true),
        const CustomCategory(id: 'cat_freelance', name: 'Freelance', emoji: '💻', txType: CategoryTxType.income, isDefault: true),
        const CustomCategory(id: 'cat_bonus', name: 'Bonus', emoji: '🎁', txType: CategoryTxType.income, isDefault: true),
        const CustomCategory(id: 'cat_investasi_in', name: 'Investasi', emoji: '📈', txType: CategoryTxType.income, isDefault: true),
        const CustomCategory(id: 'cat_bisnis', name: 'Bisnis', emoji: '🏪', txType: CategoryTxType.income, isDefault: true),
        const CustomCategory(id: 'cat_lainnya_in', name: 'Lainnya', emoji: '✨', txType: CategoryTxType.income, isDefault: true),
      ];

  /// Kategori default untuk Pengeluaran
  static List<CustomCategory> get defaultExpense => [
        const CustomCategory(id: 'cat_makanan', name: 'Makanan', emoji: '🍜', txType: CategoryTxType.expense, isDefault: true),
        const CustomCategory(id: 'cat_transport', name: 'Transport', emoji: '🚗', txType: CategoryTxType.expense, isDefault: true),
        const CustomCategory(id: 'cat_belanja', name: 'Belanja', emoji: '🛍️', txType: CategoryTxType.expense, isDefault: true),
        const CustomCategory(id: 'cat_tagihan', name: 'Tagihan', emoji: '📋', txType: CategoryTxType.expense, isDefault: true),
        const CustomCategory(id: 'cat_kesehatan', name: 'Kesehatan', emoji: '🏥', txType: CategoryTxType.expense, isDefault: true),
        const CustomCategory(id: 'cat_hiburan', name: 'Hiburan', emoji: '🎮', txType: CategoryTxType.expense, isDefault: true),
        const CustomCategory(id: 'cat_tabungan', name: 'Tabungan', emoji: '🏦', txType: CategoryTxType.expense, isDefault: true),
        const CustomCategory(id: 'cat_dana_darurat', name: 'Dana Darurat', emoji: '🛡️', txType: CategoryTxType.expense, isDefault: true),
        const CustomCategory(id: 'cat_investasi_ex', name: 'Investasi', emoji: '📊', txType: CategoryTxType.expense, isDefault: true),
        const CustomCategory(id: 'cat_cicilan', name: 'Cicilan', emoji: '💳', txType: CategoryTxType.expense, isDefault: true),
      ];
}

/// Preset emoji untuk kategori
class CategoryEmojis {
  static const List<String> presets = [
    '🍜', '🚗', '🛍️', '💼', '💻', '🎮', '🏥', '📋', '💳', '🏦',
    '📈', '📊', '🏪', '🎁', '✨', '🛡️', '🎓', '⚽', '✈️', '🏠',
    '🌟', '💎', '🔥', '🎯', '💡', '🍎', '☕', '👔', '📱', '🎵',
  ];
}
