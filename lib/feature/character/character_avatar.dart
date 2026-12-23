import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'character.dart';

/// Vector character portrait. The face, hair and outfit follow [config]; [risk] sets the mood:
/// calm and smiling when safe, worried when cautious, and stern (angry brows, glowing eyes,
/// scar and dark armour) in the danger zone.
class CharacterAvatar extends StatefulWidget {
  final CharacterConfig config;
  final RiskLevel risk;
  final double size;
  final bool animated;
  const CharacterAvatar({
    super.key,
    required this.config,
    required this.risk,
    this.size = 64,
    this.animated = true,
  });

  @override
  State<CharacterAvatar> createState() => _CharacterAvatarState();
}

class _CharacterAvatarState extends State<CharacterAvatar>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;

  void _sync() {
    final needs = widget.animated && widget.risk == RiskLevel.high;
    if (needs && _c == null) {
      _c = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1100),
      )..repeat(reverse: true);
    } else if (!needs && _c != null) {
      _c!.dispose();
      _c = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant CharacterAvatar old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    Widget paint(double pulse) =>
        CustomPaint(painter: _AvatarPainter(widget.config, widget.risk, pulse));
    return ClipOval(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: c == null
            ? paint(0)
            : AnimatedBuilder(animation: c, builder: (_, __) => paint(c.value)),
      ),
    );
  }
}

Color _shade(Color c, double f) => Color.lerp(c, Colors.black, f)!;
Color _tint(Color c, double f) => Color.lerp(c, Colors.white, f)!;
double _rad(double deg) => deg * math.pi / 180;

class _AvatarPainter extends CustomPainter {
  final CharacterConfig c;
  final RiskLevel risk;
  final double pulse;
  _AvatarPainter(this.c, this.risk, this.pulse);

  late Canvas cv;
  late Size sz;

  Offset p(double x, double y) => Offset(x * sz.width, y * sz.height);
  Size s(double w, double h) => Size(w * sz.width, h * sz.height);
  Rect rect(double x, double y, double w, double h) => p(x, y) & s(w, h);

  Path path(List<(double, double)> pts) {
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final (x, y) = pts[i];
      if (i == 0) {
        path.moveTo(x * sz.width, y * sz.height);
      } else {
        path.lineTo(x * sz.width, y * sz.height);
      }
    }
    return path..close();
  }

  Paint fill(Color color) => Paint()..color = color;
  Paint stroke(Color color, double w) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    cv = canvas;
    sz = size;
    final w = size.width;
    final female = c.gender == Gender.female;
    final fierce = risk == RiskLevel.high;
    final skin = c.skinColor;
    final hair = c.hairColor;
    final outfit = fierce ? _shade(c.outfitColor, 0.45) : c.outfitColor;

    // Background
    final bounds = Offset.zero & size;
    final bg = switch (risk) {
      RiskLevel.low => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFE6F7EE), Color(0xFFC3EAD3)],
      ).createShader(bounds),
      RiskLevel.medium => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFF1D6), Color(0xFFFFD99A)],
      ).createShader(bounds),
      RiskLevel.high => const RadialGradient(
        center: Alignment(0, -0.1),
        radius: 0.75,
        colors: [Color(0xFF7A1020), Color(0xFF2A0710), Color(0xFF12030A)],
      ).createShader(bounds),
    };
    canvas.drawRect(bounds, Paint()..shader = bg);

    // Long hair behind the head
    if (female) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect(0.25, 0.24, 0.5, 0.56),
          Radius.circular(w * 0.2),
        ),
        fill(hair),
      );
    }

    // Body / outfit
    canvas.drawOval(rect(0.1, 0.74, 0.8, 0.6), fill(outfit));
    if (fierce) {
      // Armoured shoulders
      const armor = Color(0xFF3A3A44);
      canvas.drawOval(rect(0.08, 0.76, 0.3, 0.2), fill(armor));
      canvas.drawOval(rect(0.62, 0.76, 0.3, 0.2), fill(armor));
    } else {
      // Collar
      canvas.drawPath(
        path([(0.40, 0.74), (0.5, 0.84), (0.60, 0.74)]),
        fill(_tint(outfit, 0.35)),
      );
    }

    // Neck and ears
    canvas.drawRect(rect(0.44, 0.58, 0.12, 0.17), fill(_shade(skin, 0.12)));
    canvas.drawCircle(p(0.295, 0.45), w * 0.045, fill(skin));
    canvas.drawCircle(p(0.705, 0.45), w * 0.045, fill(skin));
    if (female && !fierce) {
      canvas.drawCircle(
        p(0.295, 0.5),
        w * 0.016,
        fill(const Color(0xFFFFC94D)),
      );
      canvas.drawCircle(
        p(0.705, 0.5),
        w * 0.016,
        fill(const Color(0xFFFFC94D)),
      );
    }

    // Head
    canvas.drawOval(rect(0.3, 0.2, 0.4, 0.45), fill(skin));

    // Hair on top
    canvas.drawArc(
      rect(0.28, 0.16, 0.44, 0.30),
      _rad(180),
      _rad(180),
      true,
      fill(hair),
    );
    if (female) {
      // Side-swept fringe
      canvas.drawPath(
        path([(0.30, 0.31), (0.52, 0.26), (0.36, 0.40)]),
        fill(hair),
      );
    } else if (fierce) {
      // Spiky hair
      canvas.drawPath(
        path([
          (0.30, 0.26),
          (0.34, 0.09),
          (0.42, 0.2),
          (0.47, 0.06),
          (0.54, 0.19),
          (0.61, 0.08),
          (0.66, 0.22),
          (0.71, 0.27),
        ]),
        fill(hair),
      );
    } else {
      canvas.drawPath(
        path([(0.42, 0.2), (0.62, 0.21), (0.68, 0.33)]),
        fill(hair),
      );
    }

    _drawFace();
    _drawAccessory(c.accessory, fierce);
  }

  void _drawFace() {
    final w = sz.width;
    final female = c.gender == Gender.female;
    const ink = Color(0xFF2A1E2E);
    final st = w * 0.022;
    const ex = [0.42, 0.58];
    const ey = 0.44;

    switch (risk) {
      case RiskLevel.low:
        // Happy brows + smiling eyes
        for (final x in ex) {
          cv.drawArc(
            rect(x - 0.045, 0.36, 0.09, 0.05),
            _rad(200),
            _rad(140),
            false,
            stroke(ink, st * 0.8),
          );
          cv.drawArc(
            rect(x - 0.035, ey - 0.015, 0.07, 0.05),
            _rad(200),
            _rad(140),
            false,
            stroke(ink, st),
          );
        }
        cv.drawArc(
          rect(0.44, 0.48, 0.12, 0.08),
          _rad(20),
          _rad(140),
          false,
          stroke(const Color(0xFFB4424F), st),
        );
        cv.drawCircle(
          p(0.37, 0.5),
          w * 0.03,
          fill(const Color(0xFFFF8FA3).withValues(alpha: 0.45)),
        );
        cv.drawCircle(
          p(0.63, 0.5),
          w * 0.03,
          fill(const Color(0xFFFF8FA3).withValues(alpha: 0.45)),
        );
      case RiskLevel.medium:
        // Worried brows, round eyes, flat mouth, sweat drop
        cv.drawLine(p(0.38, 0.375), p(0.46, 0.36), stroke(ink, st));
        cv.drawLine(p(0.54, 0.36), p(0.62, 0.375), stroke(ink, st));
        for (final x in ex) {
          cv.drawCircle(p(x, ey), w * 0.03, fill(Colors.white));
          cv.drawCircle(p(x, ey + 0.005), w * 0.018, fill(ink));
        }
        cv.drawLine(
          p(0.45, 0.54),
          p(0.55, 0.535),
          stroke(const Color(0xFFB4424F), st),
        );
        cv.drawPath(
          path([(0.70, 0.30), (0.67, 0.37), (0.73, 0.37)]),
          fill(const Color(0xFF7CC8FF)),
        );
        cv.drawCircle(p(0.70, 0.375), w * 0.03, fill(const Color(0xFF7CC8FF)));
      case RiskLevel.high:
        // Angry slanted brows, glowing red eyes, gritted teeth, scar
        cv.drawLine(p(0.36, 0.355), p(0.47, 0.40), stroke(ink, st * 1.6));
        cv.drawLine(p(0.53, 0.40), p(0.64, 0.355), stroke(ink, st * 1.6));
        for (final x in ex) {
          cv.drawCircle(
            p(x, ey + 0.005),
            w * 0.045,
            fill(const Color(0xFFFF3B30).withValues(alpha: 0.35 + 0.3 * pulse)),
          );
          cv.drawPath(
            path([
              (x - 0.04, ey - 0.005),
              (x + 0.04, ey - 0.005),
              (x + 0.03, ey + 0.025),
              (x - 0.03, ey + 0.025),
            ]),
            fill(const Color(0xFFFF2D20)),
          );
          cv.drawCircle(
            p(x, ey + 0.01),
            w * 0.008,
            fill(const Color(0xFFFFE066)),
          );
        }
        cv.drawRRect(
          RRect.fromRectAndRadius(
            rect(0.43, 0.515, 0.14, 0.05),
            Radius.circular(w * 0.01),
          ),
          fill(Colors.white),
        );
        cv.drawRect(rect(0.43, 0.515, 0.14, 0.05), stroke(ink, st * 0.6));
        for (var i = 1; i <= 3; i++) {
          cv.drawLine(
            p(0.43 + 0.035 * i, 0.515),
            p(0.43 + 0.035 * i, 0.565),
            stroke(ink, st * 0.5),
          );
        }
        cv.drawLine(
          p(0.555, 0.37),
          p(0.63, 0.50),
          stroke(const Color(0xFF9E2B3A), st * 0.8),
        );
        cv.drawLine(
          p(0.575, 0.42),
          p(0.61, 0.41),
          stroke(const Color(0xFF9E2B3A), st * 0.6),
        );
    }
    if (female && risk != RiskLevel.high) {
      // Lashes
      for (final x in ex) {
        cv.drawLine(
          p(x + 0.03, ey - 0.03),
          p(x + 0.05, ey - 0.045),
          stroke(ink, st * 0.6),
        );
      }
    }
  }

  void _drawAccessory(Accessory a, bool fierce) {
    final w = sz.width;
    switch (a) {
      case Accessory.none:
        break;
      case Accessory.glasses:
        final frame = fierce
            ? const Color(0xFF111111)
            : const Color(0xFF3B2A5A);
        final s = stroke(frame, w * 0.018);
        if (fierce) {
          final lens = fill(const Color(0xFF111111).withValues(alpha: 0.85));
          cv.drawRRect(
            RRect.fromRectAndRadius(
              rect(0.355, 0.415, 0.13, 0.065),
              Radius.circular(w * 0.02),
            ),
            lens,
          );
          cv.drawRRect(
            RRect.fromRectAndRadius(
              rect(0.515, 0.415, 0.13, 0.065),
              Radius.circular(w * 0.02),
            ),
            lens,
          );
        } else {
          cv.drawCircle(p(0.42, 0.445), w * 0.055, s);
          cv.drawCircle(p(0.58, 0.445), w * 0.055, s);
        }
        cv.drawLine(p(0.475, 0.44), p(0.525, 0.44), stroke(frame, w * 0.018));
      case Accessory.headband:
        final band = fierce ? const Color(0xFFB91C1C) : const Color(0xFFE5484D);
        cv.drawRect(
          Rect.fromLTWH(
            w * 0.29,
            sz.height * 0.285,
            0.42 * w,
            0.05 * sz.height,
          ),
          fill(band),
        );
        cv.drawPath(
          path([(0.70, 0.29), (0.82, 0.27), (0.78, 0.34)]),
          fill(band),
        );
        cv.drawPath(
          path([(0.70, 0.32), (0.84, 0.37), (0.76, 0.40)]),
          fill(band),
        );
      case Accessory.crown:
        const gold = Color(0xFFFFC83D);
        cv.drawPath(
          path([
            (0.36, 0.2),
            (0.36, 0.08),
            (0.43, 0.14),
            (0.5, 0.05),
            (0.57, 0.14),
            (0.64, 0.08),
            (0.64, 0.2),
          ]),
          fill(gold),
        );
        cv.drawCircle(p(0.5, 0.15), w * 0.02, fill(const Color(0xFFE5484D)));
      case Accessory.wizardHat:
        final hat = fierce ? const Color(0xFF1E1328) : const Color(0xFF4A2F86);
        cv.drawPath(
          path([(0.30, 0.24), (0.70, 0.24), (0.62, 0.0), (0.50, -0.02)]),
          fill(hat),
        );
        cv.drawOval(rect(0.22, 0.20, 0.56, 0.08), fill(_tint(hat, 0.15)));
        cv.drawCircle(p(0.52, 0.13), w * 0.022, fill(const Color(0xFFFFD54F)));
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarPainter old) =>
      old.c != c || old.risk != risk || old.pulse != pulse;
}
