import 'dart:convert';

import 'package:flutter/material.dart';

import '../util/json.dart';
import '../util/format.dart';

/// Which transaction types a category applies to.
enum CategoryTxType { income, expense, both }

class CustomCategory {
  final String id;
  final String name;
  final String emoji;
  final CategoryTxType txType;

  /// Built-in categories cannot be deleted.
  final bool isDefault;

  const CustomCategory({
    required this.id,
    required this.name,
    required this.emoji,
    required this.txType,
    this.isDefault = false,
  });

  CustomCategory copyWith({String? name, String? emoji}) => CustomCategory(
    id: id,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    txType: txType,
    isDefault: isDefault,
  );

  String toJsonString() => jsonEncode({
    'id': id,
    'name': name,
    'emoji': emoji,
    'txType': txType.name,
    'isDefault': isDefault,
  });

  factory CustomCategory.fromJsonString(String s) {
    final j = Map<String, dynamic>.from(jsonDecode(s) as Map);
    return CustomCategory(
      id: j.str('id') ?? '',
      name: j.str('name') ?? '',
      emoji: j.str('emoji') ?? '🏷️',
      txType: CategoryTxType.values.firstWhere(
        (e) => e.name == (j.str('txType') ?? 'both'),
        orElse: () => CategoryTxType.both,
      ),
      isDefault: j.bool_('isDefault') ?? false,
    );
  }

  static const defaultIncome = [
    CustomCategory(
      id: 'cat_gaji',
      name: 'Gaji',
      emoji: '💼',
      txType: CategoryTxType.income,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_freelance',
      name: 'Freelance',
      emoji: '💻',
      txType: CategoryTxType.income,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_bonus',
      name: 'Bonus',
      emoji: '🎁',
      txType: CategoryTxType.income,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_investasi_in',
      name: 'Investasi',
      emoji: '📈',
      txType: CategoryTxType.income,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_bisnis',
      name: 'Bisnis',
      emoji: '🏪',
      txType: CategoryTxType.income,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_trading',
      name: 'Trading',
      emoji: '📉',
      txType: CategoryTxType.income,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_lainnya_in',
      name: 'Lainnya',
      emoji: '✨',
      txType: CategoryTxType.income,
      isDefault: true,
    ),
  ];

  static const defaultExpense = [
    CustomCategory(
      id: 'cat_makanan',
      name: 'Makanan',
      emoji: '🍜',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_transport',
      name: 'Transport',
      emoji: '🚗',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_belanja',
      name: 'Belanja',
      emoji: '🛍️',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_tagihan',
      name: 'Tagihan',
      emoji: '📋',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_kesehatan',
      name: 'Kesehatan',
      emoji: '🏥',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_hiburan',
      name: 'Hiburan',
      emoji: '🎮',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_tabungan',
      name: 'Tabungan',
      emoji: '🏦',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_dana_darurat',
      name: 'Dana Darurat',
      emoji: '🛡️',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_investasi_ex',
      name: 'Investasi',
      emoji: '📊',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_cicilan',
      name: 'Cicilan',
      emoji: '💳',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_pendidikan',
      name: 'Pendidikan',
      emoji: '🎓',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_langganan',
      name: 'Langganan',
      emoji: '📺',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
    CustomCategory(
      id: 'cat_lainnya_ex',
      name: 'Lainnya',
      emoji: '✨',
      txType: CategoryTxType.expense,
      isDefault: true,
    ),
  ];
}

class CategoryEmojis {
  CategoryEmojis._();
  static const presets = [
    '🍜', '🚗', '🛍️', '💼', '💻', '🎮', '🏥', '📋', '💳', '🏦', //
    '📈', '📊', '🏪', '🎁', '✨', '🛡️', '🎓', '⚽', '✈️', '🏠',
    '🌟', '💎', '🔥', '🎯', '💡', '🍎', '☕', '👔', '📱', '🎵',
  ];
}

/// Account kinds; [liability] accounts (credit card, paylater) hold debt instead of money.
enum AccountType {
  cash('Cash', '💵'),
  bank('Bank', '🏦'),
  ewallet('E-wallet', '📱'),
  credit('Kartu kredit / PayLater', '💳', liability: true),
  investment('Investasi', '📈'),
  trading('Trading', '📊'),
  crypto('Kripto', '🪙'),
  other('Lainnya', '💼');

  final String label;
  final String emoji;
  final bool liability;
  const AccountType(this.label, this.emoji, {this.liability = false});
}

class WalletPocket {
  final String id;
  final String name;
  final String emoji;
  final Color color;
  final double initialBalance;
  final DateTime createdAt;
  final AccountType type;

  const WalletPocket({
    required this.id,
    required this.name,
    required this.emoji,
    required this.color,
    required this.initialBalance,
    required this.createdAt,
    this.type = AccountType.cash,
  });

  WalletPocket copyWith({
    String? name,
    String? emoji,
    Color? color,
    double? initialBalance,
    AccountType? type,
  }) => WalletPocket(
    id: id,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    color: color ?? this.color,
    initialBalance: initialBalance ?? this.initialBalance,
    createdAt: createdAt,
    type: type ?? this.type,
  );

  String toJsonString() => jsonEncode({
    'id': id,
    'name': name,
    'emoji': emoji,
    // 32-bit ARGB integer, same as the older app versions stored.
    'color': color.toARGB32(),
    'initialBalance': initialBalance,
    'createdAt': createdAt.toIso8601String(),
    'type': type.name,
  });

  factory WalletPocket.fromJson(Json j) => WalletPocket(
    id: j.str('id') ?? '',
    name: j.str('name') ?? '',
    emoji: j.str('emoji') ?? '💰',
    color: Color(j.long('color') ?? 0xFF2563EB),
    initialBalance: j.dbl('initialBalance') ?? 0.0,
    createdAt: Dates.parseDateTime(j.str('createdAt')) ?? DateTime.now(),
    type: AccountType.values.firstWhere(
      (e) => e.name == j.str('type'),
      orElse: () => AccountType.cash,
    ),
  );

  factory WalletPocket.fromJsonString(String s) =>
      WalletPocket.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));

  /// Pockets that always exist.
  static List<WalletPocket> get defaults => [
    WalletPocket(
      id: 'cash',
      name: 'Cash',
      emoji: '💵',
      color: const Color(0xFF10B981),
      initialBalance: 0,
      createdAt: DateTime(2024, 1, 1),
    ),
  ];
}

class WalletColors {
  WalletColors._();
  static const presets = [
    Color(0xFF2563EB),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFEF4444),
    Color(0xFF8B5CF6), //
    Color(0xFFEC4899),
    Color(0xFFF97316),
    Color(0xFF06B6D4),
    Color(0xFF14B8A6),
    Color(0xFF6366F1),
  ];
}

class WalletEmojis {
  WalletEmojis._();
  static const presets = [
    '🏦',
    '💵',
    '💳',
    '💰',
    '🌊',
    '🏧',
    '💼',
    '🎯',
    '🏠',
    '⭐',
    '🚀',
    '💎',
    '🌟',
    '🔥',
    '💡',
  ];
}
