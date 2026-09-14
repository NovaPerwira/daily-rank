import 'package:flutter/material.dart';
import 'package:life_rank/core/constants/rank_config.dart';
import 'interactive_rank_emblem.dart';

enum RankBadgeSize { small, medium, large }

class RankBadgeWidget extends StatelessWidget {
  final int xp;
  final RankBadgeSize size;
  final bool showLabel;
  final bool animated;

  const RankBadgeWidget({
    super.key,
    required this.xp,
    this.size = RankBadgeSize.medium,
    this.showLabel = true,
    this.animated = false,
  });

  static const _icons = [
    Icons.gps_fixed_rounded,
    Icons.shield_rounded,
    Icons.military_tech_rounded,
    Icons.auto_awesome_rounded,
    Icons.local_fire_department_rounded,
    Icons.star_rounded,
    Icons.diamond_rounded,
    Icons.workspace_premium_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final rank = RankConfig.getRankInfo(xp);
    final next = RankConfig.getNextRank(xp);
    final badge = InteractiveRankEmblem(
      size: switch (size) {
        RankBadgeSize.small => 48,
        RankBadgeSize.medium => 72,
        RankBadgeSize.large => 100,
      },
      color: rank.color,
      icon: _icons[RankConfig.ranks.indexOf(rank)],
      name: rank.name,
      summary: '$xp XP earned',
      target: next == null
          ? 'Highest rank reached!'
          : '${RankConfig.getXpToNextRank(xp)} XP to ${next.name}',
      progress: RankConfig.getProgressToNextRank(xp),
      animated: animated,
    );
    if (!showLabel) return badge;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        const SizedBox(height: 6),
        Text(
          rank.name.toUpperCase(),
          style: TextStyle(
            color: rank.color,
            fontSize: switch (size) {
              RankBadgeSize.small => 9,
              RankBadgeSize.medium => 12,
              RankBadgeSize.large => 16,
            },
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
      ],
    );
  }
}
