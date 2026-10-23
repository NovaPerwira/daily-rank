import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/supa.dart';
import 'ledger_bridge.dart';

enum SyncResult {
  applied,
  duplicate,

  /// The server already has this transaction at the same or a newer revision.
  stale,

  /// The server refused the operation for good (it failed validation).
  rejected;

  static SyncResult? tryParse(Object? v) {
    for (final r in values) {
      if (r.name == v) return r;
    }
    return null;
  }
}

/// How operations reach the server. The engine never talks to Supabase directly.
abstract class SyncTransport {
  /// True when a request could succeed: Supabase is configured and a user is signed in.
  /// Answering this makes no network request.
  bool get isReady;

  /// The signed-in account, or null.
  String? get userId;

  /// One result per operation id the server answered. Throws when the request itself failed.
  Future<Map<String, SyncResult>> push(List<SyncOp> ops);

  /// Removes this user's cloud copy. Returns the number of rows removed.
  Future<int> purge();
}

class SupabaseSyncTransport implements SyncTransport {
  const SupabaseSyncTransport();

  @override
  bool get isReady => Supa.isConfigured && userId != null;

  @override
  String? get userId {
    if (!Supa.isConfigured) return null;
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null; // not initialised
    }
  }

  @override
  Future<Map<String, SyncResult>> push(List<SyncOp> ops) async {
    // Only the whitelisted normalized fields go out, built from the payload, nothing else.
    final rows = [
      for (final op in ops) {for (final k in _fields) k: op.payload[k]},
    ];
    final response = await Supa.client
        .rpc('sync_ledger_batch', params: {'p_ops': rows})
        .timeout(const Duration(seconds: 30));
    final out = <String, SyncResult>{};
    if (response is List) {
      for (final row in response) {
        if (row is Map) {
          final id = row['out_op_id'];
          final result = SyncResult.tryParse(row['out_result']);
          if (id is String && result != null) out[id] = result;
        }
      }
    }
    return out;
  }

  @override
  Future<int> purge() async {
    final response = await Supa.client
        .rpc('purge_my_ledger')
        .timeout(const Duration(seconds: 30));
    return response is int ? response : 0;
  }

  static const _fields = [
    'op_id',
    'tx_id',
    'revision',
    'direction',
    'kind',
    'amount_minor',
    'currency',
    'merchant',
    'occurred_on',
    'pocket_id',
    'related_tx_id',
    'category',
    'origin',
    'status', //
  ];
}
