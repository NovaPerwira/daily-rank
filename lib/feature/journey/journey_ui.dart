import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/model/models.dart';
import '../../core/nav/nav.dart';
import '../../core/services/transaction_reminder_service.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/ui/components.dart';
import '../../core/ui/overlays.dart';
import '../../core/util/format.dart';
import '../../core/util/year_month.dart';
import '../auth/auth_store.dart';
import '../cashflow/cashflow_logic.dart';
import '../finance/personal_plan.dart';
import '../liferank/life_rank.dart';
import 'daily_loop.dart';
import 'insights.dart';
import 'journey.dart';
import 'journey_data.dart';
import 'journey_sync.dart';

String money(double d) => 'Rp${idrGroup(d)}';

typedef JourneyReload = Future<void> Function();

/// Loads the journey for the signed-in account (transactions + local store + pockets) and rebuilds when
/// any of them change. Equivalent of the old `rememberJourneyData`.
class JourneyBuilder extends StatefulWidget {
  final Object? refreshKey;
  final Widget Function(
    BuildContext context,
    JourneyData data,
    JourneyReload reload,
  )
  builder;
  const JourneyBuilder({super.key, this.refreshKey, required this.builder});

  @override
  State<JourneyBuilder> createState() => _JourneyBuilderState();
}

class _JourneyBuilderState extends State<JourneyBuilder> {
  List<TransactionModel> _txs = const [];
  bool _loading = true;

  /// A failed load keeps the last list; snapshots are only recorded from a complete history.
  bool _loadFailed = false;
  JourneyData? _data;
  String? _lastUser;
  int _lastHealth = -1;
  double? _lastNetWorth;
  int _lastAchievements = -1;
  Object? _lastRefreshKey;

  late final Listenable _listenable = Listenable.merge([
    AuthStore.instance,
    JourneyStore.instance,
    WalletStore.instance,
  ]);

  @override
  void initState() {
    super.initState();
    _lastRefreshKey = widget.refreshKey;
    _listenable.addListener(_onChange);
    _boot();
  }

  @override
  void didUpdateWidget(covariant JourneyBuilder old) {
    super.didUpdateWidget(old);
    if (widget.refreshKey != _lastRefreshKey) {
      _lastRefreshKey = widget.refreshKey;
      unawaited(_reload());
    }
  }

  @override
  void dispose() {
    _listenable.removeListener(_onChange);
    super.dispose();
  }

  Future<void> _boot() async {
    JourneyStore.ensureLoaded();
    final uid = AuthStore.current.userId;
    _lastUser = uid;
    if (uid != null) unawaited(JourneySync.syncOncePerSession());
    await _reload();
  }

  void _onChange() {
    final uid = AuthStore.current.userId;
    if (uid != _lastUser) {
      _lastUser = uid;
      JourneyStore.ensureLoaded();
      if (uid != null) unawaited(JourneySync.syncOncePerSession());
      unawaited(_reload());
    }
    if (mounted) setState(() => _data = null);
  }

  Future<void> _reload() async {
    final user = AuthStore.current.userId;
    if (user != null) {
      WalletStore.instance.load();
      try {
        if (await runRecurring(user) > 0)
          Snack.show('Transaksi berulang dicatat otomatis 🔁');
        final list = await UserStatsService.fetchTransactions(user);
        _txs = list;
        _loadFailed = false;
        CategoryLearner.learn(list);
        JourneyCache.txs = list;
      } catch (_) {
        _loadFailed = true;
      }
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _data = null;
    });
  }

  JourneyData _build() {
    final s = AuthStore.current.stats;
    return JourneyData(
      _txs,
      JourneyStore.current,
      s?.totalXp ?? 0,
      _loading,
      WalletStore.instance.state.pockets,
    );
  }

  void _sideEffects(JourneyData d) {
    if (_loading) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_loadFailed) {
        if (d.health.total != _lastHealth) {
          _lastHealth = d.health.total;
          JourneyStore.recordHealth(YearMonth.now().toString(), d.health);
        }
        if (d.netWorthValue.value != _lastNetWorth) {
          _lastNetWorth = d.netWorthValue.value;
          JourneyStore.recordNetWorth(
            YearMonth.now().toString(),
            d.netWorthValue,
          );
        }
        final count = d.achievementList.where((a) => a.unlocked).length;
        if (count != _lastAchievements) {
          _lastAchievements = count;
          unawaited(syncAchievements(d.achievementList));
        }
      }
      JourneyNotifications.save(d);
      unawaited(TransactionReminderService.instance.refreshContent());
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = _data ??= _build();
    _sideEffects(d);
    return widget.builder(context, d, _reload);
  }
}

// ── Small building blocks ──────────────────────────────────────────────────

class CardTitle extends StatelessWidget {
  final String title;
  final String? trailing;
  final Color? trailingColor;
  const CardTitle(this.title, {super.key, this.trailing, this.trailingColor});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      if (trailing != null)
        Text(
          trailing!,
          style: TextStyle(
            color: trailingColor ?? AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
    ],
  );
}

// ── Cards ──────────────────────────────────────────────────────────────────

class FreedomCard extends StatelessWidget {
  final JourneyData d;
  final VoidCallback? onTap;
  const FreedomCard(this.d, {super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final pct = d.plan.progress * 100;
    final pctText = (pct < 1 && pct > 0) ? '<1' : pct.toInt().toString();
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Financial Freedom',
            trailing: '$pctText%',
            trailingColor: AppColors.primary,
          ),
          const SizedBox(height: 8),
          if (!d.state.profile.setupDone) ...[
            Text(
              'Hitung angka financial freedom-mu',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Isi profil singkat (pemasukan, kebutuhan pokok, aset) untuk melihat target & estimasi waktunya.',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatIdrCompact(d.plan.current),
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '  /  ${formatIdrCompact(d.plan.target)}',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppProgressBar(progress: d.plan.progress, height: 10),
            const SizedBox(height: 8),
            Text(
              'Dengan pola saat ini: ${d.plan.yearsLabel}',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class LevelCard extends StatelessWidget {
  final JourneyData d;
  const LevelCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final l = d.level;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary.al(0.12),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.primary.al(0.4),
                    width: 1.2,
                  ),
                ),
                child: Text(
                  l.level.badge,
                  style: const TextStyle(fontSize: 20),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Level ${l.level.number}',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      l.level.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AppProgressBar(progress: l.progress, height: 7),
          const SizedBox(height: 6),
          Text(
            l.next != null
                ? '${idrGroup(l.xp)} / ${idrGroup(l.next!.minXp)} XP'
                : '${idrGroup(l.xp)} XP · level maksimal',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class ScoreRing extends StatelessWidget {
  final int score;
  final double size;
  final double stroke;
  const ScoreRing(this.score, {super.key, this.size = 72, this.stroke = 7});

  @override
  Widget build(BuildContext context) {
    final color = score >= 70
        ? AppColors.xpGreen
        : (score >= 45 ? AppColors.warning : AppColors.danger);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: score / 100),
      duration: const Duration(milliseconds: 800),
      builder: (context, v, _) => SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size.square(size),
              painter: _RingPainter(v, color, AppColors.fill, stroke),
            ),
            Text(
              '$score',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: size / 3.4,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final Color color;
  final Color track;
  final double stroke;
  _RingPainter(this.value, this.color, this.track, this.stroke);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    canvas.drawArc(
      rect,
      0,
      6.2831853,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    canvas.drawArc(
      rect,
      -1.5707963,
      6.2831853 * value,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

class HealthCard extends StatelessWidget {
  final JourneyData d;
  final bool detailed;
  const HealthCard(this.d, {super.key, this.detailed = false});

  @override
  Widget build(BuildContext context) {
    final delta = d.healthDelta;
    final String deltaText;
    if (delta == null) {
      deltaText = 'Dibandingkan dengan dirimu sendiri tiap bulan';
    } else if (delta > 0) {
      deltaText = 'Naik $delta poin dari bulan lalu';
    } else if (delta < 0) {
      deltaText = 'Turun ${-delta} poin dari bulan lalu';
    } else {
      deltaText = 'Sama dengan bulan lalu';
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Financial Health'),
          const SizedBox(height: 10),
          Row(
            children: [
              ScoreRing(d.health.total, size: detailed ? 84 : 60),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${d.health.total} / 100',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      deltaText,
                      style: TextStyle(
                        color: (delta ?? 0) < 0
                            ? AppColors.danger
                            : AppColors.textMuted,
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (detailed) ...[
            const SizedBox(height: 14),
            for (final p in d.health.parts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(
                        p.$1,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Expanded(
                      child: AppProgressBar(
                        progress: p.$2 / 100,
                        height: 6,
                        color: p.$2 >= 70
                            ? AppColors.xpGreen
                            : (p.$2 >= 45
                                  ? AppColors.warning
                                  : AppColors.danger),
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          '${p.$2}',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class MonthlyOverviewCard extends StatelessWidget {
  final JourneyData d;
  const MonthlyOverviewCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final m = d.month;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Ringkasan bulan ini'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Metric('Pemasukan', money(m.income), AppColors.xpGreen),
              ),
              Expanded(
                child: _Metric(
                  'Pengeluaran',
                  money(m.expense),
                  AppColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  'Tersisa',
                  money(m.saved),
                  AppColors.textPrimary,
                ),
              ),
              Expanded(
                child: _Metric(
                  'Saving rate',
                  m.savingRate == null
                      ? '–'
                      : '${m.savingRate!.toStringAsFixed(1)}%',
                  AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _Metric(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class StreakPill extends StatelessWidget {
  final JourneyData d;
  const StreakPill(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = d.streakInfo;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.gold.al(0.12),
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: AppColors.gold.al(0.4), width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🔥', style: TextStyle(fontSize: 14)),
          const SizedBox(width: 6),
          Text(
            '${s.days} hari',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (s.shieldAvailable) ...[
            const SizedBox(width: 6),
            const Text('🛡️', style: TextStyle(fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

/// Today's loop in one glance: done or not yet, and how far the streak is from its next milestone.
class DailyLoopCard extends StatelessWidget {
  final JourneyData d;
  const DailyLoopCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = d.streakInfo;
    final doneToday = !s.atRisk;
    final next = DailyLoop.nextMilestone(s.days);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'HARI INI',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            doneToday
                ? '✅ Hari ini sudah tercatat'
                : '⏳ Hari ini belum dicatat',
            style: TextStyle(
              color: doneToday ? AppColors.xpGreen : AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (next != null) ...[
            AppProgressBar(progress: s.days / next, height: 7),
            const SizedBox(height: 4),
            Text(
              '🔥 ${s.days} hari · ${next - s.days} hari lagi menuju milestone $next hari',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ] else
            Text(
              '🔥 ${s.days} hari. Semua milestone streak tercapai.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class SmallAction extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  const SmallAction(this.text, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.primary,
    borderRadius: BorderRadius.circular(40),
    child: InkWell(
      borderRadius: BorderRadius.circular(40),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          text,
          style: TextStyle(
            color: AppColors.onPrimary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

class QuestCard extends StatelessWidget {
  final JourneyData d;
  final bool showWeekly;

  /// Quests chosen from the quiz answers; self-checked, small XP, once a day each.
  final List<PersonalQuest> personal;
  const QuestCard(
    this.d, {
    super.key,
    this.showWeekly = true,
    this.personal = const [],
  });

  /// Closing a day has one way in: the Tutup Hari screen (it pays the same `daily:<date>:checkin` XP once).
  Future<void> _confirmToday(BuildContext context) async {
    AppNav.push(Routes.closeDay);
  }

  @override
  Widget build(BuildContext context) {
    final list = d.questList.where((q) => showWeekly || !q.weekly).toList();
    final today = Dates.iso(Dates.today());
    // "Catat transaksi hari ini" is already the check-in quest above.
    final mine = personal.where((q) => q.id != 'log').toList();
    final total = list.fold(0, (a, q) => a + q.xp) + mine.length * Xp.personal;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Misi aktif',
            trailing: '+$total XP',
            trailingColor: AppColors.gold,
          ),
          const SizedBox(height: 6),
          for (final q in list) _questRow(context, q),
          if (mine.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Dari kuis karaktermu',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final q in mine)
              Builder(
                builder: (context) {
                  final key = 'pq:$today:${q.id}';
                  final done = d.state.claimed.contains(key);
                  return InkWell(
                    onTap: done
                        ? null
                        : () => JourneyStore.claim(key, Xp.personal),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          Icon(
                            done
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: done
                                ? AppColors.xpGreen
                                : AppColors.textMuted,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${q.icon} ${q.title}',
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  q.detail,
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (done)
                            Text(
                              '✓ +${Xp.personal}',
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                              ),
                            )
                          else
                            SmallAction(
                              'Selesai',
                              onTap: () => JourneyStore.claim(key, Xp.personal),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _questRow(BuildContext context, Quest q) {
    final claimed = d.state.claimed.contains(q.key);
    final stat = statForReward(q.key);
    Widget? action;
    if (claimed) {
      action = Text(
        '✓ +${q.xp}',
        style: TextStyle(color: AppColors.textMuted, fontSize: 11),
      );
    } else if (q.key.endsWith(':checkin') && !q.done) {
      action = SmallAction('Konfirmasi', onTap: () => _confirmToday(context));
    } else if (q.key.endsWith(':complete7') && !q.done) {
      action = SmallAction(
        'Lengkapi',
        onTap: () => AppNav.push(Routes.catchUp),
      );
    } else if (q.key.endsWith(':summary') && !claimed) {
      action = SmallAction(
        'Tinjau',
        onTap: () => AppNav.push(Routes.weeklySummary),
      );
    } else if (q.done) {
      action = SmallAction(
        'Klaim +${q.xp}',
        onTap: () => JourneyStore.claim(q.key, q.xp),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(
            q.done
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            color: q.done ? AppColors.xpGreen : AppColors.textMuted,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  q.title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '${q.weekly ? 'Mingguan · ' : ''}${stat.emoji} +${q.xp} XP ${stat.label}',
                  style: TextStyle(
                    color: stat.color,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class RoadmapCard extends StatelessWidget {
  final JourneyData d;
  const RoadmapCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final unlockedPhases = d.phases.where((p) => p.unlocked).toList();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Roadmap Financial Freedom',
            trailing:
                'Fase ${unlockedPhases.isEmpty ? 1 : unlockedPhases.last.number}/6',
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < d.phases.length; i++)
            Builder(
              builder: (context) {
                final p = d.phases[i];
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: p.done
                                ? AppColors.primary
                                : (p.unlocked
                                      ? AppColors.primary.al(0.14)
                                      : AppColors.fill),
                            border: Border.all(
                              color: p.unlocked
                                  ? AppColors.primary
                                  : AppColors.cardBorder,
                              width: 1.2,
                            ),
                          ),
                          child: p.done
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.onPrimary,
                                  size: 16,
                                )
                              : (p.unlocked
                                    ? Text(
                                        '${p.number}',
                                        style: TextStyle(
                                          color: AppColors.primary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      )
                                    : Icon(
                                        Icons.lock_rounded,
                                        color: AppColors.textMuted,
                                        size: 13,
                                      )),
                        ),
                        if (i < d.phases.length - 1)
                          Container(
                            width: 2,
                            height: 22,
                            color: p.done
                                ? AppColors.primary
                                : AppColors.cardBorder,
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Fase ${p.number} · ${p.title}',
                              style: TextStyle(
                                color: p.unlocked
                                    ? AppColors.textPrimary
                                    : AppColors.textMuted,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              p.subtitle,
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class AchievementsCard extends StatelessWidget {
  final JourneyData d;
  const AchievementsCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final list = d.achievementList;
    final rows = <List<Achievement>>[
      for (var i = 0; i < list.length; i += 2)
        list.sublist(i, i + 2 > list.length ? list.length : i + 2),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Achievements',
            trailing: '${list.where((a) => a.unlocked).length}/${list.length}',
          ),
          if (list.any((a) => a.unlocked))
            Text(
              'Ketuk achievement yang terbuka untuk membagikannya ke teman',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          const SizedBox(height: 10),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  for (var i = 0; i < row.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _AchievementTile(row[i])),
                  ],
                  if (row.length == 1) const Expanded(child: SizedBox()),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _AchievementTile extends StatelessWidget {
  final Achievement a;
  const _AchievementTile(this.a);

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: a.unlocked
        ? () => shareAchievement(a.emoji, a.title, a.description)
        : null,
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: a.unlocked ? AppColors.primary.al(0.08) : AppColors.fill.al(0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: a.unlocked ? AppColors.primary.al(0.35) : AppColors.cardBorder,
        ),
      ),
      child: Row(
        children: [
          Text(
            a.unlocked ? a.emoji : '🔒',
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: a.unlocked
                        ? AppColors.textPrimary
                        : AppColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  a.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// "What if?" — compare the current path with adjusted income / expenses.
class WhatIfCard extends StatefulWidget {
  final JourneyData d;
  const WhatIfCard(this.d, {super.key});
  @override
  State<WhatIfCard> createState() => _WhatIfCardState();
}

class _WhatIfCardState extends State<WhatIfCard> {
  double _incomeScale = 1;
  double _expenseScale = 1;

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final p = d.state.profile;
    final baseIncome = d.month.income > 0 ? d.month.income : p.monthlyIncome;
    final baseExpense = d.month.expense > 0
        ? d.month.expense
        : p.essentialExpense;
    final base = d.plan;
    final scenario = freedomPlan(
      p,
      d.netWorthValue.value,
      baseIncome * _incomeScale,
      baseExpense * _expenseScale,
    );
    final baseRate = baseIncome > 0
        ? (baseIncome - baseExpense) / baseIncome * 100
        : 0.0;
    final newRate = baseIncome * _incomeScale > 0
        ? (baseIncome * _incomeScale - baseExpense * _expenseScale) /
              (baseIncome * _incomeScale) *
              100
        : 0.0;
    final months = [base.months, scenario.months].whereType<int>();
    final maxMonths = months.isEmpty
        ? 1
        : months.reduce((a, b) => a > b ? a : b).clamp(1, 1 << 30);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Simulasi "bagaimana jika"'),
          const SizedBox(height: 10),
          _ScenarioSlider(
            'Pemasukan',
            money(baseIncome * _incomeScale),
            _incomeScale,
            0.5,
            2,
            (v) => setState(() => _incomeScale = v),
          ),
          _ScenarioSlider(
            'Pengeluaran',
            money(baseExpense * _expenseScale),
            _expenseScale,
            0.5,
            1.5,
            (v) => setState(() => _expenseScale = v),
          ),
          const SizedBox(height: 6),
          Text(
            'Rasio menabung: ${baseRate.toStringAsFixed(0)}% → ${newRate.toStringAsFixed(0)}%',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 10),
          _CompareBar('Pola saat ini', base, maxMonths, AppColors.textMuted),
          const SizedBox(height: 8),
          _CompareBar('Skenario', scenario, maxMonths, AppColors.primary),
          const SizedBox(height: 8),
          Text(
            'Asumsi: return ${p.expectedReturn.toStringAsFixed(0)}%/th, inflasi ${p.inflation.toStringAsFixed(0)}%, withdrawal ${p.withdrawalRate.toStringAsFixed(0)}%. Estimasi edukatif, bukan saran investasi.',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScenarioSlider extends StatelessWidget {
  final String label;
  final String value;
  final double v;
  final double min;
  final double max;
  final ValueChanged<double> onChange;
  const _ScenarioSlider(
    this.label,
    this.value,
    this.v,
    this.min,
    this.max,
    this.onChange,
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ),
          Text(
            '$value  (${v >= 1 ? '+' : ''}${((v - 1) * 100).toInt()}%)',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor: AppColors.primary,
          inactiveTrackColor: AppColors.fill,
          thumbColor: AppColors.primary,
        ),
        child: Slider(value: v, min: min, max: max, onChanged: onChange),
      ),
    ],
  );
}

class _CompareBar extends StatelessWidget {
  final String label;
  final FreedomPlan plan;
  final int maxMonths;
  final Color color;
  const _CompareBar(this.label, this.plan, this.maxMonths, this.color);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
            ),
          ),
          Text(
            plan.yearsLabel,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      const SizedBox(height: 4),
      AppProgressBar(
        progress: ((plan.months ?? maxMonths) / maxMonths).clamp(0.03, 1.0),
        height: 8,
        color: color,
        durationMs: 0,
      ),
    ],
  );
}

/// Net worth = assets − liabilities, with the monthly history recorded on this device.
class NetWorthCard extends StatelessWidget {
  final JourneyData d;
  const NetWorthCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final nw = d.netWorthValue;
    final entries = d.state.netWorthHistory.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final history = entries.length > 6
        ? entries.sublist(entries.length - 6)
        : entries;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Kekayaan bersih'),
          const SizedBox(height: 4),
          Text(
            money(nw.value),
            style: TextStyle(
              color: nw.value >= 0 ? AppColors.textPrimary : AppColors.danger,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            'Aset ${formatIdrCompact(nw.assets)} − Liabilitas ${formatIdrCompact(nw.liabilities)}',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          for (final part in nw.parts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      part.$1,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Text(
                    '${part.$2 < 0 ? '−' : ''}${money(part.$2.abs())}',
                    style: TextStyle(
                      color: part.$2 < 0
                          ? AppColors.danger
                          : AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          if (history.length >= 2) ...[
            const SizedBox(height: 14),
            _bars(history),
            Builder(
              builder: (_) {
                final first = history.first.value;
                if (first == 0.0) return const SizedBox.shrink();
                final pct = (nw.value - first) / first.abs() * 100;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '${pct >= 0 ? '📈 Naik' : '📉 Turun'} ${pct.abs().toStringAsFixed(1)}% sejak ${history.first.key}',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                );
              },
            ),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              'Grafik riwayat muncul setelah 2 bulan pencatatan.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bars(List<MapEntry<String, double>> history) {
    final maxAbs = history
        .map((e) => e.value.abs())
        .fold(1.0, (a, b) => a > b ? a : b);
    return SizedBox(
      height: 84,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < history.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  left: i == 0 ? 0 : 4,
                  right: i == history.length - 1 ? 0 : 4,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      height: (60 * history[i].value.abs() / maxAbs).clamp(
                        3.0,
                        60.0,
                      ),
                      decoration: BoxDecoration(
                        color: history[i].value < 0
                            ? AppColors.danger.al(0.7)
                            : (i == history.length - 1
                                  ? AppColors.primary
                                  : AppColors.primary.al(0.35)),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      history[i].key.substring(history[i].key.length - 2),
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
