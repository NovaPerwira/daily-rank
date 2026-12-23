import '../autocapture/capture_ingest.dart';
import '../onboarding/reason_plan.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/demo/demo.dart';
import '../../core/model/models.dart';
import '../../core/nav/nav.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/ui/components.dart';
import '../../core/ui/fintech.dart';
import '../../core/ui/tutorial.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../cashflow/cashflow_logic.dart';
import '../character/character.dart';
import '../character/character_avatar.dart';
import '../closeday/close_day_card.dart';
import 'home_header.dart';
import 'home_sections.dart';
import '../closeday/calm_mode.dart';
import '../liferank/life_rank.dart';
import '../finance/finance_repository.dart';
import '../finance/personal_plan.dart';
import '../journey/journey.dart';
import '../journey/journey_screens.dart';
import '../journey/journey_ui.dart';
import '../journey/insights.dart';
import '../onboarding/draft_store.dart';
import '../web3/web3_tracking.dart';
import 'finology_cards.dart';
import 'month_summary.dart';
import 'next_step.dart';

/// Home tab: balance card, quick actions, today's loop and the latest records.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<TransactionModel> _transactions = const [];
  bool _loading = true;
  bool _loadError = false;
  Map<String, String> _answers = const {};
  bool _hidden = false;
  int _web3Revision = 0;
  String? _lastRiskKey;

  @override
  void initState() {
    super.initState();
    WalletStore.instance.load();
    CaptureIngest.instance.addListener(_onCaptured);
    CharacterStore.instance.ensureLoaded();
    Web3TrackingController.instance.addListener(_onWeb3);
    _web3Revision = Web3TrackingController.instance.state.revision;
    _load();
    _bootstrap();
  }

  /// A payment was recorded from a notification: reload so Saldo and the summary show it.
  void _onCaptured() => _load();

  @override
  void dispose() {
    CaptureIngest.instance.removeListener(_onCaptured);
    Web3TrackingController.instance.removeListener(_onWeb3);
    super.dispose();
  }

  void _onWeb3() {
    final r = Web3TrackingController.instance.state.revision;
    if (r != _web3Revision) {
      _web3Revision = r;
      if (r > 0) _load();
    }
  }

  /// Onboarding first: the journey setup comes before the dashboard until done or skipped.
  Future<void> _bootstrap() async {
    JourneyStore.ensureLoaded();
    final uid = AuthStore.current.userId;
    final j = JourneyStore.current;
    if (uid != null && !j.profile.setupDone && !j.setupSkipped) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => AppNav.go(Routes.journeySetup),
      );
    } else if (uid != null && !kDemo) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => Tutorial.instance.startIfFirstTime(),
      );
    }
    if (uid != null) {
      // Choices from the onboarding reasons flow: calm mode, and the importer when a month of history was asked for.
      try {
        if (await applyReasonPlanAfterSignIn() && mounted) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => AppNav.open(Routes.importer),
          );
        }
      } catch (_) {}
      // Saved assessment answers feed the risk tier; the local draft is the fallback.
      Map<String, String> a = const {};
      try {
        a = FinanceData(await SupabaseFinanceBackend().load(uid)).answers;
      } catch (_) {}
      if (a.isEmpty) a = DraftStore.load()?.answers ?? const {};
      if (mounted) setState(() => _answers = a);
    }
  }

  Future<void> _load() async {
    final user = AuthStore.current.userId;
    if (user != null) {
      // A failed fetch must not wipe the list the user is looking at.
      try {
        final list = await UserStatsService.fetchTransactions(user);
        if (!mounted) return;
        _transactions = list;
        _loadError = false;
      } catch (_) {
        _loadError = true;
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _refresh() async {
    await _load();
    if (_loadError)
      Snack.show(
        'Tidak bisa memperbarui. Periksa koneksi internetmu.',
        isError: true,
      );
  }

  @override
  Widget build(BuildContext context) => DarkHeaderRegistration(
    child: ListenableBuilder(
      listenable: Listenable.merge([
        AuthStore.instance,
        WalletStore.instance,
        JourneyStore.instance,
        CharacterStore.instance,
        CalmMode.instance,
      ]),
      builder: (context, _) {
        final auth = AuthStore.current;
        final wallets = WalletStore.instance.state;
        final summary = monthSummary(_transactions);
        final income = summary.income;
        final expense = summary.expense;
        // Same "Kas" as net worth: opening balances included, credit-card spending excluded.
        final position = cashPosition(
          JourneyStore.current,
          _transactions,
          wallets.pockets,
        );
        final risk = RiskLevel.evaluate(
          _answers,
          monthIncome: income,
          monthExpense: expense,
        );
        final riskKey = '$risk$_loading';
        if (!_loading && riskKey != _lastRiskKey) {
          _lastRiskKey = riskKey;
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => CharacterStore.instance.updateRisk(risk),
          );
        }
        final hero = CharacterStore.instance.hero;
        final top = MediaQuery.of(context).padding.top;
        return Scaffold(
          backgroundColor: AppColors.background,
          body: RefreshIndicator(
            onRefresh: _refresh,
            edgeOffset: top,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 110),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                // Header: avatar in a rank ring, greeting with the rank; streak and hide-amounts on the right.
                Appear(
                  slideY: 0.15,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, top + 12, 8, 0),
                    child: TutorialTarget(
                      id: 'rank',
                      child: TutorialTarget(
                        id: 'hide',
                        child: HomeHeader(
                          name: auth.profile?.username ?? hero.name,
                          rankLabel: lifeRank(auth.stats?.totalXp ?? 0).label,
                          rankProgress: lifeRank(
                            auth.stats?.totalXp ?? 0,
                          ).progress,
                          avatar: CharacterAvatar(
                            config: hero,
                            risk: risk,
                            size: 44,
                          ),
                          streakDays: streak(
                            _transactions,
                            JourneyStore.current,
                          ).days,
                          hidden: _hidden,
                          onToggleHidden: () =>
                              setState(() => _hidden = !_hidden),
                          onProfile: () => AppNav.open(Routes.profile),
                          onStreak: () => AppNav.push(Routes.streak),
                          calm: CalmMode.on,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // Money first: the balance with this month's income, expense and savings rate.
                Appear(
                  delayMs: 60,
                  slideY: 0.08,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TutorialTarget(
                      id: 'money',
                      child: BalanceCard(
                        amount: _hidden
                            ? const Text(
                                'Rp •••',
                                style: TextStyle(
                                  color: HeaderColors.text,
                                  fontSize: 30,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : AnimatedCount(
                                value: position.toDouble(),
                                format: (v) => 'Rp ${idrGroup(v)}',
                                style: const TextStyle(
                                  color: HeaderColors.text,
                                  fontSize: 30,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.6,
                                ),
                              ),
                        monthLabel: 'Bulan ${Dates.id(Dates.today(), 'MMMM')}',
                        income: _money(income),
                        expense: _money(expense),
                        savings: _savings(income, expense),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Appear(delayMs: 90, slideY: 0.06, child: _quickActions()),
                const SizedBox(height: 18),
                // The daily habit, as one quiet row under the money.
                const Appear(
                  delayMs: 110,
                  slideY: 0.06,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: CloseDayCard(showWeek: false, compact: true),
                  ),
                ),
                const SizedBox(height: 12),
                Appear(delayMs: 140, slideY: 0.06, child: _content()),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _content() {
    final shown = _transactions.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Only what moves the user today: reminders when due, the end goal, today's missions, latest records.
        JourneyBuilder(
          refreshKey: _transactions.length,
          builder: (context, journey, _) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The count is unknown while loading or after a failed fetch: no card then, never "0 transaksi".
                  NextStepCard(
                    transactionCount:
                        (_loading || (_loadError && _transactions.isEmpty))
                        ? null
                        : _transactions.length,
                  ),
                  const SizedBox(height: 12),
                  CatchUpCard(journey),
                  ReviewPromptCard(journey),
                  if (pendingReviewMonth(journey.state, journey.txs) != null)
                    const SizedBox(height: 12),
                  if (!CalmMode.on) ...[
                    TutorialTarget(
                      id: 'quests',
                      child: MissionsCard(
                        journey,
                        personal: _answers.isEmpty
                            ? const []
                            : PersonalPlan.fromAnswers(
                                _answers,
                                Dates.today(),
                              ).daily,
                      ),
                    ),
                    const SizedBox(height: 12),
                    LeagueCard(
                      rank: null,
                      players: null,
                      xp: AuthStore.current.stats?.totalXp ?? 0,
                      onTap: () => AppNav.push(Routes.leaderboard),
                    ),
                    const SizedBox(height: 12),
                  ],
                  PathCard(journey, onTap: () => AppNav.open(Routes.goals)),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        // Filters live on the Transaksi tab; here the three latest are enough.
        _SectionTitle(
          'Transaksi terbaru',
          action: 'Lihat semua',
          onTap: () => AppNav.open(Routes.cashflow),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Builder(
            builder: (context) {
              if (_loading)
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                );
              if (_loadError && _transactions.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    children: [
                      Text(
                        'Transaksi belum bisa dimuat. Periksa koneksi internetmu.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TonalButton(
                        'Coba lagi',
                        onPressed: () {
                          setState(() => _loading = true);
                          _load();
                        },
                      ),
                    ],
                  ),
                );
              }
              if (_transactions.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    children: [
                      Text(
                        'Belum ada transaksi. Catat yang pertama, lalu konfirmasi di Misi Hari Ini untuk dapat XP.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TonalButton(
                        'Catat transaksi pertama',
                        onPressed: () => AppNav.push(Routes.addTransaction),
                      ),
                    ],
                  ),
                );
              }
              return Column(
                children: [
                  for (final tx in shown)
                    _RecentRow(key: ValueKey(tx.id), tx: tx, hidden: _hidden),
                ],
              );
            },
          ),
        ),
        JourneyBuilder(
          refreshKey: _transactions.length,
          builder: (context, journey, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (journey.state.budgets.isNotEmpty) ...[
                const SizedBox(height: 12),
                _SectionTitle(
                  'Anggaran bulanan',
                  action: 'Atur',
                  onTap: () => AppNav.openTab(Routes.goals),
                ),
                const SizedBox(height: 6),
                MonthlyBudgetsRow(
                  d: journey,
                  onTap: () => AppNav.openTab(Routes.goals),
                ),
              ],
              const SizedBox(height: 16),
              SpendingDonutCard(transactions: _transactions),
            ],
          ),
        ),
      ],
    );
  }

  String _money(double v) => _hidden ? 'Rp •••' : formatIdrShort(v);

  /// The savings rate in the balance card: "Defisit" when more went out than came in (a large negative
  /// percentage reads as noise), "–" before there is anything to compare.
  String _savings(double income, double expense) {
    if (_hidden) return '•••';
    final rate = monthSavingsRate(income, expense);
    if (rate == null) return '–';
    if (rate < 0) return 'Defisit';
    return formatSavingsRate(rate);
  }

  /// Catat, Scan Struk, AI Coach and Lainnya, right under the balance.
  Widget _quickActions() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TutorialTarget(
          id: 'catat',
          child: CircleAction(
            icon: Icons.add_card_outlined,
            label: 'Catat',
            onTap: () => AppNav.push(Routes.addTransaction),
          ),
        ),
        TutorialTarget(
          id: 'scan',
          child: CircleAction(
            icon: Icons.document_scanner_outlined,
            label: 'Scan Struk',
            onTap: () => AppNav.push(Routes.scanReceipt),
          ),
        ),
        TutorialTarget(
          id: 'coach',
          child: CircleAction(
            icon: Icons.psychology_outlined,
            label: 'AI Coach',
            onTap: () => AppNav.push(Routes.coach),
          ),
        ),
        TutorialTarget(
          id: 'more',
          child: CircleAction(
            icon: Icons.grid_view_rounded,
            label: 'Lainnya',
            onTap: _openMore,
          ),
        ),
      ],
    ),
  );

  void _openMore() {
    showAppSheet<void>(
      context,
      backgroundColor: AppColors.surface,
      builder: (ctx) => const _MoreSheet(),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onTap;
  const _SectionTitle(this.title, {this.action, this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (action != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Text(
                  action!,
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _RecentRow extends StatelessWidget {
  final TransactionModel tx;
  final bool hidden;
  const _RecentRow({super.key, required this.tx, required this.hidden});

  @override
  Widget build(BuildContext context) {
    final isIncome = tx.type == 'income';
    final r = leafRadius(big: 24, small: 8);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        onTap: () => AppNav.open(Routes.cashflow),
        scale: 0.98,
        child: GradientBorderBox(
          radius: r,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                IconBadge(
                  isIncome
                      ? Icons.south_west_rounded
                      : Icons.north_east_rounded,
                  color: isIncome ? AppColors.xpGreen : AppColors.danger,
                  size: 42,
                  radius: 12,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx.category ?? 'Tanpa kategori',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        Dates.format(tx.date, 'dd MMM yyyy'),
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  hidden
                      ? 'Rp •••'
                      : '${isIncome ? '+' : '-'} Rp ${idrGroup(tx.amount)}',
                  style: TextStyle(
                    color: isIncome ? AppColors.xpGreen : AppColors.danger,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MoreItem {
  final String emoji;
  final String title;
  final String subtitle;
  final String route;
  final bool tab;
  const _MoreItem(
    this.emoji,
    this.title,
    this.subtitle,
    this.route, {
    this.tab = false,
  });
}

/// "Lainnya": every secondary feature in one list, money first, the optional game extras last.
const _moreGroups = <(String, List<_MoreItem>)>[
  (
    'Keuangan',
    [
      _MoreItem(
        '🎯',
        'Tujuan & budget',
        'Tabungan, budget, utang, investasi',
        Routes.goals,
        tab: true,
      ),
      _MoreItem(
        '📥',
        'Impor transaksi',
        'Dari file bank, e-wallet, atau CSV',
        Routes.importer,
      ),
      _MoreItem(
        '🗓️',
        'Ringkasan mingguan',
        'Lihat minggu ini dalam satu layar',
        Routes.weeklySummary,
      ),
      _MoreItem(
        '📊',
        'Review bulanan',
        'Tutup bulan & dapat XP',
        Routes.review,
      ),
      _MoreItem(
        '📚',
        'Belajar keuangan',
        'Materi singkat sesuai karaktermu',
        Routes.learning,
      ),
      _MoreItem(
        '🤝',
        'LifeRank Pendamping',
        'Opsional: jatah AI lebih besar',
        Routes.membership,
      ),
    ],
  ),
  (
    'Permainan (opsional)',
    [
      _MoreItem(
        '⚔️',
        'Arena',
        'Rank, HP keuangan & kantong uang',
        Routes.arena,
      ),
      _MoreItem(
        '🐉',
        'Tugas & boss tagihan',
        'Kalahkan tagihan bulanan',
        Routes.tasksGame,
      ),
      _MoreItem(
        '🏆',
        'Leaderboard',
        'Peringkat konsistensi, anonim',
        Routes.leaderboard,
      ),
    ],
  ),
];

class _MoreSheet extends StatelessWidget {
  const _MoreSheet();

  Widget _row(
    BuildContext context,
    String emoji,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) => InkWell(
    borderRadius: BorderRadius.circular(14),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Lainnya',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          _row(
            context,
            '💡',
            'Panduan aplikasi',
            'Ulangi tur fungsi tiap tombol',
            () {
              Navigator.pop(context);
              Tutorial.instance.start();
            },
          ),
          for (final (group, items) in _moreGroups) ...[
            const SizedBox(height: 16),
            Text(
              group.toUpperCase(),
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 6),
            for (final item in items)
              _row(context, item.emoji, item.title, item.subtitle, () {
                Navigator.pop(context);
                if (item.tab) {
                  AppNav.openTab(item.route);
                } else {
                  AppNav.push(item.route);
                }
              }),
          ],
        ],
      ),
    ),
  );
}
