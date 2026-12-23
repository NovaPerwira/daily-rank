import 'package:flutter/material.dart';

import '../../core/constants/rank_config.dart';
import '../../core/model/models.dart';
import '../../core/services/prefs.dart';
import '../../core/ui/components.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/rank_widgets.dart';
import '../../core/util/format.dart';
import '../../core/nav/nav.dart';
import '../auth/auth_store.dart';
import 'life_rank.dart';

class LifeRankEmblem extends StatelessWidget {
  final LifeRank r;
  final double size;
  final bool animated;
  final Color? color;
  const LifeRankEmblem(
    this.r, {
    super.key,
    required this.size,
    this.animated = true,
    this.color,
  });

  @override
  Widget build(BuildContext context) => InteractiveRankEmblem(
    size: size,
    color: color ?? r.rank.color,
    icon: rankIcons[r.rankIndex],
    name: 'Life Rank: ${r.label}',
    summary:
        '${idrGroup(r.totalXp)} XP dari keuangan, kebiasaan & wawasan finansial',
    target: r.nextLabel == null
        ? 'Rank tertinggi!'
        : '${idrGroup(r.xpToNext)} XP lagi menuju ${r.nextLabel}',
    progress: r.progress,
    animated: animated,
  );
}

/// Game HUD for the dark home header: rank emblem, division, XP bar and title.
class LifeRankHud extends StatelessWidget {
  final UserStats? stats;
  final Color textColor;
  final Color mutedColor;
  const LifeRankHud({
    super.key,
    required this.stats,
    required this.textColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    final r = lifeRank(stats?.totalXp ?? 0);
    // Dark header: lift low-contrast rank colours (e.g. Warrior grey) towards white.
    final tone = Color.lerp(r.rank.color, Colors.white, 0.45)!;
    return Row(
      children: [
        LifeRankEmblem(r, size: 64, color: tone),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                lifeTitle(stats).toUpperCase(),
                style: TextStyle(
                  color: mutedColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                ),
              ),
              Text(
                r.label,
                style: TextStyle(
                  color: tone,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: r.progress),
                duration: const Duration(milliseconds: 900),
                builder: (context, v, _) => Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: Colors.white.al(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: v < 0.03 ? 0.03 : v,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        gradient: LinearGradient(colors: [tone.al(0.7), tone]),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                r.nextLabel == null
                    ? 'Puncak tertinggi tercapai'
                    : '${idrGroup(r.xpToNext)} XP lagi → ${r.nextLabel}',
                style: TextStyle(color: mutedColor, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Road of all eight ranks with the current one highlighted and the next reward.
class _RankRoad extends StatelessWidget {
  final LifeRank r;
  const _RankRoad(this.r);

  @override
  Widget build(BuildContext context) {
    RankReward? next;
    for (final rw in rankRewards) {
      if (rw.rankIndex > r.rankIndex) {
        next = rw;
        break;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < RankConfig.ranks.length; i++) ...[
                () {
                  final rank = RankConfig.ranks[i];
                  final reached = i <= r.rankIndex;
                  final current = i == r.rankIndex;
                  return SizedBox(
                    width: 62,
                    child: Column(
                      children: [
                        Container(
                          width: current ? 44 : 34,
                          height: current ? 44 : 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: reached
                                ? rank.color.al(0.2)
                                : AppColors.fill,
                            border: Border.all(
                              color: reached
                                  ? rank.color
                                  : AppColors.cardBorder,
                              width: current ? 2 : 1,
                            ),
                          ),
                          child: reached
                              ? Text(
                                  rank.emoji,
                                  style: TextStyle(fontSize: current ? 20 : 15),
                                )
                              : Icon(
                                  Icons.lock_rounded,
                                  color: AppColors.textMuted,
                                  size: 14,
                                ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          rank.shortName,
                          style: TextStyle(
                            color: reached ? rank.color : AppColors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  );
                }(),
                if (i < RankConfig.ranks.length - 1)
                  Container(
                    width: 10,
                    height: 2,
                    color: i < r.rankIndex
                        ? RankConfig.ranks[i].color
                        : AppColors.cardBorder,
                  ),
              ],
            ],
          ),
        ),
        if (next != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.gold.al(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Text('🎁', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Hadiah di ${RankConfig.ranks[next.rankIndex].name}: ${next.title}',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Big rank card for the Rank (Progress) tab.
class LifeRankCard extends StatelessWidget {
  final UserStats? stats;
  const LifeRankCard({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final r = lifeRank(stats?.totalXp ?? 0);
    return AppCard(
      border: r.rank.color.al(0.5),
      child: Column(
        children: [
          Center(child: LifeRankEmblem(r, size: 110)),
          const SizedBox(height: 8),
          Text(
            r.label,
            style: TextStyle(
              color: r.rank.color,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            lifeTitle(stats),
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          AppProgressBar(progress: r.progress, height: 10, color: r.rank.color),
          const SizedBox(height: 6),
          Text(
            r.nextLabel == null
                ? 'Rank tertinggi!'
                : '${idrGroup(r.xpToNext)} XP lagi menuju ${r.nextLabel}',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            'Total ${idrGroup(r.totalXp)} XP · setiap kebiasaan finansial yang baik menaikkan rank-mu',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 14),
          Align(alignment: Alignment.centerLeft, child: _RankRoad(r)),
        ],
      ),
    );
  }
}

/// Avatar frame colour = current rank colour (a visible reward).
Color rankFrameColor() =>
    lifeRank(AuthStore.current.stats?.totalXp ?? 0).rank.color;

/// Celebrates every rank / division gained, once (remembers the last seen position per account).
class RankUpWatcher extends StatefulWidget {
  final Widget child;
  const RankUpWatcher({super.key, required this.child});
  @override
  State<RankUpWatcher> createState() => _RankUpWatcherState();
}

class _RankUpWatcherState extends State<RankUpWatcher> {
  @override
  void initState() {
    super.initState();
    AuthStore.instance.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    AuthStore.instance.removeListener(_check);
    super.dispose();
  }

  void _check() {
    final stats = AuthStore.current.stats;
    final uid = AccountScope.user;
    if (stats == null || uid == null) return;
    final r = lifeRank(stats.totalXp);
    final key = 'life_rank_seen_v1:$uid';
    final seen = Prefs.getInt(key);
    if (seen != null && r.ordinal > seen)
      Overlays.rankUp(r.label, r.rank.emoji, r.rank.color);
    if (seen == null || r.ordinal > seen) Prefs.setInt(key, r.ordinal);
    if (AuthStore.instance.pendingLoginWelcome) {
      AuthStore.instance.pendingLoginWelcome = false;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showWelcome(r, stats.totalXp),
      );
    }
  }

  void _showWelcome(LifeRank r, int xp) {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) return;
    final name = AuthStore.current.profile?.username;
    showDialog<void>(
      context: ctx,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          name == null || name.isEmpty
              ? 'Selamat datang kembali!'
              : 'Halo, $name!',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${r.rank.emoji} Progress rankmu: ${r.label}',
              style: TextStyle(
                color: r.rank.color,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$xp XP',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            AppProgressBar(
              progress: r.progress,
              height: 8,
              color: r.rank.color,
            ),
            const SizedBox(height: 8),
            Text(
              r.nextLabel == null
                  ? 'Kamu sudah di rank tertinggi 🎉'
                  : 'Tinggal ${r.xpToNext} XP lagi menuju ${r.nextLabel} (${(r.progress * 100).round()}% tercapai).',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(
              'Lanjut',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
