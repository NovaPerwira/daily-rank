import 'feature/autocapture/capture_ingest.dart';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'core/nav/app_router.dart';
import 'core/nav/nav.dart';
import 'core/theme/theme.dart';
import 'core/ui/overlays.dart';
import 'core/ui/tutorial.dart';
import 'feature/auth/auth_store.dart';
import 'feature/finance/finance_repository.dart';
import 'feature/liferank/life_rank_ui.dart';
import 'feature/onboarding/draft_store.dart';

class LifeRankApp extends StatefulWidget {
  const LifeRankApp({super.key});
  @override
  State<LifeRankApp> createState() => _LifeRankAppState();
}

class _LifeRankAppState extends State<LifeRankApp> with WidgetsBindingObserver {
  late final GoRouter _router = buildRouter();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The Android listener records notifications even while the app is closed; bring them into the books now.
    CaptureIngest.instance.startWatching();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      CaptureIngest.instance.startWatching();
    } else {
      CaptureIngest.instance.stopWatching();
    }
  }

  @override
  void dispose() {
    CaptureIngest.instance.stopWatching();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([ThemeStore.instance, DarkHeaderState.active]),
    builder: (context, _) {
      final platform =
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
      final dark = ThemeStore.instance.isDark(platform);
      final theme = buildAppTheme(dark);
      // Status bar icons stay light on screens drawing the dark hero header under it.
      final statusDark = dark || DarkHeaderState.active.value > 0;
      SystemChrome.setSystemUIOverlayStyle(
        SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          statusBarIconBrightness: statusDark
              ? Brightness.light
              : Brightness.dark,
          statusBarBrightness: statusDark ? Brightness.dark : Brightness.light,
          systemNavigationBarIconBrightness: dark
              ? Brightness.light
              : Brightness.dark,
        ),
      );
      // Re-created when the brightness flips so every cached colour is rebuilt.
      return KeyedSubtree(
        key: ValueKey(dark),
        child: MaterialApp.router(
          scrollBehavior: const _IosScroll(),
          title: 'kavushion',
          debugShowCheckedModeBanner: false,
          theme: theme,
          routerConfig: _router,
          scaffoldMessengerKey: scaffoldMessengerKey,
          locale: const Locale('id', 'ID'),
          supportedLocales: const [Locale('id', 'ID'), Locale('en', 'US')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => RankUpWatcher(
            child: RouteGuard(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      // Tapping outside a text field closes the keyboard.
                      behavior: HitTestBehavior.translucent,
                      onTap: () =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                  const OverlayHost(),
                  const TutorialOverlay(),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

const _setupExempt = {
  Routes.setup,
  Routes.recover,
  Routes.splash,
  Routes.onboardingQuestions,
  Routes.onboardingResult,
  Routes.reason,
};

/// Port of the go_router redirect callback, plus the reminder-notification route handoff.
class RouteGuard extends StatefulWidget {
  final Widget child;
  const RouteGuard({super.key, required this.child});
  @override
  State<RouteGuard> createState() => _RouteGuardState();
}

class _RouteGuardState extends State<RouteGuard> {
  bool _checking = false;
  bool _again = false;

  @override
  void initState() {
    super.initState();
    AuthStore.instance.addListener(_check);
    PendingRoute.route.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppNav.router?.routerDelegate.addListener(_check);
      _check();
    });
  }

  @override
  void dispose() {
    AuthStore.instance.removeListener(_check);
    PendingRoute.route.removeListener(_check);
    AppNav.router?.routerDelegate.removeListener(_check);
    super.dispose();
  }

  Future<void> _check() async {
    if (_checking) {
      _again = true;
      return;
    }
    _checking = true;
    try {
      do {
        _again = false;
        await _run();
      } while (_again);
    } finally {
      _checking = false;
    }
  }

  Future<void> _run() async {
    final path = AppNav.currentPath;
    if (path == null) return;
    final auth = AuthStore.current;
    if (auth.status == AuthStatus.initial || auth.status == AuthStatus.loading)
      return;
    if (auth.recoveryPending && path != Routes.recover) {
      AppNav.go(Routes.recover);
      return;
    }
    final user = auth.user;
    var setupRequired = false;
    if (auth.isAuthenticated &&
        user != null &&
        !setupDoneUsers.contains(user.id) &&
        ((user.userMetadata ?? const {})['finance_onboarding'] == 1) &&
        !_setupExempt.contains(path)) {
      try {
        final data = await SupabaseFinanceBackend().load(user.id);
        setupRequired = data?['setupComplete'] != true;
      } catch (_) {
        // Setup provides an explicit retry instead of assuming an empty account.
        setupRequired = true;
      }
      if (!setupRequired) setupDoneUsers.add(user.id);
      if (AuthStore.current.userId != user.id) {
        AppNav.go(Routes.splash);
        return;
      }
    }
    final target = financeRedirect(
      path,
      authenticated: auth.isAuthenticated,
      assessmentComplete: DraftStore.load()?.complete == true,
      setupRequired: setupRequired,
    );
    if (target != null && target != path) {
      AppNav.go(target);
      return;
    }

    // Reminder notification → open the composer once the user is inside the app.
    final pending = PendingRoute.route.value;
    if (pending != null &&
        auth.isAuthenticated &&
        Routes.shell.contains(path)) {
      PendingRoute.route.value = null;
      if (path != pending) AppNav.push(pending);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// iOS feel everywhere: bouncing scroll, and drag-to-scroll with mouse/trackpad on web and desktop.
class _IosScroll extends MaterialScrollBehavior {
  const _IosScroll();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
