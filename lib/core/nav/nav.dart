import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_colors.dart';

class Routes {
  Routes._();

  static const splash = '/splash';
  static const welcome = '/welcome';
  static const onboardingQuestions = '/onboarding/questions';
  static const onboardingResult = '/onboarding/result';
  static const login = '/login';
  static const register = '/register';
  static const verifyEmail = '/verify-email';
  static const recover = '/recover';
  static const setup = '/setup';
  static const learning = '/learning';
  static const leaderboard = '/leaderboard';
  static const privacy = '/privacy';
  static const membership = '/membership';
  static const web3Wallet = '/web3-wallet';

  // Shell (bottom navigation)
  static const dashboard = '/dashboard';
  static const cashflow = '/cashflow';
  static const stats = '/stats';
  static const profile = '/profile';
  static const goals = '/goals';
  static const review = '/review';
  static const coach = '/coach';
  static const feedback = '/feedback';
  static const importer = '/import';
  static const inbox = '/inbox';
  static const catchUp = '/catch-up';
  static const catchUpReview = '/catch-up/review';
  static const weeklySummary = '/weekly-summary';
  static const streak = '/streak';
  static const journeySetup = '/journey-setup';
  static const addTransaction = '/add-transaction';
  static const scanReceipt = '/scan-receipt';
  static const addIncome = '/add-income';
  static const autoCapture = '/auto-capture';
  static const cloudSync = '/cloud-sync';
  static const accounts = '/accounts';

  // Tutup Hari: the daily close flow (full screen, no tab bar) and the Capaian tab.
  static const capaian = '/capaian';
  static const closeDay = '/close-day';
  static const dayClosed = '/day-closed';
  static const balanceCheck = '/balance-check';
  static const reason = '/reason';
  static const league = '/league';
  static const friends = '/friends';
  static const groups = '/groups';
  static const howItWorks = '/how-it-works';
  static const dailyChest = '/daily-chest';

  // RPG mode.
  static const arena = '/arena';
  static const tasksGame = '/tasks-game';
  static const character = '/character';

  static const shell = {
    dashboard,
    cashflow,
    goals,
    stats,
    profile,
    accounts,
    addTransaction,
    scanReceipt,
    addIncome,
  };

  /// Pages that show the bottom bar. Form pages stay full screen so the save button is the only footer.
  static const tabs = {
    dashboard,
    cashflow,
    goals,
    stats,
    capaian,
    profile,
    accounts,
    inbox,
  };

  static const public = {
    splash,
    welcome,
    login,
    register,
    verifyEmail,
    recover,
    onboardingQuestions,
    onboardingResult,
    reason,
    howItWorks,
  };
}

/// Port of flow_guard.dart financeRedirect().
String? financeRedirect(
  String path, {
  required bool authenticated,
  required bool assessmentComplete,
  bool setupRequired = false,
}) {
  // '/login' included: Google and wallet sessions arrive asynchronously, so the
  // page cannot navigate after awaiting them.
  if (authenticated &&
      {Routes.register, Routes.verifyEmail, Routes.login}.contains(path))
    return Routes.setup;
  if (path == Routes.register && !assessmentComplete)
    return Routes.onboardingQuestions;
  if (!authenticated && !Routes.public.contains(path)) return Routes.welcome;
  if (authenticated &&
      setupRequired &&
      path != Routes.setup &&
      !Routes.public.contains(path))
    return Routes.setup;
  return null;
}

/// Text for a failed operation. Never shows exception class names or server English;
/// connection problems get their own hint because that is the one the user can act on.
String friendlyError(Object e) {
  if (e is TimeoutException) return 'Periksa koneksi internetmu lalu coba lagi';
  final name = e.runtimeType.toString().toLowerCase();
  final msg = e.toString().toLowerCase();
  if (name.contains('timeout') ||
      name.contains('socket') ||
      name.contains('clientexception') ||
      msg.contains('socketexception') ||
      msg.contains('failed host lookup') ||
      msg.contains('connection closed') ||
      msg.contains('connection refused') ||
      msg.contains('network is unreachable')) {
    return 'Periksa koneksi internetmu lalu coba lagi';
  }
  return 'Coba lagi sebentar lagi';
}

/// Users whose setup is known to be complete; avoids a plan fetch on every navigation.
final Set<String> setupDoneUsers = {};

/// Marks the user as no longer needing the setup gate (called once setup is saved).
void markSetupDone(String userId) => setupDoneUsers.add(userId);

/// Route requested from outside the UI (reminder notification tap).
class PendingRoute {
  PendingRoute._();
  static final ValueNotifier<String?> route = ValueNotifier<String?>(null);
}

/// Global app navigator and snackbar host.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// Global snackbar queue (ScaffoldMessenger equivalent).
class Snack {
  Snack._();

  static void show(
    String text, {
    String? actionLabel,
    bool isError = false,
    VoidCallback? onAction,
  }) {
    final m = scaffoldMessengerKey.currentState;
    if (m == null) return;
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: Text(
          text,
          style: TextStyle(
            color: isError ? Colors.white : AppColors.textPrimary,
          ),
        ),
        backgroundColor: isError ? AppColors.danger : AppColors.surface,
        behavior: SnackBarBehavior.floating,
        // A snackbar with an action stays until dismissed unless told otherwise; ours (for example Urungkan) must go away.
        persist: false,
        showCloseIcon: isError,
        closeIconColor: isError ? Colors.white : AppColors.textSecondary,
        duration: (actionLabel != null || isError)
            ? const Duration(seconds: 6)
            : const Duration(seconds: 3),
        action: actionLabel == null
            ? null
            : SnackBarAction(
                label: actionLabel,
                textColor: isError ? Colors.white : AppColors.primary,
                onPressed: onAction ?? () {},
              ),
      ),
    );
  }
}

/// go_router-style navigation helpers usable without a BuildContext.
class AppNav {
  AppNav._();

  static GoRouter? router;

  /// Replaces the stack.
  static void go(String route) => router?.go(route);

  /// Stacks a page; completes when it is popped.
  static Future<T?> push<T>(String route) async => router?.push<T>(route);

  /// In-app navigation: keeps history so Back returns to the previous page.
  /// Re-opening the page already on screen does nothing.
  static void open(String route) {
    if (currentPath == route) return;
    router?.push(route);
  }

  /// Replaces the current page (for example Tutup Hari by its celebration page), optionally handing it [extra].
  static void replace(String route, {Object? extra}) =>
      router?.pushReplacement(route, extra: extra);

  /// Bottom-bar tab switch: tabs replace each other on top of the home tab.
  static void openTab(String route) {
    if (currentPath == route) return;
    router?.go(route);
  }

  static bool get canPop => router?.canPop() ?? false;

  static void pop([Object? result]) {
    if (router?.canPop() ?? false) router!.pop(result);
  }

  /// canPop ? pop : go(fallback)
  static void popOr(String fallback) {
    if (canPop) {
      pop();
    } else {
      go(fallback);
    }
  }

  static String? get currentPath {
    final r = router;
    if (r == null) return null;
    final cfg = r.routerDelegate.currentConfiguration;
    if (cfg.isEmpty) return null;
    return cfg.uri.path;
  }
}
