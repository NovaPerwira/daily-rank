import 'package:flutter/material.dart';
import 'package:life_rank/core/constants/wealth_config.dart';
import 'interactive_rank_emblem.dart';

enum WealthBadgeSize { small, medium, large }

class WealthBadgeWidget extends StatelessWidget {
  final int financialXp;
  final WealthBadgeSize size;
  final bool animated;
  final bool showLabel;

  const WealthBadgeWidget({
    super.key,
    required this.financialXp,
    this.size = WealthBadgeSize.medium,
    this.animated = false,
    this.showLabel = true,
  });

  static const _icons = [
    Icons.eco_rounded,
    Icons.bolt_rounded,
    Icons.account_balance_rounded,
    Icons.diamond_rounded,
    Icons.workspace_premium_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final rank = WealthConfig.getRankFromXp(financialXp);
    final next = WealthConfig.getNextRank(financialXp);
    final labelSize = switch (size) {
      WealthBadgeSize.small => 9.0,
      WealthBadgeSize.medium => 12.0,
      WealthBadgeSize.large => 15.0,
    };
    final badge = InteractiveRankEmblem(
      size: switch (size) {
        WealthBadgeSize.small => 52,
        WealthBadgeSize.medium => 80,
        WealthBadgeSize.large => 110,
      },
      color: rank.color,
      icon: _icons[WealthConfig.ranks.indexOf(rank)],
      name: rank.name,
      summary: '${rank.subtitle} • $financialXp financial XP',
      target: next == null
          ? 'Highest wealth rank reached!'
          : '${WealthConfig.formatAmount(WealthConfig.getUsdToNextRank(financialXp), CurrencyMode.idr)} to ${next.name}',
      progress: WealthConfig.getProgressToNextRank(financialXp),
      animated: animated,
    );
    if (!showLabel) return badge;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          decoration: BoxDecoration(
            color: rank.color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: rank.color.withValues(alpha: 0.5)),
          ),
          child: Text(
            rank.name.toUpperCase(),
            style: TextStyle(
              color: rank.color,
              fontSize: labelSize,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          rank.subtitle,
          style: TextStyle(
            color: rank.color.withValues(alpha: 0.65),
            fontSize: labelSize - 1,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}
