import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import '../../core/model/models.dart';
import '../../core/demo/demo.dart';
import '../../core/nav/nav.dart';
import '../../core/services/prefs.dart';
import '../../core/services/supa.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/util/json.dart';
import 'web3_identity.dart';

enum AuthStatus { initial, authenticated, unauthenticated, loading }

enum RegistrationResult { success, needsVerification, failure }

RegistrationResult registrationResult({
  required bool hasUser,
  required bool hasSession,
}) {
  if (!hasUser) return RegistrationResult.failure;
  if (hasSession) return RegistrationResult.success;
  return RegistrationResult.needsVerification;
}

const Object _keep = Object();

class AuthState {
  final AuthStatus status;
  final User? user;
  final UserProfile? profile;
  final UserStats? stats;
  final String? errorMessage;
  final String? pendingEmail;
  final bool recoveryPending;

  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.profile,
    this.stats,
    this.errorMessage,
    this.pendingEmail,
    this.recoveryPending = false,
  });

  bool get isAuthenticated => status == AuthStatus.authenticated;
  AuthMethod get authMethod => authMethodOf(user);
  String? get walletAddress => walletAddressOf(user);
  String? get userId => user?.id;

  AuthState copyWith({
    AuthStatus? status,
    Object? user = _keep,
    Object? profile = _keep,
    Object? stats = _keep,
    Object? errorMessage = _keep,
    Object? pendingEmail = _keep,
    bool? recoveryPending,
  }) => AuthState(
    status: status ?? this.status,
    user: identical(user, _keep) ? this.user : user as User?,
    profile: identical(profile, _keep) ? this.profile : profile as UserProfile?,
    stats: identical(stats, _keep) ? this.stats : stats as UserStats?,
    errorMessage: identical(errorMessage, _keep)
        ? this.errorMessage
        : errorMessage as String?,
    pendingEmail: identical(pendingEmail, _keep)
        ? this.pendingEmail
        : pendingEmail as String?,
    recoveryPending: recoveryPending ?? this.recoveryPending,
  );
}

/// Session, profile and XP stats for the signed-in account.
class AuthStore extends ChangeNotifier {
  AuthStore._();
  static final AuthStore instance = AuthStore._();

  AuthState _state = const AuthState();
  AuthState get state => _state;
  static AuthState get current => instance._state;

  /// Set after an explicit sign-in; the rank-progress welcome popup consumes it once stats are loaded.
  bool pendingLoginWelcome = false;

  StreamSubscription<sb.AuthState>? _sub;
  bool _started = false;

  void _set(AuthState s) {
    _state = s;
    notifyListeners();
  }

  void _update(AuthState Function(AuthState) f) => _set(f(_state));

  void init() {
    if (_started) return;
    _started = true;
    if (kDemo) {
      // Demo build: signed in as the design's account, no backend involved.
      _switchAccount(demoUserId);
      seedDemoStores();
      _set(
        AuthState(
          status: AuthStatus.authenticated,
          user: demoUser(),
          profile: demoProfile(),
          stats: demoStats(),
        ),
      );
      return;
    }
    // Session that was already restored from storage before we subscribed.
    final existing = Supa.client.auth.currentSession;
    if (existing != null) {
      unawaited(_onSession(existing.user));
    }
    _sub = Supa.client.auth.onAuthStateChange.listen((data) {
      final event = data.event;
      final session = data.session;
      if (event == AuthChangeEvent.passwordRecovery) {
        _update((s) => s.copyWith(recoveryPending: true));
      }
      if (session != null) {
        unawaited(_onSession(session.user));
      } else if (event == AuthChangeEvent.signedOut ||
          event == AuthChangeEvent.initialSession) {
        _switchAccount(null);
        _update(
          (s) => s.copyWith(
            status: AuthStatus.unauthenticated,
            user: null,
            profile: null,
            stats: null,
          ),
        );
      }
    });
    // No session and no event yet: do not leave the splash waiting forever.
    if (existing == null) {
      Future.delayed(const Duration(seconds: 3), () {
        if (_state.status == AuthStatus.initial)
          _update((s) => s.copyWith(status: AuthStatus.unauthenticated));
      });
    }
  }

  Future<void> _onSession(User user) async {
    final changedUser = user.id != _state.user?.id;
    _switchAccount(user.id);
    _update(
      (s) => s.copyWith(
        status: AuthStatus.authenticated,
        user: user,
        profile: changedUser ? null : s.profile,
        stats: changedUser ? null : s.stats,
      ),
    );
    if (changedUser || _state.profile == null) await _loadUserData();
  }

  void clearRecovery() => _update((s) => s.copyWith(recoveryPending: false));

  Future<void> _loadUserData() async {
    final user = _state.user;
    if (user == null) return;
    final userId = user.id;
    var profile = await UserStatsService.getProfile(userId);
    var stats = await UserStatsService.getUserStats(userId);
    // Auto-create profile/stats after email confirmation or the first Google / wallet
    // sign-in, which skip register().
    if (profile == null) {
      final username = defaultUsername(user);
      await UserStatsService.createProfile(userId, username);
      profile = await UserStatsService.getProfile(userId);
      // New social accounts follow the same setup flow as email sign-ups.
      if ((user.userMetadata ?? const <String, dynamic>{}).int_(
            'finance_onboarding',
          ) !=
          1) {
        await _markFinanceOnboarding(username);
      }
    }
    if (stats == null) {
      await UserStatsService.createUserStats(userId);
      stats = await UserStatsService.getUserStats(userId);
    }
    if (_state.user?.id == userId)
      _update((s) => s.copyWith(profile: profile, stats: stats));
  }

  Future<void> refreshStats() async {
    final id = _state.userId;
    if (id == null) return;
    final stats = await UserStatsService.getUserStats(id);
    _update((s) => s.copyWith(stats: stats));
  }

  /// Re-fetch profile data (e.g. after avatar upload).
  Future<void> refreshProfile() async {
    final id = _state.userId;
    if (id == null) return;
    final profile = await UserStatsService.getProfile(id);
    _update((s) => s.copyWith(profile: profile));
  }

  void updateStats(UserStats stats) => _update((s) => s.copyWith(stats: stats));

  String _errorText(Object e) {
    final raw = e is AuthException
        ? e.message
        : e.toString().replaceFirst('Exception: ', '');
    final m = raw.toLowerCase();
    if (m.contains('invalid login') || m.contains('invalid credentials'))
      return 'Email atau password salah.';
    if (m.contains('already registered') ||
        m.contains('already been registered'))
      return 'Email ini sudah terdaftar. Coba masuk.';
    if (m.contains('not confirmed'))
      return 'Email belum diverifikasi. Cek kotak masuk emailmu.';
    if (m.contains('at least') && m.contains('password'))
      return 'Password terlalu pendek. Gunakan minimal 8 karakter.';
    if (m.contains('rate limit') || m.contains('too many'))
      return 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.';
    // Anything else is either a connection problem or text we cannot vouch for.
    return '${friendlyError(e)}.';
  }

  Future<RegistrationResult> register(
    String email,
    String password,
    String username,
  ) async {
    _update((s) => s.copyWith(status: AuthStatus.loading, errorMessage: null));
    try {
      final res = await Supa.client.auth.signUp(
        email: email,
        password: password,
        data: {'username': username, 'finance_onboarding': 1},
        emailRedirectTo: kIsWeb ? null : Supa.oauthRedirect,
      );
      final user = res.user;
      final session = Supa.client.auth.currentSession;
      if (user != null && session != null) {
        // Session is active (email confirmation disabled) — safe to insert via RLS.
        await UserStatsService.createProfile(user.id, username);
        await UserStatsService.createUserStats(user.id);
        _update(
          (s) =>
              s.copyWith(status: AuthStatus.authenticated, user: session.user),
        );
        await _loadUserData();
        return RegistrationResult.success;
      }
      if (user != null) {
        // Email confirmation required — no session yet.
        _update(
          (s) => s.copyWith(
            status: AuthStatus.unauthenticated,
            pendingEmail: email,
            errorMessage: null,
          ),
        );
        return registrationResult(hasUser: true, hasSession: false);
      }
      _update((s) => s.copyWith(status: AuthStatus.unauthenticated));
      return RegistrationResult.failure;
    } catch (e) {
      _update(
        (s) => s.copyWith(
          status: AuthStatus.unauthenticated,
          errorMessage: _errorText(e),
        ),
      );
      return RegistrationResult.failure;
    }
  }

  Future<bool> login(String email, String password) async {
    _update((s) => s.copyWith(status: AuthStatus.loading, errorMessage: null));
    try {
      await Supa.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      pendingLoginWelcome = true;
      _update(
        (s) => s.copyWith(
          status: AuthStatus.authenticated,
          user: Supa.client.auth.currentUser ?? s.user,
        ),
      );
      return true;
    } catch (e) {
      _update(
        (s) => s.copyWith(
          status: AuthStatus.unauthenticated,
          errorMessage: _errorText(e),
        ),
      );
      return false;
    }
  }

  Future<void> _markFinanceOnboarding(String username) async {
    try {
      await Supa.client.auth.updateUser(
        UserAttributes(data: {'username': username, 'finance_onboarding': 1}),
      );
      _update((s) => s.copyWith(user: Supa.client.auth.currentUser ?? s.user));
    } catch (e) {
      // The router then treats the account as legacy; setup stays reachable.
      debugPrint('Onboarding flag not saved: ${e.runtimeType}');
    }
  }

  /// Opens Google consent. The session arrives later through the deep link and
  /// onAuthStateChange; returns false when the browser could not be opened.
  Future<bool> signInWithGoogle() async {
    _update((s) => s.copyWith(errorMessage: null));
    try {
      return await Supa.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? null : Supa.oauthRedirect,
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
    } on AuthException catch (e) {
      _update((s) => s.copyWith(errorMessage: _errorText(e)));
      return false;
    } catch (_) {
      _update(
        (s) => s.copyWith(
          errorMessage: 'Login Google gagal. Periksa koneksi lalu coba lagi.',
        ),
      );
      return false;
    }
  }

  /// Exchanges a signed Sign-In with Ethereum message for a Supabase session
  /// (GoTrue grant_type=web3). Supabase verifies the signature; the address becomes the identity.
  Future<bool> signInWithWallet(String message, String signature) async {
    _update((s) => s.copyWith(status: AuthStatus.loading, errorMessage: null));
    try {
      final res = await Supa.client.auth.signInWithWeb3(
        chain: Web3Chain.ethereum,
        message: message,
        signature: signature,
      );
      _update(
        (s) => s.copyWith(
          status: AuthStatus.authenticated,
          user: res.session?.user ?? Supa.client.auth.currentUser,
        ),
      );
      return true;
    } on AuthException catch (e) {
      _update(
        (s) => s.copyWith(
          status: AuthStatus.unauthenticated,
          errorMessage: e.message.isEmpty
              ? 'Verifikasi wallet gagal. Coba lagi.'
              : e.message,
        ),
      );
      return false;
    } catch (_) {
      _update(
        (s) => s.copyWith(
          status: AuthStatus.unauthenticated,
          errorMessage: 'Verifikasi wallet gagal. Coba lagi.',
        ),
      );
      return false;
    }
  }

  void clearError() {
    if (_state.errorMessage == null) return;
    _update((s) => s.copyWith(errorMessage: null));
  }

  /// Points the per-account stores at [id]. In-memory caches that are not keyed by account
  /// (wallets, recent transactions, learned categories) are dropped so the next account never
  /// sees the previous one's data.
  void _switchAccount(String? id) {
    final changed = AccountScope.user != id;
    if (changed) {
      for (final f in List.of(AccountScope.beforeSwitch)) {
        f();
      }
    }
    AccountScope.setUser(id);
    if (changed) {
      for (final f in List.of(AccountScope.afterSwitch)) {
        f(id);
      }
    }
  }

  Future<void> logout() async {
    try {
      await Supa.client.auth.signOut();
    } catch (_) {}
    _switchAccount(null);
    _set(const AuthState(status: AuthStatus.unauthenticated));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
