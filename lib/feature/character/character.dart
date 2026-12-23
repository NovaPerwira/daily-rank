import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/services/prefs.dart';
import '../../core/util/json.dart';

enum Gender {
  male('Laki-laki'),
  female('Perempuan');

  final String label;
  const Gender(this.label);
}

enum Accessory {
  none('Tanpa'),
  glasses('Kacamata'),
  headband('Ikat kepala'),
  crown('Mahkota'),
  wizardHat('Topi penyihir');

  final String label;
  const Accessory(this.label);
}

/// Financial risk tier; at [high] every character switches to its fierce look.
enum RiskLevel {
  low('Aman', Color(0xFF1FA463), '🛡️'),
  medium('Waspada', Color(0xFFE08A00), '⚠️'),
  high('Bahaya', Color(0xFFE5484D), '🔥');

  final String label;
  final Color color;
  final String emoji;
  const RiskLevel(this.label, this.color, this.emoji);

  /// Scores the onboarding answers (obligations, reserve, income stability, appetite)
  /// plus this month's recorded cashflow. Educational signal only.
  static RiskLevel evaluate(
    Map<String, String> answers, {
    double monthIncome = 0.0,
    double monthExpense = 0.0,
  }) {
    var score = 0;
    bool has(String key, String id) =>
        answers[key]?.split(',').contains(id) == true;
    score += switch (answers['needs']) {
      'short' => 2,
      'even' => 1,
      _ => 0,
    };
    score += switch (answers['reserve']) {
      'none' => 2,
      'lt3' => 1,
      _ => 0,
    };
    score += switch (answers['debt_status']) {
      'overdue' => 3,
      'late' => 2,
      'tight' => 1,
      _ => 0,
    };
    if (has('debt_type', 'pinjol')) score += 2;
    if (has('debt_type', 'paylater')) score += 1;
    score += switch (answers['income']) {
      'none' || 'variable' => 1,
      _ => 0,
    };
    if (answers['drop'] == 'buy') score += 1;
    if (answers['priority'] == 'max') score += 1;
    if (has('pain', 'obligations')) score += 1;
    if (has('pain', 'impulse')) score += 1;
    if (monthIncome <= 0.0 && monthExpense > 0.0) {
      score += 2;
    } else if (monthIncome > 0.0 && monthExpense > monthIncome) {
      score += 3;
    } else if (monthIncome > 0.0 && monthExpense > monthIncome * 0.9) {
      score += 1;
    }
    if (score >= 6) return high;
    if (score >= 3) return medium;
    return low;
  }
}

const skinTones = [
  Color(0xFFFFE0C7),
  Color(0xFFF6C9A0),
  Color(0xFFE0A878),
  Color(0xFFB97A50),
  Color(0xFF8A5634),
];
const hairColors = [
  Color(0xFF2B1E16),
  Color(0xFF5A3825),
  Color(0xFFB07A3B),
  Color(0xFFE9C46A),
  Color(0xFF7C5CC4),
  Color(0xFFD94F70),
];
const outfitColors = [
  Color(0xFF5B3E96), Color(0xFF8E6CCF), Color(0xFF3B82F6), Color(0xFF14B8A6), //
  Color(0xFF1FA463), Color(0xFFE08A00), Color(0xFFE5484D), Color(0xFF334155),
];

class CharacterConfig {
  final String name;
  final Gender gender;
  final int skin;
  final int hair;
  final int outfit;
  final Accessory accessory;

  const CharacterConfig({
    required this.name,
    required this.gender,
    this.skin = 1,
    this.hair = 0,
    this.outfit = 0,
    this.accessory = Accessory.none,
  });

  Color get skinColor => skinTones[skin.clamp(0, skinTones.length - 1)];
  Color get hairColor => hairColors[hair.clamp(0, hairColors.length - 1)];
  Color get outfitColor =>
      outfitColors[outfit.clamp(0, outfitColors.length - 1)];

  CharacterConfig copyWith({
    String? name,
    Gender? gender,
    int? skin,
    int? hair,
    int? outfit,
    Accessory? accessory,
  }) => CharacterConfig(
    name: name ?? this.name,
    gender: gender ?? this.gender,
    skin: skin ?? this.skin,
    hair: hair ?? this.hair,
    outfit: outfit ?? this.outfit,
    accessory: accessory ?? this.accessory,
  );

  String toJson() => jsonEncode({
    'name': name,
    'gender': gender.name,
    'skin': skin,
    'hair': hair,
    'outfit': outfit,
    'accessory': accessory.name,
  });

  static const defaultHero = CharacterConfig(
    name: 'Hero',
    gender: Gender.male,
    skin: 1,
    hair: 0,
    outfit: 0,
  );
  static const defaultMentor = CharacterConfig(
    name: 'Sensei Kavu',
    gender: Gender.female,
    skin: 1,
    hair: 4,
    outfit: 1,
    accessory: Accessory.wizardHat,
  );

  static CharacterConfig fromJson(String? raw, CharacterConfig fallback) {
    final o = decodeJsonObject(raw);
    if (o == null) return fallback;
    final name = o.str('name');
    return CharacterConfig(
      name: (name != null && name.trim().isNotEmpty) ? name : fallback.name,
      gender: Gender.values.firstWhere(
        (e) => e.name == o.str('gender'),
        orElse: () => fallback.gender,
      ),
      skin: o.int_('skin') ?? fallback.skin,
      hair: o.int_('hair') ?? fallback.hair,
      outfit: o.int_('outfit') ?? fallback.outfit,
      accessory: Accessory.values.firstWhere(
        (e) => e.name == o.str('accessory'),
        orElse: () => fallback.accessory,
      ),
    );
  }
}

/// The player's hero, their guide and the latest risk tier, stored per account on the device.
class CharacterStore extends ChangeNotifier {
  CharacterStore._();
  static final CharacterStore instance = CharacterStore._();

  static String _key(String base) => '$base:${AccountScope.user ?? 'guest'}';

  CharacterConfig hero = CharacterConfig.defaultHero;
  CharacterConfig mentor = CharacterConfig.defaultMentor;
  RiskLevel risk = RiskLevel.low;

  String? _loadedFor;

  /// Reloads when the signed-in account changes.
  void ensureLoaded() {
    final owner = AccountScope.user ?? 'guest';
    if (_loadedFor == owner) return;
    _loadedFor = owner;
    hero = CharacterConfig.fromJson(
      Prefs.getString(_key('character_hero_v1')),
      CharacterConfig.defaultHero,
    );
    mentor = CharacterConfig.fromJson(
      Prefs.getString(_key('character_mentor_v1')),
      CharacterConfig.defaultMentor,
    );
    final r = Prefs.getString(_key('character_risk_v1'));
    risk = RiskLevel.values.firstWhere(
      (e) => e.name == r,
      orElse: () => RiskLevel.low,
    );
    notifyListeners();
  }

  void saveHero(CharacterConfig config) {
    hero = config;
    Prefs.setString(_key('character_hero_v1'), config.toJson());
    notifyListeners();
  }

  void saveMentor(CharacterConfig config) {
    mentor = config;
    Prefs.setString(_key('character_mentor_v1'), config.toJson());
    notifyListeners();
  }

  void updateRisk(RiskLevel level) {
    if (risk == level) return;
    risk = level;
    Prefs.setString(_key('character_risk_v1'), level.name);
    notifyListeners();
  }
}

/// What the guide says on the dashboard for each tier.
(String, String) mentorMessage(
  RiskLevel level,
  String mentorName,
) => switch (level) {
  RiskLevel.low => (
    'Kondisi aman ✨',
    '$mentorName bangga! Catatanmu sehat. Pertahankan ritme catat harian dan sisihkan sedikit untuk cadangan.',
  ),
  RiskLevel.medium => (
    'Mode waspada',
    'Ada sinyal yang perlu dicek: pengeluaran mendekati pemasukan atau cadangan masih tipis. Yuk tinjau 3 pengeluaran terbesarmu.',
  ),
  RiskLevel.high => (
    'ZONA BAHAYA!',
    'Pengeluaran atau kewajibanmu sudah berisiko. Stop belanja impulsif, prioritaskan tagihan, dan catat semua transaksi hari ini.',
  ),
};
