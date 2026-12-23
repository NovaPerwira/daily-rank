import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/constants/rank_config.dart';
import '../../core/model/models.dart';
import '../../core/nav/nav.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../journey/journey_ui.dart';
import '../liferank/life_rank_ui.dart';

class SectionCaption extends StatelessWidget {
  final String label;
  const SectionCaption(this.label, {super.key});
  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(
      color: AppColors.textSecondary,
      fontSize: 12,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.4,
    ),
  );
}

/// Shared XP tier card (Dashboard compact progress & Progress tab).
class FinancialProgressCard extends StatelessWidget {
  final int xp;
  final VoidCallback? onTap;
  final bool compact;
  const FinancialProgressCard({
    super.key,
    required this.xp,
    this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final value = FinancialProgression.calculate(xp);
    final pct = (value.progress * 100).round();
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  value.tier.name,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: compact ? 15 : 17,
                    fontWeight: compact ? FontWeight.w700 : FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '$pct%',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: compact ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppProgressBar(progress: value.progress, height: 7),
          const SizedBox(height: 8),
          Text(
            value.nextTier == null
                ? '$xp XP  •  Highest level reached'
                : '$xp XP  •  ${value.xpToNext} XP to ${value.nextTier!.name}',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// "Progress" tab: trend chart, rank progression, recording streak, next step, weekly objective.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  bool _loading = true;
  List<TransactionModel> _transactions = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = AuthStore.current.userId;
    if (user != null) {
      final txs = await UserStatsService.getTransactions(user);
      if (!mounted) return;
      _transactions = txs;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: const AppTopBar('Progres'),
    body: _loading
        ? Center(child: CircularProgressIndicator(color: AppColors.primary))
        : RefreshIndicator(
            onRefresh: _load,
            child: ListenableBuilder(
              listenable: AuthStore.instance,
              builder: (context, _) => JourneyBuilder(
                refreshKey: _transactions.length,
                builder: (context, journey, _) => ListView(
                  padding: const EdgeInsets.all(16),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Rank-mu',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        StreakPill(journey),
                      ],
                    ),
                    if (journey.streakInfo.atRisk &&
                        journey.streakInfo.days > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '🔥 Streak-mu belum aman hari ini — catat transaksi atau check-in.',
                          style: TextStyle(
                            color: AppColors.warning,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    LifeRankCard(stats: AuthStore.current.stats),
                    const SizedBox(height: 12),
                    HealthCard(journey, detailed: true),
                    const SizedBox(height: 12),
                    // Daily quests live on Beranda and the roadmap on Tujuan: each card has one home.
                    AchievementsCard(journey),
                    const SizedBox(height: 12),
                    TonalButton(
                      'Review bulanan',
                      onPressed: () => AppNav.push(Routes.review),
                    ),
                    const SizedBox(height: 24),
                    const SectionCaption('TREN KEUANGAN'),
                    const SizedBox(height: 12),
                    CashflowChart(transactions: _transactions),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ),
          ),
  );
}

class _MonthPoint {
  final DateTime month;
  final double income;
  final double netProfit;
  final double investment;
  const _MonthPoint(this.month, this.income, this.netProfit, this.investment);
}

/// Income / net profit / investment for the last 6 months, in millions.
class CashflowChart extends StatelessWidget {
  final List<TransactionModel> transactions;
  const CashflowChart({super.key, required this.transactions});

  @override
  Widget build(BuildContext context) {
    final now = DateTime(Dates.today().year, Dates.today().month, 1);
    final data = <_MonthPoint>[];
    for (var i = 5; i >= 0; i--) {
      final month = DateTime(now.year, now.month - i, 1);
      var income = 0.0, expense = 0.0, investment = 0.0;
      for (final t in transactions.where(
        (t) => t.date.month == month.month && t.date.year == month.year,
      )) {
        switch (t.type) {
          case 'income':
            income += t.amount;
          case 'expense':
            expense += t.amount;
          case 'investment' || 'saving':
            investment += t.amount;
        }
      }
      data.add(_MonthPoint(month, income, income - expense, investment));
    }
    var maxVal = 10.0;
    var minVal = 0.0;
    for (final p in data) {
      maxVal = math.max(maxVal, math.max(p.income, p.netProfit) / 1e6);
      minVal = math.min(minVal, math.min(p.netProfit, 0) / 1e6);
    }
    final interval = math.max(maxVal / 5, 1.0);
    final top = (maxVal / interval).ceil() * interval;
    final bottom = minVal < 0 ? -((-minVal) / interval).ceil() * interval : 0.0;
    List<FlSpot> spots(double Function(_MonthPoint) f) => [
      for (var i = 0; i < data.length; i++)
        FlSpot(i.toDouble(), f(data[i]) / 1e6),
    ];
    LineChartBarData line(Color c, List<FlSpot> s, {bool fill = false}) =>
        LineChartBarData(
          spots: s,
          isCurved: true,
          color: c,
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(show: fill, color: c.al(0.1)),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _Legend(AppColors.xpGreen, 'Income'),
              _Legend(AppColors.primary, 'Laba Bersih'),
              _Legend(AppColors.warning, 'Investasi'),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 200,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: 5,
                minY: bottom,
                maxY: top,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: interval,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: AppColors.cardBorder, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      interval: interval,
                      getTitlesWidget: (v, _) => Text(
                        '${v.toInt()}Jt',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 1,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i < 0 || i >= data.length)
                          return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            Dates.format(data[i].month, 'MMM'),
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => const Color(0xE62A2238),
                    getTooltipItems: (items) => [
                      for (final s in items)
                        LineTooltipItem(
                          'Rp ${s.y.toStringAsFixed(1)}Jt',
                          TextStyle(
                            color: s.bar.color,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  line(AppColors.xpGreen, spots((p) => p.income), fill: true),
                  line(AppColors.primary, spots((p) => p.netProfit)),
                  line(AppColors.warning, spots((p) => p.investment)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  const _Legend(this.color, this.label);
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}
