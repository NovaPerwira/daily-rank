import 'package:flutter/services.dart';

/// One payment the phone recorded on its own from a notification. Normalized fields only: the notification text
/// itself is never stored, so it cannot be here.
class CapturedTx {
  final String id;

  /// +1 money in, -1 money out.
  final int direction;
  final int amountMinor;
  final String currency;
  final String? merchant;
  final DateTime occurredOn;
  final String sourcePackage;
  const CapturedTx({
    required this.id,
    required this.direction,
    required this.amountMinor,
    required this.currency,
    required this.merchant,
    required this.occurredOn,
    required this.sourcePackage,
  });

  /// Rupiah, from minor units (cents).
  double get amount => amountMinor / 100;

  /// Null when the platform sent something outside the contract: such a row is skipped, never guessed at.
  static CapturedTx? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final dir = raw['direction'];
    final minor = raw['amountMinor'];
    final on = raw['occurredOn'];
    if (id is! String || id.isEmpty) return null;
    if (dir != 'CREDIT' && dir != 'DEBIT') return null;
    if (minor is! num || minor <= 0) return null;
    final day = on is String ? DateTime.tryParse(on) : null;
    if (day == null) return null;
    final merchant = raw['merchant'];
    final cur = raw['currency'];
    return CapturedTx(
      id: id,
      direction: dir == 'CREDIT' ? 1 : -1,
      amountMinor: minor.toInt(),
      currency: cur is String ? cur : 'IDR',
      merchant: merchant is String && merchant.trim().isNotEmpty
          ? merchant.trim()
          : null,
      occurredOn: DateTime(day.year, day.month, day.day),
      sourcePackage: raw['sourcePkg'] is String
          ? raw['sourcePkg'] as String
          : '',
    );
  }
}

/// A notification the phone could not record on its own, so the user has to decide (possible duplicate, unknown
/// format, refund, manual-review mode, ...). Normalized fields only; [amountMinor] is null when nothing could be read.
class CapturedReview {
  final int id;

  /// Native reason codes (`ReviewReason` on Android), e.g. `POSSIBLE_DUPLICATE`.
  final List<String> reasons;

  /// +1 money in, -1 money out, 0 unknown.
  final int direction;

  /// `PAYMENT`, `REFUND`, `REVERSAL`, or null when unknown.
  final String? kind;
  final int? amountMinor;
  final String? currency;
  final String? merchant;
  final DateTime occurredAt;
  final String sourcePackage;

  /// The source app's name as the user knows it, when the build knows it.
  final String? sourceLabel;
  const CapturedReview({
    required this.id,
    required this.reasons,
    required this.direction,
    required this.kind,
    required this.amountMinor,
    required this.currency,
    required this.merchant,
    required this.occurredAt,
    required this.sourcePackage,
    this.sourceLabel,
  });

  /// Null when the platform sent something outside the contract.
  static CapturedReview? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final at = raw['occurredAt'];
    if (id is! num || at is! num) return null;
    final dir = raw['direction'];
    final minor = raw['amountMinor'];
    final reasons = raw['reasons'];
    String? str(String k) {
      final v = raw[k];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    return CapturedReview(
      id: id.toInt(),
      reasons: reasons is List
          ? [for (final r in reasons) r.toString()]
          : const [],
      direction: dir == 'CREDIT' ? 1 : (dir == 'DEBIT' ? -1 : 0),
      kind: str('kind'),
      amountMinor: minor is num && minor > 0 ? minor.toInt() : null,
      currency: str('currency'),
      merchant: str('merchant'),
      occurredAt: DateTime.fromMillisecondsSinceEpoch(at.toInt()),
      sourcePackage: str('sourcePkg') ?? '',
      sourceLabel: str('label'),
    );
  }
}

/// Reads the on-device capture ledger (the Android listener writes it, also when the app is closed).
abstract class CapturedLedger {
  /// The most recent recorded payments, oldest first.
  Future<List<CapturedTx>> recent({int limit = 100});

  /// Marks one as undone so it is never brought into the books again. True when it is gone.
  Future<bool> delete(String id);

  /// Notifications waiting for the user, oldest first.
  Future<List<CapturedReview>> pendingReviews();

  /// Closes review items on the phone once the app keeps them (in its Inbox). Returns how many were closed.
  Future<int> handOverReviews(List<int> ids);
}

class ChannelCapturedLedger implements CapturedLedger {
  // Same channel as the cloud-sync bridge (LedgerChannel.NAME on Android).
  static const channelName = 'com.kavushion.liferank/ledger';
  static const _channel = MethodChannel(channelName);
  const ChannelCapturedLedger();

  @override
  Future<List<CapturedTx>> recent({int limit = 100}) async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('captured', {
        'limit': limit,
      });
      return [
        for (final r in raw ?? const <Object?>[])
          ?CapturedTx.tryParse(r),
      ];
    } on MissingPluginException {
      return const []; // not Android (web, desktop, tests)
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<bool> delete(String id) async {
    try {
      return await _channel.invokeMethod<bool>('deleteCaptured', {'id': id}) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<List<CapturedReview>> pendingReviews() async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('pendingReviews');
      return [
        for (final r in raw ?? const <Object?>[])
          ?CapturedReview.tryParse(r),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<int> handOverReviews(List<int> ids) async {
    if (ids.isEmpty) return 0;
    try {
      return await _channel.invokeMethod<int>('handOverReviews', {
            'ids': ids,
          }) ??
          0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }
}
