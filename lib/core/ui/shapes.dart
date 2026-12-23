import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Asymmetric "leaf" corners: big on top-start/bottom-end, small on the other two.
BorderRadius leafRadius({double big = 28, double small = 10}) =>
    BorderRadius.circular(math.min(big, 18).toDouble());

const StadiumBorder pillShape = StadiumBorder();

/// Sheet whose top edge is a soft arch, rising from the rounded corners to the centre.
class ArchTopBorder extends ShapeBorder {
  final double rise;
  final double corner;
  const ArchTopBorder({this.rise = 26, this.corner = 34});

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final r = rise;
    final c = math.min(corner, rect.width / 4);
    final w = rect.width;
    final h = rect.height;
    final path = Path()
      ..moveTo(0, r + c)
      ..quadraticBezierTo(0, r, c, r * 0.82)
      ..cubicTo(w * 0.32, 0, w * 0.68, 0, w - c, r * 0.82)
      ..quadraticBezierTo(w, r, w, r + c)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    return path.shift(rect.topLeft);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}

/// Rounded bar with a circular notch cut into the top centre (for a docked round button).
class NotchedBarBorder extends ShapeBorder {
  final double corner;
  final double notchRadius;
  final double notchDepth;

  /// Optional gradient outline drawn along the whole shape.
  final Gradient? borderGradient;
  final double borderWidth;
  const NotchedBarBorder({
    this.corner = 30,
    this.notchRadius = 36,
    this.notchDepth = 30,
    this.borderGradient,
    this.borderWidth = 1.3,
  });

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final bar = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(corner)));
    final cy = rect.top + notchDepth - notchRadius;
    final notch = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(rect.center.dx, cy),
          radius: notchRadius,
        ),
      );
    return Path.combine(PathOperation.difference, bar, notch);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final g = borderGradient;
    if (g == null) return;
    canvas.drawPath(
      getOuterPath(rect),
      Paint()
        ..shader = g.createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );
  }

  @override
  ShapeBorder scale(double t) => this;
}

/// Shared gradients so every surface uses the same mint light direction.
/// Soft diffused card shadow (Finology style).
/// Figma "Card / 1": a very wide, faint indigo shadow. Dark mode stays flat.
List<BoxShadow> softShadow() => AppColors.palette.isDark
    ? const []
    // Two layers like the design: a tight contact shadow and a soft ambient one, both neutral.
    : const [
        BoxShadow(
          color: Color(0x0A14171F),
          blurRadius: 2,
          offset: Offset(0, 1),
        ),
        BoxShadow(
          color: Color(0x0D14171F),
          blurRadius: 18,
          offset: Offset(0, 6),
        ),
      ];

class Gradients {
  Gradients._();

  /// Mint button / active fill.
  static LinearGradient get primary => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.primaryLight, AppColors.primary, AppColors.primaryDark],
  );

  /// Soft card fill: plain card fading into a faint mint tint.
  static LinearGradient get card => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.card, AppColors.card],
  );

  /// Content sheet / page background.
  static LinearGradient get sheet => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.background, AppColors.background],
  );

  /// Accent text (big balance, highlighted titles).
  static const LinearGradient accentText = LinearGradient(
    colors: [Colors.white, Colors.white],
  );

  /// Tinted fill for an accent colour (icon badges, chips).
  static LinearGradient tint(Color color) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [color.al(0.10), color.al(0.10)],
  );

  /// Ring stroke for outlined circles.
  static SweepGradient ring([Color? color]) {
    final c = color ?? AppColors.primary;
    return SweepGradient(colors: [c, c.al(0.15), c.al(0.6), c]);
  }
}

/// Gradient outline, the main "border" motif of the redesign.
class GradientBorderBox extends StatelessWidget {
  final Widget child;
  final BorderRadius radius;
  final double width;
  final List<Color>? colors;
  final Color? fill;
  const GradientBorderBox({
    super.key,
    required this.child,
    required this.radius,
    this.width = 1.2,
    this.colors,
    this.fill,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill ?? AppColors.card,
        borderRadius: radius,
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: child,
    );
  }
}
