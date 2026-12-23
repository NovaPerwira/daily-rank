import 'package:flutter/material.dart';

import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import 'journey.dart';
import 'journey_data.dart';

/// Dark "Budget Detail" page: remaining amount, spent / balance split, daily allowance and the category's transactions.
class BudgetDetailScreen extends StatelessWidget {
  final JourneyData d;
  final String category;
  final double limit;
  const BudgetDetailScreen({
    super.key,
    required this.d,
    required this.category,
    required this.limit,
  });

  static const _bg = Color(0xFF14152A);
  static const _green = Color(0xFF3DD598);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final spent = categorySpent(d.txs, category);
    final left = (limit - spent).clamp(0, double.infinity).toDouble();
    final daysLeft = DateTime(now.year, now.month + 1, 0).day - now.day + 1;
    final perDay = daysLeft > 0 ? left / daysLeft : 0.0;
    final progress = limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;
    final txs =
        d.txs
            .where(
              (t) =>
                  t.type == 'expense' &&
                  (t.category ?? '').toLowerCase() == category.toLowerCase() &&
                  t.date.year == now.year &&
                  t.date.month == now.month,
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return Scaffold(
      backgroundColor: _bg,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    'Anggaran $category',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Rp ${idrGroup(left)}',
            style: const TextStyle(
              color: _green,
              fontSize: 34,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Text(
            'tersisa dari anggaran',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.al(0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(child: _cell('Rp ${idrGroup(spent)}', 'TERPAKAI')),
                  Container(width: 1, height: 32, color: Colors.white24),
                  Expanded(child: _cell('Rp ${idrGroup(limit)}', 'ANGGARAN')),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: Colors.white.al(0.12),
                color: progress >= 1 ? AppColors.danger : _green,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Kamu bisa belanja Rp ${idrGroup(perDay)} per hari ($daysLeft hari lagi)',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Transaksi',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: txs.isEmpty
                        ? Center(
                            child: Text(
                              'Belum ada pengeluaran bulan ini.',
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 13,
                              ),
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.only(bottom: 24),
                            children: [
                              for (final t in txs)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.card,
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: softShadow(),
                                  ),
                                  child: Row(
                                    children: [
                                      IconBadge(
                                        Icons.north_east_rounded,
                                        color: AppColors.danger,
                                        size: 42,
                                        radius: 12,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              t.displayNote.isEmpty
                                                  ? category
                                                  : t.displayNote,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: AppColors.textPrimary,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            Text(
                                              Dates.id(t.date, 'dd MMM yyyy'),
                                              style: TextStyle(
                                                color: AppColors.textMuted,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        '-Rp ${idrGroup(t.amount)}',
                                        style: TextStyle(
                                          color: AppColors.danger,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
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
            ),
          ),
        ],
      ),
    );
  }

  Widget _cell(String value, String label) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        label,
        style: const TextStyle(
          color: Colors.white54,
          fontSize: 10,
          letterSpacing: 0.8,
        ),
      ),
    ],
  );
}
