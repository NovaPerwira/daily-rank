import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'membership_policy.dart';

/// A purchase as Play reports it. The token is only reachable through [token] and never printed.
class PlayPurchase {
  final PlayPurchaseInfo info;
  final String _token;
  const PlayPurchase(this.info, this._token);
  String token() => _token;
  @override
  String toString() => 'PlayPurchase(${info.kind})';
}

sealed class OffersResult {
  const OffersResult();
}

class OffersLoaded extends OffersResult {
  final List<RawOffer> offers;
  const OffersLoaded(this.offers);
}

class OffersFailed extends OffersResult {
  final String reason;
  const OffersFailed(this.reason);
}

class PurchaseUpdate {
  final bool cancelled;
  final bool alreadyOwned;
  final String? errorCode;
  final List<PlayPurchase> purchases;
  const PurchaseUpdate({
    this.cancelled = false,
    this.alreadyOwned = false,
    this.errorCode,
    this.purchases = const [],
  });
}

/// Thin wrapper over Google Play Billing (via in_app_purchase). It has no notion of "premium": it only lists
/// offers, starts the purchase sheet and reports what Play says. Entitlement is decided by the server.
/// Only available on Android; other platforms report "not available" so the server stays the only authority.
class PlayBilling {
  PlayBilling._();

  static const _timeout = Duration(seconds: 10);

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static GooglePlayProductDetails? _details;
  static StreamSubscription<List<PurchaseDetails>>? _sub;
  static void Function(PurchaseUpdate)? onUpdate;

  /// Drops anything tied to the previous account (the connection itself is account independent).
  static void forgetOffers() => _details = null;

  static void _ensureListening() {
    if (_sub != null || !supported) return;
    _sub = InAppPurchase.instance.purchaseStream.listen((list) {
      final mapped = <PlayPurchase>[];
      var cancelled = false;
      var owned = false;
      String? error;
      for (final p in list) {
        if (p.status == PurchaseStatus.canceled) cancelled = true;
        if (p.status == PurchaseStatus.error) {
          final code = p.error?.code ?? 'error';
          if (code.toLowerCase().contains('owned')) {
            owned = true;
          } else {
            error = code;
          }
        }
        if (p is GooglePlayPurchaseDetails) mapped.add(_toPlayPurchase(p));
      }
      onUpdate?.call(
        PurchaseUpdate(
          cancelled: cancelled,
          alreadyOwned: owned,
          errorCode: error,
          purchases: mapped,
        ),
      );
    }, onError: (_) {});
  }

  static Future<OffersResult> queryOffers(String productId) async {
    if (!supported)
      return const OffersFailed(
        'Pembelian langganan hanya tersedia di aplikasi Android (Google Play).',
      );
    _ensureListening();
    try {
      if (!await InAppPurchase.instance.isAvailable().timeout(_timeout)) {
        return const OffersFailed(
          'Google Play Billing tidak tersedia di perangkat ini.',
        );
      }
      final response = await InAppPurchase.instance
          .queryProductDetails({productId})
          .timeout(_timeout);
      if (response.error != null) {
        _details = null;
        return const OffersFailed(
          'Tidak bisa terhubung ke Google Play. Periksa koneksimu lalu coba lagi.',
        );
      }
      GooglePlayProductDetails? product;
      for (final d in response.productDetails) {
        if (d.id == productId && d is GooglePlayProductDetails) product = d;
      }
      if (product == null) {
        // Not configured / not published for this app in Play Console.
        _details = null;
        return const OffersLoaded([]);
      }
      _details = product;
      final offers =
          product.productDetails.subscriptionOfferDetails ??
          const <SubscriptionOfferDetailsWrapper>[];
      return OffersLoaded([for (final o in offers) _toRawOffer(o)]);
    } on TimeoutException {
      return const OffersFailed(
        'Tidak bisa terhubung ke Google Play. Periksa koneksimu lalu coba lagi.',
      );
    } catch (e) {
      debugPrint('PlayBilling.queryOffers: $e');
      return const OffersFailed(
        'Google Play belum bisa memproses permintaan ini. Coba lagi nanti.',
      );
    }
  }

  /// Subscriptions Play knows for this Google account on this device, with their state.
  static Future<(bool, List<PlayPurchase>)> queryPurchases() async {
    if (!supported) return (false, const <PlayPurchase>[]);
    _ensureListening();
    try {
      final addition = InAppPurchase.instance
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
      final r = await addition.queryPastPurchases().timeout(_timeout);
      return (
        r.error == null,
        [for (final p in r.pastPurchases) _toPlayPurchase(p)],
      );
    } catch (_) {
      return (false, const <PlayPurchase>[]);
    }
  }

  /// Opens the Play purchase sheet for [offerToken], tagged with the hashed account id so the server can bind the
  /// purchase to this LifeRank account. Returns false when offers have not been loaded (nothing is launched).
  static Future<bool> launch(String offerToken, String accountId) async {
    final product = _details;
    if (product == null) return false;
    final offers =
        product.productDetails.subscriptionOfferDetails ??
        const <SubscriptionOfferDetailsWrapper>[];
    if (!offers.any((o) => o.offerIdToken == offerToken)) return false;
    _ensureListening();
    final param = GooglePlayPurchaseParam(
      productDetails: product,
      offerToken: offerToken,
      applicationUserName: accountId,
    );
    return InAppPurchase.instance.buyNonConsumable(purchaseParam: param);
  }

  static RawOffer _toRawOffer(SubscriptionOfferDetailsWrapper o) =>
      RawOffer(o.basePlanId, o.offerId, o.offerIdToken, [
        for (final p in o.pricingPhases)
          PricingPhase(
            p.billingPeriod,
            p.formattedPrice,
            p.priceAmountMicros,
            p.priceCurrencyCode,
            p.recurrenceMode == RecurrenceMode.infiniteRecurring,
          ),
      ]);

  static PlayPurchase _toPlayPurchase(GooglePlayPurchaseDetails d) {
    final p = d.billingClientPurchase;
    final kind = switch (p.purchaseState) {
      PurchaseStateWrapper.purchased => PurchaseKind.purchased,
      PurchaseStateWrapper.pending => PurchaseKind.pending,
      _ => PurchaseKind.unspecified,
    };
    return PlayPurchase(
      PlayPurchaseInfo(kind, p.obfuscatedAccountId, p.products),
      p.purchaseToken,
    );
  }
}
