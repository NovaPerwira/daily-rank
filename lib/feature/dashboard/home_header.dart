import 'package:flutter/material.dart';

import '../../core/ui/components.dart';
import '../../core/ui/fintech.dart';
import '../closeday/rank_ring.dart';

/// Top of Beranda: the avatar in a rank-progress ring, the greeting with the current rank, and on the right the
/// streak (a flame with the day count, or a calendar in calm mode or before a streak starts) and the hide-amounts toggle.
class HomeHeader extends StatelessWidget {
  final String name;
  final String rankLabel;
  final double rankProgress;
  final Widget avatar;

  /// Consecutive days; the pill is hidden at 0.
  final int streakDays;
  final bool hidden;
  final VoidCallback onToggleHidden;
  final VoidCallback onProfile;

  /// Opens the streak and this-week page; the indicator is not tappable when null.
  final VoidCallback? onStreak;

  /// Mode tenang: no rank ring, no rank label and no streak pill.
  final bool calm;
  const HomeHeader({
    super.key,
    required this.name,
    required this.rankLabel,
    required this.rankProgress,
    required this.avatar,
    required this.streakDays,
    required this.hidden,
    required this.onToggleHidden,
    required this.onProfile,
    this.onStreak,
    this.calm = false,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Semantics(
        button: true,
        label: 'Profil',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onProfile,
          child: calm
              ? SizedBox(width: 52, height: 52, child: avatar)
              : RankRing(progress: rankProgress, size: 52, child: avatar),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Halo, $name',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            if (!calm)
              Text(
                rankLabel,
                key: const ValueKey('home-rank'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
      _streakButton(),
      IconButton(
        tooltip: hidden ? 'Tampilkan nominal' : 'Sembunyikan nominal',
        onPressed: onToggleHidden,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        icon: Icon(
          hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          color: AppColors.textPrimary,
          size: 22,
        ),
      ),
    ],
  );

  /// A flame with the day count while a streak runs; a calendar in calm mode (no streak shown) or at 0 days.
  Widget _streakButton() {
    final flame = !calm && streakDays > 0;
    return Semantics(
      button: true,
      label: flame ? 'Streak $streakDays hari' : 'Minggu ini',
      excludeSemantics: true,
      child: Pressable(
        onTap: onStreak,
        scale: 0.94,
        child: Container(
          key: ValueKey(flame ? 'home-streak' : 'home-calendar'),
          height: 40,
          constraints: const BoxConstraints(minWidth: 40),
          padding: EdgeInsets.symmetric(horizontal: flame ? 10 : 0),
          decoration: BoxDecoration(
            color: flame ? AppColors.gold.al(0.14) : AppColors.card,
            borderRadius: BorderRadius.circular(999),
            border: flame ? null : Border.all(color: AppColors.cardBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                flame
                    ? Icons.local_fire_department_rounded
                    : Icons.calendar_month_outlined,
                color: flame ? AppColors.gold : AppColors.textPrimary,
                size: 20,
              ),
              if (flame) ...[
                const SizedBox(width: 4),
                Text(
                  '$streakDays',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The balance as Beranda's hero (top of the page), with this month's income, expense and savings rate under it.
class BalanceCard extends StatelessWidget {
  final Widget amount;

  /// "Bulan November"; shown above the month row.
  final String? monthLabel;

  /// The month row is left out when null.
  final String? income;
  final String? expense;
  final String? savings;
  const BalanceCard({
    super.key,
    required this.amount,
    this.monthLabel,
    this.income,
    this.expense,
    this.savings,
  });

  @override
  Widget build(BuildContext context) {
    const muted = HeaderColors.textMuted;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: HeroBackground(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Saldo',
                    style: TextStyle(
                      color: muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.al(0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Tercatat',
                    style: TextStyle(
                      color: HeaderColors.text,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            amount,
            if (income != null) ...[
              const SizedBox(height: 16),
              Container(height: 1, color: Colors.white.al(0.14)),
              const SizedBox(height: 12),
              if (monthLabel != null) ...[
                Text(
                  monthLabel!,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: _HeroStat(
                      icon: Icons.south_west_rounded,
                      label: 'Pemasukan',
                      value: income!,
                    ),
                  ),
                  Expanded(
                    child: _HeroStat(
                      icon: Icons.north_east_rounded,
                      label: 'Pengeluaran',
                      value: expense ?? '-',
                    ),
                  ),
                  Expanded(
                    child: _HeroStat(
                      icon: Icons.savings_outlined,
                      label: 'Menabung',
                      value: savings ?? '-',
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _HeroStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Icon(icon, size: 13, color: HeaderColors.textMuted),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: HeaderColors.textMuted,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 3),
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: HeaderColors.text,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}
