import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/nav/nav.dart';
import '../../core/services/ai_quota.dart';
import '../../core/services/prefs.dart';
import 'membership_policy.dart';
import 'membership_repository.dart';
import 'play_billing.dart';

/// Where the app gets prices from; ids are build config, the server holds the matching allowlist.
class MembershipConfig {
  MembershipConfig._();
  static String get productId => Env.membershipProductId;
  static List<String> get basePlanIds => [
    Env.membershipMonthlyBasePlan,
    Env.membershipYearlyBasePlan,
  ].where((e) => e.trim().isNotEmpty).toList();
}

sealed class PlansState {
  const PlansState();
}

class PlansLoading extends PlansState {
  const PlansLoading();
}

class PlansAvailable extends PlansState {
  final List<PlanOption> options;
  const PlansAvailable(this.options);
}

/// Play returned nothing we can sell (not configured, not installed from Play, offline…). Retry is offered.
class PlansUnavailable extends PlansState {
  final String reason;
  const PlansUnavailable(this.reason);
}

enum FlowKind {
  idle,
  launching,
  pending,
  verifying,
  cancelled,
  failed,
  verified,
}

class PurchaseFlow {
  final FlowKind kind;
  final String? message;
  const PurchaseFlow([this.kind = FlowKind.idle, this.message]);
}

class MembershipUiState {
  final String? userId;
  final MembershipSnapshot snapshot;
  final bool loading;

  /// The server could not be reached on the last refresh. Free features keep working.
  final bool statusFailed;

  /// The server has answered at least once for this account since sign-in.
  final bool answered;
  final bool purchaseAvailable;
  final PlansState plans;
  final PurchaseFlow flow;

  /// Play has a subscription on this device that belongs to a different LifeRank account.
  final bool foreignPurchase;

  /// (free, Pendamping) daily AI allowance reported by the server.
  final (int, int)? allowances;

  const MembershipUiState({
    this.userId,
    this.snapshot = const MembershipSnapshot(null),
    this.loading = false,
    this.statusFailed = false,
    this.answered = false,
    this.purchaseAvailable = false,
    this.plans = const PlansLoading(),
    this.flow = const PurchaseFlow(),
    this.foreignPurchase = false,
    this.allowances,
  });

  /// Membership could not be confirmed: request failed, or the server answered but could not verify with Google (fail-closed "free").
  bool get unconfirmed => statusFailed || (answered && !snapshot.verified);

  /// A purchase may only start from a confirmed, current server answer: not while loading/verifying, not after a
  /// failed refresh and not when the account state is unknown.
  bool get canPurchase =>
      purchaseAvailable &&
      snapshot.verified &&
      !unconfirmed &&
      !loading &&
      flow.kind != FlowKind.launching &&
      flow.kind != FlowKind.verifying;

  MembershipUiState copyWith({
    MembershipSnapshot? snapshot,
    bool? loading,
    bool? statusFailed,
    bool? answered,
    bool? purchaseAvailable,
    PlansState? plans,
    PurchaseFlow? flow,
    bool? foreignPurchase,
    (int, int)? allowances,
  }) => MembershipUiState(
    userId: userId,
    snapshot: snapshot ?? this.snapshot,
    loading: loading ?? this.loading,
    statusFailed: statusFailed ?? this.statusFailed,
    answered: answered ?? this.answered,
    purchaseAvailable: purchaseAvailable ?? this.purchaseAvailable,
    plans: plans ?? this.plans,
    flow: flow ?? this.flow,
    foreignPurchase: foreignPurchase ?? this.foreignPurchase,
    allowances: allowances ?? this.allowances,
  );
}

const _pendingText =
    'Pembayaran masih menunggu konfirmasi di Google Play. Pendamping aktif setelah pembayaran selesai dan terverifikasi.';

/// Membership for the signed-in account. Everything is scoped to one account "generation": when the account changes
/// (logout, user switch) running work is cancelled and any late callback from the previous account is dropped, so it can
/// never change the new account's membership.
///
/// Purchases never unlock anything here: a purchase result only triggers a server verification, and the screen shows
/// what the server answered.
class MembershipStore extends ChangeNotifier {
  MembershipStore._() {
    PlayBilling.onUpdate = _onPurchasesUpdated;
    AccountScope.afterSwitch.add(onAccountChanged);
  }
  static final MembershipStore instance = MembershipStore._();

  MembershipUiState _state = const MembershipUiState();
  MembershipUiState get state => _state;

  int _generation = 0;
  Future<void>? _refreshJob;

  bool isPendampingNow([MembershipUiState? s]) => MembershipPolicy.isPendamping(
    (s ?? _state).snapshot,
    AccountScope.user,
    DateTime.now().millisecondsSinceEpoch,
  );

  void _set(MembershipUiState s) {
    _state = s;
    notifyListeners();
  }

  /// Called whenever the signed-in account changes (including logout → null).
  void onAccountChanged(String? userId) {
    _generation++;
    _refreshJob = null;
    PlayBilling.forgetOffers();
    AiQuotaStore.reset();
    _set(
      MembershipUiState(userId: userId, snapshot: MembershipSnapshot(userId)),
    );
  }

  void _mutate(
    int gen,
    String uid,
    MembershipUiState Function(MembershipUiState) f,
  ) {
    if (gen != _generation || AccountScope.user != uid) return;
    _set(f(_state));
  }

  /// Re-reads Play's purchases and the server status; restores a purchase made earlier (or on another device).
  void refresh({bool explicit = false}) {
    final uid = AccountScope.user;
    if (uid == null) return;
    final gen = _generation;
    _refreshJob = _doRefresh(gen, uid, explicit);
  }

  Future<void> _doRefresh(int gen, String uid, bool explicit) async {
    _mutate(gen, uid, (s) => s.copyWith(loading: true));
    try {
      // A failed or disconnected Play query must not stop the server status from being fetched.
      var purchases = <PlayPurchase>[];
      try {
        final r = await PlayBilling.queryPurchases();
        purchases = r.$2;
      } catch (_) {}
      final triage = [
        for (final p in purchases)
          (p, MembershipPolicy.triage(p.info, uid, MembershipConfig.productId)),
      ];
      final tokens = [
        for (final t in triage)
          if (t.$2 == Triage.submit) t.$1.token(),
      ];
      final pending = triage.any((t) => t.$2 == Triage.pending);
      final foreign = triage.any((t) => t.$2 == Triage.otherAccount);
      ServerAnswer answer;
      try {
        answer = await MembershipRepository.call(
          uid,
          tokens.isEmpty ? 'status' : 'restore',
          tokens,
        );
      } catch (e) {
        debugPrint('Membership: status failed: ${e.runtimeType}');
        _mutate(gen, uid, (s) => _unconfirmed(s));
        await _loadPlans(gen, uid);
        return;
      }
      _mutate(gen, uid, (s) => _applyAnswer(s, uid, answer, explicit));
      _mutate(
        gen,
        uid,
        (s) => s.copyWith(
          loading: false,
          foreignPurchase: foreign,
          flow: (pending && !isPendampingNow(s))
              ? const PurchaseFlow(FlowKind.pending, _pendingText)
              : s.flow,
        ),
      );
      AiQuotaStore.update(uid, answer.quota);
      await _loadPlans(gen, uid);
    } catch (e) {
      debugPrint('Membership: refresh failed: ${e.runtimeType}');
      _mutate(gen, uid, (s) => _unconfirmed(s));
    }
  }

  /// Refresh failed: whatever was known before is unverified now, so no premium/purchase state is advertised.
  MembershipUiState _unconfirmed(MembershipUiState s) => s.copyWith(
    loading: false,
    statusFailed: true,
    purchaseAvailable: false,
    snapshot: MembershipSnapshot(s.userId),
  );

  /// Refreshes and waits until that refresh finished (or was superseded by an account change).
  Future<void> refreshAndWait() async {
    refresh();
    await _refreshJob;
  }

  /// Fetches prices and eligible base-plan offers from Play.
  void loadPlans() {
    final uid = AccountScope.user;
    if (uid == null) return;
    unawaited(_loadPlans(_generation, uid));
  }

  Future<void> _loadPlans(int gen, String uid) async {
    _mutate(gen, uid, (s) => s.copyWith(plans: const PlansLoading()));
    OffersResult result;
    try {
      result = await PlayBilling.queryOffers(MembershipConfig.productId);
    } catch (_) {
      result = const OffersFailed(
        'Google Play belum bisa memproses permintaan ini. Coba lagi nanti.',
      );
    }
    final PlansState plans;
    switch (result) {
      case OffersFailed(:final reason):
        plans = PlansUnavailable(reason);
      case OffersLoaded(:final offers):
        final options = MembershipPolicy.selectPlans(
          offers,
          MembershipConfig.basePlanIds,
        );
        plans = options.isEmpty
            ? const PlansUnavailable(
                'Paket langganan belum tersedia di Google Play untuk aplikasi ini.',
              )
            : PlansAvailable(options);
    }
    _mutate(gen, uid, (s) => s.copyWith(plans: plans));
  }

  Future<void> startPurchase(PlanOption option) async {
    final uid = AccountScope.user;
    if (uid == null) return;
    final s = _state;
    if (!s.canPurchase || isPendampingNow(s)) return;
    final gen = _generation;
    _mutate(
      gen,
      uid,
      (x) => x.copyWith(flow: const PurchaseFlow(FlowKind.launching)),
    );
    try {
      final launched = await PlayBilling.launch(
        option.offerToken,
        MembershipPolicy.obfuscatedAccountId(uid),
      );
      if (!launched) {
        _mutate(
          gen,
          uid,
          (x) => x.copyWith(
            flow: const PurchaseFlow(
              FlowKind.failed,
              'Harga belum termuat dari Google Play. Muat ulang lalu coba lagi.',
            ),
          ),
        );
        loadPlans();
      }
      // else the sheet is open; the outcome arrives through the purchase stream.
    } catch (e) {
      _mutate(
        gen,
        uid,
        (x) => x.copyWith(
          flow: const PurchaseFlow(
            FlowKind.failed,
            'Google Play belum bisa memproses permintaan ini. Coba lagi nanti.',
          ),
        ),
      );
    }
  }

  /// Result of the purchase sheet (and later pending → purchased transitions) from Play Billing.
  void _onPurchasesUpdated(PurchaseUpdate u) {
    final uid = AccountScope.user;
    if (uid == null) return;
    final gen = _generation;
    if (u.cancelled) {
      _mutate(
        gen,
        uid,
        (s) => s.copyWith(
          flow: const PurchaseFlow(
            FlowKind.cancelled,
            'Pembelian dibatalkan. Tidak ada yang ditagih.',
          ),
        ),
      );
      return;
    }
    if (u.alreadyOwned) {
      refresh();
      return;
    }
    if (u.errorCode != null) {
      _mutate(
        gen,
        uid,
        (s) => s.copyWith(
          flow: const PurchaseFlow(
            FlowKind.failed,
            'Google Play belum bisa memproses permintaan ini. Coba lagi nanti.',
          ),
        ),
      );
      return;
    }
    final triage = [
      for (final p in u.purchases)
        (p, MembershipPolicy.triage(p.info, uid, MembershipConfig.productId)),
    ];
    final tokens = [
      for (final t in triage)
        if (t.$2 == Triage.submit) t.$1.token(),
    ];
    if (triage.any((t) => t.$2 == Triage.otherAccount))
      _mutate(gen, uid, (s) => s.copyWith(foreignPurchase: true));
    if (tokens.isNotEmpty) {
      unawaited(_verify(gen, uid, tokens));
    } else if (triage.any((t) => t.$2 == Triage.pending)) {
      _mutate(
        gen,
        uid,
        (s) => s.copyWith(
          flow: const PurchaseFlow(FlowKind.pending, _pendingText),
        ),
      );
    }
  }

  Future<void> _verify(int gen, String uid, List<String> tokens) async {
    _mutate(
      gen,
      uid,
      (s) => s.copyWith(
        flow: const PurchaseFlow(
          FlowKind.verifying,
          'Memverifikasi pembelian dengan server…',
        ),
      ),
    );
    try {
      final answer = await MembershipRepository.call(uid, 'verify', tokens);
      _mutate(gen, uid, (s) => _applyAnswer(s, uid, answer, false));
      AiQuotaStore.update(uid, answer.quota);
    } catch (e) {
      debugPrint('Membership: verify failed: ${e.runtimeType}');
      _mutate(
        gen,
        uid,
        (s) => s.copyWith(
          flow: PurchaseFlow(
            FlowKind.failed,
            'Pembelian tercatat di Google Play, tetapi belum bisa diverifikasi (${friendlyError(e)}). Buka halaman ini lagi atau pilih “Pulihkan pembelian”.',
          ),
        ),
      );
    }
  }

  /// Turns the server's answer into UI state. Only the server's tier can make the account Pendamping.
  MembershipUiState _applyAnswer(
    MembershipUiState s,
    String uid,
    ServerAnswer a,
    bool explicit,
  ) {
    final member = MembershipPolicy.isPendamping(
      a.snapshot,
      uid,
      DateTime.now().millisecondsSinceEpoch,
    );
    final inFlight =
        s.flow.kind == FlowKind.verifying || s.flow.kind == FlowKind.launching;
    final banner = MembershipPolicy.banner(
      member,
      explicit,
      inFlight,
      s.flow.kind == FlowKind.pending,
      a.snapshot.state,
      a.results.map((r) => r.outcome).toList(),
    );
    final PurchaseFlow flow = switch (banner) {
      MembershipBanner.verified => PurchaseFlow(
        FlowKind.verified,
        explicit
            ? 'Langganan Pendamping terverifikasi dan aktif.'
            : 'Pendampingan aktif. Terima kasih sudah memilih melanjutkan perjalananmu.',
      ),
      MembershipBanner.none =>
        (member || inFlight) ? const PurchaseFlow() : s.flow,
      MembershipBanner.unavailable => const PurchaseFlow(
        FlowKind.failed,
        'Pembelian terdeteksi, tetapi server belum bisa memverifikasinya ke Google Play. Coba “Pulihkan pembelian” beberapa saat lagi.',
      ),
      MembershipBanner.ownedByOther => const PurchaseFlow(
        FlowKind.failed,
        'Langganan ini sudah terhubung ke akun LifeRank lain dan tidak bisa dipindahkan.',
      ),
      MembershipBanner.rejected => PurchaseFlow(
        FlowKind.failed,
        'Google Play menolak pembelian ini (tidak cocok dengan akun atau paket yang berlaku).${member ? ' Langganan aktifmu yang lain tidak terpengaruh.' : ' Pendamping belum aktif.'}',
      ),
      MembershipBanner.pending => const PurchaseFlow(
        FlowKind.pending,
        _pendingText,
      ),
      MembershipBanner.keep => s.flow,
    };
    return s.copyWith(
      snapshot: a.snapshot,
      purchaseAvailable: a.purchaseAvailable,
      allowances: a.allowances ?? s.allowances,
      statusFailed: false,
      answered: true,
      flow: flow,
    );
  }

  void dismissFlow() => _set(_state.copyWith(flow: const PurchaseFlow()));
}

/// Per-account memory of the last time the gentle invitation was shown.
class InvitationStore {
  InvitationStore._();

  static String _key() => AccountScope.key('membership_invite_last_v1');

  static int? lastShownAt() {
    try {
      return int.tryParse(Prefs.getString(_key()) ?? '');
    } catch (_) {
      return null;
    }
  }

  static void markShown([int? nowMs]) {
    try {
      Prefs.setString(
        _key(),
        (nowMs ?? DateTime.now().millisecondsSinceEpoch).toString(),
      );
    } catch (_) {}
  }

  /// Call right after a weekly/monthly review was really completed (the XP claim succeeded). Returns true when a
  /// dismissible invitation should be shown on that screen. The cooldown starts as soon as it is offered.
  static Future<bool> offerAfterReview() async {
    final uid = AccountScope.user;
    if (uid == null) return false;
    final store = MembershipStore.instance;
    final s = store.state;
    if (s.userId != uid ||
        !s.snapshot.verified ||
        !s.purchaseAvailable ||
        s.plans is! PlansAvailable)
      await store.refreshAndWait();
    final now = store.state;
    if (AccountScope.user != uid || now.userId != uid) return false;
    final ok = MembershipPolicy.shouldInvite(
      membershipKnown: now.snapshot.verified && !now.statusFailed,
      isPendamping: store.isPendampingNow(now),
      purchaseAvailable: now.purchaseAvailable && now.plans is PlansAvailable,
      lastInvitedAtMs: lastShownAt(),
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
    if (ok) markShown();
    return ok;
  }
}
