import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/app_colors.dart';
import '../../feature/closeday/calm_mode.dart';
import 'components.dart';

/// Text for sharing an unlocked achievement. Names and amounts are never included, only the badge.
String achievementShareText(String emoji, String title, String description) =>
    '$emoji Aku baru dapat achievement "$title" di LifeRank!\n$description\n\nYuk ikut bangun kebiasaan keuanganmu juga.';

/// Opens the system share sheet with the achievement text.
Future<void> shareAchievement(
  String emoji,
  String title,
  String description,
) async {
  try {
    await Share.share(
      achievementShareText(emoji, title, description),
      subject: 'Bagikan achievement',
    );
  } catch (_) {}
}

sealed class OverlayData {
  const OverlayData();
}

class AchievementOverlay extends OverlayData {
  final String title;
  final String description;
  final int xpReward;
  const AchievementOverlay(this.title, this.description, this.xpReward);
}

class RankUpOverlay extends OverlayData {
  final String newRank;
  final String emoji;
  final Color rankColor;
  const RankUpOverlay(this.newRank, this.emoji, this.rankColor);
}

class RespectOverlay extends OverlayData {
  final VoidCallback onContinue;
  const RespectOverlay([this.onContinue = _noop]);
  static void _noop() {}
}

/// App-wide popups that can be shown from any page.
class Overlays {
  Overlays._();

  static final ValueNotifier<OverlayData?> current =
      ValueNotifier<OverlayData?>(null);

  // Mode tenang hides every game popup; the reward itself is still paid.
  static void achievement(String title, String description, int xpReward) {
    if (CalmMode.on) return;
    current.value = AchievementOverlay(title, description, xpReward);
  }

  static void rankUp(String newRank, String emoji, Color rankColor) {
    if (CalmMode.on) return;
    current.value = RankUpOverlay(newRank, emoji, rankColor);
  }

  static void respect([VoidCallback onContinue = RespectOverlay._noop]) =>
      current.value = RespectOverlay(onContinue);

  static void dismiss() => current.value = null;
}

/// Renders the active overlay on top of the app. Place above the navigator (MaterialApp.builder).
class OverlayHost extends StatelessWidget {
  const OverlayHost({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<OverlayData?>(
    valueListenable: Overlays.current,
    builder: (context, o, _) {
      if (o == null) return const SizedBox.shrink();
      return switch (o) {
        AchievementOverlay() => _Scrim(
          onTap: Overlays.dismiss,
          child: _AchievementPopup(o),
        ),
        RankUpOverlay() => _Scrim(
          onTap: Overlays.dismiss,
          color: const Color(0xB3000000),
          child: _RankUpCelebration(o),
        ),
        RespectOverlay() => _Scrim(
          onTap: Overlays.dismiss,
          child: _RespectModal(o),
        ),
      };
    },
  );
}

class _Scrim extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  final Color color;
  const _Scrim({
    required this.child,
    required this.onTap,
    this.color = const Color(0x99000000),
  });

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: Material(
      color: color,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SafeArea(
          child: Center(
            child: GestureDetector(onTap: () {}, child: child),
          ),
        ),
      ),
    ),
  );
}

class _AchievementPopup extends StatelessWidget {
  final AchievementOverlay o;
  const _AchievementPopup(this.o);

  @override
  Widget build(BuildContext context) {
    return Appear(
      slideY: 0.3,
      child: Container(
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.gold, width: 2),
          boxShadow: glow(AppColors.goldGlow, 30),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.5, end: 1),
              duration: const Duration(milliseconds: 600),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: const Text('🏆', style: TextStyle(fontSize: 56)),
            ),
            const SizedBox(height: 8),
            Text(
              'ACHIEVEMENT UNLOCKED',
              style: TextStyle(
                color: AppColors.gold,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              o.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              o.description,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.xpGreen.al(0.15),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: AppColors.xpGreen.al(0.5)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.star_rounded, color: AppColors.xpGreen, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    '+${o.xpReward} XP',
                    style: TextStyle(
                      color: AppColors.xpGreen,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TonalButton(
              'Bagikan ke teman',
              onPressed: () => shareAchievement('🏆', o.title, o.description),
            ),
            const SizedBox(height: 12),
            Text(
              'Ketuk di mana saja untuk menutup',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankUpCelebration extends StatefulWidget {
  final RankUpOverlay o;
  const _RankUpCelebration(this.o);

  @override
  State<_RankUpCelebration> createState() => _RankUpCelebrationState();
}

class _RankUpCelebrationState extends State<_RankUpCelebration>
    with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o;
    return Appear(
      scaleFrom: 0.8,
      durationMs: 500,
      child: Container(
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: o.rankColor, width: 2.5),
          boxShadow: glow(o.rankColor.al(0.4), 40),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'NAIK RANK!',
              style: TextStyle(
                color: AppColors.gold,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: 4,
              ),
            ),
            const SizedBox(height: 16),
            AnimatedBuilder(
              animation: _pulse,
              builder: (_, child) => Transform.scale(
                scale: 0.8 + 0.3 * _pulse.value,
                child: child,
              ),
              child: Text(o.emoji, style: const TextStyle(fontSize: 80)),
            ),
            const SizedBox(height: 16),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Text(
                o.newRank.toUpperCase(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: o.rankColor,
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 3,
                  shadows: [Shadow(color: o.rankColor.al(0.5), blurRadius: 10)],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Kamu mencapai rank ${o.newRank}!',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 24),
            Text(
              'Ketuk untuk lanjut',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// "RESPECT+" modal shown after resisting an impulse purchase.
class _RespectModal extends StatelessWidget {
  final RespectOverlay o;
  const _RespectModal(this.o);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: glow(AppColors.greenAccent.al(0.2), 30),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 110,
            height: 110,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.monetization_on_rounded,
                  color: AppColors.greenAccent,
                  size: 90,
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: Icon(
                    Icons.arrow_upward_rounded,
                    color: AppColors.greenAccent,
                    size: 24,
                  ),
                ),
                Positioned(
                  bottom: 20,
                  left: 0,
                  child: Icon(
                    Icons.arrow_upward_rounded,
                    color: AppColors.greenAccent,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'RESPECT+',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w900,
              color: AppColors.greenAccent,
              letterSpacing: 2,
              shadows: [Shadow(color: AppColors.greenAccent, blurRadius: 15)],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Achievement terbuka! Kamu berhasil menahan belanja impulsif. Mantap!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 32),
          PrimaryButton(
            'Continue',
            onPressed: () {
              Overlays.dismiss();
              o.onContinue();
            },
            color: AppColors.greenAccent400,
            contentColor: Colors.white,
            radius: 16,
            letterSpacing: 1,
          ),
          const SizedBox(height: 16),
          InkWell(
            onTap: Overlays.dismiss,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.cardBorder),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Tutup',
                style: TextStyle(fontSize: 14, color: AppColors.textMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Explosive confetti burst; plays each time [trigger] changes (and once if [playOnStart]).
class ConfettiBurst extends StatefulWidget {
  final int trigger;
  final List<Color> colors;
  final int particles;
  final double gravity;
  final int durationMs;
  final bool playOnStart;
  const ConfettiBurst({
    super.key,
    required this.trigger,
    required this.colors,
    this.particles = 24,
    this.gravity = 0.3,
    this.durationMs = 1200,
    this.playOnStart = false,
  });

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.durationMs + 1200),
    value: 1,
  );
  late List<(Offset, Color, double)> _seeds = _makeSeeds();

  List<(Offset, Color, double)> _makeSeeds() {
    final r = math.Random();
    return List.generate(widget.particles, (i) {
      final angle = r.nextDouble() * 2 * math.pi;
      final speed = 15 + r.nextDouble() * 25;
      return (
        Offset(math.cos(angle) * speed, math.sin(angle) * speed),
        widget.colors[i % widget.colors.length],
        r.nextDouble() * 360,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.playOnStart || widget.trigger != 0) _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant ConfettiBurst old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger) {
      _seeds = _makeSeeds();
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, __) => _c.value >= 1
          ? const SizedBox.shrink()
          : CustomPaint(
              size: Size.infinite,
              painter: _ConfettiPainter(
                _seeds,
                _c.value,
                widget.gravity,
                widget.durationMs + 1200,
              ),
            ),
    ),
  );
}

class _ConfettiPainter extends CustomPainter {
  final List<(Offset, Color, double)> seeds;
  final double progress;
  final double gravity;
  final int totalMs;
  _ConfettiPainter(this.seeds, this.progress, this.gravity, this.totalMs);

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress * totalMs / 16;
    final origin = Offset(size.width / 2, size.height / 2);
    for (final (v, c, rot) in seeds) {
      final x = origin.dx + v.dx * t * 0.9;
      final y = origin.dy + v.dy * t * 0.9 + 0.5 * gravity * 9 * t * t / 10;
      final alpha = (1 - progress).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate((rot + t * 6) * math.pi / 180);
      canvas.drawRect(
        const Rect.fromLTWH(-6, -3, 12, 6),
        Paint()..color = c.al(alpha),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) =>
      old.progress != progress;
}
