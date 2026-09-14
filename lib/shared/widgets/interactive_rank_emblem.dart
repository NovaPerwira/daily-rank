import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Shared, resolution-independent artwork and interaction for rank badges.
class InteractiveRankEmblem extends StatefulWidget {
  final double size;
  final Color color;
  final IconData icon;
  final String name;
  final String summary;
  final String target;
  final double progress;
  final bool animated;

  const InteractiveRankEmblem({
    super.key,
    required this.size,
    required this.color,
    required this.icon,
    required this.name,
    required this.summary,
    required this.target,
    required this.progress,
    required this.animated,
  });

  @override
  State<InteractiveRankEmblem> createState() => _InteractiveRankEmblemState();
}

class _InteractiveRankEmblemState extends State<InteractiveRankEmblem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  bool _highlighted = false;
  bool _pressed = false;

  void _syncAnimation() {
    if (widget.animated && !MediaQuery.disableAnimationsOf(context)) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant InteractiveRankEmblem oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _showDetails() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(widget.icon, size: 56, color: widget.color),
              const SizedBox(height: 16),
              Text(
                widget.name,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(widget.summary, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              LinearProgressIndicator(
                value: widget.progress.clamp(0.0, 1.0),
                color: widget.color,
                minHeight: 8,
                borderRadius: BorderRadius.circular(8),
                semanticsLabel: 'Progress to next rank',
              ),
              const SizedBox(height: 12),
              Text(widget.target, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Continue leveling up'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: '${widget.name}. ${widget.summary}. ${widget.target}',
      child: Tooltip(
        message: 'View ${widget.name} progress',
        child: Material(
          type: MaterialType.transparency,
          child: InkResponse(
            onTap: _showDetails,
            onHover: (value) => setState(() => _highlighted = value),
            onFocusChange: (value) => setState(() => _highlighted = value),
            onHighlightChanged: (value) => setState(() => _pressed = value),
            containedInkWell: true,
            customBorder: const CircleBorder(),
            child: AnimatedScale(
              scale: _pressed ? 0.94 : (_highlighted ? 1.06 : 1),
              duration: reducedMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (context, child) => CustomPaint(
                  painter: _EmblemPainter(
                    widget.color,
                    widget.progress,
                    _pulse.value,
                    _highlighted,
                  ),
                  child: child,
                ),
                child: SizedBox.square(
                  dimension: widget.size,
                  child: Center(
                    child: Icon(
                      widget.icon,
                      size: widget.size * 0.40,
                      color: widget.color,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmblemPainter extends CustomPainter {
  final Color color;
  final double progress;
  final double pulse;
  final bool highlighted;
  _EmblemPainter(this.color, this.progress, this.pulse, this.highlighted);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * 0.40;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: 0.18 + pulse * 0.12)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 + pulse * 4),
    );
    final shield = Path();
    for (var i = 0; i < 6; i++) {
      final angle = math.pi / 3 * i - math.pi / 2;
      final point = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      if (i == 0) {
        shield.moveTo(point.dx, point.dy);
      } else {
        shield.lineTo(point.dx, point.dy);
      }
    }
    shield.close();
    canvas.drawPath(
      shield,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xFF141824), color, 0.4)!,
            const Color(0xFF141824),
          ],
        ).createShader(bounds),
    );
    canvas.drawPath(
      shield,
      Paint()
        ..color = color.withValues(alpha: highlighted ? 1 : 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final ring = Rect.fromCircle(
      center: center,
      radius: size.shortestSide * 0.46,
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      ring,
      0,
      math.pi * 2,
      false,
      stroke..color = color.withValues(alpha: 0.12),
    );
    canvas.drawArc(
      ring,
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      stroke..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _EmblemPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.progress != progress ||
      oldDelegate.pulse != pulse ||
      oldDelegate.highlighted != highlighted;
}
