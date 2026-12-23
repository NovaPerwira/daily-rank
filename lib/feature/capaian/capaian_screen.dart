import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/nav/profile_button.dart';
import '../../core/ui/components.dart';
import '../../core/ui/fintech.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../closeday/calm_mode.dart';
import '../closeday/close_day_logic.dart';
import '../closeday/rank_ring.dart';
import '../journey/journey.dart';
import '../liferank/life_rank.dart';

/// Which accent a tile takes, so the grid reads as the design's mixed set of tinted badges.
enum CapaianTone { primary, gold, green, teal }

/// One tile of the hub: a place to go, with what is inside it.
class CapaianLink {
  final IconData icon;
  final String title;
  final String subtitle;
  final String route;
  final CapaianTone tone;
  const CapaianLink(
    this.icon,
    this.title,
    this.subtitle,
    this.route, [
    this.tone = CapaianTone.primary,
  ]);
}

/// Where each Capaian tile leads. Only features that exist today are listed, so no tile is a dead end.
const capaianLinks = <CapaianLink>[
  CapaianLink(
    Icons.card_giftcard_rounded,
    'Peti Harian',
    'Tiga misi, hadiah pasti',
    Routes.dailyChest,
    CapaianTone.gold,
  ),
  CapaianLink(
    Icons.military_tech_outlined,
    'Liga mingguan',
    'Liga kecil, opsional',
    Routes.league,
    CapaianTone.gold,
  ),
  CapaianLink(
    Icons.local_fire_department_outlined,
    'Teman streak',
    'Saling menjaga hari tertutup',
    Routes.friends,
    CapaianTone.green,
  ),
  CapaianLink(
    Icons.groups_2_outlined,
    'Komunitas',
    'Grup kecil tertutup',
    Routes.groups,
    CapaianTone.teal,
  ),
  CapaianLink(
    Icons.emoji_events_outlined,
    'Peringkat',
    'Papan konsistensi',
    Routes.leaderboard,
    CapaianTone.gold,
  ),
  CapaianLink(
    Icons.face_6_outlined,
    'Karakter',
    'Tampilan karaktermu',
    Routes.character,
    CapaianTone.green,
  ),
  CapaianLink(
    Icons.workspace_premium_outlined,
    'Statistik',
    'XP dan lencana',
    Routes.stats,
    CapaianTone.gold,
  ),
  CapaianLink(
    Icons.calendar_view_week_outlined,
    'Ringkasan minggu',
    'Minggu ini sekilas',
    Routes.weeklySummary,
    CapaianTone.primary,
  ),
  CapaianLink(
    Icons.insights_outlined,
    'Review bulanan',
    'Tutup bulan, dapat XP',
    Routes.review,
    CapaianTone.teal,
  ),
  CapaianLink(
    Icons.menu_book_outlined,
    'Belajar',
    'Materi singkat keuangan',
    Routes.learning,
    CapaianTone.green,
  ),
  CapaianLink(
    Icons.shield_outlined,
    'Arena dan tagihan',
    'Permainan opsional',
    Routes.arena,
    CapaianTone.primary,
  ),
];

/// Tiles that are game elements; Mode tenang leaves them out and keeps the money features.
const _gameRoutes = {
  Routes.dailyChest,
  Routes.league,
  Routes.friends,
  Routes.groups,
  Routes.leaderboard,
  Routes.character,
  Routes.stats,
  Routes.arena,
};

Color _tone(CapaianTone t) => switch (t) {
  CapaianTone.primary => AppColors.primary,
  CapaianTone.gold => AppColors.gold,
  CapaianTone.green => AppColors.xpGreen,
  CapaianTone.teal => const Color(0xFF1FA89A),
};

/// Capaian tab: rank and XP, this week's chest, and the way to everything that rewards good habits.
class CapaianScreen extends StatelessWidget {
  const CapaianScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CalmMode.instance,
    builder: (context, _) => _page(context, CalmMode.on),
  );

  Widget _page(BuildContext context, bool calm) {
    final top = MediaQuery.of(context).padding.top;
    final links = [
      for (final l in capaianLinks)
        if (!calm || !_gameRoutes.contains(l.route)) l,
    ];
    return Scaffold(
      backgroundColor: AppColors.background,
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, top + 12, 16, 110),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Capaian',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.8,
                      ),
                    ),
                    Text(
                      'Level, misi, dan hadiah dari kebiasaanmu',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const ProfileButton(),
            ],
          ),
          const SizedBox(height: 16),
          if (!calm) ...[
            ListenableBuilder(
              listenable: AuthStore.instance,
              builder: (context, _) =>
                  _RankHero(lifeRank(AuthStore.current.stats?.totalXp ?? 0)),
            ),
            const SizedBox(height: 12),
            const _ChestRow(),
            const SizedBox(height: 12),
          ],
          for (var i = 0; i < links.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _Tile(links[i])),
                    const SizedBox(width: 12),
                    Expanded(
                      child: i + 1 < links.length
                          ? _Tile(links[i + 1])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 4),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                IconBadge(
                  Icons.spa_outlined,
                  color: AppColors.teal,
                  size: 40,
                  radius: 12,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mode tenang',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Sembunyikan rank, XP, peti, dan peringkat. Fitur uang tetap ada.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                AppSwitch(
                  key: const ValueKey('calm-switch'),
                  value: calm,
                  onChanged: CalmMode.set,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            key: const ValueKey('capaian-how'),
            onTap: () => AppNav.open(Routes.howItWorks),
            color: AppColors.primary.al(0.08),
            noBorder: true,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.primary,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cara kerjanya',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The blue hero: rank badge, ring with the rank number, XP and the distance to the next rank.
class _RankHero extends StatelessWidget {
  final LifeRank r;
  const _RankHero(this.r);

  Widget _chip(String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white.al(0.16),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      t,
      style: const TextStyle(
        color: HeaderColors.text,
        fontSize: 10,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: HeroBackground(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _chip('Rank ${r.rankIndex + 1}'),
              const SizedBox(width: 8),
              _chip(r.label),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              RankRing(
                progress: r.progress,
                size: 76,
                stroke: 6,
                trackColor: Colors.white.al(0.2),
                arcColor: const Color(0xFFFFB347),
                child: Container(
                  color: Colors.white.al(0.12),
                  alignment: Alignment.center,
                  child: Text(
                    '${r.rankIndex + 1}',
                    style: const TextStyle(
                      color: HeaderColors.text,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${idrGroup(r.totalXp)} XP',
                      style: const TextStyle(
                        color: HeaderColors.text,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                    Text(
                      r.nextLabel == null
                          ? 'Puncak tertinggi tercapai'
                          : '${idrGroup(r.xpToNext)} XP lagi ke ${r.nextLabel}',
                      style: const TextStyle(
                        color: HeaderColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AppProgressBar(
            progress: r.progress,
            color: const Color(0xFFFFB347),
            track: Colors.white.al(0.2),
            height: 8,
          ),
        ],
      ),
    ),
  );
}

/// This week's chest as a row: progress and, when today is still open, the way to close it.
class _ChestRow extends StatelessWidget {
  const _ChestRow();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: JourneyStore.instance,
    builder: (context, _) {
      JourneyStore.ensureLoaded();
      final closed = JourneyStore.current.checkIns;
      final today = Dates.today();
      final week = weekProgress(closed, today);
      final isClosed = isDayClosed(closed, today);
      return AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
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
                    ),
                  ),
                  Text(
                    '${week.closed} dari 7 hari tertutup. Total ${totalClosedDays(closed)} hari, tidak pernah berkurang.',
                    key: const ValueKey('capaian-total'),
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            if (!isClosed) ...[
              const SizedBox(width: 10),
              Pressable(
                onTap: () => AppNav.push(Routes.closeDay),
                scale: 0.97,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Tutup',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}

class _Tile extends StatelessWidget {
  final CapaianLink link;
  const _Tile(this.link);

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${link.title}. ${link.subtitle}',
    excludeSemantics: true,
    child: AppCard(
      key: ValueKey('capaian-tile-${link.route}'),
      onTap: () => AppNav.open(link.route),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(link.icon, color: _tone(link.tone), size: 40, radius: 12),
          const SizedBox(height: 14),
          Text(
            link.title,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            link.subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
          ),
        ],
      ),
    ),
  );
}
