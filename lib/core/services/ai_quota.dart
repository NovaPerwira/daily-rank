import 'package:flutter/foundation.dart';

import '../util/json.dart';
import 'prefs.dart';

/// Daily AI allowance exactly as the server reported it (shared by coach, feedback and AI receipt calls).
class AiQuota {
  final String tier;
  final int limit;
  final int used;
  final int remaining;
  final String? resetsAt;
  const AiQuota(
    this.tier,
    this.limit,
    this.used,
    this.remaining,
    this.resetsAt,
  );

  /// Null when the object is not a complete quota block, so a malformed reply never invents numbers.
  static AiQuota? fromJson(Json? o) {
    if (o == null) return null;
    final limit = o.int_('limit');
    final used = o.int_('used');
    final remaining = o.int_('remaining');
    if (limit == null || used == null || remaining == null) return null;
    if (limit <= 0 || used < 0 || remaining < 0) return null;
    final tier = o.str('tier');
    if (tier == null) return null;
    return AiQuota(tier, limit, used, remaining, o.str('resetsAt'));
  }
}

/// The 429 from ai-proxy. UI keeps the local analysis available and may mention the allowance.
class AiQuotaExceededException implements Exception {
  final String message = 'Batas harian AI tercapai. Coba lagi besok.';
  @override
  String toString() => message;
}

/// Last quota seen for the signed-in account. Cleared on every account switch.
class AiQuotaStore {
  AiQuotaStore._();

  static final ValueNotifier<AiQuota?> quota = ValueNotifier<AiQuota?>(null);

  static void update(String? userId, AiQuota? q) {
    if (userId == null || q == null || AccountScope.user != userId) return;
    quota.value = q;
  }

  static void reset() => quota.value = null;
}
