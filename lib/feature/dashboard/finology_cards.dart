import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/model/models.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../journey/journey.dart';
import '../journey/journey_data.dart';

const _palette = [
  Color(0xFF2F4FD1),
  Color(0xFF3DD598),
  Color(0xFFFFA62B),
  Color(0xFF8E5CF7),
  Color(0xFFEF4B4B),
  Color(0xFF14B8D4),
];

/// "Anggaran Bulanan": horizontal budget cards with a progress bar (Finology style).
class MonthlyBudgetsRow extends StatelessWidget {
  final JourneyData d;
  final VoidCallback onTap;
  const MonthlyBudgetsRow({super.key, required this.d, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final budgets = d.state.budgets;
    if (budgets.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 132,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        scrollDirection: Axis.horizontal,
        itemCount: budgets.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final b = budgets[i];
          final spent = categorySpent(d.txs, b.category);
          final left = (b.limit - spent).clamp(0, double.infinity).toDouble();
          final color = _palette[(i + 1) % _palette.length];
          return Pressable(
            onTap: onTap,
            child: Container(
              width: 220,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                boxShadow: softShadow(),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color.al(0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.pie_chart_rounded,
                          color: color,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              'Rp ${idrGroup(b.limit)}/bulan',
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    'Rp ${idrGroup(left)}',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'tersisa dari Rp ${idrGroup(b.limit)}',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 10),
                  ),
                  const SizedBox(height: 6),
                  AppProgressBar(
                    progress: b.limit > 0 ? spent / b.limit : 0,
                    height: 6,
                    color: color,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// "Pengeluaran Bulan Ini": donut of this month's expenses by category with legend chips.
class SpendingDonutCard extends StatefulWidget {
  final List<TransactionModel> transactions;
  const SpendingDonutCard({super.key, required this.transactions});

  @override
  State<SpendingDonutCard> createState() => _SpendingDonutCardState();
}

class _SpendingDonutCardState extends State<SpendingDonutCard> {
  int _touched = -1;

  @override
  Widget build(BuildContext context) {
    final transactions = widget.transactions;
    final now = DateTime.now();
    final byCat = <String, double>{};
    for (final t in transactions) {
      if (t.type != 'expense' || t.isTransfer || t.isRefund) continue;
      if (t.date.year != now.year || t.date.month != now.month) continue;
      final c = t.category ?? 'Lainnya';
      byCat[c] = (byCat[c] ?? 0) + t.amount;
    }
    if (byCat.isEmpty) return const SizedBox.shrink();
    final entries = byCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = entries.take(5).toList();
    final rest = entries.skip(5).fold<double>(0, (s, e) => s + e.value);
    if (rest > 0) top.add(MapEntry('Lainnya', rest));
    final total = byCat.values.fold<double>(0, (a, b) => a + b);
    final count = transactions
        .where(
          (t) =>
              t.type == 'expense' &&
              t.date.year == now.year &&
              t.date.month == now.month,
        )
        .length;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: softShadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pengeluaran Bulan Ini',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 180,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    centerSpaceRadius: 62,
                    sectionsSpace: 3,
                    startDegreeOffset: -90,
                    pieTouchData: PieTouchData(
                      touchCallback: (event, resp) {
                        final i =
                            resp?.touchedSection?.touchedSectionIndex ?? -1;
                        if (!event.isInterestedForInteractions) {
                          if (_touched != -1) setState(() => _touched = -1);
                        } else if (i != _touched) {
                          HapticFeedback.selectionClick();
                          setState(() => _touched = i);
                        }
                      },
                    ),
                    sections: [
                      for (var i = 0; i < top.length; i++)
                        PieChartSectionData(
                          value: top[i].value,
                          color: _palette[i % _palette.length],
                          radius: i == _touched ? 24 : 16,
                          showTitle: false,
                        ),
                    ],
                  ),
                  swapAnimationDuration: const Duration(milliseconds: 250),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatIdrCompact(
                        _touched >= 0 && _touched < top.length
                            ? top[_touched].value
                            : total,
                      ),
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      _touched >= 0 && _touched < top.length
                          ? top[_touched].key
                          : '$count Transaksi',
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < top.length; i++)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _palette[i % _palette.length]),
                  ),
                  child: Text(
                    top[i].key,
                    style: TextStyle(
                      color: _palette[i % _palette.length],
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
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
