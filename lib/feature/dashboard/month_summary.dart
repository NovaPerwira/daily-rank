import 'package:flutter/material.dart';

import '../../core/ui/components.dart';
import '../../core/ui/data_state.dart';
import '../../core/util/format.dart';

/// `(income - expense) / income`; null when income is 0 (unknown, never 0 or infinity: financial-data-model.md §12).
double? monthSavingsRate(double income, double expense) =>
    income > 0 ? (income - expense) / income : null;

/// Short rupiah that does not round away the first decimal: 6.500.000 -> "Rp 6,5 jt" (the shared compact format would say
/// "Rp 7Jt"), 120.000 -> "Rp 120 rb". Whole numbers drop the ",0".
String formatIdrShort(double idr) {
  if (idr < 0) return '-${formatIdrShort(-idr)}';
  String dec(double v) {
    final r = (v * 10).round() / 10;
    return (r == r.truncateToDouble()
            ? r.toStringAsFixed(0)
            : r.toStringAsFixed(1))
        .replaceAll('.', ',');
  }

  if (idr >= 1e9) return 'Rp ${dec(idr / 1e9)} M';
  if (idr >= 999500) return 'Rp ${dec(idr / 1e6)} jt';
  if (idr >= 1000) return 'Rp ${(idr / 1000).round()} rb';
  return 'Rp ${idr.round()}';
}

/// "49,5%" with an Indonesian decimal comma, or "Belum cukup data" when the rate is unknown.
String formatSavingsRate(double? rate) => rate == null
    ? 'Belum cukup data'
    : '${(rate * 100).toStringAsFixed(1).replaceAll('.', ',')}%';

/// "Ringkasan {bulan}": income, expense and savings rate of the month, labelled as recorded facts (UX S-10).
/// The numbers come from the caller; transfers and refunds are already handled by the month summary it passes in.
class MonthSummaryRow extends StatelessWidget {
  final DateTime month;
  final double income;
  final double expense;
  final bool hidden;
  const MonthSummaryRow({
    super.key,
    required this.month,
    required this.income,
    required this.expense,
    this.hidden = false,
  });

  String _money(double v) => hidden ? 'Rp •••' : formatIdrShort(v);

  @override
  Widget build(BuildContext context) {
    final rate = monthSavingsRate(income, expense);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Ringkasan ${Dates.id(month, 'MMMM')}',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const RecordedChip(),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Stat(
                    icon: Icons.south_west_rounded,
                    color: AppColors.xpGreen,
                    label: 'Pemasukan',
                    value: _money(income),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Stat(
                    icon: Icons.north_east_rounded,
                    color: AppColors.danger,
                    label: 'Pengeluaran',
                    value: _money(expense),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Stat(
                    icon: Icons.savings_outlined,
                    color: AppColors.primary,
                    label: 'Menabung',
                    value: hidden && rate != null
                        ? '•••'
                        : formatSavingsRate(rate),
                    small: rate == null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final bool small;
  const _Stat({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.small = false,
  });

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconBadge(icon, color: color, size: 32, iconSize: 16, radius: 10),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: small ? AppColors.textMuted : AppColors.textPrimary,
            fontSize: small ? 11 : 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
