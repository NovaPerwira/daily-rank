import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../liferank/life_rank.dart';
import 'close_day_controller.dart';
import 'close_day_logic.dart';
import 'week_strip.dart';

/// Shown right after a day is closed: what it was worth (total days, streak, XP, week, rank).
/// Rewards here come from the habit of closing, never from how much money was involved.
class DayClosedScreen extends StatelessWidget {
  final CloseResult? result;

  /// Tests pass a fixed stats source; the app reads the signed-in user's stats.
  final int Function()? totalXp;
  const DayClosedScreen({super.key, required this.result, this.totalXp});

  @override
  Widget build(BuildContext context) {
    final r = result;
    if (r == null) {
      // Opened without a result (for example after a restart): nothing to celebrate, go home.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => AppNav.go(Routes.dashboard),
      );
      return Scaffold(backgroundColor: AppColors.background);
    }
    final reduce = MediaQuery.of(context).disableAnimations;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: reduce ? 1 : 0.6, end: 1),
                duration: reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 520),
                curve: Curves.easeOutBack,
                builder: (context, v, child) =>
                    Transform.scale(scale: v, child: child),
                child: Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.gold.al(0.14),
                  ),
                  child: Icon(
                    Icons.local_fire_department_rounded,
                    color: AppColors.gold,
                    size: 64,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '${r.totalClosed} hari tertutup',
              key: const ValueKey('day-closed-total'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              r.kind == CloseKind.empty
                  ? 'Hari ini ditutup sebagai tanpa transaksi. Total ini tidak pernah berkurang.'
                  : 'Kamu menutup hari ini. Total ini tidak pernah berkurang.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 18),
            AppCard(
              child: Row(
                children: [
                  IconBadge(
                    Icons.bolt_rounded,
                    color: AppColors.gold,
                    size: 40,
                    radius: 12,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.xpPaid > 0
                              ? '+${r.xpPaid} XP Kebiasaan'
                              : 'XP hari ini sudah kamu ambil',
                          key: const ValueKey('day-closed-xp'),
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'XP datang dari kebiasaan menutup hari, bukan dari besar uang.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (r.streakDays >= 2)
                    Pill(
                      'Streak ${r.streakDays} hari',
                      color: AppColors.gold,
                      fontSize: 11,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Minggu ini',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${r.week.closed} dari 7 hari',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  WeekStrip(week: r.week),
                  const SizedBox(height: 10),
                  Text(
                    r.week.goalMet
                        ? 'Tujuan minggu ini tercapai.'
                        : 'Tujuan ${r.week.goal} hari. Tinggal ${r.week.remaining} hari lagi; satu atau dua hari terlewat tidak apa-apa.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _RankCard(totalXp: totalXp),
            const SizedBox(height: 24),
            PrimaryButton(
              'Selesai',
              onPressed: () => AppNav.go(Routes.dashboard),
            ),
            const SizedBox(height: 4),
            Center(
              child: AppTextButton(
                'Lihat Capaian',
                onPressed: () => AppNav.go(Routes.capaian),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankCard extends StatelessWidget {
  final int Function()? totalXp;
  const _RankCard({this.totalXp});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AuthStore.instance,
    builder: (context, _) {
      final r = lifeRank(
        totalXp?.call() ?? AuthStore.current.stats?.totalXp ?? 0,
      );
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.label,
                    key: const ValueKey('day-closed-rank'),
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  r.nextLabel == null
                      ? 'Puncak'
                      : '${idrGroup(r.xpToNext)} XP lagi',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AppProgressBar(
              progress: r.progress,
              color: AppColors.gold,
              height: 8,
            ),
            if (r.nextLabel != null) ...[
              const SizedBox(height: 6),
              Text(
                'Menuju ${r.nextLabel}',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
              ),
            ],
          ],
        ),
      );
    },
  );
}
