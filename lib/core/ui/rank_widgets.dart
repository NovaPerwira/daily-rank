import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/rank_config.dart';
import 'components.dart';

const List<IconData> rankIcons = [
  Icons.gps_fixed_rounded,
  Icons.shield_rounded,
  Icons.military_tech_rounded,
  Icons.auto_awesome_rounded,
  Icons.local_fire_department_rounded,
  Icons.star_rounded,
  Icons.diamond_rounded,
  Icons.workspace_premium_rounded,
];

/// Shared hexagon emblem with progress ring; tap opens a details sheet.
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
  AnimationController? _pulse;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    if (widget.animated)
      _pulse = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2400),
      )..repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant InteractiveRankEmblem old) {
    super.didUpdateWidget(old);
    if (widget.animated && _pulse == null) {
      _pulse = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2400),
      )..repeat(reverse: true);
    } else if (!widget.animated && _pulse != null) {
      _pulse!.dispose();
      _pulse = null;
    }
  }

  @override
  void dispose() {
    _pulse?.dispose();
    super.dispose();
  }

  void _showDetails() {
    showAppSheet<void>(
      context,
      backgroundColor: AppColors.surface,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, color: widget.color, size: 56),
              const SizedBox(height: 16),
              Text(
                widget.name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.summary,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              AppProgressBar(
                progress: widget.progress,
                color: widget.color,
                track: AppColors.fill,
                height: 8,
              ),
              const SizedBox(height: 12),
              Text(
                widget.target,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              PrimaryButton(
                'Lanjut naik level',
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    Widget painter(double pulse) => CustomPaint(
      size: Size.square(s),
      painter: _EmblemPainter(
        widget.color,
        widget.progress.clamp(0.0, 1.0),
        pulse,
      ),
    );
    final p = _pulse;
    return Semantics(
      button: true,
      label: '${widget.name}. ${widget.summary}. ${widget.target}',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: _showDetails,
        child: AnimatedScale(
          scale: _pressed ? 0.94 : 1,
          duration: const Duration(milliseconds: 180),
          child: SizedBox(
            width: s,
            height: s,
            child: Stack(
              alignment: Alignment.center,
              children: [
                p == null
                    ? painter(0)
                    : AnimatedBuilder(
                        animation: p,
                        builder: (_, __) => painter(p.value),
                      ),
                ExcludeSemantics(
                  child: Icon(widget.icon, color: widget.color, size: s * 0.40),
                ),
              ],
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
  _EmblemPainter(this.color, this.progress, this.pulse);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * 0.40;
    // Glow
    canvas.drawCircle(
      center,
      radius + 6 + pulse * 4,
      Paint()..color = color.al(0.18 + pulse * 0.12),
    );
    // Hexagon shield
    final shield = Path();
    for (var i = 0; i < 6; i++) {
      final angle = math.pi / 3 * i - math.pi / 2;
      final p = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      if (i == 0) {
        shield.moveTo(p.dx, p.dy);
      } else {
        shield.lineTo(p.dx, p.dy);
      }
    }
    shield.close();
    canvas.drawPath(
      shield,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Color.lerp(const Color(0xFF141824), color, 0.4)!,
            const Color(0xFF141824),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    canvas.drawPath(
      shield,
      Paint()
        ..color = color.al(0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    // Progress ring
    final ringR = size.shortestSide * 0.46;
    final rect = Rect.fromCircle(center: center, radius: ringR);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, stroke..color = color.al(0.12));
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      stroke..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _EmblemPainter old) =>
      old.color != color || old.progress != progress || old.pulse != pulse;
}

enum RankBadgeSize { small, medium, large }

/// XP rank badge for the life-RPG categories.
class RankBadgeWidget extends StatelessWidget {
  final int xp;
  final RankBadgeSize size;
  final bool showLabel;
  final bool animated;
  const RankBadgeWidget({
    super.key,
    required this.xp,
    this.size = RankBadgeSize.medium,
    this.showLabel = true,
    this.animated = false,
  });

  @override
  Widget build(BuildContext context) {
    final rank = RankConfig.getRankInfo(xp);
    final next = RankConfig.getNextRank(xp);
    final badge = InteractiveRankEmblem(
      size: switch (size) {
        RankBadgeSize.small => 48,
        RankBadgeSize.medium => 72,
        RankBadgeSize.large => 100,
      },
      color: rank.color,
      icon: rankIcons[RankConfig.ranks.indexOf(rank)],
      name: rank.name,
      summary: '$xp XP earned',
      target: next == null
          ? 'Rank tertinggi tercapai!'
          : '${RankConfig.getXpToNextRank(xp)} XP to ${next.name}',
      progress: RankConfig.getProgressToNextRank(xp),
      animated: animated,
    );
    if (!showLabel) return badge;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        const SizedBox(height: 6),
        Text(
          rank.name.toUpperCase(),
          style: TextStyle(
            color: rank.color,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            fontSize: switch (size) {
              RankBadgeSize.small => 9,
              RankBadgeSize.medium => 12,
              RankBadgeSize.large => 16,
            },
          ),
        ),
      ],
    );
  }
}

/// XP bar toward the next life-RPG rank.
class AnimatedXpBar extends StatelessWidget {
  final int currentXp;
  final Color? color;
  final double height;
  final bool showPercentage;
  const AnimatedXpBar({
    super.key,
    required this.currentXp,
    this.color,
    this.height = 10,
    this.showPercentage = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.xpGreen;
    final progress = RankConfig.getProgressToNextRank(currentXp);
    final next = RankConfig.getNextRank(currentXp);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '$currentXp XP',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (next != null)
              Text(
                '${RankConfig.getXpToNextRank(currentXp)} XP lagi ke ${next.name}',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
              )
            else
              Text(
                'MAX RANK 👑',
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        AppProgressBar(
          progress: progress.clamp(0.02, 1.0),
          color: c,
          height: height,
          gradient: [c.al(0.8), c],
          glowColor: c.al(0.5),
        ),
        if (showPercentage)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${(progress * 100).toStringAsFixed(1)}%',
              style: TextStyle(
                color: c,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}
