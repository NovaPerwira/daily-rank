import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class FinancialProgressTier {
  final String name;
  final int minimumXp;
  const FinancialProgressTier(this.name, this.minimumXp);
}

class FinancialProgress {
  final FinancialProgressTier tier;
  final FinancialProgressTier? nextTier;
  final int xp;
  final int xpToNext;
  final double progress;
  const FinancialProgress(
    this.tier,
    this.nextTier,
    this.xp,
    this.xpToNext,
    this.progress,
  );
}

/// The single progression model used by the active finance experience.
class FinancialProgression {
  FinancialProgression._();

  static const int transactionXp = 10;
  static const int consistencyBonusXp = 5;

  static const tiers = [
    FinancialProgressTier('BRONZE', 0),
    FinancialProgressTier('SILVER', 500),
    FinancialProgressTier('GOLD', 1500),
    FinancialProgressTier('PLATINUM', 3500),
    FinancialProgressTier('DIAMOND', 7000),
  ];

  static FinancialProgress calculate(int xp) {
    final safeXp = xp < 0 ? 0 : xp;
    var index = 0;
    for (var i = 0; i < tiers.length; i++) {
      if (safeXp >= tiers[i].minimumXp) index = i;
    }
    final tier = tiers[index];
    if (index + 1 >= tiers.length)
      return FinancialProgress(tier, null, safeXp, 0, 1.0);
    final next = tiers[index + 1];
    final span = next.minimumXp - tier.minimumXp;
    final earned = safeXp - tier.minimumXp;
    return FinancialProgress(
      tier,
      next,
      safeXp,
      next.minimumXp - safeXp,
      (earned / span).clamp(0.0, 1.0),
    );
  }
}

class RankInfo {
  final String name;
  final String shortName;
  final int minXp;
  final int maxXp;
  final Color color;
  final Color glowColor;
  final String emoji;
  const RankInfo(
    this.name,
    this.shortName,
    this.minXp,
    this.maxXp,
    this.color,
    this.glowColor,
    this.emoji,
  );
}

/// The one XP ladder of the app. It measures habits and learning (recording, reviewing, lessons), NOT the
/// user's real financial status; real milestones live in the Journey achievements.
class RankConfig {
  RankConfig._();

  static const ranks = [
    RankInfo(
      'Pemula',
      'PM',
      0,
      999,
      AppColors.rankWarrior,
      Color(0x408B8B8B),
      '🌱',
    ),
    RankInfo(
      'Pencatat',
      'PC',
      1000,
      1999,
      AppColors.rankElite,
      Color(0x404CAF50),
      '🧾',
    ),
    RankInfo(
      'Pengatur',
      'PG',
      2000,
      2999,
      AppColors.rankMaster,
      Color(0x402196F3),
      '📊',
    ),
    RankInfo(
      'Penabung',
      'PN',
      3000,
      4499,
      AppColors.rankGrandmaster,
      Color(0x409C27B0),
      '🐷',
    ),
    RankInfo(
      'Investor',
      'IV',
      4500,
      5999,
      AppColors.rankEpic,
      Color(0x40FF9800),
      '📈',
    ),
    RankInfo(
      'Pembangun Aset',
      'PA',
      6000,
      7999,
      AppColors.rankLegend,
      Color(0x40F44336),
      '🏗️',
    ),
    RankInfo(
      'Ahli Kebiasaan',
      'AK',
      8000,
      9999,
      AppColors.rankMythic,
      Color(0x40E91E63),
      '🗝️',
    ),
    RankInfo(
      'Master Kebiasaan',
      'MK',
      10000,
      999999,
      AppColors.rankMythicalGlory,
      Color(0x40FFD700),
      '👑',
    ),
  ];

  static RankInfo getRankInfo(int xp) {
    for (var i = ranks.length - 1; i >= 0; i--) {
      if (xp >= ranks[i].minXp) return ranks[i];
    }
    return ranks[0];
  }

  static RankInfo? getNextRank(int xp) {
    final i = ranks.indexOf(getRankInfo(xp)) + 1;
    return i < ranks.length ? ranks[i] : null;
  }

  static double getProgressToNextRank(int xp) {
    final current = getRankInfo(xp);
    if (getNextRank(xp) == null) return 1.0;
    final range = current.maxXp - current.minXp + 1;
    return ((xp - current.minXp) / range).clamp(0.0, 1.0);
  }

  static int getXpToNextRank(int xp) {
    final next = getNextRank(xp);
    return next == null ? 0 : next.minXp - xp;
  }
}
