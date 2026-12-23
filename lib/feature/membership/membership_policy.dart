import 'dart:convert';

import 'package:crypto/crypto.dart';

// Pure membership rules (no platform, no network). The server is the only source of truth for who is
// Pendamping; everything here decides what the app may SHOW or SUBMIT, never what it may grant by itself.

enum Tier { free, pendamping }

/// Same vocabulary as the `membership_entitlements.state` column.
enum AccessState {
  active('active'),
  canceled('canceled'),
  grace('grace'),
  pending('pending'),
  onHold('on_hold'),
  paused('paused'),
  expired('expired'),
  unknown('unknown');

  final String wire;
  const AccessState(this.wire);

  /// States in which Google keeps the subscriber's access on.
  bool get grantsAccess => this == active || this == canceled || this == grace;

  static AccessState parse(String? raw) {
    for (final s in values) {
      if (s.wire == raw) return s;
    }
    return unknown;
  }
}

/// A membership answer from the server, bound to the account that asked.
class MembershipSnapshot {
  final String? userId;
  final Tier tier;
  final AccessState state;
  final int? expiresAtMs;
  final bool autoRenewing;
  final String? productId;
  final String? basePlanId;

  /// False when the server could not verify (Google unreachable, storage error); the free tier applies.
  final bool verified;

  const MembershipSnapshot(
    this.userId, {
    this.tier = Tier.free,
    this.state = AccessState.unknown,
    this.expiresAtMs,
    this.autoRenewing = false,
    this.productId,
    this.basePlanId,
    this.verified = false,
  });
}

enum PurchaseKind { purchased, pending, unspecified }

class PlayPurchaseInfo {
  final PurchaseKind kind;
  final String? obfuscatedAccountId;
  final List<String> productIds;
  const PlayPurchaseInfo(this.kind, this.obfuscatedAccountId, this.productIds);
}

enum Triage {
  /// PURCHASED and bound to this account: send the token to the server. Still not an unlock.
  submit,

  /// Google reports the payment as pending: nothing is granted, tell the user honestly.
  pending,

  /// Bought under another LifeRank account (or without our account id): never submitted, never granted.
  otherAccount,

  /// Not our product or not a completed state.
  ignore,
}

class PricingPhase {
  final String billingPeriod;
  final String formattedPrice;
  final int priceMicros;
  final String currencyCode;
  final bool infiniteRecurring;
  const PricingPhase(
    this.billingPeriod,
    this.formattedPrice,
    this.priceMicros,
    this.currencyCode,
    this.infiniteRecurring,
  );
}

class RawOffer {
  final String basePlanId;
  final String? offerId;
  final String offerToken;
  final List<PricingPhase> phases;
  const RawOffer(this.basePlanId, this.offerId, this.offerToken, this.phases);
}

/// One purchasable choice, entirely made of values Play returned.
class PlanOption {
  final String basePlanId;
  final String offerToken;
  final String formattedPrice;
  final String billingPeriod;
  final String renewalLabel;
  const PlanOption(
    this.basePlanId,
    this.offerToken,
    this.formattedPrice,
    this.billingPeriod,
    this.renewalLabel,
  );
}

enum MembershipBanner {
  none,
  verified,
  unavailable,
  ownedByOther,
  rejected,
  pending,
  keep,
}

class MembershipPolicy {
  MembershipPolicy._();

  static const String productTypeSubs = 'subs';

  /// Whether [snapshot] makes [currentUserId] a Pendamping right now. Requires a verified server answer for this very
  /// account, a granting state and an expiry in the future; a cached answer that has since expired stops counting.
  static bool isPendamping(
    MembershipSnapshot snapshot,
    String? currentUserId,
    int nowMs,
  ) {
    final exp = snapshot.expiresAtMs;
    if (exp == null) return false;
    return currentUserId != null &&
        snapshot.userId == currentUserId &&
        snapshot.verified &&
        snapshot.tier == Tier.pendamping &&
        snapshot.state.grantsAccess &&
        exp > nowMs;
  }

  /// Google Play account id for this LifeRank user; identical to the Edge Function's `obfuscatedAccountId`.
  static String obfuscatedAccountId(String userId) =>
      sha256.convert(utf8.encode('liferank-membership:$userId')).toString();

  /// Free-text label for the access state of someone who is not (or no longer) Pendamping.
  static String describe(MembershipSnapshot snapshot, bool isPendamping) {
    if (isPendamping && snapshot.state == AccessState.canceled)
      return 'Aktif sampai masa langganan berakhir (perpanjangan otomatis dimatikan)';
    if (isPendamping && snapshot.state == AccessState.grace)
      return 'Aktif, pembayaran perpanjangan sedang diproses Google Play';
    if (isPendamping) return 'Aktif';
    return switch (snapshot.state) {
      AccessState.pending => 'Menunggu pembayaran selesai di Google Play',
      AccessState.onHold =>
        'Langganan ditahan karena pembayaran bermasalah; fitur Pendamping belum aktif',
      AccessState.paused => 'Langganan dijeda; fitur Pendamping belum aktif',
      AccessState.expired => 'Langganan sudah berakhir',
      _ => 'Paket Gratis',
    };
  }

  static Triage triage(
    PlayPurchaseInfo p,
    String? currentUserId,
    String productId,
  ) {
    if (currentUserId == null || !p.productIds.contains(productId))
      return Triage.ignore;
    if (p.obfuscatedAccountId != obfuscatedAccountId(currentUserId))
      return Triage.otherAccount;
    return switch (p.kind) {
      PurchaseKind.purchased => Triage.submit,
      PurchaseKind.pending => Triage.pending,
      PurchaseKind.unspecified => Triage.ignore,
    };
  }

  /// ISO-8601 billing period → how often the price recurs; null when we cannot describe it truthfully.
  static String? renewalLabel(String period) => switch (period) {
    'P1W' => 'per minggu',
    'P1M' => 'per bulan',
    'P2M' => 'per 2 bulan',
    'P3M' => 'per 3 bulan',
    'P6M' => 'per 6 bulan',
    'P1Y' => 'per tahun',
    _ => null,
  };

  static int _periodDays(String period) => switch (period) {
    'P1W' => 7,
    'P1M' => 30,
    'P2M' => 60,
    'P3M' => 90,
    'P6M' => 180,
    'P1Y' => 365,
    _ => 1 << 30,
  };

  /// Picks, for each configured base plan, the plain base-plan offer (no trial, no intro price, no discount phase):
  /// exactly one infinitely recurring pricing phase. Result is ordered shortest period first.
  static List<PlanOption> selectPlans(
    List<RawOffer> offers,
    List<String> basePlanIds,
  ) {
    final out = <PlanOption>[];
    for (final plan in basePlanIds.toSet()) {
      for (final o in offers) {
        if (o.basePlanId == plan && o.offerId == null && o.phases.length == 1) {
          final phase = o.phases.single;
          final label = renewalLabel(phase.billingPeriod);
          if (phase.infiniteRecurring &&
              label != null &&
              phase.formattedPrice.trim().isNotEmpty &&
              o.offerToken.trim().isNotEmpty) {
            out.add(
              PlanOption(
                plan,
                o.offerToken,
                phase.formattedPrice,
                phase.billingPeriod,
                label,
              ),
            );
          }
          break;
        }
      }
    }
    out.sort(
      (a, b) =>
          _periodDays(a.billingPeriod).compareTo(_periodDays(b.billingPeriod)),
    );
    return out;
  }

  /// [outcomes] are the per-token results of this request. A rejection of the token the user just presented is always
  /// reported, even when another valid subscription keeps the account active, so "aktif" never hides a refusal.
  /// Success is only announced when the user is waiting on a purchase ([explicit] restore or an in-flight purchase).
  static MembershipBanner banner(
    bool isMember,
    bool explicit,
    bool purchaseInFlight,
    bool wasPending,
    AccessState state,
    List<String> outcomes,
  ) {
    if (outcomes.contains('verified') &&
        isMember &&
        (explicit || purchaseInFlight))
      return MembershipBanner.verified;
    if (outcomes.contains('owned_by_other'))
      return MembershipBanner.ownedByOther;
    if (outcomes.contains('rejected')) return MembershipBanner.rejected;
    if (isMember && (explicit || purchaseInFlight))
      return MembershipBanner.verified;
    if (isMember) return MembershipBanner.none;
    if (outcomes.contains('unavailable')) return MembershipBanner.unavailable;
    if (wasPending || state == AccessState.pending)
      return MembershipBanner.pending;
    if (purchaseInFlight) return MembershipBanner.none;
    return MembershipBanner.keep;
  }

  static const int inviteCooldownDays = 30;

  /// Whether to offer a one-time, dismissible invitation after the user completed a review. Only when the answer about
  /// this account is verified (we know they are not already a member), purchases can really be verified, and the last
  /// invitation is older than the cooldown. A clock that went backwards counts as "still cooling down".
  static bool shouldInvite({
    required bool membershipKnown,
    required bool isPendamping,
    required bool purchaseAvailable,
    required int? lastInvitedAtMs,
    required int nowMs,
    int cooldownDays = inviteCooldownDays,
  }) {
    if (!membershipKnown || isPendamping || !purchaseAvailable) return false;
    if (lastInvitedAtMs == null) return true;
    final elapsed = nowMs - lastInvitedAtMs;
    return elapsed >= cooldownDays * 86400000;
  }
}
