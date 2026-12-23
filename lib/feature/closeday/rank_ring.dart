import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/ui/components.dart';

/// A ring of rank progress around an avatar: a thin track and a gold arc that starts at the top and runs clockwise.
class RankRing extends StatelessWidget {
  /// 0..1 share of the way to the next rank.
  final double progress;
  final Widget child;
  final double size;
  final double stroke;

  /// Ring colours; the defaults suit a light surface.
  final Color? trackColor;
  final Color? arcColor;
  const RankRing({
    super.key,
    required this.progress,
    required this.child,
    this.size = 52,
    this.stroke = 3,
    this.trackColor,
    this.arcColor,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(
      painter: _RingPainter(
        progress.isNaN ? 0 : progress.clamp(0.0, 1.0),
        stroke,
        arcColor ?? AppColors.gold,
        trackColor ?? AppColors.cardBorder,
      ),
      child: Padding(
        padding: EdgeInsets.all(stroke + 2),
        child: ClipOval(child: child),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  final double progress;
  final double stroke;
  final Color arc;
  final Color track;
  const _RingPainter(this.progress, this.stroke, this.arc, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    final rect =
        Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, base..color = track);
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        base..color = arc,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.arc != arc ||
      old.track != track ||
      old.stroke != stroke;
}
