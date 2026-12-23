import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/theme.dart';
import 'components.dart';

/// Registers a screen that draws the dark hero header under the status bar, so its icons stay light.
class DarkHeaderRegistration extends StatefulWidget {
  final Widget child;
  const DarkHeaderRegistration({super.key, required this.child});

  @override
  State<DarkHeaderRegistration> createState() => _DarkHeaderRegistrationState();
}

class _DarkHeaderRegistrationState extends State<DarkHeaderRegistration> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => DarkHeaderState.active.value++,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (DarkHeaderState.active.value > 0) DarkHeaderState.active.value--;
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Dark green gradient with a faint grid and a mint glow (header of the reference designs).
class HeroBackground extends StatelessWidget {
  final Widget? child;
  final double gridStep;
  final EdgeInsetsGeometry? padding;
  const HeroBackground({
    super.key,
    this.child,
    this.gridStep = 22,
    this.padding,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _HeroPainter(gridStep),
    child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
  );
}

class _HeroPainter extends CustomPainter {
  final double gridStep;
  _HeroPainter(this.gridStep);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader =
            const LinearGradient(
              colors: [HeaderColors.start, HeaderColors.mid, HeaderColors.end],
            ).createShader(
              Rect.fromPoints(
                Offset.zero,
                Offset(size.width, size.height * 1.1),
              ),
            ),
    );
  }

  @override
  bool shouldRepaint(covariant _HeroPainter old) => old.gridStep != gridStep;
}

/// Rounded content sheet that overlaps the hero header.
class ContentSheet extends StatelessWidget {
  final Widget child;
  final double overlap;
  const ContentSheet({super.key, required this.child, this.overlap = 36});

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: Offset(0, -overlap),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.only(top: 24),
        child: child,
      ),
    );
  }
}

/// Outlined circle action with a caption ("Withdraw / Document / Calculator / More").
class CircleAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool onDark;
  final VoidCallback onTap;
  const CircleAction({
    super.key,
    required this.icon,
    required this.label,
    this.onDark = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Pressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: onDark ? Colors.white.al(0.16) : AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: onDark
                      ? null
                      : Border.all(color: AppColors.cardBorder),
                ),
                child: Icon(
                  icon,
                  color: onDark ? HeaderColors.text : AppColors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: onDark
                      ? HeaderColors.textMuted
                      : AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A [BoxBorder] painted with a gradient (works with circle shapes).
class GradientBoxBorder extends BoxBorder {
  final Gradient gradient;
  final double width;
  const GradientBoxBorder({required this.gradient, this.width = 1});

  @override
  BorderSide get bottom => BorderSide.none;
  @override
  BorderSide get top => BorderSide.none;
  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(width);
  @override
  bool get isUniform => true;

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    TextDirection? textDirection,
    BoxShape shape = BoxShape.rectangle,
    BorderRadius? borderRadius,
  }) {
    final paint = Paint()
      ..shader = gradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final r = rect.deflate(width / 2);
    switch (shape) {
      case BoxShape.circle:
        canvas.drawCircle(r.center, r.shortestSide / 2, paint);
      case BoxShape.rectangle:
        if (borderRadius != null) {
          canvas.drawRRect(
            borderRadius.toRRect(rect).deflate(width / 2),
            paint,
          );
        } else {
          canvas.drawRect(r, paint);
        }
    }
  }

  @override
  ShapeBorder scale(double t) => this;
}

/// Green promo banner with artwork on the right.
class PromoBanner extends StatelessWidget {
  final String brand;
  final String title;
  final String action;
  final List<Color> colors;
  final VoidCallback onTap;
  final Widget art;
  const PromoBanner({
    super.key,
    required this.brand,
    required this.title,
    required this.action,
    this.colors = const [
      Color(0xFF1F6B51),
      Color(0xFF3E9C74),
      Color(0xFF8ED9AE),
    ],
    required this.onTap,
    required this.art,
  });

  @override
  Widget build(BuildContext context) {
    final r = leafRadius(big: 34, small: 12);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 150),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: r,
          border: Border.all(color: Colors.white.al(0.35), width: 1.2),
        ),
        padding: const EdgeInsets.all(4),
        child: ClipRRect(
          borderRadius: leafRadius(big: 30, small: 9),
          child: CustomPaint(
            painter: _BannerPainter(),
            child: Stack(
              children: [
                Positioned(
                  right: 12,
                  top: 0,
                  bottom: 0,
                  child: Center(child: art),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: FractionallySizedBox(
                    widthFactor: 0.62,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: Colors.white.al(0.9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              brand,
                              style: TextStyle(
                                color: Colors.white.al(0.9),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          title.toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: Colors.white.al(0.85),
                              width: 1.2,
                            ),
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: Text(
                            action.toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * 0.82, size.height * 0.55);
    canvas.drawCircle(
      c,
      size.height * 0.75,
      Paint()..color = Colors.white.al(0.10),
    );
    canvas.drawCircle(
      c,
      size.height * 0.48,
      Paint()..color = Colors.white.al(0.07),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Moon / sun pill switch (header).
class ThemeTogglePill extends StatelessWidget {
  const ThemeTogglePill({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.palette.isDark;
    return Semantics(
      toggled: dark,
      label: dark ? 'Ganti ke mode terang' : 'Ganti ke mode gelap',
      button: true,
      child: GestureDetector(
        onTap: () => ThemeStore.instance.set(
          dark ? AppThemeMode.light : AppThemeMode.dark,
        ),
        child: Container(
          width: 76,
          height: 36,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Colors.white.al(0.12),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.al(0.18)),
          ),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                left: dark ? 0 : 40,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Colors.white.al(0.9),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Row(
                children: [
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: Icon(
                      Icons.dark_mode_rounded,
                      size: 16,
                      color: dark ? HeaderColors.start : Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: Icon(
                      Icons.light_mode_rounded,
                      size: 16,
                      color: !dark ? HeaderColors.start : Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round glass icon button for the dark header (bell, settings).
class GlassIconButton extends StatelessWidget {
  final IconData icon;
  final String description;
  final Color? badge;
  final VoidCallback onTap;
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.description,
    this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: description,
    child: InkResponse(
      onTap: onTap,
      radius: 24,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.al(0.12),
                border: Border.all(color: Colors.white.al(0.16)),
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            if (badge != null)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: badge,
                    shape: BoxShape.circle,
                    border: Border.all(color: HeaderColors.mid, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Horizontal marketplace-style card: artwork on top, outlined tag + value below.
class ShowcaseCard extends StatelessWidget {
  final String tag;
  final String value;
  final List<Color> artColors;
  final VoidCallback? onTap;
  final Widget art;
  const ShowcaseCard({
    super.key,
    required this.tag,
    required this.value,
    required this.artColors,
    this.onTap,
    required this.art,
  });

  @override
  Widget build(BuildContext context) {
    final r = leafRadius(big: 28, small: 10);
    return GestureDetector(
      onTap: onTap,
      child: GradientBorderBox(
        radius: r,
        child: SizedBox(
          width: 168,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 96,
                margin: const EdgeInsets.all(6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: artColors),
                  borderRadius: leafRadius(big: 23, small: 7),
                ),
                child: art,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppColors.textPrimary.al(0.5),
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        tag,
                        maxLines: 1,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      value,
                      maxLines: 1,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small helper: a circular logo tile used on the splash/auth screens.
class LogoCircle extends StatelessWidget {
  final double size;
  final double iconSize;
  const LogoCircle({super.key, required this.size, required this.iconSize});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.3),
      gradient: LinearGradient(
        colors: [AppColors.primaryLight, AppColors.primary],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Icon(
      Icons.account_balance_wallet_outlined,
      color: Colors.white,
      size: iconSize,
    ),
  );
}
