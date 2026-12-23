import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/nav/nav.dart';
import '../../core/nav/profile_button.dart';
import '../../core/ui/choices.dart';
import '../../core/ui/components.dart';
import '../../core/ui/pickers.dart';
import '../../core/util/format.dart';
import '../cashflow/cashflow_logic.dart';
import 'budget_detail.dart';
import 'debt_invest_ui.dart';
import 'freedom_map.dart';
import 'journey.dart';
import 'journey_data.dart';
import 'journey_screens.dart';
import 'journey_ui.dart';

enum _GoalsTab {
  freedom('Peta'),
  goals('Tujuan'),
  budget('Anggaran'),
  debt('Utang'),
  invest('Kekayaan');

  final String label;
  const _GoalsTab(this.label);
}

/// Goals tab: financial freedom number + roadmap + what-if, savings goals, and budgets.
class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});
  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  _GoalsTab _tab = _GoalsTab.freedom;
  bool _showDetails = false;

  @override
  void initState() {
    super.initState();
    WalletStore.instance.load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    body: JourneyBuilder(
      builder: (context, d, _) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.of(context).padding.top + 16,
          16,
          110,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Jalur',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.8,
                        ),
                      ),
                      Text(
                        'Dari angka nyata menuju bebas finansial',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_tab == _GoalsTab.goals)
                  InkWell(
                    onTap: () {
                      if (_tab == _GoalsTab.goals)
                        showFormSheet<void>(
                          context,
                          'Tujuan baru',
                          builder: (_) => const _NewGoalForm(),
                        );
                    },
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                const ProfileButton(),
              ],
            ),
            const SizedBox(height: 14),
            SegmentedPills<_GoalsTab>(
              options: _GoalsTab.values,
              selected: _tab,
              label: (t) => t.label,
              onSelect: (t) => setState(() => _tab = t),
            ),
            const SizedBox(height: 16),
            switch (_tab) {
              _GoalsTab.freedom => _freedom(d),
              _GoalsTab.goals => _goals(d),
              _GoalsTab.budget => _BudgetTab(d),
              _GoalsTab.debt => DebtTab(d),
              _GoalsTab.invest => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NetWorthCard(d),
                  const SizedBox(height: 12),
                  InvestTab(d),
                ],
              ),
            },
          ],
        ),
      ),
    ),
  );

  void _setup(JourneyData d) => showFreedomSetupSheet(context, d.state.profile);

  Widget _freedom(JourneyData d) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _StageHeader(d.phases),
      const SizedBox(height: 8),
      FreedomMap(d.phases),
      const SizedBox(height: 8),
      _StageQuest(d, onSave: () => setState(() => _tab = _GoalsTab.goals)),
      const SizedBox(height: 12),
      FreedomCard(d, onTap: () => _setup(d)),
      const SizedBox(height: 12),
      if (d.state.profile.setupDone) ...[
        _EmergencyCard(d),
        const SizedBox(height: 12),
        // Calculation details and simulations are for the curious: folded by default.
        TonalButton(
          _showDetails
              ? 'Sembunyikan hitungan & simulasi'
              : 'Lihat hitungan & simulasi',
          onPressed: () => setState(() => _showDetails = !_showDetails),
        ),
        const SizedBox(height: 12),
        if (_showDetails) ...[
          _FreedomBreakdown(d),
          const SizedBox(height: 12),
          WhatIfCard(d),
          const SizedBox(height: 12),
          AdvancedSimulationCard(d),
          const SizedBox(height: 12),
        ],
      ] else ...[
        PrimaryButton(
          'Isi profil Financial Freedom',
          onPressed: () => _setup(d),
        ),
        const SizedBox(height: 12),
      ],
      RoadmapCard(d),
      if (d.state.profile.setupDone)
        Center(
          child: AppTextButton(
            'Ubah profil & asumsi',
            fontSize: 14,
            onPressed: () => _setup(d),
          ),
        ),
    ],
  );

  Widget _goals(JourneyData d) {
    final goals = d.state.goals;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrimaryButton(
          'Tambah tujuan',
          leading: const Icon(Icons.add_rounded),
          onPressed: () => showFormSheet<void>(
            context,
            'Tujuan baru',
            builder: (_) => const _NewGoalForm(),
          ),
        ),
        const SizedBox(height: 12),
        AutoSaveCard(d),
        if (goals.any((g) => !g.done)) const SizedBox(height: 12),
        if (goals.isNotEmpty) ...[
          Text(
            'Saldo tujuan = uang yang kamu sisihkan untuknya, bukan saldo bank. Setor/tarik tidak dihitung sebagai pemasukan atau pengeluaran.',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (goals.isEmpty)
          const _Empty(
            '🎯',
            'Belum ada tujuan tabungan',
            'Contoh: Dana darurat, laptop, DP rumah, liburan. Setiap setoran memperbarui progres.',
          ),
        for (final g in goals) ...[_GoalCard(g, d), const SizedBox(height: 10)],
      ],
    );
  }
}

/// "Tahap 3 dari 6 · Aman" above the map.
class _StageHeader extends StatelessWidget {
  final List<Phase> phases;
  const _StageHeader(this.phases);

  @override
  Widget build(BuildContext context) {
    final i = FreedomMap.currentIndex(phases);
    return Row(
      children: [
        Expanded(
          child: Text(
            'Tahap ${i + 1} dari ${phases.length} · ${freedomStageNames[i].$1}',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Pill(
          'Tercatat',
          color: AppColors.textSecondary,
          fontSize: 10,
          borderAlpha: null,
          bgAlpha: 0.1,
        ),
      ],
    );
  }
}

/// The active step of the path: what it asks for and where to do it.
class _StageQuest extends StatelessWidget {
  final JourneyData d;
  final VoidCallback onSave;
  const _StageQuest(this.d, {required this.onSave});

  @override
  Widget build(BuildContext context) {
    final i = FreedomMap.currentIndex(d.phases);
    final p = d.phases[i];
    final reached = d.phases.where((e) => e.done).length;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                Icons.track_changes_rounded,
                color: AppColors.primary,
                size: 40,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Langkah aktif · Tahap ${i + 1}',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      freedomStageNames[i].$2,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppProgressBar(
            progress: reached / d.phases.length,
            color: AppColors.xpGreen,
            track: AppColors.fill,
            height: 8,
          ),
          const SizedBox(height: 6),
          Text(
            p.subtitle,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          TonalButton('Setor ke tujuan tabungan', onPressed: onSave),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Tahap lanjutan berupa rentang perkiraan, bukan tanggal. Ini edukasi, bukan saran investasi.',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10,
                    height: 1.4,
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

class _Empty extends StatelessWidget {
  final String emoji, title, body;
  const _Empty(this.emoji, this.title, this.body);
  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 36)),
        const SizedBox(height: 6),
        Text(
          title,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          body,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  final String label, value;
  final bool bold;
  const _Line(this.label, this.value, {this.bold = false});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

class _FreedomBreakdown extends StatelessWidget {
  final JourneyData d;
  const _FreedomBreakdown(this.d);
  @override
  Widget build(BuildContext context) {
    final p = d.state.profile;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Cara menghitung'),
          const SizedBox(height: 8),
          _Line('Kebutuhan pokok / bulan', money(p.essentialExpense)),
          if (p.passiveIncome > 0)
            _Line('Passive income / bulan', '− ${money(p.passiveIncome)}'),
          _Line(
            'Kebutuhan / tahun',
            money(
              (p.essentialExpense - p.passiveIncome).clamp(
                    0.0,
                    double.infinity,
                  ) *
                  12,
            ),
          ),
          _Line(
            'Target (÷ ${p.withdrawalRate.toStringAsFixed(0)}%)',
            money(d.plan.target),
            bold: true,
          ),
          _Line('Net worth saat ini', money(d.netWorthValue.value)),
          _Line('Menabung / bulan', money(d.plan.monthlySaving)),
          if (p.dream.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '“${p.dream}”',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmergencyCard extends StatelessWidget {
  final JourneyData d;
  const _EmergencyCard(this.d);
  @override
  Widget build(BuildContext context) {
    final target = emergencyTarget(d.state.profile);
    if (target <= 0) return const SizedBox.shrink();
    // Savings typed at setup plus whatever was put into an emergency-fund goal: one number everywhere.
    final saved = emergencySaved(d.state);
    final progress = (saved / target).clamp(0.0, 1.0);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Dana darurat (6 bulan)',
            trailing: '${(progress * 100).toInt()}%',
            trailingColor: AppColors.primary,
          ),
          const SizedBox(height: 8),
          Text(
            '${money(saved)} / ${money(target)}',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          AppProgressBar(progress: progress, height: 8),
        ],
      ),
    );
  }
}

class _GoalCard extends StatefulWidget {
  final Goal g;
  final JourneyData d;
  const _GoalCard(this.g, this.d);
  @override
  State<_GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends State<_GoalCard> {
  bool _history = false;

  void _contribute(bool withdraw) => showDialog<void>(
    context: context,
    builder: (_) => _ContributeDialog(widget.g, withdraw),
  );

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final d = widget.d;
    return ListenableBuilder(
      listenable: WalletStore.instance,
      builder: (context, _) {
        final account = WalletStore.instance.state.pockets
            .where((p) => p.id == g.accountId)
            .firstOrNull;
        final sub = [
          if (g.deadline != null)
            'Target ${Dates.id(g.deadline!, 'd MMM yyyy')}',
          if (account != null) '${account.emoji} ${account.name}',
        ].join(' · ');
        final suggestion = g.done ? null : g.suggestedContribution();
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
                      color: AppColors.primary.al(0.1),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.primary.al(0.35),
                        width: 1.2,
                      ),
                    ),
                    child: Text(g.emoji, style: const TextStyle(fontSize: 20)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          g.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          sub.isEmpty ? 'Tanpa tenggat' : sub,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${(g.progress * 100).toInt()}%',
                    style: TextStyle(
                      color: g.done ? AppColors.xpGreen : AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hapus',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () async {
                      final ok = await confirmDialog(
                        context,
                        title: 'Hapus tujuan?',
                        message:
                            '"${g.name}" dan riwayatnya akan dihapus. Uangmu di akun tidak berubah.',
                        confirmLabel: 'Hapus',
                        destructive: true,
                      );
                      if (ok) JourneyStore.deleteGoal(g.id);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AppProgressBar(
                progress: g.progress,
                height: 8,
                color: g.done ? AppColors.xpGreen : AppColors.primary,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _GoalStat('Terkumpul', money(g.saved))),
                  Expanded(child: _GoalStat('Sisa', money(g.remaining))),
                ],
              ),
              if (suggestion != null) ...[
                const SizedBox(height: 6),
                Text(
                  '💡 Sisihkan ${formatIdrCompact(suggestion.$1)}/minggu atau ${formatIdrCompact(suggestion.$2)}/bulan agar tepat waktu',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
              // Allocation is not a balance: warn when goals claim more than the linked account holds.
              if (account != null) ...[
                Builder(
                  builder: (_) {
                    final balance = WalletStore.instance.getPocketBalance(
                      account.id,
                      d.txs,
                    );
                    final allocated = allocatedTo(d.state.goals, account.id);
                    if (allocated <= balance) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '⚠️ Goal di ${account.name} mengalokasikan ${formatIdrCompact(allocated)}, sementara saldo tercatat ${formatIdrCompact(balance)}. Cek catatan akun ini.',
                        style: TextStyle(
                          color: AppColors.warning,
                          fontSize: 11,
                          height: 1.35,
                        ),
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 10),
              if (g.done)
                Text(
                  '🏁 Tujuan tercapai!',
                  style: TextStyle(
                    color: AppColors.xpGreen,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              Row(
                children: [
                  if (!g.done)
                    Expanded(
                      child: TonalButton(
                        'Setor',
                        onPressed: () => _contribute(false),
                      ),
                    ),
                  if (!g.done && g.saved > 0) const SizedBox(width: 8),
                  if (g.saved > 0)
                    Expanded(
                      child: TonalButton(
                        'Tarik',
                        color: AppColors.warning,
                        onPressed: () => _contribute(true),
                      ),
                    ),
                ],
              ),
              if (g.entries.isNotEmpty) ...[
                InkWell(
                  onTap: () => setState(() => _history = !_history),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 2),
                    child: Text(
                      _history
                          ? 'Sembunyikan riwayat'
                          : 'Riwayat (${g.entries.length})',
                      style: TextStyle(color: AppColors.primary, fontSize: 12),
                    ),
                  ),
                ),
                if (_history)
                  for (final e in ([
                    ...g.entries,
                  ]..sort((a, b) => b.date.compareTo(a.date))).take(20))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 56,
                            child: Text(
                              Dates.id(e.date, 'd MMM'),
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              e.note ??
                                  (e.amount >= 0 ? 'Setoran' : 'Penarikan'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          Text(
                            '${e.amount >= 0 ? '+' : '−'}${formatIdrCompact(e.amount.abs())}',
                            style: TextStyle(
                              color: e.amount >= 0
                                  ? AppColors.xpGreen
                                  : AppColors.warning,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _GoalStat extends StatelessWidget {
  final String label, value;
  const _GoalStat(this.label, this.value);
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
      Text(
        value,
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

class _BudgetTab extends StatelessWidget {
  final JourneyData d;
  const _BudgetTab(this.d);

  @override
  Widget build(BuildContext context) {
    final budgets = d.state.budgets;
    return ListenableBuilder(
      listenable: WalletStore.instance,
      builder: (context, _) {
        final unbudgeted = WalletStore.instance.state.expenseCategories
            .where(
              (c) => budgets.every(
                (b) => b.category.toLowerCase() != c.name.toLowerCase(),
              ),
            )
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Atur batas per kategori untuk bulan ini.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            for (final b in budgets) ...[
              Builder(
                builder: (context) {
                  final spent = categorySpent(d.txs, b.category);
                  final status = budgetStatus(spent, b.limit);
                  final insight = budgetInsight(d.txs, b.category);
                  return AppCard(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => BudgetDetailScreen(
                          d: d,
                          category: b.category,
                          limit: b.limit,
                        ),
                      ),
                    ),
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
                                color: AppColors.xpGreen.al(0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.pie_chart_rounded,
                                color: AppColors.xpGreen,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.category,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  Text(
                                    '${money(b.limit)}/bulan',
                                    style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.textPrimary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Text(
                              money(
                                (b.limit - spent).clamp(0, double.infinity),
                              ),
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '  tersisa dari ${money(b.limit)}',
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        AppProgressBar(
                          progress: b.limit > 0 ? spent / b.limit : 0,
                          height: 8,
                          color: switch (status) {
                            BudgetStatus.healthy => AppColors.xpGreen,
                            BudgetStatus.watch => AppColors.warning,
                            BudgetStatus.over => AppColors.danger,
                          },
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${status.emoji} ${status.label}${insight != null ? ' · $insight' : ''}',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
            ],
            if (unbudgeted.isNotEmpty) ...[
              const SizedBox(height: 6),
              const CardTitle('Tambah budget kategori'),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final c in unbudgeted)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(50),
                          onTap: () => _editBudget(context, c.name, null),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.card,
                              borderRadius: BorderRadius.circular(50),
                              border: Border.all(
                                color: AppColors.cardBorder,
                                width: 1.2,
                              ),
                            ),
                            child: Text(
                              '${c.emoji} ${c.name}',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  void _editBudget(BuildContext context, String category, double? current) =>
      showDialog<void>(
        context: context,
        builder: (_) => _BudgetDialog(category, current),
      );
}

class _BudgetDialog extends StatefulWidget {
  final String category;
  final double? current;
  const _BudgetDialog(this.category, this.current);
  @override
  State<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<_BudgetDialog> {
  late String _amount = widget.current?.toInt().toString() ?? '';

  void _save() {
    final v = double.tryParse(_amount) ?? 0.0;
    if (v > 0) JourneyStore.setBudget(widget.category, v);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.card,
    title: Text(
      'Budget ${widget.category}',
      style: TextStyle(color: AppColors.textPrimary),
    ),
    content: MoneyInput(
      value: _amount,
      label: 'Batas per bulan',
      onChanged: (v) => _amount = v,
    ),
    actions: [
      if (widget.current != null)
        TextButton(
          onPressed: () {
            JourneyStore.setBudget(widget.category, 0.0);
            Navigator.pop(context);
          },
          child: Text('Hapus', style: TextStyle(color: AppColors.danger)),
        )
      else
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'Batal',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      TextButton(
        onPressed: _save,
        child: Text(
          'Simpan',
          style: TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

class _ContributeDialog extends StatefulWidget {
  final Goal g;
  final bool withdraw;
  const _ContributeDialog(this.g, this.withdraw);
  @override
  State<_ContributeDialog> createState() => _ContributeDialogState();
}

class _ContributeDialogState extends State<_ContributeDialog> {
  String _amount = '';
  String _note = '';

  Future<void> _submit() async {
    final g = widget.g;
    final v = double.tryParse(_amount) ?? 0.0;
    final note = _note.trim().isEmpty ? null : _note.trim();
    Navigator.pop(context);
    if (v <= 0) return;
    if (widget.withdraw) {
      JourneyStore.withdraw(g, v, note);
      Snack.show(
        'Penarikan ${formatIdrCompact(v < g.saved ? v : g.saved)} dicatat',
      );
    } else {
      await JourneyStore.contribute(g, v, note);
      Snack.show('Setoran ${formatIdrCompact(v)} tercatat · +${Xp.save} XP');
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final w = widget.withdraw;
    return AlertDialog(
      backgroundColor: AppColors.card,
      title: Text(
        '${w ? 'Tarik dari ' : 'Setor ke '}${g.emoji} ${g.name}',
        style: TextStyle(color: AppColors.textPrimary),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              w
                  ? 'Teralokasi ${money(g.saved)}. Penarikan dicatat transparan di riwayat goal.'
                  : 'Sisa ${money(g.remaining)}. Ini mengalokasikan uang ke goal — bukan pemasukan atau pengeluaran baru.',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 8),
            MoneyInput(
              value: _amount,
              label: w ? 'Jumlah ditarik' : 'Jumlah setoran',
              onChanged: (v) => _amount = v,
              action: TextInputAction.next,
            ),
            const SizedBox(height: 8),
            AppTextField(
              label: 'Catatan (opsional)',
              maxLength: 80,
              onChanged: (v) => _note = v,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'Batal',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(
            w ? 'Tarik' : 'Setor',
            style: TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

const _goalEmojis = [
  '🛡️',
  '💻',
  '🏍️',
  '🏠',
  '✈️',
  '🎓',
  '💼',
  '📈',
  '💳',
  '💍',
  '🚗',
  '🎯',
];

class _NewGoalForm extends StatefulWidget {
  const _NewGoalForm();
  @override
  State<_NewGoalForm> createState() => _NewGoalFormState();
}

class _NewGoalFormState extends State<_NewGoalForm> {
  String _name = '';
  String _emoji = _goalEmojis.first;
  String _target = '';
  DateTime? _deadline;
  String? _accountId;

  void _save() {
    final t = double.tryParse(_target) ?? 0.0;
    if (_name.trim().isEmpty || t <= 0) {
      Snack.show('Isi nama dan target tujuan', isError: true);
      return;
    }
    JourneyStore.newGoal(_name.trim(), _emoji, t, _deadline, _accountId);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final pockets = WalletStore.instance.state.pockets
        .where((p) => !p.type.liability)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final e in _goalEmojis)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () => setState(() => _emoji = e),
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: e == _emoji
                            ? AppColors.primary.al(0.15)
                            : AppColors.card,
                        border: Border.all(
                          color: e == _emoji
                              ? AppColors.primary
                              : AppColors.cardBorder,
                          width: 1.2,
                        ),
                      ),
                      child: Text(e, style: const TextStyle(fontSize: 20)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'Nama tujuan',
          hint: 'Dana darurat, laptop, modal usaha…',
          maxLength: 40,
          onChanged: (v) => _name = v,
        ),
        const SizedBox(height: 10),
        MoneyInput(
          value: _target,
          label: 'Target',
          onChanged: (v) => _target = v,
        ),
        const SizedBox(height: 10),
        TonalButton(
          _deadline != null
              ? '📅 Tenggat ${Dates.id(_deadline!, 'd MMM yyyy')}'
              : '📅 Tenggat (opsional)',
          onPressed: () async {
            final d = await pickAppDate(
              context,
              _deadline ?? Dates.addDays(Dates.today(), 180),
            );
            if (d != null) setState(() => _deadline = d);
          },
        ),
        if (pockets.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Uangnya disimpan di akun (opsional)',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ChipRow<String?>(
              options: [null, ...pockets.map((p) => p.id)],
              selected: _accountId,
              label: (id) {
                final p = pockets.where((e) => e.id == id).firstOrNull;
                return p == null ? 'Tidak ditautkan' : '${p.emoji} ${p.name}';
              },
              onSelect: (id) => setState(() => _accountId = id),
            ),
          ),
        ],
        const SizedBox(height: 16),
        PrimaryButton('Simpan tujuan', onPressed: _save),
      ],
    );
  }
}

// ── Financial Freedom setup ──────────────────────────────────────────────────

const _freedomGoals = [
  '💰 Bangun kekayaan',
  '🏠 Beli rumah',
  '✈️ Traveling',
  '🎓 Pendidikan',
  '💼 Mandiri finansial',
  '👨‍👩‍👧 Bantu keluarga',
  '💳 Bebas utang',
  '🧘 Kurangi stres finansial',
  '🎯 Lainnya',
];
const _incomeTypes = [
  ('salary', '💼', 'Gaji tetap'),
  ('freelance', '💻', 'Freelance / proyek'),
  ('business', '🏪', 'Bisnis sendiri'),
  ('mixed', '🔀', 'Campuran'),
];

const _incomeRanges = [
  AmountOption('🌱', 'Belum ada penghasilan', 0),
  AmountOption('🪙', 'Di bawah Rp 3 juta', 2000000),
  AmountOption('💵', 'Rp 3 – 5 juta', 4000000),
  AmountOption('💰', 'Rp 5 – 10 juta', 7500000),
  AmountOption('💎', 'Rp 10 – 20 juta', 15000000),
  AmountOption('👑', 'Di atas Rp 20 juta', 25000000),
];
const _essentialRanges = [
  AmountOption('🍃', 'Di bawah Rp 2 juta', 1500000),
  AmountOption('🏠', 'Rp 2 – 4 juta', 3000000),
  AmountOption('🏡', 'Rp 4 – 7 juta', 5500000),
  AmountOption('🏘️', 'Rp 7 – 12 juta', 9500000),
  AmountOption('🏰', 'Di atas Rp 12 juta', 15000000),
];
const _savingsRanges = [
  AmountOption('🫙', 'Belum punya', 0),
  AmountOption('🪙', 'Di bawah Rp 1 juta', 500000),
  AmountOption('🐷', 'Rp 1 – 5 juta', 3000000),
  AmountOption('💰', 'Rp 5 – 20 juta', 12000000),
  AmountOption('🏦', 'Rp 20 – 50 juta', 35000000),
  AmountOption('💎', 'Di atas Rp 50 juta', 75000000),
];
const _debtRanges = [
  AmountOption('🕊️', 'Tidak punya utang', 0),
  AmountOption('💳', 'Di bawah Rp 5 juta', 2500000),
  AmountOption('🧾', 'Rp 5 – 20 juta', 12000000),
  AmountOption('🏦', 'Rp 20 – 100 juta', 60000000),
  AmountOption('🏠', 'Di atas Rp 100 juta', 150000000),
];
const _investRanges = [
  AmountOption('🌱', 'Belum punya investasi', 0),
  AmountOption('📈', 'Di bawah Rp 5 juta', 2500000),
  AmountOption('📊', 'Rp 5 – 50 juta', 25000000),
  AmountOption('🏗️', 'Di atas Rp 50 juta', 75000000),
];

Future<void> showFreedomSetupSheet(
  BuildContext context,
  FreedomProfile current,
) => showAppSheet<void>(
  context,
  backgroundColor: AppColors.surface,
  builder: (ctx) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(ctx).bottom,
      ),
      child: Column(
        children: [
          const SheetHandle(),
          const SizedBox(height: 14),
          FreedomSetupForm(current: current, onDone: () => Navigator.pop(ctx)),
        ],
      ),
    ),
  ),
);

/// Financial Freedom profile, one question per step. Every amount is a range card (with an
/// "exact number" option), never a bare text field.
class FreedomSetupForm extends StatefulWidget {
  final FreedomProfile current;
  final VoidCallback onDone;
  final VoidCallback? onSkip;
  const FreedomSetupForm({
    super.key,
    required this.current,
    required this.onDone,
    this.onSkip,
  });
  @override
  State<FreedomSetupForm> createState() => _FreedomSetupFormState();
}

class _FreedomSetupFormState extends State<FreedomSetupForm> {
  static const _steps = 8;
  int _step = 0;
  late String _mainGoal;
  late String _incomeType = widget.current.incomeType;
  late int? _income;
  late int? _essential;
  late int? _savings;
  late int? _debt;
  late int? _investments;
  late final TextEditingController _dream;
  bool _showMissing = false;

  @override
  void initState() {
    super.initState();
    final c = widget.current;
    final known = c.setupDone;
    final head = c.dream.contains(' — ') ? c.dream.split(' — ').first : '';
    _mainGoal = _freedomGoals.contains(head) ? head : _freedomGoals.first;
    _income = known ? c.monthlyIncome.toInt() : null;
    _essential = c.essentialExpense > 0 ? c.essentialExpense.toInt() : null;
    _savings = known ? c.savings.toInt() : null;
    _debt = known ? c.debt.toInt() : null;
    _investments = known ? c.investments.toInt() : null;
    _dream = TextEditingController(
      text: c.dream.contains(' — ')
          ? c.dream.substring(c.dream.indexOf(' — ') + 3)
          : '',
    );
  }

  @override
  void dispose() {
    _dream.dispose();
    super.dispose();
  }

  String? get _missing => switch (_step) {
    2 => _income == null ? 'Pilih kisaran penghasilanmu' : null,
    3 => (_essential ?? 0) <= 0 ? 'Pilih kisaran kebutuhan pokokmu' : null,
    4 => _savings == null ? 'Pilih salah satu' : null,
    5 => _debt == null ? 'Pilih salah satu' : null,
    6 => _investments == null ? 'Pilih salah satu' : null,
    _ => null,
  };

  void _finish() {
    JourneyStore.saveProfile(
      widget.current.copyWith(
        monthlyIncome: (_income ?? 0).toDouble(),
        incomeType: _incomeType,
        savings: (_savings ?? 0).toDouble(),
        investments: (_investments ?? 0).toDouble(),
        debt: (_debt ?? 0).toDouble(),
        essentialExpense: (_essential ?? 0).toDouble(),
        dream: [
          _mainGoal,
          _dream.text.trim(),
        ].where((e) => e.isNotEmpty).join(' — '),
      ),
    );
    widget.onDone();
  }

  void _next() {
    if (_missing != null) {
      setState(() => _showMissing = true);
      return;
    }
    setState(() => _showMissing = false);
    if (_step == _steps - 1) {
      _finish();
    } else {
      setState(() => _step++);
    }
  }

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 12),
    child: Text(
      t,
      style: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
  Widget _hint(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(t, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
  );

  Widget _body() => switch (_step) {
    0 => Column(
      children: [
        _title('Apa tujuan besarmu?'),
        for (final g in _freedomGoals)
          ChoiceCard(
            g.substring(g.indexOf(' ') + 1),
            selected: g == _mainGoal,
            onTap: () => setState(() => _mainGoal = g),
            emoji: g.substring(0, g.indexOf(' ')),
          ),
      ],
    ),
    1 => Column(
      children: [
        _title('Penghasilanmu dari mana?'),
        for (final (key, emoji, label) in _incomeTypes)
          ChoiceCard(
            label,
            selected: _incomeType == key,
            onTap: () => setState(() => _incomeType = key),
            emoji: emoji,
          ),
      ],
    ),
    2 => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Penghasilan per bulan kira-kira?'),
        AmountQuestion(
          options: _incomeRanges,
          value: _income,
          onChanged: (v) => setState(() => _income = v),
          fieldLabel: 'Penghasilan per bulan',
        ),
      ],
    ),
    3 => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Biaya hidup wajib sebulan?'),
        _hint('Makan, tempat tinggal, transport, tagihan, cicilan.'),
        AmountQuestion(
          options: _essentialRanges,
          value: _essential,
          onChanged: (v) => setState(() => _essential = v),
          fieldLabel: 'Kebutuhan pokok per bulan',
        ),
      ],
    ),
    4 => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Tabungan / dana darurat yang sudah ada?'),
        AmountQuestion(
          options: _savingsRanges,
          value: _savings,
          onChanged: (v) => setState(() => _savings = v),
          fieldLabel: 'Total tabungan',
        ),
      ],
    ),
    5 => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Total utang saat ini?'),
        _hint('Rincian per utang bisa dicatat di tab Utang.'),
        AmountQuestion(
          options: _debtRanges,
          value: _debt,
          onChanged: (v) => setState(() => _debt = v),
          fieldLabel: 'Total utang',
        ),
      ],
    ),
    6 => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Nilai investasi saat ini?'),
        AmountQuestion(
          options: _investRanges,
          value: _investments,
          onChanged: (v) => setState(() => _investments = v),
          fieldLabel: 'Total investasi',
        ),
      ],
    ),
    _ => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Kalau uang bukan masalah…'),
        Text(
          'Kehidupan seperti apa yang ingin kamu punya? Boleh dikosongkan.',
          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 10),
        AppTextField(
          controller: _dream,
          hint: 'Tinggal dekat pantai, kerja dari mana saja, …',
          singleLine: false,
          minLines: 3,
          maxLength: 240,
        ),
      ],
    ),
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          for (var i = 0; i < _steps; i++) ...[
            Expanded(
              child: AppProgressBar(
                progress: i <= _step ? 1 : 0,
                height: 4,
                durationMs: 0,
              ),
            ),
            if (i < _steps - 1) const SizedBox(width: 4),
          ],
        ],
      ),
      const SizedBox(height: 14),
      Text(
        'Langkah ${_step + 1} dari $_steps',
        style: TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
      _body(),
      if (_showMissing && _missing != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _missing!,
            style: TextStyle(color: AppColors.danger, fontSize: 13),
          ),
        ),
      const SizedBox(height: 18),
      Row(
        children: [
          if (_step > 0)
            AppTextButton(
              'Kembali',
              onPressed: () => setState(() {
                _showMissing = false;
                _step--;
              }),
            )
          else if (widget.onSkip != null)
            AppTextButton(
              'Lewati dulu',
              color: AppColors.textMuted,
              onPressed: widget.onSkip,
            ),
          const Spacer(),
          PrimaryButton(
            _step == _steps - 1 ? 'Simpan profilku' : 'Lanjut',
            expand: false,
            onPressed: _next,
          ),
        ],
      ),
    ],
  );
}
