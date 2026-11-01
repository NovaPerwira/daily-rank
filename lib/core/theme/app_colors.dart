import 'package:flutter/material.dart';

/// Colours that change between light and dark mode (Finology blue palette).
class Palette {
  final bool isDark;
  final Color background;
  final Color surface;
  final Color card;
  final Color cardBorder;
  final Color fill;
  final Color primary;
  final Color primaryLight;
  final Color primaryDark;
  final Color primarySoft;
  final Color onPrimary;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color navBar;
  final Color navInactive;
  final Color xpGreen;
  final Color gold;
  final Color danger;
  final Color warning;
  final Color knowledge;

  const Palette({
    required this.isDark,
    required this.background,
    required this.surface,
    required this.card,
    required this.cardBorder,
    required this.fill,
    required this.primary,
    required this.primaryLight,
    required this.primaryDark,
    required this.primarySoft,
    required this.onPrimary,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.navBar,
    required this.navInactive,
    required this.xpGreen,
    required this.gold,
    required this.danger,
    required this.warning,
    required this.knowledge,
  });

  static const light = Palette(
    isDark: false,
    background: Color(0xFFF7F8FA),
    surface: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFECEEF2),
    fill: Color(0xFFF0F2F5),
    primary: Color(0xFF3629B7),
    primaryLight: Color(0xFF5655B9),
    primaryDark: Color(0xFF2A1F94),
    primarySoft: Color(0xFFEDEBFA),
    onPrimary: Colors.white,
    textPrimary: Color(0xFF14171F),
    textSecondary: Color(0xFF898989),
    textMuted: Color(0xFF979797),
    navBar: Color(0xFFFFFFFF),
    navInactive: Color(0xFF979797),
    xpGreen: Color(0xFF1FB57F),
    gold: Color(0xFFE08A1E),
    danger: Color(0xFFFF4267),
    warning: Color(0xFFFFAF2A),
    knowledge: Color(0xFFB58900),
  );

  static const dark = Palette(
    isDark: true,
    background: Color(0xFF0F1115),
    surface: Color(0xFF16181D),
    card: Color(0xFF1A1D23),
    cardBorder: Color(0xFF272B33),
    fill: Color(0xFF21252C),
    primary: Color(0xFF8A80FF),
    primaryLight: Color(0xFFABA5FF),
    primaryDark: Color(0xFF5655B9),
    primarySoft: Color(0xFF26234A),
    onPrimary: Color(0xFF080B1E),
    textPrimary: Color(0xFFF2F3FC),
    textSecondary: Color(0xB3E4E6F7),
    textMuted: Color(0x99E4E6F7),
    navBar: Color(0xFF16181D),
    navInactive: Color(0xFF8D93A0),
    xpGreen: Color(0xFF3DD598),
    gold: Color(0xFFFFB347),
    danger: Color(0xFFFF6B6B),
    warning: Color(0xFFFFB347),
    knowledge: Color(0xFFFFD60A),
  );
}

/// Blue hero header used in both modes.
class HeaderColors {
  HeaderColors._();
  static const start = Color(0xFF3629B7);
  static const mid = Color(0xFF3629B7);
  static const end = Color(0xFF3629B7);
  static const glow = Color(0xFF6FA8FF);
  static const text = Color(0xFFFFFFFF);
  static const textMuted = Color(0xCCFFFFFF);
  static const accent = Color(0xFF3DD598);
  static const stroke = Color(0x66FFFFFF);
}

extension ColorAlphaX on Color {
  /// Same colour with the given alpha (0..1).
  Color al(double alpha) => withValues(alpha: alpha.clamp(0.0, 1.0));
}

/// App colours. Theme-dependent entries read the current [palette]; the app root is
/// rebuilt (keyed by brightness) whenever the palette changes.
class AppColors {
  AppColors._();

  static Palette palette = Palette.light;

  // Backgrounds
  static Color get background => palette.background;
  static Color get surface => palette.surface;
  static Color get card => palette.card;
  static Color get cardBorder => palette.cardBorder;
  static Color get fill => palette.fill;

  // Primary (mint green)
  static Color get primary => palette.primary;
  static Color get primaryLight => palette.primaryLight;
  static Color get primaryDark => palette.primaryDark;
  static Color get primarySoft => palette.primarySoft;
  static Color get primaryGlow => palette.primary.al(0.25);
  static Color get onPrimary => palette.onPrimary;

  // Accents
  static Color get gold => palette.gold;
  static Color get goldGlow => palette.gold.al(0.25);
  static Color get xpGreen => palette.xpGreen;
  static Color get xpGreenGlow => palette.xpGreen.al(0.25);

  static Color get danger => palette.danger;
  static Color get warning => palette.warning;
  static Color get info => palette.primary;

  // Text
  static Color get textPrimary => palette.textPrimary;
  static Color get textSecondary => palette.textSecondary;
  static Color get textMuted => palette.textMuted;

  // Category colours
  static Color get financial => palette.xpGreen;
  static const career = Color(0xFF0890FE);
  static Color get habit => palette.danger;
  static Color get knowledge => palette.knowledge;
  static const health = Color(0xFFFF375F);

  // Rank colours
  static const rankWarrior = Color(0xFF8B8B8B);
  static const rankElite = Color(0xFF4CAF50);
  static const rankMaster = Color(0xFF2196F3);
  static const rankGrandmaster = Color(0xFF9C27B0);
  static const rankEpic = Color(0xFFFF9800);
  static const rankLegend = Color(0xFFF44336);
  static const rankMythic = Color(0xFFE91E63);
  static const rankMythicalGlory = Color(0xFFFFD700);

  // Wealth rank colours
  static const wealthBeginner = Color(0xFF78909C);
  static const wealthStarter = Color(0xFF66BB6A);
  static const wealthBuilder = Color(0xFF42A5F5);
  static const wealthElite = Color(0xFFAB47BC);
  static const wealthMaster = Color(0xFFFFD700);

  static const wealthBeginnerGlow = Color(0x3078909C);
  static const wealthStarterGlow = Color(0x3066BB6A);
  static const wealthBuilderGlow = Color(0x3042A5F5);
  static const wealthEliteGlow = Color(0x30AB47BC);
  static const wealthMasterGlow = Color(0x50FFD700);

  // Navigation bar
  static Color get navInactive => palette.navInactive;
  static Color get navBar => palette.navBar;

  // Material accent shades used by a few widgets
  static const orange = Color(0xFFFF9800);
  static const orangeAccent = Color(0xFFFFAB40);
  static const deepOrange = Color(0xFFFF5722);
  static const amberAccent = Color(0xFFFFC400);
  static Color get greenAccent => const Color(0xFF3DD598);
  static const greenAccent400 = Color(0xFF00C46A);
  static const blue = Color(0xFF2196F3);
  static const teal = Color(0xFF009688);
  static const redAccent = Color(0xFFFF5252);
  static const grey = Color(0xFF9E9E9E);
  static const cyanAccent = Color(0xFF18FFFF);
}
