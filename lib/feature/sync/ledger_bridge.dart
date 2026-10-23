import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One upload, exactly as the device stores it. Normalized values only.
class SyncOp {
  final String opId;
  final String txId;
  final int revision;
  final Map<String, Object?> payload;
  const SyncOp({
    required this.opId,
    required this.txId,
    required this.revision,
    required this.payload,
  });

  /// Null when the native side sent something malformed (the op is then skipped, not guessed).
  static SyncOp? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final opId = raw['op_id'];
    final txId = raw['tx_id'];
    final revision = raw['revision'];
    if (opId is! String || txId is! String || revision is! int) return null;
    return SyncOp(
      opId: opId,
      txId: txId,
      revision: revision,
      payload: {for (final e in raw.entries) e.key.toString(): e.value},
    );
  }
}

class SyncRef {
  final String txId;
  final int revision;
  const SyncRef(this.txId, this.revision);
}

class SyncStats {
  final int pending;
  final int rejected;
  const SyncStats(this.pending, this.rejected);
}

/// The on-device ledger as seen by the sync engine: the outbox and counters, nothing else.
abstract class LedgerBridge {
  Future<List<SyncOp>> pending(int limit);
  Future<void> ack(List<SyncRef> refs);
  Future<void> reject(List<SyncRef> refs);
  Future<int> enqueueBackfill();
  Future<void> clearOutbox();
  Future<SyncStats> stats();
  Future<void> recordBatch({
    required int sent,
    required int acked,
    required int rejected,
    required bool failed,
  });
  Future<Map<String, int>> metrics();
}

class MethodChannelLedgerBridge implements LedgerBridge {
  const MethodChannelLedgerBridge();

  static const channelName = 'com.kavushion.liferank/ledger';
  static const _channel = MethodChannel(channelName);

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    if (!_isAndroid) return null;
    return _channel.invokeMethod<T>(method, args);
  }

  @override
  Future<List<SyncOp>> pending(int limit) async {
    final raw = await _call<List<Object?>>('syncPending', {'limit': limit});
    return [
      for (final item in raw ?? const <Object?>[]) ?SyncOp.tryParse(item),
    ];
  }

  List<Map<String, Object?>> _refs(List<SyncRef> refs) => [
    for (final r in refs) {'txId': r.txId, 'revision': r.revision},
  ];

  @override
  Future<void> ack(List<SyncRef> refs) async {
    if (refs.isNotEmpty) await _call<int>('syncAck', {'refs': _refs(refs)});
  }

  @override
  Future<void> reject(List<SyncRef> refs) async {
    if (refs.isNotEmpty) await _call<int>('syncReject', {'refs': _refs(refs)});
  }

  @override
  Future<int> enqueueBackfill() async =>
      await _call<int>('enqueueBackfill') ?? 0;

  @override
  Future<void> clearOutbox() async {
    await _call<int>('clearSyncOutbox');
  }

  @override
  Future<SyncStats> stats() async {
    final raw = await _call<Map<Object?, Object?>>('syncStats');
    final pending = raw?['pending'];
    final rejected = raw?['rejected'];
    return SyncStats(
      pending is int ? pending : 0,
      rejected is int ? rejected : 0,
    );
  }

  @override
  Future<void> recordBatch({
    required int sent,
    required int acked,
    required int rejected,
    required bool failed,
  }) async {
    await _call<void>('recordSync', {
      'sent': sent,
      'acked': acked,
      'rejected': rejected,
      'failed': failed,
    });
  }

  @override
  Future<Map<String, int>> metrics() async {
    final raw = await _call<Map<Object?, Object?>>('metrics');
    return {
      for (final e in (raw ?? const {}).entries)
        if (e.key is String && e.value is int)
          e.key! as String: e.value! as int,
    };
  }
}
