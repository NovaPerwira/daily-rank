import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../closeday/calm_mode.dart';
import '../closeday/close_day_logic.dart';
import '../journey/journey.dart';
import '../journey/journey_ui.dart';
import 'home_sections.dart';

/// Opened from the flame (or calendar) at the top of Beranda: the streak, this week and the weekly chest.
/// In calm mode only the week is shown, without the streak count or the chest.
class StreakScreen extends StatelessWidget {
  const StreakScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CalmMode.instance,
    builder: (context, _) {
      final calm = CalmMode.on;
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppTopBar(
          calm ? 'Minggu ini' : 'Streak',
          onBack: () => AppNav.popOr(Routes.dashboard),
        ),
        body: JourneyBuilder(
          builder: (context, journey, _) {
            final s = journey.streakInfo;
            final week = weekProgress(journey.state.checkIns, Dates.today());
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
              children: [
                if (!calm) ...[_StreakHero(s), const SizedBox(height: 12)],
                // Today's loop (recorded, checked) moved here from Beranda, next to the week.
                DailyLoopCard(journey),
                const SizedBox(height: 12),
                WeekCard(week: week),
                if (!calm) ...[
                  const SizedBox(height: 12),
                  WeeklyChestCard(
                    week: week,
                    onTap: () => AppNav.open(Routes.capaian),
                  ),
                ],
                if (s.atRisk) ...[
                  const SizedBox(height: 20),
                  PrimaryButton(
                    'Tutup hari sekarang',
                    onPressed: () => AppNav.push(Routes.closeDay),
                  ),
                ],
              ],
            );
          },
        ),
      );
    },
  );
}

class _StreakHero extends StatelessWidget {
  final Streak streak;
  const _StreakHero(this.streak);

  String get _message {
    if (streak.days == 0) {
      return 'Catat transaksi atau tutup hari untuk memulai streak.';
    }
    if (streak.atRisk) {
      return 'Hari ini belum tercatat. Catat atau tutup hari supaya streak tetap jalan.';
    }
    return 'Hari ini sudah tercatat. Sampai besok!';
  }

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
    child: Column(
      children: [
        Container(
          key: const ValueKey('streak-flame'),
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.gold.al(0.14),
          ),
          child: Icon(
            Icons.local_fire_department_rounded,
            color: streak.days > 0 ? AppColors.gold : AppColors.textMuted,
            size: 40,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${streak.days} hari',
          key: const ValueKey('streak-days'),
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 30,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
        Text(
          'beruntun',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 10),
        Text(
          _message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.primary.al(0.06),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(
                Icons.shield_outlined,
                size: 18,
                color: streak.shieldAvailable
                    ? AppColors.primary
                    : AppColors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  streak.shieldAvailable
                      ? 'Perisai tersedia: satu hari terlewat bulan ini dimaafkan.'
                      : 'Perisai bulan ini sudah terpakai.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
