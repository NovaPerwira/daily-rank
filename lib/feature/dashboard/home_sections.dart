import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../closeday/close_day_logic.dart';
import '../closeday/week_strip.dart';
import '../importer/inbox.dart';
import '../journey/journey.dart';
import '../finance/personal_plan.dart';
import '../journey/journey_data.dart';

/// The small gold "+10 XP" chip on a mission row; green once the mission is done.
class XpChip extends StatelessWidget {
  final int xp;
  final bool done;
  const XpChip(this.xp, {super.key, this.done = false});

  @override
  Widget build(BuildContext context) {
    final c = done ? AppColors.xpGreen : AppColors.gold;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: c.al(0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bolt_rounded, size: 13, color: c),
          const SizedBox(width: 2),
          Text(
            '+$xp XP',
            style: TextStyle(
              color: c,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Card heading: bold title with an optional trailing widget, as on every Beranda section.
class SectionHead extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const SectionHead(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
      ),
      ?trailing,
    ],
  );
}

/// "Misi hari ini": today's missions with a check, a short note and the XP each pays.
class MissionsCard extends StatelessWidget {
  final JourneyData d;

  /// Missions picked from the quiz answers: self-checked, small XP, once a day each.
  final List<PersonalQuest> personal;
  const MissionsCard(this.d, {super.key, this.personal = const []});

  /// Short names for the standing missions; the long ones stay in the journey logic.
  String _title(Quest q) {
    if (q.key.endsWith(':checkin')) return 'Tutup hari ini';
    if (q.key.endsWith(':complete7')) return 'Lengkapi catatan 7 hari';
    if (q.key.endsWith(':save')) return 'Setor ke tujuan';
    if (q.key.endsWith(':food')) return 'Jaga anggaran makan';
    return q.title;
  }

  String _note(Quest q, bool done) {
    if (done) return 'Selesai';
    if (q.key.endsWith(':checkin')) {
      final n = InboxStore.instance.pendingOnly;
      return n > 0 ? 'Konfirmasi $n item' : 'Tutup harimu';
    }
    if (q.key.endsWith(':complete7')) return 'Lengkapi catatan minggu ini';
    if (q.key.endsWith(':save')) return 'Setor ke tujuan tabungan';
    if (q.key.endsWith(':food')) return 'Jaga pengeluaran makan';
    return q.weekly ? 'Misi mingguan' : 'Misi harian';
  }

  VoidCallback? _tap(Quest q, bool claimed) {
    if (claimed) return null;
    if (q.key.endsWith(':checkin') && !q.done) {
      return () => AppNav.push(Routes.closeDay);
    }
    if (q.key.endsWith(':complete7') && !q.done) {
      return () => AppNav.push(Routes.catchUp);
    }
    if (q.done) return () => JourneyStore.claim(q.key, q.xp);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final list = d.questList.where((q) => !q.weekly).toList();
    final doneCount = list
        .where((q) => d.state.claimed.contains(q.key) || q.done)
        .length;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHead(
            'Misi hari ini',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$doneCount / ${list.length}',
                  key: const ValueKey('missions-count'),
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.card_giftcard_rounded,
                  size: 20,
                  color: AppColors.gold,
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          for (final q in list) _row(q),
          for (final q in personal.where((q) => q.id != 'log')) _personalRow(q),
          const SizedBox(height: 6),
          Text(
            'XP hanya dari kebiasaan, bukan dari besar uang.',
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

  Widget _personalRow(PersonalQuest q) {
    final key = 'pq:${Dates.iso(Dates.today())}:${q.id}';
    final done = d.state.claimed.contains(key);
    return _line(
      title: q.title,
      note: done ? 'Selesai' : q.detail,
      xp: Xp.personal,
      done: done,
      onTap: done ? null : () => JourneyStore.claim(key, Xp.personal),
    );
  }

  Widget _row(Quest q) {
    final claimed = d.state.claimed.contains(q.key);
    final done = claimed || q.done;
    return _line(
      title: _title(q),
      note: _note(q, done),
      xp: q.xp,
      done: done,
      onTap: _tap(q, claimed),
    );
  }

  Widget _line({
    required String title,
    required String note,
    required int xp,
    required bool done,
    required VoidCallback? onTap,
  }) {
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? AppColors.xpGreen : Colors.transparent,
                border: done
                    ? null
                    : Border.all(color: AppColors.cardBorder, width: 1.5),
              ),
              child: done
                  ? const Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 16,
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: done
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.1,
                    ),
                  ),
                  Text(
                    note,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            XpChip(xp, done: done),
          ],
        ),
      ),
    );
  }
}

/// "Peti Mingguan": the weekly goal (5 closed days of 7) as a progress bar.
class WeeklyChestCard extends StatelessWidget {
  final WeekProgress week;
  final VoidCallback? onTap;
  const WeeklyChestCard({super.key, required this.week, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = (week.closed / week.goal).clamp(0.0, 1.0);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                Icons.card_giftcard_rounded,
                color: AppColors.gold,
                size: 44,
                iconSize: 24,
                radius: 14,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Peti Mingguan',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      week.goalMet
                          ? 'Tujuan minggu ini tercapai.'
                          : 'Tutup ${week.goal} dari 7 hari. Tinggal ${week.remaining} hari lagi.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${week.closed.clamp(0, week.goal)} / ${week.goal}',
                key: const ValueKey('chest-count'),
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppProgressBar(
            progress: p,
            color: AppColors.gold,
            track: AppColors.gold.al(0.16),
            height: 8,
          ),
        ],
      ),
    );
  }
}

/// "Minggu ini" on Beranda: the week strip and the forgiving-streak note.
class WeekCard extends StatelessWidget {
  final WeekProgress week;
  const WeekCard({super.key, required this.week});

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(
          'Minggu ini',
          trailing: Text(
            '${week.closed} dari 7 hari',
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 14),
        WeekStrip(week: week),
        const SizedBox(height: 12),
        Text(
          'Hari yang lewat tidak menghapus total hari tertutupmu.',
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

/// "Jalur Kebebasan": the current stage of the six-stage freedom path.
class PathCard extends StatelessWidget {
  final JourneyData d;
  final VoidCallback? onTap;
  const PathCard(this.d, {super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final phases = d.phases;
    final cur = phases.firstWhere((p) => !p.done, orElse: () => phases.last);
    final reached = phases.where((p) => p.done).length;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHead(
            'Jalur Kebebasan',
            trailing: Pill(
              'Tercatat',
              color: AppColors.textSecondary,
              fontSize: 10,
              borderAlpha: null,
              bgAlpha: 0.1,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary.al(0.12),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${cur.number}',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cur.title,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      cur.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppProgressBar(
            progress: reached / phases.length,
            color: AppColors.xpGreen,
            track: AppColors.fill,
            height: 8,
          ),
        ],
      ),
    );
  }
}

/// "Peringkat" row on Beranda: the player's place on the board with a link to the full list.
class LeagueCard extends StatelessWidget {
  final int? rank;
  final int? players;
  final int xp;
  final VoidCallback? onTap;
  const LeagueCard({
    super.key,
    required this.rank,
    required this.players,
    required this.xp,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    child: Row(
      children: [
        IconBadge(
          Icons.emoji_events_outlined,
          color: AppColors.gold,
          size: 44,
          iconSize: 24,
          radius: 14,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Peringkat',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                rank == null
                    ? 'Lihat papan konsistensi. Nama disamarkan.'
                    : 'Peringkat $rank dari $players · ${idrGroup(xp)} XP',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 20),
      ],
    ),
  );
}
