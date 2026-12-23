import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/components.dart';
import '../../core/ui/fintech.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../importer/inbox.dart';
import '../journey/journey.dart';
import '../liferank/life_rank.dart';
import 'close_day_logic.dart';
import 'week_strip.dart';

/// The home card of the app: close today in about ten seconds, or see that it is already closed.
/// A blue hero (invitation, button, rank progress) followed by this week's card, as in the design.
class CloseDayCardView extends StatelessWidget {
  /// Rows waiting in the Inbox.
  final int waiting;
  final bool closed;
  final WeekProgress week;
  final VoidCallback onClose;

  /// Rank shown as a progress bar in the hero; hidden when null.
  final String? rankLabel;
  final double rankProgress;
  final String? rankHint;

  /// False when the week is shown as its own card further down (Beranda).
  final bool showWeek;

  /// A white one-row card (Beranda, under the balance): no rank bar, the week is never shown.
  final bool compact;
  const CloseDayCardView({
    super.key,
    required this.waiting,
    required this.closed,
    required this.week,
    required this.onClose,
    this.rankLabel,
    this.rankProgress = 0,
    this.rankHint,
    this.showWeek = true,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) => compact
      ? _compact()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _hero(),
            if (showWeek) ...[const SizedBox(height: 12), _weekCard()],
          ],
        );

  Widget _compact() {
    final subtitle = closed
        ? 'Sampai besok. Total hari tertutupmu tidak berkurang.'
        : waiting > 0
        ? '$waiting item menunggu · sekitar 10 detik'
        : 'Periksa lalu tekan Betul · sekitar 10 detik';
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          IconBadge(
            closed ? Icons.check_rounded : Icons.nights_stay_outlined,
            color: closed ? AppColors.xpGreen : AppColors.primary,
            size: 40,
            iconSize: 20,
            radius: 12,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  closed ? 'Hari ini sudah tertutup' : 'Tutup harimu',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  key: const ValueKey('close-card-status'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          if (!closed) ...[
            const SizedBox(width: 10),
            Semantics(
              button: true,
              label: 'Tutup Hari',
              excludeSemantics: true,
              child: Pressable(
                onTap: onClose,
                scale: 0.96,
                child: Container(
                  key: const ValueKey('close-day-cta'),
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Tutup',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _hero() {
    const white = HeaderColors.text;
    const muted = HeaderColors.textMuted;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: HeroBackground(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Hari ini',
                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.al(0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    closed
                        ? 'Tertutup'
                        : (waiting > 0
                              ? '$waiting item menunggu'
                              : 'Tidak ada item menunggu'),
                    key: const ValueKey('close-card-status'),
                    style: const TextStyle(
                      color: white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        closed ? 'Hari ini sudah tertutup' : 'Tutup harimu',
                        style: const TextStyle(
                          color: white,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.6,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        closed
                            ? 'Sampai besok. Total hari tertutupmu tidak pernah berkurang.'
                            : 'Periksa lalu tekan Betul. Sekitar 10 detik.',
                        style: const TextStyle(
                          color: muted,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.al(0.15),
                  ),
                  child: Icon(
                    closed
                        ? Icons.check_rounded
                        : Icons.local_fire_department_rounded,
                    color: const Color(0xFFFFB347),
                    size: 28,
                  ),
                ),
              ],
            ),
            if (!closed) ...[
              const SizedBox(height: 14),
              Semantics(
                button: true,
                label: 'Tutup Hari',
                excludeSemantics: true,
                child: Pressable(
                  onTap: onClose,
                  scale: 0.98,
                  child: Container(
                    key: const ValueKey('close-day-cta'),
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'Tutup Hari',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (rankLabel != null) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      rankLabel!,
                      key: const ValueKey('close-card-rank'),
                      style: const TextStyle(
                        color: muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (rankHint != null)
                    Text(
                      rankHint!,
                      style: const TextStyle(
                        color: Color(0xFFFFB347),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              AppProgressBar(
                progress: rankProgress,
                color: const Color(0xFFFFB347),
                track: Colors.white.al(0.2),
                height: 8,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _weekCard() {
    final goalLine = week.goalMet
        ? 'Tujuan minggu ini tercapai'
        : 'Tujuan ${week.goal} hari. Tinggal ${week.remaining} hari lagi; satu atau dua hari terlewat tidak apa-apa.';
    return AppCard(
      padding: const EdgeInsets.all(14),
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
                '${week.closed} dari 7 hari',
                key: const ValueKey('close-card-week'),
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          WeekStrip(week: week),
          const SizedBox(height: 10),
          Text(
            goalLine,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// [CloseDayCardView] wired to the Inbox, the journey store and the rank.
class CloseDayCard extends StatefulWidget {
  final bool showWeek;
  final bool compact;
  const CloseDayCard({super.key, this.showWeek = true, this.compact = false});
  @override
  State<CloseDayCard> createState() => _CloseDayCardState();
}

class _CloseDayCardState extends State<CloseDayCard> {
  @override
  void initState() {
    super.initState();
    JourneyStore.ensureLoaded();
    InboxStore.instance.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      InboxStore.instance,
      JourneyStore.instance,
      AuthStore.instance,
    ]),
    builder: (context, _) {
      final closedDays = JourneyStore.current.checkIns;
      final today = Dates.today();
      final r = lifeRank(AuthStore.current.stats?.totalXp ?? 0);
      return CloseDayCardView(
        showWeek: widget.showWeek,
        compact: widget.compact,
        waiting: InboxStore.instance.pendingOnly,
        closed: isDayClosed(closedDays, today),
        week: weekProgress(closedDays, today),
        onClose: () => AppNav.push(Routes.closeDay),
        rankLabel: r.label,
        rankProgress: r.progress,
        rankHint: r.nextLabel == null
            ? null
            : '${idrGroup(r.xpToNext)} XP lagi',
      );
    },
  );
}
