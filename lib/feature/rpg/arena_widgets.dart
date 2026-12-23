import 'package:flutter/material.dart';

import '../../core/model/models.dart';
import '../../core/ui/components.dart';
import '../../core/ui/overlays.dart';
import '../../core/util/format.dart';
import '../cashflow/boss_battle_store.dart';
import '../../core/nav/nav.dart';

List<BoxShadow> _glow(Color c, double blur) => [
  BoxShadow(color: c, blurRadius: blur),
];

// ── Financial HP bar ─────────────────────────────────────────────────────────

class FinancialHpBar extends StatefulWidget {
  final double hp;
  const FinancialHpBar(this.hp, {super.key});
  @override
  State<FinancialHpBar> createState() => _FinancialHpBarState();
}

class _FinancialHpBarState extends State<FinancialHpBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hp = widget.hp;
    final color = hp < 0.25
        ? AppColors.danger
        : (hp < 0.5 ? AppColors.orangeAccent : AppColors.xpGreen);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
        boxShadow: _glow(Colors.black.al(0.2), 10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'FINANCE: ',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
              Expanded(
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, __) => Text(
                    'MODE GAME',
                    style: TextStyle(
                      color: AppColors.xpGreen.al(0.6 + 0.4 * _c.value),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                      shadows: [
                        Shadow(color: AppColors.xpGreen.al(0.5), blurRadius: 8),
                      ],
                    ),
                  ),
                ),
              ),
              Icon(
                Icons.open_in_new_rounded,
                color: AppColors.textSecondary.al(0.5),
                size: 16,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'HP KESEHATAN KEUANGAN',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              Text(
                '${(hp * 100).toInt().clamp(0, 100)}%',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: AppColors.cardBorder, width: 1.2),
            ),
            child: AppProgressBar(
              progress: hp,
              track: AppColors.background,
              height: 14,
              gradient: [color.al(0.7), color],
              glowColor: color.al(0.6),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Safe zone (payday) ───────────────────────────────────────────────────────

class SafeZoneBanner extends StatelessWidget {
  final bool isPayday;
  const SafeZoneBanner(this.isPayday, {super.key});

  @override
  Widget build(BuildContext context) {
    if (!isPayday) return const SizedBox.shrink();
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Appear(
          slideY: -0.5,
          durationMs: 500,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E24),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppColors.amberAccent.al(0.5),
                width: 1.5,
              ),
              boxShadow: _glow(AppColors.amberAccent.al(0.2), 20),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.amberAccent.al(0.1),
                    shape: BoxShape.circle,
                    boxShadow: _glow(AppColors.amberAccent.al(0.5), 15),
                  ),
                  child: Icon(
                    Icons.security_rounded,
                    color: AppColors.amberAccent,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ZONA AMAN AKTIF',
                        style: TextStyle(
                          color: AppColors.amberAccent,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                          shadows: [
                            Shadow(color: AppColors.amberAccent, blurRadius: 8),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Hari gajian: HP-mu kebal sampai bulan depan. Selamat gajian!',
                        style: TextStyle(
                          color: Colors.white.al(0.8),
                          fontSize: 11,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        IgnorePointer(
          child: SizedBox(
            height: 200,
            width: double.infinity,
            child: ConfettiBurst(
              trigger: 1,
              playOnStart: true,
              durationMs: 3000,
              particles: 20,
              gravity: 0.2,
              colors: [
                const Color(0xFFFFC107),
                AppColors.amberAccent,
                const Color(0xFFFFEB3B),
                Colors.white,
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Zombie mode ──────────────────────────────────────────────────────────────

/// Greyscale + red tint with a vignette when the financial position is ≤ 0.
class ZombieModeWrapper extends StatelessWidget {
  final bool isZombie;
  final Widget child;
  const ZombieModeWrapper({
    super.key,
    required this.isZombie,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!isZombie) return child;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.red.al(0.3), width: 4),
        gradient: RadialGradient(
          radius: 0.9,
          colors: [Colors.transparent, Colors.black.al(0.5)],
        ),
      ),
      child: ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.33, 0.59, 0.11, 0, 40, //
          0.33, 0.59, 0.11, 0, 0,
          0.33, 0.59, 0.11, 0, 0,
          0, 0, 0, 1, 0,
        ]),
        child: child,
      ),
    );
  }
}

// ── Boss battle card ─────────────────────────────────────────────────────────

class BossBattleCard extends StatefulWidget {
  final FixedBill boss;
  const BossBattleCard(this.boss, {super.key});
  @override
  State<BossBattleCard> createState() => _BossBattleCardState();
}

class _BossBattleCardState extends State<BossBattleCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final boss = widget.boss;
    final overdue = boss.status == 'overdue';
    final defeated = boss.status == 'defeated';
    final days = boss.dueDate.difference(DateTime.now()).inDays;
    final timer = defeated
        ? 'KALAH'
        : (overdue
              ? 'ATTACKING YOU!'
              : (days == 0 ? 'HARI INI' : '$days HARI LAGI'));
    final main = defeated
        ? AppColors.textMuted
        : (overdue ? AppColors.danger : AppColors.orangeAccent);
    final strike = defeated ? TextDecoration.lineThrough : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: overdue ? main.al(0.5) : AppColors.cardBorder,
          width: overdue ? 2 : 1,
        ),
        boxShadow: _glow(
          overdue ? main.al(0.3) : Colors.black.al(0.2),
          overdue ? 12 : 8,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                defeated
                    ? Icons.check_circle_outline_rounded
                    : (overdue
                          ? Icons.warning_amber_rounded
                          : Icons.calendar_today_rounded),
                color: main,
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'BOSS BATTLE',
                  style: TextStyle(
                    color: main,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
              Text(
                timer,
                style: TextStyle(
                  color: main,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: main.al(0.3)),
                ),
                child: Text(
                  defeated ? '💀' : (boss.bossIcon ?? (overdue ? '👹' : '👾')),
                  style: const TextStyle(fontSize: 24),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      boss.bossName ?? boss.name,
                      style: TextStyle(
                        color: defeated
                            ? AppColors.textMuted
                            : AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        decoration: strike,
                      ),
                    ),
                    if (boss.bossName != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          boss.name,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            decoration: strike,
                          ),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      'HP: Rp ${idrGroup(boss.amount)}',
                      style: TextStyle(
                        color: defeated
                            ? AppColors.textMuted
                            : AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (!defeated && boss.bossTaunt != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: AnimatedBuilder(
                          animation: _c,
                          builder: (_, child) => Transform.translate(
                            offset: Offset(
                              overdue ? (_c.value * 2 - 1) * 3 : 0,
                              0,
                            ),
                            child: child,
                          ),
                          child: Text(
                            '"${boss.bossTaunt}"',
                            style: TextStyle(
                              color: overdue
                                  ? AppColors.danger
                                  : AppColors.textSecondary,
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (!defeated)
                GestureDetector(
                  onTap: () {
                    BossBattleStore.instance.defeatBoss(boss);
                    Snack.show('Boss kalah! +50 XP 🔥');
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [main.al(0.8), main]),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: _glow(main.al(0.4), 8),
                    ),
                    child: const Text(
                      'SERANG',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Daily financial missions ─────────────────────────────────────────────────

const _quotes = [
  'Kekayaan bukan tentang seberapa banyak yang kamu punya, tapi seberapa sedikit yang kamu butuhkan. 🌿',
  '"Do not save what is left after spending, spend what is left after saving." — Warren Buffett 💡',
  'Setiap Rp 1.000 yang kamu tabung hari ini adalah kebebasan masa depan. 🚀',
  'Investor terbaik adalah yang bisa tidur nyenyak meski pasar turun. 😴',
  'Kemewahan sejati adalah tidak perlu melihat harga sebelum membeli sesuatu yang kamu butuhkan. 👑',
];

class DailyFinancialTodos extends StatefulWidget {
  final List<FinancialTodo> todos;
  final Set<String> highlightedIds;
  final void Function(FinancialTodo) onComplete;
  final void Function(FinancialTodo) onDelete;
  final void Function(String) onAddCustom;
  const DailyFinancialTodos({
    super.key,
    required this.todos,
    required this.highlightedIds,
    required this.onComplete,
    required this.onDelete,
    required this.onAddCustom,
  });
  @override
  State<DailyFinancialTodos> createState() => _DailyFinancialTodosState();
}

class _DailyFinancialTodosState extends State<DailyFinancialTodos> {
  bool _showAdd = false;
  final _text = TextEditingController();
  int _confetti = 0;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final todos = widget.todos;
    final completed = todos.where((t) => t.completed).length;
    final total = todos.length;
    // Matches the reward rule: 10 XP per to-do, three a day.
    final points = completed.clamp(0, 3) * 10;
    final allDone = completed == total && total > 0;
    final color = allDone ? AppColors.gold : AppColors.financial;
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Appear(
              slideY: -0.1,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color.al(0.12), color.al(0.04)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.al(allDone ? 0.5 : 0.25)),
                  boxShadow: allDone ? _glow(color.al(0.2), 12) : null,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text(
                          allDone ? '🏆' : '⚔️',
                          style: const TextStyle(fontSize: 14),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            allDone
                                ? 'SEMUA MISI SELESAI!'
                                : 'PROGRESS MISI HARI INI',
                            style: TextStyle(
                              color: color,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ),
                        Text(
                          '$completed/$total',
                          style: TextStyle(
                            color: color,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    AppProgressBar(
                      progress: total == 0 ? 0 : completed / total,
                      height: 8,
                      track: AppColors.cardBorder,
                      gradient: allDone
                          ? [AppColors.gold, AppColors.orange]
                          : [AppColors.financial, AppColors.xpGreen],
                      glowColor: color.al(0.5),
                      durationMs: 600,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Appear(
              slideX: -0.05,
              durationMs: 500,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.wealthMaster.al(0.1),
                      AppColors.wealthElite.al(0.05),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.wealthMaster.al(0.25)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('💡', style: TextStyle(fontSize: 22)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MOTIVASI HARI INI',
                            style: TextStyle(
                              color: AppColors.wealthMaster.al(0.7),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _quotes[DateTime.now().day % _quotes.length],
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                              height: 1.5,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  width: 3,
                  height: 14,
                  decoration: BoxDecoration(
                    color: AppColors.financial,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'MISI HARIAN',
                    style: TextStyle(
                      color: AppColors.financial,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2.5,
                    ),
                  ),
                ),
                if (points > 0)
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.xpGreen.al(0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.xpGreen.al(0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          color: AppColors.xpGreen,
                          size: 12,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '+$points XP',
                          style: TextStyle(
                            color: AppColors.xpGreen,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.financial.al(0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.financial.al(0.3)),
                  ),
                  child: Text(
                    '$completed/$total',
                    style: TextStyle(
                      color: AppColors.financial,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < todos.length; i++)
              Appear(
                key: ValueKey(todos[i].id),
                delayMs: 60 * i,
                slideX: 0.1,
                child: _TodoTile(
                  todos[i],
                  widget.highlightedIds.contains(todos[i].id),
                  onComplete: () {
                    setState(() => _confetti++);
                    widget.onComplete(todos[i]);
                  },
                  onDelete: todos[i].isCustom
                      ? () => widget.onDelete(todos[i])
                      : null,
                ),
              ),
            const SizedBox(height: 10),
            if (_showAdd)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.financial.al(0.4)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: AppColors.financial.al(0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.flag_outlined,
                        color: AppColors.financial,
                        size: 14,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        autofocus: true,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Tulis misi kustom...',
                          hintStyle: TextStyle(color: AppColors.textMuted),
                          border: InputBorder.none,
                          filled: false,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() {
                        _text.clear();
                        _showAdd = false;
                      }),
                      child: Icon(
                        Icons.close_rounded,
                        color: AppColors.textMuted,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        final title = _text.text.trim();
                        if (title.isEmpty) return;
                        widget.onAddCustom(title);
                        setState(() {
                          _text.clear();
                          _showAdd = false;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.financial,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Add',
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() => _showAdd = true),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.financial.al(0.3)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: AppColors.financial.al(0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          color: AppColors.financial,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Tambah misi kustom...',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        IgnorePointer(
          child: Padding(
            padding: const EdgeInsets.only(top: 60),
            child: SizedBox(
              height: 260,
              width: double.infinity,
              child: ConfettiBurst(
                trigger: _confetti,
                particles: 24,
                gravity: 0.3,
                colors: [
                  AppColors.xpGreen,
                  AppColors.gold,
                  AppColors.financial,
                  AppColors.primary,
                  AppColors.orangeAccent,
                  AppColors.cyanAccent,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TodoTile extends StatelessWidget {
  final FinancialTodo todo;
  final bool highlighted;
  final VoidCallback onComplete;
  final VoidCallback? onDelete;
  const _TodoTile(
    this.todo,
    this.highlighted, {
    required this.onComplete,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final color = todo.completed
        ? AppColors.xpGreen
        : (highlighted ? AppColors.gold : AppColors.financial);
    final shape = BorderRadius.circular(20);
    final tile = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: todo.completed
            ? AppColors.xpGreen.al(0.05)
            : (highlighted ? AppColors.gold.al(0.03) : AppColors.card),
        borderRadius: shape,
        border: Border.all(
          width: highlighted && !todo.completed ? 1.5 : 1,
          color: todo.completed
              ? AppColors.xpGreen.al(0.3)
              : (highlighted ? AppColors.gold.al(0.4) : AppColors.cardBorder),
        ),
      ),
      child: Row(
        children: [
          CircleCheck(
            checked: todo.completed,
            idleBorder: highlighted
                ? AppColors.gold.al(0.7)
                : AppColors.textMuted,
            onTap: todo.completed ? null : onComplete,
          ),
          const SizedBox(width: 12),
          Text(todo.icon, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (highlighted && !todo.completed)
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold.al(0.12),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.gold.al(0.35)),
                        ),
                        child: Text(
                          'UTAMA',
                          style: TextStyle(
                            color: AppColors.gold,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    Flexible(
                      child: Text(
                        todo.title,
                        style: TextStyle(
                          color: todo.completed
                              ? AppColors.textMuted
                              : AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          decoration: todo.completed
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
                if (!todo.isCustom && !todo.completed)
                  Text(
                    todo.desc,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      height: 1.25,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: color.al(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color.al(0.25)),
            ),
            child: Text(
              highlighted ? '+20' : '+10',
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: onDelete == null
          ? tile
          : Dismissible(
              key: ValueKey('todo-${todo.id}'),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => onDelete!(),
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                decoration: BoxDecoration(
                  color: AppColors.danger.al(0.15),
                  borderRadius: shape,
                ),
                child: Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.danger,
                  size: 22,
                ),
              ),
              child: tile,
            ),
    );
  }
}
