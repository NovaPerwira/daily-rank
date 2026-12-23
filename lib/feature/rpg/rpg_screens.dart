import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/wealth_config.dart';
import '../../core/model/models.dart';
import '../../core/model/pocket_category.dart';
import '../../core/nav/nav.dart';
import '../../core/services/ai_services.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/ui/components.dart';
import '../../core/ui/image_pick.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../cashflow/boss_battle_store.dart';
import '../cashflow/cashflow_logic.dart';
import '../cashflow/ui/cashflow_screen.dart' show isAssetCategory;
import '../cashflow/ui/manage_sheets.dart';
import '../journey/journey.dart';
import '../journey/journey_ui.dart';
import '../liferank/life_rank.dart';
import '../liferank/life_rank_ui.dart';
import 'arena_widgets.dart';

/// HP = (income − pure expense) / income for the current month.
double financialHp(List<TransactionModel> transactions) {
  final now = Dates.today();
  var income = 0.0, pure = 0.0;
  for (final t in transactions) {
    if (t.date.year != now.year || t.date.month != now.month) continue;
    if (t.type == 'income') {
      income += t.amount;
    } else if (t.type == 'expense' && !isAssetCategory(t.category)) {
      pure += t.amount;
    }
  }
  if (income == 0.0) return pure > 0 ? 0.0 : 1.0;
  return ((income - pure) / income).clamp(0.0, 1.0);
}

typedef _UserTitle = (String emoji, String title, Color color);

_UserTitle _userTitle(List<TransactionModel> transactions, double hp) {
  if (hp <= 0) return ('🧟', 'Zombie Kere-aktif', AppColors.grey);
  var totalExpense = 0.0, food = 0.0, debt = 0.0, income = 0.0;
  for (final tx in transactions) {
    if (tx.type == 'income') {
      income += tx.amount;
    } else if (tx.type == 'expense') {
      totalExpense += tx.amount;
      final c = (tx.category ?? '').toLowerCase();
      if (c.contains('makan') || c.contains('food')) food += tx.amount;
      if (c.contains('cicilan') ||
          c.contains('paylater') ||
          c.contains('kredit') ||
          c.contains('tagihan'))
        debt += tx.amount;
    }
  }
  if (totalExpense > 0) {
    if (food / totalExpense > 0.4)
      return ('🍔', 'Lambung Sultan', AppColors.orange);
    if (debt / totalExpense > 0.3)
      return ('💳', 'Si Paling Paylater', AppColors.redAccent);
  }
  if (income > 0 && totalExpense < income * 0.5)
    return ('🧘', 'Suhu Frugal', AppColors.teal);
  return ('🧑‍💼', 'Warga Biasa', AppColors.textSecondary);
}

/// Compact header: animated avatar ring, dynamic title, rank chip, streak and USD/IDR toggle.
class UserProfileHeader extends StatefulWidget {
  final String username;
  final String? avatarUrl;
  final CurrencyMode currencyMode;
  final VoidCallback onCurrencyToggle;
  final int streakCount;
  final List<TransactionModel> transactions;
  final double hp;
  final bool uploading;
  final VoidCallback onAvatarTap;
  const UserProfileHeader({
    super.key,
    required this.username,
    required this.avatarUrl,
    required this.currencyMode,
    required this.onCurrencyToggle,
    required this.streakCount,
    required this.transactions,
    required this.hp,
    required this.uploading,
    required this.onAvatarTap,
  });
  @override
  State<UserProfileHeader> createState() => _UserProfileHeaderState();
}

class _UserProfileHeaderState extends State<UserProfileHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The header shows the app's one rank ladder, not a separate net-worth ladder.
    final life = lifeRank(AuthStore.current.stats?.totalXp ?? 0);
    final rankColor = life.rank.color;
    final username = widget.username;
    final initials = username.length >= 2
        ? username.substring(0, 2).toUpperCase()
        : username.toUpperCase();
    final title = _userTitle(widget.transactions, widget.hp);
    final shape = BorderRadius.circular(20);
    return Appear(
      slideY: -0.1,
      durationMs: 600,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [rankColor.al(0.12), AppColors.card],
          ),
          borderRadius: shape,
          border: Border.all(color: rankColor.al(0.35)),
          boxShadow: [BoxShadow(color: life.rank.glowColor, blurRadius: 20)],
        ),
        child: Row(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: widget.onAvatarTap,
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedBuilder(
                          animation: _c,
                          builder: (_, __) => CustomPaint(
                            size: const Size(64, 64),
                            painter: _RingPainter(
                              _c.value,
                              rankColor,
                              life.rank.glowColor,
                            ),
                          ),
                        ),
                        Container(
                          width: 50,
                          height: 50,
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [rankColor.al(0.85), rankColor.al(0.35)],
                            ),
                            border: Border.all(
                              color: rankColor.al(0.7),
                              width: 2.5,
                            ),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            alignment: Alignment.center,
                            children: [
                              if (widget.avatarUrl != null &&
                                  widget.avatarUrl!.isNotEmpty)
                                Image.network(
                                  widget.avatarUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const SizedBox.shrink(),
                                )
                              else
                                Center(
                                  child: Text(
                                    initials,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                ),
                              if (widget.uploading)
                                Container(
                                  color: Colors.black.al(0.6),
                                  alignment: Alignment.center,
                                  child: const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (!widget.uploading)
                          Positioned(
                            right: 2,
                            bottom: 2,
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: rankColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.background,
                                  width: 1.5,
                                ),
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                color: Colors.white,
                                size: 10,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: title.$3.al(0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: title.$3.al(0.5)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title.$1, style: const TextStyle(fontSize: 11)),
                      const SizedBox(width: 4),
                      Text(
                        title.$2,
                        style: TextStyle(
                          color: title.$3,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (widget.streakCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.deepOrange.al(0.25),
                                AppColors.orange.al(0.15),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.orange.al(0.5)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('🔥', style: TextStyle(fontSize: 11)),
                              const SizedBox(width: 3),
                              Text(
                                'x${widget.streakCount}',
                                style: TextStyle(
                                  color: AppColors.orangeAccent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [rankColor.al(0.25), rankColor.al(0.10)],
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: rankColor.al(0.5)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          life.rank.emoji,
                          style: const TextStyle(fontSize: 11),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          life.label,
                          style: TextStyle(
                            color: rankColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(width: 4),
                        for (var i = 0; i < life.stars; i++)
                          Text(
                            '★',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: widget.onCurrencyToggle,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.cardBorder, width: 1.2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _CurrencyPill(
                      'USD',
                      widget.currencyMode == CurrencyMode.usd,
                      rankColor,
                    ),
                    const SizedBox(width: 2),
                    _CurrencyPill(
                      'IDR',
                      widget.currencyMode == CurrencyMode.idr,
                      rankColor,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double t;
  final Color color;
  final Color glow;
  _RingPainter(this.t, this.color, this.glow);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 2;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = glow.al(0.4),
    );
    const segments = 8;
    const gap = 0.08;
    final segLen = (2 * math.pi - segments * gap) / segments;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < segments; i++) {
      final start = t * 2 * math.pi + i * (segLen + gap);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        start,
        segLen,
        false,
        p..color = color.al(i.isEven ? 0.9 : 0.4),
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.t != t || old.color != color;
}

class _CurrencyPill extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  const _CurrencyPill(this.label, this.active, this.color);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: active ? color.al(0.2) : Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: active ? color.al(0.6) : Colors.transparent),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: active ? color : AppColors.textMuted,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    ),
  );
}

/// "Arena" — the game view of the same numbers: rank, HP, safe zone and pockets.
class ArenaScreen extends StatefulWidget {
  const ArenaScreen({super.key});
  @override
  State<ArenaScreen> createState() => _ArenaScreenState();
}

class _ArenaScreenState extends State<ArenaScreen> {
  List<TransactionModel> _transactions = const [];
  Set<int> _activeDays = const {};
  CurrencyMode _currency = CurrencyMode.idr;
  bool _payday = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    WalletStore.instance.load();
    _load();
  }

  Future<void> _load() async {
    final user = AuthStore.current.userId;
    if (user == null) return;
    final txs = await UserStatsService.getTransactions(user);
    if (!mounted) return;
    setState(() {
      _transactions = txs;
      _activeDays = UserStatsService.getMonthlyActiveDays(txs);
    });
  }

  Future<void> _refresh() async {
    await AuthStore.instance.refreshStats();
    await _load();
  }

  Future<void> _pickAvatar() async {
    final bytes = await AppImagePicker.gallery(maxWidth: 1024, quality: 80);
    final user = AuthStore.current.userId;
    if (bytes == null || user == null) return;
    setState(() => _uploading = true);
    if (await UserStatsService.uploadAvatar(user, bytes) != null)
      await AuthStore.instance.refreshProfile();
    if (mounted) setState(() => _uploading = false);
  }

  static String _short(double v) {
    if (v >= 1e9) return '${(v / 1e9).fixed(1)}M';
    if (v >= 1e6) return '${(v / 1e6).fixed(1)}jt';
    if (v >= 1e3) return '${(v / 1e3).fixed(0)}rb';
    return idrGroup(v);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([AuthStore.instance, WalletStore.instance]),
    builder: (context, _) {
      final auth = AuthStore.current;
      final profile = auth.profile;
      final hp = financialHp(_transactions);
      return JourneyBuilder(
        refreshKey: _transactions.length,
        builder: (context, journey, _) {
          // Same net worth as Tujuan › Freedom (opening balances, goals, debts and holdings included).
          final netWorth = journey.netWorthValue.value;
          final pockets = WalletStore.instance.state.pockets;
          return Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppTopBar(
              'Arena',
              onBack: () => AppNav.popOr(Routes.profile),
              containerColor: AppColors.background.al(0.9),
              actions: [
                IconButton(
                  tooltip: 'Simulasi hari gajian (zona aman)',
                  icon: Icon(
                    _payday ? Icons.shield_rounded : Icons.shield_outlined,
                    color: _payday
                        ? AppColors.amberAccent
                        : AppColors.textSecondary,
                    size: 22,
                  ),
                  onPressed: () {
                    setState(() => _payday = !_payday);
                    if (_payday)
                      Snack.show(
                        'Zona aman aktif: hari gajian, pengeluaran besar tidak menurunkan HP.',
                      );
                  },
                ),
                IconButton(
                  tooltip: 'Transaksi',
                  icon: Icon(
                    Icons.receipt_long_rounded,
                    color: AppColors.financial,
                    size: 22,
                  ),
                  onPressed: () => AppNav.open(Routes.cashflow),
                ),
                IconButton(
                  tooltip: 'Muat ulang',
                  icon: Icon(
                    Icons.refresh_rounded,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                  onPressed: _refresh,
                ),
              ],
            ),
            body: RefreshIndicator(
              onRefresh: _refresh,
              child: ZombieModeWrapper(
                isZombie: netWorth <= 0,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SafeZoneBanner(_payday),
                    if (auth.stats == null || profile == null)
                      Padding(
                        padding: const EdgeInsets.all(40),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.financial,
                          ),
                        ),
                      )
                    else ...[
                      UserProfileHeader(
                        username: profile.username,
                        avatarUrl: profile.avatarUrl,
                        currencyMode: _currency,
                        onCurrencyToggle: () => setState(
                          () => _currency = _currency == CurrencyMode.idr
                              ? CurrencyMode.usd
                              : CurrencyMode.idr,
                        ),
                        streakCount: _activeDays.length,
                        transactions: _transactions,
                        hp: hp,
                        uploading: _uploading,
                        onAvatarTap: _pickAvatar,
                      ),
                      const SizedBox(height: 20),
                      // The one rank ladder (same as Markas and Progres), not a separate net-worth ladder.
                      LifeRankCard(stats: auth.stats),
                      const SizedBox(height: 20),
                      FinancialHpBar(hp),
                      const SizedBox(height: 20),
                      _PocketStrip(
                        [
                          for (final p in pockets)
                            (
                              p,
                              WalletStore.instance.getPocketBalance(
                                p.id,
                                _transactions,
                              ),
                            ),
                        ],
                        () => showManageWalletsSheet(context),
                        _short,
                      ),
                    ],
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

class _PocketStrip extends StatelessWidget {
  final List<(WalletPocket, double)> pockets;
  final VoidCallback onManage;
  final String Function(double) short;
  const _PocketStrip(this.pockets, this.onManage, this.short);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'KANTONG UANG',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onManage,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primary.al(0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Kelola',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 90,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final (pocket, balance) in pockets)
              Container(
                width: 110,
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [pocket.color.al(0.18), pocket.color.al(0.06)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: pocket.color.al(0.35)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          pocket.emoji,
                          style: const TextStyle(fontSize: 16),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            pocket.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${balance >= 0 ? 'Rp ' : '-Rp '}${short(balance.abs())}',
                          maxLines: 1,
                          style: TextStyle(
                            color: balance >= 0
                                ? pocket.color
                                : AppColors.danger,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'saldo',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onManage,
              child: Container(
                width: 70,
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.primary.al(0.3)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '+',
                      style: TextStyle(color: AppColors.primary, fontSize: 22),
                    ),
                    Text(
                      'Tambah',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// "Tugas & Game" — bill boss battles plus daily financial missions with AI quests.
class TasksGameScreen extends StatefulWidget {
  const TasksGameScreen({super.key});
  @override
  State<TasksGameScreen> createState() => _TasksGameScreenState();
}

class _TasksGameScreenState extends State<TasksGameScreen> {
  List<FinancialTodo> _todos = const [];
  bool _loading = true;
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    BossBattleStore.instance.ensureStarted();
    _load();
  }

  Future<void> _load() async {
    final user = AuthStore.current.userId;
    if (user == null) return;
    final todos = await UserStatsService.getTodayFinancialTodos(user);
    if (mounted) {
      setState(() {
        _todos = todos;
        _loading = false;
      });
    }
  }

  FinancialTodo _done(FinancialTodo t) => FinancialTodo(
    id: t.id,
    userId: t.userId,
    title: t.title,
    desc: t.desc,
    icon: t.icon,
    points: t.points,
    completed: true,
    isCustom: t.isCustom,
    presetId: t.presetId,
    todoDate: t.todoDate,
  );

  Future<void> _complete(FinancialTodo todo, Set<String> highlighted) async {
    // Self-checked to-dos: small XP, at most three a day (main missions count double).
    final main = highlighted.contains(todo.id);
    final points = main ? 20 : 10;
    try {
      await UserStatsService.completeFinancialTodo(todo.id);
      final paid = await JourneyStore.claimDaily('todo', points, 3);
      if (!mounted) return;
      setState(
        () => _todos = [
          for (final t in _todos)
            if (t.id == todo.id) _done(t) else t,
        ],
      );
      Snack.show(
        paid > 0
            ? '${todo.icon} +$paid XP — Kerja bagus! 🔥${main ? ' (Misi utama 2x XP)' : ''}'
            : '${todo.icon} Selesai! Batas XP to-do hari ini sudah tercapai.',
      );
    } catch (e) {
      Snack.show('Gagal. ${friendlyError(e)}.', isError: true);
    }
  }

  Future<void> _aiDialog() async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(
          '✨ Buat Quest dengan AI',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Fokus misi finansial hari ini?',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: c,
              hint: 'Cth: Hemat, Investasi, Tambah income',
              singleLine: false,
              maxLines: 2,
              containerColor: AppColors.background,
              radius: 8,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Batal', style: TextStyle(color: AppColors.textMuted)),
          ),
          PrimaryButton(
            'Generate',
            height: 40,
            radius: 10,
            fontSize: 15,
            expand: false,
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
          ),
        ],
      ),
    );
    c.dispose();
    final user = AuthStore.current.userId;
    if (text == null || text.isEmpty || user == null) return;
    setState(() => _generating = true);
    try {
      await UserStatsService.addCustomFinancialTodos(
        await AiQuestService.generateFinancialTodos(user, text),
      );
      await _load();
    } catch (e) {
      Snack.show('Gagal generate. ${friendlyError(e)}.');
    }
    if (mounted) setState(() => _generating = false);
  }

  @override
  Widget build(BuildContext context) {
    // Two random presets per day are "main" missions worth double points.
    final today = Dates.today();
    final seed = today.year * 10000 + today.month * 100 + today.day;
    final presets = _todos.where((t) => !t.isCustom).toList()
      ..shuffle(math.Random(seed));
    final highlighted = presets.take(2).map((t) => t.id).toSet();
    final displayed = [...presets, ..._todos.where((t) => t.isCustom)];
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppTopBar(
        '',
        onBack: () => AppNav.popOr(Routes.profile),
        titleContent: Text(
          'TUGAS & GAME',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 16,
            letterSpacing: 2,
          ),
        ),
      ),
      floatingActionButton: GestureDetector(
        onTap: _generating ? null : _aiDialog,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_generating)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              else
                const Icon(Icons.auto_awesome_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                _generating ? 'Membuat…' : 'Quest AI',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppColors.primary))
          : ListenableBuilder(
              listenable: BossBattleStore.instance,
              builder: (context, _) {
                final bosses = BossBattleStore.instance.bosses;
                return RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (bosses.isNotEmpty) ...[
                        Appear(
                          delayMs: 100,
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: AppColors.danger,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.danger.al(0.4),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'BOSS BATTLES (TAGIHAN)',
                                style: TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (final b in bosses) BossBattleCard(b),
                        const SizedBox(height: 24),
                      ],
                      DailyFinancialTodos(
                        todos: displayed,
                        highlightedIds: highlighted,
                        onComplete: (t) => _complete(t, highlighted),
                        onDelete: (t) async {
                          setState(
                            () => _todos = _todos
                                .where((e) => e.id != t.id)
                                .toList(),
                          );
                          await UserStatsService.deleteFinancialTodo(t.id);
                        },
                        onAddCustom: (title) async {
                          final user = AuthStore.current.userId;
                          if (user == null) return;
                          await UserStatsService.addCustomFinancialTodo(
                            FinancialTodo(
                              id: '',
                              userId: user,
                              title: title,
                              desc: '',
                              icon: '🎯',
                              points: 50,
                              isCustom: true,
                            ),
                          );
                          await _load();
                        },
                      ),
                      const SizedBox(height: 100),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
