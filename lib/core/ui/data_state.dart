import 'package:flutter/material.dart';

import 'components.dart';

/// "Tercatat": a figure built only from recorded rows (solid style).
/// `ux/navigation-and-screens.md` §1.2: facts and estimates must look different, and never by colour alone.
class RecordedChip extends StatelessWidget {
  const RecordedChip({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.fill,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      'Tercatat',
      style: TextStyle(
        color: AppColors.textSecondary,
        fontSize: 10,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// "Perkiraan": derived from assumptions (dashed style). Tapping a figure that carries it should open the assumptions.
class EstimateChip extends StatelessWidget {
  const EstimateChip({super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DashedPillPainter(AppColors.warning),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      child: Text(
        'Perkiraan',
        style: TextStyle(
          color: AppColors.warning,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _DashedPillPainter extends CustomPainter {
  final Color color;
  const _DashedPillPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
        d += 7; // 4 drawn, 3 gap
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPillPainter old) => old.color != color;
}
