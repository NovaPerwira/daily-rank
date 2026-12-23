import 'package:flutter/material.dart';

import '../../core/ui/components.dart';
import 'close_day_logic.dart';

const _dayLetters = ['S', 'S', 'R', 'K', 'J', 'S', 'M'];
const _dayNames = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];

/// Seven dots for the current week (Monday to Sunday): closed days are green with a check,
/// today is ringed, missed and future days are empty. Meaning is carried by the icon and the
/// spoken summary too, not by colour alone.
class WeekStrip extends StatelessWidget {
  final WeekProgress week;

  /// Draw for the blue hero background instead of a card.
  final bool onDark;
  const WeekStrip({super.key, required this.week, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final muted = onDark ? Colors.white.al(0.7) : AppColors.textMuted;
    return Semantics(
      container: true,
      label:
          'Minggu ini: ${week.closed} dari 7 hari tertutup, tujuan ${week.goal} hari',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < week.days.length; i++)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _dot(week.days[i].mark),
                const SizedBox(height: 4),
                Text(
                  _dayLetters[i],
                  key: ValueKey('week-day-${_dayNames[i]}'),
                  style: TextStyle(
                    color: muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _dot(DayMark m) {
    const size = 28.0;
    switch (m) {
      case DayMark.closed:
        return Container(
          key: const ValueKey('week-dot-closed'),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.xpGreen,
          ),
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 16),
        );
      case DayMark.today:
        return Container(
          key: const ValueKey('week-dot-today'),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: onDark ? Colors.white : AppColors.primary,
              width: 2,
            ),
          ),
          child: Center(
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: onDark ? Colors.white : AppColors.primary,
              ),
            ),
          ),
        );
      case DayMark.missed:
        return Container(
          key: const ValueKey('week-dot-missed'),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: onDark ? Colors.white.al(0.4) : AppColors.cardBorder,
              width: 2,
            ),
          ),
        );
      case DayMark.future:
        return Container(
          key: const ValueKey('week-dot-future'),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: onDark ? Colors.white.al(0.12) : AppColors.fill,
          ),
        );
    }
  }
}
