import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../feature/accounts/accounts_screen.dart';
import '../../feature/auth/auth_store.dart';
import '../../feature/autocapture/ui/auto_capture_screen.dart';
import '../../feature/sync/ui/cloud_sync_screen.dart';
import '../../feature/capaian/capaian_screen.dart';
import '../../feature/cashflow/ui/add_transaction_screen.dart';
import '../../feature/closeday/balance_check_screen.dart';
import '../../feature/closeday/chest_screen.dart';
import '../../feature/closeday/close_day_controller.dart' show CloseResult;
import '../../feature/closeday/close_day_screen.dart';
import '../../feature/closeday/day_closed_screen.dart';
import '../../feature/cashflow/ui/cashflow_screen.dart';
import '../../feature/dashboard/dashboard_screen.dart';
import '../../feature/dashboard/streak_screen.dart';
import '../../feature/importer/import_screen.dart';
import '../../feature/importer/inbox_screen.dart';
import '../../feature/journey/goals_screen.dart';
import '../../feature/journey/journey_setup.dart';
import '../../feature/journey/journey_screens.dart';
import '../../feature/leaderboard/leaderboard_screens.dart';
import '../../feature/learning/learning_screen.dart';
import '../../feature/membership/membership_screen.dart';
import '../../feature/profile/profile_screen.dart';
import '../../feature/rpg/rpg_screens.dart';
import '../../feature/stats/stats_screen.dart';
import '../../feature/web3/web3_wallet_screen.dart';
import '../../feature/auth/ui/auth_screens.dart';
import '../../feature/character/character_screens.dart';
import '../../feature/finance/finance_screens.dart';
import '../../feature/onboarding/onboarding_screens.dart';
import '../../feature/onboarding/reason_screens.dart';
import '../../feature/social/social_screens.dart';
import 'app_shell.dart';
import 'nav.dart';

Widget _userScoped(Widget Function() build) =>
    KeyedSubtree(key: ValueKey(AuthStore.current.userId), child: build());

GoRoute _route(
  String path,
  Widget Function(BuildContext, GoRouterState) builder,
) => GoRoute(
  path: path,
  pageBuilder: (context, state) => CustomTransitionPage<void>(
    key: state.pageKey,
    child: builder(context, state),
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    transitionsBuilder: (context, animation, secondary, child) {
      final fade = CurvedAnimation(parent: animation, curve: Curves.easeOut);
      final slide = Tween<Offset>(
        begin: const Offset(0.08, 0),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));
      return FadeTransition(
        opacity: fade,
        child: SlideTransition(position: slide, child: child),
      );
    },
  ),
);

GoRouter buildRouter() {
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: Routes.splash,
    routes: [
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(state: state, child: child),
        routes: [
          _route(Routes.splash, (_, __) => const SplashScreen()),
          _route(Routes.welcome, (_, __) => const WelcomeScreen()),
          _route(
            Routes.league,
            (_, __) => _userScoped(() => const LeagueScreen()),
          ),
          _route(
            Routes.friends,
            (_, __) => _userScoped(() => const FriendsScreen()),
          ),
          _route(
            Routes.groups,
            (_, __) => _userScoped(() => const GroupsScreen()),
          ),
          _route(Routes.reason, (_, __) => const ReasonFlowScreen()),
          _route(Routes.howItWorks, (_, __) => const HowItWorksScreen()),
          _route(
            Routes.onboardingQuestions,
            (_, __) => const OnboardingScreen(),
          ),
          _route(
            Routes.onboardingResult,
            (_, __) => const AssessmentResultScreen(),
          ),
          _route(Routes.login, (_, __) => const LoginScreen()),
          _route(Routes.register, (_, __) => const RegisterScreen()),
          _route(Routes.verifyEmail, (_, __) => const EmailActionScreen()),
          _route(
            Routes.recover,
            (_, __) => const EmailActionScreen(recovery: true),
          ),
          _route(
            Routes.setup,
            (_, __) => _userScoped(() => const FinanceScreen()),
          ),
          _route(
            Routes.learning,
            (_, __) => _userScoped(() => const LearningScreen()),
          ),
          _route(Routes.leaderboard, (_, __) => const LeaderboardScreen()),
          _route(Routes.privacy, (_, __) => const PrivacyScreen()),
          _route(
            Routes.membership,
            (_, __) => _userScoped(() => const MembershipScreen()),
          ),
          _route(Routes.web3Wallet, (_, __) => const Web3WalletScreen()),
          _route(
            Routes.dashboard,
            (_, __) => _userScoped(() => const DashboardScreen()),
          ),
          _route(
            Routes.cashflow,
            (_, __) => _userScoped(() => const CashflowScreen()),
          ),
          _route(
            Routes.stats,
            (_, __) => _userScoped(() => const StatsScreen()),
          ),
          _route(
            Routes.capaian,
            (_, __) => _userScoped(() => const CapaianScreen()),
          ),
          _route(
            Routes.balanceCheck,
            (_, __) => _userScoped(() => const BalanceCheckScreen()),
          ),
          _route(
            Routes.dailyChest,
            (_, __) => _userScoped(() => const ChestScreen()),
          ),
          _route(
            Routes.closeDay,
            (_, __) => _userScoped(() => const CloseDayScreen()),
          ),
          // The result arrives as `extra`; opened without one (after a restart) the page just returns home.
          _route(
            Routes.dayClosed,
            (_, state) => DayClosedScreen(
              result: state.extra is CloseResult
                  ? state.extra as CloseResult
                  : null,
            ),
          ),
          _route(Routes.profile, (_, __) => const ProfileScreen()),
          _route(
            Routes.goals,
            (_, __) => _userScoped(() => const GoalsScreen()),
          ),
          _route(
            Routes.review,
            (_, __) => _userScoped(() => const MonthlyReviewScreen()),
          ),
          _route(
            Routes.coach,
            (_, __) => _userScoped(() => const CoachScreen()),
          ),
          _route(Routes.feedback, (_, __) => const FeedbackScreen()),
          _route(
            Routes.importer,
            (_, __) => _userScoped(() => const ImportScreen()),
          ),
          _route(
            Routes.inbox,
            (_, __) => _userScoped(() => const InboxScreen()),
          ),
          _route(
            Routes.catchUpReview,
            (_, __) => _userScoped(() => const InboxScreen(stepSize: 10)),
          ),
          _route(
            Routes.catchUp,
            (_, __) => _userScoped(() => const CatchUpScreen()),
          ),
          _route(
            Routes.weeklySummary,
            (_, __) => _userScoped(() => const WeeklySummaryScreen()),
          ),
          _route(
            Routes.streak,
            (_, __) => _userScoped(() => const StreakScreen()),
          ),
          _route(
            Routes.journeySetup,
            (_, __) => _userScoped(() => const JourneySetupScreen()),
          ),
          _route(
            Routes.addTransaction,
            (_, __) => _userScoped(() => const AddTransactionScreen()),
          ),
          _route(
            Routes.addIncome,
            (_, __) => _userScoped(
              () => const AddTransactionScreen(initialType: 'income'),
            ),
          ),
          _route(
            Routes.scanReceipt,
            (_, __) => _userScoped(
              () => const AddTransactionScreen(startWithReceiptScan: true),
            ),
          ),
          // Device-wide settings (not account data), so not wrapped in _userScoped.
          _route(Routes.autoCapture, (_, __) => const AutoCaptureScreen()),
          _route(Routes.cloudSync, (_, __) => const CloudSyncScreen()),
          _route(
            Routes.accounts,
            (_, __) => _userScoped(() => const AccountsScreen()),
          ),
          _route(
            Routes.arena,
            (_, __) => _userScoped(() => const ArenaScreen()),
          ),
          _route(
            Routes.tasksGame,
            (_, __) => _userScoped(() => const TasksGameScreen()),
          ),
          _route(Routes.character, (_, __) => const CharacterEditorScreen()),
        ],
      ),
    ],
  );
  AppNav.router = router;
  return router;
}
