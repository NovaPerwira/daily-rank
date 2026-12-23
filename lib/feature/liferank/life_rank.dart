import 'package:flutter/material.dart';

import '../../core/constants/rank_config.dart';
import '../../core/model/models.dart';
import '../character/character.dart';

/// The five areas of personal life that XP grows (columns of user_stats).
enum LifeStat {
  finance('Keuangan', '💰', Color(0xFF26A06A), 'financial'),
  career('Karier', '💼', Color(0xFF3B82F6), 'career'),
  habit('Kebiasaan', '🔥', Color(0xFFE5484D), 'habit'),
  knowledge('Wawasan', '📚', Color(0xFFC29400), 'knowledge'),
  health('Kesehatan', '💪', Color(0xFFFF375F), 'health');

  final String label;
  final String emoji;
  final Color color;
  final String column;
  const LifeStat(this.label, this.emoji, this.color, this.column);
}

extension UserStatsLifeX on UserStats? {
  int xpOf(LifeStat stat) {
    final s = this;
    if (s == null) return 0;
    return switch (stat) {
      LifeStat.finance => s.financialXp,
      LifeStat.career => s.careerXp,
      LifeStat.habit => s.habitXp,
      LifeStat.knowledge => s.knowledgeXp,
      LifeStat.health => s.healthXp,
    };
  }
}

/// Rank from XP earned by money, money habits and financial learning. Every rank except the last
/// has five divisions (V → I); the last one (Master Kebiasaan) counts stars instead, like ranked games.
class LifeRank {
  final int totalXp;
  final RankInfo rank;
  final int rankIndex;

  /// 5 (lowest) .. 1 (highest); 0 for the last rank.
  final int division;
  final int stars;
  final double progress;
  final int xpToNext;
  final String? nextLabel;

  const LifeRank(
    this.totalXp,
    this.rank,
    this.rankIndex,
    this.division,
    this.stars,
    this.progress,
    this.xpToNext,
    this.nextLabel,
  );

  String get label => division == 0
      ? '${rank.name} ⭐$stars'
      : '${rank.name} ${_roman(division)}';

  /// Comparable position, used to detect rank-ups.
  int get ordinal => rankIndex * 10 + (5 - division) + stars;
}

String _roman(int n) => const ['', 'I', 'II', 'III', 'IV', 'V'][n.clamp(0, 5)];

const int _starXp = 500;

LifeRank lifeRank(int totalXp) {
  final xp = totalXp < 0 ? 0 : totalXp;
  final rank = RankConfig.getRankInfo(xp);
  final idx = RankConfig.ranks.indexOf(rank);
  final next = RankConfig.getNextRank(xp);
  if (next == null) {
    final over = xp - rank.minXp;
    return LifeRank(
      xp,
      rank,
      idx,
      0,
      over ~/ _starXp,
      (over % _starXp) / _starXp,
      _starXp - over % _starXp,
      '${rank.name} ⭐${over ~/ _starXp + 1}',
    );
  }
  final span = rank.maxXp - rank.minXp + 1;
  final size = span / 5;
  final step = ((xp - rank.minXp) / size).toInt().clamp(0, 4);
  final division = 5 - step;
  final divStart = rank.minXp + (step * size).toInt();
  final divEnd = step == 4
      ? next.minXp
      : rank.minXp + ((step + 1) * size).toInt();
  final nextLabel = division == 1
      ? '${next.name} V'
      : '${rank.name} ${_roman(division - 1)}';
  return LifeRank(
    xp,
    rank,
    idx,
    division,
    0,
    ((xp - divStart) / (divEnd - divStart)).clamp(0.0, 1.0),
    divEnd - xp,
    nextLabel,
  );
}

/// Cosmetic rewards unlocked by reaching a rank (character accessories + avatar frame).
class RankReward {
  final int rankIndex;
  final String title;
  final Accessory? accessory;
  const RankReward(this.rankIndex, this.title, this.accessory);
}

String _rankName(int i) => RankConfig.ranks[i].name;

final List<RankReward> rankRewards = [
  RankReward(0, 'Bingkai avatar ${_rankName(0)}', null),
  RankReward(
    1,
    'Aksesori Ikat kepala + bingkai ${_rankName(1)}',
    Accessory.headband,
  ),
  RankReward(
    2,
    'Aksesori Kacamata + bingkai ${_rankName(2)}',
    Accessory.glasses,
  ),
  RankReward(
    3,
    'Aksesori Topi penyihir + bingkai ${_rankName(3)}',
    Accessory.wizardHat,
  ),
  RankReward(4, 'Bingkai api ${_rankName(4)}', null),
  RankReward(5, 'Aksesori Mahkota + bingkai ${_rankName(5)}', Accessory.crown),
  RankReward(6, 'Aura emas di avatar', null),
  RankReward(7, 'Bingkai emas ${_rankName(7)}', null),
];

/// Accessories are locked until the rank that rewards them (Tanpa is always available).
bool accessoryUnlocked(Accessory a, int rankIndex) {
  for (final r in rankRewards) {
    if (r.accessory == a) return rankIndex >= r.rankIndex;
  }
  return true;
}

RankInfo? unlockRankFor(Accessory a) {
  for (final r in rankRewards) {
    if (r.accessory == a) return RankConfig.ranks[r.rankIndex];
  }
  return null;
}

/// Which life stat a journey reward grows (healthy money habits build the whole person).
LifeStat statForReward(String key) {
  if (key.startsWith('career:')) return LifeStat.career;
  if (key.startsWith('health:')) return LifeStat.health;
  if (key.startsWith('learn:')) return LifeStat.knowledge;
  if (key.startsWith('habitq:')) return LifeStat.habit;
  if (key.startsWith('review:') ||
      key.startsWith('feedback:') ||
      key.endsWith(':summary'))
    return LifeStat.knowledge;
  if (key.endsWith(':track') ||
      key.endsWith(':checkin') ||
      key.endsWith(':complete7') ||
      key.startsWith('weekly:') ||
      key.startsWith('inbox:')) {
    return LifeStat.habit;
  }
  return LifeStat.finance;
}

/// Short title from the strongest stat, shown under the rank.
String lifeTitle(UserStats? stats) {
  // Only the stats that count toward the rank decide the title.
  LifeStat? best;
  for (final s in [LifeStat.finance, LifeStat.habit, LifeStat.knowledge]) {
    if (best == null || stats.xpOf(s) > stats.xpOf(best)) best = s;
  }
  if (best == null || stats.xpOf(best) == 0) return 'Petualang Baru';
  return switch (best) {
    LifeStat.finance => 'Sang Penjaga Harta',
    LifeStat.career => 'Pejuang Karier',
    LifeStat.habit => 'Si Konsisten',
    LifeStat.knowledge => 'Sang Pembelajar',
    LifeStat.health => 'Si Bugar',
  };
}
