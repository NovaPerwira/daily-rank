import 'package:flutter/material.dart';

import '../../core/ui/components.dart';
import 'journey.dart';

/// Display names and goals of the six freedom stages, from first (Tahu) to last (Bebas).
/// The stage logic itself lives in [roadmap]; this only names them for the map.
const freedomStageNames = <(String, String)>[
  ('Tahu', 'Gambaran uangmu lengkap'),
  ('Stabil', 'Anggaran terjaga'),
  ('Aman', 'Dana darurat 3 bulan'),
  ('Bertumbuh', 'Mulai berinvestasi'),
  ('Mandiri', 'Kekayaan 25% dari target'),
  ('Bebas', 'Penghasilan pasif menutup kebutuhan'),
];

const _stageIcons = [
  Icons.visibility_outlined,
  Icons.balance_outlined,
  Icons.shield_outlined,
  Icons.bar_chart_rounded,
  Icons.account_balance_wallet_outlined,
  Icons.workspace_premium_outlined,
];

// Centre of each node as a fraction of the map's width, and its y in logical pixels (first stage at the bottom).
const _xs = [0.23, 0.70, 0.29, 0.69, 0.33, 0.60];
const _ys = [555.0, 470.0, 360.0, 250.0, 140.0, 40.0];
const _mapHeight = 600.0;
const _labelWidth = 150.0;

/// The winding road of the six stages: done stages are green with a check, the stage being worked on
/// is a large blue circle, the stages ahead are grey.
class FreedomMap extends StatelessWidget {
  final List<Phase> phases;
  const FreedomMap(this.phases, {super.key});

  /// 0-based index of the stage being worked on (the first one not done).
  static int currentIndex(List<Phase> phases) {
    final i = phases.indexWhere((p) => !p.done);
    return i < 0 ? phases.length - 1 : i;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth;
      final cur = currentIndex(phases);
      final pts = [for (var i = 0; i < 6; i++) Offset(_xs[i] * w, _ys[i])];
      return SizedBox(
        height: _mapHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _RoadPainter(
                  pts,
                  cur,
                  AppColors.primary,
                  AppColors.fill,
                ),
              ),
            ),
            for (var i = 0; i < 5; i++)
              _reward(
                Offset.lerp(pts[i], pts[i + 1], 0.5)!,
                i.isEven
                    ? Icons.star_outline_rounded
                    : Icons.card_giftcard_rounded,
              ),
            for (var i = 0; i < 6; i++) _node(i, pts[i], cur, w),
          ],
        ),
      );
    },
  );

  Widget _reward(Offset c, IconData icon) => Positioned(
    left: c.dx - 15,
    top: c.dy - 15,
    child: Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: AppColors.gold.al(0.16),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 16, color: AppColors.gold),
    ),
  );

  Widget _node(int i, Offset c, int cur, double w) {
    // A stage counts as reached only when every stage before it is; later ones stay locked.
    final done = i < cur;
    final isCur = i == cur && !done;
    final r = isCur ? 40.0 : 30.0;
    final fill = done
        ? AppColors.xpGreen
        : (isCur ? AppColors.primary : AppColors.fill);
    final fg = (done || isCur) ? Colors.white : AppColors.textMuted;
    final labelLeft = c.dx > w / 2;
    final (name, sub) = freedomStageNames[i];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: c.dx - r,
          top: c.dy - r,
          child: Container(
            key: ValueKey('stage-${i + 1}'),
            width: r * 2,
            height: r * 2,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              boxShadow: isCur
                  ? [
                      BoxShadow(
                        color: fill.al(0.35),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              done ? Icons.check_rounded : _stageIcons[i],
              color: fg,
              size: isCur ? 30 : 26,
            ),
          ),
        ),
        Positioned(
          left: labelLeft ? c.dx - r - 12 - _labelWidth : c.dx + r + 12,
          top: c.dy - 20,
          width: _labelWidth,
          child: Column(
            crossAxisAlignment: labelLeft
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  color: (done || isCur)
                      ? AppColors.textPrimary
                      : AppColors.textMuted,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                sub,
                textAlign: labelLeft ? TextAlign.right : TextAlign.left,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RoadPainter extends CustomPainter {
  final List<Offset> pts;
  final int cur;
  final Color lit;
  final Color dim;
  const _RoadPainter(this.pts, this.cur, this.lit, this.dim);

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final mid = (a.dy + b.dy) / 2;
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx, mid, b.dx, mid, b.dx, b.dy);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..color = i < cur ? lit : dim,
      );
    }
  }

  @override
  bool shouldRepaint(_RoadPainter old) =>
      old.cur != cur || old.lit != lit || old.dim != dim;
}
