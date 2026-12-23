import 'dart:async';

import '../../core/services/ai_quota.dart';
import '../../core/services/supa.dart';
import '../../core/util/json.dart';
import 'membership_policy.dart';

class PurchaseResult {
  final String outcome;
  final String? state;
  final String? reason;
  const PurchaseResult(this.outcome, this.state, this.reason);
}

class ServerAnswer {
  final MembershipSnapshot snapshot;
  final AiQuota? quota;

  /// The server can verify purchases (Google credentials configured). Without it, buying is not offered.
  final bool purchaseAvailable;
  final List<PurchaseResult> results;

  /// Configured daily AI allowances (free, Pendamping) as the server enforces them; null when not reported.
  final (int, int)? allowances;
  const ServerAnswer(
    this.snapshot,
    this.quota,
    this.purchaseAvailable,
    this.results,
    this.allowances,
  );
}

/// Talks to the `membership` Edge Function. Purchase tokens only ever travel in the request body.
class MembershipRepository {
  MembershipRepository._();

  static const _timeout = Duration(seconds: 20);

  /// [action] is `status`, `verify` or `restore`; [tokens] are Play purchase tokens (empty for `status`).
  static Future<ServerAnswer> call(
    String userId,
    String action,
    List<String> tokens,
  ) async {
    final body = {
      'action': action,
      'purchases': [
        for (final t in tokens) {'purchaseToken': t},
      ],
    };
    final response = await Supa.client.functions
        .invoke('membership', body: body)
        .timeout(_timeout);
    final data = response.data;
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : (decodeJsonObject(data?.toString()) ?? <String, dynamic>{});
    return parse(userId, map);
  }

  /// The server forwards Postgres timestamps ("…+00:00", fractional seconds) as well as "…Z"; accept both.
  static int? parseInstantMs(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim())?.millisecondsSinceEpoch;
  }

  static ServerAnswer parse(String userId, Json o) {
    final m = o.obj('membership');
    String? str(String k) => m?.str(k);
    final tier = str('tier') == 'pendamping' ? Tier.pendamping : Tier.free;
    final snapshot = MembershipSnapshot(
      userId,
      tier: tier,
      state: AccessState.parse(str('state')),
      expiresAtMs: parseInstantMs(str('expiresAt')),
      autoRenewing: m?.bool_('autoRenewing') == true,
      productId: str('productId'),
      basePlanId: str('basePlanId'),
      verified: str('verification') == 'ok',
    );
    final results = jsonObjects(o['results'])
        .map(
          (r) => PurchaseResult(
            r.str('outcome') ?? '',
            r.str('state'),
            r.str('reason'),
          ),
        )
        .toList();
    (int, int)? allowances;
    final a = o.obj('allowances');
    if (a != null) {
      final free = a.int_('free');
      final paid = a.int_('pendamping');
      if (free != null && paid != null && free > 0 && paid > 0)
        allowances = (free, paid);
    }
    return ServerAnswer(
      snapshot,
      AiQuota.fromJson(o.obj('quota')),
      o.bool_('purchaseAvailable') == true,
      results,
      allowances,
    );
  }
}
