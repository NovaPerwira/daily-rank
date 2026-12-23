import 'package:flutter/material.dart';

import '../../core/model/models.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import 'import_engine.dart';

/// Today / this week / this month spending plus a 7-day bar strip, from individual transactions.
class DailyExpenseCard extends StatelessWidget {
  final List<TransactionModel> transactions;
  const DailyExpenseCard({super.key, required this.transactions});

  @override
  Widget build(BuildContext context) {
    final today = Dates.today();
    final days = {
      for (final d in ImportEngine.dailyExpenses(transactions)) d.date: d,
    };
    final week = Dates.addDays(today, -(today.weekday - 1));
    final todayTotal = days[today]?.expense ?? 0.0;
    var weekTotal = 0.0, monthTotal = 0.0;
    for (final d in days.values) {
      if (!d.date.isBefore(week) && !d.date.isAfter(today))
        weekTotal += d.expense;
      if (d.date.year == today.year &&
          d.date.month == today.month &&
          !d.date.isAfter(today))
        monthTotal += d.expense;
    }
    final last7 = [for (var i = 6; i >= 0; i--) Dates.addDays(today, -i)];
    var max = 1.0;
    for (final d in last7) {
      final v = days[d]?.expense ?? 0.0;
      if (v > max) max = v;
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pengeluaran harian',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _Value('Hari ini', todayTotal)),
              Expanded(child: _Value('Minggu ini', weekTotal)),
              Expanded(child: _Value('Bulan ini', monthTotal)),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 70,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in last7)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            height: (44 * (days[d]?.expense ?? 0.0) / max)
                                .clamp(2.0, 44.0),
                            decoration: BoxDecoration(
                              color: d == today
                                  ? AppColors.primary
                                  : AppColors.primary.al(0.35),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(5),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            Dates.id(d, 'EEE').substring(0, 3),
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
          ),
        ],
      ),
    );
  }
}

class _Value extends StatelessWidget {
  final String label;
  final double v;
  const _Value(this.label, this.v);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        formatIdrCompact(v),
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      Text(label, style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
    ],
  );
}
