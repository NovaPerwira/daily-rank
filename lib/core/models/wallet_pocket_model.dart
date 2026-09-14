import 'dart:convert';
import 'package:flutter/material.dart';

class WalletPocket {
  final String id;
  final String name;
  final String emoji;
  final Color color;
  final double initialBalance;
  final DateTime createdAt;

  const WalletPocket({
    required this.id,
    required this.name,
    required this.emoji,
    required this.color,
    required this.initialBalance,
    required this.createdAt,
  });

  WalletPocket copyWith({
    String? id,
    String? name,
    String? emoji,
    Color? color,
    double? initialBalance,
    DateTime? createdAt,
  }) {
    return WalletPocket(
      id: id ?? this.id,
      name: name ?? this.name,
      emoji: emoji ?? this.emoji,
      color: color ?? this.color,
      initialBalance: initialBalance ?? this.initialBalance,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'emoji': emoji,
      'color': color.toARGB32(),
      'initialBalance': initialBalance,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory WalletPocket.fromJson(Map<String, dynamic> json) {
    return WalletPocket(
      id: json['id'] as String,
      name: json['name'] as String,
      emoji: json['emoji'] as String? ?? '💰',
      color: Color(json['color'] as int? ?? 0xFF2563EB),
      initialBalance: (json['initialBalance'] as num?)?.toDouble() ?? 0.0,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory WalletPocket.fromJsonString(String str) =>
      WalletPocket.fromJson(jsonDecode(str) as Map<String, dynamic>);

  /// Default pockets yang selalu ada
  static List<WalletPocket> get defaults => [
        WalletPocket(
          id: 'cash',
          name: 'Cash',
          emoji: '💵',
          color: const Color(0xFF10B981),
          initialBalance: 0,
          createdAt: DateTime(2024),
        ),
      ];
}

/// Preset warna untuk pilihan di UI
class WalletColors {
  static const List<Color> presets = [
    Color(0xFF2563EB), // Blue
    Color(0xFF10B981), // Green
    Color(0xFFF59E0B), // Amber
    Color(0xFFEF4444), // Red
    Color(0xFF8B5CF6), // Purple
    Color(0xFFEC4899), // Pink
    Color(0xFFF97316), // Orange
    Color(0xFF06B6D4), // Cyan
    Color(0xFF14B8A6), // Teal
    Color(0xFF6366F1), // Indigo
  ];
}

/// Preset emoji untuk pilihan di UI
class WalletEmojis {
  static const List<String> presets = [
    '🏦', '💵', '💳', '💰', '🌊', '🏧', '💼', '🎯', '🏠', '⭐',
    '🚀', '💎', '🌟', '🔥', '💡',
  ];
}
