import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/prefs.dart';
import 'app_colors.dart';

enum AppThemeMode {
  system('Ikuti sistem'),
  light('Terang'),
  dark('Gelap');

  final String label;
  const AppThemeMode(this.label);
}

/// Device-wide theme preference.
class ThemeStore extends ChangeNotifier {
  ThemeStore._();
  static final ThemeStore instance = ThemeStore._();

  static const _key = 'theme_mode_v1';
  AppThemeMode mode = AppThemeMode.system;

  void init() {
    final raw = Prefs.getString(_key);
    mode = AppThemeMode.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => AppThemeMode.system,
    );
  }

  void set(AppThemeMode m) {
    mode = m;
    Prefs.setString(_key, m.name);
    notifyListeners();
  }

  bool isDark(Brightness platform) => switch (mode) {
    AppThemeMode.system => platform == Brightness.dark,
    AppThemeMode.light => false,
    AppThemeMode.dark => true,
  };
}

/// Dark hero headers register here so status-bar icons stay light on them.
class DarkHeaderState {
  DarkHeaderState._();
  static final ValueNotifier<int> active = ValueNotifier<int>(0);
}

const String appFontFamily = 'Poppins';

TextTheme _textTheme() {
  TextStyle s(double size, FontWeight w, Color c, {double? ls}) => TextStyle(
    fontFamily: appFontFamily,
    fontSize: size,
    fontWeight: w,
    color: c,
    letterSpacing: ls,
  );
  return TextTheme(
    displayLarge: s(34, FontWeight.w800, AppColors.textPrimary, ls: 0.2),
    displayMedium: s(28, FontWeight.w800, AppColors.textPrimary, ls: 0.2),
    displaySmall: s(22, FontWeight.w700, AppColors.textPrimary),
    headlineLarge: s(22, FontWeight.w700, AppColors.textPrimary),
    headlineMedium: s(20, FontWeight.w700, AppColors.textPrimary),
    headlineSmall: s(17, FontWeight.w600, AppColors.textPrimary),
    titleLarge: s(17, FontWeight.w700, AppColors.textPrimary),
    titleMedium: s(16, FontWeight.w600, AppColors.textPrimary),
    titleSmall: s(15, FontWeight.w500, AppColors.textSecondary),
    bodyLarge: s(15, FontWeight.w400, AppColors.textPrimary),
    bodyMedium: s(14, FontWeight.w400, AppColors.textSecondary),
    bodySmall: s(12, FontWeight.w400, AppColors.textMuted),
    labelLarge: TextStyle(
      fontFamily: appFontFamily,
      fontSize: 16,
      fontWeight: FontWeight.w600,
    ),
    labelMedium: s(13, FontWeight.w500, AppColors.textSecondary),
    labelSmall: s(11, FontWeight.w500, AppColors.textMuted),
  );
}

ColorScheme _colorScheme(Palette p) {
  final base = p.isDark ? const ColorScheme.dark() : const ColorScheme.light();
  return base.copyWith(
    primary: p.primary,
    onPrimary: p.onPrimary,
    primaryContainer: p.primarySoft,
    onPrimaryContainer: p.primary,
    secondary: p.primaryLight,
    onSecondary: Colors.white,
    surface: p.surface,
    onSurface: p.textPrimary,
    surfaceContainerHighest: p.fill,
    surfaceContainerHigh: p.card,
    surfaceContainer: p.surface,
    surfaceContainerLow: p.surface,
    surfaceContainerLowest: p.background,
    surfaceTint: Colors.transparent,
    error: p.danger,
    outline: p.cardBorder,
    outlineVariant: p.cardBorder,
    onSurfaceVariant: p.textSecondary,
    inverseSurface: p.isDark
        ? const Color(0xFFF4F1FA)
        : const Color(0xFF2A2238),
    onInverseSurface: p.isDark ? const Color(0xFF1D1530) : Colors.white,
    inversePrimary: p.primaryLight,
    scrim: Colors.black,
  );
}

/// Material theme for the given palette. Sets [AppColors.palette] so widgets built afterwards read it.
ThemeData buildAppTheme(bool dark) {
  final p = dark ? Palette.dark : Palette.light;
  AppColors.palette = p;
  final cs = _colorScheme(p);
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: appFontFamily,
    colorScheme: cs,
    scaffoldBackgroundColor: p.background,
    canvasColor: p.background,
    textTheme: _textTheme(),
    platform: TargetPlatform.iOS,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    splashColor: Colors.transparent,
    dividerColor: p.cardBorder,
    appBarTheme: AppBarTheme(
      backgroundColor: p.background,
      surfaceTintColor: Colors.transparent,
      foregroundColor: p.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.surface,
      contentTextStyle: TextStyle(
        fontFamily: appFontFamily,
        color: p.textPrimary,
      ),
      actionTextColor: p.primary,
      behavior: SnackBarBehavior.floating,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.primary),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.primary,
      selectionColor: p.primary.al(0.3),
      selectionHandleColor: p.primary,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
    ),
    timePickerTheme: TimePickerThemeData(backgroundColor: p.fill),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
